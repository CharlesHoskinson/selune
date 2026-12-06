# <Project> Coordinator Gameplan

- **Created (UTC):** YYYY-MM-DDTHH:MM:SSZ
- **Spec Inputs:** <brief and requirement files>
- **Workspace Root:** <absolute path shared by all claims>
- **Frozen Paths:** <comma-separated relative paths or none>
- **Gameplan JSON SHA-256:** <digest from sha256sum gameplan.json>
- **Host Budget:** RAM free <MiB> MiB, disk free <GiB> GiB
- **Standing Rules:** tokenoptimizer, <= 2 idle workers with dispatchable work, 5-minute heartbeat, 30-minute hang cutoff.
- **Tick-0 Receipt:** <planned output path before dispatch>
- **Independent Auditor:** <auditor family and reference tree>

## 1. Spec-to-Cell Coverage Matrix

| Requirement | Source | Evidence Tier | Cell | Acceptance Check |
| --- | --- | --- | --- | --- |
| <requirement ID> | <spec file> | L0 | worker-1 | <test and targeted control> |

## 2. Active Fleet Roster (Exclusive Write Ownership)

Use lowercase role names. List paths relative to the workspace root. Separate multiple paths with commas.
Use `none` for an empty path list. Retire a write grant before assigning it to another cell.

| Cell | Role | Exclusive Writable Path | RAM Cap MiB | Deliverable & Receipt | Mandatory Positive Control |
| --- | --- | --- | --- | --- | --- |
| coordinator | coordinator | <dedicated coordination path> | <integer cap> | <plan and integration receipt> | <handoff control> |
| worker-1 | worker | <exclusive worker path> | <integer cap> | <deliverable and receipt path> | <defect the check must detect> |
| warden | warden | none | <integer cap> | <append-only log path> | <gate control> |

## 3. Formal-Method QA & Verification Plan

- Installed formal tools: <tool identifiers or none>.
- Task coverage: <task IDs and planned tools>.
- Controls: <known-good witness and deliberate failing input for each tool>.

## 4. Ordered Backfill Queue

| Task | Priority | Wave | Depends On | Required Tools |
| --- | --- | --- | --- | --- |
| <task ID> | Q4 | 1 | none | <tool IDs or none> |

Use Q1 for defects, Q2 for critical work, Q3 for formal QA, and Q4 for features.
Use explicit dependency edges when task order matters.

## 5. Heartbeat, Stall Recovery & Exit Gates

- Heartbeat owner and timer: <who checks the live cells every 5 minutes>.
- Hang recovery: <how to close the worker and retire its write grant before reassignment>.
- Exit evidence: <exact pass conditions and receipt paths>.
- Frozen review: <immutable tree or artifact digest and independent auditor deliverable>.
