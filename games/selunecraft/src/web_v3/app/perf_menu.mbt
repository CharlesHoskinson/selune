///|
/// Pure-MoonBit zero-allocation Performance Stats & 300-Frame Benchmark Engine (`F3` menu).
/// Uses pre-allocated module-level `FixedArray[Double]` ring buffers so steady-state frames
/// incur 0 JS/Wasm heap allocations when closed AND 0 heap allocations during 300-frame sampling.

///|
const PERF_RING_LEN : Int = 60

///|
const PERF_BENCH_FRAMES : Int = 300

///|
let perf_ring_ft : FixedArray[Double] = FixedArray::make(PERF_RING_LEN, 16.67)

///|
let perf_ring_sim : FixedArray[Double] = FixedArray::make(PERF_RING_LEN, 0.0)

///|
let perf_ring_ren : FixedArray[Double] = FixedArray::make(PERF_RING_LEN, 0.0)

///|
let perf_sort_scratch : FixedArray[Double] = FixedArray::make(
  PERF_BENCH_FRAMES,
  0.0,
)

///|
let bench_ft_samples : FixedArray[Double] = FixedArray::make(
  PERF_BENCH_FRAMES,
  0.0,
)

///|
let bench_sim_samples : FixedArray[Double] = FixedArray::make(
  PERF_BENCH_FRAMES,
  0.0,
)

///|
let bench_ren_samples : FixedArray[Double] = FixedArray::make(
  PERF_BENCH_FRAMES,
  0.0,
)

///|
fn fmt_1dp(v : Double) -> String {
  let tenths = (v * 10.0 + 0.5).to_int()
  let whole = tenths / 10
  let frac = tenths % 10
  let abs_f = if frac < 0 { -frac } else { frac }
  "\{whole}.\{abs_f}"
}

///|
fn fmt_2dp(v : Double) -> String {
  let hundredths = (v * 100.0 + 0.5).to_int()
  let whole = hundredths / 100
  let frac = hundredths % 100
  let abs_f = if frac < 0 { -frac } else { frac }
  if abs_f < 10 {
    "\{whole}.0\{abs_f}"
  } else {
    "\{whole}.\{abs_f}"
  }
}

///|
/// In-place insertion sort of `perf_sort_scratch[0..<n]` (0 allocations).
fn sort_perf_scratch(src : FixedArray[Double], n : Int) -> Unit {
  let lim = if n > PERF_BENCH_FRAMES { PERF_BENCH_FRAMES } else { n }
  for i = 0; i < lim; i = i + 1 {
    perf_sort_scratch[i] = src[i]
  }
  for i = 1; i < lim; i = i + 1 {
    let key = perf_sort_scratch[i]
    let mut j = i - 1
    while j >= 0 && perf_sort_scratch[j] > key {
      perf_sort_scratch[j + 1] = perf_sort_scratch[j]
      j = j - 1
    }
    perf_sort_scratch[j + 1] = key
  }
}

///|
/// Computes `(avg_ms, p50_ms, p95_ms, p99_ms, avg_fps, low_1pct_fps)` over `src[0..<n]` with 0 allocations.
fn compute_frame_pacing(
  src : FixedArray[Double],
  n : Int,
) -> (Double, Double, Double, Double, Double, Double) {
  if n <= 0 {
    return (0.0, 0.0, 0.0, 0.0, 0.0, 0.0)
  }
  let lim = if n > PERF_BENCH_FRAMES { PERF_BENCH_FRAMES } else { n }
  let mut sum = 0.0
  for i = 0; i < lim; i = i + 1 {
    sum = sum + src[i]
  }
  let avg_ms = sum / lim.to_double()
  sort_perf_scratch(src, lim)
  let p50_idx = (lim - 1) * 50 / 100
  let p95_idx = if lim * 95 / 100 >= lim { lim - 1 } else { lim * 95 / 100 }
  let p99_idx = if lim * 99 / 100 >= lim { lim - 1 } else { lim * 99 / 100 }
  let p50_ms = perf_sort_scratch[p50_idx]
  let p95_ms = perf_sort_scratch[p95_idx]
  let p99_ms = perf_sort_scratch[p99_idx]
  let worst_count = if lim / 100 < 1 { 1 } else { lim / 100 }
  let mut worst_sum = 0.0
  for i = lim - worst_count; i < lim; i = i + 1 {
    worst_sum = worst_sum + perf_sort_scratch[i]
  }
  let worst_avg_ms = worst_sum / worst_count.to_double()
  let avg_fps = if avg_ms > 0.05 { 1000.0 / avg_ms } else { 0.0 }
  let low_1pct_fps = if worst_avg_ms > 0.05 { 1000.0 / worst_avg_ms } else { 0.0 }
  (avg_ms, p50_ms, p95_ms, p99_ms, avg_fps, low_1pct_fps)
}

