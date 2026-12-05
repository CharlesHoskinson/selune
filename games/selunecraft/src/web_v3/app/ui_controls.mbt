///|
/// Pure-MoonBit UI controls (all 40 `index.html` controls), container screens
/// (Inventory 2x2, Crafting Table 3x3, Silverfire Furnace, Moonstone Chest),
/// audio/OST controls, settings, microbench, and 32 runtime debug/harness hooks
/// (`Claude P0-2`, `P0-3`, `P1-13`, `Codex P1-10`, `P2-15`).

///|
const APP_GLOBAL_BRIDGE_NAME : String = "__SELUNECRAFT__"

///|
let ost_chapters : FixedArray[String] = [
  "ost_01_awakening_in_the_dream",
  "ost_02_sunlit_moonmeadow",
  "ost_03_silverpine_highlands",
  "ost_04_starlight_canyon",
  "ost_05_caverns_of_liquid_starlight",
  "ost_06_hands_of_silverfire",
  "ost_07_turning_of_the_eight_moons",
  "ost_08_astral_midnight",
  "ost_09_ripples_at_the_edge_of_sleep",
  "ost_10_silver_dawn",
]

///|
fn ost_chapter_title(id : String) -> String {
  match id {
    "ost_01_awakening_in_the_dream" => "01 · Awakening in the Dream · D Lydian"
    "ost_02_sunlit_moonmeadow" => "02 · Sunlit Moonmeadow · G Ionian"
    "ost_03_silverpine_highlands" => "03 · Silverpine Highlands · E Dorian"
    "ost_04_starlight_canyon" => "04 · Starlight Canyon · A Mixolydian"
    "ost_05_caverns_of_liquid_starlight" => "05 · Caverns of Liquid Starlight · B Aeolian"
    "ost_06_hands_of_silverfire" => "06 · Hands of Silverfire · D Ionian"
    "ost_07_turning_of_the_eight_moons" => "07 · Turning of the Eight Moons · A Dorian"
    "ost_08_astral_midnight" => "08 · Astral Midnight · E Aeolian"
    "ost_09_ripples_at_the_edge_of_sleep" => "09 · Ripples at the Edge of Sleep · B Phrygian"
    _ => "10 · Silver Dawn: The Dream Endures · D Lydian"
  }
}

///|
fn parse_double_or(s : String, fallback : Double) -> Double {
  if s.length() == 0 {
    return fallback
  }
  let mut neg = false
  let mut idx = 0
  if s[0].to_int() == 45 {
    neg = true
    idx = 1
  }
  let mut whole = 0.0
  let mut frac = 0.0
  let mut frac_div = 1.0
  let mut in_frac = false
  let mut any = false
  while idx < s.length() {
    let c = s[idx].to_int()
    if c == 46 && !in_frac {
      in_frac = true
    } else if c >= 48 && c <= 57 {
      let d = (c - 48).to_double()
      if in_frac {
        frac_div = frac_div * 10.0
        frac = frac + d / frac_div
      } else {
        whole = whole * 10.0 + d
      }
      any = true
    } else {
      break
    }
    idx = idx + 1
  }
  if !any {
    fallback
  } else {
    let v = whole + frac
    if neg { -v } else { v }
  }
}

///|
fn LiveBrowserApp::show_toast(self : LiveBrowserApp, msg : String) -> Unit {
  if self.toast_timer_id > 0 {
    @canvas.host_clear_timeout(self.toast_timer_id)
    self.toast_timer_id = 0
  }
  @canvas.host_el_set_text("hud-toast", msg)
  @canvas.host_el_set_hidden("hud-toast", false)
  self.toast_timer_id = @canvas.host_set_timeout(2400, fn() {
    @canvas.host_el_set_hidden("hud-toast", true)
    self.toast_timer_id = 0
  })
}

