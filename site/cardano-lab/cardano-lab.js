// Selûne Cardano Lab — page controller. Apache-2.0.
// Builds every node with createElement and textContent. The only parsed markup is the
// SVG that silverfire_cat returns, which goes through DOMParser and a sanitizer.

const DATA_URL = new URL("data/conway-lab-data.json", import.meta.url);
const LEDGER_URL = new URL("./cardano_mbt.mjs", import.meta.url);
const CAT_URL = new URL("../silverfire-cat/silverfire_cat_mbt.mjs", import.meta.url);
const SVG_NS = "http://www.w3.org/2000/svg";
const INT_MAX = 2147483647;
const VIEWS = ["overview", "utxo", "gov", "diagrams", "qa", "ledger"];

let DATA = null;
let ledger = null;
let cat = null;
let hydrate = () => {};
let lastTraceRoot = null;
const diagramState = { id: "conway-ledger-sts", cf: "" };
let roleFilter = "all";

// ---------- DOM helpers ----------
function h(tag, props, ...kids) {
  const el = document.createElement(tag);
  if (props) {
    for (const [k, v] of Object.entries(props)) {
      if (v === null || v === undefined || v === false) continue;
      if (k === "class") el.className = v;
      else if (k === "text") el.textContent = v;
      else if (k.startsWith("on") && typeof v === "function") el.addEventListener(k.slice(2), v);
      else el.setAttribute(k, v === true ? "" : String(v));
    }
  }
  append(el, kids);
  return el;
}

function append(el, kids) {
  for (const kid of kids.flat(Infinity)) {
    if (kid === null || kid === undefined || kid === false) continue;
    el.append(kid instanceof Node ? kid : document.createTextNode(String(kid)));
  }
  return el;
}

// Element.append turns null into the text "null"; add() skips it.
function add(el, ...kids) {
  return append(el, kids);
}

// Text with `code` spans.
function rich(text) {
  const frag = document.createDocumentFragment();
  String(text).split("`").forEach((part, i) => {
    if (!part) return;
    frag.append(i % 2 === 1 ? h("code", { text: part }) : document.createTextNode(part));
  });
  return frag;
}

function icon(key) {
  return h("span", { class: "icon", "data-icon": key, "aria-hidden": "true" });
}

function badge(verdict) {
  return h("span", { class: `badge ev-${verdict}`, text: verdict });
}

function verdictChip(ok, yes, no) {
  return h("span", { class: `verdict ${ok ? "verdict-ok" : "verdict-bad"}` }, icon(ok ? "check" : "shield"), ok ? yes : no);
}

function kv(rows) {
  const dl = h("dl", { class: "kv" });
  for (const [k, v, cls] of rows) {
    if (v === undefined || v === null) continue;
    dl.append(h("dt", { text: k }), h("dd", { class: cls || null }, v instanceof Node ? v : String(v)));
  }
  return dl;
}

const fmt = (n) => (typeof n === "number" ? n.toLocaleString("en-US") : String(n));
const lovelace = (n) => `${fmt(n)} lovelace`;

function clear(id) {
  const el = typeof id === "string" ? document.getElementById(id) : id;
  el.replaceChildren();
  return el;
}

function showError(msg) {
  const box = document.getElementById("lab-load-error");
  box.replaceChildren(h("p", null, msg));
  box.hidden = false;
}

// ---------- Engines ----------
function callLedger(fn, ...args) {
  if (!ledger || typeof ledger[fn] !== "function") throw new Error(`The ledger engine does not export ${fn}.`);
  const out = ledger[fn](...args);
  return typeof out === "string" ? JSON.parse(out) : out;
}

function renderEngineStrip(info, ledgerErr, catErr) {
  const strip = clear("engine-strip");
  const ledgerBadge = ledger
    ? h("span", { class: "engine-badge engine-live" }, icon("check"), "Ledger engine: compiled MoonBit")
    : h("span", { class: "engine-badge engine-down" }, icon("shield"), "Ledger engine did not load");
  const catBadge = cat
    ? h("span", { class: "engine-badge engine-live" }, icon("check"), "Diagram engine: silverfire_cat")
    : h("span", { class: "engine-badge engine-down" }, icon("shield"), "Diagram engine did not load");
  add(strip, ledgerBadge, catBadge);
  if (info) {
    add(strip, 
      h("p", { class: "engine-note" },
        h("code", { text: info.module }), " · CIP-49 through ", h("code", { text: info.cip49_backend }),
        " · roots from ", h("code", { text: info.smt_backend })),
    );
  }
  if (ledgerErr || catErr) {
    showError(`An engine module failed to load: ${(ledgerErr || catErr).message}. The live views stay empty until it loads.`);
  }
}

