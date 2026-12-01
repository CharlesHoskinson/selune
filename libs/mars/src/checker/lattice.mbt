///|
/// Evidence lattice helpers (`B5`, `C7`):
/// - Extracting `x-*.sha256` / `x-*-sha256` pins paired with companion file paths
/// - Normalized path matching between `code_pin` paths and receipt source manifests
/// - Non-upgradable L0-L3 evidence level classification

///|
fn lat_looks_like_file_path(p : String) -> Bool {
  if p == "" ||
    p.contains("#") ||
    p.has_prefix("http://") ||
    p.has_prefix("https://") ||
    p.contains(" ") {
    return false
  }
  p.contains("/") || p.contains(".")
}

///|
/// Strip leading `./` and `../` segments for comparing ledger-relative `code_pin` paths
/// with repo-relative paths recorded inside JSON receipts (`production_sources`,
/// `canonical_source_files`, `target_path`).
pub fn normalize_rel_for_match(p : String) -> String {
  let mut cur = p
  let mut changed = true
  while changed {
    changed = false
    if cur.has_prefix("../") {
      cur = cur[3:].to_owned()
      changed = true
    } else if cur.has_prefix("./") {
      cur = cur[2:].to_owned()
      changed = true
    }
  }
  cur
}

///|
/// Returns true iff a `code_pin` path (possibly `../../../libs/...`) refers to the same
/// source file as a receipt-recorded path (e.g. `libs/...`).
pub fn paths_refer_to_same_file(pin_path : String, receipt_path : String) -> Bool {
  let a = normalize_rel_for_match(pin_path)
  let b = normalize_rel_for_match(receipt_path)
  if a == "" || b == "" {
    return false
  }
  a == b || a.has_suffix("/" + b) || b.has_suffix("/" + a)
}

///|
/// Extract all `x-*.sha256` and `x-*-sha256` fields from `blk` (excluding `x-code-pin.sha256`,
/// which is validated separately as a `code_pin`), paired with their companion file path
/// in the same block (if any).
/// Returns `(field_key, companion_rel_path_or_empty, declared_sha256, span)`.
pub fn extract_x_sha256_pairs(
  blk : @syntax.Block,
) -> Array[(String, String, String, @syntax.Span)] {
  let x_vals : Map[String, String] = Map([])
  let mut file_path = ""
  let mut receipt_path = ""
  let mut trace_path = ""
  for f in blk.fields {
    let args = clean_args(f.raw_args)
    if args.is_empty() {
      continue
    }
    let v0 = strip_delims(args[0])
    if f.key == "file" {
      if file_path == "" {
        file_path = v0
      }
    } else if f.key == "receipt" {
      if receipt_path == "" {
        receipt_path = v0
      }
    } else if f.key == "trace" {
      if trace_path == "" && lat_looks_like_file_path(v0) {
        trace_path = v0
      }
    } else if f.key.has_prefix("x-") &&
      !f.key.has_suffix(".sha256") &&
      !f.key.has_suffix("-sha256") {
      x_vals[f.key] = v0
    }
  }
  let out : Array[(String, String, String, @syntax.Span)] = []
  for f in blk.fields {
    if !f.key.has_prefix("x-") || f.key == "x-code-pin.sha256" {
      continue
    }
    let is_dot_sha = f.key.has_suffix(".sha256")
    let is_dash_sha = f.key.has_suffix("-sha256")
    if !is_dot_sha && !is_dash_sha {
      continue
    }
    let args = clean_args(f.raw_args)
    let sha_val = if args.is_empty() { "" } else { strip_delims(args[0]) }
    let mut companion = ""
    if f.key == "x-input.sha256" {
      match x_vals.get("x-input.file") {
        Some(p) if lat_looks_like_file_path(p) => companion = p
        _ =>
          match x_vals.get("x-input.path") {
            Some(p) if lat_looks_like_file_path(p) => companion = p
            _ => if trace_path != "" { companion = trace_path }
          }
      }
    } else if f.key == "x-receipt.sha256" {
      match x_vals.get("x-receipt.file") {
        Some(p) if lat_looks_like_file_path(p) => companion = p
        _ =>
          match x_vals.get("x-receipt.path") {
            Some(p) if lat_looks_like_file_path(p) => companion = p
            _ =>
              if receipt_path != "" {
                companion = receipt_path
              } else if file_path != "" {
                companion = file_path
              } else if trace_path != "" {
                companion = trace_path
              }
          }
      }
    } else if is_dash_sha {
      let stem = f.key[0:f.key.length() - 7].to_owned()
      let cands = [stem, stem + "-receipt", stem + "-file", stem + "-path"]
      for ck in cands {
        match x_vals.get(ck) {
          Some(p) if lat_looks_like_file_path(p) => {
            companion = p
            break
          }
          _ => ()
        }
      }
    } else if is_dot_sha {
      let ns = f.key[0:f.key.length() - 7].to_owned()
      let cands = [ns + ".file", ns + ".path", ns + ".receipt"]
      for ck in cands {
        match x_vals.get(ck) {
          Some(p) if lat_looks_like_file_path(p) => {
            companion = p
            break
          }
          _ => ()
        }
      }
    }
    out.push((f.key, companion, sha_val, f.span))
  }
  out
}

