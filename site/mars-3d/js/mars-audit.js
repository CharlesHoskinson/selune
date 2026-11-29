// The MARS status format carries the module name and version, but no module hash.
// These pairs bind the verbatim status output to each worked example at eb405a6.
const snapshots = {
  token_escrow: {
    moduleHash: "f46d2a8bde302e6d4c0d9b12713a15615865b6726df9f7242d07ac16348a4d86",
    receiptHash: "4aaf50176858c31fff4473250dc22562327785829cbab2bd6ce3e9bcb71299b6",
  },
  selune_commit_queue: {
    moduleHash: "c4bae9add3919b087e7f72e31aab0fd35c0b9b35e451ffcabbd377faa549da87",
    receiptHash: "1691f4524e4da6fd913669786371165c95eb3b5830892dbc6ec22179e02419be",
  },
};

export function unauditedDataset(dataset) {
  const nodes = dataset.nodes.map(row => row.kind === "requirement"
    ? { ...row, state: "unknown", detail: "Audit receipt unavailable for this snapshot." }
    : row);
  const summary = { ...dataset.summary, model_proofs: "Unknown", impl_proofs: "Unknown", outstanding: null, outstanding_label: "Unknown" };
  return { ...dataset, nodes, summary, audit: null };
}

function applyReceipt(dataset, receipt) {
  if (receipt.schema_version !== 1 || receipt.module !== dataset.module || receipt.version !== dataset.version ||
      receipt.total_rows !== dataset.nodes.length || receipt.check_ok !== true || receipt.diagnostic_counts?.error !== 0 ||
      typeof receipt.release_ready !== "boolean" || receipt.ok !== receipt.release_ready) {
    throw new Error("Incompatible audit receipt");
  }

  const rows = dataset.nodes.filter(row => row.kind === "requirement");
  const rowIds = new Set(rows.map(row => row.id));
  const states = new Map();
  const closureStates = { unconditional: "discharged", owed: "owed", open: "open", blocked: "blocked", stale_source: "stale-source" };
  for (const [closure, state] of Object.entries(closureStates)) {
    if (!Array.isArray(receipt.closure[closure])) throw new Error("Invalid closure list");
    for (const id of receipt.closure[closure]) {
      if (!rowIds.has(id) || states.has(id)) throw new Error("Inconsistent closure identity");
      states.set(id, state);
    }
  }
  if (states.size !== rows.length || !Array.isArray(receipt.blockers) ||
      new Set(receipt.blockers).size !== receipt.blockers.length ||
      receipt.blockers.some(id => !rowIds.has(id) || states.get(id) === "discharged") ||
      (receipt.release_ready && receipt.blockers.length)) throw new Error("Inconsistent release decision");

  for (const scope of ["model", "implementation"]) {
    const scoped = rows.filter(row => row.scope === scope);
    const counts = receipt.by_scope[scope];
    if (counts.total !== scoped.length || counts.proved !== scoped.filter(row => states.get(row.id) === "discharged").length) {
      throw new Error("Inconsistent audit totals");
    }
  }
  const nodes = dataset.nodes.map(row => states.has(row.id) ? { ...row, state: states.get(row.id) } : row);
  const blockerStates = new Set(receipt.blockers.map(id => states.get(id)));
  let label = `${receipt.blockers.length} release blocker${receipt.blockers.length === 1 ? "" : "s"}`;
  if (blockerStates.size === 1 && blockerStates.has("owed")) label = `${receipt.blockers.length} typed OWED`;
  if (blockerStates.size === 1 && blockerStates.has("open")) label = `${receipt.blockers.length} open refinement${receipt.blockers.length === 1 ? "" : "s"}`;

  return { ...dataset, nodes, audit: receipt, summary: {
    ...dataset.summary,
    model_proofs: receipt.by_scope.model.proved,
    impl_proofs: receipt.by_scope.implementation.proved,
    outstanding: receipt.blockers.length,
    outstanding_label: label,
  } };
}

export async function loadAuditedDataset(dataset) {
  try {
    const pin = snapshots[dataset.key];
    if (pin.moduleHash !== dataset.module_sha256) throw new Error("Unrecognized module snapshot");
    const response = await fetch(new URL(`../data/source/${dataset.key}.audit.json`, import.meta.url));
    if (!response.ok) throw new Error("Missing audit receipt");
    const bytes = await response.arrayBuffer();
    const digest = new Uint8Array(await crypto.subtle.digest("SHA-256", bytes));
    const hash = Array.from(digest, byte => byte.toString(16).padStart(2, "0")).join("");
    if (hash !== pin.receiptHash) throw new Error("Receipt does not match snapshot");
    return applyReceipt(dataset, JSON.parse(new TextDecoder().decode(bytes)));
  } catch {
    return unauditedDataset(dataset);
  }
}
