///|
/// ALG-004 (Bounded role projection) and ALG-005 (Revision-bound EARS & Quint emitters).
/// Preserves role, event, guard, allowed effects, and stable clause IDs across local
/// role projections, EARS markdown specifications, and finite Quint modules.

///|
#derive(Eq, Debug)
pub(all) struct GuardDecl {
  guard_id : String
  clause_id : String
  predicate_expr : String
  description : String
}

///|
#derive(Eq, Debug)
pub(all) struct GlobalTransition {
  clause_id : String
  from_state : String
  to_state : String
  actor_role : String
  recipient_roles : Array[String]
  event_name : String
  guard_id : String
  allowed_effects : Array[String]
  requirement_text : String
  crosses_boundary : Bool
}

///|
#derive(Eq, Debug)
pub(all) struct BoundedSession {
  session_id : String
  profile_id : String
  profile_revision : String
  registry_revision : String
  roles : Array[String]
  initial_state : String
  terminal_states : Array[String]
  guards : Array[GuardDecl]
  transitions : Array[GlobalTransition]
  max_steps : Int
}

///|
#derive(Eq, Debug)
pub(all) enum LocalDirection {
  Local
  Send(Array[String])
  Receive(String)
}

///|
#derive(Eq, Debug)
pub(all) struct LocalTransition {
  clause_id : String
  role : String
  direction : LocalDirection
  from_state : String
  to_state : String
  event_name : String
  guard_id : String
  guard_predicate : String
  allowed_effects : Array[String]
}

///|
#derive(Eq, Debug)
pub(all) struct LocalRoleMachine {
  role : String
  initial_state : String
  terminal_states : Array[String]
  transitions : Array[LocalTransition]
}

///|
#derive(Eq, Debug)
pub(all) struct RoleProjection {
  session_id : String
  reachable_states : Array[String]
  reachable_clause_ids : Array[String]
  machines : Array[LocalRoleMachine]
}

///|
pub(all) suberror ProjectionError {
  UnknownRole(String, String)
  UnknownGuard(String, String)
  InvalidStepBound(Int)
  UnguardedLoop(String, String, String)
  UninformedBranch(String, String, String, String)
  DuplicateClauseId(String)
  EmptySession(String)
}

///|
fn lookup_guard(session : BoundedSession, guard_id : String) -> GuardDecl? {
  for g in session.guards {
    if g.guard_id == guard_id {
      return Some(g)
    }
  }
  None
}

///|
fn outgoing_from(
  transitions : Array[GlobalTransition],
  state : String,
) -> Array[GlobalTransition] {
  let out : Array[GlobalTransition] = []
  for t in transitions {
    if t.from_state == state {
      out.push(t)
    }
  }
  out
}

///|
/// Collect canonical signatures of the first local actor transitions reachable by `role`
/// from `start_state` without first receiving an event notification.
fn unnotified_role_actions(
  transitions : Array[GlobalTransition],
  role : String,
  start_state : String,
  max_steps : Int,
) -> Array[String] {
  let visited : Array[String] = [start_state]
  let queue : Array[(String, Int)] = [(start_state, 0)]
  let actions : Array[String] = []
  let mut head = 0
  while head < queue.length() {
    let (cur, depth) = queue[head]
    head = head + 1
    if depth >= max_steps {
      continue
    }
    for t in outgoing_from(transitions, cur) {
      if t.actor_role == role {
        let enc = CanonicalEncoder::new("role-act")
        enc.field("ev", t.event_name)
        enc.field("guard", t.guard_id)
        enc.list_field("fx", sort_strings(t.allowed_effects))
        let sig = enc.to_string()
        if !actions.contains(sig) {
          actions.push(sig)
        }
      } else if !t.recipient_roles.contains(role) {
        if !visited.contains(t.to_state) {
          visited.push(t.to_state)
          queue.push((t.to_state, depth + 1))
        }
      }
    }
  }
  sort_strings(actions)
}