///|
fn avg_slice(src : FixedArray[Double], n : Int) -> Double {
  if n <= 0 {
    return 0.0
  }
  let lim = if n > PERF_BENCH_FRAMES { PERF_BENCH_FRAMES } else { n }
  let mut s = 0.0
  for i = 0; i < lim; i = i + 1 {
    s = s + src[i]
  }
  s / lim.to_double()
}

///|
fn authority_label(auth : @opfs.StorageAuthority) -> String {
  match auth {
    @opfs.OpfsAuthority => "OPFS"
    @opfs.IndexedDbAuthority => "IndexedDB"
    @opfs.UnsavedAuthority => "Unsaved"
  }
}

///|
fn LiveBrowserApp::toggle_perf_menu(self : LiveBrowserApp) -> Bool {
  self.perf_menu_open = !self.perf_menu_open
  @canvas.host_el_set_hidden("screen-perf", !self.perf_menu_open)
  @canvas.host_el_set_hidden("look-hint", self.perf_menu_open)
  @canvas.host_el_set_attr(
    "btn-perf-menu",
    "aria-pressed",
    if self.perf_menu_open { "true" } else { "false" },
  )
  if self.perf_menu_open {
    if self.perf_gpu_label.length() == 0 {
      self.perf_gpu_label = self.gl_port.renderer_info()
    }
    self.perf_last_dom_ms = 0.0
    self.refresh_perf_menu_dom(0.0)
  }
  self.perf_menu_open
}

///|
fn LiveBrowserApp::start_300_frame_bench(self : LiveBrowserApp) -> Unit {
  if !self.perf_menu_open {
    let _ = self.toggle_perf_menu()
  }
  self.bench_running = true
  self.bench_count = 0
  self.bench_completed = false
  self.bench_completed_samples = 0
  self.bench_avg_fps = 0.0
  self.bench_low_fps = 0.0
  self.bench_p95_ms = 0.0
  self.bench_p99_ms = 0.0
  self.bench_max_frame_allocs = 0
  self.bench_peak_heap_kib = @canvas.host_heap_used_kib()
  @canvas.host_el_set_text("perf-bench-status", "Running 0 / 300...")
  @canvas.host_el_set_disabled("btn-perf-run-bench", true)
}

///|
fn LiveBrowserApp::record_perf_sample(
  self : LiveBrowserApp,
  ts_ms : Double,
  frame_ms : Double,
  sim_ms : Double,
  ren_ms : Double,
  total_draws : Int,
) -> Unit {
  self.perf_last_draws = total_draws
  let idx = self.perf_ring_idx
  perf_ring_ft[idx] = frame_ms
  perf_ring_sim[idx] = sim_ms
  perf_ring_ren[idx] = ren_ms
  self.perf_ring_idx = (idx + 1) % PERF_RING_LEN
  if self.perf_ring_count < PERF_RING_LEN {
    self.perf_ring_count = self.perf_ring_count + 1
  }
  if self.bench_running {
    let bi = self.bench_count
    if bi < PERF_BENCH_FRAMES {
      bench_ft_samples[bi] = frame_ms
      bench_sim_samples[bi] = sim_ms
      bench_ren_samples[bi] = ren_ms
      self.bench_count = bi + 1
      let hk = @canvas.host_heap_used_kib()
      if hk > self.bench_peak_heap_kib {
        self.bench_peak_heap_kib = hk
      }
    }
    if self.bench_count >= PERF_BENCH_FRAMES {
      self.finish_300_frame_bench()
    }
  }
  if self.perf_menu_open && ts_ms - self.perf_last_dom_ms >= 250.0 {
    self.perf_last_dom_ms = ts_ms
    self.refresh_perf_menu_dom(ts_ms)
  }
}

