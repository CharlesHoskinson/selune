///|
test "prng exact seed reproducibility and independence" {
  let a = @agentic_sim.SimRng::new(0xDEADBEEFCAFEBABEUL)
  let b = @agentic_sim.SimRng::new(0xDEADBEEFCAFEBABEUL)
  let c = @agentic_sim.SimRng::new(0xDEADBEEFCAFEBABFUL)
  let mut same_ab = true
  let mut diff_ac = false
  for _ in 0..<1000 {
    let va = a.next_u64()
    let vb = b.next_u64()
    let vc = c.next_u64()
    if va != vb {
      same_ab = false
    }
    if va != vc {
      diff_ac = true
    }
  }
  assert_true(same_ab)
  assert_true(diff_ac)
  assert_eq(a.draw_count(), 1000UL)
}

///|
test "sim scheduler deterministic reordering reproduces identically" {
  let run_once = (seed : UInt64) => {
    let rng = @agentic_sim.SimRng::new(seed)
    let stats = @agentic_sim.SimFaultStats::new()
    let sched : @agentic_sim.SimScheduler[Int] = @agentic_sim.SimScheduler::new()
    for i in 0..<20 {
      sched.enqueue(i)
    }
    let out : Array[Int] = []
    while !sched.is_empty() {
      match sched.next_event(rng, 5000, stats) {
        Some(x) => out.push(x)
        None => break
      }
    }
    (out, stats.reorders)
  }
  let (o1, r1) = run_once(42UL)
  let (o2, r2) = run_once(42UL)
  assert_eq(o1, o2)
  assert_eq(r1, r2)
  assert_true(r1 > 0)
}

///|
test "sim env deterministic fault injection via ValidationServices" {
  let run_env = (seed : UInt64) => {
    let digests : Map[String, String] = { "def:1": "v1", "def:2": "v1" }
    let env = @agentic_sim.SimEnv::new(
      seed,
      "rev:0",
      digests,
      "tc:sha256:test",
      @agentic_sim.FaultConfig::adversarial(),
    )
    let wt = match (env.store.create_worktree)("cand:1", "rev:0") {
      Ok(h) => h
      Err(_) => abort("worktree creation failed")
    }
    let statuses : Array[@rt.EvidenceStatus] = []
    for i in 0..<40 {
      let v = (env.services.tests.run_obligation)(wt, {
        id: "ob:\{i}",
        kind: UnitTest,
        subject_candidate: "cand:1",
        closure_digest: "cl:1",
        target_pkg: "pkg",
      })
      statuses.push(v.status)
    }
    let wp = (env.services.compiler.check_whole_program)(
      wt,
      ["cand:1", "cand:2"],
      "cl:batch",
    )
    (statuses, wp.status, (env.clock.now_ms)(), env.stats)
  }
  let (s1, w1, t1, st1) = run_env(999UL)
  let (s2, w2, t2, st2) = run_env(999UL)
  assert_eq(s1, s2)
  assert_eq(w1, w2)
  assert_eq(t1, t2)
  assert_eq(st1, st2)
  assert_true(
    st1.worker_crashes + st1.test_timeouts + st1.stale_evidence_attacks > 0,
  )
}

