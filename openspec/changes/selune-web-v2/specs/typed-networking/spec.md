# Typed networking

## ADDED Requirements

### Requirement: SWB2-007 Typed HTTP Requests

When an application submits an HttpPort request, Selûne Web SHALL encode its typed method, headers and JSON, text or bytes body and decode the response with distinct status, protocol, codec and transport outcomes.

#### Scenario: Payload and status fixtures

- **GIVEN** JSON, text and binary codecs and a fixture server
- **WHEN** each request runs and the server separately returns a declared non-success status or malformed payload
- **THEN** the port returns the expected typed values, status and codec errors and preserves supported response headers

#### Scenario: Transport error

- **GIVEN** a fixture connection that fails before response headers
- **WHEN** the client dispatches a request
- **THEN** the transport failure has a typed outcome distinct from response status and body codec errors

### Requirement: SWB2-008 HTTP Cancellation and Deadline

When an HTTP request is cancelled or reaches its deadline, Selûne Web SHALL abort its live browser attempt and body stream and deliver exactly one terminal outcome across attempts.

#### Scenario: Abort race

- **GIVEN** a request with an active body reader and a queued host success
- **WHEN** the deterministic clock reaches the deadline before success is admitted
- **THEN** the port emits Timeout once, cancels the host reader, and ignores late success

#### Scenario: Retry wait cancellation

- **GIVEN** a request waiting for a retry
- **WHEN** the caller cancels it
- **THEN** the timer is cleared and no new transport attempt starts

### Requirement: SWB2-009 HTTP Retry Policy

When a retryable HTTP failure occurs, Selûne Web SHALL apply a bounded backoff only to replayable requests under the configured attempt and total deadline budgets.

#### Scenario: Replayable retry

- **GIVEN** a retryable GET and a script of retryable failure then success
- **WHEN** the fake clock advances through the bounded delay
- **THEN** one retry starts at the expected time and both attempts share the original deadline

#### Scenario: Unsafe replay

- **GIVEN** a write without an explicit idempotency contract or with a non-replayable body
- **WHEN** its attempt fails
- **THEN** the port reports the failure without submitting it again

### Requirement: SWB2-010 Network Origin and Header Policy

When an HTTP, WebSocket, or SSE request crosses the host boundary, Selûne Web SHALL enforce its configured scheme and exact-origin policy, reject invalid or adapter-owned headers, and preserve browser credential and cross-origin restrictions.

#### Scenario: Browser policy matrix

- **GIVEN** allowed and denied origins, malformed headers, an opaque Fetch response and a credentialed CORS fixture
- **WHEN** requests and policy checks run
- **THEN** disallowed inputs fail before I/O, opaque responses return typed failure, and credentialed results follow the browser's explicit origin and credentials checks

#### Scenario: Redirect and native egress

- **GIVEN** a strict browser origin allowlist and the default native configuration
- **WHEN** the browser sees a redirect and native receives a live request
- **THEN** the browser refuses the redirect and native returns Unsupported without attempting to connect

### Requirement: SWB2-011 Transfer Progress Capabilities

When an application requests transfer progress, Selûne Web SHALL report supported per-attempt byte observations, identify unknown totals and return a typed capability outcome for unavailable upload or download measurements.

#### Scenario: Stream download

- **GIVEN** a readable Fetch response without a trustworthy length for exposed bytes
- **WHEN** the client reads successive chunks
- **THEN** progress is monotone within the attempt and total is absent

#### Scenario: Upload capability

- **GIVEN** strict Fetch and a same-origin XHR fixture with matching connect-src and an explicit policy permitting browser-managed redirects
- **WHEN** each receives a request requiring upload measurement
- **THEN** Fetch reports the capability as unavailable before sending and XHR reports observed upload bytes and one terminal outcome

#### Scenario: Incompatible progress policy

- **GIVEN** an upload requires observed bytes and strict redirect denial on a browser where only XHR exposes upload progress
- **WHEN** the caller submits the request
- **THEN** the port reports an unsupported combination before any upload starts

### Requirement: SWB2-012 WebSocket Session and Queue Bounds

When a WebSocketPort session connects, sends, receives or closes, Selûne Web SHALL enforce typed message codecs and independently bounded inbound and outbound FIFO queues.

#### Scenario: Overload and ordering

- **GIVEN** a connection with small byte and message caps
- **WHEN** a slow host delays sends and the peer exceeds inbound capacity
- **THEN** outbound admission returns QueueFull at its cap, accepted messages retain FIFO order per direction, and inbound overflow closes the session with a typed reason

#### Scenario: Close lifecycle

- **GIVEN** a valid connection and a stale callback from an earlier connection
- **WHEN** the caller closes the connection
- **THEN** one close outcome is emitted and the stale callback cannot change the session

### Requirement: SWB2-013 WebSocket Heartbeat and Reconnect

When an enabled WebSocket heartbeat expires or a retryable disconnect occurs, Selûne Web SHALL use the application's heartbeat codec and bounded reconnect policy and abort that policy on explicit close.

#### Scenario: Reconnect without replay

- **GIVEN** a missing app-level heartbeat reply and an accepted message from the old connection
- **WHEN** the fake clock reaches heartbeat expiry and reconnect delay
- **THEN** one new connection starts and old-session messages are discarded unless the application resubmits them

#### Scenario: Explicit close

- **GIVEN** a reconnect timer and an expired heartbeat callback queued on the old connection
- **WHEN** the caller closes the port
- **THEN** both callbacks have no effect and no new connection starts

### Requirement: SWB2-014 SSE Framing and Resume

When SsePort processes a text/event-stream response or reconnects it, Selûne Web SHALL preserve event framing and event-ID semantics, resume with the last committed event ID under a bounded retry policy, and stop on HTTP 204 or cancellation.

#### Scenario: Framing and resume

- **GIVEN** UTF-8 chunks that split a character and CRLF, comments, multiline data and a complete event with an ID
- **WHEN** the stream breaks after that event is admitted
- **THEN** the app receives the admitted typed event and Fetch sends Last-Event-ID on the next attempt

#### Scenario: Reset and stop

- **GIVEN** an SSE stream with an empty id field and a later 204 response
- **WHEN** the stream reconnects
- **THEN** the empty cursor suppresses Last-Event-ID and 204 stops reconnecting

#### Scenario: Invalid response and queue limit

- **GIVEN** one connection with a response of the wrong media type and another with a paused consumer
- **WHEN** the adapter opens or reads each connection
- **THEN** it rejects the media type and limits pending events, retaining the cursor at the last admitted event block when the queue cannot accept more

#### Scenario: SSE adapter capabilities

- **GIVEN** a host EventSource adapter and a policy that requires redirect denial or custom headers
- **WHEN** the caller requests the session
- **THEN** the port selects the policy-conforming Fetch stream or returns Unsupported before opening the session

### Requirement: SWB2-015 Deterministic Network Mocks

When a test injects mock networking ports, Selûne Web SHALL provide MockHttpPort, MockWebSocketPort and MockSsePort with scripted faults, cancel and retry outcomes and equivalent typed traces on native, js and wasm-gc without network access.

#### Scenario: Cross target transcripts

- **GIVEN** the same fixtures, fake clock, seeded jitter and fault schedule on all three targets
- **WHEN** the test drives normal delivery, transport failure, timeout, cancellation, queue overflow and reconnect
- **THEN** the typed traces match and no browser transport is called

#### Scenario: Reproducible race

- **GIVEN** one scheduled completion and one cancellation at the same logical tick
- **WHEN** the same ordered script runs twice
- **THEN** both traces select the same terminal outcome and clear the same pending work
