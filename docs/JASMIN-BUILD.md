# Building and checking Jasmin

Use the [Silverfire dependency guide](SILVERFIRE-DEPENDENCIES.md) for the complete list. From the repository root, start with the local checks.

```bash
make -C libs/crypto_jasmin check-local
make -s -C libs/crypto_jasmin inventory | jq '.assurance_gates.reproducibility'
```

On Linux these commands need Bash, GNU Make, jq, coreutils, tar and a C compiler. The default compiler is Clang. The local check verifies the inventory, runs six drift controls and checks the foreign function contracts. On x86-64 it also links and exercises the noncrypto checksum. Other hosts report that test as unsupported. GitHub runs `bash tools/jasmin/test_build.sh` in a disposable copy, including tests for a failed compiler, stale inputs and cleanup.

## Choose a check

| Target under `libs/crypto_jasmin` | Purpose |
| --- | --- |
| `verify-inputs` | Check the source, assembly and supporting file digests, required safety flags and link metadata. |
| `test` | Use the tracked assembly for native functional, symbol and ELF checks. On x86-64 install the OpenSSL and libsecp256k1 development files, Clang, LLD and binutils. Supply `SECP256K1_CFLAGS` and `SECP256K1_LIBS` for a nonstandard install. |
| `gen` | Check the compiler digest in `toolchain.lock` and stage all targets in a fresh directory. Review the per-file comparison and the printed output path. |
| `repro` | Run the strict two-build comparison against both host pins and the committed bytes, including compiler and package checks. A failed comparison returns a nonzero status. |
| `check-repro-gate` | Exercise positive fixtures, deliberate faults and the live comparison. Includes full-wire controls. Synthetic fixture results only test the checker. |

The default output directory is specific to a checkout. Pass a different absolute `BUILD_DIR` for concurrent jobs in one checkout. `make clean` removes only a directory created by this Makefile for that checkout. A pre-existing, unmarked directory stays under your control.

## Select tools and hosts

The local build uses `PATH` and explicit tool overrides against [`toolchain.lock`](../toolchain.lock), which currently pins MoonBit `v1.0.0-rc3+59b6157b9` (`moon 0.1.20261218`), `jasmin 2026.09.0`, `clang 23.1.3`, `cbmc 6.11.0`, `bitwuzla 0.11.1`, `binsec 0.11.3`, `easycrypt 2026.10`, `lean 4.36.0`, and `quint 0.35.0`. On Linux, [`scripts/install-locked-tools.sh`](../scripts/install-locked-tools.sh) installs the locked `moonbit`, `z3`, `cvc5`, and `clang` binaries into a private prefix. The native tests use `pkg-config libsecp256k1` or standard compiler and linker search paths. For shared libraries under a private prefix, configure the runtime loader with `LD_LIBRARY_PATH` or include an explicit rpath in `SECP256K1_LIBS`. The locked solver check requires an explicit `BITWUZLA_BIN` or `SELUNE_BITWUZLA_BIN` matching the `bitwuzla 0.11.1` version and per-arch SHA-256 in [`toolchain.lock`](../toolchain.lock) (`linux-aarch64` currently remains `NEEDS-RUN`). The strict checker accepts `--host-key linux_x86_64` and `--host-key linux_aarch64` as aliases for the historical compiler profiles.

The P-256 full-wire benchmark defaults to local x86-64 execution. It compares the committed candidate against a distinct pinned baseline. For an authorized remote run, set `P256_SSH_HOST` to the SSH alias and pass `P256_FULL_WIRE_MODE=ssh`. The smoke target also requires an explicit destination. Install the tools on the remote noninteractive shell's `PATH`. The connection uses batch mode. The benchmark uses the historical baseline record regardless of where the comparison runs. The absolute threshold belongs to the reference machine. A run on other hardware is diagnostic only, even if it meets that threshold.

## Regenerate for review

```bash
make -C libs/crypto_jasmin gen JASMINC="$(command -v jasminc)"
```

Use the path printed at the end to compare its `gen/` directory with `libs/crypto_jasmin/gen/`. Generation keeps raw compiler output and the compiler digest together. Tests never invoke the generator implicitly. Review differences individually. Changing tracked assembly requires independent verification and renewal of affected evidence.

## Read the strict result

```bash
receipt="$PWD/jasmin-repro.json"
make -C libs/crypto_jasmin repro RECEIPT_OUT="$receipt"
# Inspect the report even when make exits with a parity failure.
jq '{observed_host,host_key,verdict,summary}' "$receipt"
jq -r '.artifacts[] | select(.strict_raw_parity_pass == false) |
  [.id,.committed_sha256,.rebuild1_sha256,.manifest_muninn_sha256,.manifest_huginn_sha256] | @tsv' "$receipt"
```

Use a fresh receipt path for each run. The verifier refuses to replace an existing file. If omitted, the default is `repro.json` in a fresh subdirectory under `BUILD_DIR`. A failure before the comparison starts may leave no receipt. Pass `JASMIN_OPAM_EXPORT` with the absolute path of the independently pinned switch export when available. The checker records the machine name in `observed_host`. The `host_key` selects the compiler profile. Running a second x86-64 machine with the Huginn compiler does not supply evidence from Muninn.

If the verifier reports `STAGE_OCCUPIED`, check the named canonical build directory and its lock. An interrupted run can leave the directory behind. Confirm the original job has stopped, preserve the directory for inspection by moving it to a separate location, then rerun with a fresh receipt path. The verifier never clears a pre-existing directory.

## Inventory and evidence

[The release manifest](../libs/crypto_jasmin/gen/JASMIN-MANIFEST.json) is itself an input to existing ECDSA receipts. [The build inventory](../libs/crypto_jasmin/gen/JASMIN-BUILD.json) pins that exact file and records the added checksum, supporting files and three revised build inputs. The resolver permits replacement of only the Makefile, input verifier and relational ELF probe digests. A second entry cannot replace a release kernel. The checksum has a committed digest and a Huginn digest. Its Muninn digest is unknown.

The composed view has 16 targets across two architectures. The recorded host hashes match for nine, differ for six and lack a second measurement for one. These counts describe metadata. Only the strict comparison checks actual output. The earlier nine-target summary in the release record is historical.

When adding a target, include the source, generated assembly, reviewed flags and independently measured hashes. Keep absent host digests null. Review the binding rules in [validate_targets.jq](../tools/jasmin/validate_targets.jq) and update the expected inventory in the integration test. Run the local and native checks, then collect fresh strict receipts on both release machines before changing a release claim.

Native constant-time requalification of the RC3-touched crypto sources is separate work; earlier receipts do not cover it.
