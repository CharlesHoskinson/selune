///|
fn abs_f64(x : Double) -> Double {
  if x < 0.0 {
    -x
  } else {
    x
  }
}

///|
fn max_stereo_diff(
  a_l : FixedArray[Double],
  a_r : FixedArray[Double],
  b_l : FixedArray[Double],
  b_r : FixedArray[Double],
) -> Double {
  let mut max_d = 0.0
  for i in 0..<a_l.length() {
    let dl = abs_f64(a_l[i] - b_l[i])
    let dr = abs_f64(a_r[i] - b_r[i])
    if dl > max_d {
      max_d = dl
    }
    if dr > max_d {
      max_d = dr
    }
  }
  max_d
}

///|
fn stereo_peak(l : FixedArray[Double], r : FixedArray[Double]) -> Double {
  let mut pk = 0.0
  for i in 0..<l.length() {
    let al = abs_f64(l[i])
    let ar = abs_f64(r[i])
    if al > pk {
      pk = al
    }
    if ar > pk {
      pk = ar
    }
  }
  pk
}

///|
fn make_dense_arpeggio_events() -> Array[@graph.TimedEvent] {
  let notes : Array[(Int64, Int32, Double, @graph.PriorityClass, Int32, Double)] = [
    (0L, 36, 65.406, @graph.PriorityClass::BassRoot, -1, 0.0),
    (17L, 48, 130.813, @graph.PriorityClass::Normal, -1, -0.4),
    (63L, 55, 195.998, @graph.PriorityClass::Normal, -1, 0.4),
    (127L, 60, 261.626, @graph.PriorityClass::Normal, 1, -0.2),
    (131L, 64, 329.628, @graph.PriorityClass::Normal, -1, 0.2),
    (250L, 67, 391.995, @graph.PriorityClass::Normal, 1, -0.5),
    (311L, 71, 493.883, @graph.PriorityClass::Normal, -1, 0.5),
    (389L, 72, 523.251, @graph.PriorityClass::MelodyTop, -1, 0.1),
    (509L, 52, 164.814, @graph.PriorityClass::Normal, -1, -0.3),
    (513L, 59, 246.942, @graph.PriorityClass::Normal, -1, 0.3),
    (641L, 62, 293.665, @graph.PriorityClass::Percussion, 2, -0.1),
    (769L, 69, 440.0, @graph.PriorityClass::Normal, 2, 0.25),
  ]
  let events : Array[@graph.TimedEvent] = []
  for item in notes {
    let (frame, note, freq_hz, priority, cut_group, pan) = item
    events.push({
      frame,
      payload: @graph.EventPayload::NoteOn(
        note~,
        channel=0,
        velocity=0.75,
        freq_hz~,
        duration_frames=400L,
        release_frames=180,
        priority~,
        cut_group~,
        pan~,
      ),
    })
  }
  events.push({
    frame: 917L,
    payload: @graph.EventPayload::NoteOff(note=72, channel=0),
  })
  events.sort_by((a, b) => a.frame.compare(b.frame))
  events
}

