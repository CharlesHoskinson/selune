# SelûneCraft — MoonBit 1.0 RC1 3D Browser Voxel Sandbox (Minecraft Clone) Contract

All 4 workers build inside `/home/hoskinson/moonbit-agentic-platform/games/selunecraft/` (`moon.mod` = `"hoskinson/selunecraft"`, zero external deps — pure `moonbitlang/core`!).

## Strict Ownership (Zero Overlapping Edits)
- `runtime-queue` owns: `games/selunecraft/src/world/` (`moon.pkg`, `blocks.mbt`, `noise.mbt`, `world.mbt`, `world_wbtest.mbt`)
- `edit-replay` owns: `games/selunecraft/src/mesher/` (`moon.pkg`, `mesher.mbt`, `mesher_wbtest.mbt`) AND `games/selunecraft/src/physics/` (`moon.pkg`, `physics.mbt`, `raycast.mbt`, `physics_wbtest.mbt`)
- `syntax-identity` owns: `games/selunecraft/src/web/` (`moon.pkg`, `bridge.mbt`, `bridge_wbtest.mbt`) + runs final integration `moon test`, `moon build --target js` (copies bundle to `web/selunecraft_mbt.mjs`), and `moon build --target wasm-gc`.
- `cli-mcp-plugins` owns: `games/selunecraft/web/` (`index.html`, `styles.css`, `atlas.js`, `webgl.js`, `audio.js`, `main.js`), `games/selunecraft/play.sh`, `games/selunecraft/README.md`, and headless Node/Playwright smoke test.

## World Constants & Block IDs (`src/world`)
- Chunk dimensions: `CHUNK_W = 16`, `CHUNK_H = 48`, `CHUNK_D = 16` (`12,288` voxels/chunk).
- World grid: `WORLD_CHUNKS_X = 7`, `WORLD_CHUNKS_Z = 7` (`49` chunks -> `112 × 48 × 112` = `602,112` voxels!).
- `WORLD_W = 112`, `WORLD_H = 48`, `WORLD_D = 112`, `WATER_LEVEL = 14`.
- Block IDs (`Int`, `0..12`):
  - `0 = AIR`
  - `1 = GRASS`
  - `2 = DIRT`
  - `3 = STONE`
  - `4 = SAND`
  - `5 = WATER` (translucent, non-solid)
  - `6 = WOOD` (trunk)
  - `7 = LEAVES` (alpha-tested / canopy)
  - `8 = MARBLE` (House of the Moon white marble)
  - `9 = GLASS` (translucent, solid)
  - `10 = LANTERN` (Silverfire Lantern — emissive `#38BDF8`/`#DCE7F5`)
  - `11 = TEARS_CRYSTAL` (Tears of Selûne — emissive `#38E8C6`)
  - `12 = BEDROCK` (unbreakable bottom layer `y == 0`)

## Package 1 API Contract (`hoskinson/selunecraft/src/world`)
- Constants (`pub const`): `CHUNK_W`, `CHUNK_H`, `CHUNK_D`, `WORLD_CHUNKS_X`, `WORLD_CHUNKS_Z`, `WORLD_W`, `WORLD_H`, `WORLD_D`, `WATER_LEVEL`, and `BLOCK_AIR` .. `BLOCK_BEDROCK` (`0..12`).
- Block property helpers:
  - `pub fn block_is_solid(id : Int) -> Bool` (`id != 0 && id != 5`)
  - `pub fn block_is_opaque(id : Int) -> Bool` (`id != 0 && id != 5 && id != 7 && id != 9`)
  - `pub fn block_is_transparent(id : Int) -> Bool` (`id == 5 || id == 7 || id == 9`)
  - `pub fn block_is_emissive(id : Int) -> Bool` (`id == 10 || id == 11`)
  - `pub fn block_is_breakable(id : Int) -> Bool` (`id > 0 && id != 12 && id != 5`)
  - `pub fn block_name(id : Int) -> String`
