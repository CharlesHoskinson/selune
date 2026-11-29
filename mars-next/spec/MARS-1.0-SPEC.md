# MARS 1.0 language specification

A MARS module gives an obligation a stable name, states its type and records what would establish it. For example, a requirement about all reachable model states and a requirement about the running program are two rows. An audited invariant can establish the first. To establish the second, the author must state and prove the relation between the program and the model.

“Must” and “refuse” specify conformance requirements. A checker that lacks a required elaborator, artifact or audit result must leave the affected obligation outstanding. A successful structural check establishes that the module is well formed. The graph, coverage, status, diagnostics and generated obligations must all derive from the same resolved module graph. The normative file syntax is in [GRAMMAR.ebnf](GRAMMAR.ebnf). The companion specifications define [Quint and Lean binding](QUINT-VEIL-LEAN-BINDING.md), the [trust and audit rules](MARS-TRUST-MODEL.md), and [source, delta and graph formats](DRWATT-OPENSPEC-INTEROP.md).

## Files and tokens

The first two logical lines of a base file declare separate versions. The first selects this language, exactly `mars 1.0`. The second, such as `module Inventory version 2.3.1`, names the document and gives its semantic version. Reject an unsupported language version. A delta uses `delta Inventory:` on its second line. Every block has a kind, a unique ID, an optional quoted title, a colon, one field per logical line and a closing `end`. Indentation carries no meaning.

| Lexer state | Rule |
| --- | --- |
| Outside a token | Decode UTF-8 strictly. Normalize CRLF and CR to LF. Space and tab separate tokens. A logical newline ends the field. Ignore blank lines and comments. Accept a final line without LF. |
| Word | Consume the entire word up to whitespace, punctuation or a quote delimiter. Keywords are whole, case-sensitive words. An identifier matches `[A-Za-z][A-Za-z0-9_.-]*`. This rule applies to row IDs, module names, aliases and human-readable source IDs. A UUID in a quoted string is an opaque external identity. |
| Comment | At the start of a token, `--` begins a comment through the next physical newline or EOF. It may follow whitespace or a completed quoted token. Inside a word, the hyphens belong to the word. |
| String | Double quotes delimit one JSON string. Decode JSON escapes, including escaped quotes, backslashes and Unicode escapes. Reject literal control characters, an unpaired surrogate, unknown escapes and unfinished strings. |
| Lean term | Backticks delimit a nonempty Lean token. Newlines, quotes, `--` and punctuation inside the term are data. A backslash before a backtick or another backslash quotes that character. Other backslashes remain literal. Strip leading and trailing whitespace from the decoded term. Preserve interior whitespace, including newlines. An unfinished delimiter is an error at its opening position. |
| Punctuation | Colon, comma, braces and equals are punctuation. A binding assignment contains colon followed by equals. Every production must consume the whole logical line. Reject a valid prefix followed by another token. |

In this example, the second physical line of each Lean token belongs to the same field as its first line. The value of `p` has type `Prop` in the local context of `n`.

```text
mars 1.0
module Inventory version 1.0.0
constants Arithmetic:
  math 0
end
requirement R-01 "A positive count has a predecessor":
  status signature
  subject n : `Nat`
  WHERE p : `0 <
    n`
  THE `inventory_pred` SHALL PROVE `∃ k : Nat,
    n = Nat.succ k`
  conclusion `∃ k : Nat, n = Nat.succ k`
end
```

Directives precede all blocks. The EBNF describes token sequences. The lexical states above determine token boundaries before keyword recognition. The semantic-version suffix must have nonempty dot-separated identifiers. Numeric prerelease identifiers have no leading zero. A file digest is exactly 64 lowercase hexadecimal digits representing SHA-256 over the raw file bytes. A Git object ID is a complete 40- or 64-digit hexadecimal ID in the repository's hash format. The grammar uses separate tokens for such values and specifies their semantic checks here.

Field order is free except where a sequence determines binder, field or dependency order. Repeating a singleton, even with an identical value, is an error at the second occurrence. Repeated `subject`, `FOR`, `WHERE`, `FIELD` and `LAW` retain their declaration order. Each subject, quantifier binder, premise, structure field and law has one name in its own scope. Repeated `covers`, `drop`, `rebinds`, `note`, `also-read`, `extract`, `mutant`, `models`, `conjunction` and catalog entries record distinct items. In particular, two `drop` entries for one premise are invalid. Set-valued lists reject repeated members.