///|
test "WM-015 acceptance: acyclic synth-filter-orbit-master compiles with PDC, SumOp and non-aliasing buffers" {
  let g = @graph.AudioGraphBuilder::new()
  let synth_a = g.add_node(
    key=@graph.NodeKey(1UL),
    name="synth_a",
    inputs=0,
    outputs=2,
  )
  let synth_b = g.add_node(
    key=@graph.NodeKey(2UL),
    name="synth_b",
    inputs=0,
    outputs=2,
  )
  let filter = g.add_node(
    key=@graph.NodeKey(3UL),
    name="filter",
    inputs=2,
    outputs=2,
    supports_in_place=true,
  )
  let fx_delay = g.add_node(
    key=@graph.NodeKey(4UL),
    name="fx_delay",
    inputs=2,
    outputs=2,
    latency_frames=12,
  )
  let orbit = g.add_node(
    key=@graph.NodeKey(5UL),
    name="orbit_mix",
    inputs=2,
    outputs=2,
  )
  let master = g.add_node(
    key=@graph.NodeKey(6UL),
    name="master",
    inputs=2,
    outputs=2,
  )
  // synth_a -> filter -> orbit (direct) AND synth_a -> fx_delay (latency=12) -> orbit (fan-in!)
  // synth_b -> orbit (fan-in!)
  g.connect(src_node=synth_a, src_port=0, dst_node=filter, dst_port=0)
  g.connect(src_node=synth_a, src_port=1, dst_node=filter, dst_port=1)
  g.connect(src_node=synth_a, src_port=0, dst_node=fx_delay, dst_port=0)
  g.connect(src_node=synth_a, src_port=1, dst_node=fx_delay, dst_port=1)
  g.connect(src_node=filter, src_port=0, dst_node=orbit, dst_port=0)
  g.connect(src_node=filter, src_port=1, dst_node=orbit, dst_port=1)
  g.connect(src_node=fx_delay, src_port=0, dst_node=orbit, dst_port=0)
  g.connect(src_node=fx_delay, src_port=1, dst_node=orbit, dst_port=1)
  g.connect(src_node=synth_b, src_port=0, dst_node=orbit, dst_port=0)
  g.connect(src_node=synth_b, src_port=1, dst_node=orbit, dst_port=1)
  g.connect(src_node=orbit, src_port=0, dst_node=master, dst_port=0)
  g.connect(src_node=orbit, src_port=1, dst_node=master, dst_port=1)

  let sched = g.compile(block_frames=64, version=1L)
  assert_eq(sched.steps().length(), 6)
  assert_true(sched.verify_topological_order(g.edges()))
  assert_true(sched.verify_non_aliasing())
  assert_true(sched.num_buffers() > 0)
  assert_eq(sched.arena_len(), sched.num_buffers() * 64)

  // Verify fan-in SumOps on orbit_mix (3 producers per stereo channel) and PDC on filter (12 frames).
  let mut found_orbit_sums = 0
  let mut filter_pdc = -1
  for step in sched.steps() {
    if step.node_id == filter {
      filter_pdc = step.pdc_delay_frames
    }
    if step.node_id == orbit {
      found_orbit_sums = step.sum_ops.length()
      assert_eq(step.sum_ops[0].inputs.length(), 3)
      // Write distinct markers to the 3 producer buffers and verify SumOp mixes accurately.
      for idx in 0..<3 {
        sched.write_sample(step.sum_ops[0].inputs[idx], 0, (idx + 1).to_double())
      }
      sched.execute_sum_ops(step, 4)
      let mixed = sched.read_sample(step.sum_ops[0].output, 0)
      assert_true(abs_f64(mixed - 6.0) < 1.0e-12)
    }
  }
  assert_eq(found_orbit_sums, 2)
  assert_eq(filter_pdc, 12)
}

///|
test "WM-015 acceptance: serial in-place FX chain reuses minimal scratch buffers" {
  let g = @graph.AudioGraphBuilder::new()
  let src = g.add_node(key=@graph.NodeKey(10UL), name="src", inputs=0, outputs=1)
  let mut prev = src
  for i in 1..<=6 {
    let fx = g.add_node(
      key=@graph.NodeKey((10 + i).to_uint64()),
      name="fx",
      inputs=1,
      outputs=1,
      supports_in_place=true,
    )
    g.connect(src_node=prev, src_port=0, dst_node=fx, dst_port=0)
    prev = fx
  }
  let sink = g.add_node(
    key=@graph.NodeKey(99UL),
    name="sink",
    inputs=1,
    outputs=0,
  )
  g.connect(src_node=prev, src_port=0, dst_node=sink, dst_port=0)

  let sched = g.compile(block_frames=64)
  assert_true(sched.verify_topological_order(g.edges()))
  assert_true(sched.verify_non_aliasing())
  // All 7 serial edges coalesce onto a single reusable physical buffer!
  assert_eq(sched.num_buffers(), 1)
}

