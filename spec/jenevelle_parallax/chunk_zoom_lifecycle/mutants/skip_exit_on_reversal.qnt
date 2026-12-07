// Jenevelle 2D Parallax L1 Model: Chunk Recycling Lifecycle & Zoom-Adjusted Coverage
// Source obligations: SWBP-016, SWBP-017, SWBP-018, SWBP-021, SWBP-024, SWBP-044
// Bounded profile derived from SpriteCook fixture:
//   VIEW_W = 320, CHUNK_W = 64, AHEAD = 2, zoom_half in {1 (0.5x), 2 (1.0x), 4 (2.0x)}
//   max_visible_width = 640 -> MAX_CAP = ceil(640 / 64) + 1 + 2 * 2 = 15

module chunk_zoom_lifecycle {
  pure val VIEW_W : int = 320
  pure val CHUNK_W : int = 64
  pure val AHEAD : int = 2
  pure val MAX_CAP : int = 15

  pure def floor_div(x: int, p: int): int =
    if (x >= 0) x / p
    else if (x % p == 0) x / p
    else (x / p) - 1

  pure def expected_vis_w(z_half: int): int =
    (VIEW_W * 2) / z_half

  pure def range_set(lo: int, hi: int): Set[int] =
    if (lo <= hi) lo.to(hi) else Set()

  pure def abs_int(x: int): int =
    if (x < 0) -x else x

  var cam_left : int
  var zoom_half : int
  var vis_w : int
  var win_first : int
  var win_last : int
  var live_slots : Set[int]
  var last_step_allocs : int
  var phase : str
  var initial_slots : Set[int]
  var outbound_live_ids : Set[int]
  var next_id : int
  var slot_ids : int -> int
  var saw_neg_or_boundary : bool
  var saw_disjoint_jump : bool
  var saw_forward : bool
  var saw_forward_then_reverse : bool
  var saw_returned_with_outbound : bool
  var saw_zoom_widened : bool

  action init = {
    val vw = expected_vis_w(2)
    val f0 = floor_div(0, CHUNK_W) - AHEAD
    val l0 = floor_div(0 + vw, CHUNK_W) + AHEAD
    val s0 = range_set(f0, l0)
    all {
      cam_left' = 0,
      zoom_half' = 2,
      vis_w' = vw,
      win_first' = f0,
      win_last' = l0,
      live_slots' = s0,
      last_step_allocs' = size(s0),
      phase' = "init",
      initial_slots' = s0,
      outbound_live_ids' = Set(),
      next_id' = 100,
      slot_ids' = s0.mapBy(k => k + 50),
      saw_neg_or_boundary' = false,
      saw_disjoint_jump' = false,
      saw_forward' = false,
      saw_forward_then_reverse' = false,
      saw_returned_with_outbound' = false,
      saw_zoom_widened' = false,
    }
  }

  // Move to a negative or exact boundary origin (witnesses SWBP-016)
  action step_negative_boundary = all {
    zoom_half == 2,
    phase == "init",
    val new_left = -64
    val new_vw = expected_vis_w(zoom_half)
    val nf = floor_div(new_left, CHUNK_W) - AHEAD
    val nl = floor_div(new_left + new_vw, CHUNK_W) + AHEAD
    val ns = range_set(nf, nl)
    val entering = ns.exclude(live_slots)
    val allocs = size(entering)
    val new_ids = ns.mapBy(k => if (live_slots.contains(k)) slot_ids.get(k) else next_id + (k - nf))
    all {
      cam_left' = new_left,
      zoom_half' = zoom_half,
      vis_w' = new_vw,
      win_first' = nf,
      win_last' = nl,
      live_slots' = ns,
      last_step_allocs' = allocs,
      phase' = "outbound",
      initial_slots' = initial_slots,
      outbound_live_ids' = outbound_live_ids.union(entering.map(k => next_id + (k - nf))),
      next_id' = next_id + 32,
      slot_ids' = new_ids,
      saw_neg_or_boundary' = true,
      saw_disjoint_jump' = saw_disjoint_jump,
      saw_forward' = saw_forward,
      saw_forward_then_reverse' = saw_forward_then_reverse,
      saw_returned_with_outbound' = saw_returned_with_outbound,
      saw_zoom_widened' = saw_zoom_widened,
    }
  }

