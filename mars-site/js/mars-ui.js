// MARS 1.0 Interactive UI Controller
// Wires DOM controls (DESIGN-DIRECTION.md Sec 7–8) to mars-data.js (Sec 5)
// and the Three.js Celestial Proof Orrery in mars-scene.js (Sec 6).

import {
  DATASET_ORDER,
  DATASETS,
  STALE_DEMO,
  DIGEST_PREFIX,
  DIGEST_DOMAIN,
} from "../data/mars-data.js";
import { SOURCE_BINDINGS } from "../data/mars-bindings.js";
import { STORY_STEPS, getStoryChapter } from "../data/mars-story.js";

import { loadAuditedDataset, unauditedDataset } from "./mars-audit.js";
import { defaultSource, queryFocus, renderAnswer, renderRelations } from "./mars-evidence.js";
import { bindEvidencePermalink, updateEvidencePermalink } from "./mars-permalink.js";

const THEME_KEY = "mars-theme";
const VALID_THEMES = new Set(["midnight", "vellum"]);

const state = {
  datasetKey: DATASET_ORDER[0] || "token_escrow",
  evidenceMode: "overview",
  sourceId: null,
  scope: "all", // "all" | 1 | 2 | 3
  selectedId: null,
  hoveredId: null,
  staleActive: false,
  staleRows: new Set(),
  staleSourceLabel: null,
  theme: "midnight",
  reducedMotion: false,
  orrery: null,
  orreryInit: 0,
  webglUnavailable: false,
  simSeq: 0,
  simSource: null,
  storyStep: null,
  storyBaseline: null,
};

const moduleViews = new Map(DATASET_ORDER.map(key => [key, unauditedDataset(DATASETS[key])]));
let storyIntro;

function $(id) {
  return document.getElementById(id);
}

function getDataset(key = state.datasetKey) {
  return moduleViews.get(key) || moduleViews.get(DATASET_ORDER[0]);
}

function getStaleDemo(sourceId = state.simSource) {
  const dataset = getDataset();
  const source = dataset.sources.find(item => item.label === sourceId)
    || dataset.sources.find(item => item.label === STALE_DEMO[dataset.key]?.source_label);
  if (!source) return null;
  const bindings = SOURCE_BINDINGS[dataset.key].filter(pin => pin.uid === source.uid && pin.digest === source.digest);
  return { ...source, bindings, rows: [...new Set(bindings.map(pin => pin.row))] };
}

function normalizeDigest(digest) {
  if (!digest) return "";
  return digest.startsWith(DIGEST_PREFIX) ? digest : `${DIGEST_PREFIX}${digest}`;
}

function readStoredTheme() {
  try {
    const saved = window.localStorage.getItem(THEME_KEY);
    if (saved && VALID_THEMES.has(saved)) return saved;
  } catch {
    // Ignore storage access errors in restricted contexts.
  }
  const attr = document.documentElement.getAttribute("data-theme");
  return attr && VALID_THEMES.has(attr) ? attr : "midnight";
}

function writeStoredTheme(theme) {
  try {
    window.localStorage.setItem(THEME_KEY, theme);
  } catch {
    // Ignore storage quota or private-mode errors.
  }
}

function announce(message) {
  const el = $("announcer");
  if (!el || !message) return;
  el.textContent = "";
  window.requestAnimationFrame(() => {
    el.textContent = message;
  });
}

function setOrreryStatus(message) {
  const el = $("orrery-status");
  if (!el) return;
  if (state.webglUnavailable && !message.startsWith("WebGL unavailable")) {
    el.textContent = `WebGL unavailable; static diagram active. ${message}`;
  } else {
    el.textContent = message;
  }
}

/**
 * Compute MARS 1.0 statement digest:
 *   sha256-ears-utf8-v1: + lowercase hex SHA-256(ASCII(DIGEST_DOMAIN) || 0x00 || UTF-8(statement))
 */
async function computeStatementDigest(statement) {
  const encoder = new TextEncoder();
  const domainBytes = encoder.encode(DIGEST_DOMAIN);
  const stmtBytes = encoder.encode(statement);
  const payload = new Uint8Array(domainBytes.length + 1 + stmtBytes.length);
  payload.set(domainBytes, 0);
  payload[domainBytes.length] = 0x00;
  payload.set(stmtBytes, domainBytes.length + 1);

  if (window.crypto && window.crypto.subtle) {
    const hashBuffer = await window.crypto.subtle.digest("SHA-256", payload);
    const bytes = new Uint8Array(hashBuffer);
    let hex = "";
    for (let i = 0; i < bytes.length; i += 1) {
      hex += bytes[i].toString(16).padStart(2, "0");
    }
    return `${DIGEST_PREFIX}${hex}`;
  }
  throw new Error("WebCrypto SubtleCrypto is unavailable");
}

function mutateStatement(original) {
  if (original.includes("one token")) {
    return original.replace("one token", "two tokens");
  }
  if (original.includes("shall")) {
    return original.replace("shall", "should");
  }
  return `${original.trimEnd()} (revised)`;
}

function effectiveNodeState(node) {
  if (state.staleActive && state.staleRows.has(node.id)) return "stale";
  return node.state;
}

function formatScopeLabel(node) {
  if (node.level === 0) return "Level 0 (trust)";
  if (node.scope) return `${node.scope} (Level ${node.level})`;
  return `Level ${node.level}`;
}

function renderSummary(dataset) {
  const summaryEl = $("dataset-summary");
  if (!summaryEl || !dataset || !dataset.summary) return;
  const s = dataset.summary;
  const values = {
    rows: String(s.rows),
    edges: String(s.edges),
    sources: `${s.sources_covered} / ${s.sources}`,
    model_proofs: String(s.model_proofs),
    impl_proofs: String(s.impl_proofs),
    outstanding: s.outstanding_label ? String(s.outstanding_label) : String(s.outstanding),
  };
  for (const [key, val] of Object.entries(values)) {
    const dd = summaryEl.querySelector(`dd[data-stat="${key}"]`);
    if (dd) dd.textContent = val;
  }
}