///|
test "WM-015 acceptance: cyclic mutation A -> B -> A rejected with ZeroDelayCycle preserving prior schedule" {
  // Valid initial graph v1.
  let valid = @graph.AudioGraphBuilder::new()
  let a1 = valid.add_node(key=@graph.NodeKey(1UL), name="a", inputs=1, outputs=1)
  let b1 = valid.add_node(key=@graph.NodeKey(2UL), name="b", inputs=1, outputs=1)
  valid.connect(src_node=a1, src_port=0, dst_node=b1, dst_port=0)
  let sched1 = valid.compile(block_frames=64, version=1L)
  let engine = @graph.LiveGraphEngine::new(sched1)

  // Candidate cyclic mutation A -> B -> A (Direct edges, no positive delay).
  let cyclic = @graph.AudioGraphBuilder::new()
  let a2 = cyclic.add_node(key=@graph.NodeKey(1UL), name="a", inputs=1, outputs=1)
  let b2 = cyclic.add_node(key=@graph.NodeKey(2UL), name="b", inputs=1, outputs=1)
  cyclic.connect(src_node=a2, src_port=0, dst_node=b2, dst_port=0)
  cyclic.connect(src_node=b2, src_port=0, dst_node=a2, dst_port=0)

  let res : Result[Int64, @graph.GraphError] = Ok(
    engine.submit_graph(cyclic, block_frames=64),
  ) catch {
    e => Err(e)
  }
  assert_eq(res, Err(@graph.GraphError::ZeroDelayCycle))
  assert_eq(engine.rejected_submissions(), 1L)
  assert_eq(engine.active_version(), 1L)
  assert_eq(engine.apply_pending_commands(), 0)
  assert_true(engine.active_schedule().verify_non_aliasing())

  // Zero-delay feedback edge must also be rejected immediately.
  let bad_fb = @graph.AudioGraphBuilder::new()
  let n0 = bad_fb.add_node(key=@graph.NodeKey(7UL), name="n0", inputs=1, outputs=1)
  let fb_res : Result[Unit, @graph.GraphError] = Ok(
    bad_fb.connect(
      src_node=n0,
      src_port=0,
      dst_node=n0,
      dst_port=0,
      kind=@graph.EdgeKind::Feedback(delay_frames=0),
    ),
  ) catch {
    e => Err(e)
  }
  assert_eq(fb_res, Err(@graph.GraphError::ZeroDelayCycle))
}

///|
test "WM-015 acceptance: explicit positive-delay feedback edge breaks cycle cleanly" {
  let g = @graph.AudioGraphBuilder::new()
  let mix = g.add_node(key=@graph.NodeKey(1UL), name="mix", inputs=1, outputs=1)
  let flt = g.add_node(key=@graph.NodeKey(2UL), name="flt", inputs=1, outputs=1)
  g.connect(src_node=mix, src_port=0, dst_node=flt, dst_port=0)
  g.connect(
    src_node=flt,
    src_port=0,
    dst_node=mix,
    dst_port=0,
    kind=@graph.EdgeKind::Feedback(delay_frames=128),
  )
  let sched = g.compile(block_frames=64)
  assert_true(sched.verify_topological_order(g.edges()))
  assert_true(sched.verify_non_aliasing())
  assert_eq(sched.feedback_taps().length(), 1)
  assert_eq(sched.feedback_taps()[0].delay_frames, 128)
}

///|
test "WM-015 negative control: cyclic edge set fails verify_topological_order" {
  let g = @graph.AudioGraphBuilder::new()
  let a = g.add_node(key=@graph.NodeKey(1UL), name="a", inputs=1, outputs=1)
  let b = g.add_node(key=@graph.NodeKey(2UL), name="b", inputs=1, outputs=1)
  g.connect(src_node=a, src_port=0, dst_node=b, dst_port=0)
  let sched = g.compile(block_frames=64)
  // Construct a defective edge list introducing a back-edge B -> A.
  let defective_edges : Array[@graph.EdgeSpec] = [
    {
      src_node: a,
      src_port: 0,
      dst_node: b,
      dst_port: 0,
      kind: @graph.EdgeKind::Direct,
    },
    {
      src_node: b,
      src_port: 0,
      dst_node: a,
      dst_port: 0,
      kind: @graph.EdgeKind::Direct,
    },
  ]
  assert_false(sched.verify_topological_order(defective_edges))
}

