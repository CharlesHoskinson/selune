# SelûneCraft MoonBit web migration

The migration preserves the authoritative SC3 game contracts. It replaces each shipped hand-written web module behind an independently testable boundary.

## ADDED Requirements

### Requirement: SWB3-058 Atlas module retirement

When the procedural atlas ships through MoonBit, the Selunecraft build shall exclude the hand-written atlas module.

#### Scenario: Acceptance

- **GIVEN** the pinned, target-specific SWB3-058 fixture
- **WHEN** the acceptance runner executes the case
  > Generate legacy and MoonBit atlases with the same seed and pixel settings. Compare byte hashes, UVs and mip behavior.
- **THEN** the runner compares the typed output and recorded effects with the fixture
  > The MoonBit runtime matches the approved atlas fixture and the shipped graph has no atlas.js reference.

#### Scenario: Negative control

- **GIVEN** the same fixture and the SWB3-058 mutant
- **WHEN** the runner injects the defect
  > Shift a material tile or load the retired atlas module through a fallback.
- **THEN** that case rejects the mutant for the changed observable outcome

Acceptance command from the reviewed repository root.

```sh
node scripts/verify-web-v3.mjs --requirement SWB3-058
```

### Requirement: SWB3-059 Generator module retirement

When chunk generation ships through Jenevelle worker ports, the Selunecraft build shall exclude the hand-written generation module.

#### Scenario: Acceptance

- **GIVEN** the pinned, target-specific SWB3-059 fixture
- **WHEN** the acceptance runner executes the case
  > Start the generated module worker and repeat deterministic, timeout, retry and shutdown traces.
- **THEN** the runner compares the typed output and recorded effects with the fixture
  > Generation parity and worker failure gates pass on both browser flavors. The shipped graph excludes gen_worker.js.

#### Scenario: Negative control

- **GIVEN** the same fixture and the SWB3-059 mutant
- **WHEN** the runner injects the defect
  > Leave a hidden legacy worker URL for Wasm-GC.
- **THEN** that case rejects the mutant for the changed observable outcome

Acceptance command from the reviewed repository root.

```sh
node scripts/verify-web-v3.mjs --requirement SWB3-059
```

### Requirement: SWB3-060 Interface module retirement

When the HUD and container screens ship through the MoonBit kit alongside MoonBit menus, the Selunecraft build shall exclude the hand-written interface module.

#### Scenario: Acceptance

- **GIVEN** the pinned, target-specific SWB3-060 fixture
- **WHEN** the acceptance runner executes the case
  > Drive the crafting journal, inventory, chest, furnace, hotbar, HUD, keyboard navigation, and focus fixtures (migrating `ui.js` HUD and container screens while keeping `index.html` and MoonBit `src/menu_widgets` menus aligned).
- **THEN** the runner compares the typed output and recorded effects with the fixture
  > Rendered state and user actions match approved parity grids. The shipped graph excludes ui.js.

#### Scenario: Negative control

- **GIVEN** the same fixture and the SWB3-060 mutant
- **WHEN** the runner injects the defect
  > Allow stale focus or a hotbar selection update to be lost on resume.
- **THEN** that case rejects the mutant for the changed observable outcome

Acceptance command from the reviewed repository root.

```sh
node scripts/verify-web-v3.mjs --requirement SWB3-060
```

### Requirement: SWB3-061 Storage module retirement

When region storage ships through Jenevelle OPFS and IndexedDB ports, the Selunecraft build shall exclude the hand-written region module.

#### Scenario: Acceptance

- **GIVEN** the pinned, target-specific SWB3-061 fixture
- **WHEN** the acceptance runner executes the case
  > Open existing region bytes, exercise two-tab lock races, readback, MoonBit IndexedDB authority (previously in `src/web/browser_host.mbt`), in-memory probe fallback, and marker cases.
- **THEN** the runner compares the typed output and recorded effects with the fixture
  > The persisted canonical records and typed results match fixtures. The shipped graph excludes opfs_regions.js.

#### Scenario: Negative control

