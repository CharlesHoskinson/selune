///|
/// Pure-MoonBit Typed DOM HUD, Hotbar, Containers, Furnace, Chest, Death Screen,
/// and Debug Overlay (`SWB3-060`, `SWB3-074`).
/// Retires `games/selunecraft/web/ui.js` (`612` LOC) on top of `hoskinson/jenevelle/src`
/// and `hoskinson/jenevelle/kit`:
///   - Zero `innerHTML` / `outerHTML` / inline event handlers
///   - Exact 64-bit `Int64` world & target coordinates (no JS `Number` 2^53 truncation)
///   - Dirty-bitmask diffing so unchanged frames produce zero DOM mutations
///   - Integrates directly with existing MoonBit `ui_vm` and `menu_widgets`.

///|
pub const BEARING_PRECISION_RAD : Double = 0.01

///|
pub const HUD_DIRTY_TELEMETRY : Int32 = 1024

///|
pub const HUD_DIRTY_JOURNEY : Int32 = 2048

///|
#derive(Eq, Debug)
pub(all) struct HudCoord64 {
  x : Int64
  y : Int32
  z : Int64
}

///|
#derive(Eq, Debug)
pub(all) struct HudTelemetry {
  fps : Int32
  player_pos : HudCoord64
  target_pos : HudCoord64?
  target_name : String
  chunk_count : Int32
  quad_count : Int32
  mode_label : String
  sky_label : String
  biome_label : String
  entity_counts : String
  journey_visible : Bool
  journey_title : String
  journey_hint : String
  journey_distance : String
  has_destination : Bool
  destination_bearing_rad : Double
  chest_pos_64 : HudCoord64?
}

///|
pub fn HudTelemetry::empty() -> HudTelemetry {
  {
    fps: 0,
    player_pos: { x: 0L, y: 0, z: 0L },
    target_pos: None,
    target_name: "None",
    chunk_count: 0,
    quad_count: 0,
    mode_label: "Survival",
    sky_label: "Day",
    biome_label: "Moonmeadow",
    entity_counts: "0 mobs",
    journey_visible: false,
    journey_title: "",
    journey_hint: "",
    journey_distance: "",
    has_destination: false,
    destination_bearing_rad: 0.0,
    chest_pos_64: None,
  }
}

///|
#derive(Eq, Debug)
pub(all) enum HudMsg {
  SelectHotbarSlot(Int32)
  ClickContainerSlot(zone~ : String, index~ : Int32, right_click~ : Bool)
  CloseScreen
  RequestRespawn
  MenuMsg(@menu_widgets.MenuMsg)
}

///|
/// Formats full signed 64-bit block coordinates cleanly without `Double`/`Number` truncation.
pub fn format_coord64(c : HudCoord64) -> String {
  c.x.to_string() + ", " + c.y.to_string() + ", " + c.z.to_string()
}

///|
/// Quantizes a destination bearing in radians to fixed decimals (matching `ui.js:13-20`)
/// and normalizes `-0.00` to `0.00rad`.
pub fn quantize_bearing_rad(
  bearing_rad : Double,
  precision? : Double = BEARING_PRECISION_RAD,
) -> String {
  let step = if precision.is_nan() || precision.is_inf() || precision <= 0.0 {
    BEARING_PRECISION_RAD
  } else {
    precision
  }
  let num = if bearing_rad.is_nan() || bearing_rad.is_inf() {
    0.0
  } else {
    bearing_rad
  }
  let scaled = (num / step).round().to_int64()
  let norm = if scaled == 0L { 0L } else { scaled }
  // Default 0.01 step -> 2 decimals exact integer formatting (no float string drift)
  if step == BEARING_PRECISION_RAD {
    let neg = norm < 0L
    let abs_v = if neg { -norm } else { norm }
    let whole = abs_v / 100L
    let frac = abs_v % 100L
    let frac_str = if frac < 10L {
      "0" + frac.to_string()
    } else {
      frac.to_string()
    }
    (if neg { "-" } else { "" }) + whole.to_string() + "." + frac_str + "rad"
  } else {
    let rounded = norm.to_double() * step
    rounded.to_string() + "rad"
  }
}

