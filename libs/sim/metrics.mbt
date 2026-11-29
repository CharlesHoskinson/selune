///|
/// Fleet load simulation metrics collector & JSON report serializer (M7 Gate).
/// Computes throughput (commits/hr), abort rate, retry rate, wasted validation
/// compute ratio, evidence cache hit rate, and exact p50 / p95 queue latency.

///|
#derive(Eq, Debug)
pub(all) struct FleetScaleMetrics {
  agent_count : Int
  workload_profile : String
  seams : Int
  simulated_duration_ms : Int64
  seed : UInt64
  proposals : Int
  commits_landed : Int
  aborts : Int
  retries : Int
  replays_succeeded : Int
  replays_conflicted : Int
  bisections : Int
  hotspot_contentions : Int
  cache_hits : Int
  cache_misses : Int
  total_validation_compute_ms : Int64
  wasted_validation_compute_ms : Int64
  throughput_commits_per_hr : Double
  abort_rate : Double
  retry_rate : Double
  wasted_compute_ratio : Double
  cache_hit_rate : Double
  queue_latency_p50_ms : Int64
  queue_latency_p95_ms : Int64
  queue_latency_max_ms : Int64
  invariant_violations : Int
}

///|
/// Compute nearest-rank percentile (0..100) from an array of latencies (ms).
pub fn percentile_i64(samples : Array[Int64], pct : Int) -> Int64 {
  let n = samples.length()
  if n == 0 {
    return 0L
  }
  let sorted = samples.copy()
  sorted.sort()
  if pct <= 0 {
    return sorted[0]
  }
  if pct >= 100 {
    return sorted[n - 1]
  }
  // Nearest-rank: ceil(pct / 100 * n) - 1
  let idx = (pct * n + 99) / 100 - 1
  let clamped = if idx < 0 { 0 } else if idx >= n { n - 1 } else { idx }
  sorted[clamped]
}

///|
pub fn build_fleet_metrics(
  agent_count : Int,
  workload_profile : String,
  seams : Int,
  simulated_duration_ms : Int64,
  seed : UInt64,
  proposals : Int,
  commits_landed : Int,
  aborts : Int,
  retries : Int,
  replays_succeeded : Int,
  replays_conflicted : Int,
  bisections : Int,
  hotspot_contentions : Int,
  cache_hits : Int,
  cache_misses : Int,
  total_validation_compute_ms : Int64,
  wasted_validation_compute_ms : Int64,
  latencies_ms : Array[Int64],
  invariant_violations : Int,
) -> FleetScaleMetrics {
  let hours = if simulated_duration_ms <= 0L {
    1.0
  } else {
    simulated_duration_ms.to_double() / 3600000.0
  }
  let throughput_commits_per_hr = commits_landed.to_double() / hours
  let prop_d = if proposals <= 0 { 1.0 } else { proposals.to_double() }
  let abort_rate = aborts.to_double() / prop_d
  let retry_rate = retries.to_double() / prop_d
  let total_comp = if total_validation_compute_ms <= 0L {
    1.0
  } else {
    total_validation_compute_ms.to_double()
  }
  let wasted_compute_ratio = wasted_validation_compute_ms.to_double() /
    total_comp
  let total_cache = cache_hits + cache_misses
  let cache_hit_rate = if total_cache <= 0 {
    0.0
  } else {
    cache_hits.to_double() / total_cache.to_double()
  }
  let queue_latency_p50_ms = percentile_i64(latencies_ms, 50)
  let queue_latency_p95_ms = percentile_i64(latencies_ms, 95)
  let queue_latency_max_ms = percentile_i64(latencies_ms, 100)
  {
    agent_count,
    workload_profile,
    seams,
    simulated_duration_ms,
    seed,
    proposals,
    commits_landed,
    aborts,
    retries,
    replays_succeeded,
    replays_conflicted,
    bisections,
    hotspot_contentions,
    cache_hits,
    cache_misses,
    total_validation_compute_ms,
    wasted_validation_compute_ms,
    throughput_commits_per_hr,
    abort_rate,
    retry_rate,
    wasted_compute_ratio,
    cache_hit_rate,
    queue_latency_p50_ms,
    queue_latency_p95_ms,
    queue_latency_max_ms,
    invariant_violations,
  }
}

///|
/// Serialize a FleetScaleMetrics record into a Json object.
pub fn fleet_metrics_to_json(m : FleetScaleMetrics) -> Json {
  let obj : Map[String, Json] = Map([])
  obj["agent_count"] = Json::number(m.agent_count.to_double())
  obj["workload_profile"] = Json::string(m.workload_profile)
  obj["seams"] = Json::number(m.seams.to_double())
  obj["simulated_duration_ms"] = Json::number(
    m.simulated_duration_ms.to_double(),
  )
  obj["seed"] = Json::string(m.seed.to_string())
  obj["proposals"] = Json::number(m.proposals.to_double())
  obj["commits_landed"] = Json::number(m.commits_landed.to_double())
  obj["aborts"] = Json::number(m.aborts.to_double())
  obj["retries"] = Json::number(m.retries.to_double())
  obj["replays_succeeded"] = Json::number(m.replays_succeeded.to_double())
  obj["replays_conflicted"] = Json::number(m.replays_conflicted.to_double())
  obj["bisections"] = Json::number(m.bisections.to_double())
  obj["hotspot_contentions"] = Json::number(m.hotspot_contentions.to_double())
  obj["cache_hits"] = Json::number(m.cache_hits.to_double())
  obj["cache_misses"] = Json::number(m.cache_misses.to_double())
  obj["total_validation_compute_ms"] = Json::number(
    m.total_validation_compute_ms.to_double(),
  )
  obj["wasted_validation_compute_ms"] = Json::number(
    m.wasted_validation_compute_ms.to_double(),
  )
  obj["throughput_commits_per_hr"] = Json::number(m.throughput_commits_per_hr)
  obj["abort_rate"] = Json::number(m.abort_rate)
  obj["retry_rate"] = Json::number(m.retry_rate)
  obj["wasted_compute_ratio"] = Json::number(m.wasted_compute_ratio)
  obj["cache_hit_rate"] = Json::number(m.cache_hit_rate)
  obj["queue_latency_p50_ms"] = Json::number(m.queue_latency_p50_ms.to_double())
  obj["queue_latency_p95_ms"] = Json::number(m.queue_latency_p95_ms.to_double())
  obj["queue_latency_max_ms"] = Json::number(m.queue_latency_max_ms.to_double())
  obj["invariant_violations"] = Json::number(m.invariant_violations.to_double())
  Json::object(obj)
}
