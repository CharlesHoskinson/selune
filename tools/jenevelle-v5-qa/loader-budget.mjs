#!/usr/bin/env node
// Authoritative Jenevelle v5 Initial Brotli q11/w22 Loader Budget Verifier (`SWB5-124` / `SPEC-R1-M05`).
// Measures:
//   1. Inherited v3 release roots (`site/play`, `games/selunecraft/web` + compiled worker exception).
//   2. Inherited RC4 v4 browser closure (`tools/jenevelle-v4-browser-qa/assets/`: 16,237 B recorded / 15,785 B reachable).
//   3. Wave 1 v5 eager stub closures for BOTH `app_fast` and `app_baseline` flavors, verifying:
//      - Brotli q11/w22 sum <= 16,384 B per flavor,
//      - delta <= min(147 B, 16,384 - rc4_measured_bytes) per flavor,
//      - standalone flavor root-stub entry (carrying real 64-hex SHA-256 + trigger) <= 147 B
//        so even additive overhead over RC4's 16,237 B stays <= 16,384 B,
//      - embedded SHA-256 root digest matches canonical deferred manifest bytes,
//      - every deferred chunk exists, matches SHA-256 + byte size, and covers all 7 deferred categories,
//      - ZERO eager import/worker edges into ANY deferred module.
//   4. Live cold-request vs static eager graph comparison in real headless browser (`--with-browser`).
//   5. Positive + negative controls (eager-edge to deferred shader/recovery under cap,
//      over-cap > 16,384 B, over-delta > 147 B, omitted worker bootstrap, tampered manifest root,
//      and live early-shader-fetch control).

import fs from "node:fs";
import os from "node:os";
import path from "node:path";
import { fileURLToPath } from "node:url";
import {
  INTEGRATION_ROOT,
  V4_QA_DIR,
  V5_DEFERRED_MANIFEST_SCHEMA,
  V5_INTEGRATION_DIR,
  V5_LOADER_BROTLI_CAP_BYTES,
  V5_LOADER_MAX_EAGER_DELTA_BYTES,
  brotliQ11W22Size,
  domContrastAndLayoutAudit,
  getGitTreeInfo,
  installPageTelemetry,
  launchBrowser,
  sha256Buf,
  sha256File,
} from "./browser-harness.mjs";
import { loadVerifiedV5ManifestCatalog, startServer } from "./server.mjs";

const COMPILED_WORKER_FILE = "selunecraft_worker_mbt.mjs";
const COMPILED_WORKER_CAP_BYTES = 24576;

const GENERATED_GLUE_ALLOWLIST_RE = [
  /^selune_wasm_gc_bridge_v3\.mjs$/,
  /^jenevelle_[a-z0-9_]+\.mjs$/,
  /^selunecraft_loader_v3\.mjs$/,
  /^selunecraft_worker_bootstrap_v3\.mjs$/,
];
const MOONBIT_COMPILER_OUT_RE = [
  /^selunecraft_mbt\.mjs$/,
  /^selunecraft_[a-z0-9_]*_mbt\.mjs$/,
  /^selunecraft_worker_mbt\.mjs$/,
];

const REQUIRED_DEFERRED_KINDS = [
  "generation_host",
  "capability_probe",
  "recovery",
  "shader_payload",
  "ibl_pmrem",
  "material_lighting",
  "post_pass",
];

function xorshift32(x) {
  let v = x >>> 0;
  v ^= (v << 13) >>> 0;
  v ^= v >>> 17;
  v ^= (v << 5) >>> 0;
  return v >>> 0;
}

export function admittedMaxDelta(rc4BaselineBytes) {
  const headroom = Math.max(0, V5_LOADER_BROTLI_CAP_BYTES - rc4BaselineBytes);
  return Math.min(V5_LOADER_MAX_EAGER_DELTA_BYTES, headroom);
}

export function extractHtmlScriptRefs(html) {
  const scripts = [];
  const re = /<script\b([^>]*)>([\s\S]*?)<\/script>/gi;
  let m;
  while ((m = re.exec(html)) !== null) {
    const attrs = m[1] || "";
    const srcMatch = attrs.match(/\bsrc\s*=\s*(?:"([^"]*)"|'([^']*)'|([^\s>]+))/i);
    const src = srcMatch ? (srcMatch[1] ?? srcMatch[2] ?? srcMatch[3] ?? "") : null;
    if (src) scripts.push(src);
  }
  return scripts;
}

