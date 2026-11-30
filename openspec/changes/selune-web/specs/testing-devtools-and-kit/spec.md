## ADDED Requirements

### Requirement: SWB-017 Deterministic TestHost, MessageLog replay, and MCP inspection

When a component tree mounts on `TestHost` with an in-memory `MessageLog`, Selûne Web SHALL settle queued renders, commands, and subscriptions deterministically and expose structured replay and inspection snapshots compatible with `libs/mcp`.

#### Scenario: Time-travel replay and MCP snapshot
- **GIVEN** a counter component mounted on `TestHost` with a bounded `MessageLog` of capacity `64` and a configured `settle(max_steps)` bound.
- **WHEN** the test fires three clicks, calls `settle(64)`, and steps the replay cursor back to index `1`.
- **THEN** the inspected model snapshot matches state `1`, cursor bounds remain valid, and the JSON inspection payload conforms to the declared `libs/mcp` snapshot schema.

### Requirement: SWB-018 Accessible headless widget state machines

When an application uses any of the eight `web/kit` headless state machines (`Dialog`, `Popover`, `Menu`, `Tabs`, `Toast`, `Form`, `VirtualList`, `FocusTrap`), Selûne Web SHALL maintain bounded selection and window indices and emit WAI-ARIA attributes without requiring browser styling or JS runtime dependencies.

#### Scenario: VirtualList exact overscan window and Menu bounded wrap navigation
- **GIVEN** a `VirtualList` over `250_000` items with viewport capacity `12` and overscan `3` scrolled to `first_visible = 200_000`, and a `Menu` with `5` items.
- **WHEN** the window is computed and `ArrowDown` wraps past the last menu item.
- **THEN** `VirtualList` returns `[199_997, 200_015]` containing `first_visible` with slice width at most `18` (without silent truncation at `100_000`), and `Menu` wraps to index `0` emitting valid `aria-activedescendant` and `role="menu"` attributes.

### Requirement: SWB-027 MessageLog eviction replay baseline and MCP security

When a bounded `MessageLog` evicts an entry or an application enables the `libs/mcp` inspection and dispatch bridge, Selûne Web SHALL snapshot the base model at the eviction boundary so every retained cursor replays deterministically with effects suppressed under a bounded `settle` limit, and SHALL keep the MCP bridge disabled by default while validating all inbound dispatch payloads as untrusted data.

#### Scenario: Eviction-boundary base snapshot replay and settle termination guard
- **GIVEN** a `MessageLog` of capacity `3` recording messages `[m1, m2, m3, m4]` (evicting `m1`) and a test component with an infinite self-triggering command loop.
- **WHEN** replay seeks to cursor `0`, `1`, and `3` after eviction, and when `settle(32)` runs on the looping component.
- **THEN** cursor `0` yields the snapshotted post-`m1` baseline model, cursors `1..3` deterministically reconstruct states after `m2..m4` with all side-effect commands suppressed during replay, and `settle(32)` terminates cleanly with a typed `SettleLimitExceeded` error.

#### Scenario: Opt-in MCP bridge rejects untrusted or malformed dispatch payloads
- **GIVEN** an application mounted with default configuration (MCP disabled), and separately mounted with the `libs/mcp` bridge explicitly enabled.
- **WHEN** an external caller probes MCP dispatch in default mode, and sends malformed JSON, oversized payloads, or unknown message tags when enabled.
- **THEN** the bridge is absent/disabled by default, and when enabled validates every inbound payload against the declared schema as untrusted data, returning typed validation errors without panicking or mutating application state.

### Requirement: SWB-028 Headless kit keyboard, focus, and ARIA acceptance

When a user interacts via keyboard or assistive technology with `Dialog`, `Popover`, `Menu`, `Tabs`, `Toast`, `Form`, `VirtualList`, or `FocusTrap` from `web/kit`, Selûne Web SHALL enforce each widget's specified keyboard navigation, focus containment and restoration, dismissal behavior, and WAI-ARIA role and state attributes deterministically across `TestHost` and `BrowserHost`.

#### Scenario: Dialog, Popover, and FocusTrap keyboard containment and dismissal
- **GIVEN** mounted `Dialog`, `Popover`, and `FocusTrap` widgets on `TestHost` and `BrowserHost`.
- **WHEN** the user presses `Tab` on the last focusable descendant, `Shift+Tab` on the first, triggers an empty-container trap, clicks outside a `Popover`, or presses `Escape`.
- **THEN** `FocusTrap` wraps focus cyclically (or targets the container fallback when no focusable children exist) and restores prior focus on release, `Dialog` emits `role="dialog"`, `aria-modal="true"`, and `aria-labelledby` while restoring opener/fallback focus on `Escape`, and `Popover` emits `aria-expanded`/`aria-controls` and dismisses on outside click or `Escape`.

#### Scenario: Menu, Tabs, Toast, Form, and VirtualList keyboard and ARIA semantics
- **GIVEN** mounted `Menu` (with typeahead), `Tabs`, `Toast`, `Form`, and `VirtualList` widgets.
- **WHEN** the user navigates `Menu` with `ArrowUp`/`ArrowDown`/`Home`/`End`/typeahead/`Enter`/`Escape`, switches `Tabs` with arrow keys/`Home`/`End`, pauses/dismisses a `Toast`, submits an invalid `Form`, and keyboard-scrolls a `VirtualList`.
- **THEN** `Menu` emits `role="menu"`/`role="menuitem"`/`aria-activedescendant`, `Tabs` maintains roving `tabindex` with `role="tablist"`/`"tab"`/`"tabpanel"`/`aria-selected`/`aria-controls`, `Toast` emits `role="status"`/`"alert"` and `aria-live` while pausing auto-dismiss on focus/hover, `Form` sets `aria-invalid`/`aria-describedby` and emits a post-commit `Focus` command for the first invalid field, and `VirtualList` emits `aria-setsize`/`aria-posinset` with bounded overscan indices.
