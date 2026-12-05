///|
/// Pure-MoonBit UI controls (all 40 `index.html` controls), container screens
/// (Inventory 2x2, Crafting Table 3x3, Silverfire Furnace, Moonstone Chest),
/// audio/OST controls, settings, microbench, and 32 runtime debug/harness hooks
/// (`Audit P0-2`, `P0-3`, `P1-13`, `Audit P1-10`, `P2-15`).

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
  // Idempotent guard (`Audit P2-11`): avoid duplicate ambient/OST restarts on repeated gestures.
  if self.audio_unlocked {
    return
  }
  self.audio_unlocked = true
  if !self.audio_port.is_bootstrapped() {
    self.audio_port.bootstrap(1, self.shell.arena())
  }
  if !self.media_port.is_bootstrapped() {
    self.media_port.bootstrap(1, self.shell.arena())
  }
  let init_ch = ost_chapters[self.ost_index]
  let _ = @scweb.mc_audio_ost_cmd("play", init_ch, self.ost_index, self.ost_adaptive, 0.0)
  self.audio.unlock(true, preload_core=true, fn(_res) {
    let _ = self.audio.start_ambient_bed_url(
      "wind",
      "amb_wind_meadow",
      fn(_) { () },
    )
    // Read latest self.ost_index inside callback (`Audit P2-11`) so chapter changes during unlock stick.
    let live_ch = ost_chapters[self.ost_index]
    let _ = self.audio.switch_ost_track(live_ch, self.time_sec, fn(_) { () })
  })
  self.audio.set_volumes(
    master=self.vol_master,
    music=self.vol_music,
    ambience=self.vol_ambience,
    sfx=self.vol_sfx,
  )
  @canvas.host_el_set_hidden("audio-unlock-banner", true)
  @canvas.host_el_set_class("btn-enable-music", "needs-music", false)
  @canvas.host_el_set_text("btn-enable-music-label", "Music On")
  @canvas.host_el_set_text("ost-enable-btn", "Music Active")
  @canvas.host_el_set_text("ost-now-playing", ost_chapter_title(init_ch))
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
              Some(String(cue)) if cue.length() > 0 => {
                let emitter_id = match obj.get("emitterId") {
                  Some(Number(v, ..)) => v.to_int().to_string()
                  Some(String(s)) => s
                  _ => ""
                }
                let pos : @webaudio.Vec3d? = match
                  (obj.get("x"), obj.get("y"), obj.get("z")) {
                  (Some(Number(x, ..)), Some(Number(y, ..)), Some(Number(z, ..))) =>
                    Some({ x, y, z })
                  _ => None
                }
                evs.push(
                  @audio_v3.FrameAudioEvent::new(cue, emitter_id~, pos~),
                )
              }
              _ => ()
            }
          _ => ()
        }
      }
      if evs.length() > 0 {
        // Cooldown engine operates in milliseconds (`Audit P1-5`)
        let _ = self.audio.consume_events(evs, @canvas.host_now_ms())
      }
    }
    _ => ()
  }
}

