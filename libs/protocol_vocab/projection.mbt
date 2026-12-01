///|
/// ALG-004 (Bounded role projection with full unnotified-trace verification) and
/// ALG-005 (Revision-bound EARS & typed executable Quint emitters with complete
/// canonical structural verification binding description, checked term, profile,
/// and registry digests).

///|
#derive(Eq, Debug)
pub(all) enum StateBoolField {
  NonceReserved
  NonceSpent
  JournalHasNonce
  JournalHasAccepted
  PackageBound
  RequestBound
  ContextValid
}

///|
pub fn StateBoolField::quint_name(self : StateBoolField) -> String {
  match self {
    NonceReserved => "nonceReserved"
    NonceSpent => "nonceSpent"
    JournalHasNonce => "journalHasNonce"
    JournalHasAccepted => "journalHasAccepted"
    PackageBound => "packageBound"
    RequestBound => "requestBound"
    ContextValid => "contextValid"
  }
}

///|
#derive(Eq, Debug)
pub(all) enum StateStrField {
  Phase
  Mode
}

///|
pub fn StateStrField::quint_name(self : StateStrField) -> String {
  match self {
    Phase => "phase"
    Mode => "mode"
  }
}

///|
/// Typed finite model state over which executable Quint and MoonBit guards evaluate (`SOL-V030-04`).
#derive(Eq, Debug)
pub(all) struct GuardModelState {
  phase : String
  nonce_reserved : Bool
  nonce_spent : Bool
  journal_has_nonce : Bool
  journal_has_accepted : Bool
  package_bound : Bool
  request_bound : Bool
  context_valid : Bool
  mode : String
  step_count : Int
}

///|
pub fn GuardModelState::default() -> GuardModelState {
  {
    phase: "ready",
    nonce_reserved: false,
    nonce_spent: false,
    journal_has_nonce: false,
    journal_has_accepted: false,
    package_bound: false,
    request_bound: false,
    context_valid: false,
    mode: "default",
    step_count: 0,
  }
}

///|
/// Typed finite boolean guard expression AST compiled to executable Quint boolean predicates (`SOL-V030-04`).
#derive(Eq, Debug)
pub(all) enum GuardExpr {
  GBoolLit(Bool)
  GFlag(StateBoolField)
  GStrEq(StateStrField, String)
  GStepLt(Int)
  GStepLe(Int)
  GNot(GuardExpr)
  GAnd(GuardExpr, GuardExpr)
  GOr(GuardExpr, GuardExpr)
}

///|
pub fn GuardExpr::eval(self : GuardExpr, st : GuardModelState) -> Bool {
  match self {
    GBoolLit(b) => b
    GFlag(NonceReserved) => st.nonce_reserved
    GFlag(NonceSpent) => st.nonce_spent
    GFlag(JournalHasNonce) => st.journal_has_nonce
    GFlag(JournalHasAccepted) => st.journal_has_accepted
    GFlag(PackageBound) => st.package_bound
    GFlag(RequestBound) => st.request_bound
    GFlag(ContextValid) => st.context_valid
    GStrEq(Phase, v) => st.phase == v
    GStrEq(Mode, v) => st.mode == v
    GStepLt(n) => st.step_count < n
    GStepLe(n) => st.step_count <= n
    GNot(inner) => !inner.eval(st)
    GAnd(l, r) => l.eval(st) && r.eval(st)
    GOr(l, r) => l.eval(st) || r.eval(st)
  }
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
/// Emit a typed executable Quint boolean expression over `st: ModelState`.
pub fn GuardExpr::to_quint(self : GuardExpr) -> String {
  match self {
    GBoolLit(true) => "true"
    GBoolLit(false) => "false"
    GFlag(f) => "st." + f.quint_name()
    GStrEq(f, v) =>
      "(st." + f.quint_name() + " == \"" + escape_quint_str(v) + "\")"
    GStepLt(n) => "(st.stepCount < " + n.to_string() + ")"
    GStepLe(n) => "(st.stepCount <= " + n.to_string() + ")"
    GNot(inner) => "(not(" + inner.to_quint() + "))"
    GAnd(l, r) => "(" + l.to_quint() + " and " + r.to_quint() + ")"
    GOr(l, r) => "(" + l.to_quint() + " or " + r.to_quint() + ")"
  }
}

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
  UnsupportedGuardPredicate(String, String)
  InvalidStepBound(Int)
  UnguardedLoop(String, String, String)
  UninformedBranch(String, String, String, String)
  DuplicateClauseId(String)
  EmptySession(String)
  RevisionBindingMismatch(String)
}

// ============================================================================
// Strict finite typed guard predicate parser (rejects out-of-fragment syntax)
// ============================================================================

///|
priv enum GToken {
  TIdent(String)
  TStr(String)
  TInt(Int)
  TLParen
  TRParen
  TEqEq
  TNotEq
  TLt
  TLe
  TBang
}

///|
fn is_ident_start(ch : Char) -> Bool {
  (ch >= 'a' && ch <= 'z') || (ch >= 'A' && ch <= 'Z') || ch == '_'
}

///|
fn is_ident_char(ch : Char) -> Bool {
  is_ident_start(ch) || (ch >= '0' && ch <= '9')
}

///|
fn is_digit(ch : Char) -> Bool {
  ch >= '0' && ch <= '9'
}

