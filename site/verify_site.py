#!/usr/bin/env python3
"""
Headless Chromium Verification Suite for the Selûne Documentation Website (`site/`).

Verifies:
1. Local HTTP server serves all 6 doc pages (`index.html`, `tools.html`, `architecture.html`,
   `verification.html`, `mars.html`, `selunecraft.html`), CSS, JS, `data/catalog.js`, all 8 art PNGs,
   and `play/index.html` + SelûneCraft bundle with HTTP 200 OK.
2. All JS modules pass `node --check`.
3. Headless Chromium (`patchright` + SwiftShader WebGL2):
   - Zero console errors, zero uncaught page errors, zero HTTP >=400, zero broken `<img>` or links.
   - Zero horizontal overflow (`scrollWidth <= clientWidth + 1`) at BOTH desktop (`1280x800`)
     and mobile (`375x812`) viewports across all 6 doc pages.
   - Design system fidelity: opaque `.site-header` (no `backdrop-filter`), normalized `16x16`
     `1.5px`-stroke SVG icons, `#site-search` border contrast `>= 3.0:1` in Midnight & Vellum.
   - Unified search & accessibility: semantic `<ul aria-label="Search results">` (no `role="listbox"`),
     Escape closes dropdown and returns focus to `#site-search`, `"selunecraft"` matches in global
     search, `"git replay"` matches in BOTH global dropdown and `tools.html` catalog, clicking a
     hidden/filtered result on `tools.html` resets filter and reveals the destination row,
     count badge has `aria-live="polite"`, and 375px mobile `#search-results` never clips off left edge.
   - Mobile TOC (`<=1024px`) collapses after intro (`<details class="mobile-toc">`), dynamic
     `--selune-header-h` tracks header height, and reading-line scrollspy sets `aria-current="location"`
     with zero stale highlights.
   - Recoverable Copy buttons report `"Copied"` on success and `"Copy failed"` on clipboard/execCommand
     denial via live status announcer, while staying pinned as `<pre>`/`<code>` scrolls horizontally.
   - Playable `play/index.html` enables `Enter World` after init (49/49 chunks, 0 errors) and shows a
     clear `Back to SelûneCraft docs` recovery link (with `Enter World` disabled) when WebGL2 fails.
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

SITE_DIR = Path(__file__).resolve().parent
DOC_PAGES = [
    "index.html",
    "tools.html",
    "architecture.html",
    "verification.html",
    "mars.html",
    "selunecraft.html",
]


def free_port() -> int:
    with socket.socket(socket.AF_INET, socket.SOCK_STREAM) as s:
        s.bind(("127.0.0.1", 0))
        return int(s.getsockname()[1])


def check_js_syntax() -> None:
    for rel in (
        "js/site.js",
        "data/catalog.js",
        "play/atlas.js",
        "play/audio.js",
        "play/webgl.js",
        "play/main.js",
        "play/selunecraft_mbt.mjs",
    ):
        p = SITE_DIR / rel
        assert p.exists(), f"missing JS file: {p}"
        subprocess.run(["node", "--check", str(p)], check=True)
    print("[PASS] JS syntax verified via node --check (7 files)")


def check_http_assets(base: str) -> None:
    required = [
        *DOC_PAGES,
        "selunecraft-launcher.html",
        "css/site.css",
        "js/site.js",
        "data/catalog.js",
        "assets/01-selune-hero-emblem.png",
        "assets/02-selune-constellation-architecture.png",
        "assets/03-selune-lunar-cell-lifecycle.png",
        "assets/04-selune-design-system-sheet.png",
        "assets/five-pillars-01-five-pillars-intersection.png",
        "assets/five-pillars-02-change-lifecycle-architecture.png",
        "assets/five-pillars-03-assurance-and-identity-prism.png",
        "assets/five-pillars-04-trust-boundary-matrix.png",
        "assets/selunecraft-logo.png",
        "assets/selunecraft-icon.png",
        "play/index.html",
        "play/selunecraft_mbt.mjs",
    ]
    if (SITE_DIR / "mars-3d/index.html").exists():
        required.append("mars-3d/index.html")
    for rel in required:
        with urllib.request.urlopen(f"{base}/{rel}", timeout=10) as resp:
            assert resp.status == 200, f"{rel} returned {resp.status}"
            body = resp.read()
            assert len(body) > 0, f"{rel} is empty"
    print(f"[PASS] HTTP 200 OK verified for all {len(required)} core site & play assets")


def run_chromium_audit(base: str) -> dict:
    pw_py = Path.home() / ".local/share/uv/tools/scrapling/bin/python"
    assert pw_py.exists(), f"patchright python not found at {pw_py}"

    env = os.environ.copy()
    env["PLAYWRIGHT_BROWSERS_PATH"] = str(Path.home() / ".cache/scrapling-browsers")

    script = f"""
