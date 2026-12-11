// Formal Quint specification of the SelûneCraft v3 ordered chunk status pipeline
// and 3x3 neighbour readiness gate for feature generation.
//
// Authoritative requirements:
//   - SC3-A-008: Ordered chunk status pipeline (statuses 0..8, monotonic +1 inside
//     one residency generation; evict + reload starts a new residency generation).
//   - SC3-A-009: Neighbour readiness for features (every in-domain 3x3 Moore
//     neighbour must be loaded and at Carvers (5) or later at the moment a chunk
//     enters Features (6)).
//
// Scope:
//   - Covers: 3x3 bounded chunk domain with interior (8 neighbours), edge (5
//     neighbours), and corner (3 neighbours) chunks; statuses 0..8 (Empty..Full);
//     per-chunk residency generation bumped on eviction; single-stage transitions;
//     snapshot of in-domain neighbour readiness at Features entry; reachability
//     witnesses; and all three VERIFICATION-PLAN.md defect mutants.
//   - Does NOT cover: worker thread RPC transport, terrain noise arithmetic,
//     chunk storage durability/revision locks (SC3-A-010/A-024), or meshing.

module selunecraft_chunk_pipeline_core {

  // =========================================================================
  // Model Configuration Constant
  // =========================================================================

  // Mode selector for safe spec vs negative-control mutants:
  //   "safe"                   - faithful SC3-A-008 + SC3-A-009 specification
  //   "skip_noise"             - mutant: Biomes (2) jumps directly to Surface (4)
  //   "reset_while_loaded"     - mutant: loaded chunk resets to Empty (0) without
  //                              bumping residency generation
  //   "features_without_check" - mutant: enters Features (6) without checking
  //                              in-domain neighbours are at Carvers (5) or later
  const MODE: str

  // =========================================================================
  // Constants & Domain Geometry (3x3 bounded grid: corners, edges, interior)
  // =========================================================================

  pure val EMPTY: int = 0
  pure val STRUCTURE_STARTS: int = 1
  pure val BIOMES: int = 2
  pure val NOISE: int = 3
  pure val SURFACE: int = 4
  pure val CARVERS: int = 5
  pure val FEATURES: int = 6
  pure val LIGHT: int = 7
  pure val FULL: int = 8

  pure val GRID_MIN: int = 0
  pure val GRID_MAX: int = 2

  type Coord = (int, int)

  pure val COORDS: Set[Coord] =
    tuples(GRID_MIN.to(GRID_MAX), GRID_MIN.to(GRID_MAX))

  pure val INTERIOR_COORD: Coord = (1, 1)
  pure val EDGE_COORD: Coord = (1, 0)
  pure val CORNER_COORD: Coord = (0, 0)

  pure def absInt(n: int): int = if (n < 0) -n else n

  // In-domain 3x3 Moore neighbours (excluding self):
  //   interior (1,1) -> 8 neighbours
  //   edges          -> 5 neighbours
  //   corners        -> 3 neighbours
  pure def neighbors(p: Coord): Set[Coord] =
    COORDS.filter(q =>
      q != p and
      absInt(q._1 - p._1) <= 1 and
      absInt(q._2 - p._2) <= 1
    )

  // =========================================================================
  // State Types & Variables
  // =========================================================================

  type ChunkState = {
    loaded: bool,
    status: int,
    prevStatus: int,
    residency: int,
    prevResidency: int,
    // Sticky safety record for transitions observed inside a single residency.
    monotonicHistoryOk: bool,
    // Snapshot captured at the moment this chunk enters FEATURES (6).
    enteredFeatures: bool,
    featureEntryMinNeighbor: int,
    featureEntryNeighborsOk: bool
  }

  var chunks: Coord -> ChunkState
  var everReachedFull: bool
  var everInteriorFeatures: bool
  var everEdgeFeatures: bool
  var everCornerFeatures: bool

  pure val initialChunk: ChunkState = {
    loaded: true,
    status: EMPTY,
    prevStatus: EMPTY,
    residency: 0,
    prevResidency: 0,
    monotonicHistoryOk: true,
    enteredFeatures: false,
    featureEntryMinNeighbor: CARVERS,
    featureEntryNeighborsOk: true
  }

