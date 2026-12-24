# Silverfire dependencies

Use the [dependency list](../SILVERFIRE-DEPENDENCIES.json) to choose a build. Run these commands from the root of a full Selûne checkout. The latest tagged releases are platform `v0.7.0` (`2026-12-12`, [`SELUNE-V070-RELEASE-NOTES.md`](SELUNE-V070-RELEASE-NOTES.md)) and Silverfire `silverfire-v1.1.0` (`2026-12-22`); `master` (`28fdeb4c`, `2026-12-23`) is ahead of both tags and upgrades the workspace to MoonBit 1.0 RC3 (`v1.0.0-rc3+59b6157b9`). The original `silverfire-v1.1.0` release archive predates these scripts and omits the language bindings.

```bash
scripts/silverfire-doctor.sh --list
scripts/silverfire-doctor.sh client worker
make -C ffi/c worker
make -C ffi/c all check-exports test
```

The checker needs Bash, jq and standard Linux utilities. It reports missing commands together, probes the worker headers and MoonBit versions, and checks native link inputs and compiler hashes for the relevant profiles. It installs nothing. A passing probe does not prove kernel behavior, measurement results, or release readiness. Native constant-time requalification of the RC3-touched crypto sources is separate work; earlier receipts do not cover it.

## What to install

| Profile | Dependencies and scope |
| --- | --- |
| `client` | Linux, C11 compiler, POSIX threads, GNU Make, binutils and an ELF linker. Static and shared clients talk to a separate worker. Use `make -C ffi/c static` for the archive alone. |
| `worker` | MoonBit, a native C toolchain, GNU Make and Linux UAPI headers defining `CLONE_AUTOREAP` at bit 34. The checkout supplies the local packages and `moonbitlang/x` 0.5.10. The native MoonBit pool also needs kernel support for `clone3` with that flag. The C client uses a separate spawn path, Linux pidfds and `/proc`. Check the headers and test the deployment kernel independently. |
| `cpp` | Client plus C++20. After building the worker run `make -C ffi/c test-cpp`. |
| `rust` | Rust 2021, Cargo and the static C build tools. No external Rust crates. Add jq for the [vector tests](../bindings/rust/README.md). The default build uses just the static archive. |
| `haskell` | Client, GHC, Cabal, `base` 4.16 to below 5 and `bytestring` 0.11 to below 0.13. See the [Cabal build](../bindings/haskell/README.md). |
| `web` | Node.js 22 or newer for the JS conformance tests. Add TypeScript for type checking. The web verification client needs no native worker. |
| `browser` | Playwright and Chromium. Browser timing additionally needs the exact approved executable and image. See below. |
| `jasmin` | Bash, GNU Make and coreutils, findutils, tar, awk, grep, sed, jq and Clang for the x86-64 checksum. Local checks use tracked assembly. |
| `native` | Jasmin local dependencies plus binutils, LLD, OpenSSL and libsecp256k1 development headers and libraries. pkg-config locates libsecp256k1 when present. |
| `generate` and `repro` | Digest-pinned Jasmin for generation. Strict comparison additionally needs flock, strings, cmp, od, readlink, the OCaml 5.3.0 build and a pinned opam switch export. Full checker tests also use Git, Node.js and Clang. |
| `assurance` | Task-specific tools include jasmin-ct, jasmin-checksafety, CBMC, Bitwuzla, BINSEC, LLVM utilities and OpenSSL. Proof and protocol jobs use the relevant Lean, Lake, EasyCrypt, Z3, CVC5, Quint and Java tools. A missing binary pin blocks the corresponding release check. |
| `interop` and benchmarks | Node.js, Clang, Make, MoonBit, OpenSSL, libgcrypt, Nettle with Hogweed, GMP and their development files. Add pkg-config and libsecp256k1 for that benchmark engine. The build probes the installed Nettle digest signature. |

