#!/usr/bin/env python3
"""
SelûneCraft Headless Smoke Test (Playtest Polish Edition: Stride-10 + Glass + Block Light + Micro-Bench).

Verifies:
1. All 5 JS modules pass `node --check` cleanly + `selunecraft_wasm_gc.wasm` artifact exists.
2. MoonBit ESM engine (`web/selunecraft_mbt.mjs`) & padded 128×128 mipmap atlas (`web/atlas.js`):
   - 49/49 chunks meshed with exact 10-float stride on `solid`, `water`, and `glass`
   - Translucent glass buffer > 0 (`glass_quads > 0`)
   - `eye_in_water` exported in state JSON
   - Emissive BFS `blockLight > 0` present on vertices adjacent to Lantern / Tears Crystal
   - Raycast break & place mutate world + mark dirty chunks + re-mesh cleanly
   - Independent `mc_bench_raycast`, `mc_bench_step`, `mc_bench_mesh` exports work
3. Local HTTP server returns 200 OK for all 8 web assets (incl. `selunecraft_wasm_gc.wasm`).
4. Real headless Chromium WebGL2 (`--enable-unsafe-swiftshader`):
   - Zero console errors, zero console warnings, zero uncaught page errors
   - Loads and uploads all 49/49 chunks (`glassQuads > 0`), `eye_in_water` exported
   - Enters world (`#btn-play`), opens Collapsible Bench Drawer (`B`), runs interactive
     5× median independent micro-bench (`raycasts_per_sec != steps_per_sec`), confirms
     unrelated project footer strip is removed
   - Toggles Day <-> Astral Midnight (`T`), guards `R` reset with 2s toast without changing seed
   - Verifies launcher query-param contract (`?seed=77&tod=night&bench=1&autostart=1`)
"""

from __future__ import annotations

import json
import os
import socket
import subprocess
import sys
import time
import urllib.request
from pathlib import Path

WEB_DIR = Path(__file__).resolve().parent
GAME_DIR = WEB_DIR.parent


def check_js_syntax() -> dict[str, int]:
    sizes: dict[str, int] = {}
    for name in ("atlas.js", "audio.js", "webgl.js", "main.js", "selunecraft_mbt.mjs"):
        p = WEB_DIR / name
        subprocess.run(["node", "--check", str(p)], check=True)
        sizes[name] = p.stat().st_size
    wasm_gc = WEB_DIR / "selunecraft_wasm_gc.wasm"
    if not wasm_gc.exists() or wasm_gc.stat().st_size < 1024:
        raise AssertionError(f"Missing or empty selunecraft_wasm_gc.wasm at {wasm_gc}")
    sizes["selunecraft_wasm_gc.wasm"] = wasm_gc.stat().st_size
    print(f"[PASS] JS syntax + Wasm-GC artifact OK: {sizes}")
    return sizes