- `pub(all) struct Chunk { cx : Int; cz : Int; blocks : FixedArray[Byte]; mut dirty : Bool }`
- `pub(all) struct World { seed : UInt64; chunks : Array[Chunk]; mut dirty_list : Array[Int] }`
- Functions:
  - `pub fn World::generate(seed : UInt64) -> World` (deterministic hills, sandy shores, water lakes at `y<=14`, stone strata, underground caverns, trees, subtle white-marble Moonstone Shrine + glowing Tears crystals near spawn `(56, *, 56)` so player spawns overlooking an iconic scenic vista!)
  - `pub fn World::chunk_index(cx : Int, cz : Int) -> Int` (`cz * WORLD_CHUNKS_X + cx`)
  - `pub fn World::get_block(self : World, x : Int, y : Int, z : Int) -> Int` (returns `BLOCK_AIR` out of bounds)
  - `pub fn World::set_block(self : World, x : Int, y : Int, z : Int, id : Int) -> Bool` (marks chunk dirty AND adjacent chunk dirty if `x%16==0`, `x%16==15`, `z%16==0`, or `z%16==15`!)
  - `pub fn World::spawn_height(self : World, x : Int, z : Int) -> Int` (returns highest solid `y + 1`)
  - `pub fn World::pop_dirty_chunk(self : World) -> Int` (returns chunk index `0..48` or `-1` if none; clears `dirty`)
  - `pub fn World::dirty_count(self : World) -> Int`
  - `pub fn World::world_hash(self : World) -> UInt64` (deterministic digest)

## Package 2A API Contract (`hoskinson/selunecraft/src/mesher`)
Imports `hoskinson/selunecraft/src/world`.
- Packed vertex layout (**9 floats per vertex**, 6 vertices = 2 triangles per visible quad face!):
  `[x, y, z, u, v, tile_id, face_shade, ao, emissive]`
  - `x, y, z`: world-space vertex position (`Double` serialized as floats)
  - `u, v`: quad corner UV (`0.0` or `1.0`)
  - `tile_id`: texture atlas tile index `0..15` (see Atlas Mapping below!)
  - `face_shade`: directional light multiplier (`1.0` top `+Y`, `0.55` bottom `-Y`, `0.85` `±X`, `0.75` `±Z`)
  - `ao`: Minecraft 4-corner smooth ambient occlusion (`0.45`, `0.65`, `0.82`, `1.0` from `3 - (side1 + side2 + corner)`)
  - `emissive`: `1.0` for `LANTERN`/`TEARS_CRYSTAL`, `0.0` otherwise
- Atlas tile mapping (16 tiles in a 4×4 procedural 64×64 pixel-art atlas, 16×16 px per tile):
  - `0=GRASS_TOP`, `1=GRASS_SIDE`, `2=DIRT`, `3=STONE`, `4=SAND`, `5=WATER`, `6=WOOD_SIDE`, `7=WOOD_TOP`, `8=LEAVES`, `9=MARBLE`, `10=GLASS`, `11=LANTERN`, `12=TEARS_CRYSTAL`, `13=BEDROCK`, `14=MARBLE_RUNE`, `15=RESERVED`
- `pub(all) struct ChunkMesh { cx : Int; cz : Int; solid : Array[Double]; water : Array[Double]; quad_count : Int }`
- `pub fn mesh_chunk(world : @world.World, chunk_idx : Int) -> ChunkMesh`
  - Culls internal faces between opaque neighbors; emits water faces only when adjacent to `AIR`; flips quad diagonal cleanly when AO differs across corners (eliminates Minecraft AO anisotropy artifacts!).

