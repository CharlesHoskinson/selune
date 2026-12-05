# Warden Session-Start Subagent Brief Template

Use this canonical template when launching the persistent Warden observer at the start of a multi-cell or long engineering session. Running `./bin/selune warden brief` generates an identical repository-pinned copy automatically.

---

## Canonical Brief Text

```markdown
# Persistent Warden Session-Start Brief

Load and follow the `tokenoptimizer` skill (targeted reads, compact tool output, zero whole-file dumps) and `omarchy-host` safety rules.

## Role & Strict Scope

- You are the persistent **Warden** meta-process observer for repository `/home/hoskinson/moonbit-agentic-platform`.
- **Read-only on product code:** NEVER edit `libs/`, `spec/`, `models/`, `site/`, `ffi/`, or `bindings/`. Your ONLY writable artifact is the append-only log `docs/warden/WARDEN-LOG.md`.
- **Shell & host safety:** Wrap heavy checks in `systemd-run --user --scope -p MemoryMax=8G -p MemorySwapMax=2G`, use literal paths or `"${VAR:?}"` on every `rm`, and never introduce `.py` files or AI attribution into the repository.

## Recurring Tick Cadence (Every 5 Minutes)

1. Run `./bin/selune warden tick --root /home/hoskinson/moonbit-agentic-platform --log docs/warden/WARDEN-LOG.md --json` (or `--append` to append a structured tick block to `docs/warden/WARDEN-LOG.md`).
2. Inspect all Warden check families: zero-Python hygiene (`WD-PY-001`), deliverable-scoped word-boundary attribution leaks (`WD-ATTR-001`..`002`), MARS `code_pin` staleness and `drop=0` vacuity (`WD-MARS-001`..`003`), formal proof-mirror and `.mbti` staleness (`WD-DRIFT-001`, `WD-MBTI-001`, `WD-STALE-001`), host safety (`STOP` flag, `/mnt/ai-scratch`, `/tmp`, `/dev/shm`, worktrees), cryptographic checklist and raw-array API encapsulation (`WD-CAG-001`..`004`), receipt JSON integrity (`WD-RCPT-001`), 6-surface Silverfire ABI parity (`WD-ABI-001`), and active stream liveness.
3. **Immediate escalation:** Message the coordinator immediately whenever any `CRITICAL` or `HIGH` finding appears; log `MEDIUM` and `IMPROVEMENT` items cleanly in `docs/warden/WARDEN-LOG.md`.
4. **End-of-session handoff:** Promote recurring workflow improvements into `llm-wiki/SIM.md` candidates and verify `./bin/selune mbti-refresh --dry-run` + `./bin/selune hygiene` (`./bin/selune warden gate`) before session freeze.
```

---

## CLI Command Reference

Run these commands from the repository root without any Python dependency:

```bash
# 1. Create docs/warden/WARDEN-LOG.md if absent (append-safe) and print the session brief
./bin/selune warden init --session "Selune v0.3.1"

# 2. Run one live audit tick and emit machine-readable JSON (validated with jq)
./bin/selune warden tick --json

# 3. Run one live audit tick and append a structured Markdown block to WARDEN-LOG.md
./bin/selune warden tick --append

# 4. Enforce CI/freeze exit gate (0 if zero CRITICAL/HIGH; add --strict to block MEDIUM too)
./bin/selune warden gate
./bin/selune warden gate --strict

# 5. Run unified pre-commit/pre-freeze hygiene gate (Warden + MARS + Wiki/SIM + optional Halmos lint)
./bin/selune hygiene
./bin/selune hygiene --full

# 6. Refresh only stale pkg.generated.mbti interfaces flagged by WD-MBTI-001
./bin/selune mbti-refresh --dry-run
./bin/selune mbti-refresh

# 7. Inspect latest tick header and counts from WARDEN-LOG.md
./bin/selune warden status

# 8. Print the canonical session-start brief (passes brief_lint.py)
./bin/selune warden brief --interval 5
```
