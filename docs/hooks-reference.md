# Hooks Reference

This document provides detailed descriptions of every hook's behavior,
conditions, and configuration options in shared-githooks.

## Overview

| Hook Type     | Scripts | Execution                      |
| ------------- | ------- | ------------------------------ |
| pre-commit    | 10      | Parallel (`checks/` directory) |
| pre-push      | 5       | Parallel (`checks/` directory) |
| commit-msg    | 3       | Parallel (`checks/` directory) |
| post-checkout | 1       | Sequential (top-level)         |

All hook scripts start with `set -euo pipefail` and silently skip when
dependencies are missing.

---

## Pre-commit Hooks

Fast staged-file and lightweight checks that run before a commit. Located in
`.githooks/pre-commit/checks/` and executed **in parallel**.

### check-large-files.sh — Large File Detection

Checks whether staged files exceed a size threshold.

**Default limit:** 1 MB (1048576 bytes)

**Configuration:**

```bash
git config hooks.maxfilesize <bytes>
```

**Behavior:**

- Checks the size of all staged files (Added/Changed/Modified)
- Displays filename and size when threshold is exceeded, and aborts the commit
- Always runs (no skip conditions)

---

### check-whitespace.sh — Whitespace Error Detection

Detects trailing whitespace, space-before-tab, and other whitespace errors.

**Behavior:**

- Uses `git diff-index --check --cached` to inspect staged changes
- Excludes files handled by language-specific formatters
- Excludes files marked `binary`, `-text`, or `eol=crlf` in `.gitattributes`

**Excluded file extensions:**

- `.go` — handled by gofmt
- `.py` — handled by black/autopep8, etc.
- `.proto` — handled by clang-format
- `.bzl`, `BUILD`, `BUILD.bazel`, `WORKSPACE` — handled by buildifier

**Per-file exclusion via `.gitattributes`:**

To skip whitespace checks for files that legitimately need preserved line
endings or trailing whitespace (HTTP fixtures, golden test data, Windows
batch scripts, etc.), mark them in `.gitattributes`:

```gitattributes
# HTTP request/response fixtures need CRLF line endings
*.http        text eol=crlf
testdata/**   text eol=crlf

# Binary blobs are not text-checked at all
*.png         binary
*.bin         -text
```

Any file matching `binary`, `-text`, or `eol=crlf` is skipped by this hook.

---

### check-i18n-sync.sh — i18n Documentation Sync

Ensures that when a multilingual documentation file is staged, all its
language variants are staged together.

**Opt-in:** This hook is disabled by default.

```bash
git config hooks.i18nsync true
```

**Language discovery:**

- Languages are auto-discovered from tracked `README.<lang>.md` files
- If no `README.<lang>.md` files exist, the hook does nothing

**Tracked file groups:**

- `README.md` ↔ `README.<lang>.md` (all variants must be staged together)
- `docs/*.md` ↔ `docs/<lang>/*.md` (only enforced when translation counterparts exist)

**Skip conditions:**

- `hooks.i18nsync` is not set to `true` (default)
- No `README.<lang>.md` files tracked in the repository
- A `docs/` file has no translation counterparts

---

### check-non-ascii.sh — Non-ASCII Filename Detection

Checks whether newly added files contain non-ASCII characters in their names.
This is a cross-platform compatibility check.

**To disable:**

```bash
git config hooks.allownonascii true
```

---

### lint-shell.sh — Shell Script Lint

Runs `shellcheck` on staged `.sh` files.

**Activation conditions:**

- `shellcheck` is installed
- Staged `.sh` files exist (Added/Changed/Modified)

**Skip conditions:**

- `shellcheck` is not installed (prints warning)
- No staged `.sh` files
- Makefile `check` target already runs `shellcheck` (deduplication)

---

### lint-org.sh — Org-mode Lint

Runs `org-lint` on staged `.org` files.

**Activation conditions:**

- `org-lint` is installed
- Staged `.org` files exist (Added/Changed/Modified)

**Skip conditions:**

- `org-lint` is not installed (silently skipped)
- No staged `.org` files

