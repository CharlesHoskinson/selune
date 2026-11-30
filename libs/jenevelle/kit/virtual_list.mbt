///|
/// Headless accessible `VirtualList` state machine driven directly by the formally
/// verified `@proofs.virtual_window_bounds` kernel with explicit domain validation
/// (no silent truncation!), scroll/height math, keyboard navigation (`PageDown`,
/// `PageUp`, `ArrowDown`, `ArrowUp`, `Home`, `End`), and WAI-ARIA list attributes
/// (`role="list"`, `aria-setsize`, `aria-posinset`) (`SWB-018`, `SWB-028`).

///|
#derive(Eq, Debug)
pub(all) enum VirtualListError {
  TotalOutOfRange(Int)
  VisibleCapOutOfRange(Int)
  OverscanOutOfRange(Int)
  ItemHeightInvalid(Int)
  FirstVisibleOutOfRange(Int)
}

///|
#derive(Eq, Debug)
pub struct VirtualListState {
  priv id : String
  priv total : Int
  priv item_height : Int
  priv visible_cap : Int
  priv overscan : Int
  priv first_visible : Int
  priv focused_index : Int
}

///|
pub fn VirtualListState::id(self : VirtualListState) -> String {
  self.id
}

///|
pub fn VirtualListState::total(self : VirtualListState) -> Int {
  self.total
}

///|
pub fn VirtualListState::item_height(self : VirtualListState) -> Int {
  self.item_height
}

///|
pub fn VirtualListState::visible_cap(self : VirtualListState) -> Int {
  self.visible_cap
}

///|
pub fn VirtualListState::overscan(self : VirtualListState) -> Int {
  self.overscan
}

///|
pub fn VirtualListState::first_visible(self : VirtualListState) -> Int {
  self.first_visible
}

///|
pub fn VirtualListState::focused_index(self : VirtualListState) -> Int {
  self.focused_index
}

///|
/// Constructs a `VirtualListState` enforcing exact `@proofs.virtual_window_bounds` domain
/// bounds: `0 <= total <= 1_000_000_000`, `0 <= visible_cap <= 4096`, `0 <= overscan <= 1024`,
/// `item_height > 0`, and `0 <= first_visible <= total` (no silent truncation!).
pub fn VirtualListState::new(
  id : String,
  total : Int,
  item_height : Int,
  visible_cap : Int,
  overscan~ : Int = 3,
  first_visible~ : Int = 0,
) -> Result[VirtualListState, VirtualListError] {
  if total < 0 || total > 1000000000 {
    return Err(TotalOutOfRange(total))
  }
  if item_height <= 0 {
    return Err(ItemHeightInvalid(item_height))
  }
  if visible_cap < 0 || visible_cap > 4096 {
    return Err(VisibleCapOutOfRange(visible_cap))
  }
  if overscan < 0 || overscan > 1024 {
    return Err(OverscanOutOfRange(overscan))
  }
  if first_visible < 0 || first_visible > total {
    return Err(FirstVisibleOutOfRange(first_visible))
  }
  let initial_focus = if total == 0 {
    -1
  } else if first_visible < total {
    first_visible
  } else {
    total - 1
  }
  Ok({
    id,
    total,
    item_height,
    visible_cap,
    overscan,
    first_visible,
    focused_index: initial_focus,
  })
}

///|
/// Computes the exact overscan window directly via `@proofs.virtual_window_bounds`.
pub fn VirtualListState::window(self : VirtualListState) -> @web.VirtualRange {
  let (start_idx, end_idx) = @proofs.virtual_window_bounds(
    self.first_visible,
    self.total,
    self.visible_cap,
    self.overscan,
  )
  { start_idx, end_idx }
}

///|
/// Overflow-safe total scrollable content height in pixels (`total * item_height`).
pub fn VirtualListState::total_height_px(self : VirtualListState) -> Int64 {
  self.total.to_int64() * self.item_height.to_int64()
}

///|
/// Overflow-safe top offset in pixels for `index` (`index * item_height`).
pub fn VirtualListState::offset_y_px(
  self : VirtualListState,
  index : Int,
) -> Int64 {
  let clamped = if index < 0 {
    0
  } else if index > self.total {
    self.total
  } else {
    index
  }
  clamped.to_int64() * self.item_height.to_int64()
}

///|
/// Updates `first_visible` from a pixel scroll offset without exceeding `total`.
pub fn VirtualListState::scroll_to_offset(
  self : VirtualListState,
  scroll_top_px : Int,
) -> VirtualListState {
  if self.total == 0 {
    if self.first_visible == 0 && self.focused_index == -1 {
      return self
    }
    return { ..self, first_visible: 0, focused_index: -1 }
  }
  let safe_scroll = if scroll_top_px < 0 { 0 } else { scroll_top_px }
  let raw_idx = safe_scroll / self.item_height
  let max_first = self.total - 1
  let next_first = if raw_idx > max_first { max_first } else { raw_idx }
  if next_first == self.first_visible {
    return self
  }
  { ..self, first_visible: next_first }
}

