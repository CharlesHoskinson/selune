# Selûne adapter for xAI Grok CLI (`grok`)

Repository auto-discovery files and an installable bundle for xAI Grok CLI (Grok Build) on Selûne (MoonBit 1.0 RC3, `28fdeb4c`, `mars1 1.1.0`). For one-call multi-cell workspace setup, run [`skills/bootstrap/SKILL.md`](../../skills/bootstrap/SKILL.md).

## What gets installed

| Path | Role |
|---|---|
| `.grok/config.toml` | Project-allowlisted keys only (`[mcp]`, `[mcp_servers.selune]` with `--principal-role publisher`, `[permission]`). |
| `.grok/hooks/selune-guard.json` | Registers `./scripts/selune-guard-held-out.sh` as a `PreToolUse` hook protecting `held_out_tests/` and `obligations.mars`. |
| `.grok/personas/selune-builder.md` | Staged semantic builder persona (`context build`, then `propose`, `validate`, and `commit`). |
| `.grok/personas/selune-auditor.md` | Read-only verification persona that enforces the 10-value evidence vocabulary. |
| `.grok/workflows/selune_verify.rhai` | Background verification workflow (`meta.name = "selune_verify"` matching filename). |
| `scripts/selune-guard-held-out.sh` | Portable PreToolUse guard that protects `held_out_tests/` and `obligations.mars`. |

## Install and verify

```bash
# Install into the current repository or any fork/downstream repo
./adapters/grok/install.sh --target /path/to/repo

# Preview without writing
./adapters/grok/install.sh --target /path/to/repo --dry-run

# Verify installed files
./adapters/grok/install.sh --target /path/to/repo --check
```

## Inspecting discovery and MCP wiring

Run these commands in the repository root to see what Grok loads:

```bash
grok inspect          # Shows active config, rules, skills, personas, and hooks
grok mcp              # Lists connected MCP servers, including `selune`
```

Project `.grok/config.toml` allows only `[mcp_servers]`, `[plugins]`, `[permission]`, and `[mcp] max_output_bytes`, so user-level settings (`[models]`, `[memory]`, `[cli]`) belong in `$GROK_HOME/config.toml`, not in the repo file.

## Sandbox profiles and lane flags

Use the tightest sandbox profile that fits the task:

| Profile | Command | Filesystem | Child network |
|---|---|---|---|
| `workspace` | `grok --sandbox workspace --no-memory` | Writes confined to cwd, `~/.grok`, `/tmp`, `/var/tmp` | Allowed |
| `read-only` | `grok --sandbox read-only --no-memory` | Repo read-only; writes only to `~/.grok` and temp dirs | Blocked (Linux) |
| `strict` | `grok --sandbox strict --no-memory` | Reads limited to cwd and system paths; writes to cwd and temp dirs | Blocked (Linux) |

### Memory isolation for automated lanes

Always disable cross-session memory in automated lanes, so temporary lane state never writes into the interactive `$GROK_HOME/memory/`:

```bash
export GROK_MEMORY=0
grok --sandbox workspace --no-memory --always-approve --no-subagents --no-auto-update \
  -p "Verify libs/cli with ./bin/selune test cli" --output-format json < /dev/null
```

`--always-approve` (equivalent to `--permission-mode bypassPermissions`) skips interactive approval prompts for headless or trusted lanes. `[permission] deny` rules in `.grok/config.toml` and `PreToolUse` hooks still apply under `--always-approve`.

## Trust and hooks

First-time project hooks and repo-local MCP servers require unified folder trust. Run `/hooks-trust` in the TUI (or pass `--trust`) to record trust in `~/.grok/trusted_folders.toml`.

## Running the bundled workflow

In the interactive Grok TUI:

```text
/workflow selune_verify
/workflow selune_verify {"target":"cli"}
/workflow runs
```

Grok discovers project workflows from `.grok/workflows/*.rhai` using `meta.name`, so keep the filename `selune_verify.rhai` aligned with `meta.name = "selune_verify"`. In a Selûne checkout, `selune_verify.rhai` runs `./bin/selune doctor --json`, `./bin/selune test`, `./bin/selune mars self-test` (`mars1 1.1.0`), `./bin/selune warden gate`, `./bin/selune hygiene`, and `./bin/selune wiki lint` in read-only mode.

## Bootstrap, Warden, and Pre-Commit Hygiene Gates

Keep `.grok/hooks/selune-guard.json` `PreToolUse` focused on `./scripts/selune-guard-held-out.sh` (`< 15s`). Use [`skills/bootstrap/SKILL.md`](../../skills/bootstrap/SKILL.md) for multi-cell session setup. Before committing from `selune-builder` or signing off from `selune-auditor`, run:

```bash
./bin/selune doctor --strict-tier 1 --json   # Verify RC3 Tier 0/1 toolchain pins
./bin/selune mars self-test                  # Verify mars1 1.1.0 (mars 1.0 and mars 1.1)
./bin/selune mbti-refresh --dry-run          # Refresh stale pkg.generated.mbti packages only
./bin/selune warden gate                     # Fail-closed Warden gate (0 CRITICAL/HIGH)
./bin/selune hygiene                         # Unified Warden + MARS + Wiki/SIM gate (--full adds Halmos lint)
```