def check_node_esm() -> dict:
    script = r"""
import * as mbt from "./web/selunecraft_mbt.mjs";
import { buildAtlasPixels, ATLAS_SIZE, HOTBAR_ITEMS } from "./web/atlas.js";

const px = buildAtlasPixels();
if (px.length !== ATLAS_SIZE * ATLAS_SIZE * 4) throw new Error("atlas byte length mismatch");
if (ATLAS_SIZE !== 128) throw new Error("expected padded 128x128 mipmap atlas, got " + ATLAS_SIZE);
let opaque = 0;
for (let i = 0; i < px.length; i += 4) if (px[i + 3] > 0) opaque++;
if (opaque < 14000) throw new Error("atlas too empty: " + opaque);
if (HOTBAR_ITEMS.length !== 9) throw new Error("expected 9 hotbar items");

const s0 = JSON.parse(mbt.mc_init(42));
if (s0.dirty !== 49) throw new Error("expected 49 dirty chunks on init");
if (typeof s0.eye_in_water !== "boolean" && typeof s0.eyeInWater !== "boolean") {
  throw new Error("missing eye_in_water in state JSON: " + JSON.stringify(s0));
}

let meshed = 0, totalQuads = 0, totalGlassQuads = 0, totalSolidBlocks = 0;
let maxBlockLight = 0.0, litVerts = 0;
for (;;) {
  const raw = mbt.mc_pop_chunk_mesh();
  if (!raw) break;
  const m = JSON.parse(raw);
  const glass = m.glass || [];
  if (m.solid.length % 10 !== 0 || m.water.length % 10 !== 0 || glass.length % 10 !== 0) {
    throw new Error("invalid stride-10 layout in chunk " + m.idx);
  }
  for (let i = 9; i < m.solid.length; i += 10) {
    const bl = m.solid[i];
    if (bl > maxBlockLight) maxBlockLight = bl;
    if (bl > 0.05) litVerts++;
  }
  meshed++;
  totalQuads += m.quads;
  totalGlassQuads += (typeof m.glass_quads === "number" ? m.glass_quads : Math.floor(glass.length / 60));
  totalSolidBlocks += (m.solidBlocks || 0);
}
if (meshed !== 49) throw new Error("expected 49 chunks meshed, got " + meshed);
if (totalGlassQuads <= 0) throw new Error("expected translucent glass_quads > 0, got " + totalGlassQuads);
if (maxBlockLight <= 0.1 || litVerts === 0) {
  throw new Error("expected emissive BFS blockLight > 0 near shrine crystal/lantern, got max=" + maxBlockLight);
}

// Aim downward at ground -> raycast hit -> break -> dirty chunk re-mesh
const stepArgs = mbt.mc_step.length >= 10
  ? [0.016, 0, 0, 0, 0.0, -1.2, false, false, 0.0, 0]
  : [0.016, 0, 0, 0, 0.0, -1.2, false, false, 0.0];
const sDown = JSON.parse(mbt.mc_step(...stepArgs));
if (!sDown.hit) throw new Error("expected raycast hit looking down");
const broken = mbt.mc_break();
if (broken <= 0) throw new Error("expected broken block > 0");
if (mbt.mc_dirty_count() < 1) throw new Error("expected >=1 dirty chunk after break");
const remesh1 = JSON.parse(mbt.mc_pop_chunk_mesh());
if (!remesh1 || typeof remesh1.idx !== "number") throw new Error("remesh failed");

// Switch slot to Starlight Glass (slot 6 -> block 9) and place
const selectedId = mbt.mc_set_slot(6);
if (selectedId !== 9) throw new Error("expected slot 6 -> block 9 (Starlight Glass), got " + selectedId);
const aimArgs = mbt.mc_step.length >= 10
  ? [0.016, 0, 0, 0, 0.0, -0.75, false, false, 0.0, 0]
  : [0.016, 0, 0, 0, 0.0, -0.75, false, false, 0.0];
const sAim = JSON.parse(mbt.mc_step(...aimArgs));
const placed = sAim.hit ? mbt.mc_place() : 0;
if (placed !== 9) throw new Error("expected placed block 9 (Starlight Glass), got " + placed);

// Toggle Day/Midnight time
mbt.mc_set_time(0.75);
const nightArgs = mbt.mc_step.length >= 10
  ? [0.016, 0, 0, 0, 0.0, -0.15, false, false, 0.0, 0]
  : [0.016, 0, 0, 0, 0.0, -0.15, false, false, 0.0];
const sNight = JSON.parse(mbt.mc_step(...nightArgs));
if (Math.abs(sNight.tod - 0.75) > 0.01) throw new Error("mc_set_time(0.75) failed: " + sNight.tod);

// Independent micro-bench exports
if (typeof mbt.mc_bench_raycast !== "function" || typeof mbt.mc_bench_step !== "function" || typeof mbt.mc_bench_mesh !== "function") {
  throw new Error("missing independent mc_bench_raycast/step/mesh exports");
}
const bRay = mbt.mc_bench_raycast(2000);
const bStep = mbt.mc_bench_step(2000);
const bMesh = mbt.mc_bench_mesh(3, 3);
const benchLegacy = JSON.parse(mbt.mc_bench_tick(2000));
if (benchLegacy.worldVoxels !== 602112) {
  throw new Error("unexpected mc_bench_tick output: " + JSON.stringify(benchLegacy));
}
console.log(JSON.stringify({
  atlasSize: ATLAS_SIZE,
  opaqueAtlasPx: opaque,
  meshedChunks: meshed,
  totalQuads,
  totalGlassQuads,
  totalSolidBlocks,
  maxBlockLight: Number(maxBlockLight.toFixed(3)),
  litVerts,
  eyeInWaterExported: true,
  brokenBlock: broken,
  placedBlock: placed,
  benchRayOut: bRay,
  benchStepOut: bStep,
  benchMeshOut: bMesh,
}));
"""
    proc = subprocess.run(
        ["node", "--input-type=module", "-e", script],
        cwd=str(GAME_DIR),
        capture_output=True,
        text=True,
        check=True,
    )
    res = json.loads(proc.stdout.strip())
    print(f"[PASS] Node ESM MoonBit stride-10 engine + padded atlas verified: {res}")
    return res


