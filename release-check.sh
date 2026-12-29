#!/usr/bin/env bash
# Release gate for atlas-one. Read-only.
#
# Human mode (no flags / --dry-run): prints OK/FAIL per check, exits 1 on any
#   failure.
# Contract mode (--json): emits a repo_release_check.v1 object on stdout and
#   exits 0 (the `status` field carries the verdict). `mq-agent release-check`
#   runs this file when it exists and takes its status as the verdict;
#   without it, a model planned the check and ran pytest in a repo whose tests
#   are Java.
# --dry-run is accepted for contract compatibility; every check is local.
#
# Mirrors the CI workflows check-prompts.yml and java.yml. Two differences:
# - Java compiles into a temporary directory, not out/, so the gate writes
#   nothing into the worktree.
# - The prompt-index step is CI-only: generate-prompt-index.sh rewrites
#   docs/PROMPT_INDEX.md in place.
# scripts/release-check.sh is the interactive pre-tag checklist (git state,
# mqlaunch doctor, gitleaks, manual steps); it is not this contract.
set -uo pipefail

ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
cd "$ROOT" || exit 1

DRY_RUN=0
JSON=0
for arg in "$@"; do
  case "$arg" in
    --dry-run) DRY_RUN=1 ;;
    --json) JSON=1 ;;
    *) echo "usage: ./release-check.sh [--dry-run] [--json]" >&2; exit 2 ;;
  esac
done
: "$DRY_RUN"

VERSION="$(tr -d '[:space:]' < VERSION)"
BLOCKERS=()
say()  { [[ "$JSON" -eq 1 ]] || echo "$1"; }
ok()   { [[ "$JSON" -eq 1 ]] || echo "OK:   $1"; }
fail() { BLOCKERS+=("$1"); [[ "$JSON" -eq 1 ]] || echo "FAIL: $1" >&2; }

# run LABEL CMD... — on failure, record a blocker and (human mode) show output.
run() {
  local label="$1"; shift
  local out
  if out="$("$@" 2>&1)"; then
    ok "$label"
  else
    fail "$label"
    [[ "$JSON" -eq 1 ]] || printf '%s\n' "$out" >&2
  fi
}

CLASSES="$(mktemp -d)"
trap 'rm -rf "$CLASSES"' EXIT

say "=== atlas-one release-check v${VERSION} ==="

say ""
say "--- Prompts and docs (check-prompts.yml) ---"
run "check-atlas-canvas.sh" bash scripts/check-atlas-canvas.sh
run "check-prompts.sh" bash scripts/check-prompts.sh
run "check-docs.sh" bash scripts/check-docs.sh

say ""
say "--- Java (java.yml) ---"
if run_out="$(javac -d "$CLASSES" src/*.java tests/*.java 2>&1)"; then
  ok "javac src/ tests/"
  run "CoreRunHandlerTest" java -cp "$CLASSES" CoreRunHandlerTest
  run "AgentEndpointsTest" java -cp "$CLASSES" AgentEndpointsTest
  run "CoreContractTest" java -cp "$CLASSES" CoreContractTest
else
  fail "javac src/ tests/"
  [[ "$JSON" -eq 1 ]] || printf '%s\n' "$run_out" >&2
fi

say ""
say "--- Version sync ---"
if grep -q "^## \[${VERSION}\]" CHANGELOG.md; then
  ok "CHANGELOG.md has a [${VERSION}] section"
else
  fail "CHANGELOG.md has no [${VERSION}] section"
fi
if grep -q "v${VERSION}" README.md; then
  ok "README.md mentions v${VERSION}"
else
  fail "README.md does not mention v${VERSION}"
fi
CONTRACT_VERSION="$(python3 -c 'import json;print(json.load(open(".mq/repo-contract.json"))["version"])' 2>/dev/null)"
if [[ "$CONTRACT_VERSION" == "$VERSION" ]]; then
  ok ".mq/repo-contract.json version matches VERSION"
else
  fail ".mq/repo-contract.json version '${CONTRACT_VERSION}' != VERSION '${VERSION}'"
fi

if [[ "$JSON" -eq 1 ]]; then
  status=READY
  [[ "${#BLOCKERS[@]}" -gt 0 ]] && status=BLOCKED
  python3 - "$status" "$VERSION" ${BLOCKERS[@]+"${BLOCKERS[@]}"} <<'PY'
import json
import sys

status, version, *blockers = sys.argv[1:]
print(json.dumps({
    "schema": "repo_release_check.v1",
    "repo": "atlas-one",
    "status": status,
    "blockers": blockers,
    "warnings": [],
    "evidence": {"version": version},
}))
PY
  exit 0
fi

say ""
if [[ "${#BLOCKERS[@]}" -eq 0 ]]; then
  echo "=== All checks passed — ready to release v${VERSION} ==="
else
  echo "=== ${#BLOCKERS[@]} check(s) failed — fix before releasing ===" >&2
  exit 1
fi
