# Design: SelûneCraft v3

## Decisions

1. **Coordinates.** Chunk indices are signed 32-bit integers on X and Z. Block coordinates are 64-bit, and chunk and local lookups use floor division, so negative coordinates work (SC3-A-001, SC3-A-016). The v2 dense chunk ids, 32-bit block coordinates and fixed-grid raycast (src/world/world.mbt, src/physics/raycast.mbt) must be replaced. Vertical range stays at the v2 height.
2. **Determinism.** Every noise sample is a pure function of (seed, generator version, data-pack digest, position, parameter id). No generator state is shared between chunks (SC3-A-002). Canonical chunk block-data digests are compared across native, js and wasm-gc.
3. **Climate router.** Six parameters select the biome per 3D sample point by nearest table entry. The sample grid, parameter quantization, distance metric and the tie rule (lower biome id wins) are pinned in the data pack (SC3-A-003). Lesson source: research report Part III section 1; the biomes are SelûneCraft's own.
4. **Density graph.** A graph of typed nodes (constant, noise, spline, add, mul, clamp, y-gradient, cache), loaded from a data pack and rejected before activation if it has a cycle or an unknown node (SC3-A-004, SC3-C-009). Caves are density volumes plus tunnel carvers (SC3-A-005). Aquifers are evaluated per cell and agree across chunk faces (SC3-A-006).
5. **Chunk pipeline.** Statuses: empty, structure starts, biomes, noise, surface, carvers, features, light, full. Inside one residency generation a status moves exactly one stage forward; an evicted and reloaded chunk starts a new generation (SC3-A-008). Features need every in-domain neighbour at carvers or later at entry (SC3-A-009). Generation runs in a worker; failed requests publish nothing and stale replies are discarded (SC3-A-012, SC3-A-019, SC3-A-020). Pending chunks block movement, raycasts and edits (SC3-A-017).
6. **Streaming and storage.** Chunks within the streaming radius are scheduled by signed key (SC3-A-016). A dirty chunk stays loaded until its current edit revision is durable; failed writes stay queued (SC3-A-010, SC3-A-014). Each world has one authoritative back end, chosen at creation: region files of 32 by 32 chunks in the origin private file system, or IndexedDB when that file system is unavailable at creation (SC3-A-011, SC3-A-013). If the authority is unavailable later, the save is reported unavailable and the world does not switch back ends (SC3-A-021); authority moves only after the complete committed revision validates in the destination. Per world and chunk, revision validation and durable publication run as one serialized step, so a write that passed validation cannot publish after a newer revision (SC3-A-024). Writes older than the durable revision are rejected (SC3-A-022). An identical retry of the durable revision succeeds without change, and different bytes under the durable revision are rejected (SC3-A-025). Clean chunks beyond the eviction distance are evicted (SC3-A-023). With no back end at all, the world is marked unsaved (SC3-A-015). Records are keyed by world and chunk and carry format version, generator version and committed revision. Each world resumes from one authoritative back end. Damaged entries are quarantined, not regenerated. The v2 IndexedDB store (src/web/world_store_idb.mbt, atomic commit and revision isolation) is the starting point.
7. **v2 migration.** A v2 world cannot be rebuilt from its seed by the v3 generator, so migration copies v2 terrain and edits into v3 chunks, keeps the source save until the destination validates, and reopens the prior committed revision if migration is interrupted (SC3-A-018). Owner confirmed Option (A) in coordinator chat at 2026-12-05T02:47:55-07:00 (09:47:55Z; external signed record pending at GA tag): the full v2-to-v3 migrator ships in v3.0 GA.
8. **Subchunk storage.** 16-cubed subchunks; block ids and metadata round-trip through a palette at the smallest index width (minimum 1 bit); a one-entry palette has no index array (SC3-B-001, SC3-B-002).
9. **Meshing.** Greedy merging only across equal pass, material, texture tiling, shade, corner ambient occlusion and light samples (SC3-B-003). The running renderer decodes 11 floats per vertex (web/webgl.js); SC3-B-004 proposes a versioned packed layout of at most 8 bytes and needs a written layout before implementation. Cave connectivity culling keeps unknown portals visible (SC3-B-005, SC3-B-011).
10. **Rendering.** One instanced draw per populated mesh, material and pass batch (SC3-B-006); the 200-sheep test injects synthetic instances and the world mob cap stays 64 (src/entities/entities.mbt) unless the owner changes it. Forward point lights with no fragment depth writes; Early-Z performance is a separate measurement (SC3-B-007). Bloom only with float render targets, and a failed bloom allocation falls back to no-bloom (SC3-B-008, SC3-B-012). Zero application allocations in the instrumented render submission path of a warmed scene; the JSON frame and HUD bridge (web/main.js) is outside that path (SC3-B-009). A horizon cache, separate from chunk residency and keeping border heights, feeds the reduced-detail band (SC3-B-010, deferred milestone).
11. **Gameplay.** Non-starter tier materials drop only for the preceding tier or higher (SC3-C-001); tool recipes need an unlock and all ingredients (SC3-C-011). The Astral Forge is a new progression block; existing Silverfire Furnaces keep their recipes and saved contents (SC3-C-002, SC3-C-012). Conduit strength is the greatest of source strength minus path length over paths (SC3-C-004), updates are position-ordered (SC3-C-005), switches drive actuators after settling (SC3-C-013). "Settled" means the update queue is empty and strengths are stable. The phase clock and day length live in the production clock (src/survival/sky.mbt); missing and invalid settings go through the save loader (src/web/save.mbt). Creatures spawn by definition (SC3-C-006) and react to listed stimuli (SC3-C-014). The phase advances once per midnight (SC3-C-007); full moon changes spawn weights (SC3-C-008) and attunement uses the current phase table (SC3-C-003). Day length is a setting with the v2 default of 20 minutes and rejects invalid values (SC3-C-010, SC3-C-015, SC3-C-016).
12. **Assets.** One block = 1.0 m, +Y up, 16 texels per block measured as UV texels per world-space metre against the declared atlas size. Every asset ships as a .glb source plus a runtime package. A static model is one selunecraft-tri6-v1 list (6 Float32 per vertex: x, y, z, r, g, b; the mc_gear_mesh layout of src/web/gear.mbt) and its .tri6.json. A rigid-part model is one tri6 list per part plus a versioned parts manifest with parent, rest offset and clips (SC3-D-004, SC3-D-005). Imports are re-measured so recomputed triangle counts and bounds match the pinned export metadata even when under the card budget (SC3-D-010). Non-finite positions and colours fail before any colour or bounds comparison, and finite colours outside 0 to 1 fail during colour validation (SC3-D-015). Both checks finish before the export-metadata comparison, and the card budget is a separate check (SC3-D-003). File names: a static package is <asset_id>.tri6.bin and <asset_id>.tri6.json; a rigid package is <asset_id>.<part>.tri6.bin per geometry-bearing part and a versioned <asset_id>.parts.json for hierarchy and clips. Card budgets and rest bounds are evaluated on instantiated parts at the selected LOD, with parent and instance transforms applied and corona preview geometry excluded. The Moonglows are a companion pair, not creatures. They appear within 2 blocks when the player spawns or respawns. Their shared centre trails the player slowly, at most 3.0 m/s against a 5.4 m/s walk, and settles 2.5 blocks away. Beyond 24 blocks they return beside the player. They are outside the mob cap, damage and collision (SC3-C-017 to SC3-C-020), and they orbit each other in counter-phase around that centre (SC3-D-013). A release checks one entry per concrete asset, variant and effect (SC3-D-012). Overdraw is measured as blended fragment writes per pixel over a pinned viewport, camera path and time window, reported per effect apart from live particle count. The additive glow quad renders on both bloom paths, and only declared orb and shrine emissives feed the bloom luminance buffer. The import test of 04-BLENDER-PIPELINE-TEST-REPORT.md is a fixture for SC3-D-010, not a shipping asset.

