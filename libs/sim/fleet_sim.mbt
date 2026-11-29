///|
/// M7 Fleet Load Simulation: Simulates 10, 100, and 1,000 concurrent agents
/// across BOTH independent seams and overlapping seams against the REAL
/// `hoskinson/agentic_queue::CommitQueue`, `select_disjoint_seam_wave`,
/// `InMemoryEvidenceCache`, `LeaseManager`, and deterministic `ClockService`.

///|
#derive(Eq, Debug)
pub(all) struct FleetLoadReport {
  schema : String
  toolchain_digest : String
  scenarios : Array[FleetScaleMetrics]
}

///|
/// Portable repository root discovery (never hardcodes user-specific absolute paths).
/// Searches upward from the current working directory for a directory containing
/// `toolchain.lock` and `spec/traces`.
pub fn resolve_repo_root() -> Result[String, String] {
  let candidates = [".", "..", "../..", "../../..", "../../../.."]
  for root in candidates {
    let lock_path = "\{root}/toolchain.lock"
    let traces_path = "\{root}/spec/traces"
    if @fs.path_exists(lock_path) && @fs.path_exists(traces_path) {
      return Ok(root)
    }
  }
  Err(
    "could not locate repository root (expected toolchain.lock and spec/traces in ., .., ../.., ../../.., or ../../../..)",
  )
}

///|
/// Compute the live `ToolchainDigest` (`tc:sha256:<hex>`) dynamically from the
/// raw bytes of `toolchain.lock` at runtime (P1-20 / F08 — never hardcoded!).
pub fn compute_toolchain_digest_from_lock(
  lock_path : String,
) -> Result[String, String] {
  let bytes = @fs.read_file_to_bytes(lock_path) catch {
    err =>
      return Err(
        "failed to read toolchain lock \{lock_path}: \{@debug.to_string(err)}",
      )
  }
  let digest = @crypto.sha256(bytes)
  let hex = @crypto.bytes_to_hex_string(digest)
  Ok("tc:sha256:\{hex}")
}

///|
/// Resolve and hash `toolchain.lock` dynamically from `lock_path` (if provided)
/// or from `{resolve_repo_root()}/toolchain.lock`.
pub fn load_default_toolchain_digest(
  lock_path? : String = "",
) -> Result[String, String] {
  let path = if !lock_path.is_empty() {
    lock_path
  } else {
    match resolve_repo_root() {
      Ok(root) => "\{root}/toolchain.lock"
      Err(e) => return Err(e)
    }
  }
  compute_toolchain_digest_from_lock(path)
}

