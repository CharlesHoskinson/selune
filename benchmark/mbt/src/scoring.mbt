///|
/// Independent post-retrieval scorer and sensitivity-model observation builder (Sec 20).
///
/// Separation of Concerns:
/// - Retrieval arms accept ONLY `TaskQuery` (zero gold-label visibility) and return `RetrievalResult`.
/// - `score_retrieval` is the ONLY function that reads `BenchmarkTask.ground_truth_*`.
/// - Prompt-cache reuse assumptions live strictly inside `build_observation_from_retrieval`
///   under the `SENSITIVITY_MODEL` fields, NEVER inside `RetrievalResult` or `MEASURED_LIVE`.

///|
/// Strictly `MEASURED_LIVE` retrieval output (+ byte-derived heuristic token estimate).
#derive(Eq, Debug)
pub(all) struct RetrievalResult {
  retrieved_items : Array[String]
  snippets_by_item : Map[String, String]
  payload_bytes : Int
  shared_prefix_bytes : Int
  estimated_tokens : Int
  estimated_shared_prefix_tokens : Int
  wall_ms : Double
  cpu_ms : Double
  flagged_count : Int
}

///|
/// Pure baseline telemetry numbers needed to assemble a `TaskObservation` from a `RetrievalResult`.
#derive(Eq, Debug)
pub(all) struct BaselineNumbers {
  repo_digest : String
  fact_db_bytes : Int
  fact_index_build_ms : Double
  fact_incremental_update_ms : Double
  knowledge_bytes : Int
  knowledge_build_ms : Double
  shared_prefix_estimated_tokens : Int
  per_package_test_ms : Map[String, Double]
  full_check_ms : Double
  full_test_ms : Double
}

///|
fn ascii_lower(s : String) -> String {
  let buf = StringBuilder()
  for ch in s {
    if ch >= 'A' && ch <= 'Z' {
      buf.write_char((ch.to_int() + 32).unsafe_to_char())
    } else {
      buf.write_char(ch)
    }
  }
  buf.to_string()
}

///|
fn split_once_delim(s : String, delim : String) -> (String, String)? {
  match s.find(delim) {
    Some(idx) => {
      let left = s.clamped_view(start=0, end=idx).to_owned()
      let right = s.clamped_view(start=idx + delim.length()).to_owned()
      Some((left, right))
    }
    None => None
  }
}

///|
/// Score blinded retrieval output against task ground truth -> `(precision, recall, missed_deps)`.
pub fn score_retrieval(
  ret : RetrievalResult,
  task : BenchmarkTask,
) -> (Double, Double, Int) {
  let gt_set : Map[String, Bool] = Map([])
  for r in task.ground_truth_code_refs {
    gt_set[r] = true
  }
  if task.needs_non_code_knowledge {
    for d in task.ground_truth_doc_refs {
      gt_set[d] = true
    }
  }
  let gt_list : Array[String] = []
  for k, _ in gt_set {
    gt_list.push(k)
  }
  gt_list.sort()

  let normalized : Map[String, Bool] = Map([])
  for h in ret.retrieved_items {
    let mut matched_gt = false
    let h_snip = match ret.snippets_by_item.get(h) {
      Some(s) => s
      None => ""
    }
    for gt in gt_list {
      if h == gt {
        normalized[gt] = true
        matched_gt = true
        break
      }
      match (split_once_delim(gt, "::"), split_once_delim(h, "::")) {
        (Some((gt_file, gt_sym)), Some((h_file, h_sym))) =>
          if gt_file == h_file &&
            (
              gt_sym == h_sym ||
              ascii_lower(h_sym).contains(ascii_lower(gt_sym)) ||
              (h_file.has_suffix("_test.mbt") && h_snip.contains(gt_sym))
            ) {
            normalized[gt] = true
            matched_gt = true
            break
          }
        _ => ()
      }
    }
    if !matched_gt {
      normalized[h] = true
    }
  }

  if gt_set.length() == 0 {
    let p = if normalized.length() == 0 { 1.0 } else { 0.0 }
    return (p, 1.0, 0)
  }
  if normalized.length() == 0 {
    return (0.0, 0.0, gt_set.length())
  }
  let mut tp = 0
  for k, _ in gt_set {
    if normalized.contains(k) {
      tp = tp + 1
    }
  }
  let prec = tp.to_double() / normalized.length().to_double()
  let rec = tp.to_double() / gt_set.length().to_double()
  (prec, rec, gt_set.length() - tp)
}

