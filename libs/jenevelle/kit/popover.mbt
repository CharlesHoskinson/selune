///|
/// Headless accessible `Popover` state machine with toggle, Escape and outside-click
/// dismissal, WAI-ARIA attributes, and top-layer commit ordering (`SWB-018`, `SWB-028`).

///|
#derive(Eq, Debug)
pub(all) struct PopoverState {
  id : String
  trigger_id : String
  open : Bool
  has_popup : String
}

///|
#derive(Eq, Debug)
pub(all) struct PopoverTransition {
  state : PopoverState
  focus_target : String?
  dismissed : Bool
}

///|
pub fn PopoverState::new(
  id : String,
  trigger_id : String,
  has_popup~ : String = "dialog",
) -> PopoverState {
  { id, trigger_id, open: false, has_popup }
}

///|
pub fn PopoverState::is_open(self : PopoverState) -> Bool {
  self.open
}

///|
pub fn PopoverState::open_popover(self : PopoverState) -> PopoverState {
  { ..self, open: true }
}

///|
pub fn PopoverState::close_popover(self : PopoverState) -> PopoverState {
  { ..self, open: false }
}

///|
pub fn PopoverState::toggle(self : PopoverState) -> PopoverState {
  { ..self, open: !self.open }
}

///|
/// Dismisses an open popover on `Escape` and returns focus to its trigger (`SWB-028`).
pub fn PopoverState::handle_key(
  self : PopoverState,
  key : @web.KeyPayload,
) -> PopoverTransition {
  if self.open && !key.composing && key.key == "Escape" {
    {
      state: { ..self, open: false },
      focus_target: Some(self.trigger_id),
      dismissed: true,
    }
  } else {
    { state: self, focus_target: None, dismissed: false }
  }
}

///|
/// Dismisses an open popover on an outside pointer click (`SWB-028`).
pub fn PopoverState::handle_outside_click(
  self : PopoverState,
  clicked_inside : Bool,
) -> PopoverTransition {
  if self.open && !clicked_inside {
    {
      state: { ..self, open: false },
      focus_target: None,
      dismissed: true,
    }
  } else {
    { state: self, focus_target: None, dismissed: false }
  }
}

///|
/// Emits WAI-ARIA attributes for the popover trigger (`aria-expanded`, `aria-haspopup`,
/// `aria-controls`) (`SWB-018`, `SWB-028`).
pub fn PopoverState::trigger_attrs(
  self : PopoverState,
) -> Array[(String, String)] {
  [
    ("id", self.trigger_id),
    ("aria-expanded", if self.open { "true" } else { "false" }),
    ("aria-haspopup", self.has_popup),
    ("aria-controls", self.id),
  ]
}

///|
/// Emits WAI-ARIA and popover attributes for the popover content container (`SWB-018`, `SWB-028`).
pub fn PopoverState::content_attrs(
  self : PopoverState,
) -> Array[(String, String)] {
  [
    ("id", self.id),
    ("popover", "manual"),
    ("aria-hidden", if self.open { "false" } else { "true" }),
    ("data-state", if self.open { "open" } else { "closed" }),
  ]
}

///|
/// Commits top-layer modal `<dialog>` elements strictly BEFORE popovers (`SWB-010`, `SWB-028`).
pub fn[H : @web.Host] commit_top_layer_order(
  host : H,
  modals : Array[@web.NodeId],
  popovers : Array[@web.NodeId],
) -> Result[Unit, @web.HostError] {
  @web.commit_top_layer(host, modals, popovers)
}
