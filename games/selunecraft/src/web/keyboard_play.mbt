///|
/// Pure MoonBit Keyboard Play, Modal Cancel, & Inventory Keyboard Activation (`SCG-004`, `SCG-005`, `SCG-018`).
/// Runs identically in browser DOM handlers and deterministic multi-target unit tests.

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
/// Tracks held keyboard attack/mine state and guarantees modal open or window blur
/// cancels held mining until a fresh key press occurs (`SCG-004`).
pub(all) struct KeyboardPlayState {
  mut mine_key_held : Bool
  mut mine_cancelled_until_release : Bool
}

///|
pub fn KeyboardPlayState::new() -> KeyboardPlayState {
  { mine_key_held: false, mine_cancelled_until_release: false, }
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
/// Cancels any active held mining input when a modal opens or the browser loses focus (`SCG-004`).
/// Mining remains stopped until the key is released and freshly pressed again.
pub fn KeyboardPlayState::cancel_held_input(self : KeyboardPlayState) -> Unit {
  if self.mine_key_held {
    self.mine_cancelled_until_release = true
  }
  self.mine_key_held = false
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
/// go ONLY to their owning scope with exact-once dispatch and zero leakage to gameplay (`SCJ-016`).
pub fn classify_host_keydown(
  model : @menu_widgets.MenuModel,
  kp : @jweb.KeyPayload,
  active_id : String,
  is_text_input : Bool,
  overlay_visible : Bool,
  container_open : Bool,
  pointer_locked : Bool,
  now_ms? : Double = 0.0,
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
    if kp.code == "KeyE" && !kp.ctrl && !kp.meta && !kp.alt && !is_text_input {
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
  // 5. Active Gameplay scope: Escape opens the accessible Jenevelle Pause dialog (when not exiting pointer lock)
  if (kp.key == "Escape" || kp.code == "Escape") &&
    !kp.ctrl &&
    !kp.meta &&
    !kp.alt {
    if pointer_locked {
      return SwallowInScope(prevent_default=false, stop_prop=true)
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
