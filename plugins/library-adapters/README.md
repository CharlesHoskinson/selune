# Selûne library plugin adapters (`selune-library-adapter/1`)

Library plugin adapters supply version-pinned third-party API references (`moon ide doc` / `.mbti`, `llms.txt`, local `.d.ts`/`.pyi` stubs, SCIP indexes, or Context7 MCP) for Selûne on MoonBit 1.0 RC3 (`28fdeb4c`), so agents write idiomatic code without hallucinating APIs. Toolchain pins in `toolchain.lock` are checked during preflight by `./bin/selune doctor --strict-tier 1 --json` and [`skills/bootstrap/SKILL.md`](../../skills/bootstrap/SKILL.md).

## Built-in library adapters

| Adapter | Library | Version pin | Languages | Source kind | Offline capable |
|---|---|---|---|---|---|
| `moonbit-core.adapter.json` | `moonbitlang/core` | `1.0.0-rc3+59b6157b9` | `moonbit` | `compiler_mbti` | Yes |
| `moonbitlang-x.adapter.json` | `moonbitlang/x` | `0.5.10` (SHA-256 pinned in `vendor/moonbitlang_x`) | `moonbit` | `compiler_mbti` | Yes |
| `threejs-r170.adapter.json` | `three` | `0.170.0` | `typescript`, `javascript` | `hybrid` (`llms_txt` + `local_stubs`) | Partial (stubs offline) |
| `context7-mcp.adapter.json` | `context7` | `per-query-version-pinned` | `*` (all) | `context7_mcp` | No |

## Trust boundary invariant

Every library adapter manifest MUST pass both the Draft 2020-12 JSON Schema ([`schemas/selune-library-adapter.v1.schema.json`](../../schemas/selune-library-adapter.v1.schema.json)) and the native MoonBit validator (`./bin/selune adapter validate-dir plugins/library-adapters`, `libs/adapter`):

- `trust_boundary.authoritative_commit_gate` MUST be `false`. Library docs can never approve, waive, or block a Selûne commit or `mars1 1.1.0` (`./bin/selune mars`) proof gate.
- `trust_boundary.prompt_injection_filter` MUST be `true`. External docs may contain adversarial text and MUST be quarantined as inert data.
- `trust_boundary.untrusted` MUST be `true`.
- `trust_boundary.advisory_only` MUST be `true`.
- `trust_boundary.source_wins_on_conflict` MUST be `true`. Compiler facts and local source always override third-party docs.
- `trust_boundary.context_pack_channel` MUST be `"knowledge"`, never mixed into `pack.authoritative`.
- `trust_boundary.provenance` may never claim `formal_evidence` or `compiler_resolved`.

`libs/adapter` rejects any manifest that violates these rules with a hard `TRUST_BOUNDARY_*` failure. See [`docs/FORK-AND-PLUGIN-ADAPTERS.md`](../../docs/FORK-AND-PLUGIN-ADAPTERS.md) for details.