function renderEvidence() {
  const mode = $("evidence-mode");
  const source = $("evidence-source");
  if (mode) mode.value = state.evidenceMode;
  if (source) {
    source.value = state.sourceId ?? "";
    const tracing = state.evidenceMode === "source";
    const field = source.closest("[data-source-control]") || source;
    field.hidden = !tracing;
    source.disabled = !tracing;
  }
  renderEvidenceAnswer();
  syncEvidenceFocus();
  syncPermalink();
}

function renderEvidenceAnswer() {
  renderAnswer($("evidence-answer"), getDataset(), state.evidenceMode, state.sourceId, state.staleRows, state.staleSourceLabel);
}

function syncEvidenceFocus() {
  state.orrery?.focusEvidence(state.storyStep ? null : queryFocus(getDataset(), state.evidenceMode, state.sourceId));
}

function syncPermalink() {
  updateEvidencePermalink({
    module: state.datasetKey,
    mode: state.evidenceMode,
    source: state.evidenceMode === "source" ? state.sourceId : null,
    row: state.selectedId,
  });
}

function updateSources(dataset) {
  const select = $("evidence-source");
  if (select) {
    select.replaceChildren(...dataset.sources.map(source => {
      const option = document.createElement("option");
      option.value = source.label;
      option.textContent = source.label;
      return option;
    }));
  }
  state.sourceId = defaultSource(dataset)?.label ?? null;
}

function setEvidenceQuery(mode, sourceId = state.sourceId) {
  exitStory();
  state.evidenceMode = ["source", "gaps"].includes(mode) ? mode : "overview";
  if (state.evidenceMode === "source") {
    const dataset = getDataset();
    const source = dataset.sources.find(item => item.label === sourceId || item.uid === sourceId);
    state.sourceId = (source || defaultSource(dataset))?.label ?? null;
    if (state.sourceId && state.simSource !== state.sourceId) {
      resetSimulator({ sourceId: state.sourceId, silent: true });
    }
  }
  applyScope("all", { silent: true });
  selectNode(null);
  renderEvidence();
  if (state.evidenceMode === "source" && state.sourceId) {
    setOrreryStatus(`Tracing source ${state.sourceId} in ${getDataset().label}.`);
  }
}

function returnToOverview() {
  if (state.evidenceMode !== "overview") {
    state.evidenceMode = "overview";
    renderEvidence();
  }
}

function inspectRow(id, { fromScene = false } = {}) {
  const wasInStory = Boolean(state.storyStep);
  exitStory();
  const dataset = getDataset();
  const focus = queryFocus(dataset, state.evidenceMode, state.sourceId);
  if (id && focus && !focus.rowIds.includes(id)) returnToOverview();
  const row = dataset.nodes.find(item => item.id === id);
  if (row && state.scope !== "all" && row.level !== 0 && row.level !== state.scope) applyScope("all", { silent: true });
  selectNode(id, { fromScene: fromScene && !wasInStory });
}

function focusField(id) {
  const field = $(id);
  if (!field) return;
  if (field.tagName !== "SELECT") field.tabIndex = -1;
  field.focus();
}

function bindEvidenceControls() {
  $("evidence-mode")?.addEventListener("change", event => setEvidenceQuery(event.target.value));
  $("evidence-source")?.addEventListener("change", event => setEvidenceQuery("source", event.target.value));
  $("orrery-stage")?.addEventListener("mars-source-pick", event => {
    const id = event.detail?.id;
    if (getDataset().sources.some(source => source.label === id || source.uid === id)) setEvidenceQuery("source", id);
  });
  for (const id of ["evidence-answer", "evidence-relations"]) {
    $(id)?.addEventListener("click", async event => {
      const button = event.target.closest("button");
      if (!button) return;
      const { evidenceTask, evidenceSource, evidenceRow, evidenceCopy } = button.dataset;
      if (evidenceTask || evidenceSource) {
        setEvidenceQuery(evidenceTask || "source", evidenceSource);
        focusField(state.evidenceMode === "source" ? "evidence-source" : "evidence-answer");
      } else if (evidenceRow) {
        inspectRow(evidenceRow);
        focusField("insp-id");
      } else if (evidenceCopy) {
        const copied = await copyText(evidenceCopy);
        button.textContent = copied ? "Copied" : "Copy failed";
        announce(button.textContent);
      }
    });
  }
  $("view-zoom-in")?.addEventListener("click", () => state.orrery?.zoomBy(1.25));
  $("view-zoom-out")?.addEventListener("click", () => state.orrery?.zoomBy(1 / 1.25));
  $("view-reset")?.addEventListener("click", () => state.orrery?.resetView());
}

function renderNodeList() {
  const listEl = $("node-list");
  if (!listEl) return;
  const dataset = getDataset();
  const frag = document.createDocumentFragment();

  for (const node of dataset.nodes) {
    const li = document.createElement("li");
    const btn = document.createElement("button");
    const effState = effectiveNodeState(node);
    const inScope = state.scope === "all" || node.level === state.scope || node.level === 0;

    btn.type = "button";
    btn.className = "node-item";
    btn.dataset.nodeId = node.id;
    btn.dataset.level = String(node.level);
    btn.dataset.state = effState;
    btn.dataset.inScope = inScope ? "true" : "false";

    if (state.selectedId === node.id) {
      btn.classList.add("is-active");
      btn.setAttribute("aria-current", "true");
    }
    if (effState === "stale") {
      btn.classList.add("is-stale");
    }
    if (state.hoveredId === node.id) {
      btn.dataset.hovered = "true";
    }

    const dot = document.createElement("span");
    dot.className = `state-dot state-${effState}`;
    dot.setAttribute("aria-hidden", "true");

    const label = document.createElement("span");
    label.className = "node-item-id";
    label.textContent = node.id;

    const srState = document.createElement("span");
    srState.className = "visually-hidden";
    srState.dataset.srState = "true";
    srState.textContent = ` (${effState}, level ${node.level})`;

    btn.append(dot, label, srState);
    btn.addEventListener("click", () => {
      inspectRow(node.id);
      if (window.matchMedia("(max-width: 767px)").matches) focusField("insp-id");
    });

    li.appendChild(btn);
    frag.appendChild(li);
  }

  listEl.replaceChildren(frag);
}