///|
/// Capability flags for a given `(arm, ablation)` mode.
#derive(Eq, Debug)
pub(all) struct ArmCapabilities {
  has_compiler_facts : Bool
  has_interface_body_digests : Bool
  has_context_packs : Bool
  has_knowledge_layer : Bool
  has_evidence_cache : Bool
  has_replay : Bool
  has_integrity_gates : Bool
}

///|
pub fn resolve_arm_capabilities(
  arm : String,
  ablation : String?,
) -> ArmCapabilities {
  let mut has_compiler_facts = arm == "C" || arm == "D" || arm == "E" || arm == "G"
  let mut has_interface_body_digests = arm == "C" || arm == "D" || arm == "E" || arm == "G"
  let mut has_context_packs = arm == "D" || arm == "E" || arm == "G"
  let mut has_knowledge_layer = arm == "E"
  let mut has_evidence_cache = arm == "G"
  let mut has_replay = arm == "G"
  let has_integrity_gates = arm == "G"

  match ablation {
    Some("no_compiler_facts") => has_compiler_facts = false
    Some("no_interface_body_digests") => has_interface_body_digests = false
    Some("no_evidence_cache") => has_evidence_cache = false
    Some("no_replay") => has_replay = false
    Some("no_context_packs") => has_context_packs = false
    Some("no_knowledge_layer") => has_knowledge_layer = false
    _ => ()
  }
  {
    has_compiler_facts,
    has_interface_body_digests,
    has_context_packs,
    has_knowledge_layer,
    has_evidence_cache,
    has_replay,
    has_integrity_gates,
  }
}

