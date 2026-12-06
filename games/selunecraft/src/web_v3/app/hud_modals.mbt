///|
/// Pure-MoonBit v2-Parity Modal Recipe Journal & Cursor Tracking (`#417`, `#419`).
/// Renders the authoritative Read-Only Recipe Journal inside:
/// - `#screen-inventory` (`2x2 Hand`, `#mbt-recipe-journal-inv`)
/// - `#screen-crafting` (`3x3 Table`, `#mbt-recipe-journal-crafting`)
/// - `#screen-furnace` (`Silverfire Smelting`, `#mbt-recipe-journal-furnace`)
/// strictly via `@scweb.mc_recipe_journal` / `@scweb.mc_select_journal_recipe` and
/// `@canvas` DOM helpers (zero raw HTML string injection, zero JS FFI, zero idle-frame allocations).

///|
let modal_journal_mounted : Map[String, Bool] = Map([])

///|
let modal_selected_recipe_by_station : Map[String, String] = Map([])

///|
#derive(Eq, Debug)
pub(all) struct RecipeChipSummary {
  id : String
  output : String
  count : Int
  craftable : Bool
  needs_table : Bool
}

///|
/// Deduplicates recipe variants sharing the same display `output` name,
/// preferring a currently craftable variant (1:1 parity with v2 `browser_host.mbt`).
pub fn deduplicate_recipe_chips(
  recipes : Array[RecipeChipSummary],
) -> Array[RecipeChipSummary] {
  let out : Array[RecipeChipSummary] = []
  let idx_by_output : Map[String, Int] = Map([])
  for r in recipes {
    if r.output.length() == 0 {
      continue
    }
    match idx_by_output.get(r.output) {
      Some(existing_idx) =>
        if !out[existing_idx].craftable && r.craftable {
          out[existing_idx] = r
        }
      None => {
        idx_by_output[r.output] = out.length()
        out.push(r)
      }
    }
  }
  out
}

///|
/// Returns the CSS grid column class for a 1/2/3-column recipe pattern preview.
pub fn journal_pattern_cols_class(cols : Int) -> String {
  if cols <= 1 {
    "mbt-journal-pattern mbt-journal-pattern--cols-1"
  } else if cols == 2 {
    "mbt-journal-pattern mbt-journal-pattern--cols-2"
  } else {
    "mbt-journal-pattern mbt-journal-pattern--cols-3"
  }
}

///|
fn ensure_recipe_journal_mount(screen_id : String, journal_id : String) -> Unit {
  if modal_journal_mounted.contains(journal_id) {
    return
  }
  @canvas.host_el_append_child(
    screen_id,
    "section",
    journal_id,
    "mbt-journal",
    "",
  )
  @canvas.host_el_set_attr(journal_id, "aria-label", "Recipe Journal")
  modal_journal_mounted[journal_id] = true
}

///|
fn parse_recipe_chips_from_json(
  arr_opt : @json.Json?,
) -> Array[RecipeChipSummary] {
  let raw : Array[RecipeChipSummary] = []
  match arr_opt {
    Some(Array(items)) =>
      for entry in items {
        match entry {
          Object(ro) => {
            let id = json_str_or(ro, "id", "")
            let output = json_str_or(ro, "output", "")
            let count = json_num_or(ro, "count", 1.0).to_int()
            let craftable = json_bool_or(ro, "craftable", false)
            let needs_table = json_bool_or(ro, "needsTable", false)
            if id.length() > 0 && output.length() > 0 {
              raw.push({ id, output, count, craftable, needs_table })
            }
          }
          _ => ()
        }
      }
    _ => ()
  }
  deduplicate_recipe_chips(raw)
}