// ---------- Tabs (WAI-ARIA tabs, automatic activation) ----------
function initTabs() {
  const tabs = Array.from(document.querySelectorAll('#lab-tabs [role="tab"]'));
  const select = (view, focus) => {
    if (!VIEWS.includes(view)) view = "overview";
    for (const t of tabs) {
      const on = t.dataset.view === view;
      t.setAttribute("aria-selected", on ? "true" : "false");
      t.tabIndex = on ? 0 : -1;
      document.getElementById(`view-${t.dataset.view}`).hidden = !on;
      if (on && focus) t.focus();
    }
    if (view === "diagrams") renderDiagram();
  };
  tabs.forEach((t, i) => {
    t.addEventListener("click", () => {
      select(t.dataset.view, false);
      history.replaceState(null, "", `#${t.dataset.view}`);
    });
    t.addEventListener("keydown", (e) => {
      let j = null;
      if (e.key === "ArrowRight" || e.key === "ArrowDown") j = (i + 1) % tabs.length;
      else if (e.key === "ArrowLeft" || e.key === "ArrowUp") j = (i - 1 + tabs.length) % tabs.length;
      else if (e.key === "Home") j = 0;
      else if (e.key === "End") j = tabs.length - 1;
      if (j === null) return;
      e.preventDefault();
      select(tabs[j].dataset.view, true);
      history.replaceState(null, "", `#${tabs[j].dataset.view}`);
    });
  });
  window.addEventListener("hashchange", () => select(location.hash.slice(1), false));
  select(location.hash.slice(1), false);
}

// ---------- Hero ----------
function renderHero() {
  const dl = clear("hero-facts");
  for (const f of DATA.facts) {
    dl.append(h("div", { class: "fact" }, h("dt", null, rich(f.label)), h("dd", { text: f.value })));
  }
}

// ---------- 1. Architecture ----------
function renderOverview() {
  const flow = clear("flow-valid");
  DATA.composition.valid_path.forEach((s) => {
    flow.append(h("li", null, h("strong", { text: s.name }), h("span", null, rich(s.text))));
  });
  clear("flow-invalid").append(h("strong", { text: "Phase2Invalid. " }), rich(DATA.composition.invalid_path));

  const modes = clear("mode-list");
  for (const m of DATA.modes) modes.append(h("li", null, h("code", { text: m.name }), h("span", { text: m.text })));

  const scope = clear("scope-grid");
  for (const s of DATA.scope) {
    scope.append(
      h("div", { class: "scope-item" },
        h("div", { class: "scope-head" }, badge(s.verdict), h("strong", { text: s.name })),
        h("p", null, rich(s.text)),
        h("p", { class: "scope-ref" }, h("code", { text: s.ref }), s.row ? [" · ", h("code", { text: s.row })] : null)),
    );
  }
  document.getElementById("run-trace").addEventListener("click", runTrace);
  runTrace();
}

function runTrace() {
  const list = clear("epoch-roots");
  const kvHost = clear("trace-kv");
  if (!ledger) {
    list.append(h("li", { class: "muted", text: "The ledger engine is not loaded." }));
    return;
  }
  let r;
  try {
    r = callLedger("cardano_multi_epoch_trace");
  } catch (e) {
    list.append(h("li", { class: "bad-text", text: e.message }));
    return;
  }
  r.epoch_roots.forEach((root, i) => {
    const final = i === r.epoch_roots.length - 1;
    list.append(h("li", { class: final ? "final" : null },
      h("span", { class: "epoch-label", text: final ? `Epoch ${i} · final` : `Epoch ${i}` }),
      h("code", { class: "hex", text: root })));
  });
  const repeat = lastTraceRoot === null ? null
    : lastTraceRoot === r.final_root ? verdictChip(true, "Identical to the previous run", "")
      : verdictChip(false, "", "Differs from the previous run");
  lastTraceRoot = r.final_root;
  kvHost.replaceWith(kv([
    ["treasury", lovelace(r.final_treasury)],
    ["deposits held", lovelace(r.final_deposited)],
    ["enacted / expired", `${r.enacted_count} / ${r.expired_count}`],
    ["parallel = serial", verdictChip(r.parity_root_equals_serial, "parity_root_equals_serial = true", "parity_root_equals_serial = false")],
    ["rerun", repeat],
  ]));
  document.querySelector(".trace-panel .kv").id = "trace-kv";
  hydrate(document.querySelector(".trace-panel"));
}