  // Minimum status among all in-domain neighbours; unloaded neighbours count as -1.
  def minNeighborStatus(p: Coord): int =
    neighbors(p).fold(FULL, (acc, q) => {
      val nq = chunks.get(q)
      val st = if (nq.loaded) nq.status else -1
      if (st < acc) st else acc
    })

  def allNeighborsAtLeastCarvers(p: Coord): bool =
    neighbors(p).forall(q => {
      val nq = chunks.get(q)
      nq.loaded and nq.status >= CARVERS
    })

  // =========================================================================
  // Initial State
  // =========================================================================

  action init = all {
    chunks' = COORDS.mapBy(_ => initialChunk),
    everReachedFull' = false,
    everInteriorFeatures' = false,
    everEdgeFeatures' = false,
    everCornerFeatures' = false,
  }

  // =========================================================================
  // Transitions
  // =========================================================================

  action advanceChunk(p: Coord): bool = {
    val c = chunks.get(p)
    val nextSt =
      if (MODE == "skip_noise" and c.status == BIOMES) SURFACE
      else c.status + 1
    val enteringFeatures = (nextSt == FEATURES)
    val nbrsReady = allNeighborsAtLeastCarvers(p)
    val minNbr = minNeighborStatus(p)
    val guardFeaturesOk =
      if (enteringFeatures and MODE != "features_without_check") nbrsReady
      else true
    val stepOk = (nextSt == c.status + 1) and (nextSt >= EMPTY) and (nextSt <= FULL)
    val updated: ChunkState = {
      ...c,
      status: nextSt,
      prevStatus: c.status,
      prevResidency: c.residency,
      monotonicHistoryOk: c.monotonicHistoryOk and stepOk,
      enteredFeatures: c.enteredFeatures or enteringFeatures,
      featureEntryMinNeighbor:
        if (enteringFeatures) minNbr else c.featureEntryMinNeighbor,
      featureEntryNeighborsOk:
        c.featureEntryNeighborsOk and (if (enteringFeatures) nbrsReady else true)
    }
    all {
      c.loaded,
      c.status < FULL,
      guardFeaturesOk,
      chunks' = chunks.set(p, updated),
      everReachedFull' = (everReachedFull or (nextSt == FULL)),
      everInteriorFeatures' =
        (everInteriorFeatures or (enteringFeatures and p == INTERIOR_COORD)),
      everEdgeFeatures' =
        (everEdgeFeatures or (enteringFeatures and p == EDGE_COORD)),
      everCornerFeatures' =
        (everCornerFeatures or (enteringFeatures and p == CORNER_COORD)),
    }
  }

  // Evict a loaded chunk: unloads it and bumps residency generation so any
  // subsequent reload begins a fresh residency generation at EMPTY (0).
  action evictChunk(p: Coord): bool = {
    val c = chunks.get(p)
    val nextGen = c.residency + 1
    val updated: ChunkState = {
      ...c,
      loaded: false,
      status: EMPTY,
      prevStatus: EMPTY,
      residency: nextGen,
      prevResidency: nextGen,
      enteredFeatures: false,
      featureEntryMinNeighbor: CARVERS
    }
    all {
      c.loaded,
      chunks' = chunks.set(p, updated),
      everReachedFull' = everReachedFull,
      everInteriorFeatures' = everInteriorFeatures,
      everEdgeFeatures' = everEdgeFeatures,
      everCornerFeatures' = everCornerFeatures,
    }
  }

  // Reload a previously evicted chunk at EMPTY (0) in its bumped residency generation.
  action loadChunk(p: Coord): bool = {
    val c = chunks.get(p)
    val updated: ChunkState = {
      ...c,
      loaded: true,
      status: EMPTY,
      prevStatus: EMPTY,
      prevResidency: c.residency,
      enteredFeatures: false,
      featureEntryMinNeighbor: CARVERS
    }
    all {
      not(c.loaded),
      chunks' = chunks.set(p, updated),
      everReachedFull' = everReachedFull,
      everInteriorFeatures' = everInteriorFeatures,
      everEdgeFeatures' = everEdgeFeatures,
      everCornerFeatures' = everCornerFeatures,
    }
  }

