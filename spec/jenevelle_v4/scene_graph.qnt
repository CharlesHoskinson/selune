// Jenevelle v4 SceneGraphModel (SWB4-001).
// Covers: finite 3-node scene hierarchy edits, cycle detection, and parent existence.
// Out of scope: world matrix floating-point evaluation and GPU buffer packing.
module scene_graph {
  pure val defect = 0

  type Graph = {
    p0: int,
    p1: int,
    p2: int,
    revision: int,
    reparented: bool
  }

  var s: Graph

  pure def isKnownParent(p: int): bool =
    p == -1 or p == 0 or p == 1 or p == 2

  pure def parentOf(g: Graph, n: int): int =
    if (n == 0) g.p0
    else if (n == 1) g.p1
    else if (n == 2) g.p2
    else -1

  pure def nodeAcyclic(g: Graph, n: int): bool = {
    val a1 = parentOf(g, n)
    val a2 = if (a1 == -1) -1 else parentOf(g, a1)
    val a3 = if (a2 == -1) -1 else parentOf(g, a2)
    a1 != n and a2 != n and a3 != n
  }

  pure def graphAcyclic(g: Graph): bool =
    nodeAcyclic(g, 0) and nodeAcyclic(g, 1) and nodeAcyclic(g, 2)

  pure def graphKnownParents(g: Graph): bool =
    isKnownParent(g.p0) and isKnownParent(g.p1) and isKnownParent(g.p2)

  action init = s' = {
    p0: -1,
    p1: 0,
    p2: 0,
    revision: 0,
    reparented: false
  }

  action reparentLeafUnderSibling = all {
    s.p2 == 0,
    s.revision < 6,
    val cand = s.with("p2", 1).with("revision", s.revision + 1).with("reparented", true)
    s' = if (graphAcyclic(cand) and graphKnownParents(cand)) cand else s
  }

  action reparentLeafUnderRoot = all {
    s.p2 == 1,
    s.revision < 6,
    val cand = s.with("p2", 0).with("revision", s.revision + 1)
    s' = if (graphAcyclic(cand) and graphKnownParents(cand)) cand else s
  }

  // Negative control target: reparent root 0 beneath child 1 introduces cycle 0 -> 1 -> 0.
  action attemptCycleEdit = all {
    s.p1 == 0,
    val cand = s.with("p0", 1).with("revision", s.revision + 1)
    val ok = (if (defect == 1) true else graphAcyclic(cand)) and graphKnownParents(cand)
    s' = if (ok) cand else s
  }

  // Negative control target: reparent node 2 beneath unknown parent 99.
  action attemptUnknownParentEdit = all {
    val cand = s.with("p2", 99).with("revision", s.revision + 1)
    val ok = graphAcyclic(cand) and (if (defect == 2) true else graphKnownParents(cand))
    s' = if (ok) cand else s
  }

  action idle = s' = s

  action step = any {
    reparentLeafUnderSibling,
    reparentLeafUnderRoot,
    attemptCycleEdit,
    attemptUnknownParentEdit,
    idle
  }

  val inv_acyclic = graphAcyclic(s)
  val inv_known_parents = graphKnownParents(s)
  val inv_all = and { inv_acyclic, inv_known_parents }
  val wit_reparent_committed = s.reparented and s.p2 == 1 and s.p1 == 0 and s.p0 == -1 and s.revision >= 1
  val not_wit_reparent_committed = not(wit_reparent_committed)
}
