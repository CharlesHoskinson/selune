# Runtime ABI WebGPU backend and provenance

## ADDED Requirements

### Requirement: SWB6-028 Atomic frame envelope pre GPU rejection

If any command span in a frame envelope violates byte bounds, ABI digest or renderer generation, then the Jenevelle runtime shall reject the entire frame before issuing its first GPU call.

Priority MUST.

Evidence ceiling L3m.

#### Scenario: Acceptance

- **GIVEN** A staged frame envelope contains multiple linear-memory command spans, an ABI manifest digest and a renderer generation tag.
- **WHEN** Validate every command span against arena bounds, overflow-safe slice checks, the active ABI digest and the current renderer generation before dispatching to the GPU executor.
- **THEN** Valid envelopes proceed to submission while any envelope with an out-of-bounds span, digest mismatch or stale generation is rejected atomically with zero GPU API calls issued.

#### Scenario: Negative control

- **GIVEN** A multi-command frame envelope whose leading spans are valid and whose final command span has a corrupted byte range exceeding the staging arena.
- **WHEN** Submit the frame envelope through the instrumented host bridge and count all WebGL2 or WebGPU calls emitted.
- **THEN** The runtime rejects the full envelope with a typed bounds refusal and records exactly zero host GPU calls.

### Requirement: SWB6-029 Single crossing batched frame submission

When a frame envelope passes admission, the Jenevelle runtime bridge shall transmit all admitted command spans to the host executor in one batched boundary crossing.

Priority MUST.

Evidence ceiling L0.

#### Scenario: Acceptance

- **GIVEN** A scene fixture containing 100 draw items staged into a single admitted frame envelope across the runtime bridge.
- **WHEN** Submit the frame and read upload and bridge crossing instrumentation counters on the host executor.
- **THEN** All 100 admitted draw commands execute from the staged arena within exactly one host boundary crossing per frame.

#### Scenario: Negative control

- **GIVEN** The 100-draw scene fixture executed under a mutant bridge that invokes one host crossing per draw command.
- **WHEN** Run the frame submission harness and inspect the recorded host-crossing count.
- **THEN** The instrumentation records 100 crossings instead of 1 and fails the single-crossing budget check.

### Requirement: SWB6-030 Retained device WebGPU frame execution

When a qualified hardware WebGPU adapter initializes, the Jenevelle WebGPU backend shall submit the shaded 3D PBR, shadow and post-processing passes on the retained GPU device and return identifiable pass readbacks.

Priority MUST.

Evidence ceiling L0.

#### Scenario: Acceptance

- **GIVEN** A browser environment exposes a qualified non-fallback hardware WebGPU adapter and device.
- **WHEN** Initialize the runtime on the retained WebGPU device, execute the 3D PBR, shadow map and post-processing passes on the configured canvas, and capture pass readbacks.
- **THEN** The retained WebGPU device submits all passes without falling back to WebGL2, returns non-blank identifiable pass readbacks, and matches hardware WebGL2 reference renders within the pinned lookdev tolerance.

#### Scenario: Negative control

- **GIVEN** The WebGPU reference scene running under three fault mutants that respectively destroy the probed device and render on WebGL2, emit OpenGL clip-depth conventions instead of WebGPU zero-to-one depth, or omit render-target vertical orientation adjustment.
- **WHEN** Run the WebGPU execution verifier against each mutant.
- **THEN** The verifier rejects the silent WebGL2 substitution and detects both the clip-depth clipping error and the vertically inverted output image.

### Requirement: SWB6-031 Qualified backend fallback selection

If the preferred GPU backend fails capability qualification or exposes only a software adapter, then the Jenevelle runtime shall select the next qualified backend or static checkpoint and emit a typed fallback reason.

Priority MUST.

Evidence ceiling L1.

#### Scenario: Acceptance

- **GIVEN** A runtime startup sequence configured with the ordered backend ladder WebGPU to WebGL2 to static checkpoint.
- **WHEN** Probe backend capabilities on hosts where WebGPU is unavailable, reports a software rasterizer adapter, or fails device creation, and again where WebGL2 is also unavailable.
- **THEN** The runtime deterministically selects the highest qualified backend or static checkpoint, renders without throwing an unhandled error, and records a typed fallback reason in diagnostics.

#### Scenario: Negative control

- **GIVEN** A test harness that denies WebGPU requestDevice after adapter acquisition succeeds, and a second run that forces a software WebGPU adapter such as SwiftShader.
- **WHEN** Initialize the runtime and inspect the selected backend, rendered output and emitted fallback reason.
- **THEN** Both runs fall back to WebGL2 with explicit typed reasons, and any attempt to submit the forced software WebGPU run as qualified hardware evidence is rejected.

### Requirement: SWB6-032 Device and context loss recovery

When a WebGL2 context or WebGPU device loss occurs, the Jenevelle runtime shall increment the renderer generation, reject stale-generation submissions, and restore rendering from committed asset state on recovery.

Priority MUST.

Evidence ceiling L1.

#### Scenario: Acceptance

- **GIVEN** A live runtime rendering a committed glTF and IBL scene on WebGL2 or WebGPU.
- **WHEN** Trigger WEBGL_lose_context followed by restoreContext on WebGL2, or device.destroy on WebGPU with replacement canvas recovery, and capture the restored frame.
- **THEN** The renderer generation increments monotonically, stale-generation handles are purged and rejected, committed CPU asset state re-uploads cleanly, and the restored frame matches the pre-loss reference with zero GPU errors.

