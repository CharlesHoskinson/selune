///|
/// Deterministic statistical engine for the paired A-E retrieval and Prepared-Plan Live CLI Landing Arm (B3).
///
/// Guarantees:
/// - 100% live-measured metrics (zero modeled cost, zero sensitivity assumptions):
///   - `MEASURED_LIVE`: exact serialized UTF-8 bytes, live host wall/CPU timings,
///     retrieval precision/recall/F1, missed dependencies, and B3 prepared-plan CLI landing outcomes.
///   - `ESTIMATED_FROM_BYTES`: mechanical byte-to-token conversions (`3.7 B/tok` for
///     retrieval payloads; `(bytes + 3) / 4` for B3 context packs) with zero cache discounts.
/// - Strict pair integrity: rejects duplicate keys or mismatched strata across arms.
/// - Task-clustered paired bootstrap 95% CIs using process-independent SHA-256 PRNG seeds.

///|
pub let bytes_per_token_heuristic : Double = 3.7

///|
pub suberror StatsError {
  DuplicateObservationKey(String)
  MismatchedPairedKeys(String)
  EmptyObservationSet
}

///|
/// Provenance registry for every emitted benchmark metric (MEASURED_LIVE & ESTIMATED_FROM_BYTES only).
pub fn metric_provenance() -> Array[(String, String)] {
  [
    ("baseline_moon_check_ms", "MEASURED_LIVE"),
    ("baseline_moon_test_ms", "MEASURED_LIVE"),
    ("baseline_per_package_test_ms", "MEASURED_LIVE"),
    ("fact_index_build_ms", "MEASURED_LIVE"),
    ("fact_incremental_update_ms", "MEASURED_LIVE"),
    ("fact_db_bytes", "MEASURED_LIVE"),
    ("sqlite_graph_adapter_build_ms", "MEASURED_LIVE"),
    ("sqlite_graph_adapter_bytes", "MEASURED_LIVE"),
    ("sqlite_graph_adapter_cte_query", "MEASURED_LIVE"),
    ("knowledge_graphify_build_ms", "MEASURED_LIVE"),
    ("knowledge_graphify_bytes", "MEASURED_LIVE"),
    ("shared_prefix_bytes", "MEASURED_LIVE"),
    ("retrieval_wall_ms", "MEASURED_LIVE"),
    ("retrieval_cpu_ms", "MEASURED_LIVE"),
    ("retrieval_payload_bytes", "MEASURED_LIVE"),
    ("retrieval_shared_prefix_bytes", "MEASURED_LIVE"),
    ("retrieval_precision", "MEASURED_LIVE"),
    ("retrieval_recall", "MEASURED_LIVE"),
    ("retrieval_f1", "MEASURED_LIVE"),
    ("missed_dependencies", "MEASURED_LIVE"),
    ("retrieval_estimated_tokens", "ESTIMATED_FROM_BYTES"),
    ("shared_prefix_estimated_tokens", "ESTIMATED_FROM_BYTES"),
    ("live_landing_attempted_tasks", "MEASURED_LIVE"),
    ("live_landing_landed_tasks", "MEASURED_LIVE"),
    ("live_landing_land_rate", "MEASURED_LIVE"),
    ("live_landing_negative_control_rejected", "MEASURED_LIVE"),
    ("live_landing_context_bytes", "MEASURED_LIVE"),
    ("live_landing_estimated_tokens", "ESTIMATED_FROM_BYTES"),
    ("live_landing_stage_wall_ms", "MEASURED_LIVE"),
  ]
}

///|
pub fn metric_provenance_map() -> Map[String, String] {
  let m : Map[String, String] = Map([])
  for pair in metric_provenance() {
    m[pair.0] = pair.1
  }
  m
}

///|
pub fn sha256_utf8_hex(input : String) -> String {
  let bytes = @utf8.encode(input)
  @crypto.bytes_to_hex_string(@crypto.sha256(bytes))
}

///|
pub fn sha256_bytes_hex(bytes : Bytes) -> String {
  @crypto.bytes_to_hex_string(@crypto.sha256(bytes))
}

///|
pub fn hmac_sha256_utf8_hex(key : Bytes, msg : String) -> String {
  let msg_bytes = @utf8.encode(msg)
  @crypto.bytes_to_hex_string(@crypto.hmac(@crypto.SHA256::new(), key[:], msg_bytes[:]))
}

///|
pub fn hmac_sha256_bytes(key : Bytes, msg : Bytes) -> Bytes {
  let raw = @crypto.hmac(@crypto.SHA256::new(), key[:], msg[:])
  Bytes::from_array(raw)
}

