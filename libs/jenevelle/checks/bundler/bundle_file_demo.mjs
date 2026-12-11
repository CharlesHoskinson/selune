#!/usr/bin/env node
/**
 * Zero-dependency single-file `file://` HTML bundler for interactive WebGL2/WebGPU + MoonBit/PBR animation demos.
 *
 * Converts a strict-CSP modular ES-module app + CSS + binary assets (.glb/.png/.bin/.json)
 * into ONE self-contained classic-script HTML file that opens directly via `file://` (double-click
 * from Windows Explorer, macOS Finder, or Linux) with ZERO server, ZERO CORS errors, ZERO `eval()`,
 * ZERO `new Function()`, and ZERO external network requests.
 *
 * Usage:
 *   node bundle_file_demo.mjs \
 *     --html web/index.html \
 *     --css web/style.css \
 *     --entry web/app.mjs \
 *     --map /dist/=mbt/dist/ \
 *     --assets assets/ \
 *     --asset-ext .glb,.bin,.png \
 *     --out demo.html
 */

import crypto from "node:crypto";
import fs from "node:fs";
import path from "node:path";

function parseArgs(argv) {
  const opts = {
    html: null,
    css: [],
    entry: null,
    maps: [],
    assetsDir: null,
    assetExts: [".glb", ".bin", ".png", ".jpg", ".webp"],
    out: null,
    json: false,
  };
  for (let i = 0; i < argv.length; i += 1) {
    const a = argv[i];
    if (a === "--html" && argv[i + 1]) opts.html = path.resolve(argv[++i]);
    else if (a === "--css" && argv[i + 1]) opts.css.push(path.resolve(argv[++i]));
    else if (a === "--entry" && argv[i + 1]) opts.entry = path.resolve(argv[++i]);
    else if (a === "--map" && argv[i + 1]) {
      const raw = argv[++i];
      const eq = raw.indexOf("=");
      if (eq <= 0) throw new Error(`Invalid --map '${raw}', expected /prefix/=dir`);
      opts.maps.push({ prefix: raw.slice(0, eq), dir: path.resolve(raw.slice(eq + 1)) });
    } else if (a === "--assets" && argv[i + 1]) opts.assetsDir = path.resolve(argv[++i]);
    else if (a === "--asset-ext" && argv[i + 1]) {
      opts.assetExts = argv[++i]
        .split(",")
        .map((s) => s.trim().toLowerCase())
        .filter(Boolean);
    } else if (a === "--out" && argv[i + 1]) opts.out = path.resolve(argv[++i]);
    else if (a === "--json") opts.json = true;
  }
  if (!opts.html || !opts.entry || !opts.out) {
    throw new Error("Required flags: --html <file> --entry <mjs> --out <html-file>");
  }
  return opts;
}

function escapeScriptClose(str) {
  return str.replace(/<\/script/gi, "<\\/script");
}

function resolveImport(fromFile, spec, maps) {
  for (const m of maps) {
    if (spec.startsWith(m.prefix)) {
      return path.resolve(m.dir, spec.slice(m.prefix.length));
    }
  }
  if (spec.startsWith("./") || spec.startsWith("../")) {
    return path.resolve(path.dirname(fromFile), spec);
  }
  throw new Error(`Unmapped module specifier '${spec}' imported from ${fromFile}. Pass --map /prefix/=dir.`);
}

