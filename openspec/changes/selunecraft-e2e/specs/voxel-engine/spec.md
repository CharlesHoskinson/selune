# Spec Delta: SeluneCraft Voxel Engine

## Purpose
Pure-MoonBit deterministic voxel world generation, face-culled smooth-AO chunk meshing, swept AABB collision physics, 3D DDA raycasting, and ESM bridge exports for `games/selunecraft/`.

## ADDED Requirements

### Requirement: Deterministic 49-chunk voxel world generation (SC-001)
When initialized with a 64-bit seed, the SeluneCraft world generator SHALL construct 49 deterministic chunks totaling 602112 voxels across 13 block types and mark adjacent chunks dirty for every boundary block edit.

#### Scenario: Identical seeds yield identical world hashes
- **GIVEN** two fresh calls to `World::generate` with seed `20261128UL`
- **WHEN** the engine computes `World::world_hash` for each world
- **THEN** both 64-bit hashes are identical and all 49 chunks start dirty

#### Scenario: Boundary edit propagates dirty flag to neighbor chunk
- **GIVEN** a generated world with all dirty flags cleared
- **WHEN** `World::set_block` modifies a voxel at chunk edge `x = 16`
- **THEN** both chunk `(1, cz)` and neighbor chunk `(0, cz)` are marked dirty

### Requirement: Face-culled chunk mesher with smooth 4-corner AO (SC-002)
When meshing a dirty chunk, the SeluneCraft chunk mesher SHALL emit 9-float vertices into separate solid and water buffers, cull internal opaque neighbor faces, and compute 4-corner smooth ambient occlusion with diagonal flip.

#### Scenario: Internal opaque faces are culled
- **GIVEN** two adjacent solid stone blocks sharing an interior face
- **WHEN** `mesh_chunk` builds the chunk geometry
- **THEN** zero vertices are emitted for the shared interior face and solid buffer length is a multiple of 54 floats per quad

#### Scenario: Translucent water separates from solid geometry
- **GIVEN** a chunk containing water at `y = 14` adjacent to air above
- **WHEN** `mesh_chunk` runs
- **THEN** top water faces enter the `water` buffer while opaque terrain faces enter the `solid` buffer

### Requirement: Swept AABB physics and 3D DDA voxel raycasting (SC-003)
When stepping player movement or raycasting up to 7.0 blocks, the SeluneCraft physics engine SHALL resolve per-axis swept AABB collisions, reject breaking bedrock block 12, and reject placing a block overlapping the player bounding box.

#### Scenario: Bedrock cannot be broken
- **GIVEN** a player aiming directly at a bedrock voxel (`id = 12`) within 7.0 blocks
- **WHEN** `break_target` executes
- **THEN** the return value is `0` and the bedrock voxel remains unchanged

#### Scenario: Self-intersecting placement is refused
- **GIVEN** a player looking down at the block immediately beneath their feet
- **WHEN** `place_target` attempts to place a solid block inside the player AABB
- **THEN** the return value is `0` and no block is placed inside the player

### Requirement: MoonBit-to-JavaScript ESM engine bridge (SC-004)
When compiled for the browser JavaScript target, the SeluneCraft web bridge SHALL export all 9 engine functions returning JSON HUD state, chunk mesh payloads, and benchmark metrics.

#### Scenario: Bridge lifecycle executes deterministically
- **GIVEN** a freshly initialized world via `mc_init(2026)`
- **WHEN** the host invokes `mc_step`, `mc_pop_chunk_mesh`, `mc_set_slot`, `mc_break`, and `mc_place`
- **THEN** each call returns valid JSON or integer status codes without throwing exceptions