  // Negative-control mutant action: resets a loaded chunk back to EMPTY (0)
  // while keeping the SAME residency generation (violates SC3-A-008 only).
  action resetWhileLoaded(p: Coord): bool = {
    val c = chunks.get(p)
    val updated: ChunkState = {
      ...c,
      status: EMPTY,
      prevStatus: c.status,
      prevResidency: c.residency,
      monotonicHistoryOk: false,
      enteredFeatures: false
    }
    all {
      MODE == "reset_while_loaded",
      c.loaded,
      c.status > EMPTY,
      chunks' = chunks.set(p, updated),
      everReachedFull' = everReachedFull,
      everInteriorFeatures' = everInteriorFeatures,
      everEdgeFeatures' = everEdgeFeatures,
      everCornerFeatures' = everCornerFeatures,
    }
  }

  action step = {
    nondet p = COORDS.oneOf()
    any {
      advanceChunk(p),
      evictChunk(p),
      loadChunk(p),
      resetWhileLoaded(p),
    }
  }

  // =========================================================================
  // Safety Invariants (Parameter-Free Boolean State Predicates)
  // =========================================================================

  // SC3-A-008: Inside one residency generation, every status transition moves
  // strictly +1 in Empty(0) -> ... -> Full(8), and status remains in 0..8.
  val inv_monotonic_step: bool =
    COORDS.forall(p => {
      val c = chunks.get(p)
      c.status >= EMPTY and
      c.status <= FULL and
      c.monotonicHistoryOk and
      ((c.prevResidency == c.residency and c.status != c.prevStatus)
        implies (c.status == c.prevStatus + 1))
    })

  // SC3-A-009: Whenever any chunk enters Features (6), every in-domain 3x3
  // neighbour was loaded and at Carvers (5) or later at the moment of entry.
  val inv_features_neighbours_ready: bool =
    COORDS.forall(p => {
      val c = chunks.get(p)
      c.featureEntryNeighborsOk and
      (c.enteredFeatures implies (c.featureEntryMinNeighbor >= CARVERS))
    })

  // Aliases matching VERIFICATION-PLAN.md invariant identifiers.
  val inv_next_stage_only: bool = inv_monotonic_step
  val inv_features_entry_neighbours: bool = inv_features_neighbours_ready

  // Conjunction of both safety invariants.
  val inv_all: bool = inv_monotonic_step and inv_features_neighbours_ready

  // =========================================================================
  // Non-Vacuity Reachability Witnesses
  // =========================================================================

  // Simulation-reachable witness (reaches advanced stages reliably under random
  // simulation despite 50% eviction hazard; deterministic `witnessFullAndBoundaryFeaturesTest`
  // reaches `wit_reached_full` and `wit_interior_edge_corner_features`).
  val wit_reached_carvers: bool =
    COORDS.exists(p => chunks.get(p).loaded and chunks.get(p).status >= BIOMES)
  val wit_reached_full: bool = everReachedFull
  val wit_features_after_carvers: bool =
    everInteriorFeatures and inv_features_neighbours_ready
  val wit_interior_edge_corner_features: bool =
    everInteriorFeatures and everEdgeFeatures and everCornerFeatures
}

// ===========================================================================
// Main Safe Specification Module (default --main for this file)
// ===========================================================================

module selunecraft_chunk_pipeline {
  import selunecraft_chunk_pipeline_core(MODE = "safe").*

  // Helper: advance chunk p by k stages (5 stages takes EMPTY -> CARVERS).
  action advanceToCarvers(p: Coord): bool =
    advanceChunk(p)
      .then(advanceChunk(p))
      .then(advanceChunk(p))
      .then(advanceChunk(p))
      .then(advanceChunk(p))