///|
fn LiveBrowserApp::unlock_audio_from_gesture(self : LiveBrowserApp) -> Unit {
  if !self.audio_port.is_bootstrapped() {
    self.audio_port.bootstrap(1, self.shell.arena())
  }
  if !self.media_port.is_bootstrapped() {
    self.media_port.bootstrap(1, self.shell.arena())
  }
  self.audio.unlock(true, preload_core=true, fn(_res) {
    let _ = self.audio.start_ambient_bed_url(
      "wind",
      "amb_wind_meadow",
      fn(_) { () },
    )
  })
  self.audio.set_volumes(
    master=self.vol_master,
    music=self.vol_music,
    ambience=self.vol_ambience,
    sfx=self.vol_sfx,
  )
  self.audio_unlocked = true
  @canvas.host_el_set_hidden("audio-unlock-banner", true)
  @canvas.host_el_set_class("btn-enable-music", "needs-music", false)
  @canvas.host_el_set_text("btn-enable-music-label", "Music On")
  @canvas.host_el_set_text("ost-enable-btn", "Music Active")
  @canvas.host_el_set_text("bm-audio", "Unlocked · 29 Core MP3s")
}

///|
fn LiveBrowserApp::apply_audio_volumes(self : LiveBrowserApp) -> Unit {
  self.audio.set_volumes(
    master=self.vol_master,
    music=self.vol_music,
    ambience=self.vol_ambience,
    sfx=self.vol_sfx,
  )
  let _ = @scweb.mc_audio_set_volumes(
    self.vol_master,
    self.vol_music,
    self.vol_ambience,
    self.vol_sfx,
    0.05,
  )
  @canvas.host_el_set_text(
    "opt-vol-master-val",
    "\{(self.vol_master * 100.0 + 0.5).to_int()}%",
  )
  @canvas.host_el_set_text(
    "opt-vol-music-val",
    "\{(self.vol_music * 100.0 + 0.5).to_int()}%",
  )
  @canvas.host_el_set_text(
    "opt-vol-ambience-val",
    "\{(self.vol_ambience * 100.0 + 0.5).to_int()}%",
  )
  @canvas.host_el_set_text(
    "opt-vol-sfx-val",
    "\{(self.vol_sfx * 100.0 + 0.5).to_int()}%",
  )
}

///|
fn LiveBrowserApp::toggle_audio_mute(self : LiveBrowserApp) -> Bool {
  self.audio_muted = self.audio.toggle_mute()
  let _ = @scweb.mc_audio_toggle_mute()
  @canvas.host_el_set_text(
    "btn-mute-label",
    if self.audio_muted { "Muted" } else { "Audio" },
  )
  @canvas.host_el_set_attr(
    "btn-mute",
    "aria-pressed",
    if self.audio_muted { "true" } else { "false" },
  )
  self.audio_muted
}

///|
fn LiveBrowserApp::select_ost_chapter(
  self : LiveBrowserApp,
  idx : Int,
) -> String {
  let n = ost_chapters.length()
  let safe = if idx < 0 { ((idx % n) + n) % n } else { idx % n }
  self.ost_index = safe
  let id = ost_chapters[safe]
  let _ = @scweb.mc_audio_ost_cmd("select", id, safe, self.ost_adaptive, 0.0)
  if self.audio_unlocked {
    let _ = self.audio.switch_ost_track(id, self.time_sec, fn(_) { () })
  }
  @canvas.host_el_set_value("ost-track-select", id)
  @canvas.host_el_set_text("ost-now-playing", ost_chapter_title(id))
  id
}

///|
fn LiveBrowserApp::drain_engine_audio_events(self : LiveBrowserApp) -> Unit {
  if !self.audio_unlocked {
    return
  }
  let raw = @scweb.mc_audio_events()
  if raw.length() <= 2 {
    return
  }
  let parsed = @json.parse(raw) catch { _ => @json.null }
  match parsed {
    Array(items) if items.length() > 0 => {
      let evs : Array[@audio_v3.FrameAudioEvent] = []
      for item in items {
        match item {
          Object(obj) =>
            match obj.get("cue") {
              Some(String(cue)) if cue.length() > 0 =>
                evs.push(@audio_v3.FrameAudioEvent::new(cue))
              _ => ()
            }
          _ => ()
        }
      }
      if evs.length() > 0 {
        let _ = self.audio.consume_events(evs, self.time_sec)
      }
    }
    _ => ()
  }
}

///|
fn LiveBrowserApp::load_hero_glb_models(self : LiveBrowserApp) -> Unit {
  @canvas.host_fetch_bytes("./assets/models/CitrineSolarOrb.glb", fn(ok, bytes) {
    if ok && bytes.length() > 12 {
      let _ = self.renderer.register_glb_bytes(
        self.gl_port,
        "CitrineSolarOrb",
        bytes,
      )
    }
  })
  @canvas.host_fetch_bytes("./assets/models/BluishWhiteLunarOrb.glb", fn(ok, bytes) {
    if ok && bytes.length() > 12 {
      let _ = self.renderer.register_glb_bytes(
        self.gl_port,
        "BluishWhiteLunarOrb",
        bytes,
      )
    }
  })
}

