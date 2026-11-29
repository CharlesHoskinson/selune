# Ultrafast & Next-Gen SMT Solvers (2025–2026 Landscape)

**Retrieved via `scrapling` & `gh` on 28 November 2026**  
**Archived raw data**: `~/moonbit-agentic-platform/docs/smt-solvers-study/raw/` (SMT-COMP 2026 & 2025 results/participants, 2025–2026 arXiv papers, solver homepages, and GitHub stats).

---

## 1. SMT-COMP 2026 Overall Track Winners (Published 25 July 2026)

| Track | Overall Winner | 24-Second Sprint Winner | Notable Breakthroughs |
|---|---|---|---|
| **Single Query** | **cvc5** (`40.37`) | **cvc5** (`28.49`) | `cvc5-cvc5-xyz` won UNSAT (`13.58`); `Bitwuzla-MachBV` won `QF_Bitvec` (2,495 solved); `QiuQi` crushed `QF_LinearIntArith` (1,807 solved); `Yices2` won `QF_LinearRealArith` & 24s `QF_LIA`; `Z3-Noodler` & `OSTRICH 2.1` led `QF_Strings` |
| **Incremental** | **cvc5** (`40.38`) | **cvc5** (`19.89`) | `Bitwuzla` won `Equality+MachineArith` |
| **Parallel Track** | **Bitwuzllob** (`0.65`) | **Yices2** (`0.068`) | **`Bitwuzllob`** (Mallob + Bitwuzla) won `QF_Bitvec` & UNSAT; **`z3-parallel`** (FMCAD 2026) won `QF_Equality+LinearArith` & `QF_LinearRealArith`; **`OpenSMT-SMTS`** won `QF_LinearIntArith` & Parallel SAT; **`Yices2`** won `QF_NIA` & `QF_NRA` |
| **Model Validation** | **cvc5** (`28.26`) | **cvc5** (`22.88`) | `Bitwuzla` led `QF_Bitvec` & `QF_ADT+BitVec`; Lean 4's **`bv_decide`** (`Leanwuzla`) placed right behind `Bitwuzla` & `cvc5` in `QF_Bitvec` (`3.06`) with kernel-checked proofs! |
| **Unsat Core** | **cvc5** (`26.30`) | **cvc5** (`17.69`) | `z3-BooledASS` & `Yices2` led `QF_NRA`; `OpenSMT` led `QF_LRA` |

---

## 2. The Fastest & Newest Solvers (2025–2026)

### A. Parallel / Multicore Speed Kings (Brand-New in 2026)
1. **`Bitwuzllob`** (Dominik Schreiber, Aina Niemetz, Mathias Preiner — **SMT-COMP 2026 Parallel Track Overall Winner**)
   - Combines **Mallob** (massively parallel SAT portfolio/clause-sharing scheduler) with **Bitwuzla**. Dominates hard bitvector/machine-arithmetic formulas across multicore hosts.
2. **`z3-parallel`** (Ilana Shapiro, Sorin Lerner, Nikolaj Bjørner — **FMCAD 2026**, `arXiv:2606.08852`)
   - Replaces static cube-and-conquer with a **dynamic binary partition tree** steered by live VSIDS statistics, **core-guided CDCL pruning** of subtrees, **online backbone detection**, and eager terminate-on-demand. Won `QF_Equality+LinearArith` and `QF_LinearRealArith` in SMT-COMP 2026 Parallel Track.
3. **`OpenSMT-SMTS`** (`usi-verification-and-security/SMTS` + `opensmt`)
   - Parallel portfolio + partitioning over lightweight C++ `OpenSMT`. Won **Parallel Track SAT** overall and **`QF_LinearIntArith` Parallel** in SMT-COMP 2026.
4. **`Bitwuzla-BV_Parti`** (Mengyu Zhao, Zhenghang Xu, Shaowei Cai)
   - Dedicated bitvector-level parallel partitioning on top of Bitwuzla; runner-up to `Bitwuzllob` in Parallel `QF_Bitvec`.

### B. New & Breakout Theory Specialists (2025–2026)
5. **`Bitwuzla` & `Bitwuzla-MachBV`** (`bitwuzla/bitwuzla`, C++, ★419, pushed Nov 2026)
   - Still the undisputed sequential speed king for **bitvectors, floating-point, arrays, and UF**. `Bitwuzla-MachBV` solved **2,495** `QF_Bitvec` benchmarks (+17 over base Bitwuzla 0.9.1) in SMT-COMP 2026.
6. **`bv_decide` / `Leanwuzla`** (`hargoniX/Leanwuzla`, Lean 4 + CaDiCaL/LRAT, pushed Oct 2026)
   - **Directly relevant to our Lean 4 work!** Henrik Böving, Siddharth Bhat, Clark Barrett, Tobias Grosser entered Lean 4's verified bitblaster into SMT-COMP 2026 `QF_Bitvec` Model Validation (`3.06`, close behind Bitwuzla `3.21` and cvc5 `3.15`) — producing **Lean-kernel-checked proofs** via LRAT certificates!
