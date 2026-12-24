# SelûneCraft: a MoonBit 1.0 RC3 browser voxel sandbox

SelûneCraft is a 3D browser voxel sandbox built in MoonBit 1.0 RC3 (`moonc v1.0.0-rc3+59b6157b9`, `moon 0.1.20261218`, module `hoskinson/selunecraft`) on top of the in-repo Jenevelle browser runtime (`hoskinson/jenevelle`). World generation, chunk meshing, swept AABB physics, survival rules, entities, audio mixing, OPFS storage, off-thread terrain workers, and the WebGL2 render loop all compile from MoonBit. The interface follows Selûne's Astral Midnight visual language ([`DESIGN.md`](../../DESIGN.md)).

For architecture scope, proof boundaries, and QA rules, see the [SelûneCraft v3 and Jenevelle v3 Release Notes](../../docs/SELUNECRAFT-V3-RELEASE-NOTES.md), the [Visual and World Quality Gate](../../docs/SELUNECRAFT-V3-VISUAL-QUALITY-GATE.md), and the [SelûneCraft QA Skill](../../skills/selunecraftqa/SKILL.md).

## Quick start

```bash
./play.sh
# Open http://127.0.0.1:8765/ in Chromium, Firefox, or Safari
```

Custom host or port:

```bash
PORT=9000 ./play.sh
```

Pass `--direct` to open `/web/index.html` directly instead of the launcher page.

## First survival journey

Follow the compass from the Moonstone Shrine to the prospector's camp. Open the supply chest, smelt the salvaged Moonsteel, craft a pickaxe, and use it on the exposed seam. New Survival worlds include the camp. Existing saves keep their terrain and inventory. Play a new seed without replacing the browser save. Use **Save World** to replace it or export the new world to a separate file.

In the launcher preview and in a new game tab, select **Enable game audio** if your browser is waiting for a click inside the game. **Retry soundtrack** appears when music needs another request. Press `U` to retry while the mouse is locked.

## Architecture

The v3 web build retired the original hand-written browser scripts (`atlas.js`, `webgl.js`, `audio.js`, `ui.js`, `main.js`, `opfs_regions.js`, and `gen_worker.js`). Every gameplay, rendering, audio, storage, and worker subsystem compiles from MoonBit packages under `src/`, backed by Jenevelle v3 browser ports in `libs/jenevelle/`.

| Layer | Location | Responsibility |
|---|---|---|
| Voxel World & Biomes | `src/world/` | `32` block IDs (`0..31`), `5` biomes (`MOONMEADOW`, `SILVERPINE`, `STARLIGHT_CANYON`, `LUNAR_GROTTO`, `CRYSTAL_CAVERN`), deterministic streamed v3 chunks and legacy `7×7` world, caves, ores, fluids, block/sky light, and the Moonstone Shrine |
| Chunk Mesher | `src/mesher/` | Neighbor face culling, 4-corner smooth AO with diagonal anisotropy flip, packed 8-byte v3 subchunk vertices and legacy chunk meshes across solid, cutout/flora, glass, and translucent water passes |
| Physics & Raycast | `src/physics/` | Per-axis swept AABB collision, gravity, swimming/buoyancy, flight, and Amanatides-Woo 3D DDA voxel raycast with break/place overlap guards |
| Survival, Kernels & Entities | `src/survival/`, `src/survival/kernel/`, `src/entities/` | Survival/Creative modes, vitals, 36-slot inventory, crafting, chests, furnaces, tool durability, save deltas, `moon prove` integer kernels (`src/survival/kernel/`), mob AI, A* pathfinding, combat, and Moonglow companions |
| Render, Audio & UI Packages | `src/atlas/`, `src/render_math/`, `src/render_particles/`, `src/render_sky/`, `src/audio_kernel/`, `src/host_kernel/`, `src/formal_kernels/`, `src/ui_vm/`, `src/menu_widgets/`, `src/browser/` | Procedural pixel-art atlas generation, camera/projection math, static zero-allocation particle buffers, celestial sky and 8 lunar phases, audio mixer and SFX/OST v3 catalog, navigation/input kernels, UI view models, and menu widgets |
| Core Engine Web Exports | `src/web/` -> `web/selunecraft_mbt.mjs`, `web/selunecraft_wasm_gc.wasm` | MoonBit 1.0 RC3 JS ESM and Wasm-GC engine exports (`hoskinson/selunecraft/src/web`) used by the v3 app and kernel-bypass ABI parity checks |
| Pure-MoonBit v3 Web Application | `src/web_v3/{app,atlas,audio,hud,render,shell,storage,worker}/` -> `web/selunecraft_app_mbt.mjs`, `web/selunecraft_app_wasm_gc.wasm` | Full WebGL2 renderer, glTF `.glb` rig loader, Web Audio graph, HUD/controls, OPFS/IDB region storage, and worker driver built on Jenevelle v3 ports with zero `extern "js"` declarations inside `src/web_v3/` |
| Off-Thread Terrain Worker | `src/web_v3/worker_entry/` -> `web/selunecraft_worker_mbt.mjs`, `web/selunecraft_worker_wasm_gc.wasm` | Compiled MoonBit Web Worker executing off-thread v3 chunk generation and meshing |
| Launcher Module | `src/launcher/` -> `launcher_mbt.mjs` | Compiled MoonBit launcher module paired with root `index.html`, `launcher.css`, and `launcher.js` |
| Browser Shells, Loader & Wasm-GC Bridge | `web/{index.html,index_wasm_gc.html,styles.css,selunecraft_loader_v3.mjs,selune_wasm_gc_bridge_v3.mjs}`, `web/verify_mbt/` | Primary strict-CSP JS shell (`web/index.html`, no `wasm-unsafe-eval`) loading `web/selunecraft_app_mbt.mjs`; Wasm-GC ABI v3 preview shell (`web/index_wasm_gc.html`) loading generated `web/selunecraft_loader_v3.mjs` and `web/selune_wasm_gc_bridge_v3.mjs` (from `libs/jenevelle/codegen`) to instantiate `web/selunecraft_app_wasm_gc.wasm`, check the ABI v3 digest and boot handshake, and hand off to `web/selunecraft_app_mbt.mjs`; plus `web/audio/`, `web/assets/`, and the MoonBit bundle verifier (`web/verify_mbt/`). Script `./build_web.sh` mirrors `web/` to `site/play/` byte for byte. |

