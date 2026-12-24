<p align="center">
  <img src="design/art/selune/01-selune-hero-emblem.png" alt="Selûne" width="360">
</p>

<h1 align="center">Selûne</h1>

<p align="center">
  Selûne lets several coding agents change one MoonBit repository at the same time. Each agent works in its own sandboxed Git worktree cell. The command <code>agentic commit</code> lands a change only after <code>moon check</code>, <code>moon test</code> and the integrity gate that protects the tests have each recorded a passing verdict for the exact tree that lands.
</p>

<p align="center">
  <a href="LICENSE"><img src="https://img.shields.io/badge/license-Apache--2.0-blue.svg" alt="Apache-2.0 License"></a>
  <a href="https://github.com/CharlesHoskinson/selune/actions/workflows/pages.yml"><img src="https://img.shields.io/badge/GitHub%20Pages-Live-38BDF8.svg" alt="GitHub Pages"></a>
  <a href="toolchain.lock"><img src="https://img.shields.io/badge/MoonBit-1.0%20RC3-38BDF8.svg" alt="MoonBit 1.0 RC3"></a>
  <a href="docs/SELUNE-IMPROVEMENTS-LOG.md"><img src="https://img.shields.io/badge/Python-0%20files%20in%20platform-10B981.svg" alt="Python: 0 files in platform"></a>
</p>

<p align="center">
  Latest platform tag: <a href="https://github.com/CharlesHoskinson/selune/releases/tag/v0.7.0">v0.7.0</a> (2026-12-12, <a href="docs/SELUNE-V070-RELEASE-NOTES.md">release notes</a>). Latest Silverfire tag: <a href="https://github.com/CharlesHoskinson/selune/releases/tag/silverfire-v1.1.0">silverfire-v1.1.0</a> (2026-12-22). Both tags pinned MoonBit 1.0 RC2 and <code>moonbitlang/x@0.5.9</code>; <code>master</code> is ahead of both tags and pins MoonBit <code>1.0.0-rc3+59b6157b9</code> with <code>moonbitlang/x@0.5.10</code>.
</p>

<p align="center">
  <a href="https://charleshoskinson.github.io/selune/"><strong>Documentation</strong></a> ·
  <a href="#quickstart"><strong>Quickstart</strong></a> ·
  <a href="#fork--agent-adapters"><strong>Fork &amp; Adapters</strong></a> ·
  <a href="#why-build-on-moonbit"><strong>Why MoonBit</strong></a> ·
  <a href="#intellectual-lineage"><strong>Lineage</strong></a> ·
  <a href="#technology-stack-deep-dive"><strong>Stack Deep Dive</strong></a> ·
  <a href="#10-dreamscape-context-engine-libsramdisk"><strong>Dreamscape</strong></a> ·
  <a href="#11-jenevelle-web-runtime-libsjenevelle"><strong>Jenevelle</strong></a> ·
  <a href="#12-warden-process-auditor-libswarden"><strong>Warden</strong></a> ·
  <a href="#self-improvement-memory"><strong>SIM</strong></a> ·
  <a href="#silverfire"><strong>Silverfire</strong></a> ·
  <a href="#the-cardano-conway-ledger"><strong>Cardano Conway</strong></a> ·
  <a href="#why-algebra-helps-assurance-and-how-the-other-parts-come-together"><strong>Algebra &amp; Assurance</strong></a> ·
  <a href="#selûnecraft-v3"><strong>SelûneCraft</strong></a> ·
  <a href="#verification-status"><strong>Verification</strong></a> ·
  <a href="#repository-map"><strong>Repository map</strong></a> ·
  <a href="CONTRIBUTING.md"><strong>Contributing</strong></a>
</p>


Selûne is a set of MoonBit 1.0 RC3 command-line tools. An agent works in a cell, a locked, detached Git worktree with a private object store. The agent's commands there run inside Bubblewrap (`bwrap`), the Linux sandbox. Agents change code through typed edit operations such as `Rename` and `ReplaceBody`, and `./bin/selune agentic` checks each change before it lands on the target branch. Git holds the authoritative source. Selûne builds compiler facts from each Git revision into a [SQLite fact store](#storage-sqlite-with-a-graph-adapter-on-top), which also holds the evidence of every validation run. The install scripts in `adapters/` give each supported agent CLI its configuration and the held-out test guard.

Say two agents start from the same commit and work in one package. Agent 1 renames a helper function. Agent 2 rewrites the body of a function that calls the helper by its old name. Each agent writes a plan with its operations and its read set: the definitions it looked at and the digest it saw for each. Selûne publishes the digests as facts for a revision. An interface digest hashes a definition's signature, which `moon info` supplies for exported definitions and Selûne reads from source for the rest. A body digest hashes the source.

Proposal builds a candidate tree from the base commit and applies the operations through `agentic propose`. Validation then runs three checks through `agentic validate`. The integrity gate compares the candidate with its base. It rejects any change to `held_out_tests/` and any hand edit to a verdict in an `obligations.mars` ledger. A deleted test or a weakened assertion passes only with a token from a spec-only reviewer, a reviewer who approved the change without seeing the implementation diff. The commands `moon check` and `moon test` then run inside `bwrap`, and each check that runs writes an evidence record.

Agent 1 commits first, and the branch moves. The rename changed the helper's interface digest, so Agent 2's read set no longer matches the head. That mismatch triggers typed replay: `agentic commit` applies Agent 2's `ReplaceBody` again on the new head. It rewrites the call to the helper's new name, taken from the operation log of landed changes. Selûne then validates the replayed tree, rechecking the definitions that depend on the changed interface and rerunning only the tests whose dependencies changed.

