///|
/// Pure-MoonBit v2-Parity HUD & Modal Art Renderer (`#412`, `#417`, `#418`).
/// Drives:
/// - MoonBit SVG survival vitals (`#vitals-hearts`, `#vitals-hunger`, `#vitals-oxygen`),
///   `#underwater-veil`, `#hurt-veil`, and Creative hide via `@scweb.mc_ui_vitals_html`
/// - MoonBit SVG lunar phase disc (`#hud-lunar-icon`, `#hud-lunar-name`) via `@scweb.mc_ui_lunar_html`
/// - Live 16×16 pixel-art hotbar & container icons (`@scweb.mc_atlas_slot_rgba`), stack counts,
///   and durability bars (`@scweb.mc_ui_durability_color`)
/// - Journey / waypoint compass (`#journey`, `--destination-bearing`)
/// - Mining progress bar (`#mining-bar-wrap`, `#mining-bar-fill` via `@scweb.mc_ui_mining_vm`)
/// - Crosshair modal-hide, `#hud-biome`, `#cursor-stack`, `#ost-chapter-note`, `#ost-cover-thumb`,
///   and `#furnace-flame-fill` / `#furnace-progress-fill`.
/// Zero `extern "js"`, zero `innerHTML`, zero steady-state idle allocations.

///|
fn uint8_buf_to_bytes(buf : @scweb.Uint8Buf) -> Bytes {
  let n = buf.length()
  if n <= 0 {
    return Bytes::make(0, b'\x00')
  }
  let arr = FixedArray::make(n, b'\x00')
  for i = 0; i < n; i = i + 1 {
    arr[i] = (buf.get(i) & 0xFF).to_byte()
  }
  Bytes::from_array(arr[:])
}

///|
fn json_str_or(obj : Map[String, @json.Json], key : String, def : String) -> String {
  match obj.get(key) {
    Some(String(s)) => s
    _ => def
  }
}

///|
fn ost_chapter_note(idx : Int) -> String {
  match idx {
    0 => "First soft silver chords rise over the sleeping valley."
    1 => "Seven curious wisps drift among opening moonflowers in her warmest waking thought."
    2 => "Cool pine winds carry distant silver bells across snow-dusted ridges."
    3 => "Warm sandstone mesas hum with starlight crystals beneath dusk skies."
    4 => "Echoing subterranean pools shimmer with liquid starlight."
    5 => "Anvil sparks and astral forge embers kindle tools of silverfire."
    6 => "Eight lunar phases turn in quiet harmony above the shrine."
    7 => "Deep astral midnight descends as starstalkers prowl the outer meadow."
    8 => "Gentle ripples stir at the boundary between waking and dream."
    _ => "Pale silver dawn returns and the dream endures."
  }
}

///|
fn ost_chapter_art_url(idx : Int) -> String {
  let n = idx + 1
  if n < 10 {
    "./audio/ost/art/0\{n}.jpg"
  } else {
    "./audio/ost/art/\{n}.jpg"
  }
}

///|
fn LiveBrowserApp::sync_crosshair_visibility(self : LiveBrowserApp) -> Unit {
  let hide = !self.playing || self.active_screen.length() > 0 || self.cur_dead
  if hide != self.hud_last_crosshair_hidden {
    self.hud_last_crosshair_hidden = hide
    @canvas.host_el_set_hidden("crosshair", hide)
  }
}

