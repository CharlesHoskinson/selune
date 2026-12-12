---
name: warden
description: Use at the start of every multi-cell or long engineering session to launch Selune's built-in persistent Warden process watcher. Runs `./bin/selune warden init`, schedules 5-minute read-only audit ticks via `./bin/selune warden tick --json`, appends structured findings to `docs/warden/WARDEN-LOG.md`, escalates `CRITICAL` or `HIGH` defects immediately, enforces `./bin/selune warden gate` and `./bin/selune hygiene` before freeze, refreshes stale interfaces via `./bin/selune mbti-refresh`, and promotes recurring workflow improvements into `llm-wiki/SIM.md`.
---

# Selune Warden — Persistent Process Watcher

Warden is Selune's built-in, pure-MoonBit meta-process observer (`libs/warden/`, invoked through `./bin/selune warden`). A persistent Warden runs alongside active implementation cells, watches repository hygiene, cryptographic API encapsulation, receipt integrity, ABI parity, and host safety on a steady 5-minute rhythm, and flags drift long before release gates fail.

Warden never modifies product source code. Its sole writable artifact is the append-only audit log at `docs/warden/WARDEN-LOG.md`.

---

## 1. Session-Start Protocol

Execute these four steps at the beginning of every multi-cell, audit, or long-running engineering session before dispatching parallel implementation workers:

1. **Initialize the append-only log and brief:** Run `./bin/selune warden init --session "<name>"` from the repository root. This command creates `docs/warden/WARDEN-LOG.md` only when absent, preserves existing ticks untouched, and prints the canonical Warden session brief.
2. **Launch one persistent read-only Warden agent:** Dispatch a single background Warden observer armed with the brief printed by `./bin/selune warden brief` (documented in [`references/session-start-brief.md`](references/session-start-brief.md)). Keep Warden strictly read-only on `libs/`, `spec/`, `models/`, `site/`, `ffi/`, and `bindings/`.
3. **Run the baseline tick immediately:** Execute `./bin/selune warden tick --json` (or `--append` to record Tick 1) to establish the starting baseline across all Warden check families before worker cells begin editing files.
4. **Schedule the 5-minute recurring audit loop:** Place the persistent Warden on a 5-minute cron schedule (`*/5 * * * *`) using the runtime scheduler tool rather than shell sleep loops.

---

## 2. Recurring 5-Minute Tick Workflow

On each scheduled tick, the persistent Warden performs four deterministic actions:

1. **Collect live telemetry:** Invoke `./bin/selune warden tick --json` (or `--append`) inside a memory-capped scope (`systemd-run --user --scope -p MemoryMax=8G -p MemorySwapMax=2G`). In a downstream project, `--scope project --root <project-root>` drops only Selune-product checks; the Warden refuses it on the Selune tree. See `references/check-catalog.md`, section Scopes.
2. **Inspect all Warden check families:** Review zero-Python hygiene (`WD-PY-001`), attribution leaks (`WD-ATTR-001`..`002`), MARS pins and `drop=0` vacuity (`WD-MARS-001`..`003`), and proof-mirror or `.mbti` staleness (`WD-DRIFT-001`, `WD-MBTI-001`, `WD-STALE-001`). Also check host safety (`WD-HOST-*`), crypto checklists and array encapsulation (`WD-CAG-001`..`004`), receipts (`WD-RCPT-001`), Silverfire ABI parity (`WD-ABI-001`), SeluneCraft complete QA gate (`WD-SCQA-001`), active coordinator gameplan invariants (`WD-COORD-001`..`008`), and stream liveness.
3. **Record delta findings cleanly:** Append each tick block to `docs/warden/WARDEN-LOG.md` without overwriting prior entries, noting newly closed items and newly introduced regressions.
4. **Escalate blocking defects immediately:** Send a concise alert to the session coordinator whenever any `CRITICAL` or `HIGH` finding appears, citing exact file paths, line numbers, and concrete remediation steps.

---

## 3. Escalation Rules & Severity Policy

Every Warden finding carries one of four ordered severity levels detailed in [`references/check-catalog.md`](references/check-catalog.md):

- **Critical findings (`CRITICAL`):** Disk-governor `STOP` flag activation or automated AI co-author trailers halt new builds immediately and trigger an immediate coordinator message.
- **High findings (`HIGH`):** Non-ignored `.py` scripts, disallowed deliverable attribution, stale MARS `code_pin` hashes, `drop=0` vacuous ledgers, proof-mirror drift, or the RAM scratch (`SELUNE_WARDEN_SCRATCH_DIR`, default `/mnt/ai-scratch`) at 80% utilization require immediate escalation. Missing `CAG-01`..`CAG-36` checklists (`WD-CAG-001`..`003`), raw crypto API leaks (`WD-CAG-004`), broken receipts (`WD-RCPT-001`), Silverfire ABI drift (`WD-ABI-001`), SeluneCraft QA gate failures (`WD-SCQA-001`), or coordinator drift (`WD-COORD-001`..`008`) also fail `./bin/selune warden gate`.
- **Medium findings (`MEDIUM`):** Host `/tmp` or `/dev/shm` exceeding 1024 MiB, git worktree counts above 20, or stale `pkg.generated.mbti` files are logged for scheduled cleanup and fail `./bin/selune warden gate --strict`. Resolve `WD-MBTI-001` cleanly with `./bin/selune mbti-refresh` instead of hand-looping `moon info`.
- **Improvement candidates (`IMPROVEMENT`):** Recurring coordination friction, brief-hygiene gaps, and repeated manual steps are accumulated for end-of-session SIM review.

---

## 4. End-of-Session Gate, Hygiene & SIM Promotion

Before cutting a commit, freeze, or session handoff, complete four closing checks:

1. **Refresh stale `.mbti` interfaces automatically:** Run `./bin/selune mbti-refresh` (preview with `--dry-run`) so `moon info` runs only on packages whose non-test `.mbt` sources are newer than `pkg.generated.mbti`.
2. **Run the unified hygiene and Warden release gate:** Execute `./bin/selune hygiene` (add `--docs` or `--full` for native Halmos prose linting) or `./bin/selune warden gate` (`--strict` before a tagged release). The command `./bin/selune hygiene` unifies `./bin/selune warden gate`, `./bin/selune mars check --fresh` across tracked ledgers, and `./bin/selune wiki lint && ./bin/selune wiki sim lint` with zero Python. Exit code `0` confirms zero `CRITICAL` and zero `HIGH` findings.
3. **Verify log status:** Run `./bin/selune warden status` to capture the final tick header and exact finding counts for the session handoff report.
4. **Promote workflow improvements into SIM:** Transfer recurring root causes and structural fixes from `docs/warden/WARDEN-LOG.md` into `llm-wiki/SIM.md` so future sessions inherit permanent guardrails.

---

## Reference Material

- Consult [`references/session-start-brief.md`](references/session-start-brief.md) for the canonical persistent Warden subagent brief template and command flags.
- Consult [`references/check-catalog.md`](references/check-catalog.md) for all check families, exact finding codes (`WD-*`), thresholds, false-positive guardrails, and `./bin/selune hygiene` / `./bin/selune mbti-refresh` integration.
