## ADDED Requirements

### Requirement: SWB-008 Delegated document event dispatch and default prevention

When a delegated event matches an element handler with `prevent_default` enabled, `BrowserHost` SHALL invoke `preventDefault` synchronously only if the handler produces a message, without calling `stopPropagation` on document capture listeners.

#### Scenario: Conditional preventDefault on handled key
- **GIVEN** a capture-delegated `keydown` handler configured with `prevent_default = true` and `passive = false` that returns `Some(msg)` for `Enter` and `None` for `Tab`.
- **WHEN** `Enter` and then `Tab` fire on the focused element.
- **THEN** `Enter` calls `preventDefault` synchronously without stopping propagation while `Tab` leaves the browser default intact.

### Requirement: SWB-009 Controlled inputs with IME and selection preservation

While an IME is composing in a controlled input or textarea, `BrowserHost` SHALL defer writing the model value to the DOM until `compositionend` or abort on `blur` or unmount; otherwise it SHALL skip matching writes, preserve UTF-16 caret endpoints and selection direction, bypass selection-unsupported types such as `email` or `number`, and reconcile `checked` and `select` controls via DOM properties.

#### Scenario: Defer overwrite during IME and abort cleanly on blur or unmount
- **GIVEN** a controlled `<input>` currently between `compositionstart` and `compositionend`.
- **WHEN** a model update triggers a render commit during composition, and separately when `blur` or unmount aborts composition without firing `compositionend`.
- **THEN** `BrowserHost` skips writing `el.value` during composition, clears composing state on `compositionend`, `blur`, or unmount, and reconciles cleanly afterwards.

#### Scenario: Matching-value write skip, backward UTF-16 selection, unsupported input types, and checked/select properties
- **GIVEN** a controlled `<input type="text">` holding astral UTF-16 text with a backward selection `(9, 1)`, a controlled `<input type="number">`, a controlled `<input type="checkbox">`, and a controlled `<select>`.
- **WHEN** reconciliation commits with matching and modified model values.
- **THEN** matching DOM values skip redundant writes, modified text inputs clamp UTF-16 endpoints without splitting surrogate pairs and preserve `"backward"` selection direction, `<input type="number">` bypasses selection APIs without throwing, and checkbox `checked` and `<select>` `value` update via DOM properties.

### Requirement: SWB-010 Modal dialog stack and popover top-layer order

When `BrowserHost` commits modal `<dialog>` elements and popovers in the same flush, `BrowserHost` SHALL open modal dialogs in document order before popovers, record each modal's opener focus target, restore focus to the opener or a declared fallback when a top modal closes via model update or native `Escape` or `close` events, support non-top modal removal without corrupting top focus, and reject depth overflow without altering active modals.

#### Scenario: Top-layer commit order, opener/fallback focus restoration, native close, and non-top removal
- **GIVEN** an outer modal dialog `M1` opened from button `B1`, a nested modal `M2` opened from button `B2` in the same commit as an anchor popover `P1`, and a fallback focus target `F_root`.
- **WHEN** the commit executes, then `M1` is unmounted while `M2` remains top, then `M2` closes via native `Escape`/`close` after `B2` was disconnected from the DOM.
- **THEN** `M1` and `M2` open in document order before `P1`, removing non-top `M1` decrements depth without stealing focus from `M2`, closing top `M2` reconciles model state and moves focus to `F_root` because `B2` is disconnected, and attempting to open a 33rd modal returns a typed depth-overflow error without mutating the active stack.

### Requirement: SWB-011 Global subscriptions and modal-aware shortcuts

While a modal dialog is open or an explicit `modal_hold` token is active in the document, keyboard shortcut subscriptions without `while_modal` enabled SHALL not fire for background actions, and releasing all modal dialogs and `modal_hold` tokens SHALL re-enable background shortcuts immediately.

#### Scenario: Background hotkey suppressed during modal dialog and explicit modal_hold
- **GIVEN** a document shortcut `KeyX` with `while_modal = false` and `Escape` with `while_modal = true`.
- **WHEN** a modal dialog opens and closes, and separately when a non-dialog overlay acquires and releases a keyed `modal_hold` token (or unmounts while holding it).
- **THEN** `KeyX` is suppressed while either a modal dialog or any `modal_hold` token is active, `Escape` continues firing, and releasing all modals and holds immediately re-enables `KeyX`.

### Requirement: SWB-025 Event phasing, passive guard, and reentrant dispatch

When `BrowserHost` registers listeners or receives nested or re-entrant DOM events during render commit or post-commit ref commands, Selûne Web SHALL reject `passive` handlers configured with `prevent_default`, coordinate capture-phase delegation with bubble-phase router listeners, follow deterministic nested handler ordering, and queue re-entrant DOM messages to run in FIFO order after the active flush completes.

#### Scenario: Passive prevent_default rejection and capture-to-bubble router coordination
- **GIVEN** a handler configured with `{ passive: true, prevent_default: true }`, and separately a child `<a href="/next">` inside an ancestor element with a delegated click handler and a bubble-phase `BrowserRouter`.
- **WHEN** listener dispatch validates options and when a click fires on the link.
- **THEN** `passive = true` guarantees `prevent_default` is never called (`prevent == 0`, rejecting the invalid combination), nested handlers run in deterministic target-to-ancestor order, and if a non-passive handler prevents default on capture, the bubble-phase router observes `defaultPrevented == true` and does not navigate.

#### Scenario: Re-entrant focus event queued during post-commit ref command
- **GIVEN** a render commit whose post-commit `Focus(input_ref)` synchronously fires browser `blur` and `focus` events while the commit is finishing.
- **WHEN** those synchronous DOM events enter `BrowserHost`.
- **THEN** any eligible `preventDefault` decision runs synchronously, and the resulting `Blur`/`Focus` messages enqueue onto the runtime FIFO queue to update the model in order strictly after the active commit finishes.
