# Controls debug helpers live inspector and developer experience

## ADDED Requirements

### Requirement: SWB6-082 Multi touch pinch pan and pointer cancel recovery

When a two-pointer touch gesture interacts with the canvas, the Jenevelle camera controller shall apply the reference pinch zoom and pan trajectory and release pointer capture cleanly across pointer cancellation.

Priority MUST.

Evidence ceiling L0.

#### Scenario: Acceptance

- **GIVEN** A viewport canvas bound to the Jenevelle camera controller receiving a synthetic two-pointer touch sequence combining pinch distance scaling and midpoint translation followed by pointer release.
- **WHEN** Step the camera controller across the touch frames and compare camera distance, target offset and active pointer capture state against the reference trajectory.
- **THEN** The camera tracks the reference pinch zoom and two-finger pan trajectory within the pinned tolerance and releases all active pointer captures on pointer release or controller detach.

#### Scenario: Negative control

- **GIVEN** An active two-pointer pinch gesture where one active touch pointer receives a pointercancel event mid-pinch, alongside a legacy single-pointer controller baseline.
- **WHEN** Dispatch the pointercancel event and continue moving and releasing the remaining pointer.
- **THEN** The controller continues without any camera jump or retained pointer capture, while any single-pointer overwrite or uncancelled capture mutant fails the trajectory and capture checks.

### Requirement: SWB6-083 Keyboard orbit and guarded pointer lock controls

While the viewport canvas owns input focus, the Jenevelle camera controller shall execute configured keyboard navigation and pointer-lock camera actions within declared angular limits without capturing text-field keystrokes.

Priority MUST.

Evidence ceiling L0.

#### Scenario: Acceptance

- **GIVEN** A focused viewport canvas configured with keyboard orbit and pan bindings, declared pitch and azimuth limits, and epoch-guarded pointer lock enabled.
- **WHEN** Dispatch configured keyboard navigation inputs and pointer-lock look deltas and inspect resulting camera orientation and target positions.
- **THEN** The controller applies every configured keyboard and pointer-lock action within the declared angular limits and exits pointer lock cleanly on unlock.

#### Scenario: Negative control

- **GIVEN** Three input control faults: rejecting the pointer-lock request, blurring the window while a navigation key is held down, and focusing an HTML text input element before pressing navigation keys.
- **WHEN** Execute all three scenarios and observe active held keys, pointer-lock fallback state, camera pose and text-field input delivery.
- **THEN** Pointer-lock denial falls back cleanly to unlocked control without throwing, window blur clears held navigation keys so camera motion halts, and text-field keystrokes reach the input element without moving the camera.

### Requirement: SWB6-084 Isolated batched debug helper overlay

Where debug helpers display axes, grids, bounds, camera frusta, light icons or skeletons, the Jenevelle helper overlay shall render them in a batched overlay isolated from scene depth, bloom input and ray picking.

Priority MUST.

Evidence ceiling L0.

#### Scenario: Acceptance

- **GIVEN** A committed scene revision with axes, grid, bounding boxes, camera frusta, light icons and skeleton helpers enabled in the helper overlay.
- **WHEN** Render the frame, inspect draw-call batching, compare scene pixels outside helper coverage, inspect bloom input buffers and cast scene pick rays.
- **THEN** All active debug helpers render in one batched overlay while scene pixels outside helper coverage, scene depth values, bloom input radiance and ray-pick hits match the helper-hidden reference frame.

#### Scenario: Negative control

- **GIVEN** A depth-writing helper mutant and a pick ray aimed through visible helper geometry toward a scene mesh behind it.
- **WHEN** Compare rendered scene pixels, depth buffers, bloom input and ray-pick hits against the isolated helper reference.
- **THEN** The depth-writing helper mutant is detected by pixel and depth comparison against the helper-hidden baseline, and ray picking passes through helper geometry without ever returning a helper node.

### Requirement: SWB6-085 Scene transactional transform gizmo manipulation

When an operator drags a transform gizmo bound to a picked stable identifier, the Jenevelle gizmo controller shall commit local or world edits through the scene transaction interface and restore the initial transform on drag cancellation.

Priority MUST.

Evidence ceiling L0.

#### Scenario: Acceptance

- **GIVEN** A picked scene node bound by its stable identifier under a transformed parent hierarchy and a transform gizmo configured for local or world translation, rotation and scale.
- **WHEN** Execute translate, rotate and scale gizmo drags and complete each drag to commit.
- **THEN** The gizmo controller commits each local or world transform edit through the scene transaction interface and advances the committed scene revision deterministically.

#### Scenario: Negative control

- **GIVEN** A picked child node nested under a rotated parent node with a recorded initial local transform.
- **WHEN** Drag the gizmo away from the initial pose and trigger drag cancellation before commit.
- **THEN** The controller aborts the pending scene transaction and restores the exact initial local transform with zero translation, rotation or scale drift.

### Requirement: SWB6-086 Frame coherent live scene inspector

When inspecting a rendered frame, the Jenevelle live inspector shall display the committed scene hierarchy, materials, passes, live GPU resources and active backend under one coherent frame identifier.

Priority MUST.

Evidence ceiling L0.

#### Scenario: Acceptance

