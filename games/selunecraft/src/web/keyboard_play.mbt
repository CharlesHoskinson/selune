///|
/// Pure MoonBit Keyboard Play, Modal Cancel, & Inventory Keyboard Activation (`SCG-004`, `SCG-005`, `SCG-018`, `SC2-NAV-008`).
/// Runs identically in browser DOM handlers and deterministic multi-target unit tests.

///|
/// Short Escape routing guard after exiting pointer lock (`SC2-NAV-011` / §3) so the unlock key
/// never double-triggers Pause or closes a parent stage.
pub const ESCAPE_UNLOCK_GUARD_MS : Double = 220.0

///|
/// Maximum inter-tap interval for double-tap W sprint (`SC2-NAV-008`), keeping sprint separate
/// from browser `Ctrl+W` tab-close shortcuts.
pub const DOUBLE_TAP_W_WINDOW_MS : Double = 280.0

///|
/// Returns true while the 220 ms post-unlock Escape routing guard is active.
pub fn is_escape_guard_active(
  now_ms : Double,
  guard_until_ms : Double,
) -> Bool {
  !now_ms.is_nan() &&
  !now_ms.is_inf() &&
  !guard_until_ms.is_nan() &&
  !guard_until_ms.is_inf() &&
  guard_until_ms > 0.0 &&
  now_ms >= 0.0 &&
  now_ms < guard_until_ms
}

///|
/// Returns true for browser/OS reserved shortcut chords that gameplay must NEVER intercept
/// (notably `Ctrl+W`, `Meta+*`, `Alt+*`, and tab/navigation chords), while allowing
/// `Ctrl+X`, `Ctrl+O`, `Ctrl+E` gameplay paths and all unchorded look/move keys (`SC2-NAV-008`).
pub fn is_browser_reserved_shortcut(kp : @jweb.KeyPayload) -> Bool {
  if kp.meta || kp.alt {
    return true
  }
  if kp.ctrl {
    match kp.code {
      "ControlLeft"
      | "ControlRight"
      | "KeyX"
      | "KeyO"
      | "KeyE"
      | "Space"
      | "ShiftLeft"
      | "ShiftRight"
      | "ArrowUp"
      | "ArrowDown"
      | "ArrowLeft"
      | "ArrowRight" => false
      _ => true
    }
  } else {
    false
  }
}

///|
/// Returns true when a gameplay action chord (`Ctrl+X`, `Ctrl+O`, `Ctrl+E`) is pressed
/// without `Meta` or `Alt`, keeping gameplay action shortcuts separate from browser shortcuts.
pub fn is_gameplay_ctrl_action(kp : @jweb.KeyPayload) -> Bool {
  kp.ctrl &&
  !kp.meta &&
  !kp.alt &&
  (kp.code == "KeyX" || kp.code == "KeyO" || kp.code == "KeyE")
}

///|
/// Returns true when a key event is eligible for gameplay handling (`SC2-NAV-008`):
/// - Never intercepts `Ctrl+W` or other reserved browser shortcuts;
/// - Permits `Ctrl+X` / `Ctrl+O` / `Ctrl+E` gameplay actions;
/// - Never suppresses gameplay look (`I/J/K/L`) or movement (`W/A/S/D`, double-tap `W`) when `Ctrl` is released.
pub fn should_allow_gameplay_key(kp : @jweb.KeyPayload) -> Bool {
  !is_browser_reserved_shortcut(kp)
}

///|
#derive(Eq, Debug)
pub(all) enum SlotKeyAction {
  NoSlotAction
  ActivatePrimary(Bool) // shift_key
}

///|
/// Classifies a `keydown` event on a focused inventory/crafting/furnace/chest slot (`SCG-005`).
pub fn resolve_slot_key_action(
  code : String,
  key : String,
  shift : Bool,
) -> SlotKeyAction {
  if key == "Enter" ||
    code == "Enter" ||
    key == " " ||
    key == "Spacebar" ||
    code == "Space" {
    ActivatePrimary(shift)
  } else {
    NoSlotAction
  }
}

///|
/// Tracks held keyboard attack/mine state, double-tap W sprint, Ctrl release independence,
/// and the 220 ms Escape unlock routing guard (`SCG-004`, `SC2-NAV-007`, `SC2-NAV-008`).
pub(all) struct KeyboardPlayState {
  mut mine_key_held : Bool
  mut mine_cancelled_until_release : Bool
  mut w_held : Bool
  mut last_w_tap_ms : Double
  mut double_tap_sprint : Bool
  mut ctrl_held : Bool
  mut escape_guard_until_ms : Double
}

///|
pub fn KeyboardPlayState::new() -> KeyboardPlayState {
  {
    mine_key_held: false,
    mine_cancelled_until_release: false,
    w_held: false,
    last_w_tap_ms: -1000.0,
    double_tap_sprint: false,
    ctrl_held: false,
    escape_guard_until_ms: 0.0,
  }
}

