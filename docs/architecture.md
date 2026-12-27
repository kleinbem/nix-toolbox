# Architecture

High-level layout, interfaces, and invariants for `nix-toolbox`.

## System Overview

```mermaid
flowchart LR
  Caller["CLI / CI Workflow / Justfile"] --> Tools["bin/nix-* (one executable per check)"]
  Tools --> Nix["nix / git / jq / coreutils"]
  Tests["tests/test-*.sh"] --> Lib["bin/bash-test-lib.sh"]
  Tests --> Tools
```

## Layout & Key Entry Points

| Path | Role | Key Entry Points |
|---|---|---|
| `bin/nix-*` | Standalone, target-parameterized Nix workflow checks (`nix-audit-deps`, `nix-audit-locks`, `nix-check-lock`, `nix-check-nixpkgs-pr`, `nix-check-versions`, `nix-check-workarounds`, `nix-verify-devshells`). | `bin/nix-check-workarounds`, `bin/nix-check-nixpkgs-pr`, `bin/nix-verify-devshells` |
| `bin/bash-test-lib.sh` | Sourced bash test assertion library (no shebang, not executable) used by script test suites. | `bin/bash-test-lib.sh` |
| `tests/` | Hermetic bash unit/integration tests covering all 7 `bin/nix-*` scripts against scratch repositories and stubbed `nix` fixtures. | `tests/test-nix-check-workarounds.sh`, `tests/test-nix-check-nixpkgs-pr.sh`, `tests/test-nix-audit-deps.sh`, `tests/test-nix-audit-locks.sh`, `tests/test-nix-check-lock.sh`, `tests/test-nix-check-versions.sh`, `tests/test-nix-verify-devshells.sh` |
| `.github/workflows/` | `ci.yaml` (ShellCheck + bash tests) and `fleet-lint.yaml` (`kleinbem/actions` lint gate). | `.github/workflows/ci.yaml`, `.github/workflows/fleet-lint.yaml` |

## Invariants

1. **Explicit target arguments:** Every script accepts a target directory or flake ref (defaulting to `.`) and never assumes sibling directory layouts or fleet-specific repo names.
2. **Introspection over hardcoded lists:** Scripts like `bin/nix-verify-devshells` enumerate flake outputs dynamically via `nix eval --apply builtins.attrNames`.
3. **Minimal portable dependencies:** Scripts depend only on `nix`, `jq`, `git`, and coreutils — never devshell-only packages.
4. **Anchored token parsing:** Regex extractions isolate tokens before matching rather than running greedy `.*` across whole lines.