///|
/// Run one deterministic fleet load simulation scenario at `agent_count` agents.
/// - `overlapping == false`: independent seams (`seams = max(agent_count, 16)`),
///   disjoint closures scheduled via `@q.select_disjoint_seam_wave`, high evidence
///   cache reuse across unchanged dependencies, low contention.
/// - `overlapping == true`: concentrated shared seams (`seams = 8`) with shared
///   interface hotspots, cross-seam read sets, hotspot leases, mid-flight new callers
///   ("Passes Alone, Fails Together" -> bisection), and semantic replays.
pub fn run_fleet_scenario(
  agent_count : Int,
  overlapping : Bool,
  seed : UInt64,
  toolchain_digest? : String = "",
) -> FleetScaleMetrics {
  let profile = if overlapping { "overlapping_seams" } else { "independent_seams" }
  let seams = if overlapping {
    8
  } else if agent_count < 16 {
    16
  } else {
    agent_count
  }
  let tc = if !toolchain_digest.is_empty() {
    toolchain_digest
  } else {
    match load_default_toolchain_digest() {
      Ok(d) => d
      Err(e) => abort("cannot compute live toolchain digest: \{e}")
    }
  }
  let rng = SimRng::new(seed)

  // Initialize repository definitions (1 per seam) at v1.
  let init_digests : Map[String, String] = Map([])
  for s in 0..<seams {
    init_digests["def:seam_\{s}/fn/main"] = "if:sha256:s\{s}:v1"
  }
  let clock = @rt.ClockService::fake(0L)
  let trace = @rt.TraceService::in_memory()
  let store = @rt.ProjectStore::in_memory("rev:0", init_digests)

  let total_val_compute : Ref[Int64] = { val: 0L }
  let wasted_val_compute : Ref[Int64] = { val: 0L }
  let midflight_bps = if overlapping { 1400 } else { 150 }
  let conflict_replay_fail_bps = if overlapping { 1200 } else { 100 }
  let hotspot_bps = if overlapping { 2500 } else { 0 }
  // Parallel validation worker pool scales with concurrent agents (up to 64 workers);
  // whole-program batch head checks remain serialized on the merge queue!
  let parallel_workers = if agent_count < 64 { agent_count } else { 64 }
  let wall_div = if parallel_workers < 1 { 1L } else { parallel_workers.to_int64() }

  let compiler : @rt.CompilerService = {
    check_package: (_wt, cand_id, pkg, closure_digest) => {
      let dur = (25 + rng.next_int(35)).to_int64()
      let wall = dur / wall_div
      (clock.advance_ms)(if wall < 1L { 1L } else { wall })
      total_val_compute.val = total_val_compute.val + dur
      {
        status: Passed,
        subject_candidate: cand_id,
        closure_digest,
        toolchain_digest: tc,
        receipt_digest: "rcpt:pkg:\{cand_id}:\{pkg}",
        diagnostics: [],
        duration_ms: dur,
      }
    },
    check_whole_program: (_wt, cand_ids, batch_closure_digest) => {
      // Whole-program check runs serialized on the batch head and amortizes across A+B+C!
      let dur = (45 + cand_ids.length() * 15 + rng.next_int(25)).to_int64()
      (clock.advance_ms)(dur)
      total_val_compute.val = total_val_compute.val + dur
      let fails = cand_ids.length() >= 2 && rng.chance_bps(midflight_bps)
      if fails {
        wasted_val_compute.val = wasted_val_compute.val + dur
      }
      {
        status: if fails { Failed } else { Passed },
        subject_candidate: "batch:\{cand_ids.length()}",
        closure_digest: batch_closure_digest,
        toolchain_digest: tc,
        receipt_digest: "rcpt:wp:\{batch_closure_digest}",
        diagnostics: if fails {
          ["mid-flight caller incompatibility on batch head"]
        } else {
          []
        },
        duration_ms: dur,
      }
    },
  }

  let tests : @rt.TestService = {
    run_obligation: (_wt, spec) => {
      let dur = (40 + rng.next_int(80)).to_int64()
      let wall = dur / wall_div
      (clock.advance_ms)(if wall < 1L { 1L } else { wall })
      total_val_compute.val = total_val_compute.val + dur
      // Occasional deterministic test failure / timeout under load
      let fail_bps = if overlapping { 300 } else { 150 }
      let status : @rt.EvidenceStatus = if rng.chance_bps(fail_bps) {
        wasted_val_compute.val = wasted_val_compute.val + dur
        if rng.chance_bps(4000) {
          Timeout
        } else {
          Failed
        }
      } else {
        Passed
      }
      {
        evidence_id: "ev:\{spec.subject_candidate}:\{spec.id}",
        subject_candidate: spec.subject_candidate,
        closure_digest: spec.closure_digest,
        obligation_id: spec.id,
        status,
        verification_method: "moon-test",
        toolchain_digest: tc,
        receipt_digest: "rcpt:test:\{spec.id}",
        duration_ms: dur,
        superseded: false,
      }
    },
  }

  let proofs : @rt.ProofService = {
    run_proof: (_wt, spec) => {
      {
        evidence_id: "ev:proof:\{spec.id}",
        subject_candidate: spec.subject_candidate,
        closure_digest: spec.closure_digest,
        obligation_id: spec.id,
        status: Unsupported,
        verification_method: "moon-prove",
        toolchain_digest: tc,
        receipt_digest: "rcpt:proof",
        duration_ms: 0L,
        superseded: false,
      }
    },
  }

  let processes : @rt.ProcessService = {
    exec: req =>
      @rt.Outcome::Success({
        exit_code: 0,
        stdout: req.program,
        stderr: "",
        duration_ms: 1L,
      }),
  }

  let services : @rt.ValidationServices = {
    store,
    compiler,
    tests,
    proofs,
    processes,
    clock,
    trace,
  }

  let cache = @q.InMemoryEvidenceCache::new()
  // Deterministic replay adapter simulating occasional irreconcilable semantic conflicts.
  let replay_adapter : @q.ReplayAdapter = {
    replay: (cand, new_head_rev, new_head_seq, head_digs, _head_vers) => {
      let replay_dur = (20 + rng.next_int(35)).to_int64()
      (clock.advance_ms)(replay_dur)
      total_val_compute.val = total_val_compute.val + replay_dur
      if rng.chance_bps(conflict_replay_fail_bps) {
        wasted_val_compute.val = wasted_val_compute.val + replay_dur
        ReplayConflict({
          candidate_id: cand.id,
          base_rev: cand.base_rev,
          head_rev: new_head_rev,
          changed_defs: cand.write_defs.copy(),
          reason: "irreconcilable semantic conflict during replay",
        })
      } else {
        let updated : Array[@q.ReadEntry] = []
        for entry in cand.read_set {
          let cur_dig = match head_digs.get(entry.logical_id) {
            Some(d) => d
            None => entry.seen_digest
          }
          updated.push({
            logical_id: entry.logical_id,
            seen_digest: cur_dig,
            seen_version: entry.seen_version + 1,
          })
        }
        Replayed(
          updated,
          "cl:sha256:\{cand.id}:r\{new_head_seq}:g\{cand.generation + 1}",
          cand.write_defs.copy(),
        )
      }
    },
  }

  let cfg = @q.QueueConfig::default(tc)
  let queue = @q.CommitQueue::new(
    cfg,
    services,
    replay_adapter~,
    cache=cache.as_adapter(),
  )

  // Track per-candidate proposal start time, retries, aborts, hotspot contentions, latencies.
  let propose_time : Map[String, Int64] = Map([])
  let latencies : Array[Int64] = []
  let mut proposals = 0
  let mut commits_landed = 0
  let mut aborts = 0
  let mut retries = 0
  let mut replays_succeeded = 0
  let mut replays_conflicted = 0
  let mut hotspot_contentions = 0
  let mut invariant_violations = 0
  let seam_versions : Array[Int] = Array::make(seams, 1)

  // Scale total waves cleanly so 10, 100, and 1,000 concurrent agents each run
  // representative multi-wave concurrent traffic with exact measurements.
  let waves = if agent_count == 10 {
    15
  } else if agent_count == 100 {
    4
  } else {
    2
  }
  let mut next_cand_seq = 0

  for wave in 0..<waves {
    // All `agent_count` agents submit candidate proposals concurrently against the wave's base head!
    let wave_base_rev = queue.head_rev_id
    let wave_base_seq = queue.head_rev_seq
    let wave_head_digests = (store.head_digests)()
    let wave_tasks : Array[@q.SeamTask] = []
    let wave_cands : Array[String] = []
    let wave_seam_idx : Map[String, Int] = Map([])
    let wave_needs_hs : Map[String, Bool] = Map([])

    for a in 0..<agent_count {
      next_cand_seq = next_cand_seq + 1
      let cid = "cand:w\{wave}:a\{a}:\{next_cand_seq}"
      let primary_seam = if overlapping {
        // Zipf-like concentration onto first 3 hot seams + remaining 5 seams
        if rng.chance_bps(6000) {
          rng.next_int(3)
        } else {
          rng.next_int(seams)
        }
      } else {
        a % seams
      }
      let primary_def = "def:seam_\{primary_seam}/fn/main"
      let read_set : Array[@q.ReadEntry] = []
      let dep_closure : Array[String] = [primary_def]
      let seen_d = match wave_head_digests.get(primary_def) {
        Some(d) => d
        None => "if:sha256:s\{primary_seam}:v1"
      }
      read_set.push({
        logical_id: primary_def,
        seen_digest: seen_d,
        seen_version: seam_versions[primary_seam],
      })
      if overlapping && rng.chance_bps(5500) {
        // Cross-seam dependency read (creates realistic read-set conflicts when seam 0 moves!)
        let dep_seam = (primary_seam + 1) % seams
        let dep_def = "def:seam_\{dep_seam}/fn/main"
        let dep_seen = match wave_head_digests.get(dep_def) {
          Some(d) => d
          None => "if:sha256:s\{dep_seam}:v1"
        }
        read_set.push({
          logical_id: dep_def,
          seen_digest: dep_seen,
          seen_version: seam_versions[dep_seam],
        })
        dep_closure.push(dep_def)
      }
      let next_v = seam_versions[primary_seam] + 1
      let write_digests : Map[String, String] = Map([])
      write_digests[primary_def] = "if:sha256:s\{primary_seam}:v\{next_v}:c\{next_cand_seq}"
      let needs_hs = rng.chance_bps(hotspot_bps)
      let needs_leases : Array[String] = if needs_hs {
        ["hotspot:registry"]
      } else {
        []
      }

      // Shared foundation package dependencies (clock, auth, core) + candidate unit test:
      // In independent_seams, leaf edits leave shared foundation interfaces unchanged -> high
      // evidence cache reuse! In overlapping_seams, shared interfaces churn -> lower cache hit rate.
      let shared_core_ver = if overlapping { seam_versions[0] } else { 1 }
      let shared_auth_ver = if overlapping { seam_versions[1 % seams] } else { 1 }
      let cand_closure = "cl:sha256:\{cid}:r\{wave_base_seq}"
      let obligations : Array[@rt.ObligationSpec] = [
        {
          id: "ob:unit:\{primary_seam}",
          kind: UnitTest,
          subject_candidate: cid,
          closure_digest: cand_closure,
          target_pkg: "pkg_\{primary_seam}",
        },
      ]
      // Check 3 shared transitive dependency obligations against the real EvidenceCache!
      let shared_keys : Array[@q.EvidenceCacheKey] = [
        {
          closure_digest: "cl:sha256:foundation:core:v\{shared_core_ver}",
          obligation_id: "ob:foundation:core",
          verification_method: "moon-test",
          toolchain_digest: tc,
        },
        {
          closure_digest: "cl:sha256:foundation:auth:v\{shared_auth_ver}",
          obligation_id: "ob:foundation:auth",
          verification_method: "moon-test",
          toolchain_digest: tc,
        },
        {
          closure_digest: "cl:sha256:dep_seam_\{primary_seam}:\{seen_d}",
          obligation_id: "ob:dep_check:\{primary_seam}",
          verification_method: "moon-test",
          toolchain_digest: tc,
        },
      ]
      for dep_cache_key in shared_keys {
        match (cache.as_adapter().lookup)(dep_cache_key) {
          Ok(Some(_)) => {
            queue.metrics.cache_hits = queue.metrics.cache_hits + 1
            (clock.advance_ms)(1L)
          }
          _ => {
            queue.metrics.cache_misses = queue.metrics.cache_misses + 1
            let dur = (25 + rng.next_int(30)).to_int64()
            let wall = dur / wall_div
            (clock.advance_ms)(if wall < 1L { 1L } else { wall })
            total_val_compute.val = total_val_compute.val + dur
            ignore(
              (cache.as_adapter().put)(dep_cache_key, {
                evidence_id: "ev:dep:\{dep_cache_key.closure_digest}",
                subject_candidate: cid,
                closure_digest: dep_cache_key.closure_digest,
                obligation_id: dep_cache_key.obligation_id,
                status: Passed,
                verification_method: "moon-test",
                toolchain_digest: tc,
                receipt_digest: "rcpt:dep",
                duration_ms: dur,
                superseded: false,
              }),
            )
          }
        }
      }

      let spec : @q.CandidateSpec = {
        id: cid,
        quint_id: None,
        base_rev: wave_base_rev,
        base_seq: wave_base_seq,
        read_set,
        write_defs: [primary_def],
        write_def_ids: [],
        write_digests,
        touched_seams: dep_closure,
        needs_leases,
        obligations,
        fallback_ratio: 0.0,
        is_large_change: overlapping && rng.chance_bps(500),
        is_revert: false,
        revert_target_rev: None,
        revert_target_seq: 0,
        alone_valid: true,
        closure_digest: cand_closure,
      }
      match queue.propose(spec) {
        Ok(_) => {
          proposals = proposals + 1
          propose_time[cid] = (clock.now_ms)()
          wave_cands.push(cid)
          wave_seam_idx[cid] = primary_seam
          wave_needs_hs[cid] = needs_hs
          wave_tasks.push({
            task_id: "t:\{cid}",
            candidate_id: cid,
            dependency_closure: dep_closure,
            estimated_build_ms: (40 + rng.next_int(80)).to_int64(),
            is_large_change: spec.is_large_change,
            hotspots: needs_leases,
          })
        }
        Err(_) => aborts = aborts + 1
      }
    }

    // Drain wave candidates in seam-aware batches (prioritizing disjoint seams!).
    let remaining_tasks = wave_tasks.copy()
    let mut drain_guard = 0
    while !remaining_tasks.is_empty() && drain_guard < agent_count + 32 {
      drain_guard = drain_guard + 1
      let batch_tasks = @q.select_disjoint_seam_wave(remaining_tasks, 3)
      if batch_tasks.is_empty() {
        break
      }
      // Remove chosen batch from remaining_tasks.
      let chosen_ids : Map[String, Bool] = Map([])
      for t in batch_tasks {
        chosen_ids[t.candidate_id] = true
      }
      let next_rem : Array[@q.SeamTask] = []
      for t in remaining_tasks {
        if chosen_ids.get(t.candidate_id) is None {
          next_rem.push(t)
        }
      }
      remaining_tasks.clear()
      for t in next_rem {
        remaining_tasks.push(t)
      }

      // Process each candidate in the scheduled seam wave:
      // lease -> validate -> read-set check / replay -> enqueue!
      for t in batch_tasks {
        let cid = t.candidate_id
        let needs_hs = match wave_needs_hs.get(cid) {
          Some(b) => b
          None => false
        }
        if needs_hs {
          match queue.acquire_lease(cid, "hotspot:registry", ttl_ms=10000L) {
            Ok(_) => ()
            Err(_) => {
              hotspot_contentions = hotspot_contentions + 1
              retries = retries + 1
              // Wait briefly until current lease releases (simulated backoff)
              (clock.advance_ms)(15L)
              ignore(queue.leases.reap_expired((clock.now_ms)()))
              match queue.acquire_lease(cid, "hotspot:registry", ttl_ms=10000L) {
                Ok(_) => ()
                Err(_) => {
                  aborts = aborts + 1
                  ignore(
                    queue.cancel_candidate(
                      cid,
                      TimedOut(10000L),
                    ),
                  )
                  continue
                }
              }
            }
          }
        }

        // Validate candidate (may hit read-set conflict before enqueue -> replay up to 2x)
        let mut attempts = 0
        let mut enqueued = false
        while attempts < 3 && !enqueued {
          attempts = attempts + 1
          match queue.candidates.get(cid) {
            Some(c) if c.status == Proposed => {
              // Ensure obligation closure matches current generation closure!
              for idx in 0..<c.obligations.length() {
                let ob = c.obligations[idx]
                c.obligations[idx] = {
                  ..ob,
                  closure_digest: c.closure_digest,
                }
              }
              match queue.validate_candidate(cid) {
                Ok(_) => ()
                Err(_) => {
                  aborts = aborts + 1
                  break
                }
              }
            }
            _ => ()
          }
          match queue.enqueue_candidate(cid) {
            Ok(_) => enqueued = true
            Err(@q.QueueError::ReadSetStale(_, _)) => {
              retries = retries + 1
              match queue.replay_candidate(cid) {
                Ok(_) => replays_succeeded = replays_succeeded + 1
                Err(_) => {
                  replays_conflicted = replays_conflicted + 1
                  aborts = aborts + 1
                  break
                }
              }
            }
            Err(_) => {
              aborts = aborts + 1
              break
            }
          }
        }
      }

      // Run speculative batch validation, atomic publish, and automatic bisection!
      let landed = queue.process_speculative_wave()
      let land_ts = (clock.now_ms)()
      for rec in landed {
        commits_landed = commits_landed + 1
        match wave_seam_idx.get(rec.cand_id) {
          Some(s_idx) => seam_versions[s_idx] = seam_versions[s_idx] + 1
          None => ()
        }
        match propose_time.get(rec.cand_id) {
          Some(start_ts) => {
            let lat = land_ts - start_ts
            latencies.push(if lat < 0L { 0L } else { lat })
          }
          None => ()
        }
      }

      // Handle any candidates ejected back to Proposed by bisection (1 bounded retry!)
      for t in batch_tasks {
        let cid = t.candidate_id
        match queue.candidates.get(cid) {
          Some(c) if c.status == Proposed => {
            retries = retries + 1
            // Replay if stale, re-validate, enqueue & land alone
            if !queue.read_set_matches_head(c) {
              match queue.replay_candidate(cid) {
                Ok(_) => replays_succeeded = replays_succeeded + 1
                Err(_) => {
                  replays_conflicted = replays_conflicted + 1
                  aborts = aborts + 1
                  continue
                }
              }
            }
            match queue.candidates.get(cid) {
              Some(c2) if c2.status == Proposed => {
                for idx in 0..<c2.obligations.length() {
                  let ob = c2.obligations[idx]
                  c2.obligations[idx] = {
                    ..ob,
                    closure_digest: c2.closure_digest,
                  }
                }
                match queue.validate_candidate(cid) {
                  Ok(_) =>
                    match queue.enqueue_candidate(cid) {
                      Ok(_) => {
                        let landed2 = queue.process_speculative_wave()
                        let ts2 = (clock.now_ms)()
                        for rec in landed2 {
                          commits_landed = commits_landed + 1
                          match wave_seam_idx.get(rec.cand_id) {
                            Some(s_idx) =>
                              seam_versions[s_idx] = seam_versions[s_idx] + 1
                            None => ()
                          }
                          match propose_time.get(rec.cand_id) {
                            Some(start_ts) => {
                              let lat = ts2 - start_ts
                              latencies.push(if lat < 0L { 0L } else { lat })
                            }
                            None => ()
                          }
                        }
                      }
                      Err(_) => aborts = aborts + 1
                    }
                  Err(_) => aborts = aborts + 1
                }
              }
              _ => ()
            }
          }
          _ => ()
        }
      }
    }

    // Verify all 5 global commit invariants at the end of EVERY wave!
    let invs = queue.check_invariants()
    if !invs.is_empty() {
      invariant_violations = invariant_violations + invs.length()
    }
  }

  let sim_duration_ms = (clock.now_ms)()
  build_fleet_metrics(
    agent_count,
    profile,
    seams,
    sim_duration_ms,
    seed,
    proposals,
    commits_landed,
    aborts,
    retries,
    replays_succeeded,
    replays_conflicted,
    queue.metrics.bisections,
    hotspot_contentions,
    queue.metrics.cache_hits,
    queue.metrics.cache_misses,
    total_val_compute.val,
    wasted_val_compute.val,
    latencies,
    invariant_violations,
  )
}

