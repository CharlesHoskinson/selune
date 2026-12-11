# Spec Delta: SelûneCraft v3 Voxel engine and rendering upgrade

## Purpose

Paletted 16-cubed subchunks, greedy meshing with packed vertices, cave connectivity culling, instanced entity drawing, Early-Z-safe point lights, a bloom fallback, an allocation-free frame loop and distant level of detail. Lessons from minecraft-comprehensive-report.md Part II and Part VI.

## ADDED Requirements

### Requirement: SC3-B-001 Paletted subchunks

The SelûneCraft voxel engine shall round-trip block ids and metadata through paletted 16 by 16 by 16 subchunks whose multi-entry palettes use the smallest index bit width that fits the palette length.

#### Scenario: Acceptance

- **GIVEN** subchunks with 2, 5 and 17 distinct block and metadata pairs
- **WHEN** they are stored and reloaded
- **THEN** the index widths are 1, 3 and 5 bits and every block id and metadata value reads back unchanged

#### Scenario: Negative control

- **GIVEN** a four-bit encoder given a 17-entry palette
- **WHEN** the fixture is stored and reloaded
- **THEN** a block reads back wrong and the round-trip check fails

### Requirement: SC3-B-002 Single-value subchunks

Where a subchunk holds a single block id and metadata pair, the SelûneCraft voxel engine shall store that subchunk as one palette entry with no index array.

#### Scenario: Acceptance

- **GIVEN** a subchunk filled with air
- **WHEN** it is stored
- **THEN** its storage holds one palette entry and zero index bytes

#### Scenario: Negative control

- **GIVEN** a subchunk of one block id with two metadata values
- **WHEN** it is stored
- **THEN** it uses a two-entry palette with a 1-bit index array

### Requirement: SC3-B-003 Greedy face merging

The SelûneCraft mesher shall merge adjacent visible coplanar faces into quads that never span faces with a different pass, material, texture tiling, shade, corner ambient occlusion or light sample.

#### Scenario: Acceptance

- **GIVEN** flat, lit, water and cutout floor fixtures
- **WHEN** each is meshed with and without merging
- **THEN** the merged and unmerged meshes decode to the same per-face attributes and a uniform floor becomes one quad

#### Scenario: Negative control

- **GIVEN** the same floor with one corner darkened by ambient occlusion
- **WHEN** it is meshed
- **THEN** the darkened faces are not merged with the others

### Requirement: SC3-B-004 Packed chunk vertices

The SelûneCraft mesher shall encode each terrain vertex in at most 8 bytes.

#### Scenario: Acceptance

- **GIVEN** a meshed chunk
- **WHEN** its vertex buffer is decoded through the versioned WebGL2 layout
- **THEN** the stride is 8 bytes or less and positions, normals, atlas and UV data, shade, ambient occlusion, emissive, block light and sky light decode unchanged

#### Scenario: Negative control

- **GIVEN** a vertex with a coordinate outside the subchunk range
- **WHEN** it is encoded
- **THEN** the encoder rejects it

### Requirement: SC3-B-005 Cave occlusion culling

The SelûneCraft renderer shall skip each subchunk that a connectivity search over known portals proves unreachable from the camera subchunk.

#### Scenario: Acceptance

- **GIVEN** a camera inside a sealed cave
- **WHEN** the frame is culled
- **THEN** no surface subchunk is drawn

#### Scenario: Negative control

- **GIVEN** an open cave mouth and an unloaded neighbour on a visible portal
- **WHEN** a mutant treats unknown connectivity as sealed
- **THEN** a visible marker disappears and the culling test fails

### Requirement: SC3-B-006 Instanced entity drawing

The SelûneCraft renderer shall issue one instanced draw per populated mesh, material and pass batch for the visible mobs, particles and shards.

#### Scenario: Acceptance

- **GIVEN** 200 synthetic sheep instances with one rigid creature pose, 2,000 particle instances and one shard mesh injected into the renderer inputs
- **WHEN** a frame renders
- **THEN** there is one draw per populated mesh, material and pass batch, and per batch the submitted instance ids equal the visible instance ids with no loss or duplicate