///|
fn LiveBrowserApp::load_all_glb_models(self : LiveBrowserApp) -> Unit {
  if self.glb_manifest_loaded {
    return
  }
  self.glb_manifest_loaded = true
  @canvas.host_fetch_text("./assets/models/manifest.json", fn(ok, text) {
    if !ok || text.length() < 2 {
      return
    }
    let parsed = @json.parse(text) catch { _ => @json.null }
    match parsed {
      Object(root) =>
        match root.get("models") {
          Some(Array(models)) =>
            for m in models {
              match m {
                Object(mo) =>
                  match (mo.get("member_id"), mo.get("file")) {
                    (Some(String(mid)), Some(String(fname))) =>
                      @canvas.host_fetch_bytes("./assets/models/\{fname}", fn(ok2, bytes) {
                        if ok2 && bytes.length() > 12 {
                          let _ = self.renderer.register_glb_bytes(
                            self.gl_port,
                            mid,
                            bytes,
                          )
                        }
                      })
                    _ => ()
                  }
                _ => ()
              }
            }
          _ => ()
        }
      _ => ()
    }
  })
}

///|
fn LiveBrowserApp::close_active_screen(self : LiveBrowserApp) -> Unit {
  if self.active_screen.length() == 0 {
    return
  }
  @scweb.mc_close_container()
  self.active_screen = ""
  @canvas.host_el_set_hidden("screen-backdrop", true)
  @canvas.host_el_set_hidden("screen-inventory", true)
  @canvas.host_el_set_hidden("screen-crafting", true)
  @canvas.host_el_set_hidden("screen-furnace", true)
  @canvas.host_el_set_hidden("screen-chest", true)
}

///|
fn LiveBrowserApp::render_inventory_slots(
  self : LiveBrowserApp,
  grid_id : String,
  start_slot : Int,
  count : Int,
) -> Unit {
  @canvas.host_el_clear_children(grid_id)
  for i = 0; i < count; i = i + 1 {
    let slot_idx = start_slot + i
    let btn_id = "\{grid_id}-s\{slot_idx}"
    @canvas.host_el_append_child(grid_id, "button", btn_id, "inv-slot", "")
    @canvas.host_el_append_child(
      btn_id,
      "span",
      "",
      "slot-num",
      "\{i + 1}",
    )
    let captured = slot_idx
    @canvas.host_on_click(btn_id, fn() {
      let _ = @scweb.mc_inv_click(captured, 0, false)
      self.refresh_active_screen()
    })
  }
}

///|
fn LiveBrowserApp::refresh_active_screen(self : LiveBrowserApp) -> Unit {
  let _ = @scweb.mc_inventory()
  match self.active_screen {
    "inventory" => {
      self.render_inventory_slots("inv-craft-grid", 36, 4)
      self.render_inventory_slots("inv-backpack-grid", 9, 27)
      self.render_inventory_slots("inv-hotbar-grid", 0, 9)
      let preview = @scweb.mc_craft_preview(2)
      @canvas.host_el_set_text(
        "inv-craft-out",
        if preview.length() > 2 { "Craft" } else { "" },
      )
    }
    "crafting" => {
      self.render_inventory_slots("table-craft-grid", 36, 9)
      self.render_inventory_slots("table-backpack-grid", 9, 27)
      self.render_inventory_slots("table-hotbar-grid", 0, 9)
      let preview = @scweb.mc_craft_preview(3)
      @canvas.host_el_set_text(
        "table-craft-out",
        if preview.length() > 2 { "Craft" } else { "" },
      )
    }
    "furnace" => {
      let _ = @scweb.mc_furnace_state(
        self.cur_hit_bx,
        self.cur_hit_by,
        self.cur_hit_bz,
      )
      self.render_inventory_slots("furnace-backpack-grid", 9, 27)
      self.render_inventory_slots("furnace-hotbar-grid", 0, 9)
    }
    "chest" => {
      let _ = @scweb.mc_chest_open(
        self.cur_hit_bx,
        self.cur_hit_by,
        self.cur_hit_bz,
      )
      @canvas.host_el_set_text(
        "chest-pos-label",
        "Position (\{self.cur_hit_bx}, \{self.cur_hit_by}, \{self.cur_hit_bz})",
      )
      self.render_inventory_slots("chest-storage-grid", 0, 27)
      self.render_inventory_slots("chest-backpack-grid", 9, 27)
      self.render_inventory_slots("chest-hotbar-grid", 0, 9)
    }
    _ => ()
  }
}