## Owner sign-off (confirmed 2026-12-05T02:47:55-07:00)

Owner confirmed all ten Option (A) defaults (`D1`–`D10` in `docs/SELUNECRAFT-V3-RELEASE-PLAN.md`) in coordinator chat at 2026-12-05T02:47:55-07:00 (09:47:55Z); an external signed record is pending for the GA tag cut. Confirmed world and engine bounds are signed 32-bit X and Z chunk coordinates with v2 height 48, streaming radius 8 with hysteresis 2 (eviction distance 10), 32 by 32 OPFS regions, and the v1 8-byte packed vertex layout. Confirmed rendering and gameplay bounds are 16 dynamic point lights, 600 warmed `wasm-gc` frames, 0.85 bloom luminance threshold, conduit source strength 8, and day-length range 120 to 7200 s (1200 s default). Confirmed companion and asset bounds are Moonglow 2-block spawn, 3.0 m/s follow, 2.5-block trail, 24-block catch-up, texel tolerance 1, the 512-particle pool, and all 59-member budgets. The 1.0 metre scale, 16 texels per block, 16-cubed subchunks, eight phases and the 20-minute v2 default are given targets.

Confirmed scope decisions (2026-12-05T02:47:55-07:00, external signed record pending at GA tag): full v2-to-v3 save migration ships in v3.0 GA (SC3-A-018, D1 Option A). The horizon LOD milestone stays deferred to v3.1 (SC3-B-010, D2 Option A), and the world mob cap stays 64 with Moonglows excluded (SC3-C-020, D3 Option A).

