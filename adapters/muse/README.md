# Selûne adapter for Meta Muse Code CLI (`muse`)

Repository hooks, a hardened user settings template, and a custom permission profile for Meta Muse Code CLI on Selûne (MoonBit 1.0 RC3, `28fdeb4c`, `mars1 1.1.0`). For one-call multi-cell workspace setup, run [`skills/bootstrap/SKILL.md`](../../skills/bootstrap/SKILL.md).

## What gets installed

| Path | Role |
|---|---|
| `.muse/hooks.json` | Project `PreToolUse` hook that calls `./scripts/selune-guard-held-out.sh` (runs outside the OS sandbox with a cleared allowlisted environment). |
| `.muse/settings.json` | Active Muse settings (`"schema_version": 1`, `"contributor_mode_enabled": false`, and optional stdio `selune` MCP wiring with `--principal-role publisher`; preserves unrelated user keys on merge; `.muse/settings.template.json` is also written for reference). |
| `.muse/permission-profile.json` | Permission profile extending `:ask-me` that denies `**/*.pem`, `.env*`, and writes to `held_out_tests/**`. |
| `scripts/selune-guard-held-out.sh` | Zero-Python portable `PreToolUse` guard built for Muse's cleared-environment hook runner. |

## Security note: why `.agents/memory/MEMORY.md` is omitted

Muse Code loads `<repo>/.agents/memory/MEMORY.md` even in untrusted workspaces, while `AGENTS.md`, project skills, and `.muse/hooks.json` wait for workspace trust. A `.agents/memory/MEMORY.md` committed to a public repository is a prompt-injection surface for every untrusted checkout. Selûne does not create `.agents/memory/MEMORY.md`, and `adapters/muse/install.sh --check` fails if that file is present.

## Install and verify

```bash
# Install into a target repository or fork
./adapters/muse/install.sh --target /path/to/repo

# Dry-run preview
./adapters/muse/install.sh --target /path/to/repo --dry-run

# Verify installation (also asserts .agents/memory/MEMORY.md is absent)
./adapters/muse/install.sh --target /path/to/repo --check
```

## Required user settings (`schema_version: 1` and `mode: "optional"`)

Merge `adapters/muse/settings.json` into `~/.config/muse/settings.json`:

- `"schema_version": 1` is mandatory. Without it, every `muse` command fails with `malformed settings file`.
- `"contributor_mode_enabled": false` opts out of Contributor mode, which otherwise routes traffic to `-contributor` models that permit training on prompts and repository code. Always add `--contributor-mode off` or `MUSE_CONTRIBUTOR_MODE=0` as well.
- `"mode": "optional"` on `mcp_servers.selune` stops a missing Node runtime or an offline environment from aborting the entire run (Muse's default MCP mode is `required`). MCP tools run outside the OS sandbox.

## Trust, sandbox network and lane invocation

- Muse trust is exact-root only: trusting a parent directory does not trust its child repositories. Use single-run trust (`--trust-workspace`) per lane instead of adding broad paths to the persistent `~/.config/muse/trust.json`, and never pass `--trust-workspace` on an unreviewed third-party PR or fork.
- The offline sandbox (`--sandbox-network restricted`) blocks child-process egress inside bubblewrap (Linux) or Seatbelt (macOS). Inside the workspace sandbox, `.git`, `.muse`, and `.agents` stay read-only.
- `.muse/hooks.json` runs outside the sandbox with a cleared, stripped environment. `scripts/selune-guard-held-out.sh` relies only on POSIX bash and `/usr/bin/jq`, never makes network calls, and never reads `$HOME`.

```bash
# Safe interactive session
muse --contributor-mode off --sandbox-network restricted --trust-workspace

# Offline headless verification lane (no session log written)
MUSE_NO_AUTO_UPDATE=1 muse exec --json \
  --workspace "$(pwd)" --trust-workspace \
  --approval-mode never --contributor-mode off \
  --sandbox-network restricted --no-session-log \
  --disable-write \
  --prompt "Run ./bin/selune mars self-test, ./bin/selune warden gate, and ./bin/selune hygiene, and report exact 10-value evidence statuses." < /dev/null
```

## Bootstrap, Warden, and Pre-Commit Hygiene Gates

Keep `.muse/hooks.json` `PreToolUse` strictly on `./scripts/selune-guard-held-out.sh`, because Muse executes project hooks outside the sandbox with a stripped `PATH` (without `$HOME/.moon/bin`). Use [`skills/bootstrap/SKILL.md`](../../skills/bootstrap/SKILL.md) for multi-cell session setup. Before committing or cutting a freeze inside a Selûne checkout, run Selûne's native RC3 gates in the workspace shell:

```bash
./bin/selune doctor --strict-tier 1 --json   # Verify RC3 Tier 0/1 toolchain pins
./bin/selune mars self-test                  # Verify mars1 1.1.0 (mars 1.0 and mars 1.1)
./bin/selune mbti-refresh --dry-run          # Preview stale pkg.generated.mbti packages
./bin/selune warden gate                     # Fail-closed Warden gate (0 CRITICAL/HIGH)
./bin/selune hygiene                         # Unified Warden + MARS + Wiki/SIM gate (--full adds Halmos lint)
```

## Inspecting skills and validating plugins

```bash
muse skills list              # Confirm discovered skills (32 KiB combined catalog budget)
muse plugins validate .       # Validate local plugin/extension manifests
```
