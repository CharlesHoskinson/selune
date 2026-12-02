# Primary Source 05 — Jasmin `v2026.09.0` Compiler, Coq Verification Audit (`x86-64` vs `ARMv8-A`), ABI, and Live Dual-Host Installation

## Bibliographic & Provenance Metadata

- **Repository:** `https://github.com/jasmin-lang/jasmin`
- **Release Tag Audited:** `v2026.09.0` ("Jasmin 2026.09.0", published `2026-09-30T11:29:19Z`)
- **Primary Sources Directly Inspected:**
  - `CHANGELOG.md`, `proofs/compiler/{jasmin_compiler,it_compiler_proof,x86,x86_decl,x86_instr_decl,x86_params_proof,x86_stack_zeroization_proof,armv8a,armv8a_decl,armv8a_extra,armv8a_instr_decl,armv8a_lowering,armv8a_lowering_proof,armv8a_params,armv8a_params_proof,armv8a_stack_zeroization_proof}.v`
  - `compiler/src/armv8a_arch_full.ml`, `compiler/safetylib/safetyMain.ml`, `compiler/entry/jasmin_checksafety.ml`, PR `#1541`
  - Official docs (`https://jasmin-lang.readthedocs.io/en/stable/` & `docs/source/` at `v2026.09.0`): `misc/installation_guide.html`, `tools/ct.md`, `tools/sct.md`, `tools/safety_checker.md`, `tools/jasmin2ec.md`, `compiler/advanced/armv8a_register_model.md`, `compiler/advanced/memory_layout.md`
  - Live `jasminc`, `jasmin-ct`, `jasmin2ec`, `jasmin-checksafety` (`Jasmin Compiler 2026.09.0`) probed read-only on BOTH `muninn` (`aarch64`) and `huginn` (`x86_64`) on `2026-12-01`
  - Official Formosa APT repo (`https://repo.formosa-crypto.org/debian/dists/{trixie,bookworm}/`), AUR (`jasmin-compiler-bin`), and OCaml `opam-repository` (`packages/jasmin/jasmin.2026.09.0/opam`)

---

## 1. Key Changes in Jasmin `v2026.09.0`