A requirement declares `status`. A statement requires `status` and `lean`. An assumption requires `cites` and `instantiation`. A policy requires one `THE MODULE SHALL NOT` clause. A Quint module requires `file`, `main`, `version`, `checks` and `mode`. Evidence requires `kind` and `label`. The rules below and in the binding specifications require additional fields for particular forms. A `proof`, `witness` of a logical row, or `drop` names a Lean declaration, without a tactic or proof body. A `THE` declaration name and any `FIELD` or `LAW` name must resolve as a Lean name in the appropriate scope.

## Names, sources and content identity

`import lane from "lane.mars" sha256 "…"` mounts the named module under `lane`. Resolve all paths relative to the declaring file. Verify the raw import bytes before using any entry. Resolution uses the declared import graph, including in an integration module which contains only imports and its own top requirements. Reject cycles, duplicate aliases and duplicate row definitions. A local row ID denotes that row in its declaring scope. For a qualified reference consume a declared alias and one dot, then resolve the remainder inside that module. Reject any collision between a dotted local ID and a qualified lookup. Symbols must have exactly one interpretation, regardless of source order or search path.

A `lean-import` binds a Lean module name, source path and raw digest. Elaborate subject types, every `FOR` binder, every `WHERE`, the object and all imported declarations in the pinned Lean environment. Local binders and the primitives of the selected Lean toolchain are in scope. A project or library symbol requires a pinned imported environment. Name matching alone cannot establish either type correctness or fidelity. Track the Lean toolchain, module dependencies and generated-file digest in the audit receipt. Changing any input invalidates the previous audit.

`source markdown "spec.md" ids R-001..R-003, R-010{A,B}` declares five labels. Numeric ranges are inclusive, require the same prefix and decimal width, and reject a decreasing range. Within a selector, `..` separates a numeric range. A brace pattern appends each written identifier suffix verbatim in order. Explicit comma-separated IDs can name any allowed label. Reject an absent, duplicate, ambiguous or unscanned label. Coverage must disclose unavailable sources. For DrWatt the stable source identity is the quoted `uid`, and each `covers` line pins the full `sha256-ears-utf8-v1` statement digest. Compute the digest from the current sentence, even if the source still carries the old digest. When a legacy DrWatt manifest has no stable identity fields, the optional `identities "path" sha256 "…"` clause pins an overlay joined by exact source ID. Recompute the digest from the original manifest and verify the overlay bytes before accepting a match.

A ruling is a declared `ruling ID from "file" sha256 "…"`. In prose, `@row(ID)` and `@ruling(ID)` resolve through the same local and imported scopes. Reject a dangling typed reference. A line or column helps the reader find the current text. The durable row identity consists of its module and local ID. Each graph row also carries the SHA-256 of canonical UTF-8 JSON with keys `kind`, local `id`, `title`, `fields` and `the_form`. The form distinguishes a Lean object from identical text in a prose object. The interchange specification defines the encoding. A gate identifies the reviewed row, defining module digest, seat, family and verdict. A changed digest marks the review STALE. A review or a note cannot establish a theorem.

## Obligations, interfaces and source fidelity

| Declared status of a requirement | Required representation |
| --- | --- |
| `open` | Supply a formal object, a quoted prose object, or a nonempty `intent` while the proposition is being written. Only this status permits a prose object or an intent-only draft. A Lean object, when present, must elaborate. |
| `signature` | Supply a typed `conclusion` and a formal `THE`. The conclusion and formal object must have definitionally equal types and denote definitionally equal terms. Emit the actual quantified type as owed. |
| `stubbed` | Pin the complete obligation, including the full subject, binder and premise types. A missing proof remains an individually typed OWED item. A named proof enters the audit. |
| `blocked` | Record the impediment, its owner and the due date. An unassigned owner or due date may be recorded as `unset` where permitted. A role marked `gap` requires an identifiable owner. |

Except for an intent-only open draft, a requirement has exactly one `THE` with a Lean declaration name and verb. The formal object of a proposition has type `Prop`. Keep human intent in `intent "…"`. An imperative such as “Bound the delay” in a prose object requires correction to a truth-valued sentence. An implementation must diagnose obvious imperative verbs in a prose `THE`. Before treating a row as established, diagnose proof-claim wording such as “proves”, “closed” or “kernel-proves” in a `note` without matching audited proof and scope. Preserve the note for readers. It contributes no hypotheses, conclusions, coverage, priority or release state.

`fidelity exact` asserts correspondence to the source. `equivalent`, `strengthened` and `weakened` carry a written explanation. The kernel checks a declaration against the formal statement. Source fidelity requires its own review. A change that strengthens antecedents, weakens a conclusion or moves the claim into a premise needs a fresh fidelity review, a disclosed weakening where warranted and updated hashes. The checker must invalidate old proof, review and waiver results when their dependencies change. `grade KNOWN` requires an attributable trace and fidelity record. Statements of grades `NEW-ROUTINE`, `NEW-PLAUSIBLE` and `OPEN-HARD` describe the author's estimate of difficulty.

