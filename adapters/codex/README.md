# Selûne adapter for OpenAI Codex CLI (`codex`)

Repository auto-discovery, PreToolUse safety hooks, and Codex 0.134+ top-level lane profiles for OpenAI Codex CLI on Selûne (MoonBit 1.0 RC3, `28fdeb4c`, `mars1 1.1.0`). For one-call multi-cell workspace setup, run [`skills/bootstrap/SKILL.md`](../../skills/bootstrap/SKILL.md).

## What gets installed

| Path | Role |
|---|---|
| `.codex/config.toml` | Wires optional `[mcp_servers.selune]` (`required = false`, `--principal-role publisher`), `[sandbox_workspace_write]` (`network_access = false`), `project_doc_max_bytes = 32768`, and `project_root_markers = [".git"]`. |
| `.codex/hooks.json` | Registers a `PreToolUse` hook (`Bash\|apply_patch\|Write\|Edit`) that calls `./scripts/selune-guard-held-out.sh`. |
| `.codex/profiles/selune-audit.config.toml` | Top-level read-only verification profile (`sandbox_mode = "read-only"`). |
| `.codex/profiles/selune-impl.config.toml` | Top-level offline implementation profile (`sandbox_mode = "workspace-write"`, `network_access = false`). |
| `.codex/profiles/selune-quick.config.toml` | Top-level low-effort fast check profile (`model_reasoning_effort = "low"`). |
| `scripts/selune-guard-held-out.sh` | Portable PreToolUse guard that blocks `held_out_tests/` mutations and `obligations.mars` tampering. |

## Install and verify

```bash
# Install into a repository (does not modify ~/.codex unless --install-profiles is passed)
./adapters/codex/install.sh --target /path/to/repo

# Install into a repository AND copy the 3 lane profiles into ~/.codex/
./adapters/codex/install.sh --target /path/to/repo --install-profiles

# Dry-run preview
./adapters/codex/install.sh --target /path/to/repo --dry-run

# Verify installation
./adapters/codex/install.sh --target /path/to/repo --check
```

## MCP wiring

`.codex/config.toml` registers `selune` with `required = false`, so a missing Node runtime never aborts unrelated runs. To register it with the CLI instead:

```bash
codex mcp add selune -- node libs/mcp/bin/agentic-mcp.mjs --transport stdio --principal-role publisher
codex mcp list
```

## Lane profiles (Codex 0.134+ top-level rule)

Codex 0.134.0 and later no longer read `[profiles.<name>]` tables inside `config.toml`. `-p <NAME>` layers `~/.codex/<NAME>.config.toml`, which uses top-level keys only.

```bash
# Copy the installed repo profiles into ~/.codex/ (or pass --install-profiles to install.sh):
cp .codex/profiles/selune-*.config.toml ~/.codex/

# Read-only verification lane (ephemeral, no session bloat)
codex exec -p selune-audit --ephemeral "Verify ./bin/selune mars self-test, ./bin/selune warden gate, and ./bin/selune hygiene" < /dev/null

# Offline implementation lane
codex exec -p selune-impl --ephemeral "Implement feature X, then run ./bin/selune mbti-refresh and ./bin/selune hygiene" < /dev/null
```

## Rules (`AGENTS.md` 32 KiB limit) and skills (`$selune`, `$bootstrap`)

- Codex loads `~/.codex/AGENTS.md`, then `AGENTS.md` (or `AGENTS.override.md`) from the repo root down to cwd, and stops at `project_doc_max_bytes = 32768`, the 32 KiB instruction budget. Keep the repository `AGENTS.md` short so the core Selûne invariants are never truncated.
- Codex scans `.agents/skills/<name>/SKILL.md` and `skills/<name>/SKILL.md` from cwd up to `.git` to discover skills. Invoke the Selûne workflow skill with `$selune` and the RC3 multi-cell setup skill ([`skills/bootstrap/SKILL.md`](../../skills/bootstrap/SKILL.md)) with `$bootstrap`.

## Project trust, hook-hash trust, Warden gates and `--ephemeral`

- Codex loads project `.codex/config.toml` and `.codex/hooks.json` only when the repository path is marked `trust_level = "trusted"` under `[projects."<abs-path>"]` in `~/.codex/config.toml`. Trust individual repos, not `$HOME` or `/tmp` as a whole.
- Codex hashes every non-managed hook in `.codex/hooks.json` and skips it until you review and trust it with `/hooks`. After you edit a hook script or `hooks.json`, stop the running Codex sessions and trust the updated hash again in `/hooks` (or pass `--dangerously-bypass-hook-trust` for vetted one-off CI automation).
- Keep `.codex/hooks.json` `PreToolUse` fast on `./scripts/selune-guard-held-out.sh`. Before committing or closing a lane, run `./bin/selune doctor --strict-tier 1 --json`, `./bin/selune mars self-test` (`mars1 1.1.0`), `./bin/selune mbti-refresh`, `./bin/selune warden gate`, and `./bin/selune hygiene` (add `--full` for Halmos prose linting). If you add an opt-in `Stop` hook running `[ -x ./bin/selune ] && ./bin/selune warden gate`, re-approve the updated `.codex/hooks.json` hash via `/hooks`.
- Always pass `--ephemeral` on automated or CI lanes so they do not grow `~/.codex/sessions/` and the local thread databases.
