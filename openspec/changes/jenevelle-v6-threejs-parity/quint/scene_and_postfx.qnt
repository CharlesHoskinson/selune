// Jenevelle v6 L1/L3m Quint Models: Scene Graph, LOD Selection, and Post-FX Graph Admission
// Covers: SWB6-001 (L3m), SWB6-007 (L1), SWB6-055 (L3m)

module scene_and_postfx_core {
  // =========================================================================
  // SWB6-001: Atomic scene graph edit rejection
  // =========================================================================
  pure val SCENE_NODES: Set[int] = Set(0, 1, 2, 3)

  type GraphEdit =
    | MoveNode({ node: int, delta: int })
    | ReparentNode({ node: int, newParent: int })

  type BatchStatus =
    | BatchNone
    | BatchCommitted
    | BatchRejectedCycle
    | BatchRejectedInvalidRef

  type SceneState = {
    revision: int,
    parent: int -> int,
    localPos: int -> int,
    worldPos: int -> int,
    snapshotRevision: int,
    snapshotParent: int -> int,
    snapshotLocal: int -> int,
    snapshotWorld: int -> int,
    lastBatchStatus: BatchStatus,
    committedBatches: int,
    rejectedMixedBatches: int,
  }

  pure def isValidNode(n: int): bool = SCENE_NODES.contains(n)

  pure def isValidParent(p: int): bool = p == -1 or SCENE_NODES.contains(p)

  pure def parentHop(pMap: int -> int, cur: int): int =
    if (cur == -1) -1
    else if (SCENE_NODES.contains(cur) and pMap.keys().contains(cur)) pMap.get(cur)
    else -2

  // Exact reachability to root (-1) for a 4-node graph: acyclic iff 4 hops hit -1.
  pure def reachesRoot(pMap: int -> int, n: int): bool = {
    val h1 = parentHop(pMap, n)
    val h2 = parentHop(pMap, h1)
    val h3 = parentHop(pMap, h2)
    val h4 = parentHop(pMap, h3)
    h4 == -1
  }

  pure def isAcyclicGraph(pMap: int -> int): bool =
    SCENE_NODES.forall(n => reachesRoot(pMap, n))

  pure def nodeLocalOrZero(lMap: int -> int, cur: int): int =
    if (SCENE_NODES.contains(cur) and lMap.keys().contains(cur)) lMap.get(cur) else 0

  pure def computeWorldPos(pMap: int -> int, lMap: int -> int, n: int): int = {
    val h1 = parentHop(pMap, n)
    val h2 = parentHop(pMap, h1)
    val h3 = parentHop(pMap, h2)
    nodeLocalOrZero(lMap, n) + nodeLocalOrZero(lMap, h1) +
      nodeLocalOrZero(lMap, h2) + nodeLocalOrZero(lMap, h3)
  }

  pure def computeAllWorlds(pMap: int -> int, lMap: int -> int): int -> int =
    SCENE_NODES.mapBy(n => computeWorldPos(pMap, lMap, n))

  pure val initParentMap: int -> int = Map(0 -> -1, 1 -> 0, 2 -> 1, 3 -> 1)
  pure val initLocalMap: int -> int = Map(0 -> 10, 1 -> 20, 2 -> 30, 3 -> 40)
  pure val initWorldMap: int -> int = computeAllWorlds(initParentMap, initLocalMap)

  pure val initSceneState: SceneState = {
    revision: 0,
    parent: initParentMap,
    localPos: initLocalMap,
    worldPos: initWorldMap,
    snapshotRevision: 0,
    snapshotParent: initParentMap,
    snapshotLocal: initLocalMap,
    snapshotWorld: initWorldMap,
    lastBatchStatus: BatchNone,
    committedBatches: 0,
    rejectedMixedBatches: 0,
  }

  type StagedBatch = {
    refsValid: bool,
    hasValidMove: bool,
    parent: int -> int,
    localPos: int -> int,
  }

