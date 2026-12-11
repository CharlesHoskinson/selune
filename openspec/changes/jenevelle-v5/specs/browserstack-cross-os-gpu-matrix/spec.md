# BrowserStack cross OS GPU matrix

## ADDED Requirements

### Requirement: SWB5-101 Environment injected session credentials

When BrowserStack automation starts, the Jenevelle cloud runner shall read BrowserStack session credentials exclusively from its injected process environment.

#### Scenario: Acceptance

- **GIVEN** An external credential launcher and synthetic sentinel values for BROWSERSTACK_USERNAME and BROWSERSTACK_ACCESS_KEY, with poisoned values in a file, argv and repository configuration.
- **WHEN** Drive the scoped client through successful setup, an error and teardown with captured argv and public outputs.
- **THEN** Only the injected environment values reach the HTTPS client. Command arguments, logs, errors and receipts contain neither sentinel nor derived authentication tokens.

#### Scenario: Negative control

- **GIVEN** A logging mutant that leaks a sentinel or its encoded authorization value, and a loader mutant that reads a credential from argv, a file or project configuration.
- **WHEN** Run the same sentinel and process argument controls.
- **THEN** The control catches forbidden credential input or disclosure.

### Requirement: SWB5-102 Missing or blocked credential environment settlement

If the credential launcher exits unsuccessfully or a required credential environment value is missing or empty, then the Jenevelle cloud runner shall emit an unknown blocked outcome for every unstarted cloud case.

#### Scenario: Acceptance

- **GIVEN** An external launcher returning exit 75, a separate nonzero launcher exit, and launches with each credential variable absent and empty in turn.
- **WHEN** Request the full matrix with session-creation, retry and prompt counters.
- **THEN** Every unstarted row settles once as unknown and blocked. Each case makes zero BrowserStack session requests, retries or secret prompts.

#### Scenario: Negative control

- **GIVEN** A mutant that retries the exit-75 launcher, opens a session with missing environment, or tries another credential source.
- **WHEN** Run it with the same counters.
- **THEN** The zero-request and no-retry or no-prompt controls detect the defect.

### Requirement: SWB5-103 Required cloud target records

When the BrowserStack matrix is planned, the Jenevelle cloud runner shall enumerate each required operating system browser and device case.

#### Scenario: Acceptance

- **GIVEN** The declared Windows 11, macOS, real iOS and real Android target rows.
- **WHEN** Resolve the allowed provider capability tuples with the pinned profile.
- **THEN** The plan contains each desktop and real-device row including the explicit fallback modes.

#### Scenario: Negative control

- **GIVEN** A missing iOS row replaced by an emulated Chromium mobile profile.
- **WHEN** Validate the plan against the required matrix.
- **THEN** The missing or emulated row remains unfulfilled.

### Requirement: SWB5-104 Cloud execution class evidence

When a BrowserStack case finishes, the Jenevelle cloud runner shall classify its observed renderer evidence.

#### Scenario: Acceptance

- **GIVEN** A case meeting SWB5-081 with provider corroboration of GPU model, driver and graphics backend, a case without corroboration, and a forced WebGL2 case.
- **WHEN** Compare the observed vendor, architecture, false fallback flag, native WGSL receipts and provider facts with the requested profile.
- **THEN** The complete native case qualifies even when browser device and description are empty. The uncorroborated case remains unknown for hardware and the forced case records WebGL2.

#### Scenario: Negative control

- **GIVEN** A requested provider GPU flag copied into the observed hardware verdict, or a graphics record missing driver or backend.
- **WHEN** Run the evidence validator.
- **THEN** It rejects the unsupported hardware label.

### Requirement: SWB5-105 Cloud pixel and timing evidence

When a cloud case renders the pinned fixture, the Jenevelle cloud runner shall capture the profiled pixel and timing evidence.

#### Scenario: Acceptance

- **GIVEN** The pinned fixture and a Safari W3C WebDriver case, with an independent Playwright WebKit screenshot control using the same strict CSP.
- **WHEN** Drain application console, page and CSP events before any screenshot call. Capture live pixels, timings and then the screenshot.
- **THEN** The receipt distinguishes a later attributable screenshot-helper style violation as tool_injected_style. The application verdict retains its observed result.

#### Scenario: Negative control

- **GIVEN** An application-origin or unattributed style-src violation, a weakened unsafe-inline policy, and a static screenshot without expected animated pixels.
- **WHEN** Run application checks before capture and attribute any later diagnostic using its source.
- **THEN** Application CSP or pixel failures fail the row. An attributable post-screenshot helper event alone leaves the application verdict unchanged.

### Requirement: SWB5-106 Session and matrix completeness

When a cloud matrix case cannot complete, the Jenevelle cloud runner shall record its exact terminal verdict.

#### Scenario: Acceptance

- **GIVEN** Provider refusal, timeout and cancelled execution cases with assigned stable row keys.
- **WHEN** Settle each case and tear down established sessions.
- **THEN** Each row remains present with observed verdict and reason and every established session has a teardown result.

#### Scenario: Negative control

- **GIVEN** A summary that silently drops one unsuccessful row.
- **WHEN** Validate matrix completeness.
- **THEN** The omitted row prevents completion.
