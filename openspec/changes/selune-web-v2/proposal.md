# Selûne Web v2

## Why

Selûne Web v1 establishes a portable UI runtime and browser ports. Applications that opt into Wasm-GC need the same live DOM behavior as the JS target. Applications that work offline need typed network and cache lifecycles and a transactional store for binary data larger than five megabytes.

## Scope

| Capability | EARS | Delivery |
| --- | --- | --- |
| Wasm-GC DOM bridge | SWB2-001–006 | Opt-in browser bootstrap, generated imports, exact string transfer, deterministic host lifetime, CSP and streaming startup |
| Typed networking | SWB2-007–015 | HTTP, WebSocket and SSE ports with policy checks, cancellation, typed faults and portable mocks |
| Query caching | SWB2-016–023 | Pure MoonBit TEA reducer, typed cache identity, shared effects, invalidation, optimistic updates and bounded state |
| IndexedDB storage | SWB2-024–030 | Typed schema, closed transaction plans, range reads, offline binary data, cross-tab coordination and atomic restore |

## Architecture

MoonBit owns public types, TEA transitions, codecs, request policies, scheduling decisions, transaction plans and mocks. Browser adapters implement host effects. The generated JS module links Wasm references to the DOM and browser APIs. It validates the ABI and contains host objects and exceptions. Native provides deterministic mocks and typed unsupported outcomes for browser services. A future opt-in native network adapter must enforce its own egress policy.

Generate a fast Wasm-GC artifact with JS string builtins and a baseline Wasm-GC artifact with bounded UTF-16 copying. Both use the same logical bridge ABI, with explicit string encoding modes. Select the artifact using a standalone compile and execution probe, then verify the linked module version. Reserve the handle namespace per host instance, check generation on use, clear entries on release and retire exhausted slots. Abort and disposal own their listeners and callback lifetimes.

Use injected clocks and typed messages for network and cache effects. A request has an overall deadline and attempts have separate identities. Query effects carry the cache key, entry generation and flight identity. The reducer owns admission, invalidation and optimistic patch reconciliation. Fetch defaults to same-origin credentials and requires explicit origin approval for cross-origin credential use. The application supplies the principal partition for cached data.

IndexedDB plans name their stores and mode before opening a transaction. The interpreter queues dependent requests from host request handlers and publishes only on transaction completion. Backup validation, locks and unrelated I/O happen outside the transaction. Cross-tab invalidation references a committed epoch and revision and can recover from missed notifications.

## V1 compatibility

Retain SWB-001 through SWB-028 as regression gates. Compare canonical generated public interfaces across native, js and wasm-gc for each affected package. Preserve existing v1 public signatures, including opaque DomEl, nullable lookup semantics, AbortHandle, host mounting and command modes. Native and default Wasm-GC keep their headless behavior. Live Wasm-GC uses the explicit glue option already allowed by SWB-001 and SWB-022. Preserve the v1 BrowserStorage port. IndexedDbPort is an additive asynchronous port. Keep JS live-browser behavior, DOM event and hydration semantics, and the existing security gates in the compatibility suite.

## Non-goals

- Full WebIDL or all browser APIs.
- Native production egress and automatic replication or conflict resolution with a server.
- Transparent API credential persistence, encrypted backups or distributed transactions.
- Browser support outside the tested capability and policy matrix.
- Runtime implementation or discharge of proof obligations in this specification change.

## Milestones

1. Freeze the ABI, capability and error contracts. Establish v1 parity baselines and deterministic test harnesses.
2. Deliver the generated Wasm-GC bridge, both string modes and restrictive CSP and streaming fixtures.
3. Deliver typed network ports and deterministic transport harnesses, then integrate the pure QueryCache reducer.
4. Deliver IndexedDB schema, transactions, storage recovery and cross-tab coordination.
5. Run regression, browser and formal acceptance gates. Record behavioral evidence and link each reviewed arithmetic proof to its production call path.

The planned incremental Brotli-compressed bridge glue budget is 16 KiB. Cold streaming startup uses a same-artifact, same-browser buffered comparison. The offline fixture uses one 8 MiB Blob and one 8 MiB Uint8Array.
