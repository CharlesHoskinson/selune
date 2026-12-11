# Proposal: SelûneCraft v3

## Why

SelûneCraft v2 runs in a fixed 49-chunk world with hand-built meshes and four creatures. The v3 change makes the world unbounded and streamed, upgrades the voxel engine for that scale, deepens survival play around the Selûne lunar cycle, and puts every 3D asset and effect under a Blender pipeline with checkable contracts.

## Scope

| Capability | Spec | EARS ids | Delivery |
| --- | --- | --- | --- |
| Unlimited world generation | specs/worldgen-unlimited/spec.md | SC3-A-001 to SC3-A-025 (25) | Worldgen cell |
| Voxel engine and rendering upgrade | specs/voxel-engine-v3/spec.md | SC3-B-001 to SC3-B-012 (12) | Engine cell |
| Gameplay depth and feature parity | specs/gameplay-depth/spec.md | SC3-C-001 to SC3-C-020 (20) | Gameplay cell |
| Blender asset and VFX contracts | specs/assets-vfx/spec.md | SC3-D-001 to SC3-D-015 (15) | Asset and VFX cell |

Total: 72 requirements, 77 MARS rows.

Design language: handoff packet `01-SELUNECRAFT-DESIGN-LANGUAGE-V3.md`. Asset cards (SC3-DA ids): handoff packet `02-BLENDER-ASSET-AND-VFX-SPECS.md`. Blender guide: handoff packet `03-BLENDER-AND-MCP-PLAYBOOK-FOR-AGY.md`. Blender export and Node buffer-import record (browser rendering NEEDS-RUN): handoff packet `04-BLENDER-PIPELINE-TEST-REPORT.md` (all in `selune-audit/2026-12-04-selunecraft-v3-handoff/outputs/`).

## Non-goals

- No names, data, textures, models or music from other games. The research reports are used for engine and design lessons only; research-game terms stay in citations.
- No multiplayer, no server, no mod loader for third-party code. Data packs carry data, not code.
- No change to held-out tests or to the v2 ledger.

## Milestones

1. M1 Engine base: SC3-B-001 to SC3-B-004, SC3-A-001, SC3-A-002, SC3-A-016, SC3-A-017.
2. M2 Streaming world: SC3-A-003 to SC3-A-015, SC3-A-018 to SC3-A-025, SC3-B-005, SC3-B-009, SC3-B-011.
3. M3 Play depth: SC3-C-001 to SC3-C-020.
4. M4 Assets and look: SC3-D-001 to SC3-D-015, SC3-B-006 to SC3-B-008, SC3-B-012.
5. M5 Horizon (deferred until the owner approves it for v3): SC3-B-010.
