# Selûne language plugin adapters (`selune-language-adapter/1`)

Language plugin adapters teach Selûne (MoonBit 1.0 RC3, `28fdeb4c`) how to index, fingerprint, edit, and verify code written in MoonBit or other programming languages without weakening Selûne's semantic invariants. Multi-cell workspace setup runs adapter detection before Warden Tick 0 via [`skills/bootstrap/SKILL.md`](../../skills/bootstrap/SKILL.md).

## Built-in language adapters

| Adapter | Language | Extensions | Trust tier | Fact extractor | LSP |
|---|---|---|---|---|---|
| `moonbit.adapter.json` | `moonbit` | `.mbt`, `.mbti` | `tier_a_compiler` | `./bin/selune agentic publish` (`libs/cli/bin/agentic publish`) | `moon-lsp --stdio` + `moon ide` |
| `rust.adapter.json` | `rust` | `.rs` | `tier_b_lsp_scip` | `rust-analyzer scip .` | `rust-analyzer` |
| `typescript.adapter.json` | `typescript` | `.ts`, `.tsx`, `.mts`, `.cts` | `tier_b_lsp_scip` | `scip-typescript index` | `typescript-language-server --stdio` |
| `python.adapter.json` | `python` | `.py`, `.pyi` | `tier_b_lsp_scip` | `scip-python index .` | `ty server` |
| `go.adapter.json` | `go` | `.go` | `tier_b_lsp_scip` | `scip-go` | `gopls serve` |

Note on platform scope: Selûne's platform runtime and implementation directories (`libs/`, `bin/`, `scripts/`, `skills/`, `spec/`, `games/`, `beta-app/`, `benchmark/`, `mars-site/`, `site/`) track zero Python files. This directory retains `python.adapter.json` so Selûne can index and verify external Python repositories.

## Contract rules

Every manifest in this directory MUST validate against both:
1. Draft 2020-12 JSON Schema: [`schemas/selune-language-adapter.v1.schema.json`](../../schemas/selune-language-adapter.v1.schema.json)
2. Native MoonBit validator: `./bin/selune adapter validate-dir plugins/language-adapters` (`libs/adapter`)

Invariants:
- `trust_tier` is explicit: `tier_a_compiler`, `tier_b_lsp_scip`, or `tier_c_treesitter`. A `tier_c_treesitter` adapter may never claim `compiler_resolved` provenance.
- `identity_mapping` is explicit: every adapter declares deterministic `logical_def_id` (`def:...`), `interface_digest` (`if:sha256:`), and `body_digest` (`body:sha256:`).
- Sec 8 evidence is non-upgradable and aligned with `mars1 1.1.0` (`./bin/selune mars`): `no_silent_upgrades: true` with strict mappings for `fail_status: "failed"`, `timeout_status: "timeout"`, and `missing_tool_status: "tool-error"`.

See [`docs/FORK-AND-PLUGIN-ADAPTERS.md`](../../docs/FORK-AND-PLUGIN-ADAPTERS.md) for how to author and register a new language adapter.