///|
/// Handles pressing the assigned keyboard attack/mine key (`KeyX`) without requiring pointer lock.
/// Ignores repeats and cancelled holds until a fresh release + press occurs.
pub fn KeyboardPlayState::on_mine_key_down(
  self : KeyboardPlayState,
  repeat : Bool,
) -> Bool {
  if repeat || self.mine_cancelled_until_release || self.mine_key_held {
    return false
  }
  self.mine_key_held = true
  true
}

///|
/// Handles releasing the keyboard attack/mine key (`KeyX`).
pub fn KeyboardPlayState::on_mine_key_up(self : KeyboardPlayState) -> Unit {
  self.mine_key_held = false
  self.mine_cancelled_until_release = false
}

///|
/// Tracks forward `KeyW` presses for double-tap sprint (`SC2-NAV-008`) without ever
/// intercepting `Ctrl+W`, `Meta+W`, or `Alt+W`. Returns whether double-tap sprint is active.
pub fn KeyboardPlayState::on_w_key_down(
  self : KeyboardPlayState,
  now_ms : Double,
  repeat : Bool,
  ctrl? : Bool = false,
  meta? : Bool = false,
  alt? : Bool = false,
) -> Bool {
  if ctrl || meta || alt {
    return false
  }
  if repeat {
    return self.w_held && self.double_tap_sprint
  }
  let valid_now = !now_ms.is_nan() && !now_ms.is_inf() && now_ms >= 0.0
  if !self.w_held && valid_now {
    if self.last_w_tap_ms >= 0.0 &&
      now_ms >= self.last_w_tap_ms &&
      now_ms - self.last_w_tap_ms <= DOUBLE_TAP_W_WINDOW_MS {
      self.double_tap_sprint = true
    } else {
      self.double_tap_sprint = false
    }
    self.last_w_tap_ms = now_ms
  }
  self.w_held = true
  self.double_tap_sprint
}

///|
/// Handles releasing `KeyW`, cleanly ending double-tap W sprint.
pub fn KeyboardPlayState::on_w_key_up(self : KeyboardPlayState) -> Unit {
  self.w_held = false
  self.double_tap_sprint = false
}

///|
/// Tracks Ctrl modifier transitions without ever suppressing gameplay look, movement,
/// or active double-tap W sprint when Ctrl is released (`SC2-NAV-008`).
pub fn KeyboardPlayState::on_ctrl_key_change(
  self : KeyboardPlayState,
  pressed : Bool,
) -> Unit {
  self.ctrl_held = pressed
}

///|
/// Returns true while double-tap W sprint is actively held.
pub fn KeyboardPlayState::is_double_tap_sprinting(
  self : KeyboardPlayState,
) -> Bool {
  self.w_held && self.double_tap_sprint
}

///|
/// Arms the 220 ms Escape routing guard upon pointer-lock exit so Escape does not
/// double-trigger Pause (`SC2-NAV-011` / §3).
pub fn KeyboardPlayState::arm_escape_unlock_guard(
  self : KeyboardPlayState,
  now_ms : Double,
) -> Double {
  let until = if !now_ms.is_nan() && !now_ms.is_inf() && now_ms >= 0.0 {
    now_ms + ESCAPE_UNLOCK_GUARD_MS
  } else {
    ESCAPE_UNLOCK_GUARD_MS
  }
  self.escape_guard_until_ms = until
  until
}

///|
/// Returns true if `now_ms` falls within the armed 220 ms Escape routing guard window.
pub fn KeyboardPlayState::is_escape_guarded(
  self : KeyboardPlayState,
  now_ms : Double,
) -> Bool {
  is_escape_guard_active(now_ms, self.escape_guard_until_ms)
}

///|
/// Clears the Escape routing guard explicitly.
pub fn KeyboardPlayState::clear_escape_guard(self : KeyboardPlayState) -> Unit {
  self.escape_guard_until_ms = 0.0
}

///|
/// Cancels any active held mining/movement input when a modal opens or the browser loses focus (`SCG-004`, `SC2-NAV-007`).
/// Mining remains stopped until the key is released and freshly pressed again.
pub fn KeyboardPlayState::cancel_held_input(self : KeyboardPlayState) -> Unit {
  if self.mine_key_held {
    self.mine_cancelled_until_release = true
  }
  self.mine_key_held = false
  self.w_held = false
  self.double_tap_sprint = false
  self.ctrl_held = false
}

///|
/// Constructs a Jenevelle `@jweb.KeyPayload` from browser keyboard event fields (`SCJ-016`).
pub fn make_key_payload(
  code : String,
  key : String,
  repeat : Bool,
  shift : Bool,
  ctrl : Bool,
  meta : Bool,
  alt : Bool,
  composing : Bool,
) -> @jweb.KeyPayload {
  { key, code, ctrl, alt, shift, meta, repeat, composing }
}