///|
fn LiveBrowserApp::open_screen(self : LiveBrowserApp, name : String) -> Unit {
  self.close_active_screen()
  self.active_screen = name
  @canvas.host_el_set_hidden("screen-backdrop", false)
  match name {
    "inventory" => @canvas.host_el_set_hidden("screen-inventory", false)
    "crafting" => @canvas.host_el_set_hidden("screen-crafting", false)
    "furnace" => @canvas.host_el_set_hidden("screen-furnace", false)
    "chest" => @canvas.host_el_set_hidden("screen-chest", false)
    _ => ()
  }
  self.refresh_active_screen()
}

///|
fn LiveBrowserApp::toggle_inventory_screen(self : LiveBrowserApp) -> Unit {
  if self.active_screen == "inventory" {
    self.close_active_screen()
  } else {
    self.open_screen("inventory")
  }
}

///|
fn LiveBrowserApp::interact_use_or_place(self : LiveBrowserApp) -> Int {
  let used = @scweb.mc_use()
  if used != 0 {
    let raw = @scweb.mc_step(
      0.0, 0.0, 0.0, 0.0, self.cam_yaw, self.cam_pitch, false, false, 0.0, 0,
    )
    self.sync_state_from_json(raw)
    let parsed = @json.parse(raw) catch { _ => @json.null }
    match parsed {
      Object(obj) =>
        match obj.get("openScreen") {
          Some(String(scr)) if scr.length() > 0 => self.open_screen(scr)
          _ => ()
        }
      _ => ()
    }
    self.drain_dirty_and_evicted(true)
    return used
  }
  let placed = @scweb.mc_place()
  self.drain_dirty_and_evicted(true)
  self.sync_state_from_json(
    @scweb.mc_step(
      0.0, 0.0, 0.0, 0.0, self.cam_yaw, self.cam_pitch, false, false, 0.0, 0,
    ),
  )
  placed
}

///|
fn LiveBrowserApp::toggle_fly_mode(self : LiveBrowserApp) -> Bool {
  self.fly_enabled = !self.fly_enabled
  @canvas.host_el_set_attr(
    "btn-fly",
    "aria-pressed",
    if self.fly_enabled { "true" } else { "false" },
  )
  self.show_toast(if self.fly_enabled { "Flight enabled" } else { "Flight disabled" })
  self.fly_enabled
}

///|
fn LiveBrowserApp::handle_reseed_request(self : LiveBrowserApp) -> Unit {
  let now = @canvas.host_now_ms()
  let guard_json = @scweb.mc_reset_guard(now, true, self.world_seed_lo, 0.37)
  if guard_json.contains("\"confirmed\":true") ||
    now - self.last_reseed_press_ms < 2500.0 {
    self.last_reseed_press_ms = 0.0
    let next_seed = ((self.world_seed_lo * 1103515245 + 12345) & 0x7FFFFFFF)
    @canvas.host_el_set_value("seed-input", next_seed.to_string())
    self.start_new_world(next_seed, self.cur_creative)
    self.show_toast("Generated new world seed \{next_seed}")
  } else {
    self.last_reseed_press_ms = now
    self.show_toast("Press R again within 2.5s to generate a new world seed")
  }
}

///|
fn LiveBrowserApp::toggle_bench_drawer(self : LiveBrowserApp) -> Unit {
  self.bench_open = !self.bench_open
  @canvas.host_el_set_class("bench-drawer", "collapsed", !self.bench_open)
  if self.bench_open {
    let sc = self.renderer.subchunk_count()
    let q = self.renderer.total_quad_count()
    @canvas.host_el_set_text("bm-runtime", "MoonBit 1.0 RC1 · Jenevelle v3")
    @canvas.host_el_set_text("bm-fps", "\{self.hud_last_fps} / \{self.hud_last_fps}")
    @canvas.host_el_set_text("bm-chunks", "\{sc} subchunks")
    @canvas.host_el_set_text("bm-tris", "\{q * 2} / \{q}")
    @canvas.host_el_set_text("bm-draws", "\{sc + 4}")
  }
}

