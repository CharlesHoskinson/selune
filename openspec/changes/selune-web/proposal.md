# Selûne Web — Jenevelle (`libs/jenevelle`, formerly `libs/web`): Curated WebIDL + EffectUI-Inspired Pure MoonBit Web Runtime

> **Package rename note:** The library module originally proposed as `libs/web` (`hoskinson/selune_web`) has been renamed to **`libs/jenevelle`** (`hoskinson/jenevelle`), with WebIDL manifest `libs/jenevelle/idl/jenevelle.webidl` and MARS module `Jenevelle` (`libs/jenevelle/obligations.mars`). The OpenSpec change slug `selune-web` and `requirements.json` (`SWB-001`–`SWB-028`) remain unchanged to preserve traceability and requirement digests.

## Why

MoonBit 1.0 RC1 compiles cleanly across `native`, `js`, and `wasm-gc`, yet `moonbitlang/core` ships no standard browser DOM, Storage, EventTarget, Focus, Timer, File, Canvas, or Audio bindings. Building SelûneCraft Survival Depth (`SCG-001`–`SCG-020`) in pure MoonBit showed that full browser feature parity with zero hand-authored application JS is practical, but required hand-writing duplicated target-split FFI shims (`web_api_js.mbt` / `web_api_other.mbt`).

Auditing **Effect UI** (`Effect-TS/ui`, MIT License, Copyright (c) 2023 Effectful Technologies Inc, commit `1b89db4f3f99ea4996fc6b5065a0c3a25c728fad`) revealed a host-agnostic Elm Architecture runtime whose `Host` boundary, delegated document events, controlled-input IME/caret reconciliation, top-layer modal/popover lifecycle, post-commit ref commands, deterministic `TestHost`/`MessageLog`, and MCP devtools align directly with Selûne's architecture (`libs/sim`, `libs/mcp`, `libs/mars`, and `moon prove`).

See the [EffectUI port analysis](effectui-port-analysis.md) for the full module-by-module inventory, architectural decisions (`NodeId` arena, Wasm-GC target policy, callback async/cancellation FFI), and explicit v1 vs v2 scope classification.

## What changes

- Create a new pure-MoonBit library package in Selûne at `libs/web/` (`hoskinson/selune_web`).
- Provide a curated, offline-hermetic, triple-target (`native`, `js`, `wasm-gc`) WebIDL binding layer plus a pure-MoonBit `.webidl` subset generator (`SWB-001`, `SWB-002`, `SWB-022`):
  - Identical per-target `.mbti` public interfaces across all three targets, including an opaque `DomEl` handle type and nullable DOM lookups (`DomEl?`).
  - Explicit target support matrix: `js` is the live browser DOM runtime; `native` and `wasm-gc` run the deterministic headless/test runtime and return explicit typed unsupported outcomes for browser-only calls unless an opt-in JS import-object glue layer is added later.
  - Structured declaration diagnostics on unsupported IDL without partial output writes, and one thin callback + `AbortHandle` async FFI convention keeping JS Promises strictly at the adapter boundary.
- Port the high-leverage architectural core of EffectUI into idiomatic MoonBit:
  - Non-generic `Host` trait backed by an opaque, host-scoped, generation-tagged `NodeId` arena (`SWB-004`, `SWB-023`), complete mutation/move/remove/attribute/property/listener/selection/measure/scroll operations, generic `VNode[Msg]` with keys and declarative handlers, and component-bounded keyed diff (`SWB-005`).
  - Explicit `Command` modes (`Latest`, `Queue`, `Concurrent`), wrapping-epoch/fail-closed generation advancement with separate abort cancellation and stale-completion discard (`SWB-006`, `SWB-024`), subscription diff teardown-before-start, deterministic flush scheduling, unmount teardown, and post-commit synchronous DOM ref commands (`Focus`, `Blur`, `ScrollIntoView`, `Measure`, `Select`) with focus preservation (`SWB-007`).
  - Hardened `BrowserHost` semantics (`SWB-008`–`SWB-011`, `SWB-025`): capture-phase delegated listeners without `stopPropagation`, `passive && prevent_default` rejection, deterministic nested handler ordering, FIFO queuing for re-entrant DOM events during commit/ref commands, IME-safe controlled inputs with `blur`/unmount abort and UTF-16 direction-preserving selection reconciliation, modal `<dialog>` LIFO stack with opener/fallback focus restoration, non-top removal, native `Escape`/`close` reconciliation, popover commit ordering, and `modal_hold`-aware shortcuts.
  - Fault-injectable browser ports (`SWB-012`–`SWB-014`, `SWB-019`, `SWB-020`): cross-tab `StoragePort` with unique per-write staging keys, `expected_rev` CAS under a shared Web Lock or transactional backend, single-read tagged FFI, checksum validation + backup-slot fallback; deterministic `Clock`/`AnimationFrames`/`MediaQuery`/`FilePort`; autoplay/mute-safe `AudioPort` delivering structured directional caption events.
  - Shared safe HTML, attribute, URL, and CSP policy (`SWB-015`, `SWB-021`) enforced identically across `HtmlServer` (SSR) and `BrowserHost`/`TestHost`, exact-once pre-hydration control replay with subtree mismatch recovery, and bubble-phase typed `Router`/`BrowserRouter` with link/scheme/origin/popstate guards (`SWB-016`, `SWB-026`).
  - Deterministic `TestHost`, `MessageLog` ring buffer with eviction-boundary base model snapshot and bounded `settle(max_steps)`, opt-in untrusted-input `libs/mcp` inspection/dispatch bridge (`SWB-017`, `SWB-027`), and the reconciled 8 accessible headless `web/kit` state machines (`Dialog`, `Popover`, `Menu`, `Tabs`, `Toast`, `Form`, `VirtualList`, `FocusTrap`) (`SWB-018`, `SWB-028`).
- Verify pure-Int formal kernels via `moon prove` (under both default and machine-int preludes) in `libs/web/proofs/web_prove.mbt`, keeping arithmetic kernel obligations strictly separated in `libs/web/obligations.mars` from the 28 behavioral/integration obligation rows (`SWB-001`–`SWB-028`).

## Impact

- Gives `games/selunecraft`, `site/`, `mars-site/`, and future MoonBit web apps one shared, zero-external-dep pure-MoonBit web runtime.
- Replaces ad-hoc `extern "js"` DOM snippets with generated WebIDL bindings and testable ports that run deterministically on `native`, `js`, and `wasm-gc`.
- Binds all 28 EARS requirements (`SWB-001`–`SWB-028`) in [requirements.json](requirements.json) to OpenSpec scenarios and honest MARS 1.0 obligations in `libs/web/obligations.mars`.
