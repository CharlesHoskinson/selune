---
name: mars-drafting
description: Draft or revise MARS requirement rows, including source coverage, Lean propositions, proof scope, premise controls, and differential evidence for a production claim.
---

# Drafting MARS requirements

Start with the authoritative source sentence, its stable identifier and the declaring module. Read the module header and source directive. Keep the existing dialect when editing. For a new 1.1 module, start with `mars 1.1`. Its import graph adopts stricter proof credit. Each evidence module keeps its own adapter dialect. In a Selûne checkout use `mars-next/spec/MARS-1.0-SPEC.md` for row syntax and `mars-next/spec/MARS-1.1.md` for production linkage and differential evidence.

1. Identify the operation, input domain, observable result, and conditions under which the source promises that result. Include documented errors and refusals. If the source admits multiple outcomes, state the relation it actually guarantees. Split independent promises so that each failure identifies a requirement.
2. Give the row a stable ID. Bind a DrWatt sentence with its existing UID and exact statement digest. Bind a Markdown source with the label declared by the module. Preserve the original words and mark any deliberate strengthening or weakening with its reason.
3. Write an open row while intent is unsettled. Once the contract is precise, write a signature. Give each subject a type, each premise a name, and the conclusion a truth-valued Lean expression. Use a typed `USES` when the deduction depends on another row. Derive numerical constants from the cited source. Pick a witness satisfying all premises and, for each necessary premise, explain the input that breaks the conclusion when that premise is dropped.
4. For a model claim, identify the exact definition named by the proof. For a production claim, identify the shipped symbol, its artifact and the relation to the model. A v1.1 direct Lean binding uses an unconditional equation over data. It compares the pinned function's result to the expected result. When that connection is still owed, retain the implementation row and put the proved mathematical lemma on its own row.
5. Put tests on a separate evidence row with `backs`. For differential evidence, name the model copy, production operation, observations, supplied outcomes and excluded operations. Pick an input that distinguishes a deliberately wrong result. Record the smallest observed disagreement and its replay inputs. Imported Diffo summaries carry the producer's observations at derived scope.

A first signature can be this small.

```text
mars 1.1
module Inventory version 1.0.0

requirement Successor:
  status signature
  scope model
  subject count : `Nat`
  THE `nextCount` SHALL PROVE `Nat.succ count ≠ count`
  conclusion `Nat.succ count ≠ count`
end
```

For a production equation, copy the checked file path and its SHA-256 digest into both declarations. Replace the digest placeholder with the measured hash. The requirement declares its scope explicitly.

```text
lean-import Lamp from "Lamp.lean" sha256 "<digest>"
```

Inside the requirement use these fields with the matching theorem, subjects and witness.

```text
  scope implementation
  code_pin "Lamp.lean" sha256 "<digest>" symbol "Lamp.toggle"
```

For a Diffo import, use an evidence row with `kind x-diffo.campaign`, `label derived` and a pinned `file`. Inspect the campaign status before adding `backs`. For a local comparison, use `kind conformance`, a pinned inventory and `conforms MODEL trace-dir "traces" runner "queue"`. Start the `mars-pairs/1` inventory with `observation`, `domain`, `control`, `control_action` and `actions`. For each paired action supply `definition`, ordered `parameters`, `source`, `sha256`, `symbol` and `supplied`. Give an `excluded` reason for each operation outside the domain. The adapter receives an actions file and either `baseline` or `control`. It returns one observation per state.

Run `./bin/selune mars check FILE --fresh` and inspect `./bin/selune mars emit-lean FILE` to confirm the binders, hypotheses and conclusion. When a proof is supplied, run `./bin/selune mars status FILE --audit --json` and read the closure for that specific row. For the conformance adapter, exercise the example in `mars-next/examples/queue-diffo`. Report outstanding production links separately from proved formal statements.