///|
test "itf parser decodes real Quint commit_queue initial state and bigint" {
  let sample =
    #|{
    #|  "#meta": { "format": "ITF", "format-description": "https://apalache.informal.systems/docs/adr/015adr-trace.html" },
    #|  "states": [
    #|    {
    #|      "#meta": { "index": 0 },
    #|      "mbt::actionTaken": "init",
    #|      "mbt::nondetPicks": {
    #|        "candId": { "tag": "None", "value": { "#tup": [] } }
    #|      },
    #|      "headRev": { "#bigint": "0" },
    #|      "history": [{ "#bigint": "0" }],
    #|      "prevHistoryLen": { "#bigint": "1" },
    #|      "headVersions": { "#map": [[{ "#bigint": "1" }, { "#bigint": "1" }], [{ "#bigint": "2" }, { "#bigint": "1" }]] },
    #|      "revWholeProgramOk": { "#map": [[{ "#bigint": "0" }, true]] },
    #|      "candidates": {
    #|        "#map": [
    #|          [{ "#bigint": "1" }, {
    #|            "status": { "tag": "Idle", "value": { "#tup": [] } },
    #|            "baseRev": { "#bigint": "0" },
    #|            "readSet": { "#map": [[{ "#bigint": "1" }, { "#bigint": "0" }], [{ "#bigint": "2" }, { "#bigint": "0" }]] },
    #|            "writeDefs": { "#set": [] },
    #|            "needsLease": { "#set": [] },
    #|            "generation": { "#bigint": "0" },
    #|            "closureDigest": { "#bigint": "0" },
    #|            "evidenceValid": false,
    #|            "evidenceClosure": { "#bigint": "0" },
    #|            "aloneValid": false,
    #|            "isRevert": false,
    #|            "revertTargetRev": { "#bigint": "0" }
    #|          }]
    #|        ]
    #|      },
    #|      "queue": [],
    #|      "specResults": {
    #|        "#map": [
    #|          [{ "#bigint": "1" }, { "tag": "SpecPending", "value": { "#tup": [] } }],
    #|          [{ "#bigint": "2" }, { "tag": "SpecPending", "value": { "#tup": [] } }],
    #|          [{ "#bigint": "3" }, { "tag": "SpecPending", "value": { "#tup": [] } }]
    #|        ]
    #|      },
    #|      "leases": { "#map": [[{ "#bigint": "1" }, { "#bigint": "0" }]] },
    #|      "acceptedCommits": [],
    #|      "committedSet": { "#set": [{ "#bigint": "0" }] },
    #|      "committedCandIds": { "#set": [] },
    #|      "cancelledCands": { "#set": [] },
    #|      "supersededRevs": { "#set": [] }
    #|    }
    #|  ]
    #|}
  let trace = match @agentic_sim.parse_itf(sample) {
    Ok(t) => t
    Err(e) => abort("parse_itf failed: \{@debug.to_string(e)}")
  }
  assert_eq(trace.states.length(), 1)
  assert_eq(trace.states[0].action, "init")
  let snap = match @agentic_sim.decode_commit_queue_snapshot(trace.states[0].value) {
    Ok(s) => s
    Err(e) => abort("decode_commit_queue_snapshot failed: \{e}")
  }
  assert_eq(snap.head_rev, 0)
  assert_eq(snap.head_d1, 1)
  assert_eq(snap.head_d2, 1)
  assert_eq(snap.candidates.length(), 1)
  assert_eq(snap.candidates[0].status, "Idle")
  assert_eq(snap.spec_1, "SpecPending")
}

///|
test "metrics percentile p50 and p95 computation" {
  let samples : Array[Int64] = []
  for i in 1..<=100 {
    samples.push(i.to_int64() * 10L)
  }
  assert_eq(@agentic_sim.percentile_i64(samples, 50), 500L)
  assert_eq(@agentic_sim.percentile_i64(samples, 95), 950L)
  assert_eq(@agentic_sim.percentile_i64(samples, 100), 1000L)
}

///|
test "itf decoder parses all 33 real Quint commit_queue traces cleanly" {
  let root = match @agentic_sim.resolve_repo_root() {
    Ok(r) => r
    Err(e) => abort("resolve_repo_root failed: \{e}")
  }
  let dir = "\{root}/spec/traces"
  let entries = @fs.read_dir(dir) catch {
    err => abort("read_dir failed: \{@debug.to_string(err)}")
  }
  let mut trace_count = 0
  let mut state_count = 0
  for name in entries {
    if name.has_suffix(".itf.json") &&
      (name.has_prefix("trace_") || name.has_prefix("witness_")) {
      let path = "\{dir}/\{name}"
      let text = @fs.read_file_to_string(path) catch {
        err => abort("read_file failed for \{path}: \{@debug.to_string(err)}")
      }
      let trace = match @agentic_sim.parse_itf(text) {
        Ok(t) => t
        Err(e) =>
          abort("parse_itf failed for \{name}: \{@debug.to_string(e)}")
      }
      for st in trace.states {
        let snap = match @agentic_sim.decode_commit_queue_snapshot(st.value) {
          Ok(s) => s
          Err(e) =>
            abort("decode_commit_queue_snapshot failed for \{name}[\{st.index}]: \{e}")
        }
        assert_eq(snap.candidates.length(), 3)
        assert_true(snap.history.length() >= 1)
        state_count = state_count + 1
      }
      trace_count = trace_count + 1
    }
  }
  assert_eq(trace_count, 34)
  assert_true(state_count >= 200)
}