- **GIVEN** the same fixture and the SWB3-061 mutant
- **WHEN** the runner injects the defect
  > Retain the old module as a hidden authority during fallback.
- **THEN** that case rejects the mutant for the changed observable outcome

Acceptance command from the reviewed repository root.

```sh
node scripts/verify-web-v3.mjs --requirement SWB3-061
```

### Requirement: SWB3-062 Renderer module retirement

When the v3 renderer ships through the MoonBit WebGL2 port, the Selunecraft build shall exclude the hand-written renderer module.

#### Scenario: Acceptance

- **GIVEN** the pinned, target-specific SWB3-062 fixture
- **WHEN** the acceptance runner executes the case
  > Run visual parity, packed deletion, context loss and active render resource tests against the approved scene.
- **THEN** the runner compares the typed output and recorded effects with the fixture
  > All required passes, meshes and counters match. The shipped graph excludes webgl.js.

#### Scenario: Negative control

- **GIVEN** the same fixture and the SWB3-062 mutant
- **WHEN** the runner injects the defect
  > Keep the old renderer active on WebGL2 restoration.
- **THEN** that case rejects the mutant for the changed observable outcome

Acceptance command from the reviewed repository root.

```sh
node scripts/verify-web-v3.mjs --requirement SWB3-062
```

### Requirement: SWB3-063 Main module retirement

When the game loop and browser lifecycle ship through MoonBit, the Selunecraft build shall exclude the hand-written main module.

#### Scenario: Acceptance

- **GIVEN** the pinned, target-specific SWB3-063 fixture
- **WHEN** the acceptance runner executes the case
  > Exercise cold boot, rAF, drag-look, pointer lock, world switching, toggle, respawn and save from real menus.
- **THEN** the runner compares the typed output and recorded effects with the fixture
  > The active epoch and input owner stay consistent across the test matrix. The shipped graph excludes main.js.

#### Scenario: Negative control

- **GIVEN** the same fixture and the SWB3-063 mutant
- **WHEN** the runner injects the defect
  > Retain a legacy listener that starts a second simulation on resume.
- **THEN** that case rejects the mutant for the changed observable outcome

Acceptance command from the reviewed repository root.

```sh
node scripts/verify-web-v3.mjs --requirement SWB3-063
```

### Requirement: SWB3-064 Audio module retirement

When sound ships through the MoonBit mixer and Web Audio port, the Selunecraft build shall exclude the hand-written audio module.

#### Scenario: Acceptance

- **GIVEN** the pinned, target-specific SWB3-064 fixture
- **WHEN** the acceptance runner executes the case
  > Play the pinned bank through unlock, decode reordering, spatial, voice reservation, choke and loop fixtures.
- **THEN** the runner compares the typed output and recorded effects with the fixture
  > Cue routes, active voice limits and loop ownership match. The shipped graph excludes audio.js.

#### Scenario: Negative control

- **GIVEN** the same fixture and the SWB3-064 mutant
- **WHEN** the runner injects the defect
  > Use the retired module to play cues after context loss.
- **THEN** that case rejects the mutant for the changed observable outcome

Acceptance command from the reviewed repository root.

```sh
node scripts/verify-web-v3.mjs --requirement SWB3-064
```

### Requirement: SWB3-065 Full game regression mapping

When a MoonBit web candidate is cut, the Selunecraft release gate shall run the mapped SC3 requirement cases.

#### Scenario: Acceptance

- **GIVEN** the pinned, target-specific SWB3-065 fixture
- **WHEN** the acceptance runner executes the case
  > Run every mapped SC3 ID against the unchanged authoritative manifest and compare proofs, witnesses and receipts at their declared scope.
- **THEN** the runner compares the typed output and recorded effects with the fixture
  > All 72 IDs have a result or an explicit deferred milestone. The release refuses missing, stale or failed required cases.

#### Scenario: Negative control

- **GIVEN** the same fixture and the SWB3-065 mutant
- **WHEN** the runner injects the defect
  > Hide a missed SC3 case behind a zero-test exit or use a model result as browser parity.
- **THEN** that case rejects the mutant for the changed observable outcome

