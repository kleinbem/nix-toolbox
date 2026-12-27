#!/usr/bin/env bash
# Tests for bin/nix-check-versions.
set -euo pipefail

ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
# shellcheck source=bin/bash-test-lib.sh
source "$ROOT/bin/bash-test-lib.sh"

work=$(mktemp -d)
trap 'rm -rf "$work"' EXIT

echo "=== nix-check-versions ==="

# 1. Missing directory fails with exit 2.
rc=0
"$ROOT/bin/nix-check-versions" "$work/does-not-exist" >/dev/null 2>&1 || rc=$?
assert_eq "2" "$rc" "exits 2 on non-existent directory"

# 2. Consistent pins across files pass, and plain `version = "..."` is ignored.
mkdir -p "$work/ok"
cat >"$work/ok/a.nix" <<'NIX'
{
  version = "1.0.0";
  python3Version = "3.13.2";
}
NIX
cat >"$work/ok/b.nix" <<'NIX'
{
  version = "2.5.0";
  python3Version = "3.13.2";
}
NIX
rc=0
"$ROOT/bin/nix-check-versions" "$work/ok" >/dev/null 2>&1 || rc=$?
assert_eq "0" "$rc" "passes when named pins match across files"

# 3. Drift on a named pin fails with exit 1 and reports both versions.
mkdir -p "$work/drift"
cat >"$work/drift/a.nix" <<'NIX'
{ platformToolsVersion = "35.0.1"; }
NIX
cat >"$work/drift/b.nix" <<'NIX'
{ platformToolsVersion = "35.0.2"; }
NIX
rc=0
out=$("$ROOT/bin/nix-check-versions" "$work/drift" 2>&1) || rc=$?
assert_eq "1" "$rc" "fails with exit 1 on version drift"
assert_eq "0" "$(grep -q 'platformTools' <<<"$out"; echo $?)" "reports drifting package name"
assert_eq "0" "$(grep -q '35.0.1' <<<"$out" && grep -q '35.0.2' <<<"$out"; echo $?)" "reports both pinned versions"

test_summary
