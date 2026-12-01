---
name: warden
description: Use at the start of every multi-cell or long engineering session to launch Selune's built-in persistent Warden process watcher. Runs `./bin/selune warden init`, schedules 5-minute read-only audit ticks via `./bin/selune warden tick --json`, appends structured findings to `docs/warden/WARDEN-LOG.md`, escalates `CRITICAL` or `HIGH` defects immediately, enforces `./bin/selune warden gate` before freeze, and promotes recurring workflow improvements into `llm-wiki/SIM.md`.
---

# Selune Warden — Persistent Process Watcher

Warden is Selune's built-in, pure-MoonBit meta-process observer (`libs/warden/`, invoked through `./bin/selune warden`). A persistent Warden runs alongside active implementation cells, watches repository hygiene and host safety on a steady 5-minute rhythm, and flags drift long before release gates fail.

Warden never modifies product source code. Its sole writable artifact is the append-only audit log at `docs/warden/WARDEN-LOG.md`.

---

## 1. Session-Start Protocol

Execute these four steps at the beginning of every multi-cell, audit, or long-running engineering session before dispatching parallel implementation workers:

1. **Initialize the append-only log and brief:** Run `./bin/selune warden init --session "<name>"` from the repository root. This command creates `docs/warden/WARDEN-LOG.md` only when absent, preserves existing ticks untouched, and prints the canonical Warden session brief.
2. **Launch one persistent read-only Warden agent:** Dispatch a single background Warden observer armed with the brief printed by `./bin/selune warden brief` (documented in [`references/session-start-brief.md`](references/session-start-brief.md)). Keep Warden strictly read-only on `libs/`, `spec/`, `models/`, `site/`, `ffi/`, and `bindings/`.
3. **Run the baseline tick immediately:** Execute `./bin/selune warden tick --json` (or `--append` to record Tick 1) to establish the starting baseline across all six check families before worker cells begin editing files.
4. **Schedule the 5-minute recurring audit loop:** Place the persistent Warden on a 5-minute cron schedule (`*/5 * * * *`) using the runtime scheduler tool rather than shell sleep loops.

---

## 2. Recurring 5-Minute Tick Workflow

On each scheduled tick, the persistent Warden performs four deterministic actions:

1. **Collect live telemetry:** Invoke `./bin/selune warden tick --json` (or `--append`) inside a memory-capped scope (`systemd-run --user --scope -p MemoryMax=8G -p MemorySwapMax=2G`).
2. **Inspect all six check families:** Review zero-Python hygiene, word-boundary attribution leaks, MARS `code_pin` digests and `drop=0` vacuity gaps, formal proof-mirror and `.mbti` staleness, host safety (`STOP` flag, `/mnt/ai-scratch`, `/tmp`, `/dev/shm`, worktrees), and active stream liveness.
3. **Record delta findings cleanly:** Append each tick block to `docs/warden/WARDEN-LOG.md` without overwriting prior entries, noting newly closed items and newly introduced regressions.
4. **Escalate blocking defects immediately:** Send a concise alert to the session coordinator whenever any `CRITICAL` or `HIGH` finding appears, citing exact file paths, line numbers, and concrete remediation steps.

---

## 3. Escalation Rules & Severity Policy

Every Warden finding carries one of four ordered severity levels detailed in [`references/check-catalog.md`](references/check-catalog.md):

- **Critical findings (`CRITICAL`):** Disk-governor `STOP` flag activation or automated AI co-author trailers halt new builds immediately and trigger an immediate coordinator message.
- **High findings (`HIGH`):** Non-ignored `.py` scripts inside the repository, disallowed attribution tokens, stale or missing MARS `code_pin` hashes, `drop=0` vacuous MARS ledgers, formal proof-mirror drift, or `/mnt/ai-scratch` reaching 80% utilization require immediate escalation and fail `./bin/selune warden gate`.
- **Medium findings (`MEDIUM`):** Host `/tmp` or `/dev/shm` exceeding 1024 MiB, git worktree counts above 20, or stale `pkg.generated.mbti` files are logged for scheduled cleanup and fail `./bin/selune warden gate --strict`.
- **Improvement candidates (`IMPROVEMENT`):** Recurring coordination friction, brief-hygiene gaps, and repeated manual steps are accumulated for end-of-session SIM review.

---

## 4. End-of-Session Gate & SIM Promotion

Before cutting a commit, freeze, or session handoff, complete three closing checks:

1. **Run the release gate:** Execute `./bin/selune warden gate` (or `--strict` before a tagged release). Exit code `0` confirms zero `CRITICAL` and zero `HIGH` findings.
2. **Verify log status:** Run `./bin/selune warden status` to capture the final tick header and exact finding counts for the session handoff report.
3. **Promote workflow improvements into SIM:** Transfer recurring root causes and structural fixes from `docs/warden/WARDEN-LOG.md` into `llm-wiki/SIM.md` so future sessions inherit permanent guardrails.

---

## Reference Material

- Consult [`references/session-start-brief.md`](references/session-start-brief.md) for the canonical persistent Warden subagent brief template and command flags.
- Consult [`references/check-catalog.md`](references/check-catalog.md) for all six check families, exact finding codes (`WD-*`), thresholds, and false-positive guardrails.
