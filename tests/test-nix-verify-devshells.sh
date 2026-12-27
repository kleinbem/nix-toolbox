#!/usr/bin/env bash
# Hermetic tests for bin/nix-verify-devshells using a stub nix binary.
set -euo pipefail

ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
# shellcheck source=bin/bash-test-lib.sh
source "$ROOT/bin/bash-test-lib.sh"

work=$(mktemp -d)
trap 'rm -rf "$work"' EXIT

stubs="$work/stubs"
mkdir -p "$stubs"
cat >"$stubs/nix" <<'SH'
#!/usr/bin/env bash
case "$1" in
    eval)
        if [[ "$*" == *"builtins.currentSystem"* ]]; then
            printf 'x86_64-linux'
        elif [[ "$*" == *"o ? devShells"* ]]; then
            if [ "${STUB_MODE:-ok}" = "eval-fail" ]; then
                echo "error: syntax error in flake.nix" >&2
                exit 1
            elif [ "${STUB_MODE:-ok}" = "empty" ]; then
                printf 'false'
            else
                printf 'true'
            fi
        elif [[ "$*" == *"builtins.attrNames"* ]]; then
            printf '["default","ci"]'
        fi
        ;;
    build)
        if [ "${STUB_MODE:-ok}" = "build-fail" ] && [[ "$2" == *".ci" ]]; then
            echo "error: broken dependency in ci shell" >&2
            exit 1
        fi
        exit 0
        ;;
esac
SH
chmod +x "$stubs/nix"

echo "=== nix-verify-devshells ==="

rc=0
out=$(PATH="$stubs:$PATH" STUB_MODE=ok "$ROOT/bin/nix-verify-devshells" .) || rc=$?
assert_eq "0" "$rc" "exits 0 when all devShells build"
assert_eq "0" "$(grep -q 'default' <<<"$out" && grep -q 'ci' <<<"$out"; echo $?)" "reports each verified shell"

rc=0
out=$(PATH="$stubs:$PATH" STUB_MODE=build-fail "$ROOT/bin/nix-verify-devshells" .) || rc=$?
assert_eq "1" "$rc" "exits 1 when a devShell build fails"
assert_eq "0" "$(grep -q 'FAILED' <<<"$out" && grep -q 'broken dependency' <<<"$out"; echo $?)" "reports failing shell and error line"

rc=0
out=$(PATH="$stubs:$PATH" STUB_MODE=empty "$ROOT/bin/nix-verify-devshells" .) || rc=$?
assert_eq "0" "$rc" "exits 0 when flake defines no devShells for system"

rc=0
PATH="$stubs:$PATH" STUB_MODE=eval-fail "$ROOT/bin/nix-verify-devshells" . >/dev/null 2>&1 || rc=$?
assert_eq "1" "$rc" "exits 1 on flake evaluation failure"

test_summary