Acceptance command from the reviewed repository root.

```sh
node scripts/verify-web-v3.mjs --requirement SWB3-065
```

### Requirement: SWB3-066 Menu save reload resume

When a player resumes a saved v3 world after reload, the Selunecraft web host shall restore its committed v3 chunk edits.

#### Scenario: Acceptance

- **GIVEN** the pinned, target-specific SWB3-066 fixture
- **WHEN** the acceptance runner executes the case
  > Mine and place at known coordinates, save from the visible menu, reload, then use Resume Saved World under two store configurations (retaining the RC10b `e92bc962` persistence and packed-shader fixes as permanent regression gates).
- **THEN** the runner compares the typed output and recorded effects with the fixture
  > World ID, mode, chunk revision and both edited voxels match. The loader reads canonical bytes before seed generation.

#### Scenario: Negative control

- **GIVEN** the same fixture and the SWB3-066 mutant
- **WHEN** the runner injects the defect
  > Resume with the original seed chunk or silently reset the recorded store.
- **THEN** that case rejects the mutant for the changed observable outcome

Acceptance command from the reviewed repository root.

```sh
node scripts/verify-web-v3.mjs --requirement SWB3-066
```

### Requirement: SWB3-067 Wide world interaction

When a player targets a v3 voxel beyond signed 32-bit block coordinates, the Selunecraft web host shall preserve the signed 64-bit target coordinates.

#### Scenario: Acceptance

- **GIVEN** the pinned, target-specific SWB3-067 fixture
- **WHEN** the acceptance runner executes the case
  > Test both axes near signed 32-bit block limits and chunk extremes through DDA, preview, HUD, mining and placing.
- **THEN** the runner compares the typed output and recorded effects with the fixture
  > Engine, serialization and rendered target agree. An unloaded origin or stepped chunk returns no hit.

#### Scenario: Negative control

- **GIVEN** the same fixture and the SWB3-067 mutant
- **WHEN** the runner injects the defect
  > Truncate any preview or HUD coordinate to signed 32 bits.
- **THEN** that case rejects the mutant for the changed observable outcome

Acceptance command from the reviewed repository root.

```sh
node scripts/verify-web-v3.mjs --requirement SWB3-067
```

### Requirement: SWB3-068 V3 gameplay isolation

When the player edits a v3 world over legacy terrain, the Selunecraft game host shall constrain the interaction to its active world.

#### Scenario: Acceptance

- **GIVEN** the pinned, target-specific SWB3-068 fixture
- **WHEN** the acceptance runner executes the case
  > Hold-mine a block, open and break a chest, toggle and traverse doors, land drops, and choose conflicting legacy positions.
- **THEN** the runner compares the typed output and recorded effects with the fixture
  > Legacy voxel bytes and container contents stay intact. Active doors change collision and drops land and pick up against v3.

#### Scenario: Negative control

- **GIVEN** the same fixture and the SWB3-068 mutant
- **WHEN** the runner injects the defect
  > Remove legacy chest contents or invoke legacy pickup before active drop integration.
- **THEN** that case rejects the mutant for the changed observable outcome

Acceptance command from the reviewed repository root.

```sh
node scripts/verify-web-v3.mjs --requirement SWB3-068
```

### Requirement: SWB3-069 Distant horizon milestone

Where the v3.1 distant horizon capability is enabled, the Selunecraft renderer shall apply the declared distant chunk detail bands.

#### Scenario: Acceptance

- **GIVEN** the pinned, target-specific SWB3-069 fixture
- **WHEN** the acceptance runner executes the case
  > At v3.1 move the camera through the pinned 32-chunk boundary trace and measure cache reuse and borders. At v3.0 assert the published deferral separately.
- **THEN** the runner compares the typed output and recorded effects with the fixture
  > Full detail remains inside eight chunks. Reduced detail covers bands nine through 32 without a visible gap. The v3.0 receipt records the deferral and runs no horizon parity case.

#### Scenario: Negative control

