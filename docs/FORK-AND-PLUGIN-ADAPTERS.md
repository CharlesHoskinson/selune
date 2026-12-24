# Selûne Fork Adapter & Language / Library Plugin Adapters

Selûne is designed so anyone who forks [`https://github.com/CharlesHoskinson/selune`](https://github.com/CharlesHoskinson/selune) — or attaches Selûne's semantic workflow to an existing repository — gets instant zero-friction agent support across **Claude Code**, **OpenAI Codex**, **Antigravity (`agy`)**, **Cursor**, **OpenCode**, and **VS Code**, and can plug in additional programming languages and third-party libraries **without weakening Selûne's trust boundary**.

---

## 1. 30-Second Instant Fork Quickstart

### Working directly inside a Selûne fork

Every root discovery file is already checked in with portable relative paths (zero hardcoded user directories):

| File | Standard / Consumer | Purpose |
|---|---|---|
| [`AGENTS.md`](../AGENTS.md) | Linux Foundation AAIF (`Codex`, `Cursor`, `OpenCode`, `Copilot`, `agy`) | Architecture, CLI commands, trust-boundary rules |
| [`llms.txt`](../llms.txt) | `llmstxt.org` | Machine-readable AI sitemap linking live GitHub Pages, docs, schemas, plugins, and `llm-wiki/` |
| [`.mcp.json`](../.mcp.json) | Portable stdio MCP `2026-07-28` | Launches `node libs/mcp/bin/agentic-mcp.mjs --transport stdio --principal-role publisher` (all 21 tools in deterministic order) |
| [`.lsp.json`](../.lsp.json) | Portable LSP bridge | Maps MoonBit (`moon-lsp --stdio` + `moon ide`) plus optional Rust, TypeScript, Python, and Go servers |
| [`.agents/skills/selune/SKILL.md`](../.agents/skills/selune/SKILL.md) | `agentskills.io` universal skill | Teaches `./bin/selune`, `agentic`, native MoonBit `./bin/selune mars` (`mars1 1.1.0`, MARS 1.0/1.1), `llm-wiki/`, and adapters (one of `13` first-party tracked skills at `28fdeb4c`: `10` core under `skills/*/SKILL.md` + `3` platform/plugin skills) |
| [`skills/bootstrap/SKILL.md`](../skills/bootstrap/SKILL.md) | Multi-cell bootstrap skill | One-call session setup (`bootstrap [target] ["goal"]`) with RC3 preflight, 16 GiB Dreamscape ramdisk & SQLite checks, Warden Tick 0, 10 worktree cells, and journaled teardown |
| [`.claude-plugin/plugin.json`](../.claude-plugin/plugin.json) & [`marketplace.json`](../.claude-plugin/marketplace.json) | Claude Code plugin & marketplace | Enables one-command `/plugin marketplace add` on any fork |
| [`plugins/antigravity/plugin.json`](../plugins/antigravity/plugin.json) | Antigravity (`agy`) native plugin | Bundles Selûne rules, skill, MCP, LSP, and adapters |

Clone your fork and verify readiness in 30 seconds:

```bash
git clone https://github.com/<you>/selune.git
cd selune
./bin/selune doctor
./bin/selune hello
```

### Bootstrapping another repository (`./bin/selune init` / `scripts/selune-init.sh`)

To initialize any MoonBit, Rust, TypeScript, Python, or Go repository with Selûne's portable agent configs and validated adapter bindings:

```bash
# Dry-run preview (validates adapters via pure MoonBit libs/adapter; writes nothing)
./bin/selune init --target ../my-service --lang rust --agent all --dry-run

# Generate portable AGENTS.md, llms.txt, .mcp.json, .lsp.json, skill, .claude-plugin/, .selune/adapter-config.json
./bin/selune init --target ../my-service --lang rust --libs context7-mcp --agent all

# Verify generated files and trust-boundary invariants anytime
./bin/selune init --target ../my-service --lang rust --libs context7-mcp --agent all --check
```

### Multi-Cell Environment Bootstrap & Offline DBOS Planning

For multi-cell work inside a Selûne fork or bootstrapped checkout, use [`skills/bootstrap/SKILL.md`](../skills/bootstrap/SKILL.md) (`bootstrap [target] ["goal"]`) and the committed `dbos plan` and `update` commands:

- **One-call bootstrap (`skills/bootstrap/SKILL.md`)**: loads `tokenoptimizer`, `moonbit`, `coordinator`, and `warden` in fixed cache-preserving order, checks MoonBit 1.0 RC3 dependencies via `./bin/selune doctor --strict-tier 1 --json`, inspects the 16 GiB Dreamscape ramdisk and three SQLite database families read-only (with v0.3 cutover guard and observe-only DBOS), runs Warden Tick 0, provisions up to 10 worktree cells, and provides journaled teardown (`selune-bootstrap teardown --run "$RUN" [--apply]`).
- **Offline DBOS planning**: run `./bin/selune dbos plan KIND SUITE REVISION RUN_ID` to print a deterministic offline workflow plan without starting workers (supports `test LIB`, `verify dbos|queue|coordinator|ramdisk`, and `dreamscape status`).
- **Locked toolchain installs and updates**: use [`scripts/install-locked-tools.sh`](../scripts/install-locked-tools.sh) for pinned Linux tool installs (`moonbit`, `z3`, `cvc5`, `clang`) and `./bin/selune update <scan|candidate|vet|pin|hold|freshness|validate-receipt>` for receipt-bound lock updates.

---

## 2. Per-Agent Setup Matrix

| Agent / IDE | Discovery Mechanism | Setup Command / Configuration |
|---|---|---|
| **Claude Code** | `.claude-plugin/marketplace.json`, `.claude-plugin/plugin.json`, `.mcp.json`, `.lsp.json`, `.agents/skills/selune/SKILL.md`, `AGENTS.md` | Inside Claude Code: `/plugin marketplace add CharlesHoskinson/selune` then `/plugin install selune@selune` (or open a local fork directly so `.mcp.json` and `.lsp.json` auto-load). |
| **OpenAI Codex CLI** | `AGENTS.md`, `.agents/skills/selune/SKILL.md`, `.codex/config.toml` | Codex loads root `AGENTS.md` and `.agents/skills/selune/SKILL.md` automatically. Copy `plugins/mcp-plugin/codex.config.toml` into `~/.codex/config.toml` (or project `.codex/config.toml`) and set `${SELUNE_ROOT}`. |
| **Antigravity (`agy`)** | `plugins/antigravity/plugin.json`, `AGENTS.md`, `.agents/skills/selune/SKILL.md`, `.mcp.json` | Antigravity discovers `AGENTS.md` and `.agents/skills/selune/SKILL.md` automatically at workspace root, or register `plugins/antigravity/plugin.json` / `plugins/mcp-plugin/antigravity.mcp.json`. |
| **Cursor** | `AGENTS.md`, `.mcp.json`, `.lsp.json`, `.agents/skills/selune/SKILL.md` | Open the repository in Cursor; enable the project `.mcp.json` server (`selune`) and LSP servers for your chosen language. |
| **OpenCode** | `AGENTS.md`, `.mcp.json`, `.lsp.json`, `.agents/skills/selune/SKILL.md` | OpenCode natively reads `AGENTS.md`, `.agents/skills/*/SKILL.md`, and stdio MCP servers from `.mcp.json`. |
| **VS Code** | `plugins/mcp-plugin/vscode.mcp.json`, `plugins/editor-ide-plugin/`, `.lsp.json` | Copy `plugins/mcp-plugin/vscode.mcp.json` to `.vscode/mcp.json` (or install `plugins/editor-ide-plugin/`) for stateless MCP + SARIF/LSP companion actions. |

---

## 3. Language Plugin Adapter Contract (`selune-language-adapter/1`)

Selûne separates **core platform invariants** (content-addressed symbol identities, non-merged provenance, read-set replay, closure-bound evidence) from **language-specific frontends** via declarative manifests validated against:

- Draft 2020-12 JSON Schema: [`schemas/selune-language-adapter.v1.schema.json`](../schemas/selune-language-adapter.v1.schema.json)
- Pure MoonBit 1.0 RC3 validator & registry: [`libs/adapter/`](../libs/adapter/moon.mod)

### Built-in Language Adapters

| Adapter ID | Language | Extensions | Trust Tier | Identity Source |
|---|---|---|---|---|
| `lang:moonbit` | `moonbit` | `.mbt`, `.mbti` | `tier_a_compiler` | `pkg.generated.mbti` + `libs/syntax` + `libs/identity` |
| `lang:rust` | `rust` | `.rs` | `tier_b_lsp_scip` | `rust-analyzer scip .` + `cargo check`/`test` |
| `lang:typescript` | `typescript` | `.ts`, `.tsx`, `.mts`, `.cts` | `tier_b_lsp_scip` | `scip-typescript index` + `tsc --noEmit` |
| `lang:python` | `python` | `.py`, `.pyi` | `tier_b_lsp_scip` | `scip-python index .` + `ty check` / `pytest` |
| `lang:go` | `go` | `.go` | `tier_b_lsp_scip` | `scip-go` + `go vet` / `go test` |

Note: `lang:python` is an external target-repository language adapter. Selûne's own platform implementation and runtime (`libs/`, `bin/`, `scripts/`, `skills/`, `spec/`, `games/`, `beta-app/`, `benchmark/`, `mars-site/`, `site/`) contain zero tracked Python files (ten optional offline Blender `bpy` scripts live in `tools/jenevelle-v4-blender/`).

### Required Contract Guarantees

1. **Explicit `trust_tier`:**
   - `tier_a_compiler`: First-party compiler with `.mbti` signatures and formal proofs (`moon prove`).
   - `tier_b_lsp_scip`: Compiler-backed LSP + SCIP index + typechecker/test suite.
   - `tier_c_treesitter`: Syntax-only tree-sitter extraction — **forbidden** from claiming `compiler_resolved` provenance (enforced by both JSON Schema and `libs/adapter`).
2. **Explicit `identity_mapping` (Sec 5):**
   - `logical_def_id`: deterministic scheme starting with `def:` (e.g. `def:<crate>/<module_path>/<item_kind>/<symbol>`).
   - `interface_digest`: `if:sha256:` over canonical exported signature.
   - `body_digest`: `body:sha256:` over canonicalized body (whitespace/comment insensitive, preserving nominal types).
3. **Non-upgradable Sec 8 `evidence_mapping`:**
   - `no_silent_upgrades: true` is mandatory.
   - Failures map strictly to `"failed"`, timeouts to `"timeout"`, and missing tools to `"tool-error"`.

### How to Add a New Language Adapter (e.g. Zig)

1. Create `plugins/language-adapters/zig.adapter.json` conforming to `schemas/selune-language-adapter.v1.schema.json` with `adapter_id: "lang:zig"`, `extensions: [".zig"]`, `trust_tier`, explicit `identity_mapping`, `tooling` (`zls`, extractor, `zig build test`), `edit_capabilities`, and `evidence_mapping`.
2. Validate it with the pure MoonBit CLI:
   ```bash
   (cd libs/adapter && moon build --frozen --target native --release --deny-warn cmd)
   ./libs/adapter/_build/native/release/build/cmd/cmd.exe validate plugins/language-adapters/zig.adapter.json
   ./libs/adapter/_build/native/release/build/cmd/cmd.exe resolve-ext plugins .zig
   ```
3. Add a matching optional LSP block in `.lsp.json` if editors should auto-attach `zls`.

---

## 4. Library Plugin Adapter Contract (`selune-library-adapter/1`)

Library Plugin Adapters supply **version-pinned API references** so agents call the exact library version installed in the repo rather than relying on stale model weights:

| Adapter ID | Library | Pin | Source Channel(s) |
|---|---|---|---|
| `lib:moonbit-core` | `moonbitlang/core` | `1.0.0-rc3+59b6157b9` | `moon ide doc`, local `.mbti` |
| `lib:moonbitlang-x` | `moonbitlang/x` | `0.5.10` (SHA-256 pinned) | `moon ide doc`, `vendor/moonbitlang_x` / `.mooncakes/moonbitlang/x` |
| `lib:threejs-r170` | `three` | `0.170.0` | `https://threejs.org/llms.txt`, `node_modules/@types/three` |
| `lib:context7-mcp` | `context7` | per-query version pin | `mcp://context7/query-docs` |

### Why Library Docs Stay Strictly Untrusted & Outside the Commit Path

External library documentation (`llms.txt`, Context7 MCP, web docs, even hand-authored stubs) poses two structural risks:

1. **Prompt injection:** Third-party documentation pages or remote MCP responses can contain adversarial instructions attempting to override agent policies, disable tests, or exfiltrate secrets.
2. **Semantic drift:** Documentation prose frequently lags behind the exact compiled ABI/types pinned in `toolchain.lock`, `Cargo.lock`, or `package-lock.json`.

Therefore, **both** [`schemas/selune-library-adapter.v1.schema.json`](../schemas/selune-library-adapter.v1.schema.json) and the pure MoonBit [`libs/adapter/`](../libs/adapter/src/validator.mbt) enforce the **Trust Boundary Invariant** as a hard gate:

```json
"trust_boundary": {
  "untrusted": true,
  "advisory_only": true,
  "authoritative_commit_gate": false,
  "prompt_injection_filter": true,
  "source_wins_on_conflict": true,
  "provenance": "human_asserted",
  "context_pack_channel": "knowledge"
}
```

- Any Library Adapter that sets `authoritative_commit_gate: true` (inside `trust_boundary` or at top level) is rejected with `TRUST_BOUNDARY_AUTHORITATIVE_GATE`.
- Any Library Adapter that sets `prompt_injection_filter: false` is rejected with `TRUST_BOUNDARY_INJECTION_FILTER`.
- Any Library Adapter claiming `formal_evidence` or `compiler_resolved` provenance or routing outside `context_pack_channel: "knowledge"` is rejected.
- Library chunks only ever enter `pack.knowledge` as delimited inert data; `pack.authoritative`, compiler checks, `moon prove`, and MARS obligations are never overridden by library docs.

---

## 5. Wasm Component Model WIT Extensibility

For third-party adapters that execute custom parsing, digesting, or doc-sanitization logic inside a capability-confined sandbox (no ambient filesystem, network, or secret access), [`plugins/wasm-component-guest/wit/world.wit`](../plugins/wasm-component-guest/wit/world.wit) defines two backward-compatible interfaces alongside the existing `analyzer` interface in package `moonbit:agentic@1.0.0`:

- **`interface language-adapter`** (`world language-adapter-guest`): exports `describe-language`, `extract-facts`, `compute-interface-digest`, `compute-body-digest`, and `check-syntax` using Selûne's canonical `symbol-ref` and `diagnostic` types.
- **`interface library-adapter`** (`world library-adapter-guest`): exports `describe-trust-policy`, `fetch-symbol-docs`, and `sanitize-untrusted-chunk`, returning quarantined `library-doc-chunk` values with explicit `library-trust-policy` enforcement.

Because Wasm Component guests are compiled from MoonBit via `wit-bindgen moonbit` and `moon build --target wasm`, untrusted community adapters can run inside Wasmtime or browser/JCO hosts with zero ambient OS privileges while producing identical content-addressed digests across `wasm`, `native`, and `js`.

---

## 6. Adapter CLI Reference (`./bin/selune adapter` / `libs/adapter`)

```bash
# Via unified CLI wrapper (builds native libs/adapter binary automatically)
./bin/selune adapter validate plugins/language-adapters/moonbit.adapter.json
./bin/selune adapter list plugins --json
./bin/selune adapter resolve-ext plugins .rs --json

# Or build and invoke the native CLI directly (offline hermetic)
(cd libs/adapter && moon build --frozen --target native --release --deny-warn cmd)
BIN="libs/adapter/_build/native/release/build/cmd/cmd.exe"

# Validate one manifest or an entire directory
"$BIN" validate plugins/language-adapters/moonbit.adapter.json
"$BIN" validate-dir plugins/language-adapters
"$BIN" validate-dir plugins/library-adapters

# List all registered language and library adapters (table or JSON)
"$BIN" list plugins
"$BIN" list plugins --json

# Resolve a file extension to matching language adapter(s), sorted by trust tier
"$BIN" resolve-ext plugins .mbt
"$BIN" resolve-ext plugins .rs --json
```