  // Forward move across a chunk boundary (+64 px)
  action step_forward = all {
    zoom_half == 2,
    cam_left < 192,
    val new_left = cam_left + 64
    val new_vw = expected_vis_w(zoom_half)
    val nf = floor_div(new_left, CHUNK_W) - AHEAD
    val nl = floor_div(new_left + new_vw, CHUNK_W) + AHEAD
    val ns = range_set(nf, nl)
    val entering = ns.exclude(live_slots)
    val exiting = live_slots.exclude(ns)
    val freed_ids = exiting.map(k => slot_ids.get(k))
    val new_ids = ns.mapBy(k => if (live_slots.contains(k)) slot_ids.get(k) else next_id + (k - nf))
    val added_ids = entering.map(k => next_id + (k - nf))
    all {
      cam_left' = new_left,
      zoom_half' = zoom_half,
      vis_w' = new_vw,
      win_first' = nf,
      win_last' = nl,
      live_slots' = ns,
      last_step_allocs' = size(entering),
      phase' = "outbound",
      initial_slots' = initial_slots,
      outbound_live_ids' = outbound_live_ids.exclude(freed_ids).union(added_ids),
      next_id' = next_id + 32,
      slot_ids' = new_ids,
      saw_neg_or_boundary' = saw_neg_or_boundary,
      saw_disjoint_jump' = saw_disjoint_jump,
      saw_forward' = true,
      saw_forward_then_reverse' = saw_forward_then_reverse,
      saw_returned_with_outbound' = saw_returned_with_outbound,
      saw_zoom_widened' = saw_zoom_widened,
    }
  }

  // Reverse move across a chunk boundary (-64 px) while remaining > 0
  action step_reverse_mid = all {
    zoom_half == 2,
    phase == "outbound",
    cam_left >= 128,
    val new_left = cam_left - 64
    val new_vw = expected_vis_w(zoom_half)
    val nf = floor_div(new_left, CHUNK_W) - AHEAD
    val nl = floor_div(new_left + new_vw, CHUNK_W) + AHEAD
    val ns = range_set(nf, nl)
    val entering = ns.exclude(live_slots)
    val exiting = live_slots.exclude(ns)
    val freed_ids = exiting.map(k => slot_ids.get(k))
    val new_ids = ns.union(Set(nl + 1)).mapBy(k => if (live_slots.contains(k)) slot_ids.get(k) else next_id + (k - nf))
    val added_ids = entering.map(k => next_id + (k - nf))
    all {
      cam_left' = new_left,
      zoom_half' = zoom_half,
      vis_w' = new_vw,
      win_first' = nf,
      win_last' = nl,
      live_slots' = ns.union(Set(nl + 1)),
      last_step_allocs' = size(entering),
      phase' = "outbound",
      initial_slots' = initial_slots,
      outbound_live_ids' = outbound_live_ids.exclude(freed_ids).union(added_ids),
      next_id' = next_id + 32,
      slot_ids' = new_ids,
      saw_neg_or_boundary' = saw_neg_or_boundary,
      saw_disjoint_jump' = saw_disjoint_jump,
      saw_forward' = saw_forward,
      saw_forward_then_reverse' = saw_forward,
      saw_returned_with_outbound' = saw_returned_with_outbound,
      saw_zoom_widened' = saw_zoom_widened,
    }
  }