///|
/// Extract all receipt JSON file paths referenced by an `evidence` block
/// (from `receipt`, `file`, and `x-receipt.*` path fields).
pub fn extract_evidence_receipt_paths(blk : @syntax.Block) -> Array[String] {
  let out : Array[String] = []
  let seen : Map[String, Bool] = Map([])
  fn push_if_new(p : String) -> Unit {
    if p != "" && lat_looks_like_file_path(p) && !seen.contains(p) {
      seen[p] = true
      out.push(p)
    }
  }
  for f in blk.fields {
    let args = clean_args(f.raw_args)
    if args.is_empty() {
      continue
    }
    let v0 = strip_delims(args[0])
    if f.key == "receipt" || f.key == "file" {
      push_if_new(v0)
    } else if f.key.has_prefix("x-receipt.") &&
      !f.key.has_suffix(".sha256") &&
      !f.key.has_suffix("-sha256") &&
      v0.has_suffix(".json") {
      push_if_new(v0)
    }
  }
  out
}

///|
fn is_l2_evidence_kind(ev_kind : String) -> Bool {
  is_impl_proof_lane(ev_kind) ||
  ev_kind == "moon-prove" ||
  ev_kind == "lean4" ||
  ev_kind == "lean" ||
  ev_kind == "x-lean.audit" ||
  ev_kind.has_suffix(".moon-prove") ||
  ev_kind.has_suffix(".proof-receipt") ||
  ev_kind.has_suffix(".lean4") ||
  ev_kind.has_suffix(".lean")
}

///|
fn is_l1_evidence_kind(ev_kind : String) -> Bool {
  ev_kind == "conformance" ||
  ev_kind == "test" ||
  ev_kind == "model-check" ||
  ev_kind == "counterexample" ||
  ev_kind == "simulation" ||
  ev_kind == "differential" ||
  ev_kind == "benchmark" ||
  ev_kind == "measurement" ||
  ev_kind == "ct-receipt" ||
  ev_kind == "dudect" ||
  ev_kind == "c-asan" ||
  ev_kind == "c11-asan-canary" ||
  ev_kind == "adt-compile-fail" ||
  ev_kind == "architecture-diagram" ||
  ev_kind == "runtime-gate" ||
  ev_kind == "dual-host-scaling" ||
  ev_kind.has_suffix(".ct-receipt") ||
  ev_kind.has_suffix(".c11-asan-canary") ||
  ev_kind.has_suffix(".c-asan") ||
  ev_kind.has_suffix(".dudect")
}

///|
/// Compute the non-upgradable evidence lattice level (`L0`, `L1`, `L2`, `L3`) for a row:
/// - `L3`: ONLY kernel-audited `model-proved` / `implementation-proved` rows.
/// - `L2`: SMT / `moon prove` / solver-checked / unaudited formal-proof rows.
/// - `L1`: Empirical test, oracle replay, Quint simulation/model-check, CT/ASan measurement.
/// - `L0`: Unbacked, open, blocked, gap, or `NonUpgradableEvidence` assumptions.
fn compute_row_evidence_level(
  blk_kind : String,
  decl_status : String,
  closure : String,
  proof_kind : String,
  non_upgradable : Bool,
  backed_ev_kinds : Array[String],
  quint_modeled : Bool,
) -> String {
  if closure == "model-proved" || closure == "implementation-proved" {
    return "L3"
  }
  if blk_kind == "assumption" || non_upgradable || decl_status == "blocked" {
    return "L0"
  }
  if is_impl_proof_lane(proof_kind) ||
    proof_kind == "lean" ||
    proof_kind == "veil" {
    return "L2"
  }
  let mut has_l2 = false
  let mut has_l1 = quint_modeled
  for ek in backed_ev_kinds {
    if is_l2_evidence_kind(ek) {
      has_l2 = true
    } else if is_l1_evidence_kind(ek) {
      has_l1 = true
    }
  }
  if has_l2 {
    "L2"
  } else if has_l1 {
    "L1"
  } else {
    "L0"
  }
}

///|
fn lookup_receipt_info(
  ctx : CheckContext,
  prefix : String,
  path : String,
) -> ReceiptEvidenceInfo? {
  if prefix != "" {
    let key = prefix + path
    for ri in ctx.receipt_infos {
      if ri.path == key {
        return Some(ri)
      }
    }
  }
  for ri in ctx.receipt_infos {
    if ri.path == path {
      return Some(ri)
    }
  }
  None
}