///|
/// Updates `#vitals-hearts`, `#vitals-hunger`, `#vitals-oxygen`, `#underwater-veil`,
/// `#hurt-veil`, and `#screen-death` strictly via `@scweb.mc_ui_vitals_html` (0 idle allocs).
fn LiveBrowserApp::render_vitals_svg_dom(self : LiveBrowserApp) -> Unit {
  if self.cur_health == self.hud_last_health &&
    self.cur_hunger == self.hud_last_hunger &&
    self.cur_oxygen == self.hud_last_oxygen &&
    self.cur_in_water == self.hud_last_in_water &&
    self.cur_creative == self.hud_last_creative &&
    self.cur_dead == self.hud_last_dead {
    return
  }
  let took_damage = self.hud_last_health > 0 &&
    self.cur_health < self.hud_last_health &&
    !self.cur_creative
  self.hud_last_health = self.cur_health
  self.hud_last_hunger = self.cur_hunger
  self.hud_last_oxygen = self.cur_oxygen
  self.hud_last_in_water = self.cur_in_water
  self.hud_last_creative = self.cur_creative
  self.hud_last_dead = self.cur_dead
  self.vitals_change_gen = self.vitals_change_gen + 1

  let raw = @scweb.mc_ui_vitals_html(
    self.cur_health.to_double(),
    self.cur_hunger.to_double(),
    self.cur_oxygen.to_double(),
    self.cur_in_water,
    self.cur_creative,
  )
  let parsed = @json.parse(raw) catch { _ => @json.null }
  match parsed {
    Object(vobj) => {
      let visible = json_bool_or(vobj, "visible", !self.cur_creative)
      let show_oxygen = json_bool_or(vobj, "showOxygen", false)
      let hearts_svg = json_str_or(vobj, "heartsHtml", "")
      let hunger_svg = json_str_or(vobj, "hungerHtml", "")
      let oxygen_svg = json_str_or(vobj, "oxygenHtml", "")
      @canvas.host_el_set_hidden("survival-vitals", !visible)
      @canvas.host_el_set_attr(
        "vitals-hearts",
        "data-health",
        self.cur_health.to_string(),
      )
      @canvas.host_el_set_attr(
        "vitals-hunger",
        "data-hunger",
        self.cur_hunger.to_string(),
      )
      @canvas.host_el_set_svg_markup("vitals-hearts", hearts_svg)
      @canvas.host_el_set_svg_markup("vitals-hunger", hunger_svg)
      @canvas.host_el_set_hidden("vitals-oxygen", !show_oxygen)
      if show_oxygen {
        @canvas.host_el_set_svg_markup("vitals-oxygen", oxygen_svg)
      } else {
        @canvas.host_el_set_svg_markup("vitals-oxygen", "")
      }
    }
    _ => ()
  }
  @canvas.host_el_set_hidden("underwater-veil", !self.cur_in_water)
  if took_damage {
    if self.hurt_timer_id > 0 {
      @canvas.host_clear_timeout(self.hurt_timer_id)
      self.hurt_timer_id = 0
    }
    @canvas.host_el_set_hidden("hurt-veil", false)
    self.hurt_timer_id = @canvas.host_set_timeout(240, fn() {
      @canvas.host_el_set_hidden("hurt-veil", true)
      self.hurt_timer_id = 0
    })
  }
  @canvas.host_el_set_hidden("screen-death", !self.cur_dead)
  if self.cur_dead {
    self.close_active_screen()
    self.reset_input_ownership(clear_zombie=true, exit_lock=true)
    @canvas.host_el_set_hidden("screen-backdrop", false)
    let cause = if self.cur_death_cause.length() > 0 {
      self.cur_death_cause
    } else {
      "You perished beneath the moonlit sky."
    }
    @canvas.host_el_set_text("death-cause", cause)
  }
  self.sync_crosshair_visibility()
}

///|
/// Updates `#hud-lunar-icon` SVG disc & `#hud-lunar-name` via `@scweb.mc_ui_lunar_html` (cached).
fn LiveBrowserApp::render_lunar_phase_svg(self : LiveBrowserApp) -> Unit {
  if self.cur_lunar == self.hud_last_lunar {
    return
  }
  self.hud_last_lunar = self.cur_lunar
  let raw = @scweb.mc_ui_lunar_html(self.cur_lunar, "")
  let parsed = @json.parse(raw) catch { _ => @json.null }
  match parsed {
    Object(lobj) => {
      let name = json_str_or(lobj, "name", lunar_phase_label(self.cur_lunar))
      let svg = json_str_or(lobj, "svg", "")
      @canvas.host_el_set_text("hud-lunar-name", name)
      if svg.length() > 0 {
        @canvas.host_el_set_svg_markup("hud-lunar-icon", svg)
      }
    }
    _ => @canvas.host_el_set_text("hud-lunar-name", lunar_phase_label(self.cur_lunar))
  }
}

