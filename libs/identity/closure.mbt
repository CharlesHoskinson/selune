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
/// Always keys internal change sets by `LogicalDefId.to_string()` regardless of the
/// caller's map key so obligation closure lookups (`def_id.to_string()`) are always consistent.
pub fn compute_invalidation_plan(
  before : Map[String, SymbolHandle],
  after : Map[String, SymbolHandle],
  reverse_deps : Map[String, Array[LogicalDefId]],
  obligations : Array[ObligationRef],
) -> InvalidationPlan {
  // Normalize before/after maps by canonical LogicalDefId string and record any caller alias keys
  // so reverse_deps lookups work whether keyed by LogicalDefId.to_string() or by caller key.
  let before_by_id : Map[String, SymbolHandle] = Map([])
  let after_by_id : Map[String, SymbolHandle] = Map([])
  let alias_keys : Map[String, Array[String]] = Map([])
  fn record_alias(lid_str : String, caller_key : String) -> Unit {
    if caller_key != lid_str {
      match alias_keys.get(lid_str) {
        Some(arr) => arr.push(caller_key)
        None => alias_keys.set(lid_str, [caller_key])
      }
    }
  }
  before.each(fn(k, h) {
    let lid_str = h.logical.to_string()
    before_by_id.set(lid_str, h)
    record_alias(lid_str, k)
  })
  after.each(fn(k, h) {
    let lid_str = h.logical.to_string()
    after_by_id.set(lid_str, h)
    record_alias(lid_str, k)
  })

  let changed_if_set : Map[String, LogicalDefId] = Map([])
  let changed_body_set : Map[String, LogicalDefId] = Map([])
  let all_changed_set : Map[String, Bool] = Map([])

  // Detect modified or removed definitions (keyed strictly by LogicalDefId string)
  before_by_id.each(fn(lid_str, old_h) {
    match after_by_id.get(lid_str) {
      None => {
        changed_if_set.set(lid_str, old_h.logical)
        all_changed_set.set(lid_str, true)
      }
      Some(new_h) =>
        match classify_change(old_h, new_h) {
          InterfaceChanged => {
            changed_if_set.set(lid_str, new_h.logical)
            all_changed_set.set(lid_str, true)
            if old_h.body != new_h.body {
              changed_body_set.set(lid_str, new_h.logical)
            }
          }
          BodyOnly => {
            changed_body_set.set(lid_str, new_h.logical)
            all_changed_set.set(lid_str, true)
          }
          Unchanged => ()
        }
    }
  })

  // Detect newly added definitions
  after_by_id.each(fn(lid_str, new_h) {
    match before_by_id.get(lid_str) {
      None => {
        changed_if_set.set(lid_str, new_h.logical)
        changed_body_set.set(lid_str, new_h.logical)
        all_changed_set.set(lid_str, true)
      }
      Some(_) => ()
    }
  })

  fn lookup_rev_deps(lid_str : String) -> Array[LogicalDefId] {
    let out : Array[LogicalDefId] = []
    match reverse_deps.get(lid_str) {
      Some(deps) =>
        for d in deps {
          out.push(d)
        }
      None => ()
    }
    match alias_keys.get(lid_str) {
      Some(aliases) =>
        for ak in aliases {
          match reverse_deps.get(ak) {
            Some(deps) =>
              for d in deps {
                out.push(d)
              }
            None => ()
          }
        }
      None => ()
    }
    out
  }

  // Collect dependents to recheck (ONLY for interface changes) vs unaffected dependents (body-only changes)
  let recheck_map : Map[String, LogicalDefId] = Map([])
  let candidate_dep_map : Map[String, LogicalDefId] = Map([])

  changed_if_set.each(fn(lid_str, _) {
    for d in lookup_rev_deps(lid_str) {
      recheck_map.set(d.to_string(), d)
    }
  })

  changed_body_set.each(fn(lid_str, _) {
    for d in lookup_rev_deps(lid_str) {
      candidate_dep_map.set(d.to_string(), d)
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

///| Strongly-typed variant of `compute_invalidation_plan` keyed directly by `LogicalDefId`.
pub fn compute_invalidation_plan_by_id(
  before : Map[LogicalDefId, SymbolHandle],
  after : Map[LogicalDefId, SymbolHandle],
  reverse_deps : Map[LogicalDefId, Array[LogicalDefId]],
  obligations : Array[ObligationRef],
) -> InvalidationPlan {
  let b_str : Map[String, SymbolHandle] = Map([])
  let a_str : Map[String, SymbolHandle] = Map([])
  let r_str : Map[String, Array[LogicalDefId]] = Map([])
  before.each(fn(id, h) { b_str.set(id.to_string(), h) })
  after.each(fn(id, h) { a_str.set(id.to_string(), h) })
  reverse_deps.each(fn(id, ds) { r_str.set(id.to_string(), ds) })
  compute_invalidation_plan(b_str, a_str, r_str, obligations)
}

///| Result of Tarjan SCC cycle-aware closure hashing across a definition dependency graph.
/// Mutually recursive definitions (|SCC| > 1 or self-cycle) share one canonical cycle digest.
#derive(Debug, Eq)
pub(all) struct SccClosureResult {
  components : Array[Array[LogicalDefId]]
  closure_by_def : Map[LogicalDefId, ClosureDigest]
  cyclic_defs : Array[LogicalDefId]
}

///| Compute Tarjan strongly connected components and assign one shared canonical
/// cycle closure digest (`"mbt-scc-closure/1"`) to mutually recursive definitions,
/// and standard transitive `ClosureDigest` to acyclic definitions.
pub fn compute_scc_closure_digests(
  handles : Map[LogicalDefId, SymbolHandle],
  deps : Map[LogicalDefId, Array[LogicalDefId]],
) -> SccClosureResult {
  // Deterministic sorted node order
  let node_map : Map[String, LogicalDefId] = Map([])
  handles.each(fn(id, _) { node_map.set(id.to_string(), id) })
  let nodes = sorted_logical_values(node_map)

  let index_counter : Ref[Int] = { val: 0 }
  let indices : Map[String, Int] = Map([])
  let lowlink : Map[String, Int] = Map([])
  let on_stack : Map[String, Bool] = Map([])
  let stack : Array[LogicalDefId] = []
  let sccs : Array[Array[LogicalDefId]] = []

  fn sorted_neighbors(u : LogicalDefId) -> Array[LogicalDefId] {
    let m : Map[String, LogicalDefId] = Map([])
    match deps.get(u) {
      Some(adj) =>
        for v in adj {
          if handles.contains(v) {
            m.set(v.to_string(), v)
          }
        }
      None => ()
    }
    sorted_logical_values(m)
  }

  fn strongconnect(v : LogicalDefId) -> Unit {
    let vk = v.to_string()
    let idx = index_counter.val
    index_counter.val = idx + 1
    indices.set(vk, idx)
    lowlink.set(vk, idx)
    stack.push(v)
    on_stack.set(vk, true)

    for w in sorted_neighbors(v) {
      let wk = w.to_string()
      match indices.get(wk) {
        None => {
          strongconnect(w)
          let vl = lowlink.get(vk).unwrap_or(idx)
          let wl = lowlink.get(wk).unwrap_or(idx)
          if wl < vl {
            lowlink.set(vk, wl)
          }
        }
        Some(wi) =>
          if on_stack.get(wk).unwrap_or(false) {
            let vl = lowlink.get(vk).unwrap_or(idx)
            if wi < vl {
              lowlink.set(vk, wi)
            }
          }
      }
    }

    if lowlink.get(vk).unwrap_or(-1) == indices.get(vk).unwrap_or(-2) {
      let comp_map : Map[String, LogicalDefId] = Map([])
      while !stack.is_empty() {
        let w = stack.unsafe_pop()
        let wk = w.to_string()
        on_stack.set(wk, false)
        comp_map.set(wk, w)
        if wk == vk {
          break
        }
      }
      sccs.push(sorted_logical_values(comp_map))
    }
  }

  for v in nodes {
    if indices.get(v.to_string()) is None {
      strongconnect(v)
    }
  }

  // Sort components deterministically by first member's LogicalDefId string
  sccs.sort_by(fn(a, b) {
    if a.is_empty() && b.is_empty() {
      0
    } else if a.is_empty() {
      -1
    } else if b.is_empty() {
      1
    } else {
      a[0].to_string().compare(b[0].to_string())
    }
  })

  fn has_self_loop(u : LogicalDefId) -> Bool {
    match deps.get(u) {
      Some(adj) => {
        for v in adj {
          if v == u {
            return true
          }
        }
        false
      }
      None => false
    }
  }

  fn transitive_external_deps(
    comp : Array[LogicalDefId],
  ) -> Array[DepDigestEntry] {
    let in_comp : Map[String, Bool] = Map([])
    for m in comp {
      in_comp.set(m.to_string(), true)
    }
    let visited : Map[String, Bool] = Map([])
    let queue : Array[LogicalDefId] = []
    for m in comp {
      for nb in sorted_neighbors(m) {
        let nk = nb.to_string()
        if !in_comp.get(nk).unwrap_or(false) && !visited.get(nk).unwrap_or(false) {
          visited.set(nk, true)
          queue.push(nb)
        }
      }
    }
    let mut qi = 0
    while qi < queue.length() {
      let cur = queue[qi]
      qi = qi + 1
      for nb in sorted_neighbors(cur) {
        let nk = nb.to_string()
        if !in_comp.get(nk).unwrap_or(false) && !visited.get(nk).unwrap_or(false) {
          visited.set(nk, true)
          queue.push(nb)
        }
      }
    }
    let ext_map : Map[String, LogicalDefId] = Map([])
    for x in queue {
      ext_map.set(x.to_string(), x)
    }
    let ext_ids = sorted_logical_values(ext_map)
    let out : Array[DepDigestEntry] = []
    for eid in ext_ids {
      match handles.get(eid) {
        Some(h) => out.push({ logical: h.logical, interface: h.interface, body: h.body })
        None => ()
      }
    }
    out
  }

  let closure_by_def : Map[LogicalDefId, ClosureDigest] = Map([])
  let cyclic_map : Map[String, LogicalDefId] = Map([])

  for comp in sccs {
    if comp.is_empty() {
      continue
    }
    let is_cyclic = comp.length() > 1 || has_self_loop(comp[0])
    let ext_deps = transitive_external_deps(comp)
    if is_cyclic {
      // Shared cycle digest over sorted member (interface|body) multiset + sorted external deps.
      // Independent of member LogicalDefId names or traversal starting point!
      let member_sigs : Array[String] = []
      for m in comp {
        match handles.get(m) {
          Some(h) =>
            member_sigs.push(h.interface.to_string() + "|" + h.body.to_string())
          None => ()
        }
      }
      member_sigs.sort()
      let dep_lines : Array[String] = []
      for dep in ext_deps {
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
      payload.write_string("scc_size:")
      payload.write_string(member_sigs.length().to_string())
      for ms in member_sigs {
        payload.write_string("\nmember:")
        payload.write_string(ms)
      }
      payload.write_string("\ndep_count:")
      payload.write_string(sorted_deps.length().to_string())
      for line in sorted_deps {
        payload.write_string("\ndep:")
        payload.write_string(line)
      }
      let shared_digest = ClosureDigest::from_hex(
        sha256_domain_hex("mbt-scc-closure/1", payload.to_string()),
      )
      for m in comp {
        closure_by_def.set(m, shared_digest)
        cyclic_map.set(m.to_string(), m)
      }
    } else {
      let u = comp[0]
      match handles.get(u) {
        Some(h) =>
          closure_by_def.set(u, compute_closure_digest(h, ext_deps))
        None => ()
      }
    }
  }

  {
    components: sccs,
    closure_by_def,
    cyclic_defs: sorted_logical_values(cyclic_map),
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
