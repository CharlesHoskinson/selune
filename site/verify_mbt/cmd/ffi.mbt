///|
/// Clean `extern "js"` FFI bindings for Node.js static HTTP server, `node --check`,
/// and portable Playwright Chromium headless verification of `site/`.
/// All policy/gate decisions live in pure MoonBit (`selune/site_verify` + `proofs`).

///|
#external
type HttpServerHandle

///|
extern "js" fn resolve_site_dir() -> String =
  #| () => {
  #|   const fs = require('node:fs');
  #|   const path = require('node:path');
  #|   const hasSite = (d) =>
  #|     fs.existsSync(path.join(d, 'index.html')) &&
  #|     fs.existsSync(path.join(d, 'tools.html')) &&
  #|     fs.existsSync(path.join(d, 'css', 'site.css'));
  #|   const arg = process.argv[2];
  #|   if (arg && hasSite(path.resolve(arg))) return path.resolve(arg);
  #|   const candidates = [
  #|     path.resolve(process.cwd(), '..'),
  #|     path.resolve(process.cwd()),
  #|     path.resolve(process.cwd(), 'site'),
  #|     path.resolve(__dirname, '..', '..', '..', '..', '..'),
  #|     path.resolve(__dirname, '..', '..', '..', '..'),
  #|   ];
  #|   for (const c of candidates) {
  #|     if (hasSite(c)) return c;
  #|   }
  #|   return path.resolve(process.cwd(), '..');
  #| }

///|
extern "js" fn file_exists_rel(root_dir : String, rel_path : String) -> Bool =
  #| (rootDir, relPath) => {
  #|   const fs = require('node:fs');
  #|   const path = require('node:path');
  #|   return fs.existsSync(path.join(rootDir, relPath));
  #| }

///|
extern "js" fn check_js_syntax_ffi(
  root_dir : String,
  rel_paths_json : String,
) -> String =
  #| (rootDir, relPathsJson) => {
  #|   const fs = require('node:fs');
  #|   const path = require('node:path');
  #|   const cp = require('node:child_process');
  #|   const rels = JSON.parse(relPathsJson);
  #|   const failures = [];
  #|   for (const rel of rels) {
  #|     const full = path.join(rootDir, rel);
  #|     if (!fs.existsSync(full)) {
  #|       failures.push(`missing JS file: ${rel}`);
  #|       continue;
  #|     }
  #|     const res = cp.spawnSync(process.execPath, ['--check', full], { encoding: 'utf8' });
  #|     if (res.status !== 0) {
  #|       failures.push(`node --check failed for ${rel}: ${(res.stderr || res.stdout || '').trim()}`);
  #|     }
  #|   }
  #|   return JSON.stringify(failures);
  #| }

///|
extern "js" fn start_http_server_ffi(
  root_dir : String,
  on_ready : (HttpServerHandle, Int, String) -> Unit,
  on_error : (String) -> Unit,
) -> Unit =
  #| (rootDir, onReady, onError) => {
  #|   const http = require('node:http');
  #|   const fs = require('node:fs');
  #|   const path = require('node:path');
  #|   const mime = {
  #|     '.html': 'text/html; charset=utf-8',
  #|     '.css': 'text/css; charset=utf-8',
  #|     '.js': 'application/javascript; charset=utf-8',
  #|     '.mjs': 'application/javascript; charset=utf-8',
  #|     '.json': 'application/json; charset=utf-8',
  #|     '.png': 'image/png',
  #|     '.svg': 'image/svg+xml',
  #|     '.wasm': 'application/wasm',
  #|     '.woff2': 'font/woff2',
  #|     '.txt': 'text/plain; charset=utf-8',
  #|     '.ico': 'image/x-icon',
  #|   };
  #|   const rootAbs = path.resolve(rootDir);
  #|   const server = http.createServer((req, res) => {
  #|     try {
  #|       const rawUrl = (req.url || '/').split('?')[0].split('#')[0];
  #|       let rel = decodeURIComponent(rawUrl);
  #|       if (rel.endsWith('/')) rel += 'index.html';
  #|       const target = path.resolve(rootAbs, '.' + rel);
  #|       if (!target.startsWith(rootAbs + path.sep) && target !== rootAbs) {
  #|         res.writeHead(403);
  #|         res.end('Forbidden');
  #|         return;
  #|       }
  #|       if (!fs.existsSync(target) || fs.statSync(target).isDirectory()) {
  #|         res.writeHead(404);
  #|         res.end('Not Found');
  #|         return;
  #|       }
  #|       const ext = path.extname(target).toLowerCase();
  #|       res.writeHead(200, { 'Content-Type': mime[ext] || 'application/octet-stream' });
  #|       fs.createReadStream(target).pipe(res);
  #|     } catch (err) {
  #|       res.writeHead(500);
  #|       res.end(String(err));
  #|     }
  #|   });
  #|   server.on('error', (err) => onError(String(err)));
  #|   server.listen(0, '127.0.0.1', () => {
  #|     const addr = server.address();
  #|     const port = addr.port;
  #|     onReady(server, port, `http://127.0.0.1:${port}`);
  #|   });
  #| }