### Subject binding and typed composition

Process a requirement in this order.

1. Introduce its declared `subject` variables, with their declared dependent types in order. Introduce the additional `FOR` binders in order. `ALL` binds universally. `SOME ... INEFFECTIVE` binds an existential. `SOME ... := t EFFECTIVE` binds a named constant to a computable term and `EXPLICIT` binds it to a closed numeral expression. `EVENTUALLY` and `FREQUENTLY` use the stated filter in a pinned library. No phase may convert an unsupported quantifier to a universal binder.
2. Resolve `GIVEN` to the specified statements or structured assumptions. Instantiate their subjects in the local context. Every transitive external premise consumed by a `USES` row must be visible in the consumer's `GIVEN` set. Reject a refuted statement as a premise. Keep the premise identity, type, error class and trust boundary on its graph edge.
3. Resolve each `USES` to a typed requirement. If a used row has subjects, match every one by name and definitionally equal instantiated type. `rebinds Parent.old to new "reason"` explicitly maps a parent's subject to a declared local variable. Require a declared consumer subject, one nonempty reason and a type-correct substitution. Refuse a missing, duplicate, incompatible or ambiguous mapping. An author cannot satisfy the edge with a newly introduced existential. Reject self-reference and dependency cycles across modules.
4. Specialize the used requirement to the matched subjects. Keep its remaining quantifiers, hypotheses and conclusion intact. Add the resulting type as a named hypothesis of the consumer. A used definition contributes its typed interface or value. Each `WHERE p : …` has type `Prop` and introduces a named local premise. Elaborate the conclusion in the resulting context.

For example, suppose `Parent` exports the contract `∀ n : Nat, Valid n → Safe n` with subject `n`. A child with subject `m : Nat`, an explicit rebinding and conclusion `Ready m` must supply a declaration of type `∀ m : Nat, (Valid m → Safe m) → Ready m` if it has no other premises. Binding the implication to a fresh number would change the claim. A successful audit of the child under this hypothesis remains conditional until the used requirement and its dependencies close. Such a binding remains owed for release if its premises are still assumed.

### Verb semantics

For a row with universal parameters `x`, let `H` stand for the outer `GIVEN` and `USES` hypotheses, `P` for the conjunction of its named `WHERE` premises and `C` for its formal object. The table gives the required Lean proposition up to currying of ordinary implication premises. Preserve the literal documented binder and arrow order when auditing.

| Verb | Required contract |
| --- | --- |
| `PROVE C`, `ACCEPT C` | Under `H`, each input satisfying all premises must satisfy `C`. `ACCEPT` expresses the project's positive acceptance condition. |
| `REFUSE C` | Under `H`, each input satisfying the trigger must satisfy `¬ C`. With no named trigger this is an unconditional prohibition over the declared inputs. |
| `REFUSE C ONLY` | Under `H`, for every input, `P ↔ ¬ C`. An exact refusal set requires at least one named trigger. Both implications belong to the audited type. Adding `ONLY` needs a different proof. In constructive logic a separate positive `ACCEPT` can still be needed to construct an acceptance witness. |
| `REFUTE C` | For each declared subject, assume its external hypotheses and negate the remaining quantified triggered proposition. With ordinary universal `FOR` parameters this gives `¬ (∀ x, P x → C x)`. Subject parameters shared with other rows remain outer inputs. |
| `CERTIFY C` | The same proposition as `PROVE`, with a mandatory `BY KERNEL`, `BY COMPILER` or `BY CHECKER` binding. Checker mode binds a function `f : ByteArray → Bool`, the hashed raw input bytes `b`, and a soundness theorem `f b = true → Claim` for the complete quantified claim. Check the actual result, audit the soundness theorem and check the nominated proof. |
| `DEFINE` | Declare a typed value, instance or structure. `FIELD` gives a structure field's name and type, `LAW` a named proposition about the definition. A structure requires its ordered fields. For a supplied `:=` body, check definitional equality of the pinned value and the supplied term as well as its type. Audit the declaration and each law independently. An absent law or definition body remains OWED. |


## Non-vacuity

For each stubbed proposition, check non-vacuity separately from its main proof. This check uses the elaborated formulas, including their polarity. A successful kernel proof of an implication alone does not show that its antecedents can hold.