///|
/// Process-independent deterministic 64-bit seed derived via SHA-256 (big-endian first 8 bytes).
pub fn stable_seed(parts : Array[String]) -> UInt64 {
  let joined = parts.join("|")
  let digest = @crypto.sha256(@utf8.encode(joined))
  let mut acc : UInt64 = 0UL
  for i = 0; i < 8; i = i + 1 {
    acc = (acc << 8) | digest[i].to_uint64()
  }
  acc
}

///|
/// Deterministic SplitMix64 PRNG seeded strictly from `stable_seed`.
pub struct DetRng {
  mut state : UInt64
}

///|
pub fn DetRng::new(seed : UInt64) -> DetRng {
  { state: seed }
}

///|
pub fn DetRng::next_u64(self : DetRng) -> UInt64 {
  self.state = self.state + 0x9e3779b97f4a7c15UL
  let mut z = self.state
  z = (z ^ (z >> 30)) * 0xbf58476d1ce4e5b9UL
  z = (z ^ (z >> 27)) * 0x94d049bb133111ebUL
  z ^ (z >> 31)
}

///|
/// Uniform integer in `[0, bound)`.
pub fn DetRng::next_int(self : DetRng, bound : Int) -> Int {
  if bound <= 1 {
    return 0
  }
  (self.next_u64() % bound.to_uint64()).to_int()
}

///|
/// Uniform Double in `[0.0, 1.0)` using top 53 bits.
pub fn DetRng::next_double(self : DetRng) -> Double {
  let bits = self.next_u64() >> 11
  bits.to_double() / 9007199254740992.0
}

///|
/// Round `x` to `places` decimal digits (e.g. `round_digits(1.23456, 2) == 1.23`).
pub fn round_digits(x : Double, places : Int) -> Double {
  if x.is_nan() || x.is_inf() {
    return x
  }
  let mut scale = 1.0
  for i = 0; i < places; i = i + 1 {
    scale = scale * 10.0
  }
  let r = (x * scale).round() / scale
  if r == 0.0 {
    0.0
  } else {
    r
  }
}

///|
pub fn round_to_int(x : Double) -> Int {
  x.round().to_int()
}

///|
pub fn estimate_tokens_from_bytes(byte_count : Int) -> Int {
  if byte_count <= 0 {
    return 0
  }
  let est = round_to_int(byte_count.to_double() / bytes_per_token_heuristic)
  if est < 1 {
    1
  } else {
    est
  }
}

///|
/// Ceiling-by-4 byte-to-token estimate `(bytes + 3) / 4` used in the B3 live-landing arm.
pub fn estimate_tokens_from_bytes_ceil4(byte_count : Int) -> Int {
  if byte_count <= 0 {
    return 0
  }
  (byte_count + 3) / 4
}

///|
pub fn estimate_tokens_str(text : String) -> Int {
  let b = @utf8.encode(text).length()
  estimate_tokens_from_bytes(b)
}

///|
pub fn format_fixed(x : Double, decimals : Int) -> String {
  if x.is_nan() {
    return "NaN"
  }
  if x.is_inf() {
    return if x < 0.0 { "-Inf" } else { "Inf" }
  }
  let neg = x < 0.0
  let ax = if neg { -x } else { x }
  let mut scale = 1.0
  for i = 0; i < decimals; i = i + 1 {
    scale = scale * 10.0
  }
  let scaled = (ax * scale).round().to_int64()
  let scale_i = scale.to_int64()
  let int_part = scaled / scale_i
  let frac_part = scaled % scale_i
  let prefix = if neg && scaled != 0L { "-" } else { "" }
  if decimals <= 0 {
    return prefix + int_part.to_string()
  }
  let frac_str = frac_part.to_string()
  let pad = StringBuilder()
  for i = frac_str.length(); i < decimals; i = i + 1 {
    pad.write_char('0')
  }
  prefix + int_part.to_string() + "." + pad.to_string() + frac_str
}

///|
/// Single paired `(arm, task_id, repeat_idx)` live retrieval observation.
/// Contains ONLY `MEASURED_LIVE` and `ESTIMATED_FROM_BYTES` fields.
#derive(Eq, Debug)
pub(all) struct TaskObservation {
  arm : String
  task_id : String
  task_kind : String
  repeat_idx : Int
  repo_digest : String
  // --- MEASURED_LIVE fields ---
  retrieval_payload_bytes : Int
  retrieval_shared_prefix_bytes : Int
  retrieval_wall_ms : Double
  retrieval_cpu_ms : Double
  storage_bytes : Int
  retrieval_precision : Double
  retrieval_recall : Double
  missed_dependencies : Int
  retrieved_items_count : Int
  // --- ESTIMATED_FROM_BYTES fields ---
  retrieval_estimated_tokens : Int
  shared_prefix_estimated_tokens : Int
}

///|
pub fn TaskObservation::retrieval_f1(self : TaskObservation) -> Double {
  let p = self.retrieval_precision
  let r = self.retrieval_recall
  if p + r > 0.0 {
    2.0 * p * r / (p + r)
  } else {
    0.0
  }
}