#### Scenario: Negative control

- **GIVEN** a build that draws mobs one by one
- **WHEN** the same frame renders
- **THEN** the draw log shows 200 sheep draws and the test fails

### Requirement: SC3-B-007 Early-Z-safe point lights

The SelûneCraft renderer shall shade dynamic point lights in the forward pass without writing depth from the fragment shader.

#### Scenario: Acceptance

- **GIVEN** a scene with 16 dynamic point lights
- **WHEN** the same geometry renders with and without one light
- **THEN** the lit samples differ from the unlit samples and a static check finds no fragment depth write

#### Scenario: Negative control

- **GIVEN** a shader variant that writes gl_FragDepth
- **WHEN** the shader check runs
- **THEN** it rejects the variant

### Requirement: SC3-B-008 Bloom fallback

Where the device does not support float render targets, the SelûneCraft renderer shall draw without the bloom framebuffer and keep emissive colours above the terrain brightness.

#### Scenario: Acceptance

- **GIVEN** a device without float render target support
- **WHEN** a night scene with the Moonglows renders
- **THEN** the frame draws with no bloom pass and the Moonglows are the brightest pixels

#### Scenario: Negative control

- **GIVEN** the same device and a build that requires the bloom framebuffer
- **WHEN** the renderer starts
- **THEN** framebuffer creation fails and the test fails

### Requirement: SC3-B-009 Allocation-free frame loop

While a warmed scene has no chunk uploads, resizes or asset changes, the SelûneCraft renderer shall allocate zero application-owned objects in the instrumented render submission path.

#### Scenario: Acceptance

- **GIVEN** a warmed scene with no uploads, resizes or asset changes, on the wasm-gc target, with the allocation counter around render submission only
- **WHEN** 600 frames render
- **THEN** the counter stays at zero; the frame and HUD bridge are outside the measured path

#### Scenario: Negative control

- **GIVEN** a build that creates a new array for each frame
- **WHEN** the same 600 frames render
- **THEN** the counter rises and the test fails

### Requirement: SC3-B-010 Distant level of detail

While a chunk lies between the full-detail distance and the horizon distance, the SelûneCraft renderer shall draw a cached reduced-detail mesh for that chunk.

#### Scenario: Acceptance

- **GIVEN** a full-detail distance of 8 chunks and a horizon distance of 32 chunks
- **WHEN** a frame renders after the full-detail chunks beyond 8 have been evicted
- **THEN** every chunk from 9 to 32 chunks away draws from the horizon cache with matching border heights

#### Scenario: Negative control

- **GIVEN** a build without level-of-detail meshes
- **WHEN** the same frame renders
- **THEN** no chunk beyond 8 chunks is drawn and the test fails

### Requirement: SC3-B-011 Unknown portals stay visible

While the connectivity of a portal is unknown, the SelûneCraft renderer shall keep the affected already meshed subchunks as candidates for the remaining visibility checks.

#### Scenario: Acceptance

- **GIVEN** a visible portal next to an unloaded neighbour, with meshed subchunks behind it inside and outside the view frustum
- **WHEN** the frame is culled
- **THEN** the in-frustum subchunks are drawn and the out-of-frustum ones are culled by the frustum check, not by the portal

#### Scenario: Negative control

- **GIVEN** a culler that treats unknown portals as sealed
- **WHEN** the same frame is culled
- **THEN** the subchunks are skipped and the test fails

### Requirement: SC3-B-012 Bloom allocation failure

If bloom allocation fails, then the SelûneCraft renderer shall continue in the no-bloom mode.

#### Scenario: Acceptance

- **GIVEN** a device with float render targets whose bloom framebuffer allocation is forced to fail
- **WHEN** the renderer starts
- **THEN** frames draw in the no-bloom mode and the emissives stay the brightest pixels

#### Scenario: Negative control

- **GIVEN** a build that stops on the failed allocation
- **WHEN** the same failure happens
- **THEN** the renderer stops drawing and the test fails
