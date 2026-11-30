///|
/// Headless accessible `Menu` state machine with bounded wrap keyboard navigation
/// skipping disabled items, typeahead prefix search, and WAI-ARIA attributes
/// (`SWB-018`, `SWB-028`).

///|
#derive(Eq, Debug)
pub(all) struct MenuItem {
  id : String
  label : String
  disabled : Bool
}

///|
pub fn MenuItem::new(
  id : String,
  label : String,
  disabled~ : Bool = false,
) -> MenuItem {
  { id, label, disabled }
}

///|
#derive(Eq, Debug)
pub(all) enum MenuOutcome {
  NoChange
  ActiveChanged(Int)
  Activated(index~ : Int, item_id~ : String)
  Dismissed
}

///|
#derive(Eq, Debug)
pub(all) struct MenuState {
  id : String
  items : Array[MenuItem]
  active_index : Int
  open : Bool
  typeahead_buffer : String
  last_typeahead_ms : Double
  typeahead_timeout_ms : Double
}

///|
fn kit_ascii_lower(s : String) -> String {
  let buf = StringBuilder()
  for ch in s {
    let cu = ch.to_int()
    if cu >= 65 && cu <= 90 {
      buf.write_char((cu + 32).unsafe_to_char())
    } else {
      buf.write_char(ch)
    }
  }
  buf.to_string()
}

///|
fn first_enabled_menu_index(items : Array[MenuItem]) -> Int {
  for i = 0; i < items.length(); i = i + 1 {
    if !items[i].disabled {
      return i
    }
  }
  -1
}

///|
fn last_enabled_menu_index(items : Array[MenuItem]) -> Int {
  let mut i = items.length() - 1
  while i >= 0 {
    if !items[i].disabled {
      return i
    }
    i -= 1
  }
  -1
}

///|
fn step_enabled_menu_index(
  items : Array[MenuItem],
  current : Int,
  delta : Int,
) -> Int {
  let n = items.length()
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
    if !items[idx].disabled {
      return idx
    }
  }
  -1
}

///|
fn find_typeahead_index(
  items : Array[MenuItem],
  start_from : Int,
  prefix_lower : String,
) -> Int {
  let n = items.length()
  if n == 0 || prefix_lower.is_empty() {
    return -1
  }
  let base = if start_from < 0 || start_from >= n { 0 } else { start_from }
  for offset = 0; offset < n; offset = offset + 1 {
    let idx = (base + offset) % n
    if !items[idx].disabled {
      let lbl = kit_ascii_lower(items[idx].label)
      if lbl.has_prefix(prefix_lower) {
        return idx
      }
    }
  }
  -1
}

///|
fn is_printable_typeahead_key(key : @web.KeyPayload) -> Bool {
  if key.ctrl || key.alt || key.meta || key.composing {
    return false
  }
  if key.key.length() != 1 {
    return false
  }
  let cu = key.key.code_unit_at(0).to_int()
  cu > 32 && cu != 127
}

///|
pub fn MenuState::new(
  id : String,
  items : Array[MenuItem],
  open~ : Bool = true,
  typeahead_timeout_ms~ : Double = 500.0,
) -> MenuState {
  {
    id,
    items,
    active_index: first_enabled_menu_index(items),
    open,
    typeahead_buffer: "",
    last_typeahead_ms: 0.0,
    typeahead_timeout_ms,
  }
}

///|
pub fn MenuState::active_item(self : MenuState) -> MenuItem? {
  if self.active_index >= 0 && self.active_index < self.items.length() {
    Some(self.items[self.active_index])
  } else {
    None
  }
}

///|
pub fn MenuState::active_descendant_id(self : MenuState) -> String? {
  match self.active_item() {
    Some(item) => Some(item.id)
    None => None
  }
}

