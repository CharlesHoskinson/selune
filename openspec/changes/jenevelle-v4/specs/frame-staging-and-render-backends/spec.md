# Frame staging and render backends

## ADDED Requirements

### Requirement: SWB4-021 Generated ABI admission

If the generated import manifest fails full digest or ABI version validation, then the Jenevelle bootstrap shall refuse startup.

#### Scenario: Acceptance

- **GIVEN** The generated ABI version and full manifest digest for the selected flavor
- **WHEN** Start the pinned shell
- **THEN** Only the admitted manifest is used

#### Scenario: Negative control

- **GIVEN** A mismatch in the final digest word or wrong integer ABI
- **WHEN** Attempt startup
- **THEN** No imports activate and the ABI refusal is visible

### Requirement: SWB4-022 Staged slice bounds

If a GPU staging slice exceeds its capacity or violates its alignment, then the Jenevelle staging arena shall reject the slice.

#### Scenario: Acceptance

- **GIVEN** A live aligned slice ending exactly at arena capacity
- **WHEN** Validate the slice
- **THEN** The returned range is usable in the current frame

#### Scenario: Negative control

- **GIVEN** An offset and length whose machine-integer sum wraps
- **WHEN** Validate the slice
- **THEN** The arena rejects it before any upload reads the bytes

### Requirement: SWB4-023 Frame upload batches

When a frame is ready for upload, the Jenevelle render bridge shall submit one host batch for that frame.

#### Scenario: Acceptance

- **GIVEN** A frame with many dirty transforms in multiple GPU buffers
- **WHEN** Instrument the bridge and buffer writes
- **THEN** One host batch carries all declared destination writes

#### Scenario: Negative control

- **GIVEN** A per-object dispatch mutant
- **WHEN** Run the same fixture
- **THEN** Host crossing count exceeds the one-batch bound

### Requirement: SWB4-024 Worker reply identity

If a worker result has a stale request identity, then the Jenevelle worker pool shall discard the result.

#### Scenario: Acceptance

- **GIVEN** A reply matching generation, residency and scene identity
- **WHEN** Deliver the reply
- **THEN** The result settles its pending request

#### Scenario: Negative control

- **GIVEN** A reply from a replaced world or cancelled asset ticket
- **WHEN** Deliver after the replacement
- **THEN** The active request and active scene stay unchanged

### Requirement: SWB4-025 Renderer fallback ordering

When the preferred GPU backend cannot start, the Jenevelle renderer shall select the first available fallback backend.

#### Scenario: Acceptance

- **GIVEN** A profile with WebGPU unavailable and WebGL2 available
- **WHEN** Start the renderer
- **THEN** WebGL2 renders the pinned frame

#### Scenario: Negative control

- **GIVEN** A profile with both GPU backends unavailable
- **WHEN** Attempt startup
- **THEN** The current static checkpoint and fallback reason remain available

### Requirement: SWB4-026 GPU context recovery

When the active rendering context is lost, the Jenevelle runtime shall retain the current playback snapshot through recovery.

#### Scenario: Acceptance

- **GIVEN** A playing clip with focused timeline, selected bone and a camera bookmark
- **WHEN** Lose the device or context and restore a supported backend
- **THEN** The semantic checkpoint and scene snapshot survive the static fallback and restore

#### Scenario: Negative control

- **GIVEN** A context-loss mutant that clears state or accepts old GPU handles
- **WHEN** Inject loss and a late upload
- **THEN** The control detects the reset or stale submission

### Requirement: SWB4-027 Hidden page suspension

When the document becomes hidden, the Jenevelle playback controller shall suspend frame scheduling and its associated audio.

#### Scenario: Acceptance

- **GIVEN** A visible playing clip and active audio
- **WHEN** Hide the page and inspect scheduler and mixer
- **THEN** Frame and audio work suspend with the playback snapshot retained

#### Scenario: Negative control

- **GIVEN** A visibility listener mutant that leaves one scheduler alive
- **WHEN** Hide the same page
- **THEN** The harness detects work while hidden

### Requirement: SWB4-028 Reduced motion step mode

While reduced motion is requested, the Jenevelle playback controller shall present the scene in deterministic Step mode.

#### Scenario: Acceptance

- **GIVEN** A reduced-motion preference before startup and during a running clip
- **WHEN** Open the route and toggle the preference
- **THEN** No autoplay, sway or idle particle drift remains and spatial transitions are instant

#### Scenario: Negative control

- **GIVEN** An autoplay or spring-transition mutant
- **WHEN** Load with reduced motion enabled
- **THEN** The harness detects a clock advance or spatial transition

### Requirement: SWB4-029 Semantic first response

When a scene route is requested, the Jenevelle HTML server shall return its meaningful scene content in the first response.

#### Scenario: Acceptance

- **GIVEN** A pinned scene and a script-disabled browser
- **WHEN** Open the route
- **THEN** Heading, navigation, clip links, description, digest, validation summary and preview are readable

#### Scenario: Negative control

- **GIVEN** A shell with a client-only title or digest
- **WHEN** Load without JavaScript
- **THEN** The semantic snapshot detects the missing content

### Requirement: SWB4-030 Progressive GPU startup

When first content has painted and the controls are hydrated, the Jenevelle bootstrap shall start the requested heavy scene work.

#### Scenario: Acceptance

- **GIVEN** A slow connection and a pinned viewport route
- **WHEN** Record paint, hydration and module, GPU and decoder startup marks
- **THEN** Heavy work begins after first paint and control hydration

#### Scenario: Negative control

- **GIVEN** A mutant that instantiates WasmGC during shell load
- **WHEN** Collect the same marks
- **THEN** Startup ordering rejects the early work