///|
#derive(Eq, Debug)
pub(all) struct BootstrapCI {
  mean : Double?
  median : Double?
  ci_low : Double?
  ci_high : Double?
  std : Double?
  n_clusters : Int
  n_observations : Int
  resamples : Int
  undefined_resamples : Int
  alpha : Double
  clustered_by : String
}

///|
/// Linear-interpolated quantile on a pre-sorted array of finite values.
pub fn percentile(sorted_vals : Array[Double], q : Double) -> Double {
  let n = sorted_vals.length()
  if n == 0 {
    return 0.0
  }
  if n == 1 {
    return sorted_vals[0]
  }
  let clamped_q = if q < 0.0 {
    0.0
  } else if q > 1.0 {
    1.0
  } else {
    q
  }
  let pos = clamped_q * (n - 1).to_double()
  let lo = pos.floor().to_int()
  let hi = pos.ceil().to_int()
  if lo == hi {
    return sorted_vals[lo]
  }
  let frac = pos - lo.to_double()
  sorted_vals[lo] * (1.0 - frac) + sorted_vals[hi] * frac
}

///|
fn pair_key(o : TaskObservation) -> String {
  o.task_id + "\u{001f}" + o.repeat_idx.to_string()
}

///|
/// Strictly match `(task_id, repeat_idx)` pairs; reject duplicates or missing pairs.
pub fn index_pairs_strict(
  obs_with : Array[TaskObservation],
  obs_without : Array[TaskObservation],
) -> Array[(TaskObservation, TaskObservation)] raise StatsError {
  let map_with : Map[String, TaskObservation] = Map([])
  for o in obs_with {
    let k = pair_key(o)
    if map_with.contains(k) {
      raise DuplicateObservationKey("arm_with:" + k)
    }
    map_with[k] = o
  }
  let map_without : Map[String, TaskObservation] = Map([])
  for o in obs_without {
    let k = pair_key(o)
    if map_without.contains(k) {
      raise DuplicateObservationKey("arm_without:" + k)
    }
    map_without[k] = o
  }
  if map_with.length() == 0 && map_without.length() == 0 {
    raise EmptyObservationSet
  }
  let keys : Array[String] = []
  for k, _ in map_with {
    if !map_without.contains(k) {
      raise MismatchedPairedKeys("only_with:" + k)
    }
    keys.push(k)
  }
  for k, _ in map_without {
    if !map_with.contains(k) {
      raise MismatchedPairedKeys("only_without:" + k)
    }
  }
  keys.sort()
  let pairs : Array[(TaskObservation, TaskObservation)] = []
  for k in keys {
    match (map_with.get(k), map_without.get(k)) {
      (Some(w), Some(wo)) => pairs.push((w, wo))
      _ => raise MismatchedPairedKeys(k)
    }
  }
  pairs
}

///|
pub fn bootstrap_mean_ci(
  values : Array[Double],
  n_boot? : Int = 2000,
  alpha? : Double = 0.05,
  seed? : Int = 20261128,
) -> BootstrapCI {
  let n = values.length()
  if n == 0 {
    return {
      mean: None,
      median: None,
      ci_low: None,
      ci_high: None,
      std: None,
      n_clusters: 0,
      n_observations: 0,
      resamples: n_boot,
      undefined_resamples: n_boot,
      alpha,
      clustered_by: "observation",
    }
  }
  let mut sum = 0.0
  for v in values {
    sum = sum + v
  }
  let mean_val = sum / n.to_double()
  let mut sq = 0.0
  for v in values {
    let d = v - mean_val
    sq = sq + d * d
  }
  let denom = if n > 1 { (n - 1).to_double() } else { 1.0 }
  let std_val = (sq / denom).sqrt()
  if n == 1 {
    return {
      mean: Some(mean_val),
      median: Some(mean_val),
      ci_low: Some(mean_val),
      ci_high: Some(mean_val),
      std: Some(0.0),
      n_clusters: 1,
      n_observations: 1,
      resamples: n_boot,
      undefined_resamples: 0,
      alpha,
      clustered_by: "observation",
    }
  }
  let rng = DetRng::new(
    stable_seed(["mean_ci", seed.to_string(), n.to_string()]),
  )
  let boot_means : Array[Double] = Array(capacity=n_boot)
  for _b = 0; _b < n_boot; _b = _b + 1 {
    let mut acc = 0.0
    for _i = 0; _i < n; _i = _i + 1 {
      acc = acc + values[rng.next_int(n)]
    }
    boot_means.push(acc / n.to_double())
  }
  boot_means.sort()
  {
    mean: Some(mean_val),
    median: Some(percentile(boot_means, 0.5)),
    ci_low: Some(percentile(boot_means, alpha / 2.0)),
    ci_high: Some(percentile(boot_means, 1.0 - alpha / 2.0)),
    std: Some(std_val),
    n_clusters: n,
    n_observations: n,
    resamples: n_boot,
    undefined_resamples: 0,
    alpha,
    clustered_by: "observation",
  }
}

