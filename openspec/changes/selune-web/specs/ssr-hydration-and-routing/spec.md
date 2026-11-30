## ADDED Requirements

### Requirement: SWB-015 Safe HTML serialization and pre-hydration input adoption

When `HtmlServer` renders a view tree to HTML or `HtmlHydrate` adopts a server-rendered control whose live value differs from both the server HTML and the initial model, Selûne Web SHALL serialize strictly under the shared safe HTML and URL policy and replay pre-hydration user or autofill edits through the control's handler before reconciling.

#### Scenario: Safe HTML rendering paired with pre-hydration autofill adoption
- **GIVEN** a view rendered by `HtmlServer` containing escaped user text, a safe attribute value, and `<input value="">` that the user or browser autofill changed to `"selune"` before client hydration mounted.
- **WHEN** `HtmlServer` emits HTML and `HtmlHydrate` attaches to the existing DOM node.
- **THEN** the emitted HTML satisfies `SWB-021` safe serialization and `HtmlHydrate` replays `"selune"` once through the control's input handler before reconciling against the updated model instead of wiping the user's text.

### Requirement: SWB-016 Typed URL router with link interception

When a user activates an unmodified same-origin link whose URL matches a declared route and click handling was not cancelled, `BrowserRouter` SHALL navigate via the History API without full page reload.

#### Scenario: Same-origin route click vs modifier or cancelled click
- **GIVEN** a `BrowserRouter` with route `/worlds/:id` and an `<a href="/worlds/42">` element.
- **WHEN** the user clicks without modifiers, and separately clicks with `ctrl` or after a handler calls `preventDefault`.
- **THEN** the unmodified uncancelled click updates the route model via `pushState` without reload, while modified or cancelled clicks are left untouched.

### Requirement: SWB-021 Safe HTML, attribute, URL, and CSP policy

When `HtmlServer` serializes HTML or `BrowserHost` mutates the live DOM, Selûne Web SHALL enforce one shared policy validating tag and attribute grammars, emitting void elements without end tags, refusing or escaping raw-text `<script>` and `<style>` elements, rejecting string `on*` attributes and `javascript:`, `data:`, or protocol-relative URLs, and embedding hydration payloads with breakout escaping and CSP nonce support.

#### Scenario: Reject invalid names, string handlers, dangerous URLs, and raw-text script breakout identically in SSR and live DOM
- **GIVEN** view nodes containing an invalid tag or attribute name (`"div onclick=x"`, `"x>y"`), a string `"onclick"` attribute, URL sinks (`href`, `src`, `action`, `formaction`) set to `"javascript:alert(1)"`, `"data:text/html,..."`, `"//evil.example/x"`, or `"/\\evil.example/x"`, a `<script>` node, and void elements `<br>` and `<input>`.
- **WHEN** evaluated by `HtmlServer` and by `BrowserHost`/`TestHost`.
- **THEN** both paths reject invalid tag/attribute names, string `on*` attributes, disallowed URL schemes, and raw `<script>`/`<style>` injection before emission or DOM mutation, and `HtmlServer` emits void elements without closing end tags (rejecting void-element children).

#### Scenario: CSP nonce-safe hydration payload embedding
- **GIVEN** an initial model payload containing `"</script><script>alert(1)</script>"` and U+2028/U+2029 rendered with CSP `script-src 'nonce-abc123'` (inline scripts disabled).
- **WHEN** `HtmlServer` embeds the hydration state script with `nonce="abc123"`.
- **THEN** the serialized payload escapes `<`, `>`, `&`, U+2028, and U+2029 so it cannot break out of `<script>`, attaches the configured CSP nonce, and executes cleanly under restrictive CSP.

### Requirement: SWB-026 Pre-hydration replay and router navigation guards

When `HtmlHydrate` adopts controls or `BrowserRouter` handles navigation, Selûne Web SHALL replay live text, `checked`, `selected`, and composing edits once with subtree mismatch recovery, and SHALL intercept links only at bubble phase on primary unmodified clicks without `target` or `download` for normalized same-origin `http(s)` routes, handling `popstate` once, unmatched fallbacks, and focus or scroll restoration.

#### Scenario: Pre-hydration control matrix, idempotent re-hydration, and mismatch recovery
- **GIVEN** server-rendered controls with pre-hydration edits across text `<input>`, `<input type="checkbox">` (`checked`), `<select>` (`selected`), an active IME composition, an element with no input handler, and a mismatched server subtree.
- **WHEN** `HtmlHydrate` mounts once, and separately when hydration is invoked a second time on the same root.
- **THEN** live values are sampled before any model write and replayed exactly once (deferring writes while composing, skipping absent handlers safely), mismatched subtrees recover deterministically by replacing the subtree from the model and emitting a typed diagnostic, and a second hydration call produces zero duplicate replay messages.

#### Scenario: Bubble-phase router link guards, popstate, unmatched fallback, and focus/scroll restoration
- **GIVEN** a `BrowserRouter` listening on bubble phase with base href `/app/` and routes `/worlds/:id` plus a declared fallback route.
- **WHEN** clicks arrive with non-primary button (`button != 0`), `target="_blank"`, `download`, `javascript:`/`data:`/`//other.host`/`/\other.host` hrefs, hash-only links, cross-origin links, an unmatched same-origin link, and a browser back/forward `popstate` event.
- **THEN** all ineligible clicks bypass interception, `popstate` updates the route model exactly once without calling `pushState`, unmatched routes render the declared fallback cleanly, and completed route transitions restore configured focus and scroll position.
