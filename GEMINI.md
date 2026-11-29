# GEMINI.md — Selûne (MoonBit 1.0 RC1 Agentic Programming Platform)

Canonical repository instructions live in `AGENTS.md`. Antigravity CLI (`agy`) also auto-discovers the native Selûne plugin bundle at `.agents/plugins/selune/` (rules, progressive-disclosure skill, stdio MCP wiring, and `PreToolUse` safety hook).

## Primary Commands

- `./bin/selune doctor` — probe Tier 0/1/2 toolchain and `toolchain.lock`
- `./bin/selune test [lib]` — run `moon test --frozen --deny-warn`
- `./bin/selune prove [pkg]` — run `moon prove` formal proof checks
- `./bin/selune mars check <obligations.mars> --fresh` — pure-MoonBit MARS 1.0 compiler & obligation verifier (`./bin/selune mars self-test`)
- `./bin/selune agentic <args...>` — staged semantic CLI (wired over MCP as `selune` in `.agents/plugins/selune/mcp_config.json`)
- `./bin/selune wiki lint` / `./bin/selune wiki query "<term>"` — maintain and query `llm-wiki/`

## Non-Negotiable Invariants

1. **Compiler facts first.** Use `selune` MCP semantic tools (`agentic_context_build`, `agentic_find`, `agentic_impact`, `agentic_evidence`) and `moon ide` before grepping whole files.
2. **Held-out tests and MARS obligations are immutable.** Never edit, create, or delete files under `held_out_tests/`, and never hand-edit status/verdict fields in `obligations.mars`. Enforced by `.agents/plugins/selune/hooks.json` -> `./guard-held-out.sh`.
3. **Exact 10-value evidence vocabulary.** Report only `proved`, `passed`, `failed`, `disproved`, `counterexample`, `timeout`, `unknown`, `unsupported`, `cancelled`, or `tool-error`. Never upgrade weaker statuses to `passed` or `proved`.
4. **Zero Python in committed code.** Platform code is MoonBit (plus thin shell/JS wrappers where strictly required).