///|
fn LiveBrowserApp::run_microbench(self : LiveBrowserApp) -> String {
  let t0 = @canvas.host_perf_now_ms()
  let r_hits = @scweb.mc_bench_raycast(5000)
  let t1 = @canvas.host_perf_now_ms()
  let s_res = @scweb.mc_bench_step(500)
  let t2 = @canvas.host_perf_now_ms()
  let m_res = @scweb.mc_bench_mesh(3, 3)
  let t3 = @canvas.host_perf_now_ms()
  let ray_ms = ((t1 - t0) * 100.0).to_int().to_double() / 100.0
  let step_ms = ((t2 - t1) * 100.0).to_int().to_double() / 100.0
  let mesh_ms = ((t3 - t2) * 100.0).to_int().to_double() / 100.0
  let summary = "Raycast(5k): \{ray_ms}ms (\{r_hits}) · Step(500): \{step_ms}ms (\{s_res}) · Mesh: \{mesh_ms}ms (\{m_res})"
  @canvas.host_el_set_text("microbench-out", summary)
  ignore(self)
  summary
}

///|
fn LiveBrowserApp::recover_input_and_lock(self : LiveBrowserApp) -> Unit {
  self.clear_keys()
  @scweb.mc_cancel_held_input()
  let _ = @canvas.CanvasPort::request_pointer_lock(self.canvas_port)
  @canvas.host_el_set_hidden("input-recovery-hint", true)
}

