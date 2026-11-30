///|
/// Headless accessible `Toast` FIFO bounded queue with auto-dismiss via `@web.ClockPort`
/// or deterministic `tick`, focus/hover pause-resume, manual dismiss, and WAI-ARIA live
/// region attributes (`role="status"` / `"alert"`, `aria-live="polite"` / `"assertive"`)
/// (`SWB-018`, `SWB-028`).

///|
#derive(Eq, Debug)
pub(all) enum ToastSeverity {
  Info
  Success
  Warning
  Error
}

///|
#derive(Eq, Debug)
pub(all) struct ToastItem {
  id : String
  message : String
  severity : ToastSeverity
  duration_ms : Int
  mut remaining_ms : Int
  mut paused : Bool
}

///|
pub struct ToastQueue {
  max_visible : Int
  items : Array[ToastItem]
  mut next_seq : Int
  mut next_gen : Int
  item_gens : Map[String, Int]
  timer_ids : Map[String, Int]
  priv timer_cancels : Map[String, () -> Unit]
}

///|
pub fn ToastQueue::new(max_visible~ : Int = 5) -> ToastQueue {
  let cap = if max_visible < 1 { 1 } else { max_visible }
  {
    max_visible: cap,
    items: [],
    next_seq: 1,
    next_gen: 0,
    item_gens: Map([]),
    timer_ids: Map([]),
    timer_cancels: Map([]),
  }
}

///|
fn ToastQueue::cancel_timer_internal(self : ToastQueue, id : String) -> Unit {
  match self.timer_cancels.get(id) {
    Some(cancel_fn) => {
      self.timer_cancels.remove(id)
      self.timer_ids.remove(id)
      cancel_fn()
    }
    None => self.timer_ids.remove(id)
  }
}

///|
pub fn ToastQueue::len(self : ToastQueue) -> Int {
  self.items.length()
}

///|
pub fn ToastQueue::items(self : ToastQueue) -> Array[ToastItem] {
  self.items
}

///|
pub fn ToastQueue::get(self : ToastQueue, id : String) -> ToastItem? {
  for item in self.items {
    if item.id == id {
      return Some(item)
    }
  }
  None
}

///|
/// Enqueues a toast in FIFO order, evicting the oldest entry if the queue is at `max_visible`.
pub fn ToastQueue::push(
  self : ToastQueue,
  message : String,
  severity~ : ToastSeverity = Info,
  duration_ms~ : Int = 4000,
  id~ : String? = None,
) -> ToastItem {
  let resolved_id = match id {
    Some(custom) => custom
    None => {
      let seq = self.next_seq
      self.next_seq += 1
      "toast-" + seq.to_string()
    }
  }
  let dur = if duration_ms < 0 { 0 } else { duration_ms }
  // If an existing item already occupies `resolved_id`, cancel its timer and replace it cleanly
  for i = 0; i < self.items.length(); i = i + 1 {
    if self.items[i].id == resolved_id {
      let _ = self.items.remove(i)
      self.cancel_timer_internal(resolved_id)
      self.item_gens.remove(resolved_id)
      break
    }
  }
  if self.items.length() >= self.max_visible {
    let evicted = self.items.remove(0)
    self.cancel_timer_internal(evicted.id)
    self.item_gens.remove(evicted.id)
  }
  self.next_gen += 1
  let gen = self.next_gen
  self.item_gens[resolved_id] = gen
  let item : ToastItem = {
    id: resolved_id,
    message,
    severity,
    duration_ms: dur,
    remaining_ms: dur,
    paused: false,
  }
  self.items.push(item)
  item
}

///|
/// Manually dismisses a toast by ID and cancels any active auto-dismiss timer (`SWB-028`).
pub fn ToastQueue::dismiss(self : ToastQueue, id : String) -> Bool {
  self.cancel_timer_internal(id)
  self.item_gens.remove(id)
  for i = 0; i < self.items.length(); i = i + 1 {
    if self.items[i].id == id {
      let _ = self.items.remove(i)
      return true
    }
  }
  false
}

