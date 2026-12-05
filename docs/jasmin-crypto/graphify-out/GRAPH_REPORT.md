# Graph Report - jasmin-crypto  (2026-12-01)

## Corpus Check
- Corpus is ~15,923 words - fits in a single context window. You may not need a graph.

## Summary
- 36 nodes · 58 edges · 6 communities
- Extraction: 91% EXTRACTED · 9% INFERRED · 0% AMBIGUOUS · INFERRED: 5 edges (avg confidence: 0.91)
- Token cost: 0 input · 0 output

## Community Hubs (Navigation)
- Jazzline, Multi-Limb Curves & ARMv8-A Gap
- Hardware DOIT/DIT & Constant-Time TCB
- Jasmin Language, ITree Coq & EasyCrypt
- Speculative CT, selSLH & Spectre-RSB
- Jasmin v2026.09.0 Dual-Arch Backends
- Selune CAG Gates & Carry Chains

## God Nodes (most connected - your core abstractions)
1. `Jasmin v2026.09.0 Compiler Release (2026-09-30)` - 6 edges
2. `Jasmin Language (Assembly in the Head)` - 5 edges
3. `The Last Mile (IEEE S&P 2020 / arXiv:1904.04606)` - 5 edges
4. `Jazzline Composable Verification (ACM CCS 2025)` - 5 edges
5. `x86-64 Backend (SysV AMD64, BMI2/ADX, SLH, Safety)` - 5 edges
6. `formosa-25519 4x64 MULX/ADCX/ADOX Pattern` - 5 edges
7. `Selune P-256 Montgomery & secp256k1 Solinas Blueprints` - 5 edges
8. `Non-Upgradable Evidence Lattice (L0-L3)` - 4 edges
9. `Cryptographic Hard-Gate Checklist (CAG-01..CAG-36)` - 4 edges
10. `Constant-Time Preservation & TCB Boundary` - 4 edges

## Surprising Connections (you probably didn't know these)
- `Selune Jasmin Cryptographic Knowledge Base` --references--> `Jasmin v2026.09.0 Compiler Release (2026-09-30)`  [EXTRACTED]
  README.md → sources/05-jasmin-2026-09-compiler-and-armv8a.md
- `Non-Upgradable Evidence Lattice (L0-L3)` --references--> `Constant-Time Preservation & TCB Boundary`  [EXTRACTED]
  README.md → sources/02-the-last-mile-sp2019.md
- `Explicit Carry Flags (reg bool cf, of)` --conceptually_related_to--> `Cryptographic Hard-Gate Checklist (CAG-01..CAG-36)`  [INFERRED]
  sources/01-jasmin-ccs2017.md → README.md
- `Intel DOITM & ARM PSTATE.DIT (Trust Boundary A4)` --references--> `Cryptographic Hard-Gate Checklist (CAG-01..CAG-36)`  [EXTRACTED]
  sources/04-lets-doit-and-speculative-ct-2025.md → README.md
- `Zero-Copy C ABI Static Link (libmbcrypto.a) & -stack-zero` --references--> `Cryptographic Hard-Gate Checklist (CAG-01..CAG-36)`  [EXTRACTED]
  sources/06-formosa-libjade-and-ecc-implementations.md → README.md

## Hyperedges (group relationships)
- **x86-64 4x64 ADX/BMI2 Verified Field Arithmetic Pipeline** — sources_05_jasmin_2026_09_compiler_and_armv8a_x86_64_backend, sources_06_formosa_libjade_and_ecc_implementations_formosa_25519_mulx, sources_06_formosa_libjade_and_ecc_implementations_libjbn_montgomery, sources_03_jazzline_ccs2025_cryptoline_smt_cas, sources_06_formosa_libjade_and_ecc_implementations_c_abi_stack_zero [INFERRED 0.95]
- **Hardware DOIT/DIT, Selective SLH, and Spectre-RSB Constant-Time Defense Stack** — sources_04_lets_doit_and_speculative_ct_2025_lets_doit, sources_04_lets_doit_and_speculative_ct_2025_intel_doitm_arm_dit, sources_04_lets_doit_and_speculative_ct_2025_sct_preservation, sources_04_lets_doit_and_speculative_ct_2025_selective_slh, sources_04_lets_doit_and_speculative_ct_2025_spectre_rsb_return_tables, sources_05_jasmin_2026_09_compiler_and_armv8a_jasmin_ct_cli [EXTRACTED 1.00]
- **ARMv8-A v2026.09.0 Honest Verification & Dual-Track Envelope** — sources_05_jasmin_2026_09_compiler_and_armv8a_armv8a_backend, sources_05_jasmin_2026_09_compiler_and_armv8a_armv8a_missing_umulh, sources_05_jasmin_2026_09_compiler_and_armv8a_itree_semantics, sources_06_formosa_libjade_and_ecc_implementations_selune_curve_blueprints, readme_evidence_lattice_l0_l3 [EXTRACTED 1.00]