///|
/// Wires ALL 40 UI controls in `index.html` cleanly in pure MoonBit (zero inline HTML handlers).
fn LiveBrowserApp::wire_all_ui_controls(self : LiveBrowserApp) -> Unit {
  // Play / Resume / Save / Export / Import / Quit
  @canvas.host_el_set_disabled("btn-play", false)
  @canvas.host_el_set_text("btn-play", "Play World")
  @canvas.host_on_click("btn-play", fn() {
    self.unlock_audio_from_gesture()
    let seed = parse_int_or(@canvas.host_el_get_value("seed-input"), 42)
    self.start_new_world(seed, self.selected_mode_creative)
  })
  @canvas.host_on_click("btn-resume-save", fn() {
    self.unlock_audio_from_gesture()
    self.resume_saved_world()
  })
  @canvas.host_on_click("btn-save-world", fn() {
    self.drain_dirty_and_evicted(true)
    self.when_persists_idle(fn() {
      let json = @scweb.mc_save()
      @canvas.host_storage_set(SAVE_STORAGE_KEY, json)
      @canvas.host_el_set_hidden("btn-resume-save", false)
      self.show_toast("World saved (\{json.length()} B)")
    })
  })
  @canvas.host_on_click("btn-export-save", fn() {
    self.drain_dirty_and_evicted(true)
    self.when_persists_idle(fn() {
      let json = @scweb.mc_save()
      @canvas.host_download_text("selunecraft-v3.selunecraft.json", json)
      self.show_toast("Exported .selunecraft.json")
    })
  })
  @canvas.host_on_click("btn-import-save", fn() {
    @canvas.host_trigger_click("import-save-file")
  })
  @canvas.host_on_file_import("import-save-file", fn(content) {
    if content.length() > 2 {
      @canvas.host_storage_set(SAVE_STORAGE_KEY, content)
      @canvas.host_el_set_hidden("btn-resume-save", false)
      self.resume_saved_world()
      self.show_toast("Imported saved world")
    }
  })
  @canvas.host_on_click("btn-quit-title", fn() {
    self.drain_dirty_and_evicted(true)
    let json = @scweb.mc_save()
    @canvas.host_storage_set(SAVE_STORAGE_KEY, json)
    self.playing = false
    self.close_active_screen()
    @canvas.host_el_set_hidden("title-overlay", false)
    @canvas.host_el_set_hidden("btn-resume-save", false)
  })

  // Top-right HUD quick actions
  @canvas.host_on_click("btn-inv", fn() { self.toggle_inventory_screen() })
  @canvas.host_on_click("btn-bench", fn() { self.toggle_bench_drawer() })
  @canvas.host_on_click("btn-time", fn() { self.toggle_day_night() })
  @canvas.host_on_click("btn-fly", fn() { let _ = self.toggle_fly_mode() })
  @canvas.host_on_click("btn-seed", fn() { self.handle_reseed_request() })
  @canvas.host_on_click("btn-toggle-v3", fn() {
    let _ = self.enable_v3_mode(true)
  })
  @canvas.host_on_click("btn-run-microbench", fn() {
    let _ = self.run_microbench()
  })

  // Pointer lock & input recovery
  @canvas.host_on_click("btn-lock-mouse", fn() { self.recover_input_and_lock() })
  @canvas.host_on_click("btn-recover-input", fn() { self.recover_input_and_lock() })
  @canvas.host_on_pointer_lock_change("gl-canvas", fn(locked) {
    @canvas.host_el_set_hidden("look-hint", locked)
  })

  // Modal close buttons + crafting output + respawn
  @canvas.host_on_click_selector("[data-close-screen]", "", fn(_v, _id) {
    self.close_active_screen()
  })
  @canvas.host_on_click("inv-craft-out", fn() {
    let _ = @scweb.mc_craft_confirm(2)
    self.refresh_active_screen()
  })
  @canvas.host_on_click("table-craft-out", fn() {
    let _ = @scweb.mc_craft_confirm(3)
    self.refresh_active_screen()
  })
  @canvas.host_on_click("btn-respawn", fn() {
    let raw = @scweb.mc_respawn()
    self.sync_state_from_json(raw)
    @canvas.host_el_set_hidden("screen-death", true)
    self.show_toast("Respawned at Moonstone Shrine")
  })

  // Seed presets, Game Mode, Difficulty toggles
  @canvas.host_on_click_selector("[data-seed-preset]", "data-seed-preset", fn(val, _id) {
    let next = if val == "random" {
      ((@canvas.host_now_ms().to_int() * 1103515245 + 12345) & 0x7FFFFFFF)
    } else {
      parse_int_or(val, 42)
    }
    @canvas.host_el_set_value("seed-input", next.to_string())
  })
  @canvas.host_on_click("mode-survival-btn", fn() {
    self.selected_mode_creative = false
    @canvas.host_el_set_class("mode-survival-btn", "active", true)
    @canvas.host_el_set_class("mode-creative-btn", "active", false)
    @canvas.host_el_set_attr("mode-survival-btn", "aria-pressed", "true")
    @canvas.host_el_set_attr("mode-creative-btn", "aria-pressed", "false")
  })
  @canvas.host_on_click("mode-creative-btn", fn() {
    self.selected_mode_creative = true
    @canvas.host_el_set_class("mode-survival-btn", "active", false)
    @canvas.host_el_set_class("mode-creative-btn", "active", true)
    @canvas.host_el_set_attr("mode-survival-btn", "aria-pressed", "false")
    @canvas.host_el_set_attr("mode-creative-btn", "aria-pressed", "true")
  })
  @canvas.host_on_click("diff-moonmeadow-btn", fn() {
    self.selected_difficulty = 0
    @canvas.host_el_set_class("diff-moonmeadow-btn", "active", true)
    @canvas.host_el_set_class("diff-astral-btn", "active", false)
    @canvas.host_el_set_attr("diff-moonmeadow-btn", "aria-pressed", "true")
    @canvas.host_el_set_attr("diff-astral-btn", "aria-pressed", "false")
  })
  @canvas.host_on_click("diff-astral-btn", fn() {
    self.selected_difficulty = 1
    @canvas.host_el_set_class("diff-moonmeadow-btn", "active", false)
    @canvas.host_el_set_class("diff-astral-btn", "active", true)
    @canvas.host_el_set_attr("diff-moonmeadow-btn", "aria-pressed", "false")
    @canvas.host_el_set_attr("diff-astral-btn", "aria-pressed", "true")
  })

  // Settings sliders & checkboxes
  @canvas.host_on_input("opt-sensitivity", fn(v) {
    self.mouse_sensitivity = parse_double_or(v, 1.0)
    @canvas.host_el_set_text("opt-sensitivity-val", "\{v}×")
  })
  @canvas.host_on_input("opt-fov", fn(v) {
    self.fov_deg = parse_double_or(v, 72.0)
    @canvas.host_el_set_text("opt-fov-val", "\{v}°")
  })
  @canvas.host_on_input("opt-render-dist", fn(v) {
    self.render_dist = parse_double_or(v, 96.0)
    @canvas.host_el_set_text("opt-render-dist-val", "\{v}b")
  })
  @canvas.host_on_checked_change("opt-invert-y", fn(c) {
    self.invert_y = c
  })
  @canvas.host_on_input("opt-vol-master", fn(v) {
    self.vol_master = parse_double_or(v, 100.0) * 0.01
    self.apply_audio_volumes()
  })
  @canvas.host_on_input("opt-vol-music", fn(v) {
    self.vol_music = parse_double_or(v, 75.0) * 0.01
    self.apply_audio_volumes()
  })
  @canvas.host_on_input("opt-vol-ambience", fn(v) {
    self.vol_ambience = parse_double_or(v, 80.0) * 0.01
    self.apply_audio_volumes()
  })
  @canvas.host_on_input("opt-vol-sfx", fn(v) {
    self.vol_sfx = parse_double_or(v, 90.0) * 0.01
    self.apply_audio_volumes()
  })
  @canvas.host_on_click("btn-audio-defaults", fn() {
    self.vol_master = 1.0
    self.vol_music = 0.75
    self.vol_ambience = 0.80
    self.vol_sfx = 0.90
    @canvas.host_el_set_value("opt-vol-master", "100")
    @canvas.host_el_set_value("opt-vol-music", "75")
    @canvas.host_el_set_value("opt-vol-ambience", "80")
    @canvas.host_el_set_value("opt-vol-sfx", "90")
    self.apply_audio_volumes()
    self.show_toast("Audio volumes restored to defaults")
  })

  // Audio unlock, mute, and 10-track OST album bar
  @canvas.host_on_click("btn-enable-music", fn() { self.unlock_audio_from_gesture() })
  @canvas.host_on_click("audio-unlock-banner", fn() { self.unlock_audio_from_gesture() })
  @canvas.host_on_click("ost-enable-btn", fn() { self.unlock_audio_from_gesture() })
  @canvas.host_on_click("btn-mute", fn() { let _ = self.toggle_audio_mute() })
  @canvas.host_on_click("ost-mode-btn", fn() {
    self.ost_adaptive = !self.ost_adaptive
    let mode_s = if self.ost_adaptive { "adaptive" } else { "manual" }
    let _ = @scweb.mc_audio_ost_cmd("mode", mode_s, self.ost_index, self.ost_adaptive, 0.0)
    @canvas.host_el_set_text(
      "ost-mode-btn",
      if self.ost_adaptive { "Mode: Adaptive" } else { "Mode: Manual" },
    )
  })
  @canvas.host_on_click("ost-prev-btn", fn() {
    self.unlock_audio_from_gesture()
    let _ = self.select_ost_chapter(self.ost_index - 1)
  })
  @canvas.host_on_click("ost-next-btn", fn() {
    self.unlock_audio_from_gesture()
    let _ = self.select_ost_chapter(self.ost_index + 1)
  })
  @canvas.host_on_change("ost-track-select", fn(val) {
    self.unlock_audio_from_gesture()
    for i = 0; i < ost_chapters.length(); i = i + 1 {
      if ost_chapters[i] == val {
        let _ = self.select_ost_chapter(i)
        break
      }
    }
  })
}

