import { DATASETS, DATASET_ORDER } from "../data/mars-data.js";

const modes = ["overview", "source", "gaps"];
const keys = ["module", "view", "source", "row"];

function readView(url) {
  const params = url.searchParams;
  const module = params.get("module");
  if (!Object.hasOwn(DATASETS, module)) return null;

  const dataset = DATASETS[module];
  const mode = modes.includes(params.get("view")) ? params.get("view") : "overview";
  const source = mode === "source"
    ? dataset.sources.find((item) => item.label === params.get("source"))?.label
    : null;
  const row = dataset.nodes.find((item) => item.id === params.get("row"))?.id;
  return { module, mode, source: source ?? null, row: row ?? null };
}

export function updateEvidencePermalink({ module, mode, source, row }) {
  const link = document.getElementById("evidence-permalink");
  if (!link || !Object.hasOwn(DATASETS, module)) return;
  const url = new URL(window.location.href);
  for (const key of keys) url.searchParams.delete(key);
  url.searchParams.set("module", module);
  url.searchParams.set("view", modes.includes(mode) ? mode : "overview");
  if (mode === "source" && source) url.searchParams.set("source", source);
  if (row) url.searchParams.set("row", row);
  url.hash = "orrery";
  link.href = url.href;
}

export function bindEvidencePermalink(restore) {
  const link = document.getElementById("evidence-permalink");
  if (!link) return;
  // The URL names an audited snapshot view. Local draft edits and camera gestures stay private.
  const initial = readView(new URL(window.location.href));
  if (initial) restore(initial);
  let previous = new URL(window.location.href);
  link.addEventListener("click", (event) => {
    if (event.button !== 0 || event.ctrlKey || event.metaKey || event.shiftKey || event.altKey) return;
    event.preventDefault();
    if (window.location.href !== link.href) window.history.pushState({ marsEvidenceView: true }, "", link.href);
    previous = new URL(window.location.href);
    const announcer = document.getElementById("announcer");
    if (announcer) announcer.textContent = "The address bar now links to this evidence view.";
  });
  window.addEventListener("popstate", () => {
    const url = new URL(window.location.href);
    const changed = previous.search !== url.search;
    previous = url;
    if (!changed) return;
    const view = readView(url);
    if (view) restore(view);
    else {
      restore({ module: DATASET_ORDER[0], mode: "overview", source: null, row: null });
    }
  });
}