///|
/// Task-clustered paired bootstrap CI over strictly matched `(task_id, repeat_idx)` pairs.
pub fn clustered_paired_metric_bootstrap(
  obs_with : Array[TaskObservation],
  obs_without : Array[TaskObservation],
  metric_fn : (Array[TaskObservation]) -> Double?,
  n_boot? : Int = 2000,
  alpha? : Double = 0.05,
  seed? : Int = 20261128,
) -> (Double?, Double?, BootstrapCI) raise StatsError {
  let pairs = index_pairs_strict(obs_with, obs_without)
  let by_task : Map[String, Array[(TaskObservation, TaskObservation)]] = Map([])
  for pair in pairs {
    let tid = pair.0.task_id
    match by_task.get(tid) {
      Some(arr) => arr.push(pair)
      None => by_task[tid] = [pair]
    }
  }
  let task_ids : Array[String] = []
  for k, _ in by_task {
    task_ids.push(k)
  }
  task_ids.sort()
  let n_clusters = task_ids.length()

  let all_w : Array[TaskObservation] = []
  let all_wo : Array[TaskObservation] = []
  for pair in pairs {
    all_w.push(pair.0)
    all_wo.push(pair.1)
  }
  let val_w = metric_fn(all_w)
  let val_wo = metric_fn(all_wo)
  let obs_delta : Double? = match (val_w, val_wo) {
    (Some(vw), Some(vwo)) =>
      if vw.is_inf() || vw.is_nan() || vwo.is_inf() || vwo.is_nan() {
        None
      } else {
        Some(vw - vwo)
      }
    _ => None
  }

  let rng = DetRng::new(
    stable_seed([
      "clustered_boot",
      seed.to_string(),
      n_clusters.to_string(),
      pairs.length().to_string(),
    ]),
  )
  let finite_deltas : Array[Double] = []
  let mut undef = 0
  for _b = 0; _b < n_boot; _b = _b + 1 {
    let sw : Array[TaskObservation] = []
    let swo : Array[TaskObservation] = []
    for _c = 0; _c < n_clusters; _c = _c + 1 {
      let tid = task_ids[rng.next_int(n_clusters)]
      match by_task.get(tid) {
        Some(bucket) =>
          for pair in bucket {
            sw.push(pair.0)
            swo.push(pair.1)
          }
        None => ()
      }
    }
    match (metric_fn(sw), metric_fn(swo)) {
      (Some(vw), Some(vwo)) =>
        if vw.is_inf() || vw.is_nan() || vwo.is_inf() || vwo.is_nan() {
          undef = undef + 1
        } else {
          finite_deltas.push(vw - vwo)
        }
      _ => undef = undef + 1
    }
  }

  let ci : BootstrapCI = if undef > 0 || finite_deltas.length() == 0 {
    {
      mean: obs_delta,
      median: None,
      ci_low: None,
      ci_high: None,
      std: None,
      n_clusters,
      n_observations: pairs.length(),
      resamples: n_boot,
      undefined_resamples: undef,
      alpha,
      clustered_by: "task_id",
    }
  } else {
    finite_deltas.sort()
    let m = finite_deltas.length()
    let mut sum_d = 0.0
    for d in finite_deltas {
      sum_d = sum_d + d
    }
    let m_boot = sum_d / m.to_double()
    let mut sq = 0.0
    for d in finite_deltas {
      let diff = d - m_boot
      sq = sq + diff * diff
    }
    let denom = if m > 1 { (m - 1).to_double() } else { 1.0 }
    {
      mean: obs_delta,
      median: Some(percentile(finite_deltas, 0.5)),
      ci_low: Some(percentile(finite_deltas, alpha / 2.0)),
      ci_high: Some(percentile(finite_deltas, 1.0 - alpha / 2.0)),
      std: Some((sq / denom).sqrt()),
      n_clusters,
      n_observations: pairs.length(),
      resamples: n_boot,
      undefined_resamples: 0,
      alpha,
      clustered_by: "task_id",
    }
  }
  (val_w, val_wo, ci)
}