///|
/// Renders one pixel-art icon + count + durability bar into a hotbar/modal slot container.
fn render_slot_icon_and_meta(
  icon_id : String,
  count_id : String,
  dur_track_id : String,
  dur_fill_id : String,
  slot_entry : @json.Json,
  fallback_bid : Int,
) -> String {
  match slot_entry {
    Object(obj) => {
      let id = json_str_or(obj, "id", "")
      let name = json_str_or(obj, "name", id)
      let count = json_num_or(obj, "count", 0.0).to_int()
      let bid = json_num_or(obj, "blockId", 0.0).to_int()
      let tile = json_num_or(obj, "tile", -1.0).to_int()
      let dur = json_num_or(obj, "durability", 0.0).to_int()
      let max_dur = json_num_or(obj, "maxDurability", 0.0).to_int()
      if count > 0 {
        let rgba = uint8_buf_to_bytes(@scweb.mc_atlas_slot_rgba(bid, tile, id))
        @canvas.host_el_set_pixel_icon(icon_id, rgba, 16, 16)
        @canvas.host_el_set_text(
          count_id,
          if count > 1 { count.to_string() } else { "" },
        )
        if max_dur > 0 && dur > 0 && dur < max_dur {
          let ratio = dur.to_double() / max_dur.to_double()
          let pct = (ratio * 100.0 + 0.5).to_int()
          let col = @scweb.mc_ui_durability_color(ratio)
          @canvas.host_el_set_hidden(dur_track_id, false)
          @canvas.host_el_set_style_prop(dur_fill_id, "width", "\{pct}%")
          @canvas.host_el_set_style_prop(dur_fill_id, "background", col)
        } else {
          @canvas.host_el_set_hidden(dur_track_id, true)
        }
        if max_dur > 0 {
          return "\{name} · \{dur}/\{max_dur}"
        }
        return name
      }
      @canvas.host_el_clear_children(icon_id)
      @canvas.host_el_set_text(count_id, "")
      @canvas.host_el_set_hidden(dur_track_id, true)
      ""
    }
    _ => {
      if fallback_bid > 0 {
        let rgba = uint8_buf_to_bytes(
          @scweb.mc_atlas_slot_rgba(fallback_bid, -1, ""),
        )
        @canvas.host_el_set_pixel_icon(icon_id, rgba, 16, 16)
      } else {
        @canvas.host_el_clear_children(icon_id)
      }
      @canvas.host_el_set_text(count_id, "")
      @canvas.host_el_set_hidden(dur_track_id, true)
      ""
    }
  }
}

///|
/// Updates all 9 live hotbar slots (`#hb-slot-0..8`) with crisp 16×16 pixel-art icons,
/// real Survival/Creative item names, stack counts, and durability bars (`#412`, `#417`).
fn LiveBrowserApp::refresh_hotbar_from_inventory(self : LiveBrowserApp) -> Unit {
  let raw = @scweb.mc_inventory()
  let parsed = @json.parse(raw) catch { _ => @json.null }
  let slots : Array[@json.Json] = match parsed {
    Object(iobj) =>
      match iobj.get("slots") {
        Some(Array(arr)) => arr
        _ => []
      }
    _ => []
  }
  let mut selected_name = ""
  for i = 0; i < 9; i = i + 1 {
    @canvas.host_el_set_class("hb-slot-\{i}", "selected", i == self.cur_slot)
    let entry : @json.Json = if i < slots.length() {
      slots[i]
    } else {
      @json.null
    }
    let fb_bid = if self.cur_creative { hotbar_slot_block_id(i) } else { 0 }
    let nm = render_slot_icon_and_meta(
      "hb-icon-\{i}",
      "hb-count-\{i}",
      "hb-dur-track-\{i}",
      "hb-dur-fill-\{i}",
      entry,
      fb_bid,
    )
    if i == self.cur_slot {
      selected_name = nm
    }
  }
  let label = if selected_name.length() > 0 {
    selected_name
  } else if self.cur_creative {
    hotbar_slot_label(self.cur_slot)
  } else {
    "Empty Hand"
  }
  @canvas.host_el_set_text("hotbar-label", label)
}

///|
/// Updates `#cursor-stack` visual indicator inside open inventory/crafting/furnace/chest modals.
fn LiveBrowserApp::refresh_cursor_stack_dom(
  self : LiveBrowserApp,
  cursor_entry : @json.Json,
) -> Unit {
  if self.active_screen.length() == 0 {
    @canvas.host_el_set_hidden("cursor-stack", true)
    return
  }
  match cursor_entry {
    Object(obj) => {
      let id = json_str_or(obj, "id", "")
      let count = json_num_or(obj, "count", 0.0).to_int()
      let bid = json_num_or(obj, "blockId", 0.0).to_int()
      let tile = json_num_or(obj, "tile", -1.0).to_int()
      if count > 0 {
        let rgba = uint8_buf_to_bytes(@scweb.mc_atlas_slot_rgba(bid, tile, id))
        @canvas.host_el_set_pixel_icon("cursor-stack", rgba, 16, 16)
        @canvas.host_el_set_text(
          "cursor-stack-count",
          if count > 1 { count.to_string() } else { "" },
        )
        @canvas.host_el_set_hidden("cursor-stack", false)
        return
      }
      @canvas.host_el_set_hidden("cursor-stack", true)
    }
    _ => @canvas.host_el_set_hidden("cursor-stack", true)
  }
}

