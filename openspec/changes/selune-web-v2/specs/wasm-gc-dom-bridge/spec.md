# Wasm-GC DOM bridge

## ADDED Requirements

### Requirement: SWB2-001 Live Wasm GC Target Parity

When an application builds for native, js, and wasm-gc, Selûne Web SHALL expose identical public .mbti signatures for each affected package and activate the live Wasm-GC DOM host only through explicit browser bootstrap.

#### Scenario: Live host

- **GIVEN** the same application and a supported browser
- **WHEN** the application starts with the explicit Wasm-GC bootstrap
- **THEN** its DOM lookup, mutation, and event behavior matches the JS host and an absent element returns None through the DomEl? interface

#### Scenario: Headless compatibility

- **GIVEN** the same application without a browser bootstrap
- **WHEN** native and Wasm-GC headless fixtures run
- **THEN** both return their existing typed unsupported outcomes for live DOM calls

### Requirement: SWB2-002 Generated DOM Imports

When the curated WebIDL inputs are generated, Selûne Web SHALL emit a deterministic, versioned Wasm-GC import object with only allowlisted DOM capabilities and reject mismatched ABI versions before live DOM access.

#### Scenario: Reproducible glue

- **GIVEN** the same generator revision and input
- **WHEN** generation runs twice in clean directories
- **THEN** the emitted imports match byte for byte and every required Wasm-GC import resolves

#### Scenario: Version mismatch

- **GIVEN** an older import object and a newer Wasm module
- **WHEN** the loader sees incompatible ABI versions
- **THEN** it returns a typed ABI error before any fixture DOM mutation

### Requirement: SWB2-003 Exact DOM Strings

When transferring a DOM string on Wasm-GC, Selûne Web SHALL select the JS string builtins path only after a successful compile and execution probe and use a bounded adapter when the builtins are unavailable that preserves the same UTF-16 code units.

#### Scenario: Builtins and fallback parity

- **GIVEN** the same fixtures on forced builtins and forced fallback paths
- **WHEN** empty strings, embedded NULs, non-BMP pairs, isolated surrogates and a value spanning a configured chunk boundary pass through a DOMString attribute
- **THEN** both produce the exact input UTF-16 code units and an over-limit value produces the same typed error

#### Scenario: Feature probe and load errors

- **GIVEN** a browser without builtins and a separate malformed module fixture
- **WHEN** the loader starts each case
- **THEN** the first selects the baseline artifact and the malformed module reports a load error

### Requirement: SWB2-004 DOM Handle Ownership

When a live DOM handle is borrowed, retained, used, or released, Selûne Web SHALL enforce instance ownership, generation and lifetime checks and deterministically revoke the instance's handles and listeners at disposal.

#### Scenario: Release and slot reuse

- **GIVEN** a retained handle and two Wasm-GC host instances
- **WHEN** the owner releases it twice, reuses its slot, and the other host attempts access
- **THEN** the second release has no effect, stale and foreign handles fail, and the replacement stays live

#### Scenario: Arena shutdown

- **GIVEN** a host with live handles and listeners and no FinalizationRegistry
- **WHEN** the host is disposed
- **THEN** its live counts reach zero, retained host references are cleared, and a generation at its bound is retired without reuse

### Requirement: SWB2-005 DOM Callback Cancellation

When a Wasm-GC DOM subscription uses an AbortHandle, Selûne Web SHALL deliver normalized immutable event payloads through the v1 host dispatch boundary and suppress work from disposed or aborted subscriptions.

#### Scenario: Dispatch and abort

- **GIVEN** a live listener that can enqueue a normalized MoonBit message
- **WHEN** an event arrives and the subscription is then aborted
- **THEN** the payload has v1 semantics, the host removes the listener once, and a later queued callback cannot deliver a message

#### Scenario: Reentrant dispatch

- **GIVEN** a handler that requests a second dispatch while the first is updating
- **WHEN** the browser invokes the trampoline
- **THEN** the deliveries follow the v1 FIFO and phasing rules

### Requirement: SWB2-006 CSP and Streaming Startup

When a supported browser can stream a CSP-authorized Wasm-GC module, Selûne Web SHALL stream its selected artifact, support an equivalent buffered load for a documented streaming limitation, and meet the published size and startup budgets.

#### Scenario: Restrictive policy

- **GIVEN** an external module and Wasm served with application/wasm under a policy allowing wasm-unsafe-eval and disallowing unsafe-eval
- **WHEN** the page loads
- **THEN** the selected Wasm streams and the DOM fixture runs without inline script or evaluation helpers

#### Scenario: Blocked and buffered startup

- **GIVEN** fixtures with denied Wasm CSP and with a supported buffered fallback condition
- **WHEN** the browser loads each fixture
- **THEN** the denied case returns a typed startup failure and the buffered case produces the same DOM result

#### Scenario: Measured budget

- **GIVEN** one fixed fixture and pinned browser, CPU, network and compression settings
- **WHEN** 30 cold starts per path are recorded for each artifact
- **THEN** incremental Brotli-compressed glue is at most 16 KiB, and streaming median and p95 time to first DOM commit are each at most 110 percent of their buffered values for the same artifact