  pure def stageEdit(st: StagedBatch, edit: GraphEdit): StagedBatch =
    match edit {
      | MoveNode(m) =>
        if (isValidNode(m.node)) {
          {
            ...st,
            hasValidMove: true,
            localPos: st.localPos.put(m.node, st.localPos.get(m.node) + m.delta),
          }
        } else {
          { ...st, refsValid: false }
        }
      | ReparentNode(r) =>
        if (isValidNode(r.node) and isValidParent(r.newParent)) {
          {
            ...st,
            parent: st.parent.put(r.node, r.newParent),
          }
        } else {
          { ...st, refsValid: false }
        }
    }

  pure def applyBatchAtomic(s: SceneState, batch: List[GraphEdit]): SceneState = {
    val staged0: StagedBatch = {
      refsValid: true,
      hasValidMove: false,
      parent: s.parent,
      localPos: s.localPos,
    }
    val staged = batch.foldl(staged0, (acc, e) => stageEdit(acc, e))
    if (not(staged.refsValid)) {
      {
        ...s,
        snapshotRevision: s.revision,
        snapshotParent: s.parent,
        snapshotLocal: s.localPos,
        snapshotWorld: s.worldPos,
        lastBatchStatus: BatchRejectedInvalidRef,
        rejectedMixedBatches:
          if (staged.hasValidMove) s.rejectedMixedBatches + 1 else s.rejectedMixedBatches,
      }
    } else if (not(isAcyclicGraph(staged.parent))) {
      {
        ...s,
        snapshotRevision: s.revision,
        snapshotParent: s.parent,
        snapshotLocal: s.localPos,
        snapshotWorld: s.worldPos,
        lastBatchStatus: BatchRejectedCycle,
        rejectedMixedBatches:
          if (staged.hasValidMove) s.rejectedMixedBatches + 1 else s.rejectedMixedBatches,
      }
    } else {
      {
        revision: s.revision + 1,
        parent: staged.parent,
        localPos: staged.localPos,
        worldPos: computeAllWorlds(staged.parent, staged.localPos),
        snapshotRevision: s.revision,
        snapshotParent: s.parent,
        snapshotLocal: s.localPos,
        snapshotWorld: s.worldPos,
        lastBatchStatus: BatchCommitted,
        committedBatches: s.committedBatches + 1,
        rejectedMixedBatches: s.rejectedMixedBatches,
      }
    }
  }

  pure val sceneBatchCatalog: int -> List[GraphEdit] = Map(
    0 -> List(MoveNode({ node: 2, delta: 5 })),
    1 -> List(MoveNode({ node: 3, delta: 3 }), ReparentNode({ node: 3, newParent: 0 })),
    2 -> List(MoveNode({ node: 3, delta: 1 }), ReparentNode({ node: 3, newParent: 1 })),
    // Mixed valid move + cycle: 0 -> 2 -> 1 -> 0
    3 -> List(MoveNode({ node: 2, delta: 7 }), ReparentNode({ node: 0, newParent: 2 })),
    // Mixed valid move + self-loop cycle: 1 -> 1
    4 -> List(MoveNode({ node: 1, delta: 4 }), ReparentNode({ node: 1, newParent: 1 })),
    // Mixed valid move + out-of-range node reference
    5 -> List(MoveNode({ node: 1, delta: 9 }), ReparentNode({ node: 99, newParent: 0 })),
    // Mixed valid move + out-of-range parent reference
    6 -> List(MoveNode({ node: 2, delta: 6 }), ReparentNode({ node: 2, newParent: 42 })),
  )

  pure def inv_swb6_001_ok(s: SceneState): bool = {
    val rejected =
      s.lastBatchStatus == BatchRejectedCycle or s.lastBatchStatus == BatchRejectedInvalidRef
    and {
      isAcyclicGraph(s.parent),
      s.worldPos == computeAllWorlds(s.parent, s.localPos),
      rejected implies and {
        s.revision == s.snapshotRevision,
        s.parent == s.snapshotParent,
        s.localPos == s.snapshotLocal,
        s.worldPos == s.snapshotWorld,
      },
      (s.lastBatchStatus == BatchCommitted) implies (s.revision == s.snapshotRevision + 1),
    }
  }

  // =========================================================================
  // SWB6-007: Distance and mask LOD selection
  // =========================================================================
  pure val LOD_HIGH_MAX_DIST: int = 10
  pure val LOD_MED_MAX_DIST: int = 25
  pure val LOD_LOW_MAX_DIST: int = 50