---

### lint-gitleaks.sh — Secret Scanning

Scans the staged changes for secrets (API keys, tokens, private keys) with
`gitleaks git --pre-commit --staged --redact`. Only lines being committed are
scanned, so it is fast and never re-flags old history. gitleaks loads the
repo's `.gitleaks.toml` and `.gitleaksignore` automatically.

**Enabled by default.** Disable with:

```bash
git config hooks.gitleaks false
```

**Activation conditions:**

- `gitleaks` is installed

**Skip conditions:**

- `gitleaks` is not installed (prints warning)
- `hooks.gitleaks` is set to `false`

**No Makefile deduplication:** a `make check` target that runs gitleaks scans
committed history and cannot see staged content, so this hook runs even when
the Makefile mentions gitleaks.

**False positives:** add the finding's fingerprint
(`<commit>:<path>:<rule>:<line>`, or `<path>:<rule>:<line>` for staged
changes) to `.gitleaksignore`. Never ignore a real credential; rotate it.

---

### check-workflow-actions.sh — Outdated GitHub Actions Detection

Rejects staged `.github/workflows/*.yml`/`*.yaml` files that pin known
actions below a hardcoded minimum major version, or that pin
`golangci-lint v1` via the `golangci/golangci-lint-action` `version:` input.
Freshly generated workflows often default to outdated tags (`@v3`,
`version: v1.x`); this hook catches them at commit time.

**Enabled by default.** Disable with:

```bash
git config hooks.checkactions false
```

**Activation conditions:**

- At least one staged file matches `.github/workflows/*.{yml,yaml}`

**Skip conditions:**

- No staged workflow files
- `hooks.checkactions` is set to `false`
- The `uses:` reference is SHA-pinned (`@abc123...`) or branch-pinned (`@main`)
- The action is not in the minimum-version table (unknown actions are ignored)

**Minimum major versions enforced:**

| Action                          | Minimum |
| ------------------------------- | ------- |
| `actions/checkout`              | v4      |
| `actions/setup-go`              | v5      |
| `actions/setup-node`            | v4      |
| `actions/setup-python`          | v5      |
| `actions/setup-java`            | v4      |
| `actions/setup-dotnet`          | v4      |
| `actions/cache`                 | v4      |
| `actions/upload-artifact`       | v4      |
| `actions/download-artifact`     | v4      |
| `actions/configure-pages`       | v5      |
| `actions/deploy-pages`          | v4      |
| `actions/upload-pages-artifact` | v3      |
| `golangci/golangci-lint-action` | v6      |
| `docker/build-push-action`      | v6      |
| `docker/login-action`           | v3      |
| `docker/setup-buildx-action`    | v3      |
| `docker/setup-qemu-action`      | v3      |
| `docker/metadata-action`        | v5      |
| `codecov/codecov-action`        | v4      |
| `softprops/action-gh-release`   | v2      |
| `github/codeql-action`          | v3      |

**golangci-lint binary version:** Inside a `golangci/golangci-lint-action`
step, the `version:` input must resolve to v2 or higher. Pinning v1.x is
rejected because golangci-lint v2 introduced breaking config changes.

To bump the minimum versions, edit `MIN_MAJOR` in `check-workflow-actions.sh`.

---

### check-git-config.sh — Local Git Config Secret Detection

Scans local Git config (`git config --local --list -z`, plus
`git config --worktree --list -z` when `extensions.worktreeConfig` is `true`)
for sensitive information that secret scanners inspecting only staged files or
commit history will miss.

**Enabled by default.** Disable with:

```bash
git config hooks.checkgitconfig false
```

**What is flagged:**

- **Embedded URL credentials** (`https?://[^/@]+@`) in `remote.*.url`,
  `remote.*.pushurl`, `http.proxy`, `remote.*.proxy`, and
  `url.<base>.(push)?insteadOf` (SSH/SCP URLs such as `git@...` and `ssh://...`
  are ignored)
- **Authorization headers** (`Authorization:` and `Proxy-Authorization:`,
  case-insensitive) in `http.extraheader` and `http.*.extraheader`
