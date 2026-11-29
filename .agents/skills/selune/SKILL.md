---
name: selune
description: Universal agentskills.io skill for working inside Selûne (MoonBit 1.0 RC1 Agentic Programming Platform) or any forked/bootstrapped repository across Claude Code, OpenAI Codex, Antigravity (agy), Cursor, OpenCode, and VS Code. Covers `./bin/selune`, the `agentic` semantic workflow & 20 stateless MCP 2026-07-28 tools, pure-MoonBit `./bin/selune mars`, `llm-wiki/` + SIM upkeep, and Language & Library Plugin Adapters with strict Trust Boundary enforcement.
---

# Selûne Universal Agent Skill

Load this skill whenever operating in Selûne or a repository initialized with `scripts/selune-init.sh`.

## 1. Unified CLI (`./bin/selune`)

Use `./bin/selune` as the single entry point from any working directory:

```bash
./bin/selune doctor                          # Verify Tier 0/1/2 tools & toolchain.lock digest
./bin/selune hello                           # Run 60-second starter (check, test, prove, MARS)
./bin/selune test [lib]                      # Run `moon test --frozen --deny-warn` on one or all libs/
./bin/selune prove [pkg]                     # Discharge Why3/Z3/CVC5 contracts via `moon prove`
./bin/selune agentic <subcmd>                # Semantic graph, context pack, edit replay, commit CLI
./bin/selune mcp --transport stdio           # Stateless MCP 2026-07-28 server (20 sorted tools)
./bin/selune mars <subcmd>                   # Pure MoonBit MARS 1.0 obligation compiler
./bin/selune wiki <subcmd>                   # Query, lint, inspect SIM, or tail logs in llm-wiki/
./bin/selune cells <subcmd>                  # Worktree cell lifecycle and Mark-and-Sweep GC
./bin/selune docs [port]                     # Serve local documentation site
./bin/selune play [port]                     # Launch SelûneCraft WebGL2 voxel sandbox
```

## 2. Semantic Workflow (`agentic` & Stateless MCP 2026-07-28)

Always prefer compiler-resolved facts over regex grep:

1. **Lock & publish facts:** `agentic lock --repo .` and `agentic publish --repo .`.
2. **Query symbols & blast radius:** `agentic find`, `agentic deps`, `agentic dependents`, `agentic impact`, `agentic evidence`, paired with `moon ide` (`peek-def`, `find-references`, `rename`, `hover`, `outline`, `analyze`, `doc`) or the language's LSP configured in `.lsp.json`.
3. **Build bounded context packs:** `agentic context build --task "<goal>" --revision rev:<sha>`, then expand handles lazily via `agentic context expand --pack <ctx:sha256:...> --handles <h...>`. Inspect `pack.flagged` and `pack.unsupported` before planning.
4. **Propose typed edits with explicit read sets:** Submit `EditPlan` (`Rename`, `ReplaceBody`, `ChangeSignature`, `ExtractFunction`, `AddDependency`, `RemoveDependency`, `ReplaceFileRegion`) + `read_set` (`LogicalDefId` -> `InterfaceDigest`/`BodyDigest`) via `agentic propose`.
5. **Validate & poll:** Run `agentic validate --candidate <id>` and poll `agentic status --handle <h>` (or MCP `tasks/get`). Never upgrade `timeout`, `unknown`, `unsupported`, `cancelled`, or `tool-error` into a pass — only `proved` and `passed` satisfy acceptance gates.
6. **Commit or revert:** Land atomically via `agentic commit --candidate <id>` or roll back cleanly via `agentic revert --revision <rev>`.

All 20 stateless MCP tools (exposed in deterministic alphabetical order by `libs/mcp/bin/agentic-mcp.mjs`):
`agentic_commit`, `agentic_context_build`, `agentic_context_expand`, `agentic_dependents`, `agentic_deps`, `agentic_evidence`, `agentic_export_ogs`, `agentic_export_scip`, `agentic_find`, `agentic_impact`, `agentic_lock`, `agentic_metrics`, `agentic_propose`, `agentic_publish`, `agentic_revert`, `agentic_status`, `agentic_validate`, `agentic_wiki_index`, `agentic_wiki_lint`, `agentic_wiki_query`.

