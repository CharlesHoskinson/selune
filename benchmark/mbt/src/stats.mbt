///|
/// Deterministic statistical engine for the Sec 20 paired A-G benchmark (Round-2 Hardened).
///
/// Guarantees:
/// - Explicit four-way provenance separation:
///   - `MEASURED_LIVE`: exact serialized bytes, live wall/CPU timings, precision/recall/F1, missed deps
///   - `ESTIMATED_FROM_BYTES`: heuristic token counts derived from exact UTF-8 bytes (3.7 B/tok)
///   - `SENSITIVITY_MODEL`: assumed warm/churn prompt-cache hits, retry/output tokens, human review,
///     acceptance, modeled cost/accepted, and analytical fleet scaling
///   - `NOT_MEASURED_OFFLINE`: excluded live Neo4j Bolt/HTTP queries when no server responds
/// - Strict pair integrity: rejects duplicate keys or mismatched strata across arms.
/// - Honest infinite-resample handling: never substitutes finite constants for 0-accepted resamples.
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
/// Complete four-way provenance registry for every emitted benchmark metric.
pub fn metric_provenance() -> Array[(String, String)] {
  [
    ("baseline_moon_check_ms", "MEASURED_LIVE"),
    ("baseline_moon_test_ms", "MEASURED_LIVE"),
    ("baseline_per_package_test_ms", "MEASURED_LIVE"),
    ("fact_index_build_ms", "MEASURED_LIVE"),
    ("fact_incremental_update_ms", "MEASURED_LIVE"),
    ("fact_db_bytes", "MEASURED_LIVE"),
    ("ogs_cypher_export_ms", "MEASURED_LIVE"),
    ("ogs_cypher_export_bytes", "MEASURED_LIVE"),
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
    ("retrieval_estimated_tokens", "ESTIMATED_FROM_BYTES"),
    ("shared_prefix_estimated_tokens", "ESTIMATED_FROM_BYTES"),
    ("neo4j_live_query", "NOT_MEASURED_OFFLINE"),
    ("modeled_assumed_cached_prefix_tokens", "SENSITIVITY_MODEL"),
    ("modeled_assumed_uncached_input_tokens", "SENSITIVITY_MODEL"),
    ("modeled_output_and_retry_tokens", "SENSITIVITY_MODEL"),
    ("modeled_human_review_minutes", "SENSITIVITY_MODEL"),
    ("modeled_accepted_and_hidden_pass", "SENSITIVITY_MODEL"),
    ("modeled_cost_per_accepted_cents", "SENSITIVITY_MODEL"),
    ("modeled_cache_hit_rate", "SENSITIVITY_MODEL"),
    ("modeled_fleet_load_scaling", "SENSITIVITY_MODEL"),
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
pub fn estimate_tokens_str(text : String) -> Int {
  let b = @utf8.encode(text).length()
  estimate_tokens_from_bytes(b)
}

///|
/// Transparent sensitivity-model unit costs (in USD cents).
#derive(Eq, Debug)
pub(all) struct CostWeights {
  name : String
  uncached_input_token_cents : Double
  cached_prefix_token_cents : Double
  output_token_cents : Double
  compute_sec_cents : Double
  index_sec_cents : Double
  storage_mib_cents : Double
  human_review_min_cents : Double
}

///|
pub fn CostWeights::balanced() -> CostWeights {
  {
    name: "balanced",
    uncached_input_token_cents: 0.0003,
    cached_prefix_token_cents: 0.00003,
    output_token_cents: 0.0015,
    compute_sec_cents: 0.01,
    index_sec_cents: 0.01,
    storage_mib_cents: 0.005,
    human_review_min_cents: 150.0,
  }
}

///|
pub fn sensitivity_profiles() -> Array[CostWeights] {
  [
    CostWeights::balanced(),
    {
      name: "token_heavy",
      uncached_input_token_cents: 0.0010,
      cached_prefix_token_cents: 0.0001,
      output_token_cents: 0.0050,
      compute_sec_cents: 0.005,
      index_sec_cents: 0.005,
      storage_mib_cents: 0.002,
      human_review_min_cents: 100.0,
    },
    {
      name: "latency_heavy",
      uncached_input_token_cents: 0.0003,
      cached_prefix_token_cents: 0.00003,
      output_token_cents: 0.0015,
      compute_sec_cents: 0.25,
      index_sec_cents: 0.25,
      storage_mib_cents: 0.01,
      human_review_min_cents: 150.0,
    },
    {
      name: "review_heavy",
      uncached_input_token_cents: 0.0003,
      cached_prefix_token_cents: 0.00003,
      output_token_cents: 0.0015,
      compute_sec_cents: 0.01,
      index_sec_cents: 0.01,
      storage_mib_cents: 0.005,
      human_review_min_cents: 300.0,
    },
  ]
}

///|
/// Single paired `(arm, workload, task_id, seed)` trial with strictly separated provenance fields.
#derive(Eq, Debug)
pub(all) struct TaskObservation {
  arm : String
  workload : String
  task_id : String
  task_kind : String
  seed : Int
  repo_digest : String
  // --- MEASURED_LIVE fields ---
  retrieval_payload_bytes : Int
  retrieval_shared_prefix_bytes : Int
  retrieval_wall_ms : Double
  retrieval_cpu_ms : Double
  index_amortized_ms : Double
  storage_bytes : Int
  retrieval_precision : Double
  retrieval_recall : Double
  missed_dependencies : Int
  retrieved_items_count : Int
  // --- ESTIMATED_FROM_BYTES fields ---
  retrieval_estimated_tokens : Int
  shared_prefix_estimated_tokens : Int
  // --- SENSITIVITY_MODEL fields ---
  modeled_assumed_uncached_input_tokens : Int
  modeled_assumed_cached_prefix_tokens : Int
  output_and_retry_tokens : Int
  pack_gen_tokens : Int
  validation_wall_ms : Double
  validation_cpu_ms : Double
  human_review_minutes : Double
  retries : Int
  accepted : Bool
  hidden_tests_passed : Bool
  regressions : Int
  cache_hits : Int
  cache_lookups : Int
  replayed_cleanly : Bool
  raw_merge_conflict : Bool
}

///|
pub fn TaskObservation::wall_ms(self : TaskObservation) -> Double {
  round_digits(self.retrieval_wall_ms + self.validation_wall_ms, 4)
}

///|
pub fn TaskObservation::cpu_ms(self : TaskObservation) -> Double {
  round_digits(self.retrieval_cpu_ms + self.validation_cpu_ms, 4)
}

///|
pub fn TaskObservation::total_tokens(self : TaskObservation) -> Int {
  self.modeled_assumed_uncached_input_tokens +
  self.modeled_assumed_cached_prefix_tokens +
  self.output_and_retry_tokens +
  self.pack_gen_tokens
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
pub fn TaskObservation::cache_hit_rate(self : TaskObservation) -> Double {
  if self.cache_lookups > 0 {
    self.cache_hits.to_double() / self.cache_lookups.to_double()
  } else {
    0.0
  }
}

///|
/// Sensitivity-model attempt cost in USD cents (wall-only compute billing; zero CPU double-counting).
pub fn TaskObservation::modeled_attempt_cost_cents(
  self : TaskObservation,
  w? : CostWeights = CostWeights::balanced(),
) -> Double {
  let token_cost = self.modeled_assumed_uncached_input_tokens.to_double() *
    w.uncached_input_token_cents +
    self.modeled_assumed_cached_prefix_tokens.to_double() *
    w.cached_prefix_token_cents +
    (self.output_and_retry_tokens + self.pack_gen_tokens).to_double() *
    w.output_token_cents
  let compute_cost = self.wall_ms() / 1000.0 * w.compute_sec_cents
  let index_cost = self.index_amortized_ms / 1000.0 * w.index_sec_cents
  let storage_cost = self.storage_bytes.to_double() /
    (1024.0 * 1024.0) *
    w.storage_mib_cents
  let review_cost = self.human_review_minutes * w.human_review_min_cents
  token_cost + compute_cost + index_cost + storage_cost + review_cost
}

///|
pub fn is_validated_accepted(o : TaskObservation) -> Bool {
  o.accepted && o.hidden_tests_passed && o.regressions == 0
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
  o.workload + "\u{001f}" + o.task_id + "\u{001f}" + o.seed.to_string()
}

///|
/// Strictly match `(workload, task_id, seed)` pairs; reject duplicates or missing pairs.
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
/// Sensitivity-model total cost divided by validated accepted count (`None` when 0 accepted).
pub fn cost_per_accepted_task(
  obs : Array[TaskObservation],
  w? : CostWeights = CostWeights::balanced(),
) -> Double? {
  if obs.length() == 0 {
    return None
  }
  let mut total_cost = 0.0
  let mut accepted_count = 0
  for o in obs {
    total_cost = total_cost + o.modeled_attempt_cost_cents(w=w)
    if is_validated_accepted(o) {
      accepted_count = accepted_count + 1
    }
  }
  if accepted_count == 0 {
    None
  } else {
    Some(total_cost / accepted_count.to_double())
  }
}

///|
/// Task-clustered paired bootstrap CI over strictly matched `(workload, task_id, seed)` pairs.
/// Returns `None` CI bounds whenever ANY resample yields `None` (0 accepted tasks).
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
  let mut pw_sum = 0.0
  for o in obs_with {
    pw_sum = pw_sum + o.retrieval_precision
  }
  let mut pwo_sum = 0.0
  for o in obs_without {
    pwo_sum = pwo_sum + o.retrieval_precision
  }
  let pw = pw_sum / obs_with.length().to_double()
  let pwo = pwo_sum / obs_without.length().to_double()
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
    precision_with: round_digits(pw, 4),
    precision_without: round_digits(pwo, 4),
    delta_precision: round_digits(pw - pwo, 4),
  }
}

///|
#derive(Eq, Debug)
pub(all) struct LayerDecision {
  layer_name : String
  arm_with : String
  arm_without : String
  provenance : String
  cost_with_cents : Double?
  cost_without_cents : Double?
  delta_cents : Double?
  pct_change : Double?
  ci_low_cents : Double?
  ci_high_cents : Double?
  undefined_resamples : Int
  clustered_by : String
  n_clusters : Int
  accepted_rate_with : Double
  accepted_rate_without : Double
  decision : String
  rationale : String
  sensitivity : Array[(String, String)]
  live_queries_executed : Int?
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
/// Apply Sec 20 Decision Rule with task-clustered paired bootstrap on the sensitivity cost model.
pub fn evaluate_sec20_decision_rule(
  layer_name : String,
  arm_with_label : String,
  arm_without_label : String,
  obs_with : Array[TaskObservation],
  obs_without : Array[TaskObservation],
  n_boot? : Int = 2000,
  alpha? : Double = 0.05,
  seed? : Int = 20261128,
) -> LayerDecision raise StatsError {
  let balanced = CostWeights::balanced()
  let (c_with, c_without, ci) = clustered_paired_metric_bootstrap(
    obs_with,
    obs_without,
    fn(xs) { cost_per_accepted_task(xs, w=balanced) },
    n_boot=n_boot,
    alpha=alpha,
    seed=seed,
  )
  let mut acc_w_n = 0
  for o in obs_with {
    if is_validated_accepted(o) {
      acc_w_n = acc_w_n + 1
    }
  }
  let mut acc_wo_n = 0
  for o in obs_without {
    if is_validated_accepted(o) {
      acc_wo_n = acc_wo_n + 1
    }
  }
  let acc_with = acc_w_n.to_double() /
    (if obs_with.length() > 0 { obs_with.length() } else { 1 }).to_double()
  let acc_without = acc_wo_n.to_double() /
    (if obs_without.length() > 0 { obs_without.length() } else { 1 }).to_double()

  let pct_change : Double? = match (c_with, c_without) {
    (Some(cw), Some(cwo)) =>
      if cwo > 0.0 {
        Some(round_digits((cw - cwo) / cwo * 100.0, 2))
      } else {
        None
      }
    _ => None
  }

  let (decision, rationale) = match (ci.ci_low, ci.ci_high, ci.mean) {
    (Some(lo), Some(hi), Some(mean_d)) =>
      if hi < 0.0 && acc_with >= acc_without {
        (
          "KEEP_IN_SENSITIVITY_MODEL",
          "Sensitivity model lowers cost/accepted by " +
          format_fixed(-mean_d, 2) +
          "c (" +
          format_fixed(-opt_or_zero(pct_change), 1) +
          "%) with task-clustered 95% CI [" +
          format_fixed(lo, 2) +
          "c, " +
          format_fixed(hi, 2) +
          "c] strictly < 0.",
        )
      } else if acc_with < acc_without {
        (
          "DROP_IN_SENSITIVITY_MODEL",
          "Rejected: modeled validated acceptance regressed (" +
          format_fixed(acc_with * 100.0, 1) +
          "% < " +
          format_fixed(acc_without * 100.0, 1) +
          "%).",
        )
      } else if lo <= 0.0 && 0.0 <= hi {
        (
          "DROP_IN_SENSITIVITY_MODEL",
          "Task-clustered 95% CI [" +
          format_fixed(lo, 2) +
          "c, " +
          format_fixed(hi, 2) +
          "c] crosses zero (delta " +
          format_fixed(mean_d, 2) +
          "c); does not beat baseline outside CI.",
        )
      } else {
        (
          "DROP_IN_SENSITIVITY_MODEL",
          "Increases modeled cost/accepted by " +
          format_fixed(mean_d, 2) +
          "c (" +
          format_fixed(opt_or_zero(pct_change), 1) +
          "%, clustered 95% CI [" +
          format_fixed(lo, 2) +
          "c, " +
          format_fixed(hi, 2) +
          "c]).",
        )
      }
    _ =>
      (
        "INCONCLUSIVE_UNDEFINED",
        "Undefined CI (" +
        ci.undefined_resamples.to_string() +
        "/" +
        n_boot.to_string() +
        " resamples had 0 accepted tasks); cannot satisfy Sec 20 rule.",
      )
  }

  let sensitivity : Array[(String, String)] = []
  for weights in sensitivity_profiles() {
    let (_, _, pci) = clustered_paired_metric_bootstrap(
      obs_with,
      obs_without,
      fn(xs) { cost_per_accepted_task(xs, w=weights) },
      n_boot=n_boot,
      alpha=alpha,
      seed=seed,
    )
    let verdict = match pci.ci_high {
      None => "INCONCLUSIVE_UNDEFINED"
      Some(hi) =>
        if hi < 0.0 && acc_with >= acc_without {
          "KEEP"
        } else {
          "DROP"
        }
    }
    sensitivity.push((weights.name, verdict))
  }

  {
    layer_name,
    arm_with: arm_with_label,
    arm_without: arm_without_label,
    provenance: "SENSITIVITY_MODEL",
    cost_with_cents: opt_round(c_with, 4),
    cost_without_cents: opt_round(c_without, 4),
    delta_cents: opt_round(ci.mean, 4),
    pct_change,
    ci_low_cents: opt_round(ci.ci_low, 4),
    ci_high_cents: opt_round(ci.ci_high, 4),
    undefined_resamples: ci.undefined_resamples,
    clustered_by: ci.clustered_by,
    n_clusters: ci.n_clusters,
    accepted_rate_with: round_digits(acc_with, 4),
    accepted_rate_without: round_digits(acc_without, 4),
    decision,
    rationale,
    sensitivity,
    live_queries_executed: None,
  }
}

///|
/// Build an honest `NOT_MEASURED_OFFLINE` decision entry for Arm F when Neo4j is unconfigured/unreachable.
pub fn offline_arm_f_decision(
  reason : String,
  cypher_export_ms : Double,
  cypher_bytes : Int,
) -> LayerDecision {
  {
    layer_name: "neo4j_ogs_live_query_vs_sqlite",
    arm_with: "F",
    arm_without: "C",
    provenance: "NOT_MEASURED_OFFLINE",
    cost_with_cents: None,
    cost_without_cents: None,
    delta_cents: None,
    pct_change: None,
    ci_low_cents: None,
    ci_high_cents: None,
    undefined_resamples: 0,
    clustered_by: "task_id",
    n_clusters: 0,
    accepted_rate_with: 0.0,
    accepted_rate_without: 0.0,
    decision: "NOT_MEASURED_OFFLINE",
    rationale: reason +
    " Only Cypher projection export overhead was measured live (" +
    format_fixed(cypher_export_ms, 2) +
    " ms, " +
    cypher_bytes.to_string() +
    " bytes).",
    sensitivity: [],
    live_queries_executed: Some(0),
  }
}

///|
/// Strictly separated `MEASURED_LIVE`, `ESTIMATED_FROM_BYTES`, and `SENSITIVITY_MODEL` arm summary.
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
  mean_index_amortized_ms : Double
  mean_storage_bytes : Int
  retrieval_precision : Double
  retrieval_recall : Double
  retrieval_f1 : Double
  total_missed_dependencies : Int
  // ESTIMATED_FROM_BYTES
  mean_retrieval_estimated_tokens : Double
  mean_retrieval_estimated_tokens_ci95_low : Double
  mean_retrieval_estimated_tokens_ci95_high : Double
  mean_shared_prefix_estimated_tokens : Double
  // SENSITIVITY_MODEL
  mean_assumed_uncached_input_tokens : Double
  mean_assumed_cached_prefix_tokens : Double
  cost_per_accepted_cents : Double?
  cost_per_accepted_ci95_low : Double?
  cost_per_accepted_ci95_high : Double?
  undefined_resamples : Int
  mean_total_tokens_incl_retries : Double
  mean_total_wall_ms : Double
  mean_human_review_min : Double
  validated_accepted_rate : Double
  total_regressions : Int
  cache_hit_rate : Double
  clean_replay_count : Int
  raw_merge_conflict_count : Int
}

///|
pub fn summarize_arm(
  arm : String,
  obs : Array[TaskObservation],
  n_boot? : Int = 2000,
  seed? : Int = 20261128,
) -> ArmSummary {
  let balanced = CostWeights::balanced()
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
      mean_index_amortized_ms: 0.0,
      mean_storage_bytes: 0,
      retrieval_precision: 0.0,
      retrieval_recall: 0.0,
      retrieval_f1: 0.0,
      total_missed_dependencies: 0,
      mean_retrieval_estimated_tokens: 0.0,
      mean_retrieval_estimated_tokens_ci95_low: 0.0,
      mean_retrieval_estimated_tokens_ci95_high: 0.0,
      mean_shared_prefix_estimated_tokens: 0.0,
      mean_assumed_uncached_input_tokens: 0.0,
      mean_assumed_cached_prefix_tokens: 0.0,
      cost_per_accepted_cents: None,
      cost_per_accepted_ci95_low: None,
      cost_per_accepted_ci95_high: None,
      undefined_resamples: n_boot,
      mean_total_tokens_incl_retries: 0.0,
      mean_total_wall_ms: 0.0,
      mean_human_review_min: 0.0,
      validated_accepted_rate: 0.0,
      total_regressions: 0,
      cache_hit_rate: 0.0,
      clean_replay_count: 0,
      raw_merge_conflict_count: 0,
    }
  }
  let by_task : Map[String, Array[TaskObservation]] = Map([])
  for o in obs {
    match by_task.get(o.task_id) {
      Some(arr) => arr.push(o)
      None => by_task[o.task_id] = [o]
    }
  }
  let tids : Array[String] = []
  for k, _ in by_task {
    tids.push(k)
  }
  tids.sort()
  let n_cl = tids.length()

  let cpa = cost_per_accepted_task(obs, w=balanced)
  let rng = DetRng::new(
    stable_seed(["arm_cpa", seed.to_string(), arm, n_cl.to_string()]),
  )
  let cpa_samples : Array[Double] = []
  let mut undef = 0
  for _b = 0; _b < n_boot; _b = _b + 1 {
    let samp : Array[TaskObservation] = []
    for _c = 0; _c < n_cl; _c = _c + 1 {
      let tid = tids[rng.next_int(n_cl)]
      match by_task.get(tid) {
        Some(arr) =>
          for o in arr {
            samp.push(o)
          }
        None => ()
      }
    }
    match cost_per_accepted_task(samp, w=balanced) {
      Some(v) =>
        if v.is_inf() || v.is_nan() {
          undef = undef + 1
        } else {
          cpa_samples.push(v)
        }
      None => undef = undef + 1
    }
  }
  cpa_samples.sort()

  let bytes_vals : Array[Double] = []
  let tok_vals : Array[Double] = []
  let wall_vals : Array[Double] = []
  let prec_vals : Array[Double] = []
  let rec_vals : Array[Double] = []
  let mut sum_prefix_b = 0.0
  let mut sum_ret_cpu = 0.0
  let mut sum_idx_ms = 0.0
  let mut sum_storage : Int64 = 0L
  let mut total_missed = 0
  let mut sum_prefix_tok = 0.0
  let mut sum_uncached_tok = 0.0
  let mut sum_cached_tok = 0.0
  let mut sum_total_tok = 0.0
  let mut sum_total_wall = 0.0
  let mut sum_review = 0.0
  let mut accepted_n = 0
  let mut total_reg = 0
  let mut total_hits = 0
  let mut total_lookups = 0
  let mut replay_n = 0
  let mut conflict_n = 0

  for o in obs {
    bytes_vals.push(o.retrieval_payload_bytes.to_double())
    tok_vals.push(o.retrieval_estimated_tokens.to_double())
    wall_vals.push(o.retrieval_wall_ms)
    prec_vals.push(o.retrieval_precision)
    rec_vals.push(o.retrieval_recall)
    sum_prefix_b = sum_prefix_b + o.retrieval_shared_prefix_bytes.to_double()
    sum_ret_cpu = sum_ret_cpu + o.retrieval_cpu_ms
    sum_idx_ms = sum_idx_ms + o.index_amortized_ms
    sum_storage = sum_storage + o.storage_bytes.to_int64()
    total_missed = total_missed + o.missed_dependencies
    sum_prefix_tok = sum_prefix_tok +
      o.shared_prefix_estimated_tokens.to_double()
    sum_uncached_tok = sum_uncached_tok +
      o.modeled_assumed_uncached_input_tokens.to_double()
    sum_cached_tok = sum_cached_tok +
      o.modeled_assumed_cached_prefix_tokens.to_double()
    sum_total_tok = sum_total_tok + o.total_tokens().to_double()
    sum_total_wall = sum_total_wall + o.wall_ms()
    sum_review = sum_review + o.human_review_minutes
    if is_validated_accepted(o) {
      accepted_n = accepted_n + 1
    }
    total_reg = total_reg + o.regressions
    total_hits = total_hits + o.cache_hits
    total_lookups = total_lookups + o.cache_lookups
    if o.replayed_cleanly {
      replay_n = replay_n + 1
    }
    if o.raw_merge_conflict {
      conflict_n = conflict_n + 1
    }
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

  let (cpa_lo, cpa_hi) : (Double?, Double?) = if undef == 0 &&
    cpa_samples.length() > 0 {
    (
      Some(round_digits(percentile(cpa_samples, 0.025), 4)),
      Some(round_digits(percentile(cpa_samples, 0.975), 4)),
    )
  } else {
    (None, None)
  }

  {
    arm,
    n_observations: n,
    n_task_clusters: n_cl,
    mean_retrieval_payload_bytes: round_digits(opt_or_zero(mean_ret_bytes.mean), 1),
    mean_retrieval_payload_bytes_ci95_low: round_digits(
      opt_or_zero(mean_ret_bytes.ci_low),
      1,
    ),
    mean_retrieval_payload_bytes_ci95_high: round_digits(
      opt_or_zero(mean_ret_bytes.ci_high),
      1,
    ),
    mean_shared_prefix_bytes: round_digits(sum_prefix_b / nd, 1),
    mean_retrieval_wall_ms: round_digits(opt_or_zero(mean_ret_wall.mean), 3),
    mean_retrieval_wall_ms_ci95_low: round_digits(
      opt_or_zero(mean_ret_wall.ci_low),
      3,
    ),
    mean_retrieval_wall_ms_ci95_high: round_digits(
      opt_or_zero(mean_ret_wall.ci_high),
      3,
    ),
    mean_retrieval_cpu_ms: round_digits(sum_ret_cpu / nd, 3),
    mean_index_amortized_ms: round_digits(sum_idx_ms / nd, 3),
    mean_storage_bytes: (sum_storage / n.to_int64()).to_int(),
    retrieval_precision: round_digits(mp, 4),
    retrieval_recall: round_digits(mr, 4),
    retrieval_f1: round_digits(f1, 4),
    total_missed_dependencies: total_missed,
    mean_retrieval_estimated_tokens: round_digits(
      opt_or_zero(mean_ret_tok.mean),
      1,
    ),
    mean_retrieval_estimated_tokens_ci95_low: round_digits(
      opt_or_zero(mean_ret_tok.ci_low),
      1,
    ),
    mean_retrieval_estimated_tokens_ci95_high: round_digits(
      opt_or_zero(mean_ret_tok.ci_high),
      1,
    ),
    mean_shared_prefix_estimated_tokens: round_digits(sum_prefix_tok / nd, 1),
    mean_assumed_uncached_input_tokens: round_digits(sum_uncached_tok / nd, 1),
    mean_assumed_cached_prefix_tokens: round_digits(sum_cached_tok / nd, 1),
    cost_per_accepted_cents: opt_round(cpa, 4),
    cost_per_accepted_ci95_low: cpa_lo,
    cost_per_accepted_ci95_high: cpa_hi,
    undefined_resamples: undef,
    mean_total_tokens_incl_retries: round_digits(sum_total_tok / nd, 1),
    mean_total_wall_ms: round_digits(sum_total_wall / nd, 2),
    mean_human_review_min: round_digits(sum_review / nd, 3),
    validated_accepted_rate: round_digits(accepted_n.to_double() / nd, 4),
    total_regressions: total_reg,
    cache_hit_rate: if total_lookups > 0 {
      round_digits(total_hits.to_double() / total_lookups.to_double(), 4)
    } else {
      0.0
    },
    clean_replay_count: replay_n,
    raw_merge_conflict_count: conflict_n,
  }
}