///|
fn LiveBrowserApp::load_all_glb_models(self : LiveBrowserApp) -> Unit {
  if self.glb_manifest_loaded {
    return
  }
  self.glb_manifest_loaded = true
  @canvas.host_fetch_text("./assets/models/manifest.json", fn(ok, text) {
    if !ok || text.length() < 2 {
      self.glb_error_count = self.glb_error_count + 1
      return
    }
    let parsed = @json.parse(text) catch {
      _ => {
        self.glb_error_count = self.glb_error_count + 1
        @json.null
      }
    }
    match parsed {
      Object(root) =>
        match root.get("models") {
          Some(Array(models)) => {
            self.glb_expected_count = models.length()
            for m in models {
              match m {
                Object(mo) =>
                  match (mo.get("member_id"), mo.get("file")) {
                    (Some(String(mid)), Some(String(fname))) =>
                      @canvas.host_fetch_bytes("./assets/models/\{fname}", fn(ok2, bytes) {
                        if !ok2 || bytes.length() <= 12 {
                          self.glb_error_count = self.glb_error_count + 1
                          return
                        }
                        match
                          self.renderer.register_glb_bytes(
                            self.gl_port,
                            mid,
                            bytes,
                          ) {
                          Ok(_) =>
                            self.glb_parsed_count = self.glb_parsed_count + 1
                          Err(_) =>
                            self.glb_error_count = self.glb_error_count + 1
                        }
                      })
                    _ => self.glb_error_count = self.glb_error_count + 1
                  }
                _ => self.glb_error_count = self.glb_error_count + 1
              }
            }
          }
          _ => self.glb_error_count = self.glb_error_count + 1
        }
      _ => self.glb_error_count = self.glb_error_count + 1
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
/// Formats a serialized inventory/container slot JSON object into `"Name ×Count"` (or `""` if empty).
fn format_slot_item_label(entry : @json.Json) -> String {
  match entry {
    Object(so) => {
      let count = json_num_or(so, "count", 0.0).to_int()
      if count <= 0 {
        return ""
      }
      let name = match so.get("name") {
        Some(String(n)) if n.length() > 0 => n
        _ =>
          match so.get("id") {
            Some(String(k)) if k.length() > 0 => k
            _ => "Item"
          }
      }
      if count > 1 { "\{name} ×\{count}" } else { name }
    }
    _ => ""
  }
}

///|
fn extract_slot_labels(arr_opt : @json.Json?, expected : Int) -> Array[String] {
  let out : Array[String] = []
  match arr_opt {
    Some(Array(items)) =>
      for i = 0; i < expected; i = i + 1 {
        if i < items.length() {
          out.push(format_slot_item_label(items[i]))
        } else {
          out.push("")
        }
      }
    _ =>
      for _i = 0; _i < expected; _i = _i + 1 {
        out.push("")
      }
  }
  out
}

///|
fn LiveBrowserApp::render_slot_grid(
  self : LiveBrowserApp,
  grid_id : String,
  start_slot : Int,
  count : Int,
  labels : Array[String],
  label_offset : Int,
  on_click_slot : (Int) -> Unit,
) -> Unit {
  @canvas.host_el_clear_children(grid_id)
  for i = 0; i < count; i = i + 1 {
    let slot_idx = start_slot + i
    let btn_id = "\{grid_id}-s\{slot_idx}"
    let lbl_idx = label_offset + i
    let item_label = if lbl_idx >= 0 && lbl_idx < labels.length() {
      labels[lbl_idx]
    } else {
      ""
    }
    @canvas.host_el_append_child(grid_id, "button", btn_id, "inv-slot", "")
    @canvas.host_el_append_child(
      btn_id,
      "span",
      "",
      "slot-num",
      "\{i + 1}",
    )
    if item_label.length() > 0 {
      @canvas.host_el_append_child(
        btn_id,
        "span",
        "",
        "slot-item-label",
        item_label,
      )
      @canvas.host_el_set_attr(btn_id, "title", item_label)
      @canvas.host_el_set_attr(btn_id, "data-item", item_label)
    }
    let captured = slot_idx
    @canvas.host_on_click(btn_id, fn() {
      on_click_slot(captured)
      self.refresh_active_screen()
    })
  }
}

///|
fn LiveBrowserApp::render_single_container_slot(
  self : LiveBrowserApp,
  mount_id : String,
  slot_idx : Int,
  label : String,
  on_click_slot : (Int) -> Unit,
) -> Unit {
  @canvas.host_el_clear_children(mount_id)
  let btn_id = "\{mount_id}-btn"
  @canvas.host_el_append_child(mount_id, "button", btn_id, "inv-slot", label)
  @canvas.host_el_set_attr(btn_id, "title", label)
  let captured = slot_idx
  @canvas.host_on_click(btn_id, fn() {
    on_click_slot(captured)
    self.refresh_active_screen()
  })
}

///|
fn LiveBrowserApp::refresh_active_screen(self : LiveBrowserApp) -> Unit {
  let inv_raw = @scweb.mc_inventory()
  let inv_parsed = @json.parse(inv_raw) catch { _ => @json.null }
  let (inv_labels, craft_labels) = match inv_parsed {
    Object(iobj) =>
      (
        extract_slot_labels(iobj.get("slots"), 36),
        extract_slot_labels(iobj.get("craftGrid"), 9),
      )
    _ => (extract_slot_labels(None, 36), extract_slot_labels(None, 9))
  }
  match self.active_screen {
    "inventory" => {
      let inv_cb = fn(slot) { let _ = @scweb.mc_inv_click(slot, 0, false) }
      self.render_slot_grid("inv-craft-grid", 36, 4, craft_labels, 0, inv_cb)
      self.render_slot_grid("inv-backpack-grid", 9, 27, inv_labels, 9, inv_cb)
      self.render_slot_grid("inv-hotbar-grid", 0, 9, inv_labels, 0, inv_cb)
      let preview = @scweb.mc_craft_preview(2)
      let out_lbl = if preview.length() > 2 {
        let p = @json.parse(preview) catch { _ => @json.null }
        let formatted = format_slot_item_label(p)
        if formatted.length() > 0 { formatted } else { "Craft" }
      } else {
        ""
      }
      @canvas.host_el_set_text("inv-craft-out", out_lbl)
    }
    "crafting" => {
      let craft_cb = fn(slot) { let _ = @scweb.mc_inv_click(slot, 0, false) }
      self.render_slot_grid("table-craft-grid", 36, 9, craft_labels, 0, craft_cb)
      self.render_slot_grid("table-backpack-grid", 9, 27, inv_labels, 9, craft_cb)
      self.render_slot_grid("table-hotbar-grid", 0, 9, inv_labels, 0, craft_cb)
      let preview = @scweb.mc_craft_preview(3)
      let out_lbl = if preview.length() > 2 {
        let p = @json.parse(preview) catch { _ => @json.null }
        let formatted = format_slot_item_label(p)
        if formatted.length() > 0 { formatted } else { "Craft" }
      } else {
        ""
      }
      @canvas.host_el_set_text("table-craft-out", out_lbl)
    }
    "furnace" => {
      let fjson = @scweb.mc_furnace_state(
        self.container_x,
        self.container_y,
        self.container_z,
      )
      let mut in_lbl = "In"
      let mut fuel_lbl = "Fuel"
      let mut out_lbl = "Out"
      let mut burn_s = 0
      let mut prog_pct = 0
      if fjson.length() > 2 {
        let parsed = @json.parse(fjson) catch { _ => @json.null }
        match parsed {
          Object(fobj) => {
            burn_s = (json_num_or(fobj, "burnRemainingMs", 0.0) / 1000.0).to_int()
            let prog = json_num_or(fobj, "smeltProgressMs", 0.0)
            let total = json_num_or(fobj, "smeltDurationMs", 8000.0)
            prog_pct = if total > 0.0 {
              (prog * 100.0 / total).to_int()
            } else {
              0
            }
            match fobj.get("input") {
              Some(entry) => {
                let lbl = format_slot_item_label(entry)
                if lbl.length() > 0 {
                  in_lbl = lbl
                }
              }
              None => ()
            }
            match fobj.get("fuel") {
              Some(entry) => {
                let lbl = format_slot_item_label(entry)
                if lbl.length() > 0 {
                  fuel_lbl = lbl
                }
              }
              None => ()
            }
            match fobj.get("output") {
              Some(entry) => {
                let lbl = format_slot_item_label(entry)
                if lbl.length() > 0 {
                  out_lbl = lbl
                }
              }
              None => ()
            }
          }
          _ => ()
        }
      }
      @canvas.host_el_set_text(
        "furnace-status-pill",
        if burn_s > 0 { "Smelting" } else { "Idle" },
      )
      @canvas.host_el_set_text("furnace-burn-label", "\{burn_s}s")
      @canvas.host_el_set_text("furnace-progress-label", "\{prog_pct}%")
      // Furnace slot indices (`bridge.mbt:4823`): 0=in, 1=fuel, 2=out, 3..38=player inv (`Audit P1-2`)
      let furn_cb = fn(slot) { let _ = @scweb.mc_furnace_click(slot, 0, false) }
      self.render_single_container_slot("furnace-slot-input", 0, in_lbl, furn_cb)
      self.render_single_container_slot("furnace-slot-fuel", 1, fuel_lbl, furn_cb)
      self.render_single_container_slot("furnace-slot-output", 2, out_lbl, furn_cb)
      self.render_slot_grid("furnace-backpack-grid", 12, 27, inv_labels, 9, furn_cb)
      self.render_slot_grid("furnace-hotbar-grid", 3, 9, inv_labels, 0, furn_cb)
    }
    "chest" => {
      let cjson = @scweb.mc_chest_open(
        self.container_x,
        self.container_y,
        self.container_z,
      )
      let chest_labels = match (@json.parse(cjson) catch { _ => @json.null }) {
        Object(cobj) => extract_slot_labels(cobj.get("slots"), 27)
        _ => extract_slot_labels(None, 27)
      }
      @canvas.host_el_set_text(
        "chest-pos-label",
        "Position (\{self.container_x}, \{self.container_y}, \{self.container_z})",
      )
      // Chest slot indices (`bridge.mbt:4737`): 0..26=chest, 27..62=player inv (`Audit P1-2`)
      let chest_cb = fn(slot) { let _ = @scweb.mc_chest_click(slot, 0, false) }
      self.render_slot_grid("chest-storage-grid", 0, 27, chest_labels, 0, chest_cb)
      self.render_slot_grid("chest-backpack-grid", 36, 27, inv_labels, 9, chest_cb)
      self.render_slot_grid("chest-hotbar-grid", 27, 9, inv_labels, 0, chest_cb)
    }
    _ => ()
  }
}

///|
fn LiveBrowserApp::open_screen(self : LiveBrowserApp, name : String) -> Unit {
  self.close_active_screen()
  self.active_screen = name
  self.container_x = self.cur_hit_bx
  self.container_y = self.cur_hit_by
  self.container_z = self.cur_hit_bz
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
/// Flight toggle strictly backed by engine `mc_step(..., toggle_fly=true, ...)` (`Audit P1-1`, `Audit P1-3`, `Audit P1-1`).
fn LiveBrowserApp::toggle_fly_mode(self : LiveBrowserApp) -> Bool {
  self.pending_fly_toggle = true
  if self.playing {
    self.pending_fly_toggle = false
    let raw = @scweb.mc_step(
      0.0,
      0.0,
      0.0,
      0.0,
      self.cam_yaw,
      self.cam_pitch,
      false,
      true,
      0.0,
      0,
    )
    self.sync_state_from_json(raw)
  }
  @canvas.host_el_set_attr(
    "btn-fly",
    "aria-pressed",
    if self.fly_enabled { "true" } else { "false" },
  )
  if self.fly_enabled {
    self.show_toast("Flight enabled")
  } else if !self.cur_creative {
    self.show_toast("Flight requires Creative mode")
  } else {
    self.show_toast("Flight disabled")
  }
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
    self.save_world_durable(fn(_ok, _bytes, _conflict, msg) {
      self.show_toast(msg)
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
      if @canvas.host_storage_set_checked(SAVE_STORAGE_KEY, content) {
        @canvas.host_el_set_hidden("btn-resume-save", false)
        self.resume_saved_world()
        self.show_toast("Imported saved world")
      } else {
        self.show_toast("Import failed: browser storage denied or full")
      }
    }
  })
  @canvas.host_on_click("btn-quit-title", fn() {
    self.save_world_durable(fn(ok, _bytes, _conflict, msg) {
      if !ok {
        self.show_toast(msg)
      }
      self.playing = false
      self.close_active_screen()
      @canvas.host_el_set_hidden("title-overlay", false)
    })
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
  // Player-facing Save Conflict Resolution Dialog buttons (`Audit P1-2`, `P1-3`)
  @canvas.host_on_click("btn-conflict-keep-disk", fn() {
    match self.session.first_conflict() {
      Some(snap) => {
        let _ = self.apply_conflict_keep_disk(snap.cx, snap.cz)
      }
      None => self.hide_conflict_dialog()
    }
  })
  @canvas.host_on_click("btn-conflict-overwrite", fn() {
    match self.session.first_conflict() {
      Some(snap) => {
        let _ = self.apply_conflict_overwrite(snap.cx, snap.cz)
      }
      None => self.hide_conflict_dialog()
    }
  })
  @canvas.host_on_click("btn-conflict-dismiss", fn() {
    self.hide_conflict_dialog()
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
    "openChest" => {
      let raw = @scweb.mc_chest_open(self.cur_hit_bx, self.cur_hit_by, self.cur_hit_bz)
      if raw.length() > 2 {
        self.open_screen("chest")
      }
      raw
    }
    "clickChest" => @scweb.mc_chest_click(parse_int_or(arg, 0), 0, false).to_string()
    "openFurnace" => {
      let raw = @scweb.mc_furnace_state(self.cur_hit_bx, self.cur_hit_by, self.cur_hit_bz)
      if raw.length() > 2 {
        self.open_screen("furnace")
      }
      raw
    }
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
    "getWorldStatus" => {
      let rc = self.gl_port.registry_counts()
      let active_p = self.active_persist_count()
      let conflict_n = self.session.conflict_count()
      let failed_n = self.session.terminal_failure_count()
      "{\"worldId\":\"\{self.world_id}\",\"v3Mode\":\{self.v3_enabled},\"storeOpen\":\{self.store_open},\"subchunks\":\{self.renderer.subchunk_count()},\"quads\":\{self.renderer.total_quad_count()},\"glbModels\":\{self.renderer.glb_asset_count()},\"glbParsedCount\":\{self.glb_parsed_count},\"glbErrorCount\":\{self.glb_error_count},\"glbExpectedCount\":\{self.glb_expected_count},\"atlasUploaded\":\{self.renderer.atlas_uploaded()},\"workerActive\":\{self.worker_active_jobs()},\"pendingPersists\":\{active_p},\"conflictCount\":\{conflict_n},\"terminalFailureCount\":\{failed_n},\"health\":\{self.cur_health},\"hunger\":\{self.cur_hunger},\"dead\":\{self.cur_dead},\"flying\":\{self.fly_enabled},\"vitalsChangeGen\":\{self.vitals_change_gen},\"contextRestoreErrors\":\{self.context_restore_errors},\"glRegistries\":{\"canvases\":\{rc.canvases},\"contexts\":\{rc.contexts},\"objects\":\{rc.objects},\"programUniformSets\":\{rc.program_uniform_sets},\"contextListeners\":\{rc.context_listeners}}}"
    }
    "resolveConflictKeepDisk" => {
      let (cx, cz) = parse_chunk_pair(arg)
      if self.apply_conflict_keep_disk(cx, cz) { "true" } else { "false" }
    }
    "resolveConflictOverwrite" => {
      let (cx, cz) = parse_chunk_pair(arg)
      if self.apply_conflict_overwrite(cx, cz) { "true" } else { "false" }
    }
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
    // Restored harness hooks backed strictly by MoonBit state (`Audit P1-10`)
    "buildSavePayload" => @scweb.mc_save()
    "selectOstTrack" => {
      let mut chosen = -1
      for i = 0; i < ost_chapters.length(); i = i + 1 {
        if ost_chapters[i] == arg ||
          (arg.length() > 0 && ost_chapters[i].contains(arg)) {
          chosen = i
          break
        }
      }
      let idx = if chosen >= 0 { chosen } else { parse_int_or(arg, self.ost_index) }
      let ch = self.select_ost_chapter(idx)
      "\"\{ch}\""
    }
    "isContainerOpen" =>
      if self.active_screen.length() > 0 { "true" } else { "false" }
    "getWorldEnteredOrLoaded" =>
      if self.world_entered_or_loaded { "true" } else { "false" }
    "applyHostSettings" => {
      if arg.length() >= 2 {
        let parsed = @json.parse(arg) catch { _ => @json.null }
        match parsed {
          Object(sobj) => {
            let norm_vol = fn(v : Double) -> Double {
              let scaled = if v > 1.0 { v * 0.01 } else { v }
              if scaled < 0.0 { 0.0 } else if scaled > 1.0 { 1.0 } else { scaled }
            }
            self.mouse_sensitivity = json_num_or(
              sobj,
              "sensitivity",
              self.mouse_sensitivity,
            )
            self.fov_deg = json_num_or(sobj, "fov", self.fov_deg)
            self.render_dist = json_num_or(sobj, "renderDist", self.render_dist)
            self.invert_y = json_bool_or(sobj, "invertY", self.invert_y)
            self.vol_master = norm_vol(json_num_or(sobj, "volMaster", self.vol_master))
            self.vol_music = norm_vol(json_num_or(sobj, "volMusic", self.vol_music))
            self.vol_ambience = norm_vol(
              json_num_or(sobj, "volAmbience", self.vol_ambience),
            )
            self.vol_sfx = norm_vol(json_num_or(sobj, "volSfx", self.vol_sfx))
            @canvas.host_el_set_value("opt-vol-master", "\{(self.vol_master * 100.0 + 0.5).to_int()}")
            @canvas.host_el_set_value("opt-vol-music", "\{(self.vol_music * 100.0 + 0.5).to_int()}")
            @canvas.host_el_set_value("opt-vol-ambience", "\{(self.vol_ambience * 100.0 + 0.5).to_int()}")
            @canvas.host_el_set_value("opt-vol-sfx", "\{(self.vol_sfx * 100.0 + 0.5).to_int()}")
            self.apply_audio_volumes()
          }
          _ => ()
        }
      }
      "{\"sensitivity\":\{self.mouse_sensitivity},\"fov\":\{self.fov_deg},\"renderDist\":\{self.render_dist},\"invertY\":\{self.invert_y},\"volMaster\":\{self.vol_master},\"volMusic\":\{self.vol_music},\"volAmbience\":\{self.vol_ambience},\"volSfx\":\{self.vol_sfx}}"
    }
    "setOstMode" => {
      self.ost_adaptive = if arg == "manual" || arg == "false" {
        false
      } else if arg == "adaptive" || arg == "true" {
        true
      } else {
        !self.ost_adaptive
      }
      let mode_s = if self.ost_adaptive { "adaptive" } else { "manual" }
      let _ = @scweb.mc_audio_ost_cmd(
        "mode",
        mode_s,
        self.ost_index,
        self.ost_adaptive,
        0.0,
      )
      @canvas.host_el_set_text(
        "ost-mode-btn",
        if self.ost_adaptive { "Mode: Adaptive" } else { "Mode: Manual" },
      )
      "{\"adaptive\":\{self.ost_adaptive},\"mode\":\"\{mode_s}\"}"
    }
    "getOstInfo" => {
      let id = ost_chapters[self.ost_index]
      let title = ost_chapter_title(id)
      let mode_s = if self.ost_adaptive { "adaptive" } else { "manual" }
      "{\"index\":\{self.ost_index},\"id\":\"\{id}\",\"title\":\"\{title}\",\"adaptive\":\{self.ost_adaptive},\"mode\":\"\{mode_s}\",\"trackCount\":\{ost_chapters.length()},\"unlocked\":\{self.audio_unlocked},\"muted\":\{self.audio_muted}}"
    }
    "__selunecraftInputDebug" =>
      "{\"playing\":\{self.playing},\"activeScreen\":\"\{self.active_screen}\",\"flying\":\{self.fly_enabled},\"pendingFlyToggle\":\{self.pending_fly_toggle},\"keys\":{\"w\":\{self.key_w},\"s\":\{self.key_s},\"a\":\{self.key_a},\"d\":\{self.key_d},\"space\":\{self.key_space},\"shift\":\{self.key_shift}},\"dragging\":\{self.dragging},\"breakHeld\":\{self.break_held},\"yaw\":\{self.cam_yaw},\"pitch\":\{self.cam_pitch},\"sensitivity\":\{self.mouse_sensitivity},\"invertY\":\{self.invert_y}}"
    "__selunecraftAudioDebug" => {
      let snap = self.audio.snapshot()
      let id = ost_chapters[self.ost_index]
      "{\"unlocked\":\{self.audio_unlocked},\"muted\":\{self.audio_muted},\"master\":\{self.vol_master},\"music\":\{self.vol_music},\"ambience\":\{self.vol_ambience},\"sfx\":\{self.vol_sfx},\"ostIndex\":\{self.ost_index},\"ostTrack\":\"\{id}\",\"adaptive\":\{self.ost_adaptive},\"lastCue\":\"\{snap.last_cue}\",\"activeOstTrack\":\"\{snap.active_ost_track}\",\"totalCues\":\{snap.total_cues},\"totalTakes\":\{snap.total_takes}}"
    }
    _ => "null"
  }
}

fn parse_chunk_pair(raw : String) -> (Int, Int) {
  let parsed = @json.parse(raw) catch { _ => @json.null }
  match parsed {
    Array(items) if items.length() >= 2 =>
      match (items[0], items[1]) {
        (Number(x, ..), Number(z, ..)) => (x.to_int(), z.to_int())
        _ => (0, 0)
      }
    Object(obj) =>
      (
        json_num_or(obj, "cx", 0.0).to_int(),
        json_num_or(obj, "cz", 0.0).to_int(),
      )
    _ => (parse_int_or(raw, 0), 0)
  }
}

///|
/// Registers all extended debug/harness methods onto `window.__SELUNECRAFT__` and global callable debug functions.
fn bind_extended_debug_methods() -> Unit {
  let ops : Array[String] = [
    "useBlock", "attack", "getInventory", "clickInv", "craftPreview",
    "craftConfirm", "openChest", "clickChest", "openFurnace", "clickFurnace",
    "closeContainer", "dropSelected", "respawn", "toggleFly", "toggleDayNight",
    "setTime", "setSeed", "exportSave", "importSave", "getAudioState",
    "toggleMute", "unlockAudio", "ostCommand", "runMicroBench",
    "getWorldStatus", "loadAllGlbModels", "setDayLength", "requestPointerLock", "recoverInput",
    "buildSavePayload", "selectOstTrack", "isContainerOpen", "getWorldEnteredOrLoaded",
    "applyHostSettings", "setOstMode", "getOstInfo",
    "resolveConflictKeepDisk", "resolveConflictOverwrite",
    "__selunecraftInputDebug", "__selunecraftAudioDebug",
  ]
  for op in ops {
    @canvas.host_bind_api_method(APP_GLOBAL_BRIDGE_NAME, op, op)
  }
  @canvas.host_bind_window_getter(
    APP_GLOBAL_BRIDGE_NAME,
    "__selunecraftInputDebug",
    "__selunecraftInputDebug",
  )
  @canvas.host_bind_window_getter(
    APP_GLOBAL_BRIDGE_NAME,
    "__selunecraftAudioDebug",
    "__selunecraftAudioDebug",
  )
}