///|
fn LiveBrowserApp::render_crafting_journal_dom_v3(
  self : LiveBrowserApp,
  screen_id : String,
  journal_id : String,
  station : String,
) -> Unit {
  ensure_recipe_journal_mount(screen_id, journal_id)
  let prev_sel = match modal_selected_recipe_by_station.get(station) {
    Some(s) => s
    None => ""
  }
  let raw = @scweb.mc_recipe_journal(
    station,
    prev_sel,
    self.container_x,
    self.container_y,
    self.container_z,
  )
  let parsed = @json.parse(raw) catch { _ => @json.null }
  let jobj = match parsed {
    Object(o) => o
    _ => return
  }
  let chips = parse_recipe_chips_from_json(jobj.get("recipes"))
  let mut selected_id = match jobj.get("selected") {
    Some(Object(so)) => json_str_or(so, "id", "")
    _ => ""
  }
  let mut sel_in_chips = false
  for c in chips {
    if c.id == selected_id {
      sel_in_chips = true
      break
    }
  }
  if !sel_in_chips && chips.length() > 0 {
    selected_id = chips[0].id
  }
  if selected_id.length() > 0 {
    modal_selected_recipe_by_station[station] = selected_id
  }

  @canvas.host_el_clear_children(journal_id)

  // Header row: title + station badge (`2x2 Hand` / `3x3 Table`)
  let head_id = "\{journal_id}-head"
  @canvas.host_el_append_child(journal_id, "div", head_id, "mbt-journal-head", "")
  @canvas.host_el_append_child(
    head_id,
    "span",
    "",
    "",
    "Recipe Journal (Read-Only)",
  )
  @canvas.host_el_append_child(
    head_id,
    "span",
    "",
    "",
    if station == "crafting" { "3x3 Table" } else { "2x2 Hand" },
  )

  // Deduplicated clickable recipe chips
  let list_id = "\{journal_id}-list"
  @canvas.host_el_append_child(journal_id, "div", list_id, "mbt-journal-list", "")
  for i = 0; i < chips.length(); i = i + 1 {
    let chip = chips[i]
    let btn_id = "\{journal_id}-btn-\{i}"
    let cls = "mbt-journal-btn" +
      (if chip.craftable { " is-ready" } else { "" }) +
      (if chip.id == selected_id { " is-selected" } else { "" })
    @canvas.host_el_append_child(list_id, "button", btn_id, cls, chip.output)
    @canvas.host_el_set_attr(btn_id, "type", "button")
    @canvas.host_el_set_attr(btn_id, "data-mbt-recipe-id", chip.id)
    let captured_id = chip.id
    let captured_station = station
    @canvas.host_on_click(btn_id, fn() {
      modal_selected_recipe_by_station[captured_station] = captured_id
      let _ = @scweb.mc_select_journal_recipe(captured_id)
      self.render_recipe_journal_for_screen(captured_station)
    })
  }

  // Selected recipe detail + ingredient grid + missing/ready status
  let detail_obj_opt : Map[String, @json.Json]? = match jobj.get("selected") {
    Some(Object(so)) if json_str_or(so, "id", "") == selected_id => Some(so)
    _ =>
      if selected_id.length() > 0 {
        let re_raw = @scweb.mc_recipe_journal(
          station,
          selected_id,
          self.container_x,
          self.container_y,
          self.container_z,
        )
        match (@json.parse(re_raw) catch { _ => @json.null }) {
          Object(ro) =>
            match ro.get("selected") {
              Some(Object(so2)) => Some(so2)
              _ => None
            }
          _ => None
        }
      } else {
        None
      }
  }
  match detail_obj_opt {
    Some(so) => {
      let detail_id = "\{journal_id}-detail"
      @canvas.host_el_append_child(
        journal_id,
        "div",
        detail_id,
        "mbt-journal-detail",
        "",
      )
      let out_name = json_str_or(so, "output", "")
      let out_count = json_num_or(so, "count", 1.0).to_int()
      let title_txt = if out_count > 1 {
        "\{out_name} ×\{out_count}"
      } else {
        out_name
      }
      @canvas.host_el_append_child(detail_id, "strong", "", "", title_txt)
      @canvas.host_el_append_child(detail_id, "span", "", "", " · ")
      let craftable = json_bool_or(so, "craftable", false)
      if craftable {
        @canvas.host_el_append_child(
          detail_id,
          "span",
          "",
          "mbt-journal-ready",
          "Ready to craft",
        )
      } else {
        let mbuf = StringBuilder(capacity=96)
        mbuf.write_string("Missing: ")
        let mut first = true
        match so.get("missing") {
          Some(Array(marr)) =>
            for m in marr {
              match m {
                Object(mo) => {
                  let miss = json_num_or(mo, "missing", 0.0).to_int()
                  if miss > 0 {
                    if !first {
                      mbuf.write_string(", ")
                    }
                    first = false
                    mbuf.write_string(miss.to_string())
                    mbuf.write_char(' ')
                    mbuf.write_string(json_str_or(mo, "item", "Item"))
                  }
                }
                _ => ()
              }
            }
          _ => ()
        }
        @canvas.host_el_append_child(
          detail_id,
          "span",
          "",
          "mbt-journal-missing",
          mbuf.to_string(),
        )
      }
      let cols = json_num_or(so, "width", 1.0).to_int()
      let pat_wrap_id = "\{journal_id}-pat-wrap"
      let pat_id = "\{journal_id}-pat"
      @canvas.host_el_append_child(detail_id, "div", pat_wrap_id, "", "")
      @canvas.host_el_append_child(
        pat_wrap_id,
        "div",
        pat_id,
        journal_pattern_cols_class(cols),
        "",
      )
      match so.get("pattern") {
        Some(Array(cells)) =>
          for cell in cells {
            match cell {
              String(lbl) if lbl.length() > 0 =>
                @canvas.host_el_append_child(
                  pat_id,
                  "span",
                  "",
                  "mbt-journal-cell",
                  lbl,
                )
              _ =>
                @canvas.host_el_append_child(
                  pat_id,
                  "span",
                  "",
                  "mbt-journal-cell is-empty",
                  "·",
                )
            }
          }
        _ => ()
      }
    }
    None => ()
  }
}