- **Common secret/token patterns** across local config values (`gh[pousr]_`,
  `github_pat_`, `AKIA`/`ASIA`, `glpat-`, `xox[baprs]-`, `sk-...`, and PEM
  private key headers; token prefixes are anchored on non-word/non-hyphen
  boundaries and Git ref/refspec keys `branch.*.merge`, `remote.*.fetch`, and
  `remote.*.push` are skipped to avoid false positives on branch names)

**Safe output:** Config values are never printed, and any `https?://[^/@]+@`
userinfo inside reported config key subsections is redacted (`https://***@`).

---

### check-envrc.sh — direnv Secret Separation Policy

Enforces a three-tier `direnv` setup where `.envrc`, `.envrc.local`, and
`.envrc.user` remain secret-free (safe for AI agents to read) while actual
secrets live only in `.envrc.secrets` (gitignored and never committed).

**Enabled by default.** Disable with:

```bash
git config hooks.checkenvrc false
```

**What is checked:**

- **Never staged:** Rejects any commit that stages `.envrc.secrets`
- **Gitignored:** Fails if `.envrc.secrets` exists in the repository and is not
  gitignored (or is tracked)
- **Secret-free `.envrc`, `.envrc.local`, and `.envrc.user`:** Scans both
  tracked and untracked/gitignored files for embedded URL credentials
  (`https?://[^/@]+@`), common secret/token patterns, and literal assignments to
  sensitive variable names (`*_SECRET`, `*_TOKEN`, `*_PASSWORD`, `*_API_KEY`,
  etc.). Dynamic lookups such as `$(op read ...)` or `$(gh auth token)`,
  variable expansions (`${VAR}`), and empty values are allowed.

**Safe output:** Secret values are never printed—only the file path, line
number, and reason or variable name.

---

## Pre-push Hooks

Slower whole-repo build, test, and lint gates that run before pushing. Located
in `.githooks/pre-push/checks/` and executed **in parallel**.

### check.sh — Makefile-based Checks

Runs `make -j check` if the project's Makefile has a `check` target.

**Activation conditions:**

- `Makefile` exists in the project root
- `check:` target is defined in the Makefile

**Skip conditions:**

- No `Makefile` present
- No `check:` target defined

**Command:** `make -j check` (parallel build)

---

### lint-go.sh — Go Lint

Runs `golangci-lint` on Go projects.

**Activation conditions:**

- `.golangci.yml` exists in the project root
- `golangci-lint` is installed

**Skip conditions:**

- No `.golangci.yml` present
- `golangci-lint` is not installed (prints warning)
- Makefile `check` target already runs `golangci-lint` (deduplication)

**Note:** Unsets the `GOPACKAGESDRIVER` environment variable to ensure a clean
execution environment.

---

### lint-python.sh — Python Lint

Runs `ruff check` and `ruff format --check` on Python projects.

**Activation conditions:**

- `ruff.toml`, `.ruff.toml`, or a `[tool.ruff]` section in `pyproject.toml` exists
- `ruff` is installed

**Skip conditions:**

- No ruff configuration file present
- `ruff` is not installed (prints warning)
- Makefile `check` target already runs `ruff` (deduplication)
- Bazel project manages ruff via `@multitool//tools/ruff`

---

### lint-semgrep.sh — Semgrep Static Analysis

Runs `semgrep scan` on projects with Semgrep configuration.

**Enabled by default.** Disable with:

```bash
git config hooks.semgrep false
```

**Activation conditions:**

- `.semgrep.yml`, `.semgrep.yaml`, or `.semgrep/` directory exists
- `semgrep` is installed

**Skip conditions:**

- `hooks.semgrep` is set to `false`
- No Semgrep configuration file/directory present
- `semgrep` is not installed (prints warning)
- Makefile `check` target already runs `semgrep` (deduplication)
- Bazel project already manages semgrep in `BUILD`/`BUILD.bazel`/`*.bzl`/`MODULE.bazel`/`WORKSPACE` (e.g., `semgrep_test`, `@multitool//tools/semgrep`, or referencing `.semgrep.yml`)

