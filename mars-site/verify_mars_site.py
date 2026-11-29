#!/usr/bin/env python3
"""
Headless Chromium + WebGL Verification Gate for the MARS 1.0 Website (`mars-site/`).

Implements all Section 11 checks from `DESIGN-DIRECTION.md` plus Opus Audit fixes
(P1-17 U2/U3, P1-18 D1, U4, U5, U6, D2):
  - Portable Playwright/Patchright discovery (`MARS_VERIFY_PYTHON` -> `sys.executable`
    -> optional local fallback; honors `PLAYWRIGHT_BROWSERS_PATH` from environment).
  - Serves `mars-site/` on an ephemeral localhost port.
  - Verifies JS syntax (`node --check`) across all 3 ES modules.
  - Registers `request`, `response` (>=400), `requestfailed`, `websocket`, `console`,
    and `pageerror` monitors on EVERY browser context and deduplicates findings.
  - Prefers hardware/default ANGLE WebGL with automatic SwiftShader fallback.
  - Verifies fresh page loads at desktop (1280x800), tablet (768x1024), and mobile (375x812)
    with zero horizontal overflow (`scrollWidth <= clientWidth + 1`).
  - Captures clean Midnight (`01-hero-midnight.png`) and Vellum (`02-hero-vellum.png`)
    screenshots BEFORE running the stale-source step (D2), verifies non-blank WebGL canvas
    pixel variance & clear-color luminance shift, and verifies reload theme persistence +
    `aria-label` toggle.
  - Deep control assertions (U4, U5):
      * Full 6-stat summary parity on both `token_escrow` and `selune_commit_queue`
        plus `ArrowDown`/`ArrowUp` keyboard navigation on `#dataset-switch`
      * Scope filter (`1`, `2`, `3`, `all`) checking active & inactive `aria-pressed`,
        `#node-list` `[data-in-scope]`, and `button.level-select`
      * Bidirectional node selection: UI -> Inspector (including separate `#insp-proof`
        vs `#insp-detail`), real 3D canvas empty-click clear + raycast hover == clicked
        inspector ID, and `Escape` from `#node-list` clearing hidden inspector fields
      * Real WebCrypto SHA-256 stale-source simulator independently verified against
        Python `hashlib.sha256` on BOTH `token_escrow` (`ESC-001` / `Conservation`) AND
        `selune_commit_queue` (`SEL-005` / `QueueImplementation`), plus screen-reader
        `.visually-hidden` stale state text
      * Grammar tabs (all 6 tabs + `Home`/`ArrowRight` keyboard nav)
      * Copy button: real clipboard success + `#announcer` text, `execCommand` success
        fallback (with focus restore & zero leftover `<textarea>`), and clipboard-denied
        `"Copy failed"` fallback + `#announcer` text
      * Graceful WebGL-unavailable fallback (preserving no-WebGL status text)
  - Writes `_verify/{01-hero-midnight.png,02-hero-vellum.png,03-stale-source.png,04-mobile.png,report.json}`.
"""

from __future__ import annotations

import json
import os
import socket
import struct
import subprocess
import sys
import time
import urllib.request
import zlib
from pathlib import Path

MARS_SITE_DIR = Path(__file__).resolve().parent
VERIFY_DIR = MARS_SITE_DIR / "_verify"

EXPECTED_HERO_TITLE = "Trace Requirements to Machine-Checked Proofs with MARS 1.0"
EXPECTED_ESC001_DIGEST = (
    "sha256-ears-utf8-v1:a51aa484d29771291ffc32d175fc77ee086401e95f761b2f2b5fe2c608f02053"
)
EXPECTED_SEL005_DIGEST = (
    "sha256-ears-utf8-v1:4de0acdf21343b3880428661d06943a6f094c6a54367ae5fa2ece910fdf6ccc7"
)


def free_port() -> int:
    with socket.socket(socket.AF_INET, socket.SOCK_STREAM) as s:
        s.bind(("127.0.0.1", 0))
        return int(s.getsockname()[1])


def python_has_browser_api(py_exe: str, env: dict[str, str]) -> str | None:
    """Return 'playwright' or 'patchright' if importable AND its Chromium binary exists."""
    probe = (
        "from pathlib import Path\n"
        "for name in ('playwright', 'patchright'):\n"
        "  try:\n"
        "    mod = __import__(f'{name}.sync_api', fromlist=['sync_playwright'])\n"
        "    with mod.sync_playwright() as p:\n"
        "      exe = p.chromium.executable_path\n"
        "      if exe and Path(exe).exists():\n"
        "        print(name)\n"
        "        raise SystemExit(0)\n"
        "  except Exception:\n"
        "    pass\n"
        "raise SystemExit(1)\n"
    )
    try:
        res = subprocess.run([py_exe, "-c", probe], env=env, capture_output=True, text=True, timeout=15)
        if res.returncode == 0:
            return res.stdout.strip()
    except (OSError, subprocess.SubprocessError):
        return None
    return None


def discover_browser_python() -> tuple[str, str, dict[str, str]]:
    """
    P1-18 (D1): Portable Playwright/Patchright interpreter discovery.
    Order:
      1. MARS_VERIFY_PYTHON env override
      2. sys.executable (playwright or patchright with installed Chromium)
      3. Optional local fallback (~/.local/share/uv/tools/scrapling/bin/python)
    """
    base_env = os.environ.copy()
    candidates: list[tuple[str, bool]] = []

    override = base_env.get("MARS_VERIFY_PYTHON")
    if override:
        candidates.append((override, False))
    candidates.append((sys.executable, False))

    scrapling_py = Path.home() / ".local/share/uv/tools/scrapling/bin/python"
    if scrapling_py.exists():
        candidates.append((str(scrapling_py), True))

    tried: list[str] = []
    for py_exe, is_scrapling in candidates:
        if not Path(py_exe).exists():
            tried.append(f"{py_exe} (not found)")
            continue
        cand_env = base_env.copy()
        if is_scrapling and not cand_env.get("PLAYWRIGHT_BROWSERS_PATH"):
            fallback_browsers = Path.home() / ".cache/scrapling-browsers"
            if fallback_browsers.exists():
                cand_env["PLAYWRIGHT_BROWSERS_PATH"] = str(fallback_browsers)
        api = python_has_browser_api(py_exe, cand_env)
        if api:
            return py_exe, api, cand_env
        tried.append(f"{py_exe} (missing playwright/patchright or Chromium binary)")

    raise RuntimeError(
        "Missing required Python browser automation package or Chromium binary: install `playwright` "
        "(e.g. `pip install playwright && playwright install chromium`) or `patchright`, "
        "or set `MARS_VERIFY_PYTHON` / `PLAYWRIGHT_BROWSERS_PATH`. "
        f"Checked: {', '.join(tried)}"
    )


