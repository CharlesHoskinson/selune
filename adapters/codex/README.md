# Selûne Adapter for OpenAI Codex CLI (`codex`)

Native repository auto-discovery, PreToolUse safety hooks, and Codex 0.134+ top-level lane profiles for **OpenAI Codex CLI**.

## What Gets Installed

| Path | Role |
|---|---|
| `.codex/config.toml` | Wires optional `[mcp_servers.selune]` (`required = false`), `[sandbox_workspace_write]` (`network_access = false`), `project_doc_max_bytes = 32768`, and `project_root_markers = [".git"]`. |
| `.codex/hooks.json` | Registers `PreToolUse` hook (`Bash\|apply_patch\|Write\|Edit`) calling `./scripts/selune-guard-held-out.sh`. |
| `adapters/codex/profiles/selune-audit.config.toml` | Top-level read-only verification profile (`sandbox_mode = "read-only"`). |
| `adapters/codex/profiles/selune-impl.config.toml` | Top-level offline implementation profile (`sandbox_mode = "workspace-write"`, `network_access = false`). |
| `adapters/codex/profiles/selune-quick.config.toml` | Top-level low-effort fast check profile (`model_reasoning_effort = "low"`). |
| `scripts/selune-guard-held-out.sh` | Portable PreToolUse guard blocking `held_out_tests/` mutations and `obligations.mars` tampering. |

## Install & Verify

```bash
# Install into a repository
./adapters/codex/install.sh --target /path/to/repo

# Dry-run preview
./adapters/codex/install.sh --target /path/to/repo --dry-run

# Verify installation
./adapters/codex/install.sh --target /path/to/repo --check
```

## MCP Wiring

`.codex/config.toml` automatically registers `selune` with `required = false` so a missing Node runtime never aborts unrelated runs. To register it via CLI instead:

```bash
codex mcp add selune -- node libs/mcp/bin/agentic-mcp.mjs --transport stdio
codex mcp list
```

## Lane Profiles (Codex 0.134+ Top-Level Rule)

Since Codex 0.134.0, `[profiles.<name>]` tables inside `config.toml` are no longer read. Instead, `-p <NAME>` layers `~/.codex/<NAME>.config.toml` using **top-level keys only**.

```bash
cp adapters/codex/profiles/selune-*.config.toml ~/.codex/

# Read-only verification lane (ephemeral, no session bloat)
codex exec -p selune-audit --ephemeral "Verify ./bin/selune mars self-test" < /dev/null

# Offline implementation lane
codex exec -p selune-impl --ephemeral "Implement feature X" < /dev/null
```

## Rules (`AGENTS.md` 32 KiB Limit) & Skills (`$selune`)

- **32 KiB instruction budget**: Codex loads `~/.codex/AGENTS.md` followed by `AGENTS.md` (or `AGENTS.override.md`) walking from repo root down to cwd, stopping at `project_doc_max_bytes = 32768`. Keep repository `AGENTS.md` concise so core Selûne invariants are never truncated.
- **Skills discovery**: Codex automatically scans `.agents/skills/<name>/SKILL.md` from cwd up to `.git`. Invoke the Selûne workflow skill explicitly in any prompt with `$selune`.

## Project Trust, Hook-Hash Trust & `--ephemeral`

1. **Project trust**: Codex loads project `.codex/config.toml` and `.codex/hooks.json` **only** when the repository path is marked `trust_level = "trusted"` under `[projects."<abs-path>"]` in `~/.codex/config.toml`. Trust individual repos rather than trusting `$HOME` or `/tmp` wholesale.
2. **Hook-hash trust**: Every non-managed hook in `.codex/hooks.json` is hashed and skipped until you review and trust it via `/hooks`. After editing a hook script or `hooks.json`, stop running Codex sessions and re-trust the updated hash in `/hooks` (or pass `--dangerously-bypass-hook-trust` for vetted one-off CI automation).
3. **Ephemeral lanes (`--ephemeral`)**: Always pass `--ephemeral` on automated or CI lanes to avoid growing `~/.codex/sessions/` and local thread databases.
