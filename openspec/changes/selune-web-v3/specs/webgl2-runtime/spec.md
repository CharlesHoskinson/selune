# WebGL2 runtime

The WebGL2 port owns graphics resources. SelûneCraft owns scene construction and rendering decisions.

## ADDED Requirements

### Requirement: SWB3-011 WebGL2 context profile

When the renderer opens its canvas, the Jenevelle WebGL2 port shall request the pinned context attributes.

#### Scenario: Acceptance

- **GIVEN** the pinned, target-specific SWB3-011 fixture
- **WHEN** the acceptance runner executes the case
  > Capture WebGL2 creation parameters on two browsers and the native fault port.
- **THEN** the runner compares the typed output and recorded effects with the fixture
  > The profile requests stencil true. Capability denial returns a typed result before resource creation.

#### Scenario: Negative control

- **GIVEN** the same fixture and the SWB3-011 mutant
- **WHEN** the runner injects the defect
  > Start a WebGL1 or stencil-free context for the v3 path.
- **THEN** that case rejects the mutant for the changed observable outcome

Acceptance command from the reviewed repository root.

```sh
node scripts/verify-web-v3.mjs --requirement SWB3-011
```

### Requirement: SWB3-012 Graphics handle ownership

If a graphics handle belongs to a different context or generation, then the Jenevelle WebGL2 port shall refuse its use.

#### Scenario: Acceptance

- **GIVEN** the pinned, target-specific SWB3-012 fixture
- **WHEN** the acceptance runner executes the case
  > Exercise buffer, VAO, shader, program, texture, renderbuffer and framebuffer create, release, recycle and context loss.
- **THEN** the runner compares the typed output and recorded effects with the fixture
  > No stale or cross-context operation reaches WebGL. Release occurs once for every owned resource.

#### Scenario: Negative control

- **GIVEN** the same fixture and the SWB3-012 mutant
- **WHEN** the runner injects the defect
  > Accept a reused slot without comparing its generation.
- **THEN** that case rejects the mutant for the changed observable outcome

Acceptance command from the reviewed repository root.

```sh
node scripts/verify-web-v3.mjs --requirement SWB3-012
```

### Requirement: SWB3-013 Packed terrain attributes

When the renderer binds packed v1 terrain, the Jenevelle WebGL2 port shall bind two unsigned integer words per eight-byte vertex.

#### Scenario: Acceptance

- **GIVEN** the pinned, target-specific SWB3-013 fixture
- **WHEN** the acceptance runner executes the case
  > Upload pinned little-endian vertex records and capture integer attribute configuration and shader reconstruction.
- **THEN** the runner compares the typed output and recorded effects with the fixture
  > The uvec2 path yields the expected attributes at chunk seams and signed positions.

#### Scenario: Negative control

- **GIVEN** the same fixture and the SWB3-013 mutant
- **WHEN** the runner injects the defect
  > Use normalized floating attributes or a stride other than eight.
- **THEN** that case rejects the mutant for the changed observable outcome

Acceptance command from the reviewed repository root.

```sh
node scripts/verify-web-v3.mjs --requirement SWB3-013
```

### Requirement: SWB3-014 Subchunk replacement and removal

When a new mesh supersedes a packed subchunk, the Jenevelle renderer shall replace the prior GPU resources for its signed subchunk key.

#### Scenario: Acceptance

- **GIVEN** the pinned, target-specific SWB3-014 fixture
- **WHEN** the acceptance runner executes the case
  > Upload a two-subchunk chunk, edit one to empty, evict the chunk, then revisit after newer uploads.
- **THEN** the runner compares the typed output and recorded effects with the fixture
  > The empty subchunk removes its prior VAO and VBO. Other subchunks remain live until their own release.

#### Scenario: Negative control

- **GIVEN** the same fixture and the SWB3-014 mutant
- **WHEN** the runner injects the defect
  > Skip the replacement call on empty payload.
- **THEN** that case rejects the mutant for the changed observable outcome

Acceptance command from the reviewed repository root.

```sh
node scripts/verify-web-v3.mjs --requirement SWB3-014
```

### Requirement: SWB3-015 Instanced rendering

When the application submits a same-kind instance batch, the Jenevelle WebGL2 port shall issue one instanced draw for that batch.

#### Scenario: Acceptance

- **GIVEN** the pinned, target-specific SWB3-015 fixture
- **WHEN** the acceptance runner executes the case
  > Compare ordinary and instanced scene outputs using 200 synthetic sheep and mixed item, gear, light and VFX fixtures.
- **THEN** the runner compares the typed output and recorded effects with the fixture
  > Instance counts and identities agree. A batch uses one draw and typed upload offsets match their bounds.

#### Scenario: Negative control

