# Shard Report: `env-toolchain`

## Summary

Installed and pinned MoonBit 1.0 RC1 (`linux-aarch64`), fetched MoonBit 1.0 RC docs via `scrapling` and cloned all 3 vendor repositories into `tools/vendor/`, empirically verified all Section 23 "Facts to confirm" against the live compiler and core sources, broadcast `@all TOOLCHAIN_READY` (board #12), built and verified `libs/toolchain` (`hoskinson/agentic_toolchain` + Python & `.mbtx` host runners), proved the M0 3-run reproducibility acceptance gate on both single-package and multi-package modules, and authored the repository `README.md`.

## Artifacts Delivered

| Artifact | Path | Digest / Pin |
|---|---|---|
| MoonBit 1.0 RC1 toolchain | `~/.moon` | `moon 0.1.20261126 (ccd306a)`, `moonc v1.0.0-rc1+3c0520448`, `core 1.0.0-rc1+3c0520448`, `moonbitlang/x@0.5.9` |
| Canonical toolchain lock | `~/moonbit-agentic-platform/toolchain.lock` | `tc:sha256:4c7b95c28c3b9dfe5e652470d93a2200485d2b70b56f278c61e6af34ea66fdeb` |
| Verified toolchain facts (incl. all Sec 23 items) | `~/moonbit-agentic-platform/docs/TOOLCHAIN-FACTS.md` | Verified live + primary docs |
| Vendor repo: `tree-sitter-moonbit` | `~/moonbit-agentic-platform/tools/vendor/tree-sitter-moonbit` | `dd8c9ebab659cf5cd039342704e42aca88b2b34a` |
| Vendor repo: `parser` | `~/moonbit-agentic-platform/tools/vendor/parser` | `d7972eacc35bf9fa6eeaa0d0135096b17227270a` |
| Vendor repo: `moonbit-agent-guide` | `~/moonbit-agentic-platform/tools/vendor/moonbit-agent-guide` | `7fc203dfb9d0926c1b7d36ff02527cfdf4c8e442` |
| Pure MoonBit toolchain library (`hoskinson/agentic_toolchain`) | `~/moonbit-agentic-platform/libs/toolchain/` | `moon.mod`, `moon.pkg`, `types.mbt`, `lock.mbt`, `commands.mbt`, `parsers_compiler.mbt`, `parsers_ide.mbt`, `mbti.mbt`, `toolchain_test.mbt`, `pkg.generated.mbti` |
| Host runner & M0 reproducibility verifier | `~/moonbit-agentic-platform/libs/toolchain/runner/` | `moon_runner.py`, `m0_check.mbtx`, `test_runner.py` |
| Top-level repository README | `~/moonbit-agentic-platform/README.md` | Documents architecture, M0 toolchain, repo layout, quickstart |

## Commands Run & Pass/Fail Counts

| Check | Command | Result |
|---|---|---|
| Format check | `moon fmt` in `libs/toolchain` | PASS (0 diffs) |
| Static check (frozen, strict) | `moon check --frozen --deny-warn` in `libs/toolchain` | PASS (0 warnings, 0 errors) |
| MoonBit unit & golden tests (Wasm) | `moon test` in `libs/toolchain` | PASS (7/7 passed, 0 failed) |
| MoonBit unit & golden tests (Native) | `moon test --target native` in `libs/toolchain` | PASS (7/7 passed, 0 failed) |
| MoonBit unit & golden tests (JS) | `moon test --target js` in `libs/toolchain` | PASS (7/7 passed, 0 failed) |
| Live host runner integration suite (`check`, `test`, `info`, `prove`, all 9 `moon ide` commands, M0 3-run gate) | `python3 libs/toolchain/runner/test_runner.py` | PASS (14/14 checks verified) |
| MoonBit 1.0 RC1 script mode (`.mbtx`) | `moonx libs/toolchain/runner/m0_check.mbtx libs/toolchain` | PASS (`OK exit=0`) |
| M0 3-run reproducibility gate (single-pkg `libs/toolchain`) | `python3 runner/moon_runner.py --cwd libs/toolchain m0-repro --runs 3` | PASS — 3/3 byte-identical check output (`1efb63bf...`) & `.mbti` (`59196869...`) |
| M0 3-run reproducibility gate (multi-pkg `ledgerflow` scratch copy, 6 packages) | `python3 runner/moon_runner.py --cwd <scratch-copy> m0-repro --runs 3` | PASS — 3/3 byte-identical check output (`04cba2ad...`) & all 6 `.mbti` files |

## Key Verified Findings Highlighted for the Platform

1. **Manifest DSL breaking change**: `moon.mod.json`/`moon.pkg.json` are rejected in 1.0 RC1; all modules use `moon.mod` + `moon.pkg` and per-module `moon.work` for zero-contention local sibling dependencies.
2. **Machine-readable JSON support**: `moon check --output-json`, `moon test --test-failure-json`, and 5 `moon ide` subcommands (`peek-def`, `find-references`, `hover`, `workspace-symbols`, `codelens`) emit JSON directly; the remaining 4 (`rename`, `outline`, `analyze`, `doc`) are parsed with golden-tested adapters.
3. **UTF-8 hashing rule**: MoonBit `String` is UTF-16; all SHA-256 digests use `@utf8.encode(s)` + `@crypto.sha256` (`moonbitlang/x@0.5.9`).
4. **`core/async` `TaskGroup::add_defer` caveat**: Verified in `task_group.mbt:269-273` that a failing `group_defer` overwrites `tg.state` (`Fail(err)`), confirming the need for multi-reason `Outcome::FailureWithCleanup` in `libs/runtime`.
5. **E4188 confirmed live**: `async fn` + `raise?` fails with `error_code: 4188` (`async_with_error_poly`).

## Open Risks

- **No SMT solver installed on `muninn`**: `moonc-prove` and Why3 `1.7.2` ship bundled in `~/.moon`, but `z3`/`cvc5`/`alt-ergo` are not installed on host. `moon prove` exits non-zero and `libs/toolchain` maps this honestly to `MissingSolver` / `tool-error` (never upgraded to `proved` or `passed`). Installing `z3` (owner action via package manager) will activate live proof discharging; `toolchain.lock` must then be updated accordingly.
- **No built-in lockfile in `moon`**: Dependency pinning relies on exact versions in `moon.mod`, `--frozen` with populated `.mooncakes/`, and SHA-256 checksums recorded in `toolchain.lock`.
- **`moon ide` text subcommands**: `rename`, `outline`, `analyze`, and `doc` still lack `--json` flags; golden tests in `libs/toolchain/toolchain_test.mbt` + `runner/test_runner.py` guard against format drift on toolchain upgrades.

## Disk & RAM Hygiene

- Deliverables on disk: `~/.moon` (741 MiB), `tools/vendor/` (284 MiB), `libs/toolchain/` (16 MiB).
- Temporary scratch removed: `/mnt/ai-scratch/mbt-work/env-toolchain` (13 MiB freed).
- Post-cleanup btrfs `/`: Free (estimated) 3,345.5 GiB (`3592197029888` B), unallocated 3,336.0 GiB (`3581982801920` B), global reserve used `0`.
