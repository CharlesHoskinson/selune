// The site snapshot includes row-to-row edges and one derived "covers" edge
// per source binding. A covering row can itself be open or OWED.
export function releaseGaps(dataset) {
  const blockers = dataset.audit?.blockers ?? [];
  return dataset.nodes.filter(row => blockers.includes(row.id));
}

export function defaultSource(dataset) {
  return dataset.sources.find(source => source.covered_by.length) || dataset.sources[0];
}

export function queryFocus(dataset, mode, sourceId) {
  if (mode === "gaps") {
    if (!dataset.audit) return null;
    const rows = releaseGaps(dataset);
    return { rowIds: rows.map(row => row.id), sourceIds: [...new Set(rows.flatMap(row => row.covers))] };
  }
  if (mode === "source") {
    const source = dataset.sources.find(item => item.label === sourceId);
    if (source) return { rowIds: source.covered_by, sourceIds: [source.label] };
  }
  return null;
}

function el(tag, text) {
  const element = document.createElement(tag);
  if (text !== undefined) element.textContent = text;
  return element;
}

function action(text, key, value) {
  const button = el("button", text);
  button.type = "button";
  button.className = "evidence-link";
  button.dataset[key] = value;
  return button;
}

function actions() {
  const group = el("div");
  group.className = "evidence-actions";
  return group;
}

function count(value, singular, plural = singular + "s") {
  return `${value} ${value === 1 ? singular : plural}`;
}

function scopeNote(dataset, row) {
  if (dataset.module === "TokenEscrow" && row.id === "Debit") {
    if (row.state !== "discharged") return "Debit states a lemma about a natural-number balance. Its theorem names no implementation function.";
    return "Debit proves that subtracting one from a positive natural-number balance decreases it. The theorem names no implementation function. The author asserts that it matches the source.";
  }
  if (dataset.module === "SeluneQueue" && row.id === "QueueImplementation") {
    if (!dataset.audit) return "QueueImplementation states the MoonBit refinement in prose and references the CombinedSafety model row.";
    return "QueueImplementation states the MoonBit refinement in prose. It has no Lean type or audited implementation proof. CombinedSafety proves a property of the queue model.";
  }
  return "";
}

function addScopeNote(container, dataset, row) {
  const note = scopeNote(dataset, row);
  if (!note) return;
  const paragraph = el("p", note);
  paragraph.className = "evidence-caveat";
  container.append(paragraph);
}

function renderOverview(container, dataset) {
  const covered = dataset.sources.filter(source => source.covered_by.length).length;
  container.append(el("h3", dataset.module));
  if (dataset.audit) {
    const gaps = releaseGaps(dataset);
    let limits = "";
    if (dataset.module === "SeluneQueue") limits = " The queue model fixes three candidates, two definitions and a speculation depth of three.";
    if (dataset.module === "TokenEscrow" && dataset.nodes.some(row => row.id === "Debit" && row.state === "discharged")) {
      limits = " Debit separately proves a lemma about subtracting one from a positive balance.";
    }
    const decision = dataset.audit.release_ready ? "Release ready." : "Release blocked.";
    container.append(el("p", `${count(dataset.summary.model_proofs, "audited model proof")}.${limits}`),
      el("p", `${decision} ${count(gaps.length, "release gap")}. ${covered} of ${dataset.sources.length} source statements have a covering row.`));
  } else {
    container.append(el("p", "Audit receipt unavailable. Proof credit and release readiness are unknown."),
      el("p", `${covered} of ${dataset.sources.length} source statements have a covering row in the structural graph.`));
  }
  const group = actions();
  group.append(action("Trace a source", "evidenceTask", "source"), action("Inspect release gaps", "evidenceTask", "gaps"));
  container.append(group);
  const graph = el("a", "Resolved graph before audit (JSON)");
  graph.href = `data/source/${dataset.key}.graph.json`;
  const files = actions();
  files.append(graph);
  if (dataset.audit) {
    const receipt = el("a", "Kernel audit receipt (JSON) · eb405a6 inputs");
    receipt.href = `data/source/${dataset.key}.audit.json`;
    files.append(receipt);
  }
  container.append(files);
  const details = el("details");
  const command = `./bin/selune mars status "$MARS_EXAMPLE_ROOT/${dataset.path}" --audit --json`;
  const pre = el("pre");
  pre.append(el("code", command));
  const inputs = el("a", "Example inputs at eb405a6");
  inputs.href = `https://github.com/CharlesHoskinson/selune/tree/eb405a660df37ee5163e2cb84095f4db69eb0356/${dataset.path.slice(0, dataset.path.lastIndexOf("/"))}`;
  details.append(el("summary", "Reproduce the audit"), el("p", "From the current compiler checkout, set MARS_EXAMPLE_ROOT to the absolute path of a Selûne checkout at the linked source revision."), inputs, pre,
    action("Copy command", "evidenceCopy", command));
  container.append(details);
}