///|
/// Execute the full M7 Fleet Load Test across 10, 100, and 1,000 concurrent agents
/// for both independent seams and overlapping seams, binding the live `ToolchainDigest`
/// computed dynamically from `toolchain.lock` at runtime.
pub fn run_full_m7_fleet_load(
  base_seed : UInt64,
  toolchain_digest? : String = "",
  lock_path? : String = "",
) -> FleetLoadReport {
  let tc = if !toolchain_digest.is_empty() {
    toolchain_digest
  } else {
    match load_default_toolchain_digest(lock_path~) {
      Ok(d) => d
      Err(e) => abort("cannot compute live toolchain digest: \{e}")
    }
  }
  let scales = [10, 100, 1000]
  let scenarios : Array[FleetScaleMetrics] = []
  let mut idx = 0
  for n in scales {
    scenarios.push(
      run_fleet_scenario(
        n,
        false,
        splitmix64_mix(base_seed + idx.to_uint64()),
        toolchain_digest=tc,
      ),
    )
    idx = idx + 1
    scenarios.push(
      run_fleet_scenario(
        n,
        true,
        splitmix64_mix(base_seed + idx.to_uint64()),
        toolchain_digest=tc,
      ),
    )
    idx = idx + 1
  }
  { schema: "moonbit-fleet-load-report/1", toolchain_digest: tc, scenarios }
}

///|
pub fn fleet_load_report_to_json(report : FleetLoadReport) -> Json {
  let arr : Array[Json] = []
  for s in report.scenarios {
    arr.push(fleet_metrics_to_json(s))
  }
  let root : Map[String, Json] = Map([])
  root["schema"] = Json::string(report.schema)
  root["toolchain_digest"] = Json::string(report.toolchain_digest)
  root["scenarios"] = Json::array(arr)
  Json::object(root)
}