///|
fn LiveBrowserApp::render_furnace_journal_dom_v3(
  self : LiveBrowserApp,
  screen_id : String,
  journal_id : String,
) -> Unit {
  ensure_recipe_journal_mount(screen_id, journal_id)
  let raw = @scweb.mc_recipe_journal(
    "furnace",
    "",
    self.container_x,
    self.container_y,
    self.container_z,
  )
  let parsed = @json.parse(raw) catch { _ => @json.null }
  let jobj = match parsed {
    Object(o) => o
    _ => return
  }
  @canvas.host_el_clear_children(journal_id)
  let head_id = "\{journal_id}-head"
  let primed = json_bool_or(jobj, "primed", false)
  let title = json_str_or(jobj, "title", "Silverfire Smelting")
  let hint = json_str_or(jobj, "hint", "")
  @canvas.host_el_append_child(journal_id, "div", head_id, "mbt-journal-head", "")
  @canvas.host_el_append_child(head_id, "span", "", "", title)
  @canvas.host_el_append_child(
    head_id,
    "span",
    "",
    if primed { "mbt-journal-ready" } else { "" },
    if primed { "Crucible Primed" } else { "Smelting Guide" },
  )
  if hint.length() > 0 {
    @canvas.host_el_append_child(
      journal_id,
      "div",
      "",
      "mbt-journal-detail",
      hint,
    )
  }
  let list_id = "\{journal_id}-list"
  @canvas.host_el_append_child(journal_id, "div", list_id, "mbt-journal-list", "")
  match jobj.get("recipes") {
    Some(Array(items)) =>
      for entry in items {
        match entry {
          Object(ro) => {
            let inp = json_str_or(ro, "input", "")
            let outp = json_str_or(ro, "output", "")
            let active = json_bool_or(ro, "active", false)
            let cls = "mbt-journal-btn" +
              (if active { " is-ready is-selected" } else { "" })
            @canvas.host_el_append_child(
              list_id,
              "span",
              "",
              cls,
              "\{inp} → \{outp}",
            )
          }
          _ => ()
        }
      }
    _ => ()
  }
}

///|
/// Renders the Recipe Journal panel for `"inventory"` (`2x2 Hand`), `"crafting"`
/// (`3x3 Table`), or `"furnace"` (`Silverfire Smelting`). No-op for other screens.
pub fn LiveBrowserApp::render_recipe_journal_for_screen(
  self : LiveBrowserApp,
  station : String,
) -> Unit {
  match station {
    "inventory" =>
      self.render_crafting_journal_dom_v3(
        "screen-inventory",
        "mbt-recipe-journal-inv",
        "inventory",
      )
    "crafting" =>
      self.render_crafting_journal_dom_v3(
        "screen-crafting",
        "mbt-recipe-journal-crafting",
        "crafting",
      )
    "furnace" =>
      self.render_furnace_journal_dom_v3(
        "screen-furnace",
        "mbt-recipe-journal-furnace",
      )
    _ => ()
  }
}

///|
/// Moves `#cursor-stack` to track pointer coordinates `(client_x, client_y)` while
/// an inventory, crafting, furnace, or chest modal is open (zero idle-frame cost).
pub fn LiveBrowserApp::update_cursor_stack_coords(
  self : LiveBrowserApp,
  client_x : Double,
  client_y : Double,
) -> Unit {
  if self.active_screen.length() == 0 {
    return
  }
  let lx = (client_x + 14.0).to_int()
  let ty = (client_y + 14.0).to_int()
  @canvas.host_el_set_style_prop("cursor-stack", "left", "\{lx}px")
  @canvas.host_el_set_style_prop("cursor-stack", "top", "\{ty}px")
}
