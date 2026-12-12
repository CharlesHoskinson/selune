# MARS 1.0 trust model

A verified row ties a compiled declaration to an independently constructed type, a scope and a trust budget. A row may carry a valid model-check receipt while its proof remains owed. Keep the receipt and the obligation as separate graph records.

## Inputs to verification

Pin the toolchain, compiler, source modules, imported libraries and generated expectations used by a proof. For a Veil model proof, also pin the Quint source, compiled IR, embedding options and proof source. Build the expected proposition from resolved MARS fields or the independent Quint embedding. Preserve subject order, universe parameters, instantiated `USES`, `GIVEN`, `FOR`, `WHERE`, polarity and conclusion. A hash of the proof author's type cannot establish fidelity.

Trust the Lean kernel and the pinned parsers, elaborators, generator, artifact loader and diagnostic transport used for this run. Review the correspondence between the formal proposition and the requirement. The auditor checks formal types. It cannot decide whether an author formalized the intended behavior. A proof about an external program also needs an explicit link between that program and the formal model.

Compile project inputs in an isolated build environment. A Lean source file can run metaprograms during elaboration. Treat `.olean` files as build outputs of that process. Pin and control `LEAN_PATH` to prevent shadowing. Importing arbitrary serialized objects is outside the artifact trust boundary. Do not load project plugins in the independent auditor.

## Catalog and policy

Declare named catalogs with `trust ID:`. Select them on the row with `trust ID, …`. Resolve catalog entries before running the backend. `admits` names permitted external premises. Match each used external assumption to exactly one authorized entry and its instantiation obligation. Reject duplicate entries and unresolved names. Names in the audit budget are fully qualified Lean declaration names. A namespace prefix has no authority over the declarations beneath it.

| Trust entry | Required verification |
| --- | --- |
| No entry | Permit only the ordinary logical axioms `propext`, `Classical.choice` and `Quot.sound`. Check executable attributes separately. |
| `smt ID "version" trusted` | Identify the solver, version, inputs and exact axiom declarations introduced by its trusted result. Require a named allowance for each nonstandard axiom. Record the resulting logical trust in the receipt. |
| `smt ID "version" replayed` | Require a certificate or replay proof accepted by the kernel within the row's logical budget. Record the replay artifact and outcome. A solver success alone has evidence scope. |
| `model-checker ID "version" bounded { … }` | Record the finite search bounds and selected model. This entry authorizes a tool for evidence and supplies no proof term. |
| `compiler native_decide` | Authorize an explicitly identified compiler-reduction boundary. The legacy `Lean.ofReduceBool` allowance requires the authentic declaration from `Init.Core`. Lean 4.36.0 generates a new axiom for each native decision. Budget the generated axiom by its full, exact name and pin the originating build. |
| ``axiom `Name` `` | Permit this exact axiom. A reason, external premise and tool provenance must be identifiable in the resolved graph when applicable. `sorryAx` always fails. |
| ``flag extern `Name` `` | Permit the named foreign implementation. Record the occurrence even for a primitive supplied by the pinned Lean distribution. |
| ``flag implemented_by `Name` `` | Permit substitution of this declaration's implementation. Visit the replacement and apply the same checks to its dependencies. |
| ``flag unsafe `Name` `` or ``flag partial `Name` `` | Permit the named declaration's safety classification. Check the compiled companion for recursive partial definitions. |

Lower `USING ONLY` and applicable module policies into the selected budget. A policy prohibition takes precedence over an allowance. A budget containing `native_decide` cannot authorize an axiom by substring, namespace, suffix, or wildcard. On Lean 4.36.0 an ordinary `native_decide` result therefore requires a declared, exact axiom entry. Use a kernel replay when the claim requires standard logical axioms alone.

## Exact checks on each artifact

1. Construct a fresh obligation inventory from the resolved graph. Include the main declaration, `DEFINE`, each independent `LAW`, checker soundness lemmas, witnesses and drop controls. Preserve a stable row-and-role identifier for each entry.
2. For a bound entry, require the named declaration and the independent expectation to exist. Compare the actual declaration's type to the body of the expected type definition. Preserve universe arity and substitute common rigid levels by position. Require kernel definitional equality in the empty local context.
3. Collect the transitive logical axioms of the actual declaration and its expected definition. Traverse kernel types and bodies, including theorem and opaque bodies. Refuse any use of `sorryAx`, including an indirect, generated or imported use.
4. Traverse executable replacement dependencies. Read Lean's `implemented_by`, `extern` and safety metadata. Inspect the opaque front declaration and the compiler companion for a recursive partial definition. Apply exact permissions to every observed flag. Report the proof's logical axiom closure independently of its executable flags. For example, `Nat.add` can have an `extern` flag in a theorem proved entirely by the kernel.
5. For a completely missing proof, elaborate and inspect the expected type, then record `OWED` for its row and role. Never synthesize a placeholder or demote an existing invalid proof to `OWED`. A successful partial-module audit can have outstanding obligations. Release policy determines whether those obligations block a release.
6. Verify the inventory against all required row-and-role pairs and require a zero process exit before recording success. A printed `CHECKED` line from an earlier entry cannot certify a later failure. Hash the manifest and generated expectation bytes with the other receipt inputs.

