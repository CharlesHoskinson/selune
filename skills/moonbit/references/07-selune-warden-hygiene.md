# Selûne Warden Gates, Hygiene Pipeline, and SIM Root-Cause Checklist

Repository-specific guardrails for MoonBit 1.0 RC3 development inside Selûne, verified against `libs/warden/checks.mbt`, `libs/warden/types.mbt`, `libs/warden/v032_docs_kg.mbt`, `scripts/selune-hygiene.sh`, `scripts/selune-mbti-refresh.sh`, and `llm-wiki/SIM.md`.

---

## 1. Priority Warden Gates (`libs/warden/`)

Run `./bin/selune warden gate` (blocks `CRITICAL` and `HIGH`) or `./bin/selune warden gate --strict` (also blocks `MEDIUM`) before any commit or freeze. The crypto and API checks below are **static source checks** with bounded scopes; pair them with compiled, runtime, and proof receipts.

| Code | Severity | Implemented Scope and Check | Fix / Command |
|---|---|---|---|
| **`WD-PY-001`** | `HIGH` | Zero tracked/non-ignored `.py` files outside ignored build, vendor, and audit paths | Write repository scripts in MoonBit (`.mbt` / `.mbtx`) or Bash |
| **`WD-ATTR-001`** | `CRITICAL` | Automated AI co-author trailers across repository files (exempts `libs/warden/` detector source) | Remove trailers immediately |
| **`WD-ATTR-002`** | `HIGH` | Tier 1 scans eligible files (including `skills/`) for model-version, audit-seat, and credit patterns; Tier 2 also checks standalone brands under `strict_deliverable_prefixes` (`libs/warden/types.mbt:123-127`, which exclude `skills/`) | Use generic role names ("host LSP tool", "MCP server", "CLI") |
| **`WD-MBTI-001`** | `MEDIUM` | Default Warden scan checks existing `libs/**/pkg.generated.mbti` files against non-test `.mbt` mtimes (`> 2s` grace); reusable comparator emits `WD-STALE-001` when handed a missing derived artifact | Run `moon info --frozen` directly for missing interfaces or guaranteed frozen runs; `./bin/selune mbti-refresh [--libs-only]` refreshes stale tracked files |
| **`WD-DRIFT-001`** | `HIGH` | Implementation source out of sync with `proofs/` mirror tokens or coordinator fence kernels | Prefer direct `proof_enabled = true` subpackages imported by production code; sync mirrors and re-run `moon prove` |
| **`WD-API-001`** | `HIGH` | Static check (`checks.mbt:5099-5105`): flags public functions in `libs/crypto_ffi/pkg.generated.mbti` taking `ScopedSecretBuffer` or `VaultHandle*` and returning `Bytes`, `Debug` derives on four named scalar types, and publicly mutable `Array[ChainOp]` on `AdditionChain` in `params.mbt` | Keep secret handles non-extractable, avoid `Debug` on secret scalars, keep cached chains immutable |
| **`WD-ERR-001`** | `HIGH` | Static check (`checks.mbt:5746-5755`): scans named wipe calls in `secret_arena.mbt`, `load_into` in non-test `crypto_curve/fast_*.mbt`, `ftruncate` in `custody_fs_stub.c`, and check-loop escape patterns in `libs/crypto_jasmin/Makefile` | Propagate every return code and escape check loops on failure |
| **`WD-CAG-004`** | `HIGH` | Static check (`checks.mbt:3009-3023,3042-3090`): flags transparent fixed-array aliases, named unsafe entrypoints, unsafe raw-array access, and specified raw-limb/raw-buffer patterns in non-test crypto packages | Encapsulate fixed arrays in abstract `struct` types (omitting `pub` and field `priv`, such as `Fe9`, to satisfy `W0102`) |
| **`WD-CAG-006`** | `HIGH` | Static check (`checks.mbt:4504-4515`): scans three named files for RFC 6979 candidate-branch, tail-loop, fixed-window, and curve-allowlist regressions | Keep fixed-window branchless patterns intact and verify compiled/runtime receipts separately |
| **`WD-ARENA-001`** | `HIGH` | Static check (`checks.mbt:6134-6142`): enforces `MBCRYPTO_SECRET_SIGN_SCRATCH_SLOT_BYTES >= 768U` and rejects specified stack arrays, workspace structs, and non-workspace helpers in guarded C functions | Keep secret scratch in locked workspace structs; verify allocator `mlock` and error handling separately |
| **`WD-MARS-001..003`** | `HIGH` | Valid MARS `code_pin` paths, fresh SHA-256 digests, and a `drop p` for each `WHERE p` on every `stubbed` row | Re-sync code pins and run `./bin/selune mars check <file> --fresh` |
| **`WD-ABI-001`** | `HIGH` | 6-surface Silverfire ABI parity (`SF_ABI_VERSION`, `SFMT_MAGIC`, wire limits across MoonBit, C, C++, Rust, TS, Haskell) | Synchronize all 6 binding surfaces atomically |
| **`WD-DOC-001`** | `HIGH` | Manual index integrity and resolving Markdown links/fragments (`libs/warden/v032_docs_kg.mbt:503-525`) | Verify every relative link; lint prose separately with `./bin/selune halmos-lint` |
| **`WD-HOST-*`** | `CRITICAL` / `HIGH` / `MEDIUM` | Disk-governor `STOP` flag, scratch `>= 80%`, `/tmp` or `/dev/shm > 1024 MiB`, worktrees `> 20` | Clean temp build/scratch output and stale worktrees |

