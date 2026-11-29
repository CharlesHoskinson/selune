///|
/// Detailed replay engine result distinguishing clean fast-path, semantic replay, conflict, and error.
#derive(Eq, @debug.Debug)
pub(all) enum ReplayOutcome {
  NoReplayNeeded(
    plan~ : EditPlan,
    modified_files~ : Map[FileId, String],
    modified_paths~ : Array[FileId],
    fallback_ratio~ : Double,
    requires_full_revalidation~ : Bool,
  )
  Replayed(
    original_base~ : RevisionId,
    new_head~ : RevisionId,
    lifted_plan~ : EditPlan,
    applied_renames~ : Array[AppliedRename],
    modified_files~ : Map[FileId, String],
    modified_paths~ : Array[FileId],
    fallback_ratio~ : Double,
    requires_full_revalidation~ : Bool,
  )
  Conflict(ConflictReport)
  Error(EditError)
}

///|
/// Stateful ReplayEngine holding the landed OperationLog.
#derive(Eq, @debug.Debug)
pub(all) struct ReplayEngine {
  oplog : OperationLog
}

///|
pub fn ReplayEngine::new(oplog : OperationLog) -> ReplayEngine {
  { oplog, }
}

///|
fn def_in_list(list : Array[LogicalDefId], id : LogicalDefId) -> Bool {
  for x in list {
    if x == id {
      return true
    }
  }
  false
}

///|
fn pkg_in_list(list : Array[PackageId], pkg : PackageId) -> Bool {
  for x in list {
    if x == pkg {
      return true
    }
  }
  false
}

///|
fn latest_rev_for_def(
  records : Array[LandedRecord],
  logical : LogicalDefId,
) -> RevisionId? {
  let mut rev : RevisionId? = None
  for rec in records {
    if def_in_list(rec.touched_bodies, logical) ||
      def_in_list(rec.touched_signatures, logical) ||
      def_in_list(rec.deleted_defs, logical) {
      rev = Some(rec.landed_revision)
    } else {
      for r in rec.renames {
        if r.logical == logical {
          rev = Some(rec.landed_revision)
        }
      }
    }
  }
  rev
}

///|
/// Lifts a single SymbolHandle through composed landed renames.
fn lift_symbol_handle(
  sym : SymbolHandle,
  renames : Map[LogicalDefId, RenameEdge],
) -> SymbolHandle {
  match renames.get(sym.logical) {
    None => sym
    Some(edge) =>
      if sym.name == edge.old_name {
        { ..sym, name: edge.new_name }
      } else {
        sym
      }
  }
}

///|
/// Applies all composed landed renames to a snippet of MoonBit code inside `pkg_context`,
/// respecting `moon.pkg` import aliases from `head_files` so independent packages are never
/// rewritten, and returning updated text + applied renames or a shadowing conflict.
fn lift_code_with_renames(
  code : String,
  pkg_context : PackageId,
  param_names : Array[String],
  renames : Array[RenameEdge],
  head_files : Map[FileId, String],
) -> Result[(String, Array[AppliedRename]), (RenameEdge, String)] {
  let mut current = code
  let used : Array[AppliedRename] = []
  for edge in renames {
    let (import_alias, allow_unverified) = match
      resolve_pkg_import_alias(head_files, pkg_context, edge.pkg) {
      SamePackage => (None, false)
      ImportedAs(al) => (Some(al), false)
      NotImported => continue
      NoManifest => (None, true)
    }
    match
      rewrite_symbol_refs_scoped(
        current,
        pkg_context,
        edge.pkg,
        import_alias,
        allow_unverified,
        edge.old_name,
        edge.new_name,
        param_names,
      ) {
      Err(reason) => return Err((edge, reason))
      Ok((updated, count)) =>
        if count > 0 {
          current = updated
          used.push({
            logical: edge.logical,
            pkg: edge.pkg,
            old_name: edge.old_name,
            new_name: edge.new_name,
            landed_revision: edge.revision,
          })
        }
    }
  }
  Ok((current, used))
}

