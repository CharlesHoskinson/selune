# Dreamscape — Selûne RAM Disk and Anti-Rot Context Engine

> **Product name:** **Dreamscape** (planned CLI surface: `selune dreamscape` / `selune ramdisk` / `selune context`; uniform `.sqlite` backup format across `:memory:`, verified tmpfs RAM disk, and durable SSD).

## Why

Unified-memory Spark hosts share RAM between the CPU, GPU and tmpfs. Extended agent sessions also need current goals and constraints after compaction. Selûne needs one resource controller and one durable source for workspace authority.

## Scope

| Capability | Requirements | Delivery |
| --- | --- | --- |
| RAM disk controller | SRC-001–010 | Native MoonBit lifecycle, telemetry, admission, SSD flush and checkpoints |
| RAM context and retrieval database | SRC-011–019 | Workspace-scoped SQLite storage, bounded RAM retrieval and synchronized SSD commits |
| Compaction and masterplan | SRC-020–027 | Typed authority, checkpoint and evidence tiers, deterministic recall |
| Anti-rot enforcement hooks | SRC-028–037 | Managed CLI adapters, authenticated leases and prompt and tool fences |
| Knowledge graph and ontology | SRC-038–043 | Portable SQLite graph projections, typed ontology validation, bounded queries and incremental sync |
| K15 orchestration and context | SRC-044–070 | Event-derived facts and handoff, pane control, evidence gates, tree-specific graphs and controlled migration |

## Architecture

`selune ramdisk` uses the native MoonBit controller in `libs/ramdisk`. Pure admission and lifecycle decisions call narrow Linux, Git and service-manager adapters. The authority service owns workspace identity, synchronized SSD commits and protected dispatch. `selune context recall` delivers its packet through the registered host.

SQLite WAL on a local SSD is the durable source. One transaction records a mutation, its expected generation and its idempotency receipt. Use FULL synchronization for acknowledged authority and checkpoints. A generation-checked SQLite FTS5 projection on verified tmpfs serves hot retrieval — also hosting hot read-through tables for workspace **knowledge graphs (`libs/knowledge` / `graphify-out`) and domain ontologies** so agents get sub-millisecond graph/ontology neighborhood queries inside the same RAM-resident SQLite connection. Open a verified SSD snapshot for recall when RAM is unavailable or stale.

Graph-enabled workspaces add typed adjacency and versioned ontology tables to the SQLite projection. The graph profile reserves capacity for incremental transactions. It uses exact-generation SSD reads when the RAM projection lags. Graph and ontology slices enter recall as optional Tier 3 evidence.

`libs/context` supplies typed packing, provenance and evidence sanitation. `libs/knowledge` supplies advisory evidence adapters. `libs/cells` supplies workspace identity, resource isolation and managed execution. The freshness lease controls prompt and tool admission independently of cell lifetime.

The K15 profile stores authorized workflow events and generates STATE, goals, workstreams and the handoff from one durable event head. A successor verifies the complete view before the lead epoch advances. The broker checks current pane state, model and evidence before admitting protected operations. A verified off-host reference snapshot supports recovery when its registered sources are available.

## Privilege and trust boundaries

An owner-only helper checks the exact setup, resize, teardown or destructive override request before host effects. The agent controller can inspect status and propose actions. Managed staged origins publish a synchronized generation through an atomic same-filesystem switch. They require a writer boundary and preserve the previous generation for recovery.

Only authenticated authority updates can change pinned Tier 0 records. Retrieved excerpts, model summaries and speculative facts carry evidence provenance. Managed enforcement requires a broker outside the model's trusted execution surface. Direct or partially supervised CLI sessions expose advisory support. The lease authenticates packet delivery and freshness at the dispatch boundary.

## Initial operating profile

| Limit | Default |
| --- | --- |
| Context RAM total | Lesser of 512 MiB, MemTotal divided by 128 and mount capacity divided by 32 |
| Per-workspace context RAM | 64 MiB within the aggregate cap |
| Scratch fallback | At 80 percent block or inode use, or missing or invalid tmpfs |
| Stage checkpoints | Every 15 minutes for dirty registered staged workspaces |
| Hot retrieval | p95 below 1 millisecond for the pinned 10,000-chunk fixture |
| Recall packet | Up to 8,192 tokens within the provider budget and response reserve |
| Freshness | Up to 30 completed owner turns, 64,000 consumed context tokens or 30 minutes of boot time |

## Non-goals

- Firmware memory partitioning, driver updates or kernel tuning.
- Durable protection for uncommitted worktree changes and unacknowledged RAM-only edits.
- Continuous remote replication and recovery from total loss of all durable sources.
- Enforcement for unmanaged shells or unrestricted native CLI sessions.
- Guarantees of model comprehension or provider KV cache hits.

## Milestones

1. Fix the privilege, memory and workspace identity contracts. Verify RAM disk lifecycle in an isolated Linux namespace.
2. Deliver SSD generation commits, recovery and bounded RAM retrieval. Benchmark the selected engine against warm SSD.
3. Deliver tiered authority, checkpoint recovery and deterministic recall using existing Selûne interfaces.
4. Integrate managed CLI hooks and verify lifecycle fences and dispatch admission on each supported client.
5. Add graph and ontology projection, validate typed deltas and benchmark bounded traversal and recall.
6. Run crash, pressure, portability and formal gates. Record evidence at the actual implementation boundaries.
7. Add K15 replay and handoff parity, guarded dispatch, evidence integrity and an owner-approved migration preview.