- **GIVEN** the same fixture and the SWB3-069 mutant
- **WHEN** the runner injects the defect
  > Claim horizon coverage from the v3.0 eight-chunk fixture or leave a gap at the band transition in v3.1.
- **THEN** that case rejects the mutant for the changed observable outcome

Acceptance command from the reviewed repository root.

```sh
node scripts/verify-web-v3.mjs --requirement SWB3-069
```

### Requirement: SWB3-070 Wasm GC warmed frame receipt

When the release runs the warmed Wasm-GC render fixture, the Selunecraft harness shall record zero heap allocations across application, generated glue, and HUD code for six hundred frames.

#### Scenario: Acceptance

- **GIVEN** the pinned, target-specific SWB3-070 fixture
- **WHEN** the acceptance runner executes the case
  > Run both Wasm-GC flavors using the pinned world, viewport, HUD, and camera after warmup with zero uploads, resizes, or asset changes, submitting geometry and uniforms through the linear staging arena (`arena_register`, `gl_*_arena`). Vary live gear, entities, and particles inside warmed capacities.
- **THEN** the runner compares the typed output and recorded effects with the fixture
  > Each Wasm-GC module is attestably active. Combined host JS, generated glue, HUD, and Wasm-GC instrumentation agrees on zero heap allocations and zero per-frame buffer copies across 600 frames in each flavor.

#### Scenario: Negative control

- **GIVEN** the same fixture and the SWB3-070 mutant
- **WHEN** the runner injects the defect
  > Measure the JS fallback, inject an allocation at the fifth gear drop, allocate inside generated glue or HUD updates, or copy vertex/uniform arrays per frame.
- **THEN** that case rejects the mutant for the changed observable outcome

Acceptance command from the reviewed repository root.

```sh
node scripts/verify-web-v3.mjs --requirement SWB3-070
```

### Requirement: SWB3-071 Hand written game JavaScript elimination

When the v3 web release is assembled, the Selunecraft build shall ship zero lines of hand-written production game JavaScript.

#### Scenario: Acceptance

- **GIVEN** the pinned, target-specific SWB3-071 fixture
- **WHEN** the acceptance runner executes the case
  > Walk the static and dynamic import inventories from the strict CSP shell and generated worker entry points.
- **THEN** the runner compares the typed output and recorded effects with the fixture
  > The seven source modules contribute zero lines. Every JavaScript artifact has generator provenance and a matching digest.

#### Scenario: Negative control

- **GIVEN** the same fixture and the SWB3-071 mutant
- **WHEN** the runner injects the defect
  > Rename a retired module or concatenate its bytes into a generated bundle.
- **THEN** that case rejects the mutant for the changed observable outcome

Acceptance command from the reviewed repository root.

```sh
node scripts/verify-web-v3.mjs --requirement SWB3-071
```

### Requirement: SWB3-072 Static shell and mirror parity

When production assets are packaged, the Selunecraft release builder shall produce byte-identical pinned game and site artifacts.

#### Scenario: Acceptance

- **GIVEN** the pinned, target-specific SWB3-072 fixture
- **WHEN** the acceptance runner executes the case
  > Build twice from clean target directories and compare loader, wasm, shell, worker manifest and asset hashes.
- **THEN** the runner compares the typed output and recorded effects with the fixture
  > Both build repetitions and both web mirrors match the pinned build manifest. Offline bootstrap stays external.

#### Scenario: Negative control

- **GIVEN** the same fixture and the SWB3-072 mutant
- **WHEN** the runner injects the defect
  > Mirror an older loader digest or allow the site HTML to reference an unversioned entry.
- **THEN** that case rejects the mutant for the changed observable outcome

Acceptance command from the reviewed repository root.

```sh
node scripts/verify-web-v3.mjs --requirement SWB3-072
```

### Requirement: SWB3-073 Asset inventory retention

When the MoonBit renderer builds its release inventory, the Selunecraft packager shall retain all declared asset and VFX constraints.

#### Scenario: Acceptance