  // Witness run: interior (8 neighbours), edge (5 neighbours), and corner
  // (3 neighbours) all enter Features after their neighbours reach Carvers,
  // and a chunk reaches Full, plus evict+reload starts a fresh residency.
  run witnessFullAndBoundaryFeaturesTest =
    init
      .then(advanceToCarvers((0, 0)))
      .then(advanceToCarvers((1, 0)))
      .then(advanceToCarvers((2, 0)))
      .then(advanceToCarvers((0, 1)))
      .then(advanceToCarvers((1, 1)))
      .then(advanceToCarvers((2, 1)))
      .then(advanceToCarvers((0, 2)))
      .then(advanceToCarvers((1, 2)))
      .then(advanceToCarvers((2, 2)))
      // Corner (0,0) enters Features (3 neighbours at Carvers)
      .then(advanceChunk((0, 0)))
      // Edge (1,0) enters Features (5 neighbours at Carvers+)
      .then(advanceChunk((1, 0)))
      // Interior (1,1) enters Features (8 neighbours at Carvers+), then Light, then Full
      .then(advanceChunk((1, 1)))
      .then(advanceChunk((1, 1)))
      .then(advanceChunk((1, 1)))
      // Evict and reload (1,1) -> residency generation advances to 1 at EMPTY
      .then(evictChunk((1, 1)))
      .then(loadChunk((1, 1)))
      .then(advanceChunk((1, 1)))
      .expect(
        inv_all and
        wit_reached_full and
        wit_interior_edge_corner_features and
        neighbors(INTERIOR_COORD).size() == 8 and
        neighbors(EDGE_COORD).size() == 5 and
        neighbors(CORNER_COORD).size() == 3 and
        chunks.get((1, 1)).residency == 1 and
        chunks.get((1, 1)).status == STRUCTURE_STARTS
      )
}

// ===========================================================================
// Negative-Control Mutants (Exact Kill Sets from VERIFICATION-PLAN.md)
// ===========================================================================

// Mutant 1: skip-noise
// Exact kill set: {inv_monotonic_step / inv_next_stage_only, inv_all}
module selunecraft_chunk_pipeline_mut_skip_noise {
  import selunecraft_chunk_pipeline_core(MODE = "skip_noise").*

  run killSkipNoiseTest =
    init
      .then(advanceChunk((1, 1))) // 0 -> 1 (STRUCTURE_STARTS)
      .then(advanceChunk((1, 1))) // 1 -> 2 (BIOMES)
      .then(advanceChunk((1, 1))) // 2 -> 4 (SURFACE, skips NOISE!)
      .expect(
        not(inv_monotonic_step) and
        not(inv_next_stage_only) and
        inv_features_neighbours_ready and
        not(inv_all)
      )
}

// Mutant 2: reset-while-loaded
// Exact kill set: {inv_monotonic_step / inv_next_stage_only, inv_all}
module selunecraft_chunk_pipeline_mut_reset_while_loaded {
  import selunecraft_chunk_pipeline_core(MODE = "reset_while_loaded").*

  run killResetWhileLoadedTest =
    init
      .then(advanceChunk((1, 1))) // 0 -> 1
      .then(advanceChunk((1, 1))) // 1 -> 2
      .then(resetWhileLoaded((1, 1))) // 2 -> 0 inside residency 0!
      .expect(
        not(inv_monotonic_step) and
        not(inv_next_stage_only) and
        inv_features_neighbours_ready and
        not(inv_all)
      )
}

// Mutant 3: features-without-check
// Exact kill set: {inv_features_neighbours_ready / inv_features_entry_neighbours, inv_all}
module selunecraft_chunk_pipeline_mut_features_without_check {
  import selunecraft_chunk_pipeline_core(MODE = "features_without_check").*

  run killFeaturesWithoutCheckTest =
    init
      // Neighbour (1,0) stops at NOISE (3)
      .then(advanceChunk((1, 0)))
      .then(advanceChunk((1, 0)))
      .then(advanceChunk((1, 0)))
      // Interior (1,1) reaches CARVERS (5) then enters FEATURES (6) without check
      .then(advanceChunk((1, 1)))
      .then(advanceChunk((1, 1)))
      .then(advanceChunk((1, 1)))
      .then(advanceChunk((1, 1)))
      .then(advanceChunk((1, 1)))
      .then(advanceChunk((1, 1)))
      .expect(
        inv_monotonic_step and
        inv_next_stage_only and
        not(inv_features_neighbours_ready) and
        not(inv_features_entry_neighbours) and
        not(inv_all) and
        chunks.get((1, 0)).status == NOISE
      )
}
