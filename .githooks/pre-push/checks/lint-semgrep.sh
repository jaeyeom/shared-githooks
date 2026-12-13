#!/usr/bin/env bash
# Pre-push: run semgrep scan on projects with semgrep configuration.
# Disable with: git config hooks.semgrep false
# Skips if no semgrep config found (.semgrep.yml, .semgrep.yaml, or .semgrep/ directory).
# Skips if the Makefile check target already runs semgrep.
# Skips if a Bazel project already manages semgrep (e.g. semgrep_test or @multitool//tools/semgrep).
# Skips if semgrep is not installed.

set -euo pipefail

enabled=$(git config --type=bool hooks.semgrep 2>/dev/null || echo "true")
if [ "$enabled" != "true" ]; then
  exit 0
fi

config=""
if [ -f .semgrep.yml ]; then
  config=".semgrep.yml"
elif [ -f .semgrep.yaml ]; then
  config=".semgrep.yaml"
elif [ -d .semgrep ]; then
  config=".semgrep/"
else
  exit 0
fi

if [ -f Makefile ] \
  && grep -q '^check:' Makefile 2>/dev/null \
  && grep -q 'semgrep' Makefile 2>/dev/null; then
  echo "Skipping standalone semgrep scan: Makefile has check target and mentions semgrep"
  exit 0
fi

if { [ -f BUILD ] || [ -f BUILD.bazel ] || [ -f MODULE.bazel ] || [ -f WORKSPACE ] || [ -f WORKSPACE.bazel ]; } \
  && grep -rqE \
    '@multitool//tools/semgrep|semgrep_(test|lint|scan|check)|rules_semgrep|name[[:space:]]*=[[:space:]]*["'\''][^"'\'']*semgrep[^"'\'']*["'\'']|\.semgrep(\.ya?ml|/)?' \
    --exclude-dir='.git' --exclude-dir='bazel-*' --exclude-dir='node_modules' \
    --include='BUILD' --include='BUILD.bazel' \
    --include='*.bzl' --include='MODULE.bazel' \
    --include='WORKSPACE' --include='WORKSPACE.bazel' \
    . 2>/dev/null; then
  echo "Skipping standalone semgrep scan: Bazel project manages semgrep"
  exit 0
fi

if ! command -v semgrep &>/dev/null; then
  echo "Warning: semgrep not found, skipping semgrep scan" >&2
  exit 0
fi

echo "Running semgrep scan..."
if ! semgrep scan --config "$config" --error --quiet .; then
  echo >&2 "Semgrep scan found issues. Push aborted."
  exit 1
fi