- **GIVEN** the pinned, target-specific SWB3-073 fixture
- **WHEN** the acceptance runner executes the case
  > Check all 59 Blender `.glb` asset members (parsed exclusively by the pure-MoonBit glTF 2.0 loader under `SWB3-077`) and linked textures, origins, bounds, clips, maximum simultaneous particles, and shader threshold.
- **THEN** the runner compares the typed output and recorded effects with the fixture
  > The release inventory matches authoritative files and limits with zero JavaScript glTF loaders in the bundle. Invalid numeric inputs fail before metadata comparison.

#### Scenario: Negative control

- **GIVEN** the same fixture and the SWB3-073 mutant
- **WHEN** the runner injects the defect
  > Accept nonfinite color, omit an asset member, or load a `.glb` asset through JavaScript instead of MoonBit.
- **THEN** that case rejects the mutant for the changed observable outcome

Acceptance command from the reviewed repository root.

```sh
node scripts/verify-web-v3.mjs --requirement SWB3-073
```

### Requirement: SWB3-074 Commit bound browser receipt

When a v3 release browser gate completes, the Selunecraft harness shall emit a receipt bound to the tested code and asset bytes.

#### Scenario: Acceptance

- **GIVEN** the pinned, target-specific SWB3-074 fixture
- **WHEN** the acceptance runner executes the case
  > Replay the full 23-row browser harness and milestone cases on clean release artifacts.
- **THEN** the runner compares the typed output and recorded effects with the fixture
  > The receipt records each row, the commit, tree, browser profile and digests. Failed and deferred rows remain explicit.

#### Scenario: Negative control

- **GIVEN** the same fixture and the SWB3-074 mutant
- **WHEN** the runner injects the defect
  > Reuse a receipt whose tree or shipped bundle digest differs.
- **THEN** that case rejects the mutant for the changed observable outcome

Acceptance command from the reviewed repository root.

```sh
node scripts/verify-web-v3.mjs --requirement SWB3-074
```

### Requirement: SWB3-075 Safe release rollback

When a release owner selects rollback, the Selunecraft launcher shall restore the pinned prior release without overwriting source saves.

#### Scenario: Acceptance

- **GIVEN** the pinned, target-specific SWB3-075 fixture
- **WHEN** the acceptance runner executes the case
  > Rollback after a validated and an interrupted migration with independent v2 and v3 storage fixtures.
- **THEN** the runner compares the typed output and recorded effects with the fixture
  > The prior release opens its preserved source data. Newer v3 revisions stay available for later recovery.

#### Scenario: Negative control

- **GIVEN** the same fixture and the SWB3-075 mutant
- **WHEN** the runner injects the defect
  > Overwrite the source save during migration or let rollback select an unpinned bundle.
- **THEN** that case rejects the mutant for the changed observable outcome

Acceptance command from the reviewed repository root.

```sh
node scripts/verify-web-v3.mjs --requirement SWB3-075
```

## SC3 Traceability

The authoritative requirements and scenarios remain in `openspec/changes/selunecraft-v3`.
The runner selects each pinned source ID from that manifest.
The table names the v3 port evidence and the boundary exercised by each case.
The release receipt records the required and deferred cases individually.