  // Disjoint teleport jump whose intervening indices exceed MAX_CAP (witnesses SWBP-017)
  action step_disjoint_jump = all {
    zoom_half == 2,
    cam_left <= 192,
    val new_left = 1280
    val new_vw = expected_vis_w(zoom_half)
    val nf = floor_div(new_left, CHUNK_W) - AHEAD
    val nl = floor_div(new_left + new_vw, CHUNK_W) + AHEAD
    val ns = range_set(nf, nl)
    val entering = ns.exclude(live_slots)
    val exiting = live_slots.exclude(ns)
    val freed_ids = exiting.map(k => slot_ids.get(k))
    val new_ids = ns.mapBy(k => if (live_slots.contains(k)) slot_ids.get(k) else next_id + (k - nf))
    val added_ids = entering.map(k => next_id + (k - nf))
    all {
      cam_left' = new_left,
      zoom_half' = zoom_half,
      vis_w' = new_vw,
      win_first' = nf,
      win_last' = nl,
      live_slots' = ns,
      last_step_allocs' = size(entering),
      phase' = "outbound",
      initial_slots' = initial_slots,
      outbound_live_ids' = outbound_live_ids.exclude(freed_ids).union(added_ids),
      next_id' = next_id + 32,
      slot_ids' = new_ids,
      saw_neg_or_boundary' = saw_neg_or_boundary,
      saw_disjoint_jump' = (abs_int(nf - win_first) > MAX_CAP),
      saw_forward' = saw_forward,
      saw_forward_then_reverse' = saw_forward_then_reverse,
      saw_returned_with_outbound' = saw_returned_with_outbound,
      saw_zoom_widened' = saw_zoom_widened,
    }
  }

  // Complete return to origin (0, unity zoom), discharging all outbound allocations (witnesses SWBP-021)
  action step_complete_return = all {
    phase == "outbound",
    size(outbound_live_ids) > 0,
    val new_left = 0
    val new_zoom = 2
    val new_vw = expected_vis_w(new_zoom)
    val nf = floor_div(new_left, CHUNK_W) - AHEAD
    val nl = floor_div(new_left + new_vw, CHUNK_W) + AHEAD
    val ns = range_set(nf, nl)
    val entering = ns.exclude(live_slots)
    val new_ids = ns.mapBy(k => next_id + (k - nf))
    all {
      cam_left' = new_left,
      zoom_half' = new_zoom,
      vis_w' = new_vw,
      win_first' = nf,
      win_last' = nl,
      live_slots' = ns,
      last_step_allocs' = size(entering),
      phase' = "returned",
      initial_slots' = initial_slots,
      outbound_live_ids' = Set(),
      next_id' = next_id + 32,
      slot_ids' = new_ids,
      saw_neg_or_boundary' = saw_neg_or_boundary,
      saw_disjoint_jump' = saw_disjoint_jump,
      saw_forward' = saw_forward,
      saw_forward_then_reverse' = saw_forward_then_reverse,
      saw_returned_with_outbound' = true,
      saw_zoom_widened' = saw_zoom_widened,
    }
  }

  // Zoom out to 0.5x (zoom_half = 1), widening visible interval from 320 to 640 (witnesses SWBP-024)
  action step_zoom_out = all {
    zoom_half != 1,
    val new_zoom = 1
    val new_vw = expected_vis_w(new_zoom)
    val nf = floor_div(cam_left, CHUNK_W) - AHEAD
    val nl = floor_div(cam_left + new_vw, CHUNK_W) + AHEAD
    val ns = range_set(nf, nl)
    val entering = ns.exclude(live_slots)
    val exiting = live_slots.exclude(ns)
    val freed_ids = exiting.map(k => slot_ids.get(k))
    val new_ids = ns.mapBy(k => if (live_slots.contains(k)) slot_ids.get(k) else next_id + (k - nf))
    val added_ids = entering.map(k => next_id + (k - nf))
    all {
      cam_left' = cam_left,
      zoom_half' = new_zoom,
      vis_w' = new_vw,
      win_first' = nf,
      win_last' = nl,
      live_slots' = ns,
      last_step_allocs' = size(entering),
      phase' = if (phase == "returned") "outbound" else phase,
      initial_slots' = initial_slots,
      outbound_live_ids' = outbound_live_ids.exclude(freed_ids).union(added_ids),
      next_id' = next_id + 32,
      slot_ids' = new_ids,
      saw_neg_or_boundary' = saw_neg_or_boundary,
      saw_disjoint_jump' = saw_disjoint_jump,
      saw_forward' = saw_forward,
      saw_forward_then_reverse' = saw_forward_then_reverse,
      saw_returned_with_outbound' = saw_returned_with_outbound,
      saw_zoom_widened' = true,
    }
  }