///|
/// Deterministic host-level key routing decision separating Jenevelle modal/menu/tab/settings
/// scopes from container overlays, title overlay, and active gameplay (`SCJ-016`, `SCJ-018`).
#derive(Eq, Debug)
pub(all) enum HostKeyAction {
  DispatchMenu(
    msg~ : @menu_widgets.MenuMsg,
    prevent_default~ : Bool,
    stop_prop~ : Bool,
  )
  SwallowInScope(prevent_default~ : Bool, stop_prop~ : Bool)
  CloseContainerScreen
  RouteGameplay
}

///|
/// Classifies a window-capture `keydown` event across all active UI scopes so consumed keys
/// go ONLY to their owning scope with exact-once dispatch and zero leakage to gameplay (`SCJ-016`, `SC2-NAV-008`).
pub fn classify_host_keydown(
  model : @menu_widgets.MenuModel,
  kp : @jweb.KeyPayload,
  active_id : String,
  is_text_input : Bool,
  overlay_visible : Bool,
  container_open : Bool,
  pointer_locked : Bool,
  now_ms? : Double = 0.0,
  escape_guard_until_ms? : Double = 0.0,
) -> HostKeyAction {
  let active_opt : String? = if active_id.length() > 0 {
    Some(active_id)
  } else {
    None
  }
  // 1. Open Jenevelle World Action Menu or Modal Dialog owns the entire keyboard scope
  if model.has_open_modal() || model.open_world_menu is Some(_) {
    match
      @menu_widgets.route_menu_key(
        model,
        kp,
        active_element_id=active_opt,
        is_text_input~,
      ) {
      @menu_widgets.ConsumeInScope(msg=Some(m), prevent_default~, ..) => {
        let stamped = match m {
          @menu_widgets.WorldMenuKeyDown(inner_kp, ..) =>
            @menu_widgets.WorldMenuKeyDown(inner_kp, now_ms~)
          other => other
        }
        return DispatchMenu(
          msg=stamped,
          prevent_default~,
          stop_prop=true,
        )
      }
      @menu_widgets.ConsumeInScope(msg=None, prevent_default~, ..) =>
        return SwallowInScope(prevent_default~, stop_prop=prevent_default)
      @menu_widgets.PassToGameplay =>
        return SwallowInScope(prevent_default=false, stop_prop=false)
    }
  }
  // 2. Open Container Overlay (Inventory / Crafting Table / Furnace / Chest)
  if container_open {
    if kp.key == "Escape" || kp.code == "Escape" {
      if kp.repeat {
        return SwallowInScope(prevent_default=true, stop_prop=true)
      }
      return CloseContainerScreen
    }
    if kp.code == "KeyE" && !kp.meta && !kp.alt && !is_text_input {
      if kp.repeat {
        return SwallowInScope(prevent_default=true, stop_prop=true)
      }
      return CloseContainerScreen
    }
    return SwallowInScope(prevent_default=false, stop_prop=false)
  }
  // 3. Focused editable/settings input outside modals keeps typing keys strictly inside input scope
  if is_text_input || model.focused_settings_input is Some(_) {
    if kp.key == "Escape" || kp.code == "Escape" {
      return DispatchMenu(
        msg=@menu_widgets.SettingsFocusChanged(input_id=None),
        prevent_default=true,
        stop_prop=true,
      )
    }
    return SwallowInScope(prevent_default=false, stop_prop=false)
  }
  // 4. Title / Pause overlay visible: prevent document Escape shortcut from double-opening Pause dialog
  if overlay_visible {
    if kp.key == "Escape" || kp.code == "Escape" {
      return SwallowInScope(prevent_default=true, stop_prop=true)
    }
    return SwallowInScope(prevent_default=false, stop_prop=false)
  }
  // 5. Active Gameplay scope:
  // 5a. Never intercept browser-reserved shortcuts (notably Ctrl+W), keeping Ctrl+X/O/E and
  //     double-tap W sprint cleanly separate from browser shortcuts (`SC2-NAV-008`).
  if is_browser_reserved_shortcut(kp) {
    return SwallowInScope(prevent_default=false, stop_prop=false)
  }
  // 5b. Escape opens the accessible Jenevelle Pause dialog unless exiting pointer lock or inside
  //     the 220 ms post-unlock Escape routing guard.
  if (kp.key == "Escape" || kp.code == "Escape") &&
    !kp.ctrl &&
    !kp.meta &&
    !kp.alt {
    if pointer_locked {
      return SwallowInScope(prevent_default=false, stop_prop=true)
    }
    if is_escape_guard_active(now_ms, escape_guard_until_ms) {
      return SwallowInScope(prevent_default=true, stop_prop=true)
    }
    if kp.repeat {
      return SwallowInScope(prevent_default=true, stop_prop=true)
    }
    return DispatchMenu(
      msg=@menu_widgets.OpenModal(
        kind=@menu_widgets.Pause,
        opener_ref=Some(@menu_widgets.DEFAULT_FALLBACK_FOCUS_ID),
        fallback_ref=Some(@menu_widgets.DEFAULT_FALLBACK_FOCUS_ID),
      ),
      prevent_default=true,
      stop_prop=true,
    )
  }
  RouteGameplay
}
