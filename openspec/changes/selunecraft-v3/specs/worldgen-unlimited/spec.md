# Spec Delta: SelûneCraft v3 Unlimited world generation

## Purpose

Replace the fixed 49-chunk world with unbounded, seed-deterministic terrain: a six-parameter climate router, composable density functions, noise caves, local aquifers, biome-coherent structures, an ordered chunk status pipeline, streaming with eviction, and region-file persistence. Lessons from minecraft-comprehensive-report.md Part III sections 1-3; no names or data from that game.

## ADDED Requirements

### Requirement: SC3-A-001 Unbounded chunk coordinates

The SelûneCraft world generator shall generate terrain for every chunk coordinate that fits in a signed 32-bit chunk index on the X and Z axes.

#### Scenario: Acceptance

- **GIVEN** a fixed world seed
- **WHEN** chunks are requested at the signed 32-bit X and Z endpoints and at the coordinates next to them on both axes
- **THEN** every chunk key stays distinct and each 64-bit block origin equals its chunk index times 16

#### Scenario: Negative control

- **GIVEN** a generator build that clamps coordinates to the old 49-chunk world
- **WHEN** a chunk outside the old bounds is requested
- **THEN** the acceptance test fails and blocks the change

### Requirement: SC3-A-002 Seed-deterministic chunk data

When the seed, generator version, data-pack digest and chunk coordinate match, the SelûneCraft world generator shall return byte-identical canonical chunk block data on the native, js and wasm-gc targets in every request order.

#### Scenario: Acceptance

- **GIVEN** one seed, generator version and data-pack digest, and the 64 pinned coordinates of src/world/testdata/sc3_a002_coords.txt
- **WHEN** one check invocation runs the native, js and wasm-gc tests, each generating the chunks in two shuffled orders and printing a digest table keyed by chunk coordinate
- **THEN** the six tables cover the pinned set with no duplicate key and the digests agree per key

#### Scenario: Negative control

- **GIVEN** the six tables of the same run with one target digest changed while every target test still passes
- **WHEN** the check compares the tables
- **THEN** the check exits non-zero

### Requirement: SC3-A-003 Six-parameter climate router

The SelûneCraft world generator shall choose the biome of each sample point at its X, Y and Z coordinates from six climate parameters: continentalness, erosion, peaks and valleys, temperature, humidity and depth.

#### Scenario: Acceptance

- **GIVEN** a biome table, the pinned sample grid, parameter quantization and distance metric
- **WHEN** sample points at two depths of one column and one exact tie are routed on every target
- **THEN** each sample biome is the nearest table entry, the two depths give the surface and cave biomes, and the tie goes to the lower biome id

#### Scenario: Negative control

- **GIVEN** a router that ignores the depth parameter
- **WHEN** a cave biome is expected below a mountain biome
- **THEN** the column test reports the surface biome and fails

### Requirement: SC3-A-004 Composable density functions

The SelûneCraft world generator shall compute terrain solidity from a density-function graph that a data pack can replace without code changes.

#### Scenario: Acceptance

- **GIVEN** a data pack that replaces the overworld density graph with a flat-plane graph
- **WHEN** a world is created with that pack
- **THEN** every generated column is solid below the plane and empty above it

#### Scenario: Negative control

- **GIVEN** one pack whose density graph has a cycle and one whose graph names an unknown node
- **WHEN** each pack is loaded
- **THEN** each is rejected before activation with the offending node named and no world is created

### Requirement: SC3-A-005 Noise caves

The SelûneCraft world generator shall carve three-dimensional cave volumes from noise fields in addition to tunnel carvers.

#### Scenario: Acceptance

- **GIVEN** the tunnel carver disabled and the noise-only cave fixture region
- **WHEN** the fixture region is generated
- **THEN** the expected open cave cells of the fixture exist

#### Scenario: Negative control

- **GIVEN** the same fixture with the cave noise node removed
- **WHEN** the fixture region is generated
- **THEN** those cells are solid and the test fails

### Requirement: SC3-A-006 Local aquifers

While a cave volume lies below its local aquifer level, the SelûneCraft world generator shall fill that volume with the fluid of its local aquifer.

#### Scenario: Acceptance