- **GIVEN** the same fixture and the SWB3-015 mutant
- **WHEN** the runner injects the defect
  > Issue one draw per instance or submit trailing capacity as active data.
- **THEN** that case rejects the mutant for the changed observable outcome

Acceptance command from the reviewed repository root.

```sh
node scripts/verify-web-v3.mjs --requirement SWB3-015
```

### Requirement: SWB3-016 Depth stencil bloom transfer

When bloom requires depth transfer, the Jenevelle renderer shall blit depth between framebuffer attachments with the pinned depth-stencil format.

#### Scenario: Acceptance

- **GIVEN** the pinned, target-specific SWB3-016 fixture
- **WHEN** the acceptance runner executes the case
  > Create the BLOOM scene, inspect DEPTH24_STENCIL8 and trace glBlitFramebuffer with DEPTH_BUFFER_BIT and NEAREST at each tested viewport and device ratio.
- **THEN** the runner compares the typed output and recorded effects with the fixture
  > Attachments are complete. Depth transfer has zero GL errors and matches the occlusion fixture.

#### Scenario: Negative control

- **GIVEN** the same fixture and the SWB3-016 mutant
- **WHEN** the runner injects the defect
  > Blit from a color-only source or mismatched depth attachment.
- **THEN** that case rejects the mutant for the changed observable outcome

Acceptance command from the reviewed repository root.

```sh
node scripts/verify-web-v3.mjs --requirement SWB3-016
```

### Requirement: SWB3-017 Bloom availability fallback

If float color targets or bloom buffers are unavailable, then the Jenevelle renderer shall select the additive fallback path.

#### Scenario: Acceptance

- **GIVEN** the pinned, target-specific SWB3-017 fixture
- **WHEN** the acceptance runner executes the case
  > Inject extension denial, incomplete framebuffer and allocation refusal before and after resize.
- **THEN** the runner compares the typed output and recorded effects with the fixture
  > No partial bloom graph becomes live. The fallback renders the additive orb glow and releases failed resources.

#### Scenario: Negative control

- **GIVEN** the same fixture and the SWB3-017 mutant
- **WHEN** the runner injects the defect
  > Publish an incomplete framebuffer or omit the glow in fallback.
- **THEN** that case rejects the mutant for the changed observable outcome

Acceptance command from the reviewed repository root.

```sh
node scripts/verify-web-v3.mjs --requirement SWB3-017
```

### Requirement: SWB3-018 Warm render allocation bound

While a warmed render frame runs without uploads or resizes, the Jenevelle renderer shall allocate zero heap objects across application, generated glue, and HUD code.

#### Scenario: Acceptance

- **GIVEN** the pinned, target-specific SWB3-018 fixture
- **WHEN** the acceptance runner executes the case
  > Measure the agreed Wasm-GC and js frame window with particles, rising gear counts, both orbs, shrine lights, and HUD active while submitting typed geometry and uniforms through the linear staging arena (`arena_register`, `gl_*_arena`).
- **THEN** the runner compares the typed output and recorded effects with the fixture
  > Combined Wasm-GC, application, generated glue, and HUD instrumentation reports zero heap allocations, zero per-frame typed-array copies, and zero subarray views.

#### Scenario: Negative control

- **GIVEN** the same fixture and the SWB3-018 mutant
- **WHEN** the runner injects the defect
  > Grow an array at the fifth gear drop, copy vertex or uniform bytes per frame in generated glue, or allocate inside the HUD update.
- **THEN** that case rejects the mutant for the changed observable outcome

Acceptance command from the reviewed repository root.

```sh
node scripts/verify-web-v3.mjs --requirement SWB3-018
```

### Requirement: SWB3-019 Graphics recovery after context loss

When a lost WebGL2 context is restored, the Jenevelle renderer shall reconstruct resources from the current immutable scene inputs.

#### Scenario: Acceptance

- **GIVEN** the pinned, target-specific SWB3-019 fixture
- **WHEN** the acceptance runner executes the case
  > Lose context during a packed upload. Deliver stale callbacks, then restore under a new generation.
- **THEN** the runner compares the typed output and recorded effects with the fixture
  > The rebuilt scene uses current data. Old handles and completions never submit.

#### Scenario: Negative control

- **GIVEN** the same fixture and the SWB3-019 mutant
- **WHEN** the runner injects the defect
  > Reuse a context-loss handle for the replacement generation.
- **THEN** that case rejects the mutant for the changed observable outcome

Acceptance command from the reviewed repository root.

```sh
node scripts/verify-web-v3.mjs --requirement SWB3-019
```

### Requirement: SWB3-020 Bounded submission buffers

If a graphics upload exceeds its declared source or destination range, then the Jenevelle WebGL2 port shall refuse the upload.