///|
/// Checks whether an EditPlan's read set matches `head_snapshot` with zero stale entries.
pub fn check_read_set(
  plan : EditPlan,
  head_snapshot : WorkspaceSnapshot,
) -> Array[ReadEntry] {
  let stale : Array[ReadEntry] = []
  for entry in plan.read_set {
    match head_snapshot.digest_for_read(entry) {
      Some(actual) =>
        if actual != entry.seen {
          stale.push(entry)
        }
      None => stale.push(entry)
    }
  }
  stale
}

///|
/// Runs full semantic replay of `plan` (authored at `plan.base`) onto `head_snapshot`:
/// 1. Fast path if base == head or read_set matches head cleanly AND apply succeeds.
/// 2. Inspects landed `OperationLog` over `(plan.base, head_snapshot.revision]`.
/// 3. Rejects genuine semantic conflicts (concurrent body edit, stale body read,
///    incompatible signature change, divergent rename, variable-capture shadowing,
///    deleted target, untracked mutation, anchor mismatch) with exact `LogicalDefId`s.
/// 4. Composes landed renames into in-flight `ReplaceBody`, `ChangeSignature`,
///    `ExtractFunction`, and `SymbolHandle` targets (zero silent semantic change!).
/// 5. Reapplies lifted operations onto `head_snapshot.files` and refreshes `read_set`.
pub fn ReplayEngine::replay(
  self : ReplayEngine,
  plan : EditPlan,
  head_snapshot : WorkspaceSnapshot,
) -> ReplayOutcome {
  let fb_ratio = plan.fallback_ratio()
  let full_reval = plan.requires_full_revalidation()

  // Fast path: head has not moved since base.
  if plan.base == head_snapshot.revision {
    let stale = check_read_set(plan, head_snapshot)
    if !stale.is_empty() {
      let changed : Array[ChangedDefinition] = []
      for s in stale {
        changed.push({
          logical: s.logical,
          kind: UntrackedMutation,
          seen_digest: s.seen,
          head_digest: head_snapshot.digest_for_read(s),
          landed_revision: Some(head_snapshot.revision),
          detail: "read-set digest does not match base snapshot",
        })
      }
      return Conflict({
        base: plan.base,
        head: head_snapshot.revision,
        changed_definitions: changed,
        summary: "stale read-set precondition at base revision",
      })
    }
    return match apply_plan_to_files(plan, head_snapshot.files) {
      Err(e) => Error(e)
      Ok((updated, paths)) =>
        NoReplayNeeded(
          plan~,
          modified_files=updated,
          modified_paths=paths,
          fallback_ratio=fb_ratio,
          requires_full_revalidation=full_reval,
        )
    }
  }

  // Head moved: inspect landed operations between plan.base and head_snapshot.revision.
  let landed = self.oplog.records_between(plan.base, head_snapshot.revision)
  let composed_renames = compose_renames(landed)
  let rename_list : Array[RenameEdge] = []
  let rename_keys : Array[LogicalDefId] = []
  composed_renames.each(fn(k, _) { rename_keys.push(k) })
  rename_keys.sort()
  for k in rename_keys {
    rename_list.push(composed_renames[k])
  }

  let conflicts : Array[ChangedDefinition] = []
  let conflict_seen : Map[String, Bool] = Map([])
  fn push_conflict(cd : ChangedDefinition) -> Unit {
    let key = cd.logical + ":" + conflict_kind_to_string(cd.kind)
    if !conflict_seen.contains(key) {
      conflict_seen[key] = true
      conflicts.push(cd)
    }
  }

  // 1. Check direct target collisions between in-flight ops and landed ops.
  for op in plan.operations {
    match op {
      Rename(sym, new_name) => {
        for rec in landed {
          if def_in_list(rec.deleted_defs, sym.logical) {
            push_conflict({
              logical: sym.logical,
              kind: TargetDeleted,
              seen_digest: sym.expected_digest.unwrap_or(""),
              head_digest: None,
              landed_revision: Some(rec.landed_revision),
              detail: "symbol was deleted in landed revision " + rec.landed_revision,
            })
          }
        }
        match composed_renames.get(sym.logical) {
          Some(edge) =>
            if edge.new_name != new_name {
              push_conflict({
                logical: sym.logical,
                kind: DivergentRename,
                seen_digest: sym.expected_digest.unwrap_or(""),
                head_digest: head_snapshot.defs
                  .get(sym.logical)
                  .map(fn(s) { s.interface_digest }),
                landed_revision: Some(edge.revision),
                detail: "concurrent divergent rename: landed '" +
                edge.new_name +
                "' vs in-flight '" +
                new_name +
                "'",
              })
            }
          None => ()
        }
      }
      ReplaceBody(sym, _) => {
        for rec in landed {
          if def_in_list(rec.deleted_defs, sym.logical) {
            push_conflict({
              logical: sym.logical,
              kind: TargetDeleted,
              seen_digest: sym.expected_digest.unwrap_or(""),
              head_digest: None,
              landed_revision: Some(rec.landed_revision),
              detail: "target function was deleted in " + rec.landed_revision,
            })
          } else if def_in_list(rec.touched_bodies, sym.logical) {
            push_conflict({
              logical: sym.logical,
              kind: ConcurrentBodyEdit,
              seen_digest: sym.expected_digest.unwrap_or(""),
              head_digest: head_snapshot.defs
                .get(sym.logical)
                .map(fn(s) { s.body_digest }),
              landed_revision: Some(rec.landed_revision),
              detail: "concurrent body edit on same definition '" +
              sym.logical +
              "'",
            })
          } else if def_in_list(rec.touched_signatures, sym.logical) {
            push_conflict({
              logical: sym.logical,
              kind: IncompatibleSignatureChange,
              seen_digest: sym.expected_digest.unwrap_or(""),
              head_digest: head_snapshot.defs
                .get(sym.logical)
                .map(fn(s) { s.interface_digest }),
              landed_revision: Some(rec.landed_revision),
              detail: "target signature changed in " + rec.landed_revision,
            })
          }
        }
      }
      ChangeSignature(sym, _) => {
        for rec in landed {
          if def_in_list(rec.deleted_defs, sym.logical) {
            push_conflict({
              logical: sym.logical,
              kind: TargetDeleted,
              seen_digest: sym.expected_digest.unwrap_or(""),
              head_digest: None,
              landed_revision: Some(rec.landed_revision),
              detail: "target function deleted in " + rec.landed_revision,
            })
          } else if def_in_list(rec.touched_signatures, sym.logical) {
            push_conflict({
              logical: sym.logical,
              kind: IncompatibleSignatureChange,
              seen_digest: sym.expected_digest.unwrap_or(""),
              head_digest: head_snapshot.defs
                .get(sym.logical)
                .map(fn(s) { s.interface_digest }),
              landed_revision: Some(rec.landed_revision),
              detail: "concurrent signature change on '" + sym.logical + "'",
            })
          }
        }
      }
      ExtractFunction(eh, _) => {
        for rec in landed {
          if def_in_list(rec.touched_bodies, eh.enclosing.logical) {
            push_conflict({
              logical: eh.enclosing.logical,
              kind: ConcurrentBodyEdit,
              seen_digest: eh.enclosing.expected_digest.unwrap_or(""),
              head_digest: head_snapshot.defs
                .get(eh.enclosing.logical)
                .map(fn(s) { s.body_digest }),
              landed_revision: Some(rec.landed_revision),
              detail: "enclosing function body changed concurrently",
            })
          }
        }
      }
      AddDependency(pkg_id, _) | RemoveDependency(pkg_id) => {
        for rec in landed {
          if pkg_in_list(rec.dep_changes, pkg_id) {
            push_conflict({
              logical: "dep:" + pkg_id,
              kind: DependencyConflict,
              seen_digest: "",
              head_digest: None,
              landed_revision: Some(rec.landed_revision),
              detail: "concurrent dependency edit on '" + pkg_id + "'",
            })
          }
        }
      }
      ReplaceFileRegion(_, _, _, _) => ()
    }
  }

  // 2. Analyze read_set entries against landed OperationLog.
  // Defense-in-depth: check any read_set entry touched by a landed signature change or deletion
  // even if a snapshot lacked refreshed digests, plus every digest-stale entry.
  for entry in plan.read_set {
    for rec in landed {
      if def_in_list(rec.deleted_defs, entry.logical) {
        push_conflict({
          logical: entry.logical,
          kind: TargetDeleted,
          seen_digest: entry.seen,
          head_digest: head_snapshot.digest_for_read(entry),
          landed_revision: Some(rec.landed_revision),
          detail: "read-set definition '" + entry.logical + "' was deleted in " + rec.landed_revision,
        })
      } else if def_in_list(rec.touched_signatures, entry.logical) {
        push_conflict({
          logical: entry.logical,
          kind: IncompatibleSignatureChange,
          seen_digest: entry.seen,
          head_digest: head_snapshot.digest_for_read(entry),
          landed_revision: Some(rec.landed_revision),
          detail: "signature of '" + entry.logical + "' changed incompatibly; caller migration required",
        })
      }
    }
  }
  let stale_entries = check_read_set(plan, head_snapshot)
  for entry in stale_entries {
    let head_d = head_snapshot.digest_for_read(entry)
    let kind_of_read = classify_digest(entry.seen)
    let mut deleted = false
    let mut sig_changed = false
    let mut body_changed = false
    let mut rename_affected = false
    let renamed_only = composed_renames.contains(entry.logical)
    for rec in landed {
      if def_in_list(rec.deleted_defs, entry.logical) {
        deleted = true
      }
      if def_in_list(rec.touched_signatures, entry.logical) {
        sig_changed = true
      }
      if def_in_list(rec.touched_bodies, entry.logical) {
        body_changed = true
      }
      if def_in_list(rec.rename_affected_defs, entry.logical) {
        rename_affected = true
      }
    }
    if deleted || head_d is None {
      push_conflict({
        logical: entry.logical,
        kind: TargetDeleted,
        seen_digest: entry.seen,
        head_digest: head_d,
        landed_revision: latest_rev_for_def(landed, entry.logical),
        detail: "read-set definition '" + entry.logical + "' no longer exists at head",
      })
    } else if sig_changed {
      push_conflict({
        logical: entry.logical,
        kind: IncompatibleSignatureChange,
        seen_digest: entry.seen,
        head_digest: head_d,
        landed_revision: latest_rev_for_def(landed, entry.logical),
        detail: "signature of '" + entry.logical + "' changed incompatibly; caller migration required",
      })
    } else if body_changed && kind_of_read == Body {
      push_conflict({
        logical: entry.logical,
        kind: StaleBodyRead,
        seen_digest: entry.seen,
        head_digest: head_d,
        landed_revision: latest_rev_for_def(landed, entry.logical),
        detail: "body of '" + entry.logical + "' changed since it was read",
      })
    } else if (renamed_only || rename_affected) && !sig_changed && !body_changed {
      // Safe to lift: definition moved purely due to a compiler-resolved landed Rename
      // (either the renamed symbol itself or a caller whose call sites were mechanically
      // updated by `moon ide rename --apply`).
      ()
    } else if body_changed && kind_of_read == Interface {
      // Shouldn't normally have changed interface digest, fail closed if interface moved anyway.
      push_conflict({
        logical: entry.logical,
        kind: UntrackedMutation,
        seen_digest: entry.seen,
        head_digest: head_d,
        landed_revision: latest_rev_for_def(landed, entry.logical),
        detail: "interface digest changed unexpectedly alongside body edit",
      })
    } else {
      push_conflict({
        logical: entry.logical,
        kind: UntrackedMutation,
        seen_digest: entry.seen,
        head_digest: head_d,
        landed_revision: Some(head_snapshot.revision),
        detail: "digest of '" + entry.logical + "' changed without an explaining landed operation",
      })
    }
  }

  if !conflicts.is_empty() {
    return Conflict({
      base: plan.base,
      head: head_snapshot.revision,
      changed_definitions: conflicts,
      summary: "semantic replay rejected: " +
      conflicts.length().to_string() +
      " incompatible definition change(s)",
    })
  }

  // 3. Lift in-flight operations with composed renames, checking for variable capture / shadowing!
  let lifted_ops : Array[EditOp] = []
  let applied_renames : Array[AppliedRename] = []
  let applied_rename_seen : Map[String, Bool] = Map([])
  fn add_applied(ar : AppliedRename) -> Unit {
    let key = ar.logical + ":" + ar.old_name + "->" + ar.new_name
    if !applied_rename_seen.contains(key) {
      applied_rename_seen[key] = true
      applied_renames.push(ar)
    }
  }

  for op in plan.operations {
    match op {
      Rename(sym, new_name) => {
        match composed_renames.get(sym.logical) {
          Some(edge) =>
            if edge.new_name == new_name {
              // Idempotent rename already landed; skip duplicate op.
              add_applied({
                logical: edge.logical,
                pkg: edge.pkg,
                old_name: edge.old_name,
                new_name: edge.new_name,
                landed_revision: edge.revision,
              })
            } else {
              lifted_ops.push(Rename(lift_symbol_handle(sym, composed_renames), new_name))
            }
          None => lifted_ops.push(Rename(sym, new_name))
        }
      }
      ReplaceBody(sym, expr_patch) => {
        let lifted_sym = lift_symbol_handle(sym, composed_renames)
        // Retrieve target function parameter names from head_snapshot to detect capture!
        let param_names = match head_snapshot.files.get(lifted_sym.file) {
          Some(src) =>
            match find_fn_definition(src, lifted_sym.name) {
              Some(span) => span.param_names
              None => []
            }
          None => []
        }
        match expr_patch {
          WholeBody(body_code) => {
            match lift_code_with_renames(
              body_code,
              lifted_sym.pkg,
              param_names,
              rename_list,
              head_snapshot.files,
            ) {
              Err((edge, reason)) => {
                push_conflict({
                  logical: edge.logical,
                  kind: ShadowingConflict,
                  seen_digest: "",
                  head_digest: head_snapshot.defs
                    .get(edge.logical)
                    .map(fn(s) { s.interface_digest }),
                  landed_revision: Some(edge.revision),
                  detail: reason,
                })
              }
              Ok((new_body_code, used)) => {
                for u in used {
                  add_applied(u)
                }
                lifted_ops.push(ReplaceBody(lifted_sym, WholeBody(new_body_code)))
              }
            }
          }
          ReplaceSnippet(old~, new~) => {
            match lift_code_with_renames(old, lifted_sym.pkg, param_names, rename_list, head_snapshot.files) {
              Err((edge, reason)) =>
                push_conflict({
                  logical: edge.logical,
                  kind: ShadowingConflict,
                  seen_digest: "",
                  head_digest: None,
                  landed_revision: Some(edge.revision),
                  detail: reason,
                })
              Ok((lifted_old, used_old)) => {
                match lift_code_with_renames(new, lifted_sym.pkg, param_names, rename_list, head_snapshot.files) {
                  Err((edge, reason)) =>
                    push_conflict({
                      logical: edge.logical,
                      kind: ShadowingConflict,
                      seen_digest: "",
                      head_digest: None,
                      landed_revision: Some(edge.revision),
                      detail: reason,
                    })
                  Ok((lifted_new, used_new)) => {
                    for u in used_old {
                      add_applied(u)
                    }
                    for u in used_new {
                      add_applied(u)
                    }
                    lifted_ops.push(
                      ReplaceBody(
                        lifted_sym,
                        ReplaceSnippet(old=lifted_old, new=lifted_new),
                      ),
                    )
                  }
                }
              }
            }
          }
        }
      }
      ChangeSignature(sym, sig_patch) => {
        let lifted_sym = lift_symbol_handle(sym, composed_renames)
        let lifted_updates : Array[CallSiteUpdate] = []
        for cu in sig_patch.call_site_updates {
          let cpkg = infer_pkg_for_file(cu.file)
          match lift_code_with_renames(cu.old_call, cpkg, [], rename_list, head_snapshot.files) {
            Err((edge, reason)) =>
              push_conflict({
                logical: edge.logical,
                kind: ShadowingConflict,
                seen_digest: "",
                head_digest: None,
                landed_revision: Some(edge.revision),
                detail: reason,
              })
            Ok((lold, u1)) => {
              match lift_code_with_renames(cu.new_call, cpkg, [], rename_list, head_snapshot.files) {
                Err((edge, reason)) =>
                  push_conflict({
                    logical: edge.logical,
                    kind: ShadowingConflict,
                    seen_digest: "",
                    head_digest: None,
                    landed_revision: Some(edge.revision),
                    detail: reason,
                  })
                Ok((lnew, u2)) => {
                  for u in u1 {
                    add_applied(u)
                  }
                  for u in u2 {
                    add_applied(u)
                  }
                  lifted_updates.push({ ..cu, old_call: lold, new_call: lnew })
                }
              }
            }
          }
        }
        lifted_ops.push(
          ChangeSignature(
            lifted_sym,
            { ..sig_patch, call_site_updates: lifted_updates },
          ),
        )
      }
      ExtractFunction(eh, spec) => {
        let lifted_enc = lift_symbol_handle(eh.enclosing, composed_renames)
        let spec_params = spec.params.map(fn(p) { p.name })
        match lift_code_with_renames(
          eh.expr_text,
          lifted_enc.pkg,
          spec_params,
          rename_list,
          head_snapshot.files,
        ) {
          Err((edge, reason)) =>
            push_conflict({
              logical: edge.logical,
              kind: ShadowingConflict,
              seen_digest: "",
              head_digest: None,
              landed_revision: Some(edge.revision),
              detail: reason,
            })
          Ok((lifted_expr, used)) => {
            for u in used {
              add_applied(u)
            }
            lifted_ops.push(
              ExtractFunction(
                { ..eh, enclosing: lifted_enc, expr_text: lifted_expr },
                spec,
              ),
            )
          }
        }
      }
      AddDependency(_, _)
      | RemoveDependency(_)
      | ReplaceFileRegion(_, _, _, _) => lifted_ops.push(op)
    }
  }

  if !conflicts.is_empty() {
    return Conflict({
      base: plan.base,
      head: head_snapshot.revision,
      changed_definitions: conflicts,
      summary: "semantic replay aborted to prevent silent semantic change (shadowing/capture)",
    })
  }

  // Refresh read_set to head digests.
  let refreshed_read_set : Array[ReadEntry] = []
  for entry in plan.read_set {
    let new_d = head_snapshot.digest_for_read(entry).unwrap_or(entry.seen)
    refreshed_read_set.push({ logical: entry.logical, seen: new_d })
  }
  let lifted_plan : EditPlan = {
    base: head_snapshot.revision,
    operations: lifted_ops,
    read_set: refreshed_read_set,
  }

  // 4. Reapply lifted plan onto head_snapshot.files!
  match apply_plan_to_files(lifted_plan, head_snapshot.files) {
    Err(err) => {
      if err.code == "EDIT004" {
        return Conflict({
          base: plan.base,
          head: head_snapshot.revision,
          changed_definitions: [
            {
              logical: err.logical.unwrap_or("file:region"),
              kind: AnchorConflict,
              seen_digest: "",
              head_digest: None,
              landed_revision: Some(head_snapshot.revision),
              detail: err.message,
            },
          ],
          summary: "replay anchor/snippet match failed at new head: " + err.message,
        })
      }
      Error(err)
    }
    Ok((updated_files, modified_paths)) =>
      Replayed(
        original_base=plan.base,
        new_head=head_snapshot.revision,
        lifted_plan~,
        applied_renames~,
        modified_files=updated_files,
        modified_paths~,
        fallback_ratio=lifted_plan.fallback_ratio(),
        requires_full_revalidation=lifted_plan.requires_full_revalidation(),
      )
  }
}