  pure def bitPow2(bit: int): int =
    if (bit == 0) 1 else if (bit == 1) 2 else if (bit == 2) 4 else 8

  pure def maskHasLayer(mask: int, bit: int): bool =
    (mask / bitPow2(bit)) % 2 == 1

  pure def selectLodTierValid(dist: int, viewMask: int): int =
    if (dist <= LOD_HIGH_MAX_DIST and maskHasLayer(viewMask, 0)) 0
    else if (dist <= LOD_MED_MAX_DIST and maskHasLayer(viewMask, 1)) 1
    else if (dist <= LOD_LOW_MAX_DIST and maskHasLayer(viewMask, 2)) 2
    else -1

  type LodState = {
    viewDist: int,
    viewMask: int,
    selectedTier: int,
    evaluatedCount: int,
    highDetailHits: int,
    maskedHighDetailSkips: int,
  }

  pure val initLodState: LodState = {
    viewDist: 60,
    viewMask: 7,
    selectedTier: -1,
    evaluatedCount: 0,
    highDetailHits: 0,
    maskedHighDetailSkips: 0,
  }

  pure val LOD_DISTANCES: Set[int] = Set(5, 10, 18, 25, 40, 60)
  pure val LOD_MASKS: Set[int] = 0.to(7)

  pure def stepLodEval(s: LodState, dist: int, mask: int, tier: int): LodState = {
    val highSkipped = dist <= LOD_HIGH_MAX_DIST and not(maskHasLayer(mask, 0))
    {
      viewDist: dist,
      viewMask: mask,
      selectedTier: tier,
      evaluatedCount: s.evaluatedCount + 1,
      highDetailHits: if (tier == 0) s.highDetailHits + 1 else s.highDetailHits,
      maskedHighDetailSkips:
        if (highSkipped) s.maskedHighDetailSkips + 1 else s.maskedHighDetailSkips,
    }
  }

  pure def inv_swb6_007_ok(s: LodState): bool = {
    val tier0Eligible = s.viewDist <= LOD_HIGH_MAX_DIST and maskHasLayer(s.viewMask, 0)
    val tier1Eligible = s.viewDist <= LOD_MED_MAX_DIST and maskHasLayer(s.viewMask, 1)
    val tier2Eligible = s.viewDist <= LOD_LOW_MAX_DIST and maskHasLayer(s.viewMask, 2)
    and {
      not(maskHasLayer(s.viewMask, 0)) implies s.selectedTier != 0,
      (s.selectedTier == 0) implies tier0Eligible,
      (s.selectedTier == 1) implies (tier1Eligible and not(tier0Eligible)),
      (s.selectedTier == 2) implies (tier2Eligible and not(tier0Eligible) and not(tier1Eligible)),
      (s.selectedTier == -1) implies (not(tier0Eligible) and not(tier1Eligible) and not(tier2Eligible)),
    }
  }

  // =========================================================================
  // SWB6-055: Composable post-graph dependency admission
  // =========================================================================
  type PassKind = PassOpaque | PassBloom | PassTonemap | PassCustom
  type TargetFormat = FmtRGBA16F | FmtRGBA8

  type PostPass = {
    id: int,
    kind: PassKind,
    reads: Set[int],
    writes: Set[int],
  }

  type PostGraph = {
    passes: Set[PostPass],
    deps: Set[(int, int)],
    format: TargetFormat,
  }

  type PostDecision =
    | PostIdle
    | PostAdmitted
    | PostRefusedCycle
    | PostRefusedRbw
    | PostRefusedAlias
    | PostRefusedBloomLdr

  type PostFxState = {
    admitted: bool,
    activeGraph: PostGraph,
    allocatedTargets: Set[int],
    lastDecision: PostDecision,
    allocationsOnRefusal: int,
    admittedCount: int,
    refusedHazards: Set[PostDecision],
  }

  pure def expandReach(edges: Set[(int, int)], frontier: Set[int]): Set[int] =
    frontier.union(edges.filter(e => frontier.contains(e._1)).map(e => e._2))