A logical dependency on a custom axiom requires an exact axiom allowance. An unsafe axiom reached only inside a compiled replacement requires its exact `unsafe` allowance. The actual proof's logical axiom list comes from `Lean.collectAxioms`. A custom safe axiom reached through a replacement still requires its explicit axiom allowance. The codegen budget can be substantially larger than the logical axiom list.

## Running the independent audit

[MarsAudit.lean](../lean/MarsAudit.lean) runs with Lean 4.36.0. The executable accepts a proof module name, an expectation module name and a JSON manifest. The expected module may import shared types, models and libraries. It must be independent of the candidate proof module. Both may import a common, pinned model. Compile all inputs with strict warnings. Save all required `.olean` parts for the private import level.

For example, `Expected.lean` can contain the following definition.

```lean
def IdentityExpected.{u} := ∀ (α : Type u) (x : α), x = x
def PendingExpected := Nat → Nat
```

A separate `Proofs.lean` supplies `identityProof.{v} (α : Type v) (x : α) : x = x := rfl` as a theorem. The manifest binds both entries.

```json
[
  {"row":"identity/proof","status":"bound","expected":"IdentityExpected","actual":"identityProof"},
  {"row":"pending/definition","status":"owed","expected":"PendingExpected"}
]
```

From a build directory containing these two source files, run the following commands using the pinned Lean installation. Set `MARS_AUDIT` to the full path of `MarsAudit.lean`.

```sh
lean -DwarningAsError=true -o Expected.olean Expected.lean
lean -DwarningAsError=true -o Proofs.olean Proofs.lean
LEAN_PATH="$PWD${LEAN_PATH:+:$LEAN_PATH}" lean -DwarningAsError=true \
  --run "$MARS_AUDIT" Proofs Expected manifest.json
```

The first record prints `CHECKED` with the proof name, expectation, logical axioms and used trust. The second prints `OWED pending/definition PendingExpected : Nat → Nat`. The driver imports private compiled bodies with `loadExts := false`. It uses serialized attribute entries and skips project initialization. A bound declaration must originate in the named proof module. Each expectation must originate in the independent expectation module. Check separate proof-module groups against the complete inventory. Reject duplicate entries inside or across groups.

Ordinary Lean projects sometimes define an interface and its proof in the same file. Generate the expectation from the MARS row against those pinned interfaces. Run `--ordinary EXPECTED MANIFEST [PINNED_MODULES ...]` in a fresh auditor process. Each bound declaration must originate in one of the listed modules. Each expectation must belong to the generated module. This mode permits the generated module to import a listed proof module. Keep its source, elaboration environment and build products within the trusted generation boundary. Use the independent model-only expectation mode above for Veil proofs.

An entry can supply `allow` and `deny` arrays of strings. `allow` accepts `axiom Name`, `extern Name`, `implemented_by Name`, `unsafe Name`, `partial Name` and `compiler Lean.ofReduceBool`. `deny` can prohibit those exact flags, any `dependency Name` or declarations owned by `module Name`. Omission means the empty list. Examples of restrictive policies include `"deny":["axiom Classical.choice"]` and `"deny":["dependency Lib.bridge"]`.

## Checks during generation

Generated Lean files may import `MarsAudit` and use these commands. Compile `MarsAudit.lean` to `MarsAudit.olean` once and add its directory to `LEAN_PATH`. Omit the Lean `module` header from the driver so that it imports private bodies. Use `#mars_origin "row" actual [Proofs]` to check the owning module during generation. The independent audit above repeats ownership checks and keeps project elaboration out of the audit process.

```lean
import MarsAudit
import Expected
import Proofs

#mars_audit "identity/proof" identityProof against IdentityExpected
#mars_owed "pending/definition" PendingExpected
def HasNext := fun n : Nat => n < n + 1
#mars_depends "successor/proof" HasNext
#mars_literals "successor/proof" HasNext [1]
```

Both audit commands accept `allow ["…"]` and `deny ["…"]` in that order. `#mars_depends` accepts a predicate definition whose body abstracts the row subjects. It normalizes the elaborated conclusion in its binder context. It checks each conjunct for subject dependence and refuses reflexive equality or equivalence. To detect a conclusion repeated from an antecedent, pass matching predicates with `premises [P1, P2]`. Give each premise definition the same binders as the conclusion. This check recognizes definitional vacuity. Witness and drop proofs still supply the semantic checks required by the [core specification](MARS-1.0-SPEC.md).

On every signature row, apply `#mars_signature "row" expectedDef` to the generated expectation. It opens successive binders and implications, unfolds reducible aliases and rejects a final codomain definitionally equal to `True`. This check applies to an owed signature. For a policy prohibiting axiom declarations, `#mars_no_axioms_in [ModA, ModB]` inspects every declaration in the listed pinned modules, including unused private declarations.

`#mars_literals` inspects raw natural literals in a generated definition's elaborated body, including binder types and premises. Pass the allowed values resolved from the module's extraction and mathematical-constant declarations. Keep the source locator and digest in the graph. Internal literals in an imported library belong to that library's own source pin.
