#!/usr/bin/env bash
# Hermetic tests for bin/nix-audit-locks using a stub nix binary and scratch git repos.
set -euo pipefail

ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
# shellcheck source=bin/bash-test-lib.sh
source "$ROOT/bin/bash-test-lib.sh"

work=$(mktemp -d)
trap 'rm -rf "$work"' EXIT

make_repo() {
    local dir="$1"
    mkdir -p "$dir"
    git -C "$dir" init -q
    git -C "$dir" config user.name "Test"
    git -C "$dir" config user.email "test@example.invalid"
    echo "x" >"$dir/f"
    git -C "$dir" add f
    git -C "$dir" commit -qm "init"
    git -C "$dir" rev-parse HEAD
}

rev_a=$(make_repo "$work/repo-a")
rev_b=$(make_repo "$work/repo-b")
mkdir -p "$work/not-git" "$work/flake"

stubs="$work/stubs"
mkdir -p "$stubs"
cat >"$stubs/nix" <<EOF
#!/usr/bin/env bash
cat <<JSON
{
  "locks": {
    "root": "root",
    "nodes": {
      "root": {
        "inputs": {
          "repo-a": "node-a",
          "wrapper": "wrapper",
          "repo-b": ["wrapper", "inner-b"]
        }
      },
      "wrapper": {
        "inputs": {
          "inner-b": "node-b"
        }
      },
      "node-a": { "locked": { "rev": "$rev_a" } },
      "node-b": { "locked": { "rev": "\${STUB_REV_B:-$rev_b}" } }
    }
  }
}
JSON
EOF
chmod +x "$stubs/nix"

echo "=== nix-audit-locks ==="

# 1. Missing args exits 1.
rc=0
"$ROOT/bin/nix-audit-locks" "$work/flake" >/dev/null 2>&1 || rc=$?
assert_eq "1" "$rc" "exits 1 when fewer than 2 arguments"

# 2. All inputs in sync (including follows-array resolution) exits 0.
rc=0
out=$(PATH="$stubs:$PATH" "$ROOT/bin/nix-audit-locks" "$work/flake" "$work/repo-a" "$work/repo-b" "$work/not-git") || rc=$?
assert_eq "0" "$rc" "exits 0 when all git repos match flake.lock (including follows)"
assert_eq "0" "$(grep -q 'in sync' <<<"$out"; echo $?)" "reports in-sync repos"
assert_eq "0" "$(grep -q 'not a git repo' <<<"$out"; echo $?)" "skips non-git directories cleanly"

# 3. Drifted rev exits 1 and reports DRIFT.
rc=0
out=$(PATH="$stubs:$PATH" STUB_REV_B="0000000000000000000000000000000000000000" "$ROOT/bin/nix-audit-locks" "$work/flake" "$work/repo-a" "$work/repo-b") || rc=$?
assert_eq "1" "$rc" "exits 1 when a repo drifts from flake.lock"
assert_eq "0" "$(grep -q 'DRIFT' <<<"$out"; echo $?)" "reports DRIFT clearly"

test_summary
