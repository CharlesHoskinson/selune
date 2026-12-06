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
fn LiveBrowserApp::sync_audio_prompt_ui(self : LiveBrowserApp) -> Unit {
  let show_prompt = self.audio.is_prompt_visible()
  if show_prompt != self.hud_last_audio_prompt {
    self.hud_last_audio_prompt = show_prompt
    @canvas.host_el_set_hidden("audio-unlock-banner", !show_prompt)
    @canvas.host_el_set_class("btn-enable-music", "needs-music", show_prompt)
    @canvas.host_el_set_text(
      "btn-enable-music-label",
      if show_prompt { "Enable Music" } else { "Music On" },
    )
    @canvas.host_el_set_text(
      "ost-enable-btn",
      if show_prompt { "Enable Music" } else { "Music Active" },
    )
  }
}

///|
fn LiveBrowserApp::unlock_audio_from_gesture(self : LiveBrowserApp) -> Unit {
  // Retry OST on repeat gestures if deck is not playing (`F2`/`F4`/`F5` recovery), while keeping SFX unlock idempotent.
  if self.audio_unlocked {
    if !self.audio.is_ost_deck_playing() {
      let live_ch = ost_chapters[self.ost_index]
      let _ = self.audio.retry_from_gesture(live_ch, self.time_sec, fn(_) {
        self.sync_audio_prompt_ui()
      })
    }
    self.sync_audio_prompt_ui()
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
    self.cur_ost_track = live_ch
    let _ = self.audio.switch_ost_track(live_ch, self.time_sec, fn(_) {
      self.sync_audio_prompt_ui()
    })
    self.sync_audio_prompt_ui()
  })
  self.audio.set_volumes(
    master=self.vol_master,
    music=self.vol_music,
    ambience=self.vol_ambience,
    sfx=self.vol_sfx,
  )
  self.sync_audio_prompt_ui()
  self.sync_ost_metadata_ui()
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
  self.cur_ost_track = id
  let _ = @scweb.mc_audio_ost_cmd("select", id, safe, self.ost_adaptive, 0.0)
  if self.audio_unlocked {
    let _ = self.audio.switch_ost_track(id, self.time_sec, fn(_) { () })
  }
  @canvas.host_el_set_value("ost-track-select", id)
  self.sync_ost_metadata_ui()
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
  if self.audio_unlocked {
    let _ = self.audio.play_ui_click(@canvas.host_now_ms())
  }
  @scweb.mc_close_container()
  self.active_screen = ""
  @canvas.host_el_set_hidden("screen-backdrop", true)
  @canvas.host_el_set_hidden("screen-inventory", true)
  @canvas.host_el_set_hidden("screen-crafting", true)
  @canvas.host_el_set_hidden("screen-furnace", true)
  @canvas.host_el_set_hidden("screen-chest", true)
  @canvas.host_el_set_hidden("cursor-stack", true)
  self.refresh_hotbar_from_inventory()
  self.sync_state_from_json(
    @scweb.mc_step(
      0.0,
      0.0,
      0.0,
      0.0,
      self.cam_yaw,
      self.cam_pitch,
      false,
      false,
      0.0,
      0,
    ),
  )
  self.sync_crosshair_visibility()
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
fn extract_slot_jsons(arr_opt : @json.Json?, expected : Int) -> Array[@json.Json] {
  let out : Array[@json.Json] = []
  match arr_opt {
    Some(Array(items)) =>
      for i = 0; i < expected; i = i + 1 {
        if i < items.length() {
          out.push(items[i])
        } else {
          out.push(@json.null)
        }
      }
    _ =>
      for _i = 0; _i < expected; _i = _i + 1 {
        out.push(@json.null)
      }
  }
  out
}