- **GIVEN** two caves in one chunk with different local aquifer levels, and two neighbouring chunks that share an aquifer cell
- **WHEN** the chunks are generated in either order
- **THEN** each cave is filled to its own aquifer level and both chunks agree on fluid and level at the shared face

#### Scenario: Negative control

- **GIVEN** a generator that fills every cave to one global sea level
- **WHEN** the deeper cave is inspected
- **THEN** its fluid surface is at the global level and the test fails

### Requirement: SC3-A-007 Biome-coherent structures

The SelûneCraft world generator shall place each shrine or structure only in a biome that the structure definition lists.

#### Scenario: Acceptance

- **GIVEN** a shrine definition that lists the Moonmeadow and Silverpine biomes and a fixture area known to contain shrines
- **WHEN** structure starts are generated over the fixture area
- **THEN** at least one shrine start exists and every shrine start lies in a listed biome

#### Scenario: Negative control

- **GIVEN** a shrine definition with an empty biome list
- **WHEN** the pack is loaded
- **THEN** the definition is rejected before generation

### Requirement: SC3-A-008 Ordered chunk status pipeline

While a chunk stays in one residency generation, the SelûneCraft chunk streamer shall advance its status only to the next stage in the order empty, structure starts, biomes, noise, surface, carvers, features, light and full.

#### Scenario: Acceptance

- **GIVEN** the chunk pipeline model and the implementation transition trace
- **WHEN** any sequence of generation, load and evict steps runs
- **THEN** every status change inside one residency generation moves exactly one stage forward

#### Scenario: Negative control

- **GIVEN** one mutant that skips the noise stage and one that resets a loaded chunk
- **WHEN** the model checker and the trace check run on each mutant
- **THEN** each mutant gets a counterexample

### Requirement: SC3-A-009 Neighbour readiness for features

When a chunk enters the features status, the SelûneCraft chunk streamer shall hold every in-domain neighbouring chunk at the carvers status or later.

#### Scenario: Acceptance

- **GIVEN** an interior chunk, a chunk on the domain edge and a chunk in a domain corner
- **WHEN** each enters the features status
- **THEN** eight, five and three neighbours are at carvers or later at the moment of entry

#### Scenario: Negative control

- **GIVEN** a mutant that skips the neighbour check
- **WHEN** the model checker runs
- **THEN** it reports a state with a neighbour at the noise status

### Requirement: SC3-A-010 Distance-based eviction

When a dirty chunk becomes eligible for eviction, the SelûneCraft chunk streamer shall keep that chunk loaded until the chunk store acknowledges its current edit revision as durable.

#### Scenario: Acceptance

- **GIVEN** a dirty chunk at revision 2 whose revision 1 write is still in flight
- **WHEN** the chunk becomes eligible for eviction and the revision 1 write is acknowledged
- **THEN** the chunk stays loaded until revision 2 is acknowledged and then it is evicted

#### Scenario: Negative control

- **GIVEN** a streamer that evicts on any acknowledgement
- **WHEN** an edit arrives during an older write and the tab closes after eviction
- **THEN** the reloaded chunk lacks the edit and the test fails

### Requirement: SC3-A-011 Region-file chunk storage

Where the origin private file system is the authoritative back end of a world, the SelûneCraft chunk store shall persist the modified chunks of that world in region files of 32 by 32 chunks.

#### Scenario: Acceptance

- **GIVEN** a browser with the origin private file system
- **WHEN** 1,024 modified chunks of one region are saved and the page reloads
- **THEN** all chunks load back from one region file

#### Scenario: Negative control

- **GIVEN** a region file with one corrupted chunk entry
- **WHEN** the region loads
- **THEN** the other 1,023 chunks load and the damaged entry is quarantined, reported and kept for recovery

### Requirement: SC3-A-012 Off-thread generation

The SelûneCraft world generator shall run chunk generation in a worker so that the render thread never waits for terrain generation.

#### Scenario: Acceptance

- **GIVEN** the game running in a browser with worker support
- **WHEN** the player flies through ungenerated terrain while one worker result is held back
- **THEN** frames continue with zero generation calls and zero blocking waits on the render thread

#### Scenario: Negative control

- **GIVEN** a build that generates chunks on the render thread
- **WHEN** the same flight runs
- **THEN** the frame profile shows generation calls on the render thread and the test fails