///|
fn check_loops_guarded(
  reachable_transitions : Array[GlobalTransition],
  initial_state : String,
) -> Unit raise ProjectionError {
  // DFS tracking active recursion stack and whether every cycle crosses a guarded boundary.
  let color : Map[String, Int] = Map([]) // 0/absent=unvisited, 1=visiting, 2=done
  let edge_stack : Array[GlobalTransition] = []
  fn dfs(state : String) -> Unit raise ProjectionError {
    color.set(state, 1)
    for t in outgoing_from(reachable_transitions, state) {
      if t.from_state == t.to_state {
        if !t.crosses_boundary || t.event_name.length() == 0 || t.guard_id.length() == 0 {
          raise UnguardedLoop(t.clause_id, t.from_state, t.to_state)
        }
        continue
      }
      match color.get(t.to_state) {
        Some(1) => {
          // Back-edge closing a cycle: the back-edge itself or cycle must cross a guarded event boundary
          let mut has_guarded_boundary = t.crosses_boundary &&
            t.event_name.length() > 0 &&
            t.guard_id.length() > 0
          if !t.crosses_boundary {
            raise UnguardedLoop(t.clause_id, t.from_state, t.to_state)
          }
          // Verify all edges in the closed cycle cross an event/state boundary (no silent bypass)
          let mut i = edge_stack.length() - 1
          let mut in_cycle = true
          while i >= 0 && in_cycle {
            let e = edge_stack[i]
            if !e.crosses_boundary || e.event_name.length() == 0 {
              raise UnguardedLoop(e.clause_id, e.from_state, e.to_state)
            }
            if e.crosses_boundary && e.event_name.length() > 0 && e.guard_id.length() > 0 {
              has_guarded_boundary = true
            }
            if e.from_state == t.to_state {
              in_cycle = false
            }
            i = i - 1
          }
          if !has_guarded_boundary {
            raise UnguardedLoop(t.clause_id, t.from_state, t.to_state)
          }
        }
        Some(2) => ()
        _ => {
          edge_stack.push(t)
          dfs(t.to_state)
          let _ = edge_stack.pop()
        }
      }
    }
    color.set(state, 2)
  }
  dfs(initial_state)
}

