import * as sfCat from "./silverfire_cat_mbt.mjs";

const SVG_NS = "http://www.w3.org/2000/svg";
const MATH_NS = "http://www.w3.org/1998/Math/MathML";

const ALLOWED_SVG_TAGS = new Set([
  "svg",
  "title",
  "desc",
  "defs",
  "marker",
  "pattern",
  "g",
  "path",
  "rect",
  "circle",
  "line",
  "text",
  "tspan",
]);

const ALLOWED_SVG_ATTRS = new Set([
  "xmlns",
  "id",
  "role",
  "viewbox",
  "width",
  "height",
  "aria-labelledby",
  "aria-describedby",
  "class",
  "x",
  "y",
  "x1",
  "y1",
  "x2",
  "y2",
  "cx",
  "cy",
  "r",
  "rx",
  "ry",
  "d",
  "dx",
  "dy",
  "fill",
  "stroke",
  "stroke-width",
  "stroke-dasharray",
  "marker-start",
  "marker-end",
  "refx",
  "refy",
  "markerwidth",
  "markerheight",
  "orient",
  "patternunits",
  "patterntransform",
  "text-anchor",
  "font-size",
  "font-weight",
]);

const state = {
  theme: "midnight",
  domainFilter: "all",
  presets: [],
  activeOverlays: new Map(),
  selectedIds: new Map(),
  mountSeq: 0,
  cardControllers: new Map(),
};

const DOMAINS = [
  { id: "all", label: "All Domains (9)" },
  { id: "ecdsa", label: "Silverfire ECDSA (5)" },
  { id: "schnorr", label: "Schnorr / Sigma (1)" },
  { id: "bls", label: "BLS12-381 Pairing (1)" },
  { id: "conway", label: "Cardano Conway STS (2)" },
];

function diagramFamilyLabel(kind) {
  switch (kind) {
    case "commutative_diagram":
      return "Classical Universal / Commutative (tikz-cd)";
    case "functor_diagram":
      return "Functor & Naturality (tikz-cd)";
    case "string_diagram":
      return "Monoidal String Diagram";
    case "assurance_diagram":
      return "Assurance Poset";
    default:
      return kind || "Categorical Diagram";
  }
}

function nextInstancePrefix() {
  state.mountSeq += 1;
  return `sfcat-i${state.mountSeq}`;
}

const BUDGET_TIERS = [1152, 960, 860, 672, 560, 420, 340, 280];

// R2-10: NEVER round up past measured viewport content width!
function quantizeBudget(contentWidth) {
  const avail = Math.floor(contentWidth);
  for (const tier of BUDGET_TIERS) {
    if (avail >= tier) return tier;
  }
  return Math.max(220, avail);
}

function measureViewportContentWidth(viewport) {
  if (viewport && viewport.clientWidth > 0) {
    const cs = getComputedStyle(viewport);
    const padX = (parseFloat(cs.paddingLeft) || 0) + (parseFloat(cs.paddingRight) || 0);
    const inner = Math.floor(viewport.clientWidth - padX);
    if (inner > 0) return inner;
  }
  const winW = typeof window !== "undefined" ? window.innerWidth : 1280;
  return Math.max(240, winW - 96);
}

function classifyDomain(id) {
  if (id.startsWith("ecdsa-")) return "ecdsa";
  if (id.startsWith("schnorr-")) return "schnorr";
  if (id.startsWith("bls-")) return "bls";
  if (id.startsWith("conway-")) return "conway";
  return "other";
}

function domainBadgeLabel(id) {
  const d = classifyDomain(id);
  if (d === "ecdsa") return "Silverfire ECDSA";
  if (d === "schnorr") return "Schnorr / Sigma";
  if (d === "bls") return "BLS12-381 Pairings";
  if (d === "conway") return "Cardano Conway STS";
  return "Silverfire Algebra";
}

function announce(text) {
  const el = document.getElementById("live-announcer");
  if (el) el.textContent = text;
}

function clearNode(node) {
  while (node.firstChild) {
    node.removeChild(node.firstChild);
  }
}