///|
test "WM-016 acceptance: priority-aware voice stealing protects BassRoot and prefers releasing voices" {
  let pool = @graph.VoicePool::new(
    max_polyphony=3,
    fade_reserve=2,
    sample_rate=48000.0,
  )
  // Raised-cosine curve endpoints and midpoint check.
  assert_true(abs_f64(pool.raised_cosine_gain(0) - 1.0) < 1.0e-12)
  assert_true(abs_f64(pool.raised_cosine_gain(120) - 0.5) < 1.0e-9)
  assert_true(abs_f64(pool.raised_cosine_gain(240) - 0.0) < 1.0e-12)

  // Fill 3 active slots: BassRoot (36), Normal (60), Normal (64).
  let bass_slot = pool.note_on(
    frame=0L,
    note=36,
    freq_hz=65.4,
    priority=@graph.PriorityClass::BassRoot,
  )
  let n1_slot = pool.note_on(
    frame=10L,
    note=60,
    freq_hz=261.6,
    priority=@graph.PriorityClass::Normal,
  )
  let n2_slot = pool.note_on(
    frame=20L,
    note=64,
    freq_hz=329.6,
    priority=@graph.PriorityClass::Normal,
  )
  // Put note 64 into Release so steal policy prefers it over both BassRoot and held Normal.
  pool.note_off(frame=30L, note=64)
  assert_eq(pool.slot(n2_slot).stage, @graph.VoiceStage::Release)

  // 4th onset must steal n2_slot (releasing) into StealFade and keep BassRoot & n1 active.
  let _ = pool.note_on(
    frame=40L,
    note=67,
    freq_hz=392.0,
    priority=@graph.PriorityClass::MelodyTop,
  )
  assert_true(pool.invariants_hold())
  assert_eq(pool.active_voices(), 3)
  assert_eq(pool.fading_voices(), 1)
  assert_eq(pool.slot(n2_slot).stage, @graph.VoiceStage::StealFade)
  assert_true(pool.slot(bass_slot).stage != @graph.VoiceStage::StealFade)
  assert_true(pool.slot(n1_slot).stage != @graph.VoiceStage::StealFade)

  // 5th onset must steal n1_slot (Normal) rather than BassRoot or MelodyTop!
  let _ = pool.note_on(
    frame=50L,
    note=72,
    freq_hz=523.25,
    priority=@graph.PriorityClass::Normal,
  )
  assert_true(pool.invariants_hold())
  assert_eq(pool.slot(n1_slot).stage, @graph.VoiceStage::StealFade)
  assert_true(pool.slot(bass_slot).stage != @graph.VoiceStage::StealFade)
  assert_eq(pool.active_voices(), 3)
  assert_eq(pool.fading_voices(), 2)
  assert_eq(pool.total_busy_voices(), 5)

  // Saturate further beyond fade_reserve: pool capacity invariant must still hold strictly!
  for k in 0..<10 {
    let _ = pool.note_on(
      frame=(60 + k * 5).to_int64(),
      note=74 + k,
      freq_hz=587.0 + k.to_double() * 20.0,
    )
    assert_true(pool.invariants_hold())
    assert_true(pool.active_voices() <= 3)
    assert_true(pool.total_busy_voices() <= 5)
  }
}

///|
test "WM-016 acceptance: dense arpeggio block-size invariance across 1, 64, 128, and 512 frames" {
  let events = make_dense_arpeggio_events()
  let total_frames = 1536
  let slicer = @graph.BlockSlicer::new(max_block_frames=1024)

  // Ground truth at block_size = 1.
  let pool_ref = @graph.VoicePool::new(
    max_polyphony=4,
    fade_reserve=3,
    sample_rate=48000.0,
  )
  let (ref_l, ref_r) = @graph.render_timeline_sliced(
    pool_ref,
    slicer,
    events,
    total_frames~,
    block_size=1,
  )
  assert_true(pool_ref.invariants_hold())
  assert_true(pool_ref.peak_busy_voices() <= 7)
  assert_true(pool_ref.steal_count() >= 5L)
  assert_true(stereo_peak(ref_l, ref_r) > 0.2)

  // Compare block_size = 64, 128, 512 against block_size = 1.
  for bsz in [64, 128, 512] {
    let pool = @graph.VoicePool::new(
      max_polyphony=4,
      fade_reserve=3,
      sample_rate=48000.0,
    )
    let (out_l, out_r) = @graph.render_timeline_sliced(
      pool,
      slicer,
      events,
      total_frames~,
      block_size=bsz,
    )
    assert_true(pool.invariants_hold())
    assert_true(pool.peak_busy_voices() <= 7)
    let diff = max_stereo_diff(ref_l, ref_r, out_l, out_r)
    assert_true(diff < 1.0e-6)
  }
}

