# Worker N06 (`worker-06`) Brief — 16 Animator Skills (`SWB4-101..105`)

Load and follow `tokenoptimizer`, `/home/charl/code/selune/skills/moonbit/SKILL.md`, `/home/charl/code/selune/skills/spec/SKILL.md`, and `/home/charl/code/jenevelle-threejs/v4-integration/briefs/SHARD-COMMON.md`.

## Exclusive Write Grants
- `/home/charl/code/jenevelle-threejs/v4-integration/skills/jenevelle-v4`
- `/home/charl/code/jenevelle-threejs/v4-integration/openspec/changes/jenevelle-v4/checks/acceptance/animator-skill-library`
- Private build cache: `/home/charl/.cache/ai-scratch/v4-build-worker-06`

## Authoritative Inputs (Read Windowed Excerpts)
- `/home/charl/code/jenevelle-threejs/v4-integration/openspec/changes/jenevelle-v4/specs/animator-skill-library/spec.md` (`SWB4-101`..`SWB4-105`)
- `/home/charl/code/jenevelle-threejs/v4-integration/openspec/changes/jenevelle-v4/design.md` (lines 35-59)

## Deliverables (ZERO `.py` files allowed under `skills/jenevelle-v4/`!)
1. **All 16 Portable Animator Skill Packages under `skills/jenevelle-v4/<skill-name>/` (`SWB4-101`):**
   1. `anim-director`
   2. `anim-principles`
   3. `anim-spacing-curves`
   4. `anim-blocking-to-polish`
   5. `anim-locomotion`
   6. `anim-secondary-physics`
   7. `anim-camera-cinematography`
   8. `anim-lighting-lookdev`
   9. `rig-and-skin`
   10. `mocap-cleanup-retarget`
   11. `facial-lipsync`
   12. `voxel-stylized-anim`
   13. `vfx-particles-tsl`
   14. `blender-pipeline`
   15. `web-runtime-capture`
   16. `moonbit-webgpu-engine`
   Each skill directory MUST have:
   - `SKILL.md` with valid portable YAML frontmatter (`name` matching dir name, `description` non-empty, explicit trigger, inputs, outputs, criteria, and on-demand local references).
   - Local `references/` files (e.g., `references/criteria.json`, `references/rubric.md`) with every link resolving strictly inside the package (zero broken local links, zero `.py` files!).
   - Explicit technique check schemas, routing metadata, metric units, and threshold criteria matching `design.md` lines 39-56.
2. **Manifest, Router & Validator (`skills/jenevelle-v4/` — Node/ESM `.mjs` or MoonBit, ZERO `.py`):**
   - `skills/jenevelle-v4/catalog.json`: pins all 16 skills, SHA-256 digests, trigger routes, optional external provider profiles (marked optional + normalized interchange clip schema), and acceptance fixtures.
   - `skills/jenevelle-v4/fixtures/shot-brief-01.json`: **FROZEN canonical shot brief** handed to `N07` and `N08` (`scene_revision: "rev-0001"`, `clip_id: "walk_cycle_01"`, `sample_rate: {num: 24, den: 1}`, `frame_count: 24`, beats, camera bookmark, criteria version `"1.0.0"`, foot-slide/jerk/discontinuity thresholds, optional provider routing declarations).
   - `skills/jenevelle-v4/validate_skills.mjs`: real validator & router verifying:
     - `SWB4-101`: all 16 packages have valid frontmatter, resolved local refs, zero `.py`, AND rejects a malformed skill fixture (missing frontmatter / broken local ref / disallowed `.py`).
     - `SWB4-102`: shot-brief routing selects the exact skill chain for `shot-brief-01.json` AND refuses unknown/ambiguous route fixtures.
     - `SWB4-103`: executes declared technique checks against pinned fixtures AND catches threshold violations (negative control).
     - `SWB4-104`: tests unavailable optional provider profile — degrades cleanly with typed `unsupported`/`unavailable` status without silently faking success or breaking core local interchange pipeline.
     - `SWB4-105`: verifies scoped workflow evidence claims carry exact 10-value verdicts, fixture scope, and never claim unrun/external proof credit (negative control rejects ungrounded claim).
3. **Executable runner `openspec/changes/jenevelle-v4/checks/acceptance/animator-skill-library`** (`chmod +x`):
   - Handles `SWB4-101`..`SWB4-105`, runs real positive + negative checks via `validate_skills.mjs`, exits `0` only on real pass.
4. **`skills/jenevelle-v4/receipt.json`** (L0 empirical receipt, exact verdicts, SHA-256 digests including `shot-brief-01.json`).
