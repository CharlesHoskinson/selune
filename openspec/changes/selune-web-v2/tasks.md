# Selûne Web v2 implementation tasks

## 1. Contracts and evidence harness

- [ ] 1.1 Pin MoonBit 1.0 RC1 and capture v1 interfaces, host traces and acceptance results for SWB-001 through SWB-028.
- [ ] 1.2 Define public MoonBit types for codecs, capabilities, policy errors, monotonic time, lifetime and attempt IDs and terminal outcomes. Verify additions preserve v1 public signatures.
- [ ] 1.3 Set up native, js and wasm-gc transcript runners and isolated local fixture origins. Pin browser, CPU, network and compression settings for the startup benchmark.

## 2. Wasm-GC DOM bridge

- [ ] 2.1 Generate and version the import object from curated WebIDL. Compare two clean outputs and verify that mismatched versions fail before DOM access.
- [ ] 2.2 Build both Wasm-GC artifacts and check linker imports. Add a standalone JS string builtins probe under the application's CSP. Keep baseline Wasm-GC available on hosts with Wasm-GC and without the builtins.
- [ ] 2.3 Test bounded, exact UTF-16 browser transfers on both string paths. Cover embedded zero, lone surrogates, non-BMP pairs and size rejection.
- [ ] 2.4 Route the callback trampoline through v1 dispatch. Implement borrowed and retained handles, retirement, idempotent release, AbortHandle and disposal. Test foreign and stale tokens, delayed callbacks and resource counts with finalizers disabled.
- [ ] 2.5 Verify public interface parity and headless defaults. Run the same live DOM fixture on JS and both Wasm-GC paths. Test external-script CSP, denied Wasm and buffered fallback. Record compressed size and median and p95 from 30 cold loads per startup mode.

## 3. Typed network ports

- [ ] 3.1 Build typed HTTP, WebSocket and SSE fault scripts with a fake clock and request, attempt and stream traces. Compare the transcripts on all three targets.
- [ ] 3.2 Implement HTTP request validation, codecs, status mapping, cancellation, Fetch download progress and explicitly policy-gated XHR upload progress. Honor supported Retry-After within the bounded retry policy and total deadline.
- [ ] 3.3 Exercise origin, credential and header combinations, opaque responses and redirect denial. Default credentials to same-origin and require permission to include cross-origin credentials. Reject unsupported mandatory policy capabilities before I/O.
- [ ] 3.4 Implement WebSocket FIFO admission, overload and transport buffer policy, app heartbeat, epoch-scoped completion and reconnect. Test peer close, stale callbacks, overflow and no replay.
- [ ] 3.5 Implement incremental SSE framing, event admission, cursor advancement and reconnection. Test IDs, empty reset, ID-only blocks, MIME, 204, partial chunks, server retry, bounded queues and cancellation. Gate EventSource on compatible capabilities.

## 4. QueryCache reducer

- [ ] 4.1 Implement scoped keys, one flight per generation, observer and prefetch ownership and late-result guards. Verify deterministic replay on all three targets.
- [ ] 4.2 Implement staleTime, gcTime, stale refresh, invalidation, focus and online events, dependency gating and page limits. Test time thresholds and old attempts arriving after replacements.
- [ ] 4.3 Implement optimistic layers and settlement sequencing. Test overlapping writes in both completion orders, failed patches, conflicting refresh and resource pressure.
- [ ] 4.4 Wire network and visibility events through TEA commands and subscriptions. Inspect reducer state, messages and snapshots for typed MoonBit values.

## 5. IndexedDB storage

- [ ] 5.1 Implement typed schemas, migrations and closed request-plan execution. Permit dependent requests only during the same IndexedDB request callback chain.
- [ ] 5.2 Test upgrade, blocked, cancelled open, downgrade, late success, commit-time abort and atomic multi-store read/write. Verify index ordering and cursor scope.
- [ ] 5.3 Commit both binary fixtures. Reload a real browser offline and compare bytes. Exercise unavailable estimates, persistence denial, quota failure and storage loss detection.
- [ ] 5.4 Persist the epoch and revision with the commit. Test post-commit BroadcastChannel notices, lock acquisition before transaction creation, dropped notices, missing locks and two-tab resumption.
- [ ] 5.5 Read one consistent snapshot for export, verify checksums before writes, and restore atomically. Test corrupt backups, unsupported versions, quota failures and successful reload.
- [ ] 5.6 Implement MockIndexedDbPort fault injection, independent clients, indexed ordering and repeatable schedules. Compare native, js and wasm-gc transcripts and run corresponding browser cases.

## 6. Formal and integration acceptance

- [ ] 6.1 Implement the five pure-Int kernels at the paths planned in obligations_v2.mars, connect each to its runtime decision and review its preconditions.
- [ ] 6.2 Run moon prove with default and machine-int preludes under the pinned toolchain. Exercise domain boundaries and confirm that weakening each central decision is detected. Record actual proof targets and their reviewed scope.
- [ ] 6.3 Run production-path browser acceptance. Include cancellation races, dual-tab storage, restrictive CSP, CORS, callback ownership and memory bounds. Record browser versions, capabilities and unsupported outcomes.
- [ ] 6.4 Run frozen warning-denying builds, compare public interfaces and rerun all v1 gates. Check coverage and freshness of the v2 EARS links. Promote a behavioral MARS row after its acceptance evidence is reviewed.
