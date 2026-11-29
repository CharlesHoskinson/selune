///|
/// Independent post-retrieval scorer and live-measured observation builder.
///
/// Separation of Concerns:
/// - Retrieval arms accept ONLY `TaskQuery` (zero gold-label visibility) and return `RetrievalResult`.
/// - `score_retrieval` is the ONLY function that reads `BenchmarkTask.ground_truth_*`.
/// - Zero modeled cost, zero modeled acceptance/regression/cache/conflict assumptions.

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
/// Pure baseline storage metadata needed to assemble a `TaskObservation` from a `RetrievalResult`.
#derive(Eq, Debug)
pub(all) struct BaselineNumbers {
  repo_digest : String
  fact_db_bytes : Int
  graph_adapter_db_bytes : Int
  knowledge_bytes : Int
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
/// Combine a blinded `MEASURED_LIVE` `RetrievalResult` with independent post-retrieval scoring
/// into a pure measured `TaskObservation` (zero modeled parameters).
pub fn build_observation_from_retrieval(
  arm : String,
  task : BenchmarkTask,
  repeat_idx : Int,
  base : BaselineNumbers,
  ret : RetrievalResult,
) -> TaskObservation {
  let (precision, recall, missed_deps) = score_retrieval(ret, task)
  let storage_bytes = if arm == "A" || arm == "B" {
    0
  } else if arm == "E" {
    base.fact_db_bytes + base.graph_adapter_db_bytes + base.knowledge_bytes
  } else {
    base.fact_db_bytes + base.graph_adapter_db_bytes
  }
  {
    arm,
    task_id: task.task_id,
    task_kind: task.kind,
    repeat_idx,
    repo_digest: base.repo_digest,
    retrieval_payload_bytes: ret.payload_bytes,
    retrieval_shared_prefix_bytes: ret.shared_prefix_bytes,
    retrieval_wall_ms: round_digits(ret.wall_ms, 4),
    retrieval_cpu_ms: round_digits(ret.cpu_ms, 4),
    storage_bytes,
    retrieval_precision: round_digits(precision, 4),
    retrieval_recall: round_digits(recall, 4),
    missed_dependencies: missed_deps,
    retrieved_items_count: ret.retrieved_items.length(),
    retrieval_estimated_tokens: ret.estimated_tokens,
    shared_prefix_estimated_tokens: ret.estimated_shared_prefix_tokens,
  }
}