///|
#derive(Eq, Debug)
pub(all) struct MeasuredRetrievalContrast {
  contrast_name : String
  arm_with : String
  arm_without : String
  provenance : String
  payload_bytes_with : Double
  payload_bytes_without : Double
  delta_payload_bytes : Double
  delta_payload_bytes_ci95_low : Double?
  delta_payload_bytes_ci95_high : Double?
  estimated_tokens_provenance : String
  estimated_tokens_with : Double
  estimated_tokens_without : Double
  delta_estimated_tokens : Double
  delta_estimated_tokens_ci95_low : Double?
  delta_estimated_tokens_ci95_high : Double?
  wall_ms_with : Double
  wall_ms_without : Double
  delta_wall_ms : Double
  delta_wall_ms_ci95_low : Double?
  delta_wall_ms_ci95_high : Double?
  recall_with : Double
  recall_without : Double
  delta_recall : Double
  delta_recall_ci95_low : Double?
  delta_recall_ci95_high : Double?
  precision_with : Double
  precision_without : Double
  delta_precision : Double
  delta_precision_ci95_low : Double?
  delta_precision_ci95_high : Double?
  missed_deps_with : Double
  missed_deps_without : Double
  delta_missed_deps : Double
  delta_missed_deps_ci95_low : Double?
  delta_missed_deps_ci95_high : Double?
}

///|
fn opt_round(v : Double?, places : Int) -> Double? {
  match v {
    Some(x) => Some(round_digits(x, places))
    None => None
  }
}

///|
fn opt_or_zero(v : Double?) -> Double {
  match v {
    Some(x) => x
    None => 0.0
  }
}

///|
/// Compare arms strictly on `MEASURED_LIVE` retrieval metrics (+ `ESTIMATED_FROM_BYTES` tokens).
pub fn compare_measured_retrieval(
  contrast_name : String,
  arm_with_label : String,
  arm_without_label : String,
  obs_with : Array[TaskObservation],
  obs_without : Array[TaskObservation],
  n_boot? : Int = 2000,
  seed? : Int = 20261128,
) -> MeasuredRetrievalContrast raise StatsError {
  let (bw, bwo, ci_bytes) = clustered_paired_metric_bootstrap(
    obs_with,
    obs_without,
    fn(xs) {
      let mut s = 0.0
      for o in xs {
        s = s + o.retrieval_payload_bytes.to_double()
      }
      Some(s / xs.length().to_double())
    },
    n_boot=n_boot,
    seed=seed,
  )
  let (tw, two, ci_tok) = clustered_paired_metric_bootstrap(
    obs_with,
    obs_without,
    fn(xs) {
      let mut s = 0.0
      for o in xs {
        s = s + o.retrieval_estimated_tokens.to_double()
      }
      Some(s / xs.length().to_double())
    },
    n_boot=n_boot,
    seed=seed + 1,
  )
  let (ww, wwo, ci_wall) = clustered_paired_metric_bootstrap(
    obs_with,
    obs_without,
    fn(xs) {
      let mut s = 0.0
      for o in xs {
        s = s + o.retrieval_wall_ms
      }
      Some(s / xs.length().to_double())
    },
    n_boot=n_boot,
    seed=seed + 2,
  )
  let (rw, rwo, ci_rec) = clustered_paired_metric_bootstrap(
    obs_with,
    obs_without,
    fn(xs) {
      let mut s = 0.0
      for o in xs {
        s = s + o.retrieval_recall
      }
      Some(s / xs.length().to_double())
    },
    n_boot=n_boot,
    seed=seed + 3,
  )
  let (pw, pwo, ci_prec) = clustered_paired_metric_bootstrap(
    obs_with,
    obs_without,
    fn(xs) {
      let mut s = 0.0
      for o in xs {
        s = s + o.retrieval_precision
      }
      Some(s / xs.length().to_double())
    },
    n_boot=n_boot,
    seed=seed + 4,
  )
  let (mw, mwo, ci_missed) = clustered_paired_metric_bootstrap(
    obs_with,
    obs_without,
    fn(xs) {
      let mut s = 0.0
      for o in xs {
        s = s + o.missed_dependencies.to_double()
      }
      Some(s / xs.length().to_double())
    },
    n_boot=n_boot,
    seed=seed + 5,
  )
  {
    contrast_name,
    arm_with: arm_with_label,
    arm_without: arm_without_label,
    provenance: "MEASURED_LIVE",
    payload_bytes_with: round_digits(opt_or_zero(bw), 1),
    payload_bytes_without: round_digits(opt_or_zero(bwo), 1),
    delta_payload_bytes: round_digits(opt_or_zero(ci_bytes.mean), 1),
    delta_payload_bytes_ci95_low: opt_round(ci_bytes.ci_low, 1),
    delta_payload_bytes_ci95_high: opt_round(ci_bytes.ci_high, 1),
    estimated_tokens_provenance: "ESTIMATED_FROM_BYTES",
    estimated_tokens_with: round_digits(opt_or_zero(tw), 1),
    estimated_tokens_without: round_digits(opt_or_zero(two), 1),
    delta_estimated_tokens: round_digits(opt_or_zero(ci_tok.mean), 1),
    delta_estimated_tokens_ci95_low: opt_round(ci_tok.ci_low, 1),
    delta_estimated_tokens_ci95_high: opt_round(ci_tok.ci_high, 1),
    wall_ms_with: round_digits(opt_or_zero(ww), 3),
    wall_ms_without: round_digits(opt_or_zero(wwo), 3),
    delta_wall_ms: round_digits(opt_or_zero(ci_wall.mean), 3),
    delta_wall_ms_ci95_low: opt_round(ci_wall.ci_low, 3),
    delta_wall_ms_ci95_high: opt_round(ci_wall.ci_high, 3),
    recall_with: round_digits(opt_or_zero(rw), 4),
    recall_without: round_digits(opt_or_zero(rwo), 4),
    delta_recall: round_digits(opt_or_zero(ci_rec.mean), 4),
    delta_recall_ci95_low: opt_round(ci_rec.ci_low, 4),
    delta_recall_ci95_high: opt_round(ci_rec.ci_high, 4),
    precision_with: round_digits(opt_or_zero(pw), 4),
    precision_without: round_digits(opt_or_zero(pwo), 4),
    delta_precision: round_digits(opt_or_zero(ci_prec.mean), 4),
    delta_precision_ci95_low: opt_round(ci_prec.ci_low, 4),
    delta_precision_ci95_high: opt_round(ci_prec.ci_high, 4),
    missed_deps_with: round_digits(opt_or_zero(mw), 3),
    missed_deps_without: round_digits(opt_or_zero(mwo), 3),
    delta_missed_deps: round_digits(opt_or_zero(ci_missed.mean), 3),
    delta_missed_deps_ci95_low: opt_round(ci_missed.ci_low, 3),
    delta_missed_deps_ci95_high: opt_round(ci_missed.ci_high, 3),
  }
}

