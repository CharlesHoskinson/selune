# Selûne Library Plugin Adapters (`selune-library-adapter/1`)

Library Plugin Adapters supply version-pinned third-party API references (`moon ide doc` / `.mbti`, `llms.txt`, local `.d.ts`/`.pyi` stubs, SCIP indexes, or Context7 MCP) to help agents write idiomatic code without hallucinating APIs.

## Built-in Library Adapters

| Adapter | Library | Version Pin | Languages | Source Kind | Offline Capable |
|---|---|---|---|---|---|
| `moonbit-core.adapter.json` | `moonbitlang/core` | `1.0.0-rc1+3c0520448` | `moonbit` | `compiler_mbti` | Yes |
| `moonbitlang-x.adapter.json` | `moonbitlang/x` | `0.5.9` (SHA-256 pinned) | `moonbit` | `compiler_mbti` | Yes |
| `threejs-r170.adapter.json` | `three` | `0.170.0` | `typescript`, `javascript` | `hybrid` (`llms_txt` + `local_stubs`) | Partial (stubs offline) |
| `context7-mcp.adapter.json` | `context7` | `per-query-version-pinned` | `*` (all) | `context7_mcp` | No |

## Non-Negotiable Trust Boundary Invariant

Every Library Adapter manifest MUST enforce and pass both Draft 2020-12 JSON Schema (`schemas/selune-library-adapter.v1.schema.json`) and the pure MoonBit validator (`libs/adapter`):

- `trust_boundary.authoritative_commit_gate`: **MUST be `false`** (library docs can NEVER approve, waive, or block a Selûne commit gate).
- `trust_boundary.prompt_injection_filter`: **MUST be `true`** (external docs may contain adversarial text and MUST be quarantined as inert data).
- `trust_boundary.untrusted`: **MUST be `true`**.
- `trust_boundary.advisory_only`: **MUST be `true`**.
- `trust_boundary.source_wins_on_conflict`: **MUST be `true`** (compiler facts and local source always override third-party docs).
- `trust_boundary.context_pack_channel`: **MUST be `"knowledge"`** (never mixed into `pack.authoritative`).
- `trust_boundary.provenance`: may NEVER claim `formal_evidence` or `compiler_resolved`.

Any manifest violating these rules is rejected by `libs/adapter` with a hard `TRUST_BOUNDARY_*` failure. See [`docs/FORK-AND-PLUGIN-ADAPTERS.md`](../../docs/FORK-AND-PLUGIN-ADAPTERS.md) for details.