function updateNodeListVisualState() {
  const listEl = $("node-list");
  if (!listEl) return;
  const dataset = getDataset();
  const byId = new Map(dataset.nodes.map((n) => [n.id, n]));

  const buttons = listEl.querySelectorAll("button.node-item[data-node-id]");
  for (const btn of buttons) {
    const id = btn.dataset.nodeId;
    const node = byId.get(id);
    if (!node) continue;

    const effState = effectiveNodeState(node);
    const inScope = state.scope === "all" || node.level === state.scope || node.level === 0;
    btn.dataset.state = effState;
    btn.dataset.inScope = inScope ? "true" : "false";
    btn.classList.toggle("is-active", state.selectedId === id);
    btn.classList.toggle("is-stale", effState === "stale");

    if (state.selectedId === id) {
      btn.setAttribute("aria-current", "true");
    } else {
      btn.removeAttribute("aria-current");
    }

    if (state.hoveredId === id) {
      btn.dataset.hovered = "true";
    } else {
      delete btn.dataset.hovered;
    }

    const dot = btn.querySelector(".state-dot");
    if (dot) {
      dot.className = `state-dot state-${effState}`;
    }

    // U7: keep screen-reader state text in sync (including stale transitions)
    const srState = btn.querySelector(".visually-hidden");
    if (srState) {
      srState.textContent = ` (${effState}, level ${node.level})`;
    }
  }
}

function ensureInspectorDetailField(bodyEl) {
  let dd = $("insp-detail");
  if (!dd && bodyEl) {
    const dt = document.createElement("dt");
    dt.id = "insp-detail-term";
    dt.textContent = "Detail";
    dd = document.createElement("dd");
    dd.id = "insp-detail";
    bodyEl.append(dt, dd);
  }
  return dd;
}

function clearInspectorFields() {
  const fieldIds = [
    "insp-id",
    "insp-kind",
    "insp-status",
    "insp-scope",
    "insp-priority",
    "insp-proof",
    "insp-covers",
    "insp-hash",
    "insp-detail",
    "insp-the",
    "insp-owner",
    "insp-note",
  ];
  for (const id of fieldIds) {
    const el = $(id);
    if (el) el.textContent = "";
  }
  const stateEl = $("insp-state");
  if (stateEl) {
    stateEl.replaceChildren();
    stateEl.classList.remove("is-stale");
  }
}

function renderInspector() {
  const inspector = $("inspector");
  const emptyEl = $("insp-empty");
  const bodyEl = $("insp-body");
  if (!inspector || !emptyEl || !bodyEl) return;

  const dataset = getDataset();
  const node = state.selectedId
    ? dataset.nodes.find((n) => n.id === state.selectedId) || null
    : null;

  renderRelations($("evidence-relations"), dataset, node);
  syncPermalink();
  if (!node) {
    // U12: clear previous node's values when hiding inspector
    clearInspectorFields();
    emptyEl.hidden = false;
    bodyEl.hidden = true;
    inspector.classList.remove("is-stale");
    return;
  }

  const effState = effectiveNodeState(node);
  emptyEl.hidden = true;
  bodyEl.hidden = false;
  inspector.classList.toggle("is-stale", effState === "stale");

  const setText = (id, value) => {
    const el = $(id);
    if (el) el.textContent = value;
  };

  setText("insp-id", node.id);
  setText("insp-kind", node.kind);
  setText("insp-status", node.status || "—");
  setText("insp-scope", formatScopeLabel(node));
  setText("insp-priority", node.priority || "—");
  // F7: show actual proof binding only under #insp-proof, separate detail under #insp-detail
  setText("insp-proof", node.proof || "—");
  setText(
    "insp-covers",
    Array.isArray(node.covers) && node.covers.length > 0 ? node.covers.join(", ") : "—"
  );
  setText("insp-hash", node.row_hash || "—");

  const detailEl = ensureInspectorDetailField(bodyEl);
  if (detailEl) {
    detailEl.textContent = node.detail || "—";
  }

  // Optional extra fields if present in index.html
  setText("insp-the", node.the || "—");
  setText("insp-owner", node.owner || "—");
  setText("insp-note", node.note || "—");

  const stateEl = $("insp-state");
  if (stateEl) {
    stateEl.replaceChildren();
    const dot = document.createElement("span");
    dot.className = `state-dot state-${effState}`;
    dot.setAttribute("aria-hidden", "true");
    const stateLabel = effState === "stale" ? `simulated stale (audited ${node.state})` : effState;
    const txt = document.createTextNode(` ${stateLabel}`);
    stateEl.append(dot, txt);
    stateEl.classList.toggle("is-stale", effState === "stale");
  }
}

function describeBody(row) {
  const level = row.level ? `Level ${row.level}` : row.kind;
  return `${row.id} · ${level} · ${effectiveNodeState(row)}`;
}

function selectNode(id, { fromScene = false } = {}) {
  const dataset = getDataset();
  const node = id ? dataset.nodes.find((n) => n.id === id) || null : null;
  state.selectedId = node ? node.id : null;

  renderInspector();
  updateNodeListVisualState();

  if (!fromScene && state.orrery) {
    state.orrery.selectNode(state.selectedId);
  }

  if (node) {
    setOrreryStatus(describeBody(node));
  } else {
    setOrreryStatus(`Showing ${dataset.label}: ${dataset.summary.rows} rows, ${dataset.summary.edges} edges.`);
  }
}

function applyTheme(nextTheme, { persist = true, silent = false } = {}) {
  const resolved = VALID_THEMES.has(nextTheme) ? nextTheme : "midnight";
  state.theme = resolved;
  document.documentElement.setAttribute("data-theme", resolved);

  if (persist) {
    writeStoredTheme(resolved);
  }

  const toggleBtn = $("theme-toggle");
  if (toggleBtn) {
    const isVellum = resolved === "vellum";
    const label = isVellum ? "Switch to Midnight" : "Switch to Vellum";
    toggleBtn.setAttribute("aria-pressed", isVellum ? "true" : "false");
    toggleBtn.setAttribute("aria-label", label);

    const iconUse = toggleBtn.querySelector("svg use");
    if (iconUse) {
      iconUse.setAttribute("href", isVellum ? "#i-moon" : "#i-sun");
    }

    const labelSpan = toggleBtn.querySelector("[data-theme-label], span:not(.visually-hidden)");
    if (labelSpan) {
      labelSpan.textContent = label;
    } else if (!iconUse) {
      toggleBtn.textContent = label;
    }
  }

  if (state.orrery) {
    state.orrery.setTheme(resolved);
  }

  if (!silent) {
    announce(resolved === "vellum" ? "Switched to Vellum theme." : "Switched to Midnight theme.");
  }
}