### Requirement: SC3-A-013 IndexedDB storage fallback

Where IndexedDB is the authoritative back end of a world, the SelûneCraft chunk store shall persist the modified chunks of that world in IndexedDB.

#### Scenario: Acceptance

- **GIVEN** a world created in a browser without the origin private file system, so IndexedDB is its authority
- **WHEN** 1,024 modified chunks are saved, the page reloads, and later the origin private file system becomes available
- **THEN** all chunks load back unchanged from IndexedDB and the authority does not change

#### Scenario: Negative control

- **GIVEN** an IndexedDB fallback that writes without committing its transaction
- **WHEN** 1,024 chunks are saved and the page reloads
- **THEN** edits are missing and the test fails

### Requirement: SC3-A-014 Retry failed chunk writes

If a chunk write fails, then the SelûneCraft chunk streamer shall keep the unacknowledged edits queued for retry.

#### Scenario: Acceptance

- **GIVEN** a chunk store that fails the first write with a quota error
- **WHEN** an edited chunk is saved
- **THEN** the edit stays queued, the retry succeeds and the chunk reloads with the edit

#### Scenario: Negative control

- **GIVEN** a streamer that drops the edit on a failed write
- **WHEN** the same quota failure happens
- **THEN** the reloaded chunk lacks the edit and the test fails

### Requirement: SC3-A-015 Unsaved world marker

If neither persistent storage back end is available, then the SelûneCraft game shall mark the world as unsaved.

#### Scenario: Acceptance

- **GIVEN** a browser where both storage back ends are unavailable
- **WHEN** the player edits a chunk
- **THEN** the world shows the unsaved marker and the save menu reports that nothing is stored

#### Scenario: Negative control

- **GIVEN** a build that reports success without a back end
- **WHEN** the same edit happens
- **THEN** the save menu claims the world is saved and the test fails

### Requirement: SC3-A-016 Stream chunks around the player

When a world opens or the player chunk or the streaming settings change, the SelûneCraft chunk streamer shall schedule each missing in-domain chunk within the streaming radius by its signed X and Z key.

#### Scenario: Acceptance

- **GIVEN** a stationary spawn, a walk across the old 49-chunk world edge into negative coordinates, and a radius change
- **WHEN** each event happens
- **THEN** every missing in-domain chunk inside the radius is scheduled once by its signed key and chunks at the radius edge reach full

#### Scenario: Negative control

- **GIVEN** a streamer that keys chunks by a dense array index
- **WHEN** the player crosses into negative coordinates
- **THEN** a chunk is scheduled under a wrong key and the test fails

### Requirement: SC3-A-017 Pending chunks block entry

While a destination chunk is pending, the SelûneCraft game shall block player movement, raycasts and block edits into that chunk.

#### Scenario: Acceptance

- **GIVEN** a pending chunk next to the player and a loaded target block beyond it
- **WHEN** the player walks, aims through the pending chunk and places a block
- **THEN** the player stops at the boundary, the ray stops at the first pending boundary, and no edit lands in or beyond the pending chunk

#### Scenario: Negative control

- **GIVEN** a build that treats pending chunks as air
- **WHEN** the player walks toward the pending chunk
- **THEN** the player enters it and the test fails

### Requirement: SC3-A-018 Migration of v2 saves

When a valid v2 save is opened in v3, the SelûneCraft game shall keep the generated terrain, the edits and the player state of that save in the migrated world.

#### Scenario: Acceptance

- **GIVEN** a v2 save with edits, inventory and position
- **WHEN** it is opened in v3
- **THEN** every v2 block, the inventory and the position are equal in the migrated world and the source save is kept until the migration validates

#### Scenario: Negative control

- **GIVEN** a migration that regenerates terrain with the v3 generator
- **WHEN** the same save is opened
- **THEN** v2 terrain differs and the test fails

### Requirement: SC3-A-019 Worker failure handling

If a generation worker cannot start or fails during generation, then the SelûneCraft chunk streamer shall report the failed request without publishing an incomplete chunk.

#### Scenario: Acceptance

- **GIVEN** a worker that cannot be created, and a worker that crashes during the noise stage after startup
- **WHEN** a chunk is requested in each case
- **THEN** each request is reported as failed and no partial chunk reaches the mesher