///|
extern "js" fn stop_http_server_ffi(handle : HttpServerHandle) -> Unit =
  #| (server) => {
  #|   try { server.close(); } catch (_) {}
  #| }

///|
extern "js" fn probe_assets_ffi(
  base_url : String,
  rel_paths_json : String,
  on_done : (String) -> Unit,
) -> Unit =
  #| (baseUrl, relPathsJson, onDone) => {
  #|   const http = require('node:http');
  #|   const rels = JSON.parse(relPathsJson);
  #|   const probeOne = (rel) => new Promise((resolve) => {
  #|     const req = http.get(`${baseUrl}/${rel}`, (res) => {
  #|       let bytes = 0;
  #|       res.on('data', (chunk) => { bytes += chunk.length; });
  #|       res.on('end', () => resolve({ path: rel, status: res.statusCode || 0, bytes, error: '' }));
  #|     });
  #|     req.setTimeout(10000, () => {
  #|       req.destroy();
  #|       resolve({ path: rel, status: 0, bytes: 0, error: 'timeout' });
  #|     });
  #|     req.on('error', (err) => resolve({ path: rel, status: 0, bytes: 0, error: String(err) }));
  #|   });
  #|   Promise.all(rels.map(probeOne)).then((results) => onDone(JSON.stringify(results)));
  #| }