///|
/// Project a global `BoundedSession` onto local role state machines (`ALG-004`).
/// Rejects uncommunicated branches leading an uninformed role to different next steps
/// and rejects loops that bypass a modeled state or event boundary.
pub fn project_roles(
  session : BoundedSession,
) -> RoleProjection raise ProjectionError {
  if session.max_steps <= 0 {
    raise InvalidStepBound(session.max_steps)
  }
  if session.roles.is_empty() || session.transitions.is_empty() {
    raise EmptySession(session.session_id)
  }
  // Check unique clause IDs across transitions
  let seen_clauses : Array[String] = []
  for t in session.transitions {
    if seen_clauses.contains(t.clause_id) {
      raise DuplicateClauseId(t.clause_id)
    }
    seen_clauses.push(t.clause_id)
  }

  // BFS bounded reachability from initial_state
  let reachable_states : Array[String] = [session.initial_state]
  let queue : Array[(String, Int)] = [(session.initial_state, 0)]
  let reachable_transitions : Array[GlobalTransition] = []
  let reachable_clause_ids : Array[String] = []
  let mut head = 0
  while head < queue.length() {
    let (cur, depth) = queue[head]
    head = head + 1
    if depth >= session.max_steps {
      continue
    }
    for t in outgoing_from(session.transitions, cur) {
      if !session.roles.contains(t.actor_role) {
        raise UnknownRole(t.clause_id, t.actor_role)
      }
      for rcpt in t.recipient_roles {
        if !session.roles.contains(rcpt) {
          raise UnknownRole(t.clause_id, rcpt)
        }
      }
      match lookup_guard(session, t.guard_id) {
        None => raise UnknownGuard(t.clause_id, t.guard_id)
        Some(g) =>
          if g.guard_id.length() == 0 || g.predicate_expr.length() == 0 {
            raise UnknownGuard(t.clause_id, t.guard_id)
          }
      }
      if !reachable_clause_ids.contains(t.clause_id) {
        reachable_clause_ids.push(t.clause_id)
        reachable_transitions.push(t)
      }
      if !reachable_states.contains(t.to_state) {
        reachable_states.push(t.to_state)
        queue.push((t.to_state, depth + 1))
      }
    }
  }

  // Reject loops bypassing a modeled state or event boundary
  check_loops_guarded(reachable_transitions, session.initial_state)

  // Reject uncommunicated global branches leading an uninformed role to different next steps
  for st in reachable_states {
    let outs = outgoing_from(reachable_transitions, st)
    if outs.length() < 2 {
      continue
    }
    for i = 0; i < outs.length(); i = i + 1 {
      for j = i + 1; j < outs.length(); j = j + 1 {
        let t1 = outs[i]
        let t2 = outs[j]
        for role in session.roles {
          // Choosing role knows which branch it took
          if t1.actor_role == role && t2.actor_role == role {
            continue
          }
          // Role directly participating (as actor or recipient) in both branches with
          // distinct events observes which branch occurred.
          let obs1 = t1.actor_role == role || t1.recipient_roles.contains(role)
          let obs2 = t2.actor_role == role || t2.recipient_roles.contains(role)
          let informed = obs1 && obs2 && t1.event_name != t2.event_name
          if informed {
            continue
          }
          let acts1 = unnotified_role_actions(
            reachable_transitions,
            role,
            t1.to_state,
            session.max_steps,
          )
          let acts2 = unnotified_role_actions(
            reachable_transitions,
            role,
            t2.to_state,
            session.max_steps,
          )
          if acts1 != acts2 {
            raise UninformedBranch(role, st, t1.clause_id, t2.clause_id)
          }
        }
      }
    }
  }

  // Emit per-role local state machines preserving role, event, guard, and allowed effects
  let machines : Array[LocalRoleMachine] = []
  for role in session.roles {
    let local_ts : Array[LocalTransition] = []
    for t in reachable_transitions {
      let guard_pred = match lookup_guard(session, t.guard_id) {
        Some(g) => g.predicate_expr
        None => ""
      }
      if t.actor_role == role {
        let dir = if t.recipient_roles.is_empty() {
          LocalDirection::Local
        } else {
          LocalDirection::Send(t.recipient_roles.copy())
        }
        local_ts.push({
          clause_id: t.clause_id,
          role,
          direction: dir,
          from_state: t.from_state,
          to_state: t.to_state,
          event_name: t.event_name,
          guard_id: t.guard_id,
          guard_predicate: guard_pred,
          allowed_effects: t.allowed_effects.copy(),
        })
      }
      if t.recipient_roles.contains(role) && t.actor_role != role {
        local_ts.push({
          clause_id: t.clause_id,
          role,
          direction: LocalDirection::Receive(t.actor_role),
          from_state: t.from_state,
          to_state: t.to_state,
          event_name: t.event_name,
          guard_id: t.guard_id,
          guard_predicate: guard_pred,
          allowed_effects: t.allowed_effects.copy(),
        })
      }
    }
    machines.push({
      role,
      initial_state: session.initial_state,
      terminal_states: session.terminal_states.copy(),
      transitions: local_ts,
    })
  }

  {
    session_id: session.session_id,
    reachable_states,
    reachable_clause_ids,
    machines,
  }
}

///|
pub fn RoleProjection::machine_for(
  self : RoleProjection,
  role : String,
) -> LocalRoleMachine? {
  for m in self.machines {
    if m.role == role {
      return Some(m)
    }
  }
  None
}

///|
/// Revision binding shared across canonical session description, EARS output,
/// and finite Quint projection (`ALG-005`).
#derive(Eq, Debug)
pub(all) struct RevisionBinding {
  session_id : String
  profile_id : String
  profile_revision : String
  registry_revision : String
  description_digest : @ct.Digest32
  artifact_revision_digest : @ct.Digest32
  clause_ids : Array[String]
  guard_digests : Array[(String, String, String)]
}