///|
fn LiveBrowserApp::render_slot_grid_icons(
  self : LiveBrowserApp,
  grid_id : String,
  start_slot : Int,
  count : Int,
  entries : Array[@json.Json],
  entry_offset : Int,
  on_click_slot : (Int) -> Unit,
) -> Unit {
  @canvas.host_el_clear_children(grid_id)
  for i = 0; i < count; i = i + 1 {
    let slot_idx = start_slot + i
    let btn_id = "\{grid_id}-s\{slot_idx}"
    let icon_id = "\{btn_id}-ic"
    let cnt_id = "\{btn_id}-ct"
    let dt_id = "\{btn_id}-dt"
    let df_id = "\{btn_id}-df"
    let e_idx = entry_offset + i
    let entry : @json.Json = if e_idx >= 0 && e_idx < entries.length() {
      entries[e_idx]
    } else {
      @json.null
    }
    @canvas.host_el_append_child(grid_id, "button", btn_id, "inv-slot", "")
    @canvas.host_el_append_child(btn_id, "span", icon_id, "slot-icon-wrap", "")
    @canvas.host_el_append_child(btn_id, "span", cnt_id, "slot-count", "")
    @canvas.host_el_append_child(btn_id, "span", dt_id, "slot-dur-track hidden", "")
    @canvas.host_el_append_child(dt_id, "span", df_id, "slot-dur-fill", "")
    let item_label = render_slot_icon_and_meta(icon_id, cnt_id, dt_id, df_id, entry, 0)
    if item_label.length() > 0 {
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
fn LiveBrowserApp::render_single_container_slot_icon(
  self : LiveBrowserApp,
  mount_id : String,
  slot_idx : Int,
  fallback_lbl : String,
  entry : @json.Json,
  on_click_slot : (Int) -> Unit,
) -> Unit {
  @canvas.host_el_clear_children(mount_id)
  let btn_id = "\{mount_id}-btn"
  let icon_id = "\{btn_id}-ic"
  let cnt_id = "\{btn_id}-ct"
  let dt_id = "\{btn_id}-dt"
  let df_id = "\{btn_id}-df"
  @canvas.host_el_append_child(mount_id, "button", btn_id, "inv-slot", "")
  @canvas.host_el_append_child(btn_id, "span", icon_id, "slot-icon-wrap", "")
  @canvas.host_el_append_child(btn_id, "span", cnt_id, "slot-count", "")
  @canvas.host_el_append_child(btn_id, "span", dt_id, "slot-dur-track hidden", "")
  @canvas.host_el_append_child(dt_id, "span", df_id, "slot-dur-fill", "")
  let lbl = render_slot_icon_and_meta(icon_id, cnt_id, dt_id, df_id, entry, 0)
  @canvas.host_el_set_attr(
    btn_id,
    "title",
    if lbl.length() > 0 { lbl } else { fallback_lbl },
  )
  let captured = slot_idx
  @canvas.host_on_click(btn_id, fn() {
    on_click_slot(captured)
    self.refresh_active_screen()
  })
}

///|
/// Renders the bordered `.inv-slot` crafting result box (with `.craft-ready` + live 16×16 pixel-art icon when craftable,
/// or a clean empty bordered slot box when no recipe matches yet, `#449`).
fn LiveBrowserApp::render_craft_output_slot(
  self : LiveBrowserApp,
  mount_id : String,
  grid_size : Int,
) -> Unit {
  let preview = @scweb.mc_craft_preview(grid_size)
  let entry : @json.Json = if preview.length() > 2 {
    @json.parse(preview) catch { _ => @json.null }
  } else {
    @json.null
  }
  @canvas.host_el_clear_children(mount_id)
  let btn_id = "\{mount_id}-btn"
  let icon_id = "\{btn_id}-ic"
  let cnt_id = "\{btn_id}-ct"
  let dt_id = "\{btn_id}-dt"
  let df_id = "\{btn_id}-df"
  let ready = format_slot_item_label(entry).length() > 0
  let cls = if ready { "inv-slot craft-ready" } else { "inv-slot" }
  @canvas.host_el_append_child(mount_id, "button", btn_id, cls, "")
  @canvas.host_el_append_child(btn_id, "span", icon_id, "slot-icon-wrap", "")
  @canvas.host_el_append_child(btn_id, "span", cnt_id, "slot-count", "")
  @canvas.host_el_append_child(btn_id, "span", dt_id, "slot-dur-track hidden", "")
  @canvas.host_el_append_child(dt_id, "span", df_id, "slot-dur-fill", "")
  let lbl = render_slot_icon_and_meta(icon_id, cnt_id, dt_id, df_id, entry, 0)
  @canvas.host_el_set_attr(
    btn_id,
    "title",
    if lbl.length() > 0 { lbl } else { "Crafting Result" },
  )
  let gs = grid_size
  @canvas.host_on_click(btn_id, fn() {
    let _ = @scweb.mc_craft_confirm(gs)
    self.refresh_active_screen()
    self.refresh_hotbar_from_inventory()
    self.sync_state_from_json(
      @scweb.mc_step(
        0.0,
        0.0,
        0.0,
        0.0,
        self.cam_yaw,
        self.cam_pitch,
        false,
        false,
        0.0,
        0,
      ),
    )
  })
}

///|
fn LiveBrowserApp::refresh_active_screen(self : LiveBrowserApp) -> Unit {
  let inv_raw = @scweb.mc_inventory()
  let inv_parsed = @json.parse(inv_raw) catch { _ => @json.null }
  let (inv_entries, craft_entries, cursor_entry) = match inv_parsed {
    Object(iobj) =>
      (
        extract_slot_jsons(iobj.get("slots"), 36),
        extract_slot_jsons(iobj.get("craftGrid"), 9),
        match iobj.get("cursor") {
          Some(c) => c
          None => @json.null
        },
      )
    _ => (extract_slot_jsons(None, 36), extract_slot_jsons(None, 9), @json.null)
  }
  self.refresh_cursor_stack_dom(cursor_entry)
  match self.active_screen {
    "inventory" => {
      let inv_cb = fn(slot) { let _ = @scweb.mc_inv_click(slot, 0, false) }
      self.render_slot_grid_icons("inv-craft-grid", 36, 4, craft_entries, 0, inv_cb)
      self.render_slot_grid_icons("inv-backpack-grid", 9, 27, inv_entries, 9, inv_cb)
      self.render_slot_grid_icons("inv-hotbar-grid", 0, 9, inv_entries, 0, inv_cb)
      self.render_craft_output_slot("inv-craft-out", 2)
    }
    "crafting" => {
      let craft_cb = fn(slot) { let _ = @scweb.mc_inv_click(slot, 0, false) }
      self.render_slot_grid_icons("table-craft-grid", 36, 9, craft_entries, 0, craft_cb)
      self.render_slot_grid_icons("table-backpack-grid", 9, 27, inv_entries, 9, craft_cb)
      self.render_slot_grid_icons("table-hotbar-grid", 0, 9, inv_entries, 0, craft_cb)
      self.render_craft_output_slot("table-craft-out", 3)
    }
    "furnace" => {
      let fjson = @scweb.mc_furnace_state(
        self.container_x,
        self.container_y,
        self.container_z,
      )
      let mut in_entry : @json.Json = @json.null
      let mut fuel_entry : @json.Json = @json.null
      let mut out_entry : @json.Json = @json.null
      let mut burn_s = 0
      let mut burn_pct = 0
      let mut prog_pct = 0
      if fjson.length() > 2 {
        let parsed = @json.parse(fjson) catch { _ => @json.null }
        match parsed {
          Object(fobj) => {
            let burn_rem = json_num_or(fobj, "burnRemainingMs", 0.0)
            let burn_tot = json_num_or(fobj, "burnDurationMs", 10000.0)
            burn_s = (burn_rem / 1000.0).to_int()
            burn_pct = if burn_tot > 0.0 {
              (burn_rem * 100.0 / burn_tot).to_int()
            } else if burn_rem > 0.0 {
              100
            } else {
              0
            }
            let prog = json_num_or(fobj, "smeltProgressMs", 0.0)
            let total = json_num_or(fobj, "smeltDurationMs", 8000.0)
            prog_pct = if total > 0.0 {
              (prog * 100.0 / total).to_int()
            } else {
              0
            }
            match fobj.get("input") {
              Some(entry) => in_entry = entry
              None => ()
            }
            match fobj.get("fuel") {
              Some(entry) => fuel_entry = entry
              None => ()
            }
            match fobj.get("output") {
              Some(entry) => out_entry = entry
              None => ()
            }
          }
          _ => ()
        }
      }
      let clamp_pct = fn(v : Int) -> Int {
        if v < 0 { 0 } else if v > 100 { 100 } else { v }
      }
      @canvas.host_el_set_text(
        "furnace-status-pill",
        if burn_s > 0 { "Smelting" } else { "Idle" },
      )
      @canvas.host_el_set_text("furnace-burn-label", "\{burn_s}s")
      @canvas.host_el_set_text("furnace-progress-label", "\{clamp_pct(prog_pct)}%")
      @canvas.host_el_set_style_prop("furnace-flame-fill", "height", "\{clamp_pct(burn_pct)}%")
      @canvas.host_el_set_style_prop("furnace-progress-fill", "width", "\{clamp_pct(prog_pct)}%")
      let furn_cb = fn(slot) { let _ = @scweb.mc_furnace_click(slot, 0, false) }
      self.render_single_container_slot_icon("furnace-slot-input", 0, "In", in_entry, furn_cb)
      self.render_single_container_slot_icon("furnace-slot-fuel", 1, "Fuel", fuel_entry, furn_cb)
      self.render_single_container_slot_icon("furnace-slot-output", 2, "Out", out_entry, furn_cb)
      self.render_slot_grid_icons("furnace-backpack-grid", 12, 27, inv_entries, 9, furn_cb)
      self.render_slot_grid_icons("furnace-hotbar-grid", 3, 9, inv_entries, 0, furn_cb)
    }
    "chest" => {
      let cjson = @scweb.mc_chest_open(
        self.container_x,
        self.container_y,
        self.container_z,
      )
      let chest_entries = match (@json.parse(cjson) catch { _ => @json.null }) {
        Object(cobj) => extract_slot_jsons(cobj.get("slots"), 27)
        _ => extract_slot_jsons(None, 27)
      }
      @canvas.host_el_set_text(
        "chest-pos-label",
        "Position (\{self.container_x}, \{self.container_y}, \{self.container_z})",
      )
      let chest_cb = fn(slot) { let _ = @scweb.mc_chest_click(slot, 0, false) }
      self.render_slot_grid_icons("chest-storage-grid", 0, 27, chest_entries, 0, chest_cb)
      self.render_slot_grid_icons("chest-backpack-grid", 36, 27, inv_entries, 9, chest_cb)
      self.render_slot_grid_icons("chest-hotbar-grid", 27, 9, inv_entries, 0, chest_cb)
    }
    _ => ()
  }
  self.render_recipe_journal_for_screen(self.active_screen)
}

///|
fn LiveBrowserApp::open_screen(self : LiveBrowserApp, name : String) -> Unit {
  self.reset_input_ownership(clear_zombie=false, exit_lock=true)
  self.close_active_screen()
  self.active_screen = name
  if self.audio_unlocked {
    let _ = self.audio.play_ui_click(@canvas.host_now_ms())
  }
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
  self.sync_crosshair_visibility()
  self.sync_look_hint()
  self.sync_input_recovery_hint()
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
/// Wires ALL 40 UI controls in `index.html` cleanly in pure MoonBit (zero inline HTML handlers).
fn LiveBrowserApp::wire_all_ui_controls(self : LiveBrowserApp) -> Unit {
  // Play / Resume / Save / Export / Import / Quit
  @canvas.host_el_set_disabled("btn-play", false)
  @canvas.host_el_set_text("btn-play", "Play World")
  @canvas.host_on_click("btn-play", fn() {
    self.run_in_user_gesture(fn() {
      self.unlock_audio_from_gesture()
      if self.has_entered_once && !self.playing {
        self.playing = true
        self.focused_settings_input = ""
        @canvas.host_el_set_hidden("title-overlay", true)
        @canvas.host_el_focus("gl-canvas")
        if !self.is_dom_pointer_locked() {
          let _ = self.request_canvas_pointer_lock(allow_while_entering=true)
        }
        self.sync_crosshair_visibility()
        self.sync_look_hint()
        self.sync_input_recovery_hint()
      } else {
        let seed = parse_int_or(@canvas.host_el_get_value("seed-input"), 42)
        self.start_new_world(seed, self.selected_mode_creative)
        @canvas.host_el_focus("gl-canvas")
        if !self.is_dom_pointer_locked() {
          let _ = self.request_canvas_pointer_lock(allow_while_entering=true)
        }
      }
    })
  })
  @canvas.host_on_click("btn-resume-save", fn() {
    self.run_in_user_gesture(fn() {
      self.unlock_audio_from_gesture()
      self.resume_saved_world()
      @canvas.host_el_focus("gl-canvas")
      let _ = self.request_canvas_pointer_lock(allow_while_entering=true)
    })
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
      self.has_entered_once = false
      self.close_active_screen()
      @canvas.host_el_set_hidden("world-create-panel", false)
      @canvas.host_el_set_hidden("pause-actions", true)
      @canvas.host_el_set_hidden("btn-quit-title", true)
      @canvas.host_el_set_text("overlay-heading", "SELÛNECRAFT v3")
      @canvas.host_el_set_text("btn-play", "Play World")
      @canvas.host_el_set_hidden("title-overlay", false)
      self.sync_crosshair_visibility()
    })
  })

  // Top-right HUD quick actions
  @canvas.host_on_click("btn-inv", fn() { self.toggle_inventory_screen() })
  @canvas.host_on_click("btn-bench", fn() { self.toggle_bench_drawer() })
  @canvas.host_on_click("btn-perf-menu", fn() { let _ = self.toggle_perf_menu() })
  @canvas.host_on_click("btn-perf-close", fn() {
    if self.perf_menu_open {
      let _ = self.toggle_perf_menu()
    }
  })
  @canvas.host_on_click("btn-perf-run-bench", fn() {
    self.start_300_frame_bench()
  })
  @canvas.host_on_click("btn-debug-snap", fn() { self.request_debug_snap() })
  @canvas.host_on_click("btn-time", fn() { self.toggle_day_night() })
  @canvas.host_on_click("btn-fly", fn() { let _ = self.toggle_fly_mode() })
  @canvas.host_on_click("btn-seed", fn() { self.handle_reseed_request() })
  @canvas.host_on_click("btn-toggle-v3", fn() {
    let _ = self.enable_v3_mode(true)
  })
  @canvas.host_on_click("btn-run-microbench", fn() {
    let _ = self.run_microbench()
    if !self.perf_menu_open {
      let _ = self.toggle_perf_menu()
    }
  })

  // Pointer lock & input recovery (`SC2-NAV-010`, `F7`)
  @canvas.host_on_click("btn-lock-mouse", fn() {
    self.run_in_user_gesture(fn() {
      @canvas.host_blur_active_button("gl-canvas")
      if self.lock_state == "Suspect" || self.needs_recovery_gesture {
        let _ = self.perform_zombie_recovery(false, true)
      } else {
        @canvas.host_el_focus("gl-canvas")
        let _ = self.request_canvas_pointer_lock()
      }
    })
  })
  @canvas.host_on_click("btn-recover-input", fn() {
    self.run_in_user_gesture(fn() {
      @canvas.host_blur_active_button("gl-canvas")
      let _ = self.perform_zombie_recovery(false, true)
    })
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
    if self.v3_enabled {
      self.ensure_pump_timer()
    }
  })
  @canvas.host_on_checked_change("opt-invert-y", fn(c) {
    self.invert_y = c
  })
  @canvas.host_on_input("opt-vol-master", fn(v) {
    self.vol_master = parse_double_or(v, 100.0) * 0.01
    self.apply_audio_volumes()
  })
  @canvas.host_on_input("opt-vol-music", fn(v) {
    self.vol_music = parse_double_or(v, 60.0) * 0.01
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
    self.vol_music = 0.60
    self.vol_ambience = 0.80
    self.vol_sfx = 0.90
    @canvas.host_el_set_value("opt-vol-master", "100")
    @canvas.host_el_set_value("opt-vol-music", "60")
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
    "togglePerfMenu" => if self.toggle_perf_menu() { "true" } else { "false" }
    "requestDebugSnap" => {
      self.request_debug_snap()
      "true"
    }
    "getPerfSnapshot" => self.perf_snapshot_json()
    "run300FrameBench" => {
      self.start_300_frame_bench()
      "true"
    }
    "getWorldStatus" => {
      let rc = self.gl_port.registry_counts()
      let active_p = self.active_persist_count()
      let conflict_n = self.session.conflict_count()
      let failed_n = self.session.terminal_failure_count()
      let gl_err = self.gl_port.last_gl_error()
      "{\"worldId\":\"\{self.world_id}\",\"v3Mode\":\{self.v3_enabled},\"storeOpen\":\{self.store_open},\"subchunks\":\{self.renderer.subchunk_count()},\"cutoutSubchunks\":\{self.renderer.cutout_subchunk_count()},\"floraSubchunks\":\{self.renderer.flora_subchunk_count()},\"translucentSubchunks\":\{self.renderer.translucent_subchunk_count()},\"quads\":\{self.renderer.total_quad_count()},\"glbModels\":\{self.renderer.glb_asset_count()},\"glbParsedCount\":\{self.glb_parsed_count},\"glbErrorCount\":\{self.glb_error_count},\"glbExpectedCount\":\{self.glb_expected_count},\"atlasUploaded\":\{self.renderer.atlas_uploaded()},\"workerActive\":\{self.worker_active_jobs()},\"pendingPersists\":\{active_p},\"conflictCount\":\{conflict_n},\"terminalFailureCount\":\{failed_n},\"health\":\{self.cur_health},\"hunger\":\{self.cur_hunger},\"dead\":\{self.cur_dead},\"flying\":\{self.fly_enabled},\"vitalsChangeGen\":\{self.vitals_change_gen},\"contextRestoreErrors\":\{self.context_restore_errors},\"mainGlError\":\{gl_err},\"glRegistries\":{\"canvases\":\{rc.canvases},\"contexts\":\{rc.contexts},\"objects\":\{rc.objects},\"programUniformSets\":\{rc.program_uniform_sets},\"contextListeners\":\{rc.context_listeners}}}"
    }
    "getYaw" => nav_safe_finite(@scweb.mc_cam_yaw(), self.cam_yaw).to_string()
    "getPitch" => nav_safe_finite(@scweb.mc_cam_pitch(), self.cam_pitch).to_string()
    "setCamera" => {
      let (ny, np) = parse_camera_pair(arg, self.cam_yaw, self.cam_pitch)
      @scweb.mc_cam_set_angles(ny, np)
      self.cam_yaw = nav_safe_finite(@scweb.mc_cam_yaw(), ny)
      self.cam_pitch = nav_safe_finite(@scweb.mc_cam_pitch(), np)
      self.reset_unwrapped_yaw(self.cam_yaw)
      self.sync_state_from_json(
        @scweb.mc_step(
          0.0, 0.0, 0.0, 0.0, self.cam_yaw, self.cam_pitch, false, false, 0.0, 0,
        ),
      )
      "{\"yaw\":\{self.cam_yaw},\"pitch\":\{self.cam_pitch}}"
    }
    "getVisualAuditState" => {
      let snap = self.shell.controller().viewport()
      let (orb0, orb1) = self.renderer.project_moonglow_screen_bounds(
        ARENA_VP_MAT_OFFSET,
        self.time_sec,
        self.cam_x,
        self.cam_eye_y,
        self.cam_z,
        snap.backing_width,
        snap.backing_height,
      )
      let gl_err = self.gl_port.last_gl_error()
      let uses_atlas = self.renderer.packed_shader_uses_atlas(self.gl_port)
      let bound_atlas = self.renderer.packed_shader_atlas_bound()
      let beacon_on = self.renderer.shrine_beacon_enabled()
      let fault_mask = self.renderer.qa_fault_mask()
      let world_audit = @scweb.mc_v3_visual_audit_json()
      let held_lbl_json = @json.Json::string(self.cur_held_item_label).stringify()
      let bench_samples = if self.bench_completed {
        self.bench_completed_samples
      } else {
        self.bench_count
      }
      "{\"packedShaderUsesAtlas\":\{uses_atlas},\"packedShaderBoundAtlas\":\{bound_atlas},\"shrineBeaconEnabled\":\{beacon_on},\"qaFaultMask\":\{fault_mask},\"mainGlError\":\{gl_err},\"heldBlockId\":\{self.cur_held_block_id},\"heldGearId\":\{self.cur_held_gear_id},\"heldItemLabel\":\{held_lbl_json},\"benchCompleted\":\{self.bench_completed},\"benchSamples\":\{bench_samples},\"benchAvgFps\":\{fmt_1dp(self.bench_avg_fps)},\"benchOnePctLowFps\":\{fmt_1dp(self.bench_low_fps)},\"benchP95Ms\":\{fmt_2dp(self.bench_p95_ms)},\"benchP99Ms\":\{fmt_2dp(self.bench_p99_ms)},\"benchMaxFrameAllocs\":\{self.bench_max_frame_allocs},\"subchunks\":\{self.renderer.subchunk_count()},\"cutoutSubchunks\":\{self.renderer.cutout_subchunk_count()},\"floraSubchunks\":\{self.renderer.flora_subchunk_count()},\"translucentSubchunks\":\{self.renderer.translucent_subchunk_count()},\"moonglowOrbs\":[{\"visible\":\{orb0.visible},\"minX\":\{orb0.min_x},\"minY\":\{orb0.min_y},\"maxX\":\{orb0.max_x},\"maxY\":\{orb0.max_y},\"radiusPx\":\{orb0.radius_px}},{\"visible\":\{orb1.visible},\"minX\":\{orb1.min_x},\"minY\":\{orb1.min_y},\"maxX\":\{orb1.max_x},\"maxY\":\{orb1.max_y},\"radiusPx\":\{orb1.radius_px}}],\"world\":\{world_audit}}"
    }
    "getBlockForQa" => {
      let (bx, by, bz) = parse_qa_pos_args(arg)
      @scweb.mc_v3_get_block(bx, by, bz).to_string()
    }
    "setQaFaultMask" => {
      let mask = parse_qa_fault_mask_arg(arg)
      let next = self.renderer.set_qa_fault_mask(mask)
      let uses_atlas = self.renderer.packed_shader_uses_atlas(self.gl_port)
      let bound_atlas = self.renderer.packed_shader_atlas_bound()
      let beacon_on = self.renderer.shrine_beacon_enabled()
      "{\"qaFaultMask\":\{next},\"packedShaderUsesAtlas\":\{uses_atlas},\"packedShaderBoundAtlas\":\{bound_atlas},\"shrineBeaconEnabled\":\{beacon_on}}"
    }
    "setQaFault" => {
      let (fname, enabled) = parse_qa_fault_named_arg(arg)
      let next = self.renderer.set_qa_fault(fname, enabled)
      let uses_atlas = self.renderer.packed_shader_uses_atlas(self.gl_port)
      let bound_atlas = self.renderer.packed_shader_atlas_bound()
      let beacon_on = self.renderer.shrine_beacon_enabled()
      "{\"qaFaultMask\":\{next},\"packedShaderUsesAtlas\":\{uses_atlas},\"packedShaderBoundAtlas\":\{bound_atlas},\"shrineBeaconEnabled\":\{beacon_on}}"
    }
    "setBlockForQa" => {
      let (bx, by, bz, bid) = parse_qa_block_args(arg)
      let ok = @scweb.mc_v3_set_block(bx, by, bz, bid)
      if ok {
        let cx = floor_div_16(bx.to_double())
        let cz = floor_div_16(bz.to_double())
        self.drain_dirty_and_evicted(false)
        self.upload_chunk_column(cx, cz)
        self.sync_state_from_json(
          @scweb.mc_step(
            0.0, 0.0, 0.0, 0.0, self.cam_yaw, self.cam_pitch, false, false, 0.0, 0,
          ),
        )
        "true"
      } else {
        "false"
      }
    }
    "findBiomeCoords" => @scweb.mc_v3_find_biome_coords(parse_int_or(arg, 0))
    "teleportForQa" => {
      let (tx, ty, tz, tyaw, tpitch) = parse_qa_teleport_args(
        arg,
        self.cam_yaw,
        self.cam_pitch,
      )
      let ok = @scweb.mc_v3_teleport_player(tx, ty, tz, tyaw, tpitch)
      if ok {
        @scweb.mc_cam_set_angles(tyaw, tpitch)
        self.cam_yaw = nav_safe_finite(@scweb.mc_cam_yaw(), tyaw)
        self.cam_pitch = nav_safe_finite(@scweb.mc_cam_pitch(), tpitch)
        self.reset_unwrapped_yaw(self.cam_yaw)
        let raw = @scweb.mc_step(
          0.0, 0.0, 0.0, 0.0, self.cam_yaw, self.cam_pitch, false, false, 0.0, 0,
        )
        self.sync_state_from_json(raw)
        if self.v3_enabled {
          self.pump_v3_streaming()
          self.ensure_pump_timer()
        }
        "true"
      } else {
        "false"
      }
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
      let mut ok = false
      self.run_in_user_gesture(fn() {
        ok = self.request_canvas_pointer_lock(allow_while_entering=true)
      })
      if ok { "true" } else { "false" }
    }
    "recoverInput" => {
      let mut ok = false
      self.run_in_user_gesture(fn() {
        ok = self.perform_zombie_recovery(false, true)
      })
      if ok { "true" } else { "false" }
    }
    // Restored harness hooks backed strictly by MoonBit state (`Audit P1-10`, `F8c`)
    "buildSavePayload" => @scweb.mc_save()
    "loadWorldFromJson" => {
      if arg.length() < 2 {
        "false"
      } else {
        let hash = @scweb.mc_load(arg)
        if hash == 0 {
          "false"
        } else {
          self.world_entered_or_loaded = true
          self.has_entered_once = true
          self.world_id = @scweb.mc_world_id()
          self.sync_state_from_json(
            @scweb.mc_step(
              0.0,
              0.0,
              0.0,
              0.0,
              self.cam_yaw,
              self.cam_pitch,
              false,
              false,
              0.0,
              0,
            ),
          )
          self.refresh_hotbar_from_inventory()
          if self.v3_enabled {
            self.ensure_pump_timer()
          }
          "true"
        }
      }
    }
    "enterWorld" => {
      self.playing = true
      self.has_entered_once = true
      self.world_entered_or_loaded = true
      @canvas.host_el_set_hidden("title-overlay", true)
      @canvas.host_el_set_hidden("pause-actions", false)
      self.sync_crosshair_visibility()
      "true"
    }
    "setSessionActive" => {
      self.world_entered_or_loaded = arg == "true" || arg == "1"
      "true"
    }
    "isPlaying" =>
      if self.playing && !self.is_any_modal_open() { "true" } else { "false" }
    "clearHeldKeys" => {
      self.clear_held_keys_nav()
      "true"
    }
    "streamAll" => {
      if self.v3_enabled {
        self.ensure_pump_timer()
      }
      "true"
    }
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
            if self.v3_enabled {
              self.ensure_pump_timer()
            }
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
    "__selunecraftInputDebug" | "getInputDebug" => self.input_debug_json()
    "audioOstCmdDirect" => {
      let (cmd, track, attempt, flag, now_ms) = parse_audio_ost_cmd_args(arg)
      @scweb.mc_audio_ost_cmd(cmd, track, attempt, flag, now_ms)
    }
    "audioProbeStepDirect" => {
      let (st_i, b1, b2, b3, b4) = parse_audio_probe_step_args(arg)
      @scweb.mc_audio_probe_step(st_i, b1, b2, b3, b4).to_string()
    }
    "__selunecraftAudioDebug" | "getAudioDebug" =>
      self.audio.debug_json(
        ost_index=self.ost_index,
        ost_track=ost_chapters[self.ost_index],
        adaptive=self.ost_adaptive,
      )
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

fn parse_camera_pair(
  raw : String,
  def_yaw : Double,
  def_pitch : Double,
) -> (Double, Double) {
  let parsed = @json.parse(raw) catch { _ => @json.null }
  match parsed {
    Array(items) if items.length() >= 2 =>
      match (items[0], items[1]) {
        (Number(y, ..), Number(p, ..)) => (y, p)
        _ => (def_yaw, def_pitch)
      }
    Object(obj) =>
      (
        json_num_or(obj, "yaw", def_yaw),
        json_num_or(obj, "pitch", def_pitch),
      )
    _ => (parse_double_or(raw, def_yaw), def_pitch)
  }
}

fn parse_qa_pos_args(raw : String) -> (Int, Int, Int) {
  let parsed = @json.parse(raw) catch { _ => @json.null }
  match parsed {
    Array(items) if items.length() >= 3 =>
      match (items[0], items[1], items[2]) {
        (Number(x, ..), Number(y, ..), Number(z, ..)) =>
          (x.to_int(), y.to_int(), z.to_int())
        _ => (0, 0, 0)
      }
    Object(obj) =>
      (
        json_num_or(obj, "x", 0.0).to_int(),
        json_num_or(obj, "y", 0.0).to_int(),
        json_num_or(obj, "z", 0.0).to_int(),
      )
    _ => (0, 0, 0)
  }
}

///|
fn parse_qa_fault_mask_arg(raw : String) -> Int {
  let parsed = @json.parse(raw) catch { _ => @json.null }
  match parsed {
    Number(n, ..) => n.to_int()
    Array(items) if items.length() >= 1 =>
      match items[0] {
        Number(n, ..) => n.to_int()
        _ => parse_int_or(raw, 0)
      }
    Object(obj) => json_num_or(obj, "mask", 0.0).to_int()
    _ => parse_int_or(raw, 0)
  }
}

///|
fn parse_qa_fault_named_arg(raw : String) -> (String, Bool) {
  let trimmed = raw.trim().to_owned()
  if trimmed == "reset" {
    return ("reset", false)
  }
  let parsed = @json.parse(trimmed) catch { _ => @json.null }
  match parsed {
    String(s) =>
      if s == "reset" {
        ("reset", false)
      } else if s.has_suffix("=0") {
        (s[:s.length() - 2].to_owned(), false)
      } else if s.has_suffix("=1") {
        (s[:s.length() - 2].to_owned(), true)
      } else {
        (s, true)
      }
    Array(items) if items.length() >= 2 =>
      match (items[0], items[1]) {
        (String(name), True) => (name, true)
        (String(name), False) => (name, false)
        (String(name), Number(n, ..)) => (name, n != 0.0)
        _ => ("reset", false)
      }
    Object(obj) =>
      (json_str_or(obj, "name", "reset"), json_bool_or(obj, "enabled", true))
    _ =>
      if trimmed.has_suffix("=0") {
        (trimmed[:trimmed.length() - 2].to_owned(), false)
      } else if trimmed.has_suffix("=1") {
        (trimmed[:trimmed.length() - 2].to_owned(), true)
      } else {
        (trimmed, true)
      }
  }
}

///|
fn parse_qa_block_args(raw : String) -> (Int, Int, Int, Int) {
  let parsed = @json.parse(raw) catch { _ => @json.null }
  match parsed {
    Array(items) if items.length() >= 4 =>
      match (items[0], items[1], items[2], items[3]) {
        (Number(x, ..), Number(y, ..), Number(z, ..), Number(b, ..)) =>
          (x.to_int(), y.to_int(), z.to_int(), b.to_int())
        _ => (0, 0, 0, 0)
      }
    Object(obj) =>
      (
        json_num_or(obj, "x", 0.0).to_int(),
        json_num_or(obj, "y", 0.0).to_int(),
        json_num_or(obj, "z", 0.0).to_int(),
        json_num_or(obj, "bid", json_num_or(obj, "blockId", 0.0)).to_int(),
      )
    _ => (0, 0, 0, 0)
  }
}

///|
fn parse_qa_teleport_args(
  raw : String,
  def_yaw : Double,
  def_pitch : Double,
) -> (Double, Double, Double, Double, Double) {
  let parsed = @json.parse(raw) catch { _ => @json.null }
  match parsed {
    Array(items) if items.length() >= 3 => {
      let x = match items[0] {
        Number(v, ..) => v
        _ => 56.0
      }
      let y = match items[1] {
        Number(v, ..) => v
        _ => 24.0
      }
      let z = match items[2] {
        Number(v, ..) => v
        _ => 56.0
      }
      let yaw = if items.length() >= 4 {
        match items[3] {
          Number(v, ..) => v
          _ => def_yaw
        }
      } else {
        def_yaw
      }
      let pitch = if items.length() >= 5 {
        match items[4] {
          Number(v, ..) => v
          _ => def_pitch
        }
      } else {
        def_pitch
      }
      (x, y, z, yaw, pitch)
    }
    Object(obj) =>
      (
        json_num_or(obj, "x", 56.0),
        json_num_or(obj, "y", 24.0),
        json_num_or(obj, "z", 56.0),
        json_num_or(obj, "yaw", def_yaw),
        json_num_or(obj, "pitch", def_pitch),
      )
    _ => (56.0, 24.0, 56.0, def_yaw, def_pitch)
  }
}

fn parse_audio_ost_cmd_args(
  raw : String,
) -> (String, String, Int, Bool, Double) {
  let parsed = @json.parse(raw) catch { _ => @json.null }
  match parsed {
    Array(items) if items.length() >= 5 => {
      let cmd = match items[0] {
        String(s) => s
        _ => ""
      }
      let track = match items[1] {
        String(s) => s
        _ => ""
      }
      let attempt = match items[2] {
        Number(v, ..) => v.to_int()
        _ => 0
      }
      let flag = match items[3] {
        True => true
        _ => false
      }
      let now_ms = match items[4] {
        Number(v, ..) => v
        _ => 0.0
      }
      (cmd, track, attempt, flag, now_ms)
    }
    _ => ("", "", 0, false, 0.0)
  }
}

///|
fn parse_audio_probe_step_args(
  raw : String,
) -> (Int, Bool, Bool, Bool, Bool) {
  let parsed = @json.parse(raw) catch { _ => @json.null }
  match parsed {
    Array(items) if items.length() >= 5 => {
      let st_i = match items[0] {
        Number(v, ..) => v.to_int()
        _ => 0
      }
      let b1 = match items[1] {
        True => true
        _ => false
      }
      let b2 = match items[2] {
        True => true
        _ => false
      }
      let b3 = match items[3] {
        True => true
        _ => false
      }
      let b4 = match items[4] {
        True => true
        _ => false
      }
      (st_i, b1, b2, b3, b4)
    }
    _ => (0, false, false, false, false)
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
    "togglePerfMenu", "getPerfSnapshot", "run300FrameBench",
    "getWorldStatus", "getYaw", "getPitch", "setCamera", "getVisualAuditState", "getInputDebug", "getAudioDebug",
    "audioOstCmdDirect", "audioProbeStepDirect",
    "setBlockForQa", "getBlockForQa", "findBiomeCoords", "teleportForQa",
    "setQaFaultMask", "setQaFault",
    "loadAllGlbModels", "setDayLength", "requestPointerLock", "recoverInput",
    "buildSavePayload", "loadWorldFromJson", "enterWorld", "setSessionActive",
    "isPlaying", "clearHeldKeys", "streamAll",
    "selectOstTrack", "isContainerOpen", "getWorldEnteredOrLoaded",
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
