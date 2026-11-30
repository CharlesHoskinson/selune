## ADDED Requirements

### Requirement: SWB-001 Target-split WebIDL parity

When `libs/web` compiles on `js`, `wasm-gc`, or `native` with `--frozen --deny-warn`, Selûne Web SHALL expose identical per-target `.mbti` public interfaces including an opaque `DomEl` handle type and nullable DOM lookups returning `DomEl?`, operating as a live browser runtime on `js` and as a deterministic headless runtime returning typed unsupported outcomes on `native` and `wasm-gc` unless explicit JS import glue is enabled, without external package downloads.

#### Scenario: Identical per-target .mbti and opaque DomEl parity
- **GIVEN** the `libs/web` module compiled with `--frozen --deny-warn` on `native`, `js`, and `wasm-gc` alongside one shared consumer package.
- **WHEN** `moon check`, `moon test`, and per-target `.mbti` comparison execute across all three targets.
- **THEN** all three targets compile with zero warnings, emit byte-identical public `.mbti` type and function declarations (including opaque `DomEl` and `dom_get(...) -> DomEl?`), and compile the same consumer without target conditionals.

#### Scenario: Explicit target runtime support matrix
- **GIVEN** a consumer calling `is_browser()` and `dom_get("app")` on `js` (inside a browser), `native`, and `wasm-gc` (without browser import glue).
- **WHEN** the calls execute on each target.
- **THEN** `js` in a browser operates on real DOM elements and returns `Some(el)` when present or `None` when absent, while `native` and `wasm-gc` report `is_browser() == false` and return `None` or an explicit typed `UnsupportedTarget` error rather than an invalid sentinel handle.

### Requirement: SWB-002 Curated WebIDL codegen parity

When the WebIDL subset generator runs on the curated interface manifest, Selûne Web SHALL emit matching JS FFI bindings and non-JS target stubs with zero signature drift.

#### Scenario: Idempotent manifest codegen
- **GIVEN** a curated `.webidl` interface subset describing DOM, Storage, EventTarget, Focus, Timers, Blob, Canvas element handle, Audio, History, and Web Locks primitives.
- **WHEN** the MoonBit generator emits `*_js.mbt` and `*_other.mbt` and runs a second time.
- **THEN** the emitted files are byte-for-byte identical on rerun and have identical exported `.mbti` signatures across targets.

### Requirement: SWB-003 Normalized browser event payloads

When a browser DOM event fires on a mounted element or global target, Selûne Web SHALL deliver a plain immutable MoonBit payload struct rather than leaking raw host event handles into application update logic.

#### Scenario: Keyboard, pointer, input, and custom event normalization
- **GIVEN** a mounted component with `keydown`, `pointerdown`, `input`, and custom event handlers.
- **WHEN** the browser dispatches each event.
- **THEN** the handler receives an immutable `KeyPayload`, `PointerPayload`, `InputPayload`, or `CustomEventPayload` containing normalized fields (`code`, `key`, `repeat`, modifiers, coordinates, button, value, selection, composing) with zero raw JS event handles crossing the boundary.

### Requirement: SWB-022 WebIDL generator diagnostics and target contract

When the WebIDL subset generator encounters an unsupported WebIDL construct or a browser-only binding is invoked on a non-browser target without JS import glue, Selûne Web SHALL fail generation with a declaration diagnostic without partially updating output files and SHALL return an explicit typed unsupported outcome at runtime.

#### Scenario: Unsupported WebIDL member fails atomically with diagnostic
- **GIVEN** an input `.webidl` manifest containing an unsupported construct (such as a `mixin`, variadic argument, or union outside the declared subset) alongside previously generated output files on disk.
- **WHEN** the WebIDL subset generator runs.
- **THEN** the generator exits non-zero, reports the source path, line number, and offending declaration name, and leaves all existing generated `*_js.mbt` and `*_other.mbt` files untouched.

#### Scenario: Callback async FFI convention and non-browser unsupported outcome
- **GIVEN** an async browser binding (such as file read, Web Lock acquisition, or audio unlock) generated under the callback plus `AbortHandle` convention.
- **WHEN** invoked on `native` or `wasm-gc` without browser import glue.
- **THEN** the binding synchronously or via its callback reports a typed `UnsupportedTarget` error without throwing or hanging, and JS Promises remain encapsulated inside the JS target adapter.