///|
fn LiveBrowserApp::finish_300_frame_bench(self : LiveBrowserApp) -> Unit {
  self.bench_running = false
  @canvas.host_el_set_disabled("btn-perf-run-bench", false)
  let (avg_ms, p50_ms, p95_ms, p99_ms, avg_fps, low_fps) = compute_frame_pacing(
    bench_ft_samples,
    PERF_BENCH_FRAMES,
  )
  let avg_sim = avg_slice(bench_sim_samples, PERF_BENCH_FRAMES)
  let avg_ren = avg_slice(bench_ren_samples, PERF_BENCH_FRAMES)
  let heap_str = if self.bench_peak_heap_kib >= 0 {
    "\{fmt_1dp(self.bench_peak_heap_kib.to_double() / 1024.0)} MiB"
  } else {
    "n/a"
  }
  let max_allocs = json_scan_int_after(
    self.last_raw_state,
    "\"v3MaxFrameAllocs\":",
    0,
  )
  self.bench_completed = true
  self.bench_completed_samples = PERF_BENCH_FRAMES
  self.bench_avg_fps = avg_fps
  self.bench_low_fps = low_fps
  self.bench_p95_ms = p95_ms
  self.bench_p99_ms = p99_ms
  self.bench_max_frame_allocs = max_allocs
  let report = "300-Frame Live Benchmark Complete:\n" +
    "  Avg FPS: \{fmt_1dp(avg_fps)}  |  1% Low FPS: \{fmt_1dp(low_fps)}\n" +
    "  Frame ms: avg \{fmt_2dp(avg_ms)} | p50 \{fmt_2dp(p50_ms)} | p95 \{fmt_2dp(p95_ms)} | p99 \{fmt_2dp(p99_ms)}\n" +
    "  CPU Sim (mc_step): \{fmt_2dp(avg_sim)} ms | Render (GL): \{fmt_2dp(avg_ren)} ms\n" +
    "  Peak Heap: \{heap_str} | v3MaxFrameAllocs: \{max_allocs}"
  self.perf_last_bench_report = report
  @canvas.host_el_set_text("perf-bench-status", "Done (300 frames)")
  @canvas.host_el_set_text("perf-bench-result", report)
}

///|
fn LiveBrowserApp::refresh_perf_menu_dom(
  self : LiveBrowserApp,
  _ts_ms : Double,
) -> Unit {
  let n = self.perf_ring_count
  let (avg_ms, _p50, p95_ms, p99_ms, avg_fps, low_fps) = compute_frame_pacing(
    perf_ring_ft,
    n,
  )
  let avg_sim = avg_slice(perf_ring_sim, n)
  let avg_ren = avg_slice(perf_ring_ren, n)
  let live_fps = if self.hud_last_fps >= 0 {
    self.hud_last_fps.to_double()
  } else {
    avg_fps
  }
  let profile = if @canvas.host_is_wasm_gc_preview() {
    "Wasm-GC ABI Preview"
  } else {
    "Pure MoonBit JS"
  }
  @canvas.host_el_set_text("perf-profile", profile)
  @canvas.host_el_set_text(
    "perf-fps-summary",
    "\{fmt_1dp(live_fps)} / \{fmt_1dp(avg_fps)} / \{fmt_1dp(low_fps)}",
  )
  @canvas.host_el_set_text(
    "perf-ft-summary",
    "\{fmt_2dp(avg_ms)} / \{fmt_2dp(p95_ms)} / \{fmt_2dp(p99_ms)}",
  )
  @canvas.host_el_set_text(
    "perf-total-frames",
    self.renderer.frames_rendered().to_string(),
  )
  @canvas.host_el_set_text(
    "perf-cpu-times",
    "\{fmt_2dp(avg_sim)} ms / \{fmt_2dp(avg_ren)} ms",
  )
  let cores = @canvas.host_cpu_cores()
  @canvas.host_el_set_text(
    "perf-cpu-cores",
    if cores > 0 { cores.to_string() } else { "n/a" },
  )
  let w_done = json_scan_int_after(
    self.last_raw_state,
    "\"v3WorkerGenCompletions\":",
    0,
  )
  let w_fb = json_scan_int_after(
    self.last_raw_state,
    "\"v3RenderThreadGenCalls\":",
    0,
  )
  @canvas.host_el_set_text(
    "perf-worker-stats",
    "\{self.worker_active_jobs()} / \{w_done} / \{w_fb}",
  )
  @canvas.host_el_set_text(
    "perf-gpu-info",
    if self.perf_gpu_label.length() > 0 { self.perf_gpu_label } else { "WebGL2" },
  )
  @canvas.host_el_set_text(
    "perf-gpu-draws",
    "\{self.perf_last_draws} / \{self.renderer.subchunk_count()} / \{self.renderer.total_quad_count()}",
  )
  let snap = self.shell.controller().viewport()
  let gl_err = self.gl_port.last_gl_error()
  @canvas.host_el_set_text(
    "perf-gpu-glbs",
    "\{self.glb_parsed_count}/\{self.glb_expected_count} · \{snap.backing_width}×\{snap.backing_height}@\{fmt_1dp(snap.dpr)} · err \{gl_err}",
  )
  let h_used = @canvas.host_heap_used_kib()
  let h_tot = @canvas.host_heap_total_kib()
  let h_lim = @canvas.host_heap_limit_kib()
  let heap_txt = if h_used >= 0 {
    "\{fmt_1dp(h_used.to_double() / 1024.0)} / \{fmt_1dp(h_tot.to_double() / 1024.0)} / \{fmt_1dp(h_lim.to_double() / 1024.0)} MiB"
  } else {
    "n/a"
  }
  @canvas.host_el_set_text("perf-mem-heap", heap_txt)
  let arena_kib = self.shell.arena().capacity() / 1024
  let max_allocs = json_scan_int_after(
    self.last_raw_state,
    "\"v3MaxFrameAllocs\":",
    0,
  )
  let alloc_clean = json_scan_bool_after(
    self.last_raw_state,
    "\"v3AllocClean\":",
    true,
  )
  let clean_lbl = if alloc_clean { "clean" } else { "dirty" }
  @canvas.host_el_set_text(
    "perf-mem-arena",
    "\{arena_kib} KiB · \{max_allocs} (\{clean_lbl})",
  )
  let auth_lbl = authority_label(self.session.authority())
  @canvas.host_el_set_text(
    "perf-storage-auth",
    "\{auth_lbl} / \{self.active_persist_count()} / \{self.session.conflict_count()}",
  )
  if self.bench_running {
    @canvas.host_el_set_text(
      "perf-bench-status",
      "Running \{self.bench_count} / \{PERF_BENCH_FRAMES}...",
    )
  }
}