import json
import re
from patchright.sync_api import sync_playwright

base = {base!r}
doc_pages = {DOC_PAGES!r}
report = {{"pages": {{}}, "interactions": {{}}, "design": {{}}, "play": {{}}, "failures": []}}

def parse_rgb(s):
    m = re.findall(r"\\d+", s or "")
    return tuple(int(x) for x in m[:3]) if len(m) >= 3 else (0, 0, 0)

def rel_lum(rgb):
    def ch(v):
        x = v / 255.0
        return x / 12.92 if x <= 0.03928 else ((x + 0.055) / 1.055) ** 2.4
    return 0.2126 * ch(rgb[0]) + 0.7152 * ch(rgb[1]) + 0.0722 * ch(rgb[2])

def contrast_ratio(c1, c2):
    l1, l2 = rel_lum(parse_rgb(c1)), rel_lum(parse_rgb(c2))
    return round((max(l1, l2) + 0.05) / (min(l1, l2) + 0.05), 2)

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

    for rel in doc_pages:
        page_errors = []
        console_errors = []
        http_errors = []

        ctx = browser.new_context(viewport={{"width": 1280, "height": 800}})
        page = ctx.new_page()
        page.on("pageerror", lambda e: page_errors.append(str(e)))
        page.on("console", lambda m: console_errors.append(m.text) if m.type == "error" else None)
        page.on("response", lambda r: http_errors.append(f"{{r.status}} {{r.url}}") if r.status >= 400 else None)

        page.goto(f"{{base}}/{{rel}}", wait_until="networkidle")
        page.wait_for_timeout(150)

        # Images
        imgs = page.evaluate('''() => Array.from(document.images).map(img => ({{
            src: img.getAttribute('src'),
            complete: img.complete,
            naturalWidth: img.naturalWidth
        }}))''')
        broken_imgs = [i for i in imgs if not i["complete"] or i["naturalWidth"] == 0]

        # Desktop overflow & design invariants
        desktop_ov = page.evaluate("() => ({{scrollW: document.documentElement.scrollWidth, clientW: document.documentElement.clientWidth}})")
        header_style = page.evaluate('''() => {{
            const h = document.querySelector('.site-header');
            const cs = h ? getComputedStyle(h) : null;
            return {{
                backdrop: cs ? cs.backdropFilter : null,
                bg: cs ? cs.backgroundColor : null,
                height: h ? Math.ceil(h.getBoundingClientRect().height) : 0,
                cssVarH: getComputedStyle(document.documentElement).getPropertyValue('--selune-header-h').trim(),
            }};
        }}''')
        if header_style["backdrop"] not in (None, "", "none"):
            report["failures"].append(f"{{rel}} header still has backdrop-filter: {{header_style['backdrop']}}")

        # SVG icon normalization check (16x16, 1.5px stroke)
        bad_icons = page.evaluate('''() => Array.from(document.querySelectorAll('.icon svg')).filter(s => {{
            const cs = getComputedStyle(s);
            const r = s.getBoundingClientRect();
            const attrsBad = s.getAttribute('width') !== '16' || s.getAttribute('height') !== '16';
            const visibleDimsBad = (r.width > 0 || r.height > 0) && (Math.round(r.width) !== 16 || Math.round(r.height) !== 16);
            return attrsBad || visibleDimsBad || parseFloat(cs.strokeWidth) !== 1.5;
        }}).length''')
        if bad_icons > 0:
            report["failures"].append(f"{{rel}} has {{bad_icons}} icons not normalized to 16x16 1.5px stroke")

        # Mobile viewport (375x812) overflow & dynamic header height
        page.set_viewport_size({{"width": 375, "height": 812}})
        page.wait_for_timeout(150)
        mobile_ov = page.evaluate("() => ({{scrollW: document.documentElement.scrollWidth, clientW: document.documentElement.clientWidth}})")
        mobile_hdr = page.evaluate('''() => {{
            const h = document.querySelector('.site-header');
            return {{
                actual: h ? Math.ceil(h.getBoundingClientRect().height) : 0,
                cssVar: getComputedStyle(document.documentElement).getPropertyValue('--selune-header-h').trim(),
            }};
        }}''')
        if mobile_hdr["cssVar"] != f"{{mobile_hdr['actual']}}px":
            report["failures"].append(f"{{rel}} mobile --selune-header-h mismatch: {{mobile_hdr}}")

        # On index.html at 375px: verify mobile search dropdown never clips left/right edge
        if rel == "index.html":
            page.locator("#site-search").fill("selunecraft")
            page.wait_for_timeout(200)
            sr_rect = page.evaluate('''() => {{
                const el = document.getElementById('search-results');
                const r = el.getBoundingClientRect();
                return {{left: r.left, right: r.right, width: r.width, open: el.classList.contains('open')}};
            }}''')
            report["interactions"]["mobile_search_bounds"] = sr_rect
            if not sr_rect["open"] or sr_rect["left"] < -0.5 or sr_rect["right"] > 375.5:
                report["failures"].append(f"375px mobile #search-results clips viewport: {{sr_rect}}")
            page.locator("#site-search").fill("")
            page.wait_for_timeout(80)

        # On mars.html at 375px: verify mobile TOC is collapsed and placed AFTER h1 intro
        if rel == "mars.html":
            mtoc = page.evaluate('''() => {{
                const aside = document.querySelector('aside.toc');
                const det = document.querySelector('details.mobile-toc');
                const h1 = document.querySelector('main h1');
                return {{
                    asideHidden: aside ? getComputedStyle(aside).display === 'none' : true,
                    hasMobileToc: Boolean(det),
                    collapsed: det ? !det.open : false,
                    afterH1: (det && h1) ? det.getBoundingClientRect().top >= h1.getBoundingClientRect().bottom - 2 : false,
                }};
            }}''')
            report["interactions"]["mobile_toc_mars"] = mtoc
            if not (mtoc["asideHidden"] and mtoc["hasMobileToc"] and mtoc["collapsed"] and mtoc["afterH1"]):
                report["failures"].append(f"mars.html mobile TOC check failed: {{mtoc}}")

        # Restore desktop for interaction checks
        page.set_viewport_size({{"width": 1280, "height": 800}})
        page.wait_for_timeout(120)

        if rel == "index.html":
            # Measure resting (unfocused) #site-search border contrast in BOTH Midnight and Vellum
            page.evaluate("() => document.activeElement?.blur?.()")
            page.wait_for_timeout(40)
            midnight_colors = page.evaluate('''() => {{
                const s = document.getElementById('site-search');
                const cs = getComputedStyle(s);
                return {{border: cs.borderTopColor, bg: cs.backgroundColor}};
            }}''')
            midnight_cr = contrast_ratio(midnight_colors["border"], midnight_colors["bg"])

            initial_theme = page.evaluate("() => document.documentElement.getAttribute('data-theme') || 'midnight'")
            page.locator("#theme-toggle").click()
            page.wait_for_timeout(80)
            after_theme = page.evaluate("() => document.documentElement.getAttribute('data-theme')")

            vellum_colors = page.evaluate('''() => {{
                const s = document.getElementById('site-search');
                const cs = getComputedStyle(s);
                return {{border: cs.borderTopColor, bg: cs.backgroundColor}};
            }}''')
            vellum_cr = contrast_ratio(vellum_colors["border"], vellum_colors["bg"])
            report["design"]["search_border_contrast"] = {{
                "midnight": midnight_cr,
                "vellum": vellum_cr,
            }}
            if midnight_cr < 3.0 or vellum_cr < 3.0:
                report["failures"].append(f"#site-search border contrast below 3.0:1: midnight={{midnight_cr}}, vellum={{vellum_cr}}")

            page.locator("#theme-toggle").click()
            page.wait_for_timeout(80)
            restored_theme = page.evaluate("() => document.documentElement.getAttribute('data-theme')")
            report["interactions"]["theme_toggle"] = {{
                "initial": initial_theme,
                "toggled": after_theme,
                "restored": restored_theme,
            }}
            if after_theme == initial_theme:
                report["failures"].append("theme toggle did not change data-theme")

            # Unified search: "selunecraft" + semantic <ul aria-label="Search results"> + Escape focus return
            page.locator("#site-search").fill("selunecraft")
            page.wait_for_timeout(200)
            search_selune = page.evaluate('''() => {{
                const box = document.getElementById('search-results');
                const isDirectUl = box.matches('ul[aria-label="Search results"]');
                const nestedUl = box.querySelector('ul[aria-label="Search results"]');
                const links = Array.from(box.querySelectorAll('a.search-result-item'));
                return {{
                    open: box.classList.contains('open'),
                    hasListboxRole: box.getAttribute('role') === 'listbox',
                    hasSemanticUl: isDirectUl || Boolean(nestedUl),
                    hasInvalidNestedUl: isDirectUl && Boolean(nestedUl),
                    hits: links.length,
                    hrefs: links.map(a => a.getAttribute('href')),
                }};
            }}''')
            report["interactions"]["search_selunecraft"] = search_selune
            if (
                not search_selune["open"]
                or search_selune["hasListboxRole"]
                or not search_selune["hasSemanticUl"]
                or search_selune["hasInvalidNestedUl"]
                or search_selune["hits"] < 1
            ):
                report["failures"].append(f"index.html selunecraft search failed: {{search_selune}}")

            # Tab into first result then press Escape -> closes dropdown and returns focus to #site-search
            page.locator("#search-results a.search-result-item").first.focus()
            page.keyboard.press("Escape")
            page.wait_for_timeout(80)
            esc_state = page.evaluate('''() => ({{
                open: document.getElementById('search-results').classList.contains('open'),
                focusedId: document.activeElement?.id || null,
            }})''')
            report["interactions"]["search_escape_focus"] = esc_state
            if esc_state["open"] or esc_state["focusedId"] != "site-search":
                report["failures"].append(f"Escape did not close dropdown & return focus to #site-search: {{esc_state}}")

            # Copy button success & failure feedback + live status announcement + pinned position
            # Note: patchright page.evaluate runs in an isolated world; inject a tiny main-world
            # <script> to stub/restore Clipboard.prototype.writeText & Document.prototype.execCommand.
            copy_check = page.evaluate('''async () => {{
                const btn = document.querySelector('.copy-btn');
                if (!btn) return {{found: false}};
                const runMain = (code) => {{
                    const s = document.createElement('script');
                    s.textContent = code;
                    document.head.appendChild(s);
                    s.remove();
                }};

                // 1. Force clipboard rejection + execCommand=false in main world -> "Copy failed"
                runMain(`(() => {{
                    window.__origClipWrite = navigator.clipboard && navigator.clipboard.writeText ? Object.getPrototypeOf(navigator.clipboard).writeText : null;
                    window.__origExecCmd = Document.prototype.execCommand;
                    if (navigator.clipboard) Object.getPrototypeOf(navigator.clipboard).writeText = () => Promise.reject(new Error('denied'));
                    Document.prototype.execCommand = () => false;
                }})();`);
                btn.click();
                await new Promise(r => setTimeout(r, 80));
                const failText = btn.textContent.trim();
                const failClass = btn.classList.contains('copy-failed');
                const failLive = document.getElementById('site-live-status')?.textContent?.trim() || '';

                // 2. Force clipboard success in main world -> "Copied"
                runMain(`(() => {{
                    if (navigator.clipboard) Object.getPrototypeOf(navigator.clipboard).writeText = () => Promise.resolve();
                    Document.prototype.execCommand = () => true;
                }})();`);
                btn.click();
                await new Promise(r => setTimeout(r, 80));
                const okText = btn.textContent.trim();
                const okClass = btn.classList.contains('copied');
                const okLive = document.getElementById('site-live-status')?.textContent?.trim() || '';

                // Restore main-world prototypes cleanly
                runMain(`(() => {{
                    if (navigator.clipboard && window.__origClipWrite) Object.getPrototypeOf(navigator.clipboard).writeText = window.__origClipWrite;
                    if (window.__origExecCmd) Document.prototype.execCommand = window.__origExecCmd;
                    delete window.__origClipWrite;
                    delete window.__origExecCmd;
                }})();`);

                // 3. Check Copy button stays pinned outside scrolling <pre>
                const inPre = Boolean(btn.closest('pre'));
                return {{found: true, failText, failClass, failLive, okText, okClass, okLive, pinnedOutsidePre: !inPre}};
            }}''')
            report["interactions"]["copy_feedback"] = copy_check
            if not (
                copy_check.get("found")
                and copy_check.get("pinnedOutsidePre")
                and "Copy failed" in copy_check.get("failText", "")
                and copy_check.get("failClass")
                and copy_check.get("failLive") == "Copy failed"
                and "Copied" in copy_check.get("okText", "")
                and copy_check.get("okClass")
                and copy_check.get("okLive") == "Copied"
            ):
                report["failures"].append(f"Copy feedback verification failed: {{copy_check}}")

        if rel == "tools.html":
            # Count badge aria-live="polite"
            count_a11y = page.evaluate('''() => {{
                const el = document.getElementById('catalog-count') || document.getElementById('tool-count');
                return el ? {{id: el.id, ariaLive: el.getAttribute('aria-live'), text: el.textContent.trim()}} : null;
            }}''')
            report["interactions"]["catalog_count_a11y"] = count_a11y
            if not count_a11y or count_a11y["ariaLive"] != "polite":
                report["failures"].append(f"tools.html count badge missing aria-live=polite: {{count_a11y}}")

            total_items = page.locator("[data-category]").count()
            chips = page.locator("[data-filter]")
            chip_count = chips.count()
            filtered_counts = {{}}
            for idx in range(chip_count):
                chip = chips.nth(idx)
                fkey = chip.get_attribute("data-filter")
                chip.click()
                page.wait_for_timeout(60)
                vis = page.locator("[data-category]:not(.hidden-by-filter)").count()
                filtered_counts[fkey] = vis
            # Reset back to all
            page.locator('[data-filter="all"]').click()
            page.wait_for_timeout(60)

            report["interactions"]["tools_filter"] = {{
                "total": total_items,
                "chips": chip_count,
                "counts": filtered_counts,
            }}
            if total_items < 20 or chip_count < 3:
                report["failures"].append(f"tools.html missing items/chips: total={{total_items}}, chips={{chip_count}}")
            if all(v == total_items for k, v in filtered_counts.items() if k != "all"):
                report["failures"].append(f"tools.html filters did not narrow items: {{filtered_counts}}")

            # Unified search: "git replay" MUST return matches in BOTH dropdown and tools catalog!
            page.locator("#site-search").fill("git replay")
            page.wait_for_timeout(200)
            git_replay = page.evaluate('''() => {{
                const dd = document.querySelectorAll('#search-results a.search-result-item').length;
                const catVis = document.querySelectorAll('[data-category]:not(.hidden-by-filter)').length;
                return {{dropdown: dd, catalog: catVis}};
            }}''')
            report["interactions"]["unified_search_git_replay"] = git_replay
            if git_replay["dropdown"] < 1 or git_replay["catalog"] < 1:
                report["failures"].append(f"Unified search 'git replay' mismatch: {{git_replay}}")

            # Clicking a search result targeting a filtered-out item resets filter & reveals destination row
            page.locator("#site-search").fill("")
            page.locator('[data-filter="library"]').click()
            page.wait_for_timeout(80)
            page.locator("#site-search").fill("agentic find")
            page.wait_for_timeout(200)
            # Click the #cli-find search result while library filter is active
            find_link = page.locator('#search-results a.search-result-item[href*="#cli-find"]').first
            if find_link.count() > 0:
                find_link.click()
                page.wait_for_timeout(150)
                reveal_res = page.evaluate('''() => {{
                    const row = document.getElementById('cli-find');
                    const allBtn = document.querySelector('[data-filter="all"]');
                    return {{
                        visible: row ? !row.classList.contains('hidden-by-filter') : false,
                        allActive: allBtn ? allBtn.classList.contains('active') : false,
                    }};
                }}''')
                report["interactions"]["reveal_hidden_row"] = reveal_res
                if not (reveal_res["visible"] and reveal_res["allActive"]):
                    report["failures"].append(f"Clicking hidden search result did not reveal row: {{reveal_res}}")
            else:
                report["failures"].append("search for 'agentic find' did not produce #cli-find link")

        if rel == "mars.html":
            # Scrollspy: scrolling across sections sets aria-current="location" with zero stale highlights
            spy = page.evaluate('''async () => {{
                const tocLinks = Array.from(document.querySelectorAll('aside.toc a[href^="#"]'));
                if (tocLinks.length < 3) return {{ok: false, reason: 'fewer than 3 TOC links'}};
                const results = [];
                for (const idx of [1, 2, 0]) {{
                    const href = tocLinks[idx].getAttribute('href');
                    const id = href.slice(1);
                    const sec = document.getElementById(id);
                    const hdrH = Math.ceil(document.querySelector('.site-header').getBoundingClientRect().height);
                    const y = sec.getBoundingClientRect().top + window.scrollY - hdrH - 12;
                    window.scrollTo({{top: Math.max(0, y), behavior: 'instant'}});
                    await new Promise(r => requestAnimationFrame(() => requestAnimationFrame(r)));
                    const activeLinks = tocLinks.filter(a => a.getAttribute('aria-current') === 'location');
                    results.push({{
                        target: id,
                        activeCount: activeLinks.length,
                        activeHref: activeLinks[0]?.getAttribute('href') || null,
                    }});
                }}
                return {{ok: true, steps: results}};
            }}''')
            report["interactions"]["scrollspy_mars"] = spy
            if not spy.get("ok") or any(s["activeCount"] != 1 or s["activeHref"] != f"#{{s['target']}}" for s in spy.get("steps", [])):
                report["failures"].append(f"mars.html scrollspy aria-current check failed: {{spy}}")

        # Validate internal relative href links on page exist via fetch
        mars_3d_staged = {(SITE_DIR / "mars-3d/index.html").exists()!r}
        rel_links = page.evaluate('''() => Array.from(document.querySelectorAll('a[href]'))
            .map(a => a.getAttribute('href'))
            .filter(h => h && !h.startsWith('http://') && !h.startsWith('https://') && !h.startsWith('#') && !h.startsWith('mailto:'))''')
        broken_links = []
        for href in sorted(set(rel_links)):
            clean = href.split("#")[0]
            if not clean:
                continue
            if clean.startswith("mars-3d/") and not mars_3d_staged:
                continue
            status = page.evaluate("async (u) => (await fetch(u)).status", clean)
            if status >= 400:
                broken_links.append(f"{{status}} {{href}}")

        report["pages"][rel] = {{
            "page_errors": page_errors,
            "console_errors": console_errors,
            "http_errors": http_errors,
            "images": len(imgs),
            "broken_imgs": broken_imgs,
            "broken_links": broken_links,
            "desktop_overflow": desktop_ov["scrollW"] > desktop_ov["clientW"] + 1,
            "desktop_dims": desktop_ov,
            "mobile_overflow": mobile_ov["scrollW"] > mobile_ov["clientW"] + 1,
            "mobile_dims": mobile_ov,
        }}
        if page_errors or console_errors or http_errors or broken_imgs or broken_links:
            report["failures"].append(f"{{rel}} errors: page={{page_errors}} console={{console_errors}} http={{http_errors}} imgs={{broken_imgs}} links={{broken_links}}")
        if desktop_ov["scrollW"] > desktop_ov["clientW"] + 1:
            report["failures"].append(f"{{rel}} desktop horizontal overflow: {{desktop_ov}}")
        if mobile_ov["scrollW"] > mobile_ov["clientW"] + 1:
            report["failures"].append(f"{{rel}} mobile horizontal overflow: {{mobile_ov}}")
        ctx.close()

    # Verify playable SelûneCraft at /play/index.html (happy path)
    play_errors = []
    ctx = browser.new_context(viewport={{"width": 1280, "height": 720}})
    page = ctx.new_page()
    page.on("pageerror", lambda e: play_errors.append("pageerror: " + str(e)))
    page.on("console", lambda m: play_errors.append("console.error: " + m.text) if m.type == "error" else None)
    page.on("response", lambda r: play_errors.append(f"http {{r.status}} {{r.url}}") if r.status >= 400 else None)
    page.goto(f"{{base}}/play/index.html", wait_until="networkidle")
    page.wait_for_function(
        "() => document.getElementById('hud-chunks')?.textContent?.trim() === '49 / 49'",
        timeout=20000,
    )
    play_state = page.evaluate('''() => ({{
        chunks: document.getElementById('hud-chunks')?.textContent?.trim() || '',
        btnDisabled: document.getElementById('btn-play')?.disabled,
        btnText: document.getElementById('btn-play')?.textContent?.trim() || '',
        backLink: document.getElementById('back-docs-link')?.getAttribute('href') || '',
    }})''')
    report["play"]["happy"] = {{**play_state, "errors": play_errors}}
    if play_errors or play_state["chunks"] != "49 / 49" or play_state["btnDisabled"] or play_state["btnText"] != "Enter World":
        report["failures"].append(f"play/index.html happy path failed: {{play_state}}, errors={{play_errors}}")
    ctx.close()

    # Verify playable SelûneCraft WebGL2 failure recovery path
    ctx_fail = browser.new_context(viewport={{"width": 1280, "height": 720}})
    ctx_fail.add_init_script("HTMLCanvasElement.prototype.getContext = () => null;")
    page_fail = ctx_fail.new_page()
    page_fail.goto(f"{{base}}/play/index.html", wait_until="networkidle")
    page_fail.wait_for_timeout(200)
    fail_state = page_fail.evaluate('''() => {{
        const rec = document.getElementById('play-error-recovery');
        const link = rec ? rec.querySelector('a') : null;
        return {{
            btnDisabled: document.getElementById('btn-play')?.disabled,
            recoveryVisible: rec ? !rec.classList.contains('hidden') : false,
            recoveryLinkText: link?.textContent?.trim() || '',
            recoveryLinkHref: link?.getAttribute('href') || '',
        }};
    }}''')
    report["play"]["webgl2_failure_recovery"] = fail_state
    if not (
        fail_state["btnDisabled"]
        and fail_state["recoveryVisible"]
        and "Back to SelûneCraft docs" in fail_state["recoveryLinkText"]
        and fail_state["recoveryLinkHref"] == "../selunecraft.html"
    ):
        report["failures"].append(f"play/index.html WebGL2 recovery failed: {{fail_state}}")
    ctx_fail.close()

    browser.close()