- **GIVEN** A running Jenevelle runtime rendering a multi-pass scene with the live scene inspector attached.
- **WHEN** Capture an inspector snapshot for a rendered frame and cross-check the reported scene hierarchy, material parameters, active render passes, live GPU resource counters and observed backend against the runtime state.
- **THEN** Every inspector view reflects the same committed frame identifier with exact live GPU object counts and honest hardware or software backend classification.

#### Scenario: Negative control

- **GIVEN** An open live inspector holding a reference to a GPU resource handle created prior to a simulated device-loss event.
- **WHEN** Trigger device loss and restoration with the inspector open and attempt to mutate the stale-generation resource handle through the inspector.
- **THEN** The inspector rejects the stale-generation mutation without GPU errors, refreshes handles under the post-restore frame identifier and reports zero leaked GPU objects after dispose.

### Requirement: SWB6-087 Deterministic input and edit replay diagnostics

When replaying a recorded edit and input log, the Jenevelle replay engine shall reproduce the recorded scene revisions and identify the first diverging revision after any perturbation.

Priority MUST.

Evidence ceiling L0.

#### Scenario: Acceptance

- **GIVEN** A recorded sequence of scene edits and camera or pointer inputs paired with pinned per-revision digests and calibrated frame observations.
- **WHEN** Replay the recorded log from the initial checkpoint through the replay engine and compare every revision digest and frame observation.
- **THEN** The replay engine reproduces every recorded scene revision digest and calibrated frame observation in deterministic order.

#### Scenario: Negative control

- **GIVEN** A copy of the recorded edit and input log with a single scene edit perturbed at an interior revision index.
- **WHEN** Replay the perturbed log against the pinned reference revision sequence.
- **THEN** The replay diagnostics pinpoint the exact first diverging revision index and report the state mismatch without masking the divergence.

### Requirement: SWB6-088 Typed public options facade and TypeScript package

The Jenevelle runtime package shall expose typed options-record APIs with strict TypeScript declarations free of untyped any escape hatches and pass clean consumer type-checking and ESM execution.

Priority MUST.

Evidence ceiling L0.

#### Scenario: Acceptance

- **GIVEN** The packed @jenevelle/runtime tarball installed into a clean consumer project containing the documented TypeScript and ESM examples.
- **WHEN** Audit all published .d.ts files for untyped any types, run strict TypeScript checking via tsc --noEmit --strict, and execute the ESM examples.
- **THEN** Every public runtime and bridge entrypoint exposes typed options-record APIs with zero untyped any escape hatches, strict TypeScript checking passes with zero errors and all ESM examples execute cleanly.

#### Scenario: Negative control

- **GIVEN** Three mutated consumer checks: removing a documented export from the package, introducing a wrong option type in a TypeScript example, and passing an options record missing a required field to a typed bridge entry.
- **WHEN** Run declaration verification, strict TypeScript compilation and runtime bridge admission checks on each mutation.
- **THEN** The removed export and wrong option type fail strict TypeScript compilation, and the incomplete options record is refused before any GPU call executes.

### Requirement: SWB6-089 Eager loader bundle cap and tree shaking isolation

The Jenevelle package build shall keep the eager loader bundle within the pinned compressed size cap and exclude unused renderer subsystems for standalone controller or math imports.

Priority MUST.

Evidence ceiling L0.

#### Scenario: Acceptance

- **GIVEN** The packaged @jenevelle/runtime build, the pinned 16 KiB Brotli eager-loader size cap, and a clean consumer entrypoint importing only standalone controllers or math utilities.
- **WHEN** Measure the compressed eager loader bundle size and inspect the tree-shaken consumer bundle produced by the bundler.
- **THEN** The eager loader bundle stays within the pinned compressed size cap and the standalone controller or math bundle excludes all unused renderer, post-processing and loader subsystem bytes.

#### Scenario: Negative control

- **GIVEN** A mutated controller entrypoint that introduces an eager side-effect import of the full renderer subsystem.
- **WHEN** Bundle the standalone controller consumer and measure the resulting compressed bundle size and retained modules.
- **THEN** The bundle-isolation gate detects the renderer module inclusion and measured bundle inflation and fails the build check.

### Requirement: SWB6-090 Strict CSP and offline single file HTML verification

The Jenevelle delivery harness shall verify both the hosted strict-CSP bundle and the single-file offline HTML artifact against calibrated visual fixtures and fail the gate for a missing bundler or modified inline script bytes.

Priority MUST.

Evidence ceiling L0.

#### Scenario: Acceptance

- **GIVEN** Both the hosted strict-CSP bundle and the bundled single-file offline HTML artifact configured for calibrated visual fixtures under the published Content Security Policy.
- **WHEN** Run the delivery harness against both delivery profiles in Chromium and check rendered fixtures, console output and Content Security Policy violation logs.
- **THEN** Both hosted and offline single-file artifacts match their calibrated visual fixtures under the pinned strict Content Security Policy with zero console errors and zero policy violations.

#### Scenario: Negative control

- **GIVEN** Three delivery fault controls: launching the single-file HTML artifact over file URL with networking disconnected, tampering with one embedded inline script byte against the pinned Content Security Policy hash, and substituting either a blank frame or a missing bundler.
- **WHEN** Run the delivery verification harness across each control.
- **THEN** Any hidden network request fails under disconnected file URL launch, the tampered inline script byte trips the Content Security Policy and fails the gate, and both the blank frame and missing bundler fail the verification gate.