// ---------- 2. UTxO ----------
function renderUtxo() {
  const row = clear("utxo-scenarios");
  DATA.utxo_scenarios.forEach((s, i) => {
    row.append(h("button", {
      type: "button", class: "scenario-btn", "aria-pressed": i === 0 ? "true" : "false", "data-scenario": s.id,
      onclick: (e) => {
        row.querySelectorAll("button").forEach((b) => b.setAttribute("aria-pressed", b === e.currentTarget ? "true" : "false"));
        runUtxo(s);
      },
    }, h("strong", { text: s.name }), h("code", { text: s.program })));
  });
  runUtxo(DATA.utxo_scenarios[0]);

  buildFieldForm("cons-form", DATA.conservation_fields, [
    ["consumed", "Consumed"], ["produced", "Produced"], ["collateral", "Collateral"], ["flag", "Validity"],
  ], runConservation);
  presetChips("cons-presets", DATA.conservation_presets, "cons-form", DATA.conservation_fields, runConservation);
  applyPreset("cons-form", DATA.conservation_fields, DATA.conservation_presets[0].values);
  runConservation();
}

function runUtxo(s) {
  const host = clear("utxo-result");
  if (!ledger) return add(host, h("p", { class: "muted", text: "The ledger engine is not loaded." }));
  let r;
  try {
    r = callLedger("cardano_step_utxo_scenario", s.id);
  } catch (e) {
    return add(host, h("p", { class: "bad-text", text: e.message }));
  }
  const builtin = s.builtin === "n/a" ? null
    : h("span", { class: `verdict ${s.builtin === "true" ? "verdict-ok" : s.builtin === "false" ? "verdict-na" : "verdict-err"}`, text: `builtin → ${s.builtin}` });
  add(host, 
    h("div", { class: "result-line" },
      verdictChip(r.accepted, "Transaction accepted", "Transaction rejected"), builtin,
      r.pre_root === r.post_root ? h("span", { class: "muted small", text: "State root unchanged" }) : null),
    h("p", null, rich(s.expect)),
    kv([
      ["pre_root", r.pre_root, "hex"],
      ["post_root", r.post_root, "hex"],
      ["fees_collected", r.fees_collected === undefined ? null : lovelace(r.fees_collected)],
      ["phase2_valid", r.phase2_valid === undefined ? null : String(r.phase2_valid)],
      ["collateral_return_tx_ix", r.collateral_return_tx_ix],
      ["donation_credited", r.donation_credited === undefined ? null : lovelace(r.donation_credited)],
      ["failure", r.failure, "bad-text mono"],
    ]),
  );
  hydrate(host);
}

function buildFieldForm(formId, fields, groups, onChange) {
  const form = clear(formId);
  form.addEventListener("submit", (e) => e.preventDefault());
  for (const [group, legend] of groups) {
    const members = fields.filter((f) => (f.side || f.group) === group);
    if (!members.length) continue;
    const fs = h("fieldset", { class: `field-group group-${group}` }, h("legend", { text: legendText(group, legend) }));
    for (const f of members) {
      const id = `${formId}-${f.key}`;
      const isFlag = group === "flag";
      if (isFlag) {
        fs.append(h("label", { class: "toggle", for: id },
          h("input", { type: "checkbox", id, name: f.key, oninput: onChange }), h("span", { text: f.label })));
      } else {
        fs.append(h("div", { class: "field" },
          h("label", { for: id, text: f.label }),
          h("input", { type: "number", id, name: f.key, min: 0, max: INT_MAX, step: 1, inputmode: "numeric", oninput: onChange })));
      }
    }
    form.append(fs);
  }
}