///|
pub fn compute_revision_binding(session : BoundedSession) -> RevisionBinding {
  let desc = CanonicalEncoder::new("bounded-session")
  desc.field("session_id", session.session_id)
  desc.list_field("roles", session.roles)
  desc.field("initial", session.initial_state)
  desc.list_field("terminals", session.terminal_states)
  desc.int_field("max_steps", session.max_steps)

  let guard_digests : Array[(String, String, String)] = []
  for g in session.guards {
    desc.field("guard_id", g.guard_id)
    desc.field("guard_clause", g.clause_id)
    desc.field("guard_pred", g.predicate_expr)
    desc.field("guard_desc", g.description)
    let genc = CanonicalEncoder::new("guard")
    genc.field("clause", g.clause_id)
    genc.field("id", g.guard_id)
    genc.field("pred", g.predicate_expr)
    guard_digests.push((g.clause_id, g.guard_id, genc.digest().to_hex()))
  }

  let clause_ids : Array[String] = []
  for t in session.transitions {
    clause_ids.push(t.clause_id)
    desc.field("clause", t.clause_id)
    desc.field("from", t.from_state)
    desc.field("to", t.to_state)
    desc.field("actor", t.actor_role)
    desc.list_field("rcpts", t.recipient_roles)
    desc.field("ev", t.event_name)
    desc.field("guard", t.guard_id)
    desc.list_field("fx", t.allowed_effects)
    desc.field("req", t.requirement_text)
    desc.bool_field("boundary", t.crosses_boundary)
  }
  let description_digest = desc.digest()

  let rev = CanonicalEncoder::new("artifact-revision")
  rev.field("desc", description_digest.to_hex())
  rev.field("profile_id", session.profile_id)
  rev.field("profile_rev", session.profile_revision)
  rev.field("registry_rev", session.registry_revision)
  let artifact_revision_digest = rev.digest()

  {
    session_id: session.session_id,
    profile_id: session.profile_id,
    profile_revision: session.profile_revision,
    registry_revision: session.registry_revision,
    description_digest,
    artifact_revision_digest,
    clause_ids,
    guard_digests,
  }
}

///|
#derive(Eq, Debug)
pub(all) struct EarsClause {
  clause_id : String
  guard_id : String
  guard_predicate : String
  requirement_text : String
  clause_digest : @ct.Digest32
}

///|
#derive(Eq, Debug)
pub(all) struct EarsArtifact {
  binding : RevisionBinding
  clauses : Array[EarsClause]
  rendered_markdown : String
}

///|
#derive(Eq, Debug)
pub(all) struct QuintArtifact {
  binding : RevisionBinding
  module_name : String
  emitted_clauses : Array[(String, String)]
  rendered_quint : String
}

///|
/// Emit revision-bound EARS requirements Markdown preserving stable clause IDs (`ALG-005`).
pub fn emit_ears_artifact(
  session : BoundedSession,
) -> EarsArtifact raise ProjectionError {
  let _ = project_roles(session)
  let binding = compute_revision_binding(session)
  let clauses : Array[EarsClause] = []
  let sb = StringBuilder(capacity=1024)
  sb.write_string("# EARS Projection: ")
  sb.write_string(session.session_id)
  sb.write_string("\n\n")
  sb.write_string("- revision_digest: ")
  sb.write_string(binding.artifact_revision_digest.to_hex())
  sb.write_string("\n- description_digest: ")
  sb.write_string(binding.description_digest.to_hex())
  sb.write_string("\n- profile: ")
  sb.write_string(session.profile_id)
  sb.write_char('@')
  sb.write_string(session.profile_revision)
  sb.write_string("\n- registry_revision: ")
  sb.write_string(session.registry_revision)
  sb.write_string("\n\n")

  for t in session.transitions {
    let pred = match lookup_guard(session, t.guard_id) {
      Some(g) => g.predicate_expr
      None => raise UnknownGuard(t.clause_id, t.guard_id)
    }
    let cenc = CanonicalEncoder::new("ears-clause")
    cenc.field("clause_id", t.clause_id)
    cenc.field("guard_id", t.guard_id)
    cenc.field("pred", pred)
    cenc.field("req", t.requirement_text)
    clauses.push({
      clause_id: t.clause_id,
      guard_id: t.guard_id,
      guard_predicate: pred,
      requirement_text: t.requirement_text,
      clause_digest: cenc.digest(),
    })

    sb.write_string("### Clause: ")
    sb.write_string(t.clause_id)
    sb.write_string("\n")
    sb.write_string("- transition: ")
    sb.write_string(t.from_state)
    sb.write_string(" --[")
    sb.write_string(t.event_name)
    sb.write_string("]--> ")
    sb.write_string(t.to_state)
    sb.write_string(" (actor=")
    sb.write_string(t.actor_role)
    sb.write_string(")\n")
    sb.write_string("- guard: ")
    sb.write_string(t.guard_id)
    sb.write_string(" := ")
    sb.write_string(pred)
    sb.write_string("\n")
    sb.write_string("- requirement: ")
    sb.write_string(t.requirement_text)
    sb.write_string("\n\n")
  }

  { binding, clauses, rendered_markdown: sb.to_string() }
}

