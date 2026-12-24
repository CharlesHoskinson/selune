# MARS 1.1 — Trace Requirements to Proofs

The native compiler accepts MARS 1.0 and 1.1. See the [MARS 1.1 specification](../mars-next/spec/MARS-1.1.md) for production proof bindings, Diffo imports and differential conformance.

On Linux, `./bin/selune mars verify-ears-vectors libs/identity/corpus/ears_digest_vectors.json` checks requirement identifiers, heading slugs and statement digests against the published corpus. It binds the result to the bytes of the running executable and rejects a changed corpus. See [the lock update procedure](TOOLCHAIN-FACTS.md#2-moonbit-10-rc3-manifests-and-offline-builds).

> What the committed compiler in this tree (`28fdeb4c`, `2026-12-23`, MoonBit 1.0 RC3 `v1.0.0-rc3+59b6157b9`) provides:
>
> - `./bin/selune mars --help` prints `mars1 — Native MoonBit MARS 1.0/1.1 CLI`, and `./bin/selune mars --version` prints `mars1 1.1.0 (native MoonBit MARS 1.0/1.1 CLI; impl-proof lanes: lean_bv_decide, llvm_ct_smt, cbmc, binsec_rel, cryptoline, saw)`.
> - The committed binary is `mars1 1.1.0` (`binary_sha256_linux_x86_64 = 0e202c21cc7b599a37164cdf2b6cd47ae13674bb690dfa7ae351bd88987d3502`, reproducible on Linux x86-64 via `-Wl,-S`, `21/21` EARS reader conformance vectors on Linux x86-64).
> - Subcommands include `check`, `audit`, `freeze`, `migrate`, `prove`, `prove-all`, `coverage`, `status`, `emit-graph`, `emit-lean`, `diff`, `apply`, `self-test`, `verify-checklist`, `derive-proof-policy`, `prove-receipt`, `verify-proof-receipt`, `diffo`, and `verify-ears-vectors`, alongside release and QA helpers (`emit-consumer-receipt`, `emit-lattice-tables`, `check-lattice-drift`, `validate-pack`, `check-packaging`, `frozen-build`, `verify-frozen-builds`, `check-case-coverage`, `check-ffi-contracts`, `link-release`, `qa-suite`, and related dispatch entries in [`libs/mars/cmd/main.mbt`](../libs/mars/cmd/main.mbt)). There is no `mars build` subcommand.
> - Tracked ledgers at `28fdeb4c`: `34` `.mars` files (`21` with a `mars 1.0` header and `13` with a `mars 1.1` header). Historical baseline recorded on 2026-12-11 (when 30 ledgers were tracked: 26 `mars 1.0` and 4 `mars 1.1`): 29 ledgers passed `./bin/selune mars check <ledger> --fresh` with `0` diagnostics and `0` stale sources (1,542 rows), and `openspec/changes/jenevelle-v5/obligations_v5.mars` (113 rows) failed with `MARS-E057` errors from live `moon prove` results of `failed` and `timeout`.
>
> MARS 1.1 statement status (committed on `master`): a statement row carries only `open`, `claimed`, or `assumed` in source. The values `proved` and `refuted` are computed by audit, a proof binding carries an explicit direction, and `x-moonprove.status` with a verdict value is an error in a 1.1 ledger. `mars migrate --to 1.1` rewrites existing ledgers, `mars freeze` freezes obligations into a `mars-freeze/1` record, and a grammar test parses every tracked ledger.

## Follow One Requirement from Prose to Proof

Start with a single concrete requirement: **"A transfer must conserve tokens."**

1. **Write the requirement in prose.** Record it in Markdown (`spec.md`) or a structured DrWatt EARS manifest (`requirements.json`).
2. **Model allowed transitions in Quint.** Specify the state machine and invariant (`inv_conserved`) in Quint, then run bounded exploration or simulation (including deliberate buggy mutants) to catch design mistakes early.
3. **Embed the model in Lean via Veil.** Veil translates the compiled Quint IR into a Lean transition system (`quint_module`) so Lean can check an inductive proof over all reachable model states.
4. **Bind everything in MARS 1.1.** A `.mars` module links the hashed requirement sentence, the Quint source and compiled IR, empirical run records and the audited Lean proof declaration into one graph. The module flags drift the moment any input changes.
5. **Track code refinement separately.** Even after the model invariant is proved, connecting concrete implementation code to that model remains an explicit `OWED` obligation until a separate implementation-scope refinement proof passes kernel audit.

---

## Run Your First Check (Native MoonBit Compiler, Zero Python)

The canonical MARS compiler lives in [`libs/mars/`](../libs/mars/README.md) as a native **MoonBit 1.0 RC3** (`v1.0.0-rc3+59b6157b9`) toolchain (`mars1 1.1.0`, committed on `master`) with zero Python dependency. Invoke it via `./bin/selune mars` (which builds the native release binary automatically on first use) or build directly with `(cd libs/mars && moon build --frozen --target native --release --deny-warn cmd)`. Create a self-contained module anywhere in your checkout (for example, `inventory.mars`):

```text
mars 1.0
module Inventory version 1.0.0

requirement NextCount:
  status signature
  priority MUST
  subject count : `Nat`
  THE `count` SHALL PROVE `Nat.succ count ≠ count`
  conclusion `Nat.succ count ≠ count`
end
```

Run structural checking and status aggregation from the repository root:

```bash
./bin/selune mars check inventory.mars
./bin/selune mars status inventory.mars --json
```

Expected output:

```text
OK Inventory
```

```json
{
  "counts": {
    "MUST": {
      "implementation": {
        "owed": 1
      }
    }
  },
  "release_ready": false,
  "blockers": [
    "NextCount"
  ],
  "gates": [],
  "closure": {
    "unconditional": [],
    "under_premises": []
  }
}
```

The clause `status signature` states the exact theorem shape before writing any proof. MARS reports `NextCount` as `owed` and sets `"release_ready": false` until an audited Lean proof discharges it.

---

## Use MARS 1.1 Without Selûne

MARS 1.1 is **project-agnostic and language-agnostic**. You do not need Selûne's fact store, worktree cells, Quint or DrWatt to adopt it. MARS 1.1 is the current version and takes in the MARS 0.3 features (owner ruling 2026-12-11). The compiler binary is still named `mars1` and most tracked ledgers still start with `mars 1.0`, because the compiler accepts both dialects; see the box at the top of this guide for the exact version and help text.

- **Install:** `libs/mars/` is self-contained: build the standalone native MoonBit binary once with `(cd libs/mars && moon build --frozen --target native --release --deny-warn cmd)` (zero Python dependency). The Lean 4.36.0 kernel auditor ships directly inside `libs/mars/lean/MarsAudit.lean` and is resolved automatically before falling back to `mars-next/lean/MarsAudit.lean` or `MARS_AUDIT`. Inside this repository, `./bin/selune mars` builds and invokes the native binary automatically.
- **Minimal Markdown + Lean workflow:** Pair a plain Markdown spec (`spec.md`) with a `.mars` ledger (`standalone.mars`):

```markdown
# Inventory Spec
- INV-001: The counter shall always advance to a distinct successor value.
```

```text
mars 1.0
module Inventory version 1.0.0
source markdown "spec.md" ids INV-001

requirement NextCount:
  status signature
  priority MUST
  subject count : `Nat`
  THE `count` SHALL PROVE `Nat.succ count ≠ count`
  conclusion `Nat.succ count ≠ count`
  covers INV-001
end
```

```bash
./bin/selune mars check standalone.mars
./bin/selune mars coverage standalone.mars --json
```

Expected output:

```text
OK Inventory
[
  {
    "id": "INV-001",
    "uid": "INV-001",
    "module": "Inventory",
    "digest": null,
    "rows": ["NextCount"],
    "observations": [],
    "priorities": ["MUST"]
  }
]
```

### Per-Command Prerequisites

| Task | Command | Tools Required |
| --- | --- | --- |
| Parse, type/scope checks, Markdown coverage, diffs, deltas | `check`, `coverage`, `status`, `diff`, `apply`, `emit-graph`, `emit-lean` | MoonBit 1.0 RC3 (`libs/mars` native binary; zero Python) |
| Freshness on DrWatt digests, pinned files, `code_pin`, and live `x-moonprove` (grants **no** Lean/Veil proof credit) | `check FILE --fresh --format json` | Native `libs/mars` binary (+ `moon` when `x-moonprove` rows exist; optional `drwatt`) |
| Live `moon prove` discharge check on `x-moonprove` rows | `prove FILE [--format json]` / `check FILE --moonprove` | Native `libs/mars` binary + MoonBit (`moon prove` + Z3/CVC5) |
| Bounded/finite model search, mutant matrix, ITF replay | `check FILE --exercise --format json` | + Quint `0.35.0` (with Node runtime) & Veil `2.0` workspace |
| Independent Lean kernel proof & trust-budget audit (**only path that grants proof credit**) | `audit FILE` / `status FILE --audit --json` | + Lean `4.36.0`, bundled `libs/mars/lean/MarsAudit.lean`, & Lake (plus Veil workspace for `proof veil`) |
| Built-in regression suite & 10-step checklist | `self-test` / `verify-checklist CHECKLIST.TOML` | Native `libs/mars` binary (+ Quint `0.35.0`, Veil `2.0`, Lean `4.36.0`, DrWatt) |

To verify a Veil workspace before running escrow exercises or audits, confirm `quint --version` prints `0.35.0`, `lean --version` prints `4.36.0` and `quint verify --backend veil` resolves your Lake/Veil build directory (set `DRWATT` if the `drwatt` binary sits outside `$PATH`).

> **Linux resource-cap note:** On shared Linux hosts, wrap heavy `--exercise` or `audit` runs in a memory-capped scope (for example, `systemd-run --user --scope -p MemoryMax=12G -p MemorySwapMax=2G -- ./bin/selune mars ...`). Plain `./bin/selune mars` (or direct native binary) invocations work identically on Linux, macOS and WSL.

---

## Design & Soundness Rules

1. **Evidence discharges nothing**: Unit tests, simulations, ITF trace replays and even bounded finite-instance exhaustive model checks live in `evidence` blocks. They supply measured observations at declared bounds and **never** discharge a `requirement` proof obligation (`open`, `signature` or `stubbed`).
2. **Typed composition via `USES` and `subject`**: Every formal requirement names its quantified `subject` variables (`subject amount : \`Nat\``). When a downstream row declares `USES UpstreamRow`, MARS instantiates the upstream obligation as a typed hypothesis on shared subjects by exact name and type. When a row renames a subject, MARS instead requires an explicit `rebinds old to new "reason"` clause.
3. **Non-vacuity checks (`MARS-1.0-SPEC.md` lines 95–100)**:
   - **Witness (all `stubbed` rows):** Every `stubbed` proposition requires a witness declaration of type `∃ x, A₁(x) ∧ … ∧ Aₖ(x)` over its subjects, universal parameters and antecedents (with the empty conjunction being `True`). For a model invariant, a verified reachability witness inhabiting the embedded model and the same constraints may supply this check.
   - **Drop (every named `WHERE p`):** Each named `WHERE` premise requires a `drop p` countermodel under the same ambient assumptions. The countermodel exhibits inputs that **satisfy every remaining premise, falsify the omitted premise and falsify the row's asserted consequence**. For `WHERE funded : 0 < n` and consequence `n - 1 < n`, its type is `∃ n : Nat, ¬ (0 < n) ∧ ¬ (n - 1 < n)`, witnessed by `0`.
   - **Closed-proposition rejection:** Before closing quantifiers, MARS rejects **subject-independent conclusions**, reducible `True` or reflexive equalities (`1 = 1`) and **conclusions that merely repeat an antecedent** (including inside conjunctions).
   - **Explicit waiver:** The clause `trivial "<reason>"` waives non-vacuity checks for a deliberately closed or redundant fact. It keeps the main proof, fidelity, trust-budget and dependency checks.
   - **Literal provenance:** Raw natural-number literals in pinned propositions must appear in declared `constants` blocks (`extract` or `math`), checked via `#mars_literals`.
4. **Four-level non-upgradable closure lattice (`L0`–`L3`)**:

MARS enforces four strictly ordered closure ranks in `libs/mars/src/checker/checker.mbt` and reports each row's computed closure in `mars1 status --fresh --audit --json`. Lower-rank evidence never promotes to a higher rank, undeclared lanes or mismatched evidence kinds fail `mars1 check --fresh`, implementation `MUST` rows require backing evidence or an explicit gap waiver, and CT or self-verify obligations declare `GIVEN A4` or `GIVEN A5` assumption dependencies explicitly.

| Lattice Rank | Closure Tag | Qualifying Binding | What a Passing Check Establishes |
| --- | --- | --- | --- |
| **L0 — Empirical** | `open` (`evidence`) | `evidence` (`kind test`, `oracle-replay`, `ct-receipt`, `lab-run`, `conformance`) | Measured observations for pinned inputs and receipts. Never discharges `L1`, `L2`, or `L3`. |
| **L1 — Bounded Formal** | `bounded-verified` | `evidence` (`kind model-check` / `simulation` / `counterexample`) backed by pinned `quint` runs and killed mutants, or bounded `cbmc` (`unwind k`) | Safety invariants hold at declared bounds and every declared mutant triggers its expected violation. Never promotes to `L2` without total unwinding or exhaustive proof. |
| **L2 — Implementation Deductive** | `implementation-verified(<lane>)` | Live `x-moonprove` dual-prelude discharge (`default` + `--machine-int` on imported production symbols or refinement-bound mirrors) or verified Layer B receipts (`cryptoline`, `binsec_rel`, `cbmc` total, `saw`, `frama_c`) with declaration-aware `code_pin` | The pinned implementation symbol or compiled artifact satisfies its contract under a pinned solver (`toolchain.lock` `--why3-config`) and passing positive control. |
| **L3 — Kernel-Audited Proof** | `model-proved` / `implementation-proved` | ``proof veil `decl` from quint Q invariant inv`` or ``proof lean `decl` `` audited by `mars1 audit` + statement-bound `MarsAudit.lean` (`0 sorry`, standard core axioms only; native `bv_decide` stays native/negative-control only) | Discharges `scope model` (`model-proved`) or `scope implementation` (`implementation-proved`) rows with kernel-checked type equality and non-vacuity (`witness` + `drop`). |

5. **Declaration-aware and receipt-bound `code_pin` (`MARS-E056`)**:
   - Every `code_pin "<path>" sha256 "<64-hex>" symbol "<sym>"` checks both exact 64-hex lowercase SHA-256 equality on `<path>` and a real language declaration matching `<sym>` (`fn <sym>`, `pub fn <sym>`, `Type::method`, `struct <sym>`, `enum <sym>`, `let <sym>`, C function signature, or Lean `theorem`/`def`). Substring hits inside comments, string literals, or prose documentation fail with `MARS-E056`.
   - When an evidence or proof block cites a receipt carrying `source_digest`, `candidate_digest`, or `production_sources` for a pinned file, `mars1 check --fresh` verifies the `code_pin` digest matches the receipt's input digest so hash-only re-pinning cannot clear a stale receipt.
   - Every `witness` and `drop` identifier resolves against the pinned audit or receipt artifact; body-mutation controls live under explicit `mutant-control` entries separate from hypothesis-drop theorems.
   - Code-generation scaffolds (`emit-lean`) never emit `REJECTED-STUB` placeholders.

6. **Per-mutant `main` exercise semantics (`--exercise`)**:
   - In `quint` blocks, every `mutant` entry may point to a standalone `.qnt` file declaring its own module name (for example, `ecdsa_custody_m12_identity_from_label` or `silverfire_multicore_mtm1`) via a per-mutant `main` clause rather than reusing the clean model's module name.
   - During `./bin/selune mars check FILE --exercise`, MARS invokes Quint with each mutant's own `main` module and counts a kill strictly on exit code `1`, a `[violation]` line, and violation of the declared invariant set. Any `error: [QNT` diagnostic classifies as `tool-error` (never a kill), and running the clean model through the mutant path reports `survived`.

7. **Independent kernel audit (`MarsAudit.lean`)**:
   - Compiles expected proposition definitions in an independent module (with `loadExts := false`, isolated from candidate proof elaboration) and verifies kernel definitional equality against the actual Lean declaration under **rigid universe parameters** (same universe arity, symbolic level substitution).
   - Collects transitive logical axioms (`Lean.collectAxioms`) and unconditionally rejects `sorryAx` anywhere in the closure. The **default budget** permits only standard logical axioms (`propext`, `Classical.choice`, `Quot.sound`). Shipped Veil/Lean examples run under an explicit 78-entry `LeanRuntime` compiler-hook catalog (see excerpt below).
   - Audits executable attributes separately (`extern`, `implemented_by`, `unsafe`, `partial` and Lean 4.36.0 per-decision `native_decide` axioms) against explicit `trust` catalogs. Module `policy` prohibitions always override catalog allowances.
   - Emits typed `OWED` records on partial modules (`status signature`) without fabricating placeholders.
8. **Hash-bound external interoperability**:
   - **DrWatt EARS bindings**: `covers "<uuid>" digest "sha256-ears-utf8-v1:<hex>"` hashes `drwatt:requirement-statement:v1\0<UTF-8 statement>`. Editing one character of a requirement immediately flags every covering row `stale-source`. Legacy manifests without UUIDs bind via a SHA-256-pinned `identities` companion.
   - **OpenSpec governance deltas**: Changes to a `THE` clause require a pinned `ruling ID from "path" sha256 "<64-hex>"` in the base module and `authorized-by ID sha256 "<64-hex>"` directly after the `MODIFIED` block.
   - **Measured receipts & gate sidecars**: `evidence` with `label measured` requires `receipt "<path>" sha256 "<64-hex>" tree "<git-tree-oid>"` matching the single `TREE <oid>` line in the receipt. Review sidecars under `gates/*.json` bind to canonical `row_hash` and `module_sha256`.

---

## Syntax & Grammar Walkthrough

The normative grammar lives in [`mars-next/spec/GRAMMAR.ebnf`](../mars-next/spec/GRAMMAR.ebnf). Line endings normalize to LF, `--` starts comments and strings use JSON escaping. Lean terms use backticks (`` `...` ``, multiline allowed). Digests are 64-hex SHA-256 strings, and EARS digests use `"sha256-ears-utf8-v1:<64-hex>"`.

### File Headers & Directives

```text
mars 1.0
module TokenEscrow version 1.0.0

import Base from "base.mars" sha256 "<64-hex>"
lean-import EscrowFacts from "EscrowFacts.lean" sha256 "<64-hex>"
source drwatt "requirements.json"
source drwatt "../../../requirements.json" identities "identities.json" sha256 "<64-hex>"
source markdown "spec.md" ids CAT-001..CAT-004, CAT-010{A,B}
ruling D1 from "rulings/D1.md" sha256 "<64-hex>"
```

### The 8 Block Kinds

| Block Kind | Purpose | Key Fields |
| --- | --- | --- |
| `requirement` | Normative formal obligation linked to source requirements | `status` (`open\|signature\|stubbed\|blocked "<reason>"`), `priority` (`MUST\|SHOULD\|MAY`), `scope` (`model\|implementation`), `code_pin` / `x-code-pin.*`, `x-moonprove.{status,target}`, `subject`, `WHERE`, `USES`, `rebinds`, `THE ... SHALL PROVE\|REFUSE\|ACCEPT\|REFUTE\|CERTIFY\|DEFINE`, `conclusion`, `proof` (`lean` or `veil`), `witness`, `drop`, `trivial`, `trust`, `covers`, `role gap`, `owner`, `waiver` |
| `statement` | Named mathematical lemma or claim with lifecycle status | `status` (`open\|claimed\|assumed` in `mars 1.1` source; `proved` and `refuted` are computed by audit in `1.1` and accepted as legacy source values in `1.0`), `subject`, `lean`, `proof [PROVE\|REFUTE] lean`, `trust`, `covers`, `error` |
| `assumption` | External theorem or premise cited from literature/specs | `cites`, `version`, `theorem`, `proposition`, `instantiation`, `subject`, `error` |
| `trust` | Explicit logical-axiom and codegen-hook allowance catalog | `admits`, `smt ... trusted\|replayed`, `model-checker ... bounded`, `compiler native_decide`, `axiom`, `flag extern\|implemented_by\|unsafe\|partial` |
| `constants` | Provenance-checked numeric literals permitted in propositions | `extract NAME from "file:line" sha256 "<64-hex>"`, `math 0, 1` |
| `quint` | Pinned Quint model, compiled IR, Veil proofs, and mutant matrix | `file`, `main`, `version`, `checks`, `ir`, `proofs`, `witness`, `state-constraint`, `mode` (`bounded\|exhaustive\|simulation`), `bounds`, `models`, `conjunction`, `mutant ... expect violates` |
| `evidence` | Empirical run, bounded finite-instance search, simulation, counterexample, or conformance trace | `kind` (`model-check\|simulation\|test\|key-check\|lab-run\|counterexample\|conformance\|x-*.*`), `label` (`measured\|derived\|design\|historical`), `tool`, `backs`, `receipt ... sha256 ... tree`, `refutes`, `itf`, `conforms ... trace-dir ... runner` |
| `policy` | Module-wide prohibitions that override any trust catalog | `THE MODULE SHALL NOT USE \`term\``, `THE MODULE SHALL NOT DECLARE axioms`, `THE MODULE SHALL NOT DEPEND ON \`term\`` |

### Creating Pinned Quint IR & Moving `stubbed` to `model-proved`

Before binding a `quint` block, compile the Quint IR in the exact Vein/Veil profile and hash its raw stdout bytes (including trailing newline):

```bash
quint compile --target json --flatten=false --main token_escrow \
  --init init --step step \
  --invariant inv_conserved,inv_nonnegative,inv_receipted,inv_all \
  token_escrow.qnt > escrow.ir.json

sha256sum token_escrow.qnt escrow.ir.json token_escrow_proofs.lean
```

Pin those digests in the `quint` block and bind each `proof veil` row with `status stubbed`. Then run `./bin/selune mars audit obligations.mars` (or `status --audit --json`) to promote passing model rows from source `status stubbed` to computed graph status `model-proved`.

### Excerpt 1: Quint Model, Mutant Matrix & Veil Binding

> **Excerpt** from [`mars-next/examples/token_escrow/obligations.mars`](../mars-next/examples/token_escrow/obligations.mars) (omits the `trust LeanRuntime` catalog and sibling rows `NoOverdraft`, `DeliveryReceipt`, `CombinedSafety`; see the complete file for a self-contained runnable module). In this module, `mode exhaustive` explores the finite Quint instance declared in `token_escrow.qnt`; explicit finite `bounds` are recommended whenever an instance is parameterized.

```text
quint Protocol:
  file "token_escrow.qnt" sha256 "1d8b987afae5084f0447f09f2db3aad724626d04f1045c2bf2a3db976e4d0daf"
  main token_escrow
  version "0.35.0"
  checks inv_conserved, inv_nonnegative, inv_receipted, inv_all
  ir "escrow.ir.json" sha256 "b561d04a61758e3bb8c849ddbc5ac082b8063dcf53c299992078bf0ccb74f214"
  proofs "token_escrow_proofs.lean" sha256 "6169483a52e7ced01cf79784ec3c45f023377c2c0e946aad6793a812d595b6ee"
  witness wit_settled
  mode exhaustive
  mutant "Duplicated lock" file "mutants/duplicated.qnt" sha256 "5f500ae9379830e27403f79b60f5730c68df2e732b12bc01e592d22e943a24d3" expect violates inv_conserved, inv_all
  mutant "Missing receipt" file "mutants/unreceipted.qnt" sha256 "f2e5f729b8e78dbb85197f04036d3f556c8851ceec7263440788ab3f5dcd0a67" expect violates inv_receipted, inv_all
  models inv_conserved Conservation
  models inv_nonnegative NoOverdraft
  models inv_receipted DeliveryReceipt
  models inv_all CombinedSafety
  conjunction inv_all = inv_conserved, inv_nonnegative, inv_receipted
end

requirement Conservation:
  trust LeanRuntime
  status stubbed
  scope model
  priority MUST
  THE `inv_conserved` SHALL PROVE `holds% inv_conserved`
  proof veil `token_escrow.inv_conserved_holds` from quint Protocol invariant inv_conserved
  covers "96e708c6-1190-4f00-b2f9-90f1dcf85f96" digest "sha256-ears-utf8-v1:a51aa484d29771291ffc32d175fc77ee086401e95f761b2f2b5fe2c608f02053"
end
```

### Excerpt 2: Actual `LeanRuntime` Compiler-Hook Catalog, Standalone Arithmetic Lemma & Typed `OWED` Row

> **Excerpt** from [`mars-next/examples/token_escrow/obligations.mars`](../mars-next/examples/token_escrow/obligations.mars). Every audited proof in both shipped examples runs under the explicit 78-entry `LeanRuntime` catalog below. The catalog lists Lean 4.36.0 **compiler-hook flags** (`extern`, `implemented_by`, `unsafe` including `lcProof` and `unsafeCast`) reached by runtime elaboration, **not** custom logical axioms (the logical axiom closure stays `[propext, Classical.choice, Quot.sound]`). The row `Debit` below is a **standalone arithmetic lemma at implementation scope** (`amount - 1 < amount` given `0 < amount`, with no model `USES` and no code pin). It is not a full Level 3 refinement proof.

```text
trust LeanRuntime:
  note "Compiler hooks inspected by the Lean 4.36.0 audit of the model proof. The kernel uses standard logical axioms."
  flag extern `Nat.add`
  flag extern `Nat.sub`
  -- ... (72 additional Lean 4.36.0 stdlib extern/implemented_by/unsafe hooks; see full fixture)
  flag implemented_by `Nat.repr`
  flag unsafe `lcProof`
  flag unsafe `unsafeCast`
  flag unsafe `unsafeCast._proof_1`
end

constants Numerals:
  math 0, 1
end

requirement Debit:
  trust LeanRuntime
  status stubbed
  scope implementation
  priority MUST
  subject amount : `Nat`
  WHERE funded : `0 < amount`
  THE `withdraw` SHALL PROVE `amount - 1 < amount`
  proof lean `Escrow.withdraw`
  witness `Escrow.fundedWitness`
  drop funded `Escrow.fundedDrop`
  fidelity exact
  covers "ddf5c076-b4ec-46f4-8caa-659763e00abe" digest "sha256-ears-utf8-v1:13bebbf8f378159baf4556d69aff02b8507f3c51e379d004d02565985bfbfaa8"
end

requirement JournalMonotone:
  trust JournalRuntime
  status signature
  scope implementation
  priority MUST
  role gap
  owner "Journal maintainers"
  subject previous : `Nat`
  subject incoming : `Nat`
  THE `JournalMonotone` SHALL PROVE `previous ≤ Escrow.record previous incoming`
  conclusion `previous ≤ Escrow.record previous incoming`
  covers "63e66275-4a4e-428e-9842-7cdbc48884fd" digest "sha256-ears-utf8-v1:8e9b131ae6f0f50ab03a34e4612c4790f45512c3aa7a8bd82c6d438456b8ee3f"
end
```

### Reusable Trust Catalog and Lake Root Rules

- **Shared catalogs.** Two standalone `LeanRuntimeCatalog` modules publish a `LeanRuntime` catalog. [`mars-next/lib/LeanRuntime-v4.35.0.mars`](../mars-next/lib/LeanRuntime-v4.35.0.mars) (`version 4.35.0`, 77 flag rows plus a note, copied verbatim from `token_escrow`) is valid for Lean 4.35.0 only. [`mars-next/lib/LeanRuntime-v4.36.0.mars`](../mars-next/lib/LeanRuntime-v4.36.0.mars) (`version 4.36.0`, 92 flag rows plus a note) is valid for Lean 4.36.0 only; each row was checked against Lean 4.36.0 core, see [`docs/evidence/lean-runtime-v4.36.0/`](evidence/lean-runtime-v4.36.0/). Import one by path and pin, for example `import rt from "<path>/LeanRuntime-v4.36.0.mars" sha256 "<64-hex>"`, then reference it as `trust rt.LeanRuntime`. Audit does not choose a catalog by Lean version: the module selects the file it imports. A Lean bump needs a new file built from a new audit run.
- **Mathlib rows need their own catalog.** The `LeanRuntime` catalog covers Lean core hooks, not Mathlib. A row whose proof imports Mathlib needs a separate named, versioned closure catalog (for example `MathlibRuntime-<mathlib-rev>.mars`) generated from the auditor's denied list for that exact Mathlib revision, one `flag` row per hook. Never use a module wildcard: the budget matches exact flag strings, so a wildcard would silently approve new `extern`/`unsafe` hooks after a Mathlib bump. No Mathlib catalog ships yet; add one only from a real audit run.
- **Lake root.** When a pinned `lean-import` file needs Lake dependencies (for example Veil), `audit` walks from the file's directory upward to the nearest directory holding `lakefile.toml` or `lakefile.lean` **and** `.lake/`, stopping at the `.mars` file's repo root (git toplevel, else the `.mars` file's directory). It resolves that root's path with `lake env printenv LEAN_PATH` after clearing any inherited `LEAN_PATH`, keeps the staged pinned modules first, and records `LAKE-ROOT <dir> lake-manifest.json sha256=<hex> lean-toolchain sha256=<hex>` in the audit log. When Lean reports `No directory 'X'`, the error names the searched directories: build a Lake project (`lake build`) at or above the imported file.
- **Ambient `LEAN_PATH`.** The ordinary audit never reads it. The Veil-model branch (an ordinary row that `USES` a Veil model) still appends the caller's `LEAN_PATH` after the staged modules; run that path from a clean environment.
- **Failing tool output.** When Lean, Lake, Quint or another tool fails, the error keeps only the last 5,000 characters of its output (stderr, then stdout). If MARS cuts the output, the error starts with `[mars: TOOL output truncated: N leading characters omitted; complete output (B bytes) in PATH sha256 HEX]`. The file at `PATH` holds the complete output, and `HEX` is its SHA-256. MARS writes the file to `$MARS_DIAGNOSTICS_DIR` when that variable is set. Otherwise it writes the file to `mars-diagnostics/` next to the `.mars` file, or to `$TMPDIR/mars-diagnostics` when the subcommand names no ledger. If MARS cannot write the file, the marker still gives the digest and says so. Output that fits is shown unchanged.

### Illustrative Policy Block & OpenSpec Governance Delta

> **Illustrative syntax** (neither block appears in `token_escrow/obligations.mars`; replace `<64-hex>` with the SHA-256 digest of your pinned ruling file):

```text
policy StandardLogicOnly:
  THE MODULE SHALL NOT USE `sorryAx`
  THE MODULE SHALL NOT DECLARE axioms
end
```

```text
mars 1.0
delta Catalog:
ADDED
requirement RateLimit:
  status open
  priority SHOULD
  subject count : `Nat`
  THE `limiter` SHALL REFUSE "bursts exceeding configured quota"
end
MODIFIED
requirement MissingKey:
  status open
  subject key : `Option Nat`
  WHERE missing : `key = none`
  THE `catalog` SHALL REFUSE "a sample with a missing primary key"
  covers "18018f72-7194-4af9-b585-0756d8eb3e2c" digest "sha256-ears-utf8-v1:e4c241bde322a6534762d775ff12c88d23c10d85b446099c1bf65a40b37feddb"
end
authorized-by D1 sha256 "<64-hex>"
REMOVED
LegacyCheck reason "Superseded by typed schema validation in v1.1"
RENAMED
OldKeyCheck to PrimaryKeyCheck
end
```

---

## CI Freshness: Catching Requirement Drift Automatically

The fastest day-one value of MARS 1.1 in CI is catching silent drift between prose requirements and formal obligations. Suppose a reviewer edits `ESC-001` in `requirements.json` without reconciling the covering theorem:

```bash
# Baseline check passes (exit 0)
./bin/selune mars check mars-next/examples/token_escrow/obligations.mars --fresh
# -> OK TokenEscrow

# Edit one sentence in a disposable copy of requirements.json, then re-check:
./bin/selune mars check /tmp/escrow-copy/obligations.mars --fresh
```

Actual output (exit code `1`):

```text
/tmp/escrow-copy/obligations.mars:123:3 stale-source [Conservation] Changed requirement ESC-001. Review the revised statement and bind its current statement_digest.
```

And `./bin/selune mars status /tmp/escrow-copy/obligations.mars --json` downgrades the affected row immediately:

```json
"MUST": {
  "model": { "stale-source": 1, "owed": 3 },
  "implementation": { "owed": 4 }
}
```

Before updating the `statement_digest` pin, the author reviews whether the changed EARS sentence alters the Quint invariant or Lean proposition. The author then updates the model/proof if needed (with an OpenSpec delta + ruling if `THE` changes), re-audits and commits the new digest.

### Expected Outcomes Across the Full CI Loop

| Command | What Passing Means |
| --- | --- |
| `./bin/selune mars check FILE --fresh --format json` | Exit `0`, `"ok": true`: every file hash, Quint IR hash, Quint mutant typecheck, receipt `TREE`, declaration-aware and receipt-bound `code_pin` (`MARS-E056`), declared lane enum, evidence-kind compatibility, live `x-moonprove` discharge, and DrWatt EARS digest matches disk bytes. **Grants zero Lean/Veil proof credit**—use `audit` / `--audit` to promote rows to `model-proved` or `implementation-proved`. |
| `./bin/selune mars prove FILE --format json` | Exit `0`: runs live `./bin/selune prove` (pinned `toolchain.lock` `--why3-config`) on every package referenced by `x-moonprove.target`, verifies the target path/symbol exists, and fails with `MARS-E057` whenever `x-moonprove.status` disagrees with the live `moon prove` result (never allowing a false `"proved"` claim when goals fail or zero goals are proved). |
| `./bin/selune mars check FILE --exercise --format json` | Exit `0`: baseline invariants hold under declared bounds, reachability witness is observed, every mutant runs via its own per-mutant `main` module and exits `1` with `[violation]` on its declared invariant set (classifying any `error: [QNT` line as `tool-error`), and ITF replays succeed. |
| `./bin/selune mars audit FILE` | Exit `0`: bundled `libs/mars/lean/MarsAudit.lean` verifies kernel type equality, standard axioms, non-vacuity (`witness`/`drop`), declaration-aware `code_pin` & `x-moonprove` pins, and `trust` catalogs for every bound row, and prints typed `OWED` obligations for `status signature` rows. **Only `audit` / `--audit` grants Lean/Veil proof credit.** |
| `./bin/selune mars status FILE --audit --json` | Exit `0` (when no stale sources): runs the full kernel audit, computes `L0` (`open`), `L1` (`bounded-verified`), `L2` (`implementation-verified`), and `L3` (`model-proved`/`implementation-proved`) closure per row, verifies every `HardBlock` gate meets its `lattice_floor`, and lists release `blockers`. |
| `./bin/selune mars apply BASE DELTA > OUT` / `diff BASE OUT` | Validates OpenSpec delta operations and ruling authorizations in memory before emitting the revised module. |
| `./bin/selune mars self-test` | Exit `0`: executes pure MoonBit canonical row-hash, Draft 2020-12 schema, and `M1`–`M11` regression checks with zero Python dependency. |
| `./bin/selune mars verify-checklist mars-next/examples/token_escrow/checklist.toml` | Exit `0`: executes all 10 steps of the project-agnostic checklist live against DrWatt, Quint, Veil, and Lean 4.36.0. |
| `(cd spec && ./verify_lean.sh)` | Exit `0`: builds all Selûne Lean 4.36.0 / Veil 2.0 proof targets (`1,302` Lake jobs, `0 sorry`) inside an 8 GiB memory cap, executes `spec/ProofAudit.lean` (`31/31` theorems checked against `[propext, Classical.choice, Quot.sound]`), and writes `spec/receipts/lean-build-receipt.json`. |

---

## Verified Case Studies

Both shipped examples illustrate distinct adoption strategies: greenfield verification (`token_escrow`) and incremental adoption on an existing repository (`selune_commit_queue`).

| Audited Metric | Token Escrow (Greenfield) | Selûne Commit Queue (Incremental) |
| --- | --- | --- |
| Module path | [`mars-next/examples/token_escrow/obligations.mars`](../mars-next/examples/token_escrow/obligations.mars) | [`mars-next/examples/selune_commit_queue/obligations.mars`](../mars-next/examples/selune_commit_queue/obligations.mars) |
| Source requirements covered / present | **10 / 10** (native DrWatt UUIDs + EARS digests) | **1 / 18** (`SEL-005` via pinned `identities.json` overlay; the full 18/18 platform ledger lives in [`spec/SELUNE.mars`](../spec/SELUNE.mars)) |
| Resolved graph rows | **12** rows | **10** rows (`spec/SELUNE.mars`: **64** rows across 4 Quint/Veil models + 18/18 platform requirements) |
| Audited Veil + Lean 4.35 model proofs (pinned examples; `spec/SELUNE.mars` uses Lean 4.36.0) | **4 / 4** (`inv_conserved`, `inv_nonnegative`, `inv_receipted`, `inv_all`) | **7 / 7** concrete queue proofs (`spec/SELUNE.mars`: **31 / 31** — 7 concrete queue + 7 parametric queue + 11 parametric worktree-cell + 6 GC-hardened cell) |
| Code refinement proofs | **0** refinement proofs (**1** standalone arithmetic lemma `Debit` at implementation scope: `amount - 1 < amount`, no `USES`, no code pin; optional `code_pin` / `x-code-pin` file+SHA-256+symbol enforcement is supported on `scope implementation` rows) | **0** refinement proofs (`QueueImplementation` and `CellImplementation` remain explicitly tracked as `open` / `role gap`) |
| Outstanding release obligations | **3** typed `OWED` journal obligations (`JournalMonotone`, `JournalReplay`, `JournalReorder`) | **1** open refinement obligation (`QueueImplementation`) |
| Bound exploration inside MARS module | Finite-instance `mode exhaustive` (12-cell matrix: 4 baseline hold, 2 mutants violate declared invariants, `wit_settled` reached) | `mode simulation` (`bounds { max-steps = 4, max-samples = 100, seed = 2 }`, `w_cancelled` witness reached); `spec/SELUNE.mars` binds the measured 4,149,597-state Veil MC receipt (`EV_VEIL_COMMIT_QUEUE`) and 5-step Apalache BMC receipt (`EV_APALACHE_COMMIT_QUEUE`) |
| Compiled Quint IR SHA-256 | `b561d04a…74f214` | `e9e3cefa…6730ca` |

- **Token Escrow engineering takeaways:** Deliberately duplicating a lock violates `inv_conserved` and `inv_all` cleanly. Omitting a receipt violates `inv_receipted` and `inv_all`. Proving the 4 model invariants plus the standalone debit arithmetic lemma still leaves the 3 journal obligations visibly `OWED`. All **10/10** steps of `./bin/selune mars verify-checklist mars-next/examples/token_escrow/checklist.toml` and the native `./bin/selune mars self-test` regression suite pass. This includes Step 10: a renamed copy passes checking and coverage with zero project-specific glue scripts and zero Python in MARS.
- **Selûne Platform & Commit Queue engineering takeaways:** The module `mars-next/examples/selune_commit_queue/obligations.mars` stays as the minimal 10-row golden self-test fixture that shows incremental DrWatt overlay adoption (`identities.json`). The module [`spec/SELUNE.mars`](../spec/SELUNE.mars) is the full MARS platform ledger and covers all **18/18** source requirements (`SEL-001..SEL-012`, `SC-001..SC-006`). It binds all **31/31** audited Veil 2.0 / Lean 4.36.0 model proofs (`commit_queue_proofs.lean`, `commit_queue_param_proofs.lean`, `cell_lifecycle_proofs.lean` and `cell_lifecycle_gc_hardened_proofs.lean`), reproducible via `(cd spec && ./verify_lean.sh)` and `spec/ProofAudit.lean`. Code-level refinement (`QueueImplementation` connecting `libs/queue` to `spec/commit_queue.qnt`, and `CellImplementation`) remains explicitly `open` / `role gap`. Level 1 measured model-check evidence is bound directly in `spec/SELUNE.mars`:
  - the 4,149,597-state Veil check (`EV_VEIL_COMMIT_QUEUE`, `spec/receipts/veil-commit-queue-mc.receipt.txt`);
  - the 5-step Apalache symbolic BMC run (`EV_APALACHE_COMMIT_QUEUE`, `spec/receipts/apalache-commit-queue-bmc.receipt.txt`, Apalache 0.62.4 / host `apalache-mc 0.63.0`, 18 VCs, `NoError`, `36,163 ms`);
  - the GC-hardened Quint tests + 20,000-sample simulation (`EV_GC_HARDENED_QUINT`, `spec/receipts/cell-lifecycle-gc-hardened.receipt.txt`).

---

## Implementations, Schemas & Source Links

- **Native MoonBit 1.0 RC3 Compiler (`libs/mars/`, self-contained)**:
  - Documentation & Contract: [`libs/mars/README.md`](../libs/mars/README.md), [`libs/mars/MARS-MBT-CONTRACT.md`](../libs/mars/MARS-MBT-CONTRACT.md)
  - Build & Run: `(cd libs/mars && moon build --frozen --target native --release --deny-warn cmd)` or `./bin/selune mars`
  - Bundled Lean 4.36.0 Kernel Auditor: [`libs/mars/lean/MarsAudit.lean`](../libs/mars/lean/MarsAudit.lean) (resolved automatically before falling back to `MARS_AUDIT`)
  - Pure MoonBit packages (`hoskinson/agentic_mars`), with zero Python dependency:
    - The package `src/syntax/` holds the stateful lexer, the strict parser (including `code_pin`), selector expansion and canonical UTF-8 SHA-256 `canonical_row_hash`.
    - The package `src/checker/` holds semantic rules, `code_pin` / `x-code-pin` hash+symbol enforcement, non-vacuity, DrWatt digest freshness and the OpenSpec delta engine.
    - The package `src/emit/` holds Draft 2020-12 JSON & Lean scaffold emitters plus the built-in structural schema validator `schema_check.mbt`.
    - The package `cmd/` is the native CLI: live Quint 0.35.0 `--exercise` / ITF replay, live `moon prove` verifier for `x-moonprove` via `mars prove` / `check --fresh` / `audit`, live Lean 4.36.0 + bundled `MarsAudit.lean` kernel audit, `self-test` and `verify-checklist`.
- **Specification, Schemas & Reference Mirror (`mars-next/`)**:
  - Specification & Grammar: [`mars-next/spec/MARS-1.0-SPEC.md`](../mars-next/spec/MARS-1.0-SPEC.md), [`mars-next/spec/MARS-1.1.md`](../mars-next/spec/MARS-1.1.md), [`mars-next/spec/GRAMMAR.ebnf`](../mars-next/spec/GRAMMAR.ebnf)
  - Quint/Veil/Lean Binding & Trust Model: [`mars-next/spec/QUINT-VEIL-LEAN-BINDING.md`](../mars-next/spec/QUINT-VEIL-LEAN-BINDING.md), [`mars-next/spec/MARS-TRUST-MODEL.md`](../mars-next/spec/MARS-TRUST-MODEL.md)
  - DrWatt/OpenSpec Interop: [`mars-next/spec/DRWATT-OPENSPEC-INTEROP.md`](../mars-next/spec/DRWATT-OPENSPEC-INTEROP.md)
  - Lean 4.36.0 Kernel Auditor: [`libs/mars/lean/MarsAudit.lean`](../libs/mars/lean/MarsAudit.lean) (the `mars-next/` directory holds specifications, schemas, catalogs, and examples only)
  - Draft 2020-12 JSON Schemas: [`mars-next/schemas/mars-graph.v1.schema.json`](../mars-next/schemas/mars-graph.v1.schema.json), [`mars-next/schemas/mars-diagnostic.v1.schema.json`](../mars-next/schemas/mars-diagnostic.v1.schema.json), [`mars-next/schemas/mars-gate-sidecar.v1.schema.json`](../mars-next/schemas/mars-gate-sidecar.v1.schema.json)
  - Verification Summary & Checklist Fixture: [`mars-next/SUMMARY.md`](../mars-next/SUMMARY.md), [`mars-next/examples/token_escrow/checklist.toml`](../mars-next/examples/token_escrow/checklist.toml), [`mars-next/examples/VERIFY-REPORT.md`](../mars-next/examples/VERIFY-REPORT.md)