///|
fn tokenize_guard(
  guard_id : String,
  src : String,
) -> Array[GToken] raise ProjectionError {
  let chars : Array[Char] = []
  for ch in src {
    chars.push(ch)
  }
  let n = chars.length()
  let tokens : Array[GToken] = []
  let mut i = 0
  while i < n {
    let ch = chars[i]
    if ch == ' ' || ch == '\t' || ch == '\n' || ch == '\r' {
      i = i + 1
    } else if ch == '(' {
      tokens.push(TLParen)
      i = i + 1
    } else if ch == ')' {
      tokens.push(TRParen)
      i = i + 1
    } else if ch == '=' {
      if i + 1 < n && chars[i + 1] == '=' {
        tokens.push(TEqEq)
        i = i + 2
      } else {
        raise UnsupportedGuardPredicate(guard_id, src)
      }
    } else if ch == '!' {
      if i + 1 < n && chars[i + 1] == '=' {
        tokens.push(TNotEq)
        i = i + 2
      } else {
        tokens.push(TBang)
        i = i + 1
      }
    } else if ch == '<' {
      if i + 1 < n && chars[i + 1] == '=' {
        tokens.push(TLe)
        i = i + 2
      } else {
        tokens.push(TLt)
        i = i + 1
      }
    } else if ch == '"' {
      i = i + 1
      let sb = StringBuilder(capacity=32)
      let mut closed = false
      while i < n {
        let c = chars[i]
        if c == '\\' && i + 1 < n {
          let nxt = chars[i + 1]
          if nxt == '"' || nxt == '\\' {
            sb.write_char(nxt)
            i = i + 2
          } else {
            raise UnsupportedGuardPredicate(guard_id, src)
          }
        } else if c == '"' {
          closed = true
          i = i + 1
          break
        } else {
          sb.write_char(c)
          i = i + 1
        }
      }
      if !closed {
        raise UnsupportedGuardPredicate(guard_id, src)
      }
      tokens.push(TStr(sb.to_string()))
    } else if is_digit(ch) {
      let mut val = 0
      while i < n && is_digit(chars[i]) {
        let d = chars[i].to_int() - '0'.to_int()
        if val > 100000000 {
          raise UnsupportedGuardPredicate(guard_id, src)
        }
        val = val * 10 + d
        i = i + 1
      }
      tokens.push(TInt(val))
    } else if is_ident_start(ch) {
      let sb = StringBuilder(capacity=24)
      while i < n && is_ident_char(chars[i]) {
        sb.write_char(chars[i])
        i = i + 1
      }
      tokens.push(TIdent(sb.to_string()))
    } else {
      raise UnsupportedGuardPredicate(guard_id, src)
    }
  }
  tokens
}

///|
priv struct GuardParser {
  guard_id : String
  src : String
  tokens : Array[GToken]
  mut pos : Int
}

///|
fn GuardParser::peek(self : GuardParser) -> GToken? {
  if self.pos < self.tokens.length() {
    Some(self.tokens[self.pos])
  } else {
    None
  }
}

///|
fn GuardParser::advance(self : GuardParser) -> GToken raise ProjectionError {
  if self.pos < self.tokens.length() {
    let t = self.tokens[self.pos]
    self.pos = self.pos + 1
    t
  } else {
    raise UnsupportedGuardPredicate(self.guard_id, self.src)
  }
}

///|
fn GuardParser::parse_or(self : GuardParser) -> GuardExpr raise ProjectionError {
  let mut left = self.parse_and()
  while true {
    match self.peek() {
      Some(TIdent("or")) => {
        let _ = self.advance()
        let right = self.parse_and()
        left = GOr(left, right)
      }
      _ => break
    }
  }
  left
}

///|
fn GuardParser::parse_and(self : GuardParser) -> GuardExpr raise ProjectionError {
  let mut left = self.parse_unary()
  while true {
    match self.peek() {
      Some(TIdent("and")) => {
        let _ = self.advance()
        let right = self.parse_unary()
        left = GAnd(left, right)
      }
      _ => break
    }
  }
  left
}

///|
fn GuardParser::parse_unary(
  self : GuardParser,
) -> GuardExpr raise ProjectionError {
  match self.peek() {
    Some(TBang) => {
      let _ = self.advance()
      GNot(self.parse_unary())
    }
    Some(TIdent("not")) => {
      let _ = self.advance()
      match self.advance() {
        TLParen => {
          let inner = self.parse_or()
          match self.advance() {
            TRParen => GNot(inner)
            _ => raise UnsupportedGuardPredicate(self.guard_id, self.src)
          }
        }
        _ => raise UnsupportedGuardPredicate(self.guard_id, self.src)
      }
    }
    _ => self.parse_atom()
  }
}

///|
fn GuardParser::parse_str_cmp(
  self : GuardParser,
  field : StateStrField,
) -> GuardExpr raise ProjectionError {
  let op = self.advance()
  let rhs = match self.advance() {
    TStr(s) => s
    TIdent(s) => s
    _ => raise UnsupportedGuardPredicate(self.guard_id, self.src)
  }
  match op {
    TEqEq => GStrEq(field, rhs)
    TNotEq => GNot(GStrEq(field, rhs))
    _ => raise UnsupportedGuardPredicate(self.guard_id, self.src)
  }
}

///|
fn GuardParser::parse_atom(
  self : GuardParser,
) -> GuardExpr raise ProjectionError {
  match self.advance() {
    TLParen => {
      let inner = self.parse_or()
      match self.advance() {
        TRParen => inner
        _ => raise UnsupportedGuardPredicate(self.guard_id, self.src)
      }
    }
    TIdent("true") => GBoolLit(true)
    TIdent("false") => GBoolLit(false)
    TIdent("nonceReserved") => GFlag(NonceReserved)
    TIdent("nonceSpent") => GFlag(NonceSpent)
    TIdent("journalHasNonce") => GFlag(JournalHasNonce)
    TIdent("journalHasAccepted") => GFlag(JournalHasAccepted)
    TIdent("packageBound") => GFlag(PackageBound)
    TIdent("requestBound") => GFlag(RequestBound)
    TIdent("contextValid") => GFlag(ContextValid)
    TIdent("phase") => self.parse_str_cmp(Phase)
    TIdent("mode") => self.parse_str_cmp(Mode)
    TIdent("stepCount") => {
      let op = self.advance()
      let rhs = match self.advance() {
        TInt(v) => v
        _ => raise UnsupportedGuardPredicate(self.guard_id, self.src)
      }
      match op {
        TLt => GStepLt(rhs)
        TLe => GStepLe(rhs)
        _ => raise UnsupportedGuardPredicate(self.guard_id, self.src)
      }
    }
    _ => raise UnsupportedGuardPredicate(self.guard_id, self.src)
  }
}