function legendText(group, fallback) {
  const t = DATA.tally_thresholds;
  if (group === "cc") return `Constitutional committee · ${t.cc} of active members`;
  if (group === "drep") return `DReps · ${t.drep} of active stake`;
  if (group === "spo") return `Stake pools · ${t.spo} of active stake`;
  if (group === "flag" && fallback === "Validity") return "Validity";
  if (group === "flag") return "Epoch state";
  return fallback;
}

function presetChips(hostId, presets, formId, fields, onChange) {
  const host = clear(hostId);
  presets.forEach((p, i) => {
    add(host, h("button", {
      type: "button", class: "chip", "aria-pressed": i === 0 ? "true" : "false",
      onclick: (e) => {
        host.querySelectorAll("button").forEach((b) => b.setAttribute("aria-pressed", b === e.currentTarget ? "true" : "false"));
        applyPreset(formId, fields, p.values);
        onChange();
      },
    }, p.name));
  });
}

function applyPreset(formId, fields, values) {
  fields.forEach((f, i) => {
    const el = document.getElementById(`${formId}-${f.key}`);
    if (el.type === "checkbox") el.checked = Boolean(values[i]);
    else el.value = String(values[i]);
  });
}

function readFields(formId, fields) {
  let clamped = false;
  const vals = fields.map((f) => {
    const el = document.getElementById(`${formId}-${f.key}`);
    if (el.type === "checkbox") return el.checked;
    let n = Math.trunc(Number(el.value));
    if (!Number.isFinite(n)) n = 0;
    const c = Math.min(INT_MAX, Math.max(0, n));
    if (c !== n || el.value.trim() === "") clamped = true;
    return c;
  });
  return { vals, clamped };
}

function clearPresetPress(hostId) {
  document.getElementById(hostId).querySelectorAll("button").forEach((b) => b.setAttribute("aria-pressed", "false"));
}

function runConservation(e) {
  if (e) clearPresetPress("cons-presets");
  const host = clear("cons-result");
  if (!ledger) return add(host, h("p", { class: "muted", text: "The ledger engine is not loaded." }));
  const { vals, clamped } = readFields("cons-form", DATA.conservation_fields);
  let r;
  try {
    r = callLedger("cardano_eval_utxo_conservation", ...vals);
  } catch (err) {
    return add(host, h("p", { class: "bad-text", text: err.message }));
  }
  if (r.error) {
    add(host, verdictChip(false, "", r.error));
    return hydrate(host);
  }
  add(host, 
    h("div", { class: "result-line" },
      verdictChip(r.conserved, "Value conserved", "Value not conserved"),
      verdictChip(r.collateral_ok, "Collateral sufficient", "Collateral insufficient")),
    h("div", { class: "balance" },
      h("div", null, h("span", { class: "muted small", text: "consumed" }), h("strong", { text: fmt(r.consumed_lovelace) })),
      h("span", { class: "balance-op", text: r.conserved ? "=" : "≠" }),
      h("div", null, h("span", { class: "muted small", text: "produced" }), h("strong", { text: fmt(r.produced_lovelace) }))),
    kv([
      ["net collateral", lovelace(r.net_collateral)],
      ["fee collected", lovelace(r.effective_fee_collected)],
      ["donation credited", lovelace(r.effective_donation_credited)],
    ]),
    clamped ? h("p", { class: "muted small", text: "Some values were outside 0 to 2,147,483,647 and were clamped before the call." }) : null,
  );
  hydrate(host);
}