function applyScope(rawScope, { scrollToOrrery = false, silent = false } = {}) {
  const parsed = rawScope === "all" ? "all" : Number.parseInt(String(rawScope), 10);
  const nextScope = parsed === 1 || parsed === 2 || parsed === 3 ? parsed : "all";
  state.scope = nextScope;

  const filterEl = $("scope-filter");
  if (filterEl) {
    const buttons = filterEl.querySelectorAll("button.seg-btn[data-scope]");
    for (const btn of buttons) {
      const isMatch = btn.dataset.scope === String(nextScope);
      btn.setAttribute("aria-pressed", isMatch ? "true" : "false");
      btn.classList.toggle("is-active", isMatch);
    }
  }

  const levelSelectButtons = document.querySelectorAll("button.level-select[data-level]");
  for (const btn of levelSelectButtons) {
    const isMatch = nextScope !== "all" && btn.dataset.level === String(nextScope);
    btn.classList.toggle("is-active", isMatch);
    btn.setAttribute("aria-pressed", isMatch ? "true" : "false");
  }

  updateNodeListVisualState();

  if (state.orrery) {
    state.orrery.setScope(nextScope);
    state.orrery.setView(nextScope === "all" ? "hero" : `level${nextScope}`);
  }

  if (scrollToOrrery) {
    const stage = $("orrery");
    if (stage) {
      const rect = stage.getBoundingClientRect();
      const visible = rect.top >= 0 && rect.bottom <= window.innerHeight;
      if (!visible) {
        stage.scrollIntoView({
          behavior: state.reducedMotion ? "auto" : "smooth",
          block: "start",
        });
      }
    }
  }

  if (!silent) {
    const label = nextScope === "all" ? "all assurance levels" : `Level ${nextScope}`;
    setOrreryStatus(`Framed ${label}.`);
    announce(`Filtered orrery to ${label}.`);
  }
}

function updateStaleControlsVisual() {
  $("orrery-stage")?.classList.toggle("is-stale", state.staleActive);
  const staleBtn = $("btn-stale-sim");
  if (staleBtn) {
    staleBtn.classList.toggle("is-stale", state.staleActive);
    staleBtn.setAttribute("aria-pressed", state.staleActive ? "true" : "false");
  }
  const resetBtn = $("btn-stale-reset");
  if (resetBtn) {
    resetBtn.hidden = !state.staleActive;
  }
}

async function evaluateSimulator({ syncOrrery = true, focusStaleRow = false } = {}) {
  const dataset = getDataset();
  const demo = getStaleDemo();
  const textarea = $("sim-statement");
  const pinnedEl = $("sim-digest-pinned");
  const currentEl = $("sim-digest-current");
  const diagPre = $("sim-diagnostic");
  const diagCode = diagPre ? diagPre.querySelector("code") || diagPre : null;
  const statusEl = $("sim-status");
  if (!dataset || !demo || !textarea) return;

  const pinnedDigest = normalizeDigest(demo.digest);
  if (pinnedEl) pinnedEl.textContent = pinnedDigest;
  const seq = ++state.simSeq;
  let currentDigest;
  try {
    currentDigest = await computeStatementDigest(textarea.value);
  } catch (err) {
    if (seq !== state.simSeq) return;
    if (currentEl) currentEl.textContent = "Unavailable";
    if (statusEl) statusEl.textContent = `Digest error: ${err.message}`;
    if (diagCode) diagCode.textContent = "Digest unavailable.";
    return;
  }
  if (seq !== state.simSeq) return;

  const changed = currentDigest !== pinnedDigest;
  const diagnostics = changed ? demo.bindings.map(pin => ({
    file: dataset.path,
    line: pin.line,
    col: pin.col,
    code: "stale-source",
    native_code: "MARS-E053",
    block: pin.row,
    severity: "error",
    message: `DrWatt digest mismatch for UID '${demo.uid}' (${demo.label}): row pins ${pin.digest} but source has ${currentDigest}`,
    hint: "Review the updated EARS sentence and refresh both source manifest and covers digest.",
  })) : [];
  const wasStale = state.staleActive;
  const hasStaleRows = diagnostics.length > 0;
  state.staleRows = hasStaleRows ? new Set(demo.rows) : new Set();
  state.staleActive = hasStaleRows;
  state.staleSourceLabel = hasStaleRows ? demo.label : null;
  if (state.evidenceMode === "source") renderEvidenceAnswer();

  if (currentEl) {
    currentEl.textContent = currentDigest;
    currentEl.classList.toggle("is-stale", changed);
  }
  if (diagCode) diagCode.textContent = JSON.stringify({ ok: !hasStaleRows, diagnostics }, null, 2);
  diagPre?.classList.toggle("is-error", hasStaleRows);
  updateStaleControlsVisual();

  let status = `Manifest digest matches ${demo.label}. Zero stale rows.`;
  if (hasStaleRows) {
    status = `${demo.label} changed. Marked stale: ${demo.rows.join(", ")}.`;
    if (syncOrrery) {
      state.orrery?.setStale(demo.rows, demo.label);
      state.orrery?.setView("stale");
    }
    setOrreryStatus(status);
  } else {
    if (changed) status = `${demo.label} changed. No row in ${dataset.module} pins this source. Zero stale rows.`;
    if (syncOrrery && wasStale) state.orrery?.clearStale();
    if (changed || wasStale) setOrreryStatus(status);
  }
  if (statusEl) statusEl.textContent = status;
  if (focusStaleRow && hasStaleRows) selectNode(demo.rows[0], { fromScene: false });
  else {
    updateNodeListVisualState();
    renderInspector();
  }
}

