# Primary Source: GitHub `leanprover/LNSym`

- **URL:** https://github.com/leanprover/LNSym
- **Retrieved via:** `gh api` (GitHub REST API)

## Repository Metadata
```json
{"default_branch":"main","description":"Armv8 Native Code Symbolic Simulator in Lean","full_name":"leanprover/LNSym","html_url":"https://github.com/leanprover/LNSym","language":"Lean","license":"Apache-2.0","pushed_at":"2026-11-29T00:09:47Z","stargazers_count":128,"topics":["lean4"]}
```

## Latest Releases & Binary Assets (Architecture Check)
```json
[]
```

## Latest Tags
```json
[{"name":"potential-memory-leak","sha":"6eb94d4a7a7d9d07a4f1ea562f445f7675b26d77"}]
```

## Upstream README Excerpt (first 180 lines)

# LNSym: Native Code Symbolic Simulator in Lean
[![CI](https://github.com/leanprover/LNSym/actions/workflows/ci.yml/badge.svg)](https://github.com/leanprover/LNSym/actions/workflows/ci.yml)

LNSym is a symbolic simulator for Armv8 machine-code programs.

Please see the [LICENSE](./LICENSE) file for LNSym's licensing and
[CONTRIBUTING.md](./CONTRIBUTING.md) for external contribution
guidelines.

## Prerequisites

Install Lean4 and your preferred editor's plug-in on your machine by
following [these
instructions](https://leanprover-community.github.io/get_started.html).

## Build Instructions

Run `make` at the top-level of LNSym to fetch the Lean4 dependencies,
build this library (including the proofs), and run conformance
testing. Note that if you are not on an Aarch64 machine, conformance
testing will be skipped.

The default `make` command corresponds to the following invocation:

```make all VERBOSE=--verbose NUM_TESTS=20```

### Other Makefile targets

`clean`: remove build outputs.

`clean_all`: `clean` plus remove Lean dependencies and
    all benchmarking and profiling data.

`specs`: [run under `all`] builds only the specifications of
native-code programs of interest.

`proofs`: [run under `all`] builds only the proofs.

`tests`: [run under `all`] builds concrete tests.

`cosim`: [run under `all`] perform conformance testing.

`awslc_elf`: perform ELF loading tests for AWS-LC.

`benchmarks`: run benchmarks for the symbolic simulator.

`profiler`: run a single round of each benchmark, with the profiler enabled

### Makefile variables that can be passed in at the command line

`VERBOSE`: Verbose mode; prints disassembly of the instructions being
 tested. Default: on.

`NUM_TESTS`: Number of random tests/instruction class. Default: 20.

## Directory Overview

- `Arm`: Formalization of the Armv8 Aarch64 ISA
- `Specs`: Specifications of algorithms of interest
- `Proofs`: Proofs of Arm native-code programs
- `Tests`: Concrete tests of Arm native-code programs