def check_js_syntax() -> list[str]:
    checked = []
    for rel in ("data/mars-data.js", "js/mars-scene.js", "js/mars-ui.js"):
        p = MARS_SITE_DIR / rel
        if not p.exists():
            raise FileNotFoundError(f"Missing required JS module: {p}")
        subprocess.run(["node", "--check", str(p)], check=True)
        checked.append(rel)
    print(f"[PASS] JS syntax verified via node --check ({len(checked)} modules)")
    return checked


def check_http_assets(base: str) -> list[str]:
    required = [
        "index.html",
        "css/tokens.css",
        "css/mars-site.css",
        "data/mars-data.js",
        "js/mars-scene.js",
        "js/mars-ui.js",
        "vendor/three.module.min.js",
        "vendor/fonts/cinzel-latin-500-normal.woff2",
        "vendor/fonts/cinzel-latin-600-normal.woff2",
        "vendor/fonts/inter-latin-400-normal.woff2",
        "vendor/fonts/inter-latin-500-normal.woff2",
        "vendor/fonts/inter-latin-600-normal.woff2",
        "vendor/fonts/jetbrains-mono-latin-400-normal.woff2",
        "vendor/fonts/jetbrains-mono-latin-500-normal.woff2",
    ]
    for rel in required:
        with urllib.request.urlopen(f"{base}/{rel}", timeout=10) as resp:
            if resp.status != 200:
                raise AssertionError(f"{rel} returned HTTP {resp.status}")
            body = resp.read()
            if not body:
                raise AssertionError(f"{rel} returned empty body")
    print(f"[PASS] HTTP 200 OK verified for all {len(required)} local assets")
    return required


def decode_png_rgb(png_bytes: bytes) -> tuple[int, int, list[tuple[int, int, int]]]:
    """Minimal stdlib PNG decoder (8-bit RGB/RGBA) for canvas pixel & clear-color verification."""
    if png_bytes[:8] != b"\x89PNG\r\n\x1a\n":
        raise ValueError("Not a PNG image")
    pos = 8
    width = height = bit_depth = color_type = 0
    idat_chunks: list[bytes] = []
    while pos + 8 <= len(png_bytes):
        length, ctype = struct.unpack(">I4s", png_bytes[pos : pos + 8])
        chunk = png_bytes[pos + 8 : pos + 8 + length]
        pos += 12 + length
        if ctype == b"IHDR":
            width, height, bit_depth, color_type, comp, filt, interlace = struct.unpack(
                ">IIBBBBB", chunk
            )
            if bit_depth != 8 or color_type not in (2, 6) or interlace != 0:
                raise ValueError(
                    f"Unsupported PNG format bit_depth={bit_depth} color_type={color_type} interlace={interlace}"
                )
        elif ctype == b"IDAT":
            idat_chunks.append(chunk)
        elif ctype == b"IEND":
            break

    bpp = 3 if color_type == 2 else 4
    stride = width * bpp
    raw = zlib.decompress(b"".join(idat_chunks))

    def paeth(a: int, b: int, c: int) -> int:
        p = a + b - c
        pa, pb, pc = abs(p - a), abs(p - b), abs(p - c)
        if pa <= pb and pa <= pc:
            return a
        return b if pb <= pc else c

    pixels: list[tuple[int, int, int]] = []
    prev = bytearray(stride)
    idx = 0
    for _ in range(height):
        ftype = raw[idx]
        idx += 1
        row = bytearray(raw[idx : idx + stride])
        idx += stride
        if ftype == 1:
            for i in range(bpp, stride):
                row[i] = (row[i] + row[i - bpp]) & 0xFF
        elif ftype == 2:
            for i in range(stride):
                row[i] = (row[i] + prev[i]) & 0xFF
        elif ftype == 3:
            for i in range(stride):
                left = row[i - bpp] if i >= bpp else 0
                row[i] = (row[i] + ((left + prev[i]) >> 1)) & 0xFF
        elif ftype == 4:
            for i in range(stride):
                left = row[i - bpp] if i >= bpp else 0
                up = prev[i]
                ul = prev[i - bpp] if i >= bpp else 0
                row[i] = (row[i] + paeth(left, up, ul)) & 0xFF
        elif ftype != 0:
            raise ValueError(f"Unsupported PNG filter type {ftype}")

        for x in range(0, stride, bpp):
            pixels.append((row[x], row[x + 1], row[x + 2]))
        prev = row

    return width, height, pixels


def analyze_canvas_png(png_path: Path) -> dict:
    w, h, pixels = decode_png_rgb(png_path.read_bytes())
    sample = pixels[::4] if len(pixels) > 4000 else pixels
    n = max(1, len(sample))
    lums = [0.2126 * r + 0.7152 * g + 0.0722 * b for (r, g, b) in sample]
    mean_lum = sum(lums) / n
    var_lum = sum((v - mean_lum) ** 2 for v in lums) / n
    std_lum = var_lum**0.5
    distinct = len({(r >> 3, g >> 3, b >> 3) for (r, g, b) in sample})

    corner = []
    for cy in range(min(6, h)):
        for cx in range(min(6, w)):
            corner.append(pixels[cy * w + cx])
    cn = max(1, len(corner))
    corner_rgb = (
        round(sum(p[0] for p in corner) / cn, 1),
        round(sum(p[1] for p in corner) / cn, 1),
        round(sum(p[2] for p in corner) / cn, 1),
    )
    corner_lum = round(
        (0.2126 * corner_rgb[0] + 0.7152 * corner_rgb[1] + 0.0722 * corner_rgb[2]) / 255.0,
        4,
    )
    return {
        "width": w,
        "height": h,
        "mean_lum": round(mean_lum, 2),
        "std_lum": round(std_lum, 2),
        "distinct_quantized_colors": distinct,
        "corner_rgb": list(corner_rgb),
        "corner_lum_norm": corner_lum,
    }


