///|
/// Headless accessible `Dialog` state machine with WAI-ARIA attributes, Escape dismissal,
/// opener/fallback focus restoration, and `@web.ModalStack` integration (`SWB-018`, `SWB-028`).

///|
#derive(Eq, Debug)
pub(all) struct DialogState {
  id : String
  labelled_by : String
  described_by : String?
  open : Bool
  opener_ref : String?
  fallback_ref : String?
  initial_focus_ref : String?
}

///|
#derive(Eq, Debug)
pub(all) struct DialogTransition {
  state : DialogState
  focus_target : String?
  closed_via_escape : Bool
  changed : Bool
}

///|
pub fn DialogState::new(
  id : String,
  labelled_by : String,
  described_by~ : String? = None,
  opener_ref~ : String? = None,
  fallback_ref~ : String? = None,
  initial_focus_ref~ : String? = None,
) -> DialogState {
  {
    id,
    labelled_by,
    described_by,
    open: false,
    opener_ref,
    fallback_ref,
    initial_focus_ref,
  }
}

///|
pub fn DialogState::is_open(self : DialogState) -> Bool {
  self.open
}

///|
/// Opens the dialog, recording an optional `opener_ref` and targeting `initial_focus_ref`
/// (falling back to the dialog element ID itself).
pub fn DialogState::open_dialog(
  self : DialogState,
  opener_ref~ : String? = None,
) -> DialogTransition {
  let next_opener = match opener_ref {
    Some(_) => opener_ref
    None => self.opener_ref
  }
  let target = match self.initial_focus_ref {
    Some(r) => Some(r)
    None => Some(self.id)
  }
  let next_state = { ..self, open: true, opener_ref: next_opener }
  {
    state: next_state,
    focus_target: target,
    closed_via_escape: false,
    changed: !self.open,
  }
}

///|
/// Closes the dialog and resolves the focus restoration target (`opener_ref`, then `fallback_ref`).
pub fn DialogState::close_dialog(self : DialogState) -> DialogTransition {
  if !self.open {
    return {
      state: self,
      focus_target: None,
      closed_via_escape: false,
      changed: false,
    }
  }
  let restore = match self.opener_ref {
    Some(r) => Some(r)
    None => self.fallback_ref
  }
  {
    state: { ..self, open: false },
    focus_target: restore,
    closed_via_escape: false,
    changed: true,
  }
}

///|
/// Handles keyboard events on the dialog: `Escape` dismisses an open dialog and restores
/// focus to `opener_ref` or `fallback_ref` (`SWB-028`).
pub fn DialogState::handle_key(
  self : DialogState,
  key : @web.KeyPayload,
) -> DialogTransition {
  if !self.open || key.composing {
    return {
      state: self,
      focus_target: None,
      closed_via_escape: false,
      changed: false,
    }
  }
  if key.key == "Escape" {
    let closed = self.close_dialog()
    { ..closed, closed_via_escape: true }
  } else {
    {
      state: self,
      focus_target: None,
      closed_via_escape: false,
      changed: false,
    }
  }
}

///|
/// Emits required WAI-ARIA dialog attributes (`role="dialog"`, `aria-modal="true"`,
/// `aria-labelledby`, optional `aria-describedby`) (`SWB-018`, `SWB-028`).
pub fn DialogState::dialog_attrs(
  self : DialogState,
) -> Array[(String, String)] {
  let attrs : Array[(String, String)] = [
    ("id", self.id),
    ("role", "dialog"),
    ("aria-modal", "true"),
    ("aria-labelledby", self.labelled_by),
    ("tabindex", "-1"),
    ("data-state", if self.open { "open" } else { "closed" }),
  ]
  match self.described_by {
    Some(d) => attrs.push(("aria-describedby", d))
    None => ()
  }
  attrs
}

///|
/// Converts a `DialogTransition`'s focus restoration target into a post-commit TEA `Command`.
pub fn[Msg] DialogTransition::focus_command(
  self : DialogTransition,
) -> @web.Command[Msg] {
  match self.focus_target {
    Some(ref_id) => @web.Command::focus(ref_id)
    None => @web.Command::none()
  }
}

///|
/// Synchronizes opening a modal `<dialog>` against `@web.ModalStack` and a live `Host`
/// (`TestHost` or `BrowserHost`) (`SWB-010`, `SWB-028`).
/// Rolls back `modals` and returns `Err(ShowModalFailed(_))` if `host.show_modal` fails,
/// captures live `host.focused_node()` when `opener` is `None`, and attaches exact-once
/// native `cancel`/`close` synchronization listeners invoking `on_native_close`.
pub fn[H : @web.Host] DialogState::sync_open_with_host(
  self : DialogState,
  modals : @web.ModalStack,
  host : H,
  dialog_node : @web.NodeId,
  opener~ : @web.NodeId? = None,
  fallback~ : @web.NodeId? = None,
  on_native_close~ : (@web.NodeId?) -> Unit = fn(_) { () },
) -> Result[DialogState, @web.ModalError] {
  match
    modals.open_dialog_with_host(
      self.id,
      host,
      dialog_node,
      opener~,
      fallback~,
      on_close=on_native_close,
    ) {
    Ok(_) => Ok({ ..self, open: true })
    Err(e) => Err(e)
  }
}

///|
/// Synchronizes closing a modal `<dialog>` against `@web.ModalStack` and a live `Host`,
/// closing the top-layer `<dialog>` and restoring focus to the connected opener or fallback
/// (`SWB-010`, `SWB-028`).
pub fn[H : @web.Host] DialogState::sync_close_with_host(
  self : DialogState,
  modals : @web.ModalStack,
  host : H,
) -> Result[(DialogState, @web.NodeId?), @web.ModalError] {
  match modals.close_and_restore(self.id, host) {
    Ok(restored) => Ok(({ ..self, open: false }, restored))
    Err(e) => Err(e)
  }
}
