///|
/// Headless accessible `Tabs` state machine with roving `tabindex` (`0` vs `-1`),
/// automatic and manual activation modes, keyboard navigation, and WAI-ARIA attributes
/// (`SWB-018`, `SWB-028`).

///|
#derive(Eq, Debug)
pub(all) enum TabActivationMode {
  Automatic
  Manual
}

///|
#derive(Eq, Debug)
pub(all) struct TabItem {
  id : String
  panel_id : String
  label : String
  disabled : Bool
}

///|
pub fn TabItem::new(
  id : String,
  panel_id : String,
  label : String,
  disabled~ : Bool = false,
) -> TabItem {
  { id, panel_id, label, disabled }
}

///|
#derive(Eq, Debug)
pub(all) struct TabsState {
  id : String
  tabs : Array[TabItem]
  selected_index : Int
  focused_index : Int
  activation : TabActivationMode
}

///|
#derive(Eq, Debug)
pub(all) struct TabsTransition {
  state : TabsState
  focus_tab_id : String?
  selection_changed : Bool
}

///|
fn first_enabled_tab(tabs : Array[TabItem]) -> Int {
  for i = 0; i < tabs.length(); i = i + 1 {
    if !tabs[i].disabled {
      return i
    }
  }
  -1
}

///|
fn last_enabled_tab(tabs : Array[TabItem]) -> Int {
  let mut i = tabs.length() - 1
  while i >= 0 {
    if !tabs[i].disabled {
      return i
    }
    i -= 1
  }
  -1
}

///|
fn step_enabled_tab(tabs : Array[TabItem], current : Int, delta : Int) -> Int {
  let n = tabs.length()
  if n == 0 {
    return -1
  }
  let mut idx = if current < 0 || current >= n {
    if delta >= 0 {
      -1
    } else {
      0
    }
  } else {
    current
  }
  for _step = 0; _step < n; _step = _step + 1 {
    idx = (idx + delta + n) % n
    if !tabs[idx].disabled {
      return idx
    }
  }
  -1
}

///|
pub fn TabsState::new(
  id : String,
  tabs : Array[TabItem],
  selected_index~ : Int = 0,
  activation~ : TabActivationMode = Automatic,
) -> TabsState {
  let resolved = if selected_index >= 0 &&
    selected_index < tabs.length() &&
    !tabs[selected_index].disabled {
    selected_index
  } else {
    first_enabled_tab(tabs)
  }
  {
    id,
    tabs,
    selected_index: resolved,
    focused_index: resolved,
    activation,
  }
}

///|
/// Selects an enabled tab by index (e.g., pointer click).
pub fn TabsState::select(self : TabsState, index : Int) -> TabsTransition {
  if index < 0 || index >= self.tabs.length() || self.tabs[index].disabled {
    return { state: self, focus_tab_id: None, selection_changed: false }
  }
  let changed = index != self.selected_index
  let next_state = { ..self, selected_index: index, focused_index: index }
  {
    state: next_state,
    focus_tab_id: Some(self.tabs[index].id),
    selection_changed: changed,
  }
}

///|
/// Handles `ArrowLeft`, `ArrowRight`, `Home`, `End`, and (`Enter`/`Space` in `Manual` mode)
/// with roving `tabindex` (`SWB-018`, `SWB-028`).
pub fn TabsState::handle_key(
  self : TabsState,
  key : @web.KeyPayload,
) -> TabsTransition {
  if key.composing || self.tabs.is_empty() {
    return { state: self, focus_tab_id: None, selection_changed: false }
  }
  let target_idx = if key.key == "ArrowRight" {
    step_enabled_tab(self.tabs, self.focused_index, 1)
  } else if key.key == "ArrowLeft" {
    step_enabled_tab(self.tabs, self.focused_index, -1)
  } else if key.key == "Home" {
    first_enabled_tab(self.tabs)
  } else if key.key == "End" {
    last_enabled_tab(self.tabs)
  } else if key.key == "Enter" || key.key == " " {
    if self.focused_index >= 0 &&
      self.focused_index < self.tabs.length() &&
      !self.tabs[self.focused_index].disabled {
      let changed = self.selected_index != self.focused_index
      return {
        state: { ..self, selected_index: self.focused_index },
        focus_tab_id: Some(self.tabs[self.focused_index].id),
        selection_changed: changed,
      }
    } else {
      return { state: self, focus_tab_id: None, selection_changed: false }
    }
  } else {
    return { state: self, focus_tab_id: None, selection_changed: false }
  }
  if target_idx < 0 {
    return { state: self, focus_tab_id: None, selection_changed: false }
  }
  let next_selected = match self.activation {
    Automatic => target_idx
    Manual => self.selected_index
  }
  let next_state = {
    ..self,
    focused_index: target_idx,
    selected_index: next_selected,
  }
  {
    state: next_state,
    focus_tab_id: Some(self.tabs[target_idx].id),
    selection_changed: next_selected != self.selected_index,
  }
}

///|
pub fn[Msg] TabsTransition::focus_command(
  self : TabsTransition,
) -> @web.Command[Msg] {
  match self.focus_tab_id {
    Some(id) => @web.Command::focus(id)
    None => @web.Command::none()
  }
}

///|
/// Emits `role="tablist"` attributes (`SWB-028`).
pub fn TabsState::tablist_attrs(self : TabsState) -> Array[(String, String)] {
  [
    ("id", self.id),
    ("role", "tablist"),
    ("aria-orientation", "horizontal"),
  ]
}

///|
/// Emits `role="tab"`, `aria-selected`, `aria-controls`, and roving `tabindex` (`0` vs `-1`).
pub fn TabsState::tab_attrs(
  self : TabsState,
  index : Int,
) -> Array[(String, String)] {
  if index < 0 || index >= self.tabs.length() {
    return []
  }
  let tab = self.tabs[index]
  let attrs : Array[(String, String)] = [
    ("id", tab.id),
    ("role", "tab"),
    ("aria-selected", if index == self.selected_index { "true" } else { "false" }),
    ("aria-controls", tab.panel_id),
    ("tabindex", if index == self.focused_index { "0" } else { "-1" }),
  ]
  if tab.disabled {
    attrs.push(("aria-disabled", "true"))
  }
  attrs
}

///|
/// Emits `role="tabpanel"` and `aria-labelledby` attributes (`SWB-028`).
pub fn TabsState::panel_attrs(
  self : TabsState,
  index : Int,
) -> Array[(String, String)] {
  if index < 0 || index >= self.tabs.length() {
    return []
  }
  let tab = self.tabs[index]
  let attrs : Array[(String, String)] = [
    ("id", tab.panel_id),
    ("role", "tabpanel"),
    ("aria-labelledby", tab.id),
    ("tabindex", "0"),
  ]
  if index != self.selected_index {
    attrs.push(("hidden", "true"))
  }
  attrs
}