def run_chromium_gate(base: str, host_port: str) -> dict:
    py_exe, api_name, env = discover_browser_python()
    VERIFY_DIR.mkdir(parents=True, exist_ok=True)

    driver = f"""
import hashlib
import json
import urllib.parse
from pathlib import Path

driver_api = {api_name!r}
if driver_api == "playwright":
    from playwright.sync_api import sync_playwright
else:
    from patchright.sync_api import sync_playwright

base = {base!r}
allowed_netloc = {host_port!r}
verify_dir = Path({str(VERIFY_DIR)!r})
expected_title = {EXPECTED_HERO_TITLE!r}
expected_esc001 = {EXPECTED_ESC001_DIGEST!r}
expected_sel005 = {EXPECTED_SEL005_DIGEST!r}

def py_mars_digest(statement: str) -> str:
    payload = b"drwatt:requirement-statement:v1\\x00" + statement.encode("utf-8")
    return "sha256-ears-utf8-v1:" + hashlib.sha256(payload).hexdigest()

def dedupe(seq):
    seen = set()
    out = []
    for item in seq:
        if item not in seen:
            seen.add(item)
            out.append(item)
    return out

report = {{
    "host": base,
    "driver_api": driver_api,
    "webgl_backend": None,
    "console_errors": [],
    "page_errors": [],
    "http_errors": [],
    "request_failures": [],
    "external_requests": [],
    "checks": {{}},
    "screenshots": {{}},
    "failures": [],
}}

def check_url_local(url: str, ctx_name: str):
    parsed = urllib.parse.urlparse(url)
    if parsed.scheme in ("data", "blob", "about"):
        return
    if parsed.netloc != allowed_netloc:
        report["external_requests"].append(f"[{{ctx_name}}] {{url}}")

def attach_monitors(ctx, page, ctx_name: str):
    ctx.on("request", lambda r: check_url_local(r.url, ctx_name))
    ctx.on("response", lambda r: report["http_errors"].append(f"[{{ctx_name}}] {{r.status}} {{r.url}}") if r.status >= 400 else None)
    ctx.on("requestfailed", lambda r: (
        check_url_local(r.url, ctx_name),
        report["request_failures"].append(f"[{{ctx_name}}] {{r.url}} ({{r.failure}})"),
    ))
    page.on("websocket", lambda ws: check_url_local(ws.url, ctx_name))
    page.on("console", lambda m: report["console_errors"].append(f"[{{ctx_name}}] {{m.text}}") if m.type == "error" else None)
    page.on("pageerror", lambda e: report["page_errors"].append(f"[{{ctx_name}}] {{e}}"))

def launch_webgl_browser(p):
    # U6: prefer hardware/default ANGLE WebGL; fall back to SwiftShader if unavailable
    gpu_args = [
        "--use-gl=angle",
        "--enable-webgl",
        "--ignore-gpu-blocklist",
    ]
    sw_args = [
        "--use-gl=angle",
        "--use-angle=swiftshader",
        "--enable-unsafe-swiftshader",
        "--enable-webgl",
        "--ignore-gpu-blocklist",
    ]
    for backend, args in (("gpu-angle", gpu_args), ("swiftshader", sw_args)):
        browser = p.chromium.launch(headless=True, args=args)
        probe_ctx = browser.new_context(viewport={{"width": 640, "height": 480}})
        probe_page = probe_ctx.new_page()
        has_gl = probe_page.evaluate('''() => {{
            try {{
                const c = document.createElement('canvas');
                const gl = c.getContext('webgl2') || c.getContext('webgl');
                if (!gl) return false;
                const dbg = gl.getExtension('WEBGL_debug_renderer_info');
                const rend = dbg ? gl.getParameter(dbg.UNMASKED_RENDERER_WEBGL) : gl.getParameter(gl.RENDERER);
                return Boolean(rend);
            }} catch {{
                return false;
            }}
        }}''')
        probe_ctx.close()
        if has_gl:
            return browser, backend
        browser.close()
    raise RuntimeError("Chromium failed to initialize WebGL on both GPU ANGLE and SwiftShader")

with sync_playwright() as p:
    browser, webgl_backend = launch_webgl_browser(p)
    report["webgl_backend"] = webgl_backend

    # ------------------------------------------------------------------
    # 1. Desktop 1280x800 Full Interactive & WebGL Audit
    # ------------------------------------------------------------------
    ctx = browser.new_context(viewport={{"width": 1280, "height": 800}})
    page = ctx.new_page()
    attach_monitors(ctx, page, "desktop-1280")

    page.goto(f"{{base}}/index.html", wait_until="networkidle")
    page.evaluate("() => document.fonts ? document.fonts.ready : Promise.resolve()")
    page.wait_for_timeout(500)

    hero_title = page.locator("#hero-title").inner_text().strip()
    report["checks"]["hero_title"] = hero_title
    if hero_title != expected_title:
        report["failures"].append(f"Hero title mismatch: got {{hero_title!r}}, expected {{expected_title!r}}")

    header_info = page.evaluate('''() => {{
        const h = document.getElementById('site-header');
        const cs = h ? getComputedStyle(h) : null;
        return {{
            exists: Boolean(h),
            position: cs ? cs.position : null,
            backdropFilter: cs ? cs.backdropFilter : null,
        }};
    }}''')
    report["checks"]["header"] = header_info
    if not header_info["exists"] or header_info["backdropFilter"] not in (None, "", "none"):
        report["failures"].append(f"Header invalid or uses backdrop-filter: {{header_info}}")

    loaded_fonts = page.evaluate('''() => {{
        if (!document.fonts) return [];
        return Array.from(new Set(Array.from(document.fonts).filter(f => f.status === 'loaded').map(f => f.family.replace(/['"]/g, ''))));
    }}''')
    report["checks"]["loaded_fonts"] = sorted(loaded_fonts)

    desktop_ov = page.evaluate("() => ({{scrollW: document.documentElement.scrollWidth, clientW: document.documentElement.clientWidth}})")
    report["checks"]["desktop_overflow"] = desktop_ov
    if desktop_ov["scrollW"] > desktop_ov["clientW"] + 1:
        report["failures"].append(f"Desktop 1280x800 horizontal overflow: {{desktop_ov}}")

    fb_hidden = page.evaluate("() => Boolean(document.getElementById('orrery-fallback')?.hidden)")
    canvas_visible = page.locator("#orrery-canvas").is_visible()
    report["checks"]["webgl_active"] = {{"canvas_visible": canvas_visible, "fallback_hidden": fb_hidden}}
    if not canvas_visible or not fb_hidden:
        report["failures"].append(f"WebGL canvas not active: canvas_visible={{canvas_visible}}, fallback_hidden={{fb_hidden}}")

    # Screenshot 01: Clean Hero Midnight + canvas crop
    midnight_shot = verify_dir / "01-hero-midnight.png"
    midnight_canvas = verify_dir / "_canvas-midnight.png"
    page.screenshot(path=str(midnight_shot), full_page=False)
    page.locator("#orrery-canvas").screenshot(path=str(midnight_canvas))
    report["screenshots"]["hero_midnight"] = str(midnight_shot)

    # ------------------------------------------------------------------
    # 2. D2: Theme Toggle + Clean Hero Vellum Screenshot + Persistence (BEFORE stale step!)
    # ------------------------------------------------------------------
    initial_label = page.locator("#theme-toggle").get_attribute("aria-label")
    page.locator("#theme-toggle").click()
    page.wait_for_timeout(450)
    vellum_attr = page.evaluate("() => document.documentElement.getAttribute('data-theme')")
    vellum_ls = page.evaluate("() => window.localStorage.getItem('mars-theme')")
    vellum_pressed = page.locator("#theme-toggle").get_attribute("aria-pressed")
    vellum_label = page.locator("#theme-toggle").get_attribute("aria-label")

    vellum_shot = verify_dir / "02-hero-vellum.png"
    vellum_canvas = verify_dir / "_canvas-vellum.png"
    page.screenshot(path=str(vellum_shot), full_page=False)
    page.locator("#orrery-canvas").screenshot(path=str(vellum_canvas))
    report["screenshots"]["hero_vellum"] = str(vellum_shot)

    # Reload to prove localStorage persistence before first paint
    page.reload(wait_until="networkidle")
    page.wait_for_timeout(350)
    persisted_attr = page.evaluate("() => document.documentElement.getAttribute('data-theme')")
    page.locator("#theme-toggle").click()
    page.wait_for_timeout(350)
    restored_attr = page.evaluate("() => document.documentElement.getAttribute('data-theme')")
    restored_label = page.locator("#theme-toggle").get_attribute("aria-label")

    report["checks"]["theme_toggle"] = {{
        "initial_label": initial_label,
        "vellum_attr": vellum_attr,
        "vellum_localStorage": vellum_ls,
        "vellum_aria_pressed": vellum_pressed,
        "vellum_label": vellum_label,
        "persisted_after_reload": persisted_attr,
        "restored_midnight": restored_attr,
        "restored_label": restored_label,
    }}
    if (
        initial_label != "Switch to Vellum"
        or vellum_attr != "vellum"
        or vellum_ls != "vellum"
        or vellum_pressed != "true"
        or vellum_label != "Switch to Midnight"
        or persisted_attr != "vellum"
        or restored_attr != "midnight"
        or restored_label != "Switch to Vellum"
    ):
        report["failures"].append(f"Theme toggle/persistence/label failed: {{report['checks']['theme_toggle']}}")

    # ------------------------------------------------------------------
    # 3. Dataset Switcher (Full 6-stat check + ArrowDown/ArrowUp radio nav)
    # ------------------------------------------------------------------
    def read_summary():
        return page.evaluate('''() => {{
            const out = {{}};
            for (const dd of document.querySelectorAll('#dataset-summary dd[data-stat]')) {{
                out[dd.dataset.stat] = dd.textContent.trim();
            }}
            out.node_count = document.querySelectorAll('#node-list button.node-item').length;
            return out;
        }}''')

    escrow_summary = read_summary()
    # Test keyboard ArrowDown on radiogroup (U9)
    page.locator('#dataset-switch button[data-dataset="token_escrow"]').focus()
    page.keyboard.press("ArrowDown")
    page.wait_for_timeout(350)
    queue_summary = read_summary()
    # Test keyboard ArrowUp back to token_escrow (U9)
    page.keyboard.press("ArrowUp")
    page.wait_for_timeout(350)
    escrow_restored = read_summary()
    report["checks"]["dataset_switch"] = {{
        "token_escrow": escrow_summary,
        "selune_commit_queue": queue_summary,
        "restored": escrow_restored,
    }}
    expected_escrow = {{
        "rows": "12",
        "edges": "16",
        "sources": "10 / 10",
        "model_proofs": "4",
        "impl_proofs": "1",
        "outstanding": "3 typed OWED",
        "node_count": 12,
    }}
    expected_queue = {{
        "rows": "10",
        "edges": "22",
        "sources": "1 / 18",
        "model_proofs": "7",
        "impl_proofs": "0",
        "outstanding": "1 open refinement",
        "node_count": 10,
    }}
    if escrow_summary != expected_escrow or queue_summary != expected_queue or escrow_restored != expected_escrow:
        report["failures"].append(f"Dataset switch full summary check failed: {{report['checks']['dataset_switch']}}")

    # ------------------------------------------------------------------
    # 4. Scope Filter & Level-Select Controls (active + inactive + in-scope nodes)
    # ------------------------------------------------------------------
    scope_results = {{}}
    for sc in ("1", "2", "3", "all"):
        btn = page.locator(f'#scope-filter button[data-scope="{{sc}}"]')
        btn.click()
        page.wait_for_timeout(120)
        scope_results[sc] = page.evaluate('''(active) => {{
            const btns = Array.from(document.querySelectorAll('#scope-filter button[data-scope]'));
            const pressed = btns.filter(b => b.getAttribute('aria-pressed') === 'true').map(b => b.dataset.scope);
            const unpressed = btns.filter(b => b.getAttribute('aria-pressed') === 'false').map(b => b.dataset.scope);
            const inScopeLevels = Array.from(new Set(
                Array.from(document.querySelectorAll('#node-list button.node-item[data-in-scope="true"]'))
                    .map(b => Number(b.dataset.level))
            )).sort();
            return {{pressed, unpressed, inScopeLevels}};
        }}''', sc)
    lvl_btn = page.locator('button.level-select[data-level="2"]').first
    if lvl_btn.count() > 0:
        lvl_btn.click()
        page.wait_for_timeout(150)
        scope_results["level_select_2"] = page.locator('#scope-filter button[data-scope="2"]').get_attribute("aria-pressed")
        page.locator('#scope-filter button[data-scope="all"]').click()
        page.wait_for_timeout(150)
    else:
        report["failures"].append("Missing button.level-select[data-level='2']")
    report["checks"]["scope_filter"] = scope_results
    for sc, exp_levels in (("1", [0, 1]), ("2", [0, 2]), ("3", [0, 3]), ("all", [0, 1, 2, 3])):
        r = scope_results[sc]
        if r["pressed"] != [sc] or len(r["unpressed"]) != 3 or r["inScopeLevels"] != exp_levels:
            report["failures"].append(f"Scope filter {{sc}} failed: {{r}}")
    if scope_results.get("level_select_2") != "true":
        report["failures"].append(f"level-select[data-level='2'] failed: {{scope_results.get('level_select_2')}}")

    # ------------------------------------------------------------------
    # 5. Bidirectional Node Selection (UI <-> 3D Canvas + Escape + F7/U12)
    # ------------------------------------------------------------------
    # First check a non-proof trust row (F7: #insp-proof must be "—", detail in #insp-detail)
    page.locator('#node-list button.node-item[data-node-id="LeanRuntime"]').click()
    page.wait_for_timeout(100)
    trust_sel = page.evaluate('''() => ({{
        id: document.getElementById('insp-id')?.textContent?.trim() || '',
        proof: document.getElementById('insp-proof')?.textContent?.trim() || '',
        detail: document.getElementById('insp-detail')?.textContent?.trim() || '',
    }})''')
    if trust_sel["id"] != "LeanRuntime" or trust_sel["proof"] != "—" or "77" not in trust_sel["detail"]:
        report["failures"].append(f"F7 trust row proof/detail separation failed: {{trust_sel}}")

    # Now select Conservation and check all fields + Escape from #node-list clearing fields (U8, U12)
    cons_btn = page.locator('#node-list button.node-item[data-node-id="Conservation"]')
    cons_btn.click()
    page.wait_for_timeout(150)
    ui_sel = page.evaluate('''() => ({{
        bodyVisible: !document.getElementById('insp-body').hidden,
        emptyHidden: document.getElementById('insp-empty').hidden,
        id: document.getElementById('insp-id')?.textContent?.trim() || '',
        state: document.getElementById('insp-state')?.textContent?.trim() || '',
        proof: document.getElementById('insp-proof')?.textContent?.trim() || '',
        covers: document.getElementById('insp-covers')?.textContent?.trim() || '',
        hash: document.getElementById('insp-hash')?.textContent?.trim() || '',
    }})''')
    report["checks"]["node_select_ui_to_inspector"] = {{**ui_sel, "trust_row": trust_sel}}
    if (
        not ui_sel["bodyVisible"]
        or not ui_sel["emptyHidden"]
        or ui_sel["id"] != "Conservation"
        or "discharged" not in ui_sel["state"]
        or "inv_conserved_holds" not in ui_sel["proof"]
        or "ESC-001" not in ui_sel["covers"]
        or not ui_sel["hash"]
    ):
        report["failures"].append(f"UI node selection -> inspector failed: {{ui_sel}}")

    # U8 & U12: press Escape while focused on #node-list -> clears inspector and empties hidden fields!
    cons_btn.focus()
    page.keyboard.press("Escape")
    page.wait_for_timeout(100)
    esc_cleared = page.evaluate('''() => ({{
        bodyHidden: Boolean(document.getElementById('insp-body')?.hidden),
        idCleared: (document.getElementById('insp-id')?.textContent || '') === '',
        hashCleared: (document.getElementById('insp-hash')?.textContent || '') === '',
    }})''')
    if not (esc_cleared["bodyHidden"] and esc_cleared["idCleared"] and esc_cleared["hashCleared"]):
        report["failures"].append(f"Escape from #node-list / U12 clear failed: {{esc_cleared}}")

    # Select Conservation again, then test empty-space canvas click clearing + real 3D body hover == click!
    cons_btn.click()
    page.wait_for_timeout(100)
    page.evaluate("() => window.scrollTo({{top: 0, behavior: 'instant'}})")
    page.wait_for_timeout(150)
    box = page.locator("#orrery-canvas").bounding_box()
    page.mouse.click(box["x"] + 8, box["y"] + 8)
    page.wait_for_timeout(120)
    cleared_after_empty = page.evaluate("() => Boolean(document.getElementById('insp-body')?.hidden)")

    hit_point = None
    hovered_node_id = None
    rows_n, cols_n = 15, 21
    for ry in range(1, rows_n):
        for rx in range(1, cols_n):
            px = box["x"] + box["width"] * (rx / cols_n)
            py = box["y"] + box["height"] * (ry / rows_n)
            page.mouse.move(px, py)
            hovered_node_id = page.evaluate(
                '''() => document.querySelector('#node-list button.node-item[data-hovered="true"]')?.dataset?.nodeId || null'''
            )
            if hovered_node_id:
                hit_point = (px, py)
                break
        if hit_point:
            break

    canvas_click_sel = None
    if hit_point:
        page.mouse.click(hit_point[0], hit_point[1])
        page.wait_for_timeout(150)
        canvas_click_sel = page.evaluate('''() => ({{
            bodyVisible: !document.getElementById('insp-body').hidden,
            id: document.getElementById('insp-id')?.textContent?.trim() || '',
        }})''')

    report["checks"]["node_select_canvas_to_inspector"] = {{
        "esc_cleared_from_node_list": esc_cleared,
        "cleared_on_empty_click": cleared_after_empty,
        "hovered_node_id": hovered_node_id,
        "hit_point": [round(hit_point[0], 1), round(hit_point[1], 1)] if hit_point else None,
        "selected": canvas_click_sel,
    }}
    if (
        not cleared_after_empty
        or not hit_point
        or not canvas_click_sel
        or not canvas_click_sel["bodyVisible"]
        or canvas_click_sel["id"] != hovered_node_id
    ):
        report["failures"].append(
            f"3D canvas click -> inspector exact match failed: {{report['checks']['node_select_canvas_to_inspector']}}"
        )

    # ------------------------------------------------------------------
    # 6. Live WebCrypto SHA-256 Stale-Source Simulator (BOTH token_escrow AND selune_commit_queue!)
    # ------------------------------------------------------------------
    sim_initial = page.evaluate('''() => ({{
        statement: document.getElementById('sim-statement')?.value || '',
        pinned: document.getElementById('sim-digest-pinned')?.textContent?.trim() || '',
        current: document.getElementById('sim-digest-current')?.textContent?.trim() || '',
        diagText: (document.querySelector('#sim-diagnostic code') || document.getElementById('sim-diagnostic'))?.textContent?.trim() || '',
        isError: document.getElementById('sim-diagnostic')?.classList.contains('is-error') || false,
    }})''')
    diag_init_json = json.loads(sim_initial["diagText"]) if sim_initial["diagText"] else {{}}

    page.locator("#btn-stale-sim").click()
    page.wait_for_timeout(500)
    sim_stale = page.evaluate('''() => ({{
        statement: document.getElementById('sim-statement')?.value || '',
        pinned: document.getElementById('sim-digest-pinned')?.textContent?.trim() || '',
        current: document.getElementById('sim-digest-current')?.textContent?.trim() || '',
        diagText: (document.querySelector('#sim-diagnostic code') || document.getElementById('sim-diagnostic'))?.textContent?.trim() || '',
        isError: document.getElementById('sim-diagnostic')?.classList.contains('is-error') || false,
        nodeStale: document.querySelector('#node-list button[data-node-id="Conservation"]')?.classList.contains('is-stale') || false,
        srStateText: document.querySelector('#node-list button[data-node-id="Conservation"] .visually-hidden')?.textContent?.trim() || '',
    }})''')
    diag_stale_json = json.loads(sim_stale["diagText"]) if sim_stale["diagText"] else {{}}
    expected_mutated_esc = py_mars_digest(sim_stale["statement"])

    # Screenshot 03: Stale-Source Active (wait for stale camera animation to settle)
    page.evaluate("() => window.scrollTo({{top: 0, behavior: 'instant'}})")
    page.wait_for_timeout(1000)
    stale_shot = verify_dir / "03-stale-source.png"
    page.screenshot(path=str(stale_shot), full_page=False)
    report["screenshots"]["stale_source"] = str(stale_shot)

    page.locator("#btn-stale-reset").click()
    page.wait_for_timeout(300)
    sim_reset = page.evaluate('''() => ({{
        current: document.getElementById('sim-digest-current')?.textContent?.trim() || '',
        isError: document.getElementById('sim-diagnostic')?.classList.contains('is-error') || false,
        nodeStale: document.querySelector('#node-list button[data-node-id="Conservation"]')?.classList.contains('is-stale') || false,
        resetBtnHidden: Boolean(document.getElementById('btn-stale-reset')?.hidden),
    }})''')

    # U5: ALSO test stale-source on selune_commit_queue (SEL-005 -> QueueImplementation, line 181, col 3)
    page.locator('#dataset-switch button[data-dataset="selune_commit_queue"]').click()
    page.wait_for_timeout(350)
    q_init_current = page.locator("#sim-digest-current").inner_text().strip()
    page.locator("#btn-stale-sim").click()
    page.wait_for_timeout(450)
    q_stale = page.evaluate('''() => ({{
        statement: document.getElementById('sim-statement')?.value || '',
        current: document.getElementById('sim-digest-current')?.textContent?.trim() || '',
        diagText: (document.querySelector('#sim-diagnostic code') || document.getElementById('sim-diagnostic'))?.textContent?.trim() || '',
        nodeStale: document.querySelector('#node-list button[data-node-id="QueueImplementation"]')?.classList.contains('is-stale') || false,
    }})''')
    q_stale_json = json.loads(q_stale["diagText"]) if q_stale["diagText"] else {{}}
    expected_mutated_sel = py_mars_digest(q_stale["statement"])
    page.locator("#btn-stale-reset").click()
    page.wait_for_timeout(200)
    page.locator('#dataset-switch button[data-dataset="token_escrow"]').click()
    page.wait_for_timeout(300)

    report["checks"]["stale_simulator"] = {{
        "initial_pinned": sim_initial["pinned"],
        "initial_current": sim_initial["current"],
        "initial_ok": diag_init_json.get("ok"),
        "stale_current": sim_stale["current"],
        "stale_matches_python_sha256": sim_stale["current"] == expected_mutated_esc,
        "stale_ok": diag_stale_json.get("ok"),
        "stale_code": (diag_stale_json.get("diagnostics") or [{{}}])[0].get("code"),
        "stale_block": (diag_stale_json.get("diagnostics") or [{{}}])[0].get("block"),
        "stale_line": (diag_stale_json.get("diagnostics") or [{{}}])[0].get("line"),
        "stale_sr_text": sim_stale["srStateText"],
        "reset_restored_digest": sim_reset["current"] == expected_esc001,
        "reset_cleared_error": not sim_reset["isError"] and not sim_reset["nodeStale"] and sim_reset["resetBtnHidden"],
        "queue_initial_digest_ok": q_init_current == expected_sel005,
        "queue_stale_matches_python_sha256": q_stale["current"] == expected_mutated_sel,
        "queue_stale_block": (q_stale_json.get("diagnostics") or [{{}}])[0].get("block"),
        "queue_stale_line": (q_stale_json.get("diagnostics") or [{{}}])[0].get("line"),
        "queue_stale_node_marked": q_stale["nodeStale"],
    }}
    if (
        sim_initial["pinned"] != expected_esc001
        or sim_initial["current"] != expected_esc001
        or diag_init_json.get("ok") is not True
        or sim_stale["current"] != expected_mutated_esc
        or sim_stale["current"] == expected_esc001
        or diag_stale_json.get("ok") is not False
        or (diag_stale_json.get("diagnostics") or [{{}}])[0].get("code") != "stale-source"
        or (diag_stale_json.get("diagnostics") or [{{}}])[0].get("block") != "Conservation"
        or not sim_stale["isError"]
        or not sim_stale["nodeStale"]
        or "stale" not in sim_stale["srStateText"]
        or sim_reset["current"] != expected_esc001
        or sim_reset["isError"]
        or sim_reset["nodeStale"]
        or not sim_reset["resetBtnHidden"]
        or q_init_current != expected_sel005
        or q_stale["current"] != expected_mutated_sel
        or (q_stale_json.get("diagnostics") or [{{}}])[0].get("block") != "QueueImplementation"
        or (q_stale_json.get("diagnostics") or [{{}}])[0].get("line") != 181
        or not q_stale["nodeStale"]
    ):
        report["failures"].append(f"Stale-source simulator check failed: {{report['checks']['stale_simulator']}}")

    # ------------------------------------------------------------------
    # 7. Grammar Tabs (6 tabs + Home / ArrowRight keyboard navigation)
    # ------------------------------------------------------------------
    tab_keys = ["module", "quint", "nonvacuity", "ears", "openspec", "trust"]
    tab_results = {{}}
    for key in tab_keys:
        tab = page.locator(f'#grammar-tabs button.grammar-tab[data-tab="{{key}}"]')
        tab.click()
        page.wait_for_timeout(60)
        tab_results[key] = page.evaluate('''(k) => ({{
            selected: document.querySelector('#grammar-tabs button.grammar-tab[data-tab="' + k + '"]')?.getAttribute('aria-selected'),
            visiblePanels: Array.from(document.querySelectorAll('.grammar-panel')).filter(p => !p.hidden).map(p => p.id),
        }})''', key)
    page.locator('#grammar-tabs button.grammar-tab[data-tab="trust"]').focus()
    page.keyboard.press("Home")
    page.wait_for_timeout(50)
    kb_home = page.evaluate('''() => document.querySelector('#grammar-tabs button.grammar-tab[aria-selected="true"]')?.dataset?.tab''')
    page.keyboard.press("ArrowRight")
    page.wait_for_timeout(50)
    kb_right = page.evaluate('''() => document.querySelector('#grammar-tabs button.grammar-tab[aria-selected="true"]')?.dataset?.tab''')
    report["checks"]["grammar_tabs"] = {{"clicks": tab_results, "kb_home": kb_home, "kb_right": kb_right}}
    for key in tab_keys:
        res = tab_results[key]
        if res["selected"] != "true" or res["visiblePanels"] != [f"panel-{{key}}"]:
            report["failures"].append(f"Grammar tab {{key}} failed: {{res}}")
    if kb_home != "module" or kb_right != "quint":
        report["failures"].append(f"Grammar tabs keyboard nav failed: home={{kb_home}}, right={{kb_right}}")

    # ------------------------------------------------------------------
    # 8. Copy Button Feedback (U4: real clipboard + announcer assertion)
    # ------------------------------------------------------------------
    first_copy = page.locator("button.copy-btn").first
    first_copy.scroll_into_view_if_needed()
    first_copy.click()
    page.wait_for_timeout(150)
    copy_ok = page.evaluate('''() => {{
        const btn = document.querySelector('button.copy-btn');
        return btn ? {{
            found: true,
            okText: btn.textContent.trim(),
            okClass: btn.classList.contains('is-copied'),
            announcer: document.getElementById('announcer')?.textContent?.trim() || '',
        }} : {{found: false}};
    }}''')
    report["checks"]["copy_feedback"] = copy_ok
    if (
        not copy_ok.get("found")
        or "Copied" not in copy_ok.get("okText", "")
        or not copy_ok.get("okClass")
        or copy_ok.get("announcer") != "Copied"
    ):
        report["failures"].append(f"Copy button success/announcer feedback failed: {{copy_ok}}")
    ctx.close()

    # ------------------------------------------------------------------
    # 9. U6: Fresh Tablet Load (768x1024) with Full Monitors
    # ------------------------------------------------------------------
    ctx_tab = browser.new_context(viewport={{"width": 768, "height": 1024}})
    page_tab = ctx_tab.new_page()
    attach_monitors(ctx_tab, page_tab, "tablet-768")
    page_tab.goto(f"{{base}}/index.html", wait_until="networkidle")
    page_tab.wait_for_timeout(350)
    tablet_ov = page_tab.evaluate("() => ({{scrollW: document.documentElement.scrollWidth, clientW: document.documentElement.clientWidth}})")
    report["checks"]["tablet_overflow"] = tablet_ov
    if tablet_ov["scrollW"] > tablet_ov["clientW"] + 1:
        report["failures"].append(f"Fresh 768x1024 tablet horizontal overflow: {{tablet_ov}}")
    ctx_tab.close()

    # ------------------------------------------------------------------
    # 10. U6: Fresh Mobile Load (375x812) with Full Monitors & Screenshot 04
    # ------------------------------------------------------------------
    ctx_mob = browser.new_context(viewport={{"width": 375, "height": 812}})
    page_mob = ctx_mob.new_page()
    attach_monitors(ctx_mob, page_mob, "mobile-375")
    page_mob.goto(f"{{base}}/index.html", wait_until="networkidle")
    page_mob.evaluate("() => document.fonts ? document.fonts.ready : Promise.resolve()")
    page_mob.wait_for_timeout(450)
    mobile_ov = page_mob.evaluate("() => ({{scrollW: document.documentElement.scrollWidth, clientW: document.documentElement.clientWidth}})")
    report["checks"]["mobile_overflow"] = mobile_ov
    if mobile_ov["scrollW"] > mobile_ov["clientW"] + 1:
        report["failures"].append(f"Fresh 375x812 mobile horizontal overflow: {{mobile_ov}}")

    mobile_shot = verify_dir / "04-mobile.png"
    page_mob.screenshot(path=str(mobile_shot), full_page=False)
    report["screenshots"]["mobile"] = str(mobile_shot)
    ctx_mob.close()

    # ------------------------------------------------------------------
    # 11. U4 & U10: execCommand Fallback Success Path (with focus restore & cleanup)
    # ------------------------------------------------------------------
    ctx_exec = browser.new_context(viewport={{"width": 1280, "height": 800}})
    ctx_exec.add_init_script('''
        Object.defineProperty(navigator, "clipboard", {{
            configurable: true,
            value: {{ writeText: () => Promise.reject(new Error("denied")) }},
        }});
        window.__execCopyCalls = 0;
        Document.prototype.execCommand = (cmd) => {{
            if (cmd === "copy") {{
                window.__execCopyCalls += 1;
                return true;
            }}
            return false;
        }};
    ''')
    page_exec = ctx_exec.new_page()
    attach_monitors(ctx_exec, page_exec, "execCommand-fallback")
    page_exec.goto(f"{{base}}/index.html", wait_until="networkidle")
    page_exec.wait_for_timeout(200)
    exec_btn = page_exec.locator("button.copy-btn").first
    exec_btn.scroll_into_view_if_needed()
    exec_btn.focus()
    exec_btn.click()
    page_exec.wait_for_timeout(150)
    exec_res = page_exec.evaluate('''() => {{
        const btn = document.querySelector('button.copy-btn');
        return {{
            okText: btn ? btn.textContent.trim() : '',
            okClass: btn ? btn.classList.contains('is-copied') : false,
            announcer: document.getElementById('announcer')?.textContent?.trim() || '',
            extraTextareas: document.querySelectorAll('textarea').length,
            focusRestored: document.activeElement === btn,
        }};
    }}''')
    report["checks"]["copy_exec_command_fallback"] = exec_res
    if (
        "Copied" not in exec_res["okText"]
        or not exec_res["okClass"]
        or exec_res["announcer"] != "Copied"
        or exec_res["extraTextareas"] != 1
        or not exec_res["focusRestored"]
    ):
        report["failures"].append(f"execCommand fallback check failed: {{exec_res}}")
    ctx_exec.close()

    # ------------------------------------------------------------------
    # 12. P1-17 (U3) & U4 & U11: WebGL-Unavailable + Clipboard-Denied Context with Full Monitors
    # ------------------------------------------------------------------
    ctx_fb = browser.new_context(viewport={{"width": 1280, "height": 800}})
    ctx_fb.add_init_script('''
        HTMLCanvasElement.prototype.getContext = () => null;
        Object.defineProperty(navigator, "clipboard", {{
            configurable: true,
            value: {{ writeText: () => Promise.reject(new Error("denied")) }},
        }});
        Document.prototype.execCommand = () => false;
    ''')
    page_fb = ctx_fb.new_page()
    attach_monitors(ctx_fb, page_fb, "webgl-fallback")
    page_fb.goto(f"{{base}}/index.html", wait_until="networkidle")
    page_fb.wait_for_timeout(200)
    fb_state = page_fb.evaluate('''() => ({{
        canvasHidden: Boolean(document.getElementById('orrery-canvas')?.hidden),
        fallbackVisible: !document.getElementById('orrery-fallback')?.hidden,
        statusText: document.getElementById('orrery-status')?.textContent?.trim() || '',
        nodeCount: document.querySelectorAll('#node-list button.node-item').length,
    }})''')
    page_fb.locator('#node-list button.node-item[data-node-id="Conservation"]').click()
    page_fb.wait_for_timeout(80)
    fb_state["inspectorWorks"] = page_fb.locator("#insp-id").inner_text().strip() == "Conservation"
    fb_copy = page_fb.locator("button.copy-btn").first
    fb_copy.scroll_into_view_if_needed()
    fb_copy.click()
    page_fb.wait_for_timeout(150)
    fb_copy_res = page_fb.evaluate('''() => {{
        const btn = document.querySelector('button.copy-btn');
        return {{
            failText: btn ? btn.textContent.trim() : '',
            failClass: btn ? btn.classList.contains('is-error') : false,
            announcer: document.getElementById('announcer')?.textContent?.trim() || '',
            extraTextareas: document.querySelectorAll('textarea').length,
        }};
    }}''')
    fb_state["copy_denied"] = fb_copy_res
    report["checks"]["webgl_fallback"] = fb_state
    if (
        not fb_state["canvasHidden"]
        or not fb_state["fallbackVisible"]
        or "WebGL unavailable" not in fb_state["statusText"]
        or fb_state["nodeCount"] != 12
        or not fb_state["inspectorWorks"]
        or "Copy failed" not in fb_copy_res["failText"]
        or not fb_copy_res["failClass"]
        or fb_copy_res["announcer"] != "Copy failed"
        or fb_copy_res["extraTextareas"] != 1
    ):
        report["failures"].append(f"WebGL/clipboard fallback check failed: {{fb_state}}")
    ctx_fb.close()

    browser.close()

report["console_errors"] = dedupe(report["console_errors"])
report["page_errors"] = dedupe(report["page_errors"])
report["http_errors"] = dedupe(report["http_errors"])
report["request_failures"] = dedupe(report["request_failures"])
report["external_requests"] = dedupe(report["external_requests"])

if report["console_errors"]:
    report["failures"].append(f"Console errors: {{report['console_errors']}}")
if report["page_errors"]:
    report["failures"].append(f"Page errors: {{report['page_errors']}}")
if report["http_errors"]:
    report["failures"].append(f"HTTP >=400 errors: {{report['http_errors']}}")
if report["request_failures"]:
    report["failures"].append(f"Request failures: {{report['request_failures']}}")
if report["external_requests"]:
    report["failures"].append(f"External non-local requests detected: {{report['external_requests']}}")

print(json.dumps(report))
"""

    proc = subprocess.run(
        [py_exe, "-c", driver],
        env=env,
        capture_output=True,
        text=True,
        timeout=180,
    )
    if proc.returncode != 0:
        print(proc.stdout)
        print(proc.stderr, file=sys.stderr)
        raise SystemExit(proc.returncode)

    report = json.loads(proc.stdout)
    report["browser_python"] = py_exe
    report["browser_api"] = api_name

    midnight_canvas = VERIFY_DIR / "_canvas-midnight.png"
    vellum_canvas = VERIFY_DIR / "_canvas-vellum.png"
    if midnight_canvas.exists() and vellum_canvas.exists():
        mid_stats = analyze_canvas_png(midnight_canvas)
        vel_stats = analyze_canvas_png(vellum_canvas)
        lum_delta = round(vel_stats["corner_lum_norm"] - mid_stats["corner_lum_norm"], 4)
        report["checks"]["canvas_pixels"] = {
            "midnight": mid_stats,
            "vellum": vel_stats,
            "clear_color_lum_delta": lum_delta,
        }
        if mid_stats["std_lum"] < 6.0 or mid_stats["distinct_quantized_colors"] < 12:
            report["failures"].append(f"Midnight WebGL canvas appears blank: {mid_stats}")
        if vel_stats["std_lum"] < 6.0 or vel_stats["distinct_quantized_colors"] < 12:
            report["failures"].append(f"Vellum WebGL canvas appears blank: {vel_stats}")
        if lum_delta < 0.5:
            report["failures"].append(
                f"Scene clear color did not shift from dark Midnight to bright Vellum: delta={lum_delta} ({mid_stats['corner_rgb']} -> {vel_stats['corner_rgb']})"
            )
        midnight_canvas.unlink(missing_ok=True)
        vellum_canvas.unlink(missing_ok=True)
    else:
        report["failures"].append("Missing temporary canvas PNG captures for pixel variance audit")

    report_path = VERIFY_DIR / "report.json"
    report_path.write_text(json.dumps(report, indent=2) + "\n", encoding="utf-8")
    return report