///|
/// Pauses auto-dismiss for a toast (e.g., on focus or hover) (`SWB-028`).
pub fn ToastQueue::pause(self : ToastQueue, id : String) -> Bool {
  for item in self.items {
    if item.id == id {
      item.paused = true
      return true
    }
  }
  false
}

///|
/// Resumes auto-dismiss for a toast (e.g., on blur or pointer leave) (`SWB-028`).
pub fn ToastQueue::resume_toast(self : ToastQueue, id : String) -> Bool {
  for item in self.items {
    if item.id == id {
      item.paused = false
      return true
    }
  }
  false
}

///|
/// Advances all unpaused timed toasts by `elapsed_ms`, dismissing expired ones FIFO
/// and returning their dismissed IDs.
pub fn ToastQueue::tick(self : ToastQueue, elapsed_ms : Int) -> Array[String] {
  if elapsed_ms <= 0 {
    return []
  }
  let dismissed : Array[String] = []
  let mut i = 0
  while i < self.items.length() {
    let item = self.items[i]
    if item.duration_ms > 0 && !item.paused {
      let next_rem = item.remaining_ms - elapsed_ms
      if next_rem <= 0 {
        let removed = self.items.remove(i)
        self.cancel_timer_internal(removed.id)
        self.item_gens.remove(removed.id)
        dismissed.push(removed.id)
        continue
      } else {
        item.remaining_ms = next_rem
      }
    }
    i += 1
  }
  dismissed
}

///|
/// Schedules auto-dismiss for `id` on a `@web.ClockPort`, cancelling any prior timer
/// for that toast and binding the callback strictly to the toast's monotonic generation
/// so a stale callback can never dismiss a replacement toast reusing the same ID.
/// Returns `None` if the toast is absent, paused, or sticky (`duration_ms == 0`).
pub fn[C : @web.ClockPort] ToastQueue::schedule_dismiss(
  self : ToastQueue,
  clock : C,
  id : String,
  on_dismiss : (String) -> Unit,
) -> Int? {
  self.cancel_timer(clock, id)
  let item = match self.get(id) {
    Some(it) => it
    None => return None
  }
  if item.paused || item.duration_ms <= 0 || item.remaining_ms <= 0 {
    return None
  }
  let expected_gen = match self.item_gens.get(id) {
    Some(g) => g
    None => return None
  }
  let tid = clock.set_timeout(item.remaining_ms, fn() {
    if self.item_gens.get(id) != Some(expected_gen) {
      return
    }
    match self.get(id) {
      Some(cur) =>
        if !cur.paused {
          ignore(self.dismiss(id))
          on_dismiss(id)
        }
      None => ()
    }
  })
  self.timer_ids[id] = tid
  self.timer_cancels[id] = fn() { clock.clear_timeout(tid) }
  Some(tid)
}

///|
/// Cancels any active `@web.ClockPort` auto-dismiss timer for `id` (e.g., when pausing on hover/focus).
pub fn[C : @web.ClockPort] ToastQueue::cancel_timer(
  self : ToastQueue,
  clock : C,
  id : String,
) -> Unit {
  match self.timer_ids.get(id) {
    Some(tid) => {
      self.timer_ids.remove(id)
      self.timer_cancels.remove(id)
      clock.clear_timeout(tid)
    }
    None => self.cancel_timer_internal(id)
  }
}

///|
/// Emits WAI-ARIA live-region attributes for a toast item (`role="status"`/`"alert"`,
/// `aria-live="polite"`/`"assertive"`, `aria-atomic="true"`) (`SWB-018`, `SWB-028`).
pub fn toast_attrs(item : ToastItem) -> Array[(String, String)] {
  let assertive = match item.severity {
    Warning | Error => true
    Info | Success => false
  }
  [
    ("id", item.id),
    ("role", if assertive { "alert" } else { "status" }),
    ("aria-live", if assertive { "assertive" } else { "polite" }),
    ("aria-atomic", "true"),
    ("data-paused", if item.paused { "true" } else { "false" }),
  ]
}
