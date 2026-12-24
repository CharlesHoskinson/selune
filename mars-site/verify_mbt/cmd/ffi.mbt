///|
/// Clean `extern "js"` FFI bindings for Node.js static HTTP server, `node --check`,
/// in-memory PNG canvas pixel decoder, and portable Playwright Chromium + WebGL2
/// verification of `mars-site/`. Zero temporary screenshot files written to disk.

///|
#external
type HttpServerHandle

///|
extern "js" fn resolve_mars_site_dir() -> String =
  #| () => {
  #|   const fs = require('node:fs');
  #|   const path = require('node:path');
  #|   const hasMars = (d) =>
  #|     fs.existsSync(path.join(d, 'index.html')) &&
  #|     fs.existsSync(path.join(d, 'js', 'mars-scene.js')) &&
  #|     fs.existsSync(path.join(d, 'vendor', 'three.module.min.js'));
  #|   const arg = process.argv[2];
  #|   if (arg && hasMars(path.resolve(arg))) return path.resolve(arg);
  #|   const candidates = [
  #|     path.resolve(process.cwd(), '..'),
  #|     path.resolve(process.cwd()),
  #|     path.resolve(process.cwd(), 'mars-site'),
  #|     path.resolve(__dirname, '..', '..', '..', '..', '..'),
  #|     path.resolve(__dirname, '..', '..', '..', '..'),
  #|   ];
  #|   for (const c of candidates) {
  #|     if (hasMars(c)) return c;
  #|   }
  #|   return path.resolve(process.cwd(), '..');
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
extern "js" fn run_playwright_mars_audit_ffi(
  base_url : String,
  tab_keys_json : String,
  on_done : (String) -> Unit,
) -> Unit =
  #| (baseUrl, tabKeysJson, onDone) => {
  #|   const fs = require('node:fs');
  #|   const path = require('node:path');
  #|   const os = require('node:os');
  #|   const zlib = require('node:zlib');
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
  #|     if (process.env.CHROMIUM_BIN && fs.existsSync(process.env.CHROMIUM_BIN)) return process.env.CHROMIUM_BIN;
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
  #|         for (const sub of ['chrome-linux64/chrome', 'chrome-linux-arm64/chrome', 'chrome-linux/chrome']) {
  #|           const full = path.join(root, e, sub);
  #|           if (fs.existsSync(full)) return full;
  #|         }
  #|       }
  #|     }
  #|     return undefined;
  #|   };
  #|
  #|   // Minimal in-memory 8-bit RGB/RGBA PNG pixel statistics (zero temp files)
  #|   const analyzePngBuffer = (buf) => {
  #|     if (buf.length < 8 || buf.readUInt32BE(0) !== 0x89504e47) {
  #|       throw new Error('Not a valid PNG buffer');
  #|     }
  #|     let pos = 8, width = 0, height = 0, bitDepth = 0, colorType = 0, interlace = 0;
  #|     const idats = [];
  #|     while (pos + 8 <= buf.length) {
  #|       const len = buf.readUInt32BE(pos);
  #|       const ctype = buf.toString('ascii', pos + 4, pos + 8);
  #|       const chunk = buf.subarray(pos + 8, pos + 8 + len);
  #|       pos += 12 + len;
  #|       if (ctype === 'IHDR') {
  #|         width = chunk.readUInt32BE(0);
  #|         height = chunk.readUInt32BE(4);
  #|         bitDepth = chunk[8];
  #|         colorType = chunk[9];
  #|         interlace = chunk[12];
  #|       } else if (ctype === 'IDAT') {
  #|         idats.push(chunk);
  #|       } else if (ctype === 'IEND') {
  #|         break;
  #|       }
  #|     }
  #|     if (bitDepth !== 8 || (colorType !== 2 && colorType !== 6) || interlace !== 0) {
  #|       throw new Error(`Unsupported PNG format depth=${bitDepth} type=${colorType} interlace=${interlace}`);
  #|     }
  #|     const bpp = colorType === 2 ? 3 : 4;
  #|     const stride = width * bpp;
  #|     const raw = zlib.inflateSync(Buffer.concat(idats));
  #|     const paeth = (a, b, c) => {
  #|       const p = a + b - c;
  #|       const pa = Math.abs(p - a), pb = Math.abs(p - b), pc = Math.abs(p - c);
  #|       return pa <= pb && pa <= pc ? a : (pb <= pc ? b : c);
  #|     };
  #|     let prev = new Uint8Array(stride);
  #|     let idx = 0;
  #|     const totalPx = width * height;
  #|     const step = totalPx > 4000 ? 4 : 1;
  #|     const lums = [];
  #|     const distinct = new Set();
  #|     let cR = 0, cG = 0, cB = 0, cN = 0;
  #|     let pxIndex = 0;
  #|     for (let y = 0; y < height; y++) {
  #|       const ftype = raw[idx++];
  #|       const row = new Uint8Array(stride);
  #|       for (let i = 0; i < stride; i++) row[i] = raw[idx++];
  #|       if (ftype === 1) {
  #|         for (let i = bpp; i < stride; i++) row[i] = (row[i] + row[i - bpp]) & 0xff;
  #|       } else if (ftype === 2) {
  #|         for (let i = 0; i < stride; i++) row[i] = (row[i] + prev[i]) & 0xff;
  #|       } else if (ftype === 3) {
  #|         for (let i = 0; i < stride; i++) {
  #|           const left = i >= bpp ? row[i - bpp] : 0;
  #|           row[i] = (row[i] + ((left + prev[i]) >> 1)) & 0xff;
  #|         }
  #|       } else if (ftype === 4) {
  #|         for (let i = 0; i < stride; i++) {
  #|           const left = i >= bpp ? row[i - bpp] : 0;
  #|           const up = prev[i];
  #|           const ul = i >= bpp ? prev[i - bpp] : 0;
  #|           row[i] = (row[i] + paeth(left, up, ul)) & 0xff;
  #|         }
  #|       }
  #|       for (let x = 0; x < width; x++) {
  #|         const r = row[x * bpp], g = row[x * bpp + 1], b = row[x * bpp + 2];
  #|         if (pxIndex % step === 0) {
  #|           lums.push(0.2126 * r + 0.7152 * g + 0.0722 * b);
  #|           distinct.add(((r >> 3) << 10) | ((g >> 3) << 5) | (b >> 3));
  #|         }
  #|         if (y < 6 && x < 6) { cR += r; cG += g; cB += b; cN += 1; }
  #|         pxIndex++;
  #|       }
  #|       prev = row;
  #|     }
  #|     const n = Math.max(1, lums.length);
  #|     const mean = lums.reduce((a, b) => a + b, 0) / n;
  #|     const variance = lums.reduce((a, v) => a + (v - mean) * (v - mean), 0) / n;
  #|     const stdLum = Math.round(Math.sqrt(variance) * 100) / 100;
  #|     const cn = Math.max(1, cN);
  #|     const cornerLum = Math.round(((0.2126 * (cR / cn) + 0.7152 * (cG / cn) + 0.0722 * (cB / cn)) / 255.0) * 10000) / 10000;
  #|     return { stdLum, distinct: distinct.size, cornerLum };
  #|   };
  #|
  #|   (async () => {
  #|     const tabKeys = JSON.parse(tabKeysJson);
  #|     const out = {
  #|       fatal_error: '',
  #|       webgl_backend: '',
  #|       console_errors: [],
  #|       page_errors: [],
  #|       request_failures: [],
  #|       responses: [],
  #|       request_urls: [],
  #|       hero_title: '',
  #|       header_exists: false,
  #|       header_backdrop: 'none',
  #|       webgl_active: false,
  #|       viewports: [],
  #|       canvas_pixels: null,
  #|       stale_sim: null,
  #|       check_failures: [],
  #|     };
  #|
  #|     const attach = (ctx, page, tag) => {
  #|       ctx.on('request', (r) => out.request_urls.push(r.url()));
  #|       ctx.on('response', (r) => out.responses.push({ status: r.status(), url: r.url() }));
  #|       ctx.on('requestfailed', (r) => {
  #|         out.request_urls.push(r.url());
  #|         out.request_failures.push(`[${tag}] ${r.url()} (${r.failure()?.errorText || 'failed'})`);
  #|       });
  #|       page.on('websocket', (ws) => out.request_urls.push(ws.url()));
  #|       page.on('console', (m) => { if (m.type() === 'error') out.console_errors.push(`[${tag}] ${m.text()}`); });
  #|       page.on('pageerror', (e) => out.page_errors.push(`[${tag}] ${String(e)}`));
  #|     };
  #|
  #|     const launchWebGLBrowser = async (pw) => {
  #|       const candidates = [
  #|         ['gpu-angle', ['--use-gl=angle', '--enable-webgl', '--ignore-gpu-blocklist']],
  #|         ['swiftshader', ['--use-gl=angle', '--use-angle=swiftshader', '--enable-unsafe-swiftshader', '--enable-webgl', '--ignore-gpu-blocklist']],
  #|       ];
  #|       for (const [name, args] of candidates) {
  #|         let b = null;
  #|         try {
  #|           b = await pw.chromium.launch({ headless: true, args });
  #|         } catch (_) {
  #|           const exe = resolveChromiumExe(pw);
  #|           const opts = { headless: true, args };
  #|           if (exe) opts.executablePath = exe;
  #|           b = await pw.chromium.launch(opts);
  #|         }
  #|         const pctx = await b.newContext({ viewport: { width: 640, height: 480 } });
  #|         const ppage = await pctx.newPage();
  #|         const hasGl = await ppage.evaluate(() => {
  #|           try {
  #|             const c = document.createElement('canvas');
  #|             const gl = c.getContext('webgl2') || c.getContext('webgl');
  #|             if (!gl) return false;
  #|             const dbg = gl.getExtension('WEBGL_debug_renderer_info');
  #|             const rend = dbg ? gl.getParameter(dbg.UNMASKED_RENDERER_WEBGL) : gl.getParameter(gl.RENDERER);
  #|             return Boolean(rend);
  #|           } catch { return false; }
  #|         });
  #|         await pctx.close();
  #|         if (hasGl) return { browser: b, backend: name };
  #|         await b.close();
  #|       }
  #|       throw new Error('Chromium failed to initialize WebGL on both GPU ANGLE and SwiftShader');
  #|     };
  #|
  #|     let browser = null;
  #|     try {
  #|       const pw = loadPlaywright();
  #|       const launched = await launchWebGLBrowser(pw);
  #|       browser = launched.browser;
  #|       out.webgl_backend = launched.backend;
  #|
  #|       // 1. Desktop 1280x800 Full Interactive & WebGL2 Audit
  #|       const ctx = await browser.newContext({ viewport: { width: 1280, height: 800 } });
  #|       const page = await ctx.newPage();
  #|       attach(ctx, page, 'desktop-1280');
  #|
  #|       await page.goto(`${baseUrl}/index.html`, { waitUntil: 'networkidle' });
  #|       await page.evaluate(() => (document.fonts ? document.fonts.ready : Promise.resolve()));
  #|       await page.waitForTimeout(450);
  #|
  #|       out.hero_title = (await page.locator('#hero-title').innerText()).trim();
  #|       const hdr = await page.evaluate(() => {
  #|         const h = document.getElementById('site-header');
  #|         const cs = h ? getComputedStyle(h) : null;
  #|         return { exists: Boolean(h), backdrop: cs ? (cs.backdropFilter || 'none') : 'none' };
  #|       });
  #|       out.header_exists = hdr.exists;
  #|       out.header_backdrop = hdr.backdrop;
  #|
  #|       const deskDims = await page.evaluate(() => ({
  #|         scrollW: document.documentElement.scrollWidth,
  #|         clientW: document.documentElement.clientWidth,
  #|       }));
  #|       out.viewports.push({ name: 'desktop-1280', scrollW: deskDims.scrollW, clientW: deskDims.clientW });
  #|
  #|       const fbHidden = await page.evaluate(() => Boolean(document.getElementById('orrery-fallback')?.hidden));
  #|       const canvasVisible = await page.locator('#orrery-canvas').isVisible();
  #|       out.webgl_active = canvasVisible && fbHidden;
  #|
  #|       const midBuf = await page.locator('#orrery-canvas').screenshot();
  #|       const midPx = analyzePngBuffer(midBuf);
  #|
  #|       // 2. Theme Toggle + Vellum Canvas + Reload Persistence
  #|       const initLabel = await page.locator('#theme-toggle').getAttribute('aria-label');
  #|       await page.locator('#theme-toggle').click();
  #|       await page.waitForTimeout(420);
  #|       const velAttr = await page.evaluate(() => document.documentElement.getAttribute('data-theme'));
  #|       const velLs = await page.evaluate(() => window.localStorage.getItem('mars-theme'));
  #|       const velPressed = await page.locator('#theme-toggle').getAttribute('aria-pressed');
  #|       const velLabel = await page.locator('#theme-toggle').getAttribute('aria-label');
  #|       const velBuf = await page.locator('#orrery-canvas').screenshot();
  #|       const velPx = analyzePngBuffer(velBuf);
  #|       out.canvas_pixels = {
  #|         mid_std_lum: midPx.stdLum,
  #|         mid_distinct: midPx.distinct,
  #|         mid_corner_lum: midPx.cornerLum,
  #|         vel_std_lum: velPx.stdLum,
  #|         vel_distinct: velPx.distinct,
  #|         vel_corner_lum: velPx.cornerLum,
  #|       };
  #|
  #|       await page.reload({ waitUntil: 'networkidle' });
  #|       await page.waitForTimeout(300);
  #|       const persistedAttr = await page.evaluate(() => document.documentElement.getAttribute('data-theme'));
  #|       await page.locator('#theme-toggle').click();
  #|       await page.waitForTimeout(300);
  #|       const restoredAttr = await page.evaluate(() => document.documentElement.getAttribute('data-theme'));
  #|       const restoredLabel = await page.locator('#theme-toggle').getAttribute('aria-label');
  #|       if (
  #|         initLabel !== 'Switch to Vellum' || velAttr !== 'vellum' || velLs !== 'vellum' ||
  #|         velPressed !== 'true' || velLabel !== 'Switch to Midnight' ||
  #|         persistedAttr !== 'vellum' || restoredAttr !== 'midnight' || restoredLabel !== 'Switch to Vellum'
  #|       ) {
  #|         out.check_failures.push(`Theme toggle/persistence mismatch: ${JSON.stringify({ initLabel, velAttr, velLs, velPressed, velLabel, persistedAttr, restoredAttr, restoredLabel })}`);
  #|       }
  #|
  #|       // 3. Dataset Switcher (Full 6-stat check + ArrowDown/ArrowUp keyboard nav)
  #|       const readSummary = () => page.evaluate(() => {
  #|         const res = {};
  #|         for (const dd of document.querySelectorAll('#dataset-summary dd[data-stat]')) {
  #|           res[dd.dataset.stat] = dd.textContent.trim();
  #|         }
  #|         res.node_count = document.querySelectorAll('#node-list button.node-item').length;
  #|         return res;
  #|       });
  #|       const eqObj = (a, b) => JSON.stringify(a) === JSON.stringify(b);
  #|       const expEscrow = { rows: '12', edges: '16', sources: '10 / 10', model_proofs: '4', impl_proofs: '1', outstanding: '3 typed OWED', node_count: 12 };
  #|       const expQueue = { rows: '10', edges: '22', sources: '1 / 18', model_proofs: '7', impl_proofs: '0', outstanding: '1 open refinement', node_count: 10 };
  #|       const s1 = await readSummary();
  #|       await page.locator('#dataset-switch button[data-dataset="token_escrow"]').focus();
  #|       await page.keyboard.press('ArrowDown');
  #|       await page.waitForTimeout(320);
  #|       const s2 = await readSummary();
  #|       await page.keyboard.press('ArrowUp');
  #|       await page.waitForTimeout(320);
  #|       const s3 = await readSummary();
  #|       if (!eqObj(s1, expEscrow) || !eqObj(s2, expQueue) || !eqObj(s3, expEscrow)) {
  #|         out.check_failures.push(`Dataset switcher parity failed: ${JSON.stringify({ s1, s2, s3 })}`);
  #|       }
  #|
  #|       // 4. Scope Filter & Level-Select Controls
  #|       const expLevels = { '1': [0, 1], '2': [0, 2], '3': [0, 3], all: [0, 1, 2, 3] };
  #|       for (const sc of ['1', '2', '3', 'all']) {
  #|         await page.locator(`#scope-filter button[data-scope="${sc}"]`).click();
  #|         await page.waitForTimeout(100);
  #|         const r = await page.evaluate(() => {
  #|           const btns = Array.from(document.querySelectorAll('#scope-filter button[data-scope]'));
  #|           return {
  #|             pressed: btns.filter((b) => b.getAttribute('aria-pressed') === 'true').map((b) => b.dataset.scope),
  #|             unpressed: btns.filter((b) => b.getAttribute('aria-pressed') === 'false').length,
  #|             levels: Array.from(new Set(Array.from(document.querySelectorAll('#node-list button.node-item[data-in-scope="true"]')).map((b) => Number(b.dataset.level)))).sort((a, b) => a - b),
  #|           };
  #|         });
  #|         if (!eqObj(r.pressed, [sc]) || r.unpressed !== 3 || !eqObj(r.levels, expLevels[sc])) {
  #|           out.check_failures.push(`Scope filter ${sc} failed: ${JSON.stringify(r)}`);
  #|         }
  #|       }
  #|       const lvlBtn = page.locator('button.level-select[data-level="2"]').first();
  #|       if ((await lvlBtn.count()) > 0) {
  #|         await lvlBtn.click();
  #|         await page.waitForTimeout(120);
  #|         const p2 = await page.locator('#scope-filter button[data-scope="2"]').getAttribute('aria-pressed');
  #|         if (p2 !== 'true') out.check_failures.push(`level-select[data-level=2] failed: ${p2}`);
  #|         await page.locator('#scope-filter button[data-scope="all"]').click();
  #|         await page.waitForTimeout(120);
  #|       } else {
  #|         out.check_failures.push('Missing button.level-select[data-level=2]');
  #|       }
  #|
  #|       // 5. Bidirectional Node Selection (UI <-> 3D Canvas + Escape + F7 separation)
  #|       await page.locator('#node-list button.node-item[data-node-id="LeanRuntime"]').click();
  #|       await page.waitForTimeout(80);
  #|       const trustSel = await page.evaluate(() => ({
  #|         id: document.getElementById('insp-id')?.textContent?.trim() || '',
  #|         proof: document.getElementById('insp-proof')?.textContent?.trim() || '',
  #|         detail: document.getElementById('insp-detail')?.textContent?.trim() || '',
  #|       }));
  #|       if (trustSel.id !== 'LeanRuntime' || trustSel.proof !== '\u2014' || !trustSel.detail.includes('77')) {
  #|         out.check_failures.push(`F7 trust row separation failed: ${JSON.stringify(trustSel)}`);
  #|       }
  #|       const consBtn = page.locator('#node-list button.node-item[data-node-id="Conservation"]');
  #|       await consBtn.click();
  #|       await page.waitForTimeout(120);
  #|       const uiSel = await page.evaluate(() => ({
  #|         bodyVisible: !document.getElementById('insp-body').hidden,
  #|         emptyHidden: document.getElementById('insp-empty').hidden,
  #|         id: document.getElementById('insp-id')?.textContent?.trim() || '',
  #|         state: document.getElementById('insp-state')?.textContent?.trim() || '',
  #|         proof: document.getElementById('insp-proof')?.textContent?.trim() || '',
  #|         covers: document.getElementById('insp-covers')?.textContent?.trim() || '',
  #|         hash: document.getElementById('insp-hash')?.textContent?.trim() || '',
  #|       }));
  #|       if (!uiSel.bodyVisible || !uiSel.emptyHidden || uiSel.id !== 'Conservation' || !uiSel.state.includes('discharged') || !uiSel.proof.includes('inv_conserved_holds') || !uiSel.covers.includes('ESC-001') || !uiSel.hash) {
  #|         out.check_failures.push(`UI node selection failed: ${JSON.stringify(uiSel)}`);
  #|       }
  #|       await consBtn.focus();
  #|       await page.keyboard.press('Escape');
  #|       await page.waitForTimeout(90);
  #|       const escClr = await page.evaluate(() => ({
  #|         bodyHidden: Boolean(document.getElementById('insp-body')?.hidden),
  #|         idEmpty: (document.getElementById('insp-id')?.textContent || '') === '',
  #|         hashEmpty: (document.getElementById('insp-hash')?.textContent || '') === '',
  #|       }));
  #|       if (!(escClr.bodyHidden && escClr.idEmpty && escClr.hashEmpty)) {
  #|         out.check_failures.push(`Escape from #node-list clear failed: ${JSON.stringify(escClr)}`);
  #|       }
  #|
  #|       await consBtn.click();
  #|       await page.waitForTimeout(80);
  #|       await page.evaluate(() => window.scrollTo({ top: 0, behavior: 'instant' }));
  #|       await page.waitForTimeout(120);
  #|       const box = await page.locator('#orrery-canvas').boundingBox();
  #|       await page.mouse.click(box.x + 8, box.y + 8);
  #|       await page.waitForTimeout(100);
  #|       const emptyClr = await page.evaluate(() => Boolean(document.getElementById('insp-body')?.hidden));
  #|       let hitPt = null, hoveredId = null;
  #|       for (let ry = 1; ry < 15 && !hitPt; ry++) {
  #|         for (let rx = 1; rx < 21 && !hitPt; rx++) {
  #|           const px = box.x + box.width * (rx / 21);
  #|           const py = box.y + box.height * (ry / 15);
  #|           await page.mouse.move(px, py);
  #|           hoveredId = await page.evaluate(() => document.querySelector('#node-list button.node-item[data-hovered="true"]')?.dataset?.nodeId || null);
  #|           if (hoveredId) hitPt = [px, py];
  #|         }
  #|       }
  #|       let canvasSel = null;
  #|       if (hitPt) {
  #|         if (!(await page.locator('#orrery-hover').innerText()).startsWith(hoveredId + ' ·')) {
  #|           out.check_failures.push('Hover caption did not identify the pointed-at body');
  #|         }
  #|         await page.mouse.click(hitPt[0], hitPt[1]);
  #|         await page.waitForTimeout(120);
  #|         canvasSel = await page.evaluate(() => ({
  #|           bodyVisible: !document.getElementById('insp-body').hidden,
  #|           id: document.getElementById('insp-id')?.textContent?.trim() || '',
  #|         }));
  #|       }
  #|       if (!emptyClr || !hitPt || !canvasSel || !canvasSel.bodyVisible || canvasSel.id !== hoveredId) {
  #|         out.check_failures.push(`3D canvas raycast click failed: emptyClr=${emptyClr} hovered=${hoveredId} sel=${JSON.stringify(canvasSel)}`);
  #|       }
  #|
  #|       // 6. Live WebCrypto SHA-256 Stale-Source Simulator (verified in pure MoonBit!)
  #|       const readSim = (nodeId) => page.evaluate((nid) => ({
  #|         statement: document.getElementById('sim-statement')?.value || '',
  #|         pinned: document.getElementById('sim-digest-pinned')?.textContent?.trim() || '',
  #|         current: document.getElementById('sim-digest-current')?.textContent?.trim() || '',
  #|         diagText: (document.querySelector('#sim-diagnostic code') || document.getElementById('sim-diagnostic'))?.textContent?.trim() || '',
  #|         isError: document.getElementById('sim-diagnostic')?.classList.contains('is-error') || false,
  #|         nodeStale: document.querySelector(`#node-list button[data-node-id="${nid}"]`)?.classList.contains('is-stale') || false,
  #|         srText: document.querySelector(`#node-list button[data-node-id="${nid}"] .visually-hidden`)?.textContent?.trim() || '',
  #|         resetHidden: Boolean(document.getElementById('btn-stale-reset')?.hidden),
  #|       }), nodeId);
  #|       const escInit = await readSim('Conservation');
  #|       const escInitDiag = JSON.parse(escInit.diagText || '{}');
  #|       await page.locator('#btn-stale-sim').click();
  #|       await page.waitForTimeout(420);
  #|       const escStale = await readSim('Conservation');
  #|       const escStaleDiag = JSON.parse(escStale.diagText || '{}');
  #|       await page.locator('#btn-stale-reset').click();
  #|       await page.waitForTimeout(250);
  #|       const escReset = await readSim('Conservation');
  #|       if (
  #|         escInitDiag.ok !== true || escStaleDiag.ok !== false ||
  #|         (escStaleDiag.diagnostics?.[0]?.code) !== 'stale-source' ||
  #|         (escStaleDiag.diagnostics?.[0]?.block) !== 'Conservation' ||
  #|         !escStale.isError || !escStale.nodeStale || !escStale.srText.includes('stale') ||
  #|         escReset.isError || escReset.nodeStale || !escReset.resetHidden
  #|       ) {
  #|         out.check_failures.push(`ESC-001 stale-source diagnostic behavior failed`);
  #|       }
  #|
  #|       await page.locator('#dataset-switch button[data-dataset="selune_commit_queue"]').click();
  #|       await page.waitForTimeout(300);
  #|       const selInit = await readSim('QueueImplementation');
  #|       await page.locator('#btn-stale-sim').click();
  #|       await page.waitForTimeout(400);
  #|       const selStale = await readSim('QueueImplementation');
  #|       const selStaleDiag = JSON.parse(selStale.diagText || '{}');
  #|       if (
  #|         (selStaleDiag.diagnostics?.[0]?.block) !== 'QueueImplementation' ||
  #|         (selStaleDiag.diagnostics?.[0]?.line) !== 181 ||
  #|         !selStale.nodeStale
  #|       ) {
  #|         out.check_failures.push(`SEL-005 stale-source diagnostic behavior failed`);
  #|       }
  #|       await page.locator('#btn-stale-reset').click();
  #|       await page.waitForTimeout(180);
  #|       await page.locator('#dataset-switch button[data-dataset="token_escrow"]').click();
  #|       await page.waitForTimeout(250);
  #|
  #|       out.stale_sim = {
  #|         esc_pinned: escInit.pinned,
  #|         esc_init: escInit.current,
  #|         esc_mut_stmt: escStale.statement,
  #|         esc_mut_digest: escStale.current,
  #|         esc_reset: escReset.current,
  #|         sel_init: selInit.current,
  #|         sel_mut_stmt: selStale.statement,
  #|         sel_mut_digest: selStale.current,
  #|       };
  #|
  #|       // Check the explorer against the compiler snapshots, including sources with no covering row.
  #|       const checkEvidence = async (p, keys) => {
  #|         const mode = p.locator('#evidence-mode');
  #|         const answer = p.locator('#evidence-answer');
  #|         for (const key of keys) {
  #|           const graph = await (await p.request.get(baseUrl + '/data/source/' + key + '.graph.json')).json();
  #|           await p.locator('#dataset-switch [data-dataset="' + key + '"]').click();
  #|           await mode.selectOption('source');
  #|           const sourcePicker = p.locator('#evidence-source');
  #|           for (const source of graph.sources) {
  #|             await sourcePicker.selectOption(source.label);
  #|             const expected = graph.rows.filter(row => row.covers?.some(pin =>
  #|               pin.uid === source.uid && pin.digest === source.digest)).map(row => row.id).sort();
  #|             const actual = await answer.locator('[data-evidence-row]').evaluateAll(buttons =>
  #|               buttons.map(button => button.dataset.evidenceRow).sort());
  #|             if (JSON.stringify(actual) !== JSON.stringify(expected) ||
  #|                 !(await answer.textContent()).includes(source.digest)) {
  #|               out.check_failures.push(key + '/' + source.label + ' source trace disagrees with the pinned graph');
  #|             }
  #|           }
  #|           await mode.selectOption('gaps');
  #|           const receipt = await (await p.request.get(baseUrl + '/data/source/' + key + '.audit.json')).json();
  #|           const expectedGaps = [...receipt.blockers].sort();
  #|           const actualGaps = await answer.locator('[data-evidence-row]').evaluateAll(buttons =>
  #|             buttons.map(button => button.dataset.evidenceRow).sort());
  #|           if (JSON.stringify(expectedGaps) !== JSON.stringify(actualGaps)) {
  #|             out.check_failures.push(key + ' release gap list disagrees with compiler snapshot');
  #|           }
  #|         }
  #|         await mode.selectOption('overview');
  #|         await p.locator('#dataset-switch [data-dataset="token_escrow"]').click();
  #|       };
  #|       await checkEvidence(page, ['token_escrow', 'selune_commit_queue']);
  #|       // The queue's open refinement cites a model row. Follow the edge, then reopen the saved view.
  #|       await page.locator('#dataset-switch [data-dataset="selune_commit_queue"]').click();
  #|       await page.locator('#evidence-mode').selectOption('source');
  #|       await page.locator('#evidence-source').selectOption('SEL-005');
  #|       await page.locator('#evidence-answer [data-evidence-row="QueueImplementation"]').click();
  #|       const deepLink = await page.locator('#evidence-permalink').getAttribute('href');
  #|       await page.locator('#evidence-relations [data-evidence-row="CombinedSafety"]').click();
  #|       if ((await page.locator('#insp-id').innerText()) !== 'CombinedSafety') {
  #|         out.check_failures.push('Queue implementation reference did not open its model row');
  #|       }
  #|       await page.goto(deepLink);
  #|       await page.waitForSelector('#orrery-stage[data-renderer]');
  #|       if ((await page.locator('#evidence-mode').inputValue()) !== 'source' ||
  #|           (await page.locator('#evidence-source').inputValue()) !== 'SEL-005' ||
  #|           (await page.locator('#insp-id').innerText()) !== 'QueueImplementation' ||
  #|           !(await page.locator('#insp-state').innerText()).includes('open') ||
  #|           !(await page.locator('#orrery-status').innerText()).includes('QueueImplementation · Level 3 · open')) {
  #|         out.check_failures.push('Permalink lost the source, row, or proof scope on reload');
  #|       }
  #|       await page.locator('#dataset-switch [data-dataset="token_escrow"]').click();
  #|
  #|       // A trailing space changes a source digest. Only rows pinning that source go stale.
  #|       for (const [key, source, expected] of [
  #|         ['token_escrow', 'ESC-006', ['Conservation']], ['selune_commit_queue', 'SEL-001', []]
  #|       ]) {
  #|         await page.locator('#dataset-switch [data-dataset="' + key + '"]').click();
  #|         await page.locator('#evidence-mode').selectOption('source');
  #|         await page.locator('#evidence-source').selectOption(source);
  #|         if ((await page.locator('#sim-source').inputValue()) !== source) {
  #|           out.check_failures.push(source + ' trace and simulator disagree on the selected source');
  #|         }
  #|         const input = page.locator('#sim-statement');
  #|         const original = await input.inputValue();
  #|         await input.fill(original + ' ');
  #|         await page.waitForFunction(() => document.querySelector('#sim-digest-current').textContent !==
  #|           document.querySelector('#sim-digest-pinned').textContent);
  #|         const stale = await page.locator('#node-list .is-stale').evaluateAll(rows => rows.map(row => row.dataset.nodeId));
  #|         if (JSON.stringify(stale) !== JSON.stringify(expected)) out.check_failures.push(source + ' stale row set is wrong');
  #|         await page.locator('#sim-reset').click();
  #|         await page.waitForFunction(() => document.querySelector('#sim-digest-current').textContent ===
  #|           document.querySelector('#sim-digest-pinned').textContent);
  #|         if ((await input.inputValue()) !== original || await page.locator('#node-list .is-stale').count()) {
  #|           out.check_failures.push(source + ' did not return to its original binding');
  #|         }
  #|       }
  #|       await page.locator('#dataset-switch [data-dataset="token_escrow"]').click();
  #|       // Deliberately corrupt one audit response. Only that module must lose proof credit.
  #|       const badAuditContext = await browser.newContext();
  #|       try {
  #|         await badAuditContext.route('**/token_escrow.audit.json', route =>
  #|           route.fulfill({contentType: 'application/json', body: '{"release_ready":true}'}));
  #|         const auditPage = await badAuditContext.newPage();
  #|         await auditPage.goto(baseUrl, { waitUntil: 'networkidle' });
  #|         await auditPage.locator('#node-list [data-node-id="Conservation"]').click();
  #|         if (!/unknown|unavailable/i.test(await auditPage.locator('#insp-state').innerText()) ||
  #|             /^(4|0)$/.test(await auditPage.locator('[data-stat="model_proofs"]').innerText())) {
  #|           out.check_failures.push('A corrupted audit receipt received proof credit');
  #|         }
  #|         await auditPage.locator('#dataset-switch [data-dataset="selune_commit_queue"]').click();
  #|         if ((await auditPage.locator('[data-stat="model_proofs"]').innerText()) !== '7') {
  #|           out.check_failures.push('A corrupted escrow receipt changed the independent queue results');
  #|         }
  #|       } finally { await badAuditContext.close(); }
  #|
  #|       // The walkthrough drives the same live graph and digest simulator.
  #|       const chapter = (id) => page.locator(`#story-panel [data-story-step="${id}"]`);
  #|       await page.locator('#cta-walkthrough').click();
  #|       if ((await chapter('source').getAttribute('aria-current')) !== 'step' ||
  #|           (await page.locator('#insp-id').innerText()) !== 'Conservation') {
  #|         out.check_failures.push('The hero walkthrough action did not select the real source binding');
  #|       }
  #|       await page.locator('#story-next').click();
  #|       if ((await chapter('search').getAttribute('aria-current')) !== 'step' ||
  #|           (await page.locator('#scope-filter [data-scope="1"]').getAttribute('aria-pressed')) !== 'true') {
  #|         out.check_failures.push('The walkthrough did not frame Level 1 for bounded search');
  #|       }
  #|       await chapter('change').click();
  #|       await page.waitForFunction(() => document.querySelector('[data-node-id="Conservation"].is-stale'));
  #|       await page.locator('#dataset-switch [data-dataset="selune_commit_queue"]').click();
  #|       await page.waitForFunction(() => document.querySelector('[data-node-id="QueueImplementation"].is-stale'));
  #|       if ((await chapter('change').getAttribute('aria-current')) !== 'step') {
  #|         out.check_failures.push('Switching modules lost the current walkthrough chapter');
  #|       }
  #|       await page.locator('#story-prev').click();
  #|       await page.waitForFunction(() => !document.querySelector('[data-node-id="QueueImplementation"].is-stale'));
  #|       await page.locator('#story-exit').click();
  #|       if ((await page.locator('#story-panel [aria-current="step"]').count()) !== 0 ||
  #|           (await page.locator('#scope-filter [data-scope="all"]').getAttribute('aria-pressed')) !== 'true') {
  #|         out.check_failures.push('Exiting the walkthrough did not restore the manual explorer');
  #|       }
  #|
  #|       // 7. Interactive Stage / Grammar Tabs (all 6 tabs + Home/ArrowRight keyboard nav)
  #|       for (const key of tabKeys) {
  #|         await page.locator(`#grammar-tabs button.grammar-tab[data-tab="${key}"]`).click();
  #|         await page.waitForTimeout(50);
  #|         const tr = await page.evaluate((k) => ({
  #|           selected: document.querySelector(`#grammar-tabs button.grammar-tab[data-tab="${k}"]`)?.getAttribute('aria-selected'),
  #|           panels: Array.from(document.querySelectorAll('.grammar-panel')).filter((p) => !p.hidden).map((p) => p.id),
  #|         }), key);
  #|         if (tr.selected !== 'true' || !eqObj(tr.panels, [`panel-${key}`])) {
  #|           out.check_failures.push(`Grammar tab ${key} failed: ${JSON.stringify(tr)}`);
  #|         }
  #|       }
  #|       await page.locator('#grammar-tabs button.grammar-tab[data-tab="trust"]').focus();
  #|       await page.keyboard.press('Home');
  #|       await page.waitForTimeout(50);
  #|       const kbHome = await page.evaluate(() => document.querySelector('#grammar-tabs button.grammar-tab[aria-selected="true"]')?.dataset?.tab);
  #|       await page.keyboard.press('ArrowRight');
  #|       await page.waitForTimeout(50);
  #|       const kbRight = await page.evaluate(() => document.querySelector('#grammar-tabs button.grammar-tab[aria-selected="true"]')?.dataset?.tab);
  #|       if (kbHome !== 'module' || kbRight !== 'quint') {
  #|         out.check_failures.push(`Grammar tabs keyboard nav failed: home=${kbHome} right=${kbRight}`);
  #|       }
  #|
  #|       // 8. Copy Button Feedback (real clipboard + #announcer)
  #|       const firstCopy = page.locator('button.copy-btn').first();
  #|       await firstCopy.scrollIntoViewIfNeeded();
  #|       await firstCopy.click();
  #|       await page.waitForTimeout(140);
  #|       const copyOk = await page.evaluate(() => {
  #|         const btn = document.querySelector('button.copy-btn');
  #|         return btn ? {
  #|           okText: btn.textContent.trim(),
  #|           okClass: btn.classList.contains('is-copied'),
  #|           announcer: document.getElementById('announcer')?.textContent?.trim() || '',
  #|         } : null;
  #|       });
  #|       if (!copyOk || !copyOk.okText.includes('Copied') || !copyOk.okClass || copyOk.announcer !== 'Copied') {
  #|         out.check_failures.push(`Copy button feedback failed: ${JSON.stringify(copyOk)}`);
  #|       }
  #|       await ctx.close();
  #|
  #|       // 9. Fresh Tablet Load (768x1024)
  #|       {
  #|         const ctxTab = await browser.newContext({ viewport: { width: 768, height: 1024 } });
  #|         const pTab = await ctxTab.newPage();
  #|         attach(ctxTab, pTab, 'tablet-768');
  #|         await pTab.goto(`${baseUrl}/index.html`, { waitUntil: 'networkidle' });
  #|         await pTab.waitForTimeout(300);
  #|         const d = await pTab.evaluate(() => ({ scrollW: document.documentElement.scrollWidth, clientW: document.documentElement.clientWidth }));
  #|         out.viewports.push({ name: 'tablet-768', scrollW: d.scrollW, clientW: d.clientW });
  #|         await ctxTab.close();
  #|       }
  #|
  #|       // 10. Fresh Mobile Load (375x812)
  #|       {
  #|         const ctxMob = await browser.newContext({ viewport: { width: 375, height: 812 } });
  #|         const pMob = await ctxMob.newPage();
  #|         attach(ctxMob, pMob, 'mobile-375');
  #|         await pMob.goto(`${baseUrl}/index.html`, { waitUntil: 'networkidle' });
  #|         await pMob.evaluate(() => (document.fonts ? document.fonts.ready : Promise.resolve()));
  #|         await pMob.waitForTimeout(350);
  #|         const d = await pMob.evaluate(() => ({ scrollW: document.documentElement.scrollWidth, clientW: document.documentElement.clientWidth }));
  #|         out.viewports.push({ name: 'mobile-375', scrollW: d.scrollW, clientW: d.clientW });
  #|         await ctxMob.close();
  #|       }
  #|
  #|       // 11. execCommand Fallback + Focus Restore
  #|       {
  #|         const ctxExec = await browser.newContext({ viewport: { width: 1280, height: 800 } });
  #|         await ctxExec.addInitScript(() => {
  #|           Object.defineProperty(navigator, 'clipboard', { configurable: true, value: { writeText: () => Promise.reject(new Error('denied')) } });
  #|           Document.prototype.execCommand = (cmd) => cmd === 'copy';
  #|         });
  #|         const pExec = await ctxExec.newPage();
  #|         attach(ctxExec, pExec, 'execCommand-fallback');
  #|         await pExec.goto(`${baseUrl}/index.html`, { waitUntil: 'networkidle' });
  #|         await pExec.waitForTimeout(180);
  #|         const btn = pExec.locator('button.copy-btn').first();
  #|         await btn.scrollIntoViewIfNeeded();
  #|         await btn.focus();
  #|         await btn.click();
  #|         await pExec.waitForTimeout(140);
  #|         const er = await pExec.evaluate(() => {
  #|           const b = document.querySelector('button.copy-btn');
  #|           return {
  #|             okText: b ? b.textContent.trim() : '',
  #|             okClass: b ? b.classList.contains('is-copied') : false,
  #|             announcer: document.getElementById('announcer')?.textContent?.trim() || '',
  #|             textareas: document.querySelectorAll('textarea').length,
  #|             focusRestored: document.activeElement === b,
  #|           };
  #|         });
  #|         if (!er.okText.includes('Copied') || !er.okClass || er.announcer !== 'Copied' || er.textareas !== 1 || !er.focusRestored) {
  #|           out.check_failures.push(`execCommand fallback failed: ${JSON.stringify(er)}`);
  #|         }
  #|         await ctxExec.close();
  #|       }
  #|
  #|       // 12. WebGL-Unavailable + Clipboard-Denied Graceful Fallback
  #|       {
  #|         const ctxFb = await browser.newContext({ viewport: { width: 1280, height: 800 } });
  #|         await ctxFb.addInitScript(() => {
  #|           HTMLCanvasElement.prototype.getContext = () => null;
  #|           Object.defineProperty(navigator, 'clipboard', { configurable: true, value: { writeText: () => Promise.reject(new Error('denied')) } });
  #|           Document.prototype.execCommand = () => false;
  #|         });
  #|         const pFb = await ctxFb.newPage();
  #|         attach(ctxFb, pFb, 'webgl-fallback');
  #|         await pFb.goto(`${baseUrl}/index.html`, { waitUntil: 'networkidle' });
  #|         await pFb.waitForTimeout(180);
  #|         const fb = await pFb.evaluate(() => ({
  #|           canvasHidden: Boolean(document.getElementById('orrery-canvas')?.hidden),
  #|           fallbackVisible: !document.getElementById('orrery-fallback')?.hidden,
  #|           statusText: document.getElementById('orrery-status')?.textContent?.trim() || '',
  #|           nodeCount: document.querySelectorAll('#node-list button.node-item').length,
  #|         }));
  #|         await pFb.locator('#node-list button.node-item[data-node-id="Conservation"]').click();
  #|         await pFb.waitForTimeout(70);
  #|         const inspOk = (await pFb.locator('#insp-id').innerText()).trim() === 'Conservation';
  #|         await checkEvidence(pFb, ['selune_commit_queue']);
  #|         const fbCopy = pFb.locator('button.copy-btn').first();
  #|         await fbCopy.scrollIntoViewIfNeeded();
  #|         await fbCopy.click();
  #|         await pFb.waitForTimeout(140);
  #|         const fc = await pFb.evaluate(() => {
  #|           const b = document.querySelector('button.copy-btn');
  #|           return {
  #|             failText: b ? b.textContent.trim() : '',
  #|             failClass: b ? b.classList.contains('is-error') : false,
  #|             announcer: document.getElementById('announcer')?.textContent?.trim() || '',
  #|             textareas: document.querySelectorAll('textarea').length,
  #|           };
  #|         });
  #|         if (!fb.canvasHidden || !fb.fallbackVisible || !fb.statusText.includes('WebGL unavailable') || fb.nodeCount !== 12 || !inspOk || !fc.failText.includes('Copy failed') || !fc.failClass || fc.announcer !== 'Copy failed' || fc.textareas !== 1) {
  #|           out.check_failures.push(`WebGL/clipboard fallback failed: ${JSON.stringify({ fb, inspOk, fc })}`);
  #|         }
  #|         await ctxFb.close();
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