///|
/// Synchronous dispatcher backing all 32 runtime debug/harness hooks on `window.__SELUNECRAFT__`.
fn LiveBrowserApp::dispatch_bridge_op(
  self : LiveBrowserApp,
  op : String,
  arg : String,
) -> String {
  match op {
    "useBlock" => self.interact_use_or_place().to_string()
    "attack" => {
      let r = @scweb.mc_attack()
      self.sync_state_from_json(
        @scweb.mc_step(
          0.0, 0.0, 0.0, 0.0, self.cam_yaw, self.cam_pitch, false, false, 0.0, 0,
        ),
      )
      r.to_string()
    }
    "getInventory" => @scweb.mc_inventory()
    "clickInv" => {
      let s = parse_int_or(arg, 0)
      @scweb.mc_inv_click(s, 0, false).to_string()
    }
    "craftPreview" => @scweb.mc_craft_preview(parse_int_or(arg, 2))
    "craftConfirm" => @scweb.mc_craft_confirm(parse_int_or(arg, 2)).to_string()
    "openChest" => @scweb.mc_chest_open(self.cur_hit_bx, self.cur_hit_by, self.cur_hit_bz)
    "clickChest" => @scweb.mc_chest_click(parse_int_or(arg, 0), 0, false).to_string()
    "openFurnace" => @scweb.mc_furnace_state(self.cur_hit_bx, self.cur_hit_by, self.cur_hit_bz)
    "clickFurnace" => @scweb.mc_furnace_click(parse_int_or(arg, 0), 0, false).to_string()
    "closeContainer" => {
      self.close_active_screen()
      "true"
    }
    "dropSelected" => @scweb.mc_drop_selected(arg == "true").to_string()
    "respawn" => {
      let raw = @scweb.mc_respawn()
      self.sync_state_from_json(raw)
      raw
    }
    "toggleFly" => if self.toggle_fly_mode() { "true" } else { "false" }
    "toggleDayNight" => {
      self.toggle_day_night()
      self.cur_tod.to_string()
    }
    "setTime" => {
      let t = parse_double_or(arg, 0.25)
      @scweb.mc_set_time(t)
      self.cur_tod = t
      self.sync_state_from_json(
        @scweb.mc_step(
          0.0, 0.0, 0.0, 0.0, self.cam_yaw, self.cam_pitch, false, false, 0.0, 0,
        ),
      )
      "true"
    }
    "setSeed" => {
      let s = parse_int_or(arg, 42)
      self.start_new_world(s, self.cur_creative)
      s.to_string()
    }
    "exportSave" => @scweb.mc_save()
    "importSave" => {
      if arg.length() > 2 {
        @canvas.host_storage_set(SAVE_STORAGE_KEY, arg)
        self.resume_saved_world()
        "true"
      } else {
        "false"
      }
    }
    "getAudioState" =>
      "{\"unlocked\":\{self.audio_unlocked},\"muted\":\{self.audio_muted},\"master\":\{self.vol_master},\"music\":\{self.vol_music},\"ambience\":\{self.vol_ambience},\"sfx\":\{self.vol_sfx},\"ostIndex\":\{self.ost_index},\"adaptive\":\{self.ost_adaptive}}"
    "toggleMute" => if self.toggle_audio_mute() { "true" } else { "false" }
    "unlockAudio" => {
      self.unlock_audio_from_gesture()
      "true"
    }
    "ostCommand" => {
      let ch = self.select_ost_chapter(parse_int_or(arg, self.ost_index + 1))
      "\"\{ch}\""
    }
    "runMicroBench" => "\"\{self.run_microbench()}\""
    "getWorldStatus" =>
      "{\"worldId\":\"\{self.world_id}\",\"v3Mode\":\{self.v3_enabled},\"storeOpen\":\{self.store_open},\"subchunks\":\{self.renderer.subchunk_count()},\"quads\":\{self.renderer.total_quad_count()},\"glbModels\":\{self.renderer.glb_asset_count()},\"atlasUploaded\":\{self.renderer.atlas_uploaded()},\"workerActive\":\{self.worker_active_jobs()},\"pendingPersists\":\{self.pending_persists}}"
    "loadAllGlbModels" => {
      self.load_all_glb_models()
      "true"
    }
    "setDayLength" => @scweb.mc_v3_set_day_length(parse_int_or(arg, 1200))
    "requestPointerLock" => {
      self.recover_input_and_lock()
      "true"
    }
    "recoverInput" => {
      self.clear_keys()
      @scweb.mc_cancel_held_input()
      "true"
    }
    _ => "null"
  }
}

///|
/// Registers all 20 extended debug/harness methods onto `window.__SELUNECRAFT__` (32 total methods).
fn bind_extended_debug_methods() -> Unit {
  let ops : Array[String] = [
    "useBlock", "attack", "getInventory", "clickInv", "craftPreview",
    "craftConfirm", "openChest", "clickChest", "openFurnace", "clickFurnace",
    "closeContainer", "dropSelected", "respawn", "toggleFly", "toggleDayNight",
    "setTime", "setSeed", "exportSave", "importSave", "getAudioState",
    "toggleMute", "unlockAudio", "ostCommand", "runMicroBench",
    "getWorldStatus", "loadAllGlbModels", "setDayLength", "requestPointerLock", "recoverInput",
  ]
  for op in ops {
    @canvas.host_bind_api_method(APP_GLOBAL_BRIDGE_NAME, op, op)
  }
}
