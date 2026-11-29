///| ClosureDigest computation and invalidation classifier (Architecture Sec 5).
/// Rule:
///   - Dependents are rechecked IFF an `InterfaceDigest` changed.
///   - Tests and proofs (obligations) are rerun IFF any `BodyDigest` (or `InterfaceDigest`)
///     in their dependency closure changed.

///| Transitive dependency digest entry for computing `ClosureDigest`.
#derive(Debug, Eq)
pub(all) struct DepDigestEntry {
  logical : LogicalDefId
  interface : InterfaceDigest
  body : BodyDigest
}

///| Compute `ClosureDigest` (`"cl:sha256:<hex>"`) over a subject and its sorted,
/// deduplicated transitive dependency digests.
pub fn compute_closure_digest(
  subject : SymbolHandle,
  transitive_deps : Array[DepDigestEntry],
) -> ClosureDigest {
  let dep_lines : Array[String] = []
  for dep in transitive_deps {
    dep_lines.push(
      dep.logical.to_string() +
      "|" +
      dep.interface.to_string() +
      "|" +
      dep.body.to_string(),
    )
  }
  let sorted_deps = sort_dedup(dep_lines)
  let payload = StringBuilder()
  payload.write_string("subject:")
  payload.write_string(subject.logical.to_string())
  payload.write_string("|")
  payload.write_string(subject.interface.to_string())
  payload.write_string("|")
  payload.write_string(subject.body.to_string())
  payload.write_string("\ndep_count:")
  payload.write_string(sorted_deps.length().to_string())
  for line in sorted_deps {
    payload.write_string("\ndep:")
    payload.write_string(line)
  }
  ClosureDigest::from_hex(
    sha256_domain_hex("mbt-closure/1", payload.to_string()),
  )
}

///| Classification of a single definition change between two revisions.
#derive(Debug, Eq)
pub(all) enum ChangeImpact {
  Unchanged
  BodyOnly
  InterfaceChanged
}

///| Classify whether a definition is unchanged, body-only changed, or interface changed.
pub fn classify_change(
  before : SymbolHandle,
  after : SymbolHandle,
) -> ChangeImpact {
  if before.interface != after.interface {
    InterfaceChanged
  } else if before.body != after.body {
    BodyOnly
  } else {
    Unchanged
  }
}

///| Test or proof obligation scoped to its transitive closure of logical definitions.
#derive(Debug, Eq)
pub(all) struct ObligationRef {
  id : String
  closure : Array[LogicalDefId]
}

///| Deterministic invalidation plan derived from before/after symbol handles.
#derive(Debug, Eq)
pub(all) struct InvalidationPlan {
  changed_interfaces : Array[LogicalDefId]
  changed_bodies : Array[LogicalDefId]
  recheck_dependents : Array[LogicalDefId]
  unaffected_dependents : Array[LogicalDefId]
  rerun_obligations : Array[String]
  unaffected_obligations : Array[String]
}

///| Compute exact invalidation plan under Sec 5 rules:
/// 1. Recheck dependents IFF `InterfaceDigest` changed (or def added/removed).
/// 2. Rerun tests/proofs IFF any `BodyDigest` or `InterfaceDigest` in their closure changed.
pub fn compute_invalidation_plan(
  before : Map[String, SymbolHandle],
  after : Map[String, SymbolHandle],
  reverse_deps : Map[String, Array[LogicalDefId]],
  obligations : Array[ObligationRef],
) -> InvalidationPlan {
  let changed_if_set : Map[String, LogicalDefId] = Map([])
  let changed_body_set : Map[String, LogicalDefId] = Map([])
  let all_changed_set : Map[String, Bool] = Map([])

  // Detect modified or removed definitions
  before.each(fn(k, old_h) {
    match after.get(k) {
      None => {
        changed_if_set.set(k, old_h.logical)
        all_changed_set.set(k, true)
      }
      Some(new_h) =>
        match classify_change(old_h, new_h) {
          InterfaceChanged => {
            changed_if_set.set(k, new_h.logical)
            all_changed_set.set(k, true)
            if old_h.body != new_h.body {
              changed_body_set.set(k, new_h.logical)
            }
          }
          BodyOnly => {
            changed_body_set.set(k, new_h.logical)
            all_changed_set.set(k, true)
          }
          Unchanged => ()
        }
    }
  })

  // Detect newly added definitions
  after.each(fn(k, new_h) {
    match before.get(k) {
      None => {
        changed_if_set.set(k, new_h.logical)
        changed_body_set.set(k, new_h.logical)
        all_changed_set.set(k, true)
      }
      Some(_) => ()
    }
  })

  // Collect dependents to recheck (ONLY for interface changes) vs unaffected dependents (body-only changes)
  let recheck_map : Map[String, LogicalDefId] = Map([])
  let candidate_dep_map : Map[String, LogicalDefId] = Map([])

  changed_if_set.each(fn(k, _) {
    match reverse_deps.get(k) {
      Some(deps) =>
        for d in deps {
          recheck_map.set(d.to_string(), d)
        }
      None => ()
    }
  })

  changed_body_set.each(fn(k, _) {
    match reverse_deps.get(k) {
      Some(deps) =>
        for d in deps {
          candidate_dep_map.set(d.to_string(), d)
        }
      None => ()
    }
  })

  let unaffected_map : Map[String, LogicalDefId] = Map([])
  candidate_dep_map.each(fn(dk, d) {
    match recheck_map.get(dk) {
      None => unaffected_map.set(dk, d)
      Some(_) => ()
    }
  })

  // Obligations: rerun iff ANY definition in closure had body OR interface change
  let rerun_obs : Array[String] = []
  let ok_obs : Array[String] = []
  for ob in obligations {
    let mut dirty = false
    for def_id in ob.closure {
      match all_changed_set.get(def_id.to_string()) {
        Some(true) => {
          dirty = true
          break
        }
        _ => ()
      }
    }
    if dirty {
      rerun_obs.push(ob.id)
    } else {
      ok_obs.push(ob.id)
    }
  }

  let changed_interfaces = sorted_logical_values(changed_if_set)
  let changed_bodies = sorted_logical_values(changed_body_set)
  let recheck_dependents = sorted_logical_values(recheck_map)
  let unaffected_dependents = sorted_logical_values(unaffected_map)
  {
    changed_interfaces,
    changed_bodies,
    recheck_dependents,
    unaffected_dependents,
    rerun_obligations: sort_dedup(rerun_obs),
    unaffected_obligations: sort_dedup(ok_obs),
  }
}

///|
fn sorted_logical_values(
  m : Map[String, LogicalDefId],
) -> Array[LogicalDefId] {
  let keys : Array[String] = []
  m.each(fn(k, _) { keys.push(k) })
  keys.sort()
  let out : Array[LogicalDefId] = []
  for k in keys {
    match m.get(k) {
      Some(v) => out.push(v)
      None => ()
    }
  }
  out
}
