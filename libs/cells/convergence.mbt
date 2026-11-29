// Agent Worktree Cells — Object-Store Convergence, Batch Bisection,
// Validation Worktree Pool, CAS Landing, and reference-transaction Role Policy.
// Authoritative spec: Sec 5 (p.6) & Sec 8 (pp.9-11).

///|
/// Decision of the hub's `reference-transaction` defense-in-depth hook (Sec 5, p.6).
#derive(Eq, Debug)
pub(all) enum RefTxDecision {
  Allow
  Veto(String)
}

///|
/// Evaluate whether `role` is allowed to mutate `refname` in the hub's `reference-transaction` hook.
/// - `refs/heads/main`: ONLY `Queue`
/// - `refs/candidates/*`: `Supervisor` (publish), `Queue` (drop after land/reject), `Collector` (orphan cleanup)
/// - `refs/salvage/*`: ONLY `Collector`
/// - Other `refs/heads/*` and `refs/tags/*`: ONLY `Queue` or `Collector`
/// - Per-worktree private `HEAD`: allowed for `Agent` (never hits shared refs/)
pub fn evaluate_ref_transaction(role : CellRole, refname : String) -> RefTxDecision {
  if refname == "HEAD" || refname == "ORIG_HEAD" || refname == "AUTO_MERGE" {
    return Allow
  }
  if has_prefix(refname, "worktrees/") && (
    refname.has_suffix("/HEAD") ||
    refname.has_suffix("/ORIG_HEAD") ||
    refname.has_suffix("/AUTO_MERGE")
  ) {
    return Allow
  }
  if refname == "refs/heads/main" {
    if role == Queue {
      return Allow
    }
    return Veto("role=" + role.as_wire_string() + " cannot modify refs/heads/main")
  }
  if has_prefix(refname, "refs/candidates/") {
    match role {
      Supervisor | Queue | Collector => return Allow
      Agent => return Veto("agent cannot write " + refname)
    }
  }
  if has_prefix(refname, "refs/salvage/") {
    if role == Collector {
      return Allow
    }
    return Veto("role=" + role.as_wire_string() + " cannot modify " + refname)
  }
  if has_prefix(refname, "refs/heads/") || has_prefix(refname, "refs/tags/") {
    match role {
      Queue | Collector => return Allow
      Agent | Supervisor =>
        return Veto("role=" + role.as_wire_string() + " cannot modify shared ref " + refname)
    }
  }
  if role == Agent {
    return Veto("agent cannot modify hub ref " + refname)
  }
  Allow
}

///|
/// Candidate submitted to the object-store merge queue.
#derive(Eq, Debug)
pub(all) struct QueuedCandidate {
  cell_id : String
  candidate_ref : String
  commit_oid : String
  base_oid : String
  enqueued_ms : Int64
}

///|
/// Result of `git merge-tree --write-tree <head> <candidate_ref>`.
#derive(Eq, Debug)
pub(all) enum MergeTreeOutcome {
  CleanTree(tree_oid~ : String)
  TextualConflict(files~ : Array[String])
}

///|
/// Mandatory sandboxed validation receipt bound to the exact tree OID and member list (P0-03 / P0-10).
#derive(Eq, Debug)
pub(all) struct ValidationReceipt {
  commit_oid : String
  tree_oid : String
  member_cells : Array[String]
  sandboxed : Bool
  passed : Bool
  slot_id : String
  lease_token : String
}

///|
/// Result of whole-program validation (`moon check`) in an exclusively leased sandboxed validation slot.
#derive(Eq, Debug)
pub(all) enum ValidationOutcome {
  ValidationPassed(receipt~ : ValidationReceipt)
  ValidationFailed(diagnostic~ : String)
}

///|
/// Outcome of trying to land a batch or single candidate.
#derive(Eq, Debug)
pub(all) struct BatchConvergenceResult {
  new_head : String
  landed : Array[String]
  textual_conflicts : Array[String]
  validation_rejected : Array[String]
}

///|
/// Queue-owned validation worktree slot (Sec 8, p.10; P0-10 exclusive lease + Effect `Pool` semantics).
#derive(Eq, Debug)
pub(all) struct ValidationSlot {
  slot_id : String
  path : String
  busy : Bool
  tainted : Bool
  generation : Int
  holder : String?
  lease_token : String?
  lease_expires_ms : Int64
  checked_out_tree : String?
}

///|
/// Per-cell supervisor handle entry (aligned with Effect `FiberMap` semantics in `libs/runtime`).
#derive(Eq, Debug)
pub(all) struct SupervisorHandle {
  cell_id : String
  pid : Int
  cgroup_unit : String
  started_ms : Int64
  active : Bool
}

///|
/// Keyed supervisor tracker mirroring `FiberMap[CellId, SupervisorHandle]`:
/// prevents duplicate supervisors per cell, supports targeted cancellation and finalizer cleanup.
pub struct SupervisorMap {
  entries : Map[String, SupervisorHandle]
}