///|
pub struct HudState {
  priv mut vm : @ui_vm.UiViewModel?
  priv mut telemetry : HudTelemetry
  priv mut last_dirty_mask : Int32
  priv mut dialog : @kit.DialogState?
  priv mut focus_trap : @kit.FocusTrapState?
  priv text_cache : Map[String, String]
}

///|
pub fn HudState::new() -> HudState {
  {
    vm: None,
    telemetry: HudTelemetry::empty(),
    last_dirty_mask: @ui_vm.DIRTY_ALL | HUD_DIRTY_TELEMETRY | HUD_DIRTY_JOURNEY,
    dialog: None,
    focus_trap: None,
    text_cache: Map([]),
  }
}

///|
pub fn HudState::last_dirty_mask(self : HudState) -> Int32 {
  self.last_dirty_mask
}

///|
pub fn HudState::active_dialog(self : HudState) -> @kit.DialogState? {
  self.dialog
}

///|
fn HudState::cache_text_changed(
  self : HudState,
  key : String,
  next : String,
) -> Bool {
  match self.text_cache.get(key) {
    Some(prev) if prev == next => false
    _ => {
      self.text_cache[key] = next
      true
    }
  }
}

///|
/// Diffs `next_vm` and `next_tel` against the previous frame; returns `0` when
/// nothing changed so steady-state frames emit zero DOM mutations (`SWB3-060`).
pub fn HudState::update_frame(
  self : HudState,
  next_vm : @ui_vm.UiViewModel,
  next_tel : HudTelemetry,
) -> Int32 {
  let vm_dirty = @ui_vm.diff_view_models(self.vm, next_vm)
  let mut mask = vm_dirty.mask
  let pos_str = format_coord64(next_tel.player_pos)
  let target_str = match next_tel.target_pos {
    Some(tp) => next_tel.target_name + " (" + format_coord64(tp) + ")"
    None => "None"
  }
  let mut tel_changed = false
  if self.cache_text_changed("hud-fps", next_tel.fps.to_string()) {
    tel_changed = true
  }
  if self.cache_text_changed("hud-pos", pos_str) {
    tel_changed = true
  }
  if self.cache_text_changed("hud-target", target_str) {
    tel_changed = true
  }
  if self.cache_text_changed("hud-chunks", next_tel.chunk_count.to_string()) {
    tel_changed = true
  }
  if self.cache_text_changed("hud-quads", next_tel.quad_count.to_string()) {
    tel_changed = true
  }
  if self.cache_text_changed("hud-mode", next_tel.mode_label) {
    tel_changed = true
  }
  if self.cache_text_changed("hud-sky", next_tel.sky_label) {
    tel_changed = true
  }
  if self.cache_text_changed("hud-biome", next_tel.biome_label) {
    tel_changed = true
  }
  if self.cache_text_changed("hud-counts", next_tel.entity_counts) {
    tel_changed = true
  }
  if tel_changed {
    mask = mask | HUD_DIRTY_TELEMETRY
  }
  let bearing_css = quantize_bearing_rad(
    if next_tel.has_destination {
      next_tel.destination_bearing_rad
    } else {
      0.0
    },
  )
  let mut j_changed = false
  if self.cache_text_changed(
      "journey-vis",
      if next_tel.journey_visible { "1" } else { "0" },
    ) {
    j_changed = true
  }
  if self.cache_text_changed("journey-title", next_tel.journey_title) {
    j_changed = true
  }
  if self.cache_text_changed("journey-hint", next_tel.journey_hint) {
    j_changed = true
  }
  if self.cache_text_changed("journey-dist", next_tel.journey_distance) {
    j_changed = true
  }
  if self.cache_text_changed("journey-bearing", bearing_css) {
    j_changed = true
  }
  if j_changed {
    mask = mask | HUD_DIRTY_JOURNEY
  }

  // Synchronize Jenevelle Kit dialog & focus trap with active modal screen or death screen
  let modal_id : String? = if next_vm.death.visible {
    Some("screen-death")
  } else {
    match next_vm.active_screen {
      @ui_vm.None => None
      @ui_vm.Inventory => Some("screen-inventory")
      @ui_vm.Crafting => Some("screen-crafting")
      @ui_vm.Furnace => Some("screen-furnace")
      @ui_vm.Chest => Some("screen-chest")
    }
  }
  match modal_id {
    None => {
      self.dialog = None
      self.focus_trap = None
    }
    Some(sid) =>
      match self.dialog {
        Some(d) if d.id == sid && d.open => ()
        _ => {
          let opened = @kit.DialogState::new(
            sid,
            sid + "-title",
            fallback_ref=Some(@menu_widgets.DEFAULT_FALLBACK_FOCUS_ID),
          ).open_dialog()
          self.dialog = Some(opened.state)
          let trap = @kit.FocusTrapState::new(sid, [
            @menu_widgets.INVENTORY_SLOT_FALLBACK_ID,
            "btn-respawn",
          ]).activate()
          self.focus_trap = Some(trap.state)
        }
      }
  }

  self.vm = Some(next_vm)
  self.telemetry = next_tel
  self.last_dirty_mask = mask
  mask
}

