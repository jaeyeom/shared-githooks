#!/usr/bin/env bash
# Test: lint-semgrep.sh respects config detection, Makefile/Bazel deduplication,
# hooks.semgrep opt-out, and propagates scan failures.

set -euo pipefail

REPO_ROOT="$(cd "$(dirname "$0")/.." && pwd)"
HOOK="$REPO_ROOT/.githooks/pre-push/checks/lint-semgrep.sh"

# Isolate from any git environment leaked in by an invoking hook.
for v in $(git rev-parse --local-env-vars 2>/dev/null || true); do
  unset "$v" 2>/dev/null || true
done

FAILED=0
fail() {
  echo "FAIL: $1" >&2
  FAILED=1
}

WORK="$(mktemp -d "${TMPDIR:-/tmp}/semgreptest.XXXXXX")"
cleanup() { rm -rf "$WORK"; }
trap cleanup EXIT

FAKE_BIN="$WORK/bin"
mkdir -p "$FAKE_BIN"
cat >"$FAKE_BIN/semgrep" <<'EOF'
#!/usr/bin/env bash
printf '%s\n' "$*" >>"$FAKE_SEMGREP_LOG"
exit "${FAKE_SEMGREP_EXIT:-0}"
EOF
chmod +x "$FAKE_BIN/semgrep"

init_repo() {
  local dir="$1"
  git init -q "$dir"
  git -C "$dir" config user.email test@example.com
  git -C "$dir" config user.name "Test"
}

run_hook() {
  local dir="$1"
  local log="$2"
  local exit_code="${3:-0}"
  (
    cd "$dir"
    PATH="$FAKE_BIN:$PATH" \
      FAKE_SEMGREP_LOG="$log" \
      FAKE_SEMGREP_EXIT="$exit_code" \
      bash "$HOOK"
  )
}

# --- Case 1: No semgrep config -> skips without invoking semgrep ---
R1="$WORK/r1"
L1="$WORK/log1"
init_repo "$R1"
if ! run_hook "$R1" "$L1" >/dev/null 2>&1; then
  fail "no config: should have passed"
fi
if [ -f "$L1" ]; then
  fail "no config: should not have invoked semgrep"
fi

# --- Case 2: .semgrep.yml without Makefile/Bazel dedup -> runs semgrep ---
R2="$WORK/r2"
L2="$WORK/log2"
init_repo "$R2"
touch "$R2/.semgrep.yml"
if ! run_hook "$R2" "$L2" >/dev/null 2>&1; then
  fail "standalone .semgrep.yml: should have passed"
fi
if [ ! -f "$L2" ] || ! grep -q '^scan --config \.semgrep\.yml --error --quiet \.$' "$L2"; then
  fail "standalone .semgrep.yml: expected semgrep scan invocation"
fi

# --- Case 3: .semgrep/ directory passes .semgrep/ as --config ---
R3="$WORK/r3"
L3="$WORK/log3"
init_repo "$R3"
mkdir -p "$R3/.semgrep"
if ! run_hook "$R3" "$L3" >/dev/null 2>&1; then
  fail "standalone .semgrep/: should have passed"
fi
if [ ! -f "$L3" ] || ! grep -q '^scan --config \.semgrep/ --error --quiet \.$' "$L3"; then
  fail "standalone .semgrep/: expected --config .semgrep/"
fi

# --- Case 4: Makefile with check: mentioning semgrep -> skips ---
R4="$WORK/r4"
L4="$WORK/log4"
init_repo "$R4"
touch "$R4/.semgrep.yml"
cat >"$R4/Makefile" <<'EOF'
check:
	semgrep scan --config .semgrep.yml .
EOF
if ! run_hook "$R4" "$L4" >/dev/null 2>&1; then
  fail "makefile dedup: should have passed"
fi
if [ -f "$L4" ]; then
  fail "makefile dedup: should not have invoked semgrep"
fi

