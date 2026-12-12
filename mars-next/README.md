# MARS 1.1

The native compiler accepts MARS 1.0 and 1.1. See the [MARS 1.1 specification](spec/MARS-1.1.md) for production proof bindings, Diffo imports and differential conformance.

MARS gives each requirement a stable identifier and an explicit proof obligation. A module can bind an EARS sentence, a Quint invariant, a Lean declaration and the evidence from a particular run. The compiler resolves those bindings into one graph. It computes closure from the audit results and dependencies.

## Run the escrow example

MARS ships as a pure native MoonBit 1.0 RC1 toolchain in [`libs/mars/`](../libs/mars/README.md) with no Python dependency. MARS 1.1 is the current version and takes in the MARS 0.3 features (owner ruling 2026-12-11). The compiler in this tree reports `mars1 1.1.0` (`./bin/selune mars --version`, exit 0) and accepts both `mars 1.0` and `mars 1.1` modules, although its `--help` header still says `MARS 1.0 CLI`. Build the native binary with `(cd libs/mars && moon build --frozen --target native --release --deny-warn cmd)` or invoke it directly via `./bin/selune mars`, which builds the release binary automatically on first use. There is no `mars build` subcommand. For the escrow example, install MoonBit 1.0 RC1, Quint 0.35.0 with its Node runtime, a ready Veil workspace, Lake and Lean 4.35.0. The full checklist also uses DrWatt. Set `DRWATT` to the executable if it is outside the default search paths. The MARS 1.1 statement-status additions and the `mars migrate --to 1.1` codemod land with lane R3 of the v0.7.0 release wave. They are present in the uncommitted working tree (`./bin/selune mars --help` lists `migrate`, exit 0) and await the lead's commit.

Run these commands from the repository root. On shared Linux hosts, you can wrap heavy `--exercise` or `audit` runs in a memory-capped `systemd-run --user --scope`.

```bash
# Build native MoonBit release binary once (or let ./bin/selune mars build it on first use)
(cd libs/mars && moon build --frozen --target native --release --deny-warn cmd)

project=mars-next/examples/token_escrow/obligations.mars

./bin/selune mars check "$project" --fresh
./bin/selune mars coverage "$project" --json
./bin/selune mars audit "$project"
./bin/selune mars status "$project" --audit --json
./bin/selune mars emit-graph "$project" --audit -o "${TMPDIR:-/tmp}/escrow.graph.json"
./bin/selune mars self-test
./bin/selune mars verify-checklist mars-next/examples/token_escrow/checklist.toml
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

Use `./bin/selune mars audit FILE` to see the expected type. To bind an existing proof, declare its Lean source and SHA-256 digest. A typed `USES` instantiates another row's obligation on shared subjects. A `witness` establishes that the premises can hold. A `drop` certificate exhibits a counterexample when a named premise is removed.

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
| Run the built-in native compiler self-test suite | `self-test` |
| Run the 10-step project-agnostic verification checklist | `verify-checklist mars-next/examples/token_escrow/checklist.toml` |

## Reference

- [Language specification](spec/MARS-1.0-SPEC.md) and [formal grammar](spec/GRAMMAR.ebnf)
- [Quint, Veil and Lean binding](spec/QUINT-VEIL-LEAN-BINDING.md) and [trust model](spec/MARS-TRUST-MODEL.md)
- [DrWatt, OpenSpec and freshness](spec/DRWATT-OPENSPEC-INTEROP.md) and [JSON Schemas](schemas/)
- [Escrow module](examples/token_escrow/obligations.mars) and [Selûne queue module](examples/selune_commit_queue/obligations.mars)
- [Verification summary](SUMMARY.md) and [ten-step command transcript](examples/VERIFY-REPORT.md)