def main() -> int:
    js_modules = check_js_syntax()
    port = free_port()
    host_port = f"127.0.0.1:{port}"
    base = f"http://{host_port}"
    srv = subprocess.Popen(
        [
            sys.executable,
            "-m",
            "http.server",
            str(port),
            "--bind",
            "127.0.0.1",
            "--directory",
            str(MARS_SITE_DIR),
        ],
        stdout=subprocess.DEVNULL,
        stderr=subprocess.DEVNULL,
    )
    try:
        time.sleep(0.35)
        http_assets = check_http_assets(base)
        report = run_chromium_gate(base, host_port)
        report["js_modules_checked"] = js_modules
        report["http_assets_checked"] = len(http_assets)
        (VERIFY_DIR / "report.json").write_text(json.dumps(report, indent=2) + "\n", encoding="utf-8")

        if report["failures"]:
            print("[FAIL] MARS 1.0 verification gate FAILED:", file=sys.stderr)
            for f in report["failures"]:
                print(f"  - {f}", file=sys.stderr)
            return 1

        cp = report["checks"]["canvas_pixels"]
        print(
            "[PASS] MARS 1.0 headless Chromium + WebGL verification gate PASSED!\n"
            f"       driver={report['browser_api']} backend={report['webgl_backend']} console=0 page=0 http=0 failed=0 external=0\n"
            f"       overflow: desktop={report['checks']['desktop_overflow']} tablet={report['checks']['tablet_overflow']} mobile={report['checks']['mobile_overflow']}\n"
            f"       canvas_midnight={cp['midnight']['std_lum']} std ({cp['midnight']['distinct_quantized_colors']} colors, corner={cp['midnight']['corner_rgb']})\n"
            f"       canvas_vellum={cp['vellum']['std_lum']} std ({cp['vellum']['distinct_quantized_colors']} colors, corner={cp['vellum']['corner_rgb']}, lum_delta={cp['clear_color_lum_delta']})\n"
            f"       stale_esc001_py_match={report['checks']['stale_simulator']['stale_matches_python_sha256']} "
            f"stale_sel005_py_match={report['checks']['stale_simulator']['queue_stale_matches_python_sha256']}\n"
            f"       report={VERIFY_DIR / 'report.json'}"
        )
        return 0
    finally:
        srv.terminate()
        srv.wait(timeout=5)


if __name__ == "__main__":
    raise SystemExit(main())