  // Exact strict transitive reachability for graphs with <= 4 passes.
  pure def canReach(edges: Set[(int, int)], src: int, dst: int): bool = {
    val r1 = edges.filter(e => e._1 == src).map(e => e._2)
    val r2 = expandReach(edges, r1)
    val r3 = expandReach(edges, r2)
    val r4 = expandReach(edges, r3)
    r4.contains(dst)
  }

  pure def hasSamePassAlias(g: PostGraph): bool =
    g.passes.exists(p => p.reads.intersect(p.writes).size() > 0)

  pure def hasGraphCycle(g: PostGraph): bool =
    g.passes.exists(p => canReach(g.deps, p.id, p.id))

  // Attachment 0 is external scene color; any attachment > 0 must be written by a strictly upstream pass.
  pure def hasReadBeforeWrite(g: PostGraph): bool =
    not(
      g.passes.forall(p =>
        p.reads.forall(att =>
          att == 0 or g.passes.exists(q => q.writes.contains(att) and canReach(g.deps, q.id, p.id))
        )
      )
    )

  pure def hasBloomOnRgba8(g: PostGraph): bool =
    g.format == FmtRGBA8 and g.passes.exists(p => p.kind == PassBloom)

  pure def postGraphIsValid(g: PostGraph): bool = and {
    not(hasSamePassAlias(g)),
    not(hasGraphCycle(g)),
    not(hasReadBeforeWrite(g)),
    not(hasBloomOnRgba8(g)),
  }

  pure def graphWriteTargets(g: PostGraph): Set[int] =
    g.passes.fold(Set(), (acc, p) => acc.union(p.writes))

  pure def classifyHazard(g: PostGraph): PostDecision =
    if (hasSamePassAlias(g)) PostRefusedAlias
    else if (hasGraphCycle(g)) PostRefusedCycle
    else if (hasReadBeforeWrite(g)) PostRefusedRbw
    else if (hasBloomOnRgba8(g)) PostRefusedBloomLdr
    else PostAdmitted

  pure val emptyPostGraph: PostGraph = {
    passes: Set(),
    deps: Set(),
    format: FmtRGBA16F,
  }

  pure val initPostFxState: PostFxState = {
    admitted: false,
    activeGraph: emptyPostGraph,
    allocatedTargets: Set(),
    lastDecision: PostIdle,
    allocationsOnRefusal: 0,
    admittedCount: 0,
    refusedHazards: Set(),
  }

  // Catalog of valid and hazardous post-processing graphs
  pure val postGraphCatalog: int -> PostGraph = Map(
    // 0: Valid HDR graph: Bloom(0->1) -> Custom(1->2) -> Tonemap(2->3)
    0 -> {
      passes: Set(
        { id: 1, kind: PassBloom, reads: Set(0), writes: Set(1) },
        { id: 2, kind: PassCustom, reads: Set(1), writes: Set(2) },
        { id: 3, kind: PassTonemap, reads: Set(2), writes: Set(3) },
      ),
      deps: Set((1, 2), (2, 3)),
      format: FmtRGBA16F,
    },
    // 1: Valid RGBA8 LDR graph (bloom disabled): Custom(0->1) -> Tonemap(1->2)
    1 -> {
      passes: Set(
        { id: 1, kind: PassCustom, reads: Set(0), writes: Set(1) },
        { id: 2, kind: PassTonemap, reads: Set(1), writes: Set(2) },
      ),
      deps: Set((1, 2)),
      format: FmtRGBA8,
    },
    // 2: Cycle hazard: Pass 1 <-> Pass 2
    2 -> {
      passes: Set(
        { id: 1, kind: PassCustom, reads: Set(0), writes: Set(1) },
        { id: 2, kind: PassTonemap, reads: Set(1), writes: Set(2) },
      ),
      deps: Set((1, 2), (2, 1)),
      format: FmtRGBA16F,
    },
    // 3: Read-before-write hazard: Pass 1 reads target 2 written downstream by Pass 2
    3 -> {
      passes: Set(
        { id: 1, kind: PassCustom, reads: Set(2), writes: Set(1) },
        { id: 2, kind: PassTonemap, reads: Set(1), writes: Set(2) },
      ),
      deps: Set((1, 2)),
      format: FmtRGBA16F,
    },
    // 4: Same-pass attachment alias hazard: Custom reads and writes target 1
    4 -> {
      passes: Set(
        { id: 1, kind: PassCustom, reads: Set(0), writes: Set(1) },
        { id: 2, kind: PassCustom, reads: Set(1), writes: Set(1) },
      ),
      deps: Set((1, 2)),
      format: FmtRGBA16F,
    },
    // 5: Bloom-on-RGBA8 hazard: Bloom scheduled on 8-bit LDR fallback format
    5 -> {
      passes: Set(
        { id: 1, kind: PassBloom, reads: Set(0), writes: Set(1) },
        { id: 2, kind: PassTonemap, reads: Set(1), writes: Set(2) },
      ),
      deps: Set((1, 2)),
      format: FmtRGBA8,
    },
  )