7. **`QiuQi` (`MIXSolver`)** (`YZhang322/QiuQi-for-SMT-COMP-2026`)
   - Surprise **SMT-COMP 2026 `QF_LinearIntArith` winner** (1,807/1,965 solved, beating OpenSMT 1,710 and Yices2 1,701 by ~100 benchmarks) in both sequential and parallel tracks.
8. **`primo`** (Mikoláš Janota & Jan Jakubův — **`arXiv:2609.16706`**, Sep 2026)
   - *"Vibe-Coded and Tuned: A State-of-the-Art SMT Solver for QF-LRA"* — a newly built, systematically profiled & tuned `QF_LRA` solver that **outperformed the SMT-COMP 2026 `QF_LRA` winner (`Yices2`)**!
9. **`Yices2` (`v2.8.0`) & `YicesQS`** (`SRI-CSL/yices2`, C, ★494, pushed Nov 2026)
   - Blistering low-latency C solver: **#1 in 24-second sprint** on `QF_LIA`, `QF_LRA`, AND Parallel Track overall; won `QF_NIA` and `QF_NRA` Parallel; `YicesQS` adds fast quantifier solving.
10. **`StageSAT`** (`arXiv:2601.04492`, Jan 2026)
    - **5–10× faster** than bit-precise SMT solvers on **satisfiable floating-point** formulas (99.4% recall, 0% false SAT) via 3-stage numerical/ULP²/lattice optimization.
11. **`Z3-Noodler` & `OSTRICH 2.1`** (`VeriFIT/z3-noodler`, `uuverifiers/ostrich`, `arXiv:2506.14363`)
    - Automata/transducer string solvers dominating `QF_Strings` (top 2 single-query contributions in SMT-COMP 2026!).
12. **`Amaya`** (`VeriFIT/amaya`, pushed Nov 2026) & **`colibri2`** (`colibri.frama-c.com`, OCaml)
    - `Amaya`: fast automata-based Presburger arithmetic solver. `colibri2`: constraint-programming + SMT solver built natively for **Why3 / Frama-C** (already in MoonBit's bundled Why3 `provers-detection-data.conf`!).
13. **Emerging Rust & Minimal Solvers (2026)**:
    - **`Roole`** (`onderjan/roole`, Jan Onderka & **Armin Biere**, Rust) — new Rust bitvector SMT solver (paired with `blazing-smtlib` / `BSmtLib`, **`arXiv:2611.00185`**, Oct 30, 2026 — blazing-fast SMT-LIB parser for **Rust and Lean**!).
    - **`plat-smt`** (`dewert99/plat-smt`, Rust, SMT-COMP 2026), **`Sundance-SMT`** (`yaspar-org/Sundance-SMT`, program verification), **`Xolver`** (`fuqi-jia/Xolver`, C++), **`ordeal`** (`pulseengine/ordeal`, Rust self-proving SMT), **`nixie`** (pure-Rust Z3 reimplementation).
14. **Agent-Tuned & Proof-Checking Accelerators (Nov 2026)**:
    - **Agent-Guided SMT Tuning (`arXiv:2611.20484`, 15 Nov 2026)**: LLM agents tuned `cvc5` across 13 divisions, beating official `cvc5` in **10/13 SMT-COMP 2026 divisions** (+7.8% geomean under 24s cutoff) — a technique we can run directly inside our MoonBit Agentic Platform!
    - **Proof Checkers (`ufmg-smite/carcara` in Rust, `cvc5/ethos` in C++)**: Ultra-fast Alethe & CPC proof checkers bridging SMT solvers to Lean 4 (`lean-smt`).

---

## 3. Practical Fit for Our Stack (`moon prove` + Quint/Veil/Lean 4 on `linux-aarch64`)

| Target Engine | Already Installed on `muninn` | Highest-Leverage Next Additions |
|---|---|---|
| **MoonBit `moon prove` (Why3 1.7.2)** | **`Z3 5.3.3`**, **`cvc5 1.4.2`** (both live!) | **1. `Yices2 2.8.0`** (fastest 24s arithmetic/EUF sprint, natively supported by bundled Why3 `provers-detection-data.conf`!), **2. `Alt-Ergo 2.6.3` / `Colibri2`** (native Why3 OCaml provers great for polymorphic algebraic data types & program VCs), **3. `Vampire`** (first-order quantifier hammer supported by bundled Why3!) |
| **Quint v0.35.0 + Veil 2.0 + Lean 4.35** | **Veil 2.0 + `cvc5` (`lean-cvc5`) + `lean-smt` + `grind`** (1293/1293 built!) | **1. `bv_decide` (Lean 4 builtin / `Leanwuzla`)** for bit-precise machine-integer proofs with kernel checking, **2. `BSmtLib` (`arXiv:2611.00185`)** for fast SMT-LIB parsing in Lean, **3. `carcara`** for fast Alethe proof verification |
| **Multicore Portfolio (20-core `muninn`)** | Sequential `z3` + `cvc5` | **Parallel portfolio wrapper** racing `cvc5` + `z3` + `yices2` + `bitwuzla` (or `z3-parallel` / `Bitwuzllob`) with deterministic timeout & provenance recording in `libs/validate`! |