Publication moves the branch with a compare-and-swap update in `agentic commit`, and the update fails if the branch moved again. It reports the status `replayed_and_committed`. When the edit does not apply or a check fails, the status is `conflict` or `rejected` and the branch stays where it was. The command `./bin/selune agentic self-test` runs this sequence as its E2E 07 case, and the [deep dive](#4-structured-edits-read-set-replay-and-the-commit-queue-libsclicmd-libsqueue) follows it through the code.

<p align="center">
  <img src="design/art/readme/01-staged-change-workflow.png" alt="Staged change workflow. Five coding agents feed context build, then find, deps and impact queries on the MoonBit compiler facts, then propose and validate, where a shield marks the held-out tests. Commit writes the change to Git, drawn along the bottom as the only authority, and a dashed arrow leads from commit to revert." width="720">
</p>

Each evidence record carries one verdict from a fixed set of ten words, such as `passed`, `failed`, `timeout` and `unknown`. A record is named by the SHA-256 hash of its content. The subcommand `agentic commit` needs one record for each of the three checks and recomputes every hash. It refuses the change when a record was altered or names another candidate or tree. It also refuses any verdict on those three records other than `passed` or `proved`. A `moon prove` record outside the three blocks the change when it reports a refutation or a tool error. A `timeout`, `unknown` or `unsupported` proof verdict is recorded and lands as advisory evidence, and with `--strict-proof-gate` only `proved` lands.

A finished cell can also land through `./bin/selune cells land`. That command merges the cell's commit onto the branch with `git merge-tree` and runs the caller's validator command in a separate validation sandbox. It moves the branch only when that validator passed on the exact tree that lands.

MARS is Selûne's obligation language. The compiler in this tree is `mars1 1.1.0` (`./bin/selune mars --version`) and accepts both `mars 1.0` and `mars 1.1` modules (`./bin/selune mars --help` prints `mars1 — Native MoonBit MARS 1.0/1.1 CLI`). At `28fdeb4c`, 34 `.mars` files are tracked: 21 start with `mars 1.0` and 13 start with `mars 1.1`. An obligation module, such as `examples/hello-selune/obligations.mars`, states requirements and policies and records the evidence for each one. The command `./bin/selune mars check` checks a module with the native compiler in `libs/mars`. In `mars 1.1`, ledger sources may write only `open`, `claimed` or `assumed` as statement statuses while `proved` and `refuted` are computed by the compiler, and `./bin/selune mars migrate` converts existing ledgers to `mars 1.1`.

Typed edits, impact queries and replay run on the MoonBit toolchain. For Rust, TypeScript, Python and Go, a manifest in `plugins/language-adapters/` names the language server and the check and test commands. It also maps their results onto the ten verdicts. The command `./bin/selune init --target DIR --lang rust` validates the Rust manifest and writes a `.lsp.json` that points the agent at `rust-analyzer`. Every setup needs MoonBit `1.0.0-rc3+59b6157b9`, pinned in `toolchain.lock`. The Quickstart installs it right after the clone.

## Quickstart

See the [contributor checklist and Containerfile targets](docs/ISSUE-WORKFLOWS.md) for portable tests, native setup and change-specific gates.

This walkthrough takes you from a fresh clone to a landed change. You rename a function in the bundled LedgerFlow application through the staged workflow, and the queue builds, validates and commits the change. The commands run on Linux and WSL2.

### Install the pinned toolchain

The file [toolchain.lock](toolchain.lock) pins the platform's tools. Fact manifests and evidence records carry the raw lock-file SHA-256 (`tc:sha256:f704dcec...1a9a5a`, also recorded in `lock_entries`), which is distinct from the Q05 resolved lock-set digest (`tc:sha256:19e98fe3...8d4156`, which frames the relative lock path; see [docs/TOOLCHAIN-FACTS.md](docs/TOOLCHAIN-FACTS.md)). The doctor checks the installed compiler against the MoonBit pin `1.0.0-rc3+59b6157b9`, so install that exact release. On Linux, the [verified installer](docs/DEVEX-ONBOARDING.md) checks archive hashes and supports a custom prefix. Use an empty installation directory for this checkout.

```bash
git clone https://github.com/CharlesHoskinson/selune.git
cd selune
prefix="$HOME/.local/selune-rc3"
scripts/install-locked-tools.sh "$prefix" moonbit
export MOON_HOME="$prefix/moon"
export PATH="$MOON_HOME/bin:$PATH"
moonc -v
```

Check that `moonc -v` prints `v1.0.0-rc3+59b6157b9 (2026-12-22)`. Keep both `MOON_HOME` and `PATH` in your shell profile to use this SDK in new terminals.

The agent workflow needs Git 2.51 or later, Node.js 26.13.1, bubblewrap 0.13.1, a C compiler, the SQLite library with its headers, and `jq`. Install them, then run the doctor in strict mode.

```bash
./bin/selune doctor --strict-tier 1
```

The doctor prints the lock digest and one line per tool, grouped in tiers. Tier 0 is the MoonBit toolchain, Tier 1 adds the agent workflow tools, and Tier 2 adds the formal proof tools. The strict check fails when a required Tier 0 or Tier 1 tool is missing. It also fails when `moonc`, Node.js or bubblewrap differs from its pin.

For each failure the doctor prints the fix under `Actionable next steps`. When your distribution's `/usr/bin/node` is older than the pin, the fix puts the pinned Node.js first on `PATH`, for example with `mise use node@26.13.1`. A machine ready for the agent workflow ends with a line such as `Summary: Tier 0=READY | Tier 1=READY | Tier 2=NEEDS SETUP | Vendors=0/3`. The vendor count covers optional grammar repositories and does not change the result.

Tier 2 is optional for the agent workflow, and its label uses the same words in the tier header and in the summary: `READY`, `NEEDS SETUP` when one of its own checks fails, or `BLOCKED (Tier 1)` when its own checks pass but Tier 0 or Tier 1 does not. Only `--strict-tier 2` turns an unready Tier 2 into a failing exit code. The `quint-veil` check is ready only when `spec/.lake` exists and the bootstrap receipt `spec/.lake/selune-formal-bootstrap.json` records a passed Veil import for the current Lean version, `spec/lean-toolchain` and `spec/lake-manifest.json`. Run `./bin/selune spec-build` to build `spec/` in a 12G memory-capped scope and write that receipt; it refuses to start while the disk governor's `STOP` flag exists. The `lean` check reports the Lean that `spec/` resolves, and `lean-on-path` reports the Lean on your own `PATH`, which tools run outside `spec/` use. The `smt-solvers` check warns when Z3 or CVC5 differs from its `toolchain.lock` pin, because `moon prove` then refuses to run.

### Run the tests

The starter in `examples/hello-selune` type-checks a small escrow counter and runs its tests. It proves the counter's bounds with `moon prove` when Z3 or CVC5 is present, and it checks its MARS obligations. The full run then tests every library under `libs/`.

```bash
./bin/selune hello
./bin/selune test
```

The step `hello` builds the native MARS compiler on its first run, runs five tests, and ends with `hello-selune passed!`. With a solver installed it also prints `4 goals proved`. Without one it prints `Skipping moon prove`, which means that the proof step did not run and nothing was proved. The step `test` runs `moon test --deny-warn --target native` across the library modules under `libs/` and prints a per-library pass and fail summary. The full run takes several minutes.

### Land a staged change

The agentic CLI works on a Git repository through compiler-resolved facts. You give it a typed edit plan. It builds the candidate in an isolated worktree, validates it and lands it with a compare-and-swap on the branch head. Facts, candidates and evidence live in the repository's SQLite fact store, whose tables are in [schemas/fact_store.sql](schemas/fact_store.sql).

The bundled [beta-app/ledgerflow](beta-app/ledgerflow/README.md) is a MoonBit application with external acceptance tests. Copy it from a clean checkout (omitting any local `_build` directories if you already ran builds in this clone) into a sibling directory tree that preserves the relative `vendor/moonbitlang_x` path so both `$DEMO` and its acceptance suite resolve `moonbitlang/x@0.5.10` offline without modifying workspace manifests. Pick a `$DEMO_ROOT` path that does not exist yet. The copy of `toolchain.lock` gives the demo repository the same toolchain digest. The baseline commit uses your Git identity, so set `user.name` and `user.email` first if `git config user.email` prints nothing.

```bash
DEMO_ROOT="$PWD/../ledgerflow-demo"
DEMO="$DEMO_ROOT/beta-app/ledgerflow"
mkdir -p "$DEMO_ROOT/beta-app" "$DEMO_ROOT/vendor"
cp -R beta-app/ledgerflow "$DEMO"
cp -R vendor/moonbitlang_x "$DEMO_ROOT/vendor/"
cp toolchain.lock "$DEMO/"
git -C "$DEMO" init -q
git -C "$DEMO" add -A
git -C "$DEMO" commit -qm "baseline ledgerflow"
```

The task is to rename `normalize_subject` in the `auth` package to `canonicalize_subject`. Start with a context pack for the task.

```bash
./bin/selune agentic --repo "$DEMO" context build --task "rename normalize_subject to canonicalize_subject"
```

The first call builds the native `agentic` binary. The pack holds a `pack_id`, the revision, the target definition, its dependents and the tests that cover them, within a 16,000 token budget. The function `extract_principal` calls the target directly, and `Gateway::handle_balance` reaches it through the rate limiter. Each entry names its provenance: `compiler_resolved` for facts from the compiler and `parser_extracted` for the entry point that the parser found.

Next, look up the definition and write the edit plan. The query `find` returns the definition's file, line 61, its signature `pub fn normalize_subject(String) -> String`, its logical id and its body, interface and closure digests. The plan names its base revision, a typed `Rename` of that logical id and a read set with the interface digest that you saw. At commit time the queue compares the base with the branch head, and the recorded digest with the definition's interface at the head. That is how it detects a change that another agent landed in the meantime.

```bash
BASE="rev:$(git -C "$DEMO" rev-parse HEAD)"
FOUND="$(./bin/selune agentic --repo "$DEMO" find --name normalize_subject)"
echo "$FOUND"
SYM="$(echo "$FOUND" | jq -r '.definitions[0].logical_id')"
SEEN="$(echo "$FOUND" | jq -r '.definitions[0].interface_digest')"
PLAN="$PWD/../rename-plan.json"
cat > "$PLAN" <<EOF
{
  "base": "$BASE",
  "operations": [
    { "op": "Rename", "symbol": "$SYM", "new_name": "canonicalize_subject" }
  ],
  "read_set": [
    { "logical": "$SYM", "seen": "$SEEN" }
  ]
}
EOF
PROPOSAL="$(./bin/selune agentic --repo "$DEMO" propose --base "$BASE" --plan "$PLAN")"
echo "$PROPOSAL"
CAND="$(echo "$PROPOSAL" | jq -r .candidate_id)"
```

The step `propose` applies the rename to the definition and every call site in a candidate tree. It prints `"status": "proposed"`, a `cand:sha256:` candidate id and the changed packages `packages/auth` and `packages/ratelimit`. Nothing changes on the branch yet. Validate the candidate, then commit it.

```bash
./bin/selune agentic --repo "$DEMO" validate --candidate "$CAND"
./bin/selune agentic --repo "$DEMO" commit --candidate "$CAND"
git -C "$DEMO" log --oneline
```

The step `validate` runs the integrity gate, `moon check` and `moon test` on the candidate under memory, task, output and time limits. It returns `"state": "completed"`, the evidence ids and an integrity gate result with `"passed": true`. The integrity gate compares the test inventories of the base and the candidate, so a candidate that deletes or weakens a test passes only with a spec-only reviewer's token. The step `commit` accepts the three records only with the verdict `passed` or `proved`, bound to this candidate's closure digest. It lands the tree and returns `"status": "committed"`, the new revision and `"commit_queue_verified": true`. The log shows `agentic commit cand:sha256:...` above the baseline.

### Attach an agent CLI

Each directory under [adapters/](adapters/README.md) holds an installer for one agent CLI. An installer writes the CLI's project configuration into a target repository. It wires the Selûne MCP server, registers the shared `PreToolUse` guard for `held_out_tests/` and `obligations.mars`, and installs the agent rules. Install the Claude Code adapter into the demo repository and verify it.

```bash
./adapters/claude-code/install.sh --target "$DEMO"
./adapters/claude-code/install.sh --target "$DEMO" --check
```

The installer prints an `[installed]` line for each file that it writes. The `.mcp.json` file starts the Selûne MCP server, and `scripts/selune-guard-held-out.sh` is the guard. The check prints an `[OK]` line per item and ends with `Claude Code adapter check PASSED`.

With Claude Code installed, start `claude` in `$DEMO` and trust the folder when it asks. Claude Code runs project hooks and MCP servers only in a trusted workspace. The agent then reaches the staged workflow through the Selûne MCP tools. The guard denies agent edits to protected paths, and `commit` refuses a candidate whose integrity gate record shows a change to the held-out tests. The other installers take the same `--target`, `--dry-run` and `--check` flags. [docs/AGENT-CLI-ADAPTERS.md](docs/AGENT-CLI-ADAPTERS.md) describes the hook payloads and trust boundaries of each CLI.

### Check a MARS module

MARS, Selûne's obligation language, ties each requirement to its MoonBit code, tests and Lean proofs. The native compiler in `libs/mars` parses and type-checks an obligation module. With `--fresh` it also recomputes the digests of every source and Lean artifact that the module binds, so an edited source shows up as stale. Run it from your clone.

```bash
./bin/selune mars check mars-next/examples/token_escrow/obligations.mars --fresh
```

The check ends with this line:

```text
OK module=TokenEscrow rows=12 diagnostics=0 stale_sources=0
```

Each row is one top-level block of the module: a requirement, or a trust, constants or Quint block that the requirements use. [docs/MARS.md](docs/MARS.md) covers the language, the audit that grants proof credit and the other subcommands. [docs/DEVEX-ONBOARDING.md](docs/DEVEX-ONBOARDING.md) has the longer onboarding paths, and `./bin/selune --help` shows the other commands.

### Run the release gates

Four commands gate a release. The Warden gate, `./bin/selune warden gate`, fails when the Warden has an open critical or high finding. The formal gate, `./bin/selune formal verify`, checks a proof receipt against the release manifest that `--manifest` names, and it refuses to run without one. It re-executes the proofs only with `--replay`. The site gate, `./bin/selune verify-site`, drives every page and lab in headless Chromium. The ledger gate, `./bin/selune mars check --fresh`, rechecks a ledger against the source it pins.

```bash
./bin/selune warden gate
./bin/selune formal verify --manifest libs/formal_bridge/fixtures/release-manifest.json --replay openspec/changes/selune-ecdsa/receipts/formal-bridge-impl-receipt.json
./bin/selune verify-site
./bin/selune mars check openspec/changes/selune-ecdsa/obligations.mars --fresh
```

## Fork & agent adapters

Selûne attaches to a Git repository through the coding-agent CLI you already use, and [adapters/README.md](adapters/README.md) lists the CLIs it supports. Every CLI talks to the same `selune` MCP server, runs the same held-out guard and reads the same rules in [AGENTS.md](AGENTS.md). What differs is how each CLI trusts project configuration. [docs/FORK-AND-PLUGIN-ADAPTERS.md](docs/FORK-AND-PLUGIN-ADAPTERS.md) and [docs/AGENT-CLI-ADAPTERS.md](docs/AGENT-CLI-ADAPTERS.md) are the full references.

### Working in a fork

A fork of `CharlesHoskinson/selune` carries every discovery file at its root and needs no `init` step. Clone it and check the toolchain. Then open the checkout in your CLI and trust the workspace.

```bash
git clone https://github.com/<you>/selune.git
cd selune
./bin/selune doctor
```

### Attaching your own repository

Run `init` from your Selûne checkout with `jq` on your PATH. Point `--target` at your repository. The flag `--lang` names its primary language, and the flag `--agent` takes your CLI's short name or `all`. The short name for Claude Code is `claude`, and its installer is in `adapters/claude-code/`.

```bash
./bin/selune init --target ../my-service --lang rust --agent claude --dry-run
./bin/selune init --target ../my-service --lang rust --agent claude
./bin/selune init --target ../my-service --lang rust --agent claude --check
```

The command `init` checks the language and library manifests with the MoonBit validator in `libs/adapter`. It writes the shared rules, skill, MCP config and LSP config. It records each manifest's digest in `.selune/adapter-config.json`. Then it runs your CLI's install script for the files that only that CLI reads. Without `--libs`, you get the language's default library manifests, such as `context7-mcp` for Rust. The flag `--libs` takes a comma-separated list of manifest names, or `none`.

The command `init` and the install scripts replace files of the same name without a backup. The flag `--dry-run` prints every file that both would write, so run it first and commit what you want to keep. The flag `--check` verifies the generated files and trust settings. Neither mode changes the target.

The generated MCP config starts the server through `.selune/mcp-stdio.sh` with `--repo` set to your repository. The launcher finds Selûne through `SELUNE_ROOT` or a sibling `../selune` checkout. Keep the two checkouts side by side, or export `SELUNE_ROOT` before you start the CLI from your repository root. Once you trust the workspace, your CLI's MCP listing shows `selune` as connected. To confirm it opened your repository and not Selûne's, have the agent publish the current revision with `agentic_publish` and look up a function you know with `agentic_find`. The result names files in your repository.

### What every CLI shares

The server gives an agent Selûne's staged workflow as `agentic_` tools. The agent publishes the compiler-resolved facts of a revision and queries them from the SQLite fact store. It builds a context pack for its task with `agentic_context_build` and opens it handle by handle with `agentic_context_expand`. It then proposes, validates and commits a typed edit plan. The tool `agentic_revert` builds the inverse of a landed revision as a new candidate, which lands through the same validate and commit steps.

Queries need only the `read_only` role. Proposing, validating, landing, reverting, publishing and any export that writes a file need `publisher`. The MCP config that `init` and the install scripts write passes `--principal-role publisher`. To limit an agent to queries, set `--principal-role read_only` in that CLI's MCP config. The server then refuses every operation that role does not allow.

Each install script registers [scripts/selune-guard-held-out.sh](scripts/selune-guard-held-out.sh) as a `PreToolUse` hook. The guard is a pattern check on the client: before the CLI runs a tool call, the hook reads the call and matches its paths and shell command against the protected locations. The guard refuses any write, patch, deletion or mutating shell command under `held_out_tests/`. In a MARS ledger, meaning `obligations.mars` or any other `*.mars` file such as `spec/SELUNE.mars`, it permits ordinary edits and refuses deletion, moves, shell mutation and changes to a status, verdict or evidence field. It needs only bash, with `jq` or a `grep` fallback, and reads nothing under `$HOME`. It therefore also runs in the cleared environment of Muse hooks. The integrity gate, whose passing record `agentic commit` requires, stays the binding check.

### What differs between CLIs

Each install script writes its CLI's own config format and hook names, so the difference you act on is trust. Most CLIs load the project's hooks and MCP server only after you trust the workspace. Claude Code asks for that approval the first time you open the folder, and Grok records it when you run `/hooks-trust` in the TUI or pass `--trust`. Antigravity (`agy`) is the exception. It enables the plugin in `.agents/plugins/selune/` as soon as it finds it. Before you open a repository you do not trust, run `agy plugin disable selune`, read the plugin's `hooks.json` and `mcp_config.json`, and enable it again only if they are what you expect.

Some setup lives outside the repository. Launch Muse from the repository root with `--trust-workspace` and `--contributor-mode off`. Muse reads the server entry from your user settings, so merge the `.muse/settings.json` that the install script writes into your repository, which already points at your repository's launcher, into `~/.config/muse/settings.json`. Codex skips a hook until you approve its hash in `/hooks`, so approve the guard again after it changes.

Claude Code can also take Selûne as a plugin (`/plugin marketplace add CharlesHoskinson/selune`, then `/plugin install selune@selune`). The plugin brings the MCP server, LSP config and skill. The guard hook comes from the `.claude/settings.json` that a fork carries and the install script writes.

### Languages and libraries

A language manifest in [plugins/language-adapters/](plugins/language-adapters/) follows [schemas/selune-language-adapter.v1.schema.json](schemas/selune-language-adapter.v1.schema.json). It says how Selûne extracts facts and maps symbols onto `LogicalDefId`, `InterfaceDigest` and `BodyDigest`. It names the check and test commands and maps their results onto the evidence verdicts with no silent upgrade. To add a language, save its manifest as `plugins/language-adapters/<language>.adapter.json`, run `./bin/selune adapter validate-dir plugins/language-adapters`, and pass its name to `init --lang`.

MoonBit is the tier A reference, with facts from the compiler's own interface files. At tier B, the manifest's indexer builds a SCIP index, such as `rust-analyzer scip`. The language's own check and test commands are the landing checks there. A tier C manifest extracts syntax with Tree-sitter, and the validator rejects one that claims compiler-resolved facts.

A library manifest in [plugins/library-adapters/](plugins/library-adapters/) follows [schemas/selune-library-adapter.v1.schema.json](schemas/selune-library-adapter.v1.schema.json). It pins a library's documentation at one version, or per query as `context7-mcp` does. Choose the pin that matches what you install. The documentation is advisory context only. The validator rejects a manifest that sets `authoritative_commit_gate: true` or `prompt_injection_filter: false`, and compiler facts and the Git source win any conflict.

## Why build on MoonBit

A coding agent works in a loop. It edits code, asks the toolchain whether the edit holds, reads the answer and edits again. MoonBit puts the type checker, the test runner, the prover and the build for native, Wasm and JavaScript behind one command, `moon`. Selûne treats MoonBit as its first-party language. It reads exported signatures from `.mbti` files, and the MoonBit adapter also supports `moon ide` queries and contract checks with `moon prove`. Rust, TypeScript, Python and Go repositories connect through compiler-backed language servers and SCIP indexers, without proofs ([language adapters](docs/FORK-AND-PLUGIN-ADAPTERS.md)).

<p align="center">
  <img src="design/art/readme/03-why-moonbit.png" alt="One source, checked at every level: code passes through a funnel of type checker, tests and snapshots, property tests and moon prove, and one MoonBit source then builds for native, Wasm and JS" width="720">
</p>

### A missing case is a compile error

The MoonBit team describes the type system as [sound, with no run-time type errors](https://www.moonbitlang.com/blog/moonbit-1-0-rc). That guarantee covers MoonBit code. At an `extern` declaration to C, JavaScript or Wasm, the [FFI documentation](https://docs.moonbitlang.com/en/latest/language/ffi.html#declare-foreign-function) makes the programmer responsible for a signature that matches the foreign function.

The package `libs/evidence` represents the evidence vocabulary with the `EvidenceStatus` enum. Add an eleventh variant and `moon check` stops with error 0011 at every `match` that lists its cases, and names the missing variant. Rust refuses the same match with [E0004](https://doc.rust-lang.org/book/ch06-02-match.html), which also names the pattern. OCaml reports it as warning 8. The OCaml compiler's default `-warn-error -a` keeps every warning [non-fatal](https://ocaml.org/manual/5.2/comp.html).

The compiler also writes down what it resolved. The command `moon info` emits a `pkg.generated.mbti` file for each package. Each file lists every public signature of its package, and the survival kernel's file holds `pub fn apply_damage(Int32, Int32) -> Int32`, because MoonBit's `Int` is an [alias of `Int32`](https://docs.moonbitlang.com/en/latest/language/fundamentals.html). Selûne tags these signatures `compiler_resolved`. Call and dependency edges come from a token scan of the source and carry `parser_extracted`. Selûne never merges the two classes, so an agent sees which kind of fact it got.

### Tests and proofs in the same language

A `test` block sits next to the code it checks. The command `moon test` runs it with no framework. An agent that does not know what a function returns writes `inspect(value)` with no expected content. Then `moon test --update` writes the value into the source, and a person reads it once ([tests](https://docs.moonbitlang.com/en/latest/language/tests.html)). The function `@quickcheck.check` generates random inputs and, on a failure, tries simpler inputs that still fail.

These tests are MoonBit code, so `agentic validate` compares each changed file with its base. Its integrity gate rejects an edit that deletes or skips a test, empties a snapshot, or weakens a property or a contract such as `proof_ensure: res => true`.

Tests exercise individual cases. The checker `moon prove` checks whether the postcondition holds for every input that meets the precondition ([verification](https://docs.moonbitlang.com/en/latest/language/verification.html)). A package opts in with `proof_enabled = true` in `moon.pkg`. The toolchain lowers it to Why3, and Why3 sends each obligation to Z3, CVC5 or Alt-Ergo. You install Why3 and one solver. The file `toolchain.lock` pins Why3 1.7.2 with Z3 and CVC5.

The SelûneCraft survival kernel in `games/selunecraft/src/survival/kernel` proves this function:

```moonbit
pub fn apply_damage(health : Int, dmg : Int) -> Int where {
  proof_require: 0 <= health && health <= 20 && dmg >= 0,
  proof_ensure: res => 0 <= res &&
    res <= 20 &&
    res <= health &&
    (if dmg >= health { res == 0 } else { res == health - dmg }),
} {
  if dmg >= health {
    0
  } else {
    clamp_vital(health - dmg)
  }
}
```

For every health and damage value that meets `proof_require`, the result stays between 0 and the old health. Mob and player damage in the game call this function. A `proved` result trusts the lowering, Why3, the proof prelude and the solver. It also assumes every item marked `proof_axiomatized`, and it trusts that each `#proof_external` or `#proof_import` declaration describes the Why3 types and operations it stands for. The checker `moon prove` with a package path assumes that package's dependencies and does not prove them again. The default prelude reads `Int` as an unbounded integer. With `MOON_PROVE_PRELUDE_OVERRIDE` set to `~/.moon/lib/prelude_proof_machine_int`, the kernel proves all its goals under machine integers as well.

On Selûne's merge queue, a `failed`, `disproved` or `counterexample` result blocks the change, and so does a `cancelled` or `tool-error` run. A `timeout`, `unknown` or `unsupported` result is recorded, and blocks only under `--strict-proof-gate`.

### Check and test time after an edit

An agent checks after every edit, so it pays the compile time on every turn. On the SelûneCraft game, `moon check` after a one-function edit finishes in about 0.2 s, and the full Wasm-GC test suite runs in about 4.4 s.

In the [MoonBit team's July 2024 benchmark](https://www.moonbitlang.com/blog/build-system-opensource), `moon check` took 1.4 s and `cargo check` took 16.2 s on a generated build matrix of 1,297 packages, on a MacBook Pro with an Apple M3 Max and 128 GB of RAM.

### One source for the server and the browser

SelûneCraft builds one source for JavaScript, Wasm-GC and native. The game's world, physics, survival and entities packages compile to `selunecraft_mbt.mjs`, the module the browser runs, and to `selunecraft_wasm_gc.wasm`, shipped beside it. The same test suite passes on the JavaScript, Wasm-GC and native targets. A package can limit its targets, and a file can belong to one target only. SelûneCraft's `src/web` package uses `buf_js.mbt` on JavaScript and `buf_other.mbt` everywhere else. The MoonBit team ranks native and Wasm as tier-1 backends and tunes the JavaScript backend for browsers.

On JavaScript and Wasm-GC, MoonBit reuses the host runtime's garbage collector. On native and on linear Wasm it counts references ([lifetime management](https://docs.moonbitlang.com/en/latest/language/ffi.html#lifetime-management)). The native backend uses Perceus reference counting, which the MoonBit team uses to [avoid garbage-collection pauses](https://www.moonbitlang.com/blog/moonbit-multiple-targets).

Selûne itself runs on native. The package `moonbitlang/core/async` gives files, HTTP, sockets and processes on native. On JavaScript it has task groups and timeouts but no I/O. On Wasm1, the `wasm` target, its I/O runs only under `moonrun` ([async](https://docs.moonbitlang.com/en/latest/language/async-experimental.html)). A package that imports it adds `options("allow-experimental-packages": true)` to its `moon.pkg` to silence the package warning, as the async documentation directs. Selûne confines it to `libs/runtime/async_rt`. SQLite, process control, the sandbox and the Tree-sitter parser go through C stubs. [TRUSTED-BASE.md](docs/TRUSTED-BASE.md) places all of that C code in the memory-safety trusted base.

### Bounds on what agent code can do

MoonBit runs macros in WebAssembly, so the toolchain can limit what a dependency's macro can access. In `core/async`, a task starts only inside a group made by `@async.with_task_group`, and the group returns after every child ends. By default a failing child cancels its siblings and waits for their cleanup, so no orphan task outlives its group.

Selûne adds an operating-system boundary on Linux. It runs `moon check`, `moon test` and `moon prove` for a candidate inside `bwrap --unshare-all --unshare-net`, and validation never writes to the underlying candidate tree. Build output goes to a throwaway `tmpfs`.

### What a developer weighs

MoonBit is at its [1.0 release candidate](https://www.moonbitlang.com/blog/moonbit-1-0-rc), and its compiler takes bug fixes only. The MoonBit team targets February 18, 2027 for the full release with the stable core library. The RC announcement names `core/async` and `core/archive` as the two core packages whose APIs become stable in the 1.0 release.

The team lists multithreading for CPU-heavy tasks as a priority after 1.0. This repository pins `1.0.0-rc3+59b6157b9` in `toolchain.lock`. When the pin moves, `moon fix` applies the fixes the compiler proposes. It checks whether each fix still applies to the current file, and it applies a fix only when the backends that compile that file all propose it.

The MoonBit documentation now calls `moon.pkg.json` a legacy format and uses `moon.pkg`. Selûne records the RC3 syntax rules in `docs/TOOLCHAIN-FACTS.md`.

The Mooncakes registry hosts nearly 36,000 packages, against about 390,000 crates on [crates.io](https://crates.io/). A package can declare the targets it supports. The community binding `moonbit-community/sqlite3` builds for native only, and Selûne links SQLite through its own C stub.

## Intellectual lineage

Several agents editing one repository at once break the tools people use in specific ways. An agent reads a function, and by the time it writes, another agent has changed what that function calls. A validation run fails, its cleanup also fails, and the second error hides the first. A test passes against code that no longer exists at head. Each of these problems has been met before, in programming languages, databases, effect libraries, code indexers and model checkers, and the sections below say where.

An edit starts from a base revision and lands on head, the latest landed revision of the repository, which moves each time another agent's edit lands. The opening follows one edit along that path. Each subsection below names the outside idea behind one step and links to the part of the [deep dive](#technology-stack-deep-dive) or the [verification record](#verification-status) that covers it in Selûne.

### Identity from content: Unison

[Unison](https://github.com/unisonweb/unison) is a programming language from [Unison Computing](https://www.unison-lang.org/unison-computing/) that reached version 1.0.0 in November 2025. Its [problems page](https://www.unison-lang.org/docs/what-problems-does-unison-solve/) starts with merge conflicts caused by formatting, import order or definition order, and the [Big Idea page](https://www.unison-lang.org/docs/the-big-idea/) traces every fix to one change of starting assumption.

Unison identifies each definition by a hash of its syntax tree. Before hashing, it replaces argument names with positionally numbered references and replaces each dependency with that dependency's own hash. The [language reference](https://www.unison-lang.org/docs/language-reference/hashes/) calls the result, a 512-bit SHA3 digest that excludes all names, the definition's true name, and names become separate metadata. That is why Unison can cache a typecheck result forever and skip a deterministic test whose dependencies have not moved.

The Big Idea page shows the transformation on a two-line function:

```
increment : Nat -> Nat
increment n = n + 1
```

Unison hashes the normalized body, which the page writes as `(#arg1 -> #a8s6df921a8 #arg1 1)`, and stores `increment` separately as a name that points at that hash. Renaming `n` or `increment` leaves the hash alone. Changing `+ 1` to `+ 2` produces a new one.

Selûne applies the same normalization to MoonBit in `libs/identity` and splits the single hash into an interface digest for the public surface, a body digest for the implementation with local names stripped, and a closure digest that pins a definition's dependencies as in Unison. A body-only change then leaves callers unaffected, and a changed signature marks them for recheck. A `LogicalDefId` stands in for Unison's name metadata, and a rename recorded through `LogicalIdRegistry` keeps it. Selûne keeps code in ordinary `.mbt` files in Git, which are the only compiler input, hashes with SHA-256 and canonicalizes lexer tokens, so equal digests mean equal canonical text. [Content-addressed identity](#1-content-addressed-identity-libsidentity-libssyntax-libstoolchain) in the deep dive gives the digest rules.

### Edits that check their own premises: Zerolang

[Zerolang](https://github.com/vercel-labs/zerolang) is a Vercel Labs language from May 2026 that calls itself "The Programming Language for Agents". Its architecture notes (the file `docs/articles/concepts/graph-architecture.md` in the Zerolang repository, not in this repository) state the problem: most languages "make text the primary program database. That works for humans, but it is a poor interface for agents." An agent infers structure from text, makes a text edit and learns afterward whether it was valid, and the companion note on text edits lists "using stale file contents after another edit" among the failures.

Zerolang stores the program as a graph in `zero.graph`, which the compiler reads, and treats `.0` text files as views for people. Agents change the program with `zero patch`, which takes typed operations (replace this body, set this field, rename this node) in place of line diffs. A patch can also carry guards that state what the agent believes the program looks like: a graph hash, node hashes, the old value of a field. The compiler checks the guards before it writes anything.

In the architecture note's example, the agent runs `zero query --fn main` and sees the literal `"hello from zero\n"` and `graphHash graph:a7f7e6899a73f3b4`. It then submits `zero patch --expect-graph-hash graph:a7f7e6899a73f3b4` with an operation that sets the literal to `"hello graph\n"` and names the old value it expects. If another agent had changed the program in between, the hashes would differ, and the patch would fail with `GPH002`, "graph hash precondition failed", reporting the expected and the actual hash before any operation touches the store.

Every `EditPlan` in `libs/edit` carries the same kind of guard, per definition: a base revision and a read set that pairs each definition the agent read with the interface, body or closure digest it saw. The function `check_read_set` in `libs/edit/replay.mbt` returns every entry that differs at head. Edits are typed `EditOp` values such as `Rename` and `ReplaceBody`. Inside a body, `ExprPatch::ReplaceSnippet` follows Zerolang's checked text replacement: the old text must occur exactly once, and otherwise the edit fails with `EDIT004` and the actual count. Failures carry a code, the expected value and the actual value, a design that a comment in `libs/edit/types.mbt` credits to Zerolang.

Zerolang answers a moved graph by rejecting the patch. Selûne's commit replays the plan on the new head when every read that no longer matches moved only through a landed rename, and any other stale read returns a conflict. Zerolang also rejects a patch that would leave the graph in an invalid shape. Selûne runs the integrity gate, `moon check` and `moon test` on the replayed candidate. [Structured edits, read-set replay, and the commit queue](#4-structured-edits-read-set-replay-and-the-commit-queue-libsclicmd-libsqueue) follows the replay through the code.

### Failures that keep their cause: Effect, after ZIO

[Effect](https://github.com/Effect-TS/effect) is a TypeScript library from Effectful Technologies. The [Why Effect page](https://effect.website/docs/v3/getting-started/why-effect/) starts from a plain complaint about TypeScript: "Based on the types, we have no idea that this function can throw an exception." Its closest ancestor is the Scala library [ZIO](https://github.com/zio/zio).

Effect treats a program as a value of type `Effect<A, E, R>`. A is what it returns, E is the [expected errors](https://effect.website/docs/v4/getting-started/the-effect-type/) a caller can handle or pass on, and R is the services it needs, so a test can swap in a fake service. When a program fails, Effect records a `Cause`, which can also hold reasons the type does not show: `Fail` for an expected error, `Die` for a defect and `Interrupt` for cancellation. Resources live in a `Scope`. A sequential scope runs its finalizers in reverse order and a parallel scope runs them concurrently. The [v4 Cause page](https://effect.website/docs/v4/data-types/cause/) stores the reasons in one flat array, where v3 nested them under `Sequential` and `Parallel` causes, and shows the case that matters here, a failure followed by a failure during cleanup. The call `Cause.combine(Cause.fail("Oh no!"), Cause.die("Boom!"))` yields reasons `["Fail", "Die"]`, in order, with nothing lost. In MoonBit's own core library (`core/async/task_group.mbt`), each failing deferred cleanup sets the group's state to its own error, so a cleanup error replaces the failure that caused it.

Selûne ports the failure model into `libs/runtime`, a synchronous package, and leaves out the `Effect` value and the fiber runtime, because MoonBit has checked errors and structured task groups in the language and in `core/async` (`docs/effect-concurrency-study/`). Its `Outcome` keeps the primary error and adds the cleanup errors after it, as Effect's `Cause.combine` does. The type `Cause[E]` follows the v4 flat list, and `Scope` runs finalizers last in, first out. Effect's R becomes a plain record of injected services, `ValidationServices`. [Structured concurrency runtime](#3-structured-concurrency-runtime-libsruntime) shows the bracket that the queue runs each validation in.

### Facts other tools can read: SCIP and the Neo4j ontology spec

Agents in Selûne look up definitions in a SQLite fact store. Each fact carries a provenance class that records who asserted it, from `compiler_resolved` down to `llm_inferred`, and the schema puts provenance in the uniqueness key, so a compiler fact and a model's guess about the same edge never merge ([Graphs, ontologies, and code fact stores](#2-graphs-ontologies-and-code-fact-stores-libsfacts-libsexport-libsknowledge-schemas)).

Two outside formats shape how those facts leave Selûne. Sourcegraph [announced SCIP](https://sourcegraph.com/blog/announcing-scip) in June 2022 after running LSIF, an earlier index format, across more than 45,000 repositories and finding it had no machine-readable schema and payloads full of opaque integer ids. [SCIP](https://github.com/scip-code/scip) replaces LSIF's graph with a Protobuf schema built on readable string symbols. Neo4j's [Ontology Graph Specification](https://github.com/neo4j/ontology-graph-spec) (OGS) answers a different gap. Neo4j does not require a schema, so a graph's model "often lives only in people's heads, import scripts or diagrams." An OGS document declares the node and relationship kinds a graph allows, with typed properties and keys. Its JSON Schema checks the shape and further rules check references, because "a document can pass a JSON Schema validator and still be invalid".

In the upstream example, change an `ACTED_IN` relationship to point at a `Film` node that was never declared and the file passes the schema. Selûne's validator reports `unknown node 'Film'`.

Selûne writes three exports: a SCIP index, the format that code browsers and code hosts read for go-to-definition, an OGS model, and a Cypher script (Cypher is Neo4j's query language) that loads the facts into a Neo4j graph. Selûne answers its own graph queries in SQLite, and these exports are for outside tools. The end-to-end test validates the OGS output, and the exporter self-test reads a SCIP binary back and decodes it. The file `docs/TRUSTED-BASE.md` lists all three exports as fail-open overlays with no dependency on the commit path, so a missing or stale export cannot block or change a commit.
### Proof about the design: TLA+, Quint, Veil and Lean

[TLA+](https://lamport.azurewebsites.net/tla/tla.html) is Leslie Lamport's language for modeling programs and systems, especially concurrent and distributed ones. [Quint](https://github.com/quint-co/quint) keeps the TLA logic under a syntax closer to ordinary programming, and [Apalache](https://github.com/apalache-mc/apalache) is a symbolic model checker for both. [Veil](https://github.com/verse-lab/veil), from the National University of Singapore and Technion and published at CAV 2025, starts from a gap its [paper](https://verse-lab.org/papers/veil-cav25.pdf) describes. Interactive proofs are foundational, meaning machine checked from well-accepted axioms, but "large systems take months-to-years of effort to verify". Automated tools such as Ivy, UPVerifier and mypyvy remove the manual effort and "are not foundational". Veil is a library inside [Lean](https://lean-lang.org), a proof assistant with a small trusted kernel, and the paper grounds its foundational claim in a verification-condition generator proven sound against the semantics of Veil's specification language. Results from Veil's SMT mode trust the solver unless Lean replays the solver's proofs. On 27 November 2026 Gabriela Moreira [announced](https://quint.sh/posts/quint-and-lean) a Lean command that reads Quint files directly through Veil.

You describe the system as a state machine: variables, an initial condition, and actions that relate one state to the next, where `x'` means the value of `x` in the next state. Then you state invariants that must hold in every reachable state. Simulation runs random executions, which Quint says "is not considered formal verification". An exhaustive model checker explores every reachable state of one finite instance, and a bounded checker searches for violations up to a step limit. A proof by induction shows the invariant holds at the start and that every step preserves it, so it holds after any number of steps of the model as written, with whatever constants the model fixes.

The [Quint docs](https://quint-lang.org/docs/model-checkers) show why a bounded answer has a bound. Take `x' = 0` as the start, `x' = x + 1` as the step and `x != 2` as the invariant. Apalache unrolls two steps into constraints, adds the negated invariant `x2 = 2`, and the solver returns a counterexample. With `--max-steps=1`, no violation would be found.

Selûne models its merge queue in `spec/commit_queue.qnt` and its worktree cells in `spec/cell_lifecycle.qnt`, with safety invariants such as that a cancelled candidate never publishes. The file `spec/commit_queue_proofs.lean` names the spec with `quint_module`, which reads the Quint model when Lean checks the file and turns it into a Veil transition system, so no generated Lean file sits between the spec and the proof. The proofs contain no `sorry`, Lean's placeholder for an unfinished proof, and call no SMT solver, so the Lean kernel checks every step against the embedded transition system. The file names its trusted base: the Quint parser and typechecker, the `quint_module` translation and Veil's transition semantics. The proofs cover the models and not the MoonBit code, and they run with the MARS audit as a release gate, off the interactive landing path (`docs/TRUSTED-BASE.md`). [Protocol models and Lean proofs](#protocol-models-and-lean-proofs) gives the instance each proof covers.

MARS records how strong each result is. Exploration counts only as evidence, which never discharges an obligation. A Lean proof about the model counts as model-proved once an audit finds the expected statement and no unapproved axiom, and implementation-proved requires a proof that pinned implementation code preserves the model invariant ([Formal assurance ladder and MARS](#7-formal-assurance-ladder-and-mars-libsmars-mars-next-spec-libssim)). Selûne writes its models in Quint and its proofs in core Lean, Veil and `grind`, Lean's built-in automation tactic, without Mathlib, Lean's community mathematics library.

### Reproducing rare orderings: deterministic simulation

FoundationDB's team built its [simulation testing](https://apple.github.io/foundationdb/testing.html) on Flow, its own C++ coroutine runtime, which runs either for real or in a deterministic simulated mode. [Antithesis](https://antithesis.com/docs/resources/deterministic_simulation_testing/) built its product on the FoundationDB framework, and TigerBeetle's simulator, the [VOPR](https://github.com/tigerbeetle/tigerbeetle/blob/main/docs/internals/vopr.md), credits both.

Concurrency bugs hide in rare orderings: a late message, a crash between two steps, a timer at the wrong moment. Ordinary tests seldom hit them. Deterministic simulation puts every source of nondeterminism (clock, network, disk, scheduling, random numbers) under the harness. FoundationDB runs the whole system in one thread driven by one random generator from one seed, and the VOPR replays a failure from its seed and Git commit. Simulated time does not wait for real time, so millions of runs with harsh fault rates are affordable. FoundationDB makes every nondeterministic part pluggable, and Antithesis runs unmodified software on a deterministic hypervisor. FoundationDB's favorite fault is swizzle-clogging: stop the network links of a random subset of nodes one by one, then restore them in random order.

Selûne takes the pluggable route. The record `ValidationServices` bundles every outside service, and `ClockService::fake` moves only when code advances it. The generator `SimRng` in `libs/sim/prng.mbt` draws no ambient entropy, and `SimEnv::new` makes the seed the only source of nondeterminism, so the same code, configuration and seed reproduce a run. The function `run_dst_campaign` drives the real `CommitQueue`, in one thread, through propose, validate, enqueue, bisect (split a failing batch to find the bad edit), cancel and revert steps, and calls `check_invariants` after each one. Selûne also replays the Quint traces from the formal model against the real queue, with a negative control in which the harness deliberately drops the cancel action, a divergence the replay must catch. [Deterministic simulation of the commit queue](#deterministic-simulation-of-the-commit-queue) gives the campaign's results.

### Memory between sessions: Karpathy's LLM wiki and SIM

Andrej Karpathy published the [LLM Wiki](https://gist.github.com/karpathy/442a6bf555914893e9891c11519de94f) in April 2026 as an "idea file" for a coding agent. The problem is retrieval at question time: "the LLM is rediscovering knowledge from scratch on every question. There's no accumulation." People abandon wikis because "the maintenance burden grows faster than the value", and a model can carry that burden.

The pattern moves the work from question time to arrival time. When a source arrives, the model writes a summary page, updates the pages the source affects and records where it contradicts earlier claims. Three layers hold this: raw sources that never change, a Markdown wiki the model owns, and a schema file telling the model how to maintain it. An `index.md` catalog and an append-only `log.md` timeline make navigation work without a vector database, and the model lints the wiki from time to time for contradictions, stale claims and orphan pages. Self-Improvement Memory (SIM) applies the same accumulation to process: each entry is one recurring problem with its attempts in order, and each attempt pairs a prediction written before evaluation with the observed result.

Selûne keeps the three layers and changes the raw one. The file `llm-wiki/raw/SOURCES.tsv` holds pointers to live files such as `CONTRACTS.md`, and the schema in `llm-wiki/CLAUDE.md` says the primary file wins when it disagrees with a page. The lint is a deterministic MoonBit program ([Repository LLM wiki and Self-Improvement Memory](#8-repository-llm-wiki-and-self-improvement-memory-llm-wiki-llm-wikitoolsmbt)). It checks each page's frontmatter (the metadata block at its top), its `[[wikilinks]]`, index coverage and stale paths, and it checks that log entries have the fixed header and come in time order, with `note` entries exempt from the order. From SIM, Selûne takes the entry shape, one file per root cause under `llm-wiki/sim/`, and adds a time rule for when an entry counts as fixed. The [Self-Improvement Memory](#self-improvement-memory) section gives the paper, the rule and a worked entry.

The wiki is advisory and off the commit path: delete `llm-wiki/` and builds, tests, proofs and landings work as before.

## Technology stack deep dive

The [Intellectual lineage](#intellectual-lineage) says where each idea comes from, and this section says what the code does with it. [design/ARCHITECTURE-INFRASTRUCTURE.md](design/ARCHITECTURE-INFRASTRUCTURE.md) draws the full dependency graphs.

```text
+-----------------------------------------------------------------------------------+
| 5. INTERFACE, ADAPTERS & KNOWLEDGE PLANE                                          |
|    libs/cli (agentic CLI, entry point; its landing commands are in plane 3)       |
|    advisory, off commit path: libs/mcp (native MCP server) · libs/adapter         |
|    adapters/* · llm-wiki/ + SIM (MoonBit wiki-tool) · libs/knowledge (graphify)   |
|    libs/jenevelle (Jenevelle web runtime for the browser surfaces)                |
+-----------------------------------------------------------------------------------+
| 4. FORMAL ASSURANCE PLANE                                                         |
|    libs/mars (MoonBit MARS) · Quint 0.35 · Veil/Lean 4.36 · moon prove        |
|    libs/formal_bridge (pinned release manifest, Lean proof replay)                |
+-----------------------------------------------------------------------------------+
| 3. SWARM EXECUTION, CONCURRENCY & LANDING PLANE                                   |
|    libs/runtime (Outcome/bracket/host_proc) · libs/cells (Worktrees + GC)         |
|    libs/cli/cmd (propose/validate/commit) · libs/queue (CommitQueue)              |
+-----------------------------------------------------------------------------------+
| 2. VERIFICATION, POLICY, CONTEXT & OPERATIONS PLANE                               |
|    libs/cli/cmd evidence records · integrity gate · context packs (redacted)      |
|    libs/telemetry (traceparent) · bwrap sandbox runner                            |
|    libs/ramdisk (Dreamscape: tmpfs scratch, tiered recall, knowledge graph)       |
|    libs/warden (Warden: read-only process auditor and release gate)               |
+-----------------------------------------------------------------------------------+
| 1. IDENTITY, COMPILER FACT STORE & ONTOLOGY GRAPH PLANE                           |
|    libs/identity · libs/syntax · libs/toolchain · libs/facts · libs/export        |
|    (.mbti facts, SQLite fact store + graph adapter, OGS 1.1.0, SCIP)              |
+-----------------------------------------------------------------------------------+

+-----------------------------------------------------------------------------------+
| BUILT ON SELÛNE                                                                   |
|    Silverfire: libs/crypto_* · libs/silverfire_* · ffi/c/ · bindings/             |
|      -> Cardano Conway: libs/cardano_ledger                                       |
|    SelûneCraft: games/selunecraft                                                 |
+-----------------------------------------------------------------------------------+
```

### 1. Content-addressed identity (`libs/identity`, `libs/syntax`, `libs/toolchain`)

Several agents land edits in one repository, and each landing has to decide which checks the other agents must run again. With one hash per definition, a one-line change inside a function body changes the hash, so every caller, test and proof that touches the function runs again, although callers see only the signature. Selûne keeps separate digests for the public surface, the body, the dependencies and the toolchain, so an agent can tell a change that callers see from a change inside a body.

The subcommand `agentic publish` computes the digests that the fact store holds, in `libs/cli/cmd/facts.mbt`, through the `libs/identity` functions described below. It runs `moon info` in a bwrap sandbox on the extracted revision and reads each package's signatures and trait implementations from `pkg.generated.mbti`. A `LogicalIdRegistry` gives each definition a logical id of the form `def:<pkg>/<kind>/<name>#<n>` the first time it sees the package, kind and name, and a landed `Rename` carries that id to the new name. The `if:sha256:` interface digest comes from `compute_interface_digest` over the definition's `.mbti` entry, with the package's trait implementations as its coherence set. The `body:sha256:` digest comes from `compute_body_digest`, and a function's body digest leaves out its name and binds its parameters and locals. For the closure digest, the publisher collects each definition's references to definitions in its own package and its qualified calls into imported packages, follows them transitively, and passes the resulting triples to `compute_closure_digest` for the `cl:sha256:` closure digest. The `tc:sha256:` toolchain digest is the SHA-256 of `toolchain.lock` with CRLF line endings normalized to LF.

The package `libs/identity` also has its own command line. The interface, body and closure digests are SHA-256 over `"<domain>\n<payload>"`. The domain prefix makes the hash inputs of two domains differ for one payload, and the separation of their digests rests on the collision resistance of SHA-256. The toolchain digest has no domain prefix: it is the plain SHA-256 of the LF-normalized lock. The function `compute_interface_digest` lexes a `.mbti` entry, drops comments, whitespace and positional parameter names, sorts attributes and derives, appends the sorted trait impls that the caller passes, and hashes under `mbt-interface/1`. For the body digest, `compute_body_digest` binds the parameters, then each local binding in scope order, to `$v0`, `$v1` and so on, and hashes the canonical tokens together with the body's context (kind, build target, feature flags) under `mbt-body/1`. The closure digest comes from `compute_closure_digest`, which hashes the subject's `logical|interface|body` triple with the sorted, deduplicated triples of its transitive dependencies under `mbt-closure/1`, so a reordered or duplicated dependency list gives the same digest. The library's mutation corpus (`m1_corpus_test.mbt`) checks the split: six cosmetic and alpha-rename edits keep both digests, twelve body-only edits keep the interface digest and change the body digest, and sixteen signature, visibility, derive and impl edits change the interface digest. The same `ids.mbt` defines `rev:` revision ids (7 to 64 hex characters) and the `EvidenceId`, `ContextPackId` and `ManifestDigest` types.

The function `compute_invalidation_plan` in `libs/identity/closure.mbt` turns the split into a plan. An interface change marks the definition's dependents for recheck, a body-only change lists them as unaffected, and a test or proof reruns when any digest in its closure changes. An edited comment leaves every digest unchanged. Tests in `libs/identity/identity_test.mbt` check that renamed locals keep a digest, that the closure digest changes with a transitive body edit, and that a body-only change is classified apart from an interface change.

The two neighboring packages are standalone tools. The package `libs/toolchain` builds argv for ten `moon ide` subcommands (peek-def, find-references, rename, hover, outline, analyze, doc, workspace-symbols, codelens, gen-symbols) and parses their output. The package `libs/syntax` holds a pure-MoonBit extractor and a C bridge to tree-sitter-moonbit that emits `moonbit-syntax-extract/1` JSON.

Take three files. The file `a.mbt` holds `pub fn add(x : Int, y : Int) -> Int { let s = x + y // sum` and returns `s`. The file `b.mbt` holds the same function with parameters `a, b` and a local `total`. The file `c.mbt` is `b.mbt` with `a - b`. The library binds `x, y` and `a, b` to `$v0 $v1` and both locals to `$v2`, and the lexer drops the comment and the layout. Files a and b both give `body:sha256:6033af9b...6c01b5`, and c gives `body:sha256:5e8963c4...71af7`. Renames, comments and layout leave the digest alone, and the operator change moves it. At `28fdeb4c`, the raw `toolchain.lock` file SHA-256 is `tc:sha256:f704dcec...1a9a5a`, the same hex that `sha256sum toolchain.lock` prints (distinct from the Q05 resolved lock-set digest `tc:sha256:19e98fe3...8d4156`, emitted by `libs/toolchain/cmd` `lock-digest --lock toolchain.lock`).

```bash
cd libs/identity
moon run cli -- body-digest <source_file>
moon run cli -- pkg-interface-digest <pkg.generated.mbti>
moon run cli -- toolchain-digest ../../toolchain.lock
./bin/selune agentic publish [--revision REV]   # from the repository root
```

### 2. Graphs, ontologies, and code fact stores (`libs/facts`, `libs/export`, `libs/knowledge`, `schemas/`)

Agents that share a repository each need to know where a definition lives, what calls it and what an edit to it touches. When each agent greps for itself, one name matches unrelated symbols, one agent reads a stale checkout, and nobody can tell a fact the compiler resolved from a guess a model made from a design document. Selûne builds one set of facts per Git revision from the compiler's interface files, names each piece by the SHA-256 of its content, and tags each fact with the class of whoever asserted it.

The file `libs/facts/ontology.mbt` fixes the vocabulary: the schema name `moonbit-source-facts/1`, 13 entity types, 12 relationship types and 8 provenance classes from `CompilerResolved` to `LlmInferred`. Parsing the relationship names `proves` or `verifies` raises `UnqualifiedProvesForbidden`.

#### Storage: SQLite with a graph adapter on top

Selûne keeps its structured state in embedded SQLite 3 through `libsqlite3`, opened with WAL journaling and foreign keys on, and runs no database server. The fact database is `index.sqlite` in the store directory. Its tables come from `schemas/fact_store.sql`, which `libs/facts/cmd/ddl.mbt` mirrors and `SqliteFactStore::init_db` applies. The `agentic` CLI keeps its facts, logical ids, op log, candidates, evidence and evidence cache there through `SqliteFactStore`. Facts are rows in `entities` and `edges`, and `shards`, `manifests`, `manifest_shards` and `revision_index` record which shards make up the snapshot of each revision and toolchain digest. The tables `candidate_overlays` and `candidate_overlay_shards` hold each candidate as a set of package shards over a base manifest. The table `evidence_records` holds the evidence, and its `cache_key` column, indexed with `cacheable` and `superseded`, is the evidence cache. The cell manager in `libs/cells` keeps a second database, `registry.db` in the hub, with the tables `cells`, `queue_entries`, `validation_slots`, `journal_ops`, `audit_log` and `metrics_counters`, created by `CellRegistryDB::init_db`.

CHECK constraints admit only the ontology's entity types, relationship types and provenance classes. An entity row is keyed by `(revision, entity_id, provenance)` and an edge row by `(revision, rel_type, from_id, to_id, provenance)`, so a compiler edge and a model's edge between the same two nodes stay two rows. Triggers keep each edge inside one revision and stop an entity from changing its provenance class. For evidence they refuse any change to a recorded result, any return from superseded and any delete. The column `evidence_records.result` accepts only the ten statuses, and a `timeout`, `tool-error` or `cancelled` row cannot be cacheable. Candidate overlays carry a TTL, and `gc-overlays` marks expired overlays and deletes shards that no manifest and no live overlay references.

Some state stays in files. Shard and manifest blobs are written once to `shards/<sha256>.json` and `manifests/<sha256>.json`, named by the SHA-256 of their text, so each file is its own integrity check and never changes; the `shards` and `manifests` rows point at them through `blob_path`. The HMAC keys in `.agentic/keys/` stay files so that no query over the database can read them. Context packs in `.agentic/packs/` and their signed expansion handles in `.agentic/handles/` are documents that an agent receives whole. The extraction directories under `.agentic/worktrees/` are short-lived checkouts that `moon` runs on. The wiki and the SIM stay Git-tracked Markdown, so Git history shows every change to them.

The graph adapter (`selune-sqlite-graph-adapter/1`, in `libs/facts/cmd/graph_adapter.mbt`) is pure MoonBit and works inside the same database. The function `store_ogs_ontology` validates an OGS 1.1.0 document and stores it in `ogs_ontology_meta`. Next, `project_ogs_graph` copies one revision's `entities` and `edges` into `ogs_graph_nodes` and `ogs_graph_edges`, an indexed projection that keeps each row's label, provenance and properties, and the edge table refuses `PROVES`. The function `graph_traverse_cte` walks the projection with a `WITH RECURSIVE` query capped at 32 hops. Each row carries the path walked so far, and the query skips any node already on that path (`instr(path, ...) = 0`), so a cycle ends the branch. A walk can filter by relationship type, and each hit reports its hop count, the relationship it arrived by and its provenance. For pattern queries, `graph_match_pattern` takes a Cypher-subset pattern `(a:SrcLabel)-[r:RelType]->(b:DstLabel)`, where any of the three can be left open, and compiles it to indexed joins of `ogs_graph_nodes` and `ogs_graph_edges`. The tool `facts-cli` exposes these as `graph-ingest-ogs`, `graph-traverse` and `graph-match`.

The Graphify knowledge graph has its own tables, `knowledge_graph_snapshots`, `knowledge_graph_nodes` and `knowledge_graph_edges`, either in the fact database or in `.agentic/knowledge_graph.sqlite`. Each snapshot is tied to a revision and a `manifest_digest`, and its rows carry `doc_extracted`, `parser_extracted` or `llm_inferred` provenance, so they never merge with `compiler_resolved` facts. When the manifest changes, the snapshot is stale and lookups fall back to the compiler facts. The function `query_knowledge_graph` walks it with the same cycle-safe `WITH RECURSIVE` query, capped at 16 hops, and deleting a snapshot deletes its nodes and edges.

The Cypher script and the OGS document that `libs/export` writes are for outside tools, and `export_sqlite_graph_sql` and `export_ogs_sqlite_adapter_sql` write the same graph as `INSERT OR REPLACE` batches for the adapter tables.

The function `ensure_published` copies the requested commit into a temporary directory through a private `GIT_INDEX_FILE`, `git read-tree` and `git checkout-index -a -f`, so the agent's worktree and index stay untouched and `export-ignore` paths stay in the tree. It runs `moon info` inside bwrap, and a failure stops the publish. For each package it writes one canonical JSON shard blob to `shards/<sha256>.json`, named by the SHA-256 of the shard text and never rewritten once it exists, and loads the shard's entities and edges into the database. Each shard records its revision, the toolchain digest, entities, edges and a `shard_key` with the package source digest and the interface digests of the imported packages. A manifest lists the shards and gets a `man:sha256:` digest, and a `revision_index` row maps the revision and toolchain digest to it. The queries `find`, `deps` and `impact` read the snapshot that row names. Because the toolchain digest is part of the key, a `toolchain.lock` change finds no row and never reuses an old snapshot.

The package `libs/export` reads the fact store and writes a Cypher script, a SCIP index as JSON and Protobuf, and an OGS document. The `agentic export-scip` command (`libs/cli/cmd/exporters.mbt`) turns a MoonBit function into a symbol such as `moonbit moon ledgerflow 0.1.0 packages/api/transfer().` and emits definition and reference occurrences as JSON, and with `--out-pb` it also writes a Protobuf index through its own encoder. It takes its references from `CALLS` and `DEPENDS_ON` edges whose provenance is the compiler, parser, build or FFI, each spanning the target's name at the recorded call site, and excludes model and human edges. The file `schemas/mbt/ogs_gen.mbt` generates the committed OGS model, `schemas/moonbit-agentic.ogs.yaml`, from the fact JSON Schema. Its `validate-all` checks that file against the vendored [OGS 1.1.0 JSON Schema](https://neo4j.com/docs/ontology-graph-spec/1.1.0/schema.json) and the upstream rules, requires the ontology's node and relationship types and no `PROVES`, and confirms that a fresh generation reproduces the file byte for byte.

The package `libs/knowledge` refuses `.mbt`, `.mbti`, `.mbtp`, `.qnt` and `held_out_tests/` paths. Its `graphify_cmd` emits a `DESCRIBES` edge, labeled `llm_inferred`, for each compiler definition whose qualified name appears in a Markdown document, and keys stored outputs by `(doc_hash, model, prompt_version)`. On the CLI side, `context build --include-knowledge` inlines sanitized Markdown excerpts tagged `llm_inferred`, and `--knowledge-stale` leaves them out.

From the repository root, run `./bin/selune agentic --module beta-app/ledgerflow find --name transfer` at a HEAD with no snapshot. The function `load_or_publish_snapshot` finds no `revision_index` row in `index.sqlite` for that revision and toolchain digest and calls `ensure_published`. The extractor resolves `<rev>^{tree}`, reads it into a temporary index, checks out the files, and runs `moon info --target-dir /work/build` in bwrap. The shard for `packages/api` is serialized with `canonical_json`, hashed, and written to `shards/<hex>.json`, and its entities and edges go into `entities` and `edges`. The manifest goes to `manifests/<man_hex>.json` with rows in `manifests`, `manifest_shards` and `revision_index`, and `cmd_find` answers from the new snapshot through `SqliteFactStore::find_definitions`. A later `agentic export-ogs` reads the shards back, adds them under `extensions.custom.moonbit-agentic-snapshot` of the committed OGS model and refuses `PROVES`.

```bash
./bin/selune agentic find --name N
./bin/selune agentic impact --def D            # deps|dependents --def D also work
./bin/selune agentic export-ogs
./bin/selune agentic export-scip
cd schemas/mbt && moon run --target native cmd -- validate-all
```

### 3. Structured concurrency runtime (`libs/runtime`)

Design study: [docs/effect-concurrency-study/EFFECT-CONCURRENCY-FOR-MOONBIT.md](docs/effect-concurrency-study/EFFECT-CONCURRENCY-FOR-MOONBIT.md)

At landing, the commit queue checks each candidate again in a temporary Git worktree, after `agentic validate` has checked it once, and removes the worktree afterwards. Two failures can arrive together: the validation fails, then the removal fails. If the cleanup error replaces the first one, the operator reads "worktree busy" and never learns that the compile failed. MoonBit's `TaskGroup::add_defer` behaves that way. The queue also calls Git, the compiler and the test runner, and a deterministic simulator needs one place to swap those calls for seeded fakes.

The type `Outcome[A, E]` has six cases: `Success`, `Failure`, `Interrupted(CancelReason)`, `InterruptedWithCleanup(CancelReason, Array[CleanupFailure])`, `Defect` and `FailureWithCleanup(E, Array[CleanupFailure])`. The case `InterruptedWithCleanup` carries the cancellation reason together with the cleanup failures, so an interruption never hides a failed release. A `CancelReason` names why work stopped (`UserRequested`, `SiblingFailed`, `TimedOut`, `Superseded`, `Shutdown`). The method `Outcome::primary_error` returns the domain error from both failure cases. A separate function, `attach_cleanup_failures`, turns `Failure(e)` into `FailureWithCleanup(e, fs)`, turns `Interrupted(r)` into `InterruptedWithCleanup(r, fs)`, extends an existing list, and turns `Success` into a `Defect` that summarizes the cleanup errors.

The function `bracket_protected_sync` is the path the queue runs. It returns `Interrupted` when its `CancelToken` is already cancelled. Otherwise it acquires the resource, registers the release in a `ResourceScope`, runs the body, closes the scope and attaches the cleanup failures to the body's outcome. The method `ResourceScope::close_protected` runs every release in LIFO order, including the releases after a failed one. It times each release with the injected `ClockService` and records `timed_out: true` on a release whose measured time exceeds the bound.

The function `host_proc::exec_sync` is the real process runner behind `@hp.real_process_service()`. A C stub forks the child into its own process group, caps stdout and stderr at 262,144 bytes each, and on timeout sends SIGTERM and then SIGKILL to the whole group, so a grandchild that closed its pipes dies with its parent.

The type `ValidationServices` is a record of seven closure groups: store, compiler, tests, proofs, processes, clock and trace. The queue `CommitQueue` takes the record as a parameter. The CLI fills it with Git, `host_proc` and the wall clock, and `SimEnv::new(seed, ...)` in `libs/sim` fills it with seeded closures that inject the faults named in `FaultConfig`.

The method `CommitQueue::validate_candidate` in `libs/queue/engine.mbt` shows the pattern:

```
@rt.bracket_protected_sync(
  "worktree:\{cand_id}", token, self.services.clock, self.config.cleanup_timeout_ms,
  () => match (self.services.store.create_worktree)(cand.id, cand.base_rev) { Ok(wt) => Success(wt); Err(se) => Failure(StoreFailure(se.message)) },
  wt => match (self.services.store.remove_worktree)(wt) { Ok(_) => Ok(()); Err(se) => Err("leaked worktree=\{wt.id} path=\{wt.path}: \{se.message}") },
  (wt, tok) => { ... },
)
```

The runtime test runs the same bracket on a resource named `wt-42`. Its body returns `Failure("primary validation failure")` and its release returns `Err("worktree busy")` after 10 ms against a 50 ms bound. The method `close_protected` records `{resource: "wt-42", message: "worktree busy", timed_out: false}`, `attach_cleanup_failures` produces `FailureWithCleanup(e, [cf])`, and `primary_error()` returns `Some("primary validation failure")`. The caller receives both errors, the validation failure first, and the test, "bracket_protected_sync runs cleanup even when cancelled and preserves first failure", asserts this result. In the queue the operator sees both errors in the same order.

```bash
cd libs/runtime && moon test --target native
```

### 4. Structured edits, read-set replay, and the commit queue (`libs/cli/cmd`, `libs/queue`)

When several agents start from one base commit, the first to land moves the head, and the rest hold patches against code that has changed. A text patch then fails to apply, or applies cleanly and is wrong, as when a caller uses a helper's old name after another agent renamed it. Agents also report "tests passed" with nothing to back the claim. Running several agents safely takes a record of what each agent read, a way to carry a stale edit onto the new head, a gate that accepts only bound passing evidence, and a ref update that two agents cannot both win.

```text
 agentic context build --task T     -> bounded pack: authoritative,
       |                               flagged, unsupported + handles
       |  agentic context expand --pack P --handles H...  (lazy detail)
       v
 +--------------------------------------------------------------------+
 | read-only compiler facts                                           |
 |   find --name N    deps|dependents --def D    impact --def D       |
 |   evidence --subject S      (default depth: deps 2, impact 3)      |
 +--------------------------------------------------------------------+
       |
       v
 agentic propose --base B --plan P  -> candidate_id (JSON operations
       |                               + read_set of digests)
       v
 agentic validate --candidate C     -> validation handle + evidence
       |                               (one of the 10 verdict words)
       v
 agentic status --handle H
       |
       v
 agentic commit --candidate C
       |   every mandatory evidence record must say `passed` or
       |   `proved`; any other verdict (failed, timeout, unknown,
       |   unsupported, cancelled, tool-error, ...) is refused
       |   head moved -> replay operations onto head, validate again
       v
 WAL journal (phase intent_logged)
       |
       v
 CommitQueue: propose -> validate_candidate -> enqueue_candidate
       |      -> eval_spec_batch(1) -> publish_batch(1) -> check_invariants
       |   publish_atomic: git update-ref <branch> <new> <old> (CAS);
       |   WAL phase -> ref_updated
       v
 landed

 agentic revert --revision R  -> new candidate (kind revert); run
                                 validate and commit on it as usual
```

The command `agentic propose --plan P` reads a JSON plan with `base`, `operations` and `read_set`. The candidate id is `cand:sha256:` plus 16 hex characters of SHA-256 over the base and the canonical plan. The command extracts the base tree into `.agentic/worktrees/<id>` through a private index and applies each operation by its `op` field. The operation `Rename` calls `moon ide rename`. The operations `ReplaceBody` and `ChangeSignature` splice text at the function's brace span. The operations `ReplaceFileRegion`, `ExtractFunction`, `AddDependency` and `RemoveDependency` are string and line edits. The Git tree comes from `read-tree`, `update-index --cacheinfo` (mode 120000 for symlinks, 100644 or 100755 for files) and `write-tree`.

The subcommand `agentic validate` runs `moon check` and `moon test` in bwrap under the sandbox policy `bwrap-unshare-all-net:ro-src:clearenv:C:UTC` and writes immutable evidence for the three mandatory obligations, `integrity_gate`, `whole_program_check` and `unit_tests`. The subcommand `agentic commit` first recovers unfinished journals, then calls `verify_mandatory_evidence`, which refuses a record with a tampered hash, a superseded flag, a different toolchain, candidate, closure, sandbox policy or tree, or a result other than `passed` or `proved`. It compares each `if:`, `body:` and `cl:` digest in the read set with the head snapshot.

When the head has moved, it extracts the head into a replay worktree. The method `ReplayEngine::replay` inspects the operations that the op log in `index.sqlite` records as landed between the base and head, and it composes their renames. It classifies each stale read-set entry: it rejects a deleted target, an incompatible signature change or a stale body read, and it accepts an entry that moved only through a landed `Rename`. The command then applies the operations again, rewrites references to each renamed definition in its own package and, through the `moon.pkg` import alias, in every package that imports it, and validates again. Each commit builds a one-candidate `CommitQueue` with the defaults from `QueueConfig::default` (speculation depth 3, cleanup timeout 5,000 ms). The function `publish_atomic` runs `git update-ref` as a compare-and-swap. The function `finish_landed_journal` appends the op-log entry and moves the journal through `facts_published`, `events_recorded` and `completed`. The subcommand `agentic revert` builds the inverse tree with `git merge-tree --write-tree` and submits it as a candidate of kind `revert`.

The self-test scenario "E2E 07" runs this on a copy of `beta-app/ledgerflow`. Agent 1 renames `auth.normalize_subject` to `canonicalize_subject`. Agent 2 replaces the body of `extract_principal` with one that calls `normalize_subject(stripped)`. Both read sets hold the same `if:sha256:` digest. Agent 1 commits and the Rename enters the op log. When Agent 2 commits, the head differs from its base, so the replay engine inspects the operations landed since that base and finds Agent 1's Rename. Agent 2's read-set entry moved only through that Rename, so the engine reports no conflict, the rename `(auth, normalize_subject, canonicalize_subject)` joins the renames that `load_op_log_renames` reads, and the replayed body calls `canonicalize_subject`. The command runs `moon check` and `moon test` again with method `replay-check` and returns `"status":"replayed_and_committed","replayed":true`.

```bash
./bin/selune agentic propose --base B --plan plan.json
./bin/selune agentic validate --candidate C
./bin/selune agentic commit --candidate C [--strict-proof-gate]
./bin/selune agentic self-test
```

### 5. Worktree cells, object-store convergence, and garbage collection (`libs/cells`, `libs/cells/cmd`)

Formal spec: [spec/cell_lifecycle.qnt](spec/cell_lifecycle.qnt) & [spec/cell_lifecycle_proofs.lean](spec/cell_lifecycle_proofs.lean) · Integration guide: [docs/WORKTREE-CELLS-INTEGRATION.md](docs/WORKTREE-CELLS-INTEGRATION.md)

Each agent in a shared repository needs its own checkout. A branch and a worktree per agent leave hundreds of stale branches, and Git keeps leftovers for a long time: three months for missing worktree metadata and two weeks for unreachable objects. Under parallel agent work the worktrees, build directories and loose objects fill the disk. A crashed agent leaves processes, a locked worktree and edits nobody submitted. The tool `cells_ctl` gives each agent a detached worktree with no branch and its own object directory, lets only the queue move `main`, and deletes dead cells in a fixed order that a crashed collector can resume.

```text
                       +---------------------------------------+
                       |  Trusted Supervisor & Bare Hub        |
                       |  hub.git (protected refs/heads/main)  |
                       |  SQLite registry, leases, fences      |
                       +----------+-----------------+----------+
                                  |                 |
       RO object alternate        |                 |        RO object alternate
       (+ CoW _build/.mooncakes with --golden-build) v
                  +-----------------------+   +-----------------------+
                  |  Cell A (detached)    |   |  Cell B (detached)    |
                  |  private .cell_objects|   |  private .cell_objects|
                  |  bwrap --unshare-pid  |   |  bwrap --unshare-pid  |
                  |        --unshare-net  |   |        --unshare-net  |
                  +-----------+-----------+   +-----------+-----------+
                              |  submit -> refs/candidates/<cell>
                              +-----------> + <-----------+
                                            |
              land --cell: freeze candidate OID
              -> git merge-tree --write-tree + commit-tree in hub.git
              -> checkout into a leased validation slot, validator in bwrap
              -> recheck tree, parents, frozen SHAs
              -> git update-ref refs/heads/main NEW OLD
```

<p align="center">
  <img src="design/art/readme/04-worktree-cell-lifecycle.png" alt="Worktree cell lifecycle: created, running, submitted, sealed, reclaimed. A running cell can instead be abandoned and then sealed. Submitted cells enter the merge queue, which lands on the protected main of hub.git" width="720">
</p>

The subcommand `init-hub` creates a bare `hub.git` with branch `main`, sets `gc.auto=0` and `gc.pruneExpire=3.days.ago`, and installs a `reference-transaction` hook that lets only `CELL_ROLE=queue` touch `refs/heads/main` and only `collector` touch `refs/salvage/*`. Cell state lives in `ROOT/registry.db`, whose `cells` table holds the state, a version, the lease expiry and the collector fence.

The subcommand `create` allocates an id `c-<12 hex>` and runs `git worktree add --detach --lock --reason cell=<id>` with hooks, fsmonitor, symlinks and LFS filters off. It writes `cell.marker.json` and a private `.cell_objects` directory whose `info/alternates` points at `hub.git/objects`. With `--golden-build` it seeds `_build/` and `.mooncakes/` by `cp --reflink=auto -a`. The subcommand `run` wraps the command in `systemd-run --user --scope` (defaults: MemoryMax 1,024 MiB, MemorySwapMax 256 MiB, TasksMax 128, CPUQuota 200 %) and inside it runs `bwrap --unshare-pid --unshare-net --clearenv` with `hub.git` read-only and only the cell and its `worktrees/<id>` writable. The supervisor renews the lease (600,000 ms by default) and abandons a cell whose directory grows past 2 GiB on disk, with reason `per_cell_disk_limit`. On submit it copies the new objects into the hub with `pack-objects` and `unpack-objects --strict` and creates `refs/candidates/<cell>` with an empty old value.

The subcommand `land` takes one cell. It freezes the candidate OID, merges with `git merge-tree --write-tree` and `commit-tree` in the hub, checks the result out in a validation slot leased in SQLite, runs the validator in bwrap, rechecks tree, parents and frozen SHAs, and runs `update-ref refs/heads/main NEW OLD`. A conflict returns status `conflict`. The subcommand `reclaim` takes the collector fence with a CAS `UPDATE`, writes `cgroup.kill` and requires `populated 0`, salvages unsubmitted edits to `refs/salvage/<cell>`, seals the cell, unlocks the worktree, renames it to `cells/.trash/<cell>.<pid>.<ns>`, runs `git worktree prune`, deletes the trash and marks the cell `reclaimed`. The subcommand `reconcile` compares Git, SQLite and the filesystem, reclaims marked worktrees with no live lease and no hold, and leaves unmarked human worktrees alone.

Conformance scenario 5 runs one cell end to end. It creates a cell, runs a shell command that commits `mono.mbt`, and reaches `submitted`. A fresh manager lands it with validator `test -f README.md` and gets `landed`. The test then fakes a collector crash mid-reclaim, leaving `.trash/<cell>.crashed.1`. The function `reconcile()` finds the orphan, `reclaim_cell` removes the leftovers, and the state reads `Reclaimed`. The command `gc --prune-now` passes its guard because no cell is `created` or `running`. After every step the test re-reads Git, SQLite, the filesystem and the cgroups and checks the ten safety invariants of the Quint model.

A swarm starts and lands its cells as a batch. The subcommand `create-batch --base REF --prefix P --count N` creates N cells from one base, and `--lease-ms` and `--golden-build` apply to each one. The subcommand `land-batch` freezes the commit of every member, then merges and validates them together. When the combined tree fails its validator, `land-batch` splits the batch in half and tries each half again. One bad cell is isolated, and the other cells land. The result lists the landed cells, the conflicts and the validation failures, and its `failure_receipts` hold the validator receipt for each failure.

The flag `--allow-mbti-theirs` resolves a merge whose only conflicts are `pkg.generated.mbti` files. It takes the incoming blob for each one in a temporary index inside the object store, and it refuses the merge when any other file conflicts. The subcommand `run` binds the MoonBit toolchain read-only into the sandbox and puts its `bin/` on `PATH`. It takes the toolchain from `--moon-home`, `MOON_HOME` or `$HOME/.moon`, in that order. The command `init-hub --author-name --author-email` sets the identity of the commits in the hub.

```bash
./bin/selune cells --root ROOT init-hub [--author-name NAME --author-email EMAIL]
./bin/selune cells --root ROOT create --task T
./bin/selune cells --root ROOT create-batch --base REF --prefix P --count N [--golden-build DIR]
./bin/selune cells --root ROOT run --cell ID -- <cmd...>
./bin/selune cells --root ROOT land --cell ID --validator <cmd...>
./bin/selune cells --root ROOT land-batch --cells ID1,ID2 [--allow-mbti-theirs] --validator <cmd...>
./bin/selune cells --root ROOT reconcile
./bin/selune cells --root ROOT test-conformance
```

### 6. Evidence records, the integrity gate, context packs, and telemetry (`libs/cli/cmd`, `libs/telemetry`)

Each agent reports its own work as "tests pass", and nothing ties the claim to the tree that was checked. A timeout or a sandbox crash reads as a pass. An agent turns a red suite green by deleting a test, skipping it, dropping assertions or editing the held-out suite. Raw source dumps overflow the token budget, leak secrets and carry comments that try to instruct the agent. When something breaks across many commands, there is no trace to follow.

The `agentic` CLI writes each check as a `moonbit-evidence/1` record through `make_immutable_evidence_record`, which rejects any result outside the ten statuses and sets the id to `ev:sha256:` plus the SHA-256 of the canonical body. The function `save_immutable_evidence` hashes the record again before it inserts it into `evidence_records`, and the table never replaces, changes or deletes a stored result. A sandbox timeout becomes `timeout`, a failed limit setup becomes `tool-error`, and a failed `moon check` records `unit_tests` as `cancelled`. Only `passed`, `proved`, `failed`, `disproved` and `counterexample` records are cacheable.

The function `run_integrity_gate` compares the candidate worktree with its base. It reports any changed path with a `held_out_tests` segment and any base test from `moon test --outline` missing in the candidate. It also reports a deleted `_test.mbt` file or a lower test count, fewer assertion calls or fewer non-trivial assertions (it discounts `assert_true(true)` and `assert_false(false)`), and a deleted `.mbtp` file or fewer `requires`, `ensures`, `invariant` or `predicate` keywords in one. It joins base and candidate test names into `required_tests`. The obligation `unit_tests` fails when any required test is missing, fails or is skipped. At landing, `verify_mandatory_evidence` re-hashes every record and accepts only `proved` or `passed`, bound to the same toolchain, candidate, closure, sandbox policy and tree.

The command `agentic context build` passes every text through `sanitize_untrusted_text`, which redacts PEM blocks, known token prefixes, bearer tokens and high-entropy assignments. Doc comments and Markdown are always wrapped in `<<<UNTRUSTED_DATA ... permissions=NONE>>>`. Code is wrapped when it matches a prompt-injection rule. The function `finalize_pack_with_budget` trims sections until the estimate (UTF-8 bytes / 4, default budget 16,000 tokens) fits, and returns `token_budget_below_minimum` when it cannot. The command `context expand` recomputes each payload's SHA-256 content digest and refuses a changed payload, a changed revision or a held-out origin.

Every command appends one `moonbit-otel-span/1` span to `.agentic/telemetry/traces.jsonl`, parented on `TRACEPARENT` when it is set through `libs/telemetry`'s `parse_traceparent`, and metric events go to `metrics.jsonl`.

The self-test drives a timeout with `agentic validate --candidate <cid> --inject-timeout`. The integrity gate passes and saves its record with method `policy-gate`. The injected branch writes a `unit_tests` record with result `timeout` and receipt `{"injected":true,"timeout":true,...}`, marks it non-cacheable and sets `state = "failed"`. The command `agentic status` lists the record with `result == "timeout"`. A following `agentic commit` stops at `unacceptable_evidence_status:timeout`, and the timeout never lands as a pass.

```bash
./bin/selune agentic context build --task T --target D --token-budget 16000
./bin/selune agentic validate --candidate C [--inject-timeout]
./bin/selune agentic evidence --subject C
./bin/selune agentic metrics
```

### 7. Formal assurance ladder and MARS (`libs/mars`, `mars-next/`, `spec/`, `libs/sim`)

Interactive 3D orrery: [Open MARS Proof Orrery (3D)](https://charleshoskinson.github.io/selune/mars-3d/) ([source](mars-site/)) · Guide: [docs/MARS.md](docs/MARS.md)

Every agent says its change is "verified". Without a ledger, nothing records which requirement sentence a proof is about, which kind of check produced it, or whether the sentence changed afterwards. A bounded Quint search, a Lean theorem about a model and a `moon prove` run on code all get the same word, and an edited requirement keeps the old proof's credit. MARS gives every requirement row a digest of its sentence, a scope (model or implementation) and a closure state, and grants proof credit only after a Lean kernel audit.

```text
 requirement sentence (DrWatt EARS, sha256-ears-utf8-v1 digest)
       |   rows bind it with: covers "<uuid>" digest "..."
       |   edit one character -> every covering row is stale-source
       v
 +-- Level 1: bounded search ----------------------------------------+
 | checks : Quint model (.qnt): pinned version and IR hash,          |
 |          mutant matrix, reachability witnesses                    |
 | result : `evidence` block only; never discharges a requirement    |
 +-------------------------------------------------------------------+
 +-- Level 2: model proof -------------------------------------------+
 | checks : Veil + Lean 4 theorem over the pinned Quint IR           |
 | result : `scope model` row -> model-proved after kernel audit     |
 | trusts : the Quint -> Veil translation                            |
 +-------------------------------------------------------------------+
       |   USES (typed hypothesis on shared subjects)
       v
 +-- Level 3: implementation -----------------------------------------+
 | Lean   : `scope implementation` row                                |
 |          -> implementation-proved after audit, else owed           |
 | moon   : `moon prove` (Why3 + Z3/CVC5) on MoonBit functions;       |
 | prove    an `evidence` block pins the receipt's SHA-256            |
 +--------------------------------------------------------------------+
 On the merge queue a refuted or tool-error proof blocks the change;
 --strict-proof-gate lands only `proved`.
```

<p align="center">
  <img src="design/art/readme/02-assurance-ladder.png" alt="Formal assurance ladder: simulation testing with fault-injected schedules, then Level 1 Quint bounded search and mutants, Level 2 Veil and Lean inductive model proofs, and Level 3 implementation refinement plus moon prove, beside a MARS ledger card listing proved, open and timeout" width="720">
</p>

The command `./bin/selune mars` builds and runs the native MoonBit binary (`mars1 1.1.0`) with core subcommands including `check`, `audit`, `freeze`, `migrate`, `prove`, `coverage`, `status`, `emit-graph`, `emit-lean`, `diff` and `apply` (see [Shipped commands](#shipped-commands)). A row line `covers "<uuid>" digest "sha256-ears-utf8-v1:<hex>"` names one requirement, and MARS computes the live digest as sha256(`"drwatt:requirement-statement:v1\0"` followed by the UTF-8 sentence). When the live digest differs from the row's pin or from the manifest's `statement_digest`, the checker emits MARS-E053, and the row's closure becomes `stale-source` before any other rule runs.

The mode `check --exercise` runs Level 1. It requires `quint --version` to equal the pinned version, compiles the model, compares the IR's SHA-256 with the pin, and model-checks each declared mutant against every listed invariant. The run fails with "mutant matrix mismatch" unless each mutant violates exactly its declared set. A requirement that names an evidence block in USES fails with MARS-E020. A `proof veil` row must have `scope model`, and MARS-E047 rejects one at implementation scope.

The mode `audit` (or `--audit`) elaborates the generated Lean with `lean +leanprover/lean4:v4.36.0 -DwarningAsError=true`, checks the SHA-256 pin of every imported Lean file, and runs `MarsAudit.lean`, which rejects `sorryAx` and any axiom outside `[propext, Classical.choice, Quot.sound]` and the row's trust budget. The binary uses the bundled `libs/mars/lean/MarsAudit.lean` first, then the byte-identical mirror `mars-next/lean/MarsAudit.lean`, then `MARS_AUDIT`. A `stubbed` row becomes `model-proved` or `implementation-proved` only when it is audited, error-free, fresh and not `fidelity weakened`, and drops back to `owed` while any USES or GIVEN dependency is unproved.

The package `libs/sim` runs `run_dst_campaign`, N SplitMix64-seeded schedules against the real `CommitQueue`, and replays the Quint ITF traces in `spec/traces` step by step through `QueueStateProjection`.

On a copy of `mars-next/examples/token_escrow`, `check --fresh` prints `OK module=TokenEscrow rows=12 diagnostics=0 stale_sources=0`. Change ESC-001 in `requirements.json` from "conserve one token" to "conserve two tokens". The checker reports `error[MARS-E053] (Conservation): stale-source: DrWatt digest mismatch ... row pins sha256-ears-utf8-v1:a51aa484... but source has sha256-ears-utf8-v1:b7105a27...`, and `check` exits 1.

```bash
./bin/selune mars check mars-next/examples/token_escrow/obligations.mars --fresh
./bin/selune mars check <file> --exercise --format json
./bin/selune mars audit <file>
./bin/selune prove all
(cd spec && lake build)
(cd libs/sim && moon test --target native)
```

### 8. Repository LLM wiki and Self-Improvement Memory (`llm-wiki/`, `llm-wiki/tools/mbt`)

Guide: [docs/WIKI-LLM-WORKFLOW.md](docs/WIKI-LLM-WORKFLOW.md) · Wiki: [llm-wiki/wiki/index.md](llm-wiki/wiki/index.md) · SIM: [llm-wiki/SIM.md](llm-wiki/SIM.md)

Each agent session starts with an empty context. Several agents on one repository each reread `CONTRACTS.md`, `toolchain.lock` and the architecture docs for the same facts, and each repeats fixes an earlier session already tried and measured. The folder `llm-wiki/` gives them one Markdown knowledge base with a catalog (`wiki/index.md`) and a timeline (`wiki/log.md`) to read before they search the tree. It also keeps one file per recurring root cause under `llm-wiki/sim/`, where each attempt carries its edit, its reason, a numeric prediction and the observed result. A MoonBit linter keeps the pages, links, index and log in one shape.

The command `./bin/selune wiki <sub>` execs `llm-wiki/tools/wiki-tool`, a POSIX shell wrapper that builds the native binary from `llm-wiki/tools/mbt` on first use and runs it with `--root llm-wiki`.

The function `compute_wiki_lint` walks four sections: sources, entities, concepts and syntheses. Each page must carry the five frontmatter keys (source pages also `date`, `source_file` and `source_url`), a body of at least 80 characters, an existing `source_file` and an entry in `index.md`. It must also have resolving `[[wikilinks]]` and relative links, no em or en dashes, no email addresses and no `/home/<user>/` or `/mnt/c/` paths, and each source page must appear in the log. Each `raw/SOURCES.tsv` row needs an existing path, one of 20 types and a YYYY-MM-DD date. The function `check_log` requires the header `## [YYYY-MM-DD HH:MM] <op> | <title>`, one of 15 ops, one to four bullets and non-decreasing times, with `note` entries exempt from the order. The pages `WorkstreamStatus` and `overview` must have a `last_updated` no older than the newest log entry. Lint exits 1 when any category, orphans included, has items, and `--write-index` regenerates `index.md` first.

The subcommand `query` scores pages with integer arithmetic. The whole query string scores 40 in a title and 16 in a summary. Each token scores 12 in the title, 6 in the summary and 3 per body hit up to four hits, each multiplied by an idf weight of 3, 2 or 1. The result holds at most 20 pages and six matching SIM.md lines.

The subcommands `sim lint`, `sim collect`, `sim recheck` and `sim index` maintain the SIM files. The function `judge_predictions` evaluates `<metric> <op> <value>` against the observed values and returns met, missed or unknown. The subcommand `sim observe-due` measures, when it is invoked, the attempts whose window has ended and skips the others. The [Self-Improvement Memory](#self-improvement-memory) section gives the status rule and the kernel that `moon prove proofs` proves in `llm-wiki/tools/mbt/proofs/kernel.mbt`.

Over MCP, the wiki tools run the same wiki-tool binary from inside the gateway, confined to the repository's `llm-wiki/`.

The command `./bin/selune wiki query wiki lint` reads `index.md`, loads the body of each indexed page inside `wiki/` except `log.md`, which stays an index entry, tokenizes the query and counts each token's document frequency across the 31 entries that `index.md` lists. It prints a header with the hit count, `provenance=llm_wiki_compiled` and `source_wins=true`, and ranks Wiki Upkeep and Deterministic Lint (`concepts/WikiUpkeep.md`) first with 78, the Selune LLM Wiki and SIM Workflow Guide (`sources/wiki-llm-workflow.md`) second with 42, and Compiled Wiki vs Query-Time RAG (`concepts/CompiledWikiVsRag.md`) third with 36.

```bash
./bin/selune wiki lint [--json|--write-index]
./bin/selune wiki query <text...> [--json]
./bin/selune wiki sim [lint|collect|show|list]
cd llm-wiki/tools/mbt && moon prove proofs
```

### 9. MCP server and the retrieval benchmark (`libs/mcp`, `benchmark/`)

Claude Code, Codex, agy, Grok and Muse speak MCP, and none of them speaks Selûne's `agentic` CLI. Without a gateway each agent shells out with its own conventions, nothing stops a client from pointing `repo`, `plan_path` or `out` outside the project, and nothing stops a read-only reviewer from calling `commit`. Replicas also need to poll or cancel a validation another replica started. The benchmark asks, on one fixture, whether compiler facts queried from SQLite retrieve more of the right facts, faster, than ripgrep or `moon ide`.

The gateway is a native MoonBit server in `libs/mcp/cmd/server`, started by `./bin/selune mcp`. The file `libs/mcp/bin/agentic-mcp.mjs` is the launcher that the generated MCP configs name: it builds the server on first use and runs it. The repo allowlist defaults to `--repo`, and `safe_realpath` canonicalizes every root. The default principal takes `MCP_PRINCIPAL_ROLE` and falls back to `read_only`, and the generated configs pass `--principal-role publisher`.

The stdio transport reads one JSON-RPC message per line and runs every call as the default principal. The HTTP transport binds `127.0.0.1:8787` by default and refuses a non-loopback host without a token or policy. It serves `GET /healthz` and `POST /mcp`. For each POST it checks `Origin` (a request without one passes, a browser Origin must be loopback or on `--allow-origin`), the Bearer token, `Accept`, `MCP-Protocol-Version` and a body bounded at 1,048,576 bytes, then requires `Mcp-Method` and `Mcp-Name` to match the body. Tokens are compared by SHA-256 digest with `timing_safe_eq`.

The method `tools/list` returns the tools sorted by name with a 300,000 ms TTL. The function `required_role_for_tool` in `libs/mcp/mcp.mbt` lets `read_only` run the query, context, status, lock, metrics and wiki tools, requires `publisher` for an exporter only when `out` or `out_pb` is set, and requires `publisher` for propose, validate, commit, revert and publish. The function `execute_tool_call` checks the tool name and authorizes the principal against the longest matching repo grant and its `allow_tools` and `deny_tools`. It then validates the arguments against the tool's `inputSchema` (type, required, properties, additionalProperties, length, string enum, numeric bounds, items), confines path arguments to the allowlist, and runs `agentic` as a child process with a 120,000 ms timeout. Task state lives on disk: `tasks/get` runs `agentic status --handle`, and `tasks/update` runs `agentic cancel --handle`, which marks the validation cancelled in `.agentic/handles/` and in the candidate's row in `index.sqlite`.

Suppose principal `reviewer` holds `read_only` and sends `tools/call` for `agentic_commit` over HTTP. The token digest matches `reviewer`, the header checks pass, `authorize_principal_operation` resolves the repo grant to `read_only`, and `required_role_for_method` returns `publisher` for `agentic_commit`. The server answers HTTP 403 with `{"code":-32020,"message":"Forbidden: principal 'reviewer' with role 'read_only' cannot execute mutating operation 'agentic_commit'"}`, and `agentic` never runs.

The benchmark harness in `benchmark/mbt/cmd` compares ways an agent can look up what a LedgerFlow change touches, and [End-to-end run and the retrieval benchmark](#end-to-end-run-and-the-retrieval-benchmark) gives the method and the results.

```bash
./bin/selune mcp --transport stdio
./bin/selune mcp --transport http --host 127.0.0.1 --port 8787 --repo <path> --auth-policy <json|file>
./bin/selune bench --out-dir <dir>
```

### 10. Dreamscape context engine (`libs/ramdisk`)

<p align="center">
  <img src="design/art/dreamscape/01-dreamscape-hero-emblem.png" alt="Dreamscape emblem: a dreamcatcher orrery around a memory prism, in brushed silver" width="360">
</p>

Component guide: [libs/ramdisk/README.md](libs/ramdisk/README.md) · Spec: [openspec/changes/selune-ramdisk-context/](openspec/changes/selune-ramdisk-context/) · Ledger: [libs/ramdisk/obligations.mars](libs/ramdisk/obligations.mars)

An agent loses its working memory at every compaction and every restart. The rules it was given, the receipts it collected and the blockers it found stay in a transcript that the next turn does not see. On a host where the CPU and the GPU share one pool of memory, a scratch disk with no cap also takes RAM from the models. Dreamscape keeps the authoritative record of each workspace on the local SSD, projects a read-only copy into a tmpfs scratch disk, and rebuilds an agent's context from the SSD record in a fixed order.

Each workspace has an authority database: a SQLite file on the SSD in WAL mode with `synchronous = FULL`. The command `context hydrate` copies it, and the workspace's knowledge graph database, into `<mount>/context/<ws>/` as read-only files with mode `0444`, `journal_mode=DELETE` and no sidecar files. Before a read uses the tmpfs copy, Dreamscape checks the workspace registration and the `dev_id` of the registered mount. It also checks that block and inode use stay below 80 percent, and that the generation and the snapshot digest match the SSD. When one check fails, the read goes to the SSD. One workspace takes at most 64 MiB of context RAM. The cap for all workspaces is the least of 512 MiB, 1/128 of `MemTotal` and 1/32 of the mount size.

Dreamscape never mounts or unmounts a filesystem. The subcommands `setup`, `resize` and `teardown` read `/proc/meminfo`, the memory pressure counters, the dirty workspaces and the processes that hold the mount. They return a plan for the owner with exit code 3, or a capacity denial with exit code 4. The owner mounts a `noswap` tmpfs, and `setup --register-mount` records the verified mount with a single-use HMAC owner token. A Tier 0 pin, a destructive flush and a cache purge each need the same kind of token, bound to the digest of the plan that the owner reviewed.

The command `context recall` builds an agent's context from the SSD authority and never from tmpfs. It fills a budget of 8,192 tokens in tier order. Tier 0 holds the owner's pinned rules, which recall never evicts or trims, in up to 4,096 tokens. Tier 1 holds workflow state such as receipts and blockers, Tier 2 holds compaction checkpoints, and Tier 3 holds derived evidence in quarantine. The prefix is canonical, so the same state gives the same bytes and a model's KV cache can reuse them. With `--issue-lease`, recall also issues an HMAC-SHA-256 freshness lease. The lease expires after 30 completed turns, 64,000 consumed tokens or 30 minutes of `CLOCK_BOOTTIME`.

The commands `flush`, `worktree commit` and `purge` need a live lease. Without one they exit 5 and change nothing.

The command `kg ingest` loads a knowledge graph against a closed-world ontology: every class, relation and property must be declared, and a `subClassOf` or `partOf` edge that makes a cycle is rejected. Queries go through `kg query`, which answers neighborhood, path, class and entity queries within four hops, 128 visited nodes, 512 examined edges and 64 results. The command `context handoff` builds a hand-off for the next agent from the workspace's keyed-MAC event store and rejects input that does not match the stored head. Last, `kg settled` reads the programs settled at an exact tree SHA and event head.

Retrieval fuses three rankings with reciprocal rank fusion at k = 60: SQLite FTS5 BM25, a 64-dimension int8 embedding compared by Hamming distance, and one hop of the graph. The release build measured 500 retrieval queries over 10,000 chunks and 10,000 graph queries over 10,000 nodes and 40,000 edges on tmpfs and btrfs, with zero errors.

| Query | p50 | p95 |
|---|---:|---:|
| Hybrid retrieval, tmpfs projection | 129 µs | 479 µs |
| Hybrid retrieval, warm SSD copy | 130 µs | 479 µs |
| Graph: all query kinds | 268 µs | 508 µs |
| Graph: neighborhood | 485 µs | 544 µs |
| Graph: shortest path | 36 µs | 253 µs |
| Graph: class expansion | 462 µs | 475 µs |
| Graph: typed entities | 244 µs | 273 µs |

A cold open takes 21 ms. The retrieval corpus takes 4.67 MiB of cache.

Version 0.3.0 accepts `--state-dir DIR` anywhere on the command line, before, between or after nested subcommands, in both `selune dreamscape` and `agentic dreamscape`. The commands `dreamscape sync` and `dreamscape kg sync-cell` fold a finished cell or wave into the knowledge graph atomically and idempotently, and `agentic commit` runs the same sync after each landing when `DREAMSCAPE_SYNC_WORKSPACE` names a workspace. Each staged graph passes `PRAGMA integrity_check`, a schema check and a graph digest before an `fsync` and an atomic rename, and the broker binds the `(dev, ino)` pair of the live SQLite descriptor that it opened without following links.

```bash
./bin/selune dreamscape status --mount /mnt/ai-scratch --json
./bin/selune dreamscape context recall --workspace W --issue-lease --session S --json
./bin/selune dreamscape kg query --workspace W --kind neighborhood --node N --hops 2 --json
./bin/selune dreamscape bench --chunks 10000 --queries 500 --mount /mnt/ai-scratch --json
```

The commands `./bin/selune ramdisk` and `./bin/selune context` are aliases of `./bin/selune dreamscape`.

### 11. Jenevelle web runtime (`libs/jenevelle`)

<p align="center">
  <img src="design/art/jenevelle/01-jenevelle-hero-emblem.png" alt="Jenevelle emblem: a braided silver circlet around a night orchid crescent" width="360">
</p>

Component guide: [libs/jenevelle/README.md](libs/jenevelle/README.md) · 2D Parallax guide: [docs/JENEVELLE-PARALLAX-2D-GUIDE.md](docs/JENEVELLE-PARALLAX-2D-GUIDE.md) · Specs: [openspec/changes/selune-web/](openspec/changes/selune-web/), [openspec/changes/selune-web-v2/](openspec/changes/selune-web-v2/), and [openspec/changes/jenevelle-parallax-2d/](openspec/changes/jenevelle-parallax-2d/) · Ledgers: [obligations.mars](libs/jenevelle/obligations.mars), [obligations_v2.mars](libs/jenevelle/obligations_v2.mars), and [obligations_parallax.mars](openspec/changes/jenevelle-parallax-2d/obligations_parallax.mars)

The game, the orrery and the documentation pages all talk to the browser. When each application writes its own `extern "js"` bindings, each copy has its own escaping, its own handle lifetimes and its own CSP rules. Jenevelle is one MoonBit web runtime for all of them, with no dependency outside the repository. Its public interface is byte-identical on `native`, `js` and `wasm-gc`, so the same application code runs headless under `moon test` and live in the browser. Jenevelle reimplements the core patterns of [Effect UI](https://github.com/Effect-TS/ui) (`Effect-TS/ui`, MIT license) in MoonBit, with attribution.

The bindings come from `idl/jenevelle.webidl`, a curated WebIDL subset. A WebIDL parser written in MoonBit, in `codegen/`, generates one binding file per target under an exclusive publish lock. Application code never holds a raw DOM object. It holds a `NodeId` from a generation-tagged arena that belongs to one host, and a retired handle fails closed. One safety policy in `src/safety.mbt` covers server rendering and the live DOM. It checks the tag and attribute grammar, rejects `srcdoc` and `on*` attributes, allows only listed URL schemes in URL sinks, handles void and raw-text elements, and keeps hydration payloads safe under a nonce CSP.

The runtime follows the Elm Architecture. A keyed virtual DOM reconciles children with a longest increasing subsequence, so it moves only the nodes outside that subsequence. When a list of 1,000 keyed items shifts by one place, the reconciler makes one move. In live Chromium the same shift of 500 items calls `insertBefore` once. The server renderer and the hydrator adopt the server's nodes in place. The router normalizes dot segments, default ports and trailing slashes. The type `ReplayLog` keeps messages in a ring buffer with constant-time eviction, and `TestHarness` and the opt-in `McpDevtoolsBridge` replay and inspect a session. The `kit/` package adds headless, keyboard-accessible state machines with WAI-ARIA attributes for dialogs, popovers, menus, tabs, toasts, forms, virtual lists and focus traps.

The second version adds a direct Wasm-GC bridge and offline data. The package `app_fast` uses the `wasm:js-string` builtins and `app_baseline` uses chunked UTF-16, under one ABI. The glue module checks `ABI_VERSION = 2` before any DOM access and compresses to 8,876 bytes with Brotli, under its 16 KiB cap. Over 30 cold loads, streaming instantiation starts in 83.6 percent of the buffered time at the median. The traits `HttpPort`, `WebSocketPort` and `SsePort` give typed networking with cancellation, bounded retries and queues, and `Last-Event-ID` resume, and each port has a deterministic mock for tests. The type `QueryCache` is a pure reducer with single-flight deduplication, stale-while-revalidate, tag and prefix invalidation, and rollback of optimistic updates. The IndexedDB port runs every dependent step inside the native `onsuccess` callback, so no foreign `await` falls inside an `IDBTransaction`. An 8 MiB `Blob` and an 8 MiB `Uint8Array` survive an offline page reload with equal SHA-256 digests.

Version 5 adds a dual-backend PBR stack (`v5_material`, `v5_shader`, `v5_lighting`, `v5_ibl`, `v5_postfx`, `v5_lookdev`, `v5_webgpu_hw`, `v5_render`, `v5_browser`, and `v5_proofs`). It also adds a 2D parallax and atmospheric perspective subsystem (`v5_parallax` and `v5_parallax_proofs`). The 2D planner stores coordinates in exact `BigInt`-backed rationals so scrolling stays drift-free past `2^53`. It supports independent axis scroll, foreground planes, continuous X and Y tiling, bounded `O(old + new)` chunk recycling, sparse props, and center-pivot zoom.

Atmospheric haze blends distant layers toward a 1px linear RGB sky LUT with alpha bounds, atlas `ScreenRow` lookup, and gameplay bypass. Layer shaders stay linear under WGSL and GLSL ES 3.00 and encode to sRGB once in a dedicated display pass. Strict-CSP apps load `parallax-2d-bridge.mjs` and `parallax-2d-renderer.mjs` strictly after feature activation via the deferred manifests. See [docs/JENEVELLE-PARALLAX-2D-GUIDE.md](docs/JENEVELLE-PARALLAX-2D-GUIDE.md) for usage and bindings.

Median times from the release build on Node.js:

| Benchmark | Median |
|---|---:|
| `bench_vdom_keyed_reorder(1000)` | 7.70 ms |
| `bench_ssr_render(1000)` | 0.55 ms |
| `bench_safety_validate(10000)` | 4.07 ms |
| `bench_router_match(10000)` | 5.25 ms |
| `bench_replay_log(2048)` | 0.041 ms |

```bash
cd libs/jenevelle
moon test --frozen --deny-warn --target wasm-gc
moon prove --frozen --deny-warn proofs
moon build --frozen --deny-warn --target js --release browser_e2e
node browser_e2e/run_v2_e2e.mjs
```

### 12. Warden process auditor (`libs/warden`)

Skill: [skills/warden/SKILL.md](skills/warden/SKILL.md) · Log: [docs/warden/WARDEN-LOG.md](docs/warden/WARDEN-LOG.md)

A long engineering session drifts in ways no single test sees. A stray Python file lands, a MARS `code_pin` goes stale after an edit, a proof mirror falls behind the code it mirrors, the FFI surfaces disagree, or the disk fills with worktrees. Warden is a read-only watcher that starts with every multi-cell session and looks for these failures on a five-minute tick. It never edits product code. It appends its findings to `docs/warden/WARDEN-LOG.md`.

Each tick checks the zero-Python policy, commits and files for AI attribution, the freshness of every MARS `code_pin` and that every `WHERE` premise of a `stubbed` MARS row has its own `drop` (`WD-MARS-003`). It looks for drift across all `4/4` proof mirrors (`WD-DRIFT-001`, including `libs/crypto_execution/coordinator.mbt <-> proofs/crypto/crypto_kernels.mbt`), stale `pkg.generated.mbti` files, ABI differences across `libs/silverfire_mt`, `libs/silverfire_mt_web`, `ffi/c/` and `bindings/`, and permanent formalism-hardening gates: negative crypto API-surface checks (`WD-API-001`, blocking secret-to-GC-`Bytes` leaks, derived `Debug` on scalars, and mutable `AdditionChain` fields), error-discard and shell-loop checks (`WD-ERR-001`), and guarded secret-workspace stack-escape checks (`WD-ARENA-001`). It also guards the host: the disk governor's stop flag, scratch use, the size of `/tmp` and `/dev/shm` and the worktree count. Every tick confirms that the cryptographic checklist still holds all 36 gates. The `warden gate` command fails a release on any critical or high finding, and `--strict` also fails it on a medium one. Findings that recur move into the Self-Improvement Memory in `llm-wiki/SIM.md`.

```bash
./bin/selune warden init --session dev
./bin/selune warden tick --json
./bin/selune warden gate --strict
```

## Self-Improvement Memory

An agent harness is the code around a model: the prompts, tools and execution flow that turn a model into a working agent. Recursive self-improvement tunes that harness automatically. Each round proposes edits and screens them, evaluates the candidates that pass screening, and continues with the candidate the selector accepts or with the previous harness when it accepts none. When the model or the benchmark changes, the evolved harness carries its edits forward and leaves their history behind: why each edit exists, what it was meant to fix and what happened when it was tested. In one coding run from the paper, the optimizer inherits a completion gate without its history, edits that gate four times, twice to repair completion deadlocks, and credits the inherited gate to its own first round. In the paper's workspace experiment, a harness evolved for one model family starts at 68.41 on another family, below the 73.89 of the unevolved seed.

[Self-Improvement Memory](https://arxiv.org/abs/2611.18856) (SIM), by Xin Yu, Fei Xia, Jiaqi Pan and colleagues at Google Cloud AI, Google DeepMind, Google Cloud AI Research and The Pennsylvania State University, keeps that history next to the harness. Each entry is one root-cause hypothesis. Under it sit the attempts in order, and each attempt stores the edit and its rationale, the predicted and observed outcomes, and the provenance: domain, benchmark, policy model and round. Only the edit the selector chose is recorded, and its measured outcome is kept even when the edit regresses or fails to fix a task it targeted. Every round, the proposer reads the complete memory in its system prompt and the selector reads the same record, with no retrieval step and no truncation. Each proposal cites an existing root cause or names a new one.

The prediction is the core of the record. The paper states that "Predictions of which tasks an edit will fix are recorded before evaluation and checked afterward." In the stored record, `predicted` lists the tasks an edit is expected to fix, and `fixed` and `missed` sort those tasks once the evaluation has run. A prediction written after the result describes the result. A prediction written before it is a test the edit can fail. One entry in the paper, a solution-quality problem on Terminal-Bench 4, holds two accepted attempts that each predicted two task fixes and fixed neither. Later edits changed the blocking check that the second attempt added, and its record stays in memory, so later rounds see which remedies were tried and what they fixed.

Continuing from the same evolved harness, the full memory finishes above harness-only continuation in all six cross-dataset settings and all four cross-model settings. On the workspace tasks it reaches 84.75 against 73.42. In the six cross-dataset settings, a memory of root causes alone ranges from 1.82 points below harness-only continuation to 2.40 above it, and the full memory finishes 0.20 to 6.06 points above that root-cause memory. Across ten independent coding source runs, the memory wins 9 of 10 paired continuations by a mean of 2.36 points (p = 0.003).

Selûne applies SIM to its own engineering process. A root cause is a recurring fault in how agents build the repository, and each one is a Markdown file under `llm-wiki/sim/`. Each attempt carries its date, audit, lane, model, state and the time its prediction was recorded. A prediction has the form `metric op value`, and the metric must appear in `llm-wiki/sim/metrics.json`. Each of the four registered metrics has a MoonBit collector that measures it from the repository.

Selûne adds a time rule that the paper lacks: observations count in windows, 24 hours by default. The first met observation opens the first window with a streak of 1, and a later met observation raises the streak only when a full window has passed since the last counted one. A missed observation sets the streak to 0. An entry is `fixed` when its latest decided attempt ends on a met observation with a streak of at least 2, `regressed` when that attempt ends on a miss after an earlier met, and `open` otherwise. The rule lives in `SimAttempt::evaluate_windows` and `SimEntry::status` in `llm-wiki/tools/mbt/src/core/sim_core.mbt`, on top of the kernel functions `sim_next_streak_windowed` and `sim_can_be_fixed` in `llm-wiki/tools/mbt/proofs/kernel.mbt`. The command `moon prove proofs` proves the contracts of that file, 11 goals in all.

The entry `veil-mc-state-explosion` shows how a record reads. Explicit-state Veil model checking of the cell lifecycle model ran out of memory because stale compare-and-swap refusals and cell versions grew without bound. Attempt A1, recorded at 15:50 on 28 November 2026, adds the constraint `mcStateBound`, which allows at most one stale refusal and cell versions up to 6. It states the rationale and predicts `veil_mc_unbounded_oom == 0`. Its observation, stamped 16:05, is met: in a separate audit run, Veil explored 15,939,310 states in 48.613 seconds with no violations. That observation opens the first window with a streak of 1. A met observation stamped before 16:05 on 29 November leaves the streak at 1, one stamped at or after that time makes the entry `fixed`, and a miss makes it `regressed`.

Two commands check the record without changing it:

```sh
./bin/selune wiki sim lint
./bin/selune wiki sim collect
```

The lint fails an attempt with no prediction, a prediction outside the `metric op value` form or a metric missing from the registry. It also fails an empty provenance field or rationale, missing evidence on a deployed attempt and a deployed attempt left unobserved after a later audit closes. A file reference takes the form `path:<file>@<sha256>`, and a file that changed since deploy raises a warning. An entry over 60 lines and a stale `SIM.md` fail too. The subcommand `collect` prints the live value of every registered metric. For this entry the collector checks that `mcStateBound` bounds both counters inside `cell_lifecycle_mc` and that the Lean proofs contain no `sorry`. It then runs `quint typecheck` within 30 seconds and 4 GiB, and a bounded Veil verification, `quint verify --backend veil --main cell_lifecycle_mc --state-constraints mcStateBound --invariants invAllSafety`, within 90 seconds and 6 GiB, each in a `systemd-run` scope when a user systemd session is available. An out-of-memory kill, a timeout, an invariant violation or any nonzero exit sets the metric to 1, and a clean pass sets it to 0.

Two commands write to the record:

```sh
./bin/selune wiki sim recheck veil-mc-state-explosion
./bin/selune wiki sim index
```

The subcommand `recheck` measures the attempt with its collector and adds the windowed result to the entry. The subcommand `index` regenerates `llm-wiki/SIM.md`, the table and full record that `llm-wiki/CLAUDE.md` tells every agent to read before it changes a workflow rule, a proof bound or a design token.

## Silverfire

Start with the [Silverfire dependency guide](docs/SILVERFIRE-DEPENDENCIES.md) or the [machine-readable list](SILVERFIRE-DEPENDENCIES.json). Run `scripts/silverfire-doctor.sh --list` to choose a build profile.

<p align="center">
  <a href="https://charleshoskinson.github.io/selune/silverfire/"><img src="design/art/silverfire/silverfire-logo-hero.png" alt="Silverfire, the constant-time, safe-multicore cryptographic building library of Selûne" width="300"></a>
</p>

Product page: [Silverfire](https://charleshoskinson.github.io/selune/silverfire/) · Interactive: [Explore an Elliptic Curve](https://charleshoskinson.github.io/selune/silverfire/curve/) · [2-Minute Film](https://charleshoskinson.github.io/selune/silverfire/curve/film.html) · Labs: [ECDSA Lab](https://charleshoskinson.github.io/selune/ecdsa-lab/) · [Category Studio](https://charleshoskinson.github.io/selune/silverfire-cat/) · [Diagram gallery](https://charleshoskinson.github.io/selune/silverfire-cat/gallery.html) · [Cardano Lab](https://charleshoskinson.github.io/selune/cardano-lab/)

<p align="center">
  <a href="https://charleshoskinson.github.io/selune/silverfire/curve/">
    <img src="design/art/silverfire/silverfire-curve-preview.webp" alt="Silverfire 3D elliptic-curve film preview: equalizer surfaces forming y² = x³ + 7, the F₇₉ finite-field torus, nine 29-bit limbs, Jacobian Z-slices, and the Silverfire astrolabe mark. Click to open the interactive 60 fps explorer." width="720">
  </a><br>
  <sub><a href="https://charleshoskinson.github.io/selune/silverfire/curve/"><strong>Explore an Elliptic Curve</strong></a> (interactive 3D essay) · <a href="https://charleshoskinson.github.io/selune/silverfire/curve/film.html">Watch the 2-minute 60 fps film</a> · <a href="https://charleshoskinson.github.io/selune/silverfire/curve/wonder.html">Wonder loop</a></sub>
</p>

Silverfire is the cryptographic building library inside Selûne. It runs from the prime fields (`crypto_field`) and curves (`crypto_curve`) through signatures (`crypto_ecdsa`: ECDSA on `secp256k1` and `P-256`, BIP-340 Schnorr and `secp256k1` `ecrecover`), verified native `4×64` kernels (`crypto_jasmin`), native secret custody (`crypto_custody`, `crypto_ffi`), opt-in linear-memory browser signing (`crypto_wasm_signer`), and deterministic parallel execution (`crypto_execution`, `silverfire_mt`, `silverfire_mt_web`) to the category-theory engine that checks and draws its own architecture (`silverfire_cat`). Managed targets (`wasm`, `wasm-gc`, `js`) and the portable fallback run pure MoonBit (SafeGCD30, Global-Z and Co-Z coordinates, lazy `w=12` tables) with bit-identical results across every target and a browser verification engine that needs no `SharedArrayBuffer`. Native builds pair that algebraic MoonBit skeleton with runtime-detected hardware SHA-2 (`SHA-NI` on x86-64, ARMv8 `sha2` on ARM64) and architecture-specific constant-time `4×64` kernels: Jasmin `v2026.09.0` ADX/BMI2 assembly on Linux x86-64, and single-TU C11 `__uint128_t` with runtime `PSTATE.DIT` paired with stock ARMv8-A Jasmin `v2026.09.0` verified leaves on Linux ARMv8-A. Five foreign bindings (C11, C++20, Rust, TypeScript and Haskell) expose the library, and the [Cardano Conway ledger](#the-cardano-conway-ledger) is its first consumer.

- [ ] **TODO — Formal network modeling tools.** Extend [Quint trace replay](libs/sim/itf.mbt) to check observed TCP and QUIC relay events against the protocol model. Start with a queued control frame whose peer loses authorization after a ledger rollback. Check the grant at dispatch and report the first event the model cannot explain. The design study is in the Ouroboros Hecate repository at `research/formal-network-stacks/README.md`.

### Why algebra makes the right skeleton for cryptographic software

Cryptographic libraries rarely fail because a programmer mistyped one curve formula. They fail at the seams. A nonce gets reused across two messages, or a base-field coordinate gets reduced modulo the scalar order in the wrong place. A malleable high-$S$ signature slips past a consensus rule, an unvalidated point enters projective arithmetic, or a signing routine releases output before its custody journal commits. Testing catches individual instances of these failures. Typed algebraic interfaces eliminate whole classes of misuse at compile time, while formal proofs and runtime checks cover the execution boundaries.

An algebraic structure is a carrier set with operations and the equations those operations obey: a prime field $\mathbb{F}_p$, an elliptic-curve group $E(\mathbb{F}_p)$, a quotient by a two-element group $X / C_2$, a substructural monoidal category of single-use resources. MoonBit has algebraic data types, `struct` products, `enum` coproducts and opaque wrapper types, so those structures stop being comments in a specification and become the load-bearing skeleton of the code. Every optimization plugs into that fixed frame, from $9 \times 29$-bit portable limb arithmetic, SafeGCD30 and Solinas folding to verified $4 \times 64$-bit native kernels, Montgomery reduction, GLV endomorphism splits and 24-worker dispatch. Speed changes the representation inside a module. The algebraic interfaces and the commuting laws between modules stay the same.

Silverfire's skeleton has five bones. Each has a live diagram in the [Category Studio](https://charleshoskinson.github.io/selune/silverfire-cat/), and [libs/crypto_ecdsa/algebraic_skeleton_test.mbt](libs/crypto_ecdsa/algebraic_skeleton_test.mbt) checks all five against the `secp256k1` and `P-256` library code on `native`, `wasm`, `wasm-gc` and `js`. For the second bone it exercises `ProjectivePointSecp256k1::add` and `ProjectivePointP256::add`, which the fast sign and verify paths do not call; separate order-13 subgroup suites exercise the shipped curve code directly over the real base fields.

The first bone separates the two prime fields. ECDSA works over the base field $\mathbb{F}_p$, where point coordinates live, and the scalar field $\mathbb{F}_n$, where private keys, nonces and the signature components $(r, s)$ live. Because $p \neq n$, lifting a residue modulo $p$ and reducing it modulo $n$ is a map of sets and never a group homomorphism. On the toy-field BigInt oracle curve $E(\mathbb{F}_{79})$ of order $67$ (a standalone reference oracle distinct from the order-13 subgroup tests over shipped code), adding $78 + 1$ in $\mathbb{F}_{79}$ gives $0$, which maps to $0$; mapping first gives $11 + 1 = 12$. Silverfire gives each field its own opaque type (`FpSecp256k1`, `FnSecp256k1`, `FpP256`, `FnP256`), so the one non-additive crossing $\operatorname{can}_p \bmod n$ appears at a single auditable boundary and the compiler rejects every accidental mix of coordinates and scalars. The `ecdsa-projective-rcb` diagram draws the failed square.

The second bone makes curve points an equalizer. The finite affine points are the subset of $\mathbb{F}_p \times \mathbb{F}_p$ on which the maps $(x, y) \mapsto y^2$ and $(x, y) \mapsto x^3 + ax + b$ agree:

$$E_{\mathrm{aff}}(\mathbb{F}_p) \hookrightarrow \mathbb{F}_p \times \mathbb{F}_p \rightrightarrows \mathbb{F}_p.$$

The full group adds the point at infinity, $E(\mathbb{F}_p) = E_{\mathrm{aff}}(\mathbb{F}_p) \cup \{\mathcal{O}\}$. The opaque constructors of `AffinePointSecp256k1` and `AffinePointP256` check the curve equation at runtime, so a consumer receives a point of $E_{\mathrm{aff}}(\mathbb{F}_p)$ and not an arbitrary pair of integers. Both curves have cofactor one, so every finite point on the curve lies in the prime-order group. Fast signing cannot afford an inversion at every addition, so execution moves into projective coordinates with the complete Renes–Costello–Batina (RCB) formulas. One commuting square states the design contract between the projective engine and the textbook group:

$$\pi \circ \mathrm{RCB\_add} = (+) \circ (\pi \times \pi),$$

where $\pi$ is projectivization onto $E(\mathbb{F}_p)$. Lean 4.35.0 proves the component laws of this projective RCB addition and doubling contract in `spec/ecdsa_algebra_proofs.lean` for the curves $a = 0$ and $a = -3$ over any field with $2 \neq 0$ and no two-torsion. That Lean file covers projective RCB addition and doubling and does not prove the Jacobian verification fast path, which is checked by order-13 subgroup tests over shipped code, differential tests and the Wycheproof corpora. Those RCB theorems prove projective closure excluding $(0, 0, 0)$, the identity and inverse laws, agreement with doubling and unconditional chord and tangent agreement without any circular output-$Z$ hypothesis. The same file instantiates primality, no two-torsion and complete RCB addition and doubling on the real `secp256k1` and `P-256` primes and curves with zero `sorry` and standard axioms only. The kernel-checked lemma `secp256k1_fe9_mul_no_u64_overflow` keeps the nine-limb column sums of the field kernels below $2^{64}$.

The third bone turns verification into products and coproducts. A product $A \times B$ carries projections $\pi_1, \pi_2$ and a unique mediating map $\langle f, g \rangle$. A coproduct $A + B$ carries injections $\iota_1, \iota_2$, and a map out of it needs a handler for each case. In MoonBit a `struct` is a product and an `enum` is a coproduct. A signature is a product of two nonzero scalars. Verification returns the coproduct `EcdsaVerifyOutcome`, which is `Valid` or `Invalid` with one of the five reasons of `EcdsaRejectReason`: `ZeroComponent`, `OutOfRangeComponent`, `HighSRejected`, `InfinityResult` and `VerifyEquationFailed`. Malformed input stays in a separate case. The profile result `ProfileVerifyResult` has a private typed outcome and no public constructor, so `Valid` with an error code cannot be built. A MoonBit `match` on these types must cover every variant, by name or through a catch-all. The `ecdsa-adt-universal` diagram draws the product, the coproduct and the equalizer with their universal properties.

The fourth bone treats malleability as a split quotient. If $(r, s)$ satisfies the verification equation, so does $(r, n - s)$, and the two-element group $C_2$ acts freely on valid signatures by swapping $s$ and $n - s$. Malleability bugs appear when one subsystem treats the raw pair as unique and another accepts its twin. Silverfire forms the quotient $Q = X / C_2$ with projection $q : X \twoheadrightarrow Q$ and chooses the section $j : Q \hookrightarrow X$ that picks $\min(s, n - s)$. The opaque types `LowSScalarSecp256k1` and `LowSScalarP256` hold the image of $j$, and the signed outputs `RawSignedSecp256k1`, `RawSignedP256` and `EcdsaSignedOutput` are read-only outside their package. The laws $q \circ j = \mathrm{id}_Q$ and $j \circ q = \mathrm{normalize\_low\_s}$ make low-$S$ canonicalization an invariant shared by Wycheproof, BIP-62 and Cardano CIP-49, drawn in `ecdsa-verify-lows`.

The fifth bone puts custody and side effects in a substructural monoidal category. Reusing one nonce $k$ across digests $z_1$ and $z_2$ gives away the private key at once:

$$d \equiv (s_2 z_1 - s_1 z_2) \cdot \bigl(r (s_1 - s_2)\bigr)^{-1} \pmod n.$$

Private keys and nonces travel on linear wires that have no copy map $\Delta$, and public transcripts stay freely copyable. Ordered effect rails serialize nonce reservation, native signing, self-verification against the stored public key, the custody journal write and release. String-diagram validation in `silverfire_cat` is a typed architecture check over hand-written pipeline graphs, not a security proof. The validator flags counterfactual diagrams that copy $k$ or drop a curve tag in `ecdsa-smc-custody`, while runtime custody enforcement and adversary interfaces rest on the custody signer, Quint models and the threat model in [docs/crypto-assurance/THREAT-MODEL-INTERFACES.md](docs/crypto-assurance/THREAT-MODEL-INTERFACES.md).

Algebra stops at a sharp line. Commuting squares, equalizers, quotient sections and linear wires guarantee structural and mathematical soundness. They do not prove the hardness assumptions (ECDLP, SHA-256 collision resistance, HMAC-SHA256 as a PRF), silence timing channels in the processor or guard process memory across `fork()`.

Silverfire pairs the skeleton with a layered verification stack, the evidence wall drawn in `ecdsa-assurance-lanes`. Lean 4 and `moon prove` discharge exact bitvector and modular identities. Jasmin `v2026.09.0` constant-time checks (`jasmin-ct --doit --sct` across all 30 x86-64 slices, `jasmin-checksafety` across all 4 field files / 26 slices + P-256 RCB sub-slices), CBMC `6.11.0` + Bitwuzla `0.11.0` bounded model checking over unmodified C11 sources (`14,289/14,289` properties), LLVM-IR relational proofs over the C model fixture checked by Z3 and cvc5, the 3-lane C11/ARM64 compiler/IR gates (`check_ct_asm.sh` and `verify_arm64_ct_asm.sh`, each with automated secret-branch negative controls), and live `objdump` disassembly on two architectures check the linked CT code while `JasminSf018` (linked relational binary check) stays open. Tribble runs continuous multi-runtime differential fuzzing, dual-host `dudect` measures real timing idle and under 16-worker load directly on the shipped native accelerator route, guard pages and `MADV_DONTFORK` protect native secrets inside the mlocked arena, and verify-only workers carry no secret state. The full essay is [docs/ALGEBRAIC-CRYPTO-SKELETON.md](docs/ALGEBRAIC-CRYPTO-SKELETON.md).

### Speed

See the [Jasmin build guide](docs/JASMIN-BUILD.md) for local checks, isolated assembly generation and strict cross-host receipts.

The first public production Jasmin ECDSA verifies `secp256k1` in **16.13 µs** and `P-256` in **29.09 µs** — faster than `libsecp256k1 v0.8.0` (`17.65 µs`) and OpenSSL `3.6.5` (`37.98 µs`) on both x86-64 and ARM64.

<p align="center">
  <picture>
    <source media="(prefers-color-scheme: dark)" srcset="docs/assets/silverfire-bench-hero-dark.svg">
    <source media="(prefers-color-scheme: light)" srcset="docs/assets/silverfire-bench-hero-light.svg">
    <img src="docs/assets/silverfire-bench-hero-dark.svg" alt="Silverfire ECDSA speedup ratios against libsecp256k1 v0.8.0 and OpenSSL 3.6.5 on x86-64 and ARM64: secp256k1 verify 1.09x / 1.03x, P-256 verify 1.31x / 1.13x, secp256k1 guarded sign 0.95x / 0.74x, P-256 guarded sign 0.94x / 0.68x." width="840">
  </picture>
</p>

| Workload | x86-64 Jasmin / ref (µs) | x86-64 Ratio | ARM64 hybrid / ref (µs) | ARM64 Ratio | Reference |
| --- | ---: | ---: | ---: | ---: | --- |
| `secp256k1` verify | **16.13** / 17.65 | **1.09×** | **18.09** / 18.60 | **1.03×** | `libsecp256k1 v0.8.0` |
| `P-256` verify | **29.09** / 37.98 | **1.31×** | **33.84** / 38.10 | **1.13×** | OpenSSL `3.6.5` |
| `secp256k1` guarded sign* | 12.99 / **12.40** | 0.95× | 19.24 / **14.19** | 0.74× | `libsecp256k1 v0.8.0` |
| `P-256` guarded sign | 15.73 / **14.81** | 0.94× | 21.54 / **14.72** | 0.68× | OpenSSL `3.6.5` |

Ratio = reference µs ÷ Silverfire µs. Above 1.00×, Silverfire is faster.

> 1. **Run.** Medians of 25 warmed sequential batch means, one fixed key and digest per row, on frozen `HEAD` `c4ebcfd` across a 24-core Intel Core Ultra 9 290HX Plus (x86-64) and a 20-core ARM64 host. Clang `23.1.3`, `libsecp256k1 v0.8.0` at its defaults (window 15, `1 MiB` verify table, `86 KiB` signing table), OpenSSL `3.6.5` through EVP. Silverfire uses a `192 KiB` verify table and a `22 KiB` signing comb.
> 2. **Verify.** All three check DER on every call. Silverfire also decompresses a 33-byte SEC 1 key on every call. `libsecp256k1` reuses one parsed key and a prepared context; OpenSSL imports the key before timing.
> 3. **Sign\*.** 32-byte digest in, SF-01 RFC 6979 nonces inside an `mlock`ed `768 B` workspace (`0` stack `alloca`). `libsecp256k1` runs with a randomized context; Silverfire's native comb runs without scalar blinding. Durable custody (`wal.v3` + immediate monotonic rollback anchor + `CRYPTO-Q4` stored-`Q` self-verify) is a separate measurement: `71.99` and `89.40 µs` on x86-64, `103.81` and `121.30 µs` on ARM64.
> 4. **Limits.** On the full Wycheproof suites, `libsecp256k1` (**3.18** / **3.22 ms** vs `4.66` / `5.08 ms`, `464/464`) and OpenSSL `3.6.5` (**7.64** / **7.69 ms** vs `9.47` / `10.99 ms`, `484/484`) finish first on both hosts (Silverfire leads on the valid-only suites: `secp256k1` **2.69** / **2.90 ms** vs `2.87` / `2.92 ms`; `P-256` **5.30** / **5.83 ms** vs `6.61` / `6.63 ms`). AWS-LC, BoringSSL, AVX-512 IFMA multi-buffer and GPU batch engines are outside this harness.

- **Jasmin `v2026.09.0`.** First public production Jasmin ECDSA engine for `secp256k1` and `P-256`. The x86-64 curve hot paths compile without LLVM (`30/30` DOIT+SCT, `26/26` field `jasmin-checksafety`). On the ARM64 hybrid C11 + stock ARMv8-A Jasmin leaf path, Clang 23 lowered branchless `neg_mask` into a secret-dependent branch; a value barrier and a fail-closed disassembly gate close it.
- **11-stage formal pipeline.** EARS → MARS `606/606` verified pins → adversarial Quint (`32/32` mutants killed + POSIX/FFI glue models) → Lean 4 `253` audited theorems → `moon prove` `48/48` → Jasmin DOIT/SCT → CBMC+Bitwuzla `14,289/14,289` → Tribble `2.79M` executions (`0` crashes) → dual-host `dudect` `4/4` (`bf99c7a7`, `max |t| = 4.284 < 4.5`) → `objdump` `0` leaks (`114` CT symbols / `31` zero-branch kernels) → permanent Warden negative-invariant gates. Ceiling: `L2`. `NonUpgradableEvidence` marks silicon DOITM/DIT (`JasminSf023`), unlinked Coq CT preservation (`JasminSf024`) and browser/OS wipe (`WasmSign030/047/048/049`) `upgradable = false`.
- **Zero-GC linear-memory Wasm signer.** `231,718 B` fixed 64-page (`4 MiB`) unshared linear memory (`crypto_wasm_signer.wasm`, `f487f959`), constant-time 384-bit blinded comb, complete RCB Alg 8/9, SafeGCD30, `4 MiB` wipe verified by readback (`OR = 0`, tail tamper `0x40`), worker-owned `WeakMap` provenance, and immutable COOP/COEP standby worker (`9555b74d`). Passes `6/6` real BrowserStack desktop and mobile devices (`90/90` outputs locally oracle-verified): `0.20–0.26 ms` on macOS Safari 27.0, `0.28–0.44 ms` on a real iPhone 16 Pro Max (iOS 27 Safari) and `0.39–0.52 ms` on a real Samsung Galaxy S24 (Android Chrome).

<details>
<summary>Methods and full benchmark data</summary>

All nine engines (`native`, `wasm-gc`, `wasm`, `js`, Bitcoin Core `libsecp256k1 0.8.0`, OpenSSL `3.6.5`, `libgcrypt 1.12.4`, Nettle `4.0`, and `node:crypto`) agree on cross-engine self-check checksum `1305428567` on both hosts and produce bit-identical Matt Corallo RFC 6979 low-S signatures. `silverfire_mt` keeps `nm -a` = `0` secret symbols in `selune_mcw`, `parity_all_w = true` across every worker count, and bit-identical cross-architecture `table_digest` `aa6136bdb71780b929b5fb09c986d51adabd2d8150a8aac9d8aa8329c570d974`.

#### Durable custody breakdown (`*_sign_ct_custody_durable`)

Adds `O(1)` authenticated binary `wal.v3` journaling, immediate durable external rollback anchor sync, and mandatory `CRYPTO-Q4` stored-`Q` post-sign self-verification. Neither `libsecp256k1` nor OpenSSL `3.6.5` includes a custody journal or stored-`Q` self-verification.

| Workload | Host | Guarded kernel (µs) | Custody + self-verify (µs) | Durable total (µs) | Throughput |
| --- | --- | ---: | ---: | ---: | ---: |
| `secp256k1` durable custody | x86-64 | 12.99 | 59.00 | **71.99** | 13,891/s |
| `secp256k1` durable custody | ARM64 | 19.24 | 84.57 | **103.81** | 9,633/s |
| `P-256` durable custody | x86-64 | 15.73 | 73.67 | **89.40** | 11,185/s |
| `P-256` durable custody | ARM64 | 21.54 | 99.76 | **121.30** | 8,244/s |

#### Multicore `silverfire_mt` scaling

| Workload and host | 1 worker (serial) | 4 workers | 16 workers | 24 workers | Speedup |
| --- | ---: | ---: | ---: | ---: | ---: |
| `secp256k1` CIP-49 exact (`3U`, 4,096 items), native, x86-64 | 63,367/s | 214,877/s | 449,467/s | **516,649/s** | 8.15× |
| `secp256k1` CIP-49 exact (`3U`, 4,096 items), native, ARM64 | 63,561/s | 205,963/s | **518,153/s** | — | 8.15× |
| `secp256k1` CIP-49 exact (`3U`, 1,000 items), native, x86-64 | 63,407/s | 196,232/s | 393,391/s | **385,802/s** | 6.08× |
| `secp256k1` CIP-49 exact (`3U`, 1,000 items), native, ARM64 | 63,471/s | 169,692/s | **340,599/s** | — | 5.36× |
| `P-256` DER exact (`5U`, 4,096 items), native, x86-64 | 27,538/s | 98,298/s | 234,929/s | **286,854/s** | 10.41× |
| `P-256` DER exact (`5U`, 4,096 items), native, ARM64 | 28,255/s | 88,796/s | **268,942/s** | — | 9.51× |
| `P-256` DER exact (`5U`, 1,000 items), native, x86-64 | 27,232/s | 93,887/s | 222,717/s | **208,029/s** | 7.63× |
| `P-256` DER exact (`5U`, 1,000 items), native, ARM64 | 28,209/s | 87,115/s | **215,100/s** | — | 7.62× |
| `BIP-340` Schnorr exact (`7U`, default, 8,192 grouped), native, x86-64 | 57,636/s | 208,649/s | 471,427/s | **553,812/s** | 9.60× |
| `BIP-340` Schnorr exact (`7U`, default, 8,192 grouped), native, ARM64 | 53,202/s | 168,037/s | **485,020/s** | — | 9.11× |
| `BIP-340` Schnorr exact (`7U`, default, 4,096 distinct), native, x86-64 | 51,240/s | 184,454/s | 355,493/s | **401,332/s** | 7.83× |
| `BIP-340` Schnorr exact (`7U`, default, 4,096 distinct), native, ARM64 | 47,022/s | 149,538/s | **327,182/s** | — | 6.95× |
| `BIP-340` Schnorr opt-in probabilistic 128-bit (`8U`, 8,192 grouped), native, x86-64 | 187,425/s | 621,783/s | 1,239,521/s | **1,671,495/s** | 8.91× |
| `BIP-340` Schnorr opt-in probabilistic 128-bit (`8U`, 8,192 grouped), native, ARM64 | 170,638/s | 498,509/s | **1,239,709/s** | — | 7.26× |
| `BIP-340` Schnorr opt-in probabilistic 128-bit (`8U`, 4,096 distinct), native, x86-64 | 89,871/s | 306,082/s | 674,127/s | **721,126/s** | 8.02× |
| `BIP-340` Schnorr opt-in probabilistic 128-bit (`8U`, 4,096 distinct), native, ARM64 | 82,316/s | 231,242/s | **645,445/s** | — | 7.84× |
| `secp256k1` DER (1,000 items), `wasm-gc`, ARM64 (no `SharedArrayBuffer`) | 10,982/s | 32,776/s | **99,372/s** | — | 9.05× |
| Cardano Conway 4,000-tx block, x86-64 (`21.11×` precheck) | 436 tx/s | 1,661 tx/s | 6,124 tx/s | **8,828 tx/s** | 20.24× |
| Cardano Conway 4,000-tx block, ARM64 (`11.31×` precheck) | 343 tx/s | 1,371 tx/s | **3,715 tx/s** | — | 10.82× |

#### Full dual-host 9-engine single-core telemetry (median µs/op)

| Operation | Host | native | `wasm-gc` | `wasm` | `js` | `libsecp256k1 0.8.0` | OpenSSL `3.6.5` | `libgcrypt 1.12.4` | Nettle `4.0` | `node:crypto` |
| --- | --- | ---: | ---: | ---: | ---: | ---: | ---: | ---: | ---: | ---: |
| `secp256k1` verify | x86-64 | **16.13** | 55.50 | 62.79 | 2,640.35 | 17.65 | 157.95 | 366.36 | — | 159.58 |
| `secp256k1` verify | ARM64 | **18.09** | 63.06 | 77.43 | 1,903.72 | 18.60 | 158.53 | 461.48 | — | 156.28 |
| `P-256` verify | x86-64 | **29.09** | 109.27 | 115.50 | 6,069.00 | — | 37.98 | 318.28 | 90.64 | 39.21 |
| `P-256` verify | ARM64 | **33.84** | 130.17 | 144.01 | 4,481.12 | — | 38.10 | 387.14 | 126.56 | 39.93 |
| `BIP-340` Schnorr verify | x86-64 | **16.58** | — | — | — | — | — | — | — | — |
| `BIP-340` Schnorr verify | ARM64 | **18.71** | — | — | — | — | — | — | — | — |
| `secp256k1` guarded sign* | x86-64 | 12.99 | — | — | — | **12.40** | 164.71 | 225.57 | — | 172.25 |
| `secp256k1` guarded sign* | ARM64 | 19.24 | — | — | — | **14.19** | 172.43 | 283.26 | — | 191.99 |
| `P-256` guarded sign | x86-64 | 15.73 | — | — | — | — | **14.81** | 196.86 | 26.27 | 15.10 |
| `P-256` guarded sign | ARM64 | 21.54 | — | — | — | — | **14.72** | 243.13 | 31.11 | 14.80 |
| `secp256k1` durable custody | x86-64 | 71.99 | — | — | — | — | — | — | — | — |
| `secp256k1` durable custody | ARM64 | 103.81 | — | — | — | — | — | — | — | — |
| `P-256` durable custody | x86-64 | 89.40 | — | — | — | — | — | — | — | — |
| `P-256` durable custody | ARM64 | 121.30 | — | — | — | — | — | — | — | — |
| SHA-256, 32 B | x86-64 | 0.04 | 0.12 | 0.13 | 0.15 | — | 0.04 | 0.04 | **0.03** | 0.42 |
| SHA-256, 32 B | ARM64 | 0.05 | 0.14 | 0.16 | 0.16 | — | 0.05 | **0.04** | **0.04** | 0.59 |
| SHA-256, 1 KiB | x86-64 | 0.24 | 2.11 | 2.15 | 2.58 | — | 0.24 | 0.23 | **0.22** | 0.62 |
| SHA-256, 1 KiB | ARM64 | 0.54 | 2.39 | 2.36 | 2.72 | — | 0.45 | 0.43 | **0.42** | 0.98 |
| HMAC-SHA256, 32 B | x86-64 | 0.11 | 0.48 | 0.52 | 0.59 | — | 0.23 | **0.08** | 0.11 | 0.97 |
| HMAC-SHA256, 32 B | ARM64 | 0.16 | 0.55 | 0.59 | 0.64 | — | 0.30 | **0.08** | 0.13 | 1.33 |

Signing in `libs/crypto_ecdsa` on `wasm-gc`, `wasm`, and `js` fails closed with `ForbiddenCapability`; browser signing uses the separate opt-in linear-memory Wasm stack below.

#### Wycheproof v1 valid and full suites (median ms/suite)

| Corpus | Host | Silverfire native | `wasm-gc` | `wasm` | `libsecp256k1 0.8.0` | OpenSSL `3.6.5` | `node:crypto` |
| --- | --- | ---: | ---: | ---: | ---: | ---: | ---: |
| `secp256k1` valid (`162/162`) | x86-64 | **2.69 ms** | 8.72 ms | 9.90 ms | 2.87 ms | 24.94 ms | 25.23 ms |
| `secp256k1` valid (`162/162`) | ARM64 | **2.90 ms** | 9.88 ms | 12.12 ms | 2.92 ms | 25.01 ms | 24.67 ms |
| `secp256k1` full (`464/464`) | x86-64 | 4.66 ms | 11.28 ms | 12.94 ms | **3.18 ms** | 27.97 ms (`462/464`) | 29.64 ms (`462/464`) |
| `secp256k1` full (`464/464`) | ARM64 | 5.08 ms | 12.72 ms | 15.86 ms | **3.22 ms** | 28.16 ms (`462/464`) | 29.14 ms (`462/464`) |
| `P-256` valid (`174/174`) | x86-64 | **5.30 ms** | 18.76 ms | 19.76 ms | — | 6.61 ms | 6.83 ms |
| `P-256` valid (`174/174`) | ARM64 | **5.83 ms** | 22.25 ms | 24.56 ms | — | 6.63 ms | 6.97 ms |
| `P-256` full (`484/484`) | x86-64 | 9.47 ms | 23.13 ms | 25.02 ms | — | **7.64 ms** | 8.78 ms |
| `P-256` full (`484/484`) | ARM64 | 10.99 ms | 27.40 ms | 31.01 ms | — | **7.69 ms** | 9.06 ms |

#### BrowserStack 6/6 real desktop and mobile Wasm signer matrix

`crypto_wasm_signer.wasm` (`231,718 B`, SHA-256 `f487f9590a2e9937`), immutable worker bundle (`9555b74d3dbec5e3`), `6/6 PASS`, `90/90` locally oracle-verified, COI `Y/Y`, `4 MiB` wipe `OR = 0` (tail `0x40`), `1` immutable worker fetch. Local Linux Chromium `159.0.8154.6`: Playwright E2E `6/6 PASS`, Node conformance `16/16 PASS`. Browser P-256 uses WebCrypto with Wasm framing; `WasmSign030/047/048/049` remain permanently open host boundaries (`upgradable = false`).

| Device | `BIP-340` p50 | `CIP-49` p50 | `P1363` / `DER` p50 | `P-256` p50 | 4 MiB Wipe p50 | Warm / Cold E2E (`CIP-49`; `BIP-340`) | OPFS WAL p50 |
| --- | ---: | ---: | ---: | ---: | ---: | ---: | ---: |
| macOS Safari 27.0 | 0.26 ms (`3,846/s`) | 0.24 ms (`4,167/s`) | 0.20 / 0.20 ms (`5,000/s`) | 0.22 ms | 6.46 ms | 15.7 / 19.4 ms; 15.3 / 19.6 ms | 27.4 ms |
| Real iPhone 16 Pro Max (iOS 27 Safari) | 0.44 ms (`2,273/s`) | 0.34 ms (`2,941/s`) | 0.28 / 0.28 ms (`3,571/s`) | 0.28 ms | 8.60 ms | 21.9 / 28.4 ms; 21.9 / 28.1 ms | 32.6 ms |
| Real Samsung Galaxy S24 (Android Chrome) | 0.52 ms (`1,942/s`) | 0.51 ms (`1,961/s`) | 0.47 / 0.39 ms (`2,564/s`) | 0.30 ms | 2.39 ms | 13.6 / 48.9 ms; 14.2 / 45.4 ms | 100.3 ms |
| Windows 11 Chrome 158 | 0.52 ms (`1,923/s`) | 0.56 ms (`1,802/s`) | 0.51 / 0.48 ms (`2,083/s`) | 0.36 ms | 0.58 ms | 13.0 / 44.8 ms; 12.5 / 66.9 ms | 83.1 ms |
| Windows 11 Edge 158 | 0.52 ms (`1,923/s`) | 0.57 ms (`1,754/s`) | 0.53 / 0.47 ms (`2,128/s`) | 0.37 ms | 0.59 ms | 10.8 / 31.0 ms; 13.2 / 34.6 ms | 55.8 ms |
| macOS Firefox 161 | 0.58 ms (`1,724/s`) | 0.80 ms (`1,250/s`) | 0.80 / 0.82 ms (`1,220/s`) | 0.76 ms | 0.18 ms | 9.5 / 16.6 ms; 9.2 / 17.0 ms | 18.7 ms |

#### Checked-in receipts and SHA-256 digests (`HEAD = c4ebcfd`)

| Receipt | SHA-256 |
| --- | --- |
| [`openspec/changes/selune-ecdsa/receipts/ecdsa-benchmarks-huginn.json`](openspec/changes/selune-ecdsa/receipts/ecdsa-benchmarks-huginn.json) | `c1b61acf3453c1b3026904ab0eed553cf511f3a31f0ba971966f56465322a442` |
| [`openspec/changes/selune-ecdsa/receipts/ecdsa-benchmarks.json`](openspec/changes/selune-ecdsa/receipts/ecdsa-benchmarks.json) | `6d5dc6ce21f252b4b6ed86509d59584f07902ebc85304ca4926d07a91a8f522c` |
| [`openspec/changes/selune-ecdsa/receipts/silverfire-mt-huginn-scaling.json`](openspec/changes/selune-ecdsa/receipts/silverfire-mt-huginn-scaling.json) | `d97fb2e2d0498881cd5ba649e014e3354e3b3af06fc6b6e8ef364256f0f2561a` |
| [`openspec/changes/selune-ecdsa/receipts/silverfire-mt-muninn-scaling.json`](openspec/changes/selune-ecdsa/receipts/silverfire-mt-muninn-scaling.json) | `645a140c619004b65423e51e6077f3ef744481d5fede6852a3943293252f1715` |
| [`openspec/changes/selune-ecdsa/receipts/silverfire-mt-web-scaling.json`](openspec/changes/selune-ecdsa/receipts/silverfire-mt-web-scaling.json) | `0f27be6a1a8bdae5cddbf6612405286b913430c5adc91e88fdcdebde9a28fc54` |
| [`bindings/wasm-signer/dist/playwright_e2e_receipt.json`](bindings/wasm-signer/dist/playwright_e2e_receipt.json) | `268fc6104288a781b9bc49a6b61e0037c8294b19f0100207bdbad2d37932b410` |
| [`openspec/changes/selune-wasm-signing/receipts/browserstack-wasm-signing-benchmarks.json`](openspec/changes/selune-wasm-signing/receipts/browserstack-wasm-signing-benchmarks.json) | `0070bc69d3ddbeffae9df8c505c17f9272ef69180112b2da035e22bac35b8b55` |
| [`openspec/changes/selune-ecdsa/receipts/ecdsa-native-ct-receipt.json`](openspec/changes/selune-ecdsa/receipts/ecdsa-native-ct-receipt.json) | `0d6489dd17c9d8e599622ece93d82df8d6563a782ce4cdec5dae4e319abaaa9e` |
| [`openspec/changes/selune-ecdsa/receipts/ecdsa-native-ct-saturated-receipt.json`](openspec/changes/selune-ecdsa/receipts/ecdsa-native-ct-saturated-receipt.json) | `06eaf8f6787d2ff17faf5c600c4019c74a273913dbd352e20da6c36961a199f8` |
| [`openspec/changes/selune-ecdsa/receipts/ecdsa-native-ct-huginn-receipt.json`](openspec/changes/selune-ecdsa/receipts/ecdsa-native-ct-huginn-receipt.json) | `0a2992560957dac747afc11ebd53eb6c77a7131eb5876ec74342739564f5dbfa` |
| [`openspec/changes/selune-ecdsa/receipts/ecdsa-native-ct-huginn-saturated-receipt.json`](openspec/changes/selune-ecdsa/receipts/ecdsa-native-ct-huginn-saturated-receipt.json) | `7b58805c4a81204cffc89f035e6962621f3076c811f65ac1bcd200f2494a9bf0` |

Binary pins: `selune_mcw` x86-64 `0c0cc2708a00c78c8cd7a501705baa6e2afff9ad0d4caf15ab159af827cdd75a`, `selune_mcw` ARM64 `b53d5e0504412b737fcde4c8bab54475fac8cc591252797c34874a0d12b398ac`, `crypto_wasm_signer.wasm` `f487f9590a2e9937022cd06f5ead7331c9a6128c829462abcf6236633d3bc1c4` (`231,718 B`), Wasm worker bundle `9555b74d3dbec5e3a5635f4d022e34280769c4cf70e12d47c00deb003dd3a093`.

</details>

### Constant time and custody

All RFC 6979 and BIP-340 nonce paths (`libs/crypto_ffi/csrc/mbcrypto.c`, `libs/crypto_field/secret_rfc6979.mbt`, `libs/crypto_wasm_signer/hedged_nonce.mbt`) enforce the **SF-01** constant-time schedule: supported curve orders (`secp256k1`, `P-256`) are validated in constant time against an allowlist (blocking arbitrary caller-supplied order oracles), candidate selection runs through non-inlined `mbcrypto_rfc6979_select_candidate_ct`, and rejection loops run a fixed public iteration schedule (`FIXED_EXTRA_ROUNDS=4`, `retry_idx + 5` rounds; fail-closed exhaustion `<= 2^-160` on P-256 and `<= 2^-638` on `secp256k1`). Warden guard `WD-CAG-006` checks all three files permanently, `libs/crypto_ffi/csrc/check_ct_asm.sh` verifies `-O2 -S` output from both `gcc` and `clang` plus LLVM-IR `br i1`, and `libs/crypto_jasmin/csrc/verify_arm64_ct_asm.sh` audits all four ARM64 field and point CT translation units across GCC `.s`, Clang `.s`, Clang LLVM-IR `.ll`, and C source with an automated secret-branch negative control.

The `dudect` harness compares fixed and random input classes with the Welch two-sample statistic $t$ across **28 shipped CT primitives** (`31` timed workloads including the actual shipped native accelerator route `sf_ecdsa_vault_sign_attempt_rfc6979_ct` -> `sfj_vault_sign_core_ct` -> `sfj_{k1,p256}_sign_core_ct_{arm,x86}` AND the accelerator-disabled production fallback route `sf_ecdsa_vault_sign_attempt_fallback_ct` -> `mbcrypto_vault_handle_derive_rfc6979_k` + pure-MoonBit CT `[k]G` + bound single-use `mbcrypto_vault_handle_sign_scalar_ct` executing pure C11 CT `sf_vault_scalar_mul_base_ct_sw` + deterministic wipe/free on both curves and on `p256_sf01_natural_reject`, the one-shot scalar signer `sf_ecdsa_vault_sign_s_rfc6979_ct`, a fixed-vs-fixed baseline, and two deliberately leaky controls). All **4 of 4 dual-host receipts** pass `./bin/selune check-ct-digest` (covering all **46** canonical CT-scope source files including `mbcrypto.c` and 12 `libs/crypto_jasmin/` CT sources & `.s`, `sha256:bf99c7a7…`) and earn verdict `Admitted` (`|t| < 4.5` on every shipped primitive, leaky controls caught above `|t| > 89`, `0` `objdump` leaks):

- **ARM64 idle (`ecdsa-native-ct-receipt.json`, `cntvct_el0`):** `max |t| = 3.194`, shipped accelerator `sf_ecdsa_vault_sign_attempt_rfc6979_ct` `[k1=1.127, p256=0.358, p256_sf01_natural_reject=0.208]`, accelerator-disabled fallback `sf_ecdsa_vault_sign_attempt_fallback_ct` `[k1=0.620, p256=0.676, p256_sf01_natural_reject=0.151]`, DRBG `p256_sf01_natural_reject` `|t| = 0.484`, leaky control `2,094.073`; `objdump` audits `114` CT symbols (`31` strict branchless, `26,333` instructions, `0` leaks, including `sfj_{k1,p256}_sign_core_ct_arm`, `mbcrypto_vault_handle_derive_rfc6979_k`, `mbcrypto_vault_handle_sign_scalar_ct`, and `sf_ecdsa_vault_sign_scalar_ct`).
- **ARM64 16-worker saturated (`ecdsa-native-ct-saturated-receipt.json`):** `max |t| = 4.284`, shipped accelerator `[k1=0.836, p256=0.655, p256_sf01_natural_reject=0.229]`, accelerator-disabled fallback `[k1=0.610, p256=0.859, p256_sf01_natural_reject=0.339]`, DRBG `p256_sf01_natural_reject` `|t| = 0.461`, leaky control `2,105.400`, while 16 live `selune_mcw` workers verify `29,760,512` signatures at `285,352/s` (`0` orphans, `0` `nm` secret hits, `0` parity failures).
- **x86-64 idle (`ecdsa-native-ct-huginn-receipt.json`, `rdtsc`):** `max |t| = 3.607`, shipped accelerator `[k1=0.488, p256=0.024, p256_sf01_natural_reject=2.074]`, accelerator-disabled fallback `[k1=0.373, p256=0.694, p256_sf01_natural_reject=0.787]`, DRBG `p256_sf01_natural_reject` `|t| = 0.364`, leaky control `1,515.663`; `objdump` audits `114` CT symbols (`31` strict branchless, `44,392` instructions, `0` leaks) directly on the timed CT binary including `sfj_{k1,p256}_sign_core_ct_x86`, `sfj_vault_sign_core_ct`, `sf_ecdsa_vault_sign_attempt_rfc6979_ct`, `mbcrypto_vault_handle_derive_rfc6979_k`, `mbcrypto_vault_handle_sign_scalar_ct`, `sf_ecdsa_vault_sign_scalar_ct`, and `mbcrypto_ct_modinv_u256`.
- **x86-64 16-worker saturated (`ecdsa-native-ct-huginn-saturated-receipt.json`, `rdtsc`):** `max |t| = 3.430`, shipped accelerator `[k1=0.154, p256=0.394, p256_sf01_natural_reject=0.094]`, accelerator-disabled fallback `[k1=0.380, p256=0.390, p256_sf01_natural_reject=2.042]`, DRBG `p256_sf01_natural_reject` `|t| = 0.630`, leaky control `1,141.909`, while 16 live `selune_mcw` workers verify `17,196,032` signatures at `338,998/s` (`0` orphans, `0` `nm` secret hits, `0` parity failures, identical source and binary digests).

Native constant-time requalification of the RC3-touched crypto sources is separate work; earlier receipts do not cover it.

Private keys, nonces, and DRBG/HMAC scratch (including the software SHA-256 message schedule `uint32_t sha_w[64]`, verified zero `alloca [64 x i32]` in Clang `-O2 -emit-llvm` IR for the guarded HMAC path) live strictly inside a guarded C11 arena (`mmap` with `PROT_NONE` guard pages on both sides, `MADV_DONTFORK`, `MADV_DONTDUMP`, `mlock`, zero thread-stack secret copies via the 768 B `sf_sign_workspace_t` packed within `60 KiB <= 64 KiB` `RLIMIT_MEMLOCK`, permanent slot quarantine on wipe-verify failure, and zeroization with `explicit_bzero` + volatile read-back that survives `-O3`). The vault type `GuardedSecretVault` has private fields and one public constructor, `open_native_strict()`, and the stored key record holds only an opaque vault handle and the public key. RFC 6979 nonce derivation and `4×64` SafeGCD62 modular inversion run inside the vault; native fixed-base L1 `w=6` Booth combs use complete constant-time linear table scans without runtime scalar blinding (128-bit scalar blinding and projective randomization remain scoped to the browser 384-bit Wasm comb). The journal sink `DurableJournalSink` is a sealed trait backed by an `O(1)` authenticated binary `wal.v3` journal (`fdatasync` + HMAC-SHA256 framing + persistent `flock` + immediate durable external rollback anchor commit on every WAL transition + verified rollback truncation/sync fencing), so an in-memory journal returns `ForbiddenCapability` and no durable signature leaves without a persisted record, synced external anchor, and mandatory `CRYPTO-Q4` stored-`Q` self-verification. On Linux ARMv8-A, `sfj_vault_ct_available()` gates on `HWCAP_DIT` and the C11 secret bridge brackets kernel execution with `sfj_arm_dit_enter()`/`leave()` using live `PSTATE.DIT` bit-24 readback while the idle host process starts at `PSTATE.DIT=0`; hardware timing guarantees (`A4`: ARM `PSTATE.DIT` and x86 `DOITM`) remain a permanently open `NonUpgradableEvidence` trust boundary (`JasminSf023`). Because no compiler guarantees zeroization of a managed heap, signing in `libs/crypto_ecdsa` on `wasm`, `wasm-gc` and `js` fails closed with `ForbiddenCapability`.

### Local browser and linear-memory Wasm signing

Browser signing uses a separate, opt-in linear-memory Wasm stack rather than relaxing `libs/crypto_ecdsa` on managed targets. Native custody through `GuardedSecretVault::open_native_strict()` remains the hardware-guarded baseline, and existing `wasm-gc` and `js` packages stay verification-only. For local browser custody without a signing server, Selûne ships [libs/crypto_wasm_signer/](libs/crypto_wasm_signer/), [bindings/wasm-signer/](bindings/wasm-signer/) and [openspec/changes/selune-wasm-signing/](openspec/changes/selune-wasm-signing/). The MoonBit signer compiles via `--target wasm` into a fixed 64-page (`4,194,304` B) unshared linear-memory module (`crypto_wasm_signer.wasm`, `231,718` B, SHA-256 `f487f9590a2e9937`, `inspect_wasm_artifact` `0` violations), while compile-fail fixtures block `wasm-gc` and `js` from importing `WasmSignerEngine`.

P-256 keys are generated inside a dedicated worker as non-extractable WebCrypto handles, stored in IndexedDB and activated only after a fresh worker reopens and verifies the public identity. `secp256k1` keys (ECDSA DER, P1363, CIP-49 and BIP-340 Schnorr) live in authenticated AES-256-GCM envelopes unlocked through verified WebAuthn PRF assertions or explicitly opted-in RFC 9106 Argon2id (64 MiB) or PBKDF2-SHA-256 recovery.

Each approved attempt uses a zero-secret standby worker that verifies the pinned SHA-256 digest and compiles the `WebAssembly.Module` locally from pinned bytes (rejecting caller-supplied external modules) inside an immutable hashed worker bundle (`9555b74d3dbec5e3`, `Cache-Control: public, max-age=31536000, immutable`, top-level HTML `no-store`) under an exclusive Web Lock and an authenticated dual-slot A/B OPFS write-ahead log (`wal_slot_a.bin` and `wal_slot_b.bin`) with synchronous `FileSystemSyncAccessHandle.flush()`. Arithmetic runs with a constant-time 384-bit `6×64` signed comb with 128-bit scalar blinding, complete RCB Alg 8/9 homogeneous projective coordinate randomization, SafeGCD30 (`20×30 = 600` steps, `0` divisions), multiplicative inversion blinding, zero-capable additive key shares and hedged RFC 6979 / BIP-340 nonces (`libs/crypto_wasm_signer/hedged_nonce.mbt`). After verifying the candidate against the stored public key, the worker executes `memory.fill` over the 8 KiB secret arena and an unrolled `BigUint64Array` OR-reduction zero readback over all 4 MiB of linear memory, flushes the terminal log record and terminates before release. Lean 4.35.0 proves the four blinding laws over fields and prime-order `ZMod n` (`WasmSigningAlgebra`, 28 audited theorems in `spec/wasm_signing_algebra_proofs.lean`), dual-prelude `moon prove` discharges `16/16` kernel contracts in `libs/crypto_wasm_signer/prove_kernels/`, and `models/quint/wasm_signing_custody.qnt` kills `8/8` live mutants.

**Browser and real mobile hardware matrix (BrowserStack 6/6 PASS, `90/90` locally oracle-verified):** every desktop and real phone target below passed `StrictTopLevelSigner` (document/worker `crossOriginIsolated` `Y/Y`), `15/15` local Node OpenSSL + BIP-340 signature checks (`90/90` total), non-extractable WebCrypto P-256 + IndexedDB fresh-worker reload, synchronous OPFS `flush()`, exactly `1` immutable hashed worker fetch (`200:10, 304:0`) across 40+ worker spawns, and 4 MiB wipe `OR == 0` plus single-byte tail tamper detection (`0x40` at byte `4,194,303`). Receipt: [openspec/changes/selune-wasm-signing/receipts/browserstack-wasm-signing-benchmarks.json](openspec/changes/selune-wasm-signing/receipts/browserstack-wasm-signing-benchmarks.json).

| Device | `BIP-340` p50 (sigs/s) | `CIP-49` p50 (sigs/s) | `P1363` / `DER` p50 | `P-256` p50 | 4 MiB Wipe p50 (`OR=0`) | One-Shot E2E Warm / Cold (`CIP-49`; `BIP-340` Warm) | OPFS A/B WAL `P-256` p50 |
|---|---:|---:|---:|---:|---:|---:|---:|
| macOS Safari 27.0 | **0.26 ms** (`3,846/s`) | **0.24 ms** (`4,167/s`) | **0.20** / **0.20 ms** (`5,000/s`) | 0.22 ms | 6.46 ms | **15.7** / 19.4 ms; **15.3 ms** | **27.4 ms** |
| Real iPhone 16 Pro Max (iOS 27 Safari) | **0.44 ms** (`2,273/s`) | **0.34 ms** (`2,941/s`) | **0.28** / **0.28 ms** (`3,571/s`) | 0.28 ms | 8.60 ms | **21.9** / 28.4 ms; **21.9 ms** | **32.6 ms** |
| Real Samsung Galaxy S24 (Android Chrome) | **0.52 ms** (`1,942/s`) | **0.51 ms** (`1,961/s`) | **0.47** / **0.39 ms** (`2,564/s`) | 0.30 ms | 2.39 ms | **13.6** / 48.9 ms; **14.2 ms** | 100.3 ms |
| Windows 11 Chrome 158 | **0.52 ms** (`1,923/s`) | **0.56 ms** (`1,802/s`) | **0.51** / **0.48 ms** (`2,083/s`) | 0.36 ms | 0.58 ms | **13.0** / 44.8 ms; **12.5 ms** | 83.1 ms |
| Windows 11 Edge 158 | **0.52 ms** (`1,923/s`) | **0.57 ms** (`1,754/s`) | **0.53** / **0.47 ms** (`2,128/s`) | 0.37 ms | 0.59 ms | **10.8** / 31.0 ms; **13.2 ms** | 55.8 ms |
| macOS Firefox 161 | 0.58 ms (`1,724/s`) | 0.80 ms (`1,250/s`) | 0.80 / 0.82 ms (`1,220/s`) | 0.76 ms | 0.18 ms | **9.5** / 16.6 ms; **9.2 ms** | **18.7 ms** |

WebKit operational notes: macOS Safari 27.0 and iOS 27 Safari do not expose `window.originAgentCluster`, yet both satisfy `StrictTopLevelSigner` (`crossOriginIsolated === true`), 1-fetch immutable worker caching, WebCrypto P-256 IDB reload, and synchronous OPFS `flush()`. WebKit JSC runs the 4 MiB `BigUint64Array` wipe check in `6.46–8.60 ms` (versus `0.18–2.39 ms` on V8/Gecko due to BigInt boxing) and requires CA-trusted HTTPS for `isSecureContext`.

Four browser trust boundaries remain permanently open and non-upgradable in `openspec/changes/selune-wasm-signing/obligations.mars` (`NonUpgradableEvidence`, `upgradable = false`):

- **Browser, OS, authenticator, RNG and asset integrity (`WasmSign030`):** algebraic proofs and artifact inspection do not prove the host OS, browser binary, WebCrypto implementation, authenticator hardware, entropy source or served assets.
- **Process placement and browser timing (`WasmSign047`, `WasmSign051`):** live document and worker `crossOriginIsolated` probes gate isolated signer modes, but browser checks do not prove OS process isolation or exclude speculative leakage. Scoped Wasm timing telemetry in `bindings/wasm-signer/dist/scoped_timing_receipt.json` (leaky control $|t| = 15.4933$, Wasm target $|t| = 1.017$) records `promotesToConstantTimeProof = false` and never equates browser signing to native `GuardedSecretVault` constant-time guarantees.
- **Erasure outside observed memory (`WasmSign048`):** all-zero readback constrains observed linear memory and owned buffers; browser engine copies, JIT spills, discarded pages, swap and dumps remain outside that claim.
- **Whole-store rollback freshness (`WasmSign049`):** dual-slot A/B records detect torn writes, corrupt MACs and equal-generation divergence, but restoring an older snapshot of the whole origin store restores older valid slots and MAC keys together.

### Safe multicore

MoonBit's reference-counted heap is not atomic, so Silverfire never shares it between threads. Native verification starts verify-only workers (`selune_mcw`) with `posix_spawn` and `exec` and talks to them over `AF_UNIX` sockets with the 32-byte `SFMT-v1` frame, dispatching chunked Montgomery batch inversion for `secp256k1` and `P-256` ECDSA (`chunk=64`), exact per-index verification by default for `BIP-340` Schnorr (`Bip340SchnorrVerify`, wire tag `7U`, unconditional serial equivalence), and an explicitly opt-in probabilistic 128-bit batch `BIP-340` API (`Bip340SchnorrBatchProbabilistic`, wire tag `8U`, `chunk=128`, fresh 128-bit nonzero OS CSPRNG weights with `<= 2^-128` false-accept error bound per chunk and automatic exact serial fallback on any invalid chunk or unavailable entropy). The symbol table from `nm -a` confirms `0` signing, nonce, vault, comb or secret symbols in `selune_mcw.exe` on both ARM64 and x86-64, and the library pins the worker's SHA-256 before spawning a pool. In the browser and in Node.js, `wasm-gc` workers receive transferred buffers and need no COOP or COEP headers. Every batch merges in canonical slot order, so the receipt digest and the first error slot are identical for any worker count and any schedule.

### Five language bindings

The shared library `libsilverfire.so.1` exports 18 symbols under the version node `SILVERFIRE_1.0` and links only the C library and the loader, so a caller's process carries no MoonBit runtime. No binding runs on a struct-layout mismatch. Its C11 tests run 7,312 assertions under the standard build and under ASan, UBSan and LSan, and 7,349 under TSan. The header-only C++20 binding wraps the context and the pool in move-only RAII types. Rust gets a `#![no_std]` crate. A safe `silverfire` crate sits on top of the raw `silverfire-sys` bindings. The TypeScript package `@silverfire/crypto` wraps the `wasm-gc` engine with no dependencies and no custody-signing capability. The Haskell package `silverfire-cardano` gives `ccall safe` bindings under `+RTS -N` with the Plutus V3 CIP-49 three-way outcome.
```c
sf_abi_layout_info_t layout = sf_abi_layout_local();
assert(sf_abi_layout_check(&layout) == SF_OK);
sf_context_t *ctx = NULL;
sf_context_open(&cfg, &ctx);
sf_verify_outcome_t outcome = SF_VERIFY_INVALID_SIGNATURE;
sf_ecdsa_verify_cip49(ctx, pk33, msg32, sig64, &outcome);
sf_context_close(ctx);
```

The C header is [ffi/c/include/silverfire.h](ffi/c/include/silverfire.h), and the bindings are in [bindings/](bindings/).

### Assurance

Every Silverfire claim carries one kind of evidence, and the evidence lattice never upgrades it. Lean 4.35.0 checks 215 declarations selected by `ProofAudit.lean` (145 Silverfire declarations independently audited in `spec/EcdsaProofAudit.lean`: 73 in `EcdsaAlgebra`, 44 in `SilverfireFieldBV`, and 28 in `WasmSigningAlgebra`) plus **38 audited theorems in `spec/JasminSilverfireProofAudit.lean`**, all with zero `sorry` and only the standard axioms `propext`, `Classical.choice` and `Quot.sound` (no native `bv_decide` trust axiom in positive proofs). Dual-prelude `moon prove` discharges **48 goals** in `proofs/crypto`, 15 in-place production kernel goals in `libs/crypto_proof_kernels`, 16 linear-memory Wasm signer kernel goals in `libs/crypto_wasm_signer/prove_kernels`, and 14 Conway kernel goals under both the default and machine-integer preludes. Bounded Quint checks kill all `32/32` live single-fault mutants (`16` ECDSA custody, `8` multicore, `8` browser custody) at level `L1`, and two adversarial POSIX/FFI glue models — [spec/CustodyWalAnchor.qnt](spec/CustodyWalAnchor.qnt) (5/5 tests; refutes lagging-anchor rollback and unverified partial-write truncation) and [spec/VaultSplitFfiProtocol.qnt](spec/VaultSplitFfiProtocol.qnt) (4/4 tests; refutes unbound-nonce split FFI key extraction in 2–3 steps) — verify `2,000`-trace positive safety invariants with `0` violations.

**Jasmin `v2026.09.0` verified assembly and dual-architecture `L2` boundaries:** [libs/crypto_jasmin/](libs/crypto_jasmin/), the persistent knowledge base and ontology in [docs/jasmin-crypto/](docs/jasmin-crypto/) (`6` primary-source dossiers, `109`-node typed ontology, `36`-node graph), and [openspec/changes/selune-jasmin-silverfire/](openspec/changes/selune-jasmin-silverfire/) (`35` EARS requirements `JASMIN-SF-001` to `JASMIN-SF-035`) specify and verify the native `4×64` kernels. `8/9` generated `.s` files cross-compile bit-identically across hosts, with `1/9` explicit host-pinned public exception (`p256_point_pub.s`: `356e5a0f…` x86-64 vs `e5f48125…` aarch64, recorded openly in `JasminSf002`), `libs/crypto_jasmin/gen/JASMIN-MANIFEST.json` pins `9` assembly targets + `31` C11 sources + `4` tables (`44` SHA-256 entries), and `nm-check` / `check-elf` confirm `0` secret symbols in verify-only objects and non-executable `GNU_STACK RW`. Each target keeps its exact `L2` boundary:

- **Linux x86-64 (`L2`):** stock Jasmin `v2026.09.0` ADX/BMI2 (`MULX`/`ADCX`/`ADOX`) field and point kernels with `-stack-zero loopSCT`, `jasmin-ct --arch=x86-64 --doit --sct` across all 30/30 slices, and `jasmin-checksafety` across all 4 field files (26/26 R3+R4 slices) + P-256 RCB sub-slices (full point loops verified by DOIT + SCT + CBMC/Bitwuzla `11,753/11,753` + differential parity), capped at `L2` until a kernel-checked functional proof binds the exact `code_pin`.
- **Linux ARMv8-A (two distinct `L2` bases):** single-TU C11 `__uint128_t` `4×64` (`MUL`/`UMULH`, `-mgeneral-regs-only`, readback-verified runtime `PSTATE.DIT`, CBMC + Bitwuzla `11,753/11,753`, 3-lane `check_ct_asm.sh` and `verify_arm64_ct_asm.sh` with automated secret-branch negative controls, `objdump`, `dudect`) paired with stock ARMv8-A Jasmin `v2026.09.0` verified leaves (`jasmin-ct --arch=armv8a --doit`, `-stack-zero loop`, covering stock `v2026.09.0`'s 43 scalar integer mnemonics with no `UMULH`, `SBCS`, `SLH`, or `jasmin-checksafety`). Linked relational binary check `JasminSf018` remains open.
- **Permanently open Jasmin boundaries (`NonUpgradableEvidence`, `upgradable = false`):** `JasminSf023` (`A4` hardware DOIT/DIT timing guarantee) and `JasminSf024` (unlinked Coq constant-time preservation in `v2026.09.0`).

**CBMC `6.11.0` + Bitwuzla `0.11.0` bounded model checking (`./bin/selune formal cbmc`):** [tools/cbmc/](tools/cbmc/) `#include`s unmodified production C11 TCB sources (`mbcrypto.c`, `silverfire_client.c`, `sfmt_pool.c`) with `--unwinding-assertions`, proving **`2,536/2,536` properties** (`mbcrypto_sf01` `1,170`, `mbcrypto_arena` `641`, `sfmt_pool` `725`; `0` unwinding failures) and refuting its 1-bit negative control mutant (`exit 10`). Separately, `libs/crypto_jasmin/csrc/cbmc_harness_*` proves **`11,753/11,753` ARMv8-A field and point properties** (`2,540` `secp256k1` field, `2,836` `P-256` field, `5,602` `secp256k1` point, `775` `P-256` point via `cbmc --bitwuzla`; **`14,289/14,289`** total).

**Tribble continuous multi-runtime fuzzing (`./bin/selune tribble`):** [tools/tribble/](tools/tribble/) exercises `5/5` targets (`c_mbcrypto_stateful`, `c_mbcrypto_rfc6979`, `c_sfmt_wire` under `libFuzzer` + ASan/UBSan + OpenSSL differential oracles; `mbt_crypto_codec` pure-MoonBit bijection oracle; `wasm_signer_abi` pinned production `.wasm` ABI), `llvm-cov` coverage, `3/3` fail-closed negative controls (`NC-1` SF-01 order regression, `NC-2` lenient DER malleability, `NC-3` omitted Wasm wipe), and **`2,797,493` campaign executions with `0` crashes**.

[libs/formal_bridge](libs/formal_bridge/) ties bridge proofs to their fixtures and live production sources. Its checked-in `release-manifest.json` pins the SHA-256 of all 25 fixture targets (14 positive obligations, 6 negative controls and 5 external probes), the exact theorem types of the 4 positive Lean obligations, and `production_sources` SHA-256 digests for `fe9.mbt`, `mont.mbt`, `verify.mbt`, `sign.mbt` and `mbcrypto.c`. `./bin/selune formal verify --manifest ... --replay` replays all 20 obligations (`14/14` positive, `6/6` negative refuted, `16/16` unit/replay tests pass). LLVM-IR relational proofs (Z3 and cvc5) cover the C model fixture `silverfire_ct_kernels.c` at level `L2`; Lean kernel proofs reach `L3`.

**MARS ledgers and repository graphs:** At `28fdeb4c`, 34 `.mars` files are tracked (21 start with `mars 1.0` and 13 start with `mars 1.1`). Recorded for `v0.7.0` on `2026-12-11`: the 30 tracked `.mars` ledgers at that tag held 1,655 obligation rows, and 29 passed `./bin/selune mars check <ledger> --fresh` with `0` diagnostics and `0` stale sources (1,542 rows). One ledger failed: `openspec/changes/jenevelle-v5/obligations_v5.mars` (113 rows) reported `MARS-E057` errors because its live `moon prove` runs returned `failed` and `timeout`, and a repeat with `timeout 30` exited 124 (see [docs/SELUNE-V070-RELEASE-NOTES.md](docs/SELUNE-V070-RELEASE-NOTES.md)). No full passing ledger total was claimed for `v0.7.0`. The older `606/606` `code_pin` count was a `v0.3.1`-era total for seven active ledgers; a full pin recount needs `./bin/selune mars audit <ledger> --fresh` on every ledger and is not claimed here. The 36 cryptographic hard gates (`CAG-01` to `CAG-36`, including hardened `CAG-17`/`19`/`20` and permanent Warden guards `WD-CAG-006`, `WD-API-001`, `WD-ERR-001`, and `WD-ARENA-001`) live in [docs/crypto-assurance/](docs/crypto-assurance/); recorded on the `v0.3.1` release baseline, `./bin/selune warden gate` passed with `0` CRITICAL, `0` HIGH, `36/36` CAG gates, `31/31` receipts, and `4/4` mirrors. Native constant-time requalification of the RC3-touched crypto sources is separate work; earlier receipts do not cover it. The repository structural graph report ([graphify-out/GRAPH_REPORT.md](graphify-out/GRAPH_REPORT.md), refreshed from `d742cbd9` on `2026-12-23` using Graphify plus the MoonBit and formal source extractors; check the report for current node, edge, and partial-extraction notes) and the unified `v0.4.0` typed platform ontology ([docs/architecture/selune-ontology.json](docs/architecture/selune-ontology.json), `255` nodes / `759` edges across 10 architectural planes) anchor cross-layer impact queries and architecture audits. Each release closes under the `bounded-audit` protocol in [docs/audit-governance/](docs/audit-governance/), where no review can waive a failing machine gate.

## The Cardano Conway ledger

Selûne rebuilds the Conway-era Cardano ledger in MoonBit from the pinned upstream rules. The library `libs/cardano_ledger` implements the transition rules from `UTXO` to `BBODY` and CIP-1694 governance from `GOV` to `EPOCH`.

The ledger builds on Silverfire. Its `crypto_ecdsa` package provides the CIP-49 builtin, and `crypto_codec` and `crypto_core` provide encodings and widened arithmetic. The `crypto_execution` package runs the parallel schedules, `crypto_store` commits each state root, and `crypto_vm` meters the script hook. [Cardano Conway workflow](docs/CARDANO-CONWAY-WORKFLOW.md) walks through every gate.

The pin gate copies the Conway rule and `Imp` test modules from `IntersectMBO/cardano-ledger` at commit `1aafd91c`, with their `LICENSE` and `NOTICE`. The digest list `examples/oracles/cardano-ledger/MANIFEST.sha256` fixes each file by digest, so a change upstream shows up as a failed check here. Consensus, full UPLC evaluation, Byron replay and wallets stay outside the build.

The ledger follows the composition order in `Ledger.hs`. A valid transaction runs `CERTS` and then `GOV`. The `UTXOW` rule receives the certificate state from before `CERTS`, so a refund returns the deposit stored at registration rather than the current parameter. A `Phase2Invalid` transaction settles collateral only and places the return output at `TxIx = outputs.length()`.

The CIP-49 hook keeps the Plutus split between error and false. A malformed key aborts the script. A high-S signature returns false, and the script can branch on it.

Each claim has one lane of evidence. The `moon prove` checker discharges the checked arithmetic kernels for value conservation, fees, collateral and rational thresholds. It runs under both the default and the machine-integer preludes, and `mars1 verify-proof-receipt` accepts both receipts.

A bounded Quint model of governance and Phase-2 staging holds its invariants, reaches its witness states, and catches every mutant that breaks one rule. Lean 4 proves Ada conservation, exact ratification thresholds, delaying-action isolation and reference-input preservation. The audit file `ProofAudit.lean` checks at build time that each theorem uses the standard axioms only. The MARS ledger binds every clause to its rows with no diagnostics. The hand-ported `Imp` scenarios replay on `native`, `wasm`, `wasm-gc` and `js`.

Five execution schedules, from `Serial` to `SpeculativeWithFaults`, reach the same state root. The canonical four-epoch trace ends at the same root on all four targets. On a 4,000-transaction block the ledger runs at 8,828 transactions per second on 24 x86-64 workers and 3,715 on 16 ARM64 workers, and both machines reach the same final root and the same four-epoch root.

The [Cardano lab](https://charleshoskinson.github.io/selune/cardano-lab/) runs the compiled ledger in the browser. It applies the UTxO, collateral and CIP-49 scenarios and checks conservation and the three-body ratification tally. It also replays the four-epoch trace and draws the ledger as string diagrams that `silverfire_cat` checks.

Selûne `v0.3.1` ships the pure-MoonBit Cardano UPLC CEK machine ([libs/cardano_cek/](libs/cardano_cek/)), BIP-340 Schnorr signing and verification ([libs/crypto_ecdsa/schnorr.mbt](libs/crypto_ecdsa/schnorr.mbt)), and `secp256k1` `ecrecover` ([libs/crypto_ecdsa/ecrecover.mbt](libs/crypto_ecdsa/ecrecover.mbt)), wired into `libs/cardano_ledger/utxo.mbt`. [docs/CARDANO-LEDGER-V040-REQUIREMENTS.md](docs/CARDANO-LEDGER-V040-REQUIREMENTS.md) sets the course for a fully conformant ledger in 60 EARS requirements, `CL-REQ-001` to `CL-REQ-060`, across six milestones `M1` to `M6` covering Babbage, Conway and Dijkstra encodings and transitions and replay against a live Cardano node. BLS12-381 pairings for CIP-381 with multi-scalar multiplication for CIP-133, BLAKE2b and Keccak-256, the Praos ECVRF, and Sum6 and Sum7 key-evolving signatures are roadmap items, coming soon.

## Why algebra helps assurance and how the other parts come together

Suppose an agent edits `libs/crypto_ecdsa/verify.mbt` after a proof run, and the old receipt still reports a pass. Which part of Selûne notices that the receipt no longer describes the code? The MARS ledger does. The implementation row in this example pins its source with `code_pin`, which records the SHA-256 of the file bytes and the symbol that the row covers. After the edit the digest no longer matches, and `mars check --fresh` reports the row as stale.

Types rule out some bad states before any proof runs. A MoonBit `match` must cover every variant of a sum type, by name or through a catch-all, or the compiler rejects it. The core verification functions return `EcdsaVerifyOutcome`, which is `Valid` or `Invalid` with one of the five reasons of `EcdsaRejectReason`. The profile result `ProfileVerifyResult` keeps its typed outcome private, so no caller can build a valid result that carries an error code. The Conway rule `apply_utxo` returns a `Result`: the next `UTxOState` with its events, or a `ConwayUtxoPredFailure` that names the broken rule.

An opaque type keeps its representation private. The field types `Fe9Secp256k1` and `Fe9P256` each hold nine private limbs. The checked constructor `fe9_secp_from_raw_limbs` returns `None` unless it receives exactly nine limbs of at most `0x1FFF_FFFF` each. It then reduces the value into the field, with limbs 0 to 7 below $2^{29}$ and limb 8 below $2^{24}$. The two curves have distinct field types, so an expression that mixes their elements does not compile. The low-$S$ types `LowSScalarSecp256k1` and `LowSScalarP256` hold only canonical scalars, and the raw signatures `RawSignedSecp256k1` and `RawSignedP256` keep their fields private.

Secret material has its own types. The secret scalars `SecretScalarSecp256k1` and `SecretScalarP256` expose constant-time operations such as `ct_inv`, `ct_mul_mod_n` and `ct_add_mod_n`. A nonce lease of type `NonceLeaseSecp256k1` or `NonceLeaseP256` marks itself consumed on first use. The vault type `GuardedSecretVault` has one public constructor, `open_native_strict()`. On the native target it opens a guarded C11 arena, and on the managed targets it returns an error.

The category engine `silverfire_cat` draws these structures as diagrams whose labels name the production types; its string-diagram validation acts as a typed architecture check, not a security proof. The affine diagram labels the finite points $E_{\mathrm{aff}}(\mathbb{F}_p)$ and types that object as `AffinePointSecp256k1` or `AffinePointP256`. The RCB square draws `RCB Alg 7/4 add` on the projective domain $\mathcal{C}^{\times}$ and maps it into $E(\mathbb{F}_p)$ for fields of characteristic not 2 with no two-torsion, matching the cofactor-one curves with $a = 0$ or $a = -3$. The assurance diagram has five primary evidence lanes, with separate rows for the assumptions and for unsupported claims. The custody diagram carries keys and nonces on linear wires. Its validator flags the counterfactual diagram `Insert illegal Delta on EphemeralK` that copies a nonce.

The assumption rows of that diagram name what no check in the repository raises, and [docs/ECDSA-MODELING-WORKFLOW.md](docs/ECDSA-MODELING-WORKFLOW.md) states them in full. A1 is the hardness of ECDLP, and A2 is the collision resistance of SHA-256. A2b models SHA-256 as a random oracle where a proof needs preimage behavior. A3 treats HMAC-SHA-256 as a pseudorandom function for RFC 6979 nonces.

A4 assumes data-independent timing where the processor advertises and enables it, through `PSTATE.DIT` on ARM64 or DOITM on x86-64. Transient, speculative and physical channels stay outside A4. A5 limits self-verification to single faults, so it does not catch a valid signature made with a forced constant or repeated nonce.

Types leave the equations and the bounds open. Lean 4.35.0 checks 145 Silverfire cryptographic declarations (independently audited in `spec/EcdsaProofAudit.lean`) among the 215 declarations audited by `ProofAudit.lean`—73 in `EcdsaAlgebra`, 44 in `SilverfireFieldBV` and 28 in `WasmSigningAlgebra`—plus 38 audited theorems in `spec/JasminSilverfireProofAudit.lean`, with zero `sorry` and standard axioms only. In `spec/ecdsa_algebra_proofs.lean`, `rcb_a0_complete_add` and `rcb_am3_complete_add` prove unconditional RCB completeness excluding $(0, 0, 0)$ over any field with $2 \neq 0$ and `NoTwoTorsion`, and kernel theorems instantiate the real `secp256k1` and `P-256` primes and curves. The natural-number lemma `secp256k1_fe9_mul_no_u64_overflow` proves that one nine-term schoolbook column sum with limbs below $2^{30}$ stays below $2^{64}$. For the ledger, `conway_global_ada_conserved_valid` proves Ada conservation when flows balance and UTxO inputs, withdrawals and refunds do not exceed their balances. The lemma `ratify_threshold_exact_rat` proves the ratification threshold exact when both denominators are positive.

The manifest lane `lean_bv_decide` is a native label only. The native `bv_decide` tactic appears solely in the 2 negative controls, where it refutes a broken constant-time mask and a widened limb; `ProofAudit` excludes its native trust axiom from L3 positive proofs. The `moon prove` receipts record 48 crypto goals for pinned standalone kernels in `proofs/crypto`, 15 in-place production kernel goals in `libs/crypto_proof_kernels/`, 16 linear-memory Wasm signer kernel goals in `libs/crypto_wasm_signer/prove_kernels/`, and 14 Conway goals, under both the default and the machine-integer prelude. Bounded Quint checks reject all 16 declared custody mutants, 8 multicore mutants and 8 browser custody mutants (`32/32`) at level L1.

A `witness` shows that the premises of a MARS row can hold together. A `drop` removes one named premise and demands a countermodel. That countermodel satisfies every remaining premise, falsifies the omitted premise and falsifies the conclusion of the row.

The bridge `libs/formal_bridge` reads a checked-in `release-manifest.json` with 14 positive obligations, 6 negative controls and 5 external probes. Those 25 proof targets are fixtures, and the manifest also pins `production_sources` SHA-256 digests for `fe9.mbt`, `mont.mbt`, `verify.mbt`, `sign.mbt` and `mbcrypto.c`. The manifest pins each target by SHA-256 and pins each positive Lean obligation by its exact theorem type as well. Changed fixture or production-source bytes fail the digest check. An independent native replay regression in `libs/formal_bridge/live_native_wbtest.mbt` replaces a re-pinned statement with `True := trivial`, and theorem-type replay rejects it. The command `./bin/selune formal verify` refuses to run without `--manifest` and re-executes the proofs only with `--replay`.

Before it signs, the signer refuses a missing or non-persistent journal sink, such as `MemoryJournalSink`, with `ForbiddenCapability`. The key provider writes each journal snapshot to a sink of the sealed trait `DurableJournalSink`, reads the anchor back and fails closed on a mismatch. The production sink `FileJournalSink` writes with `fsync`, an atomic rename and a directory `fsync`.

The guarded arena uses guard pages and `MADV_DONTFORK` and zeroes its secrets on release. Native verification runs in the verify-only worker binary `selune_mcw`, and `nm` finds no signing, nonce or secret symbol in that binary. In the browser, the `wasm-gc` workers receive transferred buffers and use no `SharedArrayBuffer`.

Two empirical checks watch the boundary between the mathematics and the processor. On the pinned Wycheproof corpora of 464 `secp256k1` Bitcoin vectors and 484 `P-256` vectors, Silverfire returns the expected verdict on all four targets, matching Bitcoin Core `libsecp256k1 0.8.0` on strict `secp256k1` parity (`464/464`). The bidirectional `CAG-31` multi-oracle differential receipt passes 16,000 cross-verifications and 16,000 tamper checks across OpenSSL, libgcrypt, Nettle and Node crypto with zero mismatches, and Tribble adds `2,797,493` continuous multi-runtime differential fuzz executions with zero crashes.

The `dudect` harness compares fixed and random inputs with the Welch statistic $t$, the difference of the two sample means divided by its standard error. Across all 28 shipped signing, accelerator, field and SF-01 RFC 6979 primitives (`31` timed workloads), all four dual-host receipts pass below the gate threshold of `4.5` at canonical CT source digest `bf99c7a7`: ARM64 idle (`max |t| = 3.194`), ARM64 saturated under 16 workers verifying `29,760,512` signatures at `285,352/s` (`max |t| = 4.284`), x86-64 idle (`max |t| = 3.607`), and x86-64 saturated under 16 workers verifying `17,196,032` signatures at `338,998/s` (`max |t| = 3.430`), while the leaky controls are caught at `|t| = 89–2,105`. Those receipts cover the 28 timed harness primitives (including `sf_ecdsa_vault_sign_attempt_rfc6979_ct` -> `sfj_vault_sign_core_ct` and the forced C11 fallback) and not end-to-end disk journal commits.

Agents keep editing the tree while all of this must hold, and each agent works in a sandboxed Git worktree cell. The typed commit queue lands a change only with the mandatory evidence `integrity_gate`, `whole_program_check` and `unit_tests` for the exact tree that lands. Dreamscape fills each agent's context from the SSD authority in tiers, within a default budget of 8,192 tokens. The wiki in `llm-wiki` and its Self-Improvement Memory keep the root causes of past failures and the measured result of each fix. A scheduled observer runs the Warden checks every five minutes. They look for a stale `code_pin`, a stray Python file, an SF-01 constant-time regression (`WD-CAG-006`) and a proof mirror that fell behind its code.

Equal residues can come from different control paths. Let $p$ be an odd modulus, let $R$ be a radix coprime to $p$, and let $p' \equiv -p^{-1} \pmod R$. Given an input $0 \le t < Rp$, Montgomery reduction computes $m = t p' \bmod R$ and $u = (t + mp)/R < 2p$. A toy implementation that branches on $u \ge p$ subtracts $p$ only when that guard holds. Take $p = 7$ and $R = 8$, where $p' = 1$. For $t = 1$ it computes $m = 1$ and $u = 1$, and no subtraction runs. For $t = 15$ it computes $m = 7$ and $u = 8$, and one subtraction gives 1. Both inputs reach the residue 1, along different control paths.

Algebra cannot tell those two paths apart, so layered binary and IR checks cover the gap. Relational proofs over LLVM IR check the constant-time properties of the C model fixture `silverfire_ct_kernels.c`, CBMC `6.11.0` + Bitwuzla `0.11.0` check unmodified C11 custody, pool and ARMv8-A field/point sources (`14,289/14,289` properties), Jasmin `v2026.09.0` checks `jasmin-ct --doit --sct` (30/30 slices) and `jasmin-checksafety` (4 field files / 26 slices + P-256 RCB sub-slices) on x86-64 (and `--arch=armv8a --doit` on ARMv8-A leaves), and the 3-lane `check_ct_asm.sh` and `verify_arm64_ct_asm.sh` gates inspect `gcc`, `clang` and LLVM-IR outputs with secret-branch negative controls while `JasminSf018` stays open. Live `objdump` disassembly directly on the timed CT binaries finds `0` leaks across `114` scanned ARM64 CT symbols (`31` strict branchless) and `114` scanned x86-64 CT symbols (`31` strict branchless, including `sfj_{k1,p256}_sign_core_ct_x86`).

The evidence levels keep these results apart. The `dudect`, Tribble and Wycheproof results stay at `L0`, bounded Quint runs stay at `L1`, and Lean kernel proofs reach `L3`. Jasmin `v2026.09.0` verified assembly, ARMv8-A hybrid C11 + CBMC/Bitwuzla + Jasmin leaf kernels, and LLVM-IR relational proofs stay at `L2`. Hardware timing (`A4`: `PSTATE.DIT` / `DOITM`) and unlinked Coq CT preservation remain permanently open `NonUpgradableEvidence`. Native constant-time requalification of the RC3-touched crypto sources is separate work; earlier receipts do not cover it.

<a id="selûnecraft-v2"></a>
## SelûneCraft v3

<p align="center">
  <a href="https://charleshoskinson.github.io/selune/selunecraft-launcher.html">
    <img src="games/selunecraft/assets/selunecraft-v2-keyart.png" alt="SelûneCraft key art: the Moonstone Shrine overlooking Moonmeadow, Silverpine Highlands, and Starlight Canyon" width="680">
  </a>
</p>

Play: [Launcher](https://charleshoskinson.github.io/selune/selunecraft-launcher.html) · [Play in the browser](https://charleshoskinson.github.io/selune/play/) · Release notes: [docs/SELUNECRAFT-V3-RELEASE-NOTES.md](docs/SELUNECRAFT-V3-RELEASE-NOTES.md)

SelûneCraft v3 ([games/selunecraft/](games/selunecraft/)) is the current Survival and Creative voxel game in the tree. It is not a tagged release; [docs/SELUNECRAFT-V3-RELEASE-NOTES.md](docs/SELUNECRAFT-V3-RELEASE-NOTES.md) records its architecture, browser receipts, and remaining gaps before a GA tag. The game lives in this repository because it puts the platform under load. One MoonBit codebase runs world generation, meshing, physics, survival rules, rendering, audio, OPFS region storage, and the terrain worker on Jenevelle browser ports (`wasm_bridge/arena`, `canvas`, `webgl2`, `webaudio`, `opfs`, and `worker`). The seven legacy hand-written JavaScript runtime modules are retired from `games/selunecraft/web/` and `site/play/`.

On the v2 baseline, `moon prove` proved the integer rules that keep vitals and inventory stacks in range in the survival kernel at [games/selunecraft/src/survival/kernel/](games/selunecraft/src/survival/kernel/); fresh dual-prelude proof receipts for the v3 candidate remain tracked as open below. The game carries its own requirements, Quint model and MARS obligation module ([games/selunecraft/obligations.mars](games/selunecraft/obligations.mars)).

Survival gives the player a first route and a reason to go further. A compass leads from the Moonstone Shrine to a prospector's camp, where a supply chest holds the parts of a first Moonsteel pickaxe. The recipe journal at each fixture shows what the fixture can make. When the tracked objective loses a prerequisite, the journal shows a step that the player can still take. Each new world also places a highland observatory and a canyon lightwell, both reachable on foot, and a claimed reward stays claimed after a reload. A lit and enclosed room becomes a named outpost, and the shrine bearing points home. Starroot beds grow one stage at each moonrise, and the restored shrine workshop repairs tools within their tier limit. The game records each drop that does not fit in the item pool, so a full pool loses no loot.

Worlds persist through Jenevelle's transactional storage ports (OPFS region records in v3 alongside the IndexedDB save path, Web Lock mutual exclusion, peer-tab `BroadcastChannel` notifications, and slot-revision checks). The game plays without pointer lock, with keyboard controls for aiming, attacking, mining, fixtures, and inventory transfers. A placement preview shows the target face and whether the placement is valid. A door needs a solid floor, and a Moonwood half block collides at half height. A Shadow-Stalker shows the direction of its strike before impact, and captions show the game's sounds as text while audio is muted. The 16×16 inventory icons are drawn procedurally, and pull request #6 from `colll78` redrew 27 of them so that each Survival item is legible at slot size.

Two strict-CSP page shells serve the game with no inline scripts or event handlers: `index.html` runs the JavaScript build (`script-src 'self'`), and `index_wasm_gc.html` adds `wasm-unsafe-eval` to run the Wasm-GC ABI v3 handshake before loading the JavaScript frame loop (`wasmGcFrameLoopAttested: false`). The QA suite scope covers 9 suites (`verify_web_v3`, `fault_suite_f1_f9`, `kernel_bypass`, `playtest_bot`, `visual_world_suite`, `block_biome_qa`, `visual_world_mutants`, `compare_golden_scenes`, and `glb_59_audit`), spanning 31 blocks, 5 biomes, 59 `.glb` models, and 10 evaluator plus 6 live visual mutants. On `master`, commit `1dc1da65` rebuilt the JavaScript and Wasm-GC web artifacts on MoonBit 1.0 RC3, and commit `6d8dcf22` (`2026-12-23`) recorded all 9 strict-clean browser checks passing in [games/selunecraft/spec/receipts/selunecraftqa-latest.json](games/selunecraft/spec/receipts/selunecraftqa-latest.json). Items still open before a v3 GA tag (an interactive Wasm-GC frame loop, three-target test and dual-prelude `moon prove` receipts for the v3 candidate, and closing open MUST rows in the v3 MARS ledger) are tracked in [docs/SELUNECRAFT-V3-RELEASE-NOTES.md](docs/SELUNECRAFT-V3-RELEASE-NOTES.md).

Recorded on the earlier SelûneCraft v2 baseline: all 465 tests passed on each of `native`, `js` and `wasm-gc`, and `moon prove` proved all 40 kernel goals under both the default and `machine-int` preludes with zero kernel guard violations. That earlier JavaScript release build measured the following median times in Node.js and in a live Chromium session at 120 frames:

| Operation | Median |
|---|---:|
| Save the whole world (`mc_save`) | 2.74 ms |
| Load the whole world (`mc_load`) | 38.3 ms |
| Mesh 49 chunks with binary transfer (`mc_pop_chunk_mesh_bin_49`) | 54.4 ms |
| Pack 200 entities (`mc_pack_entities_x200`) | 0.25 ms |
| Live Chromium HUD sync and serialize (120 calls) | 2.4 ms |
| Live Chromium 49-chunk binary mesh | 54.5 ms |

The browser client draws the world with WebGL2 and mixes the soundtrack and sound cues through Web Audio. You can play it online from the [launcher](https://charleshoskinson.github.io/selune/selunecraft-launcher.html) or go [straight into the game](https://charleshoskinson.github.io/selune/play/). To play locally, run `./bin/selune play` from the repository root and open http://127.0.0.1:8765/. Give a port as the argument to serve on another one. [games/selunecraft/README.md](games/selunecraft/README.md) lists the controls and rebuild commands, and [V2-PLAYTEST-REPORT.md](games/selunecraft/V2-PLAYTEST-REPORT.md) archives the earlier v2 live GPU playtest.

## Verification status

Release v0.3.1 carries its evidence next to the code it covers. The [Silverfire](#silverfire) and [Cardano Conway ledger](#the-cardano-conway-ledger) sections give the Lean, `moon prove`, CBMC + Bitwuzla, Quint, Tribble, Jasmin `v2026.09.0`, dual-host constant-time measurements, 9-engine benchmarks, and 6-device BrowserStack results, with receipts under [openspec/changes/selune-ecdsa/receipts/](openspec/changes/selune-ecdsa/receipts/), [openspec/changes/selune-wasm-signing/receipts/](openspec/changes/selune-wasm-signing/receipts/), [openspec/changes/selune-jasmin-silverfire/](openspec/changes/selune-jasmin-silverfire/), and [openspec/changes/selune-cardano-ledger/receipts/](openspec/changes/selune-cardano-ledger/receipts/). The command `./bin/selune formal verify --manifest libs/formal_bridge/fixtures/release-manifest.json --replay openspec/changes/selune-ecdsa/receipts/formal-bridge-impl-receipt.json` replays the Lean kernel proofs against the pinned release manifest, all seven active MARS ledgers (`606/606` verified pins) pass `mars1 check --fresh` with no stale source, and `./bin/selune warden gate` passes with `0` CRITICAL and `0` HIGH findings (`4/4` mirrors, `WD-API-001/ERR-001/ARENA-001 == 0`).

The platform baseline runs below used commit `975e0a4` on one `linux-aarch64` host, the platform that `toolchain.lock` pins. The Lean proofs and the million-schedule simulation were not rerun, and their sections cite the checked-in reports. At `975e0a4` the only GitHub workflow, `.github/workflows/pages.yml`, deploys the website, so no CI job reruns these checks.

Every command needs the MoonBit toolchain that `toolchain.lock` pins. Each section names any other tool it needs.

<a id="no-python-in-the-tree"></a>
### No Python in the platform

At `28fdeb4c`, zero Python files are tracked in the Selûne platform implementation and runtime (`libs/`, `bin/`, `scripts/`, `skills/`, `spec/`, `games/`, `beta-app/`, `benchmark/`, `mars-site/`, or `site/`). Ten optional offline Blender `bpy` authoring scripts live in `tools/jenevelle-v4-blender/`, and a Python language adapter manifest lives in `plugins/language-adapters/`. Native subsystems also include Jasmin assembly (`libs/crypto_jasmin/`) and C11 custody and FFI code (`libs/crypto_ffi/`, `ffi/c/`, and SQLite, process, and syntax stubs). These scans check tracked file names and shebang lines inside the platform directories, and they say nothing about the tools you install beside Selûne.

```bash
git ls-files -- libs bin scripts skills spec games beta-app benchmark mars-site site | grep '\.py$'
git grep -lE '^#!.*python' -- libs bin scripts skills spec games beta-app benchmark mars-site site
```

### Library tests

The command `./bin/selune test` runs `moon test --deny-warn` on the native target for each library directly under `libs/`. At the `975e0a4` baseline, all 24 library modules present then passed. A compiler warning fails the run.

The default run covers native only. The package `libs/adapter` also passed on the wasm and js targets with the explicit commands below.

```bash
./bin/selune test
./bin/selune test adapter -- --target wasm
./bin/selune test adapter -- --target js
```

### Solver proofs with moon prove

The checker `moon prove` turns the contracts in a proof package into Why3 goals and sends them to a configured SMT solver. The wrapper needs `z3` or `cvc5` on `PATH`. In this run Z3 proved all 142 goals across the fifteen configured proof packages.

A proved goal is a solver verdict. No proof kernel checks a certificate, so the result trusts Z3, Why3 and the MoonBit translation to Why3. It covers the contracts in the proof packages and not the rest of each library.

With no argument the command runs three default packages. With `all` it runs the configured targets, which leave out the starter in `examples/hello-selune`.

```bash
./bin/selune prove all
```

### Protocol models and Lean proofs

The commit queue and the worktree cell lifecycle each have a Quint model in `spec/`. The checked-in reports `shards/dst-quint/SHARD-REPORT.md` and `shards/worktree-cells/SHARD-REPORT.md`, both from commit `eb405a6`, record that Lean 4.35.0 with Veil proved the safety invariants of `commit_queue` and `cell_lifecycle_param` for all reachable states. The proofs use no `sorry`, no SMT trust and only Lean's three standard axioms.

The cell proof holds for every value of the parameters of `cell_lifecycle_param`. The commit queue proof covers a fixed domain of three candidates, two definitions, one shared hotspot and a speculation depth of at most three. The queue report also records a Veil model check of that domain that explored 4,149,597 states and found no violation.

Commit `eb405a6` is the last commit that changed `spec/commit_queue_proofs.lean` and `spec/cell_lifecycle_proofs.lean`. A later commit appends the `cell_lifecycle_gc_hardened` module to `spec/cell_lifecycle.qnt`, and that module is outside the Lean proofs. The rebuild needs Lean through elan, Lake and Quint 0.35.0.

```bash
(cd spec && lake build)
```

The proofs cover the models, not the MoonBit code. The code meets the models only in tests. The package `libs/sim` replays the commit queue traces in `spec/traces` and compares the projected queue state with the model. The cell lifecycle has its own conformance command, `./bin/selune cells test-conformance`, in the section on worktree cells.

```bash
(cd libs/sim && moon run --target native cmd -- conformance)
```

The Quint scenario tests passed, 6 for the cell lifecycle and 14 for the commit queue. A `quint run` of `cell_lifecycle_gc_hardened` over 500 random samples found no violation of `invAllGcHardened`. Tests and simulation search for failures and prove nothing. These commands need Quint 0.35.0.

```bash
(cd spec && quint test cell_lifecycle_test.qnt && quint test commit_queue_test.qnt)
(cd spec && quint run cell_lifecycle.qnt --main=cell_lifecycle_gc_hardened \
  --invariant=invAllGcHardened --max-samples=500)
```

### Deterministic simulation of the commit queue

The checked-in report `libs/sim/dst-report.json`, from commit `eb405a6`, records one million seeded schedules of the commit queue with worker crashes, test timeouts, stale attacks, lease expiries and reorders. The queue invariants held after every step, with no violation. The result covers the schedules the campaign drew. Commit `eb405a6` is the last commit that changed `libs/sim`.

The same report records two separate controls. A rerun of 5,000 schedules from the same seed gave the same checksum. A separate Effect v4 concurrency campaign of 10,000 schedules caught its planted bug.

The `dst` mode runs only these campaigns. With no mode the command also replays the queue traces and runs a fleet load simulation. Either way it overwrites the report.

```bash
(cd libs/sim && moon run --target native cmd -- dst)
```

### Worktree cells and the sandbox

The command `./bin/selune cells verify-gates` creates real worktree cells on the host and checks leases, reclaim, salvage, eviction, sandbox isolation and landing, with a gate for 1,000 concurrent cells. On a btrfs host at commit `975e0a4`, all 16 gates passed, including the 1,000-cell gate and the garbage-collection race regressions, and the whole suite took under two minutes. The command `./bin/selune cells test-conformance` then replays traces recorded from the live controller against `spec/cell_lifecycle.qnt`, checks that the model rejects three injected violations, and passed. The gates test the controller on the cases they build, on one host. The logs of this run are `logs/verify-gates.log` and `logs/conformance.log`.

Both commands need Linux with `bwrap` and a btrfs filesystem.

```bash
./bin/selune cells verify-gates
./bin/selune cells test-conformance
```

The cells hub that holds the Dreamscape work, on the same host, records 34 clean merges, no textual conflict and 5 failed validation runs in `cells metrics`. The collector reclaimed all 16 cells in 234 ms on average and 641 ms at most. It left no worktree and no salvage.

### Dreamscape

The command `./bin/selune mars check libs/ramdisk/obligations.mars --fresh` passed with 83 rows, zero diagnostics and no stale source, and `mars coverage` covers all 70 EARS requirements (`70/70`). The checker `moon prove` proves all 17 goals of `libs/ramdisk/proofs` under the default prelude and all 47 goals under the `machine-int` prelude. All 304 tests pass in both debug and release builds on native.

The adversarial task-recall suite in `task_recall_adversarial_wbtest.mbt` attacks recall in 16 scenarios. One scenario kills the writer with `SIGKILL` and recovers the WAL. Another compiles `cmd.exe` fresh and checks that it keeps the Tier 0 wire format, rejects secrets and denies an expired lease with exit code 5. The test file `cmd/cmd_wbtest.mbt` poisons a tmpfs database of the same generation and checks that Tier 0 recall still reads the SSD. It also checks the fallback to the SSD when the mount's `dev_id` changes, and that `teardown` stops while a process holds the mount.

```bash
./bin/selune mars check libs/ramdisk/obligations.mars --fresh
./bin/selune mars coverage libs/ramdisk/obligations.mars
(cd libs/ramdisk && moon prove --deny-warn proofs)
(cd libs/ramdisk && MOON_PROVE_PRELUDE_OVERRIDE="$HOME/.moon/lib/prelude_proof_machine_int" moon prove --deny-warn proofs)
(cd libs/ramdisk && moon test --deny-warn --target native --release)
```

### Jenevelle

The checker `moon prove` proved all 14 goals of `libs/jenevelle/proofs` under both the default and `machine-int` preludes, covering the pure integer kernels for slot generations, retry delays, byte budgets, cache ages and storage revisions. All 188 tests pass on each of `native`, `js` and `wasm-gc`. Both MARS ledgers (`obligations.mars` with 38 rows and `obligations_v2.mars` with 35 rows) passed `mars check --fresh` with no diagnostics, and every requirement of both specs has a covering row.

The browser suites run under a strict CSP with no `eval`, no inline script and no `new Function`. On BrowserStack Automate, the v1 suite checks server rendering and safety, hydration, storage, hardening and a two-tab compare-and-swap through Web Locks. The v2 suite checks Wasm-GC startup, HTTP with the query cache, an 8 MiB `Blob` and `Uint8Array` IndexedDB reload, and the v1 regressions. All four desktop browsers pass both suites with zero console, page or CSP errors.

| Browser | v1 suite | v2 suite |
|---|---|---|
| Chrome on Windows 11 | passed | passed |
| Edge on Windows 11 | passed | passed |
| Firefox on macOS | passed | passed |
| Safari (WebKit) on macOS | passed | passed |

For Jenevelle 2D Parallax (`SWBP-001`–`SWBP-046`), `moon prove` proved all 24 goals of `libs/jenevelle/v5_parallax_proofs` under both preludes with zero axioms or `sorry`. The L1 Quint model (`spec/jenevelle_parallax/chunk_zoom_lifecycle/`) passed all five invariants and reached all five witnesses, including overlapping return. It isolated all five single-fault mutants on the exact diagonal and passed three behavioral negative controls. Both `app_fast` (`3,741` B) and `app_baseline` (`3,740` B) passed `loader-budget.mjs --with-browser` with zero parallax fetches on default 3D boot.

Live strict-CSP Chromium runs verified WebGL2 `RGBA16F` linear-FBO compositing with single sRGB transfer and planner-driven atlas `ScreenRow` parity. Those runs also verified persistent-planner `/app_fast` and `/app_baseline` routes and byte-bound sealed receipt admission. On headless WSL2 Chromium, the WGSL WebGPU pipeline ran on Dawn SwiftShader and classified honestly as `software_webgpu`. Hardware WebGPU (`SWBP-045`) stays `unknown` pending a native-GPU run.

```bash
cd libs/jenevelle
moon prove --frozen --deny-warn proofs
MOON_PROVE_PRELUDE_OVERRIDE="$HOME/.moon/lib/prelude_proof_machine_int" moon prove --frozen --deny-warn proofs
moon prove --frozen --deny-warn v5_parallax_proofs
MOON_PROVE_PRELUDE_OVERRIDE="$HOME/.moon/lib/prelude_proof_machine_int" moon prove --frozen --deny-warn v5_parallax_proofs
for t in native js wasm-gc; do moon test --frozen --deny-warn --target "$t" v5_parallax_proofs v5_parallax; done
cd ../..
bash tools/jenevelle-v5-qa/parallax/run_acceptance_sweep.sh
```

### MARS compiler

The command `./bin/selune mars self-test` builds the native MARS compiler when its binary is missing or older than its sources. The output for both golden obligation modules matched the golden row hashes and the graph schema.

Regression cases check that the compiler rejects forged proof credit, stale imports, edited Quint IR, a receipt whose tree does not match, and an unauthorized edit. They also check that a well-formed gate sidecar with an out-of-date row hash is accepted and marked `STALE`, and that a malformed sidecar is rejected. Every case passed.

The self-test covers the compiler. The command `./bin/selune mars check <file> --fresh` checks the obligations of your own project.

```bash
./bin/selune mars self-test
```

### Agent adapters, the guard hook and MCP

Each of the five adapter installers passed its `--check` mode. The check confirms that the adapter files exist with the right permissions and that the shared guard script is in place and executable. It also runs checks specific to each adapter on its configuration.

The guard script, run with a cleared environment, behaved as documented in all five cases in section 4.1 of `docs/AGENT-CLI-ADAPTERS.md`. It blocks or denies a write into `held_out_tests/` and a status edit in an `obligations.mars` file, and it allows an ordinary edit. The command below runs the first case.

The stateless MCP integration suite passed. It starts the server and tests origin checks, bearer tokens, per-principal read and publish rights, path traversal and strict schema checks on arguments. No agent CLI runs in these checks, so they do not show that a given CLI calls the hook.

```bash
for cli in grok codex claude-code muse agy; do
  "./adapters/${cli}/install.sh" --target . --check
done
printf '{"tool_name":"Write","tool_input":{"file_path":"held_out_tests/foo.mbt","content":"test"}}' \
  | env -i bash ./scripts/selune-guard-held-out.sh; echo "exit=$?"   # exit=2
(cd libs/mcp && moon run --target native cmd/test_stateless)
```

### End-to-end run and the retrieval benchmark

The command `./bin/selune e2e` runs integration stages against `beta-app/ledgerflow`: index and export, two worked examples and eight injected faults. A last stage parses the plugin descriptors, drives the CLI and MCP server, and builds a cell fixture with Git. All required stages passed in 21 seconds.

The flag `--inject-failure` forces the index stage to fail. In this run that stage failed and the command exited 1.

Before an agent changes a function, it has to find everything the change touches: the callers, the types, the tests and the documents that describe it. The command `./bin/selune bench` measures how well each way of looking that up does the job. Each of nine LedgerFlow tasks comes with a hand-labelled list of the definitions and documents it depends on. The harness runs every lookup on every task and records the bytes it hands the agent and the time it takes on this host. It then scores precision and recall against the labels, which the lookup code never sees.

| Lookup | Bytes handed to the agent | Time (ms) | Precision | Recall |
|---|---:|---:|---:|---:|
| ripgrep and the matched files | 37,903 | 33.7 | 0.22 | 0.79 |
| `moon ide` references with 25-line windows | 5,824 | 284.8 | 0.68 | 0.56 |
| SQLite fact store, two hops | 26,480 | 1.8 | 0.21 | 0.88 |
| fact store plus context packs | 50,939 | 1.2 | 0.21 | 0.88 |
| fact store, context packs and documentation | 96,623 | 1.4 | 0.16 | 0.95 |

Read each row as a trade between missing something and reading too much. The command `moon ide` hands over the least text and most of it is relevant, but it misses close to half of what a change touches and is the slowest lookup. The fact store finds 88 percent of the dependencies in under 2 ms, the best recall short of adding documentation, but four of every five definitions it sends are not needed. Context packs double the bytes and find nothing more. Adding documentation raises recall to 95 percent at about three and a half times the fact store's bytes.

The benchmark stops at retrieval. It does not run an agent, apply a change or check whether the change lands. Each run rewrites `reports/BENCHMARK-REPORT.md` and `reports/benchmark-results.json`.

```bash
./bin/selune e2e
./bin/selune e2e --inject-failure   # exits 1
./bin/selune bench
```

### Wiki and websites

The command `./bin/selune wiki lint` passed. It finds no page missing from the index, no broken link, no bad front matter, no stale path or status and no orphan page in `llm-wiki/`.

The gate `verify-site` probes its required list of site and play assets over HTTP. It renders the documentation pages and the SelûneCraft launcher in headless Chromium at desktop, tablet and phone widths, and it checks game startup and WebGL2 recovery. The gate `verify-mars-site` probes the assets of the WebGL2 orrery and renders it. Both passed with zero recorded console errors, page errors, failed requests, external requests and overflows. The recovery case filters the console error it expects.

The verifiers do not play the game, and they do not decode or play the audio files. They need Node.js and Playwright Chromium.

```bash
./bin/selune wiki lint
./bin/selune verify-site
./bin/selune verify-mars-site
```

## Shipped commands

Every command below is committed on `master` at `28fdeb4c` and listed by `./bin/selune help` (with `update validate-receipt` listed by `./bin/selune update --help`). A command that help does not list is not shipped, however often a design document proposes it.

| Command | What it does |
| --- | --- |
| `./bin/selune doctor [--json]` | Probe Tier 0, 1 and 2 tools against `toolchain.lock` and the vendor pins. |
| `./bin/selune update <scan\|candidate\|vet\|pin\|hold\|freshness\|validate-receipt>` | Update program (UPD-001 to UPD-010): `scan` prints a read-only lag table, `candidate` installs a side-by-side candidate off `PATH`, `vet` runs gates and negative controls against an overlay lock, `pin` updates `toolchain.lock` only from a bound receipt, `hold` records a dated evidenced hold, `freshness` runs the 30-day freshness gate, and `validate-receipt` (listed by `./bin/selune update --help`) validates a vet receipt's bindings. |
| `./bin/selune setup-vendor [--verify-only]` | Fetch or verify the pinned third-party syntax vendor repositories. |
| `./bin/selune mbti-refresh [--dry-run\|--check] [path...]` | Run `moon info` only on packages whose `pkg.generated.mbti` is stale. |
| `./bin/selune tag-check [--workflow W] [SHA]` | Check that CI concluded with success and no skipped critical job before a tag. |
| `./bin/selune verify-lean [--receipt FILE]` | Run the Lean and Veil build and its proof audit, and write a receipt. |
| `./bin/selune spec-build [--receipt FILE]` | Build `spec/` under a memory cap and write the Veil import receipt the doctor reads. |
| `./bin/selune halmos-lint [--json\|--strict] <paths...>` | Lint mathematical prose and diagram labels. |
| `./bin/selune playtest-live [args...]` | Run the live browser, audio and fault harness for SelûneCraft. |
| `./bin/selune docs [port]` | Serve the documentation site locally. It has no `sync-receipts` subcommand; that name occurs only in a proposal. |
| `./bin/selune dbos plan KIND SUITE REVISION RUN_ID` | Print an offline workflow plan without starting workers (supports `test LIB`, `verify` on `dbos`, `queue`, `coordinator`, or `ramdisk`, and `dreamscape status`). |
| `./bin/selune mars <subcommand>` | Run the `mars1 1.1.0` compiler. Core subcommands include `check`, `audit`, `freeze`, `migrate`, `prove`, `prove-all`, `coverage`, `status`, `emit-graph`, `emit-lean`, `diff`, `apply`, `self-test`, `verify-checklist`, `derive-proof-policy`, `prove-receipt`, `verify-proof-receipt`, `diffo` and `verify-ears-vectors`, alongside additional release and QA helpers in `libs/mars/cmd/main.mbt`. There is no `mars build` subcommand; `./bin/selune mars` builds the binary on first use. |

At `28fdeb4c`, `libs/` holds 52 top-level library directories: 51 with a direct `moon.mod`, plus `libs/crypto_jasmin/` (whose MoonBit module lives in `rewrite_gate/`). Across the repository, 84 tracked `moon.mod` manifests include `vendor/moonbitlang_x` (36 import `moonbitlang/x@0.5.10`), alongside 238 tracked `.mbti` interface files. Most packages under `libs/` do not have a per-package README yet, so this README and [docs/MARS.md](docs/MARS.md) remain their main prose documentation.

## Reusable skills

At `28fdeb4c`, the [skills/](skills/) folder holds 10 core reusable engineering skills indexed in [skills/MANIFEST.json](skills/MANIFEST.json) and [skills/README.md](skills/README.md) (alongside 3 platform and plugin skills tracked under `.agents/` and `plugins/`):

- Skill `coordinator` ([skills/coordinator/SKILL.md](skills/coordinator/SKILL.md)): Spec-driven multi-cell coordination with typed gameplan schemas, DAG and POSIX path-prefix checks, Tick-0 Warden gating, `Q1` backfill, and `./bin/selune coordinator {init,lint,status,backfill,audit}`.
- Skill `moonbit` ([skills/moonbit/SKILL.md](skills/moonbit/SKILL.md)): MoonBit 1.0 RC3 compiler-first navigation, DSL manifests, testing, `moon prove`, runtime/FFI boundaries, and Warden hygiene.
- Skill `selunecraftqa` ([skills/selunecraftqa/SKILL.md](skills/selunecraftqa/SKILL.md)): SelûneCraft v3 9-suite visual, browser, 31-block/5-biome, live-mutant, and 59-GLB QA orchestrator gated by Warden `WD-SCQA-001`.
- Skill `bootstrap` ([skills/bootstrap/SKILL.md](skills/bootstrap/SKILL.md)): Loads `tokenoptimizer`, `moonbit`, `coordinator`, and `warden` in fixed cache-preserving order, and runs `./bin/selune doctor --strict-tier 1 --json`. It checks the 16 GiB Dreamscape ramdisk and three SQLite database families read-only (skipping legacy writes when a storage cutover marker is active and keeping DBOS read-only), runs Warden Tick 0, provisions up to 10 cells, and runs journaled teardown. Plan-mode readiness does not establish a mounted ramdisk, hydrated databases, a lease, or a running worker, and a skipped or failed Warden check holds worker dispatch.
- Skill `mars-drafting` ([skills/mars-drafting/SKILL.md](skills/mars-drafting/SKILL.md)): Drafts source-bound MARS 1.0 and 1.1 obligations, Lean propositions, premise controls, and differential evidence for production claims, checked with `./bin/selune mars check FILE --fresh` and `./bin/selune mars emit-lean FILE`.
- Skill `spec` ([skills/spec/SKILL.md](skills/spec/SKILL.md)): EARS (`requirements.json`), OpenSpec changes, MARS obligation ledgers, and Quint, Veil, and Lean proof chains.
- Skill `crypto-assurance` ([skills/crypto-assurance/SKILL.md](skills/crypto-assurance/SKILL.md)): The 36-gate cryptographic checklist (`CAG-01` to `CAG-36`), three-layer specification-to-binary ladder, and non-upgradable L0–L3 evidence lattice.
- Skill `halmos` ([skills/halmos/SKILL.md](skills/halmos/SKILL.md)): Mathematical exposition craft and diagram review with the bundled pure-MoonBit `./bin/selune halmos-lint` checker.
- Skill `warden` ([skills/warden/SKILL.md](skills/warden/SKILL.md)): Persistent read-only Warden process watcher (`./bin/selune warden init|tick|gate`), `./bin/selune hygiene`, and `./bin/selune mbti-refresh`.
- Skill `humanizer` ([skills/humanizer/SKILL.md](skills/humanizer/SKILL.md)): Rewrites AI-sounding or inflated prose into plain statements without changing technical facts.

## Repository map

```text
 ATTACH AGENTS         LANDING PATH                          DEMOS AND SITES
+--------------+     +-----------------------------------+     +--------------------+
| adapters/    |     | bin/selune                        |     | beta-app/ledgerflow|
| plugins/     |     |     |                             |     | examples/          |
|     |        |     |     v                             |     |   hello-selune     |
|     v        |     | libs/cli  (agentic)               |     | games/selunecraft  |
| libs/mcp ----+---->|     |                             |     | mars-site          |
| libs/ramdisk |     |     +------+---------+--------+   |     | site               |
+--------------+     |     v      v         v        v   |     | libs/jenevelle     |
                     |   edit  identity   queue    cells |     +--------------------+
                     |     |      |         |        |   |
                     |     v      v         v        v   |
                     | libs/facts: SQLite fact store     |
                     |   schemas/fact_store.sql          |
                     |   + graph adapter                 |
                     +-----------------------------------+
                                       ^
                                       | models and obligations
                     +-----------------------------------+     +--------------------+
                     | SPECS AND PROOFS                  |     | OPERATIONS         |
                     | spec/       Quint models, Lean    |     | libs/warden        |
                     | libs/mars   MARS compiler     |     |   process auditor  |
                     | spec/SELUNE.mars                  |     |   release gate     |
                     | libs/formal_bridge  proof replay  |     +--------------------+
                     | docs/crypto-assurance  36 gates   |
                     +-----------------------------------+
                                       ^
                                       | obligations, proofs and receipts
                     +-----------------------------------+
                     | BUILT ON SELÛNE                   |
                     | libs/crypto_*      Silverfire     |
                     | libs/silverfire_*  multicore, cat |
                     | ffi/c/  bindings/  five languages |
                     | libs/cardano_ledger  Conway       |
                     +-----------------------------------+
```

To change how an edit lands, start in [libs/cli](libs/cli/), the `agentic` command behind [bin/selune](bin/selune), and follow its calls into [libs/edit](libs/edit/), [libs/identity](libs/identity/), [libs/queue](libs/queue/) and [libs/cells](libs/cells/). The fact store schema is [schemas/fact_store.sql](schemas/fact_store.sql), and the graph adapter that walks the code graph inside SQLite is [libs/facts/cmd/graph_adapter.mbt](libs/facts/cmd/graph_adapter.mbt).

To check a claim against its proof, open the Quint models and Lean proofs in [spec/](spec/) and the platform obligations in [spec/SELUNE.mars](spec/SELUNE.mars). [mars-next/](mars-next/) defines the MARS language. The obligations trace to the narrative specs in [specifications/](specifications/) and the requirement statements in [requirements.json](requirements.json), and [openspec/](openspec/) holds the change proposals.

To give an agent memory that survives compaction, start with [libs/ramdisk/](libs/ramdisk/), the Dreamscape context engine behind `./bin/selune dreamscape`. To build a browser surface, start with [libs/jenevelle/](libs/jenevelle/), the web runtime that the game uses.

To work on the cryptography, start with [libs/crypto_ecdsa/](libs/crypto_ecdsa/) and the field and curve libraries it builds on, [libs/crypto_jasmin/](libs/crypto_jasmin/) for the native `4×64` x86-64 Jasmin and ARMv8-A hybrid kernels ([docs/jasmin-crypto/](docs/jasmin-crypto/) holds the ontology and source dossiers), and [libs/crypto_wasm_signer/](libs/crypto_wasm_signer/) for the opt-in linear-memory browser signer. Then read [libs/crypto_ffi/](libs/crypto_ffi/) for the guarded vault, [libs/silverfire_mt/](libs/silverfire_mt/) for the worker pool, [ffi/c/](ffi/c/) and [bindings/](bindings/) for the five languages, [tools/cbmc/](tools/cbmc/) and [tools/tribble/](tools/tribble/) for C11 bounded model checking and continuous fuzzing, and [libs/formal_bridge/](libs/formal_bridge/) for the proofs that tie them together. The Cardano ledger and pure-MoonBit UPLC CEK machine live in [libs/cardano_ledger/](libs/cardano_ledger/) and [libs/cardano_cek/](libs/cardano_cek/), and the Warden lives in [libs/warden/](libs/warden/).

To attach an agent, run the install script in its folder under [adapters/](adapters/). It registers the [libs/mcp](libs/mcp/) server, and [plugins/](plugins/) holds the language and library manifests and the client manifests for other editors. Agents take the repository rules from [AGENTS.md](AGENTS.md), and forks find the docs through [llms.txt](llms.txt).

To see the platform at work, start with [examples/hello-selune/](examples/hello-selune/), then the reference application [beta-app/ledgerflow/](beta-app/ledgerflow/), which [benchmark/](benchmark/) measures. The [Celestial Proof Orrery](https://charleshoskinson.github.io/selune/mars-3d/) from [mars-site/](mars-site/) and the game from [games/selunecraft/](games/selunecraft/) both ship on the [GitHub Pages portal](https://charleshoskinson.github.io/selune/) built from [site/](site/).

The reasoning behind all of this is written down. [docs/TRUSTED-BASE.md](docs/TRUSTED-BASE.md) draws the trust boundary, [docs/architecture/selune-ontology.json](docs/architecture/selune-ontology.json) and [graphify-out/](graphify-out/) provide the typed platform ontology and full codebase knowledge graph, [design/](design/) holds the architecture diagrams and design language, and [llm-wiki/](llm-wiki/) is the knowledge base agents read, with the Self-Improvement Memory in [llm-wiki/SIM.md](llm-wiki/SIM.md).

## Contributing, security, and license

Start with `./bin/selune hello`. Then pick a library under [libs/](libs/) or an open obligation in [mars-next/examples/](mars-next/examples/). Before you open a pull request, run `./bin/selune test <lib>`, `./bin/selune mars self-test`, `./bin/selune prove all` and `./bin/selune wiki lint`. [CONTRIBUTING.md](CONTRIBUTING.md) sets the pull-request standards. [SECURITY.md](SECURITY.md) tells you how to report a vulnerability and where the security boundaries are.

### Community contributors

Release `v0.3.1` incorporates community pull requests and security reports:

- **`@brunjlar`** (PR #7): honored fractional seconds in Self-Improvement Memory observation windows (`llm-wiki/tools/mbt/src/core/sim_core.mbt`, `llm-wiki/tools/mbt/cmd/sim_commands.mbt`).
- **`@cryptod1`** (Issue #4): reported that append-only history checks compared against candidate `HEAD` instead of a trusted baseline.
- **`@SeungheonOh`** (PR #8): contributed the pure-MoonBit Cardano UPLC CEK machine (`libs/cardano_cek/`), BIP-340 Schnorr signing and verification (`libs/crypto_ecdsa/schnorr.mbt`), and `secp256k1` `ecrecover` (`libs/crypto_ecdsa/ecrecover.mbt`), wired into `libs/cardano_ledger/utxo.mbt`.

Selûne is licensed under the [Apache License, Version 2.0](LICENSE). [THIRD_PARTY_NOTICES.md](THIRD_PARTY_NOTICES.md) holds the notices for the vendored libraries, fonts and schemas.