///|
/// Updates `#journey` quest objective card & rotating `--destination-bearing` arrow (`#417`).
fn LiveBrowserApp::sync_journey_hud(
  self : LiveBrowserApp,
  state_obj : Map[String, @json.Json],
) -> Unit {
  match state_obj.get("progression") {
    Some(Object(qobj)) => {
      let visible = self.playing && !self.is_any_modal_open()
      @canvas.host_el_set_hidden("journey", !visible)
      if !visible {
        return
      }
      let title = json_str_or(qobj, "title", "")
      let hint = json_str_or(qobj, "hint", "")
      if title != self.hud_last_journey_title {
        self.hud_last_journey_title = title
        @canvas.host_el_set_text("journey-title", title)
      }
      if hint != self.hud_last_journey_hint {
        self.hud_last_journey_hint = hint
        @canvas.host_el_set_text("journey-hint", hint)
      }
      match (qobj.get("x"), qobj.get("z"), qobj.get("distance")) {
        (Some(Number(qx, ..)), Some(Number(qz, ..)), Some(Number(qdist, ..))) => {
          let dist_s = "\{(qdist + 0.5).to_int()} m"
          if dist_s != self.hud_last_journey_dist {
            self.hud_last_journey_dist = dist_s
            @canvas.host_el_set_text("journey-distance", dist_s)
          }
          let bearing = @math.atan2(self.cam_x - qx, qz - self.cam_z) +
            self.cam_yaw
          let b_str = "\{fmt_2dp(bearing)}rad"
          if b_str != self.hud_last_journey_bearing {
            self.hud_last_journey_bearing = b_str
            @canvas.host_el_set_class("journey", "has-destination", true)
            @canvas.host_el_set_style_prop(
              "journey",
              "--destination-bearing",
              b_str,
            )
          }
        }
        _ => {
          @canvas.host_el_set_class("journey", "has-destination", false)
          if self.hud_last_journey_dist.length() > 0 {
            self.hud_last_journey_dist = ""
            @canvas.host_el_set_text("journey-distance", "")
          }
        }
      }
    }
    _ => @canvas.host_el_set_hidden("journey", true)
  }
}

///|
/// Updates `#mining-bar-wrap` & `#mining-bar-fill` via `@scweb.mc_ui_mining_vm` ONLY while mining (0 idle allocs).
fn LiveBrowserApp::sync_mining_bar_hud(self : LiveBrowserApp) -> Unit {
  if !self.break_held {
    if self.hud_mining_bar_visible {
      self.hud_mining_bar_visible = false
      @canvas.host_el_set_hidden("mining-bar-wrap", true)
      @canvas.host_el_set_style_prop("mining-bar-fill", "width", "0%")
    }
    return
  }
  let raw = @scweb.mc_mining_progress()
  let parsed = @json.parse(raw) catch { _ => @json.null }
  match parsed {
    Object(mobj) => {
      let active = json_bool_or(mobj, "active", false)
      let elapsed = json_num_or(mobj, "elapsed_ms", 0.0).to_int()
      let req = json_num_or(mobj, "required_ms", 0.0).to_int()
      let stage = json_num_or(mobj, "stage", 0.0).to_int()
      let vm_raw = @scweb.mc_ui_mining_vm(active, elapsed, req, stage)
      let vm_parsed = @json.parse(vm_raw) catch { _ => @json.null }
      let show = match vm_parsed {
        Object(vo) => json_bool_or(vo, "visible", active)
        _ => active
      }
      let pct = match vm_parsed {
        Object(vo) => json_num_or(vo, "percent", 0.0).to_int()
        _ => if req > 0 { elapsed * 100 / req } else { 0 }
      }
      self.hud_mining_bar_visible = show
      @canvas.host_el_set_hidden("mining-bar-wrap", !show)
      if show {
        let clamped = if pct < 0 { 0 } else if pct > 100 { 100 } else { pct }
        @canvas.host_el_set_style_prop("mining-bar-fill", "width", "\{clamped}%")
      }
    }
    _ => ()
  }
}

///|
/// Updates OST panel artwork, chapter note, and status badge cleanly.
fn LiveBrowserApp::sync_ost_metadata_ui(self : LiveBrowserApp) -> Unit {
  let id = ost_chapters[self.ost_index]
  @canvas.host_el_set_text("ost-now-playing", ost_chapter_title(id))
  @canvas.host_el_set_text("ost-chapter-note", ost_chapter_note(self.ost_index))
  @canvas.host_el_set_attr(
    "ost-cover-thumb",
    "src",
    ost_chapter_art_url(self.ost_index),
  )
  let badge = if self.audio.is_ost_deck_playing() {
    "Playing · 10-Track OST"
  } else if self.audio_unlocked {
    "Ready · 10-Track OST"
  } else {
    "2/2 Core Beds · 10-Track Spec"
  }
  @canvas.host_el_set_text("ost-status-badge", badge)
}