#### Scenario: Acceptance

- **GIVEN** the pinned, target-specific SWB3-020 fixture
- **WHEN** the acceptance runner executes the case
  > Submit zero length, offset at end, maximum capacity and one-past-end for matrices, particles, gear and packed vertices.
- **THEN** the runner compares the typed output and recorded effects with the fixture
  > Valid empty and bounded writes preserve capacity and active lengths. The invalid upload causes no partial write.

#### Scenario: Negative control

- **GIVEN** the same fixture and the SWB3-020 mutant
- **WHEN** the runner injects the defect
  > Clamp an invalid source silently or transfer a stale tail.
- **THEN** that case rejects the mutant for the changed observable outcome

Acceptance command from the reviewed repository root.

```sh
node scripts/verify-web-v3.mjs --requirement SWB3-020
```

### Requirement: SWB3-021 Scene pass fidelity

When the game submits the v3 scene fixture, the Jenevelle renderer shall preserve the declared pass outputs.

#### Scenario: Acceptance

- **GIVEN** the pinned, target-specific SWB3-021 fixture
- **WHEN** the acceptance runner executes the case
  > Capture sky, opaque, glass, cutout, decals, viewmodel, Moonglows, shrine beacons and bounded dynamic lights against the pinned fixture.
- **THEN** the runner compares the typed output and recorded effects with the fixture
  > Pass order, occlusion and all 59 declared pure-MoonBit decoded GLB assets match. Unknown portals remain visible.

#### Scenario: Negative control

- **GIVEN** the same fixture and the SWB3-021 mutant
- **WHEN** the runner injects the defect
  > Conflate bloom and lit passes or cull a portal with unknown visibility.
- **THEN** that case rejects the mutant for the changed observable outcome

Acceptance command from the reviewed repository root.

```sh
node scripts/verify-web-v3.mjs --requirement SWB3-021
```

### Requirement: SWB3-076 Checked uniform locations

When a WebGL2 shader program links, the Jenevelle WebGL2 port shall return a typed error for any declared uniform missing an active location.

#### Scenario: Acceptance

- **GIVEN** the pinned, target-specific SWB3-076 fixture
- **WHEN** the acceptance runner executes the case
  > Link the packed v3 terrain (`u_viewProj`, `u_subchunkOrigin`, `u_daylight`) and bloom shader programs and resolve every declared uniform name before issuing a draw call.
- **THEN** the runner compares the typed output and recorded effects with the fixture
  > Every declared uniform resolves to a valid generation-tagged location handle on native, js, and wasm-gc targets.

#### Scenario: Negative control

- **GIVEN** the same fixture and the SWB3-076 mutant
- **WHEN** the runner injects the defect
  > Look up a doubled prefix uniform name (`u_u_subchunkOrigin` or `u_u_viewProj`) or a missing uniform name.
- **THEN** that case rejects the mutant for the changed observable outcome
  > The port returns `UnknownUniform` before any GL draw call instead of passing a null location.

Acceptance command from the reviewed repository root.

```sh
node scripts/verify-web-v3.mjs --requirement SWB3-076
```

### Requirement: SWB3-077 Pure MoonBit glTF binary loader

When the renderer loads a declared GLB model asset, the Jenevelle WebGL2 port shall parse and validate the glTF binary mesh inside MoonBit without JavaScript loader code.

#### Scenario: Acceptance

- **GIVEN** the pinned, target-specific SWB3-077 fixture
- **WHEN** the acceptance runner executes the case
  > Parse all 59 pinned Blender `.glb` assets (`758,064` bytes total, largest `astrolabe_custodian.glb` at `50,188` bytes) through `libs/jenevelle/webgl2/gltf.mbt`, `gltf_gpu.mbt`, and `rig_loader.mbt` and upload vertex and index buffers through the staging arena.
- **THEN** the runner compares the typed output and recorded effects with the fixture
  > Every asset satisfies glTF 2.0 binary framing, `TRIANGLES` mode, `POSITION`/`NORMAL`/`COLOR_0` `VEC3:f32`, `indices` `SCALAR:u16`, finite bounds, `[0,1]` RGB range, zero `extensionsRequired`, and zero external buffers. Shipped JS contains zero glTF loader code.

#### Scenario: Negative control

- **GIVEN** the same fixture and the SWB3-077 mutant
- **WHEN** the runner injects the defect
  > Import a JavaScript glTF loader, supply a nonfinite vertex position, exceed index bounds, or request Draco compression.
- **THEN** that case rejects the mutant for the changed observable outcome

Acceptance command from the reviewed repository root.

```sh
node scripts/verify-web-v3.mjs --requirement SWB3-077
```
