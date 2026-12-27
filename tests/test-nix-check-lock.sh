#!/usr/bin/env bash
# Tests for bin/nix-check-lock.
set -euo pipefail

ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
# shellcheck source=bin/bash-test-lib.sh
source "$ROOT/bin/bash-test-lib.sh"

work=$(mktemp -d)
holder_pid=""
# shellcheck disable=SC2329
cleanup() {
    [ -n "$holder_pid" ] && kill "$holder_pid" 2>/dev/null || true
    rm -rf "$work"
}
trap cleanup EXIT

echo "=== nix-check-lock ==="

# 1. Non-existent lock file reports no lock.
out=$("$ROOT/bin/nix-check-lock" "$work/missing.lock")
assert_eq "0" "$(grep -q 'No active workspace lock' <<<"$out"; echo $?)" "reports missing lock cleanly"

# 2. Existing unlocked file reports NOT held.
lock="$work/test.lock"
: >"$lock"
out=$("$ROOT/bin/nix-check-lock" "$lock")
assert_eq "0" "$(grep -q 'NOT held' <<<"$out"; echo $?)" "reports unlocked file cleanly"

# 3. Actively flock-held file reports LOCKED.
if command -v flock >/dev/null 2>&1; then
    flock "$lock" sleep 30 &
    holder_pid=$!
    # Wait briefly until flock acquires the lock.
    for _ in $(seq 1 20); do
        flock -n "$lock" -c true 2>/dev/null || break
        sleep 0.05
    done
    out=$("$ROOT/bin/nix-check-lock" "$lock" "sleep 30")
    assert_eq "0" "$(grep -q 'LOCKED' <<<"$out"; echo $?)" "detects actively held flock"
fi

test_summary