* **Witness.** For subjects and universal parameters `x` and antecedents `A₁(x)…Aₖ(x)`, check an audited declaration of type `∃ x, A₁(x) ∧ … ∧ Aₖ(x)`. Conjoin premises in the order used to generate the row. A singleton is itself. An empty conjunction is `True`. Keep ambient external assumptions explicit. A verified reachability witness may supply this check for a model invariant when it inhabits the actual embedded model and the same constraints.
* **Drop.** Each named `WHERE p` requires its own `drop p` declaration. Under the same ambient assumptions, exhibit inputs satisfying every remaining premise, falsifying the omitted premise and falsifying the row's asserted consequence. For `WHERE funded : 0 < n` and consequence `n - 1 < n`, its type is `∃ n : Nat, ¬ (0 < n) ∧ ¬ (n - 1 < n)`. The value `0` supplies this counterexample. For a refusal, the asserted consequence is `¬ C`. For two-sided exact refusal, preserve and check both directions of the main theorem and perform the premise-removal test on its refusal direction. If a guard, quantified shape or generated control cannot be expressed or audited by the backend, it remains owed.
* **Closed propositions.** Examine the elaborated object in its binder context *before* closing the variables with quantifiers. Refuse a subject-independent conclusion, a reducible `True` or reflexive equality offered as the result, or a result that merely repeats an antecedent. The same check applies inside conjunctions. A binder that occurs only in a discarded argument of a reducible definition cannot supply a dependency. Kernel primitives, closed numerals and closed proof constants cannot manufacture a shared subject. A model invariant uses its embedded reachable-state parameter.
* **Declared exception.** `trivial "reason"` records an explicit non-vacuity exception for a deliberately closed or redundant fact. Require the reason to contain non-whitespace text and retain it in the graph. This exception can waive the witness, drop and closed-proposition controls. The main obligation, fidelity comparison, trust budget and dependency checks still apply.

The type of a control is generated from the current row. Compare the named declaration against that type even if the declaration still compiles in its original source file. Removing a premise may therefore break both the main proof binding and a named drop control.

## Statements, assumptions and trust

A `statement` declares a premise. Its one `lean` field is a proposition over its declared subjects. `open` names an unestablished premise. `claimed` records an external claim. `assumed` explicitly adds a premise to the trust base. `proved` and `refuted` require proof bindings with the appropriate positive or negative type and a successful audit before they have that effect. A requirement must never discharge an assumed proposition merely by citing the assumption itself.

A published result has its own structured `assumption` block. `cites` identifies the work, edition or version, theorem number and proposition as published. `instantiation` names a separate requirement which relates the publication's hypotheses and conclusion to the project's objects. Verify the target exists and carries this correspondence. Keep an unproved applicability gap on that row. A consuming requirement that depends on an unresolved instantiation remains conditional. This separation keeps the citation stable when a project changes its representation.

An optional `error` field specifies an exact result, a negligible error or a bound given by a Lean term with unit `bits` or `probability`. The default is `exact`. Elaborate the term against the pinned mathematical definitions used by the project. Propagate the error classification and bound along dependency edges. A bound in bits and a probability are distinct units. Only the formal model's own conversion and proof can relate them. MARS supplies no probability axioms or arithmetic.

A `trust` block names a catalog. Its `admits` list enumerates the external premises admitted by the catalog. Match every assumption used by a proof to exactly one admitted declaration in its authorized catalogs. Reject unknown, duplicate or unlisted assumptions and duplicate trust entries. Give each proof a resolved trust set. Without an explicit `trust` field the set contains only the pinned kernel and its permitted standard axioms. A module may apply a stricter `policy` or row-level `USING ONLY` budget. Applicable restrictions compose by intersection. A policy against a facility also forbids an indirect dependency on it.

| Entry | Interpretation |
| --- | --- |
| `smt solver "version" trusted` | The named solver result enters the trust boundary. |
| `smt solver "version" replayed` | Require a kernel-checked replay. A successful trusted call cannot produce this label. |
| `model-checker tool "version" bounded { … }` | Record the tool and explicit finite bounds on its evidence. |
| `compiler native_decide` | Permit this proof's declared compiler reduction boundary. |
| `axiom`, `flag` | A specific declaration receives a named exception as defined by the audit rules. A blanket flag for every declaration is invalid. |

The full audit compares actual and expected types with consistent universe parameters. It traverses all declarations used by the proof, including definitions, laws, witness and drop declarations. It rejects `sorryAx` and checks every custom axiom and implementation escape against the effective trust budget. An outstanding row generates its expected type and a typed OWED record without a fabricated Lean declaration or proof. An auditor that fails its strict build supplies no success receipt. See [MARS-TRUST-MODEL.md](MARS-TRUST-MODEL.md).