///|
/// Handles `ArrowDown`, `ArrowUp`, `Home`, `End`, `Enter`, `Space`, `Escape`, and
/// typeahead prefix search while skipping disabled items (`SWB-018`, `SWB-028`).
pub fn MenuState::handle_key(
  self : MenuState,
  key : @web.KeyPayload,
  now_ms~ : Double = 0.0,
) -> (MenuState, MenuOutcome) {
  if !self.open || key.composing {
    return (self, NoChange)
  }
  if key.key == "ArrowDown" {
    let next_idx = step_enabled_menu_index(self.items, self.active_index, 1)
    if next_idx < 0 {
      (self, NoChange)
    } else {
      ({ ..self, active_index: next_idx, typeahead_buffer: "" }, ActiveChanged(next_idx))
    }
  } else if key.key == "ArrowUp" {
    let next_idx = step_enabled_menu_index(self.items, self.active_index, -1)
    if next_idx < 0 {
      (self, NoChange)
    } else {
      ({ ..self, active_index: next_idx, typeahead_buffer: "" }, ActiveChanged(next_idx))
    }
  } else if key.key == "Home" {
    let next_idx = first_enabled_menu_index(self.items)
    if next_idx < 0 {
      (self, NoChange)
    } else {
      ({ ..self, active_index: next_idx, typeahead_buffer: "" }, ActiveChanged(next_idx))
    }
  } else if key.key == "End" {
    let next_idx = last_enabled_menu_index(self.items)
    if next_idx < 0 {
      (self, NoChange)
    } else {
      ({ ..self, active_index: next_idx, typeahead_buffer: "" }, ActiveChanged(next_idx))
    }
  } else if key.key == "Enter" || key.key == " " {
    match self.active_item() {
      Some(item) =>
        if !item.disabled {
          (
            { ..self, open: false, typeahead_buffer: "" },
            Activated(index=self.active_index, item_id=item.id),
          )
        } else {
          (self, NoChange)
        }
      None => (self, NoChange)
    }
  } else if key.key == "Escape" {
    ({ ..self, open: false, typeahead_buffer: "" }, Dismissed)
  } else if is_printable_typeahead_key(key) {
    let ch_lower = kit_ascii_lower(key.key)
    let timed_out = now_ms > 0.0 &&
      self.last_typeahead_ms > 0.0 &&
      now_ms - self.last_typeahead_ms > self.typeahead_timeout_ms
    let base_buf = if timed_out { "" } else { self.typeahead_buffer }
    let next_buf = base_buf + ch_lower
    let n = self.items.length()
    let start_idx = if self.active_index >= 0 && n > 0 {
      self.active_index
    } else {
      0
    }
    let matched = find_typeahead_index(self.items, start_idx, next_buf)
    if matched >= 0 {
      (
        {
          ..self,
          active_index: matched,
          typeahead_buffer: next_buf,
          last_typeahead_ms: now_ms,
        },
        ActiveChanged(matched),
      )
    } else {
      // Fallback: cycle from next item using single character
      let single_start = if n > 0 { (start_idx + 1) % n } else { 0 }
      let single_match = find_typeahead_index(self.items, single_start, ch_lower)
      if single_match >= 0 {
        (
          {
            ..self,
            active_index: single_match,
            typeahead_buffer: ch_lower,
            last_typeahead_ms: now_ms,
          },
          ActiveChanged(single_match),
        )
      } else {
        (
          { ..self, typeahead_buffer: next_buf, last_typeahead_ms: now_ms },
          NoChange,
        )
      }
    }
  } else {
    (self, NoChange)
  }
}

///|
/// Emits WAI-ARIA attributes for the `role="menu"` container including `aria-activedescendant`.
pub fn MenuState::menu_attrs(self : MenuState) -> Array[(String, String)] {
  let attrs : Array[(String, String)] = [
    ("id", self.id),
    ("role", "menu"),
    ("tabindex", "0"),
    ("data-state", if self.open { "open" } else { "closed" }),
  ]
  match self.active_descendant_id() {
    Some(ad) => attrs.push(("aria-activedescendant", ad))
    None => ()
  }
  attrs
}

///|
/// Emits WAI-ARIA attributes for a `role="menuitem"` entry (`aria-disabled`, `tabindex="-1"`).
pub fn MenuState::item_attrs(
  self : MenuState,
  index : Int,
) -> Array[(String, String)] {
  if index < 0 || index >= self.items.length() {
    return []
  }
  let item = self.items[index]
  [
    ("id", item.id),
    ("role", "menuitem"),
    ("tabindex", "-1"),
    ("aria-disabled", if item.disabled { "true" } else { "false" }),
    ("data-active", if index == self.active_index { "true" } else { "false" }),
  ]
}