| Source requirement | Port and migration evidence | Boundary fixture |
|---|---|---|
| `SC3-A-001` | `SWB3-034`, `SWB3-067` | Signed chunk geometry through generation, storage and wide browser interactions |
| `SC3-A-002` | `SWB3-048`, `SWB3-056` | Seed byte identity across targets and the generated worker |
| `SC3-A-003` | `SWB3-056`, `SWB3-065` | Climate router and typed result parity |
| `SC3-A-004` | `SWB3-048`, `SWB3-065` | Density functions run inside the MoonBit worker |
| `SC3-A-005` | `SWB3-056`, `SWB3-065` | Noise-cave generation feeds the renderer |
| `SC3-A-006` | `SWB3-056`, `SWB3-065` | Aquifer fixture byte parity |
| `SC3-A-007` | `SWB3-056`, `SWB3-065` | Biome structure fixture byte parity |
| `SC3-A-008` | `SWB3-054`, `SWB3-056` | Ordered pipeline staging before accepted publication |
| `SC3-A-009` | `SWB3-054`, `SWB3-056` | Neighbor readiness and current generation scheduling |
| `SC3-A-010` | `SWB3-039`, `SWB3-046` | Keep latest dirty revision resident through durable acknowledgement |
| `SC3-A-011` | `SWB3-033`, `SWB3-034` | Round-trip canonical region files and signed indexing |
| `SC3-A-012` | `SWB3-048`, `SWB3-049` | Live worker generation and healthy zero synchronous generation |
| `SC3-A-013` | `SWB3-044`, `SWB3-066` | Recorded IndexedDB chunk authority under denied OPFS |
| `SC3-A-014` | `SWB3-040`, `SWB3-042` | Retry durable revision with retained latest edits |
| `SC3-A-015` | `SWB3-042`, `SWB3-047` | Unsaved indicator clears only after matching durable recovery |
| `SC3-A-016` | `SWB3-049`, `SWB3-056` | Signed streaming request envelope and bounded queue |
| `SC3-A-017` | `SWB3-056`, `SWB3-067` | Reject movement and DDA through pending state |
| `SC3-A-018` | `SWB3-066`, `SWB3-075` | Validate migration while preserving the source save |
| `SC3-A-019` | `SWB3-051`, `SWB3-054` | Typed worker failure without partial publication |
| `SC3-A-020` | `SWB3-052`, `SWB3-057` | World, residency, and request-generation fencing |
| `SC3-A-021` | `SWB3-045`, `SWB3-055` | Explicit unavailable authority and no implicit substitute |
| `SC3-A-022` | `SWB3-039`, `SWB3-040` | Stale revisions cannot replace durable bytes |
| `SC3-A-023` | `SWB3-014`, `SWB3-046` | Clean distant chunk eviction also frees its mesh |
| `SC3-A-024` | `SWB3-035`, `SWB3-056` | Single region owner and deterministic publication |
| `SC3-A-025` | `SWB3-041`, `SWB3-042` | Equal revision requires byte equality |
| `SC3-B-001` | `SWB3-013`, `SWB3-065` | Paletted terrain data retains its decoded shape |
| `SC3-B-002` | `SWB3-013`, `SWB3-065` | Single value subchunk record stays canonical |
| `SC3-B-003` | `SWB3-013`, `SWB3-014` | Greedy mesh face and replacement parity |
| `SC3-B-004` | `SWB3-013`, `SWB3-062`, `SWB3-076` | Eight-byte integer packed vertex ABI and checked shader uniform locations |
| `SC3-B-005` | `SWB3-021`, `SWB3-065` | Portal visibility uses the declared conservative policy |
| `SC3-B-006` | `SWB3-015`, `SWB3-062` | 200 sheep instancing and instance identity |
| `SC3-B-007` | `SWB3-020`, `SWB3-021` | Bounded dynamic lights and depth order |
| `SC3-B-008` | `SWB3-016`, `SWB3-017` | Depth-stencil bloom and additive fallback |
| `SC3-B-009` | `SWB3-018`, `SWB3-070` | Warmed live Wasm-GC frame submission and host instrumentation |
| `SC3-B-010` | `SWB3-069`, `SWB3-074` | v3.1 horizon fixture with explicit v3.0 deferral |
| `SC3-B-011` | `SWB3-019`, `SWB3-021` | Unknown portal stays visible across context rebuild |
| `SC3-B-012` | `SWB3-017`, `SWB3-019` | Bloom allocation failure and resource cleanup |
| `SC3-C-001` | `SWB3-060`, `SWB3-065` | Tier gates and active hotbar representation |
| `SC3-C-002` | `SWB3-060`, `SWB3-068` | Astral Forge controls and active-world state |
| `SC3-C-003` | `SWB3-060`, `SWB3-065` | Phase attunement and crafting feedback |
| `SC3-C-004` | `SWB3-056`, `SWB3-065` | Conduit strength and deterministic live integration |
| `SC3-C-005` | `SWB3-056`, `SWB3-065` | Conduit update order and serialization |
| `SC3-C-006` | `SWB3-015`, `SWB3-065` | Data-defined creatures in active instance sets |
| `SC3-C-007` | `SWB3-008`, `SWB3-065` | Frame clock feeds exact midnight phase advancement |
| `SC3-C-008` | `SWB3-008`, `SWB3-065` | Full-moon spawn weighting under a pinned clock trace |
| `SC3-C-009` | `SWB3-060`, `SWB3-065` | Validation errors for invalid data packs |
| `SC3-C-010` | `SWB3-060`, `SWB3-065` | Day-length controls and verified round trip |
| `SC3-C-011` | `SWB3-060`, `SWB3-065` | Recipe unlock and inventory input handling |
| `SC3-C-012` | `SWB3-060`, `SWB3-068` | Blocked forge output keeps its contents |
| `SC3-C-013` | `SWB3-060`, `SWB3-068` | Conduit switch actuates the active world |
| `SC3-C-014` | `SWB3-025`, `SWB3-031` | Creature stimuli and emitter cue events |
| `SC3-C-015` | `SWB3-008`, `SWB3-065` | Default twenty-minute day under the frame clock |
| `SC3-C-016` | `SWB3-060`, `SWB3-065` | Reject invalid day-length input |
| `SC3-C-017` | `SWB3-021`, `SWB3-073` | Moonglows appear with the player on spawn |
| `SC3-C-018` | `SWB3-021`, `SWB3-073` | Follow speed and trail frame trace |
| `SC3-C-019` | `SWB3-021`, `SWB3-073` | Catch-up displacement and continuity |
| `SC3-C-020` | `SWB3-015`, `SWB3-021` | Companion rendering stays separate from mob cap and collision |
| `SC3-D-001` | `SWB3-021`, `SWB3-073` | Scale and axis align asset and shader transforms |
| `SC3-D-002` | `SWB3-058`, `SWB3-073` | Texture UV density through the generated atlas |
| `SC3-D-003` | `SWB3-015`, `SWB3-073` | Triangle and instance budgets hold for each asset |
| `SC3-D-004` | `SWB3-021`, `SWB3-073`, `SWB3-077` | Pure-MoonBit glTF 2.0 `.glb` parsing and GPU upload for all 59 assets with zero JS glTF loaders |
| `SC3-D-005` | `SWB3-015`, `SWB3-073` | Creature parts, transforms, and animation clips |
| `SC3-D-006` | `SWB3-021`, `SWB3-073` | Emit exact solar and lunar color tokens |
| `SC3-D-007` | `SWB3-018`, `SWB3-073` | VFX budgets and preallocated particle submission |
| `SC3-D-008` | `SWB3-017`, `SWB3-073` | Declared luminance threshold and emissive feeds |
| `SC3-D-009` | `SWB3-021`, `SWB3-073` | Exact asset origin transforms |
| `SC3-D-010` | `SWB3-072`, `SWB3-073` | Readback metadata agrees with source geometry |
| `SC3-D-011` | `SWB3-021`, `SWB3-073` | Viewmodel bounds and held-item transforms |
| `SC3-D-012` | `SWB3-072`, `SWB3-073` | Verify every concrete release inventory entry |
| `SC3-D-013` | `SWB3-021`, `SWB3-073` | Counter-phase Moonglow orbit in both render paths |
| `SC3-D-014` | `SWB3-018`, `SWB3-073` | Concurrent VFX fixture meets particle and overdraw budgets |
| `SC3-D-015` | `SWB3-020`, `SWB3-073` | Reject nonfinite or out-of-range data before GPU upload |

The six RC10b (`31157e73` / code `e92bc962`) browser rows with pending wiring are SC3-A-010, SC3-A-013, SC3-A-014, SC3-A-015, SC3-A-021, and SC3-B-010.
The first five are required for the v3.0 storage cut.
SC3-B-010 requires its full horizon fixture for v3.1.
The v3.0 receipt records that deferral.
SC3-B-009 requires the separate 600-frame Wasm-GC measurement across application, generated glue, and HUD code (`SWB3-018`, `SWB3-070`).
