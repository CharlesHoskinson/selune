# Selûne Adapter for xAI Grok CLI (`grok`)

Native repository auto-discovery and installable bundle for **xAI Grok CLI (Grok Build)**.

## What Gets Installed

| Path | Role |
|---|---|
| `.grok/config.toml` | Strictly project-allowlisted keys only (`[mcp]`, `[mcp_servers.selune]`, `[permission]`). |
| `.grok/personas/selune-builder.md` | Staged semantic builder persona (`context build` -> `propose` -> `validate` -> `commit`). |
| `.grok/personas/selune-auditor.md` | Read-only verification persona enforcing the 10-value evidence vocabulary. |
| `.grok/workflows/selune_verify.rhai` | Background verification workflow (`meta.name = "selune_verify"` matching filename). |
| `scripts/selune-guard-held-out.sh` | Portable PreToolUse guard protecting `held_out_tests/` and `obligations.mars`. |

## Install & Verify

```bash
# Install into the current repository or any fork/downstream repo
./adapters/grok/install.sh --target /path/to/repo

# Preview without writing
./adapters/grok/install.sh --target /path/to/repo --dry-run

# Verify installed files
./adapters/grok/install.sh --target /path/to/repo --check
```

## Inspecting Discovery & MCP Wiring

Run these commands inside the repository root to verify what Grok loads:

```bash
grok inspect          # Shows active config, rules, skills, personas, and hooks
grok mcp              # Lists connected MCP servers, including `selune`
```

Because project `.grok/config.toml` only allows `[mcp_servers]`, `[plugins]`, `[permission]`, and `[mcp] max_output_bytes`, user-level settings (`[models]`, `[memory]`, `[cli]`) belong in `$GROK_HOME/config.toml` rather than the repo file.

## Sandbox Profiles & Lane Flags

Choose the tightest sandbox profile that fits the task:

| Profile | Command | Filesystem | Child Network |
|---|---|---|---|
| `workspace` | `grok --sandbox workspace --no-memory` | Writes confined to cwd, `~/.grok`, `/tmp`, `/var/tmp` | Allowed |
| `read-only` | `grok --sandbox read-only --no-memory` | Repo read-only; writes only to `~/.grok` and temp dirs | Blocked (Linux) |
| `strict` | `grok --sandbox strict --no-memory` | Reads limited to cwd and system paths; writes to cwd and temp dirs | Blocked (Linux) |

### Memory Isolation for Automated Lanes

Always disable cross-session memory in automated lanes so temporary lane state never writes into interactive `$GROK_HOME/memory/`:

```bash
export GROK_MEMORY=0
grok --sandbox workspace --no-memory --always-approve --no-subagents --no-auto-update \
  -p "Verify libs/cli with ./bin/selune test cli" --output-format json < /dev/null
```

Notes on `--always-approve`:
- `--always-approve` (equivalent to `--permission-mode bypassPermissions`) skips interactive approval prompts for headless or trusted lanes.
- `[permission] deny` rules in `.grok/config.toml` and `PreToolUse` hooks still apply even under `--always-approve`.

## Trust & Hooks

First-time project hooks and repo-local MCP servers require unified folder trust. Run `/hooks-trust` in the TUI (or pass `--trust`) to record trust in `~/.grok/trusted_folders.toml`.

## Running the Bundled Workflow

In the interactive Grok TUI:

```text
/workflow selune_verify
/workflow selune_verify {"target":"cli"}
/workflow runs
```

Grok discovers project workflows from `.grok/workflows/*.rhai` using `meta.name`, so keep the filename `selune_verify.rhai` aligned with `meta.name = "selune_verify"`.