///|
fn LiveBrowserApp::perf_snapshot_json(self : LiveBrowserApp) -> String {
  let n = self.perf_ring_count
  let (avg_ms, p50_ms, p95_ms, p99_ms, avg_fps, low_fps) = compute_frame_pacing(
    perf_ring_ft,
    n,
  )
  let avg_sim = avg_slice(perf_ring_sim, n)
  let avg_ren = avg_slice(perf_ring_ren, n)
  let cores = @canvas.host_cpu_cores()
  let h_used = @canvas.host_heap_used_kib()
  let arena_kib = self.shell.arena().capacity() / 1024
  let auth_lbl = authority_label(self.session.authority())
  let gl_err = self.gl_port.last_gl_error()
  let bench_samples = if self.bench_completed {
    self.bench_completed_samples
  } else {
    self.bench_count
  }
  "{\"open\":\{self.perf_menu_open},\"benchRunning\":\{self.bench_running},\"benchCompleted\":\{self.bench_completed},\"benchCount\":\{self.bench_count},\"benchSamples\":\{bench_samples},\"benchAvgFps\":\{fmt_1dp(self.bench_avg_fps)},\"benchOnePctLowFps\":\{fmt_1dp(self.bench_low_fps)},\"benchP95Ms\":\{fmt_2dp(self.bench_p95_ms)},\"benchP99Ms\":\{fmt_2dp(self.bench_p99_ms)},\"benchMaxFrameAllocs\":\{self.bench_max_frame_allocs},\"samples\":\{n},\"avgFps\":\{fmt_1dp(avg_fps)},\"low1PctFps\":\{fmt_1dp(low_fps)},\"avgFrameMs\":\{fmt_2dp(avg_ms)},\"p50Ms\":\{fmt_2dp(p50_ms)},\"p95Ms\":\{fmt_2dp(p95_ms)},\"p99Ms\":\{fmt_2dp(p99_ms)},\"avgSimMs\":\{fmt_2dp(avg_sim)},\"avgRenderMs\":\{fmt_2dp(avg_ren)},\"cpuCores\":\{cores},\"heapUsedKiB\":\{h_used},\"arenaKiB\":\{arena_kib},\"draws\":\{self.perf_last_draws},\"subchunks\":\{self.renderer.subchunk_count()},\"quads\":\{self.renderer.total_quad_count()},\"mainGlError\":\{gl_err},\"authority\":\"\{auth_lbl}\"}"
}
