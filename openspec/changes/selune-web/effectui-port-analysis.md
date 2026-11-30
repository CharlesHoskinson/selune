# EffectUI (`Effect-TS/ui`) Architecture & MoonBit Portability Analysis

- **Upstream Repository:** `https://github.com/Effect-TS/ui`
- **Website Scraped:** `https://ui.effect.website` (via `scrapling --ai-targeted`, 28.7 KiB cleaned)
- **Audited Commit:** `1b89db4f3f99ea4996fc6b5065a0c3a25c728fad` (2026-11-29)
- **License & Attribution:** MIT License (`Copyright (c) 2023 Effectful Technologies Inc`). `libs/web` is an **MIT-attributed architectural port and idiomatic MoonBit reimplementation** of Effect UI's core concepts and host semantics — not a line-by-line translation and not claimed as an uninfluenced clean-room design. Upstream MIT copyright attribution is preserved in repository docs and notices.
- **Audit Scope Note:** Upstream workspace size (~131.9K TS LOC across `packages/ui`, `packages/ui-kit`, and `packages/ui-devtools`, plus `ui-native` and `ui-opentui`) and estimated architectural reuse (~85% of the core web runtime patterns) are high-level design estimates from the initial repository audit, not per-file line-level correspondence claims.

## 1. Key MoonBit 1.0 RC1 Architectural Decisions

1. **Non-generic `Host` trait with an opaque, host-scoped, generation-tagged `NodeId` arena (replacing generic `Host[Node]`)**
   - *Decision:* MoonBit 1.0 RC1 traits do not carry associated types without awkward type-parameter threading through every renderer and VDOM function. Therefore `Host` is a non-generic trait operating over an opaque `NodeId` struct (private `(host_id, slot, gen)` fields, never publicly constructible from raw `Int`).
   - *Consequences:* `BrowserHost` maintains an internal `Int -> DomEl` arena table with a free-list and monotonic per-slot generation counter; `TestHost` maintains an identical in-memory arena. Every `Host` method validates `host_id` and `gen`, rejecting foreign or released handles with a typed `HostError` before mutating state (`SWB-023`).
   - *Complete `Host` surface:* Before Milestone 2 freezes the renderer, `Host` exposes `create_element`, `create_text`, `set_text`, `set_attr`, `remove_attr`, `set_property` (separate from `set_attr` so `value`/`checked`/`selectedIndex` work properly), `append_child`, `insert_before` (reparenting/moving cleanly when the child already has a parent), `remove_child`, `release_node`, listener registration/event lookup, `focus`, `blur`, `get_selection`/`set_selection`, `measure`, and `scroll_into_view`.

2. **`VNode[Msg]` generic over message type (no `Eq` requirement on closures)**
   - *Decision:* `VNode[Msg]` carries an optional sibling `key : String?`, separate `attrs` and `props`, and declarative event handlers (`EventHandler[Msg]` storing event name, `EventOptions`, and decoder function to `Msg?`). Because handlers carry closures, `VNode[Msg]` does not derive `Eq`; test assertions inspect rendered `TestHost` trees and serialized HTML.

3. **Target support matrix: `js` browser runtime vs `native`/`wasm-gc` headless runtime**
   - *Decision:* All three targets (`native`, `js`, `wasm-gc`) compile `libs/web` with `--frozen --deny-warn` and expose **identical `.mbti` public interfaces**, including an opaque `DomEl` handle type and nullable DOM lookup (`DomEl?`).
   - *Runtime split:* `js` is the live browser DOM target (using generated `extern "js"` bindings). `native` and `wasm-gc` are **deterministic headless/test targets** (`TestHost`, SSR, pure ports, `MessageLog`, `web/kit`) whose browser-only WebIDL bindings return explicit typed unsupported outcomes (`Err(UnsupportedTarget)` / `None`) rather than silent sentinel handles. Supporting live browser DOM on `wasm-gc` requires an explicit authored JS import-object glue bridge and is deferred to a future opt-in milestone (`SWB-001`, `SWB-022`).

4. **Callback-based async & cancellation FFI convention**
   - *Decision:* Async browser primitives (`Command`, `Subscription`, Web Locks / IndexedDB `StoragePort`, `FilePort`, `AudioContext.resume`) cross the JS FFI boundary via a single callback convention: `fn((Result[T, E]) -> Unit) -> AbortHandle`. JS Promises stay strictly inside the generated/adapter JS extern body and never leak into MoonBit application code.
   - *Run-to-completion & re-entrancy:* All completions and DOM events enqueue messages onto the runtime's FIFO queue. Synchronous DOM events fired during render commit or post-commit ref commands (`focus`/`blur`) evaluate eligible `preventDefault` synchronously, then queue their messages until after the active flush finishes (`SWB-025`).