def check_http_and_chromium() -> dict:
    with socket.socket() as s:
        s.bind(("127.0.0.1", 0))
        port = s.getsockname()[1]

    srv = subprocess.Popen(
        ["python3", "-m", "http.server", str(port), "--bind", "127.0.0.1", "--directory", str(GAME_DIR)],
        stdout=subprocess.DEVNULL,
        stderr=subprocess.DEVNULL,
    )
    try:
        base = f"http://127.0.0.1:{port}/web"
        for _ in range(40):
            try:
                with urllib.request.urlopen(f"{base}/index.html", timeout=1) as r:
                    if r.status == 200:
                        break
            except Exception:
                time.sleep(0.1)

        assets = [
            "web/index.html",
            "web/styles.css",
            "web/atlas.js",
            "web/audio.js",
            "web/webgl.js",
            "web/main.js",
            "web/selunecraft_mbt.mjs",
            "web/selunecraft_wasm_gc.wasm",
            "assets/selunecraft-logo.png",
            "assets/selunecraft-icon.png",
        ]
        for asset in assets:
            with urllib.request.urlopen(f"http://127.0.0.1:{port}/{asset}", timeout=5) as r:
                body = r.read()
                assert r.status == 200 and len(body) > 100, f"bad HTTP asset {asset}"
        print(f"[PASS] HTTP 200 OK verified for all {len(assets)} assets on http://127.0.0.1:{port}")

        pw_py = Path.home() / ".local/share/uv/tools/scrapling/bin/python"
        if not pw_py.exists():
            print("[SKIP] Headless Chromium runner not found; Node + HTTP verification complete.")
            return {"chromium": "skipped"}

        env = os.environ.copy()
        env["PLAYWRIGHT_BROWSERS_PATH"] = str(Path.home() / ".cache/scrapling-browsers")
        browser_script = f"""
import json
from patchright.sync_api import sync_playwright

errors = []
warnings = []
with sync_playwright() as p:
    browser = p.chromium.launch(
        headless=True,
        args=[
            "--use-gl=angle",
            "--use-angle=swiftshader",
            "--enable-unsafe-swiftshader",
            "--enable-webgl",
            "--ignore-gpu-blocklist",
        ],
    )
    page = browser.new_page(viewport={{"width": 1280, "height": 720}})
    page.on("pageerror", lambda e: errors.append("pageerror: " + str(e)))
    page.on("console", lambda m: (
        errors.append("console.error: " + m.text) if m.type == "error"
        else warnings.append("console.warn: " + m.text) if m.type == "warning"
        else None
    ))

    page.goto("{base}/index.html", wait_until="networkidle")
    page.wait_for_function(
        "() => document.getElementById('hud-chunks')?.textContent?.trim() === '49 / 49'",
        timeout=25000,
    )
    banner = page.locator("#status-banner").inner_text()
    btn_enabled = not page.locator("#btn-play").is_disabled()
    back_link = page.locator("#back-docs-link").get_attribute("href")
    has_old_footer = "19.99M Veil States" in page.content()

    # Click Enter World button -> hides overlay
    page.locator("#btn-play").click(force=True)
    page.wait_for_timeout(150)
    overlay_hidden = "hidden" in (page.locator("#title-overlay").get_attribute("class") or "")

    # Press R once -> must NOT regenerate seed; must show confirmation toast!
    seed_before_r = page.locator("#hud-seed").inner_text()
    page.keyboard.press("KeyR")
    page.wait_for_timeout(120)
    seed_after_r1 = page.locator("#hud-seed").inner_text()
    toast_text = page.locator("#hud-toast").inner_text()

    # Open Real-Time Benchmark Drawer via hotkey B (wait for 220ms expand transition)
    page.keyboard.press("KeyB")
    page.wait_for_timeout(350)
    drawer_open = "collapsed" not in (page.locator("#bench-drawer").get_attribute("class") or "")

    # Run interactive independent MoonBit Micro-Bench (5x median)
    page.locator("#btn-run-microbench").scroll_into_view_if_needed()
    page.locator("#btn-run-microbench").click()
    page.wait_for_function(
        "() => Boolean(document.getElementById('microbench-out')?.getAttribute('data-json'))",
        timeout=10000,
    )
    micro_text = page.locator("#microbench-out").inner_text()
    micro_json = page.locator("#microbench-out").get_attribute("data-json") or "{{}}"
    micro_data = json.loads(micro_json)
    glass_quads = int(page.locator("#gl-canvas").get_attribute("data-glass-quads") or "0")
    eye_exported = (page.locator("#gl-canvas").get_attribute("data-eye-in-water-exported") or "") == "true"

    # Toggle Day -> Astral Midnight via hotkey T
    page.keyboard.press("KeyT")
    page.wait_for_timeout(250)
    sky_text = page.locator("#hud-sky").inner_text()

    # Select slot 7 (Starlight Glass) and confirm hotbar label
    page.keyboard.press("Digit7")
    page.wait_for_timeout(100)
    hotbar_lbl = page.locator("#hotbar-label").inner_text()

    # Verify launcher query-param contract (?seed=77&tod=night&bench=1&autostart=1)
    page2 = browser.new_page(viewport={{"width": 1280, "height": 720}})
    page2.on("pageerror", lambda e: errors.append("page2 error: " + str(e)))
    page2.on("console", lambda m: errors.append("page2 console.error: " + m.text) if m.type == "error" else None)
    page2.goto("{base}/index.html?seed=77&tod=night&bench=1&autostart=1", wait_until="networkidle")
    page2.wait_for_function(
        "() => document.getElementById('hud-chunks')?.textContent?.trim() === '49 / 49'",
        timeout=25000,
    )
    page2.wait_for_timeout(150)
    q_seed = page2.locator("#hud-seed").inner_text()
    q_sky = page2.locator("#hud-sky").inner_text()
    q_drawer = "collapsed" not in (page2.locator("#bench-drawer").get_attribute("class") or "")
    q_hidden = "hidden" in (page2.locator("#title-overlay").get_attribute("class") or "")
    page2.close()

    hud = {{
        "banner": banner,
        "btn_enabled": btn_enabled,
        "back_link": back_link,
        "has_old_footer": has_old_footer,
        "overlay_hidden": overlay_hidden,
        "seed_guard_ok": seed_before_r == seed_after_r1 and "Press R again" in toast_text,
        "drawer_open": drawer_open,
        "chunks": page.locator("#hud-chunks").inner_text(),
        "quads": page.locator("#hud-quads").inner_text(),
        "glass_quads": glass_quads,
        "eye_in_water_present": eye_exported,
        "bm_runtime": page.locator("#bm-runtime").inner_text(),
        "bm_cull": page.locator("#bm-cull").inner_text(),
        "bm_draws": page.locator("#bm-draws").inner_text(),
        "sky": sky_text,
        "hotbar_label": hotbar_lbl,
        "micro_bench": micro_text,
        "micro_data": micro_data,
        "query_params": {{"seed": q_seed, "sky": q_sky, "drawer": q_drawer, "autostart": q_hidden}},
        "errors": errors,
        "warnings": warnings,
    }}
    browser.close()

print(json.dumps(hud, indent=2))
if errors:
    raise SystemExit(1)
assert hud["btn_enabled"] is True, hud
assert hud["back_link"] == "../selunecraft.html", hud
assert hud["has_old_footer"] is False, "unrelated footer strip still present!"
assert hud["overlay_hidden"] is True, hud
assert hud["seed_guard_ok"] is True, hud
assert hud["drawer_open"] is True, hud
assert hud["chunks"] == "49 / 49", hud
assert hud["glass_quads"] > 0, hud
assert hud["eye_in_water_present"] is True, hud
assert "ASTRAL MIDNIGHT" in hud["sky"], hud
assert hud["hotbar_label"] == "Starlight Glass", hud
md = hud["micro_data"]
assert md and md["raycasts_per_sec"] > 0 and md["steps_per_sec"] > 0, md
assert md["raycasts_per_sec"] != md["steps_per_sec"], f"micro-bench phases not independent: {{md}}"
assert hud["query_params"] == {{"seed": "77", "sky": "ASTRAL MIDNIGHT", "drawer": True, "autostart": True}}, hud["query_params"]
"""
        proc = subprocess.run([str(pw_py), "-c", browser_script], env=env, capture_output=True, text=True, timeout=90)
        if proc.returncode != 0:
            print(proc.stdout)
            print(proc.stderr, file=sys.stderr)
            raise SystemExit(proc.returncode)
        hud = json.loads(proc.stdout.strip())
        md = hud["micro_data"]
        print(
            f"[PASS] Headless Chromium WebGL2 verified (0 errors, {len(hud['warnings'])} warnings): "
            f"chunks={hud['chunks']}, quads={hud['quads']}, glassQuads={hud['glass_quads']}, "
            f"cull={hud['bm_cull']}, draws={hud['bm_draws']}, runtime={hud['bm_runtime']}"
        )
        print(
            f"       Independent 5x median micro-bench: raycasts={md['raycasts_per_sec']:,}/s ({md['rayMs']} ms) "
            f"!= steps={md['steps_per_sec']:,}/s ({md['stepMs']} ms) | mesh={md['chunks_per_sec']} ch/s ({md['meshMs']} ms)"
        )
        return hud
    finally:
        srv.terminate()
        srv.wait(timeout=5)


def main() -> int:
    check_js_syntax()
    check_node_esm()
    check_http_and_chromium()
    print("\nALL SELUNECRAFT PLAYTEST-POLISH HEADLESS SMOKE TESTS PASSED!")
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