#### Scenario: Negative control

- **GIVEN** A recovery test that delivers an asynchronous upload completion tagged with the pre-loss generation after recreation, and a mutant that omits GPU asset re-upload on context restore.
- **WHEN** Execute both recovery scenarios and verify generation fencing and restored image output.
- **THEN** The runtime discards the stale-generation upload with zero GPU mutations, and the blank-frame verifier catches the missing asset re-upload mutant.

### Requirement: SWB6-033 Tested render target format and sample negotiation

The Jenevelle render-target allocator shall probe actual device attachment completeness and select a verified color format and multisample count for every active pass.

Priority MUST.

Evidence ceiling L0.

#### Scenario: Acceptance

- **GIVEN** An active rendering pipeline requiring HDR multisampled opaque, transmissive and resolve render targets across devices with varying floating-point renderability and sample limits.
- **WHEN** Allocate render targets by probing actual framebuffer attachment completeness and resolve compatibility for candidate color formats and sample counts.
- **THEN** Every active pass receives a verified complete render target configuration and resolves without framebuffer-incomplete errors.

#### Scenario: Negative control

- **GIVEN** A capability fault hook that forces floating-point multisample attachment creation to report framebuffer incomplete while also rejecting the packed-float intermediate fallback.
- **WHEN** Run the render-target allocator against the faulted device profile.
- **THEN** The allocator refuses the incomplete targets and falls back cleanly or reports a typed capability refusal rather than issuing draws to an incomplete framebuffer.

### Requirement: SWB6-034 Cross backend uniform ABI layout parity

The Jenevelle ABI schema compiler shall generate WebGL2 and WebGPU uniform block layouts whose first and final sentinel fields read back identically from linked device buffers across both backends.

Priority MUST.

Evidence ceiling L2.

#### Scenario: Acceptance

- **GIVEN** The canonical ABI schema defines the 256-byte Material UBO, 32-byte light header with 80-byte Light records, 672-byte UV table and 256-byte dynamic stride alignment for both GLSL ES 3.00 and WGSL.
- **WHEN** Compile both shader targets, pack sentinel values into the first and final fields of every uniform block, upload to WebGL2 and WebGPU device buffers, and read back the linked field values.
- **THEN** Both backends report identical ABI descriptor digests and read back bit-exact sentinel values for every first and final block field.

#### Scenario: Negative control

- **GIVEN** Layout mutants that shorten the light header from 32 bytes to 16 bytes, swap two adjacent block fields, or alter a matrix column stride on one backend.
- **WHEN** Run the cross-backend ABI parity verifier and sentinel readback harness against each mutant.
- **THEN** Every mutant fails the ABI digest check and produces mismatched sentinel readbacks across the backends.

### Requirement: SWB6-035 Tracked runtime provenance and hardware receipts

The Jenevelle verification harness shall record the git tree identifier, loaded runtime module SHA-256 digests, verbatim adapter fields, non-fallback hardware classification and median frame time in every measured release receipt.

Priority MUST.

Evidence ceiling L0.

#### Scenario: Acceptance

- **GIVEN** A tracked release verification run executing the reference scenes on a hardware GPU adapter.
- **WHEN** Emit the release receipt and validate it with the provenance and qualification verifier.
- **THEN** The receipt TREE equals git rev-parse HEAD tree, every loaded runtime module matches its recorded SHA-256 digest, adapter info fields are preserved verbatim, hardware qualification confirms a non-fallback adapter, and median frame time per scene stays within budget.

#### Scenario: Negative control

- **GIVEN** A receipt whose loaded runtime module is mutated by one byte after capture, and a second receipt captured on a SwiftShader software rasterizer labeled as hardware.
- **WHEN** Submit both altered receipts to the release verifier.
- **THEN** The verifier reports a module SHA-256 mismatch on the first receipt and rejects the spoofed software-rasterizer hardware claim on the second receipt.

### Requirement: SWB6-036 Like for like reference comparison and GPU dispose hygiene

The Jenevelle benchmark and lifecycle harness shall refuse parity comparisons whose enabled pass sets differ and confirm zero leaked live GPU objects after runtime disposal.

Priority MUST.

Evidence ceiling L0.

#### Scenario: Acceptance

- **GIVEN** A parity benchmark comparing Jenevelle against a reference renderer with matched enabled pass lists, followed by full scene creation and runtime disposal.
- **WHEN** Validate the comparison receipt pass manifests and query live GPU object counters for buffers, textures, framebuffers, renderbuffers, vertex arrays, pipelines and programs after dispose.
- **THEN** The harness accepts the comparison only with identical pass sets on both engines and confirms every live GPU object counter returns to zero after disposal.

#### Scenario: Negative control

- **GIVEN** A parity comparison receipt where bloom is disabled on only one renderer, and a lifecycle mutant that leaks one GPU texture during runtime disposal.
- **WHEN** Execute both the comparison manifest checker and the disposal hygiene harness.
- **THEN** The benchmark harness refuses the mismatched comparison receipt and the lifecycle harness detects the non-zero leaked texture count and fails.
