///|
/// Headless accessible `FocusTrap` state machine with cyclic `Tab` / `Shift+Tab`
/// wrapping, empty/single focusable container fallback, and previous-focus restoration
/// on deactivate (`SWB-018`, `SWB-028`).

///|
#derive(Eq, Debug)
pub(all) struct FocusTrapState {
  container_id : String
  focusable_ids : Array[String]
  active : Bool
  current_focus_id : String?
  previous_focus_id : String?
}

///|
#derive(Eq, Debug)
pub(all) struct FocusTrapTransition {
  state : FocusTrapState
  next_focus_id : String?
  prevent_default : Bool
}

///|
pub fn FocusTrapState::new(
  container_id : String,
  focusable_ids : Array[String],
) -> FocusTrapState {
  {
    container_id,
    focusable_ids,
    active: false,
    current_focus_id: None,
    previous_focus_id: None,
  }
}

///|
pub fn FocusTrapState::is_active(self : FocusTrapState) -> Bool {
  self.active
}

///|
pub fn FocusTrapState::set_focusable_ids(
  self : FocusTrapState,
  focusable_ids : Array[String],
) -> FocusTrapState {
  { ..self, focusable_ids }
}

///|
/// Activates the trap, capturing `previous_focus_id` for restoration on release and
/// focusing the first focusable descendant (or `container_id` fallback if empty) (`SWB-028`).
pub fn FocusTrapState::activate(
  self : FocusTrapState,
  previous_focus_id~ : String? = None,
) -> FocusTrapTransition {
  let target = if self.focusable_ids.is_empty() {
    self.container_id
  } else {
    self.focusable_ids[0]
  }
  let next_state : FocusTrapState = {
    ..self,
    active: true,
    current_focus_id: Some(target),
    previous_focus_id,
  }
  { state: next_state, next_focus_id: Some(target), prevent_default: false }
}

///|
/// Deactivates the trap and restores focus to `previous_focus_id` (`SWB-028`).
pub fn FocusTrapState::deactivate(
  self : FocusTrapState,
) -> FocusTrapTransition {
  let restore = self.previous_focus_id
  let next_state : FocusTrapState = {
    ..self,
    active: false,
    current_focus_id: None,
  }
  { state: next_state, next_focus_id: restore, prevent_default: false }
}

///|
fn find_string_index(xs : Array[String], target : String) -> Int {
  for i = 0; i < xs.length(); i = i + 1 {
    if xs[i] == target {
      return i
    }
  }
  -1
}

///|
/// Handles `Tab` (wraps last -> first) and `Shift+Tab` (wraps first -> last), targeting
/// `container_id` when `focusable_ids` is empty and holding focus on single-item traps (`SWB-028`).
pub fn FocusTrapState::handle_key(
  self : FocusTrapState,
  key : @web.KeyPayload,
  active_element_id~ : String? = None,
) -> FocusTrapTransition {
  if !self.active || key.composing || key.key != "Tab" {
    return { state: self, next_focus_id: None, prevent_default: false }
  }
  let n = self.focusable_ids.length()
  if n == 0 {
    let next_state = { ..self, current_focus_id: Some(self.container_id) }
    return {
      state: next_state,
      next_focus_id: Some(self.container_id),
      prevent_default: true,
    }
  }
  if n == 1 {
    let only = self.focusable_ids[0]
    let next_state = { ..self, current_focus_id: Some(only) }
    return {
      state: next_state,
      next_focus_id: Some(only),
      prevent_default: true,
    }
  }
  let cur_id = match active_element_id {
    Some(id) => Some(id)
    None => self.current_focus_id
  }
  let cur_idx = match cur_id {
    Some(id) => find_string_index(self.focusable_ids, id)
    None => -1
  }
  let next_idx = if key.shift {
    if cur_idx <= 0 {
      n - 1
    } else {
      cur_idx - 1
    }
  } else if cur_idx < 0 || cur_idx >= n - 1 {
    0
  } else {
    cur_idx + 1
  }
  let target = self.focusable_ids[next_idx]
  let next_state = { ..self, current_focus_id: Some(target) }
  { state: next_state, next_focus_id: Some(target), prevent_default: true }
}

///|
pub fn[Msg] FocusTrapTransition::focus_command(
  self : FocusTrapTransition,
) -> @web.Command[Msg] {
  match self.next_focus_id {
    Some(id) => @web.Command::focus(id)
    None => @web.Command::none()
  }
}

///|
/// Emits container attributes ensuring the fallback container itself is programmatically focusable.
pub fn FocusTrapState::container_attrs(
  self : FocusTrapState,
) -> Array[(String, String)] {
  [
    ("id", self.container_id),
    ("tabindex", "-1"),
    ("data-focus-trap", if self.active { "active" } else { "inactive" }),
  ]
}
