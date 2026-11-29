# Quint + Veil + Lean 4 Verification Basis Guide

**Date**: 28 November 2026  
**Upstream sources studied** (raw third-party copies are omitted from this distribution; see [`THIRD_PARTY_NOTICES.md`](../../THIRD_PARTY_NOTICES.md)):
- Documentation & announcement: `https://quint.sh/posts/quint-and-lean`, `https://veil.dev`, `https://quint-lang.org/docs/{lang,builtin,language-basics}`
- Repositories: `https://github.com/informalsystems/quint/tree/v0.35.0` (Apache-2.0 License) and `https://github.com/verse-lab/veil/tree/57447722e7f25f06c75cff8735d10d41697afc14` (Apache-2.0 License).

---

## 1. Host Readiness (Pinned in `toolchain.lock`)

| Component | Required by Quint v0.35.0 + Veil 2.0 | Installed & Pinned Version | Status |
|---|---|---|---|
| **Lean 4** | `leanprover/lean4:v4.35.0` | `4.35.0` (`eb6cafb7290e8bd5f2937522d8d804f58f02bafc`) | Ready |
| **Quint CLI** | `v0.35.0` (released 27 Nov 2026) | `0.35.0` | Ready (`quint veil install` completed) |
| **Veil 2.0** | `verse-lab/veil @ 57447722e7f25f06c75cff8735d10d41697afc14` | `2.0` (`57447722e7f25f06c75cff8735d10d41697afc14`, Lake workspace ready) | Ready |

---

## 2. Architecture: Embedding (Not Transpilation)

Quint v0.35.0 **embeds** `.qnt` specifications directly into Lean 4 via Veil 2.0 rather than transpiling to a second editable copy:

```lean
module
public import Quint

quint_module "commit_queue.qnt" (main := commit_queue) (invariants := [inv_no_bad_accepted_revision])

#gen_steps

theorem inv_no_bad_accepted_revision_holds : holds% inv_no_bad_accepted_revision := by
  sorry

end commit_queue
```

