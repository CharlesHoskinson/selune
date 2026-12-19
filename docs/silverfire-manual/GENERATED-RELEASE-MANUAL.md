# Silverfire v1.0.0 Platform Gates — External Release Manual Template

Generated release manuals and their `ReceiptV2` proof receipts are **external release artifacts** kept strictly outside the Git source tree they measure (`Q14-16`..`Q14-18`, `W2-09`). Keeping generated evidence outside the measured tree binds every file digest, `toolchain.lock`, and live dual-prelude `moon prove` result to an immutable Git **tree OID** (`git rev-parse HEAD^{tree}`) without circular self-hashing.

## Generate an External Release Manual

Build the native `hoskinson/agentic_validate/cmd` binary and run `manual-gen` targeting an output directory outside the repository:

```bash
validate manual-gen \
  --root /path/to/repo \
  --out-dir /path/outside/repo/release-manual-out
```

`manual-gen` performs the following checks before emitting `<out-dir>/GENERATED-RELEASE-MANUAL.md` and `<out-dir>/generated-manual.receipt.json`:

1. Resolves the immutable Git tree OID via `git rev-parse HEAD^{tree}` and rejects any commit OID supplied via `--tree`.
2. Runs live dual-prelude `moon prove --deny-warn` (default mathematical-Int prelude and `prelude_proof_machine_int`) across the proof packages and verifies matching positive goal counts in both preludes.
3. Records concrete, non-empty `reads` (`path` + `sha256`) covering `toolchain.lock`, every proof package source file on that tree, and every anchored source file.
4. Self-verifies the rendered Markdown prose and receipt before writing to `--out-dir`.

## Verify an External Release Manual

```bash
validate manual-verify \
  --root /path/to/repo \
  --manual /path/outside/repo/release-manual-out/GENERATED-RELEASE-MANUAL.md \
  --receipts-dir /path/outside/repo/release-manual-out
```

Verification independently resolves `HEAD^{tree}` from `--root`, rejects commit OIDs, verifies every source anchor (`Q14-17`), verifies non-empty receipt `reads` against that exact tree, and compares every rendered visible prose/table metric claim directly against the verified `ReceiptV2` bytes (`Q14-18`).

See [README.md](README.md) for the full Silverfire manual index.