## 3. Pure MoonBit MARS 1.0 (`./bin/selune mars`)

MARS 1.0 runs natively in pure MoonBit (`libs/mars/`):

```bash
./bin/selune mars check <obligations.mars> --fresh
./bin/selune mars audit <obligations.mars> --fresh
./bin/selune mars coverage <obligations.mars> --fresh --json
./bin/selune mars emit-lean <obligations.mars> --fresh -o out.lean
./bin/selune mars emit-graph <obligations.mars> --fresh -o graph.json
./bin/selune mars diff <base.mars> <revised.mars> --fresh
./bin/selune mars self-test
./bin/selune mars verify-checklist [checklist.toml]
```

Never weaken protected obligations, held-out test suites, or specification checksums.

## 4. `llm-wiki/` & Self-Improvement Memory (`SIM.md`)

- **Before editing or auditing:** Read `llm-wiki/SIM.md` for known recurring root causes and query `llm-wiki/wiki/index.md` via `./bin/selune wiki query "<topic>"` or MCP `agentic_wiki_query`.
- **Never read `llm-wiki/wiki/log.md` whole:** Tail recent entries only with `./bin/selune wiki log 10`.
- **Fail-open & source-wins:** `llm-wiki/` carries `llm_wiki_compiled` provenance and stays strictly off the commit critical path. On any disagreement with compiler facts or source code, **source wins**.
- **After finished work:** Append a concise rolling log entry, rebuild index if pages changed (`./bin/selune wiki index --rebuild`), and run `./bin/selune wiki lint`.

## 5. Language & Library Plugin Adapters

Selûne extends cleanly to additional languages and third-party libraries without weakening its trust model:

- **Language Adapters** (`plugins/language-adapters/*.adapter.json`, schema `schemas/selune-language-adapter.v1.schema.json`):
  Declare `extensions`, `trust_tier` (`tier_a_compiler`, `tier_b_lsp_scip`, `tier_c_treesitter`), explicit `identity_mapping` (`logical_def_id`, `interface_digest`, `body_digest`), LSP/SCIP/validator tooling, and non-upgradable Sec 8 `evidence_mapping`. Built-ins: `moonbit`, `rust`, `typescript`, `python`, `go`.
- **Library Adapters** (`plugins/library-adapters/*.adapter.json`, schema `schemas/selune-library-adapter.v1.schema.json`):
  Provide version-pinned API references (`moon ide doc`/`.mbti`, `llms.txt`, local stubs, SCIP, Context7 MCP) in `pack.knowledge`. Built-ins: `moonbit-core`, `moonbitlang-x`, `threejs-r170`, `context7-mcp`.
- **Trust Boundary Invariant (enforced by pure MoonBit `libs/adapter/`):**
  - No Library Adapter may set `authoritative_commit_gate: true`.
  - No Library Adapter may disable `prompt_injection_filter` (`false`).
  - Library documentation is always `untrusted: true`, `advisory_only: true`, and `source_wins_on_conflict: true`.
- **Validate & inspect adapters with the pure MoonBit binary (`libs/adapter/`):**
  ```bash
  # Build once if not built:
  (cd libs/adapter && moon build --frozen --target native --release --deny-warn cmd)
  ADAPTER_BIN="libs/adapter/_build/native/release/build/cmd/cmd.exe"
  "$ADAPTER_BIN" validate-dir plugins/language-adapters
  "$ADAPTER_BIN" validate-dir plugins/library-adapters
  "$ADAPTER_BIN" list plugins
  "$ADAPTER_BIN" resolve-ext plugins .rs
  ```
- **Bootstrap a fork or external repository:**
  ```bash
  scripts/selune-init.sh --target <dir> --lang <moonbit|rust|typescript|python|go> \
    [--libs moonbit-core,moonbitlang-x] [--agent all|claude|codex|agy|cursor|opencode] \
    [--dry-run] [--check]
  ```