---

### test-bazel.sh — Bazel Tests

Runs tests affected by changes in Bazel projects.

**Activation conditions:**

- `BUILD` or `BUILD.bazel` exists in the project root
- `bazel` is installed

**Skip conditions:**

- No `BUILD`/`BUILD.bazel` present
- `bazel` is not installed (prints warning)
- Makefile `check` target already runs `bazel test` (deduplication)

**Smart test selection:**

- If `bazel-affected-tests` binary is available, only affected tests are run
- Otherwise, falls back to `bazel test //...:all`

**Format test special handling:**

- When `//tools/format:` tests fail, automatically runs
  `bazel run //:format` to reformat code, then aborts the push
- Developers can review the reformatted code, commit, and push again

**Platform limitation:**

- On macOS (Darwin), non-format tests are skipped

---

## Commit-msg Hooks

Hooks that validate commit message quality and policies. Located in
`.githooks/commit-msg/checks/` and executed **in parallel**.

### check-subject-length.sh — Subject Line Length Limit

Enforces that the first line (subject) of the commit message does not exceed
72 characters.

**Rule:** Subject line <= 72 characters

---

### check-co-authored-by.sh — Co-Authored-By Rejection

Rejects commits containing a `Co-Authored-By:` line in the message.

**Pattern:** `^Co-Authored-By:`

---

### check-generated-comment.sh — AI-generated Marker Rejection

Rejects commits containing the `Generated with ` string in the message.
This encourages removal of markers auto-added by AI tools.

**Pattern:** `Generated with `

## Post-checkout Hooks

Hooks that run on `git checkout` and after `git worktree add`. Located at the
top level of `.githooks/post-checkout/` and executed **sequentially**.

### seed-worktree.sh — Worktree File Seeding

Seeds untracked/gitignored personal files (`.env`, `.bazelrc.user`, …) into a
newly created linked worktree, by copying or symlinking them from the main
working tree. Driven by a manifest so it only seeds what you list, instead of
blindly sweeping in every gitignored file (build outputs, caches, secrets, and
the like).

**Default size cap:** 1 MB (1048576 bytes)

**Configuration:**

```bash
git config hooks.worktreeseedmaxsize <bytes>
```

**When it acts:** only on a fresh checkout into a new _linked_ worktree. The
hook receives `$1=old-HEAD $2=new-HEAD $3=flag` and runs only when:

- `$3` == `1` (a branch checkout, not a file checkout), **and**
- `$1` is the null OID (a fresh checkout, not an in-place branch switch), **and**
- `git rev-parse --absolute-git-dir` != the resolved `--git-common-dir` (a
  linked worktree, which also rules out a fresh clone of the main tree), **and**
- `git rev-parse --show-superproject-working-tree` is empty (not a submodule).

**Manifest format** — one entry per line, `mode` then a path or glob; blank
lines and `#` comments are ignored:

```
# mode  path-or-glob
copy    .env
link    .bazelrc.user
copy    config/*.local.yaml
```

- `copy` — an independent seed per worktree (e.g. `.env`, where each worktree
  may want different values).
- `link` — a symlink back to the main tree's file, so all worktrees share one
  source of truth (e.g. `.bazelrc.user`).

**Manifest locations** (both are layered; the personal one wins on conflicts):

- `<main-tree>/.git/worktree-seed` — personal, untracked (preferred).
- `<main-tree>/.worktree-seed` — committed team-wide baseline.

**Behavior:**

- Seeds only entries that exist in the main tree and are absent in the new
  worktree (idempotent, never clobbers)
- Globs are expanded relative to the main tree
- Skips symlinked sources, directories, and files over the size cap
- The main working tree is resolved from the first entry of
  `git worktree list --porcelain`

**Caveats:**

- Rides on the hook being active; CI and other non-hook checkouts get nothing
  (fine — CI doesn't create worktrees)
- `git worktree add --no-checkout` does not fire `post-checkout`