function resetSimulator({ sourceId = state.simSource, syncOrrery = true, silent = false } = {}) {
  const dataset = getDataset();
  const demo = getStaleDemo(sourceId);
  if (!demo) return;
  state.simSource = demo.label;
  const picker = $("sim-source");
  if (picker) {
    if (picker.dataset.module !== dataset.key) {
      picker.replaceChildren(...dataset.sources.map(source => new Option(source.label, source.label)));
      picker.dataset.module = dataset.key;
    }
    picker.value = demo.label;
  }
  const info = $("sim-dataset");
  if (info) info.textContent = `${dataset.label} · ${demo.rows.length ? demo.rows.join(", ") : "No covering row"}`;
  const textarea = $("sim-statement");
  if (textarea) textarea.value = demo.statement;
  if (syncOrrery && state.staleActive) state.orrery?.clearStale();
  state.staleActive = false;
  state.staleRows = new Set();
  state.staleSourceLabel = null;
  updateStaleControlsVisual();
  updateNodeListVisualState();
  if (state.evidenceMode === "source") renderEvidenceAnswer();
  void evaluateSimulator({ syncOrrery, focusStaleRow: false });
  if (!silent) {
    setOrreryStatus(`Showing ${dataset.label}: ${dataset.summary.rows} rows, ${dataset.summary.edges} edges.`);
    announce(`Restored the manifest statement for ${demo.label}.`);
  }
}

function triggerStaleDemo({ focusStaleRow = true } = {}) {
  const defaultId = STALE_DEMO[state.datasetKey].source_label;
  if (state.simSource !== defaultId) resetSimulator({ sourceId: defaultId, silent: true });
  const demo = getStaleDemo();
  const textarea = $("sim-statement");
  if (!demo || !textarea) return;
  if (textarea.value === demo.statement) textarea.value = mutateStatement(demo.statement);
  returnToOverview();
  applyScope("all", { silent: true });
  void evaluateSimulator({ syncOrrery: true, focusStaleRow });
  announce(`Simulated source edit on ${demo.label}.`);
}

function renderStory() {
  if (!storyIntro) return;
  const chapter = getStoryChapter(state.datasetKey, state.storyStep);
  const index = STORY_STEPS.findIndex((step) => step.id === state.storyStep);
  const { panel, title, description, previous, next, nextLabel, exit, steps, detailLink } = storyIntro;

  panel.dataset.storyActive = String(Boolean(chapter));
  title.textContent = chapter?.title ?? storyIntro.titleText;
  const text = chapter?.description ?? storyIntro.descriptionText;
  description.textContent = getDataset().audit ? text : `Historical walkthrough. The audit receipt for this module is unavailable. ${text}`;
  previous.disabled = index <= 0;
  next.disabled = index === STORY_STEPS.length - 1;
  nextLabel.textContent = chapter ? "Next chapter" : storyIntro.startLabel;
  exit.hidden = !chapter;
  if (detailLink) {
    detailLink.href = chapter?.selectedId ? "#inspector" : storyIntro.detailHref;
    detailLink.textContent = chapter?.selectedId ? `Inspect ${chapter.selectedId}` : storyIntro.detailText;
  }

  for (const button of steps) {
    if (button.dataset.storyStep === state.storyStep) {
      button.setAttribute("aria-current", "step");
    } else {
      button.removeAttribute("aria-current");
    }
  }
}

function syncStoryFocus() {
  const chapter = getStoryChapter(state.datasetKey, state.storyStep);
  state.orrery?.setStoryFocus(chapter ? { nodeIds: chapter.nodeIds, sourceIds: chapter.sourceIds } : null);
}

function showStoryStep(id) {
  const chapter = getStoryChapter(state.datasetKey, id);
  if (!chapter || !storyIntro) return;

  const textarea = $("sim-statement");
  if (!state.storyBaseline) {
    state.storyBaseline = {
      scope: state.scope,
      evidenceMode: state.evidenceMode,
      sourceId: state.sourceId,
      selectedId: state.selectedId,
      statement: textarea?.value,
      simSource: state.simSource,
    };
  }
  state.storyStep = id;
  returnToOverview();
  applyScope(chapter.scope, { silent: true });
  selectNode(chapter.selectedId);
  syncStoryFocus();
  renderStory();

  const defaultId = STALE_DEMO[state.datasetKey].source_label;
  if (state.simSource !== defaultId) resetSimulator({ sourceId: defaultId, silent: true });
  const demo = getStaleDemo();
  if (textarea && demo) {
    const nextStatement = chapter.simulateStale ? mutateStatement(demo.statement) : demo.statement;
    if (textarea.value !== nextStatement) {
      textarea.value = nextStatement;
      void evaluateSimulator();
    }
  }
}

function exitStory({ restoreStatement = true } = {}) {
  const baseline = state.storyBaseline;
  if (!baseline) return;
  state.storyStep = null;
  state.storyBaseline = null;
  syncStoryFocus();
  renderStory();
  state.evidenceMode = baseline.evidenceMode;
  state.sourceId = baseline.sourceId;
  renderEvidence();
  applyScope(baseline.scope, { silent: true });
  selectNode(baseline.selectedId);

  const textarea = $("sim-statement");
  if (restoreStatement && state.simSource !== baseline.simSource) {
    resetSimulator({ sourceId: baseline.simSource, silent: true });
  }
  if (restoreStatement && textarea && typeof baseline.statement === "string" && textarea.value !== baseline.statement) {
    textarea.value = baseline.statement;
    void evaluateSimulator();
  }
}

function bindStory() {
  const panel = $("story-panel");
  if (!panel) return;
  const title = $("story-title");
  const description = $("story-description");
  const previous = $("story-prev");
  const next = $("story-next");
  const exit = $("story-exit");
  if (!title || !description || !previous || !next || !exit) return;
  const nextLabel = next.querySelector("[data-story-next-label]") || next;
  const steps = Array.from(panel.querySelectorAll("button[data-story-step]"));
  const detailLink = $("story-detail-link");

  storyIntro = {
    panel, title, description, previous, next, nextLabel, exit, steps, detailLink,
    titleText: title.textContent,
    descriptionText: description.textContent,
    startLabel: nextLabel.textContent.trim(),
    detailHref: detailLink?.getAttribute("href") ?? "#story",
    detailText: detailLink?.textContent ?? "",
  };

  for (const button of steps) {
    const step = STORY_STEPS.find(({ id }) => id === button.dataset.storyStep);
    if (!step) continue;
    button.textContent = step.label;
    button.addEventListener("click", () => showStoryStep(step.id));
  }
  previous.addEventListener("click", () => {
    const index = STORY_STEPS.findIndex((step) => step.id === state.storyStep);
    if (index > 0) {
      showStoryStep(STORY_STEPS[index - 1].id);
      if (previous.disabled) next.focus();
    }
  });
  next.addEventListener("click", () => {
    const index = STORY_STEPS.findIndex((step) => step.id === state.storyStep);
    if (index + 1 < STORY_STEPS.length) {
      showStoryStep(STORY_STEPS[index + 1].id);
      if (next.disabled) exit.focus();
    }
  });
  exit.addEventListener("click", () => {
    exitStory();
    next.focus();
  });
  for (const id of ["cta-walkthrough", "walkthrough-nav-link"]) {
    $(id)?.addEventListener("click", (event) => {
      if (event.metaKey || event.ctrlKey || event.shiftKey || event.altKey) return;
      event.preventDefault();
      if (!state.storyStep) showStoryStep(STORY_STEPS[0].id);
      steps.find((button) => button.dataset.storyStep === state.storyStep)?.focus({ preventScroll: true });
      panel.scrollIntoView({
        behavior: state.reducedMotion ? "auto" : "smooth",
        block: "nearest",
      });
    });
  }
  renderStory();
}