///|
pub fn SupervisorMap::new() -> SupervisorMap {
  { entries: Map([]) }
}

///|
pub fn SupervisorMap::attach(
  self : SupervisorMap,
  handle : SupervisorHandle,
) -> Result[Unit, CellError] {
  match self.entries.get(handle.cell_id) {
    Some(existing) =>
      if existing.active {
        return Err(CellAlreadyExists("active supervisor already attached for " + handle.cell_id))
      }
    None => ()
  }
  self.entries.set(handle.cell_id, handle)
  Ok(())
}

///|
pub fn SupervisorMap::detach(self : SupervisorMap, cell_id : String) -> SupervisorHandle? {
  match self.entries.get(cell_id) {
    Some(h) => {
      let closed : SupervisorHandle = { ..h, active: false }
      self.entries.set(cell_id, closed)
      Some(closed)
    }
    None => None
  }
}

///|
pub fn SupervisorMap::active_count(self : SupervisorMap) -> Int {
  let mut n = 0
  self.entries.each(fn(_k, h) {
    if h.active {
      n = n + 1
    }
  })
  n
}

///|
/// Pure deterministic object-store convergence engine & validation pool tracker.
pub struct ConvergenceQueue {
  mut main_head : String
  history : Array[String]
  pending : Array[QueuedCandidate]
  validation_pool : Array[ValidationSlot]
  mut next_lease_seq : Int64
  mut clean_merges : Int
  mut textual_conflicts : Int
  mut validation_failures : Int
}

///|
pub fn ConvergenceQueue::new(
  initial_main_head : String,
  pool_size : Int,
  validation_root : String,
) -> ConvergenceQueue {
  let pool : Array[ValidationSlot] = []
  let mut i = 0
  while i < pool_size {
    let sid = "val-slot-" + i.to_string()
    pool.push({
      slot_id: sid,
      path: validation_root + "/" + sid,
      busy: false,
      tainted: false,
      generation: 1,
      holder: None,
      lease_token: None,
      lease_expires_ms: 0L,
      checked_out_tree: None,
    })
    i = i + 1
  }
  {
    main_head: initial_main_head,
    history: [initial_main_head],
    pending: [],
    validation_pool: pool,
    next_lease_seq: 1L,
    clean_merges: 0,
    textual_conflicts: 0,
    validation_failures: 0,
  }
}

///|
pub fn ConvergenceQueue::head(self : ConvergenceQueue) -> String {
  self.main_head
}

///|
pub fn ConvergenceQueue::enqueue(
  self : ConvergenceQueue,
  cand : QueuedCandidate,
) -> Unit {
  self.pending.push(cand)
}

///|
/// Acquire an exclusively leased queue-owned validation worktree slot (`Pool.get` + P0-10 lease fence).
pub fn ConvergenceQueue::acquire_validation_slot(
  self : ConvergenceQueue,
  holder : String,
  now_ms : Int64,
  lease_ms : Int64,
  tree_oid : String,
) -> ValidationSlot? {
  let mut i = 0
  while i < self.validation_pool.length() {
    let slot = self.validation_pool[i]
    if !slot.tainted && (!slot.busy || now_ms >= slot.lease_expires_ms) {
      let tok = "vlease-" + self.next_lease_seq.to_string()
      self.next_lease_seq = self.next_lease_seq + 1L
      let claimed : ValidationSlot = {
        ..slot,
        busy: true,
        holder: Some(holder),
        lease_token: Some(tok),
        lease_expires_ms: now_ms + lease_ms,
        checked_out_tree: Some(tree_oid),
      }
      self.validation_pool[i] = claimed
      return Some(claimed)
    }
    i = i + 1
  }
  None
}

///|
/// Fenced release of a validation worktree slot back to the pool (verifies lease_token).
pub fn ConvergenceQueue::release_validation_slot(
  self : ConvergenceQueue,
  slot_id : String,
  lease_token : String,
) -> Bool {
  let mut i = 0
  while i < self.validation_pool.length() {
    let slot = self.validation_pool[i]
    if slot.slot_id == slot_id && slot.lease_token == Some(lease_token) {
      self.validation_pool[i] = { ..slot, busy: false, holder: None, lease_token: None }
      return true
    }
    i = i + 1
  }
  false
}

///|
/// Invalidate and recreate a corrupted validation worktree slot (`Pool.invalidate` semantics).
pub fn ConvergenceQueue::invalidate_validation_slot(
  self : ConvergenceQueue,
  slot_id : String,
) -> ValidationSlot? {
  let mut i = 0
  while i < self.validation_pool.length() {
    let slot = self.validation_pool[i]
    if slot.slot_id == slot_id {
      let fresh : ValidationSlot = {
        ..slot,
        busy: false,
        tainted: false,
        generation: slot.generation + 1,
        holder: None,
        lease_token: None,
        lease_expires_ms: 0L,
        checked_out_tree: None,
      }
      self.validation_pool[i] = fresh
      return Some(fresh)
    }
    i = i + 1
  }
  None
}

