// Function reservations for the Selune coordinator (Quint 0.35.0).
//
// Scope: three workers share one file with three functions. A worker holds
// either the whole file (a path grant) or read and edit reservations. The host
// releases a grant after the worker stops; an idle worker keeps its grant.
// Out of scope: the parser, declaration checks and host enforcement, which the
// unit tests in libs/coordinator cover or the host owns.
module function_reservations_mutant_ignore_reads {
  pure val WORKERS = Set(1, 2, 3)
  pure val FUNCTIONS = Set("format_address", "calculate_tax", "total")

  var path: int -> bool
  var reads: int -> Set[str]
  var edits: int -> Set[str]
  var active: Set[int]

  def holds(w: int): bool = path.get(w) or reads.get(w).union(edits.get(w)) != Set()

  action init = all {
    path' = WORKERS.mapBy(_ => false),
    reads' = WORKERS.mapBy(_ => Set()),
    edits' = WORKERS.mapBy(_ => Set()),
    active' = Set(),
  }

  // A path grant needs a file in which no other worker holds anything.
  action grant_path = {
    nondet w = oneOf(WORKERS)
    all {
      not(holds(w)),
      WORKERS.exclude(Set(w)).forall(o => not(holds(o))),
      path' = path.set(w, true),
      reads' = reads,
      edits' = edits,
      active' = active.union(Set(w)),
    }
  }

  // Reads are shared. An edit excludes every other access to the function.
  action grant_functions = {
    nondet w = oneOf(WORKERS)
    nondet r = oneOf(FUNCTIONS.powerset())
    nondet e = oneOf(FUNCTIONS.powerset())
    all {
      not(holds(w)),
      r.union(e) != Set(),
      r.intersect(e) == Set(),
      WORKERS.exclude(Set(w)).forall(o => and {
        not(path.get(o)),
        e.intersect(edits.get(o)) == Set(),
        r.intersect(edits.get(o)) == Set(),
      }),
      path' = path,
      reads' = reads.set(w, r),
      edits' = edits.set(w, e),
      active' = active.union(Set(w)),
    }
  }

  // The task ends. The grant stays until the host releases it.
  action finish = {
    nondet w = oneOf(WORKERS)
    all {
      active.contains(w),
      path' = path,
      reads' = reads,
      edits' = edits,
      active' = active.exclude(Set(w)),
    }
  }

  action release = {
    nondet w = oneOf(WORKERS)
    all {
      holds(w),
      not(active.contains(w)),
      path' = path.set(w, false),
      reads' = reads.set(w, Set()),
      edits' = edits.set(w, Set()),
      active' = active,
    }
  }

  action step = any { grant_path, grant_functions, finish, release }

  def pairs(ok: (int, int) => bool): bool =
    WORKERS.forall(a => WORKERS.forall(b => a != b implies ok(a, b)))

  // A path grant excludes every other holder in the file.
  val inv_path_exclusive = pairs((a, b) => path.get(a) implies not(holds(b)))

  // No function has two editors, or an editor and another reader.
  val inv_function_access = pairs((a, b) =>
    edits.get(a).intersect(reads.get(b).union(edits.get(b))) == Set())

  val inv_all = inv_path_exclusive and inv_function_access

  // Negated witness: a violation shows that two workers can edit one file.
  val no_parallel_edits = pairs((a, b) => edits.get(a) == Set() or edits.get(b) == Set())
}