function switchDataset(key, { silent = false } = {}) {
  if (!DATASETS[key]) return;
  if (state.storyBaseline && key === state.datasetKey) return;
  const storyStep = state.storyStep;
  state.storyBaseline = null;
  state.storyStep = null;
  state.datasetKey = key;
  state.evidenceMode = "overview";
  state.selectedId = null;
  state.hoveredId = null;
  $("orrery-hover").textContent = "";
  state.scope = "all";
  state.staleActive = false;
  state.staleRows = new Set();
  state.staleSourceLabel = null;

  const dataset = getDataset(key);

  const switchEl = $("dataset-switch");
  if (switchEl) {
    const radios = switchEl.querySelectorAll("button.seg-btn[data-dataset]");
    for (const btn of radios) {
      const active = btn.dataset.dataset === key;
      btn.setAttribute("aria-checked", active ? "true" : "false");
      btn.setAttribute("tabindex", active ? "0" : "-1");
      btn.classList.toggle("is-active", active);
    }
  }

  const filterEl = $("scope-filter");
  if (filterEl) {
    const buttons = filterEl.querySelectorAll("button.seg-btn[data-scope]");
    for (const btn of buttons) {
      const isAll = btn.dataset.scope === "all";
      btn.setAttribute("aria-pressed", isAll ? "true" : "false");
      btn.classList.toggle("is-active", isAll);
    }
  }

  for (const btn of document.querySelectorAll("button.level-select[data-level]")) {
    btn.classList.remove("is-active");
    btn.setAttribute("aria-pressed", "false");
  }

  renderSummary(dataset);
  renderNodeList();
  renderInspector();
  updateStaleControlsVisual();

  if (state.orrery) {
    state.orrery.clearStale();
    state.orrery.setDataset(dataset);
    state.orrery.setScope("all");
    state.orrery.selectNode(null);
    state.orrery.setView("hero");
  }

  updateSources(dataset);
  renderEvidence();
  resetSimulator({ syncOrrery: false, silent: true });

  setOrreryStatus(`Showing ${dataset.label}: ${dataset.summary.rows} rows, ${dataset.summary.edges} edges.`);
  if (storyStep) showStoryStep(storyStep);
  else renderStory();
  if (!silent) {
    announce(`Loaded ${dataset.label} dataset.`);
  }
}

function bindDatasetSwitcher() {
  const switchEl = $("dataset-switch");
  if (!switchEl) return;
  const radios = Array.from(switchEl.querySelectorAll("button.seg-btn[data-dataset]"));

  for (let i = 0; i < radios.length; i += 1) {
    const btn = radios[i];
    btn.addEventListener("click", () => {
      if (btn.dataset.dataset !== state.datasetKey) switchDataset(btn.dataset.dataset);
    });
    // U9: support ArrowLeft, ArrowRight, ArrowUp, ArrowDown, Home, End on radiogroup
    btn.addEventListener("keydown", (e) => {
      if (
        e.key !== "ArrowRight" &&
        e.key !== "ArrowLeft" &&
        e.key !== "ArrowDown" &&
        e.key !== "ArrowUp" &&
        e.key !== "Home" &&
        e.key !== "End"
      ) {
        return;
      }
      e.preventDefault();
      let nextIdx = i;
      if (e.key === "ArrowRight" || e.key === "ArrowDown") {
        nextIdx = (i + 1) % radios.length;
      } else if (e.key === "ArrowLeft" || e.key === "ArrowUp") {
        nextIdx = (i - 1 + radios.length) % radios.length;
      } else if (e.key === "Home") {
        nextIdx = 0;
      } else if (e.key === "End") {
        nextIdx = radios.length - 1;
      }
      radios[nextIdx].focus();
      const key = radios[nextIdx].dataset.dataset;
      if (key !== state.datasetKey) switchDataset(key);
    });
  }
}

function bindScopeControls() {
  const filterEl = $("scope-filter");
  if (filterEl) {
    for (const btn of filterEl.querySelectorAll("button.seg-btn[data-scope]")) {
      btn.addEventListener("click", () => {
        exitStory();
        returnToOverview();
        applyScope(btn.dataset.scope, { scrollToOrrery: false });
      });
    }
  }

  for (const btn of document.querySelectorAll("button.level-select[data-level]")) {
    btn.addEventListener("click", () => {
      exitStory();
      returnToOverview();
      applyScope(btn.dataset.level, { scrollToOrrery: true });
    });
  }
}

function bindStaleControls() {
  const staleBtn = $("btn-stale-sim");
  if (staleBtn) {
    staleBtn.addEventListener("click", () => {
      exitStory();
      triggerStaleDemo({ focusStaleRow: true });
    });
  }

  const resetBtn = $("btn-stale-reset");
  if (resetBtn) {
    resetBtn.addEventListener("click", () => {
      exitStory();
      resetSimulator({ syncOrrery: true });
    });
  }

  $("sim-source")?.addEventListener("change", event => {
    setEvidenceQuery("source", event.target.value);
  });
  const textarea = $("sim-statement");
  if (textarea) {
    textarea.addEventListener("input", () => {
      exitStory({ restoreStatement: false });
      void evaluateSimulator({ syncOrrery: true, focusStaleRow: false });
    });
  }

  const simRun = $("sim-run");
  if (simRun) {
    simRun.addEventListener("click", () => {
      exitStory();
      void evaluateSimulator({ syncOrrery: true });
    });
  }

  const simReset = $("sim-reset");
  if (simReset) {
    simReset.addEventListener("click", () => {
      exitStory();
      resetSimulator({ syncOrrery: true });
    });
  }
}

