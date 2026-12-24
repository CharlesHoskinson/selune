# GEMINI.md — Selûne (MoonBit 1.0 RC3 Agentic Programming Platform)

Canonical repository instructions live in [`AGENTS.md`](AGENTS.md). Antigravity CLI (`agy`) also auto-discovers the native Selûne plugin bundle at `.agents/plugins/selune/` (rules, progressive-disclosure skill, stdio MCP wiring, and `PreToolUse` safety hook). Workspace baseline at `28fdeb4c`: MoonBit 1.0 RC3 (`v1.0.0-rc3+59b6157b9`), `52` `libs/` directories (`51` MoonBit modules + native `libs/crypto_jasmin`), `84` tracked `moon.mod` modules, and `10` core + `3` plugin skills.

## Primary Commands

- `./bin/selune doctor` — probe Tier 0/1/2 toolchain and `toolchain.lock` (`--strict-tier 1 --json` for bootstrap preflight)
- `./bin/selune update <scan|candidate|vet|pin|hold|freshness|validate-receipt>` — update program (`UPD-001`..`UPD-010`)
- `./bin/selune test [lib]` — run `moon test --frozen --deny-warn`
- `./bin/selune prove [pkg]` — run `moon prove` formal proof checks
- `./bin/selune mars check <obligations.mars> --fresh` — native MoonBit MARS compiler & obligation checker (`mars1 1.1.0`, accepts `mars 1.0` and `mars 1.1` modules; `./bin/selune mars self-test`)
- `./bin/selune dbos plan KIND SUITE REVISION RUN_ID` — print an offline workflow plan without starting workers
- `./bin/selune coordinator {init,lint,status,backfill,audit}` — typed multi-cell coordinator gameplan and `WD-COORD-001..008` auditor
- `./bin/selune halmos-lint [--strict] <paths...>` — pure-MoonBit Halmos prose and diagram linter
- `./bin/selune warden init` / `./bin/selune warden tick --json` / `./bin/selune warden gate` — persistent Warden watcher (multi-cell sessions start with [`skills/bootstrap/SKILL.md`](skills/bootstrap/SKILL.md))
- `./bin/selune agentic <args...>` — staged semantic CLI (wired over MCP as `selune` in `.agents/plugins/selune/mcp_config.json`)
- `./bin/selune wiki lint` / `./bin/selune wiki query "<term>"` — maintain and query `llm-wiki/`

## Non-Negotiable Invariants

1. **Compiler facts first.** Use `selune` MCP semantic tools (`agentic_context_build`, `agentic_find`, `agentic_impact`, `agentic_evidence`) and `moon ide` before grepping whole files.
2. **Held-out tests and MARS obligations are immutable.** Never edit, create, or delete files under `held_out_tests/`, and never hand-edit status/verdict fields in `obligations.mars`. Enforced by `.agents/plugins/selune/hooks.json` -> `./guard-held-out.sh`.
3. **Exact 10-value evidence vocabulary.** Report only `proved`, `passed`, `failed`, `disproved`, `counterexample`, `timeout`, `unknown`, `unsupported`, `cancelled`, or `tool-error`. Never upgrade `timeout`, `unknown`, `unsupported`, `cancelled`, or `tool-error` to `passed` or `proved`.
4. **Zero Python in the Selûne platform.** Zero Python files are tracked in the platform implementation and runtime (`libs/`, `bin/`, `scripts/`, `skills/`, `spec/`, `games/`, `beta-app/`, `benchmark/`, `mars-site/`, `site/`). Platform code is MoonBit (plus native Jasmin/C11 crypto modules and thin shell/JS wrappers where required). Ten optional offline Blender `bpy` authoring scripts live in `tools/jenevelle-v4-blender/` under an explicit `WD-PY-001` exemption, and `plugins/language-adapters/` retains a Python language adapter.