# --- Case 5: Bazel repo with semgrep_test target + Makefile calling bazel test -> skips ---
R5="$WORK/r5"
L5="$WORK/log5"
init_repo "$R5"
touch "$R5/.semgrep.yml"
touch "$R5/BUILD.bazel"
mkdir -p "$R5/tools/lint"
cat >"$R5/tools/lint/BUILD.bazel" <<'EOF'
sh_test(
    name = "semgrep_test",
    srcs = ["semgrep_test.sh"],
)
EOF
cat >"$R5/Makefile" <<'EOF'
check:
	bazel test //...
EOF
if ! run_hook "$R5" "$L5" >/dev/null 2>&1; then
  fail "bazel semgrep_test dedup: should have passed"
fi
if [ -f "$L5" ]; then
  fail "bazel semgrep_test dedup: should not have invoked semgrep"
fi

# --- Case 6: Bazel repo with MODULE.bazel and @multitool//tools/semgrep -> skips ---
R6="$WORK/r6"
L6="$WORK/log6"
init_repo "$R6"
touch "$R6/.semgrep.yaml"
touch "$R6/MODULE.bazel"
mkdir -p "$R6/tools"
cat >"$R6/tools/lint.bzl" <<'EOF'
SEMGREP = "@multitool//tools/semgrep"
EOF
if ! run_hook "$R6" "$L6" >/dev/null 2>&1; then
  fail "bazel multitool dedup: should have passed"
fi
if [ -f "$L6" ]; then
  fail "bazel multitool dedup: should not have invoked semgrep"
fi

# --- Case 7: Bazel repo with BUILD.bazel referencing .semgrep.yml -> skips ---
R7="$WORK/r7"
L7="$WORK/log7"
init_repo "$R7"
touch "$R7/.semgrep.yml"
cat >"$R7/BUILD.bazel" <<'EOF'
exports_files([".semgrep.yml"])
EOF
if ! run_hook "$R7" "$L7" >/dev/null 2>&1; then
  fail "bazel exports_files .semgrep.yml dedup: should have passed"
fi
if [ -f "$L7" ]; then
  fail "bazel exports_files .semgrep.yml dedup: should not have invoked semgrep"
fi

# --- Case 8: Bazel repo WITHOUT semgrep in Bazel files -> still runs semgrep ---
R8="$WORK/r8"
L8="$WORK/log8"
init_repo "$R8"
touch "$R8/.semgrep.yml"
cat >"$R8/BUILD.bazel" <<'EOF'
filegroup(
    name = "srcs",
    srcs = glob(["*.txt"]),
)
EOF
if ! run_hook "$R8" "$L8" >/dev/null 2>&1; then
  fail "bazel without semgrep target: should have passed"
fi
if [ ! -f "$L8" ]; then
  fail "bazel without semgrep target: should have invoked semgrep"
fi

# --- Case 9: Opt-out via hooks.semgrep false -> skips ---
R9="$WORK/r9"
L9="$WORK/log9"
init_repo "$R9"
touch "$R9/.semgrep.yml"
git -C "$R9" config hooks.semgrep false
if ! run_hook "$R9" "$L9" >/dev/null 2>&1; then
  fail "hooks.semgrep false: should have passed"
fi
if [ -f "$L9" ]; then
  fail "hooks.semgrep false: should not have invoked semgrep"
fi

# --- Case 10: Semgrep failure aborts push ---
R10="$WORK/r10"
L10="$WORK/log10"
init_repo "$R10"
touch "$R10/.semgrep.yml"
out10=""
if out10=$(run_hook "$R10" "$L10" 1 2>&1); then
  fail "semgrep failure: should have failed"
fi
echo "$out10" | grep -q "Push aborted" || fail "semgrep failure: expected 'Push aborted' message"

if [ "$FAILED" -ne 0 ]; then
  exit 1
fi

echo "OK: lint-semgrep.sh passed all test cases."
