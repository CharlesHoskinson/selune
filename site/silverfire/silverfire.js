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

function boot() {
  initDiagrams();
  initTabs();
}

if (document.readyState === "loading") {
  document.addEventListener("DOMContentLoaded", boot);
} else {
  boot();
}