///|
fn view_slot_vnode(
  zone : String,
  slot : @ui_vm.SlotVm,
  selected : Bool,
) -> @jenevelle.VNode[HudMsg] {
  let cls = if selected { "slot selected" } else { "slot" }
  let label = if !slot.occupied {
    ""
  } else if slot.show_count && slot.count_label.length() > 0 {
    slot.display_name + " x" + slot.count_label
  } else {
    slot.display_name
  }
  let children : Array[@jenevelle.VNode[HudMsg]] = [
    @jenevelle.vel("span", attrs=[("class", "slot-name")], children=[
      @jenevelle.vtext(label),
    ]),
  ]
  if slot.durability_bar.visible {
    children.push(
      @jenevelle.vel(
        "div",
        attrs=[
          ("class", "slot-durability"),
          ("data-width-css", slot.durability_bar.width_css),
          ("data-color", slot.durability_bar.color),
        ],
      ),
    )
  }
  @jenevelle.vel(
    "button",
    key=Some(zone + "-" + slot.index.to_string()),
    attrs=[
      ("id", "sc-" + zone + "-slot-" + slot.index.to_string()),
      ("type", "button"),
      ("class", cls),
      ("data-zone", zone),
      ("data-index", slot.index.to_string()),
    ],
    children~,
  )
}