export function extractJsModuleDeps(jsSrc) {
  const deps = [];
  const seen = new Set();
  const add = (spec, via) => {
    const key = `${via}:${spec}`;
    if (!seen.has(key)) {
      seen.add(key);
      deps.push({ specifier: spec, via });
    }
  };
  const importRe =
    /\b(?:import|export)(?:\s+[^;]*?\bfrom\s*|\s*\{[^;{}]*\}\s*from\s*|\s*\*\s*(?:as\s+\w+\s*)?from\s*|\s*)["']([^"']+)["']/g;
  let m;
  while ((m = importRe.exec(jsSrc)) !== null) add(m[1], "esm_import");
  const dynImportRe = /\bimport\s*\(\s*["']([^"']+)["']\s*\)/g;
  while ((m = dynImportRe.exec(jsSrc)) !== null) add(m[1], "dynamic_import");
  const workerRe = /\bnew\s+(?:Shared)?Worker\s*\(\s*(?:new\s+URL\s*\(\s*)?["']([^"']+)["']/g;
  while ((m = workerRe.exec(jsSrc)) !== null) add(m[1], "worker_bootstrap");
  return deps;
}

function readV3WorkerException(repoRoot) {
  const designPath = path.join(repoRoot, "openspec/changes/selune-web-v3/design.md");
  if (!fs.existsSync(designPath)) return { present: false, capBytes: null, sha256: null };
  const text = fs.readFileSync(designPath, "utf8");
  const line = text.split(/\r?\n/).find((l) => l.includes(COMPILED_WORKER_FILE) && /SHA-256/i.test(l));
  if (!line) return { present: false, capBytes: null, sha256: null };
  const capMatch = line.match(/capped at\s+([\d,]+)\s+bytes/i);
  const shaMatch = line.match(/SHA-256\s+`?([0-9a-f]{64})`?/i);
  return {
    present: Boolean(capMatch && shaMatch),
    capBytes: capMatch ? Number(capMatch[1].replace(/,/g, "")) : null,
    sha256: shaMatch ? shaMatch[1].toLowerCase() : null,
  };
}

export function walkHtmlDistinctClosure(rootDir, entryHtml, opts = {}) {
  const htmlPath = path.join(rootDir, entryHtml);
  if (!fs.existsSync(htmlPath)) {
    return { ok: false, entryHtml, distinct_modules: [], glue_modules: [], violations: [`Missing ${entryHtml}`] };
  }
  const urlPrefixMap = opts.urlPrefixMap || {};
  const deferredPathSet = new Set(opts.deferredPaths || []);
  const deferredBasenameSet = new Set(opts.deferredBasenames || []);

  const resolveSpecifier = (currentFile, specifier) => {
    const clean = String(specifier || "").split("?")[0].split("#")[0].trim();
    if (!clean || /^(https?:|data:|blob:)/i.test(clean)) return null;
    for (const [prefix, targetDir] of Object.entries(urlPrefixMap)) {
      if (clean.startsWith(prefix)) {
        const sub = clean.slice(prefix.length);
        const full = path.resolve(targetDir, sub);
        if (full.startsWith(path.resolve(targetDir))) {
          return { file: full, urlPath: clean };
        }
      }
    }
    const resolved = path.resolve(path.dirname(currentFile), clean);
    if (resolved.startsWith(path.resolve(rootDir))) {
      const rel = path.relative(rootDir, resolved).replace(/\\/g, "/");
      return { file: resolved, urlPath: opts.baseUrlPrefix ? `${opts.baseUrlPrefix}${rel}` : `./${rel}` };
    }
    return { escaping: true, specifier: clean };
  };

  const html = fs.readFileSync(htmlPath, "utf8");
  const queue = [];
  const violations = [];
  const eagerDeferredEdges = [];

  for (const src of extractHtmlScriptRefs(html)) {
    const res = resolveSpecifier(htmlPath, src);
    if (!res) continue;
    if (res.escaping) {
      violations.push(`Escaping script src: ${src}`);
    } else if (!fs.existsSync(res.file)) {
      violations.push(`Missing script target: ${src}`);
    } else {
      queue.push({ file: res.file, urlPath: res.urlPath, via: "html_script" });
    }
  }

  const visited = new Set();
  const distinctModules = [];
  const workerBootstraps = [];

  while (queue.length > 0) {
    const item = queue.shift();
    if (visited.has(item.file)) continue;
    visited.add(item.file);
    const rel = path.relative(opts.repoRoot || rootDir, item.file).replace(/\\/g, "/");
    if (!/\.(m?js)$/i.test(rel)) continue;
    const raw = fs.readFileSync(item.file);
    const text = raw.toString("utf8");
    const base = path.basename(rel);
    const isCompilerOut =
      MOONBIT_COMPILER_OUT_RE.some((re) => re.test(base)) ||
      /_mbt\.mjs$/i.test(base);
    const isAllowedGlue = GENERATED_GLUE_ALLOWLIST_RE.some((re) => re.test(base));
    const isDeferredHit =
      deferredPathSet.has(item.urlPath) ||
      deferredPathSet.has(rel) ||
      deferredBasenameSet.has(base) ||
      item.urlPath.includes("/deferred/");

    if (isDeferredHit) {
      eagerDeferredEdges.push({ from: item.from || entryHtml, target: item.urlPath, via: item.via });
      violations.push(`Eager edge into deferred module detected: ${item.urlPath} (via ${item.via})`);
    }

    distinctModules.push({
      file: rel,
      basename: base,
      url: item.urlPath,
      via: item.via,
      kind: isCompilerOut ? "moonbit_compiler_output" : isAllowedGlue ? "generated_glue" : "loader_or_worker_js",
      raw_bytes: raw.byteLength,
      brotli_q11_w22_bytes: isCompilerOut && base !== COMPILED_WORKER_FILE ? null : brotliQ11W22Size(raw),
      sha256: sha256Buf(raw),
    });

    if (item.via === "worker_bootstrap") workerBootstraps.push(rel);

    for (const dep of extractJsModuleDeps(text)) {
      const clean = dep.specifier.split("?")[0].split("#")[0].trim();
      if (!clean || clean.endsWith(".wasm")) continue;
      // Check deferred reference BEFORE resolution so even unmounted deferred paths trigger!
      if (
        deferredPathSet.has(clean) ||
        deferredBasenameSet.has(path.basename(clean)) ||
        clean.includes("/deferred/")
      ) {
        eagerDeferredEdges.push({ from: rel, target: clean, via: dep.via });
        violations.push(`Eager import/worker edge to deferred module: ${rel} -> ${clean} (${dep.via})`);
      }
      const res = resolveSpecifier(item.file, clean);
      if (res && !res.escaping && fs.existsSync(res.file) && /\.(m?js)$/i.test(res.file)) {
        if (!visited.has(res.file)) {
          queue.push({ file: res.file, urlPath: res.urlPath, via: dep.via, from: rel });
        }
      }
    }
  }

  const glueModules = distinctModules.filter((m) => {
    if (m.kind === "moonbit_compiler_output") return false;
    if (opts.omitWorkerBootstrap && m.via === "worker_bootstrap") return false;
    return true;
  });
  const accountedSet = new Set(glueModules.map((m) => m.file));
  for (const wb of workerBootstraps) {
    const mod = distinctModules.find((m) => m.file === wb);
    if (mod && mod.kind !== "moonbit_compiler_output" && !accountedSet.has(wb)) {
      violations.push(`Omitted flavor-specific worker bootstrap from accounting: ${wb}`);
    }
  }

  const sumRaw = glueModules.reduce((acc, m) => acc + m.raw_bytes, 0);
  const sumBrotli = glueModules.reduce((acc, m) => acc + (m.brotli_q11_w22_bytes || 0), 0);
  if (sumBrotli > V5_LOADER_BROTLI_CAP_BYTES) {
    violations.push(`Per-flavor Brotli q11/w22 sum ${sumBrotli} B exceeds cap ${V5_LOADER_BROTLI_CAP_BYTES} B`);
  }
  if (typeof opts.baselineBrotliBytes === "number") {
    const delta = sumBrotli - opts.baselineBrotliBytes;
    const maxDelta = admittedMaxDelta(opts.baselineBrotliBytes);
    if (delta > maxDelta) {
      violations.push(`Per-flavor delta +${delta} B exceeds admitted max delta ${maxDelta} B (baseline=${opts.baselineBrotliBytes} B)`);
    }
  }

  return {
    ok: violations.length === 0,
    entry_html: entryHtml,
    glue_module_count: glueModules.length,
    sum_raw_bytes: sumRaw,
    sum_brotli_q11_w22_bytes: sumBrotli,
    budget_bytes: V5_LOADER_BROTLI_CAP_BYTES,
    headroom_bytes: V5_LOADER_BROTLI_CAP_BYTES - sumBrotli,
    glue_modules: glueModules,
    worker_bootstraps_discovered: workerBootstraps,
    eager_deferred_edges: eagerDeferredEdges,
    violations,
  };
}

export function measureInheritedV3Roots(repoRoot = INTEGRATION_ROOT) {
  const dirs = [
    { label: "site/play", dir: path.join(repoRoot, "site/play") },
    { label: "games/selunecraft/web", dir: path.join(repoRoot, "games/selunecraft/web") },
  ].filter((d) => fs.existsSync(d.dir));

  const workerExc = readV3WorkerException(repoRoot);
  const roots = {};
  const violations = [];

  for (const { label, dir } of dirs) {
    const jsFlavor = walkHtmlDistinctClosure(dir, "index.html", { repoRoot });
    const wasmGcFlavor = walkHtmlDistinctClosure(dir, "index_wasm_gc.html", { repoRoot });
    if (wasmGcFlavor.glue_module_count === 0) {
      wasmGcFlavor.ok = false;
      wasmGcFlavor.violations.push(`${label}/index_wasm_gc.html walked 0 generated loader/bridge modules`);
    }
    const workerPath = path.join(dir, COMPILED_WORKER_FILE);
    let workerCheck = { present: false, ok: false, violations: [`Missing ${COMPILED_WORKER_FILE}`] };
    if (fs.existsSync(workerPath)) {
      const wRaw = fs.readFileSync(workerPath);
      const wBr = brotliQ11W22Size(wRaw);
      const wSha = sha256Buf(wRaw);
      const wViol = [];
      if (wBr > COMPILED_WORKER_CAP_BYTES) {
        wViol.push(`Compiled worker Brotli ${wBr} B exceeds cap ${COMPILED_WORKER_CAP_BYTES} B`);
      }
      if (!workerExc.present || workerExc.sha256 !== wSha || workerExc.capBytes !== COMPILED_WORKER_CAP_BYTES) {
        wViol.push(`Compiled worker exception digest mismatch (actual=${wSha}, expected=${workerExc.sha256})`);
      }
      workerCheck = {
        present: true,
        file: COMPILED_WORKER_FILE,
        raw_bytes: wRaw.byteLength,
        brotli_q11_w22_bytes: wBr,
        exception_cap_bytes: COMPILED_WORKER_CAP_BYTES,
        sha256: wSha,
        design_exception_matched: wViol.length === 0,
        ok: wViol.length === 0,
        violations: wViol,
      };
    }
    const ok = jsFlavor.ok && wasmGcFlavor.ok && workerCheck.ok;
    if (!ok) violations.push(...jsFlavor.violations, ...wasmGcFlavor.violations, ...workerCheck.violations);
    roots[label] = {
      scope: "v3_inherited_release_shell",
      ok,
      flavors: { js: jsFlavor, wasm_gc_abi_preview: wasmGcFlavor },
      compiled_worker_exception: workerCheck,
    };
  }
  return { ok: dirs.length > 0 && violations.length === 0, roots, violations };
}

export function measureInheritedRc4Roots(repoRoot = INTEGRATION_ROOT) {
  const assetsDir = path.join(V4_QA_DIR, "assets");
  const entryPath = path.join(assetsDir, "shell-runtime.mjs");
  const violations = [];
  if (!fs.existsSync(entryPath)) {
    return {
      ok: false,
      violations: ["Missing RC4 assets at tools/jenevelle-v4-browser-qa/assets/shell-runtime.mjs"],
    };
  }

  const allModules = [];
  const reachableFiles = new Set();
  const queue = [{ file: entryPath, via: "v4_shell_entry" }];

  while (queue.length > 0) {
    const item = queue.shift();
    if (reachableFiles.has(item.file)) continue;
    reachableFiles.add(item.file);
    const raw = fs.readFileSync(item.file);
    const text = raw.toString("utf8");
    const rel = path.relative(repoRoot, item.file).replace(/\\/g, "/");
    allModules.push({
      file: rel,
      basename: path.basename(rel),
      via: item.via,
      reachable: true,
      raw_bytes: raw.byteLength,
      brotli_q11_w22_bytes: brotliQ11W22Size(raw),
      sha256: sha256Buf(raw),
    });
    for (const dep of extractJsModuleDeps(text)) {
      const clean = dep.specifier.split("?")[0].split("#")[0].trim();
      if (!clean || clean.endsWith(".wasm") || /^(https?:|data:|blob:)/i.test(clean)) continue;
      const cand = clean.startsWith("/assets/")
        ? path.resolve(assetsDir, clean.slice("/assets/".length))
        : path.resolve(path.dirname(item.file), clean);
      if (cand.startsWith(path.resolve(assetsDir)) && fs.existsSync(cand) && /\.(m?js)$/i.test(cand)) {
        if (!reachableFiles.has(cand)) queue.push({ file: cand, via: dep.via });
      }
    }
  }

  for (const name of fs.readdirSync(assetsDir).sort()) {
    if (!/\.(m?js)$/i.test(name)) continue;
    const full = path.join(assetsDir, name);
    if (!reachableFiles.has(full)) {
      const raw = fs.readFileSync(full);
      allModules.push({
        file: path.relative(repoRoot, full).replace(/\\/g, "/"),
        basename: name,
        via: "assets_dir_module",
        reachable: false,
        raw_bytes: raw.byteLength,
        brotli_q11_w22_bytes: brotliQ11W22Size(raw),
        sha256: sha256Buf(raw),
      });
    }
  }

  allModules.sort((a, b) => a.file.localeCompare(b.file));
  const reachableOnly = allModules.filter((m) => m.reachable);
  const fullBrotli = allModules.reduce((acc, m) => acc + m.brotli_q11_w22_bytes, 0);
  const reachableBrotli = reachableOnly.reduce((acc, m) => acc + m.brotli_q11_w22_bytes, 0);
  if (fullBrotli > V5_LOADER_BROTLI_CAP_BYTES) {
    violations.push(`RC4 inherited closure ${fullBrotli} B exceeds ${V5_LOADER_BROTLI_CAP_BYTES} B`);
  }

  return {
    ok: violations.length === 0,
    assets_dir: "tools/jenevelle-v4-browser-qa/assets",
    recorded_rc4_shared_brotli_bytes: fullBrotli,
    reachable_rc4_brotli_bytes: reachableBrotli,
    planning_baseline_bytes: 16237,
    matches_planning_baseline: fullBrotli === 16237,
    per_flavor_baseline: {
      app_fast: {
        inherited_root: "tools/jenevelle-v4-browser-qa/assets/shell-runtime.mjs",
        measured_rc4_recorded_bytes: fullBrotli,
        measured_rc4_reachable_bytes: reachableBrotli,
        admitted_max_delta_vs_recorded: admittedMaxDelta(fullBrotli),
        admitted_max_delta_vs_reachable: admittedMaxDelta(reachableBrotli),
      },
      app_baseline: {
        inherited_root: "tools/jenevelle-v4-browser-qa/assets/shell-runtime.mjs",
        measured_rc4_recorded_bytes: fullBrotli,
        measured_rc4_reachable_bytes: reachableBrotli,
        admitted_max_delta_vs_recorded: admittedMaxDelta(fullBrotli),
        admitted_max_delta_vs_reachable: admittedMaxDelta(reachableBrotli),
      },
    },
    modules: allModules,
    violations,
  };
}

export function measureV5StubFlavors(rc4Measurement, repoRoot = INTEGRATION_ROOT) {
  const stubDir = path.join(V5_INTEGRATION_DIR, "stub");
  const catalog = loadVerifiedV5ManifestCatalog();
  const flavorConfigs = [
    {
      flavor: "app_fast",
      entryHtml: "index_app_fast.html",
      entryScript: "v5-loader-app-fast.mjs",
    },
    {
      flavor: "app_baseline",
      entryHtml: "index_app_baseline.html",
      entryScript: "v5-loader-app-baseline.mjs",
    },
  ];

  const results = {};
  const violations = [];

  for (const cfg of flavorConfigs) {
    const man = catalog.manifestsByFlavor[cfg.flavor];
    const deferredPaths = man.parsed.entries.map((e) => e.path);
    const deferredBasenames = man.parsed.entries.map((e) => path.basename(e.source_file));
    const entryScriptPath = path.join(stubDir, cfg.entryScript);
    const entryScriptBuf = fs.readFileSync(entryScriptPath);
    const entryScriptText = entryScriptBuf.toString("utf8");
    const entryScriptBrotli = brotliQ11W22Size(entryScriptBuf);

    const flavorViolations = [];
    if (man.parsed.schema !== V5_DEFERRED_MANIFEST_SCHEMA) {
      flavorViolations.push(`${cfg.flavor}: invalid manifest schema ${man.parsed.schema}`);
    }
    const presentKinds = new Set(man.parsed.entries.map((e) => e.kind));
    for (const reqKind of REQUIRED_DEFERRED_KINDS) {
      if (!presentKinds.has(reqKind)) {
        flavorViolations.push(`${cfg.flavor}: missing required deferred module category ${reqKind}`);
      }
    }
    if (!entryScriptText.includes(man.rootSha256)) {
      flavorViolations.push(`${cfg.flavor}: embedded root SHA-256 missing or mismatched in ${cfg.entryScript}`);
    }
    if (entryScriptBrotli > V5_LOADER_MAX_EAGER_DELTA_BYTES) {
      flavorViolations.push(
        `${cfg.flavor}: standalone flavor root stub ${entryScriptBrotli} B exceeds max eager delta ${V5_LOADER_MAX_EAGER_DELTA_BYTES} B`,
      );
    }

    const closure = walkHtmlDistinctClosure(stubDir, cfg.entryHtml, {
      repoRoot,
      baseUrlPrefix: "/assets/v5/",
      urlPrefixMap: { "/assets/v5/": stubDir },
      deferredPaths,
      deferredBasenames,
      baselineBrotliBytes: rc4Measurement.recorded_rc4_shared_brotli_bytes,
    });

    const rc4Rec = rc4Measurement.recorded_rc4_shared_brotli_bytes;
    const rc4Reach = rc4Measurement.reachable_rc4_brotli_bytes;
    const deltaVsRecorded = closure.sum_brotli_q11_w22_bytes - rc4Rec;
    const deltaVsReachable = closure.sum_brotli_q11_w22_bytes - rc4Reach;
    const additiveProjection = rc4Rec + entryScriptBrotli;

    if (deltaVsRecorded > admittedMaxDelta(rc4Rec)) {
      flavorViolations.push(`${cfg.flavor}: delta vs RC4 recorded (${deltaVsRecorded} B) exceeds ${admittedMaxDelta(rc4Rec)} B`);
    }
    if (deltaVsReachable > admittedMaxDelta(rc4Reach)) {
      flavorViolations.push(`${cfg.flavor}: delta vs RC4 reachable (${deltaVsReachable} B) exceeds ${admittedMaxDelta(rc4Reach)} B`);
    }
    if (additiveProjection > V5_LOADER_BROTLI_CAP_BYTES) {
      flavorViolations.push(`${cfg.flavor}: RC4-additive projection (${additiveProjection} B) exceeds ${V5_LOADER_BROTLI_CAP_BYTES} B`);
    }
    if (closure.glue_module_count < 3) {
      flavorViolations.push(`${cfg.flavor}: expected >= 3 eager modules (loader + core + worker), got ${closure.glue_module_count}`);
    }

    const allFlavorViolations = [...closure.violations, ...flavorViolations];
    const ok = allFlavorViolations.length === 0;
    if (!ok) violations.push(...allFlavorViolations);

    results[cfg.flavor] = {
      ok,
      verdict: ok ? "passed" : "failed",
      flavor: cfg.flavor,
      stub_root_html: `tools/jenevelle-v5-qa/integration/stub/${cfg.entryHtml}`,
      stub_root_entry: `tools/jenevelle-v5-qa/integration/stub/${cfg.entryScript}`,
      embedded_manifest_root_sha256: man.rootSha256,
      manifest_url: man.urlPath,
      manifest_file: path.relative(repoRoot, man.manifestPath).replace(/\\/g, "/"),
      deferred_entry_count: man.parsed.entries.length,
      deferred_categories: Array.from(presentKinds).sort(),
      standalone_root_stub_raw_bytes: entryScriptBuf.byteLength,
      standalone_root_stub_brotli_q11_w22_bytes: entryScriptBrotli,
      rc4_additive_projection_brotli_bytes: additiveProjection,
      rc4_additive_within_cap: additiveProjection <= V5_LOADER_BROTLI_CAP_BYTES,
      closure_raw_bytes: closure.sum_raw_bytes,
      closure_brotli_q11_w22_bytes: closure.sum_brotli_q11_w22_bytes,
      budget_bytes: V5_LOADER_BROTLI_CAP_BYTES,
      headroom_bytes: V5_LOADER_BROTLI_CAP_BYTES - closure.sum_brotli_q11_w22_bytes,
      delta_vs_rc4_recorded_bytes: deltaVsRecorded,
      delta_vs_rc4_reachable_bytes: deltaVsReachable,
      admitted_max_delta_bytes: admittedMaxDelta(rc4Rec),
      zero_eager_edges_to_deferred: closure.eager_deferred_edges.length === 0,
      eager_modules: closure.glue_modules,
      worker_bootstraps_discovered: closure.worker_bootstraps_discovered,
      violations: allFlavorViolations,
    };
  }

  return { ok: violations.length === 0, flavors: results, violations };
}

export function runDeterministicNegativeControls() {
  const tmpDir = fs.mkdtempSync(path.join(os.tmpdir(), "jenevelle-swb5-124-nc-"));
  try {
    const deferredShaderPath = "/assets/v5/deferred/shader-wgsl-glsl.0000000000000000000000000000000000000000000000000000000000000000.mjs";
    const deferredRecoveryPath = "/assets/v5/deferred/recovery-controller.1111111111111111111111111111111111111111111111111111111111111111.mjs";
    const defSubdir = path.join(tmpDir, "deferred");
    fs.mkdirSync(defSubdir, { recursive: true });
    fs.writeFileSync(path.join(defSubdir, "shader-wgsl-glsl.mjs"), "export const s = 1;\n");
    fs.writeFileSync(path.join(defSubdir, "recovery-controller.mjs"), "export const r = 2;\n");

    // NC-1: Deferred shader pulled into eager graph while total bytes << 16,384 B
    fs.writeFileSync(
      path.join(tmpDir, "index_nc_shader.html"),
      '<!doctype html><script type="module" src="./eager_shader_leak.mjs"></script>',
    );
    fs.writeFileSync(
      path.join(tmpDir, "eager_shader_leak.mjs"),
      'import { s } from "./deferred/shader-wgsl-glsl.mjs"; console.log(s);\n',
    );
    const ncShader = walkHtmlDistinctClosure(tmpDir, "index_nc_shader.html", {
      deferredPaths: [deferredShaderPath],
      deferredBasenames: ["shader-wgsl-glsl.mjs"],
    });
    const ncShaderRejected =
      !ncShader.ok &&
      ncShader.sum_brotli_q11_w22_bytes < V5_LOADER_BROTLI_CAP_BYTES &&
      ncShader.eager_deferred_edges.length > 0;

    // NC-2: Deferred recovery module pulled into eager graph via dynamic literal import under cap
    fs.writeFileSync(
      path.join(tmpDir, "index_nc_recovery.html"),
      '<!doctype html><script type="module" src="./eager_recovery_leak.mjs"></script>',
    );
    fs.writeFileSync(
      path.join(tmpDir, "eager_recovery_leak.mjs"),
      `export const load = () => import("${deferredRecoveryPath}");\n`,
    );
    const ncRecovery = walkHtmlDistinctClosure(tmpDir, "index_nc_recovery.html", {
      deferredPaths: [deferredRecoveryPath],
      deferredBasenames: ["recovery-controller.mjs"],
    });
    const ncRecoveryRejected =
      !ncRecovery.ok &&
      ncRecovery.sum_brotli_q11_w22_bytes < V5_LOADER_BROTLI_CAP_BYTES &&
      ncRecovery.eager_deferred_edges.length > 0;

    // NC-3: Oversized eager loader > 16,384 B Brotli q11/w22
    const bigBytes = Buffer.alloc(28000);
    let r = 0x13579bdf >>> 0;
    for (let i = 0; i < bigBytes.length; i += 1) {
      r = xorshift32(r);
      bigBytes[i] = 65 + (r % 26);
    }
    fs.writeFileSync(
      path.join(tmpDir, "index_nc_overcap.html"),
      '<!doctype html><script type="module" src="./jenevelle_oversized.mjs"></script>',
    );
    fs.writeFileSync(
      path.join(tmpDir, "jenevelle_oversized.mjs"),
      `export const payload = "${bigBytes.toString("ascii")}";\n`,
    );
    const ncOverCap = walkHtmlDistinctClosure(tmpDir, "index_nc_overcap.html");
    const ncOverCapRejected = !ncOverCap.ok && ncOverCap.sum_brotli_q11_w22_bytes > V5_LOADER_BROTLI_CAP_BYTES;

    // NC-4: Over +147 B delta relative to baseline even while total <= 16,384 B
    const medBytes = Buffer.alloc(600);
    let r2 = 0x2468ace1 >>> 0;
    for (let i = 0; i < medBytes.length; i += 1) {
      r2 = xorshift32(r2);
      medBytes[i] = 65 + (r2 % 26);
    }
    fs.writeFileSync(
      path.join(tmpDir, "index_nc_delta.html"),
      '<!doctype html><script type="module" src="./jenevelle_delta.mjs"></script>',
    );
    fs.writeFileSync(
      path.join(tmpDir, "jenevelle_delta.mjs"),
      `export const d = "${medBytes.toString("ascii")}";\n`,
    );
    const ncDelta = walkHtmlDistinctClosure(tmpDir, "index_nc_delta.html", {
      baselineBrotliBytes: 100,
    });
    const ncDeltaRejected =
      !ncDelta.ok &&
      ncDelta.sum_brotli_q11_w22_bytes <= V5_LOADER_BROTLI_CAP_BYTES &&
      ncDelta.violations.some((v) => v.includes("exceeds admitted max delta"));

    // NC-5: Omitted worker bootstrap from accounting
    fs.writeFileSync(
      path.join(tmpDir, "index_nc_worker.html"),
      '<!doctype html><script type="module" src="./selunecraft_loader_v3.mjs"></script>',
    );
    fs.writeFileSync(
      path.join(tmpDir, "selunecraft_loader_v3.mjs"),
      'export const start = () => new Worker("./selunecraft_worker_bootstrap_v3.mjs", { type: "module" });\n',
    );
    fs.writeFileSync(
      path.join(tmpDir, "selunecraft_worker_bootstrap_v3.mjs"),
      "self.onmessage = () => {};\n",
    );
    const ncWorker = walkHtmlDistinctClosure(tmpDir, "index_nc_worker.html", {
      omitWorkerBootstrap: true,
    });
    const ncWorkerRejected =
      !ncWorker.ok &&
      ncWorker.violations.some((v) => v.includes("Omitted flavor-specific worker bootstrap"));

    const allRejected =
      ncShaderRejected &&
      ncRecoveryRejected &&
      ncOverCapRejected &&
      ncDeltaRejected &&
      ncWorkerRejected;

    return {
      ok: allRejected,
      eager_edge_shader_under_cap: {
        measured_brotli_bytes: ncShader.sum_brotli_q11_w22_bytes,
        under_cap: ncShader.sum_brotli_q11_w22_bytes < V5_LOADER_BROTLI_CAP_BYTES,
        rejected: ncShaderRejected,
        violations: ncShader.violations,
      },
      eager_edge_recovery_under_cap: {
        measured_brotli_bytes: ncRecovery.sum_brotli_q11_w22_bytes,
        under_cap: ncRecovery.sum_brotli_q11_w22_bytes < V5_LOADER_BROTLI_CAP_BYTES,
        rejected: ncRecoveryRejected,
        violations: ncRecovery.violations,
      },
      oversized_over_16384: {
        measured_brotli_bytes: ncOverCap.sum_brotli_q11_w22_bytes,
        budget_bytes: V5_LOADER_BROTLI_CAP_BYTES,
        rejected: ncOverCapRejected,
        violations: ncOverCap.violations,
      },
      over_delta_147_under_cap: {
        measured_brotli_bytes: ncDelta.sum_brotli_q11_w22_bytes,
        baseline_bytes: 100,
        rejected: ncDeltaRejected,
        violations: ncDelta.violations,
      },
      omitted_worker_bootstrap: {
        rejected: ncWorkerRejected,
        violations: ncWorker.violations,
      },
    };
  } finally {
    fs.rmSync(tmpDir, { recursive: true, force: true });
  }
}

export async function runLiveColdRequestBrowserCheck(v5Stubs, browserName = "chromium") {
  const srv = await startServer(0);
  const launched = await launchBrowser(browserName);
  try {
    const perFlavor = {};
    const violations = [];

    for (const flavor of ["app_fast", "app_baseline"]) {
      const routePath = flavor === "app_fast" ? "/app_fast" : "/app_baseline";
      const expectedPreHydrationJs = v5Stubs.flavors[flavor].eager_modules
        .filter((m) => m.via !== "worker_bootstrap")
        .map((m) => m.url)
        .sort();

      // Phase 1: Cold pre-hydration load (`deferTrigger=0`) — verify actual JS requests match static graph and ZERO deferred requests happen!
      const ctxCold = await launched.browser.newContext({ viewport: { width: 1280, height: 720 } });
      const pageCold = await ctxCold.newPage();
      const telCold = await installPageTelemetry(pageCold, { engine: launched.engine });
      await pageCold.goto(`${srv.baseUrl}${routePath}?deferTrigger=0`, { waitUntil: "load" });
      await pageCold.waitForFunction(() => Boolean(window.__jenevelleV5State?.markMap?.controls_hydrated !== undefined), {
        timeout: 10000,
      });
      await telCold.drainCspEvents();

      const coldJsPaths = Array.from(
        new Set(
          telCold.requests
            .map((r) => new URL(r.url).pathname)
            .filter((p) => /\.(m?js)$/i.test(p)),
        ),
      ).sort();
      const coldDeferredRequests = telCold.requests
        .map((r) => new URL(r.url).pathname)
        .filter((p) => p.includes("/deferred/") || p.includes("/manifest-"));
      const coldMatchesStaticGraph =
        JSON.stringify(coldJsPaths) === JSON.stringify(expectedPreHydrationJs) &&
        coldDeferredRequests.length === 0;
      if (!coldMatchesStaticGraph) {
        violations.push(
          `${flavor}: cold pre-hydration requests ${JSON.stringify(coldJsPaths)} != expected ${JSON.stringify(expectedPreHydrationJs)} (deferred=${JSON.stringify(coldDeferredRequests)})`,
        );
      }
      await ctxCold.close();

      // Phase 2: Full post-hydration progressive startup + contrast/hit-target + strict CSP check
      const ctxFull = await launched.browser.newContext({ viewport: { width: 1280, height: 720 } });
      const pageFull = await ctxFull.newPage();
      const telFull = await installPageTelemetry(pageFull, { engine: launched.engine });
      await pageFull.goto(`${srv.baseUrl}${routePath}`, { waitUntil: "load" });
      await pageFull.waitForFunction(
        () => Boolean(window.__jenevelleV5State?.markMap?.deferred_bootstrap_admitted !== undefined),
        { timeout: 10000 },
      );
      await pageFull.waitForFunction(() => Boolean(window.__jenevelleV5State?.workerReady), { timeout: 10000 });
      await telFull.drainCspEvents();

      const runtimeState = await pageFull.evaluate(() => window.__jenevelleV5State);
      const layoutAuditMidnight = await pageFull.evaluate(domContrastAndLayoutAudit);
      await pageFull.click("#btn-theme-toggle");
      const layoutAuditVellum = await pageFull.evaluate(domContrastAndLayoutAudit);
      const fullReqPaths = Array.from(new Set(telFull.requests.map((r) => new URL(r.url).pathname))).sort();

      const m = runtimeState.markMap || {};
      const startupOrderOk =
        typeof m.first_semantic_paint === "number" &&
        typeof m.controls_hydrated === "number" &&
        typeof m.deferred_manifest_trigger === "number" &&
        typeof m.deferred_manifest_verified === "number" &&
        typeof m.deferred_bootstrap_admitted === "number" &&
        m.first_semantic_paint <= m.controls_hydrated &&
        m.controls_hydrated <= m.deferred_manifest_trigger &&
        m.deferred_manifest_trigger <= m.deferred_manifest_verified &&
        m.deferred_manifest_verified <= m.deferred_bootstrap_admitted;

      const a11yOk =
        layoutAuditMidnight.overflowPx === 0 &&
        layoutAuditMidnight.smallTargets.length === 0 &&
        layoutAuditMidnight.gapViolations.length === 0 &&
        layoutAuditMidnight.textContrastFailures.length === 0 &&
        layoutAuditMidnight.uiContrastFailures.length === 0 &&
        layoutAuditVellum.overflowPx === 0 &&
        layoutAuditVellum.smallTargets.length === 0 &&
        layoutAuditVellum.gapViolations.length === 0 &&
        layoutAuditVellum.textContrastFailures.length === 0 &&
        layoutAuditVellum.uiContrastFailures.length === 0;

      const cspAndErrorsOk =
        telFull.consoleErrors.length === 0 &&
        telFull.pageErrors.length === 0 &&
        telFull.applicationCspViolations.length === 0;

      if (!startupOrderOk) violations.push(`${flavor}: startup mark ordering violation: ${JSON.stringify(m)}`);
      if (!runtimeState.manifestVerified) violations.push(`${flavor}: manifest root digest not verified in browser`);
      if (!runtimeState.workerReady) violations.push(`${flavor}: decode worker did not acknowledge ready`);
      if (!a11yOk) violations.push(`${flavor}: contrast/hit-target audit failed`);
      if (!cspAndErrorsOk) violations.push(`${flavor}: console/page/CSP error detected`);

      await ctxFull.close();

      perFlavor[flavor] = {
        ok: coldMatchesStaticGraph && startupOrderOk && runtimeState.manifestVerified && runtimeState.workerReady && a11yOk && cspAndErrorsOk,
        cold_pre_hydration_js_requests: coldJsPaths,
        expected_pre_hydration_js_graph: expectedPreHydrationJs,
        cold_deferred_requests: coldDeferredRequests,
        cold_matches_static_graph: coldMatchesStaticGraph,
        post_hydration_requests: fullReqPaths,
        marks: runtimeState.marks,
        startup_order_ok: startupOrderOk,
        manifest_verified: runtimeState.manifestVerified,
        admitted_deferred_count: runtimeState.admittedDeferred.length,
        worker_ready: runtimeState.workerReady,
        a11y_midnight_and_vellum_ok: a11yOk,
        csp_application_violations: telFull.applicationCspViolations.length,
        console_errors: telFull.consoleErrors.length,
        page_errors: telFull.pageErrors.length,
      };
    }

    // Live Browser Negative Control 1: Tampered manifest root digest must be refused
    const ctxTamper = await launched.browser.newContext();
    const pageTamper = await ctxTamper.newPage();
    await pageTamper.goto(`${srv.baseUrl}/app_fast?tamperManifest=1`, { waitUntil: "load" });
    await pageTamper.waitForFunction(() => Boolean(window.__jenevelleV5State?.refusal), { timeout: 10000 });
    const tamperState = await pageTamper.evaluate(() => window.__jenevelleV5State);
    const ncTamperRejected =
      !tamperState.manifestVerified &&
      tamperState.admittedDeferred.length === 0 &&
      String(tamperState.refusal || "").includes("manifest_root_digest_mismatch");
    if (!ncTamperRejected) {
      violations.push(`Live tampered manifest negative control failed: ${JSON.stringify(tamperState)}`);
    }
    await ctxTamper.close();

    // Live Browser Negative Control 2: Early unlisted deferred shader fetch caught before paint/hydration
    const ctxEarly = await launched.browser.newContext();
    const pageEarly = await ctxEarly.newPage();
    const telEarly = await installPageTelemetry(pageEarly, { engine: launched.engine });
    await pageEarly.goto(`${srv.baseUrl}/neg/early-shader-fetch`, { waitUntil: "load" });
    await pageEarly.waitForFunction(() => Boolean(window.__earlyFetchDone), { timeout: 10000 });
    const earlyDeferredReqs = telEarly.requests
      .map((r) => new URL(r.url).pathname)
      .filter((p) => p.includes("/deferred/"));
    const ncEarlyFetchCaught = earlyDeferredReqs.length > 0;
    if (!ncEarlyFetchCaught) {
      violations.push("Live early-shader-fetch negative control failed to observe early deferred request");
    }
    await ctxEarly.close();

    return {
      ok: violations.length === 0,
      browser: launched.version,
      client: launched.client,
      per_flavor: perFlavor,
      negative_controls: {
        tampered_manifest_root_refused: {
          rejected: ncTamperRejected,
          observed_refusal: tamperState.refusal,
          admitted_deferred_count: tamperState.admittedDeferred.length,
        },
        early_unlisted_shader_fetch_detected: {
          detected: ncEarlyFetchCaught,
          observed_early_deferred_requests: earlyDeferredReqs,
        },
      },
      violations,
    };
  } finally {
    await launched.browser.close();
    await srv.close();
  }
}

export async function runLoaderBudgetGate(opts = {}) {
  const repoRoot = opts.repoRoot || INTEGRATION_ROOT;
  const withBrowser = Boolean(opts.withBrowser);
  const browserName = opts.browser || "chromium";

  const gitInfo = getGitTreeInfo(repoRoot);
  const v3Inherited = measureInheritedV3Roots(repoRoot);
  const rc4Inherited = measureInheritedRc4Roots(repoRoot);
  const v5Stubs = measureV5StubFlavors(rc4Inherited, repoRoot);
  const deterministicNc = runDeterministicNegativeControls();
  const liveBrowser = withBrowser
    ? await runLiveColdRequestBrowserCheck(v5Stubs, browserName)
    : null;

  const allViolations = [
    ...v3Inherited.violations,
    ...rc4Inherited.violations,
    ...v5Stubs.violations,
    ...(liveBrowser ? liveBrowser.violations : []),
  ];
  const passed =
    v3Inherited.ok &&
    rc4Inherited.ok &&
    v5Stubs.ok &&
    deterministicNc.ok &&
    (!liveBrowser || liveBrowser.ok) &&
    allViolations.length === 0;

  return {
    schema: "jenevelle-v5-loader-budget/1",
    requirement_id: "SWB5-124",
    verdict: passed ? "passed" : "failed",
    evidence_tier: "L0",
    generated_at: new Date().toISOString(),
    git: gitInfo,
    brotli_profile: {
      quality: 11,
      lgwin: 22,
      cap_bytes: V5_LOADER_BROTLI_CAP_BYTES,
      max_eager_delta_bytes: V5_LOADER_MAX_EAGER_DELTA_BYTES,
      accounting: "distinct-module-per-flavor-v3-rc4-and-v5",
    },
    v3_inherited_roots: v3Inherited,
    rc4_inherited_roots: rc4Inherited,
    v5_stub_flavors: v5Stubs,
    deterministic_negative_controls: deterministicNc,
    live_browser_cold_request_check: liveBrowser,
    violations: allViolations,
  };
}

// CLI execution
if (process.argv[1] && path.resolve(process.argv[1]) === fileURLToPath(import.meta.url)) {
  const args = process.argv.slice(2);
  let withBrowser = false;
  let browser = "chromium";
  let jsonOut = false;
  let outFile = null;
  for (let i = 0; i < args.length; i += 1) {
    if (args[i] === "--with-browser") withBrowser = true;
    else if (args[i] === "--browser" && args[i + 1]) browser = args[++i];
    else if (args[i] === "--json") jsonOut = true;
    else if (args[i] === "--out" && args[i + 1]) outFile = args[++i];
    else if (args[i] === "--check" && args[i + 1]) i += 1;
  }

  const report = await runLoaderBudgetGate({ withBrowser, browser });
  const serialized = JSON.stringify(report, null, 2) + "\n";
  if (outFile) {
    fs.mkdirSync(path.dirname(path.resolve(outFile)), { recursive: true });
    fs.writeFileSync(outFile, serialized, "utf8");
  }
  if (jsonOut) {
    process.stdout.write(serialized);
  } else {
    const fFast = report.v5_stub_flavors.flavors.app_fast;
    const fBase = report.v5_stub_flavors.flavors.app_baseline;
    console.log(
      `verdict=${report.verdict} requirement=SWB5-124 tier=L0 rc4_recorded=${report.rc4_inherited_roots.recorded_rc4_shared_brotli_bytes}B rc4_reachable=${report.rc4_inherited_roots.reachable_rc4_brotli_bytes}B ` +
        `app_fast_closure=${fFast.closure_brotli_q11_w22_bytes}B(entry=${fFast.standalone_root_stub_brotli_q11_w22_bytes}B,additive=${fFast.rc4_additive_projection_brotli_bytes}B,delta_rec=${fFast.delta_vs_rc4_recorded_bytes}B) ` +
        `app_baseline_closure=${fBase.closure_brotli_q11_w22_bytes}B(entry=${fBase.standalone_root_stub_brotli_q11_w22_bytes}B,additive=${fBase.rc4_additive_projection_brotli_bytes}B,delta_rec=${fBase.delta_vs_rc4_recorded_bytes}B) ` +
        `cap=${V5_LOADER_BROTLI_CAP_BYTES}B browser=${withBrowser ? report.live_browser_cold_request_check.ok : "skipped"}`,
    );
    if (report.violations.length > 0) {
      for (const v of report.violations) console.error(`VIOLATION: ${v}`);
    }
  }
  process.exit(report.verdict === "passed" ? 0 : 1);
}