///|
/// Compare-and-swap update of `refs/heads/main` (Sec 8 p.10, P0-03 & P0-10).
/// Refuses:
/// - Unauthorized role (`reference-transaction` policy)
/// - Unsandboxed or non-passing `ValidationReceipt`
/// - Mismatched tree OID (`actual_tree_oid != receipt.tree_oid`)
/// - Stale expected head (`expected_head != self.main_head`)
pub fn ConvergenceQueue::cas_land(
  self : ConvergenceQueue,
  role : CellRole,
  expected_head : String,
  new_commit : String,
  actual_tree_oid : String,
  receipt : ValidationReceipt,
) -> Result[String, CellError] {
  match evaluate_ref_transaction(role, "refs/heads/main") {
    Veto(msg) => return Err(UnauthorizedRole(role~, action=msg))
    Allow => ()
  }
  if !receipt.sandboxed {
    return Err(ValidationRequired("refusing unsandboxed landing for " + new_commit))
  }
  if !receipt.passed {
    return Err(ValidationRequired("refusing unvalidated/failed landing for " + new_commit))
  }
  if actual_tree_oid != receipt.tree_oid {
    return Err(TreeMismatch(expected=receipt.tree_oid, actual=actual_tree_oid))
  }
  if self.main_head != expected_head {
    return Err(StaleHeadCas(expected=expected_head, actual=self.main_head))
  }
  self.main_head = new_commit
  self.history.push(new_commit)
  Ok(new_commit)
}

///|
/// Pure recursive batch merge + automatic binary bisection (Sec 8, p.10).
/// Enforces mandatory sandboxed validation receipt & exact tree OID binding at CAS landing.
pub fn ConvergenceQueue::converge_batch(
  self : ConvergenceQueue,
  role : CellRole,
  batch : Array[QueuedCandidate],
  merge_fn : (String, QueuedCandidate) -> MergeTreeOutcome,
  commit_fn : (String, String, Array[String]) -> String,
  validate_fn : (String, Array[String]) -> ValidationOutcome,
) -> Result[BatchConvergenceResult, CellError] {
  if role != Queue {
    return Err(UnauthorizedRole(role~, action="converge_batch"))
  }
  let landed : Array[String] = []
  let conflicts : Array[String] = []
  let val_rejected : Array[String] = []

  fn try_slice(
    q : ConvergenceQueue,
    items : Array[QueuedCandidate],
  ) -> Unit {
    if items.length() == 0 {
      return
    }
    let start_head = q.main_head
    let mut cur_oid = start_head
    let mut cur_tree = start_head
    let clean_items : Array[QueuedCandidate] = []
    let clean_ids : Array[String] = []

    let mut i = 0
    while i < items.length() {
      let c = items[i]
      match merge_fn(cur_oid, c) {
        CleanTree(tree_oid~) => {
          cur_tree = tree_oid
          cur_oid = commit_fn(tree_oid, cur_oid, [c.cell_id])
          clean_items.push(c)
          clean_ids.push(c.cell_id)
          q.clean_merges = q.clean_merges + 1
        }
        TextualConflict(..) => {
          conflicts.push(c.cell_id)
          q.textual_conflicts = q.textual_conflicts + 1
        }
      }
      i = i + 1
    }

    if clean_items.length() == 0 {
      return
    }

    match validate_fn(cur_tree, clean_ids) {
      ValidationPassed(receipt~) => {
        let final_commit = commit_fn(cur_tree, start_head, clean_ids)
        match q.cas_land(Queue, start_head, final_commit, cur_tree, receipt) {
          Ok(_) => {
            let mut k = 0
            while k < clean_ids.length() {
              landed.push(clean_ids[k])
              k = k + 1
            }
          }
          Err(_) => ()
        }
      }
      ValidationFailed(..) => {
        q.validation_failures = q.validation_failures + 1
        if clean_items.length() == 1 {
          val_rejected.push(clean_items[0].cell_id)
        } else {
          let mid = clean_items.length() / 2
          let left : Array[QueuedCandidate] = []
          let right : Array[QueuedCandidate] = []
          let mut k = 0
          while k < clean_items.length() {
            if k < mid {
              left.push(clean_items[k])
            } else {
              right.push(clean_items[k])
            }
            k = k + 1
          }
          try_slice(q, left)
          try_slice(q, right)
        }
      }
    }
  }

  try_slice(self, batch)
  Ok({
    new_head: self.main_head,
    landed,
    textual_conflicts: conflicts,
    validation_rejected: val_rejected,
  })
}