// ---------- 3. Governance ----------
function renderGov() {
  buildFieldForm("tally-form", DATA.tally_fields, [
    ["cc", "Committee"], ["drep", "DReps"], ["spo", "Pools"], ["flag", "Epoch state"],
  ], runTally);
  presetChips("tally-presets", DATA.tally_presets, "tally-form", DATA.tally_fields, runTally);
  applyPreset("tally-form", DATA.tally_fields, DATA.tally_presets[0].values);
  runTally();

  const row = clear("gov-scenarios");
  DATA.gov_scenarios.forEach((s, i) => {
    row.append(h("button", {
      type: "button", class: "chip", "aria-pressed": i === 0 ? "true" : "false",
      onclick: (e) => {
        row.querySelectorAll("button").forEach((b) => b.setAttribute("aria-pressed", b === e.currentTarget ? "true" : "false"));
        runGovScenario(s);
      },
    }, s.name));
  });
  runGovScenario(DATA.gov_scenarios[0]);

  const pl = clear("priority-list");
  for (const p of DATA.priority) {
    pl.append(h("li", null,
      h("code", { text: p.kind }),
      p.delaying ? h("span", { class: "tag tag-delay", text: "delaying" }) : null,
      p.purpose ? h("span", { class: "tag", text: `lineage: ${p.purpose}` }) : null));
  }

  const tb = document.querySelector("#gov-evidence tbody");
  tb.replaceChildren();
  for (const g of DATA.gov_evidence) {
    tb.append(h("tr", null,
      h("td", null, rich(g.rule)),
      h("td", null, h("code", { text: g.quint })),
      h("td", null, h("code", { text: g.mutant })),
      h("td", null, g.lean ? h("code", { text: g.lean }) : h("span", { class: "muted", text: "—" }))));
  }
}

function runTally(e) {
  if (e) clearPresetPress("tally-presets");
  const host = clear("tally-result");
  if (!ledger) return add(host, h("p", { class: "muted", text: "The ledger engine is not loaded." }));
  const { vals, clamped } = readFields("tally-form", DATA.tally_fields);
  let r;
  try {
    r = callLedger("cardano_eval_gov_tally", ...vals);
  } catch (err) {
    return add(host, h("p", { class: "bad-text", text: err.message }));
  }
  const bootstrap = vals[10];
  const zeroDen = r.drep_active_denom_ada === 0 && !bootstrap;
  add(host, 
    h("div", { class: "result-line" }, verdictChip(r.ratified, "Ratified", "Not ratified")),
    h("ul", { class: "body-verdicts" },
      h("li", null, verdictChip(r.cc_accepted, "Committee meets 2/3", "Committee fails"),
        h("span", { class: "muted small", text: ` active ${fmt(r.cc_active_quorum)}, resigned ${fmt(r.cc_resigned_discounted)} not counted` })),
      h("li", null, verdictChip(r.drep_accepted, bootstrap ? "DReps skipped in bootstrap" : "DReps meet 67/100", "DReps fail"),
        h("span", { class: "muted small", text: ` active stake ${fmt(r.drep_active_denom_ada)}, abstain and expired ${fmt(r.drep_excluded_ada)} not counted` })),
      h("li", null, verdictChip(r.spo_accepted, "Pools meet 51/100", "Pools fail")),
      r.delayed_blocked ? h("li", null, verdictChip(false, "", "Blocked by a delaying action")) : null),
    zeroDen ? h("p", null, rich("The DRep denominator is zero and the threshold is positive, so the DRep vote rejects. An unguarded cross-multiplication, `0 × 100 ≥ 0 × 67`, would accept it. Quint mutant `CM5` makes that change and breaks `invZeroDenomRejected`.")) : null,
    clamped ? h("p", { class: "muted small", text: "Some values were outside 0 to 2,147,483,647 and were clamped before the call." }) : null,
  );
  hydrate(host);
}

function runGovScenario(s) {
  const host = clear("gov-result");
  if (!ledger) return add(host, h("p", { class: "muted", text: "The ledger engine is not loaded." }));
  let r;
  try {
    r = callLedger("cardano_step_gov_scenario", s.id);
  } catch (err) {
    return add(host, h("p", { class: "bad-text", text: err.message }));
  }
  add(host, 
    h("p", { text: r.detail }),
    kv([
      ["enacted", r.enacted_count],
      ["expired", r.expired_count],
      ["delayed", r.delayed === undefined ? null : String(r.delayed)],
      ["committee cleared", r.committee_cleared === undefined ? null : String(r.committee_cleared)],
      ["treasury", r.final_treasury === undefined ? null : lovelace(r.final_treasury)],
      ["deposits held", r.final_deposited === undefined ? null : lovelace(r.final_deposited)],
      ["final_root", r.final_root, "hex"],
    ]),
  );
}

// ---------- 4. Diagrams ----------
function currentTheme() {
  return document.documentElement.getAttribute("data-theme") === "vellum" ? "vellum" : "midnight";
}

