# Native WebGPU hardware pipeline

## ADDED Requirements

### Requirement: SWB5-081 Hardware evidence classification

When a GPU run is classified, the Jenevelle hardware verifier shall record one evidence class from observed adapter and renderer data.

#### Scenario: Acceptance

- **GIVEN** A corroborated real adapter whose vendor and architecture are present and whose device and description are empty strings. Include a software adapter and a live WebGL2 fallback.
- **WHEN** Verify the observed false fallback flag, actual native WGSL submissions and readbacks, and the graphics record's GPU model, driver and backend.
- **THEN** Only the observed and corroborated case qualifies as hardware_webgpu. Its four browser adapter fields are recorded verbatim.

#### Scenario: Negative control

- **GIVEN** A software renderer with a false fallback flag, and separate adapters with missing vendor, architecture or graphics corroboration.
- **WHEN** Classify the same records.
- **THEN** The known software case is software_webgpu and each uncorroborated case cannot qualify as hardware.

### Requirement: SWB5-082 Native shaded GPU execution

When a qualified hardware adapter is available, the Jenevelle hardware runner shall verify the native WGSL shaded pipeline.

#### Scenario: Acceptance

- **GIVEN** A non-null native adapter with an observed false fallback flag, nonempty adapter vendor and architecture, a real GPUDevice, and corroborated GPU model, driver and graphics backend.
- **WHEN** Submit the main PBR, shadow and post WGSL passes on that device and read back the pinned checkpoints.
- **THEN** The receipt binds successful native submissions and readbacks to the observed adapter and retains empty device or description strings verbatim.

#### Scenario: Negative control

- **GIVEN** A software trace with usable pixels stamped as hardware, or native-looking pixels without qualifying adapter facts or WGSL submissions.
- **WHEN** Inspect the readback provenance, counters and graphics corroboration.
- **THEN** The unsupported hardware claim fails.

### Requirement: SWB5-083 Real device loss recovery

When an active native GPUDevice is destroyed, the Jenevelle runtime shall recover the active snapshot through the profiled fallback chain.

#### Scenario: Acceptance

- **GIVEN** A device qualified under SWB5-081 and SWB5-082 with a focused timeline and selected frame, bone and camera. The browser device and description fields can be empty.
- **WHEN** Call device.destroy, await device.lost and capture the resulting frame.
- **THEN** A fresh canvas reaches live WebGL2 or the declared static view with the exact snapshot and no old-generation submissions.

#### Scenario: Negative control

- **GIVEN** A synthetic event offered as native loss evidence or reuse of the WebGPU-bound canvas.
- **WHEN** Verify the event source and context history.
- **THEN** Neither control can pass native recovery.

### Requirement: SWB5-084 Stale GPU resource refusal

If a GPU resource belongs to an inactive device generation, then the Jenevelle submitter shall reject that resource.

#### Scenario: Acceptance

- **GIVEN** An encoded upload and binding set queued from the previous device generation.
- **WHEN** Resume the callback after native loss and replacement.
- **THEN** No old handle is submitted and the audit records retirement of the old generation.

#### Scenario: Negative control

- **GIVEN** A callback or cache hit that skips the generation check.
- **WHEN** Inject it after the loss fence.
- **THEN** The ownership audit detects a stale submission.

### Requirement: SWB5-085 Post binding startup recovery

If WebGPU startup fails after binding the canvas, then the Jenevelle runtime shall attempt WebGL2 on a replacement canvas.

#### Scenario: Acceptance

- **GIVEN** The RC4 context-mode control with an exception after WebGPU canvas acquisition.
- **WHEN** Start the v5 browser runtime and inspect the old and replacement canvas.
- **THEN** The old context is unconfigured and the new canvas renders the current rig.

#### Scenario: Negative control

- **GIVEN** A fallback that calls getContext on the old canvas.
- **WHEN** Repeat the startup control.
- **THEN** The renderer cannot acquire WebGL2 from the bound canvas.

### Requirement: SWB5-086 Isolated Windows browser run

When the Windows Brave hardware lane runs, the Jenevelle hardware runner shall use its disposable browser profile.

#### Scenario: Acceptance

- **GIVEN** A native Windows runner with an empty temporary directory and approved local Brave path.
- **WHEN** Start the test browser, collect evidence, close it and clean the temporary profile.
- **THEN** The run records independent profile identity and leaves the normal Brave profile untouched.

#### Scenario: Negative control

- **GIVEN** A launch configuration lacking the run-specific user-data-dir.
- **WHEN** Check admission before launch.
- **THEN** The runner refuses the invocation.

### Requirement: SWB5-087 Native run evidence binding

When a native render case settles, the Jenevelle hardware runner shall bind its receipt to the observed run identity.

#### Scenario: Acceptance

- **GIVEN** A native run with fixture, builds, screenshot, loss capture and all four raw adapter.info fields plus a separate graphics corroboration record.
- **WHEN** Verify receipt artifacts on disk and match them to the candidate tree.
- **THEN** The browser fields vendor, architecture, device and description are stored verbatim, including empty strings. The host or provider graphics record supplies GPU model, driver and backend.

#### Scenario: Negative control

- **GIVEN** A copied receipt or a normalizer that fills empty browser device metadata from a graphics record.
- **WHEN** Verify the receipt against the current artifacts and captured browser data.
- **THEN** The check detects identity mismatch or substitution of a raw browser field.

### Requirement: SWB5-088 Native hardware availability reporting

If no eligible native GPU session can execute the case, then the Jenevelle hardware runner shall report an inconclusive native verdict.

#### Scenario: Acceptance

- **GIVEN** A WSL software-only host and a separate qualified GPU-backed host declaration.
- **WHEN** Run discovery in both evidence contexts.
- **THEN** The WSL session remains unknown or unsupported and only an executed native run can pass.

#### Scenario: Negative control

- **GIVEN** A workflow that converts a successful WebGL2 fallback into native evidence.
- **WHEN** Validate the release summary.
- **THEN** The evidence upgrader is rejected.