function isAllowedSvgAttr(name, value) {
  const lower = name.toLowerCase();
  if (lower.startsWith("on") || lower === "style" || lower === "href" || lower === "xlink:href") {
    return false;
  }
  if (lower.startsWith("data-sf-") || lower.startsWith("data-cat-")) {
    return true;
  }
  if (!ALLOWED_SVG_ATTRS.has(lower)) {
    return false;
  }
  if (/^\s*url\(/i.test(value)) {
    return /^url\(#[-A-Za-z0-9_]+\)$/.test(value.trim());
  }
  if (/javascript:|data:/i.test(value)) {
    return false;
  }
  return true;
}

function cloneSanitizedSvgNode(srcNode) {
  if (srcNode.nodeType === Node.TEXT_NODE) {
    return document.createTextNode(srcNode.nodeValue || "");
  }
  if (srcNode.nodeType !== Node.ELEMENT_NODE) {
    return null;
  }
  const tag = srcNode.localName ? srcNode.localName.toLowerCase() : srcNode.nodeName.toLowerCase();
  if (!ALLOWED_SVG_TAGS.has(tag)) {
    return null;
  }
  const el = document.createElementNS(SVG_NS, tag);
  for (const attr of Array.from(srcNode.attributes || [])) {
    if (isAllowedSvgAttr(attr.name, attr.value)) {
      el.setAttribute(attr.name, attr.value);
    }
  }
  for (const child of Array.from(srcNode.childNodes || [])) {
    const cleanChild = cloneSanitizedSvgNode(child);
    if (cleanChild) {
      el.appendChild(cleanChild);
    }
  }
  return el;
}

function parseSvgSafe(svgText) {
  const parser = new DOMParser();
  const doc = parser.parseFromString(svgText, "image/svg+xml");
  const parseErr = doc.querySelector("parsererror");
  const root = doc.documentElement;
  if (parseErr || !root || root.localName.toLowerCase() !== "svg") {
    const fallback = document.createElement("p");
    fallback.textContent = "Unable to parse SVG diagram.";
    return fallback;
  }
  const cleanRoot = cloneSanitizedSvgNode(root);
  if (!cleanRoot) {
    const fallback = document.createElement("p");
    fallback.textContent = "Diagram rejected by SVG sanitizer.";
    return fallback;
  }
  return cleanRoot;
}

function downloadSvg(presetId, overlayId) {
  // Always generate a self-contained standalone .svg (`inline_mode = false`) with scoped styles
  const standaloneSvg = sfCat.render_preset_svg_ex(
    presetId,
    state.theme,
    overlayId,
    0,
    `dl-${presetId}`,
    false
  );
  const blob = new Blob([standaloneSvg], { type: "image/svg+xml;charset=utf-8" });
  const url = URL.createObjectURL(blob);
  const a = document.createElement("a");
  a.href = url;
  a.download = `silverfire-${presetId}-${state.theme}.svg`;
  document.body.appendChild(a);
  a.click();
  document.body.removeChild(a);
  URL.revokeObjectURL(url);
}

function mathEl(tag, text) {
  const el = document.createElementNS(MATH_NS, tag);
  if (text !== undefined) el.textContent = text;
  return el;
}

function buildPresetMathML(presetId, selectedItem) {
  const math = mathEl("math");
  math.setAttribute("display", "inline");
  const row = mathEl("mrow");

  if (selectedItem && selectedItem.label && selectedItem.kind === "face-commutes") {
    row.appendChild(mathEl("mtext", selectedItem.label));
    math.appendChild(row);
    return math;
  }

  if (presetId === "ecdsa-adt-universal") {
    row.appendChild(mathEl("mtext", "Prod: "));
    row.appendChild(mathEl("msub", undefined));
    row.lastChild.appendChild(mathEl("mi", "π"));
    row.lastChild.appendChild(mathEl("mi", "i"));
    row.appendChild(mathEl("mo", "∘"));
    row.appendChild(mathEl("mo", "⟨"));
    row.appendChild(mathEl("mi", "f"));
    row.appendChild(mathEl("mo", ","));
    row.appendChild(mathEl("mi", "g"));
    row.appendChild(mathEl("mo", "⟩"));
    row.appendChild(mathEl("mo", "="));
    row.appendChild(mathEl("msub", undefined));
    row.lastChild.appendChild(mathEl("mi", "f"));
    row.lastChild.appendChild(mathEl("mi", "i"));
    row.appendChild(mathEl("mo", ","));
    row.appendChild(mathEl("mtext", " ⟨π₁,π₂⟩=id  |  Sum: [h₁,h₂]∘ιᵢ=hᵢ, [ι₁,ι₂]=id  |  Eq(E_aff): y²∘m=(x³+ax+b)∘m ⇒ ∃!u, e∘u=m"));
  } else if (presetId === "ecdsa-smc-custody") {
    row.appendChild(mathEl("mi", "d"));
    row.appendChild(mathEl("mo", "⊗"));
    row.appendChild(mathEl("mi", "k"));
    row.appendChild(mathEl("mo", "⊗"));
    row.appendChild(mathEl("mi", "z"));
    row.appendChild(mathEl("mo", "→"));
    row.appendChild(mathEl("mo", "("));
    row.appendChild(mathEl("mi", "r"));
    row.appendChild(mathEl("mo", ","));
    row.appendChild(mathEl("mi", "s"));
    row.appendChild(mathEl("mo", ")"));
  } else if (presetId === "ecdsa-projective-rcb") {
    row.appendChild(mathEl("mi", "π"));
    row.appendChild(mathEl("mo", "∘"));
    row.appendChild(mathEl("msub", undefined));
    row.lastChild.appendChild(mathEl("mi", "add"));
    row.lastChild.appendChild(mathEl("mtext", "RCB"));
    row.appendChild(mathEl("mo", "="));
    row.appendChild(mathEl("mo", "("));
    row.appendChild(mathEl("mo", "+"));
    row.appendChild(mathEl("mo", ")"));
    row.appendChild(mathEl("mo", "∘"));
    row.appendChild(mathEl("mo", "("));
    row.appendChild(mathEl("mi", "π"));
    row.appendChild(mathEl("mo", "×"));
    row.appendChild(mathEl("mi", "π"));
    row.appendChild(mathEl("mo", ")"));
    row.appendChild(mathEl("mtext", "  (char≠2,3; NoTwoTorsion)"));
  } else if (presetId === "ecdsa-verify-lows") {
    row.appendChild(mathEl("mtext", "L1 (s≠0, Q=[d]G, sk=z+rd): "));
    row.appendChild(mathEl("mtext", "[z/s]G + [r/s]Q = [k]G   |   L2 (fixed Q, z, r; odd n≥3, 1≤s<n): "));
    row.appendChild(mathEl("mi", "q"));
    row.appendChild(mathEl("mo", "∘"));
    row.appendChild(mathEl("mi", "j"));
    row.appendChild(mathEl("mo", "="));
    row.appendChild(mathEl("mi", "id"));
    row.appendChild(mathEl("mo", ","));
    row.appendChild(mathEl("mi", "j"));
    row.appendChild(mathEl("mo", "∘"));
    row.appendChild(mathEl("mi", "q"));
    row.appendChild(mathEl("mo", "="));
    row.appendChild(mathEl("msub", undefined));
    row.lastChild.appendChild(mathEl("mtext", "norm"));
    row.lastChild.appendChild(mathEl("mi", "s"));
  } else if (presetId === "ecdsa-assurance-lanes") {
    row.appendChild(mathEl("mtext", "Unsupported"));
    row.appendChild(mathEl("mo", "<"));
    row.appendChild(mathEl("mtext", "NonUpgradable"));
    row.appendChild(mathEl("mo", "<"));
    row.appendChild(mathEl("mo", "{"));
    row.appendChild(mathEl("mtext", "Tested"));
    row.appendChild(mathEl("mo", ","));
    row.appendChild(mathEl("mtext", "ModelChecked"));
    row.appendChild(mathEl("mo", ","));
    row.appendChild(mathEl("mtext", "Proved"));
    row.appendChild(mathEl("mo", "}"));
  } else if (presetId === "schnorr-sigma-fork") {
    row.appendChild(mathEl("mi", "x"));
    row.appendChild(mathEl("mo", "="));
    const frac = mathEl("mfrac");
    const num = mathEl("mrow");
    num.appendChild(mathEl("msub", undefined));
    num.lastChild.appendChild(mathEl("mi", "z"));
    num.lastChild.appendChild(mathEl("mn", "1"));
    num.appendChild(mathEl("mo", "−"));
    num.appendChild(mathEl("msub", undefined));
    num.lastChild.appendChild(mathEl("mi", "z"));
    num.lastChild.appendChild(mathEl("mn", "2"));
    const den = mathEl("mrow");
    den.appendChild(mathEl("msub", undefined));
    den.lastChild.appendChild(mathEl("mi", "c"));
    den.lastChild.appendChild(mathEl("mn", "1"));
    den.appendChild(mathEl("mo", "−"));
    den.appendChild(mathEl("msub", undefined));
    den.lastChild.appendChild(mathEl("mi", "c"));
    den.lastChild.appendChild(mathEl("mn", "2"));
    frac.appendChild(num);
    frac.appendChild(den);
    row.appendChild(frac);
    row.appendChild(mathEl("mtext", "  (c₁ ≠ c₂, (c₁−c₂)⁻¹ ∈ 𝔽_q×)"));
  } else if (presetId === "bls-bilinear-pairing") {
    row.appendChild(mathEl("mi", "ẽ"));
    row.appendChild(mathEl("mo", ":"));
    row.appendChild(mathEl("msub", undefined));
    row.lastChild.appendChild(mathEl("mi", "𝔾"));
    row.lastChild.appendChild(mathEl("mn", "1"));
    row.appendChild(mathEl("msub", undefined));
    row.lastChild.appendChild(mathEl("mo", "⊗"));
    row.lastChild.appendChild(mathEl("mi", "ℤ"));
    row.appendChild(mathEl("msub", undefined));
    row.lastChild.appendChild(mathEl("mi", "𝔾"));
    row.lastChild.appendChild(mathEl("mn", "2"));
    row.appendChild(mathEl("mo", "→"));
    row.appendChild(mathEl("msub", undefined));
    row.lastChild.appendChild(mathEl("mi", "𝔾"));
    row.lastChild.appendChild(mathEl("mi", "T"));
    row.appendChild(mathEl("mtext", "  |  e(σ, g₂) = e(H(m), pk)"));
  } else if (presetId === "conway-ledger-sts") {
    row.appendChild(mathEl("mtext", "Phase2Valid: CERTS"));
    row.appendChild(mathEl("mo", ";"));
    row.appendChild(mathEl("mtext", "GOV"));
    row.appendChild(mathEl("mo", ";"));
    row.appendChild(mathEl("mtext", "UTXOW/UTXO (pre-CERTS env, fees)"));
    row.appendChild(mathEl("mo", ";"));
    row.appendChild(mathEl("mtext", "DepositReconcile  |  Phase2Invalid: UTXOW/UTXO (net collateral)"));
  } else {
    row.appendChild(mathEl("mtext", "Lean 4: totalAda & sumDep(all) = sumDep(surviving) + sumDep(removed) (enactedWdrl ≤ treasury, refunds ≤ deposits); naturality square open [?]"));
  }

  math.appendChild(row);
  return math;
}

function getParsedOutline(parsed) {
  if (!parsed) return [];
  if (Array.isArray(parsed.reading_order_outline)) return parsed.reading_order_outline;
  if (parsed.diagram && Array.isArray(parsed.diagram.reading_order_outline)) return parsed.diagram.reading_order_outline;
  return [];
}

function getParsedOverlays(parsed) {
  if (!parsed) return [];
  if (Array.isArray(parsed.counterfactual_overlays)) return parsed.counterfactual_overlays;
  if (parsed.diagram && Array.isArray(parsed.diagram.counterfactual_overlays)) return parsed.diagram.counterfactual_overlays;
  return [];
}

function buildElementLookup(parsed) {
  const map = new Map();
  if (!parsed) return map;
  const outline = getParsedOutline(parsed);
  for (const item of outline) {
    if (item && item.id) {
      map.set(item.id, item);
    }
  }
  const ovs = getParsedOverlays(parsed);
  for (const ov of ovs) {
    if (ov && ov.id && !map.has(ov.id)) {
      map.set(ov.id, {
        id: ov.id,
        kind: "counterfactual",
        label: ov.label,
        sentence: `Rejected [${ov.error_code}]: ${ov.error_message}`,
      });
    }
  }
  return map;
}

function createCardController(preset, dom) {
  let currentBudget = 0;
  let lastParsed = null;
  let railButtons = [];

  function updateDigestLine() {
    const diag = lastParsed && lastParsed.diagram;
    const semDigest =
      (lastParsed && lastParsed.semantic_digest) ||
      (diag && diag.semantic_digest) ||
      preset.semantic_digest ||
      "verified";
    const schema =
      (lastParsed && lastParsed.schema) ||
      (diag && diag.schema) ||
      "silverfire.cat.v1";
    dom.digestEl.textContent =
      `Preset: ${preset.id} · Schema: ${schema} · Budget: ${currentBudget}px (1:1) · Semantic SHA-256: ${semDigest} · Theme: ${state.theme}`;
  }

  function selectElement(sfId, focusRail) {
    state.selectedIds.set(preset.id, sfId || "");
    const svg = dom.viewport.querySelector("svg");
    if (svg) {
      for (const el of Array.from(svg.querySelectorAll("[data-sf-selected='true']"))) {
        el.removeAttribute("data-sf-selected");
      }
      if (sfId) {
        const match = Array.from(svg.querySelectorAll("[data-sf-id]")).find(
          (n) => n.getAttribute("data-sf-id") === sfId || n.getAttribute("data-cat-id") === sfId
        );
        if (match) {
          match.setAttribute("data-sf-selected", "true");
        }
      }
    }

    const lookup = buildElementLookup(lastParsed);
    const info = sfId ? lookup.get(sfId) : null;
    if (info) {
      dom.inspTitle.textContent = info.label || info.id;
      dom.inspKind.textContent = info.kind || "element";
      dom.inspDetail.textContent = info.sentence || `Selected element ${info.id}`;
    } else if (sfId) {
      dom.inspTitle.textContent = sfId;
      dom.inspKind.textContent = "diagram-node";
      dom.inspDetail.textContent = `Selected SVG element "${sfId}" inside ${preset.title || preset.id}.`;
    } else {
      dom.inspTitle.textContent = preset.title || preset.id;
      dom.inspKind.textContent = preset.kind || "validated-diagram";
      dom.inspDetail.textContent =
        preset.subtitle || "Click any diagram node, wire, arrow, or reading-rail row to inspect its verified semantics.";
    }

    clearNode(dom.mathBox);
    dom.mathBox.appendChild(buildPresetMathML(preset.id, info));

    for (let i = 0; i < railButtons.length; i += 1) {
      const pair = railButtons[i];
      const active = pair.id === sfId;
      pair.btn.setAttribute("aria-selected", String(active));
      pair.btn.tabIndex = active || (!sfId && i === 0) ? 0 : -1;
      if (active && focusRail) {
        pair.btn.focus();
      }
    }
  }

  function renderDiagram(forcedBudget) {
    const budget = forcedBudget || quantizeBudget(measureViewportContentWidth(dom.viewport));
    currentBudget = budget;
    const overlayId = state.activeOverlays.get(preset.id) || "";
    const prefix = nextInstancePrefix();
    const svgText = sfCat.render_preset_svg_ex(
      preset.id,
      state.theme,
      overlayId,
      budget,
      prefix,
      true
    );
    const jsonText = sfCat.render_preset_json(preset.id, overlayId);
    try {
      lastParsed = JSON.parse(jsonText);
    } catch {
      lastParsed = null;
    }

    clearNode(dom.viewport);
    const svgNode = parseSvgSafe(svgText);
    dom.viewport.appendChild(svgNode);

    // Wire click interaction on `[data-sf-id]` elements inside inline SVG
    if (svgNode && svgNode.addEventListener) {
      svgNode.addEventListener("click", (ev) => {
        const target = ev.target && ev.target.closest ? ev.target.closest("[data-sf-id]") : null;
        if (target) {
          const sfId = target.getAttribute("data-sf-id") || target.getAttribute("data-cat-id") || "";
          selectElement(sfId, false);
          announce(`Selected ${sfId}`);
        }
      });
    }

    clearNode(dom.statusSlot);
    if (overlayId) {
      const banner = document.createElement("div");
      banner.className = "status-banner";
      const ovs = getParsedOverlays(lastParsed);
      const ov = ovs.find((o) => o.id === overlayId);
      banner.textContent = ov
        ? `Rejected Counterfactual [${ov.error_code}]: ${ov.label} — ${ov.error_message}`
        : `Counterfactual overlay active: ${overlayId} (rejected by substructural validator; semantic digest unchanged).`;
      dom.statusSlot.appendChild(banner);
    }

    updateDigestLine();

    // Build keyboard roving-tabindex reading-order rail
    clearNode(dom.railList);
    railButtons = [];
    const outline = getParsedOutline(lastParsed);
    const items =
      outline.length > 0
        ? outline
        : [{ id: preset.id, kind: preset.kind || "diagram", label: preset.title || preset.id, sentence: preset.subtitle || "" }];

    items.forEach((item, idx) => {
      const li = document.createElement("li");
      const btn = document.createElement("button");
      btn.type = "button";
      btn.className = "rail-item mono";
      btn.setAttribute("role", "option");
      btn.setAttribute("aria-selected", "false");
      btn.tabIndex = idx === 0 ? 0 : -1;
      btn.textContent = `[${item.kind}] ${item.label}: ${item.sentence}`;
      btn.addEventListener("click", () => {
        selectElement(item.id, false);
      });
      btn.addEventListener("keydown", (ev) => {
        if (ev.key === "ArrowDown") {
          ev.preventDefault();
          const next = railButtons[(idx + 1) % railButtons.length];
          if (next) selectElement(next.id, true);
        } else if (ev.key === "ArrowUp") {
          ev.preventDefault();
          const prev = railButtons[(idx - 1 + railButtons.length) % railButtons.length];
          if (prev) selectElement(prev.id, true);
        } else if (ev.key === "Home") {
          ev.preventDefault();
          if (railButtons[0]) selectElement(railButtons[0].id, true);
        } else if (ev.key === "End") {
          ev.preventDefault();
          const last = railButtons[railButtons.length - 1];
          if (last) selectElement(last.id, true);
        }
      });
      li.appendChild(btn);
      dom.railList.appendChild(li);
      railButtons.push({ id: item.id, btn });
    });

    selectElement(state.selectedIds.get(preset.id) || "", false);
  }

  let observer = null;
  if (typeof ResizeObserver !== "undefined") {
    observer = new ResizeObserver((entries) => {
      for (const entry of entries) {
        const avail = Math.floor(entry.contentRect.width);
        if (avail <= 0) continue;
        const nextB = quantizeBudget(avail);
        if (nextB !== currentBudget) {
          renderDiagram(nextB);
        }
      }
    });
    observer.observe(dom.viewport);
  }

  renderDiagram(quantizeBudget(measureViewportContentWidth(dom.viewport)));

  return {
    renderDiagram,
    updateThemeText: updateDigestLine,
    destroy: () => {
      if (observer) observer.disconnect();
    },
  };
}

function renderAll() {
  for (const ctrl of state.cardControllers.values()) {
    ctrl.destroy();
  }
  state.cardControllers.clear();

  const stack = document.getElementById("diagrams-stack");
  clearNode(stack);

  const visible = state.presets.filter(
    (p) => state.domainFilter === "all" || classifyDomain(p.id) === state.domainFilter
  );

  for (const preset of visible) {
    const card = document.createElement("article");
    card.className = "diagram-card";
    card.id = `diagram-${preset.id}`;

    const head = document.createElement("div");
    head.className = "card-head";

    const titleGroup = document.createElement("div");
    titleGroup.className = "card-title-group";

    const chip = document.createElement("span");
    chip.className = "domain-chip";
    chip.textContent = `${domainBadgeLabel(preset.id)} · ${diagramFamilyLabel(preset.kind)}`;
    titleGroup.appendChild(chip);

    const h2 = document.createElement("h2");
    h2.textContent = preset.title || preset.id;
    titleGroup.appendChild(h2);

    const subtitleText = preset.subtitle || preset.summary || "";
    if (subtitleText) {
      const meta = document.createElement("p");
      meta.className = "card-meta";
      meta.textContent = subtitleText;
      titleGroup.appendChild(meta);
    }

    const actions = document.createElement("div");
    actions.className = "card-actions";

    const viewport = document.createElement("div");
    viewport.className = "svg-viewport";

    const statusSlot = document.createElement("div");

    const footer = document.createElement("div");
    footer.className = "card-footer";

    // Interactive live element inspector + native MathML box
    const liveInspector = document.createElement("div");
    liveInspector.className = "live-inspector";
    const inspHead = document.createElement("div");
    inspHead.className = "inspector-head";
    const inspTitle = document.createElement("span");
    inspTitle.className = "inspector-title";
    const inspKind = document.createElement("span");
    inspKind.className = "inspector-kind mono";
    inspHead.appendChild(inspTitle);
    inspHead.appendChild(inspKind);
    const inspDetail = document.createElement("p");
    inspDetail.className = "inspector-detail";
    const mathBox = document.createElement("div");
    mathBox.className = "mathml-box";
    liveInspector.appendChild(inspHead);
    liveInspector.appendChild(inspDetail);
    liveInspector.appendChild(mathBox);

    const digestEl = document.createElement("div");
    digestEl.className = "digest-line mono";

    const details = document.createElement("details");
    details.className = "inspector-box";
    const summary = document.createElement("summary");
    summary.textContent = "Reading-Order Outline & Verified IR Evidence (Arrow keys navigate)";
    const railList = document.createElement("ul");
    railList.className = "reading-rail";
    railList.setAttribute("role", "listbox");
    railList.setAttribute("aria-label", `Reading order for ${preset.title || preset.id}`);
    details.appendChild(summary);
    details.appendChild(railList);

    head.appendChild(titleGroup);
    head.appendChild(actions);

    footer.appendChild(liveInspector);
    footer.appendChild(digestEl);
    footer.appendChild(details);

    card.appendChild(head);
    card.appendChild(viewport);
    card.appendChild(statusSlot);
    card.appendChild(footer);
    stack.appendChild(card);

    const ctrl = createCardController(preset, {
      viewport,
      statusSlot,
      digestEl,
      railList,
      inspTitle,
      inspKind,
      inspDetail,
      mathBox,
    });
    state.cardControllers.set(preset.id, ctrl);

    const overlays = preset.counterfactual_ids || preset.overlays || [];
    const overlayButtons = [];
    for (const ovId of overlays) {
      const btn = document.createElement("button");
      btn.type = "button";
      btn.className = "btn btn-danger";
      const isPressed = (state.activeOverlays.get(preset.id) || "") === ovId;
      btn.setAttribute("aria-pressed", String(isPressed));
      btn.textContent = `Inject Fault: ${ovId}`;
      btn.addEventListener("click", () => {
        const current = state.activeOverlays.get(preset.id) || "";
        const next = current === ovId ? "" : ovId;
        state.activeOverlays.set(preset.id, next);
        for (const pair of overlayButtons) {
          pair.btn.setAttribute("aria-pressed", String(pair.id === next));
        }
        ctrl.renderDiagram();
        announce(
          next
            ? `Counterfactual ${next} enabled on ${preset.title}`
            : `Counterfactual cleared on ${preset.title}`
        );
      });
      overlayButtons.push({ id: ovId, btn });
      actions.appendChild(btn);
    }

    const dlBtn = document.createElement("button");
    dlBtn.type = "button";
    dlBtn.className = "btn";
    dlBtn.textContent = "Download SVG";
    dlBtn.addEventListener("click", () => {
      downloadSvg(preset.id, state.activeOverlays.get(preset.id) || "");
    });
    actions.appendChild(dlBtn);
  }
}

function renderDomainTabs() {
  const bar = document.getElementById("domain-tabs");
  clearNode(bar);
  for (const d of DOMAINS) {
    const btn = document.createElement("button");
    btn.type = "button";
    btn.className = "btn";
    btn.setAttribute("aria-pressed", String(state.domainFilter === d.id));
    btn.textContent = d.label;
    btn.addEventListener("click", () => {
      state.domainFilter = d.id;
      renderDomainTabs();
      renderAll();
      announce(`Showing ${d.label}`);
    });
    bar.appendChild(btn);
  }
}

function initSandbox() {
  const input = document.getElementById("smc-input");
  const out = document.getElementById("smc-output");
  const preview = document.getElementById("smc-svg-preview");
  const runValid = document.getElementById("smc-validate-btn");
  const runFault = document.getElementById("smc-fault-btn");

  const validSample = {
    id: "custom-sign-check",
    title: "Custom Linear Nonce Pipeline",
    inputs: [{ name: "k", type: "Scalar", discipline: "Linear", multiplicity: "One", visibility: "Secret" }],
    outputs: [{ name: "sig", type: "Sig", discipline: "Cartesian", multiplicity: "Many", visibility: "Public" }],
    cells: [
      {
        id: "sign",
        label: "sign_ct",
        kind: "Morphism",
        box_class: "Effectful",
        rails: ["hsm_rail"],
        declassifies: true,
        inputs: [{ name: "k", type: "Scalar", discipline: "Linear", multiplicity: "One", visibility: "Secret" }],
        outputs: [{ name: "sig", type: "Sig", discipline: "Cartesian", multiplicity: "Many", visibility: "Public" }],
      },
    ],
    wires: [
      { id: "w0", source: { kind: "BoundaryIn", port: 0 }, sink: { kind: "CellIn", cell: "sign", port: 0 }, type: "Scalar", discipline: "Linear", visibility: "Secret", label: "k" },
      { id: "w1", source: { kind: "CellOut", cell: "sign", port: 0 }, sink: { kind: "BoundaryOut", port: 0 }, type: "Sig", discipline: "Cartesian", visibility: "Public", label: "sig" },
    ],
  };

  const illegalCopySample = {
    id: "illegal-copy-demo",
    title: "Illegal Nonce Copy Counterexample",
    inputs: [{ name: "k", type: "Scalar", discipline: "Linear", multiplicity: "One", visibility: "Secret" }],
    outputs: [
      { name: "k1", type: "Scalar", discipline: "Linear", multiplicity: "One", visibility: "Secret" },
      { name: "k2", type: "Scalar", discipline: "Linear", multiplicity: "One", visibility: "Secret" },
    ],
    cells: [
      {
        id: "bad_delta",
        label: "Delta_k",
        kind: "CopySpider",
        box_class: "Pure",
        rails: [],
        declassifies: false,
        inputs: [{ name: "k", type: "Scalar", discipline: "Linear", multiplicity: "One", visibility: "Secret" }],
        outputs: [
          { name: "k1", type: "Scalar", discipline: "Linear", multiplicity: "One", visibility: "Secret" },
          { name: "k2", type: "Scalar", discipline: "Linear", multiplicity: "One", visibility: "Secret" },
        ],
      },
    ],
    wires: [
      { id: "w0", source: { kind: "BoundaryIn", port: 0 }, sink: { kind: "CellIn", cell: "bad_delta", port: 0 }, type: "Scalar", discipline: "Linear", visibility: "Secret", label: "k" },
      { id: "w1", source: { kind: "CellOut", cell: "bad_delta", port: 0 }, sink: { kind: "BoundaryOut", port: 0 }, type: "Scalar", discipline: "Linear", visibility: "Secret", label: "k1" },
      { id: "w2", source: { kind: "CellOut", cell: "bad_delta", port: 1 }, sink: { kind: "BoundaryOut", port: 1 }, type: "Scalar", discipline: "Linear", visibility: "Secret", label: "k2" },
    ],
  };

  input.value = JSON.stringify(illegalCopySample, null, 2);

  function evaluate() {
    try {
      const budget = quantizeBudget(measureViewportContentWidth(preview));
      const resStr = sfCat.validate_custom_smc_ex(input.value, budget, nextInstancePrefix(), true);
      const parsed = JSON.parse(resStr);
      if (parsed && parsed.ok && parsed.svg_midnight) {
        clearNode(preview);
        preview.appendChild(parseSvgSafe(parsed.svg_midnight));
        preview.hidden = false;
        out.textContent = JSON.stringify(
          { ok: true, semantic_digest: parsed.semantic_digest, diagram_id: parsed.diagram && parsed.diagram.binding && parsed.diagram.binding.diagram_id },
          null,
          2
        );
      } else {
        clearNode(preview);
        preview.hidden = true;
        out.textContent = JSON.stringify(parsed, null, 2);
      }
    } catch (err) {
      clearNode(preview);
      preview.hidden = true;
      out.textContent = `Validator error: ${String(err)}`;
    }
  }

  runValid.addEventListener("click", evaluate);
  runFault.addEventListener("click", () => {
    const isFault = input.value.includes("illegal-copy-demo");
    input.value = JSON.stringify(isFault ? validSample : illegalCopySample, null, 2);
    evaluate();
  });

  evaluate();
}

function init() {
  const raw = JSON.parse(sfCat.list_presets());
  state.presets = raw.presets || [];

  const countEl = document.getElementById("preset-count");
  if (countEl) countEl.textContent = `${state.presets.length} Verified Presets across 4 Domains`;

  const badgeEl = document.getElementById("engine-badge");
  if (badgeEl) badgeEl.textContent = "Compiled MoonBit JS Engine (silverfire_cat_mbt.mjs)";

  const themeBtn = document.getElementById("theme-toggle");
  themeBtn.addEventListener("click", () => {
    state.theme = state.theme === "midnight" ? "vellum" : "midnight";
    document.documentElement.setAttribute("data-theme", state.theme);
    themeBtn.textContent = state.theme === "midnight" ? "Switch to Vellum" : "Switch to Midnight";
    // Zero SVG re-render: CSS variables `--selune-sys-color-*` re-theme all mounted inline SVGs instantaneously!
    for (const ctrl of state.cardControllers.values()) {
      ctrl.updateThemeText();
    }
    announce(`Switched theme to ${state.theme}`);
  });

  renderDomainTabs();
  renderAll();
  initSandbox();
}

init();