function renderSource(container, dataset, sourceId, staleRows, staleSource) {
  const source = dataset.sources.find(item => item.label === sourceId);
  if (!source) {
    container.append(el("p", "This module records no source statements."));
    return;
  }
  container.append(el("h3", source.label), el("p", source.statement));
  if (source.covered_by.length) {
    const group = actions();
    for (const id of source.covered_by) {
      const row = dataset.nodes.find(node => node.id === id);
      if (!row) continue;
      const audited = row.state === "owed" ? "typed OWED" : row.state;
      const status = staleRows.has(row.id) ? `simulated stale (audited ${audited})` : audited;
      group.append(action(`${row.id} · ${status}`, "evidenceRow", row.id));
    }
    container.append(el("p", count(source.covered_by.length, "covering row")), group);
    if (source.covered_by.some(id => staleRows.has(id))) {
      container.append(el("p", `The simulated edit to ${staleSource} changes the digest pinned by its covering row.`));
    }
    for (const row of dataset.nodes.filter(node => source.covered_by.includes(node.id))) addScopeNote(container, dataset, row);
  } else {
    container.append(el("p", `No covering row in ${dataset.module}. The module records this source without binding it to an obligation.`));
  }
  const details = el("details");
  details.append(el("summary", "Pinned statement digest"), el("code", source.digest));
  const edit = el("a", "Edit a copy of this statement");
  edit.href = "#simulator";
  container.append(details, edit);
}

function renderGaps(container, dataset) {
  if (!dataset.audit) {
    container.append(el("h3", "Release readiness unknown"), el("p", "The matching audit receipt is unavailable. The structural graph cannot establish which rows block release."));
    return;
  }
  const gaps = releaseGaps(dataset);
  container.append(el("h3", count(gaps.length, "release gap")));
  for (const status of new Set(gaps.map(row => row.state))) {
    const rows = gaps.filter(row => row.state === status);
    if (!rows.length) continue;
    if (status === "owed") container.append(el("p", "Typed OWED rows have Lean statements and still need audited proofs."));
    if (status === "open") container.append(el("p", "Open rows still need an implementation refinement."));
    const group = actions();
    for (const row of rows) group.append(action(row.id, "evidenceRow", row.id));
    container.append(group);
    for (const row of rows) addScopeNote(container, dataset, row);
  }
}

export function renderAnswer(container, dataset, mode, sourceId, staleRows, staleSource) {
  if (!container) return;
  const fragment = document.createDocumentFragment();
  if (mode === "source") renderSource(fragment, dataset, sourceId, staleRows, staleSource);
  else if (mode === "gaps") renderGaps(fragment, dataset);
  else renderOverview(fragment, dataset);
  container.replaceChildren(fragment);
}

export function renderRelations(container, dataset, row) {
  if (!container) return;
  container.hidden = !row;
  if (!row) {
    container.replaceChildren();
    return;
  }
  const fragment = document.createDocumentFragment();
  addScopeNote(fragment, dataset, row);
  const edges = dataset.edges.filter(edge => edge.from === row.id || edge.to === row.id);
  if (row.the) {
    const statement = el("details");
    statement.append(el("summary", "Requirement statement"), el("code", row.the));
    if (row.owner) statement.append(el("p", `Owner: ${row.owner}`));
    fragment.append(statement);
  }
  fragment.append(el("h4", "Graph relationships"));
  if (!edges.length) fragment.append(el("p", "This row has no recorded relationships."));
  const list = el("ul");
  list.className = "evidence-links";
  for (const edge of edges) {
    const outgoing = edge.from === row.id;
    const neighbor = outgoing ? edge.to : edge.from;
    const source = dataset.sources.some(item => item.label === neighbor);
    const button = action(neighbor, source ? "evidenceSource" : "evidenceRow", neighbor);
    const direction = outgoing ? "to" : "from";
    button.dataset.edgeKind = edge.kind;
    button.dataset.edgeFrom = edge.from;
    button.dataset.edgeTo = edge.to;
    button.setAttribute("aria-label", `${source ? "Trace source" : "Inspect row"} ${neighbor}. ${edge.kind} edge from ${edge.from} to ${edge.to}.`);
    const item = el("li");
    item.append(el("span", `${edge.kind} ${direction} `), button);
    list.append(item);
  }
  if (edges.length) fragment.append(list);
  container.replaceChildren(fragment);
}