///|
test "WM-016 negative control: quantizing mid-block onsets to block start exceeds 1e-5 error" {
  let events = make_dense_arpeggio_events()
  let total_frames = 1536
  let slicer = @graph.BlockSlicer::new(max_block_frames=1024)

  let pool_ref = @graph.VoicePool::new(
    max_polyphony=4,
    fade_reserve=3,
    sample_rate=48000.0,
  )
  let (ref_l, ref_r) = @graph.render_timeline_sliced(
    pool_ref,
    slicer,
    events,
    total_frames~,
    block_size=1,
  )

  // Defective quantized renderer: snaps all event timestamps within a 512-frame block to block_start.
  let quantized : Array[@graph.TimedEvent] = []
  for ev in events {
    let snapped = (ev.frame / 512L) * 512L
    quantized.push({ frame: snapped, payload: ev.payload })
  }
  let pool_bad = @graph.VoicePool::new(
    max_polyphony=4,
    fade_reserve=3,
    sample_rate=48000.0,
  )
  let (bad_l, bad_r) = @graph.render_timeline_sliced(
    pool_bad,
    slicer,
    quantized,
    total_frames~,
    block_size=512,
  )
  let diff = max_stereo_diff(ref_l, ref_r, bad_l, bad_r)
  assert_true(diff > 1.0e-5)
}

///|
test "CommandRing wait-free SPSC FIFO, capacity bounds, and wraparound" {
  let ring : @graph.CommandRing[Int32] = @graph.CommandRing::new(4)
  assert_true(ring.is_empty())
  assert_eq(ring.capacity(), 4)
  assert_eq(ring.available_write(), 4)

  assert_true(ring.try_push(10))
  assert_true(ring.try_push(20))
  assert_true(ring.try_push(30))
  assert_true(ring.try_push(40))
  assert_true(ring.is_full())
  assert_false(ring.try_push(50))

  assert_eq(ring.try_pop(), Some(10))
  assert_eq(ring.try_pop(), Some(20))
  assert_eq(ring.len(), 2)

  // Wrap around repeatedly and verify strict FIFO ordering.
  for round in 0..<25 {
    let base = 100 + round * 2
    assert_true(ring.try_push(base))
    assert_true(ring.try_push(base + 1))
    assert_true(ring.is_full())
    let _ = ring.try_pop()
    let _ = ring.try_pop()
    assert_eq(ring.len(), 2)
  }
  let drained : Array[Int32] = []
  let n = ring.drain(8, x => drained.push(x))
  assert_eq(n, 2)
  assert_eq(drained, [148, 149])
  assert_true(ring.is_empty())
  assert_eq(ring.try_pop(), None)
}