///|
/// High-level convenience wrapper returning `EditResult` with deterministic candidate_id.
pub fn ReplayEngine::propose(
  self : ReplayEngine,
  plan : EditPlan,
  head_snapshot : WorkspaceSnapshot,
) -> EditResult {
  match self.replay(plan, head_snapshot) {
    NoReplayNeeded(
      plan~,
      modified_files=_,
      modified_paths~,
      fallback_ratio~,
      requires_full_revalidation~,
    ) =>
      Applied(
        plan~,
        candidate_id=plan.candidate_id(),
        modified_files=modified_paths,
        applied_renames=[],
        fallback_ratio~,
        requires_full_revalidation~,
        diagnostics=[],
      )
    Replayed(
      original_base~,
      new_head~,
      lifted_plan~,
      applied_renames~,
      modified_files=_,
      modified_paths~,
      fallback_ratio~,
      requires_full_revalidation~,
    ) =>
      Applied(
        plan=lifted_plan,
        candidate_id=lifted_plan.candidate_id(),
        modified_files=modified_paths,
        applied_renames~,
        fallback_ratio~,
        requires_full_revalidation~,
        diagnostics=[
          "replayed plan from " +
          original_base +
          " onto " +
          new_head +
          " with " +
          applied_renames.length().to_string() +
          " composed rename(s)",
        ],
      )
    Conflict(report) => Conflict(report)
    Error(err) => Error(err)
  }
}