///|
/// Pure `MEASURED_LIVE` + `ESTIMATED_FROM_BYTES` arm summary (zero modeled cost fields).
#derive(Eq, Debug)
pub(all) struct ArmSummary {
  arm : String
  n_observations : Int
  n_task_clusters : Int
  // MEASURED_LIVE
  mean_retrieval_payload_bytes : Double
  mean_retrieval_payload_bytes_ci95_low : Double
  mean_retrieval_payload_bytes_ci95_high : Double
  mean_shared_prefix_bytes : Double
  mean_retrieval_wall_ms : Double
  mean_retrieval_wall_ms_ci95_low : Double
  mean_retrieval_wall_ms_ci95_high : Double
  mean_retrieval_cpu_ms : Double
  mean_storage_bytes : Int
  retrieval_precision : Double
  retrieval_recall : Double
  retrieval_f1 : Double
  mean_missed_dependencies : Double
  total_missed_dependencies : Int
  // ESTIMATED_FROM_BYTES
  mean_retrieval_estimated_tokens : Double
  mean_retrieval_estimated_tokens_ci95_low : Double
  mean_retrieval_estimated_tokens_ci95_high : Double
  mean_shared_prefix_estimated_tokens : Double
}

///|
pub fn summarize_arm(
  arm : String,
  obs : Array[TaskObservation],
  n_boot? : Int = 2000,
  seed? : Int = 20261128,
) -> ArmSummary {
  let n = obs.length()
  if n == 0 {
    return {
      arm,
      n_observations: 0,
      n_task_clusters: 0,
      mean_retrieval_payload_bytes: 0.0,
      mean_retrieval_payload_bytes_ci95_low: 0.0,
      mean_retrieval_payload_bytes_ci95_high: 0.0,
      mean_shared_prefix_bytes: 0.0,
      mean_retrieval_wall_ms: 0.0,
      mean_retrieval_wall_ms_ci95_low: 0.0,
      mean_retrieval_wall_ms_ci95_high: 0.0,
      mean_retrieval_cpu_ms: 0.0,
      mean_storage_bytes: 0,
      retrieval_precision: 0.0,
      retrieval_recall: 0.0,
      retrieval_f1: 0.0,
      mean_missed_dependencies: 0.0,
      total_missed_dependencies: 0,
      mean_retrieval_estimated_tokens: 0.0,
      mean_retrieval_estimated_tokens_ci95_low: 0.0,
      mean_retrieval_estimated_tokens_ci95_high: 0.0,
      mean_shared_prefix_estimated_tokens: 0.0,
    }
  }
  let task_set : Map[String, Bool] = Map([])
  let bytes_vals : Array[Double] = []
  let tok_vals : Array[Double] = []
  let wall_vals : Array[Double] = []
  let prec_vals : Array[Double] = []
  let rec_vals : Array[Double] = []
  let mut sum_prefix_b = 0.0
  let mut sum_ret_cpu = 0.0
  let mut sum_storage : Int64 = 0L
  let mut total_missed = 0
  let mut sum_prefix_tok = 0.0

  for o in obs {
    task_set[o.task_id] = true
    bytes_vals.push(o.retrieval_payload_bytes.to_double())
    tok_vals.push(o.retrieval_estimated_tokens.to_double())
    wall_vals.push(o.retrieval_wall_ms)
    prec_vals.push(o.retrieval_precision)
    rec_vals.push(o.retrieval_recall)
    sum_prefix_b = sum_prefix_b + o.retrieval_shared_prefix_bytes.to_double()
    sum_ret_cpu = sum_ret_cpu + o.retrieval_cpu_ms
    sum_storage = sum_storage + o.storage_bytes.to_int64()
    total_missed = total_missed + o.missed_dependencies
    sum_prefix_tok = sum_prefix_tok + o.shared_prefix_estimated_tokens.to_double()
  }

  let mean_ret_bytes = bootstrap_mean_ci(bytes_vals, n_boot=n_boot, seed=seed)
  let mean_ret_tok = bootstrap_mean_ci(tok_vals, n_boot=n_boot, seed=seed + 1)
  let mean_ret_wall = bootstrap_mean_ci(wall_vals, n_boot=n_boot, seed=seed + 2)
  let mean_prec = bootstrap_mean_ci(prec_vals, n_boot=n_boot, seed=seed + 3)
  let mean_rec = bootstrap_mean_ci(rec_vals, n_boot=n_boot, seed=seed + 4)

  let mp = opt_or_zero(mean_prec.mean)
  let mr = opt_or_zero(mean_rec.mean)
  let f1 = if mp + mr > 0.0 { 2.0 * mp * mr / (mp + mr) } else { 0.0 }
  let nd = n.to_double()

  {
    arm,
    n_observations: n,
    n_task_clusters: task_set.length(),
    mean_retrieval_payload_bytes: round_digits(opt_or_zero(mean_ret_bytes.mean), 1),
    mean_retrieval_payload_bytes_ci95_low: round_digits(opt_or_zero(mean_ret_bytes.ci_low), 1),
    mean_retrieval_payload_bytes_ci95_high: round_digits(opt_or_zero(mean_ret_bytes.ci_high), 1),
    mean_shared_prefix_bytes: round_digits(sum_prefix_b / nd, 1),
    mean_retrieval_wall_ms: round_digits(opt_or_zero(mean_ret_wall.mean), 3),
    mean_retrieval_wall_ms_ci95_low: round_digits(opt_or_zero(mean_ret_wall.ci_low), 3),
    mean_retrieval_wall_ms_ci95_high: round_digits(opt_or_zero(mean_ret_wall.ci_high), 3),
    mean_retrieval_cpu_ms: round_digits(sum_ret_cpu / nd, 3),
    mean_storage_bytes: (sum_storage / n.to_int64()).to_int(),
    retrieval_precision: round_digits(mp, 4),
    retrieval_recall: round_digits(mr, 4),
    retrieval_f1: round_digits(f1, 4),
    mean_missed_dependencies: round_digits(total_missed.to_double() / nd, 3),
    total_missed_dependencies: total_missed,
    mean_retrieval_estimated_tokens: round_digits(opt_or_zero(mean_ret_tok.mean), 1),
    mean_retrieval_estimated_tokens_ci95_low: round_digits(opt_or_zero(mean_ret_tok.ci_low), 1),
    mean_retrieval_estimated_tokens_ci95_high: round_digits(opt_or_zero(mean_ret_tok.ci_high), 1),
    mean_shared_prefix_estimated_tokens: round_digits(sum_prefix_tok / nd, 1),
  }
}

