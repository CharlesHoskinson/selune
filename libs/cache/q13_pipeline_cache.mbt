///|
/// Silverfire Q13 contract-digest cache invalidation (`Q13-42`) and benchmark A/A
/// noise-floor cache binding (`Q13-25`) wired into `hoskinson/agentic_cache`.

///|
/// Report returned when validating sealed Stage 2 contract digests against a
/// candidate's contract digests (`Q13-42`).
#derive(Eq, Debug)
pub(all) struct PipelineCacheInvalidationReport {
  digest_changed : Bool
  return_to_stage2 : Bool
  changed_contracts : Array[String]
  quarantined_obligations : Array[String]
}

///|
/// Q13-42: Compare Stage 2 sealed contract digests against candidate contract
/// digests. Whenever ANY contract digest changes (or a sealed contract is
/// removed/added), quarantine every affected obligation in `EvidenceCache` so
/// stale Stage 4a/4b/6 evidence can NEVER be served after returning to Stage 2.
pub fn invalidate_pipeline_cache_on_contract_digest_change(
  cache : EvidenceCache,
  sealed_contract_digests : Array[(String, String)],
  candidate_contract_digests : Array[(String, String)],
  contract_to_obligations : Map[String, Array[String]],
) -> PipelineCacheInvalidationReport {
  let cand_map : Map[String, String] = Map([])
  for pair in candidate_contract_digests {
    cand_map[pair.0] = pair.1
  }
  let sealed_map : Map[String, String] = Map([])
  for pair in sealed_contract_digests {
    sealed_map[pair.0] = pair.1
  }
  let changed : Array[String] = []
  for pair in sealed_contract_digests {
    let (cid, expected) = pair
    match cand_map.get(cid) {
      Some(actual) => if actual != expected { changed.push(cid) }
      None => changed.push(cid)
    }
  }
  for pair in candidate_contract_digests {
    let (cid, _) = pair
    if !sealed_map.contains(cid) && !changed.contains(cid) {
      changed.push(cid)
    }
  }
  let quarantined : Array[String] = []
  for cid in changed {
    match contract_to_obligations.get(cid) {
      Some(obls) =>
        for obl in obls {
          cache.quarantine(
            obl,
            "Q13-42 contract digest changed for '" +
            cid +
            "': invalidated cache pending return to stage-2",
          )
          if !quarantined.contains(obl) {
            quarantined.push(obl)
          }
        }
      None => ()
    }
  }
  let has_change = !changed.is_empty()
  {
    digest_changed: has_change,
    return_to_stage2: has_change,
    changed_contracts: changed,
    quarantined_obligations: quarantined,
  }
}

///|
/// Q13-25: Verify decoded A/A noise-floor `ReceiptV2` bytes match the current
/// sealed benchmark configuration digest; rejects hardcoded or stale A/A cache entries.
pub fn validate_benchmark_aa_cache_freshness(
  aa_receipt_bytes : Bytes,
  current_config_digest : String,
) -> Result[Int32, String] {
  if aa_receipt_bytes.length() == 0 {
    return Err("Q13-25 missing A/A noise-floor Receipt in cache")
  }
  let r = match @ev.parse_receipt_v2_bytes(aa_receipt_bytes) {
    Ok(v) => v
    Err(e) =>
      return Err("Q13-25 invalid A/A ReceiptV2 bytes: " + @debug.to_string(e))
  }
  if !@ev.is_valid_nonzero_tree_sha(r.tree()) {
    return Err("Q13-25 A/A Receipt has zero or invalid tree OID")
  }
  let mut run_kind = ""
  let mut bound_cfg = ""
  let mut nf_ppm : Int32? = None
  for slot in r.extensions() {
    if slot.key == "x-bench.run-kind" {
      match slot.value {
        @ev.ExtString(s) => run_kind = s
        _ => ()
      }
    } else if slot.key == "x-bench.config-digest" {
      match slot.value {
        @ev.ExtString(s) => bound_cfg = s
        _ => ()
      }
    } else if slot.key == "x-bench.nf-ppm" {
      match slot.value {
        @ev.ExtInt(v) => nf_ppm = Some(v)
        _ => ()
      }
    }
  }
  if run_kind != "aa-noise-floor" {
    return Err("Q13-25 cached Receipt is not an aa-noise-floor measurement")
  }
  if bound_cfg != current_config_digest {
    return Err(
      "Q13-25 stale A/A noise-floor cache entry: config digest mismatch",
    )
  }
  match nf_ppm {
    Some(v) if v >= 0 => Ok(v)
    _ => Err("Q13-25 A/A noise-floor Receipt missing non-negative x-bench.nf-ppm")
  }
}