///|
/// Builds the complete typed Jenevelle VDOM tree for the HUD & active modal container.
/// Strictly zero `innerHTML`, zero inline `on*` attributes, full 64-bit coordinates (`SWB3-060`).
pub fn HudState::view_hud(self : HudState) -> @jenevelle.VNode[HudMsg] {
  let tel = self.telemetry
  let pos_str = format_coord64(tel.player_pos)
  let target_str = match tel.target_pos {
    Some(tp) => tel.target_name + " (" + format_coord64(tp) + ")"
    None => "None"
  }
  let bearing_css = quantize_bearing_rad(
    if tel.has_destination {
      tel.destination_bearing_rad
    } else {
      0.0
    },
  )
  let children : Array[@jenevelle.VNode[HudMsg]] = [
    @jenevelle.vel("div", attrs=[("id", "hud-debug")], children=[
      @jenevelle.vel("span", attrs=[("id", "hud-fps")], children=[
        @jenevelle.vtext(tel.fps.to_string()),
      ]),
      @jenevelle.vel("span", attrs=[("id", "hud-pos")], children=[
        @jenevelle.vtext(pos_str),
      ]),
      @jenevelle.vel("span", attrs=[("id", "hud-chunks")], children=[
        @jenevelle.vtext(tel.chunk_count.to_string()),
      ]),
      @jenevelle.vel("span", attrs=[("id", "hud-quads")], children=[
        @jenevelle.vtext(tel.quad_count.to_string()),
      ]),
      @jenevelle.vel("span", attrs=[("id", "hud-mode")], children=[
        @jenevelle.vtext(tel.mode_label),
      ]),
      @jenevelle.vel("span", attrs=[("id", "hud-sky")], children=[
        @jenevelle.vtext(tel.sky_label),
      ]),
      @jenevelle.vel("span", attrs=[("id", "hud-biome")], children=[
        @jenevelle.vtext(tel.biome_label),
      ]),
      @jenevelle.vel("span", attrs=[("id", "hud-target")], children=[
        @jenevelle.vtext(target_str),
      ]),
      @jenevelle.vel("span", attrs=[("id", "hud-counts")], children=[
        @jenevelle.vtext(tel.entity_counts),
      ]),
    ]),
    @jenevelle.vel(
      "div",
      attrs=[
        ("id", "journey"),
        (
          "class",
          if tel.has_destination {
            "journey has-destination"
          } else {
            "journey"
          },
        ),
        ("data-destination-bearing", bearing_css),
      ],
      children=[
        @jenevelle.vel("span", attrs=[("id", "journey-title")], children=[
          @jenevelle.vtext(tel.journey_title),
        ]),
        @jenevelle.vel("span", attrs=[("id", "journey-hint")], children=[
          @jenevelle.vtext(tel.journey_hint),
        ]),
        @jenevelle.vel("span", attrs=[("id", "journey-distance")], children=[
          @jenevelle.vtext(tel.journey_distance),
        ]),
      ],
    ),
  ]

  match self.vm {
    None => ()
    Some(vm) => {
      // Vitals (typed nodes — zero innerHTML)
      if vm.vitals.visible {
        children.push(
          @jenevelle.vel("div", attrs=[("id", "survival-vitals")], children=[
            @jenevelle.vel("span", attrs=[("id", "vitals-hearts")], children=[
              @jenevelle.vtext(vm.vitals.health.to_string() + "/20"),
            ]),
            @jenevelle.vel("span", attrs=[("id", "vitals-hunger")], children=[
              @jenevelle.vtext(vm.vitals.hunger.to_string() + "/20"),
            ]),
            @jenevelle.vel(
              "span",
              attrs=[
                ("id", "vitals-oxygen"),
                (
                  "data-visible",
                  if vm.vitals.show_oxygen { "true" } else { "false" },
                ),
              ],
              children=[@jenevelle.vtext(vm.vitals.oxygen.to_string() + "/10")],
            ),
          ]),
        )
      }
      // Lunar phase
      children.push(
        @jenevelle.vel("span", attrs=[("id", "hud-lunar-name")], children=[
          @jenevelle.vtext(vm.lunar.name),
        ]),
      )
      // Mining bar
      if vm.mining.visible {
        children.push(
          @jenevelle.vel("div", attrs=[("id", "mining-bar-wrap")], children=[
            @jenevelle.vel(
              "div",
              attrs=[
                ("id", "mining-bar-fill"),
                ("data-width-css", vm.mining.width_css),
              ],
            ),
          ]),
        )
      }
      // Hotbar
      let hb_nodes : Array[@jenevelle.VNode[HudMsg]] = []
      for i = 0; i < vm.hotbar.slots.length(); i = i + 1 {
        let s = vm.hotbar.slots[i]
        hb_nodes.push(view_slot_vnode("hotbar", s, s.selected))
      }
      children.push(
        @jenevelle.vel("div", attrs=[("id", "hotbar")], children=hb_nodes),
      )
      children.push(
        @jenevelle.vel("div", attrs=[("id", "hotbar-label")], children=[
          @jenevelle.vtext(vm.hotbar.active_label),
        ]),
      )
      // Active container / modal overlay via Jenevelle Kit Dialog + FocusTrap attrs
      match self.dialog {
        Some(dlg) => {
          let attrs : Array[(String, String)] = []
          for a in dlg.dialog_attrs() {
            attrs.push(a)
          }
          match self.focus_trap {
            Some(ft) =>
              for a in ft.container_attrs() {
                attrs.push(a)
              }
            None => ()
          }
          let modal_children : Array[@jenevelle.VNode[HudMsg]] = []
          if vm.death.visible {
            modal_children.push(
              @jenevelle.vel("p", attrs=[("id", "death-cause")], children=[
                @jenevelle.vtext(vm.death.cause),
              ]),
            )
            modal_children.push(
              @jenevelle.vel(
                "button",
                attrs=[("id", "btn-respawn"), ("type", "button")],
                children=[@jenevelle.vtext("Respawn")],
              ),
            )
          } else {
            match vm.active_screen {
              @ui_vm.Chest =>
                match vm.chest {
                  Some(chest_vm) => {
                    let chest_label = match tel.chest_pos_64 {
                      Some(cp) => "Chest (" + format_coord64(cp) + ")"
                      None => chest_vm.pos_label
                    }
                    modal_children.push(
                      @jenevelle.vel(
                        "div",
                        attrs=[("id", "chest-pos-label")],
                        children=[@jenevelle.vtext(chest_label)],
                      ),
                    )
                    for s in chest_vm.slots {
                      modal_children.push(view_slot_vnode("chest", s, false))
                    }
                  }
                  None => ()
                }
              @ui_vm.Furnace =>
                match vm.furnace {
                  Some(f_vm) => {
                    modal_children.push(
                      @jenevelle.vel(
                        "span",
                        attrs=[("id", "furnace-status-pill")],
                        children=[@jenevelle.vtext(f_vm.status_label)],
                      ),
                    )
                    modal_children.push(
                      @jenevelle.vel(
                        "span",
                        attrs=[("id", "furnace-burn-label")],
                        children=[@jenevelle.vtext(f_vm.burn_seconds_label)],
                      ),
                    )
                    modal_children.push(
                      @jenevelle.vel(
                        "span",
                        attrs=[("id", "furnace-progress-label")],
                        children=[@jenevelle.vtext(f_vm.smelt_label)],
                      ),
                    )
                  }
                  None => ()
                }
              @ui_vm.Inventory | @ui_vm.Crafting => {
                for s in vm.inventory.craft_grid {
                  modal_children.push(view_slot_vnode("craft", s, false))
                }
                modal_children.push(
                  view_slot_vnode("craft-out", vm.inventory.craft_preview, false),
                )
              }
              @ui_vm.None => ()
            }
          }
          children.push(
            @jenevelle.vel("div", attrs~, children=modal_children),
          )
        }
        None => ()
      }
    }
  }

  @jenevelle.vel("div", attrs=[("id", "sc-hud-root")], children~)
}

///|
/// Structural policy verifier proving ZERO `innerHTML`/`outerHTML` sinks and ZERO
/// inline `on*` event attributes exist anywhere in the HUD VNode tree (`SWB3-005`, `SWB3-060`).
pub fn verify_vnode_no_inner_html(node : @jenevelle.VNode[HudMsg]) -> Bool {
  match node {
    @jenevelle.Text(_) => true
    @jenevelle.Fragment(xs) => {
      for x in xs {
        if !verify_vnode_no_inner_html(x) {
          return false
        }
      }
      true
    }
    @jenevelle.Element(attrs~, props~, children~, ..) => {
      for a in attrs {
        let (k, _) = a
        if k == "innerHTML" ||
          k == "outerHTML" ||
          k.has_prefix("on") ||
          k.has_prefix("ON") {
          return false
        }
      }
      for p in props {
        match p {
          @jenevelle.StrProp(k, _) | @jenevelle.BoolProp(k, _) =>
            if k == "innerHTML" || k == "outerHTML" {
              return false
            }
        }
      }
      for c in children {
        if !verify_vnode_no_inner_html(c) {
          return false
        }
      }
      true
    }
  }
}
