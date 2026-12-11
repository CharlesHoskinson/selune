# Tasks: SelûneCraft v3

Tick a box only with the command, its output count and the tree.

## 0. Spec gates

- [ ] drwatt --root openspec/changes/selunecraft-v3 validate (72 requirements)
- [ ] factory EARS linter --openspec --require-ids --strict on each spec.md (25, 12, 20, 15)
- [ ] ./bin/selune mars check openspec/changes/selunecraft-v3/obligations.mars --fresh (77 rows)
- [ ] Owner sign-off on the numbers and open decisions in design.md

## 1. Unlimited world generation

- [ ] SC3-A-001 write the failing test `SC3-A-001*` in src/world (native), then implement ([spec](specs/worldgen-unlimited/spec.md#requirement-sc3-a-001-unbounded-chunk-coordinates))
- [ ] SC3-A-002 add src/world/testdata/sc3_a002_coords.txt (64 pinned coordinates) and the failing test `SC3-A-002*` in src/world that prints its digest table (native, js, wasm-gc), then implement ([spec](specs/worldgen-unlimited/spec.md#requirement-sc3-a-002-seed-deterministic-chunk-data))
- [ ] SC3-A-003 write the failing test `SC3-A-003*` in src/world (native, js, wasm-gc), then implement ([spec](specs/worldgen-unlimited/spec.md#requirement-sc3-a-003-six-parameter-climate-router))
- [ ] SC3-A-004 write the failing test `SC3-A-004*` in src/world (native), then implement ([spec](specs/worldgen-unlimited/spec.md#requirement-sc3-a-004-composable-density-functions))
- [ ] SC3-A-005 write the failing test `SC3-A-005*` in src/world (native), then implement ([spec](specs/worldgen-unlimited/spec.md#requirement-sc3-a-005-noise-caves))
- [ ] SC3-A-006 write the failing test `SC3-A-006*` in src/world (native), then implement ([spec](specs/worldgen-unlimited/spec.md#requirement-sc3-a-006-local-aquifers))
- [ ] SC3-A-007 write the failing test `SC3-A-007*` in src/world (native), then implement ([spec](specs/worldgen-unlimited/spec.md#requirement-sc3-a-007-biome-coherent-structures))
- [ ] SC3-A-008 write the failing test `SC3-A-008*` in src/world (native), then implement ([spec](specs/worldgen-unlimited/spec.md#requirement-sc3-a-008-ordered-chunk-status-pipeline))
- [ ] SC3-A-009 write the failing test `SC3-A-009*` in src/world (native), then implement ([spec](specs/worldgen-unlimited/spec.md#requirement-sc3-a-009-neighbour-readiness-for-features))
- [ ] SC3-A-010 write the failing test `SC3-A-010*` in src/web (native), then implement ([spec](specs/worldgen-unlimited/spec.md#requirement-sc3-a-010-distance-based-eviction))
- [ ] SC3-A-011 write the failing test `SC3-A-011*` in src/web (native), then implement ([spec](specs/worldgen-unlimited/spec.md#requirement-sc3-a-011-region-file-chunk-storage))
- [ ] SC3-A-012 write the failing test `SC3-A-012*` in src/web (native), then implement ([spec](specs/worldgen-unlimited/spec.md#requirement-sc3-a-012-off-thread-generation))
- [ ] SC3-A-013 write the failing test `SC3-A-013*` in src/web (native), then implement ([spec](specs/worldgen-unlimited/spec.md#requirement-sc3-a-013-indexeddb-storage-fallback))
- [ ] SC3-A-014 write the failing test `SC3-A-014*` in src/web (native), then implement ([spec](specs/worldgen-unlimited/spec.md#requirement-sc3-a-014-retry-failed-chunk-writes))
- [ ] SC3-A-015 write the failing test `SC3-A-015*` in src/web (native), then implement ([spec](specs/worldgen-unlimited/spec.md#requirement-sc3-a-015-unsaved-world-marker))
- [ ] SC3-A-016 write the failing test `SC3-A-016*` in src/web (native), then implement ([spec](specs/worldgen-unlimited/spec.md#requirement-sc3-a-016-stream-chunks-around-the-player))
- [ ] SC3-A-017 write the failing test `SC3-A-017*` in src/web (native), then implement ([spec](specs/worldgen-unlimited/spec.md#requirement-sc3-a-017-pending-chunks-block-entry))
- [ ] SC3-A-018 write the failing test `SC3-A-018*` in src/web (native), then implement ([spec](specs/worldgen-unlimited/spec.md#requirement-sc3-a-018-migration-of-v2-saves))
- [ ] SC3-A-019 write the failing test `SC3-A-019*` in src/web (native), then implement ([spec](specs/worldgen-unlimited/spec.md#requirement-sc3-a-019-worker-failure-handling))
- [ ] SC3-A-020 write the failing test `SC3-A-020*` in src/web (native), then implement ([spec](specs/worldgen-unlimited/spec.md#requirement-sc3-a-020-discard-stale-generation-replies))
- [ ] SC3-A-021 write the failing test `SC3-A-021*` in src/web (native), then implement ([spec](specs/worldgen-unlimited/spec.md#requirement-sc3-a-021-unavailable-authoritative-store))
- [ ] SC3-A-022 write the failing test `SC3-A-022*` in src/web (native), then implement ([spec](specs/worldgen-unlimited/spec.md#requirement-sc3-a-022-reject-stale-chunk-writes))
- [ ] SC3-A-023 write the failing test `SC3-A-023*` in src/web (native), then implement ([spec](specs/worldgen-unlimited/spec.md#requirement-sc3-a-023-evict-clean-distant-chunks))
- [ ] SC3-A-024 write the failing test `SC3-A-024*` in src/web (native), then implement ([spec](specs/worldgen-unlimited/spec.md#requirement-sc3-a-024-serialized-chunk-publication))
- [ ] SC3-A-025 write the failing test `SC3-A-025*` in src/web (native), then implement ([spec](specs/worldgen-unlimited/spec.md#requirement-sc3-a-025-same-revision-write-check))

## 2. Voxel engine and rendering upgrade

- [ ] SC3-B-001 write the failing test `SC3-B-001*` in src/world (native), then implement ([spec](specs/voxel-engine-v3/spec.md#requirement-sc3-b-001-paletted-subchunks))
- [ ] SC3-B-002 write the failing test `SC3-B-002*` in src/world (native), then implement ([spec](specs/voxel-engine-v3/spec.md#requirement-sc3-b-002-single-value-subchunks))
- [ ] SC3-B-003 write the failing test `SC3-B-003*` in src/mesher (native), then implement ([spec](specs/voxel-engine-v3/spec.md#requirement-sc3-b-003-greedy-face-merging))
- [ ] SC3-B-004 write the failing test `SC3-B-004*` in src/mesher (native), then implement ([spec](specs/voxel-engine-v3/spec.md#requirement-sc3-b-004-packed-chunk-vertices))
- [ ] SC3-B-005 write the failing test `SC3-B-005*` in src/render_math (native), then implement ([spec](specs/voxel-engine-v3/spec.md#requirement-sc3-b-005-cave-occlusion-culling))
- [ ] SC3-B-006 write the failing test `SC3-B-006*` in src/web (native), then implement ([spec](specs/voxel-engine-v3/spec.md#requirement-sc3-b-006-instanced-entity-drawing))
- [ ] SC3-B-007 write the failing test `SC3-B-007*` in src/render_sky (native), then implement ([spec](specs/voxel-engine-v3/spec.md#requirement-sc3-b-007-early-z-safe-point-lights))
- [ ] SC3-B-008 write the failing test `SC3-B-008*` in src/web (native), then implement ([spec](specs/voxel-engine-v3/spec.md#requirement-sc3-b-008-bloom-fallback))
- [ ] SC3-B-009 write the failing test `SC3-B-009*` in src/web (wasm-gc), then implement ([spec](specs/voxel-engine-v3/spec.md#requirement-sc3-b-009-allocation-free-frame-loop))
- [ ] SC3-B-010 write the failing test `SC3-B-010*` in src/web (native), then implement ([spec](specs/voxel-engine-v3/spec.md#requirement-sc3-b-010-distant-level-of-detail))
- [ ] SC3-B-011 write the failing test `SC3-B-011*` in src/render_math (native), then implement ([spec](specs/voxel-engine-v3/spec.md#requirement-sc3-b-011-unknown-portals-stay-visible))
- [ ] SC3-B-012 write the failing test `SC3-B-012*` in src/web (native), then implement ([spec](specs/voxel-engine-v3/spec.md#requirement-sc3-b-012-bloom-allocation-failure))

## 3. Gameplay depth and feature parity

- [ ] SC3-C-001 write the failing test `SC3-C-001*` in src/survival (native), then implement ([spec](specs/gameplay-depth/spec.md#requirement-sc3-c-001-tiered-tool-progression))
- [ ] SC3-C-002 write the failing test `SC3-C-002*` in src/survival (native), then implement ([spec](specs/gameplay-depth/spec.md#requirement-sc3-c-002-astral-forge-smelting))
- [ ] SC3-C-003 write the failing test `SC3-C-003*` in src/survival (native), then implement ([spec](specs/gameplay-depth/spec.md#requirement-sc3-c-003-phase-bound-attunement))
- [ ] SC3-C-004 write the failing test `SC3-C-004*` in src/survival (native), then implement ([spec](specs/gameplay-depth/spec.md#requirement-sc3-c-004-lunar-conduit-decay))
- [ ] SC3-C-005 write the failing test `SC3-C-005*` in src/survival (native), then implement ([spec](specs/gameplay-depth/spec.md#requirement-sc3-c-005-deterministic-conduit-updates))
- [ ] SC3-C-006 write the failing test `SC3-C-006*` in src/entities (native), then implement ([spec](specs/gameplay-depth/spec.md#requirement-sc3-c-006-data-defined-creature-spawning))
- [ ] SC3-C-007 write the failing tests `SC3-C-007*` in src/survival and src/web (native), then implement ([spec](specs/gameplay-depth/spec.md#requirement-sc3-c-007-eight-phase-lunar-cycle))
- [ ] SC3-C-008 write the failing test `SC3-C-008*` in src/entities (native), then implement ([spec](specs/gameplay-depth/spec.md#requirement-sc3-c-008-full-moon-spawn-weights))
- [ ] SC3-C-009 write the failing test `SC3-C-009*` in src/world (native), then implement ([spec](specs/gameplay-depth/spec.md#requirement-sc3-c-009-validated-data-packs))
- [ ] SC3-C-010 write the failing test `SC3-C-010*` in src/survival (native), then implement ([spec](specs/gameplay-depth/spec.md#requirement-sc3-c-010-configurable-day-length))
- [ ] SC3-C-011 write the failing test `SC3-C-011*` in src/survival (native), then implement ([spec](specs/gameplay-depth/spec.md#requirement-sc3-c-011-recipe-unlocks-for-tools))
- [ ] SC3-C-012 write the failing test `SC3-C-012*` in src/survival (native), then implement ([spec](specs/gameplay-depth/spec.md#requirement-sc3-c-012-forge-output-blocked))
- [ ] SC3-C-013 write the failing test `SC3-C-013*` in src/survival (native), then implement ([spec](specs/gameplay-depth/spec.md#requirement-sc3-c-013-lunar-switches-drive-actuators))
- [ ] SC3-C-014 write the failing test `SC3-C-014*` in src/entities (native), then implement ([spec](specs/gameplay-depth/spec.md#requirement-sc3-c-014-creature-stimulus-behaviour))
- [ ] SC3-C-015 write the failing test `SC3-C-015*` in src/web (native), then implement ([spec](specs/gameplay-depth/spec.md#requirement-sc3-c-015-default-day-length))
- [ ] SC3-C-016 write the failing test `SC3-C-016*` in src/web (native), then implement ([spec](specs/gameplay-depth/spec.md#requirement-sc3-c-016-invalid-day-length))
- [ ] SC3-C-017 write the failing tests `SC3-C-017*` in src/entities and src/web (native); the src/web test drives the production path of the acceptance scenario, then implement ([spec](specs/gameplay-depth/spec.md#requirement-sc3-c-017-moonglows-spawn-with-the-player))
- [ ] SC3-C-018 write the failing tests `SC3-C-018*` in src/entities and src/web (native); the src/web test drives the production path of the acceptance scenario, then implement ([spec](specs/gameplay-depth/spec.md#requirement-sc3-c-018-moonglows-follow-slowly))
- [ ] SC3-C-019 write the failing tests `SC3-C-019*` in src/entities and src/web (native); the src/web test drives the production path of the acceptance scenario, then implement ([spec](specs/gameplay-depth/spec.md#requirement-sc3-c-019-moonglows-catch-up-when-left-behind))
- [ ] SC3-C-020 write the failing tests `SC3-C-020*` in src/entities and src/web (native); the src/web test drives the production path of the acceptance scenario, then implement ([spec](specs/gameplay-depth/spec.md#requirement-sc3-c-020-moonglows-are-not-creatures))

## 4. Blender asset and VFX contracts

- [ ] SC3-D-001 write the failing test `SC3-D-001*` in src/web (native), then implement ([spec](specs/assets-vfx/spec.md#requirement-sc3-d-001-scale-and-axis-contract))
- [ ] SC3-D-002 write the failing test `SC3-D-002*` in src/web (native), then implement ([spec](specs/assets-vfx/spec.md#requirement-sc3-d-002-texel-density-contract))
- [ ] SC3-D-003 write the failing test `SC3-D-003*` in src/web (native), then implement ([spec](specs/assets-vfx/spec.md#requirement-sc3-d-003-triangle-budgets))
- [ ] SC3-D-004 write the failing test `SC3-D-004*` in src/web (native), then implement ([spec](specs/assets-vfx/spec.md#requirement-sc3-d-004-runtime-package-format))
- [ ] SC3-D-005 write the failing test `SC3-D-005*` in src/entities (native), then implement ([spec](specs/assets-vfx/spec.md#requirement-sc3-d-005-creature-rigs-and-clips))
- [ ] SC3-D-006 write the failing test `SC3-D-006*` in src/web (native), then implement ([spec](specs/assets-vfx/spec.md#requirement-sc3-d-006-twin-pole-colour-tokens))
- [ ] SC3-D-007 write the failing test `SC3-D-007*` in src/render_particles (native), then implement ([spec](specs/assets-vfx/spec.md#requirement-sc3-d-007-vfx-budgets))
- [ ] SC3-D-008 write the failing test `SC3-D-008*` in src/render_particles (native), then implement ([spec](specs/assets-vfx/spec.md#requirement-sc3-d-008-emissive-bloom-threshold))
- [ ] SC3-D-009 write the failing test `SC3-D-009*` in src/web (native), then implement ([spec](specs/assets-vfx/spec.md#requirement-sc3-d-009-model-origins))
- [ ] SC3-D-010 write the failing test `SC3-D-010*` in src/web (native), then implement ([spec](specs/assets-vfx/spec.md#requirement-sc3-d-010-import-matches-export-metadata))
- [ ] SC3-D-011 write the failing test `SC3-D-011*` in src/web (native), then implement ([spec](specs/assets-vfx/spec.md#requirement-sc3-d-011-viewmodel-layout))
- [ ] SC3-D-012 write the failing test `SC3-D-012*` in src/web (native), then implement ([spec](specs/assets-vfx/spec.md#requirement-sc3-d-012-release-inventory-check))
- [ ] SC3-D-013 write the failing test `SC3-D-013*` in src/render_particles (native), then implement ([spec](specs/assets-vfx/spec.md#requirement-sc3-d-013-moonglow-orbit-choreography))
- [ ] SC3-D-014 write the failing test `SC3-D-014*` in src/render_particles (native), then implement ([spec](specs/assets-vfx/spec.md#requirement-sc3-d-014-simultaneous-effects-budget))
- [ ] SC3-D-015 write the failing test `SC3-D-015*` in src/web (native), then implement ([spec](specs/assets-vfx/spec.md#requirement-sc3-d-015-reject-non-finite-or-out-of-range-data))

## 5. Formal work

- [ ] Quint model spec/selunecraft_chunk_pipeline.qnt for SC3-A-008, SC3-A-009 (model rows)
- [ ] Quint model spec/selunecraft_lunar_conduit.qnt for SC3-C-004, SC3-C-005 (model rows)
- [ ] Lean model of the phase clock for SC3-C-007 (model row)
- [ ] Lean lemmas: SC3-A-002 (column noise purity), SC3-B-001 (palette bit width), SC3-B-004 (vertex pack and unpack round trip), SC3-C-001 (tier order), each with its own row
- [ ] Implementation rows for the five model ids: USES edge, code pins and correspondence theorem
- [ ] Browser harness for: SC3-A-010, SC3-A-011, SC3-A-012, SC3-A-013, SC3-A-014, SC3-A-015, SC3-A-017, SC3-A-019, SC3-A-020, SC3-B-006, SC3-B-007, SC3-B-008, SC3-B-009, SC3-B-010, SC3-B-012, SC3-D-008, SC3-D-014, SC3-B-004, SC3-D-013, SC3-A-021, SC3-A-022, SC3-A-023, SC3-A-016