5. **Capture delegation reconciled with bubble-phase routing**
   - *Decision:* `BrowserHost` uses document capture-phase delegation (`SWB-008`) without calling `stopPropagation`, making synchronous `preventDefault` decisions only when a non-passive handler produces a message (`SWB-025`). `BrowserRouter` listens on the **bubble phase** and inspects `event.defaultPrevented`, eliminating any phase contradiction with `SWB-016` and `SWB-026`.

6. **Formal verification boundary (`proofs/` vs `src/`)**
   - *Decision:* `libs/web/proofs/web_prove.mbt` (`proof_enabled = true`) discharges 9 pure-Int SMT kernels via `moon prove` under both default and machine-int preludes. `libs/web/src/` does not enable `proof_enabled` and calls those kernels at validated boundaries. `libs/web/obligations.mars` separates arithmetic `x-moonprove` kernel obligations from the 28 behavioral/integration obligations (`SWB-001`–`SWB-028`) so no arithmetic proof claims coverage over wider behavioral guarantees.

## 2. Module-by-Module Portability Matrix & v1 / v2 Scope Classification

| EffectUI Module (`Effect-TS/ui`) | v1 Status | Selûne `libs/web` Target & Spec | Notes & Rationale |
|---|---|---|---|
| `Renderer.ts` (`Host`, `HostEvents`, `Dispatch`) | **Delivered v1** | `src/host.mbt`, `renderer.mbt` (`SWB-004`, `SWB-023`) | Non-generic `Host` trait over opaque host-scoped generation-tagged `NodeId`; identical semantics across `BrowserHost` and `TestHost`. |
| `View.ts` + `internal/kernel.ts` (keyed VDOM) | **Delivered v1** | `src/view.mbt`, `diff.mbt` + `proofs/web_prove.mbt` (`SWB-005`, `SWB-023`) | Component-bounded parent-before-child flush, keyed identity retention, duplicate-key & cycle rejection; count conservation proved in `keyed_diff_conserved`. |
| `Component.ts`, `Command.ts`, `Subscription.ts`, `runtime.ts` | **Delivered v1** | `src/tea.mbt`, `command.mbt`, `subscription.mbt` (`SWB-006`, `SWB-024`) | `Latest`/`Queue`/`Concurrent` modes, per-`(owner, key)` wrapping epoch + abort cancellation, teardown-before-start subscription diff, unmount cleanup, deterministic flush scheduling. |
| `html/BrowserHost.ts`, `dom.ts`, `payload.ts` | **Delivered v1 (core)** | `src/browser_host.mbt` + generated `idl/*` (`SWB-003`, `SWB-008`–`SWB-011`, `SWB-025`) | Delegated capture listeners, `passive` guard, re-entrant FIFO queue, plain payloads (`KeyPayload`, `PointerPayload`, `InputPayload`, `CustomEventPayload`), IME/caret direction-preserving controls, modal stack + opener/fallback focus + `modal_hold` + popover ordering. |
| `html/HtmlCommand.ts` (`Focus`, `Blur`, `ScrollIntoView`, `Measure`, `Select`) | **Delivered v1** | `src/dom_commands.mbt` (`SWB-007`) | Synchronous post-commit ref operations in the same browser task and synchronously after commit on `TestHost`, ignoring stale refs safely. |
| `html/HtmlCommand.ts` (`WaitForPaint`) | **Deferred v2** | Post-v1 | Two-frame paint synchronization command deferred; v1 covers synchronous post-commit ref commands (`SWB-007`) and `AnimationFrames` (`SWB-013`). |
| Drag/Drop (`DragPayload`) & Pointer Capture | **Deferred v2** | Post-v1 | Explicitly out of v1 scope; v1 event payloads cover keyboard, pointer, input, and custom events (`SWB-003`). |
| `html/HtmlSubscription.ts`, `HtmlKeyboard.ts` | **Delivered v1** | `src/global_subs.mbt`, `keyboard.mbt` (`SWB-011`, `SWB-013`, `SWB-024`) | Document/window listeners, modal-aware and `modal_hold`-aware shortcut tables, RAF, timers, media queries. |
| `html/HtmlFiles.ts` | **Delivered v1** | `src/ports/files.mbt` (`SWB-013`) | Testable `FilePort` with deterministic `TestFiles` mock and typed failure cases. |
| `html/Canvas.ts` & `html/HtmlImages.ts` (high-level reactive ports) | **Deferred v2** | Post-v1 (low-level `HTMLCanvasElement` WebIDL binding remains in `SWB-002` manifest) | Low-level Canvas WebIDL bindings support `games/selunecraft` migration; high-level reactive Canvas/Image preload ports defer to v2. |
| `html/HtmlServer.ts`, `HtmlHydrate.ts` | **Delivered v1** | `src/ssr.mbt`, `hydrate.mbt`, `html_policy.mbt` (`SWB-015`, `SWB-021`, `SWB-026`) | Shared safe HTML/attribute/URL/CSP policy for SSR & live DOM, void/raw-text handling, CSP nonce hydration script, exact-once pre-hydration replay + mismatch recovery. |
| `html/Head.ts` (document `<head>` reconciliation) | **Deferred v2** | Post-v1 | Document title/meta tag reconciliation deferred to v2. |
| `Route.ts`, `Router.ts`, `html/BrowserRouter.ts` | **Delivered v1** | `src/router.mbt` (`SWB-016`, `SWB-026`) | Typed route matching, bubble-phase link interception with primary-button/modifier/`target`/`download`/normalized same-origin `http(s)` guards, `popstate`, unmatched fallback, focus/scroll restoration. |
| `MessageLog.ts`, `replay.ts`, `testing/TestHost.ts` | **Delivered v1** | `src/testing/test_host.mbt`, `message_log.mbt` (`SWB-017`, `SWB-027`) | Deterministic `TestHost`, bounded `MessageLog` ring buffer with eviction-boundary base model snapshot, bounded `settle(max_steps)`, effect-suppressed replay. |
| `Locator.ts`, `Story.ts`, `Play.ts` | **Deferred v2** | Post-v1 | High-level test DSL wrappers deferred; v1 tests drive `TestHost` and `MessageLog` directly (`SWB-017`). |
| `ui-devtools` (`Inspector.ts`, `mcp.ts`, `history.ts`) | **Delivered v1** | `src/devtools_mcp.mbt` (`SWB-017`, `SWB-027`) | Opt-in (disabled by default) `libs/mcp` inspection & untrusted-input-validated dispatch bridge. |
| `ui-kit` reconciled 8 widgets (`Dialog`, `Popover`, `Menu` incl. `ListNavigation`/`Typeahead`, `Tabs`, `Toast`, `Form`, `VirtualList`, `FocusTrap`) | **Delivered v1** | `src/kit/*` (`SWB-018`, `SWB-028`) | Pure MoonBit headless state machines + WAI-ARIA attributes with explicit keyboard, focus, and ARIA acceptance criteria across all 8 widgets. |
| `Query.ts`, `QueryPersistence.ts`, `ResourceState[T, E]` | **Deferred v2** | Post-v1 | Async cache/invalidation/persistence deferred; v1 uses typed async `Command` results directly. |
| `html/Markdown*.ts`, 37 remaining `ui-kit` widgets, `ui-native`, `ui-opentui`, Vite/Effect-v4 layers | **Do Not Port** | Out of scope | Orthogonal or TypeScript-specific; excluded from `libs/web`. |

## 3. Unique Selûne Additions Beyond EffectUI

1. **Curated WebIDL subset + pure-MoonBit generator (`SWB-001`, `SWB-002`, `SWB-022`)** keeping `js` `extern "js"` bindings and `native`/`wasm-gc` stubs strictly identical in `.mbti` surface, with fail-closed diagnostics on unsupported IDL.
2. **Cross-tab transactional/Web-Lock `StoragePort` (`SWB-012`, `SWB-019`, `SWB-020`)** with unique per-write staging keys, `expected_rev` CAS, single-read tagged FFI, checksum validation + backup fallback, plus **mute/autoplay-safe `AudioPort` (`SWB-014`)**.
3. **In-source `moon prove` SMT kernels (`libs/web/proofs/web_prove.mbt`)** discharging 9 strengthened pure-Int invariants under both default and machine-int preludes, tracked separately from behavioral obligations in `libs/web/obligations.mars`.
4. **OpenSpec 2.2.0 + MARS 1.0 EARS traceability (`SWB-001`–`SWB-028`)** with canonical SHA-256 requirement digests and honest separation between proved arithmetic kernels and open behavioral acceptance obligations.