#### Scenario: Negative control

- **GIVEN** a streamer that publishes whatever the worker produced
- **WHEN** the same crash happens
- **THEN** a partial chunk is meshed and the test fails

### Requirement: SC3-A-020 Discard stale generation replies

When a generation reply arrives without a matching active world, chunk and residency request, the SelûneCraft chunk streamer shall discard that reply.

#### Scenario: Acceptance

- **GIVEN** a chunk evicted without reload, a chunk evicted and reloaded, and a world replaced, each with a request in flight
- **WHEN** the old replies arrive
- **THEN** every old reply is discarded and only matching replies are published

#### Scenario: Negative control

- **GIVEN** a streamer that publishes every reply
- **WHEN** the same sequence runs
- **THEN** the stale reply overwrites the chunk and the test fails

### Requirement: SC3-A-021 Unavailable authoritative store

If the authoritative back end of a world is unavailable, then the SelûneCraft game shall report the world save as unavailable without switching that world to another back end.

#### Scenario: Acceptance

- **GIVEN** a world whose authority is the origin private file system, opened when that file system is unavailable
- **WHEN** the world opens and the file system later returns
- **THEN** the save is reported unavailable, nothing is written to IndexedDB, and saving resumes in the region files when the file system returns

#### Scenario: Negative control

- **GIVEN** a build that falls back to IndexedDB for an existing world
- **WHEN** the same sequence runs
- **THEN** the world loads from a stale or empty IndexedDB store and the test fails

### Requirement: SC3-A-022 Reject stale chunk writes

When a chunk write arrives for a revision older than the durable revision of that chunk, the SelûneCraft chunk store shall reject that write.

#### Scenario: Acceptance

- **GIVEN** revision 2 of a chunk committed while a delayed revision 1 write is still pending, and a disconnect during a retry
- **WHEN** revision 1 is released and the chunk reloads
- **THEN** revision 2 loads, revision 1 is rejected, and the in-memory edit revision survives the disconnect

#### Scenario: Negative control

- **GIVEN** a store that commits writes in arrival order
- **WHEN** the same sequence runs
- **THEN** revision 1 overwrites revision 2 and the test fails

### Requirement: SC3-A-023 Evict clean distant chunks

While a chunk is beyond the eviction distance and has no active dependency or uncommitted edit, the SelûneCraft chunk streamer shall evict that chunk.

#### Scenario: Acceptance

- **GIVEN** a player who travels 100 chunks away and returns past one chunk with a pending write
- **WHEN** the trip ends
- **THEN** zero eligible clean chunks are retained outside the eviction distance, and the chunk with the pending write keeps its edit

#### Scenario: Negative control

- **GIVEN** a streamer that never evicts clean chunks
- **WHEN** the same trip runs
- **THEN** eligible clean chunks remain outside the eviction distance and the test fails

### Requirement: SC3-A-024 Serialized chunk publication

The SelûneCraft chunk store shall serialize revision validation with durable publication for each world and chunk.

#### Scenario: Acceptance

- **GIVEN** two cases: a revision 1 write paused after its preliminary checks and before the serialized validate-and-publish step, and a revision 1 write paused inside that step
- **WHEN** in the first case revision 2 commits and revision 1 is released; in the second a revision 2 write arrives during the pause
- **THEN** in the first case revision 1 is rejected as stale, in the second revision 2 waits or revision 1 aborts, and in both no older write publishes after revision 2 and the reload returns revision 2

#### Scenario: Negative control

- **GIVEN** a store that validates and publishes in separate unserialized steps
- **WHEN** the same pause and release run
- **THEN** revision 1 publishes over revision 2 and the test fails

### Requirement: SC3-A-025 Same-revision write check

If a chunk write repeats the durable revision of that chunk with different bytes, then the SelûneCraft chunk store shall reject that write.

#### Scenario: Acceptance

- **GIVEN** a chunk durable at revision 3
- **WHEN** an identical retry of revision 3 arrives, then a revision 3 write with different bytes arrives
- **THEN** the identical retry succeeds without changing the chunk and the different write is rejected

#### Scenario: Negative control

- **GIVEN** a store that accepts any write at the durable revision
- **WHEN** the different revision 3 write arrives
- **THEN** the chunk bytes change and the test fails
