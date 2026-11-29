# MARS 1.0

MARS gives each requirement a stable identifier and an explicit proof obligation. A module can bind an EARS sentence, a Quint invariant, a Lean declaration and the evidence from a particular run. The compiler resolves those bindings into one graph. It computes closure from the audit results and dependencies.

## Run the escrow example

Use Python 3.11 or later. The compiler uses the Python standard library. For this example, install Quint 0.35.0 with its Node runtime, a ready Veil workspace, Lake and Lean 4.35.0. The full checklist also uses DrWatt and the host's systemd user manager. Set `DRWATT` to the executable if it is outside the default search paths.

Run these commands from the repository root on the fleet host. The shell function applies the host's memory limits to each invocation.

```bash
source ~/.config/ai-scratch/agent-env.sh
capped() { systemd-run --user --scope -p MemoryMax=12G -p MemorySwapMax=2G -- "$@"; }
mars() { capped python3 -B mars-next/tools/mars1/mars1.py "$@"; }
project=mars-next/examples/token_escrow/obligations.mars

mars check "$project" --fresh
mars coverage "$project" --json
mars audit "$project"
mars status "$project" --audit --json
mars emit-graph "$project" --audit -o "$TMPDIR/escrow.graph.json"
capped python3 -B mars-next/examples/verify_checklist.py
```

The escrow audit prints four inductive model proofs, one Lean proof about debit arithmetic, and three typed journal obligations marked `OWED`. The status command lists the outstanding release blockers. Use `--audit` when you want the graph or status report to include proof credit from a new run.

## Write a module

Start with a module version and a requirement. This complete example describes the type of a missing proof.

```text
mars 1.0
module Inventory version 1.0.0

requirement NextCount:
  status signature
  subject count : `Nat`
  THE `count` SHALL PROVE `Nat.succ count ≠ count`
  conclusion `Nat.succ count ≠ count`
end
```

Use `mars1.py audit FILE` to see the expected type. To bind an existing proof, declare its Lean source and SHA-256 digest. A typed `USES` instantiates another row's obligation on shared subjects. A `witness` establishes that the premises can hold. A `drop` certificate exhibits a counterexample when a named premise is removed.

| Claim | What the compiler checks |
| --- | --- |
| Search or simulation | The declared model, search parameters, witness and observations. A successful run supplies evidence. |
| Model invariant | The selected Lean declaration has the expected reachable-state proposition for the pinned Quint IR and satisfies the trust budget. |
| Implementation property | A separate Lean obligation states the property of the implementation. A refinement can use an audited model row as a typed hypothesis. |

## Use the compiler output

| Task | Command |
| --- | --- |
| Recheck source digests and bound Lean artifacts | `check FILE --fresh --format json` |
| Exercise invariants, reachable witness and mutant matrix | `check FILE --exercise --format json` |
| Find uncovered source requirements | `coverage FILE --json` |
| List proof results and typed outstanding obligations | `audit FILE` |
| See release blockers by priority and scope | `status FILE --audit --json` |
| Read the resolved graph in another tool | `emit-graph FILE --audit` |
| Inspect generated Lean obligations | `emit-lean FILE` |
| Compare modules or apply an authorized OpenSpec change | `diff BASE REVISED` or `apply BASE DELTA -o RESULT` |

## Reference

- [Language specification](spec/MARS-1.0-SPEC.md) and [formal grammar](spec/GRAMMAR.ebnf)
- [Quint, Veil and Lean binding](spec/QUINT-VEIL-LEAN-BINDING.md) and [trust model](spec/MARS-TRUST-MODEL.md)
- [DrWatt, OpenSpec and freshness](spec/DRWATT-OPENSPEC-INTEROP.md) and [JSON Schemas](schemas/)
- [Escrow module](examples/token_escrow/obligations.mars) and [Selûne queue module](examples/selune_commit_queue/obligations.mars)
- [Verification summary](SUMMARY.md) and [ten-step command transcript](examples/VERIFY-REPORT.md)