///|
test "LiveGraphEngine in-place hot-swap migrates NodeKey state and retires old schedule" {
  // v1: synth(10) -> reverb(20) -> master(30)
  let g1 = @graph.AudioGraphBuilder::new()
  let s1 = g1.add_node(key=@graph.NodeKey(10UL), name="synth", inputs=0, outputs=2)
  let r1 = g1.add_node(key=@graph.NodeKey(20UL), name="reverb", inputs=2, outputs=2)
  let m1 = g1.add_node(key=@graph.NodeKey(30UL), name="master", inputs=2, outputs=2)
  g1.connect(src_node=s1, src_port=0, dst_node=r1, dst_port=0)
  g1.connect(src_node=s1, src_port=1, dst_node=r1, dst_port=1)
  g1.connect(src_node=r1, src_port=0, dst_node=m1, dst_port=0)
  g1.connect(src_node=r1, src_port=1, dst_node=m1, dst_port=1)

  let engine = @graph.LiveGraphEngine::new(
    g1.compile(block_frames=64, version=1L),
    crossfade_frames=256,
  )
  // Seed live state in reverb(20) simulating a ringing tail.
  engine.set_node_state({
    key: @graph.NodeKey(20UL),
    state_tag: 1,
    gain: 0.85,
    delay_cursor: 1337,
    preserved_energy: 0.72,
  })
  assert_true(engine.submit_gain(key=@graph.NodeKey(30UL), gain=0.9))

  // v2: pad(40) -> reverb(20) -> master(30) (drops synth 10, adds pad 40, keeps reverb 20 & master 30)
  let g2 = @graph.AudioGraphBuilder::new()
  let p2 = g2.add_node(key=@graph.NodeKey(40UL), name="pad", inputs=0, outputs=2)
  let r2 = g2.add_node(key=@graph.NodeKey(20UL), name="reverb", inputs=2, outputs=2)
  let m2 = g2.add_node(key=@graph.NodeKey(30UL), name="master", inputs=2, outputs=2)
  g2.connect(src_node=p2, src_port=0, dst_node=r2, dst_port=0)
  g2.connect(src_node=p2, src_port=1, dst_node=r2, dst_port=1)
  g2.connect(src_node=r2, src_port=0, dst_node=m2, dst_port=0)
  g2.connect(src_node=r2, src_port=1, dst_node=m2, dst_port=1)

  let v2 = engine.submit_graph(g2, block_frames=64)
  assert_eq(v2, 2L)
  let applied = engine.apply_pending_commands()
  assert_eq(applied, 2)
  assert_eq(engine.active_version(), 2L)
  assert_eq(engine.swap_count(), 1L)
  assert_true(engine.is_crossfading())
  engine.advance_crossfade(256)
  assert_false(engine.is_crossfading())

  // Verify reverb(20) tail state and master(30) live gain were preserved!
  guard engine.node_state(@graph.NodeKey(20UL)) is Some(rev_st) else {
    fail("expected reverb state for NodeKey(20)")
  }
  assert_eq(rev_st.delay_cursor, 1337)
  assert_true(abs_f64(rev_st.preserved_energy - 0.72) < 1.0e-12)
  guard engine.node_state(@graph.NodeKey(30UL)) is Some(mst_st) else {
    fail("expected master state for NodeKey(30)")
  }
  assert_true(abs_f64(mst_st.gain - 0.9) < 1.0e-12)
  assert_eq(engine.node_state(@graph.NodeKey(10UL)), None)
  assert_true(engine.node_state(@graph.NodeKey(40UL)) is Some(_))

  // Verify RT->Control reclamation queue returned RetiredSchedule(v1) + SwapApplied report.
  let reclaimed = engine.reclaim_retired()
  assert_eq(reclaimed.length(), 2)
  assert_eq(
    reclaimed[0],
    @graph.RtReclaim::RetiredSchedule(version=1L, num_buffers=4),
  )
  match reclaimed[1] {
    @graph.RtReclaim::SwapApplied(rep) => {
      assert_eq(rep.old_version, 1L)
      assert_eq(rep.new_version, 2L)
      assert_eq(rep.migrated_keys, [@graph.NodeKey(20UL), @graph.NodeKey(30UL)])
      assert_eq(rep.added_keys, [@graph.NodeKey(40UL)])
      assert_eq(rep.dropped_keys, [@graph.NodeKey(10UL)])
    }
    _ => fail("expected SwapApplied report")
  }
}

///|
test "Diamond multi-branch DAG preserves long-lived producer buffers without aliasing" {
  // src -> b1 -> merge; src -> c1 -> c2 -> merge; src -> merge (long-lived dry bypass)
  let g = @graph.AudioGraphBuilder::new()
  let src = g.add_node(key=@graph.NodeKey(1UL), name="src", inputs=0, outputs=1)
  let b1 = g.add_node(
    key=@graph.NodeKey(2UL),
    name="b1",
    inputs=1,
    outputs=1,
    supports_in_place=true,
  )
  let c1 = g.add_node(
    key=@graph.NodeKey(3UL),
    name="c1",
    inputs=1,
    outputs=1,
    supports_in_place=true,
  )
  let c2 = g.add_node(
    key=@graph.NodeKey(4UL),
    name="c2",
    inputs=1,
    outputs=1,
    supports_in_place=true,
  )
  let merge = g.add_node(
    key=@graph.NodeKey(5UL),
    name="merge",
    inputs=1,
    outputs=1,
  )
  g.connect(src_node=src, src_port=0, dst_node=b1, dst_port=0)
  g.connect(src_node=src, src_port=0, dst_node=c1, dst_port=0)
  g.connect(src_node=src, src_port=0, dst_node=merge, dst_port=0)
  g.connect(src_node=b1, src_port=0, dst_node=merge, dst_port=0)
  g.connect(src_node=c1, src_port=0, dst_node=c2, dst_port=0)
  g.connect(src_node=c2, src_port=0, dst_node=merge, dst_port=0)

  let sched = g.compile(block_frames=64)
  assert_true(sched.verify_topological_order(g.edges()))
  assert_true(sched.verify_non_aliasing())
  // Because `src` has 3 readers (b1, c1, merge), b1 and c1 CANNOT overwrite src's buffer in-place,
  // while c2 CAN coalesce onto c1's buffer in-place!
  let mut b1_in_place = true
  let mut c2_in_place = false
  for step in sched.steps() {
    if step.node_id == b1 {
      b1_in_place = step.in_place
    }
    if step.node_id == c2 {
      c2_in_place = step.in_place
    }
  }
  assert_false(b1_in_place)
  assert_true(c2_in_place)
}