## Models, evidence and scope

A `quint` block pins its source, main module and Quint version. The compiler resolves each invariant, reachability witness, state constraint and model mapping in the typed module. Record the chosen `bounded`, `exhaustive` or `simulation` mode and its bounds. A declared mutant names a separate hashed file and its expected set of violated invariants. Check the full declared matrix before reporting its outcome. Use a mapped, named conjunction row to claim that a family of invariants holds together.

1. Bounded model checking and finite-instance exploration produce `evidence`. Report the backend, bounds, state constraint, invariant and observed witness next to the evidence. A measured observation requires a hashed receipt containing the claimed tree. Simulations, tests, mutant runs, ITF counterexamples and conformance replays have evidence scope. A counterexample names the row it refutes and pins its ITF bytes.
2. Induction with `proof veil` can discharge the specified invariant of the compiled Quint model. Bind the proof declaration, hash of the compiled Quint IR, pinned proof file and actual reachable-state proposition. A passing bounded search does not satisfy any part of the inductive proof obligation.
3. An implementation claim needs its own typed obligation, code artifact pin and audited proof connecting concrete behavior to the model. The requirement `USES` the model row with a checked subject mapping. Preserve both scopes in coverage and closure. A model-only result cannot promote the implementation row.

Evidence may cover a source requirement whose specified deliverable is a record. It can also `backs` one or more requirements. It never discharges a proof, supplies a `GIVEN` premise or satisfies a typed `USES` dependency. Preserve a source claim's scope even if its project attaches an additional gate.

A `constants` block registers a value extracted from a hashed file and a unique locator, or a declared mathematical constant. Audit literal provenance in pinned statements against the applicable declarations. If a locator has become ambiguous, require a renewed binding. Generate Lean during the build. Projects that retain generated files must check exact byte parity with regeneration and record the digest.

## Closure, release and change

Priority belongs to the obligation. It defaults to `MUST`. An open `MUST` blocks release. A `SHOULD` blocks until it closes or a recorded `waiver` names a valid ruling applicable to the reviewed row. A waiver unblocks that release decision and preserves the outstanding proof state. List `MAY` separately and exclude it from the release closure numerator and denominator. A `role gap` must declare an identifiable `owner`. Any outstanding requirement can name one.

Compute closure bottom-up. Check the row's elaborated contract, the nominated proof, the proof's dependencies and trust set, its non-vacuity controls, its source bindings and its fresh artifact pins. Distinguish a local proof under recorded assumptions from unconditional closure and report outstanding dependencies. A stale source, an old proof receipt or a model-only proof cannot lift an implementation row to closed. An author cannot set the computed result through a status word, a review, evidence label, extension or note. `status --json` must expose the computed counts by scope, priority and applicable closure rule from the resolved graph.

Each row may have one `pin REPO "commit"`. Use repeatable `also-read` fields for auxiliary revisions. Fresh checking recomputes artifact digests, the source statement digests and all bound receipt and tree records. Report a missing artifact separately from a mismatch. Reject a measured record with incomplete provenance. A historical record can preserve the observation and a design record can describe a planned run.

An OpenSpec companion lives at `openspec/specs/<capability>/obligations.mars`. A delta names its base module. `ADDED` and `MODIFIED` contain full blocks. `REMOVED` records a successor or reason. `RENAMED` records the successor ID. Each delta section occurs at most once and contains at least one entry. A row can be the target of only one operation in a delta. A change to `THE`, including a switch between prose and a Lean object, requires the specified authorizing ruling and digest. Compute the prospective result of the entire delta, resolve every reference, check it as a complete module and then publish that result. A failed application must leave the base intact. Field-level `diff` must identify both meaning changes and changes of evidence or trace. See [DRWATT-OPENSPEC-INTEROP.md](DRWATT-OPENSPEC-INTEROP.md).

## Extensions and diagnostics

Use `x-namespace.field "value"` for project metadata. A module can also use a namespaced evidence kind. Retain the namespace, field and value in the resolved graph and content digest. A consumer can ignore the meaning of an unknown namespace. It cannot use an extension to establish closure, relax a policy, change a core field, redefine an identifier or add a proof verb. Represent project tables in modules and separate typed review data in sidecars. Domain-specific predicates, transition systems and proof scripts belong in their pinned Lean or Quint sources.

For each error emit a stable rule code, message, source file, one-based line and Unicode code-point column, block ID when known, severity and a fix hint. Record the content hash of the affected row wherever available. Locations point to the current normalized source. Machine consumers read the schema-validated graph and diagnostic objects. No gate or guard should parse the language again.