print(json.dumps(report, indent=2))
if report["failures"]:
    raise SystemExit(1)
"""

    proc = subprocess.run([str(pw_py), "-c", script], env=env, capture_output=True, text=True, timeout=120)
    if proc.returncode != 0:
        print(proc.stdout)
        print(proc.stderr, file=sys.stderr)
        raise SystemExit(proc.returncode)
    return json.loads(proc.stdout)


def main() -> int:
    check_js_syntax()
    port = free_port()
    base = f"http://127.0.0.1:{port}"
    srv = subprocess.Popen(
        [sys.executable, "-m", "http.server", str(port), "--bind", "127.0.0.1", "--directory", str(SITE_DIR)],
        stdout=subprocess.DEVNULL,
        stderr=subprocess.DEVNULL,
    )
    try:
        time.sleep(0.35)
        check_http_assets(base)
        report = run_chromium_audit(base)
        print(
            f"[PASS] Headless Chromium audit passed across {len(DOC_PAGES)} doc pages + play/index.html:\n"
            f"       design={report['design']}\n"
            f"       interactions={json.dumps(report['interactions'])}\n"
            f"       play={report['play']}"
        )
        return 0
    finally:
        srv.terminate()
        srv.wait(timeout=5)


if __name__ == "__main__":
    raise SystemExit(main())