  pure def admitPostGraphValid(s: PostFxState, g: PostGraph): PostFxState = {
    val dec = classifyHazard(g)
    if (dec == PostAdmitted) {
      {
        admitted: true,
        activeGraph: g,
        allocatedTargets: graphWriteTargets(g),
        lastDecision: PostAdmitted,
        allocationsOnRefusal: 0,
        admittedCount: s.admittedCount + 1,
        refusedHazards: s.refusedHazards,
      }
    } else {
      {
        admitted: false,
        activeGraph: g,
        allocatedTargets: Set(),
        lastDecision: dec,
        allocationsOnRefusal: 0,
        admittedCount: s.admittedCount,
        refusedHazards: s.refusedHazards.union(Set(dec)),
      }
    }
  }

  pure def inv_swb6_055_ok(s: PostFxState): bool = and {
    s.admitted implies postGraphIsValid(s.activeGraph),
    not(s.admitted) implies s.allocatedTargets.size() == 0,
    s.allocationsOnRefusal == 0,
  }
}

module scene_and_postfx {
  import scene_and_postfx_core.*

  var scene: SceneState
  var lod: LodState
  var postfx: PostFxState

  action init: bool = all {
    scene' = initSceneState,
    lod' = initLodState,
    postfx' = initPostFxState,
  }

  action submitSceneBatch: bool = {
    nondet idx = sceneBatchCatalog.keys().oneOf()
    all {
      scene' = applyBatchAtomic(scene, sceneBatchCatalog.get(idx)),
      lod' = lod,
      postfx' = postfx,
    }
  }

  action evaluateLodSelection: bool = {
    nondet dist = LOD_DISTANCES.oneOf()
    nondet mask = LOD_MASKS.oneOf()
    all {
      scene' = scene,
      lod' = stepLodEval(lod, dist, mask, selectLodTierValid(dist, mask)),
      postfx' = postfx,
    }
  }

  action submitPostGraph: bool = {
    nondet idx = postGraphCatalog.keys().oneOf()
    all {
      scene' = scene,
      lod' = lod,
      postfx' = admitPostGraphValid(postfx, postGraphCatalog.get(idx)),
    }
  }

  action step: bool = any {
    submitSceneBatch,
    evaluateLodSelection,
    submitPostGraph,
  }

  // Safety invariants
  val inv_swb6_001: bool = inv_swb6_001_ok(scene)
  val inv_swb6_007: bool = inv_swb6_007_ok(lod)
  val inv_swb6_055: bool = inv_swb6_055_ok(postfx)

  // Reachable positive witnesses
  val witness_swb6_001: bool = and {
    scene.committedBatches >= 1,
    scene.rejectedMixedBatches >= 1,
    scene.lastBatchStatus == BatchRejectedCycle,
    scene.revision == scene.snapshotRevision,
    scene.localPos == scene.snapshotLocal,
  }

  val witness_swb6_007: bool = and {
    lod.highDetailHits >= 1,
    lod.maskedHighDetailSkips >= 1,
    lod.viewDist <= LOD_HIGH_MAX_DIST,
    not(maskHasLayer(lod.viewMask, 0)),
    lod.selectedTier != 0,
  }

  val witness_swb6_055: bool = and {
    postfx.admittedCount >= 1,
    postfx.refusedHazards == Set(
      PostRefusedCycle,
      PostRefusedRbw,
      PostRefusedAlias,
      PostRefusedBloomLdr,
    ),
  }
}