## Communities (6 total, 0 thin omitted)

### Community 0 - "Jazzline, Multi-Limb Curves & ARMv8-A Gap"
Cohesion: 0.29
Nodes (7): Non-Upgradable Evidence Lattice (L0-L3), CryptoLine Dual SMT Range + Singular CAS Engine, Jazzline Composable Verification (ACM CCS 2025), Certified Trace-Preserving Simplification (Theorems 1-5), X25519 4x64 MULX & X-Wing Hybrid KEM Verification, formosa-25519 4x64 MULX/ADCX/ADOX Pattern, libjbn Parameterized 4-Limb Montgomery Templates (fp_mont@fp.jinc)

### Community 1 - "Hardware DOIT/DIT & Constant-Time TCB"
Cohesion: 0.32
Nodes (6): Constant-Time Preservation & TCB Boundary, The Last Mile (IEEE S&P 2020 / arXiv:1904.04606), Intel DOITM & ARM PSTATE.DIT (Trust Boundary A4), Let's DOIT HW/SW Timing Contract (TCHES 2025), jasmin-ct v2026.09.0 CLI & Function-Level #[ct] Contracts, Formosa libjade Verified Cryptographic Library

### Community 2 - "Jasmin Language, ITree Coq & EasyCrypt"
Cohesion: 0.40
Nodes (6): Coq-Verified Jasmin Compiler Correctness, EasyCrypt Extraction (jasmin2ec), Jasmin Language (Assembly in the Head), Jasmin Automated Safety Checker (Apron + PPL), EasyCrypt Game-Hopping Equivalence Proofs, Interaction-Tree (ITree) Compiler Correctness Proof

### Community 3 - "Speculative CT, selSLH & Spectre-RSB"
Cohesion: 0.40
Nodes (4): Preservation of Speculative CT by Compilation (POPL 2025), Selective Speculative Load Hardening (selSLH), Spectre-RSB Return-Table Mitigation (ASPLOS 2025), Zero-Copy C ABI Static Link (libmbcrypto.a) & -stack-zero

### Community 4 - "Jasmin v2026.09.0 Dual-Arch Backends"
Cohesion: 0.83
Nodes (4): ARMv8-A Backend (AAPCS64, 43 Scalar Mnemonics, PR #1541), Live Dual-Host Install: muninn (aarch64) & huginn (x86_64), Jasmin v2026.09.0 Compiler Release (2026-09-30), x86-64 Backend (SysV AMD64, BMI2/ADX, SLH, Safety)

### Community 5 - "Selune CAG Gates & Carry Chains"
Cohesion: 0.67
Nodes (3): Cryptographic Hard-Gate Checklist (CAG-01..CAG-36), Selune Jasmin Cryptographic Knowledge Base, Explicit Carry Flags (reg bool cf, of)

## Knowledge Gaps
- **1 isolated node(s):** `Certified Trace-Preserving Simplification (Theorems 1-5)`
  These have ≤1 connection - possible missing edges or undocumented components. (Counts symbols only; 1 node(s) total have ≤1 connection when file, concept and rationale nodes are included.)

## Suggested Questions
_Questions this graph is uniquely positioned to answer:_

- **Why does `x86-64 Backend (SysV AMD64, BMI2/ADX, SLH, Safety)` connect `Jasmin v2026.09.0 Dual-Arch Backends` to `Jazzline, Multi-Limb Curves & ARMv8-A Gap`, `Jasmin Language, ITree Coq & EasyCrypt`, `Speculative CT, selSLH & Spectre-RSB`?**
  _High betweenness centrality (0.171) - this node is a cross-community bridge._
- **What connects `Certified Trace-Preserving Simplification (Theorems 1-5)` to the rest of the system?**
  _1 weakly-connected nodes found - possible documentation gaps or missing edges._
- **Why does `Jasmin Language (Assembly in the Head)` connect `Jasmin Language, ITree Coq & EasyCrypt` to `Hardware DOIT/DIT & Constant-Time TCB`, `Selune CAG Gates & Carry Chains`?**
  _High betweenness centrality (0.150) - this node is a cross-community bridge._
- **Why does `Non-Upgradable Evidence Lattice (L0-L3)` connect `Jazzline, Multi-Limb Curves & ARMv8-A Gap` to `Hardware DOIT/DIT & Constant-Time TCB`, `Selune CAG Gates & Carry Chains`?**
  _High betweenness centrality (0.143) - this node is a cross-community bridge._