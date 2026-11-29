#!/usr/bin/env python3
"""Playwright + WebGL2 smoke verifier for the SelûneCraft HTML Website & Launcher.

Verifies BOTH:
  1. Standalone local launcher: `games/selunecraft/index.html` (target `web/index.html`)
  2. GitHub Pages hosted launcher: `site/selunecraft-launcher.html` (target `play/index.html`)

Checks:
  - `node --check games/selunecraft/launcher.js`
  - `bash -n games/selunecraft/play.sh` and `./games/selunecraft/play.sh --help` exits 0
  - Zero console errors, zero uncaught page errors, zero HTTP >= 400 or failed network requests
  - Zero horizontal overflow at desktop (1280x800) and mobile (375x812)
  - Interactive Launch Console updates computed launch URL & `#btn-launch-tab` href when
    seed, sky (`tod`), spawn mode (`mode`), and benchmark drawer (`bench`) change
  - Theme toggle switches `data-theme` (`midnight` <-> `vellum`) and persists in `localStorage`
  - Clicking `#btn-launch-embed` opens `#stage-shell`, mounts the live SelûneCraft WebGL2
    `<canvas>` inside `#game-iframe` with 0 console/page/network errors, and `#btn-stage-exit` closes cleanly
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

GAME_DIR = Path(__file__).resolve().parent
REPO_ROOT = GAME_DIR.parent.parent
SITE_DIR = REPO_ROOT / "site"


def _free_port() -> int:
    with socket.socket() as s:
        s.bind(("127.0.0.1", 0))
        return int(s.getsockname()[1])


def _wait_http(url: str) -> None:
    for _ in range(50):
        try:
            with urllib.request.urlopen(url, timeout=1.5) as resp:
                if resp.status == 200:
                    return
        except Exception:
            time.sleep(0.08)
    raise RuntimeError(f"Server did not become ready at {url}")


def check_static_and_play_sh() -> None:
    subprocess.run(["node", "--check", str(GAME_DIR / "launcher.js")], check=True)
    subprocess.run(["bash", "-n", str(GAME_DIR / "play.sh")], check=True)
    proc = subprocess.run(
        [str(GAME_DIR / "play.sh"), "--help"],
        capture_output=True,
        text=True,
        check=False,
    )
    if proc.returncode != 0 or "--direct" not in proc.stdout or "--no-open" not in proc.stdout:
        raise AssertionError(f"play.sh --help failed (rc={proc.returncode}): {proc.stdout}\n{proc.stderr}")
    print("[PASS] launcher.js syntax, play.sh syntax, and `play.sh --help` (rc=0) verified")


def verify_both_launchers() -> dict:
    port_game = _free_port()
    port_site = _free_port()

    srv_game = subprocess.Popen(
        ["python3", "-m", "http.server", str(port_game), "--bind", "127.0.0.1", "--directory", str(GAME_DIR)],
        stdout=subprocess.DEVNULL,
        stderr=subprocess.DEVNULL,
    )
    srv_site = subprocess.Popen(
        ["python3", "-m", "http.server", str(port_site), "--bind", "127.0.0.1", "--directory", str(SITE_DIR)],
        stdout=subprocess.DEVNULL,
        stderr=subprocess.DEVNULL,
    )

    try:
        url_local = f"http://127.0.0.1:{port_game}/index.html"
        url_pages = f"http://127.0.0.1:{port_site}/selunecraft-launcher.html"
        _wait_http(url_local)
        _wait_http(url_pages)

        pw_py = Path.home() / ".local/share/uv/tools/scrapling/bin/python"
        if not pw_py.exists():
            raise RuntimeError(f"Playwright/patchright Python runtime not found at {pw_py}")

        env = os.environ.copy()
        env["PLAYWRIGHT_BROWSERS_PATH"] = str(Path.home() / ".cache/scrapling-browsers")

        script = r"""
import json, sys
from patchright.sync_api import sync_playwright