### How the Pipeline Works Internally (`lean/Quint/*.lean`)
1. `quint_module` invokes `quint compile --target json --flatten=false --init ... --step ...` via stdout to a temp file (avoiding Node's 64 KiB pipe truncation).
2. `Quint/IR.lean` & `Quint/Resolve.lean` decode the Quint IR and resolve module instances.
3. `Quint/Builtins.lean` (`@[expose] public`) defines executable, extensional Lean semantics (`Std.ExtTreeSet`, `Std.ExtTreeMap`, `List`, `String`, `Option`).
4. `Quint/Embed.lean` generates Lean types/defs + one Veil action per step branch; `Quint/Smt.lean` scalarizes records/sums/sets/maps when `(smt := true)` is requested.
5. `Quint/Cache`: `quint verify` compiles the `quint_module` into a cached `.olean` keyed by `(compiled spec, options, Quint lib)` — subsequent proof checks reuse the `.olean` in seconds (e.g., 105 s first load → 6 s recheck on Raft).
6. **`Quint/ProofAudit.lean` (41-line trusted auditor)**: Runs in a separate Lean process, loads the compiled proof module and a clean obligation module (importing only the spec + `Quint`), verifies `isDefEq proofInfo.type expectedInfo.type`, and inspects `collectAxioms proof`. Automatically rejects:
   - Any modified theorem statement;
   - Any `sorry` or non-standard axiom outside `[propext, Classical.choice, Quot.sound]` (unless `--trust-smt` is explicitly passed);
   - Any tampered `quint_module` options (only `invariants`, `temporalProps`, `smt`, `declared` may vary);
   - Any compilation error in any imported helper file.

---

## 3. Five Verification Modes & Exact Commands (`quint v0.35.0`)

| Mode | Command | What It Establishes | Trust Surface |
|---|---|---|---|
| **1. Compiled Explicit-State Model Checking** | `quint verify <spec> --backend veil --main <inst> --invariants <invs> --search-observations` | Invariants/observations hold on **every reachable state** of the fixed instance (faster than TLC on 3/4 large benchmarks; search itself verified in Lean) | Quint parser/typechecker, Lean embedding, Veil MC, Lean/C compilers |
| **2. Temporal Model Checking** | `quint verify <spec> --backend veil --main <inst> --temporal <prop> --no-invariant` | TLA+ temporal property (with stuttering + `weakFair`) holds on all executions of the fixed instance | Same as Mode 1 |
| **3. Bounded Symbolic SMT Check** | `quint verify <spec> --backend veil --main <main> --invariants <invs> --symbolic --max-steps 8` | Holds for **every value of constants** up to `max-steps` transitions | Embedding, Veil SMT encoding, cvc5 |
| **4. Parameterized Induction + `#updr` Synthesis** | `quint verify <spec> --backend veil --main <main> --synthesize-invariant <inv>` then `--inductive-invariant '<conj>' --invariants <inv>` | Holds in **every reachable state for any constant size** (IC3/PDR synthesizes strengthening clauses and certifies them with Lean's kernel!) | Embedding, Veil, SMT solver (`#updr` certifies Lean clauses on standard axioms; Quint translation re-check trusts SMT) |
| **5. Audited Lean 4 Proof (`--proofs`)** | `quint verify <spec> --backend veil --main <main> --proofs <file> --invariants <invs> [--temporal <props>] [--trust-smt]` | **Machine-checked Lean proof** for every constant size (`holds% p` or `holds_temporal% q`) | **Smallest trust surface**: Quint IR/embedding + Veil defs + **Lean 4 kernel** (standard 3 axioms only without `--trust-smt`; optionally double-checkable with `con-leche`) |
| **6. Pure Function Theorems (`quint_library`)** | `lake env lean <Proof.lean>` (with `quint_library "lib.qnt" (main := M)` + `#print axioms`) | Universal contract over all arguments of a pure Quint function; reusable across every `quint_module` that imports it | Quint embedding + Lean 4 kernel |

---

## 4. Writing Short, Agent-Friendly Lean Proofs (The `#gen_steps` + `grind` Playbook)

From `skills/quint-verification/references/lean-proofs.md` (which cut a 50-invariant Raft proof from 13,448 lines down to **3,386 lines**, closing 101/202 lemmas with single `grind` calls):

1. **Default Route — Step Induction (`#gen_steps`, NO `(smt := true)`)**:
   - Start every Lean file holding string sets/maps with **`module` + `public import Quint`** (avoids Veil unfolding `compare` past heartbeat limits outside Lean's module system!).
   - Place `#gen_steps` immediately after `quint_module`. It emits `Initial th s`, `Step th s s'` (one constructor per action with `nondet` picks and guards), and `reachable_induction`.
   - Group strengthening invariants into a named `structure Inv` (avoid positional tuple `h.2.2.2.1` chains!). State map-domain equations elementwise (`∀ p, p ∈ s.stages ↔ p ∈ ps`) because `grind` operates on membership, not set equality.
   - Prove `inv_init` (`cases h; constructor <;> grind`) and `inv_step` (`rcases h with ...; cases hs <;> constructor <;> grind`), then close `p_holds : holds% p` with `reachable_induction`. Zero SMT trust needed!
2. **Scaling to Large Specs**:
   - Split multi-file proofs: ONE base file has `quint_module` + `#gen_steps`; helper files `import Base` and re-open with `veil module M ... end M` (prevents `failed to canonicalize instance`!).
   - Group invariants into layered `structure` concerns, prove monotone growth lemmas once over `Step`, write a frame lemma + one-line macro per group (closed ~200/288 cases in Raft!).
   - Open `take(f(state, ...))` steps with `open_take`, `open_step f`, `open_some f`.
   - Give `grind` explicit hints in order: `grind [D]` → `grind [D, L]` → `simp_all [D] <;> grind [L]`. State `∀` witnesses with `have` before calling `grind`; split any `grind` taking > a few seconds.
3. **SMT Hybrid Route (`(smt := true)` + `#gen_theorems`)**:
   - Use only when `grind` leaves hard first-order goals. Set `set_option veil.smt.trust false` **above** `quint_module` if kernel-checked `lean-smt` replay is required (else pass `--trust-smt`).
   - Add explicit map-key domain invariants (`val stagesDomain = stages.keys() == participants`) because missing keys are unspecified in the SMT encoding.
   - Discharge any leftover VC manually via `prove_veil_invariant_goal <action> <inv> using wp by ...` and finish with `holds_by_invariants`.
   - **Important**: Veil SMT commands require `lake build` (`lake env lean` cannot load `cvc5`'s native library).
4. **Temporal & Liveness Proofs (Lentil + `Quint.Liveness`)**:
   - Define an integer `val rank` in the Quint spec and model check `rank >= 0` first.
   - Use `prove_temporal_by [prop]` with `leads_to_by_rank`, `wf1_inv`, `eventually_of_leads_to_not`, `or_and_implies`, `unveil_temporal`, `split` (on `if` terms before `omega`/`grind`), and close with `theorem prop_holds : holds_temporal% prop := by holds_by_temporal_proof`.

---

## 5. Key Quint Spec Authoring Constraints for Smooth Veil/Lean Proofs

To make our `spec/commit_queue.qnt` and `spec/cell_lifecycle.qnt` immediately provable in Veil/Lean (for M9 and future formal proofs):
- **Avoid Veil/Quint reserved tokens** as field/module/var names: `temporal`, `action`, `theory`, `pick`, `distinct`, `type`.
- **Keep a parameterized main module** (e.g., `module commit_queue` with `const` parameters) separate from concrete finite instances (e.g., `module commit_queue_3 { import commit_queue(...).* }`) so model checking runs on the instance while induction & Lean proofs quantify over **every** value of the constants!
- **For SMT / `#updr` compatibility** (if using `(smt := true)`): avoid sets-of-sets, sets-of-maps, maps keyed by sums-with-payloads, general list folds, unchecked symbolic list indices, or `size` of unknown sets. (The `#gen_steps` + `grind` route handles full `Std.ExtTreeSet`/`Std.ExtTreeMap`/`List` directly without SMT encoding limits!)
- **Always label evidence honestly** using Quint-verification's strict vocabulary (matching our Section 8 no-upgrade rule!): `tested` (simulation) ≠ `checked` (model checking) ≠ `bounded` (symbolic k-steps) ≠ `proved` (induction or Lean).

---

## 6. Direct Basis for Our MoonBit Agentic Platform Lean Work

Our immediate Lean verification roadmap built on this foundation:
1. **Pilot Target 1 (M9 — Commit Safety)**: Embed `spec/commit_queue.qnt` with `quint_module` + `#gen_steps` and prove `inv_no_bad_accepted_revision_holds : holds% inv_no_bad_accepted_revision` and `inv_cancelled_never_publishes_holds : holds% inv_cancelled_never_publishes` on Lean's 3 standard axioms (`propext`, `Classical.choice`, `Quot.sound`), audited by `quint verify --backend veil --proofs`.
2. **Pilot Target 2 (Worktree Cell GC Safety)**: Embed `spec/cell_lifecycle.qnt` and prove that no `Running` cell with a live lease is ever `Sealed` or `Reclaimed` (`holds% inv_no_live_cell_reclaimed`) and that submitted candidates survive worktree deletion (`holds% inv_submitted_work_preserved`).
3. **Pure Kernel Function Proofs (`quint_library`)**: Prove canonical read-set subset/conflict-detection and status no-upgrade monotonicity laws once via `quint_library` and reuse them across both system proofs.
4. **Integrate `ProofAudit.lean` into `libs/validate` & `libs/evidence`**: Emit `moonbit-evidence/1` records with `method: "quint-veil-lean"`, recording the exact axiom list and trusted surface (`lean-kernel` vs `lean-smt-trusted`), while keeping Lean strictly off the commit critical path (fail-open to lower-tier evidence when unavailable, per Sec 22).