  // Zoom in to 2.0x (zoom_half = 4), narrowing visible interval to 160
  action step_zoom_in = all {
    zoom_half != 4,
    val new_zoom = 4
    val new_vw = expected_vis_w(new_zoom)
    val nf = floor_div(cam_left, CHUNK_W) - AHEAD
    val nl = floor_div(cam_left + new_vw, CHUNK_W) + AHEAD
    val ns = range_set(nf, nl)
    val entering = ns.exclude(live_slots)
    val exiting = live_slots.exclude(ns)
    val freed_ids = exiting.map(k => slot_ids.get(k))
    val new_ids = ns.mapBy(k => if (live_slots.contains(k)) slot_ids.get(k) else next_id + (k - nf))
    val added_ids = entering.map(k => next_id + (k - nf))
    all {
      cam_left' = cam_left,
      zoom_half' = new_zoom,
      vis_w' = new_vw,
      win_first' = nf,
      win_last' = nl,
      live_slots' = ns,
      last_step_allocs' = size(entering),
      phase' = if (phase == "returned") "outbound" else phase,
      initial_slots' = initial_slots,
      outbound_live_ids' = outbound_live_ids.exclude(freed_ids).union(added_ids),
      next_id' = next_id + 32,
      slot_ids' = new_ids,
      saw_neg_or_boundary' = saw_neg_or_boundary,
      saw_disjoint_jump' = saw_disjoint_jump,
      saw_forward' = saw_forward,
      saw_forward_then_reverse' = saw_forward_then_reverse,
      saw_returned_with_outbound' = saw_returned_with_outbound,
      saw_zoom_widened' = saw_zoom_widened,
    }
  }

  action step = any {
    step_negative_boundary,
    step_forward,
    step_reverse_mid,
    step_disjoint_jump,
    step_complete_return,
    step_zoom_out,
    step_zoom_in,
  }

  // Five source-bound state invariants (SWBP-016, 017, 018, 021, 024)
  val inv_inclusive_window : bool =
    win_first == floor_div(cam_left, CHUNK_W) - AHEAD and
    win_last == floor_div(cam_left + vis_w, CHUNK_W) + AHEAD

  val inv_bounded_live_window : bool =
    size(live_slots) <= MAX_CAP and last_step_allocs <= MAX_CAP

  val inv_bidirectional_live_set : bool =
    live_slots == range_set(win_first, win_last)

  val inv_return_lifetime_balance : bool =
    (phase == "returned") implies (live_slots == initial_slots and size(outbound_live_ids) == 0)

  val inv_zoom_adjusted_coverage : bool =
    vis_w == expected_vis_w(zoom_half) and
    (win_first * CHUNK_W <= cam_left) and
    ((win_last + 1) * CHUNK_W >= cam_left + expected_vis_w(zoom_half))

  val inv_all : bool =
    inv_inclusive_window and
    inv_bounded_live_window and
    inv_bidirectional_live_set and
    inv_return_lifetime_balance and
    inv_zoom_adjusted_coverage

  // Reachability witnesses (check negated invariant to prove reachability)
  val wit_chunk_zoom_lifecycle : bool =
    saw_neg_or_boundary or saw_disjoint_jump or saw_forward_then_reverse or saw_returned_with_outbound or saw_zoom_widened
  val not_wit_inclusive : bool = not(saw_neg_or_boundary and size(live_slots) > 0)
  val not_wit_disjoint_jump : bool = not(saw_disjoint_jump)
  val not_wit_bidirectional : bool = not(saw_forward_then_reverse)
  val not_wit_return_balance : bool = not(saw_returned_with_outbound and phase == "returned")
  val not_wit_zoom_widened : bool = not(saw_zoom_widened and zoom_half == 1)
}