// Parse static ES module imports/exports at line level and rewrite into classic-script module factory body.
// Designed for standard ESM (MoonBit foreign_library `.mjs` bridges and hand-written `.mjs` web modules).
function transformModuleToFactoryBody(filePath, source, resolveSpecId) {
  const deps = [];
  const exportBindings = [];
  let out = source.replace(/^\uFEFF/, "");

  // 1. Rewrite `import * as Name from "spec";`
  out = out.replace(
    /^[ \t]*import\s+\*\s+as\s+([A-Za-z_$][\w$]*)\s+from\s+["']([^"']+)["']\s*;?[ \t]*$/gm,
    (_, localName, spec) => {
      const id = resolveSpecId(filePath, spec);
      deps.push(id);
      return `const ${localName} = __require(${JSON.stringify(id)});`;
    },
  );

  // 2. Rewrite multi-line or single-line `import { a, b as c } from "spec";`
  out = out.replace(
    /^[ \t]*import\s*\{([\s\S]*?)\}\s*from\s+["']([^"']+)["']\s*;?[ \t]*$/gm,
    (_, specList, spec) => {
      const id = resolveSpecId(filePath, spec);
      deps.push(id);
      const destruct = specList
        .split(",")
        .map((s) => s.trim())
        .filter(Boolean)
        .map((item) => {
          const m = /^([A-Za-z_$][\w$]*)\s+as\s+([A-Za-z_$][\w$]*)$/.exec(item);
          return m ? `${m[1]}: ${m[2]}` : item;
        })
        .join(", ");
      return `const { ${destruct} } = __require(${JSON.stringify(id)});`;
    },
  );

  // 3. Rewrite `import Name from "spec";`
  out = out.replace(
    /^[ \t]*import\s+([A-Za-z_$][\w$]*)\s+from\s+["']([^"']+)["']\s*;?[ \t]*$/gm,
    (_, localName, spec) => {
      const id = resolveSpecId(filePath, spec);
      deps.push(id);
      return `const ${localName} = __require(${JSON.stringify(id)}).default;`;
    },
  );

  // 4. Rewrite `export async function foo` / `export function foo`
  out = out.replace(
    /^([ \t]*)export\s+(async\s+)?function\s+([A-Za-z_$][\w$]*)/gm,
    (_, indent, asyncKw, fnName) => {
      exportBindings.push({ exp: fnName, local: fnName });
      return `${indent}${asyncKw || ""}function ${fnName}`;
    },
  );

  // 5. Rewrite `export const|let|var|class Foo`
  out = out.replace(
    /^([ \t]*)export\s+(const|let|var|class)\s+([A-Za-z_$][\w$]*)/gm,
    (_, indent, kw, name) => {
      exportBindings.push({ exp: name, local: name });
      return `${indent}${kw} ${name}`;
    },
  );

  // 6. Rewrite `export { a as b, c };` (including MoonBit's trailing export block)
  out = out.replace(/^[ \t]*export\s*\{([\s\S]*?)\}\s*;?[ \t]*$/gm, (_, list) => {
    const assigns = [];
    for (const rawItem of list.split(",")) {
      const item = rawItem.trim();
      if (!item) continue;
      const m = /^([A-Za-z_$][\w$]*)\s+as\s+([A-Za-z_$][\w$]*)$/.exec(item);
      if (m) {
        assigns.push(`__exports[${JSON.stringify(m[2])}] = ${m[1]};`);
      } else {
        assigns.push(`__exports[${JSON.stringify(item)}] = ${item};`);
      }
    }
    return assigns.join("\n");
  });

  // 7. Rewrite `export default ...`
  out = out.replace(/^([ \t]*)export\s+default\s+/gm, "$1__exports.default = ");

  if (exportBindings.length > 0) {
    const tail = exportBindings
      .map((b) => `__exports[${JSON.stringify(b.exp)}] = ${b.local};`)
      .join("\n");
    out = `${out}\n${tail}\n`;
  }

  return { deps, body: out };
}