## Controls

| Input | Action |
|---|---|
| `W A S D` / Arrow Keys | Move horizontally |
| `Mouse` (Pointer Lock or Click-Drag) / `I J K L` | Look around (`` ` `` locks or recovers pointer input) |
| `Space` | Jump / Swim up / Fly up |
| `Shift` | Fly down |
| `Left Click` | Attack with the held weapon. Hold to mine the targeted block. |
| `Right Click` or `P` | Use the targeted fixture, eat the selected food, or place the selected block or torch. |
| `E` | Open inventory and hand crafting. |
| `Q` / `Ctrl+Q` | Drop one item / drop the selected stack |
| `1`–`9` or Mouse Wheel | Select hotbar slot |
| `F` | Toggle Creative Flight |
| `T` | Toggle Day / Astral Midnight |
| `B` | Toggle collapsible Real-Time Benchmark and Telemetry drawer |
| `F3` | Open live Performance Stats and 300-frame benchmark panel |
| `R` | Generate new random world seed (with confirmation) |
| `U` | Enable or retry soundtrack |
| `M` | Mute or unmute game audio |
| `Esc` | Release cursor / pause overlay |

## Rebuild the MoonBit targets

Run the 3-target MoonBit tests and reproducible web bundle builder from `games/selunecraft/`:

```bash
export PATH="$HOME/.moon/bin:$PATH"
for t in native js wasm-gc; do
  moon test --frozen --deny-warn --target "$t"
done
./build_web.sh
```

Script `./build_web.sh` regenerates `web/selune_wasm_gc_bridge_v3.mjs` and `web/selunecraft_loader_v3.mjs` via `libs/jenevelle/codegen`, builds the JS and Wasm-GC bundles for `src/web`, `src/web_v3/app`, and `src/web_v3/worker_entry` plus `src/launcher`, and mirrors `web/` into `site/play/`.

## Verification and browser QA

Run the production web verifiers and full SelûneCraft QA orchestrator from the repository root (see [`skills/selunecraftqa/SKILL.md`](../../skills/selunecraftqa/SKILL.md)):

```bash
# Static and live Chromium closure checks (JS primary + Wasm-GC ABI v3 preview)
node scripts/verify-web-v3.mjs --static --strict-clean
node scripts/verify-web-v3.mjs --live --frames 600 --flavor both --strict-clean

# Full SelûneCraft QA orchestrator (9 strict clean browser and asset checks)
node games/selunecraft/tests/run_selunecraftqa.mjs --strict-clean

# Tier 3 live browser, audio, and fault harness
./bin/selune playtest-live
```

Recorded at commit `6d8dcf22` against RC3 web build commit `1dc1da65` (`2026-12-24T04:07:00.471Z`, `servedAppSha256: ea5d0d16d73e0dde8cb8d423c448759ec70da15825c8b5a15dbb78cb297eb1d2`), all 9 strict clean browser checks in [`spec/receipts/selunecraftqa-latest.json`](spec/receipts/selunecraftqa-latest.json) recorded `passed` (`strictClean: true`, `gitDirty: false`). The passing checks cover `verify_web_v3`, `fault_suite_f1_f9`, `kernel_bypass`, `playtest_bot`, `visual_world_suite`, `block_biome_qa` (`31` blocks, `5` biomes), `visual_world_mutants` (`10` evaluator and `6` live mutants killed), `compare_golden_scenes`, and `glb_59_audit`. The interactive frame loop in both shells runs on `selunecraft_app_mbt.mjs` (`wasmAbiHandshakeOk: true`, `wasmGcFrameLoopAttested: false`).
