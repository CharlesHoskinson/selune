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
extern "js" fn has_cli_flag_ffi(flag : String) -> Bool =
  #| (flag) => process.argv.slice(2).includes(flag)

///|
extern "js" fn resolve_fixtures_dir(site_dir : String) -> String =
  #| (siteDir) => {
  #|   const path = require('node:path');
  #|   return path.join(siteDir, 'verify_mbt', 'fixtures');
  #| }

///|
extern "js" fn read_file_rel_ffi(
  root_dir : String,
  rel_path : String,
) -> String =
  #| (rootDir, relPath) => {
  #|   const fs = require('node:fs');
  #|   const path = require('node:path');
  #|   return fs.readFileSync(path.join(rootDir, relPath), 'utf8');
  #| }

///|
extern "js" fn discover_lab_subdirs_ffi(root_dir : String) -> String =
  #| (rootDir) => {
  #|   const fs = require('node:fs');
  #|   const path = require('node:path');
  #|   const found = [];
  #|   if (!fs.existsSync(rootDir)) return '[]';
  #|   for (const entry of fs.readdirSync(rootDir, { withFileTypes: true })) {
  #|     if (!entry.isDirectory()) continue;
  #|     if (fs.existsSync(path.join(rootDir, entry.name, 'index.html'))) {
  #|       found.push(entry.name);
  #|     }
  #|   }
  #|   found.sort();
  #|   return JSON.stringify(found);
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
  on_ready : (HttpServerHandle, Int32, String) -> Unit,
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
  #|     '.jpg': 'image/jpeg',
  #|     '.jpeg': 'image/jpeg',
  #|     '.webp': 'image/webp',
  #|     '.svg': 'image/svg+xml',
  #|     '.wasm': 'application/wasm',
  #|     '.woff2': 'font/woff2',
  #|     '.txt': 'text/plain; charset=utf-8',
  #|     '.ico': 'image/x-icon',
  #|     '.glb': 'model/gltf-binary',
  #|     '.mp3': 'audio/mpeg',
  #|     '.ogg': 'audio/ogg',
  #|     '.wav': 'audio/wav',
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
  #|       if (rel === '/favicon.ico' && !fs.existsSync(target)) {
  #|         res.writeHead(204);
  #|         res.end();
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
  lab_pages_json : String,
  has_mars_3d : Bool,
  on_done : (String) -> Unit,
) -> Unit =
  #| (baseUrl, docPagesJson, labPagesJson, hasMars3d, onDone) => {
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
  #|   (async () => {
  #|     const docPages = JSON.parse(docPagesJson);
  #|     const labPages = JSON.parse(labPagesJson);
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
  #|       const makePageRec = (rel, isDoc, isLab = false) => ({
  #|         page: rel,
  #|         is_doc_page: isDoc,
  #|         is_lab_page: isLab,
  #|         console_errors: [],
  #|         page_errors: [],
  #|         request_failures: [],
  #|         responses: [],
  #|         request_urls: [],
  #|         viewports: [],
  #|         broken_imgs: [],
  #|         broken_links: [],
  #|         lab_contrast: [],
  #|         svg_visual: null,
  #|         header_backdrop: 'none',
  #|         bad_icons: 0,
  #|         mobile_header_var_ok: true,
  #|       });
  #|
  #|       const attachCspListener = async (ctx) => {
  #|         await ctx.addInitScript(() => {
  #|           window.__seluneCspViolations = [];
  #|           document.addEventListener('securitypolicyviolation', (e) => {
  #|             window.__seluneCspViolations.push(`${e.violatedDirective || 'csp'}:${e.blockedURI || 'inline'}`);
  #|           });
  #|         });
  #|       };
  #|
  #|       const measureSvgVisualSnapshot = async (page, themeLabel, vpLabel) => {
  #|         return await page.evaluate(({ theme, vp }) => {
  #|           const details = [];
  #|           const pushDetail = (msg) => { if (details.length < 16) details.push(msg); };
  #|
  #|           // Document-wide duplicate DOM IDs (G5)
  #|           const docIdCounts = new Map();
  #|           for (const el of document.querySelectorAll('[id]')) {
  #|             const id = el.getAttribute('id');
  #|             if (!id) continue;
  #|             docIdCounts.set(id, (docIdCounts.get(id) || 0) + 1);
  #|           }
  #|           let duplicateDomIds = 0;
  #|           for (const [id, cnt] of docIdCounts.entries()) {
  #|             if (cnt > 1) {
  #|               duplicateDomIds++;
  #|               pushDetail(`${theme}/${vp} dup-id:#${id}(x${cnt})`);
  #|             }
  #|           }
  #|
  #|           const cspList = Array.isArray(window.__seluneCspViolations) ? window.__seluneCspViolations : [];
  #|           for (const v of cspList) pushDetail(`${theme}/${vp} csp:${v}`);
  #|
  #|           const svgs = Array.from(document.querySelectorAll('.svg-viewport svg'));
  #|           let svgCount = 0;
  #|           let reflowSvgCount = 0;
  #|           let textCount = 0;
  #|           let badViewboxCount = 0;
  #|           let nonUniformAspectCount = 0;
  #|           let shrunkReflowSvgCount = 0;
  #|           let minSvgScale = Infinity;
  #|           let minEffectiveFontPx = Infinity;
  #|           let tinyTextCount = 0;
  #|           let svgTextOverlaps = 0;
  #|           let svgClippedTexts = 0;
  #|           let brokenSvgRefs = 0;
  #|           let missingRoleOrTitle = 0;
  #|
  #|           const urlAttrs = ['marker-start', 'marker-mid', 'marker-end', 'fill', 'stroke', 'clip-path', 'mask', 'filter', 'style'];
  #|           const urlRe = /url\(\s*['"]?#([^'")\s]+)['"]?\s*\)/g;
  #|
  #|           for (let idx = 0; idx < svgs.length; idx++) {
  #|             const svg = svgs[idx];
  #|             const csSvg = getComputedStyle(svg);
  #|             if (csSvg.display === 'none' || csSvg.visibility === 'hidden') continue;
  #|             svgCount++;
  #|             const svgId = svg.getAttribute('data-cat-id') || svg.getAttribute('id') || `svg#${idx}`;
  #|             const isReflow = svg.getAttribute('data-sf-reflow') === '1';
  #|             if (isReflow) reflowSvgCount++;
  #|
  #|             // G1: viewBox & getScreenCTM()
  #|             const vbRaw = svg.getAttribute('viewBox') || '';
  #|             const vbNums = vbRaw.trim().split(/[\s,]+/).map(Number);
  #|             const vbOk = vbNums.length === 4 && vbNums.every(Number.isFinite) && vbNums[2] > 0 && vbNums[3] > 0;
  #|             const ctm = typeof svg.getScreenCTM === 'function' ? svg.getScreenCTM() : null;
  #|             const ctmOk = Boolean(ctm && Number.isFinite(ctm.a) && Number.isFinite(ctm.d) && ctm.a > 0 && ctm.d > 0);
  #|             if (!vbOk || !ctmOk) {
  #|               badViewboxCount++;
  #|               pushDetail(`${theme}/${vp} ${svgId} invalid viewBox="${vbRaw}" or CTM`);
  #|             } else {
  #|               const scale = Math.min(ctm.a, ctm.d);
  #|               if (scale < minSvgScale) minSvgScale = scale;
  #|               if (Math.abs(ctm.a - ctm.d) >= 0.01) {
  #|                 nonUniformAspectCount++;
  #|                 pushDetail(`${theme}/${vp} ${svgId} aspect a=${ctm.a.toFixed(3)} d=${ctm.d.toFixed(3)}`);
  #|               }
  #|               if (isReflow && (ctm.a < 0.99 || ctm.d < 0.99)) {
  #|                 shrunkReflowSvgCount++;
  #|                 pushDetail(`${theme}/${vp} ${svgId} reflow scale=${scale.toFixed(3)} < 0.99`);
  #|               }
  #|             }
  #|
  #|             // G5: role="img" + non-empty <title>, plus SVG-internal reference integrity
  #|             const titleEl = svg.querySelector('title');
  #|             const hasTitle = Boolean(titleEl && (titleEl.textContent || '').trim().length > 0);
  #|             if (svg.getAttribute('role') !== 'img' || !hasTitle) {
  #|               missingRoleOrTitle++;
  #|               pushDetail(`${theme}/${vp} ${svgId} missing role=img or <title>`);
  #|             }
  #|             const svgIdSet = new Set();
  #|             const svgNodes = [svg, ...Array.from(svg.querySelectorAll('*'))];
  #|             for (const n of svgNodes) {
  #|               const nid = n.getAttribute('id');
  #|               if (nid) svgIdSet.add(nid);
  #|             }
  #|             const checkRef = (refId, kind) => {
  #|               if (!refId) return;
  #|               if (!svgIdSet.has(refId)) {
  #|                 brokenSvgRefs++;
  #|                 pushDetail(`${theme}/${vp} ${svgId} broken ${kind}="#${refId}"`);
  #|               }
  #|             };
  #|             for (const n of svgNodes) {
  #|               for (const attr of urlAttrs) {
  #|                 const val = n.getAttribute(attr);
  #|                 if (!val || !val.includes('#')) continue;
  #|                 urlRe.lastIndex = 0;
  #|                 let m;
  #|                 while ((m = urlRe.exec(val)) !== null) {
  #|                   checkRef(m[1], attr);
  #|                 }
  #|               }
  #|               for (const hAttr of ['href', 'xlink:href']) {
  #|                 const hVal = n.getAttribute(hAttr);
  #|                 if (hVal && hVal.startsWith('#')) {
  #|                   checkRef(hVal.slice(1), hAttr);
  #|                 }
  #|               }
  #|               for (const aAttr of ['aria-labelledby', 'aria-describedby']) {
  #|                 const aVal = n.getAttribute(aAttr);
  #|                 if (!aVal) continue;
  #|                 for (const tok of aVal.trim().split(/\s+/)) {
  #|                   if (tok) checkRef(tok, aAttr);
  #|                 }
  #|               }
  #|             }
  #|
  #|             // G2, G3, G4: visible <text> font size, clipping, and pairwise overlap
  #|             const svgRect = svg.getBoundingClientRect();
  #|             const sfBoxMap = new Map();
  #|             for (const boxEl of svg.querySelectorAll('[data-sf-id]')) {
  #|               const sid = boxEl.getAttribute('data-sf-id');
  #|               if (sid) sfBoxMap.set(sid, boxEl.getBoundingClientRect());
  #|             }
  #|             const textBoxes = [];
  #|             for (const t of svg.querySelectorAll('text')) {
  #|               const tcs = getComputedStyle(t);
  #|               if (tcs.display === 'none' || tcs.visibility === 'hidden' || parseFloat(tcs.opacity) === 0) continue;
  #|               const label = (t.textContent || '').trim();
  #|               if (!label) continue;
  #|               const tr = t.getBoundingClientRect();
  #|               if (tr.width <= 0 || tr.height <= 0) continue;
  #|               textCount++;
  #|
  #|               const compPx = parseFloat(tcs.fontSize) || 0;
  #|               const tCtm = typeof t.getScreenCTM === 'function' ? t.getScreenCTM() : ctm;
  #|               const tScale = tCtm ? Math.hypot(tCtm.a, tCtm.b) : 1;
  #|               const effPx = compPx * tScale;
  #|               if (effPx < minEffectiveFontPx) minEffectiveFontPx = effPx;
  #|               if (effPx < 11.5) {
  #|                 tinyTextCount++;
  #|                 pushDetail(`${theme}/${vp} ${svgId} tiny-text '${label.slice(0, 20)}' ${effPx.toFixed(2)}px`);
  #|               }
  #|
  #|               const clippedOuter =
  #|                 tr.left < svgRect.left - 2.0 ||
  #|                 tr.right > svgRect.right + 2.0 ||
  #|                 tr.top < svgRect.top - 2.0 ||
  #|                 tr.bottom > svgRect.bottom + 2.0;
  #|               let clippedInner = false;
  #|               const inId = t.getAttribute('data-sf-in');
  #|               if (inId && sfBoxMap.has(inId)) {
  #|                 const br = sfBoxMap.get(inId);
  #|                 clippedInner =
  #|                   tr.left < br.left - 2.0 ||
  #|                   tr.right > br.right + 2.0 ||
  #|                   tr.top < br.top - 2.0 ||
  #|                   tr.bottom > br.bottom + 2.0;
  #|               }
  #|               if (clippedOuter || clippedInner) {
  #|                 svgClippedTexts++;
  #|                 pushDetail(`${theme}/${vp} ${svgId} clipped '${label.slice(0, 20)}'`);
  #|               }
  #|               textBoxes.push({ el: t, rect: tr, label: label.slice(0, 18) });
  #|             }
  #|
  #|             for (let i = 0; i < textBoxes.length; i++) {
  #|               for (let j = i + 1; j < textBoxes.length; j++) {
  #|                 const a = textBoxes[i];
  #|                 const b = textBoxes[j];
  #|                 if (a.el.contains(b.el) || b.el.contains(a.el)) continue;
  #|                 const ox = Math.min(a.rect.right, b.rect.right) - Math.max(a.rect.left, b.rect.left);
  #|                 const oy = Math.min(a.rect.bottom, b.rect.bottom) - Math.max(a.rect.top, b.rect.top);
  #|                 if (ox > 1.0 && oy > 1.0) {
  #|                   svgTextOverlaps++;
  #|                   pushDetail(`${theme}/${vp} ${svgId} overlap '${a.label}'&'${b.label}' (${ox.toFixed(1)}x${oy.toFixed(1)}px)`);
  #|                 }
  #|               }
  #|             }
  #|           }
  #|
  #|           return {
  #|             svg_count: svgCount,
  #|             reflow_svg_count: reflowSvgCount,
  #|             text_count: textCount,
  #|             bad_viewbox_count: badViewboxCount,
  #|             non_uniform_aspect_count: nonUniformAspectCount,
  #|             shrunk_reflow_svg_count: shrunkReflowSvgCount,
  #|             min_svg_scale: Number.isFinite(minSvgScale) ? minSvgScale : 1.0,
  #|             min_effective_font_px: Number.isFinite(minEffectiveFontPx) ? minEffectiveFontPx : 0.0,
  #|             tiny_text_count: tinyTextCount,
  #|             svg_text_overlaps: svgTextOverlaps,
  #|             svg_clipped_texts: svgClippedTexts,
  #|             duplicate_dom_ids: duplicateDomIds,
  #|             broken_svg_refs: brokenSvgRefs,
  #|             csp_violations: cspList.length,
  #|             missing_role_or_title: missingRoleOrTitle,
  #|             details,
  #|           };
  #|         }, { theme: themeLabel, vp: vpLabel });
  #|       };
  #|
  #|       const mergeSvgVisual = (acc, snap) => {
  #|         if (!acc) return snap;
  #|         const details = acc.details.slice();
  #|         for (const d of snap.details) {
  #|           if (details.length < 16 && !details.includes(d)) details.push(d);
  #|         }
  #|         const minScale =
  #|           acc.svg_count === 0 ? snap.min_svg_scale :
  #|           snap.svg_count === 0 ? acc.min_svg_scale :
  #|           Math.min(acc.min_svg_scale, snap.min_svg_scale);
  #|         const minFont =
  #|           acc.text_count === 0 ? snap.min_effective_font_px :
  #|           snap.text_count === 0 ? acc.min_effective_font_px :
  #|           Math.min(acc.min_effective_font_px, snap.min_effective_font_px);
  #|         return {
  #|           svg_count: Math.max(acc.svg_count, snap.svg_count),
  #|           reflow_svg_count: Math.max(acc.reflow_svg_count, snap.reflow_svg_count),
  #|           text_count: Math.max(acc.text_count, snap.text_count),
  #|           bad_viewbox_count: Math.max(acc.bad_viewbox_count, snap.bad_viewbox_count),
  #|           non_uniform_aspect_count: Math.max(acc.non_uniform_aspect_count, snap.non_uniform_aspect_count),
  #|           shrunk_reflow_svg_count: Math.max(acc.shrunk_reflow_svg_count, snap.shrunk_reflow_svg_count),
  #|           min_svg_scale: minScale,
  #|           min_effective_font_px: minFont,
  #|           tiny_text_count: Math.max(acc.tiny_text_count, snap.tiny_text_count),
  #|           svg_text_overlaps: Math.max(acc.svg_text_overlaps, snap.svg_text_overlaps),
  #|           svg_clipped_texts: Math.max(acc.svg_clipped_texts, snap.svg_clipped_texts),
  #|           duplicate_dom_ids: Math.max(acc.duplicate_dom_ids, snap.duplicate_dom_ids),
  #|           broken_svg_refs: Math.max(acc.broken_svg_refs, snap.broken_svg_refs),
  #|           csp_violations: Math.max(acc.csp_violations, snap.csp_violations),
  #|           missing_role_or_title: Math.max(acc.missing_role_or_title, snap.missing_role_or_title),
  #|           details,
  #|         };
  #|       };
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
  #|         const ctx = await browser.newContext({ viewport: { width: 1280, height: 800 }, deviceScaleFactor: 1 });
  #|         await attachCspListener(ctx);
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
  #|         rec.svg_visual = await measureSvgVisualSnapshot(page, 'default', 'desktop-1280');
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
  #|       // 4. Audit play/index.html (happy path: v3 subchunks live + Play/Enter World enabled)
  #|       {
  #|         const rec = makePageRec('play/index.html', false);
  #|         const ctx = await browser.newContext({ viewport: { width: 1280, height: 720 } });
  #|         const page = await ctx.newPage();
  #|         attach(ctx, page, rec);
  #|         await page.goto(`${baseUrl}/play/index.html`, { waitUntil: 'domcontentloaded' });
  #|         await page.waitForFunction(
  #|           () => {
  #|             const btn = document.getElementById('btn-play');
  #|             const chunks = document.getElementById('hud-chunks')?.textContent?.trim() || '';
  #|             const v3Ready = Boolean(window.__SELUNECRAFT__?.ready === true);
  #|             const chunksReady = chunks === '49 / 49' || /^[1-9]\d*\s+subchunks$/.test(chunks);
  #|             return v3Ready && chunksReady && Boolean(btn && !btn.disabled);
  #|           },
  #|           null,
  #|           { timeout: 25000 }
  #|         );
  #|         const playState = await page.evaluate(() => ({
  #|           chunks: document.getElementById('hud-chunks')?.textContent?.trim() || '',
  #|           btnDisabled: Boolean(document.getElementById('btn-play')?.disabled),
  #|           btnText: document.getElementById('btn-play')?.textContent?.trim() || '',
  #|           ready: Boolean(window.__SELUNECRAFT__?.ready === true),
  #|         }));
  #|         const chunksOk = playState.chunks === '49 / 49' || /^[1-9]\d*\s+subchunks$/.test(playState.chunks);
  #|         const btnOk = !playState.btnDisabled && (playState.btnText === 'Play World' || playState.btnText === 'Enter World');
  #|         if (!playState.ready || !chunksOk || !btnOk) {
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
  #|
  #|       // 6. Audit manifest-declared & auto-discovered interactive lab pages
  #|       const sampleLabContrast = async (page, themeLabel) => {
  #|         return await page.evaluate((theme) => {
  #|           const isOpaque = (c) => {
  #|             if (!c || c === 'transparent') return false;
  #|             const m = c.match(/rgba?\(\s*([\d.]+)\s*,\s*([\d.]+)\s*,\s*([\d.]+)(?:\s*,\s*([\d.]+))?\s*\)/);
  #|             if (!m) return false;
  #|             if (m[4] !== undefined && parseFloat(m[4]) === 0) return false;
  #|             return true;
  #|           };
  #|           const resolveBg = (el) => {
  #|             let cur = el;
  #|             while (cur) {
  #|               const bg = getComputedStyle(cur).backgroundColor;
  #|               if (isOpaque(bg)) return bg;
  #|               cur = cur.parentElement;
  #|             }
  #|             const docBg = getComputedStyle(document.documentElement).backgroundColor;
  #|             return isOpaque(docBg) ? docBg : 'rgb(255, 255, 255)';
  #|           };
  #|           const isVisible = (el) => {
  #|             if (!el) return false;
  #|             const st = getComputedStyle(el);
  #|             if (st.display === 'none' || st.visibility === 'hidden' || parseFloat(st.opacity) === 0) return false;
  #|             const r = el.getBoundingClientRect();
  #|             return r.width > 0 && r.height > 0;
  #|           };
  #|           const pairs = [];
  #|           if (document.body) {
  #|             pairs.push({
  #|               sample: `${theme}:body`,
  #|               fg: getComputedStyle(document.body).color,
  #|               bg: resolveBg(document.body),
  #|             });
  #|           }
  #|           const h1 = Array.from(document.querySelectorAll('h1')).find(isVisible);
  #|           if (h1) {
  #|             pairs.push({
  #|               sample: `${theme}:h1`,
  #|               fg: getComputedStyle(h1).color,
  #|               bg: resolveBg(h1),
  #|             });
  #|           }
  #|           const p = Array.from(document.querySelectorAll('main p, section p, article p, p')).find(
  #|             (el) => isVisible(el) && (el.textContent || '').trim().length > 0
  #|           );
  #|           if (p) {
  #|             pairs.push({
  #|               sample: `${theme}:p`,
  #|               fg: getComputedStyle(p).color,
  #|               bg: resolveBg(p),
  #|             });
  #|           }
  #|           return pairs;
  #|         }, themeLabel);
  #|       };
  #|
  #|       for (const rel of labPages) {
  #|         const rec = makePageRec(rel, false, true);
  #|         const ctx = await browser.newContext({
  #|           viewport: { width: 1280, height: 800 },
  #|           deviceScaleFactor: 1,
  #|           reducedMotion: 'reduce',
  #|         });
  #|         await attachCspListener(ctx);
  #|         const page = await ctx.newPage();
  #|         attach(ctx, page, rec);
  #|         await page.goto(`${baseUrl}/${rel}`, { waitUntil: 'networkidle' });
  #|         await page.waitForTimeout(300);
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
  #|         const links = await page.evaluate(() =>
  #|           Array.from(document.querySelectorAll('a[href]')).map((a) => a.getAttribute('href') || '')
  #|         );
  #|         const checkedHrefs = new Set();
  #|         for (const href of links) {
  #|           if (!href || href.startsWith('#') || href.startsWith('mailto:') || href.startsWith('javascript:')) continue;
  #|           let resolved;
  #|           try {
  #|             resolved = new URL(href, page.url());
  #|           } catch (_) {
  #|             continue;
  #|           }
  #|           if (resolved.origin !== baseUrl) continue;
  #|           const clean = resolved.origin + resolved.pathname;
  #|           if (checkedHrefs.has(clean)) continue;
  #|           checkedHrefs.add(clean);
  #|           const st = await page.evaluate(async (u) => (await fetch(u)).status, clean);
  #|           if (st >= 400) rec.broken_links.push(`${st} ${href}`);
  #|         }
  #|
  #|         const initTheme = await page.evaluate(() => document.documentElement.getAttribute('data-theme') || 'default');
  #|         const themesToSweep = (initTheme === 'midnight' || initTheme === 'vellum')
  #|           ? [initTheme, initTheme === 'midnight' ? 'vellum' : 'midnight']
  #|           : [initTheme];
  #|         const vps = [
  #|           { name: 'desktop-1280', width: 1280, height: 800 },
  #|           { name: 'tablet-768', width: 768, height: 1024 },
  #|           { name: 'mobile-375', width: 375, height: 812 },
  #|         ];
  #|
  #|         let svgAgg = null;
  #|         for (let ti = 0; ti < themesToSweep.length; ti++) {
  #|           const th = themesToSweep[ti];
  #|           if (ti > 0) {
  #|             await page.evaluate((t) => document.documentElement.setAttribute('data-theme', t), th);
  #|             await page.evaluate(() => Promise.race([
  #|               Promise.all(document.getAnimations().map((a) => a.finished.catch(() => {}))),
  #|               new Promise((r) => setTimeout(r, 600)),
  #|             ]));
  #|             await page.waitForTimeout(60);
  #|           }
  #|           await page.setViewportSize({ width: 1280, height: 800 });
  #|           await page.waitForTimeout(100);
  #|           for (const pair of await sampleLabContrast(page, th)) {
  #|             rec.lab_contrast.push(pair);
  #|           }
  #|           for (const vp of vps) {
  #|             const vpRes = await measureViewport(page, vp.name, vp.width, vp.height);
  #|             if (ti === 0) rec.viewports.push(vpRes);
  #|             const snap = await measureSvgVisualSnapshot(page, th, vp.name);
  #|             svgAgg = mergeSvgVisual(svgAgg, snap);
  #|           }
  #|         }
  #|         if (themesToSweep.length > 1) {
  #|           await page.evaluate((t) => document.documentElement.setAttribute('data-theme', t), initTheme);
  #|         }
  #|         rec.svg_visual = svgAgg;
  #|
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
extern "js" fn run_playwright_svg_fixtures_ffi(
  base_url : String,
  fixtures_json : String,
  on_done : (String) -> Unit,
) -> Unit =
  #| (baseUrl, fixturesJson, onDone) => {
  #|   const fs = require('node:fs');
  #|   const path = require('node:path');
  #|   const os = require('node:os');
  #|   const cp = require('node:child_process');
  #|   const loadPlaywright = () => {
  #|     const candidates = [];
  #|     if (process.env.PLAYWRIGHT_MODULE_PATH) candidates.push(process.env.PLAYWRIGHT_MODULE_PATH);
  #|     candidates.push('playwright', 'playwright-core');
  #|     const home = os.homedir();
  #|     candidates.push(
  #|       path.join(home, '.local', 'share', 'mise', 'installs', 'playwright', 'latest', 'node_modules', 'playwright'),
  #|       path.join(home, '.local', 'share', 'mise', 'installs', 'playwright', 'latest', 'node_modules', 'playwright-core'),
  #|     );
  #|     try {
  #|       const npmRoot = cp.execSync('npm root -g', { encoding: 'utf8', stdio: ['ignore', 'pipe', 'ignore'] }).trim();
  #|       if (npmRoot) candidates.push(path.join(npmRoot, 'playwright'), path.join(npmRoot, 'playwright-core'));
  #|     } catch (_) {}
  #|     for (const c of candidates) {
  #|       try { const mod = require(c); if (mod && mod.chromium) return mod; } catch (_) {}
  #|     }
  #|     throw new Error('Playwright Node package not found');
  #|   };
  #|   const resolveChromiumExe = (pw) => {
  #|     if (process.env.CHROMIUM_BIN && fs.existsSync(process.env.CHROMIUM_BIN)) return process.env.CHROMIUM_BIN;
  #|     try { const exe = pw.chromium.executablePath(); if (exe && fs.existsSync(exe)) return exe; } catch (_) {}
  #|     const home = os.homedir();
  #|     const roots = [process.env.PLAYWRIGHT_BROWSERS_PATH, path.join(home, '.cache', 'ms-playwright'), path.join(home, '.cache', 'scrapling-browsers')].filter(Boolean);
  #|     for (const root of roots) {
  #|       if (!fs.existsSync(root)) continue;
  #|       for (const e of fs.readdirSync(root).filter((x) => x.startsWith('chromium-')).sort().reverse()) {
  #|         for (const sub of ['chrome-linux64/chrome', 'chrome-linux-arm64/chrome', 'chrome-linux/chrome']) {
  #|           const full = path.join(root, e, sub);
  #|           if (fs.existsSync(full)) return full;
  #|         }
  #|       }
  #|     }
  #|     return undefined;
  #|   };
  #|   (async () => {
  #|     const fixtures = JSON.parse(fixturesJson);
  #|     const results = [];
  #|     let browser = null;
  #|     try {
  #|       const pw = loadPlaywright();
  #|       try { browser = await pw.chromium.launch({ headless: true }); } catch (_) {
  #|         const executablePath = resolveChromiumExe(pw);
  #|         browser = await pw.chromium.launch(executablePath ? { headless: true, executablePath } : { headless: true });
  #|       }
  #|       for (const name of fixtures) {
  #|         const ctx = await browser.newContext({ viewport: { width: 1280, height: 800 }, deviceScaleFactor: 1, reducedMotion: 'reduce' });
  #|         await ctx.addInitScript(() => {
  #|           window.__seluneCspViolations = [];
  #|           document.addEventListener('securitypolicyviolation', (e) => {
  #|             window.__seluneCspViolations.push(`${e.violatedDirective || 'csp'}:${e.blockedURI || 'inline'}`);
  #|           });
  #|         });
  #|         const page = await ctx.newPage();
  #|         await page.goto(`${baseUrl}/${name}`, { waitUntil: 'networkidle' });
  #|         await page.waitForTimeout(80);
  #|         const snap = await page.evaluate(() => {
  #|           const details = [];
  #|           const pushDetail = (msg) => { if (details.length < 16) details.push(msg); };
  #|           const docIdCounts = new Map();
  #|           for (const el of document.querySelectorAll('[id]')) {
  #|             const id = el.getAttribute('id');
  #|             if (!id) continue;
  #|             docIdCounts.set(id, (docIdCounts.get(id) || 0) + 1);
  #|           }
  #|           let duplicateDomIds = 0;
  #|           for (const [id, cnt] of docIdCounts.entries()) {
  #|             if (cnt > 1) { duplicateDomIds++; pushDetail(`dup-id:#${id}(x${cnt})`); }
  #|           }
  #|           const cspList = Array.isArray(window.__seluneCspViolations) ? window.__seluneCspViolations : [];
  #|           const svgs = Array.from(document.querySelectorAll('.svg-viewport svg'));
  #|           let svgCount = 0, reflowSvgCount = 0, textCount = 0, badViewboxCount = 0, nonUniformAspectCount = 0;
  #|           let shrunkReflowSvgCount = 0, tinyTextCount = 0, svgTextOverlaps = 0, svgClippedTexts = 0, brokenSvgRefs = 0, missingRoleOrTitle = 0;
  #|           let minSvgScale = Infinity, minEffectiveFontPx = Infinity;
  #|           const urlAttrs = ['marker-start', 'marker-mid', 'marker-end', 'fill', 'stroke', 'clip-path', 'mask', 'filter', 'style'];
  #|           const urlRe = /url\(\s*['"]?#([^'")\s]+)['"]?\s*\)/g;
  #|           for (let idx = 0; idx < svgs.length; idx++) {
  #|             const svg = svgs[idx];
  #|             svgCount++;
  #|             const isReflow = svg.getAttribute('data-sf-reflow') === '1';
  #|             if (isReflow) reflowSvgCount++;
  #|             const vbRaw = svg.getAttribute('viewBox') || '';
  #|             const vbNums = vbRaw.trim().split(/[\s,]+/).map(Number);
  #|             const vbOk = vbNums.length === 4 && vbNums.every(Number.isFinite) && vbNums[2] > 0 && vbNums[3] > 0;
  #|             const ctm = typeof svg.getScreenCTM === 'function' ? svg.getScreenCTM() : null;
  #|             const ctmOk = Boolean(ctm && Number.isFinite(ctm.a) && Number.isFinite(ctm.d) && ctm.a > 0 && ctm.d > 0);
  #|             if (!vbOk || !ctmOk) { badViewboxCount++; pushDetail(`bad-viewbox`); }
  #|             else {
  #|               const scale = Math.min(ctm.a, ctm.d);
  #|               if (scale < minSvgScale) minSvgScale = scale;
  #|               if (Math.abs(ctm.a - ctm.d) >= 0.01) { nonUniformAspectCount++; pushDetail(`aspect`); }
  #|               if (isReflow && (ctm.a < 0.99 || ctm.d < 0.99)) { shrunkReflowSvgCount++; pushDetail(`reflow-scale=${scale.toFixed(3)}`); }
  #|             }
  #|             const titleEl = svg.querySelector('title');
  #|             if (svg.getAttribute('role') !== 'img' || !(titleEl && (titleEl.textContent || '').trim().length > 0)) missingRoleOrTitle++;
  #|             const svgIdSet = new Set();
  #|             const svgNodes = [svg, ...Array.from(svg.querySelectorAll('*'))];
  #|             for (const n of svgNodes) { const nid = n.getAttribute('id'); if (nid) svgIdSet.add(nid); }
  #|             const checkRef = (refId, kind) => { if (refId && !svgIdSet.has(refId)) { brokenSvgRefs++; pushDetail(`broken ${kind}=#${refId}`); } };
  #|             for (const n of svgNodes) {
  #|               for (const attr of urlAttrs) {
  #|                 const val = n.getAttribute(attr);
  #|                 if (!val || !val.includes('#')) continue;
  #|                 urlRe.lastIndex = 0; let m;
  #|                 while ((m = urlRe.exec(val)) !== null) checkRef(m[1], attr);
  #|               }
  #|               for (const hAttr of ['href', 'xlink:href']) { const hv = n.getAttribute(hAttr); if (hv && hv.startsWith('#')) checkRef(hv.slice(1), hAttr); }
  #|               for (const aAttr of ['aria-labelledby', 'aria-describedby']) { const av = n.getAttribute(aAttr); if (av) for (const tok of av.trim().split(/\s+/)) checkRef(tok, aAttr); }
  #|             }
  #|             const svgRect = svg.getBoundingClientRect();
  #|             const sfBoxMap = new Map();
  #|             for (const boxEl of svg.querySelectorAll('[data-sf-id]')) { const sid = boxEl.getAttribute('data-sf-id'); if (sid) sfBoxMap.set(sid, boxEl.getBoundingClientRect()); }
  #|             const textBoxes = [];
  #|             for (const t of svg.querySelectorAll('text')) {
  #|               const tcs = getComputedStyle(t);
  #|               const label = (t.textContent || '').trim();
  #|               if (!label) continue;
  #|               const tr = t.getBoundingClientRect();
  #|               if (tr.width <= 0 || tr.height <= 0) continue;
  #|               textCount++;
  #|               const compPx = parseFloat(tcs.fontSize) || 0;
  #|               const tCtm = typeof t.getScreenCTM === 'function' ? t.getScreenCTM() : ctm;
  #|               const effPx = compPx * (tCtm ? Math.hypot(tCtm.a, tCtm.b) : 1);
  #|               if (effPx < minEffectiveFontPx) minEffectiveFontPx = effPx;
  #|               if (effPx < 11.5) { tinyTextCount++; pushDetail(`tiny=${effPx.toFixed(2)}px`); }
  #|               const clippedOuter = tr.left < svgRect.left - 2.0 || tr.right > svgRect.right + 2.0 || tr.top < svgRect.top - 2.0 || tr.bottom > svgRect.bottom + 2.0;
  #|               let clippedInner = false;
  #|               const inId = t.getAttribute('data-sf-in');
  #|               if (inId && sfBoxMap.has(inId)) {
  #|                 const br = sfBoxMap.get(inId);
  #|                 clippedInner = tr.left < br.left - 2.0 || tr.right > br.right + 2.0 || tr.top < br.top - 2.0 || tr.bottom > br.bottom + 2.0;
  #|               }
  #|               if (clippedOuter || clippedInner) { svgClippedTexts++; pushDetail(`clipped '${label}'`); }
  #|               textBoxes.push({ el: t, rect: tr, label });
  #|             }
  #|             for (let i = 0; i < textBoxes.length; i++) {
  #|               for (let j = i + 1; j < textBoxes.length; j++) {
  #|                 const a = textBoxes[i], b = textBoxes[j];
  #|                 if (a.el.contains(b.el) || b.el.contains(a.el)) continue;
  #|                 const ox = Math.min(a.rect.right, b.rect.right) - Math.max(a.rect.left, b.rect.left);
  #|                 const oy = Math.min(a.rect.bottom, b.rect.bottom) - Math.max(a.rect.top, b.rect.top);
  #|                 if (ox > 1.0 && oy > 1.0) { svgTextOverlaps++; pushDetail(`overlap`); }
  #|               }
  #|             }
  #|           }
  #|           return {
  #|             svg_count: svgCount, reflow_svg_count: reflowSvgCount, text_count: textCount,
  #|             bad_viewbox_count: badViewboxCount, non_uniform_aspect_count: nonUniformAspectCount,
  #|             shrunk_reflow_svg_count: shrunkReflowSvgCount,
  #|             min_svg_scale: Number.isFinite(minSvgScale) ? minSvgScale : 1.0,
  #|             min_effective_font_px: Number.isFinite(minEffectiveFontPx) ? minEffectiveFontPx : 0.0,
  #|             tiny_text_count: tinyTextCount, svg_text_overlaps: svgTextOverlaps,
  #|             svg_clipped_texts: svgClippedTexts, duplicate_dom_ids: duplicateDomIds,
  #|             broken_svg_refs: brokenSvgRefs, csp_violations: cspList.length,
  #|             missing_role_or_title: missingRoleOrTitle, details,
  #|           };
  #|         });
  #|         results.push({ page: name, svg_visual: snap });
  #|         await ctx.close();
  #|       }
  #|     } catch (err) {
  #|       results.push({ fatal_error: err && err.stack ? err.stack : String(err) });
  #|     } finally {
  #|       if (browser) { try { await browser.close(); } catch (_) {} }
  #|     }
  #|     onDone(JSON.stringify(results));
  #|   })();
  #| }

///|
extern "js" fn exit_process(code : Int32) -> Unit =
  #| (code) => { process.exit(code); }