function bindGrammarTabs() {
  const tablist = $("grammar-tabs");
  if (!tablist) return;
  const tabs = Array.from(tablist.querySelectorAll("button.grammar-tab[data-tab]"));
  if (tabs.length === 0) return;

  function activateTab(tabKey, { moveFocus = false } = {}) {
    for (const tab of tabs) {
      const selected = tab.dataset.tab === tabKey;
      tab.setAttribute("aria-selected", selected ? "true" : "false");
      tab.setAttribute("tabindex", selected ? "0" : "-1");
      tab.classList.toggle("is-active", selected);

      const panelId = tab.getAttribute("aria-controls") || `panel-${tab.dataset.tab}`;
      const panel = $(panelId);
      if (panel) {
        panel.hidden = !selected;
        panel.classList.toggle("is-active", selected);
      }

      if (selected && moveFocus) {
        tab.focus();
      }
    }
  }

  const initialTab =
    tabs.find((t) => t.getAttribute("aria-selected") === "true")?.dataset.tab ||
    tabs[0].dataset.tab;
  activateTab(initialTab, { moveFocus: false });

  for (let i = 0; i < tabs.length; i += 1) {
    const tab = tabs[i];
    tab.addEventListener("click", () => {
      activateTab(tab.dataset.tab, { moveFocus: false });
    });
    tab.addEventListener("keydown", (e) => {
      if (e.key !== "ArrowRight" && e.key !== "ArrowLeft" && e.key !== "Home" && e.key !== "End") {
        return;
      }
      e.preventDefault();
      let nextIdx = i;
      if (e.key === "ArrowRight") nextIdx = (i + 1) % tabs.length;
      else if (e.key === "ArrowLeft") nextIdx = (i - 1 + tabs.length) % tabs.length;
      else if (e.key === "Home") nextIdx = 0;
      else if (e.key === "End") nextIdx = tabs.length - 1;
      activateTab(tabs[nextIdx].dataset.tab, { moveFocus: true });
    });
  }
}

async function copyText(text) {
  if (navigator.clipboard && typeof navigator.clipboard.writeText === "function") {
    try {
      await navigator.clipboard.writeText(text);
      return true;
    } catch {
      // Fall through to execCommand fallback
    }
  }
  // U10: try/finally removes temp textarea even on throw and restores previous focus
  const prevFocus = document.activeElement;
  let ta = null;
  try {
    ta = document.createElement("textarea");
    ta.value = text;
    ta.setAttribute("readonly", "");
    ta.style.position = "fixed";
    ta.style.top = "-9999px";
    ta.style.left = "-9999px";
    document.body.appendChild(ta);
    ta.select();
    const ok = document.execCommand("copy");
    return Boolean(ok);
  } catch {
    return false;
  } finally {
    if (ta && ta.parentNode) {
      ta.parentNode.removeChild(ta);
    }
    if (prevFocus && typeof prevFocus.focus === "function") {
      try {
        prevFocus.focus({ preventScroll: true });
      } catch {
        // Ignore if element is no longer focusable.
      }
    }
  }
}

function setCopyButtonFeedback(btn, labelText, iconHref) {
  const iconUse = btn.querySelector("svg use");
  if (iconUse && iconHref) {
    iconUse.setAttribute("href", iconHref);
  }
  const labelSpan = btn.querySelector("[data-copy-label], span");
  if (labelSpan) {
    labelSpan.textContent = labelText;
    return;
  }
  let textNode = null;
  for (const child of btn.childNodes) {
    if (child.nodeType === Node.TEXT_NODE && child.textContent.trim().length > 0) {
      textNode = child;
      break;
    }
  }
  if (textNode) {
    textNode.textContent = ` ${labelText}`;
  } else {
    btn.appendChild(document.createTextNode(` ${labelText}`));
  }
}

function bindCopyButtons() {
  const buttons = document.querySelectorAll("button.copy-btn");
  for (const btn of buttons) {
    let resetTimer = null;
    btn.addEventListener("click", async () => {
      const targetId = btn.dataset.copyTarget;
      let targetEl = targetId ? $(targetId) : null;
      if (!targetEl) {
        const block = btn.closest(".code-block");
        targetEl = block ? block.querySelector("pre") : null;
      }
      const codeEl = targetEl ? targetEl.querySelector("code") || targetEl : null;
      const text = codeEl ? codeEl.textContent || "" : "";
      if (!text) return;

      if (resetTimer) window.clearTimeout(resetTimer);
      const ok = await copyText(text);
      if (ok) {
        btn.classList.remove("is-error");
        btn.classList.add("is-copied");
        setCopyButtonFeedback(btn, "Copied", "#i-check");
        announce("Copied");
      } else {
        btn.classList.remove("is-copied");
        btn.classList.add("is-error");
        setCopyButtonFeedback(btn, "Copy failed", "#i-alert");
        announce("Copy failed");
      }

      resetTimer = window.setTimeout(() => {
        btn.classList.remove("is-copied", "is-error");
        setCopyButtonFeedback(btn, "Copy", "#i-copy");
      }, 1800);
    });
  }
}

function bindThemeToggle() {
  const btn = $("theme-toggle");
  if (!btn) return;
  btn.addEventListener("click", () => {
    const next = state.theme === "vellum" ? "midnight" : "vellum";
    applyTheme(next, { persist: true });
  });
}

function bindHeroScrollParallax() {
  const hero = $("hero");
  if (!hero) return;
  let rafId = null;

  const update = () => {
    rafId = null;
    if (!state.orrery || state.reducedMotion) return;
    const rect = hero.getBoundingClientRect();
    const height = Math.max(1, rect.height);
    const raw = -rect.top / height;
    const progress = Math.max(0, Math.min(1, raw));
    state.orrery.setScrollProgress(progress);
  };

  window.addEventListener(
    "scroll",
    () => {
      if (rafId !== null || state.reducedMotion || !state.orrery) return;
      rafId = window.requestAnimationFrame(update);
    },
    { passive: true }
  );
}

