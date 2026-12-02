# Selûne Jasmin Cryptographic Assurance & Knowledge Base (`docs/jasmin-crypto/`)

This directory holds the primary-source research corpus, formal ontology, and persistent knowledge graph supporting Selûne's integration of the **Jasmin `v2026.09.0`** compiler (`jasminc`, `jasmin-ct`, `jasmin-checksafety`, `jasmin2ec`) and **Formosa / Jazzline / CryptoLine** verification methods into the Silverfire cryptographic stack (`libs/crypto_field`, `libs/crypto_curve`, `libs/crypto_ecdsa`, `libs/crypto_ffi`, `libs/silverfire_mt`, `libs/formal_bridge`, `tools/cbmc`, `tools/tribble`).

## Contents

- **`sources/`** (verified by `sources/MANIFEST.sha256`):
  1. `01-jasmin-ccs2017.md` — Jasmin language model, explicit registers/flags/stack arrays, Coq compiler correctness, Apron/PPL safety checker, and EasyCrypt extraction.
  2. `02-the-last-mile-sp2019.md` — Instruction descriptors, game-hopping verification, constant-time preservation boundaries, explicit spilling, and TCB analysis (`arXiv:1904.04606`).
  3. `03-jazzline-ccs2025.md` — Jazzline certified trace-preserving simplification to CryptoLine (SMT range + Singular CAS algebraic proofs) and EasyCrypt composition for 256-bit curve arithmetic (`CCS 2025`).
  4. `04-lets-doit-and-speculative-ct-2025.md` — Intel `DOITM` / ARM `PSTATE.DIT` / RISC-V `Zkt` timing contracts (*Let's DOIT*, `TCHES 2025`), Speculative CT preservation counterexamples and Coq proofs (`POPL 2025`), and Spectre-RSB return-table mitigation (`ASPLOS 2025`).
  5. `05-jasmin-2026-09-compiler-and-armv8a.md` — Release `v2026.09.0` ITree semantics, 100% honest Coq verification audit (`x86-64` vs `ARMv8-A`), exact 43-mnemonic ARMv8-A ISA limits (no `UMULH`, `SBCS`, `SLH`, `NEON`, or `jasmin-checksafety`), ABI calling conventions, and live dual-host installation paths (`muninn` ARM64 + `huginn` x86-64).
  6. `06-formosa-libjade-and-ecc-implementations.md` — Idiomatic `4×64` `MULX`/`ADCX`/`ADOX` field kernels (`formosa-25519`, `libjbn`), generic `P-256` Montgomery and `secp256k1` Solinas blueprints, ARMv8-A dual-track strategy, C ABI headers, `-stack-zero`, and `libjade` assurance pipeline.
- **`jasmin-ontology.json`** — Machine-readable typed ontology (`12` classes, `24` relations, `109` nodes, `421` edges) binding all 6 sources, Jasmin tools and passes, target ISAs (`x86-64` ADX/BMI2/DOITM, `ARMv8-A` 43-op/DIT), honest `v2026.09.0` constraints, fleet hosts, 9 Selûne target packages, all 36 hard gates (`CAG-01`..`CAG-36`), non-upgradable `L0`–`L3` ranks, trust boundaries (`A1`–`A5`), and 10 hillclimb levers (`L01`–`L10`).
- **`graphify-out/`** — Persistent queryable knowledge graph (`graph.json`, `GRAPH_REPORT.md`, `graph.html`) built over `docs/jasmin-crypto/`.

## Honest Assurance Summary (`L0`–`L3`)

- **Coq Extraction Cone (`0 Admitted`):** Semantic preservation (`it_compile_prog_to_asmP`), lowering, and stack zeroization are proved in Coq for both `x86-64` and `ARMv8-A` in `v2026.09.0`.
- **Unlinked CT Preservation:** Constant-time preservation is not re-linked into the live `v2026.09.0` Coq cone (`formosa-libjade/docs/assurance.md`), so every Jasmin artifact stays capped at **`L2`** (paired with `jasmin-ct --doit`, `BINSEC/Rel`, `objdump` disassembly gates, and dual-host `dudect`) unless paired with a kernel-checked Lean/Coq functional proof (`L3`).
- **ARMv8-A `v2026.09.0` Reality:** Stock `-arch armv8a` omits `UMULH`/`SMULH`, `SBC`/`SBCS`, `SLH`, `NEON`, and `jasmin-checksafety`; therefore `x86-64` is immediately ready for native `4×64` `MULX`/`ADCX`/`ADOX` kernels while `ARMv8-A` requires either 32-bit-split `MADD` kernels, verified C11 `__uint128_t` (`UMULH`) + CryptoLine + `BINSEC/Rel`, or upstreaming `UMULH`/`SBCS` into Jasmin's Coq model.