Current [`toolchain.lock`](../toolchain.lock) pins on `master` (`28fdeb4c`, raw `toolchain.lock` file SHA-256 `tc:sha256:f704dcecdda327cd1f334fa980df0a827aba012725203b1f504b3523781a9a5a`; Q05 resolved lock-set digest from `libs/toolchain/cmd` `lock-digest --lock toolchain.lock`: `tc:sha256:19e98fe384ec426a88b423c8f0097bddc829177b114d3bf98d62fd933a8d4156`) include `moonc v1.0.0-rc3+59b6157b9 (2026-12-22)`, `moon 0.1.20261218 (6ec65ea 2026-12-18)`, `moonrun 0.1.20261218`, `moonbitlang/core 1.0.0-rc3+59b6157b9`, `moonc-prove 1.0.0-rc3+59b6157b9`, `moonbitlang/x@0.5.10` (`vendor/moonbitlang_x`), `mars1 1.1.0` (`21/21` EARS reader conformance vectors on Linux x86-64), Clang `23.1.3`, Jasmin `2026.09.0`, EasyCrypt `2026.10`, BINSEC `0.11.3`, CBMC `6.11.0`, Bitwuzla `0.11.1`, Z3 `5.5.0`, CVC5 `1.5.0`, Lean `4.36.0`, Veil `2.0`, Quint `0.35.0`, DrWatt `0.3.0`, OpenSpec `2.2.0`, Node.js `26.13.1`, Bubblewrap `0.13.1`, and SQLite `3.54.0`. Some architecture-specific binary pins remain `NEEDS-RUN` in `toolchain.lock`, so pin coverage is not complete on every host architecture. The [linked analyzer lock](../tools/toolchain-locks/binsec-tool-lock.json) governs that separate analysis. Use the lock for the selected job. The [Linux setup guide](DEVEX-ONBOARDING.md) and [container](../Containerfile) use the locked MoonBit release. The container uses distribution packages for Clang and SQLite. Check their versions separately before reproducing release evidence. The shared client does not require MoonBit or the solvers.

## Configure this host

Put tools on `PATH`. Use `CC`, `CXX`, `AR`, `NM`, `PKG_CONFIG` and `PKG_CONFIG_PATH` for nonstandard installations. Pass executable paths without additional arguments. Use `TMPDIR` for writable temporary storage. Use a checkout and Make build paths without whitespace. Native builds target Linux. The Jasmin inventory covers x86-64 and AArch64. Check the target and CPU capabilities before using a specific kernel. A cross-build alone cannot establish native execution.

For a matching prebuilt crypto worker, export `SELUNE_MCW_BIN` with its absolute path and omit `make worker`. The C and C++ test targets otherwise locate the local release build of `selune_mcw_crypto`. The `hoskinson/` segment in MoonBit build output is a module namespace. Raw test executables require the variable. Override the vector fixture with `SF_VECTORS_JSON`.

```bash
make -C ffi/c install PREFIX="$HOME/.local"
export PKG_CONFIG_PATH="$HOME/.local/lib/pkgconfig${PKG_CONFIG_PATH:+:$PKG_CONFIG_PATH}"
pkg-config --cflags --libs silverfire
```

`DESTDIR` stages the install under a packaging root. `LIBDIR` and `INCLUDEDIR` override the final directories. The pkg-config version describes the C ABI. The worker ships separately. Configure the system loader for the chosen library directory or use the static library.

For Jasmin use `JASMINC`, `JASMIN_CT`, `JASMIN_SAFETY`, `SECP256K1_CFLAGS` and `SECP256K1_LIBS` as needed. Set `BITWUZLA_BIN` explicitly for locked CBMC checks. See the [Jasmin build guide](JASMIN-BUILD.md) for local checks, staging and independent release verification.

## Check a local browser image

Install Playwright in the signer package or set `PLAYWRIGHT_MODULE` to an absolute module path. The [timing lock](../bindings/wasm-signer/chromium-runtime-lock.json) covers Linux ARM64 with Playwright 1.65.1 and Chromium 159.0.8154.6. The x86-64 executable digest remains unmeasured.

```bash
cd bindings/wasm-signer
npm run check:browser-image
```

The image checker looks under `PLAYWRIGHT_BROWSERS_PATH` or the local XDG cache. It verifies the executable digest, size and full image digest and reports the resolved path. It never runs a measurement or writes a receipt. The separate release timing validator requires the approved lock on disk, including the original path. Historical browser replay entry points retain their original configuration.

Run `scripts/test-silverfire-portability.sh` for the isolated installation, missing dependency, remote destination and cleanup checks. It also needs pkg-config, GCC or `CC`, and Node.js.