///|
/// Per-task live measurement record for the B3 end-to-end landing arm.
#derive(Eq, Debug)
pub(all) struct LiveLandingTaskResult {
  task_id : String
  target_symbol : String
  target_package : String
  edit_op : String
  context_bytes : Int
  estimated_tokens : Int
  context_ms : Double
  propose_ms : Double
  validate_ms : Double
  commit_ms : Double
  total_wall_ms : Double
  landed : Bool
  verdict : String
  evidence_id : String
  commit_sha : String
  detail : String
}

///|
/// Negative-control bad-edit measurement record for the Prepared-Plan Live CLI Landing Arm (B3).
#derive(Eq, Debug)
pub(all) struct LiveLandingNegativeControl {
  control_name : String
  kind : String
  propose_ok : Bool
  rejected : Bool
  landed : Bool
  status : String
  conflict_reason : String
  head_unchanged : Bool
  wall_ms : Double
}

///|
/// Check whether `(status, conflict_reason)` carries the exact stale-read conflict marker
/// (`status == "conflict"` and `conflict_reason == "stale_read_set_at_base"`).
pub fn has_stale_read_conflict_marker(
  status : String,
  conflict_reason : String,
) -> Bool {
  status == "conflict" && conflict_reason == "stale_read_set_at_base"
}