### Requirement: SWB4-031 Keyboard parity

When an interactive scene control receives a documented keyboard action, the Jenevelle browser shell shall perform the corresponding operation.

#### Scenario: Acceptance

- **GIVEN** A viewport with tabs, menu, modal and timeline
- **WHEN** Use Tab, arrows, Home, End, typeahead, Escape, Space, Enter, PageUp and PageDown where specified
- **THEN** The control performs the documented operation and preserves focus order

#### Scenario: Negative control

- **GIVEN** A mutant that discards invoker focus on dialog close
- **WHEN** Open and dismiss the modal
- **THEN** The keyboard trace detects incorrect focus return

### Requirement: SWB4-032 Accessible scene state

When a meaningful scene state changes, the Jenevelle HTML view shall expose that state in semantic HTML.

#### Scenario: Acceptance

- **GIVEN** A pinned clip with a selected rig and backend switch
- **WHEN** Step through checkpoints and force fallback
- **THEN** Labels, slider value text and live announcements report the specified state and priority

#### Scenario: Negative control

- **GIVEN** A mutant that announces per-frame counters
- **WHEN** Play the clip
- **THEN** The announcement stream contains a prohibited update

### Requirement: SWB4-033 Theme and interaction states

When an interactive surface enters a defined state, the Jenevelle browser shell shall render the semantic token treatment for that state.

#### Scenario: Acceptance

- **GIVEN** Both themes and default, hover, focus-visible, pressed, selected, disabled, loading, empty and error cases
- **WHEN** Inspect computed styles and focus at representative viewports
- **THEN** The token, state, and contrast matrix satisfies the design contract

#### Scenario: Negative control

- **GIVEN** A clipped ring or raw-color mutant
- **WHEN** Focus the control and compare both themes
- **THEN** The token or contrast control detects the defect

### Requirement: SWB4-034 Touch hit area and spacing

While a scene surface is interactive, the Jenevelle browser shell shall expose touch targets at least 48 CSS pixels wide and high with at least 8 CSS pixels separation.

#### Scenario: Acceptance

- **GIVEN** Both phone orientations and the compact desktop playback bar
- **WHEN** Probe actual pointer hit bounds for controls and the scrubber thumb
- **THEN** Each bound and gap meets the floor

#### Scenario: Negative control

- **GIVEN** Adjacent compact controls with overlapping hit padding
- **WHEN** Probe the same points
- **THEN** The collision or gap measurement detects the overlap

### Requirement: SWB4-035 Responsive reading order

When the viewport changes size, the Jenevelle browser shell shall render the specified visual and DOM reading order.

#### Scenario: Acceptance

- **GIVEN** Both desktop and phone review sizes with the inspector open and closed
- **WHEN** Resize and change theme with a focused control
- **THEN** The required geometry, reading order and visible focus persist

#### Scenario: Negative control

- **GIVEN** A phone inspector that forces horizontal scroll
- **WHEN** Open it in landscape
- **THEN** The layout control detects overflow or clipping

### Requirement: SWB4-036 Surface primary actions

When a Jenevelle surface renders, the Jenevelle browser shell shall expose its specified primary action.

#### Scenario: Acceptance

- **GIVEN** Experience, Operate, Read and optional Persuade fixtures
- **WHEN** Inspect visible and accessibility trees
- **THEN** Each surface shows its declared action and mode-specific layout

#### Scenario: Negative control

- **GIVEN** A showcase with equal competing actions or a duplicate heading banner
- **WHEN** Run the surface review
- **THEN** The action or copy check detects the added chrome

### Requirement: SWB4-037 Production shell compatibility

When the Jenevelle production shell is assembled, the Jenevelle release builder shall preserve the v3 strict CSP and generated bridge contract.

#### Scenario: Acceptance

- **GIVEN** Both WasmGC flavors and the v3 release comparison profile
- **WHEN** Inspect the entry closure and load it under strict CSP
- **THEN** The release meets ABI, loader, and production JavaScript gates

#### Scenario: Negative control

- **GIVEN** A handwritten renderer module or inline script injected into the closure
- **WHEN** Build and inspect the release
- **THEN** The v3 carry-forward gates detect it

### Requirement: SWB4-038 Arena ownership fencing

When a producer publishes a packed frame, the Jenevelle staging arena shall transfer read ownership to the current consumer generation.

#### Scenario: Acceptance

- **GIVEN** A producer fills a leased slice followed by a consumer acknowledgement
- **WHEN** Publish and consume the frame
- **THEN** The producer cannot reuse the slice before acknowledgement

#### Scenario: Negative control

- **GIVEN** A lost-context or memory-growth mutant exposing an old view
- **WHEN** Try to consume it after generation change
- **THEN** The stale view is rejected

### Requirement: SWB4-039 Exact evidence badges

When a tool returns an evidence verdict, the Jenevelle evidence view shall display the canonical badge for that verdict.

#### Scenario: Acceptance

- **GIVEN** All ten exact verdict strings in both themes
- **WHEN** Render the inspector and overlay badge fixtures
- **THEN** The accessible text and graphic distinguish each value

#### Scenario: Negative control

- **GIVEN** A mutant mapping timeout to passed
- **WHEN** Render the same input
- **THEN** The exact value comparison detects the upgrade

### Requirement: SWB4-040 Hidden GPU resource generation

If a command batch names an invalid renderer handle generation, then the Jenevelle render backend shall refuse the batch.

#### Scenario: Acceptance

- **GIVEN** A current-generation handle and valid command list
- **WHEN** Submit it
- **THEN** The designated draw appears

#### Scenario: Negative control

- **GIVEN** A handle from before context loss
- **WHEN** Submit it after restoration
- **THEN** No command mutates the replacement device or context