## Naming

Owner decision, 2026-12-04: the twin companion orbs are the **Moonglows**: the Citrine Solar Orb and the Bluish-White Lunar Orb. The earlier working name was a spell name in the researched game and is no longer used. The engine export is mc_moonglow_mesh (commit 10981ea). Each manifest entry records original-asset provenance.

## Evidence ceiling per requirement

| Id | Ceiling |
| --- | --- |
| SC3-A-001 | L1: moon test; L2 only from separately verified implementation evidence |
| SC3-A-002 | L3 for the named lemma only (column noise purity); the runtime row stays open until an implementation proof or refinement closes it |
| SC3-A-003 | L1: moon test; L2 only from separately verified implementation evidence |
| SC3-A-004 | L1: moon test; L2 only from separately verified implementation evidence |
| SC3-A-005 | L1: moon test; L2 only from separately verified implementation evidence |
| SC3-A-006 | L1: moon test; L2 only from separately verified implementation evidence |
| SC3-A-007 | L1: moon test; L2 only from separately verified implementation evidence |
| SC3-A-008 | model row: L3 planned (Quint, Veil or Lean); implementation row: needs USES, code pins and a correspondence theorem |
| SC3-A-009 | model row: L3 planned (Quint, Veil or Lean); implementation row: needs USES, code pins and a correspondence theorem |
| SC3-A-010 | L1: moon test plus a browser harness run (NEEDS-RUN); L2 only from separately verified implementation evidence |
| SC3-A-011 | L1: moon test plus a browser harness run (NEEDS-RUN); L2 only from separately verified implementation evidence |
| SC3-A-012 | L1: moon test plus a browser harness run (NEEDS-RUN); L2 only from separately verified implementation evidence |
| SC3-A-013 | L1: moon test plus a browser harness run (NEEDS-RUN); L2 only from separately verified implementation evidence |
| SC3-A-014 | L1: moon test plus a browser harness run (NEEDS-RUN); L2 only from separately verified implementation evidence |
| SC3-A-015 | L1: moon test plus a browser harness run (NEEDS-RUN); L2 only from separately verified implementation evidence |
| SC3-A-016 | L1: moon test plus a browser harness run (NEEDS-RUN); L2 only from separately verified implementation evidence |
| SC3-A-017 | L1: moon test plus a browser harness run (NEEDS-RUN); L2 only from separately verified implementation evidence |
| SC3-A-018 | L1: moon test; L2 only from separately verified implementation evidence |
| SC3-A-019 | L1: moon test plus a browser harness run (NEEDS-RUN); L2 only from separately verified implementation evidence |
| SC3-A-020 | L1: moon test plus a browser harness run (NEEDS-RUN); L2 only from separately verified implementation evidence |
| SC3-A-021 | L1: moon test plus a browser harness run (NEEDS-RUN); L2 only from separately verified implementation evidence |
| SC3-A-022 | L1: moon test plus a browser harness run (NEEDS-RUN); L2 only from separately verified implementation evidence |
| SC3-A-023 | L1: moon test plus a browser harness run (NEEDS-RUN); L2 only from separately verified implementation evidence |
| SC3-A-024 | L1: moon test; L2 only from separately verified implementation evidence |
| SC3-A-025 | L1: moon test; L2 only from separately verified implementation evidence |
| SC3-B-001 | L3 for the named lemma only (palette bit width); the runtime row stays open until an implementation proof or refinement closes it |
| SC3-B-002 | L1: moon test; L2 only from separately verified implementation evidence |
| SC3-B-003 | L1: moon test; L2 only from separately verified implementation evidence |
| SC3-B-004 | L3 for the named lemma only (vertex pack and unpack round trip, owner-confirmed v1 8-byte layout in `openspec/changes/selunecraft-v3/specs/voxel-engine-v3/spec.md` and `games/selunecraft/src/mesher/packed_vertex.mbt`, confirmed 2026-12-05T02:47:55-07:00, external signed record pending at GA tag) plus a browser harness run (NEEDS-RUN); the runtime row stays open until an implementation proof or refinement closes it |
| SC3-B-005 | L1: moon test; L2 only from separately verified implementation evidence |
| SC3-B-006 | L1: moon test plus a browser harness run (NEEDS-RUN); L2 only from separately verified implementation evidence |
| SC3-B-007 | L1: moon test plus a browser harness run (NEEDS-RUN); L2 only from separately verified implementation evidence |
| SC3-B-008 | L1: moon test plus a browser harness run (NEEDS-RUN); L2 only from separately verified implementation evidence |
| SC3-B-009 | L1: moon test plus a browser harness run (NEEDS-RUN); L2 only from separately verified implementation evidence |
| SC3-B-010 | L1: moon test plus a browser harness run (NEEDS-RUN); L2 only from separately verified implementation evidence |
| SC3-B-011 | L1: moon test; L2 only from separately verified implementation evidence |
| SC3-B-012 | L1: moon test plus a browser harness run (NEEDS-RUN); L2 only from separately verified implementation evidence |
| SC3-C-001 | L3 for the named lemma only (tier order); the runtime row stays open until an implementation proof or refinement closes it |
| SC3-C-002 | L1: moon test; L2 only from separately verified implementation evidence |
| SC3-C-003 | L1: moon test; L2 only from separately verified implementation evidence |
| SC3-C-004 | model row: L3 planned (Quint, Veil or Lean); implementation row: needs USES, code pins and a correspondence theorem |
| SC3-C-005 | model row: L3 planned (Quint, Veil or Lean); implementation row: needs USES, code pins and a correspondence theorem |
| SC3-C-006 | L1: moon test; L2 only from separately verified implementation evidence |
| SC3-C-007 | model row: L3 planned (Quint, Veil or Lean); implementation row: needs USES, code pins and a correspondence theorem |
| SC3-C-008 | L1: moon test; L2 only from separately verified implementation evidence |
| SC3-C-009 | L1: moon test; L2 only from separately verified implementation evidence |
| SC3-C-010 | L1: moon test; L2 only from separately verified implementation evidence |
| SC3-C-011 | L1: moon test; L2 only from separately verified implementation evidence |
| SC3-C-012 | L1: moon test; L2 only from separately verified implementation evidence |
| SC3-C-013 | L1: moon test; L2 only from separately verified implementation evidence |
| SC3-C-014 | L1: moon test; L2 only from separately verified implementation evidence |
| SC3-C-015 | L1: moon test; L2 only from separately verified implementation evidence |
| SC3-C-016 | L1: moon test; L2 only from separately verified implementation evidence |
| SC3-C-017 | L1: moon test; L2 only from separately verified implementation evidence |
| SC3-C-018 | L1: moon test; L2 only from separately verified implementation evidence |
| SC3-C-019 | L1: moon test; L2 only from separately verified implementation evidence |
| SC3-C-020 | L1: moon test; L2 only from separately verified implementation evidence |
| SC3-D-001 | L1: moon test; L2 only from separately verified implementation evidence |
| SC3-D-002 | L1: moon test; L2 only from separately verified implementation evidence |
| SC3-D-003 | L1: moon test; L2 only from separately verified implementation evidence |
| SC3-D-004 | L1: moon test; L2 only from separately verified implementation evidence |
| SC3-D-005 | L1: moon test; L2 only from separately verified implementation evidence |
| SC3-D-006 | L1: moon test; L2 only from separately verified implementation evidence |
| SC3-D-007 | L1: moon test; L2 only from separately verified implementation evidence |
| SC3-D-008 | L1: moon test plus a browser harness run (NEEDS-RUN); L2 only from separately verified implementation evidence |
| SC3-D-009 | L1: moon test; L2 only from separately verified implementation evidence |
| SC3-D-010 | L1: moon test; L2 only from separately verified implementation evidence |
| SC3-D-011 | L1: moon test; L2 only from separately verified implementation evidence |
| SC3-D-012 | L1: moon test; L2 only from separately verified implementation evidence |
| SC3-D-013 | L1: moon test plus a browser harness run (NEEDS-RUN); L2 only from separately verified implementation evidence |
| SC3-D-014 | L1: moon test plus a browser harness run (NEEDS-RUN); L2 only from separately verified implementation evidence |
| SC3-D-015 | L1: moon test; L2 only from separately verified implementation evidence |

