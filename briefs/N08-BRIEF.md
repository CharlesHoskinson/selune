# Worker N08 (`worker-08`) Brief — Headless Blender Authoring Jobs (`SWB4-201..206`)

Load and follow `tokenoptimizer`, `/home/charl/code/selune/skills/moonbit/SKILL.md`, `/home/charl/code/selune/skills/spec/SKILL.md`, and `/home/charl/code/jenevelle-threejs/v4-integration/briefs/SHARD-COMMON.md`.

## Exclusive Write Grants
- `/home/charl/code/jenevelle-threejs/v4-integration/tools/jenevelle-v4-blender/jobs`
- `/home/charl/code/jenevelle-threejs/v4-integration/openspec/changes/jenevelle-v4/checks/acceptance/blender-authoring-jobs`

## Authoritative Inputs (Read Windowed Excerpts)
- `/home/charl/code/jenevelle-threejs/v4-integration/openspec/changes/jenevelle-v4/specs/blender-authoring-jobs/spec.md` (`SWB4-201`..`SWB4-206`)
- `/home/charl/code/jenevelle-threejs/v4-integration/openspec/changes/jenevelle-v4/design.md` (lines 60-79)
- Host Blender binary: `/home/charl/.local/bin/blender` (**Blender 5.3.0** installed on `odin` — supports Blender 4.4+/5.x slotted Actions API: `action.slots`, `action.layers`, `layer.strips`, `strip.channelbag(slot)`!). Pin exact executable path, version (`5.3.0`), and SHA-256 in the job profile manifest and explicitly document the host 5.3.0 pin relative to the 5.2 LTS baseline in `receipt.json` (honest provenance!).

## Deliverables (External Authoring Tool Tree — `bpy` Python allowed ONLY under `tools/jenevelle-v4-blender/jobs/`)
1. **Headless Blender Job Runner & `bpy` Entry Points (`tools/jenevelle-v4-blender/jobs/`):**
   - `profile.json`: pins Blender executable path, version, SHA-256 digest, script digests, fixed seed, and isolated job directory rules.
   - `scene_spec_fixture.json`: versioned text scene spec (`scene_revision: "rev-0001"`, `clip_id: "walk_cycle_01"`, `rate: {num: 24, den: 1}`, `seed: 42`, asymmetric 3-bone rigged mesh + camera + slotted action keyframes).
   - `run_job.mjs` (or bash/node orchestrator capping Blender via `systemd-run --user --scope -p MemoryMax=4G -p MemorySwapMax=2G -- /home/charl/.local/bin/blender --background --factory-startup --python-exit-code 1 --python ...`) driving:
     - `SWB4-201` Versioned scene job input validation (schema, `scene_revision`, `input_digest`, `clip_id`, `rate`, `seed`) + negative control rejecting malformed/unversioned input before spawning Blender.
     - `SWB4-202` Repeatable headless authoring: execute real `blender --background --factory-startup` twice in fresh isolated directories from the same scene spec + seed, normalize non-deterministic `.blend` metadata/timestamps via canonical scene-graph/pose/bone/keyframe JSON dump + exported `.glb` canonical comparison, verify byte-for-byte canonical repeatability AND negative control (different seed produces different canonical digest).
     - `SWB4-203` Slotted action binding (Blender 5.3.0 `bpy`): create a real slotted `Action`, `Slot`, `Layer`, `Strip`, and `Channelbag`, bind `(action_slot, clip_id)` as authoritative identity, inspect and verify reading back keyframes strictly via `action -> layer -> strip -> channelbag(slot)`, AND negative control rejecting unbound/missing slot or mismatched clip ID!
     - `SWB4-204` Cancelled / superseded job output refusal: implement job attempt state machine (`job_id`, `attempt`, `cancellation_epoch`, `source_input_digest`, `stage`, terminal settlement); verify a cancelled or superseded attempt CANNOT publish output even if Blender finishes late.
     - `SWB4-205` Unapproved authoring execution / inspection separation: separate read-only inspection mode (inspecting running Blender API / `.blend` metadata without mutating outputs) from approved execution mode; refuse unapproved or arbitrary inline script execution outside the pinned digest-checked script profile!
     - `SWB4-206` Job failure settlement: inject a real Blender context/script failure (exit non-zero) and verify single terminal attempt settlement with structured diagnostics, zero partial publish, and clean retry incrementing `attempt` in a fresh output directory.
   - Save a real Blender-generated sample fixture (`tools/jenevelle-v4-blender/jobs/fixtures/asymmetric_rig.blend` and canonical `asymmetric_rig_meta.json` + exported `asymmetric_rig.glb` if convenient for `N09`) so downstream Wave C export/round-trip can test real Blender output!
2. **Executable runner `openspec/changes/jenevelle-v4/checks/acceptance/blender-authoring-jobs`** (`chmod +x`):
   - Handles `SWB4-201`..`SWB4-206`, executes real Blender headless checks + negative controls for the exact requested ID, exits `0` only on real pass.
3. **`tools/jenevelle-v4-blender/jobs/receipt.json`** (L0 empirical receipt, exact verdicts, Blender 5.3.0 binary SHA-256, raw commands, SHA-256 digests).