///|
/// Parse and typecheck a guard predicate string against the supported finite fragment (`SOL-V030-04`).
/// Rejects arbitrary strings, unknown identifiers, or unsupported operators with `UnsupportedGuardPredicate`.
pub fn parse_guard_expr(
  guard_id : String,
  predicate_expr : String,
) -> GuardExpr raise ProjectionError {
  let tokens = tokenize_guard(guard_id, predicate_expr)
  if tokens.is_empty() {
    raise UnsupportedGuardPredicate(guard_id, predicate_expr)
  }
  let parser : GuardParser = { guard_id, src: predicate_expr, tokens, pos: 0 }
  let expr = parser.parse_or()
  if parser.pos != parser.tokens.length() {
    raise UnsupportedGuardPredicate(guard_id, predicate_expr)
  }
  expr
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
/// Canonical local action signature encoding direction (`Local` vs `Send`),
/// sorted recipient roles, event name, guard ID, and allowed effects (`RB-29` Part B).
fn action_signature(t : GlobalTransition) -> String {
  let enc = CanonicalEncoder::new("role-act")
  let dir = if t.recipient_roles.is_empty() { "local" } else { "send" }
  enc.field("dir", dir)
  enc.list_field("rcpts", sort_strings(t.recipient_roles))
  enc.field("ev", t.event_name)
  enc.field("guard", t.guard_id)
  enc.list_field("fx", sort_strings(t.allowed_effects))
  enc.to_string()
}

///|
/// Build a canonical branching-time local behavior signature for `role` starting from
/// `start_state` up to a `Receive` notification boundary or step bound, AND record every
/// reachable `(actor_trace_prefix, sender_and_event, target_state)` continuation (`RB-29`).
fn collect_unnotified_behavior(
  transitions : Array[GlobalTransition],
  role : String,
  start_state : String,
  max_steps : Int,
) -> (String, Array[(String, String, String)]) {
  let receives : Array[(String, String, String)] = []

  fn build_tree(
    state : String,
    depth : Int,
    prefix : String,
    visited_silent : Array[String],
  ) -> String {
    if depth >= max_steps {
      return "BOUND"
    }
    let outs = outgoing_from(transitions, state)
    if outs.is_empty() {
      return "END"
    }
    let branches : Array[String] = []
    let mut progressed = false
    for t in outs {
      if t.actor_role == role {
        progressed = true
        let sig = action_signature(t)
        let next_prefix = if prefix.length() == 0 {
          sig
        } else {
          prefix + "->" + sig
        }
        let child = build_tree(t.to_state, depth + 1, next_prefix, [])
        let item = "ACT(" + sig + ")=>" + child
        if !branches.contains(item) {
          branches.push(item)
        }
      } else if t.recipient_roles.contains(role) {
        progressed = true
        let item = "WAIT_RECV"
        if !branches.contains(item) {
          branches.push(item)
        }
        let rec_entry = (prefix, t.actor_role + ":" + t.event_name, t.to_state)
        if !receives.contains(rec_entry) {
          receives.push(rec_entry)
        }
      } else if !visited_silent.contains(t.to_state) {
        progressed = true
        let next_vis = visited_silent.copy()
        next_vis.push(t.to_state)
        let child = build_tree(t.to_state, depth + 1, prefix, next_vis)
        if !branches.contains(child) {
          branches.push(child)
        }
      }
    }
    if !progressed {
      return "CYCLE"
    }
    let sorted = sort_strings(branches)
    if sorted.length() == 1 {
      sorted[0]
    } else {
      let enc = CanonicalEncoder::new("node")
      enc.list_field("b", sorted)
      enc.to_string()
    }
  }

  let tree = build_tree(start_state, 0, "", [start_state])
  (tree, receives)
}

///|
/// Return true iff an unnotified `role` can exhibit different complete local behavior
/// starting from `s1` vs `s2` up to receiving a distinguishing notification (`RB-29`, `ALG-004`).
fn unnotified_behavior_diverges(
  transitions : Array[GlobalTransition],
  role : String,
  s1 : String,
  s2 : String,
  max_steps : Int,
) -> Bool {
  let queue : Array[(String, String)] = [(s1, s2)]
  let seen : Array[String] = [s1 + "\u0000" + s2]
  let mut head = 0
  while head < queue.length() {
    let (a, b) = queue[head]
    head = head + 1
    if a == b {
      continue
    }
    let (tree_a, recvs_a) = collect_unnotified_behavior(
      transitions,
      role,
      a,
      max_steps,
    )
    let (tree_b, recvs_b) = collect_unnotified_behavior(
      transitions,
      role,
      b,
      max_steps,
    )
    if tree_a != tree_b {
      return true
    }
    // If both branches can deliver the exact SAME sender:event after the same local prefix,
    // receiving that event does NOT inform the role, so continuations must also match.
    for ra in recvs_a {
      for rb in recvs_b {
        if ra.0 == rb.0 && ra.1 == rb.1 {
          let pair_key = ra.2 + "\u0000" + rb.2
          if !seen.contains(pair_key) {
            seen.push(pair_key)
            queue.push((ra.2, rb.2))
          }
        }
      }
    }
  }
  false
}

///|
fn check_loops_guarded(
  reachable_transitions : Array[GlobalTransition],
  initial_state : String,
) -> Unit raise ProjectionError {
  let color : Map[String, Int] = Map([])
  let edge_stack : Array[GlobalTransition] = []
  fn dfs(state : String) -> Unit raise ProjectionError {
    color.set(state, 1)
    for t in outgoing_from(reachable_transitions, state) {
      if t.from_state == t.to_state {
        if !t.crosses_boundary ||
          t.event_name.length() == 0 ||
          t.guard_id.length() == 0 {
          raise UnguardedLoop(t.clause_id, t.from_state, t.to_state)
        }
        continue
      }
      match color.get(t.to_state) {
        Some(1) => {
          let mut has_guarded_boundary = t.crosses_boundary &&
            t.event_name.length() > 0 &&
            t.guard_id.length() > 0
          if !t.crosses_boundary {
            raise UnguardedLoop(t.clause_id, t.from_state, t.to_state)
          }
          let mut i = edge_stack.length() - 1
          let mut in_cycle = true
          while i >= 0 && in_cycle {
            let e = edge_stack[i]
            if !e.crosses_boundary || e.event_name.length() == 0 {
              raise UnguardedLoop(e.clause_id, e.from_state, e.to_state)
            }
            if e.crosses_boundary &&
              e.event_name.length() > 0 &&
              e.guard_id.length() > 0 {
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
/// Project a global `BoundedSession` onto local role state machines (`ALG-004`, `RB-29`).
/// Rejects uncommunicated branches leading an uninformed role to different complete local
/// behaviors up to notification, rejects unguarded loops, and rejects guards outside the
/// supported finite typed predicate fragment.
pub fn project_roles(
  session : BoundedSession,
) -> RoleProjection raise ProjectionError {
  if session.max_steps <= 0 {
    raise InvalidStepBound(session.max_steps)
  }
  if session.roles.is_empty() || session.transitions.is_empty() {
    raise EmptySession(session.session_id)
  }
  // Validate unique clause IDs and verify every declared guard compiles in the supported finite fragment
  let seen_clauses : Array[String] = []
  for t in session.transitions {
    if seen_clauses.contains(t.clause_id) {
      raise DuplicateClauseId(t.clause_id)
    }
    seen_clauses.push(t.clause_id)
  }
  for g in session.guards {
    let _ = parse_guard_expr(g.guard_id, g.predicate_expr)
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
        Some(g) => {
          if g.guard_id.length() == 0 || g.predicate_expr.length() == 0 {
            raise UnknownGuard(t.clause_id, t.guard_id)
          }
          let _ = parse_guard_expr(g.guard_id, g.predicate_expr)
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

  // Reject uncommunicated global branches leading an uninformed role to divergent local behavior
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
          if t1.actor_role == role && t2.actor_role == role {
            continue
          }
          let obs1 = t1.actor_role == role || t1.recipient_roles.contains(role)
          let obs2 = t2.actor_role == role || t2.recipient_roles.contains(role)
          let informed = obs1 && obs2 && t1.event_name != t2.event_name
          if informed {
            continue
          }
          if unnotified_behavior_diverges(
              reachable_transitions,
              role,
              t1.to_state,
              t2.to_state,
              session.max_steps,
            ) {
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

// ============================================================================
// ALG-005 + SOL-V030-04 + RB-29: Revision binding & executable EARS/Quint emitters
// ============================================================================

///|
/// Cryptographic provenance context binding projections to the checked protocol term,
/// profile digest, and primitive registry digest (`RB-29`, `ALG-005`).
#derive(Eq, Debug)
pub(all) struct ProjectionContext {
  checked_protocol_id : String
  checked_description_digest : @ct.Digest32
  profile_id : String
  profile_revision : String
  profile_digest : @ct.Digest32
  registry_revision : String
  registry_digest : @ct.Digest32
}

///|
pub fn ProjectionContext::from_checked(
  checked : CheckedProtocol,
  profile : ProtocolProfile,
  registry : PrimitiveRegistry,
) -> ProjectionContext raise ProjectionError {
  let live_profile_digest = profile.digest()
  let live_registry_digest = registry.digest()
  if checked.profile_id != profile.profile_id ||
    checked.profile_revision != profile.revision ||
    checked.registry_revision != registry.revision ||
    checked.profile_digest != live_profile_digest ||
    checked.registry_digest != live_registry_digest {
    raise RevisionBindingMismatch(
      "checked protocol does not match supplied profile or registry digest/revision",
    )
  }
  {
    checked_protocol_id: checked.protocol_id,
    checked_description_digest: checked.description_digest,
    profile_id: profile.profile_id,
    profile_revision: profile.revision,
    profile_digest: live_profile_digest,
    registry_revision: registry.revision,
    registry_digest: live_registry_digest,
  }
}

///|
/// Revision binding shared across canonical session description, checked protocol digest,
/// profile digest, registry digest, EARS output, and executable Quint projection (`ALG-005`, `RB-29`).
#derive(Eq, Debug)
pub(all) struct RevisionBinding {
  session_id : String
  checked_protocol_id : String
  profile_id : String
  profile_revision : String
  registry_revision : String
  description_digest : @ct.Digest32
  checked_description_digest : @ct.Digest32
  profile_digest : @ct.Digest32
  registry_digest : @ct.Digest32
  artifact_revision_digest : @ct.Digest32
  clause_ids : Array[String]
  guard_digests : Array[(String, String, String)]
}

///|
pub fn compute_revision_binding(
  session : BoundedSession,
  ctx : ProjectionContext,
) -> RevisionBinding raise ProjectionError {
  if session.profile_id != ctx.profile_id ||
    session.profile_revision != ctx.profile_revision ||
    session.registry_revision != ctx.registry_revision {
    raise RevisionBindingMismatch(
      "session profile/registry revision disagrees with ProjectionContext",
    )
  }
  let desc = CanonicalEncoder::new("bounded-session")
  desc.field("session_id", session.session_id)
  desc.list_field("roles", session.roles)
  desc.field("initial", session.initial_state)
  desc.list_field("terminals", session.terminal_states)
  desc.int_field("max_steps", session.max_steps)

  let guard_digests : Array[(String, String, String)] = []
  for g in session.guards {
    let compiled = parse_guard_expr(g.guard_id, g.predicate_expr)
    let quint_expr = compiled.to_quint()
    desc.field("guard_id", g.guard_id)
    desc.field("guard_clause", g.clause_id)
    desc.field("guard_pred", g.predicate_expr)
    desc.field("guard_quint", quint_expr)
    desc.field("guard_desc", g.description)
    let genc = CanonicalEncoder::new("guard")
    genc.field("clause", g.clause_id)
    genc.field("id", g.guard_id)
    genc.field("pred", g.predicate_expr)
    genc.field("quint", quint_expr)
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
  rev.field("session_desc", description_digest.to_hex())
  rev.field("checked_desc", ctx.checked_description_digest.to_hex())
  rev.field("profile_id", ctx.profile_id)
  rev.field("profile_rev", ctx.profile_revision)
  rev.field("profile_digest", ctx.profile_digest.to_hex())
  rev.field("registry_rev", ctx.registry_revision)
  rev.field("registry_digest", ctx.registry_digest.to_hex())
  let artifact_revision_digest = rev.digest()

  {
    session_id: session.session_id,
    checked_protocol_id: ctx.checked_protocol_id,
    profile_id: ctx.profile_id,
    profile_revision: ctx.profile_revision,
    registry_revision: ctx.registry_revision,
    description_digest,
    checked_description_digest: ctx.checked_description_digest,
    profile_digest: ctx.profile_digest,
    registry_digest: ctx.registry_digest,
    artifact_revision_digest,
    clause_ids,
    guard_digests,
  }
}

///|
fn guard_fn_name(clause_id : String) -> String {
  let sb = StringBuilder(capacity=clause_id.length() + 8)
  sb.write_string("guard_")
  for ch in clause_id {
    if is_ident_char(ch) {
      sb.write_char(ch)
    } else {
      sb.write_char('_')
    }
  }
  sb.to_string()
}

///|
#derive(Eq, Debug)
pub(all) struct EarsClause {
  clause_id : String
  guard_id : String
  guard_predicate : String
  guard_quint_expr : String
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
/// Emit revision-bound EARS requirements Markdown preserving stable clause IDs and
/// binding session, checked term, profile, and registry digests (`ALG-005`, `RB-29`).
pub fn emit_ears_artifact(
  session : BoundedSession,
  ctx : ProjectionContext,
) -> EarsArtifact raise ProjectionError {
  let _ = project_roles(session)
  let binding = compute_revision_binding(session, ctx)
  let clauses : Array[EarsClause] = []
  let sb = StringBuilder(capacity=1024)
  sb.write_string("# EARS Projection: ")
  sb.write_string(session.session_id)
  sb.write_string("\n\n")
  sb.write_string("- revision_digest: ")
  sb.write_string(binding.artifact_revision_digest.to_hex())
  sb.write_string("\n- description_digest: ")
  sb.write_string(binding.description_digest.to_hex())
  sb.write_string("\n- checked_description_digest: ")
  sb.write_string(binding.checked_description_digest.to_hex())
  sb.write_string("\n- profile_digest: ")
  sb.write_string(binding.profile_digest.to_hex())
  sb.write_string("\n- registry_digest: ")
  sb.write_string(binding.registry_digest.to_hex())
  sb.write_string("\n- profile: ")
  sb.write_string(session.profile_id)
  sb.write_char('@')
  sb.write_string(session.profile_revision)
  sb.write_string("\n- registry_revision: ")
  sb.write_string(session.registry_revision)
  sb.write_string("\n\n")

  for t in session.transitions {
    let g = match lookup_guard(session, t.guard_id) {
      Some(gd) => gd
      None => raise UnknownGuard(t.clause_id, t.guard_id)
    }
    let compiled = parse_guard_expr(g.guard_id, g.predicate_expr)
    let quint_expr = compiled.to_quint()
    let cenc = CanonicalEncoder::new("ears-clause")
    cenc.field("clause_id", t.clause_id)
    cenc.field("guard_id", t.guard_id)
    cenc.field("pred", g.predicate_expr)
    cenc.field("quint", quint_expr)
    cenc.field("req", t.requirement_text)
    clauses.push({
      clause_id: t.clause_id,
      guard_id: t.guard_id,
      guard_predicate: g.predicate_expr,
      guard_quint_expr: quint_expr,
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
    sb.write_string(g.predicate_expr)
    sb.write_string("\n")
    sb.write_string("- executable_guard: ")
    sb.write_string(quint_expr)
    sb.write_string("\n")
    sb.write_string("- requirement: ")
    sb.write_string(t.requirement_text)
    sb.write_string("\n\n")
  }

  { binding, clauses, rendered_markdown: sb.to_string() }
}

///|
/// Emit a revision-bound executable Quint module where every guard compiles to a typed
/// boolean function over `ModelState` evaluated directly inside `allows(st, op, after)` (`SOL-V030-04`).
pub fn emit_quint_artifact(
  session : BoundedSession,
  ctx : ProjectionContext,
  module_name : String,
) -> QuintArtifact raise ProjectionError {
  let _ = project_roles(session)
  let binding = compute_revision_binding(session, ctx)
  let emitted_clauses : Array[(String, String)] = []
  let sb = StringBuilder(capacity=2048)
  sb.write_string("module ")
  sb.write_string(module_name)
  sb.write_string(" {\n")
  sb.write_string("  // revision_digest: ")
  sb.write_string(binding.artifact_revision_digest.to_hex())
  sb.write_string("\n  // description_digest: ")
  sb.write_string(binding.description_digest.to_hex())
  sb.write_string("\n  // checked_description_digest: ")
  sb.write_string(binding.checked_description_digest.to_hex())
  sb.write_string("\n  // profile_digest: ")
  sb.write_string(binding.profile_digest.to_hex())
  sb.write_string("\n  // registry_digest: ")
  sb.write_string(binding.registry_digest.to_hex())
  sb.write_string("\n  type ModelState = {\n")
  sb.write_string("    phase: str,\n")
  sb.write_string("    nonceReserved: bool,\n")
  sb.write_string("    nonceSpent: bool,\n")
  sb.write_string("    journalHasNonce: bool,\n")
  sb.write_string("    journalHasAccepted: bool,\n")
  sb.write_string("    packageBound: bool,\n")
  sb.write_string("    requestBound: bool,\n")
  sb.write_string("    contextValid: bool,\n")
  sb.write_string("    mode: str,\n")
  sb.write_string("    stepCount: int\n")
  sb.write_string("  }\n")
  sb.write_string("  pure val REVISION_DIGEST: str = \"")
  sb.write_string(binding.artifact_revision_digest.to_hex())
  sb.write_string("\"\n  pure val DESCRIPTION_DIGEST: str = \"")
  sb.write_string(binding.description_digest.to_hex())
  sb.write_string("\"\n  pure val CHECKED_DIGEST: str = \"")
  sb.write_string(binding.checked_description_digest.to_hex())
  sb.write_string("\"\n  pure val PROFILE_DIGEST: str = \"")
  sb.write_string(binding.profile_digest.to_hex())
  sb.write_string("\"\n  pure val REGISTRY_DIGEST: str = \"")
  sb.write_string(binding.registry_digest.to_hex())
  sb.write_string("\"\n")

  // Emit one typed executable guard predicate per clause transition
  for t in session.transitions {
    let g = match lookup_guard(session, t.guard_id) {
      Some(gd) => gd
      None => raise UnknownGuard(t.clause_id, t.guard_id)
    }
    let compiled = parse_guard_expr(g.guard_id, g.predicate_expr)
    sb.write_string("  pure def ")
    sb.write_string(guard_fn_name(t.clause_id))
    sb.write_string("(st: ModelState): bool = ")
    sb.write_string(compiled.to_quint())
    sb.write_char('\n')
  }

  sb.write_string(
    "  pure def allows(st: ModelState, op: str, after: str): bool = any {\n",
  )
  for t in session.transitions {
    emitted_clauses.push((t.clause_id, t.guard_id))
    sb.write_string("    // clause: ")
    sb.write_string(t.clause_id)
    sb.write_string(" | guard: ")
    sb.write_string(t.guard_id)
    sb.write_string("\n    all { st.phase == \"")
    sb.write_string(escape_quint_str(t.from_state))
    sb.write_string("\", op == \"")
    sb.write_string(escape_quint_str(t.event_name))
    sb.write_string("\", after == \"")
    sb.write_string(escape_quint_str(t.to_state))
    sb.write_string("\", ")
    sb.write_string(guard_fn_name(t.clause_id))
    sb.write_string("(st) },\n")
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
  ExtraTransition(String)
  WrongGuardBinding(String, String, String)
  AlteredOrDroppedGuard(String, String)
  MalformedArtifact(String)
}

///|
fn split_lines(text : String) -> Array[String] {
  let out : Array[String] = []
  let sb = StringBuilder(capacity=128)
  for ch in text {
    if ch == '\n' {
      out.push(sb.to_string())
      sb.reset()
    } else if ch != '\r' {
      sb.write_char(ch)
    }
  }
  let rem = sb.to_string()
  if rem.length() > 0 {
    out.push(rem)
  }
  out
}

///|
fn strip_prefix(s : String, prefix : String) -> String? {
  if s.has_prefix(prefix) {
    let out = StringBuilder(capacity=s.length())
    let mut skip = prefix.length()
    for ch in s {
      if skip > 0 {
        skip = skip - 1
      } else {
        out.write_char(ch)
      }
    }
    Some(out.to_string())
  } else {
    None
  }
}

///|
fn trim_spaces(s : String) -> String {
  let chars : Array[Char] = []
  for ch in s {
    chars.push(ch)
  }
  let mut start = 0
  let mut end_idx = chars.length()
  while start < end_idx && (chars[start] == ' ' || chars[start] == '\t') {
    start = start + 1
  }
  while end_idx > start &&
        (chars[end_idx - 1] == ' ' || chars[end_idx - 1] == '\t') {
    end_idx = end_idx - 1
  }
  let sb = StringBuilder(capacity=end_idx - start)
  for i = start; i < end_idx; i = i + 1 {
    sb.write_char(chars[i])
  }
  sb.to_string()
}

///|
fn split_once(s : String, sep : String) -> (String, String)? {
  let s_chars : Array[Char] = []
  for ch in s {
    s_chars.push(ch)
  }
  let sep_chars : Array[Char] = []
  for ch in sep {
    sep_chars.push(ch)
  }
  let sn = s_chars.length()
  let pn = sep_chars.length()
  if pn == 0 || pn > sn {
    return None
  }
  for i = 0; i <= sn - pn; i = i + 1 {
    let mut matched = true
    for j = 0; j < pn; j = j + 1 {
      if s_chars[i + j] != sep_chars[j] {
        matched = false
        break
      }
    }
    if matched {
      let left = StringBuilder(capacity=i)
      for k = 0; k < i; k = k + 1 {
        left.write_char(s_chars[k])
      }
      let right = StringBuilder(capacity=sn - i - pn)
      for k = i + pn; k < sn; k = k + 1 {
        right.write_char(s_chars[k])
      }
      return Some((left.to_string(), right.to_string()))
    }
  }
  None
}

///|
priv struct ParsedEarsBlock {
  clause_id : String
  transition_line : String
  guard_id : String
  guard_predicate : String
  executable_guard : String
  requirement_text : String
}

///|
/// Complete canonical structural verifier for projected EARS artifacts (`SOL-V030-04`, `RB-29`).
/// Parses EVERY clause block structurally and verifies 1-to-1 correspondence against `current`
/// (rejecting stale digests, missing clauses, extra transitions, guards attached to the wrong
/// clause, and altered/dropped guard predicates).
pub fn verify_ears_projection(
  current : BoundedSession,
  ctx : ProjectionContext,
  artifact : EarsArtifact,
) -> ProjectionVerifyResult {
  let expected = try {
    compute_revision_binding(current, ctx)
  } catch {
    _ => return MalformedArtifact("failed to compute expected revision binding")
  }
  if artifact.binding.artifact_revision_digest !=
    expected.artifact_revision_digest ||
    artifact.binding.description_digest != expected.description_digest ||
    artifact.binding.checked_description_digest !=
    expected.checked_description_digest ||
    artifact.binding.profile_digest != expected.profile_digest ||
    artifact.binding.registry_digest != expected.registry_digest {
    return StaleRevision(
      expected.artifact_revision_digest.to_hex(),
      artifact.binding.artifact_revision_digest.to_hex(),
    )
  }

  let lines = split_lines(artifact.rendered_markdown)
  let blocks : Array[ParsedEarsBlock] = []
  let mut cur_cid : String? = None
  let mut cur_trans = ""
  let mut cur_gid = ""
  let mut cur_gpred = ""
  let mut cur_gexec = ""
  let mut cur_req = ""

  fn flush_block() -> Unit {
    match cur_cid {
      Some(cid) =>
        blocks.push({
          clause_id: cid,
          transition_line: cur_trans,
          guard_id: cur_gid,
          guard_predicate: cur_gpred,
          executable_guard: cur_gexec,
          requirement_text: cur_req,
        })
      None => ()
    }
    cur_cid = None
    cur_trans = ""
    cur_gid = ""
    cur_gpred = ""
    cur_gexec = ""
    cur_req = ""
  }

  for line in lines {
    match strip_prefix(line, "### Clause: ") {
      Some(cid) => {
        flush_block()
        cur_cid = Some(trim_spaces(cid))
        continue
      }
      None => ()
    }
    if cur_cid is Some(_) {
      match strip_prefix(line, "- transition: ") {
        Some(v) => cur_trans = trim_spaces(v)
        None =>
          match strip_prefix(line, "- guard: ") {
            Some(v) =>
              match split_once(v, " := ") {
                Some((gid, gpred)) => {
                  cur_gid = trim_spaces(gid)
                  cur_gpred = trim_spaces(gpred)
                }
                None => ()
              }
            None =>
              match strip_prefix(line, "- executable_guard: ") {
                Some(v) => cur_gexec = trim_spaces(v)
                None =>
                  match strip_prefix(line, "- requirement: ") {
                    Some(v) => cur_req = trim_spaces(v)
                    None => ()
                  }
              }
          }
      }
    }
  }
  flush_block()

  // Map parsed blocks by clause_id (detecting duplicates or extra undocumented transitions)
  let by_clause : Map[String, ParsedEarsBlock] = Map([])
  for blk in blocks {
    if by_clause.contains(blk.clause_id) {
      return ExtraTransition("duplicate EARS clause: " + blk.clause_id)
    }
    let mut known = false
    for t in current.transitions {
      if t.clause_id == blk.clause_id {
        known = true
        break
      }
    }
    if !known {
      return ExtraTransition("undocumented EARS clause: " + blk.clause_id)
    }
    by_clause.set(blk.clause_id, blk)
  }

  for t in current.transitions {
    let blk = match by_clause.get(t.clause_id) {
      Some(b) => b
      None => return MissingClause(t.clause_id)
    }
    let g = match lookup_guard(current, t.guard_id) {
      Some(gd) => gd
      None => return AlteredOrDroppedGuard(t.clause_id, t.guard_id)
    }
    let expected_quint = try {
      parse_guard_expr(g.guard_id, g.predicate_expr).to_quint()
    } catch {
      _ => return AlteredOrDroppedGuard(t.clause_id, t.guard_id)
    }
    if blk.guard_id != t.guard_id {
      return WrongGuardBinding(t.clause_id, t.guard_id, blk.guard_id)
    }
    if blk.guard_predicate != g.predicate_expr ||
      blk.executable_guard != expected_quint {
      return AlteredOrDroppedGuard(t.clause_id, t.guard_id)
    }
    let expected_trans = t.from_state +
      " --[" +
      t.event_name +
      "]--> " +
      t.to_state +
      " (actor=" +
      t.actor_role +
      ")"
    if blk.transition_line != expected_trans ||
      blk.requirement_text != t.requirement_text {
      return MalformedArtifact("clause body mismatch for " + t.clause_id)
    }
  }

  // Verify complete canonical equality against freshly re-emitted artifact (catches tampered headers/extra text)
  let canonical = try {
    emit_ears_artifact(current, ctx)
  } catch {
    _ => return MalformedArtifact("failed canonical re-emission")
  }
  if artifact.rendered_markdown != canonical.rendered_markdown {
    return StaleRevision(
      expected.artifact_revision_digest.to_hex(),
      "canonical-markdown-mismatch",
    )
  }
  ValidProjection(expected.artifact_revision_digest)
}

///|
priv struct ParsedQuintArm {
  clause_id : String
  guard_id : String
  from_state : String
  event_name : String
  to_state : String
  guard_call_fn : String
}

///|
fn extract_quoted_field(
  s : String,
  key_prefix : String,
) -> (String, String)? {
  match strip_prefix(s, key_prefix) {
    Some(rest) =>
      match split_once(rest, "\"") {
        Some((val, tail)) => Some((val, tail))
        None => None
      }
    None => None
  }
}

///|
fn parse_quint_all_arm(
  line : String,
  clause_id : String,
  guard_id : String,
) -> ParsedQuintArm? {
  let trimmed = trim_spaces(line)
  let body1 = match strip_prefix(trimmed, "all { ") {
    Some(r) => r
    None => return None
  }
  let (from_state, tail1) = match extract_quoted_field(body1, "st.phase == \"") {
    Some(p) => p
    None => return None
  }
  let (event_name, tail2) = match extract_quoted_field(tail1, ", op == \"") {
    Some(p) => p
    None => return None
  }
  let (to_state, tail3) = match extract_quoted_field(tail2, ", after == \"") {
    Some(p) => p
    None => return None
  }
  let tail4 = match strip_prefix(tail3, ", ") {
    Some(r) => r
    None => return None
  }
  let (guard_call_fn, tail5) = match split_once(tail4, "(st) }") {
    Some(p) => p
    None => return None
  }
  if tail5 != "," && tail5 != "" {
    return None
  }
  Some({ clause_id, guard_id, from_state, event_name, to_state, guard_call_fn })
}

///|
/// Complete canonical structural verifier for projected executable Quint artifacts (`SOL-V030-04`, `RB-29`).
/// Parses ALL `pure def guard_*` definitions and EVERY arm inside `allows(st, op, after)` and checks:
/// - exact 4-digest revision binding (`description`, `checked`, `profile`, `registry`),
/// - exact 1-to-1 transition set (NO missing clauses, NO extra undocumented transitions),
/// - exact guard attachment per clause (catches swapped guards across clauses),
/// - exact typed executable guard body for every active clause (catches altered or dropped guards).
pub fn verify_quint_projection(
  current : BoundedSession,
  ctx : ProjectionContext,
  artifact : QuintArtifact,
) -> ProjectionVerifyResult {
  let expected = try {
    compute_revision_binding(current, ctx)
  } catch {
    _ => return MalformedArtifact("failed to compute expected revision binding")
  }
  if artifact.binding.artifact_revision_digest !=
    expected.artifact_revision_digest ||
    artifact.binding.description_digest != expected.description_digest ||
    artifact.binding.checked_description_digest !=
    expected.checked_description_digest ||
    artifact.binding.profile_digest != expected.profile_digest ||
    artifact.binding.registry_digest != expected.registry_digest {
    return StaleRevision(
      expected.artifact_revision_digest.to_hex(),
      artifact.binding.artifact_revision_digest.to_hex(),
    )
  }

  let lines = split_lines(artifact.rendered_quint)
  let parsed_guards : Map[String, String] = Map([])
  let parsed_arms : Array[ParsedQuintArm] = []
  let mut in_allows = false
  let mut saw_allows = false
  let mut pending_meta : (String, String)? = None

  for raw_line in lines {
    let line = trim_spaces(raw_line)
    if line.length() == 0 {
      continue
    }
    if !in_allows {
      if line.has_prefix("pure def allows(") {
        in_allows = true
        saw_allows = true
        continue
      }
      match strip_prefix(line, "pure def ") {
        Some(rest) =>
          match split_once(rest, "(st: ModelState): bool = ") {
            Some((fn_name, body)) => {
              if parsed_guards.contains(fn_name) {
                return ExtraTransition("duplicate guard definition: " + fn_name)
              }
              parsed_guards.set(fn_name, trim_spaces(body))
            }
            None => ()
          }
        None => ()
      }
    } else {
      if line == "}" {
        if pending_meta is Some((cid, _)) {
          return MalformedArtifact("dangling clause comment in allows: " + cid)
        }
        in_allows = false
        continue
      }
      match strip_prefix(line, "// clause: ") {
        Some(meta) =>
          match split_once(meta, " | guard: ") {
            Some((cid, gid)) => {
              if pending_meta is Some((prev_cid, _)) {
                return MalformedArtifact(
                  "consecutive clause comments without transition arm: " +
                  prev_cid,
                )
              }
              pending_meta = Some((trim_spaces(cid), trim_spaces(gid)))
            }
            None =>
              return MalformedArtifact(
                "malformed clause metadata comment: " + line,
              )
          }
        None =>
          if line.has_prefix("all {") {
            let (cid, gid) = match pending_meta {
              Some(p) => {
                pending_meta = None
                p
              }
              None => return ExtraTransition("unlabeled transition arm: " + line)
            }
            match parse_quint_all_arm(line, cid, gid) {
              Some(arm) => parsed_arms.push(arm)
              None =>
                return AlteredOrDroppedGuard(cid, gid)
            }
          } else {
            return ExtraTransition("unexpected entry inside allows: " + line)
          }
      }
    }
  }

  if !saw_allows || in_allows {
    return MalformedArtifact("missing or unclosed allows(...) block")
  }

  // Verify every parsed arm corresponds to a known clause and detect duplicates / extra transitions
  let arms_by_clause : Map[String, ParsedQuintArm] = Map([])
  for arm in parsed_arms {
    if arms_by_clause.contains(arm.clause_id) {
      return ExtraTransition("duplicate transition arm for " + arm.clause_id)
    }
    let mut known = false
    for t in current.transitions {
      if t.clause_id == arm.clause_id {
        known = true
        break
      }
    }
    if !known {
      return ExtraTransition(
        "extra undocumented Quint transition: " + arm.clause_id,
      )
    }
    arms_by_clause.set(arm.clause_id, arm)
  }

  // Verify every expected transition has exact source/op/target, exact guard binding, and exact executable predicate!
  let expected_guard_fns : Array[String] = []
  for t in current.transitions {
    let arm = match arms_by_clause.get(t.clause_id) {
      Some(a) => a
      None => return MissingClause(t.clause_id)
    }
    let g = match lookup_guard(current, t.guard_id) {
      Some(gd) => gd
      None => return AlteredOrDroppedGuard(t.clause_id, t.guard_id)
    }
    let expected_fn = guard_fn_name(t.clause_id)
    expected_guard_fns.push(expected_fn)
    let expected_expr = try {
      parse_guard_expr(g.guard_id, g.predicate_expr).to_quint()
    } catch {
      _ => return AlteredOrDroppedGuard(t.clause_id, t.guard_id)
    }
    if arm.from_state != escape_quint_str(t.from_state) ||
      arm.event_name != escape_quint_str(t.event_name) ||
      arm.to_state != escape_quint_str(t.to_state) {
      return ExtraTransition(
        "transition endpoints altered for clause " + t.clause_id,
      )
    }
    if arm.guard_id != t.guard_id || arm.guard_call_fn != expected_fn {
      return WrongGuardBinding(
        t.clause_id,
        t.guard_id + "/" + expected_fn,
        arm.guard_id + "/" + arm.guard_call_fn,
      )
    }
    match parsed_guards.get(expected_fn) {
      Some(actual_expr) =>
        if actual_expr != expected_expr {
          return AlteredOrDroppedGuard(t.clause_id, t.guard_id)
        }
      None => return AlteredOrDroppedGuard(t.clause_id, t.guard_id)
    }
  }

  // Reject any extra unreferenced guard_* definitions
  let extra_guard_names : Array[String] = []
  parsed_guards.each(fn(k, _v) {
    if !expected_guard_fns.contains(k) {
      extra_guard_names.push(k)
    }
  })
  if !extra_guard_names.is_empty() {
    return ExtraTransition(
      "extra unreferenced guard definition: " + extra_guard_names[0],
    )
  }

  // Final canonical equivalence check (catches tampered digest constants or injected definitions)
  let canonical = try {
    emit_quint_artifact(current, ctx, artifact.module_name)
  } catch {
    _ => return MalformedArtifact("failed canonical Quint re-emission")
  }
  if artifact.rendered_quint != canonical.rendered_quint {
    return StaleRevision(
      expected.artifact_revision_digest.to_hex(),
      "canonical-quint-mismatch",
    )
  }

  ValidProjection(expected.artifact_revision_digest)
}
