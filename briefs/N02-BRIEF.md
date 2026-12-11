# Worker N02 (`worker-02`) Brief — Scene & Animation Runtime (`SWB4-001..009`)

Load and follow `tokenoptimizer`, `/home/charl/code/selune/skills/moonbit/SKILL.md`, `/home/charl/code/selune/skills/spec/SKILL.md`, and `/home/charl/code/jenevelle-threejs/v4-integration/briefs/SHARD-COMMON.md`.

## Exclusive Write Grants
- `/home/charl/code/jenevelle-threejs/v4-integration/libs/jenevelle/v4_scene`
- `/home/charl/code/jenevelle-threejs/v4-integration/openspec/changes/jenevelle-v4/checks/acceptance/scene-and-animation-runtime`
- Private build cache: `/home/charl/.cache/ai-scratch/v4-build-worker-02`

## Authoritative Inputs (Read Windowed Excerpts)
- `/home/charl/code/jenevelle-threejs/v4-integration/libs/jenevelle/v4_bench/phase0-decision.json` (Phase 0 measured backend decision — consume explicitly!)
- `/home/charl/code/jenevelle-threejs/v4-integration/openspec/changes/jenevelle-v4/specs/scene-and-animation-runtime/spec.md` (`SWB4-001`..`SWB4-009`)
- `/home/charl/code/jenevelle-threejs/v4-integration/openspec/changes/jenevelle-v4/design.md` (lines 1-12)
- Read-only v3 OPFS save compatibility reference: `libs/jenevelle/opfs/`

## Deliverables
1. **Pure MoonBit package `libs/jenevelle/v4_scene/`** (`moon.pkg`, `pkg.generated.mbti`, ZERO `.py`, passes `moon check --frozen --deny-warn` & `moon test --frozen --deny-warn` on `js`, `native`, `wasm-gc`):
   - `SWB4-001` Transactional scene graph edits (`SceneSnapshot { revision, node_ids, parent_indices, local_trs }`): validate parent indices and acyclicity BEFORE committing revision; reject cycles or unknown parents leaving prior snapshot intact. Export pure parent/acyclicity validation predicate for `N04` formal proof binding.
   - `SWB4-002` Parent-before-child world transform propagation: topological ordering + dirty propagation to descendants (`world = parent_world * local`), deterministic packed mat4 buffer order, finite-value preservation.
   - `SWB4-003` Explicit time-indexed pose sampling: rational sample clock (`RationalClock { num, den }` with `den > 0`), STEP / LINEAR / CUBICSPLINE interpolation, normalized unit quaternions (`slerp`/`nlerp`).
   - `SWB4-004` Declared animation transitions: guarded transition state machine with explicit blend clock, source/target endpoints, and transition duration; rejects unconfigured/unguarded transition jumps.
   - `SWB4-005` Skinning palette evaluation: compute `joint_world * inverse_bind_matrix` in exact declared joint order into deterministic packed float spans; verify joint-order mismatch negative control.
   - `SWB4-006` Invalid animation input refusal: reject negative/NaN/infinite timestamps, zero/negative clock denominator, NaN/Inf TRS or quaternion zero-length inputs with typed refusal.
   - `SWB4-007` Deterministic fixed-step simulation: pinned fixed dt, update order, and PRNG seed for spring/Verlet secondary motion and procedural particle/voxel updates; verify canonical replay hash equality across repeated runs and native vs JS targets (plus negative control with altered seed).
   - `SWB4-008` Bounded IK with root motion: deterministic FABRIK/CCD IK solver with pinned iteration cap, joint angle constraints, and error metric; extract root motion exactly once; unreachable target returns finite pose within iteration cap!
   - `SWB4-009` Legacy v3 runtime save compatibility: invoke/verify v3 OPFS save/reload/resume (`hoskinson/jenevelle/opfs` codec/authority boundary) preserving terrain/edit/inventory/position contract cleanly alongside v4's separate asset namespace.
2. **Executable runner `openspec/changes/jenevelle-v4/checks/acceptance/scene-and-animation-runtime`** (`chmod +x`):
   - Handles `SWB4-001`..`SWB4-009`, executes real MoonBit positive + negative controls for the exact requested ID, exits `0` only on real pass.
3. **`libs/jenevelle/v4_scene/receipt.json`** (L0 empirical receipt, exact verdicts, Phase 0 profile consumed, native/JS deterministic replay hashes, SHA-256 digests, and exported pure predicate list for `N04`).
