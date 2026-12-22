# Silverfire v1.1.0 pilot plan

This reconstruction records the original pilot roles and resource limits. Odin runs qualification separately. The recovered JSON and Tick 0 receipt retain their original bytes. The workspace path below identifies the isolated Odin checkout used for replay.

- **Created (UTC):** 2026-12-21T01:55:02.000Z (pilot heartbeat)
- **Spec Inputs:** openspec/changes/silverfire-v1-1-0
- **Workspace Root:** /home/charl/teamwork_projects/silverfire-v1-1-0/odin122/candidate
- **Frozen Paths:** held_out_tests,toolchain.lock,bin/selune,.github,openspec/changes/silverfire-v1-0-0,spec/SILVERFIRE.mars,spec/SELUNE.mars,requirements.json,spec/minimum-requirement-set.txt,coordinator/silverfire-v1
- **Gameplan JSON SHA-256:** 8957b6aa9586fc2e88a454552f70fcf1b93082ac692896ecca438da5663c7633
- **Host Budget:** RAM free 33640 MiB, disk free 211 GiB (pilot only)
- **Standing Rules:** tokenoptimizer, <= 2 idle workers, 5-minute heartbeat, 30-minute hang cutoff.
- **Tick-0 Receipt:** tick0-receipt.json
- **Independent Auditor:** Odin verifies receipts against the candidate tree.

## 1. Spec-to-Cell Coverage Matrix

| Requirement | Cell | Acceptance check |
| --- | --- | --- |
| REG-01 | cell-pilot | Derive all three workspace closures from tracked inputs |
| REG-02 | cell-pilot | Reject missing members before compilation |
| REG-03 | cell-pilot | Reconcile regenerated receipts with the exact sources |
| WF-01 | cell-spec | Validate the requirement digests and the external decision record |

## 2. Active Fleet Roster (pilot snapshot)

| Cell | Role | Exclusive Writable Path | RAM Cap MiB | Deliverable & Receipt | Mandatory Positive Control |
| --- | --- | --- | --- | --- | --- |
| coordinator | coordinator | coordinator/silverfire-v1-1 | 2048 | Plan and task history | Reconcile every task with the plan |
| warden | warden | none | 2048 | Tick receipt | Check the clean baseline |
| cell-spec | worker | openspec/changes/silverfire-v1-1-0 | 4096 | Spec and requirements | Validate all four requirement digests |
| cell-pilot | worker | docs/coordinator/silverfire-v1-provisional-rc,docs/evidence/silverfire-v1-provisional-rc,receipts/quint-controls-v032.json,docs/crypto-assurance/primitive-manifests/rc-metrics-lock-v032.json | 8192 | Verifier and tool records | Rebuild the registered tools |

## 3. Formal-Method QA and Verification Plan

- Run Quint on the revision that includes browser receipts. Preserve negative controls and distinguish unsupported tools from successful runs.

## 4. Ordered Backfill Queue

| Task | Priority | Depends on | Pilot status |
| --- | --- | --- | --- |
| T01-reg01-spec | Q1 | none | queued |
| T02-reg01-fix-and-resync | Q1 | T01-reg01-spec | queued |
| T03-full-gate-set-final-tree | Q1 | T02-reg01-fix-and-resync | queued |
| T04-isolated-recovery-drill | Q2 | T03-full-gate-set-final-tree | queued |
| T05-dbos-interruption-drill | Q2 | T03-full-gate-set-final-tree | queued |

## 5. Heartbeat, Stall Recovery & Exit Gates

- Check progress every five minutes. Recover stalled work after 30 minutes and keep the interrupted run for review.
- Require independent acceptance on the same tree. The owner decides whether to publish.
