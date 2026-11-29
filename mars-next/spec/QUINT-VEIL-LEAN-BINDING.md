# Quint, Veil and Lean bindings in MARS 1.0

A row can concern a transition system, an implementation, or a relation between them. Record the scope with the result. The binding below uses Quint 0.35.0, Veil 2.0 and Lean 4.35.0. The [core specification](MARS-1.0-SPEC.md) defines the row forms and release rules.

| Level | Binding | What a successful check establishes | Effect on the row |
| --- | --- | --- | --- |
| 1. Model exploration | `evidence` with `kind model-check`, tool, mode and bounds | The reported observations for the selected model, instance and search | Evidence only. A requirement remains open until its own proof passes. |
| 2. Model proof | ``proof veil `decl` from quint Q invariant inv`` | The embedded predicate holds in every reachable state of the pinned Quint transition system, under its parameters and assumptions | Discharge the model row after fidelity, trust and dependency checks pass. |
| 3. Model-to-code refinement | An implementation `PROVE` row with `USES` of a model row | The pinned code satisfies the stated relation to the embedded model under the row's hypotheses | Discharge the implementation claim only after its own proof and dependencies pass. |

A finite exhaustive search can enumerate all states of its declared instance. Its result still has level 1. A thousand matching traces have the same scope as one matching trace. To transfer safety to code, state the representation relation, relate initial states and show that each implementation step preserves the relation. Bind those obligations or an equivalent refinement theorem to versioned implementation artifacts. Check that the implementation claim follows from the model invariant through that relation.

## Model identity and predicate lookup (Q1, V1)

Use a `quint` block to name a model. In this syntax illustration, replace each `H…` string with the lowercase SHA-256 digest of the indicated bytes.

```mars
quint Channel:
  file "channel.qnt" sha256 "Hsource"
  main channel
  version "0.35.0"
  checks inv_ordered, inv_unique, inv_all
  witness delivered
  state-constraint finiteIds
  mode bounded
  bounds { max-steps = 12, N = 4 }
  ir "channel.ir.json" sha256 "Hir"
  proofs "ChannelProofs.lean" sha256 "Hproofs"
  models inv_ordered R-order
  models inv_unique R-unique
  models inv_all R-all
  conjunction inv_all = inv_ordered, inv_unique
  mutant "duplicate" file "mutants/duplicate.qnt" sha256 "Hmutant" expect violates inv_unique, inv_all
end
```

Resolve paths relative to the file that declares the block. Verify each artifact's raw bytes. Check the installed Quint version. Run the Quint typechecker as part of compilation. Resolve `main` in the resulting IR. Use the compiler's resolved symbol table and type information to check each invariant, witness and state constraint. Each name must denote a parameter-free Boolean state predicate in the selected module. Reject a missing, ambiguous, wrong-typed or action-qualified predicate. A different module may declare the same spelling.

Use this compile invocation for the current Veil profile. Supply the declared checks, in order, as one comma-separated argument. The ordered list must also match the `quint_module` declaration in the proof source.

```sh
quint compile --target json --flatten=false --main MAIN \
  --init init --step step --invariant CHECKS SOURCE.qnt > model.ir.json
```

Hash stdout as bytes, including its final newline. Use a file descriptor for stdout. Require a successful exit and a complete, valid IR document. Keep stderr out of the artifact. JSON reformatting changes its identity. During freshness verification, recompile from the current source and transitive imports using the same arguments. Compare the result to the declared IR and its digest. An `ir` pin and a `proofs` pin are mandatory for a `proof veil` binding.

To check extra state predicates, compile a separate selection that includes them. Keep the proof IR tied to the declared `checks` list. A witness lookup proves that the name exists and is Boolean. Credit reachability only when a checked proof or replayable run reaches a state satisfying that witness under the stated constraints.

## Finite searches, counterexamples and conformance (Q2–Q5)

A `models inv ROW` field relates one model predicate to one requirement. A `checks` list inside model evidence uses qualified names such as `Channel.inv_unique`. Inherit the declared model scope. Record any narrower scope in the evidence. Show the tool, mode, bounds, witness observation and state constraint alongside the evidence in coverage. Every numeric bound has a unique key and a nonnegative integral value.

| Mode | Required interpretation of the result |
| --- | --- |
| `bounded` | Supply `max-steps`. A value of zero checks initial states. The reference Veil driver adds a depth component and disables transitions at the limit. |
| `exhaustive` | Supply a finite instance and its constraints. Omit search limits. Require completed traversal before reporting exhaustive coverage. A stopped or resource-limited traversal is incomplete. |
| `simulation` | Supply `max-steps`, positive `max-samples` and `seed`. The reference driver runs Quint's TypeScript simulator with all three values. Record them to reproduce an observation. |

The reserved search keys are `max-steps`, `max-samples` and `seed`. Each mode accepts only its listed search keys. Other numeric entries, such as `N = 4`, must name declared integer constants of the selected Quint model. Bind those constants in the instance used for the run. Use the same bindings for the original model, each mutant and the witness search. Report the instance with its search parameters. The parameterized proof retains the identity of its own embedded model.

For a simulation with a state constraint, include an observation only when every state from the initial state through the observation satisfies the constraint. Track this condition across the trace. A trace that leaves the constraint and later reenters cannot yield a violation or witness after the first departure. Invoke `mars1 check MODULE --exercise --format json` to run the declared original and mutant cells and search for the witness.