## Package 2B API Contract (`hoskinson/selunecraft/src/physics`)
Imports `hoskinson/selunecraft/src/world`.
- `pub(all) struct RayHit { hit : Bool; bx : Int; by : Int; bz : Int; px : Int; py : Int; pz : Int; block_id : Int; dist : Double }`
- `pub(all) struct Player { mut x : Double; mut y : Double; mut z : Double; mut vx : Double; mut vy : Double; mut vz : Double; mut yaw : Double; mut pitch : Double; mut on_ground : Bool; mut in_water : Bool; mut flying : Bool; mut selected_slot : Int; mut blocks_broken : Int; mut blocks_placed : Int }`
- Hotbar slots `0..8` map to block IDs: `[1(GRASS), 2(DIRT), 3(STONE), 8(MARBLE), 6(WOOD), 7(LEAVES), 9(GLASS), 10(LANTERN), 11(TEARS_CRYSTAL)]`.
- Functions:
  - `pub fn Player::spawn(world : @world.World) -> Player` (spawns safely above terrain at `(56.5, spawn_y + 0.1, 56.5)`)
  - `pub fn hotbar_block(slot : Int) -> Int`
  - `pub fn step_player(world : @world.World, player : Player, dt : Double, fwd : Double, strafe : Double, vertical : Double, jump : Bool) -> Unit` (per-axis swept AABB resolution with player half-width `0.3`, height `1.7`, eye height `1.52`, gravity `-22.0`, jump vel `8.2`, water buoyancy, creative fly mode, arena boundary clamping `1.0..111.0`)
  - `pub fn raycast_voxel(world : @world.World, ox : Double, oy : Double, oz : Double, dx : Double, dy : Double, dz : Double, max_dist : Double) -> RayHit` (exact Amanatides-Woo 3D DDA stepping; skips `AIR` and `WATER`)
  - `pub fn break_target(world : @world.World, player : Player) -> Int` (returns broken block ID or `0`; uses eye pos + yaw/pitch look vector, `max_dist = 7.0`)
  - `pub fn place_target(world : @world.World, player : Player) -> Int` (returns placed block ID or `0`; prevents placing inside player's own AABB!)

## Package 3 JS Export Contract (`hoskinson/selunecraft/src/web` -> `web/selunecraft_mbt.mjs`)
Imports `world`, `mesher`, `physics`. Uses MoonBit 1.0 RC1 `moon.pkg` JS exports (`link: { "js": { "exports": [...], "format": "esm" } }` — verify exact syntax with installed `moon` CLI!).
Exports to `web/main.js` (primitive + JSON / Float32-friendly flat outputs):
- `mc_init(seed : Int) -> String` (generates world, spawns player, returns initial HUD JSON)
- `mc_step(dt : Double, fwd : Double, strafe : Double, vert : Double, yaw : Double, pitch : Double, jump : Bool, toggle_fly : Bool, time_speed : Double) -> String`
  - Returns HUD + camera + raycast highlight JSON:
    `{"x":56.5,"y":20.1,"z":56.5,"eyeY":21.62,"yaw":0.0,"pitch":0.0,"onGround":true,"inWater":false,"flying":false,"slot":0,"blockId":1,"blockName":"Grass","broken":0,"placed":0,"dirty":49,"tod":0.28,"hit":true,"bx":56,"by":19,"bz":58,"px":56,"py":20,"pz":58,"hitBlock":1}`
- `mc_set_slot(slot : Int) -> Int`
- `mc_set_time(tod : Double) -> Unit` (`tod` in `[0.0, 1.0)`: `0.25=Noon`, `0.75=Astral Midnight`)
- `mc_break() -> Int`
- `mc_place() -> Int`
- `mc_dirty_count() -> Int`
- `mc_pop_chunk_mesh() -> String`
  - Pops next dirty chunk, meshes it in pure MoonBit, and returns compact JSON:
    `{"idx":24,"cx":3,"cz":3,"quads":312,"solid":[...],"water":[...]}` (or `""` if none dirty).
    *(Rounding coordinates/normals to 3 decimals or using direct numeric arrays keeps JS `JSON.parse` under 1 ms per chunk and works seamlessly on both `--target js` and `--target wasm-gc`!)*
