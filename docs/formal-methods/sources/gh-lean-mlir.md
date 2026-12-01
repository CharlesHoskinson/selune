# Primary Source: GitHub `opencompl/lean-mlir`

- **URL:** https://github.com/opencompl/lean-mlir
- **Retrieved via:** `gh api` (GitHub REST API)

## Repository Metadata
```json
{"default_branch":"main","description":"A minimal development of SSA theory","full_name":"opencompl/lean-mlir","html_url":"https://github.com/opencompl/lean-mlir","language":"Lean","license":"NOASSERTION","pushed_at":"2026-07-28T08:16:28Z","stargazers_count":286,"topics":[]}
```

## Latest Releases & Binary Assets (Architecture Check)
```json
[{"assets":[{"name":"Blase-x86_64-unknown-linux-gnu.tar.gz","size":18248870}],"name":"blase-v0.0.1","prerelease":true,"published_at":"2025-08-29T12:47:12Z","tag_name":"blase-v0.0.1"},{"assets":[],"name":"Artifact for ITP24 Paper","prerelease":false,"published_at":"2024-06-18T10:55:55Z","tag_name":"ITP24"},{"assets":[],"name":"v0.1.1","prerelease":false,"published_at":"2024-05-23T15:33:44Z","tag_name":"v0.1.1"}]
```

## Latest Tags
```json
[{"name":"v0.1.3","sha":"0c13dc6965f79dc99bb9b56f10df1d706c9e5eee"},{"name":"v0.1.2","sha":"fbf1102adda7627761d48c2f9a971eaa86d0d729"},{"name":"v0.1.1","sha":"7c874634c08a7d7ca257f856275c73b70ed6e70c"},{"name":"v0.1.0","sha":"0c804afbfcb8d249d07ce291ed8095116009f6dd"},{"name":"slowdown-1","sha":"d82afbe557691861dee0a9e9ea0c9187a4c3f201"}]
```

## Upstream README Excerpt (first 180 lines)

<h1>
Lean-MLIR
<img src="./images/logo.png"
     alt="LeanMLIR" title="LeanMLIR"
     class="center"
     width=80 height=80
     style="width: 2.5em; height: 2.5em"/>
</h1>
     
Theory of static single assignment developed in the Lean proof assistant.
We also build a wealth of tooling to interact closely with the [MLIR compiler ecosystem](https://mlir.llvm.org/),
to enable workflows that include formal verification in the day-to-day of MLIR development.

#### Documentation

- **Publication: [Verifying Peephole Rewriting In SSA Compiler IRs](https://arxiv.org/abs/2407.03685)**
- [API Documentation (auto-generated)](https://opencompl.github.io/lean-mlir/)

#### Installation

- First, setup the Lean toolchain with [elan](https://github.com/leanprover/elan?tab=readme-ov-file#installation).
- Next, run:

```
git clone https://github.com/opencompl/lean-mlir.git && cd lean-mlir && lake exe cache get && lake build
```

#### Core theorems

- The proof that rewrites preserve semantics is found at `denote_rewritePeepholeAt`.
- All core theorems are guarded by `#guard_msgs in #print axioms` to make sure that we never use `sorry` as an axiom to prove
  a core theorem of the framework.

#### Directory Structure

This directory structure is heavily inspired by the [Research Codebase Manifesto](https://www.moderndescartes.com/essays/research_code/).

#### `SSA/Core`: 

> Libraries for reusable components. Code is reviewed to
> engineering standards. Code is tested, covered by continuous integration, and
> should never be broken. Very low tolerance for tech debt.
> Breaking changes to core code should be accompanied by fixes to affected
> project code. The project owner should assist in identifying potential
> breakage. No need to fix experimental code.

##### `SSA/Projects`: 

> A top-level folder for each major effort (rough criteria: a project represents 1-6 months of work).
>   - Code is reviewed for correctness. Testing is recommended but optional, as
>     is continuous integration.
>   - No cross-project dependencies. If you need code from a different project,
>     either go through the effort of polishing the code into core, or clone
>     the code.