///|
#derive(Eq, Debug)
pub(all) struct FleetPoint {
  agents : Int
  batch_size : Int?
  candidates_submitted : Int
  commits_landed : Int
  semantic_replays : Int?
  commits_per_hour : Double
  abort_rate : Double
  wasted_compute_ratio : Double
  queue_latency_p50_ms : Double
  queue_latency_p95_ms : Double
  cache_hit_rate : Double
}

///|
#derive(Eq, Debug)
pub(all) struct FleetSensitivityReport {
  provenance : String
  package_seams : Int
  measured_full_val_s : Double
  measured_avg_pkg_val_s : Double
  assumed_replay_success_rate : Double
  serial_git_baseline : Array[FleetPoint]
  arm_g_merge_queue : Array[FleetPoint]
}

///|
/// Analytical discrete-event `SENSITIVITY_MODEL` parametrized by measured ledgerflow timings.
pub fn simulate_fleet_sensitivity_model(
  full_check_ms : Double,
  full_test_ms : Double,
  per_package_test_ms : Map[String, Double],
  agent_counts? : Array[Int] = [10, 100, 1000],
  seed? : Int = 20261128,
) -> FleetSensitivityReport {
  let raw_full = (full_check_ms + full_test_ms) / 1000.0
  let full_val_s = if raw_full < 0.05 { 0.05 } else { raw_full }
  let n_pkgs = if per_package_test_ms.length() > 0 {
    per_package_test_ms.length()
  } else {
    1
  }
  let mut pkg_sum = 0.0
  for _, v in per_package_test_ms {
    pkg_sum = pkg_sum + v
  }
  let raw_pkg = pkg_sum / n_pkgs.to_double() / 1000.0
  let avg_pkg_val_s = if raw_pkg < 0.015 { 0.015 } else { raw_pkg }

  let serial_out : Array[FleetPoint] = []
  let arm_g_out : Array[FleetPoint] = []

  for n_agents in agent_counts {
    let rng = DetRng::new(
      stable_seed(["fleet_serial", seed.to_string(), n_agents.to_string()]),
    )
    let raw_cands = n_agents * 2
    let n_cands = if raw_cands < 100 {
      100
    } else if raw_cands > 1000 {
      1000
    } else {
      raw_cands
    }
    let exp_term = 1.0 - @math.exp(-n_agents.to_double() / 90.0)
    let overlap_prob = if exp_term > 0.72 { 0.72 } else { exp_term }
    let eff_overlap = if overlap_prob < 0.25 { 0.25 } else { overlap_prob }

    let mut serial_commits = 0
    let mut serial_aborts = 0
    let mut serial_wasted_s = 0.0
    let mut serial_total_s = 0.0
    let serial_latencies : Array[Double] = []
    let mut queue_clock = 0.0
    let agent_div = if n_agents > 0 { n_agents.to_double() } else { 1.0 }
    for i = 0; i < n_cands; i = i + 1 {
      let arrival = i.to_double() / agent_div * 12.0
      let start = if arrival > queue_clock { arrival } else { queue_clock }
      let head_moved = start - arrival > 0.5 && rng.next_double() < eff_overlap
      let dur = full_val_s
      serial_total_s = serial_total_s + dur
      if head_moved {
        serial_aborts = serial_aborts + 1
        serial_wasted_s = serial_wasted_s + dur
        serial_total_s = serial_total_s + dur
        if rng.next_double() < 0.65 {
          serial_commits = serial_commits + 1
        } else {
          serial_aborts = serial_aborts + 1
          serial_wasted_s = serial_wasted_s + dur
        }
        queue_clock = start + 2.0 * dur
      } else {
        serial_commits = serial_commits + 1
        queue_clock = start + dur
      }
      serial_latencies.push((queue_clock - arrival) * 1000.0)
    }
    serial_latencies.sort()
    let horizon_hr = if queue_clock / 3600.0 < 0.000001 {
      0.000001
    } else {
      queue_clock / 3600.0
    }
    let s_tot = if serial_commits + serial_aborts > 0 {
      serial_commits + serial_aborts
    } else {
      1
    }
    let s_total_s = if serial_total_s < 0.000001 {
      0.000001
    } else {
      serial_total_s
    }
    let s_p50 = serial_latencies[serial_latencies.length() / 2]
    let s_p95_idx = (serial_latencies.length().to_double() * 0.95).to_int()
    let s_p95 = serial_latencies[if s_p95_idx < serial_latencies.length() {
      s_p95_idx
    } else {
      serial_latencies.length() - 1
    }]
    serial_out.push({
      agents: n_agents,
      batch_size: None,
      candidates_submitted: n_cands,
      commits_landed: serial_commits,
      semantic_replays: None,
      commits_per_hour: round_digits(serial_commits.to_double() / horizon_hr, 1),
      abort_rate: round_digits(serial_aborts.to_double() / s_tot.to_double(), 4),
      wasted_compute_ratio: round_digits(serial_wasted_s / s_total_s, 4),
      queue_latency_p50_ms: round_digits(s_p50, 1),
      queue_latency_p95_ms: round_digits(s_p95, 1),
      cache_hit_rate: 0.0,
    })

    let rng_g = DetRng::new(
      stable_seed(["fleet_arm_g", seed.to_string(), n_agents.to_string()]),
    )
    let raw_bs = n_agents.to_double().sqrt().to_int()
    let batch_size = if raw_bs < 2 {
      2
    } else if raw_bs > 16 {
      16
    } else {
      raw_bs
    }
    let mut g_commits = 0
    let mut g_aborts = 0
    let mut g_replays = 0
    let mut g_wasted_s = 0.0
    let mut g_total_s = 0.0
    let mut g_cache_hits = 0
    let mut g_cache_lookups = 0
    let g_latencies : Array[Double] = []
    let mut g_clock = 0.0

    let mut b_start = 0
    while b_start < n_cands {
      let b_end = if b_start + batch_size < n_cands {
        b_start + batch_size
      } else {
        n_cands
      }
      let b_arrival = b_start.to_double() / agent_div * 12.0
      let start = if b_arrival > g_clock { b_arrival } else { g_clock }
      let mut batch_val_s = 0.0
      for _idx = b_start; _idx < b_end; _idx = _idx + 1 {
        let touched = if rng_g.next_double() < 0.65 { 1 } else { 2 }
        let untouched = if n_pkgs - touched > 0 { n_pkgs - touched } else { 0 }
        g_cache_lookups = g_cache_lookups + n_pkgs
        g_cache_hits = g_cache_hits + untouched
        let cand_s = touched.to_double() * avg_pkg_val_s +
          untouched.to_double() * 0.0004
        g_total_s = g_total_s + cand_s
        if cand_s > batch_val_s {
          batch_val_s = cand_s
        }
        if rng_g.next_double() < overlap_prob / n_pkgs.to_double() {
          if rng_g.next_double() < 0.92 {
            g_replays = g_replays + 1
            let replay_s = 0.004 + touched.to_double() * avg_pkg_val_s * 0.5
            g_total_s = g_total_s + replay_s
            batch_val_s = batch_val_s + replay_s * 0.35
            g_commits = g_commits + 1
          } else {
            g_aborts = g_aborts + 1
            g_wasted_s = g_wasted_s + cand_s
          }
        } else {
          g_commits = g_commits + 1
        }
      }
      g_total_s = g_total_s + full_val_s
      let batch_dur = batch_val_s + full_val_s
      g_clock = start + batch_dur
      for idx = b_start; idx < b_end; idx = idx + 1 {
        let c_arr = idx.to_double() / agent_div * 12.0
        let diff = g_clock - c_arr
        let lat_s = if batch_dur > diff { batch_dur } else { diff }
        g_latencies.push(lat_s * 1000.0)
      }
      b_start = b_end
    }
    g_latencies.sort()
    let g_horizon_hr = if g_clock / 3600.0 < 0.000001 {
      0.000001
    } else {
      g_clock / 3600.0
    }
    let g_tot = if g_commits + g_aborts > 0 { g_commits + g_aborts } else { 1 }
    let g_tot_s = if g_total_s < 0.000001 { 0.000001 } else { g_total_s }
    let g_cl = if g_cache_lookups > 0 { g_cache_lookups } else { 1 }
    let g_p50 = g_latencies[g_latencies.length() / 2]
    let g_p95_idx = (g_latencies.length().to_double() * 0.95).to_int()
    let g_p95 = g_latencies[if g_p95_idx < g_latencies.length() {
      g_p95_idx
    } else {
      g_latencies.length() - 1
    }]
    arm_g_out.push({
      agents: n_agents,
      batch_size: Some(batch_size),
      candidates_submitted: n_cands,
      commits_landed: g_commits,
      semantic_replays: Some(g_replays),
      commits_per_hour: round_digits(g_commits.to_double() / g_horizon_hr, 1),
      abort_rate: round_digits(g_aborts.to_double() / g_tot.to_double(), 4),
      wasted_compute_ratio: round_digits(g_wasted_s / g_tot_s, 4),
      queue_latency_p50_ms: round_digits(g_p50, 1),
      queue_latency_p95_ms: round_digits(g_p95, 1),
      cache_hit_rate: round_digits(g_cache_hits.to_double() / g_cl.to_double(), 4),
    })
  }

  {
    provenance: "SENSITIVITY_MODEL",
    package_seams: n_pkgs,
    measured_full_val_s: round_digits(full_val_s, 4),
    measured_avg_pkg_val_s: round_digits(avg_pkg_val_s, 4),
    assumed_replay_success_rate: 0.92,
    serial_git_baseline: serial_out,
    arm_g_merge_queue: arm_g_out,
  }
}