///|
fn escape_quint_str(s : String) -> String {
  let sb = StringBuilder(capacity=s.length() + 8)
  for ch in s {
    if ch == '\\' {
      sb.write_string("\\\\")
    } else if ch == '"' {
      sb.write_string("\\\"")
    } else {
      sb.write_char(ch)
    }
  }
  sb.to_string()
}

///|
/// Emit revision-bound finite Quint projection preserving clause IDs & guards (`ALG-005`).
pub fn emit_quint_artifact(
  session : BoundedSession,
  module_name : String,
) -> QuintArtifact raise ProjectionError {
  let _ = project_roles(session)
  let binding = compute_revision_binding(session)
  let emitted_clauses : Array[(String, String)] = []
  let sb = StringBuilder(capacity=1024)
  sb.write_string("module ")
  sb.write_string(module_name)
  sb.write_string(" {\n")
  sb.write_string("  // revision_digest: ")
  sb.write_string(binding.artifact_revision_digest.to_hex())
  sb.write_string("\n  // description_digest: ")
  sb.write_string(binding.description_digest.to_hex())
  sb.write_string("\n  // profile: ")
  sb.write_string(session.profile_id)
  sb.write_char('@')
  sb.write_string(session.profile_revision)
  sb.write_string("\n  // registry_revision: ")
  sb.write_string(session.registry_revision)
  sb.write_string("\n  pure val REVISION_DIGEST: str = \"")
  sb.write_string(binding.artifact_revision_digest.to_hex())
  sb.write_string("\"\n  pure val DESCRIPTION_DIGEST: str = \"")
  sb.write_string(binding.description_digest.to_hex())
  sb.write_string("\"\n")

  sb.write_string("  pure def guard_predicate(condition: str): str =\n")
  for i = 0; i < session.guards.length(); i = i + 1 {
    let g = session.guards[i]
    if i == 0 {
      sb.write_string("    if (condition == \"")
    } else {
      sb.write_string("    else if (condition == \"")
    }
    sb.write_string(escape_quint_str(g.guard_id))
    sb.write_string("\") \"")
    sb.write_string(escape_quint_str(g.predicate_expr))
    sb.write_string("\"\n")
  }
  sb.write_string("    else \"\"\n")

  sb.write_string(
    "  pure def allows(before: str, op: str, after: str, condition: str): bool = any {\n",
  )
  for t in session.transitions {
    emitted_clauses.push((t.clause_id, t.guard_id))
    sb.write_string("    // ")
    sb.write_string(t.clause_id)
    sb.write_string("\n    all { before == \"")
    sb.write_string(escape_quint_str(t.from_state))
    sb.write_string("\", op == \"")
    sb.write_string(escape_quint_str(t.event_name))
    sb.write_string("\", after == \"")
    sb.write_string(escape_quint_str(t.to_state))
    sb.write_string("\", condition == \"")
    sb.write_string(escape_quint_str(t.guard_id))
    sb.write_string("\" },\n")
  }
  sb.write_string("  }\n}\n")

  { binding, module_name, emitted_clauses, rendered_quint: sb.to_string() }
}