`veil.mc`, `apalache` and `tlc` identify model-checking backends. For a simulation, record the actual simulator. Treat process errors, solver unknowns and interrupted searches as incomplete results. The acceptance status of a run applies only to the selection and constraints recorded in its receipt.

A `kind counterexample` entry binds an ITF trace with `itf "trace.itf.json" sha256 "…"` and names its target with `refutes ROW`. The `models` mappings and optional evidence `checks` must identify one target invariant. `check --exercise` replays the trace against the pinned Quint model with Veil. It requires exact coverage of the model's state variables, a valid initial state and a legal transition between each consecutive pair. It enforces the instance parameters, state constraints and declared step bound. A successful refutation reaches the recorded final state with the target invariant false. A model counterexample refutes an implementation claim only when the refinement establishes the correspondence and the implementation reproduces the behavior.

A `kind conformance` entry uses `conforms Channel trace-dir "traces" runner "adapter"`. The ordinary check resolves the model, verifies the directory exists and validates the runner name. For a live replay, bind that name to an executable chosen by the caller.

```sh
mars1 check obligations.mars --exercise --adapter adapter=/path/to/adapter --format json
```

The exercise requires at least one `*.json` file directly inside the trace directory. It processes them in sorted path order. For each file, Veil first checks the exact recorded model path. The checker then invokes the authorized executable directly, passing the absolute trace path as its sole argument. The working directory is the evidence module's directory. The adapter checks the implementation's observed outcomes against that trace. Exit zero accepts the replay. A missing adapter, failed model replay, nonzero adapter exit or timeout fails the exercise.

A successful JSON report includes `replays` keyed by evidence row. Each replay records the state count and the SHA-256 of the trace bytes. For measured conformance, pin a receipt identifying the runner revision, trace files and digests, implementation, observations and exit status. A changed runner, trace set or implementation invalidates the observation. Use the [measured receipt format](DRWATT-OPENSPEC-INTEROP.md).

## Mutants and conjunctions (Q6, V8)

For each named mutant, verify its source digest and compile it with the original main, parameters, invariant list and constraints. Check every invariant individually on both the original model and each mutant. Record the outcome of each cell and any counterexample. The expected set in `expect violates` must equal the observed set. An extra failure, missing failure or inconclusive result invalidates the matrix claim. A combined run that stops at its first violation cannot establish the rest of the matrix. Retain the search mode when reporting a passing cell.

A claim about `inv_all` or another aggregate invariant requires a named aggregate predicate, its own `models` row and an explicit `conjunction` field. Require distinct members from `checks`. Resolve each member and compare the aggregate definition with their conjunction in the typed model. A declared conjunction must cover the full set the row claims. Check a separate `holds%` obligation for the aggregate. Three individual model proofs alone leave the aggregate row owed.

## Independent proof binding (V1–V6)

1. Verify the source, IR, proof source, tool versions and imported artifacts before the proof run.
2. Build the embedded model from the pinned IR with the selected main, `init`, `step` and invariant list.
3. Build the proof module against that embedding. Require strict compilation. Pin any other source that contributes declarations to the proof.
4. Independently generate the expected `holds% inv` type in an obligation module that imports the clean model and its embedding library. The proposition must quantify over the same theory, state and reachability relation.
5. Run `quint verify SOURCE --backend veil --main MAIN --invariants CHECKS --proofs PROOFS`. Check the declared proof name independently against the expected type. An unrelated theorem in the same file cannot discharge the row.
6. Run the MARS fidelity and trust audit on the compiled declarations. Apply the same audit to ordinary declarations, laws, `USES` hypotheses, witness proofs and premise-removal countermodels as appropriate.
7. Record the row, model scope, compiler and IR identity, proof identity, actual logical axioms, executable exceptions and receipt. Invalidate the result when a contributing pin changes.

Use Lean kernel comparison with rigid universe parameters. Require the same universe arity. Substitute one common ordered list of symbolic levels before comparing the actual type with the expected definition's value. A single instantiation at `Type 0` cannot certify a polymorphic row. The `OWED` path elaborates and audits the expected type without looking up an absent proof. See the [trust model and executable interface](MARS-TRUST-MODEL.md).

## Constants and generated artifacts (V5, V7)

A `constants` block declares the source of numeric literals in pinned statements. For example, `extract MAX_DELAY from "settings.txt:8" sha256 "…"` binds a named value. The digest covers the entire unmodified file. The positive line number locates a single unambiguous decimal natural on that line. Reject a stale digest, out-of-range line, duplicate name or ambiguous extraction. `math 0, 1` declares permitted mathematical constants. An import brings in the declared constants under its namespace.

Compare the literals used in each pinned proposition, binder, premise and typed conclusion with its applicable extraction and mathematical constants. Record the value and its provenance. An unregistered value fails the binding. The core extraction profile supports decimal naturals. Require a declared extraction extension for richer encodings. Constants authored inside a pinned foreign model have that model's source and IR identity.

Generate obligation modules, manifests and audit drivers as build products. Compile the driver and proof inputs with `-DwarningAsError=true`. Store the generated bytes' digest in the receipt. If a project distributes a generated file, regenerate it and compare its bytes before accepting the receipt. Never substitute a copied theorem signature for the independently derived expectation.