## Acceptance commands

Each manifest `check` is `sh -c` that changes to `$SELUNE_REPO/games/selunecraft` and runs `moon test --frozen --deny-warn --target <t> -p hoskinson/selunecraft/src/<pkg> --filter '<ID>*'` for each declared target. It fails when the test fails or when no test matched, because `moon test` exits 0 on an empty filter. SC3-A-003 runs native, js and wasm-gc; SC3-B-009 runs wasm-gc; SC3-C-007 runs src/survival (production clock) and src/web (save loader); SC3-C-017 to SC3-C-020 run src/entities and src/web. SC3-A-002 is one check that runs the native, js and wasm-gc tests in a single invocation. Each test prints `SC3-A-002 <order> <cx> <cz> <sha256>` for orders a and b. The check verifies the SHA-256 pin of the 64 coordinates in src/world/testdata/sc3_a002_coords.txt, collects the six tables, and compares them with exact `"h:"` string comparison and 64-hex format and order checks: no duplicate key, six entries per coordinate, equal digests per coordinate. It then runs its comparator on three isolated negative-control self-tests (`m1` digest mismatch, `m2` order/duplicate defect, `m3` malformed digest) and fails unless every self-test is rejected. The pinned set is every pair (cx, cz) with cx and cz in {-2147483648, -2147483647, -1, 0, 1, 1048576, 2147483646, 2147483647}. A check passes only when its named cases execute. Rows marked browser in the table above (23 rows, matching VERIFICATION-PLAN.md) also need a browser harness run on the declared back ends. External tree-bound Playwright WebGL2 receipts live at `/home/charl/code/selune-audit/browser-harness/` until committed for GA. Until a check runs on the tree under review, its result is NEEDS-RUN.
