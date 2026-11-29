# Selûne Adapter for Meta Muse Code CLI (`muse`)

Native repository hooks, hardened user settings template, and custom permission profile for **Meta Muse Code CLI**.

## What Gets Installed

| Path | Role |
|---|---|
| `.muse/hooks.json` | Project `PreToolUse` hook calling `./scripts/selune-guard-held-out.sh` (runs outside the OS sandbox with a cleared allowlisted environment). |
| `adapters/muse/settings.json` | User settings template (`~/.config/muse/settings.json`) with `"schema_version": 1`, `"contributor_mode_enabled": false`, and optional stdio `selune` MCP wiring. |
| `adapters/muse/permission-profile.json` | Permission profile extending `:ask-me` that denies `**/*.pem`, `.env*`, and writes to `held_out_tests/**`. |
| `scripts/selune-guard-held-out.sh` | Zero-Python portable `PreToolUse` guard designed for Muse's cleared-environment hook runner. |

## Security Note: Why `.agents/memory/MEMORY.md` Is Intentionally Omitted

Muse Code loads `<repo>/.agents/memory/MEMORY.md` **even in untrusted workspaces**, whereas `AGENTS.md`, project skills, and `.muse/hooks.json` wait for workspace trust. Committing `.agents/memory/MEMORY.md` into a public repository creates an untrusted-checkout prompt-injection surface. Selûne intentionally **does not** create `.agents/memory/MEMORY.md`, and `adapters/muse/install.sh --check` fails if that file is present.

## Install & Verify

```bash
# Install into a target repository or fork
./adapters/muse/install.sh --target /path/to/repo

# Dry-run preview
./adapters/muse/install.sh --target /path/to/repo --dry-run

# Verify installation (also asserts .agents/memory/MEMORY.md is absent)
./adapters/muse/install.sh --target /path/to/repo --check
```

## Required User Settings (`schema_version: 1` & `mode: "optional"`)

Merge `adapters/muse/settings.json` into `~/.config/muse/settings.json`:

- **`"schema_version": 1`** is mandatory — omitting it causes every `muse` command to fail with `malformed settings file`.
- **`"contributor_mode_enabled": false`** opts out of Contributor mode (which otherwise routes traffic to `-contributor` models that permit training on prompts and repository code). Always reinforce with `--contributor-mode off` or `MUSE_CONTRIBUTOR_MODE=0`.
- **`"mode": "optional"`** on `mcp_servers.selune` prevents a missing Node runtime or offline environment from aborting the entire run (Muse's default MCP mode is `required`). Note that MCP tools run outside the OS sandbox.

## Trust, Sandbox Network & Lane Invocation

- **Single-run trust (`--trust-workspace`) vs persistent `~/.config/muse/trust.json`**: Muse trust is exact-root only (trusting a parent directory does not trust child repositories). Prefer `--trust-workspace` per lane rather than adding broad paths to `trust.json`, and never pass `--trust-workspace` on an unreviewed third-party PR or fork.
- **Offline sandbox (`--sandbox-network restricted`)**: Blocks child-process egress inside bubblewrap (Linux) or Seatbelt (macOS). Inside the workspace sandbox, `.git`, `.muse`, and `.agents` stay read-only.
- **Cleared-env outside-sandbox hooks**: `.muse/hooks.json` executes outside the sandbox with a stripped environment. `scripts/selune-guard-held-out.sh` relies only on POSIX bash and `/usr/bin/jq`, never makes network calls, and never reads `$HOME`.

```bash
# Safe interactive session
muse --contributor-mode off --sandbox-network restricted --trust-workspace

# Offline headless verification lane (no session log written)
MUSE_NO_AUTO_UPDATE=1 muse exec --json \
  --workspace "$(pwd)" --trust-workspace \
  --approval-mode never --contributor-mode off \
  --sandbox-network restricted --no-session-log \
  --disable-write \
  --prompt "Run ./bin/selune mars self-test and report exact 10-value evidence statuses." < /dev/null
```

## Inspecting Skills & Validating Plugins

```bash
muse skills list              # Confirm discovered skills (32 KiB combined catalog budget)
muse plugins validate .       # Validate local plugin/extension manifests
```
