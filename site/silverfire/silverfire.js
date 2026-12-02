// Silverfire product page: live diagrams from the compiled MoonBit engine, FFI tabs.
// Theme toggle, icons and header behavior come from the shared site script.
import "../js/site.js";
import * as sfCat from "../silverfire-cat/silverfire_cat_mbt.mjs";

const SVG_NS = "http://www.w3.org/2000/svg";

const CAPTIONS = {
  "ecdsa-adt-universal":
    "These universal diagrams show the MoonBit types behind ECDSA. A signature is a product with two projections, the verification outcome is a coproduct that every caller must handle case by case, and an affine point is an element of the equalizer where y² and x³ + ax + b agree.",
  "ecdsa-projective-rcb":
    "This pair of diagrams contrasts a complete projective group-addition refinement against a non-additive map between the base field and the scalar field. Renes–Costello–Batina formulas commute with projectivization onto the elliptic-curve group, while lifting a residue modulo p and reducing modulo n fails to preserve addition.",
  "ecdsa-verify-lows":
    "This pair of diagrams links ECDSA signature verification to a commuting group-action square and models BIP-146 / Cardano CIP-49 low-S canonicalization as a section of a two-element group quotient. Every valid signature shares its orbit with its negated counterpart (r, n − s), so low-S normalization is an idempotent projection and not the identity map.",
  "ecdsa-smc-custody":
    "This monoidal pipeline tracks an elliptic-curve signing request through eight ordered stages, locking private keys and ephemeral nonces onto linear wires that cannot be copied or dropped. Five effect rails each schedule one effectful step (nonce reservation, native signing, self-verification against the stored public key, the custody journal write, and release), and the cryptographic hardness assumptions stay outside the wiring guarantee.",
  "ecdsa-assurance-lanes":
    "This assurance diagram orders ECDSA verification claims in a meet-semilattice where Unsupported sits below NonUpgradable, and both sit below the three mutually incomparable verification lanes Tested, ModelChecked, and Proved. Two barred boundaries keep cryptographic assumptions (A1..A5) and non-native signing (ECDSA-019) separated from verified claims.",
};

const ALLOWED_TAGS = new Set([
  "svg", "title", "desc", "defs", "marker", "pattern", "g", "path", "rect",
  "circle", "line", "text", "tspan",
]);

const ALLOWED_ATTRS = new Set([
  "xmlns", "id", "role", "viewbox", "width", "height", "aria-labelledby",
  "aria-describedby", "class", "x", "y", "x1", "y1", "x2", "y2", "cx", "cy",
  "r", "rx", "ry", "d", "dx", "dy", "fill", "stroke", "stroke-width",
  "stroke-dasharray", "marker-start", "marker-end", "refx", "refy",
  "markerwidth", "markerheight", "orient", "patternunits", "patterntransform",
  "text-anchor", "font-size", "font-weight",
]);

const BUDGET_TIERS = [1152, 960, 860, 672, 560, 420, 340, 280];

const state = {
  preset: "ecdsa-adt-universal",
  overlay: "",
  budget: 0,
  seq: 0,
  presets: new Map(),
};

function clearNode(node) {
  while (node.firstChild) node.removeChild(node.firstChild);
}