///|
/// Combine a blinded `MEASURED_LIVE` `RetrievalResult` with independent post-retrieval scoring
/// and the `SENSITIVITY_MODEL` execution/cost projection into a `TaskObservation`.
pub fn build_observation_from_retrieval(
  arm : String,
  workload : String,
  task : BenchmarkTask,
  seed : Int,
  base : BaselineNumbers,
  ret : RetrievalResult,
  ablation? : String? = None,
) -> TaskObservation {
  let rng = DetRng::new(
    stable_seed([
      "trial",
      base.repo_digest,
      workload,
      task.task_id,
      seed.to_string(),
    ]),
  )
  let u_conflict = rng.next_double()
  let u_edge = rng.next_double()
  let caps = resolve_arm_capabilities(arm, ablation)

  // Independent post-retrieval scoring (MEASURED_LIVE)
  let (precision, recall, missed_deps) = score_retrieval(ret, task)

  // Index amortization & storage (MEASURED_LIVE sizes/timings)
  let (index_amortized_ms, storage_bytes) = if arm == "A" ||
    arm == "B" ||
    !caps.has_compiler_facts {
    (0.0, 0)
  } else if caps.has_knowledge_layer {
    let sb = base.fact_db_bytes + base.knowledge_bytes
    let ims = if workload == "cold_repo" {
      base.fact_index_build_ms + base.knowledge_build_ms
    } else if workload == "warm_repeated" {
      (base.fact_index_build_ms + base.knowledge_build_ms) / 20.0
    } else {
      base.fact_incremental_update_ms + base.knowledge_build_ms / 4.0
    }
    (ims, sb)
  } else {
    let sb = base.fact_db_bytes
    let ims = if workload == "cold_repo" {
      base.fact_index_build_ms
    } else if workload == "warm_repeated" {
      base.fact_index_build_ms / 20.0
    } else {
      base.fact_incremental_update_ms
    }
    (ims, sb)
  }

  // --- SENSITIVITY_MODEL layer (strictly separated from MEASURED_LIVE) ---
  let (assumed_cached_prefix_tokens, assumed_uncached_input_tokens) = if caps.has_context_packs &&
    workload != "cold_repo" {
    match ablation {
      Some("no_compiler_facts") =>
        (base.shared_prefix_estimated_tokens, ret.estimated_tokens)
      _ => {
        let cached = ret.estimated_shared_prefix_tokens
        let uncached = if ret.estimated_tokens - cached > 0 {
          ret.estimated_tokens - cached
        } else {
          0
        }
        (cached, uncached)
      }
    }
  } else {
    (0, ret.estimated_tokens)
  }

  let all_pkgs : Array[String] = []
  for p in task.affected_packages {
    all_pkgs.push(p)
  }
  for p in task.unaffected_packages {
    all_pkgs.push(p)
  }
  let cache_lookups = if caps.has_evidence_cache { all_pkgs.length() } else { 0 }
  let mut cache_hits = 0
  let mut val_wall_ms = 0.0
  let mut val_cpu_ms = 0.0

  if caps.has_evidence_cache && workload != "cold_repo" {
    let miss_pkgs : Array[String] = []
    if caps.has_interface_body_digests {
      cache_hits = task.unaffected_packages.length()
      for p in task.affected_packages {
        miss_pkgs.push(p)
      }
    } else {
      let raw_hits = task.unaffected_packages.length() - 2
      cache_hits = if raw_hits > 0 { raw_hits } else { 0 }
      for i = cache_hits; i < all_pkgs.length(); i = i + 1 {
        miss_pkgs.push(all_pkgs[i])
      }
    }
    let mut miss_sum = 0.0
    for p in miss_pkgs {
      let pms = match base.per_package_test_ms.get(p) {
        Some(v) => v
        None => 40.0
      }
      miss_sum = miss_sum + pms
    }
    val_wall_ms = miss_sum + cache_hits.to_double() * 0.4
    val_cpu_ms = val_wall_ms * 0.85
  } else {
    val_wall_ms = base.full_check_ms + base.full_test_ms
    val_cpu_ms = val_wall_ms * 0.90
  }

  let mut raw_merge_conflict = false
  let mut replayed_cleanly = false
  let mut retries = 0

  if workload == "high_source_churn" && task.triggers_concurrent_conflict {
    if u_conflict < 0.65 {
      if caps.has_replay {
        replayed_cleanly = true
        let mut aff_sum = 0.0
        for p in task.affected_packages {
          let pms = match base.per_package_test_ms.get(p) {
            Some(v) => v
            None => 40.0
          }
          aff_sum = aff_sum + pms
        }
        val_wall_ms = val_wall_ms + 3.5 + aff_sum * 0.5
      } else {
        raw_merge_conflict = true
        retries = retries + 1
      }
    }
  }

  if missed_deps > 0 {
    retries = retries + 1
  }

  let pack_gen_tokens = 0
  let base_output_tokens = (520.0 * task.edit_complexity).to_int()
  let retry_tokens = retries *
    (
      (assumed_uncached_input_tokens.to_double() * 0.75).to_int() +
      (base_output_tokens.to_double() * 0.85).to_int()
    )
  if retries > 0 {
    let mult = 1.0 + 0.85 * retries.to_double()
    val_wall_ms = val_wall_ms * mult
    val_cpu_ms = val_cpu_ms * mult
  }

  let mut accepted = true
  let mut hidden_passed = true
  let mut regressions = 0
  if recall < 0.70 && u_edge < 0.45 {
    hidden_passed = false
    regressions = 1
  } else if raw_merge_conflict && !caps.has_compiler_facts && u_edge < 0.35 {
    accepted = false
    hidden_passed = false
  }

  let mut base_review = 0.35 * task.edit_complexity
  if task.touches_protected_obligation {
    base_review = base_review +
      (if caps.has_integrity_gates { 0.45 } else { 1.20 })
  }
  if raw_merge_conflict {
    base_review = base_review + 0.75
  }
  if arm == "A" {
    base_review = base_review + 0.35
  } else if arm == "B" {
    base_review = base_review + 0.15
  } else if arm == "G" {
    base_review = base_review * 0.65
  }

  let arm_label = match ablation {
    Some(a) => arm + ":" + a
    None => arm
  }

  {
    arm: arm_label,
    workload,
    task_id: task.task_id,
    task_kind: task.kind,
    seed,
    repo_digest: base.repo_digest,
    retrieval_payload_bytes: ret.payload_bytes,
    retrieval_shared_prefix_bytes: ret.shared_prefix_bytes,
    retrieval_wall_ms: round_digits(ret.wall_ms, 4),
    retrieval_cpu_ms: round_digits(ret.cpu_ms, 4),
    index_amortized_ms: round_digits(index_amortized_ms, 4),
    storage_bytes,
    retrieval_precision: round_digits(precision, 4),
    retrieval_recall: round_digits(recall, 4),
    missed_dependencies: missed_deps,
    retrieved_items_count: ret.retrieved_items.length(),
    retrieval_estimated_tokens: ret.estimated_tokens,
    shared_prefix_estimated_tokens: ret.estimated_shared_prefix_tokens,
    modeled_assumed_uncached_input_tokens: assumed_uncached_input_tokens,
    modeled_assumed_cached_prefix_tokens: assumed_cached_prefix_tokens,
    output_and_retry_tokens: base_output_tokens + retry_tokens,
    pack_gen_tokens,
    validation_wall_ms: round_digits(val_wall_ms, 4),
    validation_cpu_ms: round_digits(val_cpu_ms, 4),
    human_review_minutes: round_digits(base_review, 3),
    retries,
    accepted,
    hidden_tests_passed: hidden_passed,
    regressions,
    cache_hits,
    cache_lookups,
    replayed_cleanly,
    raw_merge_conflict,
  }
}