function renderDiagramControls() {
  const pick = clear("diagram-pick");
  for (const d of DATA.diagrams) {
    pick.append(h("button", {
      type: "button", class: "chip", "aria-pressed": d.id === diagramState.id ? "true" : "false",
      onclick: () => {
        diagramState.id = d.id;
        diagramState.cf = "";
        renderDiagramControls();
        renderDiagram();
      },
    }, d.name));
  }
  const cfHost = clear("cf-pick");
  const d = DATA.diagrams.find((x) => x.id === diagramState.id);
  const opts = [{ id: "", name: "As checked" }, ...d.counterfactuals];
  for (const c of opts) {
    cfHost.append(h("button", {
      type: "button", class: "chip", "aria-pressed": c.id === diagramState.cf ? "true" : "false",
      onclick: () => {
        diagramState.cf = c.id;
        renderDiagramControls();
        renderDiagram();
      },
    }, c.id ? "Counterfactual: " : "", c.name));
  }
}

function sanitizeSvg(svg) {
  svg.querySelectorAll("script, foreignObject, iframe, object, embed").forEach((n) => n.remove());
  for (const el of [svg, ...svg.querySelectorAll("*")]) {
    for (const a of Array.from(el.attributes)) {
      const name = a.name.toLowerCase();
      const val = a.value.trim().toLowerCase();
      if (name.startsWith("on")) el.removeAttribute(a.name);
      else if ((name === "href" || name === "xlink:href") && !val.startsWith("#")) el.removeAttribute(a.name);
      else if (name === "style" && val.includes("url(")) el.removeAttribute(a.name);
    }
  }
  return svg;
}

function renderDiagram() {
  const host = document.getElementById("diagram-host");
  const meta = document.getElementById("diagram-meta");
  if (!host || document.getElementById("view-diagrams").hidden) return;
  host.replaceChildren();
  meta.replaceChildren();
  if (!cat) {
    add(meta, h("p", { class: "muted", text: "The diagram engine is not loaded." }));
    return;
  }
  const { id, cf } = diagramState;
  let svgText;
  let json;
  try {
    svgText = cat.render_preset_svg(id, currentTheme(), cf);
    json = JSON.parse(cat.render_preset_json(id, cf));
  } catch (e) {
    add(meta, h("p", { class: "bad-text", text: `silverfire_cat failed: ${e.message}` }));
    return;
  }
  const doc = new DOMParser().parseFromString(String(svgText), "image/svg+xml");
  const root = doc.documentElement;
  if (doc.querySelector("parsererror") || root.namespaceURI !== SVG_NS || root.localName !== "svg") {
    add(meta, h("p", { class: "bad-text", text: "The diagram engine returned markup that is not SVG." }));
    return;
  }
  const svg = document.importNode(sanitizeSvg(root), true);
  const vb = (svg.getAttribute("viewBox") || "").split(/\s+/).map(Number);
  svg.removeAttribute("width");
  svg.removeAttribute("height");
  // The smallest label is 10 user units. A 1.16 scale draws it at 11.6px or more; the frame scrolls instead.
  if (vb.length === 4 && vb[2] > 0) svg.style.setProperty("--diagram-min", `${Math.ceil(vb[2] * 1.16)}px`);
  svg.setAttribute("focusable", "false");
  add(host, svg);

  const diagram = json.diagram || json;
  const b = diagram.binding || {};
  const overlay = cf ? (diagram.counterfactual_overlays || []).find((o) => o.id === cf) : null;
  add(meta, 
    h("div", { class: "result-line" },
      overlay
        ? h("span", { class: "verdict verdict-bad" }, icon("shield"), `Rejected · ${overlay.error_code}`)
        : h("span", { class: "verdict verdict-ok" }, icon("check"), "Checked term"),
      h("span", { class: "muted small", text: `${diagram.kind} · ${currentTheme()}` })),
    h("h3", { text: b.title || id }),
    b.subtitle ? h("p", { class: "muted" }, "Diagram binding: ", b.subtitle) : null,
    overlay ? h("p", null, h("strong", { text: overlay.label }), ". ", overlay.description) : null,
    overlay ? h("p", { class: "mono bad-text", text: overlay.error_message }) : null,
    kv([
      ["semantic_digest", diagram.semantic_digest, "hex"],
      ["checked_term_digest", b.checked_term_digest, "hex"],
    ]),
  );
  hydrate(meta);
}

