///|
/// Candidate task descriptor for seam-aware scheduling (Architecture Sec 7).
#derive(Eq, Debug)
pub(all) struct SeamTask {
  task_id : String
  candidate_id : String
  dependency_closure : Array[String]
  estimated_build_ms : Int64
  is_large_change : Bool
  hotspots : Array[String]
}

///|
/// True iff two arrays of seam/dependency identifiers share NO common element.
pub fn seams_disjoint(a : Array[String], b : Array[String]) -> Bool {
  for x in a {
    for y in b {
      if x == y {
        return false
      }
    }
  }
  true
}

///|
/// Seam-aware scheduler selecting up to `max_parallel` tasks whose dependency closures
/// and required hotspots are pairwise disjoint, while deliberately isolating
/// `is_large_change` tasks (wide cross-package interface changes) into barrier waves
/// so they do not race with and abort smaller in-flight candidates (Architecture Sec 7).
pub fn select_disjoint_seam_wave(
  tasks : Array[SeamTask],
  max_parallel : Int,
) -> Array[SeamTask] {
  if max_parallel <= 0 || tasks.is_empty() {
    return []
  }
  // Separate normal tasks (sorted shortest build-time first, Uber SubmitQueue heuristic)
  // from deliberate large interface changes.
  let small : Array[SeamTask] = []
  let large : Array[SeamTask] = []
  for t in tasks {
    if t.is_large_change {
      large.push(t)
    } else {
      small.push(t)
    }
  }
  // Insertion sort small tasks by estimated_build_ms ascending, tie-breaking by task_id.
  for i in 1..<small.length() {
    let key = small[i]
    let mut j = i
    for ;; {
      if j <= 0 {
        break
      }
      let prev = small[j - 1]
      let should_swap = key.estimated_build_ms < prev.estimated_build_ms ||
        (key.estimated_build_ms == prev.estimated_build_ms &&
        key.task_id < prev.task_id)
      if should_swap {
        small[j] = prev
        j = j - 1
      } else {
        break
      }
    }
    small[j] = key
  }

  let selected : Array[SeamTask] = []
  for t in small {
    if selected.length() >= max_parallel {
      break
    }
    let mut conflict = false
    for s in selected {
      if !seams_disjoint(t.dependency_closure, s.dependency_closure) ||
        !seams_disjoint(t.hotspots, s.hotspots) {
        conflict = true
        break
      }
    }
    if !conflict {
      selected.push(t)
    }
  }
  // Only schedule a large change deliberately in isolation once no small work is running.
  if selected.is_empty() && !large.is_empty() {
    selected.push(large[0])
  }
  selected
}