///|
/// Strictly validate a B3 stale-read negative control outcome:
/// 1. `propose` and `validate` succeeded (`propose_ok && validate_ok`),
/// 2. `commit` did not fail due to a generic CLI/tool crash (`commit_rc == 0 && commit_json_ok && !commit_has_error_field`),
/// 3. `commit` rejected explicitly with a stale-read conflict marker (`status == "conflict"` + stale_read/read_set reason),
/// 4. `git rev-parse HEAD` remained unchanged (`head_unchanged`).
pub fn is_valid_stale_read_rejection(
  propose_ok : Bool,
  validate_ok : Bool,
  commit_rc : Int,
  commit_json_ok : Bool,
  commit_has_error_field : Bool,
  status : String,
  conflict_reason : String,
  head_unchanged : Bool,
) -> Bool {
  propose_ok &&
  validate_ok &&
  commit_rc == 0 &&
  commit_json_ok &&
  !commit_has_error_field &&
  head_unchanged &&
  has_stale_read_conflict_marker(status, conflict_reason)
}

///|
/// Aggregate live-measured Prepared-Plan Live CLI Landing Arm (B3) report.
#derive(Eq, Debug)
pub(all) struct LiveLandingReport {
  provenance : String
  agentic_cli_path : String
  attempted_tasks : Int
  landed_tasks : Int
  land_rate : Double
  negative_control_rejected : Bool
  negative_control : LiveLandingNegativeControl
  total_context_bytes : Int
  mean_context_bytes : Double
  total_estimated_tokens : Int
  mean_estimated_tokens : Double
  total_context_ms : Double
  mean_context_ms : Double
  total_propose_ms : Double
  mean_propose_ms : Double
  total_validate_ms : Double
  mean_validate_ms : Double
  total_commit_ms : Double
  mean_commit_ms : Double
  total_wall_ms : Double
  mean_total_wall_ms : Double
  tasks : Array[LiveLandingTaskResult]
}

///|
/// Summarize measured per-task live-landing runs and negative control into `LiveLandingReport`.
pub fn summarize_live_landing(
  agentic_cli_path : String,
  tasks : Array[LiveLandingTaskResult],
  negative_control : LiveLandingNegativeControl,
) -> LiveLandingReport {
  let attempted = tasks.length()
  let mut landed = 0
  let mut tot_bytes = 0
  let mut tot_tok = 0
  let mut tot_ctx_ms = 0.0
  let mut tot_prop_ms = 0.0
  let mut tot_val_ms = 0.0
  let mut tot_com_ms = 0.0
  let mut tot_wall_ms = 0.0
  for t in tasks {
    if t.landed {
      landed = landed + 1
    }
    tot_bytes = tot_bytes + t.context_bytes
    tot_tok = tot_tok + t.estimated_tokens
    tot_ctx_ms = tot_ctx_ms + t.context_ms
    tot_prop_ms = tot_prop_ms + t.propose_ms
    tot_val_ms = tot_val_ms + t.validate_ms
    tot_com_ms = tot_com_ms + t.commit_ms
    tot_wall_ms = tot_wall_ms + t.total_wall_ms
  }
  let denom = if attempted > 0 { attempted.to_double() } else { 1.0 }
  let lr = if attempted > 0 {
    round_digits(landed.to_double() / denom, 4)
  } else {
    0.0
  }
  {
    provenance: "MEASURED_LIVE",
    agentic_cli_path,
    attempted_tasks: attempted,
    landed_tasks: landed,
    land_rate: lr,
    negative_control_rejected: negative_control.propose_ok &&
      negative_control.rejected &&
      !negative_control.landed &&
      negative_control.head_unchanged &&
      has_stale_read_conflict_marker(
        negative_control.status,
        negative_control.conflict_reason,
      ),
    negative_control,
    total_context_bytes: tot_bytes,
    mean_context_bytes: round_digits(tot_bytes.to_double() / denom, 1),
    total_estimated_tokens: tot_tok,
    mean_estimated_tokens: round_digits(tot_tok.to_double() / denom, 1),
    total_context_ms: round_digits(tot_ctx_ms, 2),
    mean_context_ms: round_digits(tot_ctx_ms / denom, 2),
    total_propose_ms: round_digits(tot_prop_ms, 2),
    mean_propose_ms: round_digits(tot_prop_ms / denom, 2),
    total_validate_ms: round_digits(tot_val_ms, 2),
    mean_validate_ms: round_digits(tot_val_ms / denom, 2),
    total_commit_ms: round_digits(tot_com_ms, 2),
    mean_commit_ms: round_digits(tot_com_ms / denom, 2),
    total_wall_ms: round_digits(tot_wall_ms, 2),
    mean_total_wall_ms: round_digits(tot_wall_ms / denom, 2),
    tasks,
  }
}