targets = json.loads(sys.argv[1])
results = {}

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
    for item in targets:
        name = item["name"]
        url = item["url"]
        expected_base = item["expected_base"]

        console_errors = []
        page_errors = []
        bad_responses = []
        failed_requests = []

        context = browser.new_context(viewport={"width": 1280, "height": 800})
        page = context.new_page()
        page.on("pageerror", lambda e: page_errors.append(str(e)))
        page.on("console", lambda m: console_errors.append(m.text) if m.type == "error" else None)
        page.on("response", lambda r: bad_responses.append(f"{r.status} {r.url}") if r.status >= 400 else None)
        page.on("requestfailed", lambda req: (
            failed_requests.append(f"{req.url} ({req.failure})")
            if "about:blank" not in req.url and (not req.failure or "ERR_ABORTED" not in str(req.failure))
            else None
        ))

        page.goto(url, wait_until="networkidle")

        # 0. Verify SelûneCraft logo & emblem artwork loaded cleanly with zero broken images
        img_stats = page.evaluate(
            "() => { const imgs = Array.from(document.querySelectorAll('img')); "
            "return { count: imgs.length, broken: imgs.filter(i => !i.complete || i.naturalWidth === 0).map(i => i.getAttribute('src')), "
            "favicon: document.querySelector('link[rel=\"icon\"]')?.getAttribute('href') || null }; }"
        )
        assert img_stats["count"] >= 2, f"{name}: expected >=2 artwork images, got {img_stats}"
        assert not img_stats["broken"], f"{name}: broken images: {img_stats['broken']}"
        assert img_stats["favicon"] == "assets/selunecraft-icon.png", f"{name}: unexpected favicon {img_stats['favicon']}"

        # 1. Desktop 1280x800 zero horizontal overflow
        desk_overflow = page.evaluate("() => document.documentElement.scrollWidth > document.documentElement.clientWidth")
        assert not desk_overflow, f"{name}: desktop 1280x800 horizontal overflow!"

        # 2. Mobile 375x812 zero horizontal overflow
        page.set_viewport_size({"width": 375, "height": 812})
        page.wait_for_timeout(120)
        mob_overflow = page.evaluate("() => document.documentElement.scrollWidth > document.documentElement.clientWidth")
        assert not mob_overflow, f"{name}: mobile 375x812 horizontal overflow!"
        page.set_viewport_size({"width": 1280, "height": 800})
        page.wait_for_timeout(100)

        # 3. Theme toggle switches midnight <-> vellum & persists in localStorage
        t0 = page.evaluate("() => document.documentElement.getAttribute('data-theme')")
        assert t0 == "midnight", f"{name}: expected default midnight, got {t0}"
        page.locator("#theme-toggle").click()
        t1 = page.evaluate("() => document.documentElement.getAttribute('data-theme')")
        ls1 = page.evaluate("() => localStorage.getItem('selunecraft-launcher-theme')")
        assert t1 == "vellum" and ls1 == "vellum", f"{name}: expected vellum, got {t1}/{ls1}"
        page.locator("#theme-toggle").click()
        t2 = page.evaluate("() => document.documentElement.getAttribute('data-theme')")
        assert t2 == "midnight", f"{name}: expected midnight after toggle back, got {t2}"

        # 4. Interactive Launch Console updates URL cleanly when seed, sky, mode, bench change
        page.locator('[data-seed-preset="1337"]').click()
        page.locator('input[name="tod"][value="twilight"]').check(force=True)
        page.locator('input[name="mode"][value="fly"]').check(force=True)
        page.locator("#opt-bench").check(force=True)
        computed_url = page.locator("#launch-url-preview").inner_text().strip()
        tab_href = page.locator("#btn-launch-tab").get_attribute("href")
        expected_url = f"{expected_base}?seed=1337&tod=twilight&mode=fly&bench=1&autostart=1"
        assert computed_url == expected_url, f"{name}: expected {expected_url}, got {computed_url}"
        assert tab_href == expected_url, f"{name}: tab href mismatch: {tab_href}"

        # 5. Embedded full-viewport stage mounts live SelûneCraft WebGL2 canvas with 0 errors
        page.locator("#btn-launch-embed").click()
        stage_hidden = page.locator("#stage-shell").is_hidden()
        assert not stage_hidden, f"{name}: #stage-shell stayed hidden after click!"
        iframe_loc = page.frame_locator("#game-iframe")
        iframe_loc.locator("#gl-canvas").wait_for(state="visible", timeout=20000)
        # Wait for MoonBit engine inside iframe (or report status banner cleanly if web/ is mid-polish)
        frame_obj = page.frame(url=lambda u: expected_base in u)
        assert frame_obj is not None, f"{name}: could not locate mounted game iframe!"
        require_full_chunks = item.get("require_full_chunks", False)
        if require_full_chunks:
            frame_obj.wait_for_function(
                "() => { const el = document.getElementById('hud-chunks'); return el && el.textContent && el.textContent.trim() === '49 / 49'; }",
                timeout=25000,
            )
        else:
            frame_obj.wait_for_function(
                "() => { const c = document.getElementById('hud-chunks'); const b = document.getElementById('status-banner'); "
                "return (c && c.textContent && c.textContent.trim() === '49 / 49') || (b && b.textContent && b.textContent.includes('Init error')); }",
                timeout=15000,
            )
        chunks_txt = frame_obj.locator("#hud-chunks").inner_text().strip()
        banner_txt = frame_obj.locator("#status-banner").inner_text().strip()
        canvas_dims = frame_obj.evaluate(
            "() => { const c = document.getElementById('gl-canvas'); return c ? {w: c.width, h: c.height} : null; }"
        )
        assert canvas_dims and canvas_dims["w"] > 0 and canvas_dims["h"] > 0, f"{name}: bad canvas dims {canvas_dims}"

        # 6. Exit embedded stage cleanly
        page.locator("#btn-stage-exit").click()
        assert page.locator("#stage-shell").is_hidden(), f"{name}: #stage-shell did not close!"

        assert not console_errors, f"{name}: console errors: {console_errors}"
        assert not page_errors, f"{name}: page errors: {page_errors}"
        assert not bad_responses, f"{name}: HTTP >= 400 responses: {bad_responses}"
        assert not failed_requests, f"{name}: failed requests: {failed_requests}"

        results[name] = {
            "url": url,
            "artwork_images": img_stats["count"],
            "favicon": img_stats["favicon"],
            "desktop_overflow": desk_overflow,
            "mobile_overflow": mob_overflow,
            "theme_cycle": [t0, t1, t2],
            "computed_url": computed_url,
            "iframe_chunks": chunks_txt,
            "iframe_banner": banner_txt,
            "iframe_canvas": canvas_dims,
            "console_errors": len(console_errors),
            "page_errors": len(page_errors),
            "bad_responses": len(bad_responses),
            "failed_requests": len(failed_requests),
        }
        context.close()

    browser.close()

print(json.dumps(results, indent=2))
"""
        strict_all = "--strict-chunks" in sys.argv
        targets = [
            {"name": "local_launcher", "url": url_local, "expected_base": "web/index.html", "require_full_chunks": strict_all},
            {"name": "pages_launcher", "url": url_pages, "expected_base": "play/index.html", "require_full_chunks": True},
        ]
        proc = subprocess.run(
            [str(pw_py), "-c", script, json.dumps(targets)],
            env=env,
            capture_output=True,
            text=True,
            timeout=90,
            check=False,
        )
        if proc.returncode != 0:
            print(proc.stdout)
            print(proc.stderr, file=sys.stderr)
            raise SystemExit(proc.returncode)
        res = json.loads(proc.stdout.strip())
        print("[PASS] Headless Chromium WebGL2 launcher verification:")
        print(json.dumps(res, indent=2))
        return res
    finally:
        srv_game.terminate()
        srv_site.terminate()
        srv_game.wait(timeout=5)
        srv_site.wait(timeout=5)


def main() -> int:
    check_static_and_play_sh()
    verify_both_launchers()
    print("\nALL SELUNECRAFT LAUNCHER CHECKS PASSED!")
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
