# MARS 1.1

MARS 1.1 adds differential evidence and changes implementation-proof credit. A module requests these semantics with `mars 1.1`. If any resolved module uses 1.1, the graph uses the stricter rules throughout. A graph containing only 1.0 modules retains its legacy closure rules.

## Proof transfer

An audit may establish a Lean theorem while the associated implementation requirement remains owed. To earn `implementation-proved` in 1.1, an ordinary Lean requirement needs explicit implementation scope and a single `code_pin` with the same source path and digest as a local `lean-import`. Use the fully qualified executable declaration name for the symbol. The independent auditor checks its owning module, safety and result equation. The left side of the equation must call the pinned declaration. Ordinary mathematical statements receive model proof credit. Non-Lean production semantics and refinement through a separate translation require further proof work. Keep those implementation requirements owed.

## Conformance

Use `kind conformance`, a pinned `file "pairs.json" sha256 "…"`, and `conforms MODEL trace-dir "traces" runner "NAME"`. The inventory declares the compared ITF state field, domain, deliberate control change, and action-to-definition pairs. Each measured action names its production source, digest, symbol, model definition and any values supplied by the harness. An exclusion gives a reason. Paths in the inventory are relative to that file. The inventory describes the reviewed boundary, including any model copies and exclusions. Its completeness and actual runtime dispatch require review.

During exercise, the checker validates the model path and sends the authorized adapter a JSON file containing only ITF actions and nondeterministic picks, plus a mode argument (`baseline` or `control`). The adapter returns an array of observations, one per state. The checker compares exact JSON values. For collections with multiple possible encodings, use a model observation with canonical ordering. A run requires complete baseline agreement and at least one observed control divergence. An adapter failure or invalid response ends the exercise. The receipt records the compared inputs, first diverging control step, inventory, trace digest and adapter digest. The adapter and its build are part of the empirical trust boundary.

Run the [queue example](../examples/queue-diffo/obligations.mars) from the repository root.

```sh
(cd libs/sim && moon build --target native --release mars_cancel_adapter)
adapter="$PWD/libs/sim/_build/native/release/build/hoskinson/agentic_sim/mars_cancel_adapter/mars_cancel_adapter.exe"
./bin/selune mars check mars-next/examples/queue-diffo/obligations.mars --fresh --exercise \
  --adapter queue="$adapter" --json
```

## Upstream Diffo campaigns

Run `./bin/selune mars diffo SUMMARY.json` on a single upstream campaign summary. Inspect `status` in the output. A zero exit acknowledges a valid import, including a report containing discrepancies. Bind the same bytes on a 1.1 evidence row using `kind x-diffo.campaign`, `label derived`, and `file "summary.json" sha256 "…"`. The importer keeps the upstream observations, commits, generator restrictions, comparison policy and reduced findings when supplied. A one-sided refusal is a discrepancy. Mutual refusal is reported separately from observed agreement. A run with only refusals or with missing comparisons is inconclusive. Run parsing checks provenance and accounting. Independent replay on the pinned sides establishes whether a reported difference is reproducible. [Diffo implementation](https://github.com/pae-labs/Diffo/tree/3a06876e9373d8506e3dda5c1c077feba0cf0b1a)

## Research behind the design

- Diffo found defects in unpaired executable copies and initial test harnesses that concealed differences. MARS records the pairing and tests a named change to the behavior. [Diffo, §§5–6](https://arxiv.org/abs/2612.15219v1)
- Cedar used a separately executable model and differential testing while developing its production engine. The queue pilot runs actual queue operations with expected observations withheld. [How We Built Cedar](https://www.amazon.science/publications/how-we-built-cedar-a-verification-guided-approach)
- Fonseca and colleagues found 16 defects in three verified distributed systems, concentrated around assumptions at verified component boundaries. The inventory makes supplied validation outcomes and excluded actions visible to the reviewer. [EuroSys paper](https://www.cs.purdue.edu/homes/pfonseca/papers/eurosys2017-dsbugs.pdf)
- Alive2 checks refinement for a particular translation under explicit bounds. A successful bounded check keeps those bounds. MARS likewise retains the conformance domain and sampled inputs. A future translation-validation backend would need to bind both programs and the semantics used by its validator. [Alive2](https://web.ist.utl.pt/nuno.lopes/pubs.php?id=alive2-pldi21)
