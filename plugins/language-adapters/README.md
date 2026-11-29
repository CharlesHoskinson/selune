# Selûne Language Plugin Adapters (`selune-language-adapter/1`)

Language Plugin Adapters teach Selûne how to index, fingerprint, edit, and verify code written in MoonBit or other programming languages without weakening Selûne's semantic invariants.

## Built-in Language Adapters

| Adapter | Language | Extensions | Trust Tier | Fact Extractor | LSP |
|---|---|---|---|---|---|
| `moonbit.adapter.json` | `moonbit` | `.mbt`, `.mbti` | `tier_a_compiler` | `libs/cli/bin/agentic publish` | `moon-lsp --stdio` + `moon ide` |
| `rust.adapter.json` | `rust` | `.rs` | `tier_b_lsp_scip` | `rust-analyzer scip .` | `rust-analyzer` |
| `typescript.adapter.json` | `typescript` | `.ts`, `.tsx`, `.mts`, `.cts` | `tier_b_lsp_scip` | `scip-typescript index` | `typescript-language-server --stdio` |
| `python.adapter.json` | `python` | `.py`, `.pyi` | `tier_b_lsp_scip` | `scip-python index .` | `ty server` |
| `go.adapter.json` | `go` | `.go` | `tier_b_lsp_scip` | `scip-go` | `gopls serve` |

## Contract Rules

Every manifest in this directory MUST validate against both:
1. Draft 2020-12 JSON Schema: [`schemas/selune-language-adapter.v1.schema.json`](../../schemas/selune-language-adapter.v1.schema.json)
2. Pure MoonBit native validator: `libs/adapter` (`validate-dir plugins/language-adapters`)

Key invariants:
- **Explicit `trust_tier`**: `tier_a_compiler`, `tier_b_lsp_scip`, or `tier_c_treesitter`. A `tier_c_treesitter` adapter may never claim `compiler_resolved` provenance.
- **Explicit `identity_mapping`**: every adapter declares deterministic `logical_def_id` (`def:...`), `interface_digest` (`if:sha256:`), and `body_digest` (`body:sha256:`).
- **Non-upgradable Sec 8 evidence**: `no_silent_upgrades: true` with strict mappings for `fail_status: "failed"`, `timeout_status: "timeout"`, and `missing_tool_status: "tool-error"`.

See [`docs/FORK-AND-PLUGIN-ADAPTERS.md`](../../docs/FORK-AND-PLUGIN-ADAPTERS.md) for how to author and register a new language adapter.