///|
#derive(Eq, Debug)
pub(all) enum ProjectionVerifyResult {
  ValidProjection(@ct.Digest32)
  StaleRevision(String, String)
  MissingClause(String)
  DroppedGuard(String, String)
}

///|
/// Independently inspect a projected EARS artifact against the current `BoundedSession` (`ALG-005`).
/// Rejects stale revisions AND independently verifies that every guard declaration appears in the rendered text.
pub fn verify_ears_projection(
  current : BoundedSession,
  artifact : EarsArtifact,
) -> ProjectionVerifyResult {
  let expected = compute_revision_binding(current)
  if artifact.binding.artifact_revision_digest !=
    expected.artifact_revision_digest ||
    artifact.binding.description_digest != expected.description_digest {
    return StaleRevision(
      expected.artifact_revision_digest.to_hex(),
      artifact.binding.artifact_revision_digest.to_hex(),
    )
  }
  for t in current.transitions {
    let clause_marker = "### Clause: " + t.clause_id
    if !artifact.rendered_markdown.contains(clause_marker) {
      return MissingClause(t.clause_id)
    }
    match lookup_guard(current, t.guard_id) {
      Some(g) => {
        let guard_marker = "- guard: " + g.guard_id + " := " + g.predicate_expr
        if !artifact.rendered_markdown.contains(guard_marker) {
          return DroppedGuard(t.clause_id, g.guard_id)
        }
      }
      None => return DroppedGuard(t.clause_id, t.guard_id)
    }
  }
  ValidProjection(expected.artifact_revision_digest)
}

///|
/// Independently inspect a projected Quint artifact against the current `BoundedSession` (`ALG-005`).
/// Rejects stale revisions AND independently checks the emitted `allows(...)` & `guard_predicate(...)`
/// clauses so a projection that silently drops a guard is caught even if headers match.
pub fn verify_quint_projection(
  current : BoundedSession,
  artifact : QuintArtifact,
) -> ProjectionVerifyResult {
  let expected = compute_revision_binding(current)
  if artifact.binding.artifact_revision_digest !=
    expected.artifact_revision_digest ||
    artifact.binding.description_digest != expected.description_digest {
    return StaleRevision(
      expected.artifact_revision_digest.to_hex(),
      artifact.binding.artifact_revision_digest.to_hex(),
    )
  }
  if !artifact.rendered_quint.contains(expected.artifact_revision_digest.to_hex()) {
    return StaleRevision(
      expected.artifact_revision_digest.to_hex(),
      "missing-in-quint-body",
    )
  }
  for t in current.transitions {
    let clause_comment = "// " + t.clause_id
    if !artifact.rendered_quint.contains(clause_comment) {
      return MissingClause(t.clause_id)
    }
    let allows_line = "all { before == \"" +
      escape_quint_str(t.from_state) +
      "\", op == \"" +
      escape_quint_str(t.event_name) +
      "\", after == \"" +
      escape_quint_str(t.to_state) +
      "\", condition == \"" +
      escape_quint_str(t.guard_id) +
      "\" }"
    if !artifact.rendered_quint.contains(allows_line) {
      return DroppedGuard(t.clause_id, t.guard_id)
    }
    match lookup_guard(current, t.guard_id) {
      Some(g) => {
        let pred_marker = "condition == \"" +
          escape_quint_str(g.guard_id) +
          "\") \"" +
          escape_quint_str(g.predicate_expr) +
          "\""
        if !artifact.rendered_quint.contains(pred_marker) {
          return DroppedGuard(t.clause_id, g.guard_id)
        }
      }
      None => return DroppedGuard(t.clause_id, t.guard_id)
    }
  }
  ValidProjection(expected.artifact_revision_digest)
}