function allowedAttr(name, value) {
  const lower = name.toLowerCase();
  if (lower.startsWith("on") || lower === "style" || lower === "href" || lower === "xlink:href") return false;
  if (lower.startsWith("data-sf-") || lower.startsWith("data-cat-")) return true;
  if (!ALLOWED_ATTRS.has(lower)) return false;
  if (/^\s*url\(/i.test(value)) return /^url\(#[-A-Za-z0-9_]+\)$/.test(value.trim());
  return !/javascript:|data:/i.test(value);
}

function cloneSanitized(src) {
  if (src.nodeType === Node.TEXT_NODE) return document.createTextNode(src.nodeValue || "");
  if (src.nodeType !== Node.ELEMENT_NODE) return null;
  const tag = (src.localName || src.nodeName).toLowerCase();
  if (!ALLOWED_TAGS.has(tag)) return null;
  const el = document.createElementNS(SVG_NS, tag);
  for (const attr of Array.from(src.attributes || [])) {
    if (allowedAttr(attr.name, attr.value)) el.setAttribute(attr.name, attr.value);
  }
  for (const child of Array.from(src.childNodes || [])) {
    const clean = cloneSanitized(child);
    if (clean) el.appendChild(clean);
  }
  return el;
}

function parseSvgSafe(text) {
  const doc = new DOMParser().parseFromString(text, "image/svg+xml");
  const root = doc.documentElement;
  if (doc.querySelector("parsererror") || !root || root.localName.toLowerCase() !== "svg") return null;
  return cloneSanitized(root);
}

function quantizeBudget(width) {
  const avail = Math.floor(width);
  for (const tier of BUDGET_TIERS) if (avail >= tier) return tier;
  return Math.max(220, avail);
}

function contentWidth(viewport) {
  if (viewport.clientWidth > 0) {
    const cs = getComputedStyle(viewport);
    const pad = (parseFloat(cs.paddingLeft) || 0) + (parseFloat(cs.paddingRight) || 0);
    const inner = Math.floor(viewport.clientWidth - pad);
    if (inner > 0) return inner;
  }
  return Math.max(240, window.innerWidth - 96);
}

function currentTheme() {
  return document.documentElement.getAttribute("data-theme") === "vellum" ? "vellum" : "midnight";
}

function overlaysFor(presetId) {
  try {
    const parsed = JSON.parse(sfCat.render_preset_json(presetId, ""));
    if (Array.isArray(parsed.counterfactual_overlays)) return parsed.counterfactual_overlays;
    if (parsed.diagram && Array.isArray(parsed.diagram.counterfactual_overlays)) return parsed.diagram.counterfactual_overlays;
  } catch (_) {
    /* fall through */
  }
  return [];
}

function renderDiagram(force) {
  const viewport = document.getElementById("sf-diagram-viewport");
  if (!viewport) return;
  const budget = quantizeBudget(contentWidth(viewport));
  if (!force && budget === state.budget) return;
  state.budget = budget;
  state.seq += 1;
  const text = sfCat.render_preset_svg_ex(state.preset, currentTheme(), state.overlay, budget, `sfp-i${state.seq}`, true);
  const svg = parseSvgSafe(text);
  clearNode(viewport);
  if (svg) {
    viewport.appendChild(svg);
  } else {
    const p = document.createElement("p");
    p.textContent = "The diagram engine returned an SVG that the sanitizer rejected.";
    viewport.appendChild(p);
  }
}

function renderStatus(overlays) {
  const status = document.getElementById("sf-diagram-status");
  if (!status) return;
  if (!state.overlay) {
    status.textContent = "";
    return;
  }
  const ov = overlays.find((o) => o.id === state.overlay);
  status.textContent = ov
    ? `Rejected counterfactual [${ov.error_code}]: ${ov.label}. ${ov.error_message}`
    : `Counterfactual ${state.overlay} is rejected by the validator.`;
}

function renderCounterfactuals() {
  const bar = document.getElementById("sf-counterfactuals");
  if (!bar) return;
  clearNode(bar);
  const overlays = overlaysFor(state.preset);
  const ids = (state.presets.get(state.preset) || {}).counterfactual_ids || overlays.map((o) => o.id);
  for (const id of ids) {
    const ov = overlays.find((o) => o.id === id);
    const btn = document.createElement("button");
    btn.type = "button";
    btn.className = "sf-chip sf-chip-fault";
    btn.setAttribute("aria-pressed", String(state.overlay === id));
    btn.textContent = `Try the fault: ${ov && ov.label ? ov.label : id}`;
    btn.addEventListener("click", () => {
      state.overlay = state.overlay === id ? "" : id;
      renderCounterfactuals();
      renderDiagram(true);
    });
    bar.appendChild(btn);
  }
  renderStatus(overlays);
}

function selectPreset(id, scroll) {
  if (!state.presets.has(id)) return;
  state.preset = id;
  state.overlay = "";
  for (const chip of document.querySelectorAll(".sf-preset-bar .sf-chip")) {
    chip.setAttribute("aria-pressed", String(chip.getAttribute("data-preset") === id));
  }
  const cap = document.getElementById("sf-diagram-caption");
  if (cap) cap.textContent = CAPTIONS[id] || "";
  renderCounterfactuals();
  renderDiagram(true);
  if (scroll) {
    const studio = document.querySelector(".sf-studio");
    if (studio) studio.scrollIntoView({ behavior: "smooth", block: "start" });
  }
}

function initDiagrams() {
  const badge = document.getElementById("sf-engine-badge");
  try {
    const raw = JSON.parse(sfCat.list_presets());
    for (const p of raw.presets || []) state.presets.set(p.id, p);
  } catch (err) {
    if (badge) badge.textContent = "The diagram engine failed to load.";
    return;
  }
  if (badge) badge.textContent = "Rendered by silverfire_cat, compiled from MoonBit";

  for (const chip of document.querySelectorAll(".sf-preset-bar .sf-chip")) {
    chip.addEventListener("click", () => selectPreset(chip.getAttribute("data-preset"), false));
  }
  for (const btn of document.querySelectorAll(".sf-show")) {
    btn.addEventListener("click", () => selectPreset(btn.getAttribute("data-preset"), true));
  }
  selectPreset(state.preset, false);

  const viewport = document.getElementById("sf-diagram-viewport");
  let pending = 0;
  const onResize = () => {
    cancelAnimationFrame(pending);
    pending = requestAnimationFrame(() => renderDiagram(false));
  };
  if (viewport && typeof ResizeObserver !== "undefined") {
    new ResizeObserver(onResize).observe(viewport);
  }
  window.addEventListener("resize", onResize, { passive: true });
}

function initTabs() {
  const tabs = Array.from(document.querySelectorAll("#ffi-tabs [role='tab']"));
  const activate = (tab, focus) => {
    for (const t of tabs) {
      const on = t === tab;
      t.setAttribute("aria-selected", String(on));
      t.tabIndex = on ? 0 : -1;
      const panel = document.getElementById(t.getAttribute("aria-controls"));
      if (panel) panel.hidden = !on;
    }
    if (focus) tab.focus();
  };
  tabs.forEach((tab, i) => {
    tab.addEventListener("click", () => activate(tab, false));
    tab.addEventListener("keydown", (ev) => {
      let next = -1;
      if (ev.key === "ArrowRight") next = (i + 1) % tabs.length;
      else if (ev.key === "ArrowLeft") next = (i - 1 + tabs.length) % tabs.length;
      else if (ev.key === "Home") next = 0;
      else if (ev.key === "End") next = tabs.length - 1;
      if (next >= 0) {
        ev.preventDefault();
        activate(tabs[next], true);
      }
    });
  });
}

/* --------------------------------------------------------------------------
 * Benchmark Workbench (vanilla JS, inline SVG redraw, proof drawer)
 * All numbers come directly from Final RC receipts on HEAD=c4ebcfd.
 * -------------------------------------------------------------------------- */
const RECEIPT_BASE = "https://github.com/CharlesHoskinson/selune/blob/master/";

const BENCH_ROWS = [
  {
    id: "k1-verify",
    label: "secp256k1 verify",
    sub: "192 KiB vs 1 MiB",
    refName: "libsecp256k1 v0.8.0",
    isSign: false,
    x86: { sf: 16.13, ref: 17.65, ratio: 1.09, sfOps: 61984, refOps: 56643 },
    arm: { sf: 18.09, ref: 18.60, ratio: 1.03, sfOps: 55277, refOps: 53763 },
    jsonKey: "engines.silverfire_native.ops.secp256k1_verify vs engines.libsecp256k1.ops.secp256k1_verify",
    tableNote: "192 KiB Silverfire verify table vs 1 MiB libsecp256k1 v0.8.0 (window 15); Silverfire also decompresses 33-byte SEC 1 keys per call.",
    cBenchPath: "examples/oracles/ecdsa/bench/c_bench.c#L773",
    cBenchLabel: "c_bench.c:773 (secp_verify_bench)",
  },
  {
    id: "p256-verify",
    label: "P-256 verify",
    sub: "OpenSSL 3.6.5 EVP",
    refName: "OpenSSL 3.6.5",
    isSign: false,
    x86: { sf: 29.09, ref: 37.98, ratio: 1.31, sfOps: 34375, refOps: 26329 },
    arm: { sf: 33.84, ref: 38.10, ratio: 1.13, sfOps: 29551, refOps: 26247 },
    jsonKey: "engines.silverfire_native.ops.p256_verify vs engines.openssl.ops.p256_verify",
    tableNote: "Silverfire decompresses 33-byte SEC 1 keys and checks strict DER per call; OpenSSL imports key before timing and verifies via EVP.",
    cBenchPath: "examples/oracles/ecdsa/bench/c_bench.c#L328",
    cBenchLabel: "c_bench.c:328 (ossl_verify_bench)",
  },
  {
    id: "k1-sign",
    label: "secp256k1 sign*",
    sub: "22 KiB vs 86 KiB comb",
    refName: "libsecp256k1 v0.8.0",
    isSign: true,
    x86: { sf: 12.99, ref: 12.40, ratio: 0.95, sfOps: 76964, refOps: 80619, durable: 71.99, durableOps: 13891 },
    arm: { sf: 19.24, ref: 14.19, ratio: 0.74, sfOps: 51977, refOps: 70472, durable: 103.81, durableOps: 9633 },
    jsonKey: "engines.silverfire_native.ops.secp256k1_sign_ct (_custody_durable) vs engines.libsecp256k1.ops.secp256k1_sign_ct",
    tableNote: "22 KiB Silverfire comb in 768 B mlocked arena (0 stack alloca, unblinded native) vs 86 KiB randomized libsecp256k1 context. Durable adds +59.00 µs (x86-64) / +84.57 µs (ARM64) for stored-Q self-verify + wal.v3 + anchor sync.",
    cBenchPath: "examples/oracles/ecdsa/bench/c_bench.c#L794",
    cBenchLabel: "c_bench.c:794 (secp_sign_bench)",
  },
  {
    id: "p256-sign",
    label: "P-256 sign",
    sub: "OpenSSL 3.6.5 EVP",
    refName: "OpenSSL 3.6.5",
    isSign: true,
    x86: { sf: 15.73, ref: 14.81, ratio: 0.94, sfOps: 63578, refOps: 67544, durable: 89.40, durableOps: 11185 },
    arm: { sf: 21.54, ref: 14.72, ratio: 0.68, sfOps: 46433, refOps: 67935, durable: 121.30, durableOps: 8244 },
    jsonKey: "engines.silverfire_native.ops.p256_sign_ct (_custody_durable) vs engines.openssl.ops.p256_sign_ct",
    tableNote: "Guarded mlocked arena (768 B workspace, 0 stack alloca, SF-01 RFC 6979) vs OpenSSL 3.6.5 EVP sign. Durable adds +73.67 µs (x86-64) / +99.76 µs (ARM64) for stored-Q self-verify + wal.v3 + anchor sync.",
    cBenchPath: "examples/oracles/ecdsa/bench/c_bench.c#L350",
    cBenchLabel: "c_bench.c:350 (ossl_sign_bench)",
  },
];

const wbState = {
  host: "both",     // "both" | "x86" | "arm"
  scale: "ratio",   // "ratio" | "us" | "ops"
  custody: "guarded", // "guarded" | "durable"
};

function svgEl(tag, attrs, text) {
  const el = document.createElementNS(SVG_NS, tag);
  if (attrs) {
    for (const [k, v] of Object.entries(attrs)) {
      el.setAttribute(k, String(v));
    }
  }
  if (text !== undefined) el.textContent = text;
  return el;
}

function fmtOps(n) {
  return `${Math.round(n).toLocaleString("en-US")}/s`;
}

function showProof(rowId) {
  const drawer = document.getElementById("sf-proof-drawer");
  if (!drawer) return;
  const row = BENCH_ROWS.find((r) => r.id === rowId);
  if (!row) return;
  clearNode(drawer);

  const title = document.createElement("p");
  title.className = "sf-proof-title";
  title.textContent = `Receipt proof: ${row.label} (${row.refName})`;
  drawer.appendChild(title);

  const pKey = document.createElement("p");
  const kStrong = document.createElement("strong");
  kStrong.textContent = "JSON keys: ";
  const kCode = document.createElement("code");
  kCode.textContent = row.jsonKey;
  pKey.appendChild(kStrong);
  pKey.appendChild(kCode);
  drawer.appendChild(pKey);

  const pSha = document.createElement("p");
  const sStrong = document.createElement("strong");
  sStrong.textContent = "Receipts (SHA-256 prefix): ";
  const aX86 = document.createElement("a");
  aX86.href = `${RECEIPT_BASE}openspec/changes/selune-ecdsa/receipts/ecdsa-benchmarks-huginn.json`;
  aX86.textContent = "x86-64 c1b61acf";
  const aArm = document.createElement("a");
  aArm.href = `${RECEIPT_BASE}openspec/changes/selune-ecdsa/receipts/ecdsa-benchmarks.json`;
  aArm.textContent = "ARM64 6d5dc6ce";
  const aBench = document.createElement("a");
  aBench.href = `${RECEIPT_BASE}${row.cBenchPath}`;
  aBench.textContent = row.cBenchLabel;
  pSha.appendChild(sStrong);
  pSha.appendChild(aX86);
  pSha.appendChild(document.createTextNode(" · "));
  pSha.appendChild(aArm);
  pSha.appendChild(document.createTextNode(" · Harness: "));
  pSha.appendChild(aBench);
  drawer.appendChild(pSha);

  const pNote = document.createElement("p");
  pNote.textContent = row.tableNote;
  drawer.appendChild(pNote);
}

function wireMarkInteraction(el, rowId, isSvgGroup) {
  el.setAttribute("tabindex", "0");
  if (isSvgGroup) {
    el.setAttribute("role", "button");
    el.setAttribute("aria-label", `Inspect receipt proof for ${rowId}`);
  }
  el.addEventListener("click", () => showProof(rowId));
  el.addEventListener("keydown", (ev) => {
    if (ev.key === "Enter" || ev.key === " ") {
      ev.preventDefault();
      showProof(rowId);
    }
  });
}

function renderWorkbenchSvg() {
  const svg = document.getElementById("sf-wb-svg");
  if (!svg) return;
  const W = 680;
  const H = 272;
  svg.setAttribute("viewBox", `0 0 ${W} ${H}`);
  svg.setAttribute("width", String(W));
  svg.setAttribute("height", String(H));
  clearNode(svg);

  const hostLabel = wbState.host === "both" ? "x86-64 and ARM64" : wbState.host === "x86" ? "x86-64" : "ARM64";
  const scaleLabel = wbState.scale === "ratio" ? "ratio vs reference" : wbState.scale === "us" ? "median µs/op" : "throughput (ops/s)";
  const custLabel = wbState.custody === "durable" ? "with durable custody sign" : "guarded kernel sign";

  svg.appendChild(svgEl("title", { id: "sf-wb-svg-title" }, `Single-core ECDSA benchmark workbench (${hostLabel}, ${scaleLabel}, ${custLabel})`));
  svg.appendChild(svgEl("desc", { id: "sf-wb-svg-desc" }, "Interactive comparison of secp256k1 and P-256 verify and signing workloads against libsecp256k1 v0.8.0 and OpenSSL 3.6.5."));

  const xLeft = 174;
  const xRight = 494;
  const plotW = xRight - xLeft;
  const rowYs = [66, 118, 170, 222];

  // Header
  if (wbState.scale === "ratio") {
    svg.appendChild(svgEl("text", { x: 8, y: 18, class: "sf-svg-muted" }, "Ratio = ref µs ÷ Silverfire µs (> 1.00× faster)"));
    const legendTxt = wbState.host === "both" ? "■ x86-64   ◇ ARM64" : wbState.host === "x86" ? "■ x86-64 Jasmin" : "◇ ARM64 hybrid";
    svg.appendChild(svgEl("text", { x: 672, y: 18, "text-anchor": "end", class: "sf-svg-mono sf-svg-muted" }, legendTxt));

    const rMin = 0.60;
    const rMax = 1.40;
    const mapX = (r) => xLeft + ((Math.max(rMin, Math.min(rMax, r)) - rMin) / (rMax - rMin)) * plotW;
    const xRef = mapX(1.0);

    svg.appendChild(svgEl("text", { x: xRef, y: 38, "text-anchor": "middle", class: "sf-svg-mono sf-svg-muted" }, "1.00× ref"));
    svg.appendChild(svgEl("line", { x1: xRef, y1: 44, x2: xRef, y2: 242, class: "sf-svg-refline" }));

    for (const tick of [0.60, 0.80, 1.00, 1.20, 1.40]) {
      const tx = mapX(tick);
      svg.appendChild(svgEl("line", { x1: tx, y1: 238, x2: tx, y2: 244, class: "sf-svg-hairline" }));
      svg.appendChild(svgEl("text", { x: tx, y: 260, "text-anchor": "middle", class: "sf-svg-mono sf-svg-muted" }, `${tick.toFixed(2)}×`));
    }

    BENCH_ROWS.forEach((row, idx) => {
      const y = rowYs[idx];
      const g = svgEl("g", { class: "sf-mark", "data-proof": row.id });
      g.appendChild(svgEl("rect", { x: 4, y: y - 22, width: W - 8, height: 44, rx: 4, class: "sf-mark-hit" }));
      g.appendChild(svgEl("line", { x1: xLeft, y1: y, x2: xRight, y2: y, class: "sf-svg-hairline" }));

      const isDurRow = wbState.custody === "durable" && row.isSign;
      g.appendChild(svgEl("text", { x: 8, y: y - 4, class: "sf-svg-bold" }, isDurRow ? `${row.label.replace("*", "")} + durable` : row.label));
      g.appendChild(svgEl("text", { x: 8, y: y + 15, class: "sf-svg-muted" }, isDurRow ? "wal.v3 + anchor + Q4" : row.sub));

      if (isDurRow) {
        g.appendChild(svgEl("text", { x: xRef, y: y + 4, "text-anchor": "middle", class: "sf-svg-muted" }, "no stock ref custody bar"));
        const rightTop = wbState.host === "x86"
          ? `${row.x86.durable.toFixed(2)} µs`
          : wbState.host === "arm"
            ? `${row.arm.durable.toFixed(2)} µs`
            : `${row.x86.durable.toFixed(2)} / ${row.arm.durable.toFixed(2)} µs`;
        const rightBot = wbState.host === "both" ? "x86-64 / ARM64 total" : "durable custody total";
        g.appendChild(svgEl("text", { x: 672, y: y - 4, "text-anchor": "end", class: "sf-svg-mono" }, rightTop));
        g.appendChild(svgEl("text", { x: 672, y: y + 15, "text-anchor": "end", class: "sf-svg-muted" }, rightBot));
      } else {
        if (wbState.host === "both" || wbState.host === "x86") {
          const xVal = mapX(row.x86.ratio);
          const bx = Math.min(xRef, xVal);
          const bw = Math.max(2, Math.abs(xVal - xRef));
          g.appendChild(svgEl("rect", { x: bx.toFixed(1), y: y - 6, width: bw.toFixed(1), height: 12, rx: 2, class: "sf-svg-bar-x86" }));
        }
        if (wbState.host === "both" || wbState.host === "arm") {
          const ax = mapX(row.arm.ratio);
          const pts = `${ax.toFixed(1)},${y - 6} ${(ax + 6).toFixed(1)},${y} ${ax.toFixed(1)},${y + 6} ${(ax - 6).toFixed(1)},${y}`;
          g.appendChild(svgEl("polygon", { points: pts, class: "sf-svg-diamond" }));
        }
        let line1;
        let line2;
        if (wbState.host === "both") {
          line1 = `${row.x86.ratio.toFixed(2)}× x86 · ${row.arm.ratio.toFixed(2)}× ARM`;
          line2 = `${row.x86.sf.toFixed(2)} / ${row.x86.ref.toFixed(2)} µs`;
        } else if (wbState.host === "x86") {
          line1 = `${row.x86.sf.toFixed(2)} / ${row.x86.ref.toFixed(2)} µs`;
          line2 = `${row.x86.ratio.toFixed(2)}× vs ref`;
        } else {
          line1 = `${row.arm.sf.toFixed(2)} / ${row.arm.ref.toFixed(2)} µs`;
          line2 = `${row.arm.ratio.toFixed(2)}× vs ref`;
        }
        g.appendChild(svgEl("text", { x: 672, y: y - 4, "text-anchor": "end", class: "sf-svg-mono" }, line1));
        g.appendChild(svgEl("text", { x: 672, y: y + 15, "text-anchor": "end", class: "sf-svg-mono sf-svg-muted" }, line2));
      }
      wireMarkInteraction(g, row.id, true);
      svg.appendChild(g);
    });
  } else {
    // Absolute linear scale: µs (lower is better) or ops/s (higher is better)
    const isUs = wbState.scale === "us";
    const useHost = wbState.host === "arm" ? "arm" : "x86";
    const maxVal = isUs
      ? (wbState.custody === "durable" ? 130 : 42)
      : 90000;
    const mapX = (v) => xLeft + (Math.min(maxVal, v) / maxVal) * plotW;

    const headLeft = isUs
      ? (wbState.host === "both" ? "Median µs/op (x86-64 bars, ARM64 ◇)" : `Median µs/op (${useHost === "arm" ? "ARM64" : "x86-64"})`)
      : `Single-core ops/s (${useHost === "arm" ? "ARM64" : "x86-64"})`;
    svg.appendChild(svgEl("text", { x: 8, y: 18, class: "sf-svg-muted" }, headLeft));
    const legRight = wbState.custody === "durable" && isUs
      ? "■ Kernel  ■ Durable  ■ Ref"
      : "■ Silverfire   ■ Reference";
    svg.appendChild(svgEl("text", { x: 672, y: 18, "text-anchor": "end", class: "sf-svg-mono sf-svg-muted" }, legRight));

    const ticks = isUs
      ? (wbState.custody === "durable" ? [0, 30, 60, 90, 120] : [0, 10, 20, 30, 40])
      : [0, 20000, 40000, 60000, 80000];
    for (const t of ticks) {
      const tx = mapX(t);
      svg.appendChild(svgEl("line", { x1: tx, y1: 38, x2: tx, y2: 242, class: "sf-svg-hairline" }));
      const tLbl = isUs ? `${t} µs` : t === 0 ? "0" : `${t / 1000}k`;
      svg.appendChild(svgEl("text", { x: tx, y: 260, "text-anchor": "middle", class: "sf-svg-mono sf-svg-muted" }, tLbl));
    }

    BENCH_ROWS.forEach((row, idx) => {
      const y = rowYs[idx];
      const d = row[useHost];
      const isDurRow = wbState.custody === "durable" && row.isSign;
      const g = svgEl("g", { class: "sf-mark", "data-proof": row.id });
      g.appendChild(svgEl("rect", { x: 4, y: y - 22, width: W - 8, height: 44, rx: 4, class: "sf-mark-hit" }));
      g.appendChild(svgEl("text", { x: 8, y: y - 4, class: "sf-svg-bold" }, isDurRow ? `${row.label.replace("*", "")} + durable` : row.label));
      g.appendChild(svgEl("text", { x: 8, y: y + 15, class: "sf-svg-muted" }, isDurRow ? "wal.v3 + anchor + Q4" : row.refName));

      if (isUs) {
        if (isDurRow) {
          const wK = Math.max(2, mapX(d.sf) - xLeft);
          const wD = Math.max(2, mapX(d.durable) - mapX(d.sf));
          g.appendChild(svgEl("rect", { x: xLeft, y: y - 7, width: wK.toFixed(1), height: 14, class: "sf-svg-seg-kernel" }));
          g.appendChild(svgEl("rect", { x: (xLeft + wK).toFixed(1), y: y - 7, width: wD.toFixed(1), height: 14, class: "sf-svg-seg-durable" }));
          if (wbState.host === "both") {
            const ax = mapX(row.arm.durable);
            const pts = `${ax.toFixed(1)},${y - 6} ${(ax + 6).toFixed(1)},${y} ${ax.toFixed(1)},${y + 6} ${(ax - 6).toFixed(1)},${y}`;
            g.appendChild(svgEl("polygon", { points: pts, class: "sf-svg-diamond" }));
          }
          g.appendChild(svgEl("text", { x: 672, y: y - 4, "text-anchor": "end", class: "sf-svg-mono" }, `${d.durable.toFixed(2)} µs total`));
          g.appendChild(svgEl("text", { x: 672, y: y + 15, "text-anchor": "end", class: "sf-svg-mono sf-svg-muted" }, wbState.host === "both" ? `ARM64: ${row.arm.durable.toFixed(2)} µs` : "no ref custody bar"));
        } else {
          const wSf = Math.max(2, mapX(d.sf) - xLeft);
          const wRef = Math.max(2, mapX(d.ref) - xLeft);
          g.appendChild(svgEl("rect", { x: xLeft, y: y - 10, width: wSf.toFixed(1), height: 9, rx: 2, class: "sf-svg-bar-x86" }));
          g.appendChild(svgEl("rect", { x: xLeft, y: y + 1, width: wRef.toFixed(1), height: 9, rx: 2, class: "sf-svg-bar-ref" }));
          if (wbState.host === "both") {
            const ax = mapX(row.arm.sf);
            const pts = `${ax.toFixed(1)},${y - 11} ${(ax + 5).toFixed(1)},${y - 5.5} ${ax.toFixed(1)},${y} ${(ax - 5).toFixed(1)},${y - 5.5}`;
            g.appendChild(svgEl("polygon", { points: pts, class: "sf-svg-diamond" }));
          }
          g.appendChild(svgEl("text", { x: 672, y: y - 4, "text-anchor": "end", class: "sf-svg-mono" }, `${d.sf.toFixed(2)} / ${d.ref.toFixed(2)} µs`));
          g.appendChild(svgEl("text", { x: 672, y: y + 15, "text-anchor": "end", class: "sf-svg-mono sf-svg-muted" }, wbState.host === "both" ? `ARM64: ${row.arm.sf.toFixed(2)} µs` : `${d.ratio.toFixed(2)}× vs ref`));
        }
      } else {
        const sfVal = isDurRow ? d.durableOps : d.sfOps;
        const wSf = Math.max(2, mapX(sfVal) - xLeft);
        g.appendChild(svgEl("rect", { x: xLeft, y: isDurRow ? y - 6 : y - 10, width: wSf.toFixed(1), height: isDurRow ? 12 : 9, rx: 2, class: isDurRow ? "sf-svg-seg-durable" : "sf-svg-bar-x86" }));
        if (!isDurRow) {
          const wRef = Math.max(2, mapX(d.refOps) - xLeft);
          g.appendChild(svgEl("rect", { x: xLeft, y: y + 1, width: wRef.toFixed(1), height: 9, rx: 2, class: "sf-svg-bar-ref" }));
        }
        g.appendChild(svgEl("text", { x: 672, y: y - 4, "text-anchor": "end", class: "sf-svg-mono" }, fmtOps(sfVal)));
        g.appendChild(svgEl("text", { x: 672, y: y + 15, "text-anchor": "end", class: "sf-svg-mono sf-svg-muted" }, isDurRow ? "durable custody" : `ref ${fmtOps(d.refOps)}`));
      }
      wireMarkInteraction(g, row.id, true);
      svg.appendChild(g);
    });
  }
}

function initWorkbench() {
  const buttons = Array.from(document.querySelectorAll(".sf-wb-btn[data-wb-group]"));
  buttons.forEach((btn) => {
    btn.addEventListener("click", () => {
      const grp = btn.getAttribute("data-wb-group");
      const val = btn.getAttribute("data-wb-val");
      if (!grp || !val) return;
      wbState[grp] = val;
      for (const b of buttons) {
        if (b.getAttribute("data-wb-group") === grp) {
          b.setAttribute("aria-pressed", String(b === btn));
        }
      }
      renderWorkbenchSvg();
    });
  });

  for (const el of document.querySelectorAll("#sf-hero-ratio-svg [data-proof]")) {
    const id = el.getAttribute("data-proof");
    if (id) wireMarkInteraction(el, id, true);
  }
  for (const el of document.querySelectorAll("#benchmarks tr[data-proof]")) {
    const id = el.getAttribute("data-proof");
    if (id) wireMarkInteraction(el, id, false);
  }

  renderWorkbenchSvg();
  showProof("k1-verify");
}

function boot() {
  initDiagrams();
  initTabs();
  initWorkbench();
}

if (document.readyState === "loading") {
  document.addEventListener("DOMContentLoaded", boot);
} else {
  boot();
}