function main() {
  const opts = parseArgs(process.argv.slice(2));
  const idByPath = new Map();
  let nextId = 0;
  const getId = (absPath) => {
    if (!idByPath.has(absPath)) {
      idByPath.set(absPath, `m${nextId++}:${path.basename(absPath)}`);
    }
    return idByPath.get(absPath);
  };

  const visited = new Set();
  const ordered = [];

  function walk(absPath) {
    if (visited.has(absPath)) return;
    visited.add(absPath);
    if (!fs.existsSync(absPath)) {
      throw new Error(`Missing module file: ${absPath}`);
    }
    const raw = fs.readFileSync(absPath, "utf8");
    const modId = getId(absPath);
    const childPaths = [];
    const { body } = transformModuleToFactoryBody(absPath, raw, (fromFile, spec) => {
      const resolved = resolveImport(fromFile, spec, opts.maps);
      childPaths.push(resolved);
      return getId(resolved);
    });
    for (const cp of childPaths) {
      walk(cp);
    }
    ordered.push({ id: modId, path: absPath, body });
  }

  walk(opts.entry);
  const entryId = getId(opts.entry);

  // Collect binary assets into base64 JSON dictionary
  const embeddedAssets = Object.create(null);
  const assetStats = [];
  if (opts.assetsDir && fs.existsSync(opts.assetsDir)) {
    const names = fs.readdirSync(opts.assetsDir).sort();
    for (const name of names) {
      const full = path.join(opts.assetsDir, name);
      if (!fs.statSync(full).isFile()) continue;
      const ext = path.extname(name).toLowerCase();
      if (!opts.assetExts.includes(ext)) continue;
      const buf = fs.readFileSync(full);
      embeddedAssets[name] = buf.toString("base64");
      assetStats.push({
        name,
        bytes: buf.byteLength,
        sha256: crypto.createHash("sha256").update(buf).digest("hex"),
      });
    }
  }

  // Inline CSS
  const cssText = opts.css.map((p) => fs.readFileSync(p, "utf8")).join("\n\n");

  // Assemble single classic-script IIFE bundle (zero `type="module"`, zero `import`, zero `eval`)
  const bundleChunks = [
    "(function () {",
    '  "use strict";',
    "  const __factories = Object.create(null);",
    "  const __cache = Object.create(null);",
    "  function __require(id) {",
    "    if (__cache[id]) return __cache[id];",
    "    const fn = __factories[id];",
    '    if (!fn) throw new Error("Missing bundled module: " + id);',
    "    const exp = Object.create(null);",
    "    __cache[id] = exp;",
    "    fn(exp, __require);",
    "    return exp;",
    "  }",
  ];
  for (const mod of ordered) {
    bundleChunks.push(`  __factories[${JSON.stringify(mod.id)}] = function (__exports, __require) {`);
    bundleChunks.push(escapeScriptClose(mod.body));
    bundleChunks.push("  };");
  }
  bundleChunks.push(`  __require(${JSON.stringify(entryId)});`);
  bundleChunks.push("})();");
  const jsBundle = bundleChunks.join("\n");

  // Rewrite HTML shell: strip external <link rel="stylesheet"> and <script type="module">, inject <style>, embedded assets JSON, and classic <script>
  let html = fs.readFileSync(opts.html, "utf8");
  html = html.replace(/<link\b[^>]*rel=["']stylesheet["'][^>]*>\s*/gi, "");
  html = html.replace(/<script\b[^>]*type=["']module["'][^>]*>[\s\S]*?<\/script>\s*/gi, "");

  const styleTag = cssText ? `  <style>\n${escapeScriptClose(cssText)}\n  </style>\n` : "";
  if (/<\/head>/i.test(html)) {
    html = html.replace(/<\/head>/i, `${styleTag}</head>`);
  } else {
    html = `${styleTag}${html}`;
  }

  const assetsTag = `  <script id="embedded-assets" type="application/json">${escapeScriptClose(JSON.stringify(embeddedAssets))}</script>\n`;
  const scriptTag = `  <script>\n${jsBundle}\n  </script>\n`;
  if (/<\/body>/i.test(html)) {
    html = html.replace(/<\/body>/i, `${assetsTag}${scriptTag}</body>`);
  } else {
    html = `${html}\n${assetsTag}${scriptTag}`;
  }

  // Self-check output for file:// blockers
  if (/<script\b[^>]*type=["']module["']/i.test(html)) {
    throw new Error("Bundled HTML still contains <script type=\"module\"> (breaks file:// CORS)");
  }

  fs.mkdirSync(path.dirname(opts.out), { recursive: true });
  fs.writeFileSync(opts.out, html, "utf8");
  const outBuf = fs.readFileSync(opts.out);
  const summary = {
    ok: true,
    out: opts.out,
    bytes: outBuf.byteLength,
    sha256: crypto.createHash("sha256").update(outBuf).digest("hex"),
    modules_bundled: ordered.map((m) => path.basename(m.path)),
    assets_embedded: assetStats,
  };
  if (opts.json) {
    console.log(JSON.stringify(summary, null, 2));
  } else {
    console.log(
      `BUNDLED_FILE_DEMO: ${opts.out} (${(outBuf.byteLength / 1048576).toFixed(2)} MiB, ${ordered.length} modules, ${assetStats.length} assets, sha256=${summary.sha256.slice(0, 12)})`,
    );
  }
}

main();