function bindKeyboardShortcuts() {
  // U8: Escape clears node selection from #orrery, #node-list, #inspector, or document
  document.addEventListener("keydown", (e) => {
    if (e.key !== "Escape") return;
    const target = e.target;
    if (target && (target.tagName === "TEXTAREA" || target.tagName === "INPUT")) {
      return;
    }
    if (state.storyStep !== null) {
      const focusWasInStory = storyIntro?.panel.contains(target);
      exitStory();
      if (focusWasInStory) storyIntro.next.focus();
      return;
    }
    if (state.selectedId === null) return;
    selectNode(null, { fromScene: false });
    announce("Cleared selected node.");
  });
}

function syncOrreryFromState() {
  if (!state.orrery) return;
  const dataset = getDataset();
  state.orrery.setTheme(state.theme);
  state.orrery.setDataset(dataset);
  state.orrery.setScope(state.scope);
  state.orrery.selectNode(state.selectedId);
  if (state.staleActive && state.staleRows.size > 0 && state.staleSourceLabel) {
    state.orrery.setStale(Array.from(state.staleRows), state.staleSourceLabel);
    state.orrery.setView("stale");
  } else {
    state.orrery.clearStale();
    state.orrery.setView(state.scope === "all" ? "hero" : `level${state.scope}`);
  }
  syncStoryFocus();
  syncEvidenceFocus();
}

async function initOrrery() {
  const stage = $("orrery-stage");
  const canvas = $("orrery-canvas");
  const fallback = $("orrery-fallback");
  if (!stage || !canvas) return;

  if (state.orrery) return;

  const initId = ++state.orreryInit;
  let instance = null;
  try {
    const { isWebGLAvailable, createOrrery } = await import("./mars-scene.js");
    if (initId !== state.orreryInit) return;
    if (isWebGLAvailable()) {
      instance = createOrrery({
        canvas,
        host: stage,
        theme: state.theme,
        reducedMotion: state.reducedMotion,
      });
    }
  } catch {
    // Keep the HTML controls usable when the optional renderer cannot load.
  }

  if (initId !== state.orreryInit) return;
  state.orrery = instance;
  state.webglUnavailable = !instance;
  for (const id of ["view-zoom-in", "view-zoom-out", "view-reset"]) {
    const button = $(id);
    if (button) button.disabled = !instance;
  }

  if (!instance) {
    canvas.hidden = true;
    if (fallback) fallback.hidden = false;
    stage.dataset.renderer = "fallback";
    setOrreryStatus("WebGL unavailable; showing static orrery diagram and interactive node list.");
    return;
  }

  canvas.hidden = false;
  if (fallback) fallback.hidden = true;

  instance.on("ready", (detail) => {
    const renderer = detail && detail.renderer ? detail.renderer : "WebGL";
    stage.dataset.renderer = renderer;
    const ds = getDataset();
    if (ds && state.evidenceMode === "overview" && !state.selectedId && !state.staleActive) {
      setOrreryStatus(`Showing ${ds.label}: ${ds.summary.rows} rows, ${ds.summary.edges} edges.`);
    }
  });

  instance.on("hover", (detail) => {
    const id = detail && detail.id ? detail.id : null;
    if (state.hoveredId === id) return;
    state.hoveredId = id;
    const row = getDataset().nodes.find(item => item.id === id);
    $("orrery-hover").textContent = row ? describeBody(row) : id || "";
    updateNodeListVisualState();
  });

  instance.on("select", (detail) => {
    const id = detail && detail.id ? detail.id : null;
    const wasInStory = state.storyStep !== null;
    if (wasInStory && !id) {
      instance.selectNode(state.selectedId);
      return;
    }
    inspectRow(id, { fromScene: true });
  });

  syncOrreryFromState();
}

// P1-16 (U1): register pagehide/pageshow once outside initOrrery for full bfcache resilience
function bindLifecycleEvents() {
  window.addEventListener("pagehide", (e) => {
    if (e.persisted) return;
    state.orreryInit += 1;
    if (state.orrery) {
      state.orrery.dispose();
      state.orrery = null;
    }
  });

  window.addEventListener("pageshow", (e) => {
    if (!e.persisted) return;
    const stored = readStoredTheme();
    applyTheme(stored, { persist: false, silent: true });
    if (!state.orrery) {
      void initOrrery();
    } else {
      state.orrery.setTheme(state.theme);
    }
  });
}

function boot() {
  const motionQuery = window.matchMedia
    ? window.matchMedia("(prefers-reduced-motion: reduce)")
    : null;
  state.reducedMotion = Boolean(motionQuery && motionQuery.matches);
  if (motionQuery && typeof motionQuery.addEventListener === "function") {
    motionQuery.addEventListener("change", (e) => {
      state.reducedMotion = e.matches;
    });
  }

  state.theme = readStoredTheme();
  applyTheme(state.theme, { persist: false, silent: true });

  bindStory();
  bindLifecycleEvents();
  bindThemeToggle();
  bindDatasetSwitcher();
  bindScopeControls();
  bindEvidenceControls();
  bindStaleControls();
  bindGrammarTabs();
  bindCopyButtons();
  bindHeroScrollParallax();
  bindKeyboardShortcuts();

  switchDataset(state.datasetKey, { silent: true });
  bindEvidencePermalink(({ module, mode, source, row }) => {
    switchDataset(module, { silent: true });
    setEvidenceQuery(mode, source);
    if (row) inspectRow(row);
  });
  for (const key of DATASET_ORDER) {
    void loadAuditedDataset(DATASETS[key]).then(dataset => {
      moduleViews.set(key, dataset);
      if (state.datasetKey !== key) return;
      renderSummary(dataset);
      const selected = dataset.nodes.find(row => row.id === state.selectedId);
      if (selected) setOrreryStatus(describeBody(selected));
      updateNodeListVisualState();
      renderInspector();
      renderStory();
      renderEvidence();
      syncOrreryFromState();
    });
  }
  void initOrrery();
}

if (document.readyState === "loading") {
  document.addEventListener("DOMContentLoaded", boot, { once: true });
} else {
  boot();
}