1. **New ARMv8-A (AArch64) Target (`-arch armv8a`, PR #1541):** Full 64-bit AArch64 backend with Coq model, lowering proofs, stack zeroization proofs, GNU/ELF printer, AAPCS64 calling convention, and EasyCrypt model `eclib/JModel_armv8a.ec` (PR #1585).
2. **Interaction-Tree (ITree) Formal Semantics (PR #1489, #1444):** Replaces big-step semantics with Interaction Trees (`proofs/itrees/`, `proofs/compiler/it_compiler_proof.v`, `it_compile_prog_to_asmP`). Compiler correctness now covers non-terminating programs, so `jasmin-checksafety` no longer has to prove loop termination unless `#[ensure_termination]` is requested.
3. **Standalone `jasmin-checksafety` Binary (PR #1470, #1494, #1499):** Replaces deprecated `jasminc -checksafety`; supports `--arch`, `--param`, `--config`, `--slice`.
4. **Preliminary Safety Pre-/Post-Conditions & Assertions (PR #1392, #1417):** Functions can carry `requires`/`ensures` and inline `assert(msg, cond)` safety assertions, plus `min`/`max` on `int` and 0-length arrays (PR #1388).
5. **DOIT/DIT/Zkt Refinements:** Fixed x86-64 `VPMINS`/`VPMAXS` 32-bit DOIT status (PR #1520), marked RISC-V `DIV`/`DIVU`/`REM`/`REMU` non-DOIT/non-Zkt (PR #1544), added ARMv8-A DIT descriptors (`id_doit`), and emitted `#declassify` as assembly comments (PR #1423).
6. **ELF Local Labels & Calling Convention Ergonomics:** Internal labels now use `.L` on ELF/COFF (PR #1576, keeping object symbol tables clean for `nm` audits like `CAG-26`!), experimental `stable_call_conv` annotation (PR #1361), and `-callee-saved {tight|pessimistic|optimistic}` (`memory_layout.md`).
7. **EasyCrypt 2026.07 Extraction & Global Control (PR #1528, #1549):** `jasmin2ec --global-model op=smt_opaque --global-model sign=unsigned` prevents SMT blowups on large constant tables (such as elliptic-curve precomputed comb tables!).

---

## 2. 100% Honest Coq Verification Audit: `x86-64` vs `ARMv8-A` in `v2026.09.0`

**Audit method:** Direct GitHub code search (`Admitted path:proofs` returned `0` results across the entire `jasmin-lang/jasmin` repository), plus direct inspection of `it_compiler_proof.v`, `armv8a_params.v`, `armv8a_params_proof.v`, `armv8a_lowering.v`, `armv8a_instr_decl.v`, `x86_params_proof.v`, `safetyMain.ml`, and PR #1541.

| Verification Dimension | `x86-64` (`-arch x86-64`) | `ARMv8-A` (`-arch armv8a`) | Honest Evidence / File Proof |
|---|---|---|---|
| **Coq `Admitted` count in extraction cone** | **0** | **0** | `gh search code "Admitted path:proofs"` = `[]`; PR #1541 confirmed zero admitted statements |
| **ITree Compiler Correctness (`it_compile_prog_to_asmP`)** | **Proved in Coq** | **Proved in Coq** | Generic over `h_architecture_params`; all 10 hypotheses proved in `x86_params_proof.v` (1,016 L) & `armv8a_params_proof.v` (1,125 L) |
| **Instruction Lowering Proof** | **Proved in Coq** (`x86_lowering_proof.v`) | **Proved in Coq** (`armv8a_lowering_proof.v`, 1,889 L) | Full Coq proof for supported ops |
| **Stack Zeroization (`-stack-zero`)** | **Proved in Coq** (`x86_stack_zeroization_proof.v`, 1,305 L; `loop`, `loopSCT`, `unrolled`) | **Proved in Coq** (`armv8a_stack_zeroization_proof.v`, 811 L; `loop`, `unrolled`) | `armv8a_hszparams` proved; no `loopSCT` because SLH is unimplemented |
| **CT Preservation Proof in Live `v2026.09.0` Coq Cone** | **NOT linked into live compiler** | **NOT linked into live compiler** | Confirmed in `formosa-libjade/docs/assurance.md` L103–105; must pair with `jasmin-ct` + Layer B `BINSEC/Rel` / `objdump` / `dudect` |
| **Automated CT + DOIT/DIT Checker (`jasmin-ct --doit`)** | **Supported** (unverified OCaml checker + Coq `id_doit` flags) | **Supported** (`--arch=armv8a --doit`; 40/43 mnemonics `DOIT`; `SDIV`/`UDIV`/`ADR` `NOT_DOIT`) | Verified in `armv8a_instr_decl.v` & `armv8a_arch_full.ml` |
| **Selective SLH / Spectre-v1 Lowering (`#init_msf`, `#protect`)** | **Proved & Implemented** (`x86_spec_shp_lower`, `LFENCE` + `CMOV`) | **UNIMPLEMENTED (`None`)** | `armv8a_params.v:274`: `shp_lower := fun _ _ _ => None`; `armv8a_hshp` is vacuous over `[]`! |
| **Automated Safety Checker (`jasmin-checksafety`)** | **Supported** (`x86_safety.ml`, Apron+PPL) | **UNIMPLEMENTED (hard error)** | `compiler/safetylib/safetyMain.ml:68-70`: `"the safety checker is not implemented for ARMv8-A"` |
| **64×64 -> 128 Widening Multiply (`MULX` / `UMULH`)** | **Supported** (`#MUL`, `#MULX`, `#MULX_hi`, `#MULX_lo_hi`) | **MISSING IN `v2026.09.0`!** | Only `MUL`/`MADD`/`MSUB` (low 64 bits) exist among the 43 mnemonics in `armv8a_instr_decl.v`; `Omulu` is NOT lowered in `armv8a_lowering.v:526-532`! |
| **64-bit Add/Sub-with-Carry Chains** | **Full Dual-Chain** (`#ADC`, `#SBB`, `#ADCX`, `#ADOX`) | **Add-Carry ONLY (`ADDS`/`ADC`/`ADCS`)**; **NO `SBC`/`SBCS` or `Osubcarry`!** | `armv8a_mnemonics` has `ADD/ADDS/ADC/ADCS/SUB/SUBS/NEG` (no `SBC`/`SBCS`); `lower_pseudo_operator` handles `Oaddcarry U64` only |
| **SIMD / Vector / Hardware Crypto Extensions** | **Full SSE / AVX / AVX2 / PCLMULQDQ / AES-NI** | **NONE (43 scalar integer mnemonics only)** | `armv8a_arch_full.ml`: `type xreg = Arch_utils.empty`, `max_store_size = U64` |
| **Hardware Differential Semantics Validation** | Standard test suite | **Tested vs real AArch64 silicon** | `make -C compiler check-armv8a-semantics`: **509 forms / 21,442 checks** |
| **EasyCrypt Extraction (`jasmin2ec`)** | **Supported** (`JModel_x86.ec`) | **Supported** (`JModel_armv8a.ec`, PR #1585) | Verified in `eclib/JModel_armv8a.ec` |
| **Selûne Lattice Rank Ceiling (`L0`–`L3`)** | **L2** (`jasminc` + `jasmin-ct --doit` + `jasmin-checksafety` + CryptoLine/BINSEC) / **L3** only when paired with Lean/Coq functional proof | **L2** (`jasminc` Coq semantic preservation + `jasmin-ct --doit` + mandatory external safety/functional proof via CryptoLine/BINSEC/CBMC because `jasmin-checksafety` & SLH are absent!) | Never upgrade `L2` to `L3` without a kernel-checked functional proof (`CAG-36`) |

### CRITICAL ARCHITECTURAL ALERT FOR `ARMv8-A` (`muninn`)
The absence of **`UMULH`**, **`SBC`/`SBCS`**, **`jasmin-checksafety`**, **`SLH`**, and **NEON** in stock Jasmin `v2026.09.0` `-arch armv8a` is a **decisive design constraint**:
- **x86-64 (`huginn`)** is **production-ready TODAY** in stock `v2026.09.0` for full `4×64` `MULX`/`ADCX`/`ADOX` Montgomery `P-256` and Solinas `secp256k1` with `jasmin-ct --doit --sct`, `jasmin-checksafety`, `-stack-zero loopSCT`, and Jazzline/CryptoLine!
- **ARMv8-A (`muninn`)** has three concrete, honest engineering paths:
  1. **Stock `v2026.09.0` Jasmin (`-arch armv8a`) using `32×32 -> 64` `MUL`/`MADD` + `ADDS`/`ADCS` (`8×32` or `9×29` limbs, or emulated 64×64 via four 32×32 `MUL`s):** Compiles cleanly today with zero compiler patches, passes `jasmin-ct --arch=armv8a --doit` and `-stack-zero loop`, and has Coq semantic preservation — though `4×` more multiplies than `UMULH` (still much faster than boxed MoonBit and zero-branch, but slower than native `UMULH`!).
  2. **Patch/Upstream `UMULH` + `SBC`/`SBCS` into Jasmin's Coq model (`armv8a_instr_decl.v` + `armv8a_lowering.v` + Coq proofs):** Adding `UMULH` (`mk_rrr_instr UMULH DOIT armv8a_UMULH_semi`) and `SBC`/`SBCS` (`mk_carry_instr`/`mk_carrys_instr`) follows `docs/source/compiler/advanced/add_instructions.md` and unlocks native `4×64` AArch64 field arithmetic with Coq proofs (note: requires Coq 9.0 + MathComp 2.4 + coqword 3.5 + ITrees 5.2.1 to re-extract!).
  3. **Verified Dual-Backend Split (Immediate High-Speed Path):** Ship **Jasmin `4×64` ADX/BMI2** on `x86-64` AND **C11 `__uint128_t` (which Clang lowers directly to `MUL` + `UMULH` + `ADDS` + `ADCS`) verified by `check_ct_asm.sh` + CryptoLine (`Singular`+`Bitwuzla`) + `BINSEC/Rel` + `CBMC` + `dudect`** on `aarch64` alongside a stock `jasminc -arch armv8a` kernel (or upstreamed `UMULH` Jasmin kernel in Phase 2)!

---

## 3. ISA Intrinsics, `jasmin-ct`, and C ABI Calling Conventions

### 3.1 Verified Live Intrinsics (`jasminc -arch <arch> -help-intrinsics`)
- **`x86-64` key multi-limb & CT intrinsics:** `#MUL`, `#MULX`, `#MULX_hi`, `#MULX_lo_hi`, `#ADC`, `#ADCX`, `#ADOX`, `#SBB`, `#ADD`, `#SUB`, `#CMOVcc`, `#SETcc`, `#RORX`, `#SHLX`, `#SHRX`, `#SARX`, `#LFENCE`, `#PCLMULQDQ`, `#VPADD`, `#VPMUL*`, `#VPXOR`, `#set0`, `#init_msf`, `#update_msf`, `#protect`.
- **`armv8a` complete 43-mnemonic set:**
  - Arithmetic (12): `ADD`, `ADDS`, `ADC`, `ADCS`, `SUB`, `SUBS`, `NEG`, `MUL`, `MADD`, `MSUB`, `SDIV` (*non-DIT*), `UDIV` (*non-DIT*).
  - Logical/Shift (8): `AND`, `ORR`, `EOR`, `MVN`, `ASR`, `LSL`, `LSR`, `ROR`.
  - Moves/Extends (11): `MOV`, `MOVN`, `MOVZ`, `MOVK`, `ADR` (*non-DIT*), `SXTB`, `SXTH`, `SXTW`, `UXTB`, `UXTH`, `UXTW`.
  - Compare/Select (3): `CMP`, `TST`, `CSEL`.
  - Load/Store (9): `LDR`, `LDRB`, `LDRH`, `LDRSB`, `LDRSH`, `LDRSW`, `STR`, `STRB`, `STRH`.
  - Generic syntax: `c, a = a + b;` lowers to `ADDS`; `_, a += b + c;` lowers to `ADC`; `c, a += b + c;` lowers to `ADCS`; `y = arg1 if zf;` lowers to `CSEL`.

### 3.2 `jasmin-ct` Exact CLI (`Jasmin Compiler 2026.09.0`)
```bash
# x86-64: full DOIT + Speculative CT check after lowering
jasmin-ct --arch=x86-64 --doit --sct --slice=my_export_fn path/to/kernel.jazz

# ARMv8-A: DOIT/DIT CT check (no --sct on armv8a in v2026.09.0)
jasmin-ct --arch=armv8a --doit --slice=my_export_fn path/to/kernel.jazz
```
- Exit codes: `0` success, `123` verification/type error, `124` CLI parse error, `125` internal compiler bug.
- Every `export fn` MUST carry an explicit `#[ct = "..."]` contract in production (`--infer` is dev-only!).

### 3.3 C ABI Calling Conventions (`x86_decl.v` & `armv8a_decl.v` & `armv8a_register_model.md`)

| ABI Detail | Linux `x86-64` (System V AMD64) | Linux `ARMv8-A` (AAPCS64, IHI 0055F) |
|---|---|---|
| **Integer argument registers** | `RDI, RSI, RDX, RCX, R8, R9` (6 args) | `X0, X1, X2, X3, X4, X5, X6, X7` (8 args) |
| **Integer return registers** | `RAX, RDX` (2 words) | `X0..X7` (in C ABI, use `X0` scalar return or output pointer arg!) |
| **Callee-saved registers** | `RBX, RBP, RSP, R12, R13, R14, R15` | `X19..X28, X29 (FP), SP` (link reg `X30` saved on calls) |
| **Omitted / reserved registers** | None beyond `RSP` | **`XZR` omitted** (unsound if allocated); **`X18` omitted** (platform register reserved on Apple/Windows/SCS Linux) |
| **Stack alignment** | 16-byte aligned at `export` entry (`AND RSP, -align`) | **Mandatory hardware-enforced 16-byte `SP` alignment** (`sp_min_align = U128`, `round_up_16` on every frame; Arm ARM D1.4.10.2) |
| **Saved `SP` epilogue restore** | Direct `MOV RSP, [RSP + off]` | Custom `armv8a_lloads`: loads saved `SP` into `X17`, then `MOV SP, X17` (A64 `LDR` cannot target `SP`) |
| **Recommended C FFI pattern** | Pass `uint64_t *out, const uint64_t *a, const uint64_t *b` (`reg u64` pointers, return `void` or `reg u64` status) | Identical pointer-based C signature (`extern void fn(uint64_t out[4], const uint64_t a[4], const uint64_t b[4]);`) |

---

## 4. Concrete, Tested Installation Paths on `muninn` (`aarch64`) & `huginn` (`x86_64`)

### 4.1 Upstream Distribution Inventory (Probed Read-Only `2026-12-01`)

| Source | `x86_64` (`amd64`) | `aarch64` (`arm64`) | Exact Upstream Asset URL & Verified SHA-256 |
|---|---|---|---|
| **Formosa APT Repo (Debian Trixie)** | **Prebuilt `.deb`** (`2026.09.0-1+trixie`, `15,386,172` B) | **NOT PUBLISHED** (`Architectures: amd64 i386`, `binary-arm64` returns 404) | `https://repo.formosa-crypto.org/debian/pool/main/j/jasmin-compiler/jasmin-compiler_2026.09.0-1+trixie_amd64.deb` — SHA-256: `b88a3de88881a7be61bf610e9dbabd75a300d880d9b530f4b9c2cea7f46a2444` |
| **Formosa APT `libapron` (Trixie)** | **Prebuilt `.deb`** (`0.9.15-1+trixie`, `833,480` B) | **NOT PUBLISHED** | `https://repo.formosa-crypto.org/debian/pool/main/a/apron/libapron_0.9.15-1+trixie_amd64.deb` — SHA-256: `3705a1761c289e690d0d9d408d10e0302da2f0d96fdbc7690db5eb27479e59f9` |
| **Formosa APT `libjasmin-easycrypt` (Trixie)** | **Prebuilt `.deb`** (`2026.09.0-1+trixie`, `47,912` B; arch-independent `.ec` files) | Extractable (pure `.ec` text) | `https://repo.formosa-crypto.org/debian/pool/main/j/jasmin-compiler/libjasmin-easycrypt_2026.09.0-1+trixie_amd64.deb` — SHA-256: `6d9c73c633602f32509ba1a57082f5169d0984ed959299d38a017efc14867a69` |
| **Formosa APT (Bookworm) / AUR `jasmin-compiler-bin`** | **Prebuilt `.deb`** (`2026.09.0-1`, `14,152,748` B; AUR `arch=('x86_64')` unpacks Bookworm `.deb` + `libapron_0.9.15-1_amd64.deb`) | **NOT PUBLISHED** (`x86_64` only) | `jasmin-compiler_2026.09.0-1_amd64.deb` SHA-256: `ec484fe4ee6757cc06895ce778b3e061e934c6679b8de6e802f76e63acf3ec8b`; `libapron_0.9.15-1_amd64.deb` SHA-256: `c32aa0507c4afa33063bc8bb7bf64c1782684b723301ae35061736363a4ee555` |
| **GitHub Release Source Tarball & OPAM (`jasmin.2026.09.0`)** | **Source build** (pre-extracted OCaml from Coq — zero Coq needed!) | **Source build** (OCaml >= 4.12 + dune + menhir + batteries + cmdliner + zarith + apron + ppl + mpfr + yojson + angstrom) | `https://github.com/jasmin-lang/jasmin/releases/download/v2026.09.0/jasmin-compiler-v2026.09.0.tar.bz2` (`676,492` B) — SHA-256: `11fec571efb9f7b3a47fea324b4e2a68289e0b73b2248d237eccf139b5218190` |

### 4.2 Verified Live Host Status (`2026-12-01`)

- **`huginn` (`x86_64`, Linux 7.2.15 Omarchy, Intel Core Ultra 9 290HX Plus, 24 cores):**
  - **Installed user-locally (zero `sudo`):** `/home/charles/.local/opt/jasmin-2026.09.0/bin/{jasminc,jasmin-ct,jasmin2ec,jasmin-checksafety,jasmin2tex}` symlinked into `/home/charles/.local/bin/`.
  - **Install path:** Unpacked official Debian `amd64` `.deb` (`jasmin-compiler` + `libapron` + `libppl`/`libglpk` bundled into `../lib` via `$ORIGIN/../lib` rpath; `ldd` cleanly resolves `libapron.so`, `libap_ppl.so`, `libppl.so.14`, `libmpfr.so.6`, `libgmp.so.10`).
  - **Live probe verified:** `~/.local/bin/jasminc -version` -> `Jasmin Compiler 2026.09.0` (ELF 64-bit x86-64 PIE; cross-compiles BOTH `-arch x86-64` and `-arch armv8a`).
- **`muninn` (`aarch64`, Linux 7.3.0 Omarchy, NVIDIA RTX Spark N1X, 20 cores):**
  - **Installed user-locally (zero `sudo`):** `/home/hoskinson/.local/opt/jasmin-2026.09.0/bin/{jasminc,jasmin-ct,jasmin2ec,jasmin-checksafety,jasmin2tex}` symlinked into `/home/hoskinson/.local/bin/`.
  - **Install path:** Because Formosa does not ship `arm64` `.deb` or AUR binaries, built natively for `aarch64` from the official pre-extracted OCaml tarball `jasmin-compiler-v2026.09.0.tar.bz2` + user-local `ppl`/`apron` libs in `/home/hoskinson/.local/opt/jasmin-2026.09.0/lib/` (`ldd` cleanly resolves `$ORIGIN/../lib/libapron.so`, `libap_ppl.so`, `libppl.so.14` + system `libmpfr.so.6`, `libgmp.so.10`).
  - **Live probe verified:** `~/.local/bin/jasminc -version`, `jasmin-ct --version`, `jasmin2ec --version`, `jasmin-checksafety --version` all output `Jasmin Compiler 2026.09.0` (native ELF 64-bit ARM `aarch64` PIE — zero QEMU needed; cross-compiles BOTH `-arch armv8a` and `-arch x86-64`!).
- **Both hosts lack `opam`/`ocaml`/`coqc`/`nix` globally**, so keeping all five `v2026.09.0` binaries self-contained in `~/.local/opt/jasmin-2026.09.0/` with `$ORIGIN/../lib` keeps builds deterministic and reproducible without system package mutation.

### 4.3 Empirical Live Verification Notes (`2026-12-01`)

- **Cross-host bit-identical x86-64 codegen:** Compiling the same ADX/BMI2 smoke kernel (`add256_x86` + `mul64x64_x86` + `muladd256_x86`) with `jasminc -arch x86-64` on `muninn` (native `aarch64` source build) and `huginn` (official `amd64` `.deb`) produced bit-identical assembly (`SHA-256 bb85f37794aae7d10a3aba2a4f04f486fbbb3d5e43266eadf5dd6b3287683656`), passing `jasmin-ct --doit` and `jasmin-checksafety` on both hosts and executing natively on `huginn` (`PASS`).
- **ARMv8-A live smoke & `mulu_64` confirmation:** `add256_arm64` (`ADDS`/`ADCS`/`ADC`) and 32-bit-split `mul64x64_arm64` passed `jasmin-ct --arch=armv8a --doit`, compiled via `jasminc -arch armv8a`, extracted via `jasmin2ec --arch=armv8a` (`JModel_armv8a`), and executed natively on `muninn` (`PASS`). Probing `hi, lo = a * b;` empirically confirmed the `armv8a_lowering.v` finding with exit `1`: `asmgen: assemble_sopn.pseudo_op: unexpected operator mulu_64`.
- **Negative CT control & modern `v2026.09.0` syntax:** Function-level `#[ct = "secret * public -> secret"]` is required in `v2026.09.0` (bare `#secret`/`#public` in parameter lists is a parse error, deprecated in PR #1279). A leaky branch on `secret` was rejected on both `muninn` and `huginn` (`--arch=armv8a` and `--arch=x86-64`) with exit code `1` (`constant type checker: s has type secret it needs to be public`).
- **x86-64 `#MULX` register-allocation quirk:** `#MULX(a, b)` pins its first operand to `RDX` (SysV arg 3); an export function receiving `(rp, a, b)` must commute to `#MULX(b, a)` or copy after arg 3 dies to avoid register-allocation failure.
- **ARMv8-A multi-limb subtraction workaround:** Without `SBC`/`SBCS`, constant-time subtraction can be expressed branchlessly as two's-complement `a + (~b) + 1` using `MVN` + `ADDS`/`ADCS`.