///|
extern "js" fn run_playwright_site_audit_ffi(
  base_url : String,
  doc_pages_json : String,
  has_mars_3d : Bool,
  on_done : (String) -> Unit,
) -> Unit =
  #| (baseUrl, docPagesJson, hasMars3d, onDone) => {
  #|   const fs = require('node:fs');
  #|   const path = require('node:path');
  #|   const os = require('node:os');
  #|   const cp = require('node:child_process');
  #|
  #|   const loadPlaywright = () => {
  #|     const candidates = [];
  #|     if (process.env.PLAYWRIGHT_MODULE_PATH) {
  #|       candidates.push(process.env.PLAYWRIGHT_MODULE_PATH);
  #|     }
  #|     candidates.push('playwright', 'playwright-core');
  #|     const home = os.homedir();
  #|     candidates.push(
  #|       path.join(home, '.local', 'share', 'mise', 'installs', 'playwright', 'latest', 'node_modules', 'playwright'),
  #|       path.join(home, '.local', 'share', 'mise', 'installs', 'playwright', 'latest', 'node_modules', 'playwright-core'),
  #|     );
  #|     try {
  #|       const npmRoot = cp.execSync('npm root -g', { encoding: 'utf8', stdio: ['ignore', 'pipe', 'ignore'] }).trim();
  #|       if (npmRoot) {
  #|         candidates.push(path.join(npmRoot, 'playwright'), path.join(npmRoot, 'playwright-core'));
  #|       }
  #|     } catch (_) {}
  #|     for (const c of candidates) {
  #|       try {
  #|         const mod = require(c);
  #|         if (mod && mod.chromium) return mod;
  #|       } catch (_) {}
  #|     }
  #|     throw new Error('Playwright Node package not found; install playwright or set PLAYWRIGHT_MODULE_PATH');
  #|   };
  #|
  #|   const resolveChromiumExe = (pw) => {
  #|     try {
  #|       const exe = pw.chromium.executablePath();
  #|       if (exe && fs.existsSync(exe)) return exe;
  #|     } catch (_) {}
  #|     const home = os.homedir();
  #|     const roots = [
  #|       process.env.PLAYWRIGHT_BROWSERS_PATH,
  #|       path.join(home, '.cache', 'ms-playwright'),
  #|       path.join(home, '.cache', 'scrapling-browsers'),
  #|     ].filter(Boolean);
  #|     for (const root of roots) {
  #|       if (!fs.existsSync(root)) continue;
  #|       const entries = fs.readdirSync(root).filter((e) => e.startsWith('chromium-')).sort().reverse();
  #|       for (const e of entries) {
  #|         for (const sub of ['chrome-linux-arm64/chrome', 'chrome-linux/chrome']) {
  #|           const full = path.join(root, e, sub);
  #|           if (fs.existsSync(full)) return full;
  #|         }
  #|       }
  #|     }
  #|     return undefined;
  #|   };
  #|
  #|   (async () => {
  #|     const docPages = JSON.parse(docPagesJson);
  #|     const out = {
  #|       fatal_error: '',
  #|       pages: [],
  #|       contrast: null,
  #|       check_failures: [],
  #|     };
  #|     let browser = null;
  #|     try {
  #|       const pw = loadPlaywright();
  #|       const launchArgs = [
  #|         '--use-gl=angle',
  #|         '--use-angle=swiftshader',
  #|         '--enable-unsafe-swiftshader',
  #|         '--enable-webgl',
  #|         '--ignore-gpu-blocklist',
  #|       ];
  #|       try {
  #|         browser = await pw.chromium.launch({ headless: true, args: launchArgs });
  #|       } catch (_) {
  #|         const executablePath = resolveChromiumExe(pw);
  #|         const launchOpts = { headless: true, args: launchArgs };
  #|         if (executablePath) launchOpts.executablePath = executablePath;
  #|         browser = await pw.chromium.launch(launchOpts);
  #|       }
  #|
  #|       const makePageRec = (rel, isDoc) => ({
  #|         page: rel,
  #|         is_doc_page: isDoc,
  #|         console_errors: [],
  #|         page_errors: [],
  #|         request_failures: [],
  #|         responses: [],
  #|         request_urls: [],
  #|         viewports: [],
  #|         broken_imgs: [],
  #|         broken_links: [],
  #|         header_backdrop: 'none',
  #|         bad_icons: 0,
  #|         mobile_header_var_ok: true,
  #|       });
  #|
  #|       const attach = (ctx, page, rec) => {
  #|         ctx.on('request', (r) => rec.request_urls.push(r.url()));
  #|         ctx.on('response', (r) => rec.responses.push({ status: r.status(), url: r.url() }));
  #|         ctx.on('requestfailed', (r) => {
  #|           rec.request_urls.push(r.url());
  #|           rec.request_failures.push(`${r.url()} (${r.failure()?.errorText || 'failed'})`);
  #|         });
  #|         page.on('websocket', (ws) => rec.request_urls.push(ws.url()));
  #|         page.on('console', (m) => { if (m.type() === 'error') rec.console_errors.push(m.text()); });
  #|         page.on('pageerror', (e) => rec.page_errors.push(String(e)));
  #|       };
  #|
  #|       const measureViewport = async (page, name, width, height) => {
  #|         await page.setViewportSize({ width, height });
  #|         await page.waitForTimeout(140);
  #|         const dims = await page.evaluate(() => ({
  #|           scrollW: document.documentElement.scrollWidth,
  #|           clientW: document.documentElement.clientWidth,
  #|         }));
  #|         return { name, scrollW: dims.scrollW, clientW: dims.clientW };
  #|       };
  #|
  #|       // 1. Audit all 6 doc pages across 1280x800, 768x1024, 375x812 + interactions
  #|       for (const rel of docPages) {
  #|         const rec = makePageRec(rel, true);
  #|         const ctx = await browser.newContext({ viewport: { width: 1280, height: 800 } });
  #|         const page = await ctx.newPage();
  #|         attach(ctx, page, rec);
  #|
  #|         await page.goto(`${baseUrl}/${rel}`, { waitUntil: 'networkidle' });
  #|         await page.waitForTimeout(150);
  #|
  #|         const imgs = await page.evaluate(() =>
  #|           Array.from(document.images).map((img) => ({
  #|             src: img.getAttribute('src') || '',
  #|             complete: img.complete,
  #|             naturalWidth: img.naturalWidth,
  #|           }))
  #|         );
  #|         for (const i of imgs) {
  #|           if (!i.complete || i.naturalWidth === 0) rec.broken_imgs.push(i.src);
  #|         }
  #|
  #|         const desktopDims = await page.evaluate(() => ({
  #|           scrollW: document.documentElement.scrollWidth,
  #|           clientW: document.documentElement.clientWidth,
  #|         }));
  #|         rec.viewports.push({ name: 'desktop-1280', scrollW: desktopDims.scrollW, clientW: desktopDims.clientW });
  #|
  #|         const hdr = await page.evaluate(() => {
  #|           const h = document.querySelector('.site-header');
  #|           const cs = h ? getComputedStyle(h) : null;
  #|           return { backdrop: cs ? (cs.backdropFilter || 'none') : 'none' };
  #|         });
  #|         rec.header_backdrop = hdr.backdrop;
  #|
  #|         rec.bad_icons = await page.evaluate(() =>
  #|           Array.from(document.querySelectorAll('.icon svg')).filter((s) => {
  #|             const cs = getComputedStyle(s);
  #|             const r = s.getBoundingClientRect();
  #|             const attrsBad = s.getAttribute('width') !== '16' || s.getAttribute('height') !== '16';
  #|             const visibleDimsBad = (r.width > 0 || r.height > 0) && (Math.round(r.width) !== 16 || Math.round(r.height) !== 16);
  #|             return attrsBad || visibleDimsBad || parseFloat(cs.strokeWidth) !== 1.5;
  #|           }).length
  #|         );
  #|
  #|         // Tablet 768x1024
  #|         rec.viewports.push(await measureViewport(page, 'tablet-768', 768, 1024));
  #|
  #|         // Mobile 375x812
  #|         rec.viewports.push(await measureViewport(page, 'mobile-375', 375, 812));
  #|         const mobHdr = await page.evaluate(() => {
  #|           const h = document.querySelector('.site-header');
  #|           const actual = h ? Math.ceil(h.getBoundingClientRect().height) : 0;
  #|           const cssVar = getComputedStyle(document.documentElement).getPropertyValue('--selune-header-h').trim();
  #|           return { actual, cssVar };
  #|         });
  #|         rec.mobile_header_var_ok = mobHdr.cssVar === `${mobHdr.actual}px`;
  #|
  #|         if (rel === 'index.html') {
  #|           await page.locator('#site-search').fill('selunecraft');
  #|           await page.waitForTimeout(180);
  #|           const srRect = await page.evaluate(() => {
  #|             const el = document.getElementById('search-results');
  #|             const r = el.getBoundingClientRect();
  #|             return { left: r.left, right: r.right, open: el.classList.contains('open') };
  #|           });
  #|           if (!srRect.open || srRect.left < -0.5 || srRect.right > 375.5) {
  #|             out.check_failures.push(`375px mobile #search-results clips viewport: ${JSON.stringify(srRect)}`);
  #|           }
  #|           await page.locator('#site-search').fill('');
  #|           await page.waitForTimeout(80);
  #|         }
  #|
  #|         if (rel === 'mars.html') {
  #|           const mtoc = await page.evaluate(() => {
  #|             const aside = document.querySelector('aside.toc');
  #|             const det = document.querySelector('details.mobile-toc');
  #|             const h1 = document.querySelector('main h1');
  #|             return {
  #|               asideHidden: aside ? getComputedStyle(aside).display === 'none' : true,
  #|               hasMobileToc: Boolean(det),
  #|               collapsed: det ? !det.open : false,
  #|               afterH1: (det && h1) ? det.getBoundingClientRect().top >= h1.getBoundingClientRect().bottom - 2 : false,
  #|             };
  #|           });
  #|           if (!(mtoc.asideHidden && mtoc.hasMobileToc && mtoc.collapsed && mtoc.afterH1)) {
  #|             out.check_failures.push(`mars.html mobile TOC check failed: ${JSON.stringify(mtoc)}`);
  #|           }
  #|         }
  #|
  #|         // Restore desktop 1280x800 for interactive checks
  #|         await page.setViewportSize({ width: 1280, height: 800 });
  #|         await page.waitForTimeout(120);
  #|
  #|         if (rel === 'index.html') {
  #|           await page.evaluate(() => document.activeElement?.blur?.());
  #|           await page.waitForTimeout(40);
  #|           const midColors = await page.evaluate(() => {
  #|             const s = document.getElementById('site-search');
  #|             const cs = getComputedStyle(s);
  #|             return { border: cs.borderTopColor, bg: cs.backgroundColor };
  #|           });
  #|           const initialTheme = await page.evaluate(() => document.documentElement.getAttribute('data-theme') || 'midnight');
  #|           await page.locator('#theme-toggle').click();
  #|           await page.waitForTimeout(80);
  #|           const afterTheme = await page.evaluate(() => document.documentElement.getAttribute('data-theme'));
  #|           const velColors = await page.evaluate(() => {
  #|             const s = document.getElementById('site-search');
  #|             const cs = getComputedStyle(s);
  #|             return { border: cs.borderTopColor, bg: cs.backgroundColor };
  #|           });
  #|           out.contrast = {
  #|             midnight_border: midColors.border,
  #|             midnight_bg: midColors.bg,
  #|             vellum_border: velColors.border,
  #|             vellum_bg: velColors.bg,
  #|           };
  #|           await page.locator('#theme-toggle').click();
  #|           await page.waitForTimeout(80);
  #|           if (afterTheme === initialTheme) {
  #|             out.check_failures.push('theme toggle did not change data-theme');
  #|           }
  #|
  #|           await page.locator('#site-search').fill('selunecraft');
  #|           await page.waitForTimeout(180);
  #|           const searchRes = await page.evaluate(() => {
  #|             const box = document.getElementById('search-results');
  #|             const isDirectUl = box.matches('ul[aria-label="Search results"]');
  #|             const nestedUl = box.querySelector('ul[aria-label="Search results"]');
  #|             const links = Array.from(box.querySelectorAll('a.search-result-item'));
  #|             return {
  #|               open: box.classList.contains('open'),
  #|               hasListboxRole: box.getAttribute('role') === 'listbox',
  #|               hasSemanticUl: isDirectUl || Boolean(nestedUl),
  #|               hasInvalidNestedUl: isDirectUl && Boolean(nestedUl),
  #|               hits: links.length,
  #|             };
  #|           });
  #|           if (!searchRes.open || searchRes.hasListboxRole || !searchRes.hasSemanticUl || searchRes.hasInvalidNestedUl || searchRes.hits < 1) {
  #|             out.check_failures.push(`index.html selunecraft search failed: ${JSON.stringify(searchRes)}`);
  #|           }
  #|
  #|           await page.locator('#search-results a.search-result-item').first().focus();
  #|           await page.keyboard.press('Escape');
  #|           await page.waitForTimeout(80);
  #|           const escState = await page.evaluate(() => ({
  #|             open: document.getElementById('search-results').classList.contains('open'),
  #|             focusedId: document.activeElement?.id || null,
  #|           }));
  #|           if (escState.open || escState.focusedId !== 'site-search') {
  #|             out.check_failures.push(`Escape did not close dropdown & return focus: ${JSON.stringify(escState)}`);
  #|           }
  #|
  #|           const copyCheck = await page.evaluate(async () => {
  #|             const btn = document.querySelector('.copy-btn');
  #|             if (!btn) return { found: false };
  #|             const origClip = navigator.clipboard && navigator.clipboard.writeText ? Object.getPrototypeOf(navigator.clipboard).writeText : null;
  #|             const origExec = Document.prototype.execCommand;
  #|             if (navigator.clipboard) Object.getPrototypeOf(navigator.clipboard).writeText = () => Promise.reject(new Error('denied'));
  #|             Document.prototype.execCommand = () => false;
  #|             btn.click();
  #|             await new Promise((r) => setTimeout(r, 80));
  #|             const failText = btn.textContent.trim();
  #|             const failClass = btn.classList.contains('copy-failed');
  #|             const failLive = document.getElementById('site-live-status')?.textContent?.trim() || '';
  #|             if (navigator.clipboard) Object.getPrototypeOf(navigator.clipboard).writeText = () => Promise.resolve();
  #|             Document.prototype.execCommand = () => true;
  #|             btn.click();
  #|             await new Promise((r) => setTimeout(r, 80));
  #|             const okText = btn.textContent.trim();
  #|             const okClass = btn.classList.contains('copied');
  #|             const okLive = document.getElementById('site-live-status')?.textContent?.trim() || '';
  #|             if (navigator.clipboard && origClip) Object.getPrototypeOf(navigator.clipboard).writeText = origClip;
  #|             Document.prototype.execCommand = origExec;
  #|             return { found: true, failText, failClass, failLive, okText, okClass, okLive, pinnedOutsidePre: !btn.closest('pre') };
  #|           });
  #|           if (!(copyCheck.found && copyCheck.pinnedOutsidePre && copyCheck.failText.includes('Copy failed') && copyCheck.failClass && copyCheck.failLive === 'Copy failed' && copyCheck.okText.includes('Copied') && copyCheck.okClass && copyCheck.okLive === 'Copied')) {
  #|             out.check_failures.push(`Copy feedback verification failed: ${JSON.stringify(copyCheck)}`);
  #|           }
  #|         }
  #|
  #|         if (rel === 'tools.html') {
  #|           const countA11y = await page.evaluate(() => {
  #|             const el = document.getElementById('catalog-count') || document.getElementById('tool-count');
  #|             return el ? { ariaLive: el.getAttribute('aria-live') } : null;
  #|           });
  #|           if (!countA11y || countA11y.ariaLive !== 'polite') {
  #|             out.check_failures.push(`tools.html count badge missing aria-live=polite`);
  #|           }
  #|           const totalItems = await page.locator('[data-category]').count();
  #|           const chips = page.locator('[data-filter]');
  #|           const chipCount = await chips.count();
  #|           const counts = {};
  #|           for (let idx = 0; idx < chipCount; idx++) {
  #|             const chip = chips.nth(idx);
  #|             const fkey = await chip.getAttribute('data-filter');
  #|             await chip.click();
  #|             await page.waitForTimeout(50);
  #|             counts[fkey] = await page.locator('[data-category]:not(.hidden-by-filter)').count();
  #|           }
  #|           await page.locator('[data-filter="all"]').click();
  #|           await page.waitForTimeout(50);
  #|           if (totalItems < 20 || chipCount < 3) {
  #|             out.check_failures.push(`tools.html missing items/chips: total=${totalItems} chips=${chipCount}`);
  #|           }
  #|           if (Object.entries(counts).filter(([k]) => k !== 'all').every(([, v]) => v === totalItems)) {
  #|             out.check_failures.push(`tools.html filters did not narrow items`);
  #|           }
  #|           await page.locator('#site-search').fill('git replay');
  #|           await page.waitForTimeout(180);
  #|           const gitReplay = await page.evaluate(() => ({
  #|             dropdown: document.querySelectorAll('#search-results a.search-result-item').length,
  #|             catalog: document.querySelectorAll('[data-category]:not(.hidden-by-filter)').length,
  #|           }));
  #|           if (gitReplay.dropdown < 1 || gitReplay.catalog < 1) {
  #|             out.check_failures.push(`Unified search 'git replay' mismatch: ${JSON.stringify(gitReplay)}`);
  #|           }
  #|           await page.locator('#site-search').fill('');
  #|           await page.locator('[data-filter="library"]').click();
  #|           await page.waitForTimeout(70);
  #|           await page.locator('#site-search').fill('agentic find');
  #|           await page.waitForTimeout(180);
  #|           const findLink = page.locator('#search-results a.search-result-item[href*="#cli-find"]').first();
  #|           if ((await findLink.count()) > 0) {
  #|             await findLink.click();
  #|             await page.waitForTimeout(140);
  #|             const revealRes = await page.evaluate(() => {
  #|               const row = document.getElementById('cli-find');
  #|               const allBtn = document.querySelector('[data-filter="all"]');
  #|               return {
  #|                 visible: row ? !row.classList.contains('hidden-by-filter') : false,
  #|                 allActive: allBtn ? allBtn.classList.contains('active') : false,
  #|               };
  #|             });
  #|             if (!(revealRes.visible && revealRes.allActive)) {
  #|               out.check_failures.push(`Hidden search result reveal failed: ${JSON.stringify(revealRes)}`);
  #|             }
  #|           } else {
  #|             out.check_failures.push("search for 'agentic find' did not produce #cli-find link");
  #|           }
  #|         }
  #|
  #|         if (rel === 'mars.html') {
  #|           const spy = await page.evaluate(async () => {
  #|             const tocLinks = Array.from(document.querySelectorAll('aside.toc a[href^="#"]'));
  #|             if (tocLinks.length < 3) return { ok: false, steps: [] };
  #|             const steps = [];
  #|             for (const idx of [1, 2, 0]) {
  #|               const href = tocLinks[idx].getAttribute('href');
  #|               const id = href.slice(1);
  #|               const sec = document.getElementById(id);
  #|               const hdrH = Math.ceil(document.querySelector('.site-header').getBoundingClientRect().height);
  #|               const y = sec.getBoundingClientRect().top + window.scrollY - hdrH - 12;
  #|               window.scrollTo({ top: Math.max(0, y), behavior: 'instant' });
  #|               await new Promise((r) => requestAnimationFrame(() => requestAnimationFrame(r)));
  #|               const active = tocLinks.filter((a) => a.getAttribute('aria-current') === 'location');
  #|               steps.push({ target: id, activeCount: active.length, activeHref: active[0]?.getAttribute('href') || null });
  #|             }
  #|             return { ok: true, steps };
  #|           });
  #|           if (!spy.ok || spy.steps.some((s) => s.activeCount !== 1 || s.activeHref !== `#${s.target}`)) {
  #|             out.check_failures.push(`mars.html scrollspy aria-current check failed: ${JSON.stringify(spy)}`);
  #|           }
  #|         }
  #|
  #|         // Validate internal relative href links on page
  #|         const relLinks = await page.evaluate(() =>
  #|           Array.from(document.querySelectorAll('a[href]'))
  #|             .map((a) => a.getAttribute('href'))
  #|             .filter((h) => h && !h.startsWith('http://') && !h.startsWith('https://') && !h.startsWith('#') && !h.startsWith('mailto:'))
  #|         );
  #|         for (const href of Array.from(new Set(relLinks)).sort()) {
  #|           const clean = href.split('#')[0];
  #|           if (!clean) continue;
  #|           if (clean.startsWith('mars-3d/') && !hasMars3d) continue;
  #|           const st = await page.evaluate(async (u) => (await fetch(u)).status, clean);
  #|           if (st >= 400) rec.broken_links.push(`${st} ${href}`);
  #|         }
  #|
  #|         out.pages.push(rec);
  #|         await ctx.close();
  #|       }
  #|
  #|       // 2. Audit selunecraft-launcher.html across 1280 / 768 / 375
  #|       {
  #|         const rec = makePageRec('selunecraft-launcher.html', false);
  #|         const ctx = await browser.newContext({ viewport: { width: 1280, height: 800 } });
  #|         const page = await ctx.newPage();
  #|         attach(ctx, page, rec);
  #|         await page.goto(`${baseUrl}/selunecraft-launcher.html`, { waitUntil: 'networkidle' });
  #|         await page.waitForTimeout(150);
  #|         const imgs = await page.evaluate(() =>
  #|           Array.from(document.images).map((img) => ({ src: img.getAttribute('src') || '', complete: img.complete, naturalWidth: img.naturalWidth }))
  #|         );
  #|         for (const i of imgs) { if (!i.complete || i.naturalWidth === 0) rec.broken_imgs.push(i.src); }
  #|         rec.viewports.push(await measureViewport(page, 'desktop-1280', 1280, 800));
  #|         rec.viewports.push(await measureViewport(page, 'tablet-768', 768, 1024));
  #|         rec.viewports.push(await measureViewport(page, 'mobile-375', 375, 812));
  #|         out.pages.push(rec);
  #|         await ctx.close();
  #|       }
  #|
  #|       // 3. Audit mars-3d/index.html (staged copy) if present
  #|       if (hasMars3d) {
  #|         const rec = makePageRec('mars-3d/index.html', false);
  #|         const ctx = await browser.newContext({ viewport: { width: 1280, height: 800 } });
  #|         const page = await ctx.newPage();
  #|         attach(ctx, page, rec);
  #|         await page.goto(`${baseUrl}/mars-3d/index.html`, { waitUntil: 'networkidle' });
  #|         await page.waitForTimeout(350);
  #|         const canvasOk = await page.evaluate(() => {
  #|           const c = document.getElementById('orrery-canvas');
  #|           const fb = document.getElementById('orrery-fallback');
  #|           return Boolean(c && !c.hidden && fb && fb.hidden);
  #|         });
  #|         if (!canvasOk) out.check_failures.push('mars-3d/index.html WebGL canvas not active');
  #|         rec.viewports.push(await measureViewport(page, 'desktop-1280', 1280, 800));
  #|         rec.viewports.push(await measureViewport(page, 'tablet-768', 768, 1024));
  #|         rec.viewports.push(await measureViewport(page, 'mobile-375', 375, 812));
  #|         out.pages.push(rec);
  #|         await ctx.close();
  #|       }
  #|
  #|       // 4. Audit play/index.html (happy path: 49/49 chunks + Enter World enabled)
  #|       {
  #|         const rec = makePageRec('play/index.html', false);
  #|         const ctx = await browser.newContext({ viewport: { width: 1280, height: 720 } });
  #|         const page = await ctx.newPage();
  #|         attach(ctx, page, rec);
  #|         await page.goto(`${baseUrl}/play/index.html`, { waitUntil: 'networkidle' });
  #|         await page.waitForFunction(
  #|           () => document.getElementById('hud-chunks')?.textContent?.trim() === '49 / 49',
  #|           { timeout: 25000 }
  #|         );
  #|         const playState = await page.evaluate(() => ({
  #|           chunks: document.getElementById('hud-chunks')?.textContent?.trim() || '',
  #|           btnDisabled: Boolean(document.getElementById('btn-play')?.disabled),
  #|           btnText: document.getElementById('btn-play')?.textContent?.trim() || '',
  #|         }));
  #|         if (playState.chunks !== '49 / 49' || playState.btnDisabled || playState.btnText !== 'Enter World') {
  #|           out.check_failures.push(`play/index.html happy path failed: ${JSON.stringify(playState)}`);
  #|         }
  #|         out.pages.push(rec);
  #|         await ctx.close();
  #|       }
  #|
  #|       // 5. Audit play/index.html WebGL2 failure recovery path
  #|       {
  #|         const rec = makePageRec('play/index.html#webgl2-recovery', false);
  #|         const ctx = await browser.newContext({ viewport: { width: 1280, height: 720 } });
  #|         await ctx.addInitScript(() => { HTMLCanvasElement.prototype.getContext = () => null; });
  #|         const page = await ctx.newPage();
  #|         ctx.on('request', (r) => rec.request_urls.push(r.url()));
  #|         ctx.on('response', (r) => rec.responses.push({ status: r.status(), url: r.url() }));
  #|         ctx.on('requestfailed', (r) => {
  #|           rec.request_urls.push(r.url());
  #|           rec.request_failures.push(`${r.url()} (${r.failure()?.errorText || 'failed'})`);
  #|         });
  #|         page.on('websocket', (ws) => rec.request_urls.push(ws.url()));
  #|         page.on('console', (m) => {
  #|           if (m.type() === 'error' && !m.text().includes('WebGL2 context unavailable')) {
  #|             rec.console_errors.push(m.text());
  #|           }
  #|         });
  #|         page.on('pageerror', (e) => rec.page_errors.push(String(e)));
  #|         await page.goto(`${baseUrl}/play/index.html`, { waitUntil: 'networkidle' });
  #|         await page.waitForTimeout(200);
  #|         const failState = await page.evaluate(() => {
  #|           const recEl = document.getElementById('play-error-recovery');
  #|           const link = recEl ? recEl.querySelector('a') : null;
  #|           return {
  #|             btnDisabled: Boolean(document.getElementById('btn-play')?.disabled),
  #|             recoveryVisible: recEl ? !recEl.classList.contains('hidden') : false,
  #|             recoveryLinkText: link?.textContent?.trim() || '',
  #|             recoveryLinkHref: link?.getAttribute('href') || '',
  #|           };
  #|         });
  #|         if (!(failState.btnDisabled && failState.recoveryVisible && failState.recoveryLinkText.includes('Back to SelûneCraft docs') && failState.recoveryLinkHref === '../selunecraft.html')) {
  #|           out.check_failures.push(`play/index.html WebGL2 recovery failed: ${JSON.stringify(failState)}`);
  #|         }
  #|         out.pages.push(rec);
  #|         await ctx.close();
  #|       }
  #|     } catch (err) {
  #|       out.fatal_error = err && err.stack ? err.stack : String(err);
  #|     } finally {
  #|       if (browser) { try { await browser.close(); } catch (_) {} }
  #|     }
  #|     onDone(JSON.stringify(out));
  #|   })();
  #| }

///|
extern "js" fn exit_process(code : Int) -> Unit =
  #| (code) => { process.exit(code); }
