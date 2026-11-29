///|
/// Per-definition identity state at a specific accepted revision.
#derive(Eq, @debug.Debug)
pub(all) struct DefState {
  logical : LogicalDefId
  pkg : PackageId
  name : String
  file : FileId
  interface_digest : Digest
  body_digest : Digest
  deleted : Bool
}

///|
/// Immutable snapshot of workspace definitions and source files at a revision.
#derive(Eq, @debug.Debug)
pub(all) struct WorkspaceSnapshot {
  revision : RevisionId
  defs : Map[LogicalDefId, DefState]
  files : Map[FileId, String]
}

///|
/// Looks up the digest corresponding to the kind of `seen_digest` (Interface vs Body).
pub fn WorkspaceSnapshot::digest_for_read(
  self : WorkspaceSnapshot,
  entry : ReadEntry,
) -> Digest? {
  match self.defs.get(entry.logical) {
    None => None
    Some(state) =>
      if state.deleted {
        None
      } else {
        match classify_digest(entry.seen) {
          Interface => Some(state.interface_digest)
          Body => Some(state.body_digest)
          Closure | Unknown => Some(state.interface_digest)
        }
      }
  }
}

///|
/// One landed rename edge mapping a LogicalDefId's symbol name from `old_name` to `new_name`.
#derive(Eq, @debug.Debug)
pub(all) struct RenameEdge {
  logical : LogicalDefId
  pkg : PackageId
  old_name : String
  new_name : String
  revision : RevisionId
}

///|
/// Append-only record of a landed edit plan at revision `landed_revision`.
#derive(Eq, @debug.Debug)
pub(all) struct LandedRecord {
  seq : Int
  base_revision : RevisionId
  landed_revision : RevisionId
  candidate_id : String
  plan : EditPlan
  renames : Array[RenameEdge]
  rename_affected_defs : Array[LogicalDefId]
  touched_bodies : Array[LogicalDefId]
  touched_signatures : Array[LogicalDefId]
  deleted_defs : Array[LogicalDefId]
  dep_changes : Array[PackageId]
}

///|
/// Append-only OperationLog tracking all landed edits across revisions.
#derive(Eq, @debug.Debug)
pub(all) struct OperationLog {
  records : Array[LandedRecord]
}

///|
pub fn OperationLog::new() -> OperationLog {
  { records: [] }
}

///|
/// Extracts structured indices from a landed EditPlan and appends a LandedRecord.
pub fn OperationLog::record_landed(
  self : OperationLog,
  base_revision : RevisionId,
  landed_revision : RevisionId,
  candidate_id : String,
  plan : EditPlan,
  rename_affected_defs? : Array[LogicalDefId] = [],
  deleted_defs? : Array[LogicalDefId] = [],
) -> LandedRecord {
  let renames : Array[RenameEdge] = []
  let touched_bodies : Array[LogicalDefId] = []
  let touched_signatures : Array[LogicalDefId] = []
  let dep_changes : Array[PackageId] = []
  for op in plan.operations {
    match op {
      Rename(sym, new_name) =>
        renames.push({
          logical: sym.logical,
          pkg: sym.pkg,
          old_name: sym.name,
          new_name,
          revision: landed_revision,
        })
      ReplaceBody(sym, _) => touched_bodies.push(sym.logical)
      ChangeSignature(sym, patch) => {
        touched_signatures.push(sym.logical)
        match patch.new_name {
          Some(nm) =>
            if nm != sym.name {
              renames.push({
                logical: sym.logical,
                pkg: sym.pkg,
                old_name: sym.name,
                new_name: nm,
                revision: landed_revision,
              })
            }
          None => ()
        }
        for cu in patch.call_site_updates {
          touched_bodies.push(cu.caller)
        }
      }
      ExtractFunction(eh, _) => touched_bodies.push(eh.enclosing.logical)
      AddDependency(pkg_id, _) | RemoveDependency(pkg_id) =>
        dep_changes.push(pkg_id)
      ReplaceFileRegion(_, _, _, _) => ()
    }
  }
  let rec : LandedRecord = {
    seq: self.records.length() + 1,
    base_revision,
    landed_revision,
    candidate_id,
    plan,
    renames,
    rename_affected_defs,
    touched_bodies,
    touched_signatures,
    deleted_defs,
    dep_changes,
  }
  self.records.push(rec)
  rec
}

///|
/// Returns landed records strictly after `base` up through `head` in commit order.
/// Supports both linear history (matching `base_revision`) and multi-step chains.
pub fn OperationLog::records_between(
  self : OperationLog,
  base : RevisionId,
  head : RevisionId,
) -> Array[LandedRecord] {
  if base == head {
    return []
  }
  // Find starting point: either the record whose landed_revision == base (take after it),
  // or the first record whose base_revision == base (take from it).
  let mut start_idx = -1
  for i = 0; i < self.records.length(); i = i + 1 {
    if self.records[i].landed_revision == base {
      start_idx = i + 1
      break
    }
  }
  if start_idx < 0 {
    for i = 0; i < self.records.length(); i = i + 1 {
      if self.records[i].base_revision == base {
        start_idx = i
        break
      }
    }
  }
  if start_idx < 0 {
    return []
  }
  let out : Array[LandedRecord] = []
  for i = start_idx; i < self.records.length(); i = i + 1 {
    let rec = self.records[i]
    out.push(rec)
    if rec.landed_revision == head {
      break
    }
  }
  out
}

///|
/// Composes transitive rename chains (`a -> b`, `b -> c` => `a -> c`) per LogicalDefId.
pub fn compose_renames(
  records : Array[LandedRecord],
) -> Map[LogicalDefId, RenameEdge] {
  let composed : Map[LogicalDefId, RenameEdge] = Map([])
  for rec in records {
    for edge in rec.renames {
      match composed.get(edge.logical) {
        None => composed[edge.logical] = edge
        Some(prev) =>
          composed[edge.logical] = {
            logical: edge.logical,
            pkg: edge.pkg,
            old_name: prev.old_name,
            new_name: edge.new_name,
            revision: edge.revision,
          }
      }
    }
  }
  composed
}
