#!/usr/bin/env bash
# Hermetic tests for bin/nix-audit-deps using a stub nix binary.
set -euo pipefail

ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
# shellcheck source=bin/bash-test-lib.sh
source "$ROOT/bin/bash-test-lib.sh"

work=$(mktemp -d)
trap 'rm -rf "$work"' EXIT

stubs="$work/stubs"
mkdir -p "$stubs" "$work/repo"
cat >"$stubs/nix" <<'SH'
#!/usr/bin/env bash
ref="$3"
case "$ref" in
    *rev_old*#openssl.version) printf '3.2.1' ;;
    *rev_minor*#openssl.version) printf '3.3.0' ;;
    *rev_major*#openssl.version) printf '4.0.0' ;;
    *rev_old*#curl.version|*rev_minor*#curl.version|*rev_major*#curl.version) printf '8.10.0' ;;
    *) exit 1 ;;
esac
SH
chmod +x "$stubs/nix"

write_lock() {
    printf '{"nodes":{"nixpkgs":{"locked":{"rev":"%s"}}}}\n' "$2" >"$1"
}

echo "=== nix-audit-deps ==="

# 1. Missing old lock exits 2.
rc=0
PATH="$stubs:$PATH" WATCH_PACKAGES="openssl curl" "$ROOT/bin/nix-audit-deps" "$work/repo" "$work/no.lock" >/dev/null 2>&1 || rc=$?
assert_eq "2" "$rc" "exits 2 when old lock file is missing"

# 2. Missing flake.lock exits 1.
rc=0
PATH="$stubs:$PATH" WATCH_PACKAGES="openssl curl" "$ROOT/bin/nix-audit-deps" "$work/repo" >/dev/null 2>&1 || rc=$?
assert_eq "1" "$rc" "exits 1 when repo flake.lock is missing"

# 3. Single lock reports current versions and exits 0.
write_lock "$work/repo/flake.lock" "rev_minor"
out=$(PATH="$stubs:$PATH" WATCH_PACKAGES="openssl curl" "$ROOT/bin/nix-audit-deps" "$work/repo")
assert_eq "0" "$(grep -q 'openssl: 3.3.0' <<<"$out"; echo $?)" "reports current package version"

# 4. Minor bump between locks exits 0.
write_lock "$work/old.lock" "rev_old"
rc=0
PATH="$stubs:$PATH" WATCH_PACKAGES="openssl curl" "$ROOT/bin/nix-audit-deps" "$work/repo" "$work/old.lock" >/dev/null 2>&1 || rc=$?
assert_eq "0" "$rc" "minor version bump exits 0"

# 5. Major bump between locks exits 1 and flags package.
write_lock "$work/repo/flake.lock" "rev_major"
rc=0
out=$(PATH="$stubs:$PATH" WATCH_PACKAGES="openssl curl" "$ROOT/bin/nix-audit-deps" "$work/repo" "$work/old.lock" 2>&1) || rc=$?
assert_eq "1" "$rc" "major version bump exits 1"
assert_eq "0" "$(grep -q 'openssl: major version bump' <<<"$out"; echo $?)" "flags major bump package"

test_summary
