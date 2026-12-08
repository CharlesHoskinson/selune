// Walzer-MBT real-time engine protocol state machine.
// Covers: (1) polyphony + fade-reserve voice-stealing bound,
// (2) generation-pinned cycle-boundary in-place hot-swap partition,
// (3) zero-delay audio-graph DAG acyclicity guard.
// Out of scope: continuous IEEE-754 filter arithmetic (verified at L2 via moon prove).
module mutant_double_trigger_hotswap {
  pure val MAX_POLY: int = 4
  pure val FADE_RES: int = 2
  pure val MAX_GEN: int = 3

  var active_voices: int
  var fading_voices: int
  var active_gen: int
  var pending_gen: int
  var double_triggered: bool
  var dropped_boundary: bool
  var graph_acyclic: bool
  var swaps_committed: int
  var steals_done: int

  action init = all {
    active_voices' = 0,
    fading_voices' = 0,
    active_gen' = 1,
    pending_gen' = 0,
    double_triggered' = true,
    dropped_boundary' = false,
    graph_acyclic' = true,
    swaps_committed' = 0,
    steals_done' = 0,
  }

  action trigger_note_free = all {
    active_voices < MAX_POLY,
    active_voices' = active_voices + 1,
    fading_voices' = fading_voices,
    active_gen' = active_gen,
    pending_gen' = pending_gen,
    double_triggered' = double_triggered,
    dropped_boundary' = dropped_boundary,
    graph_acyclic' = graph_acyclic,
    swaps_committed' = swaps_committed,
    steals_done' = steals_done,
  }

  action trigger_note_steal = all {
    active_voices == MAX_POLY,
    fading_voices < FADE_RES,
    active_voices' = MAX_POLY,
    fading_voices' = fading_voices + 1,
    active_gen' = active_gen,
    pending_gen' = pending_gen,
    double_triggered' = double_triggered,
    dropped_boundary' = dropped_boundary,
    graph_acyclic' = graph_acyclic,
    swaps_committed' = swaps_committed,
    steals_done' = steals_done + 1,
  }

  action finish_fade = all {
    fading_voices > 0,
    active_voices' = active_voices,
    fading_voices' = fading_voices - 1,
    active_gen' = active_gen,
    pending_gen' = pending_gen,
    double_triggered' = double_triggered,
    dropped_boundary' = dropped_boundary,
    graph_acyclic' = graph_acyclic,
    swaps_committed' = swaps_committed,
    steals_done' = steals_done,
  }

  action release_voice = all {
    active_voices > 0,
    active_voices' = active_voices - 1,
    fading_voices' = fading_voices,
    active_gen' = active_gen,
    pending_gen' = pending_gen,
    double_triggered' = double_triggered,
    dropped_boundary' = dropped_boundary,
    graph_acyclic' = graph_acyclic,
    swaps_committed' = swaps_committed,
    steals_done' = steals_done,
  }

  action stage_hotswap = all {
    pending_gen == 0,
    active_gen < MAX_GEN,
    active_voices' = active_voices,
    fading_voices' = fading_voices,
    active_gen' = active_gen,
    pending_gen' = active_gen + 1,
    double_triggered' = double_triggered,
    dropped_boundary' = dropped_boundary,
    graph_acyclic' = graph_acyclic,
    swaps_committed' = swaps_committed,
    steals_done' = steals_done,
  }

  action commit_hotswap_at_boundary = all {
    pending_gen == active_gen + 1,
    active_voices' = active_voices,
    fading_voices' = fading_voices,
    active_gen' = pending_gen,
    pending_gen' = 0,
    double_triggered' = true,
    dropped_boundary' = false,
    graph_acyclic' = graph_acyclic,
    swaps_committed' = swaps_committed + 1,
    steals_done' = steals_done,
  }

  action reject_cyclic_graph = all {
    active_voices' = active_voices,
    fading_voices' = fading_voices,
    active_gen' = active_gen,
    pending_gen' = pending_gen,
    double_triggered' = double_triggered,
    dropped_boundary' = dropped_boundary,
    graph_acyclic' = graph_acyclic,
    swaps_committed' = swaps_committed,
    steals_done' = steals_done,
  }

  action step = any {
    trigger_note_free,
    trigger_note_steal,
    finish_fade,
    release_voice,
    stage_hotswap,
    commit_hotswap_at_boundary,
    reject_cyclic_graph,
  }

  val inv_polyphony_bound =
    active_voices >= 0 and active_voices <= MAX_POLY and
    fading_voices >= 0 and fading_voices <= FADE_RES and
    active_voices + fading_voices <= MAX_POLY + FADE_RES

  val inv_hotswap_partition =
    not(double_triggered) and not(dropped_boundary) and
    (pending_gen == 0 or pending_gen == active_gen + 1)

  val inv_dag_acyclic = graph_acyclic

  val inv_all = inv_polyphony_bound and inv_hotswap_partition and inv_dag_acyclic

  val wit_full_lifecycle =
    steals_done >= 1 and swaps_committed >= 1 and graph_acyclic

  run lifecycleTest =
    init
      .then(trigger_note_free)
      .then(trigger_note_free)
      .then(trigger_note_free)
      .then(trigger_note_free)
      .then(trigger_note_steal)
      .then(stage_hotswap)
      .then(commit_hotswap_at_boundary)
      .expect(wit_full_lifecycle)
}