function watchTheme() {
  new MutationObserver(() => renderDiagram()).observe(document.documentElement, { attributes: true, attributeFilter: ["data-theme"] });
}

// ---------- 5. Q&A ----------
function rolesOf(item) {
  const set = new Set();
  for (const id of item.ids) {
    const key = id.split("-")[1];
    if (DATA.roles[key]) set.add(key);
  }
  return Array.from(set);
}

function renderQa() {
  const pick = clear("role-pick");
  const opts = [["all", "All roles"], ...Object.entries(DATA.roles)];
  for (const [key, name] of opts) {
    pick.append(h("button", {
      type: "button", class: "chip", "data-role": key, "aria-pressed": key === roleFilter ? "true" : "false",
      onclick: () => {
        roleFilter = key;
        renderQa();
      },
    }, name));
  }
  const list = clear("qa-list");
  DATA.qa.forEach((item, i) => {
    const roles = rolesOf(item);
    if (roleFilter !== "all" && !roles.includes(roleFilter)) return;
    list.append(h("article", { class: "qa-item" },
      h("div", { class: "qa-head" },
        h("span", { class: "qa-num", text: String(i + 1) }),
        h("h3", { text: item.title })),
      h("p", { class: "qa-roles" },
        roles.map((r) => h("span", { class: "tag", text: DATA.roles[r] })),
        item.ids.map((id) => h("code", { text: id }))),
      h("ul", null, item.points.map((p) => h("li", null, rich(p))))));
  });
}

// ---------- 6. Evidence ----------
function renderLedger() {
  const tb = document.querySelector("#lane-table tbody");
  tb.replaceChildren();
  for (const l of DATA.lanes) {
    tb.append(h("tr", null,
      h("th", { scope: "row", text: l.name }),
      h("td", null, badge(l.verdict)),
      h("td", { class: "num", text: l.count }),
      h("td", null, h("p", null, rich(l.detail)),
        h("ul", { class: "receipt-list" }, l.receipts.map((r) => h("li", null,
          h("code", { text: r.path }),
          r.sha256 ? h("span", { class: "hex small", text: ` sha256 ${r.sha256}` }) : null))))));
  }


  const goals = clear("goal-list");
  for (const [sym, span] of DATA.prove_goals) {
    goals.append(h("li", null, badge("proved"), h("code", { text: sym }), h("span", { class: "muted small", text: ` lines ${span}` })));
  }
  const lean = clear("lean-list");
  for (const [name, kind] of DATA.lean_theorems) {
    lean.append(h("li", null, badge("proved"), h("code", { text: name }), kind === "control" ? h("span", { class: "tag", text: "control" }) : null));
  }
  const mt = document.querySelector("#mutant-table tbody");
  mt.replaceChildren();
  for (const [id, change, inv] of DATA.quint_mutants) {
    mt.append(h("tr", null, h("th", { scope: "row" }, h("code", { text: id })), h("td", { text: change }), h("td", null, h("code", { text: inv }))));
  }
}

// ---------- Boot ----------
async function boot() {
  try {
    const site = await import("../js/site.js");
    if (typeof site.hydrateIcons === "function") hydrate = site.hydrateIcons;
  } catch (_) {
    // The page still works without icons.
  }
  try {
    const res = await fetch(DATA_URL);
    if (!res.ok) throw new Error(`HTTP ${res.status}`);
    DATA = await res.json();
  } catch (e) {
    showError(`The lab data did not load (${e.message}).`);
    return;
  }
  let ledgerErr = null;
  let catErr = null;
  let info = null;
  try {
    ledger = await import(LEDGER_URL.href);
    info = callLedger("cardano_conway_info");
  } catch (e) {
    ledger = null;
    ledgerErr = e;
  }
  try {
    cat = await import(CAT_URL.href);
  } catch (e) {
    cat = null;
    catErr = e;
  }
  renderEngineStrip(info, ledgerErr, catErr);
  renderHero();
  renderOverview();
  renderUtxo();
  renderGov();
  renderDiagramControls();
  renderQa();
  renderLedger();
  watchTheme();
  initTabs();
  hydrate(document);
}

boot();