///|
/// Scrolls explicitly to `index` (`0 <= index <= total`), rejecting out-of-domain indices.
pub fn VirtualListState::scroll_to_index(
  self : VirtualListState,
  index : Int,
) -> Result[VirtualListState, VirtualListError] {
  if index < 0 || index > self.total {
    return Err(FirstVisibleOutOfRange(index))
  }
  let next_focus = if self.total == 0 {
    -1
  } else if index < self.total {
    index
  } else {
    self.total - 1
  }
  if index == self.first_visible && next_focus == self.focused_index {
    return Ok(self)
  }
  Ok({ ..self, first_visible: index, focused_index: next_focus })
}

///|
/// Handles keyboard scrolling (`PageDown`, `PageUp`, `ArrowDown`, `ArrowUp`, `Home`, `End`)
/// keeping `first_visible` and `focused_index` bounded (`SWB-018`, `SWB-028`).
pub fn VirtualListState::handle_key(
  self : VirtualListState,
  key : @web.KeyPayload,
) -> VirtualListState {
  if self.total == 0 || key.composing {
    return self
  }
  let last_idx = self.total - 1
  let page = if self.visible_cap > 0 { self.visible_cap } else { 1 }
  let cur_focus = if self.focused_index < 0 {
    self.first_visible
  } else if self.focused_index > last_idx {
    last_idx
  } else {
    self.focused_index
  }
  match key.key {
    "PageDown" => {
      let next_focus = if cur_focus + page > last_idx {
        last_idx
      } else {
        cur_focus + page
      }
      let next_first = if self.first_visible + page > last_idx {
        last_idx
      } else {
        self.first_visible + page
      }
      if next_first == self.first_visible && next_focus == self.focused_index {
        self
      } else {
        { ..self, first_visible: next_first, focused_index: next_focus }
      }
    }
    "PageUp" => {
      let next_focus = if cur_focus - page < 0 { 0 } else { cur_focus - page }
      let next_first = if self.first_visible - page < 0 {
        0
      } else {
        self.first_visible - page
      }
      if next_first == self.first_visible && next_focus == self.focused_index {
        self
      } else {
        { ..self, first_visible: next_first, focused_index: next_focus }
      }
    }
    "Home" =>
      if self.first_visible == 0 && self.focused_index == 0 {
        self
      } else {
        { ..self, first_visible: 0, focused_index: 0 }
      }
    "End" => {
      let max_top = if self.total > page { self.total - page } else { 0 }
      if self.first_visible == max_top && self.focused_index == last_idx {
        self
      } else {
        { ..self, first_visible: max_top, focused_index: last_idx }
      }
    }
    "ArrowDown" => {
      let next_focus = if cur_focus < last_idx {
        cur_focus + 1
      } else {
        last_idx
      }
      let next_first = if next_focus >= self.first_visible + page {
        next_focus - page + 1
      } else {
        self.first_visible
      }
      if next_first == self.first_visible && next_focus == self.focused_index {
        self
      } else {
        { ..self, first_visible: next_first, focused_index: next_focus }
      }
    }
    "ArrowUp" => {
      let next_focus = if cur_focus > 0 { cur_focus - 1 } else { 0 }
      let next_first = if next_focus < self.first_visible {
        next_focus
      } else {
        self.first_visible
      }
      if next_first == self.first_visible && next_focus == self.focused_index {
        self
      } else {
        { ..self, first_visible: next_first, focused_index: next_focus }
      }
    }
    _ => self
  }
}

///|
/// Emits WAI-ARIA list container attributes (`role="list"`).
pub fn VirtualListState::list_attrs(
  self : VirtualListState,
) -> Array[(String, String)] {
  [("id", self.id), ("role", "list"), ("tabindex", "0")]
}

///|
/// Emits WAI-ARIA virtual item attributes (`role="listitem"`, `aria-setsize`, `aria-posinset`)
/// (`SWB-018`, `SWB-028`).
pub fn VirtualListState::item_attrs(
  self : VirtualListState,
  index : Int,
) -> Array[(String, String)] {
  [
    ("id", self.id + "-item-" + index.to_string()),
    ("role", "listitem"),
    ("aria-setsize", self.total.to_string()),
    ("aria-posinset", (index + 1).to_string()),
    ("data-index", index.to_string()),
    ("tabindex", if index == self.focused_index { "0" } else { "-1" }),
  ]
}