---

## 2. Unified Pre-Commit Hygiene Sequence

```bash
# 1. Refresh interfaces (use moon info --frozen inside a module for absent .mbti or guaranteed frozen runs)
./bin/selune mbti-refresh --dry-run --libs-only
./bin/selune mbti-refresh --libs-only

# 2. Run unified hygiene (Warden gate + MARS --fresh + wiki/SIM lint)
./bin/selune hygiene

# 3. Full hygiene defaults to seven fixed docs; pass --doc per file to include skill docs
./bin/selune hygiene --full --doc skills/moonbit/SKILL.md

# 4. Run strict Halmos lint directly on every skill file
./bin/selune halmos-lint --strict skills/moonbit/SKILL.md skills/moonbit/references/*.md

# 5. Strict Warden gate (also fails on MEDIUM findings such as WD-MBTI-001)
./bin/selune warden gate --strict
```

---

## 3. Advisory Selûne SIM Lessons Checklist

Check `llm-wiki/SIM.md` (compiled, advisory history and hypotheses; normative source wins on conflict) before editing manifests, proof kernels, crypto libraries, or build scripts:

1. **Manifest isolation (`moon-mod-manifest-syntax`):** Never add a repo-root `moon.work`; keep per-consumer `moon.work` files so parallel worktree cells do not contend on `_build/`.
2. **Canonical ordering (`String::compare` shortlex):** Never rely on shortlex `String::compare`; compare the protocol's specified encoding (UTF-16 code units for JCS/canonical JSON, or `@utf8.encode` bytes for UTF-8 formats) and test with `U+E000` vs. `U+10000`.
3. **UTF-8 hashing:** Always apply `@utf8.encode` before hashing MoonBit UTF-16 strings.
4. **Native parallelism (`moonbit-nonatomic-rc-multicore`):** Never share MoonBit objects across C `pthreads`; use `posix_spawn` + `exec` workers.
5. **Hot-loop allocation (`native-boxed-struct-alloc-storm`):** Reuse flat `FixedArray[UInt64]` workspaces behind abstract `struct` wrappers (`Fe9`, omitting `pub` and field `priv` for `W0102`) rather than allocating boxed limb structs, and confirm with allocation measurements.
6. **CT jump-table lowering (`mont-mul-jump-table-lowering`):** Unroll fixed-round `match` passes in constant-time kernels, and confirm against compiled assembly and timing receipts.
7. **Host portability (`ci-host-portability-drift`):** Never hardcode `/mnt/ai-scratch` or developer home paths in MoonBit tests; resolve through `TMPDIR`, `PATH`, or repo-relative paths.
8. **Shell exit propagation (`shell-errexit-swallowed-test-failures`):** Never bury `moon test` wrappers inside Bash `if` conditions; check and propagate each command's exit status explicitly.
9. **Prose quality (`single-pass-prose-confirmation-bias`):** Lint skill and documentation prose directly with `./bin/selune halmos-lint --strict <paths...>` (`HLM-001`..`HLM-007`) and avoid banned handwaves or filler.