///|
test "GraphError validation rejects UnknownNode and InvalidBuffer cleanly" {
  let g = @graph.AudioGraphBuilder::new()
  let a = g.add_node(key=@graph.NodeKey(1UL), name="a", inputs=1, outputs=1)
  let unk : Result[Unit, @graph.GraphError] = Ok(
    g.connect(
      src_node=a,
      src_port=0,
      dst_node=@graph.NodeId(99),
      dst_port=0,
    ),
  ) catch {
    e => Err(e)
  }
  assert_eq(unk, Err(@graph.GraphError::UnknownNode))

  let bad_port : Result[Unit, @graph.GraphError] = Ok(
    g.connect(src_node=a, src_port=3, dst_node=a, dst_port=0),
  ) catch {
    e => Err(e)
  }
  assert_eq(bad_port, Err(@graph.GraphError::InvalidBuffer))

  let bad_blk : Result[Int32, @graph.GraphError] = Ok(
    g.compile(block_frames=0).num_buffers(),
  ) catch {
    e => Err(e)
  }
  assert_eq(bad_blk, Err(@graph.GraphError::InvalidBuffer))
}

///|
test "VoicePool quietest-RMS stealing, cut-group choke, and retrigger_same_pitch" {
  let policy : @graph.StealPolicy = {
    ..@graph.StealPolicy::default(48000.0),
    retrigger_same_pitch: true,
    steal_fade_frames: 64,
  }
  let pool = @graph.VoicePool::new(
    max_polyphony=2,
    fade_reserve=2,
    sample_rate=48000.0,
    policy~,
  )
  let quiet_slot = pool.note_on(
    frame=0L,
    note=60,
    velocity=0.1,
    freq_hz=261.6,
    cut_group=7,
  )
  let loud_slot = pool.note_on(
    frame=0L,
    note=64,
    velocity=1.0,
    freq_hz=329.6,
  )
  let out_l = FixedArray::make(128, 0.0)
  let out_r = FixedArray::make(128, 0.0)
  pool.render_slice(
    start_frame=0L,
    out_left=out_l,
    out_right=out_r,
    offset=0,
    frames=128,
  )
  // Quiet voice (note 60) has much lower rms_est than loud voice (note 64), so 3rd note steals quiet_slot!
  let _ = pool.note_on(frame=128L, note=67, velocity=0.9, freq_hz=392.0)
  assert_eq(pool.slot(quiet_slot).stage, @graph.VoiceStage::StealFade)
  assert_true(pool.slot(loud_slot).stage != @graph.VoiceStage::StealFade)
  assert_true(pool.invariants_hold())

  // Same-pitch retrigger on note 64 fades out old loud_slot into StealFade.
  let _ = pool.note_on(frame=130L, note=64, velocity=0.8, freq_hz=329.6)
  assert_eq(pool.slot(loud_slot).stage, @graph.VoiceStage::StealFade)
  assert_true(pool.invariants_hold())

  // Advance 128 frames so both 64-frame StealFades complete cleanly back to Free.
  pool.render_slice(
    start_frame=130L,
    out_left=out_l,
    out_right=out_r,
    offset=0,
    frames=128,
  )
  assert_eq(pool.fading_voices(), 0)
  assert_eq(pool.active_voices(), 2)
  assert_true(pool.invariants_hold())
}
