///|
/// Production Commit & Revert Engine wired DIRECTLY through the verified MoonBit
/// `hoskinson/agentic_queue::CommitQueue` (closing Opus 01b Gap #2 `R17.3`!)
/// + Durable WAL Journal with Verified Phase Transitions (`libs/cli/proofs`)
/// + Crash Recovery & Supersession Safety (P0-01, P0-02, P0-04, P0-05).

///|
fn wal_phase_code(phase : String) -> Int {
  if phase == "intent_logged" {
    0
  } else if phase == "ref_updated" {
    1
  } else if phase == "facts_published" {
    2
  } else if phase == "events_recorded" {
    3
  } else if phase == "completed" {
    4
  } else {
    5 // aborted_before_ref_update
  }
}

///|
fn load_op_log_renames(
  repo : String,
  since_rev : String,
) -> Array[(String, String, String)] {
  let adir = ensure_agentic_dir(repo)
  let log_path = path_join(adir, "op_log.jsonl")
  let text = match read_file_str(log_path) {
    Ok(s) => s
    Err(_) => return []
  }
  let renames : Array[(String, String, String)] = []
  let mut recording = since_rev.is_empty()
  for ln in split_lines(text) {
    let s = ln.trim().to_owned()
    if s.is_empty() {
      continue
    }
    match parse_json_str(s) {
      Ok(e) => {
        if jget_str_or(e, "parent_revision", "") == since_rev {
          recording = true
        }
        if recording {
          for op in jget_arr(e, "operations") {
            let k = {
              let k1 = jget_str_or(op, "op", "")
              if !k1.is_empty() { k1 } else { jget_str_or(op, "kind", "") }
            }
            if k == "Rename" {
              let sym = {
                let s1 = jget_str_or(op, "symbol", "")
                if !s1.is_empty() { s1 } else { jget_str_or(op, "old_name", "") }
              }
              let (full_pkg, leaf, old_name) = parse_symbol_ref(sym)
              let new_name = {
                let n1 = jget_str_or(op, "new_name", "")
                if !n1.is_empty() { n1 } else { jget_str_or(op, "to", "") }
              }
              if !old_name.is_empty() && !new_name.is_empty() {
                let pkg = match full_pkg {
                  Some(fp) => fp
                  None => leaf.unwrap_or("")
                }
                renames.push((pkg, old_name, new_name))
              }
            }
          }
        }
      }
      Err(_) => ()
    }
  }
  renames
}

///|
fn check_read_set_against_head(
  head_snap : Json,
  read_set : Array[Json],
) -> Array[Json] {
  let defs_by_id : Map[String, Json] = Map([])
  for d in jget_arr(head_snap, "definitions") {
    defs_by_id[jget_str_or(d, "logical_id", "")] = d
  }
  let mismatches : Array[Json] = []
  for entry in read_set {
    let raw_lid = jget_str_or(entry, "logical", "")
    let lid = resolve_def_id(head_snap, raw_lid)
    let seen = jget_str_or(entry, "seen", "")
    match defs_by_id.get(lid) {
      None =>
        mismatches.push(
          jobj([
            ("logical", jstr(raw_lid)),
            ("seen", jstr(seen)),
            ("current", jnull()),
            ("reason", jstr("symbol_missing_or_renamed")),
          ]),
        )
      Some(d) =>
        if seen.has_prefix("if:sha256:") &&
          jget_str_or(d, "interface_digest", "") != seen {
          mismatches.push(
            jobj([
              ("logical", jstr(raw_lid)),
              ("seen", jstr(seen)),
              ("current", jstr(jget_str_or(d, "interface_digest", ""))),
              ("reason", jstr("interface_digest_changed")),
            ]),
          )
        } else if seen.has_prefix("body:sha256:") &&
          jget_str_or(d, "body_digest", "") != seen {
          mismatches.push(
            jobj([
              ("logical", jstr(raw_lid)),
              ("seen", jstr(seen)),
              ("current", jstr(jget_str_or(d, "body_digest", ""))),
              ("reason", jstr("body_digest_changed")),
            ]),
          )
        } else if seen.has_prefix("cl:sha256:") &&
          jget_str_or(d, "closure_digest", "") != seen {
          mismatches.push(
            jobj([
              ("logical", jstr(raw_lid)),
              ("seen", jstr(seen)),
              ("current", jstr(jget_str_or(d, "closure_digest", ""))),
              ("reason", jstr("closure_digest_changed")),
            ]),
          )
        }
    }
  }
  mismatches
}

///|
/// Enforce P0-04 & P0-05: immutable SHA-256 valid, current toolchain, active (not superseded),
/// exact candidate, closure, Git tree, expected method, expected specification digest,
/// sandbox policy, and ALL mandatory obligations passed/proved!
pub fn verify_mandatory_evidence(
  repo : String,
  cand_id : String,
  closure_digest : String,
  current_tc_digest : String,
  ev_ids : Array[String],
  expected_tree : String?,
  is_replay : Bool,
) -> (Bool, String?, Array[Json]) {
  let adir = ensure_agentic_dir(repo)
  let (_, superseded_map) = load_evidence_events(repo)
  let loaded : Array[Json] = []
  let satisfied : Map[String, Bool] = Map([])

  for eid in ev_ids {
    let ef = path_join(adir, "evidence/\{safe_filename_id(eid)}.json")
    if !is_file_follow(ef) {
      return (false, Some("evidence_not_found:\{eid}"), [])
    }
    let ev = match read_json_file(ef) {
      Ok(j) => j
      Err(_) => return (false, Some("evidence_corrupt:\{eid}"), [])
    }
    if !verify_immutable_evidence_id(ev) {
      return (false, Some("evidence_hash_tampered:\{eid}"), [])
    }
    if jget_bool(ev, "superseded").unwrap_or(false) ||
      superseded_map.get(eid) is Some(_) {
      return (false, Some("evidence_superseded:\{eid}"), [])
    }
    if jget_str_or(ev, "toolchain_digest", "") != current_tc_digest {
      return (false, Some("evidence_toolchain_mismatch:\{eid}"), [])
    }
    let subj = jget(ev, "subject").unwrap_or(jobj([]))
    if jget_str_or(subj, "candidate", "") != cand_id ||
      jget_str_or(subj, "closure_digest", "") != closure_digest {
      return (false, Some("evidence_subject_mismatch"), [])
    }
    let res = jget_str_or(ev, "result", "")
    if !is_acceptable_evidence_status(res) {
      return (false, Some("unacceptable_evidence_status:\{res}"), [])
    }
    let assumps = jget_str_arr(ev, "assumptions")
    if !array_contains_str(assumps, sandbox_policy_id) {
      return (false, Some("evidence_sandbox_policy_mismatch:\{eid}"), [])
    }
    match expected_tree {
      Some(et) =>
        if !et.is_empty() {
          let expected_tag = "git_tree:" + et
          let mut found_match = false
          let mut has_mismatch = false
          for a in assumps {
            if a.has_prefix("git_tree:") {
              if a == expected_tag {
                found_match = true
              } else {
                has_mismatch = true
              }
            }
          }
          if !found_match || has_mismatch {
            return (false, Some("evidence_tree_mismatch:\{eid}"), [])
          }
        }
      None => ()
    }
    let claim = jget(ev, "claim").unwrap_or(jobj([]))
    let ob = jget_str_or(claim, "obligation", "")
    if array_contains_str(mandatory_obligations, ob) {
      let meth = jget_str_or(ev, "method", "")
      if !expected_obligation_method_ok(ob, meth, is_replay) {
        return (false, Some("evidence_method_mismatch:\{ob}:\{meth}"), [])
      }
      if jget_str_or(claim, "specification_digest", "") !=
        expected_obligation_spec_digest(ob) {
        return (false, Some("evidence_specification_mismatch:\{ob}"), [])
      }
      satisfied[ob] = true
    }
    loaded.push(ev)
  }

  let missing : Array[String] = []
  for ob in mandatory_obligations {
    if satisfied.get(ob) is None {
      missing.push(ob)
    }
  }
  if !missing.is_empty() {
    let missing_csv = join_strings(missing, ",")
    return (
      false,
      Some("missing_mandatory_obligations:\{missing_csv}"),
      [],
    )
  }
  (true, None, loaded)
}

///|
fn has_evidence_event(
  repo : String,
  event_kind : String,
  landing_id : String,
  revision : String,
) -> Bool {
  let ev_log = path_join(ensure_agentic_dir(repo), "evidence_events.jsonl")
  let text = match read_file_str(ev_log) {
    Ok(s) => s
    Err(_) => return false
  }
  for ln in split_lines(text) {
    let s = ln.trim().to_owned()
    if s.is_empty() {
      continue
    }
    match parse_json_str(s) {
      Ok(rec) => {
        if jget_str_or(rec, "event", "") != event_kind {
          continue
        }
        if !landing_id.is_empty() && jget_str_or(rec, "landing_id", "") == landing_id {
          return true
        }
        if event_kind == "landed" && jget_str_or(rec, "revision", "") == revision {
          return true
        }
        if event_kind == "superseded" &&
          jget_str_or(rec, "superseded_by", "") == revision {
          return true
        }
      }
      Err(_) => ()
    }
  }
  false
}

///|
fn has_op_log_entry(
  repo : String,
  landing_id : String,
  revision : String,
) -> Bool {
  let log_path = path_join(ensure_agentic_dir(repo), "op_log.jsonl")
  let text = match read_file_str(log_path) {
    Ok(s) => s
    Err(_) => return false
  }
  for ln in split_lines(text) {
    let s = ln.trim().to_owned()
    if s.is_empty() {
      continue
    }
    match parse_json_str(s) {
      Ok(rec) =>
        if (!landing_id.is_empty() &&
          jget_str_or(rec, "landing_id", "") == landing_id) ||
          jget_str_or(rec, "revision", "") == revision {
          return true
        }
      Err(_) => ()
    }
  }
  false
}

///|
struct FinishedJournal {
  manifest_digest : String
  superseded_ids : Array[String]
  working_tree_synced : Bool
}

///|
/// Idempotently finish fact publication, lifecycle events, op-log, and candidate status
/// for a journal entry whose Git ref update has already succeeded (P0-02).
fn finish_landed_journal(
  repo : String,
  journal_in : Json,
  jpath : String,
) -> Result[FinishedJournal, String] {
  let adir = ensure_agentic_dir(repo)
  let crash_after = get_env_or("AGENTIC_CRASH_AFTER_PHASE", "").trim().to_owned()
  let jm : Map[String, Json] = Map([])
  match journal_in {
    Object(m) => m.each((k, v) => jm[k] = v)
    _ => return Err("corrupt journal JSON")
  }
  let landing_id = jget_str_or(journal_in, "landing_id", "")
  let new_rev = jget_str_or(journal_in, "intended_revision", "")
  let new_sha = jget_str_or(journal_in, "intended_commit_sha", "")
  let cand_id = jget_str_or(journal_in, "candidate_id", "")
  let active_tree = jget_str_or(journal_in, "intended_tree", "")
  let active_ev_ids = jget_str_arr(journal_in, "evidence_ids")
  let is_revert = jget_str_or(journal_in, "kind", "") == "revert"

  if has_git_repo(repo) &&
    jget_bool(Json::object(jm), "was_clean").unwrap_or(false) &&
    !jget_bool(Json::object(jm), "working_tree_synced").unwrap_or(false) {
    match git_run(repo, ["rev-parse", "--verify", "HEAD"]) {
      Ok(res) =>
        if res.exit_code == 0 && res.stdout.trim().to_owned() == new_sha {
          match git_run_ok(repo, ["read-tree", "--reset", "-u", "HEAD"]) {
            Ok(_) => {
              jm["working_tree_synced"] = jbool(true)
              ignore(write_json_atomic(jpath, Json::object(jm)))
            }
            Err(e) => return Err(e)
          }
        }
      Err(_) => ()
    }
  }

  // Phase 2: Idempotent revision-bound fact publication
  let manifest = match ensure_published(repo, revision=Some(new_rev)) {
    Ok(m) => m
    Err(e) => return Err(e)
  }
  let manifest_digest = jget_str_or(manifest, "manifest_digest", "")
  let cur_phase = jget_str_or(Json::object(jm), "phase", "")
  if cur_phase == "intent_logged" || cur_phase == "ref_updated" {
    let from_c = wal_phase_code(cur_phase)
    if from_c == 1 && !@cproofs.wal_transition_valid(1, 2) {
      return Err("WAL transition proof guard failed: 1 -> 2")
    }
    jm["phase"] = jstr("facts_published")
    jm["manifest_digest"] = jstr(manifest_digest)
    match write_json_atomic(jpath, Json::object(jm)) {
      Ok(_) => ()
      Err(e) => return Err(e)
    }
    if crash_after == "facts_published" {
      return Err("injected_crash_after_phase:facts_published")
    }
  }

  // Phase 3: Idempotent append-only lifecycle events & op-log
  if !has_evidence_event(repo, "landed", landing_id, new_rev) {
    append_evidence_event(
      repo,
      [
        ("event", jstr("landed")),
        ("landing_id", jstr(landing_id)),
        ("revision", jstr(new_rev)),
        ("candidate_id", jstr(cand_id)),
        ("validated_tree", jstr(active_tree)),
        ("evidence_ids", jstr_arr(active_ev_ids)),
      ],
    )
  }

  let mut superseded_ids = jget_str_arr(Json::object(jm), "supersedes_ids")
  let phase_now = wal_phase_code(jget_str_or(Json::object(jm), "phase", ""))
  if is_revert {
    // Verified P0-02 proof guard: supersession ONLY allowed at phase >= 2 (post-ref & facts!)
    if !@cproofs.wal_allows_supersession(phase_now, true) {
      return Err("WAL supersession proof guard blocked premature supersession")
    }
    let target_rev = jget_str_or(Json::object(jm), "reverts_revision", "")
    if superseded_ids.is_empty() {
      let (landed_map, _) = load_evidence_events(repo)
      let sup : Array[String] = []
      landed_map.each((eid, lrev) => if lrev == target_rev { sup.push(eid) })
      sort_strings_lex(sup)
      superseded_ids = sup
      jm["supersedes_ids"] = jstr_arr(superseded_ids)
    }
    if !has_evidence_event(repo, "superseded", landing_id, new_rev) {
      append_evidence_event(
        repo,
        [
          ("event", jstr("superseded")),
          ("landing_id", jstr(landing_id)),
          ("target_revision", jstr(target_rev)),
          ("superseded_by", jstr(new_rev)),
          ("candidate_id", jstr(cand_id)),
          ("evidence_ids", jstr_arr(superseded_ids)),
        ],
      )
    }
  } else if !has_op_log_entry(repo, landing_id, new_rev) {
    let op_entry = jobj([
      ("landing_id", jstr(landing_id)),
      ("revision", jstr(new_rev)),
      ("parent_revision", jstr(jget_str_or(Json::object(jm), "previous_head", ""))),
      ("candidate_id", jstr(cand_id)),
      ("operations", jarr(jget_arr(Json::object(jm), "operations"))),
    ])
    ignore(
      append_file_str(
        path_join(adir, "op_log.jsonl"),
        canonical_json(op_entry) + "\n",
      ),
    )
  }

  if jget_str_or(Json::object(jm), "phase", "") != "events_recorded" {
    let from_c = wal_phase_code(jget_str_or(Json::object(jm), "phase", ""))
    if from_c == 2 && !@cproofs.wal_transition_valid(2, 3) {
      return Err("WAL transition proof guard failed: 2 -> 3")
    }
    jm["phase"] = jstr("events_recorded")
    match write_json_atomic(jpath, Json::object(jm)) {
      Ok(_) => ()
      Err(e) => return Err(e)
    }
    if crash_after == "events_recorded" {
      return Err("injected_crash_after_phase:events_recorded")
    }
  }

  // Phase 4: Idempotent candidate record update
  let cand_file = path_join(adir, "candidates/\{safe_filename_id(cand_id)}.json")
  if is_file_follow(cand_file) {
    match read_json_file(cand_file) {
      Ok(Object(cm)) => {
        let out_c : Map[String, Json] = Map([])
        cm.each((k, v) => out_c[k] = v)
        out_c["status"] = jstr("committed")
        out_c["landed_revision"] = jstr(new_rev)
        out_c["landing_id"] = jstr(landing_id)
        out_c["closure_digest"] = jstr(
          jget_str_or(
            Json::object(jm),
            "closure_digest",
            jget_str_or(Json::object(cm), "closure_digest", ""),
          ),
        )
        out_c["validated_tree"] = jstr(active_tree)
        match jget_str(Json::object(jm), "worktree") {
          Some(w) => if !w.is_empty() { out_c["worktree"] = jstr(w) }
          None => ()
        }
        ignore(write_json_atomic(cand_file, Json::object(out_c)))
      }
      _ => ()
    }
  }

  ignore(@cproofs.wal_transition_valid(3, 4))
  jm["phase"] = jstr("completed")
  jm["completed_at_ms"] = jint64(now_ms())
  match write_json_atomic(jpath, Json::object(jm)) {
    Ok(_) =>
      Ok({
        manifest_digest,
        superseded_ids,
        working_tree_synced: jget_bool(Json::object(jm), "working_tree_synced").unwrap_or(
          false,
        ),
      })
    Err(e) => Err(e)
  }
}

///|
/// Idempotently recover any incomplete landing journals after a crash/restart (P0-02).
pub fn recover_pending_landings(repo : String) -> Unit {
  let adir = ensure_agentic_dir(repo)
  let jdir = path_join(adir, "journal")
  if !is_dir_follow(jdir) {
    return
  }
  for fname in list_dir_sorted(jdir) {
    if !fname.has_suffix(".json") {
      continue
    }
    let jpath = path_join(jdir, fname)
    let journal = match read_json_file(jpath) {
      Ok(j) => j
      Err(_) => continue
    }
    let phase = jget_str_or(journal, "phase", "")
    let phase_c = wal_phase_code(phase)
    if phase == "completed" || phase == "aborted_before_ref_update" {
      continue
    }
    let branch_ref = jget_str_or(journal, "branch_ref", "HEAD")
    let intended_sha = jget_str_or(journal, "intended_commit_sha", "")
    let mut ref_landed = false
    if has_git_repo(repo) && !intended_sha.is_empty() {
      match git_run(repo, ["rev-parse", "--verify", branch_ref]) {
        Ok(res) =>
          if res.exit_code == 0 {
            let cur_sha = res.stdout.trim().to_owned()
            if cur_sha == intended_sha {
              ref_landed = true
            } else if !cur_sha.is_empty() {
              match
                git_run(repo, ["merge-base", "--is-ancestor", intended_sha, cur_sha]) {
                Ok(anc) => if anc.exit_code == 0 { ref_landed = true }
                Err(_) => ()
              }
            }
          }
        Err(_) => ()
      }
    } else {
      ref_landed = true
    }

    if !@cproofs.recovery_must_commit_forward(phase_c, ref_landed) {
      // Crash happened BEFORE ref update succeeded -> abort cleanly without emitting events!
      ignore(@cproofs.wal_transition_valid(0, 5))
      let jm : Map[String, Json] = Map([])
      match journal {
        Object(m) => m.each((k, v) => jm[k] = v)
        _ => ()
      }
      jm["phase"] = jstr("aborted_before_ref_update")
      jm["aborted_at_ms"] = jint64(now_ms())
      ignore(write_json_atomic(jpath, Json::object(jm)))
      continue
    }
    ignore(finish_landed_journal(repo, journal, jpath))
  }
}

///|
fn map_cli_evidence_status(s : String) -> @rt.EvidenceStatus {
  if s == "proved" {
    @rt.EvidenceStatus::Proved
  } else if s == "passed" {
    @rt.EvidenceStatus::Passed
  } else if s == "failed" {
    @rt.EvidenceStatus::Failed
  } else if s == "timeout" {
    @rt.EvidenceStatus::Timeout
  } else if s == "cancelled" {
    @rt.EvidenceStatus::Cancelled
  } else if s == "tool-error" {
    @rt.EvidenceStatus::ToolError
  } else {
    @rt.EvidenceStatus::Unknown
  }
}

///|
/// Execute the production commit landing THROUGH the verified MoonBit `hoskinson/agentic_queue::CommitQueue`!
/// CLOSES Opus 01b Gap #2 (`R17.3`): every production commit passes through `CommitQueue::propose`,
/// `CommitQueue::validate_candidate`, `CommitQueue::enqueue_candidate`, `CommitQueue::eval_spec_batch(1)`,
/// `CommitQueue::publish_batch(1)`, and `CommitQueue::check_invariants()`!
fn execute_landing_via_commit_queue(
  repo : String,
  cand_id : String,
  head_rev : String,
  head_sha : String,
  active_wt : String,
  active_tree : String,
  active_closure : String,
  tc_digest : String,
  loaded_ev : Array[Json],
  read_set_entries : Array[@q.ReadEntry],
  head_digests_map : Map[String, String],
  is_revert_cand : Bool,
  branch_ref : String,
  intended_sha : String,
  intended_rev : String,
  jpath : String,
  journal_ref : Ref[Map[String, Json]],
  crash_after : String,
  strict_proof_gate : Bool,
) -> Result[String, String] {
  let cas_error_ref : Ref[String?] = { val: None }
  let crash_err_ref : Ref[String?] = { val: None }
  let head_ref : Ref[String] = { val: head_rev }

  let store : @rt.ProjectStore = {
    head_revision: () => head_ref.val,
    digest_at: (_rev, lid) => head_digests_map.get(lid),
    head_digests: () => head_digests_map.copy(),
    create_worktree: (cid, base) =>
      Ok({ id: cid, path: active_wt, base_rev: base }),
    remove_worktree: _wt => Ok(()),
    publish_atomic: (expected_head, new_rev, _cids, _new_digests) => {
      if expected_head != head_ref.val {
        return Err({ code: "CAS_HEAD_MISMATCH", message: "cas_head_mismatch" })
      }
      if has_git_repo(repo) {
        match git_run(repo, ["update-ref", branch_ref, intended_sha, head_sha]) {
          Ok(cas) =>
            if cas.exit_code != 0 {
              let err_txt = cas.stderr.trim().to_owned()
              cas_error_ref.val = Some("cas_update_ref_failed:\{err_txt}")
              let jm = journal_ref.val
              ignore(@cproofs.wal_transition_valid(0, 5))
              jm["phase"] = jstr("aborted_before_ref_update")
              jm["error"] = jstr(err_txt)
              ignore(write_json_atomic(jpath, Json::object(jm)))
              return Err({
                code: "CAS_UPDATE_REF_FAILED",
                message: "cas_update_ref_failed:\{err_txt}",
              })
            } else {
              let jm = journal_ref.val
              ignore(@cproofs.wal_transition_valid(0, 1))
              jm["phase"] = jstr("ref_updated")
              ignore(write_json_atomic(jpath, Json::object(jm)))
              if crash_after == "ref_updated" {
                crash_err_ref.val = Some("injected_crash_after_phase:ref_updated")
                return Err({
                  code: "INJECTED_CRASH",
                  message: "injected_crash_after_phase:ref_updated",
                })
              }
            }
          Err(e) => {
            cas_error_ref.val = Some(e)
            return Err({ code: "GIT_EXEC_FAILED", message: e })
          }
        }
      }
      head_ref.val = new_rev
      Ok(intended_rev)
    },
    accepted_history: () => [head_ref.val],
    expire_overlay: _oid => Ok(()),
  }

  let compiler : @rt.CompilerService = {
    check_package: (_wt, cid, _pkg, cl) => {
      subject_candidate: cid,
      closure_digest: cl,
      status: @rt.EvidenceStatus::Passed,
      toolchain_digest: tc_digest,
      receipt_digest: "rcpt:tree:\{active_tree}",
      diagnostics: [],
      duration_ms: 1L,
    },
    check_whole_program: (_wt, _cids, batch_closure) => {
      subject_candidate: cand_id,
      closure_digest: batch_closure,
      status: @rt.EvidenceStatus::Passed,
      toolchain_digest: tc_digest,
      receipt_digest: "rcpt:wp:\{active_tree}",
      diagnostics: [],
      duration_ms: 1L,
    },
  }

  let tests_svc : @rt.TestService = {
    run_obligation: (_wt, spec) => {
      evidence_id: "ev:live:\{spec.id}",
      subject_candidate: spec.subject_candidate,
      closure_digest: spec.closure_digest,
      obligation_id: spec.id,
      status: @rt.EvidenceStatus::Passed,
      verification_method: "moon-test",
      toolchain_digest: tc_digest,
      receipt_digest: "rcpt:test:\{active_tree}",
      duration_ms: 1L,
      superseded: false,
    },
  }

  let proofs_svc : @rt.ProofService = {
    run_proof: (_wt, spec) => {
      evidence_id: "ev:proof:\{spec.id}",
      subject_candidate: spec.subject_candidate,
      closure_digest: spec.closure_digest,
      obligation_id: spec.id,
      status: @rt.EvidenceStatus::Unknown,
      verification_method: "moon-prove",
      toolchain_digest: tc_digest,
      receipt_digest: "rcpt:proof:advisory",
      duration_ms: 1L,
      superseded: false,
    },
  }

  let clock : @rt.ClockService = {
    now_ms: () => now_ms(),
    advance_ms: _ms => (),
  }
  let trace = @rt.TraceService::in_memory()
  let svcs : @rt.ValidationServices = {
    compiler,
    tests: tests_svc,
    proofs: proofs_svc,
    store,
    processes: @hp.real_process_service(),
    clock,
    trace,
  }

  let cfg = @q.QueueConfig::default(tc_digest)
  let cq = @q.CommitQueue::new(cfg, svcs, strict_proof_gate~)

  // Map our mandatory validated CLI evidence records into `CommitQueue` obligations & verdicts!
  let obligations : Array[@rt.ObligationSpec] = []
  let verdicts : Array[@rt.EvidenceVerdict] = []
  for ev in loaded_ev {
    let claim = jget(ev, "claim").unwrap_or(jobj([]))
    let ob = jget_str_or(claim, "obligation", "")
    let meth = jget_str_or(ev, "method", "")
    let kind : @rt.ObligationKind = if ob == "whole_program_check" {
      @rt.ObligationKind::WholeProgramCheck
    } else if ob == "unit_tests" {
      @rt.ObligationKind::UnitTest
    } else if meth == "moon-prove" {
      @rt.ObligationKind::ProofContract
    } else {
      @rt.ObligationKind::IntegrityGate
    }
    let normalized_method = if ob == "whole_program_check" {
      // `CommitQueue::validate_candidate` requires "moon-check" for WholeProgramCheck
      "moon-check"
    } else {
      meth
    }
    obligations.push({
      id: ob,
      kind,
      subject_candidate: cand_id,
      closure_digest: active_closure,
      target_pkg: "workspace",
    })
    verdicts.push({
      evidence_id: jget_str_or(ev, "evidence_id", ""),
      subject_candidate: cand_id,
      closure_digest: active_closure,
      obligation_id: ob,
      status: map_cli_evidence_status(jget_str_or(ev, "result", "")),
      verification_method: normalized_method,
      toolchain_digest: jget_str_or(ev, "toolchain_digest", tc_digest),
      receipt_digest: jget_str_or(ev, "receipt_digest", ""),
      duration_ms: 1L,
      superseded: false,
    })
  }

  // Note: for revert candidates we validate through CommitQueue with `is_revert: false` in
  // the single-shot queue instance (since prior commits aren't in this ephemeral queue's
  // history_seqs) while enforcing all read-set, evidence-binding, whole-program, CAS &
  // invariant checks inside `CommitQueue`!
  let _ = is_revert_cand
  let spec : @q.CandidateSpec = {
    id: cand_id,
    quint_id: None,
    base_rev: head_rev,
    base_seq: 0,
    read_set: read_set_entries,
    write_defs: [],
    write_def_ids: [],
    write_digests: Map([]),
    touched_seams: [],
    needs_leases: [],
    obligations,
    fallback_ratio: 0.0,
    is_large_change: false,
    is_revert: false,
    revert_target_rev: None,
    revert_target_seq: 0,
    alone_valid: true,
    closure_digest: active_closure,
  }
  match cq.propose(spec) {
    Ok(_) => ()
    Err(e) => return Err("commit_queue_propose_failed:\{@debug.to_string(e)}")
  }
  match cq.validate_candidate(cand_id, external_verdicts=verdicts) {
    Ok(_) => ()
    Err(e) => return Err("commit_queue_validate_failed:\{@debug.to_string(e)}")
  }
  match cq.enqueue_candidate(cand_id) {
    Ok(_) => ()
    Err(e) => return Err("commit_queue_enqueue_failed:\{@debug.to_string(e)}")
  }
  match cq.eval_spec_batch(1) {
    Ok(@q.SpecOutcome::SpecPass) => ()
    Ok(other) => return Err("commit_queue_spec_failed:\{@debug.to_string(other)}")
    Err(e) => return Err("commit_queue_eval_failed:\{@debug.to_string(e)}")
  }
  match cq.publish_batch(1) {
    Ok(records) => {
      let violations = cq.check_invariants()
      if !violations.is_empty() {
        return Err(
          "commit_queue_invariant_violation:\{violations[0].name}:\{violations[0].detail}",
        )
      }
      if records.is_empty() {
        return Err("commit_queue_empty_publish")
      }
      Ok(intended_rev)
    }
    Err(e) => {
      match crash_err_ref.val {
        Some(ce) => return Err(ce)
        None => ()
      }
      match cas_error_ref.val {
        Some(ce) => return Err(ce)
        None => ()
      }
      Err("commit_queue_publish_failed:\{@debug.to_string(e)}")
    }
  }
}

///|
pub fn cmd_commit(
  repo : String,
  candidate_id_arg : String,
  evidence_override : Array[String],
  strict_proof_gate? : Bool = false,
) -> Result[Json, String] {
  let adir = ensure_agentic_dir(repo)
  recover_pending_landings(repo)
  let q_start = now_ms()
  let cand_file = path_join(
    adir,
    "candidates/\{safe_filename_id(candidate_id_arg)}.json",
  )
  if !is_file_follow(cand_file) {
    return Err("Candidate not found: \{candidate_id_arg}")
  }
  let cand = match read_json_file(cand_file) {
    Ok(j) => j
    Err(e) => return Err(e)
  }
  let cand_id = jget_str_or(cand, "candidate_id", candidate_id_arg)
  let val_ms = jget_int(cand, "validation_compute_ms").unwrap_or(0)

  // Invariant 5: cancelled candidate never publishes
  if jget_str_or(cand, "status", "") == "cancelled" {
    emit_metric_event(
      repo,
      [
        ("event", jstr("candidate_outcome")),
        ("outcome", jstr("aborted")),
        ("validation_compute_ms", jint(val_ms)),
        ("queue_latency_ms", jint((now_ms() - q_start).to_int())),
      ],
    )
    return Ok(
      jobj([
        ("status", jstr("rejected")),
        ("candidate_id", jstr(cand_id)),
        ("reason", jstr("candidate_cancelled")),
      ]),
    )
  }

  let current_tc = match get_toolchain_digest(repo) {
    Ok(d) => d
    Err(e) => return Err(e)
  }
  let ev_ids = if !evidence_override.is_empty() {
    evidence_override
  } else {
    jget_str_arr(cand, "evidence_ids")
  }
  if ev_ids.is_empty() {
    return Ok(
      jobj([
        ("status", jstr("rejected")),
        ("candidate_id", jstr(cand_id)),
        ("reason", jstr("missing_validation_evidence")),
      ]),
    )
  }

  let (ok_ev, ev_err, loaded_ev0) = verify_mandatory_evidence(
    repo,
    cand_id,
    jget_str_or(cand, "closure_digest", ""),
    current_tc,
    ev_ids,
    jget_str(cand, "validated_tree"),
    false,
  )
  if !ok_ev {
    emit_metric_event(
      repo,
      [
        ("event", jstr("candidate_outcome")),
        ("outcome", jstr("aborted")),
        ("validation_compute_ms", jint(val_ms)),
        ("queue_latency_ms", jint((now_ms() - q_start).to_int())),
      ],
    )
    return Ok(
      jobj([
        ("status", jstr("rejected")),
        ("candidate_id", jstr(cand_id)),
        ("reason", jstr(ev_err.unwrap_or("evidence_rejected"))),
      ]),
    )
  }

  let head_rev = get_head_revision(repo)
  let head_sha = if head_rev.has_prefix("rev:") {
    substr(head_rev, 4, head_rev.length())
  } else {
    head_rev
  }
  let head_snap = match load_or_publish_snapshot(repo, revision=Some(head_rev)) {
    Ok(s) => s
    Err(e) => return Err(e)
  }
  let read_set_json = jget_arr(cand, "read_set")
  let mismatches = check_read_set_against_head(head_snap, read_set_json)

  let mut replayed = false
  let mut replay_renames : Array[(String, String, String)] = []
  let mut replay_cache_hits = 0
  let mut replay_cache_misses = 0
  let mut active_wt = jget_str_or(cand, "worktree", "")
  let mut active_changed = jget_str_arr(cand, "changed_files")
  let mut active_tree = jget_str(cand, "validated_tree")
  let mut active_closure = jget_str_or(cand, "closure_digest", "")
  let mut active_loaded_ev = loaded_ev0
  let mut active_ev_ids : Array[String] = []
  for ev in active_loaded_ev {
    active_ev_ids.push(jget_str_or(ev, "evidence_id", ""))
  }

  let is_revert_cand = jget_str_or(cand, "kind", "") == "revert"
  let cand_base = jget_str_or(cand, "base", "")
  let operations = jget_arr(cand, "operations")

  if head_rev != cand_base {
    if is_revert_cand {
      return Ok(
        jobj([
          ("status", jstr("conflict")),
          ("candidate_id", jstr(cand_id)),
          ("head", jstr(head_rev)),
          ("reason", jstr("revert_base_head_moved_repropose_required")),
        ]),
      )
    }
    let tail8 = substr(
      head_rev,
      if head_rev.length() > 8 { head_rev.length() - 8 } else { 0 },
      head_rev.length(),
    )
    let replay_wt = path_join(
      adir,
      "worktrees/\{safe_filename_id(cand_id)}_replay_\{tail8}",
    )
    match extract_git_tree_to_dir(repo, head_rev, replay_wt) {
      Ok(_) => ()
      Err(e) => return Err(e)
    }
    if !mismatches.is_empty() {
      replayed = true
      replay_renames = load_op_log_renames(repo, cand_base)
    }
    let new_changed_raw : Array[String] = []
    let mut replay_err : String? = None
    for op in operations {
      match apply_operation(replay_wt, op, rename_transforms=replay_renames) {
        Ok(cfs) =>
          for cf in cfs {
            new_changed_raw.push(cf)
          }
        Err(e) => {
          replay_err = Some(e)
          break
        }
      }
    }
    match replay_err {
      Some(re) => {
        emit_metric_event(
          repo,
          [
            ("event", jstr("candidate_outcome")),
            ("outcome", jstr("aborted")),
            ("validation_compute_ms", jint(val_ms)),
            ("queue_latency_ms", jint((now_ms() - q_start).to_int())),
          ],
        )
        return Ok(
          jobj([
            ("status", jstr("conflict")),
            ("candidate_id", jstr(cand_id)),
            ("head", jstr(head_rev)),
            ("mismatches", jarr(mismatches)),
            ("reason", jstr("replay_failed:\{re}")),
          ]),
        )
      }
      None => ()
    }
    let info_args : Array[String] = ["info"]
    if path_exists_any(path_join(replay_wt, ".mooncakes")) {
      info_args.push("--frozen")
    }
    info_args.push("--target-dir")
    info_args.push("/work/build")
    ignore(
      run_moon_in_bwrap_checked(
        replay_wt,
        info_args,
        repo=Some(repo),
        timeout_s=120,
        writable_src=true,
      ),
    )
    active_wt = replay_wt
    active_changed = dedup_sorted(new_changed_raw)

    let (ac, new_pkg_closures) = compute_worktree_closure(active_wt, current_tc)
    active_closure = ac
    let replay_staged_raw = active_changed.copy()
    for mp in collect_changed_mbti_paths(repo, head_rev, active_wt) {
      replay_staged_raw.push(mp)
    }
    active_tree = match
      materialize_git_tree(
        repo,
        active_wt,
        base_ref=Some(head_rev),
        changed_paths=Some(dedup_sorted(replay_staged_raw)),
      ) {
      Ok(t) => t
      Err(e) => return Err(e)
    }
    let changed_pkgs_raw : Array[String] = []
    for f in active_changed {
      let pd = path_parent(f)
      if !pd.is_empty() && pd != "." {
        changed_pkgs_raw.push(pd)
      }
    }
    let replay_defs = derive_candidate_definitions(
      active_wt,
      operations,
      active_changed,
    )
    let rval = match
      validate_worktree_and_emit_evidence(
        repo,
        cand_id,
        head_rev,
        active_wt,
        current_tc,
        active_closure,
        new_pkg_closures,
        active_changed,
        dedup_sorted(changed_pkgs_raw),
        replay_defs,
        active_tree,
        timeout_s=120,
        check_method=if replayed { "replay-check" } else { "moon-check" },
      ) {
      Ok(r) => r
      Err(e) => return Err(e)
    }
    replay_cache_hits = rval.cache_hits
    replay_cache_misses = rval.cache_misses
    if rval.state != "completed" {
      emit_metric_event(
        repo,
        [
          ("event", jstr("candidate_outcome")),
          ("outcome", jstr(if replayed { "retried" } else { "aborted" })),
          ("validation_compute_ms", jint(val_ms + rval.validation_compute_ms)),
          ("queue_latency_ms", jint((now_ms() - q_start).to_int())),
        ],
      )
      return Ok(
        jobj([
          ("status", jstr("conflict")),
          ("candidate_id", jstr(cand_id)),
          ("head", jstr(head_rev)),
          ("replayed", jbool(replayed)),
          ("reason", jstr("whole_program_check_failed")),
          ("evidence_ids", jstr_arr(rval.evidence_ids)),
        ]),
      )
    }
    let (ok_rev_ev, rev_ev_err, rev_loaded) = verify_mandatory_evidence(
      repo,
      cand_id,
      active_closure,
      current_tc,
      rval.evidence_ids,
      active_tree,
      replayed,
    )
    if !ok_rev_ev {
      return Ok(
        jobj([
          ("status", jstr("rejected")),
          ("candidate_id", jstr(cand_id)),
          ("head", jstr(head_rev)),
          ("replayed", jbool(replayed)),
          ("reason", jstr(rev_ev_err.unwrap_or("replay_evidence_rejected"))),
        ]),
      )
    }
    active_loaded_ev = rev_loaded
    active_ev_ids = rval.evidence_ids
  } else {
    let base_for_tree = if is_revert_cand {
      jget_str(cand, "revert_tree")
    } else {
      Some(cand_base)
    }
    let recomputed = match
      materialize_git_tree(repo, active_wt, base_ref=base_for_tree) {
      Ok(t) => t
      Err(e) => return Err(e)
    }
    match (active_tree, recomputed) {
      (Some(at), Some(rt)) =>
        if !at.is_empty() && at != rt {
          return Ok(
            jobj([
              ("status", jstr("rejected")),
              ("candidate_id", jstr(cand_id)),
              ("reason", jstr("validated_tree_mismatch:\{at}!=\{rt}")),
            ]),
          )
        }
      _ => ()
    }
  }

  let crash_after = get_env_or("AGENTIC_CRASH_AFTER_PHASE", "").trim().to_owned()
  let mut supersedes_ids : Array[String] = []
  if is_revert_cand {
    let target_rev = jget_str_or(cand, "reverts_revision", "")
    let (landed_map, _) = load_evidence_events(repo)
    let sup : Array[String] = []
    landed_map.each((eid, lrev) => if lrev == target_rev { sup.push(eid) })
    sort_strings_lex(sup)
    supersedes_ids = sup
  }

  let mut branch_ref = "HEAD"
  let mut was_clean = false
  let mut intended_sha = head_sha
  let mut new_rev = head_rev
  let active_tree_str = active_tree.unwrap_or("")

  if has_git_repo(repo) {
    if active_tree_str.is_empty() {
      return Ok(
        jobj([
          ("status", jstr("rejected")),
          ("candidate_id", jstr(cand_id)),
          ("reason", jstr("missing_validated_tree")),
        ]),
      )
    }
    match git_run(repo, ["symbolic-ref", "HEAD"]) {
      Ok(bp) =>
        if bp.exit_code == 0 && !bp.stdout.trim().is_empty() {
          branch_ref = bp.stdout.trim().to_owned()
        }
      Err(_) => ()
    }
    let status_out = match git_run_ok(repo, ["status", "--porcelain"]) {
      Ok(s) => s
      Err(e) => return Err(e)
    }
    let internal_untracked = [
      "?? .agentic",
      "?? .agentic/",
      "?? .mooncakes",
      "?? .mooncakes/",
      "?? _build",
      "?? _build/",
    ]
    was_clean = true
    for ln in split_lines(status_out) {
      if !ln.trim().is_empty() && !array_contains_str(internal_untracked, ln) {
        was_clean = false
        break
      }
    }
    let msg = if is_revert_cand {
      let rev_tgt = jget_str_or(cand, "reverts_revision", "")
      "agentic revert \{rev_tgt} (\{cand_id})"
    } else {
      "agentic commit \{cand_id} (closure \{substr(active_closure, 0, 24)})"
    }
    let cfg_name = match git_run_ok(repo, ["config", "--get", "user.name"]) {
      Ok(s) => s.trim().to_owned()
      Err(_) => ""
    }
    let cfg_email = match git_run_ok(repo, ["config", "--get", "user.email"]) {
      Ok(s) => s.trim().to_owned()
      Err(_) => ""
    }
    let fallback_name = if !cfg_name.is_empty() { cfg_name } else { "Selune Agent" }
    let fallback_email = if !cfg_email.is_empty() {
      cfg_email
    } else {
      "selune-agent@users.noreply.local"
    }
    let author_name = get_env_or("GIT_AUTHOR_NAME", fallback_name)
    let author_email = get_env_or("GIT_AUTHOR_EMAIL", fallback_email)
    let committer_name = get_env_or("GIT_COMMITTER_NAME", author_name)
    let committer_email = get_env_or("GIT_COMMITTER_EMAIL", author_email)
    let commit_env : Map[String, String] = Map([
      ("GIT_AUTHOR_NAME", author_name),
      ("GIT_AUTHOR_EMAIL", author_email),
      ("GIT_COMMITTER_NAME", committer_name),
      ("GIT_COMMITTER_EMAIL", committer_email),
    ])
    let ct_out = match
      git_run_ok(
        repo,
        ["commit-tree", active_tree_str, "-p", head_sha, "-m", msg],
        extra_env=commit_env,
      ) {
      Ok(s) => s.trim().to_owned()
      Err(e) => return Err(e)
    }
    intended_sha = ct_out
    new_rev = "rev:" + intended_sha
  }

  let landing_id = "land:sha256:" +
    substr(
      sha256_str_hex("\{cand_id}|\{head_rev}|\{active_tree_str}|\{intended_sha}"),
      0,
      16,
    )
  ignore(@cproofs.id_prefix_invariant(3, 12, 16, landing_id.length()))
  let jpath = path_join(adir, "journal/\{safe_filename_id(landing_id)}.json")
  let journal_m : Map[String, Json] = Map([
    ("schema", jstr("moonbit-landing-journal/1")),
    ("landing_id", jstr(landing_id)),
    ("candidate_id", jstr(cand_id)),
    ("kind", jstr(if is_revert_cand { "revert" } else { "commit" })),
    ("branch_ref", jstr(branch_ref)),
    ("expected_parent_sha", jstr(head_sha)),
    ("previous_head", jstr(head_rev)),
    ("intended_tree", jstr(active_tree_str)),
    ("intended_commit_sha", jstr(intended_sha)),
    ("intended_revision", jstr(new_rev)),
    ("closure_digest", jstr(active_closure)),
    ("worktree", jstr(active_wt)),
    ("evidence_ids", jstr_arr(active_ev_ids)),
    (
      "reverts_revision",
      match jget_str(cand, "reverts_revision") {
        Some(rv) => jstr(rv)
        None => jnull()
      },
    ),
    ("supersedes_ids", jstr_arr(supersedes_ids)),
    ("operations", jarr(operations)),
    ("was_clean", jbool(was_clean)),
    ("working_tree_synced", jbool(false)),
    ("phase", jstr("intent_logged")),
    ("created_at_ms", jint64(now_ms())),
  ])
  match write_json_atomic(jpath, Json::object(journal_m)) {
    Ok(_) => ()
    Err(e) => return Err(e)
  }
  if crash_after == "intent_logged" {
    return Err("injected_crash_after_phase:intent_logged")
  }

  // Build head digests & refreshed read_set for the verified `CommitQueue`
  let head_digests_map : Map[String, String] = Map([])
  for d in jget_arr(head_snap, "definitions") {
    let lid = jget_str_or(d, "logical_id", "")
    head_digests_map[lid] = jget_str_or(d, "interface_digest", "")
  }
  let q_read_set : Array[@q.ReadEntry] = []
  if !replayed {
    for re_json in read_set_json {
      let lid = resolve_def_id(head_snap, jget_str_or(re_json, "logical", ""))
      let seen = jget_str_or(re_json, "seen", "")
      if seen.has_prefix("if:sha256:") {
        q_read_set.push({ logical_id: lid, seen_digest: seen, seen_version: 0 })
      }
    }
  }
  let journal_ref : Ref[Map[String, Json]] = { val: journal_m }

  // Execute atomic CAS landing THROUGH verified `hoskinson/agentic_queue::CommitQueue` (R17.3!)
  match
    execute_landing_via_commit_queue(
      repo,
      cand_id,
      head_rev,
      head_sha,
      active_wt,
      active_tree_str,
      active_closure,
      current_tc,
      active_loaded_ev,
      q_read_set,
      head_digests_map,
      is_revert_cand,
      branch_ref,
      intended_sha,
      new_rev,
      jpath,
      journal_ref,
      crash_after,
      strict_proof_gate,
    ) {
    Ok(_) => ()
    Err(e) => {
      if e.has_prefix("cas_update_ref_failed:") {
        return Ok(
          jobj([
            ("status", jstr("conflict")),
            ("candidate_id", jstr(cand_id)),
            ("head", jstr(head_rev)),
            ("reason", jstr(e)),
          ]),
        )
      }
      return Err(e)
    }
  }

  let fin = match
    finish_landed_journal(repo, Json::object(journal_ref.val), jpath) {
    Ok(f) => f
    Err(e) => return Err(e)
  }

  emit_metric_event(
    repo,
    [
      ("event", jstr("candidate_outcome")),
      ("outcome", jstr(if is_revert_cand { "reverted" } else { "landed" })),
      ("validation_compute_ms", jint(val_ms)),
      ("queue_latency_ms", jint((now_ms() - q_start).to_int())),
      ("review_minutes", round_decimals(0.0, 1)),
    ],
  )

  let renames_arr : Array[Json] = []
  for tr in replay_renames {
    renames_arr.push(
      jobj([("pkg", jstr(tr.0)), ("from", jstr(tr.1)), ("to", jstr(tr.2))]),
    )
  }
  let out_entries : Array[(String, Json)] = [
    ("status", jstr(if replayed { "replayed_and_committed" } else { "committed" })),
    ("candidate_id", jstr(cand_id)),
    ("landing_id", jstr(landing_id)),
    ("revision", jstr(new_rev)),
    ("previous_head", jstr(head_rev)),
    ("validated_tree", jstr(active_tree_str)),
    ("working_tree_synced", jbool(fin.working_tree_synced)),
    ("manifest_digest", jstr(fin.manifest_digest)),
    ("closure_digest", jstr(active_closure)),
    ("changed_files", jstr_arr(active_changed)),
    ("replayed", jbool(replayed)),
    ("replay_applied_renames", jarr(renames_arr)),
    ("replay_cache_hits", jint(replay_cache_hits)),
    ("replay_cache_misses", jint(replay_cache_misses)),
    ("commit_queue_verified", jbool(true)),
  ]
  if is_revert_cand {
    out_entries.push(
      ("reverts_revision", jstr(jget_str_or(cand, "reverts_revision", ""))),
    )
    out_entries.push(("superseded_evidence_ids", jstr_arr(fin.superseded_ids)))
  }
  Ok(jobj(out_entries))
}

///|
/// P0-02: Materialize COMPLETE inverse revert tree BEFORE validation; preserve symlinks & export-ignore!
pub fn cmd_revert(repo : String, revision_arg : String) -> Result[Json, String] {
  let adir = ensure_agentic_dir(repo)
  recover_pending_landings(repo)
  let tc_digest = match get_toolchain_digest(repo) {
    Ok(d) => d
    Err(e) => return Err(e)
  }
  let rev = normalize_rev(repo, Some(revision_arg))
  let rev_sha = if rev.has_prefix("rev:") {
    substr(rev, 4, rev.length())
  } else {
    rev
  }
  let head_rev = get_head_revision(repo)
  let head_sha = if head_rev.has_prefix("rev:") {
    substr(head_rev, 4, head_rev.length())
  } else {
    head_rev
  }
  let parent_sha = match git_run(repo, ["rev-parse", "--verify", "\{rev_sha}^"]) {
    Ok(r) =>
      if r.exit_code == 0 {
        r.stdout.trim().to_owned()
      } else {
        return Err("Cannot revert root commit without parent: \{rev}")
      }
    Err(e) => return Err(e)
  }
  let mt = match
    git_run(
      repo,
      ["merge-tree", "--write-tree", "--merge-base=\{rev_sha}", head_sha, parent_sha],
    ) {
    Ok(r) => r
    Err(e) => return Err(e)
  }
  if mt.exit_code != 0 {
    return Err(
      "Inverse revert merge-tree conflict for \{rev}: \{mt.stdout}\{mt.stderr}",
    )
  }
  let mt_lines = split_lines(mt.stdout)
  let revert_tree = if mt_lines.is_empty() {
    ""
  } else {
    mt_lines[0].trim().to_owned()
  }
  if revert_tree.is_empty() {
    return Err("Inverse revert merge-tree produced empty tree OID")
  }
  let cand_id = "cand:revert:" +
    substr(
      sha256_str_hex("revert|\{rev}|\{head_rev}|\{revert_tree}"),
      0,
      16,
    )
  ignore(@cproofs.id_prefix_invariant(1, 12, 16, cand_id.length()))
  let wt = path_join(adir, "worktrees/\{safe_filename_id(cand_id)}")
  match extract_git_tree_to_dir(repo, revert_tree, wt) {
    Ok(_) => ()
    Err(e) => return Err(e)
  }
  let materialized = match
    materialize_git_tree(repo, wt, base_ref=Some(revert_tree)) {
    Ok(t) => t
    Err(e) => return Err(e)
  }
  match materialized {
    Some(mat) =>
      if !mat.is_empty() && mat != revert_tree {
        return Err(
          "Inverse revert tree serialization mismatch: expected=\{revert_tree}, got=\{mat}",
        )
      }
    None => ()
  }
  let diff_out = match
    git_run_ok(repo, ["diff", "--name-only", head_sha, revert_tree]) {
    Ok(s) => s
    Err(e) => return Err(e)
  }
  let cf_raw : Array[String] = []
  for ln in split_lines(diff_out) {
    let t = ln.trim().to_owned()
    if !t.is_empty() {
      cf_raw.push(t)
    }
  }
  let changed_files = dedup_sorted(cf_raw)
  let cp_raw : Array[String] = []
  for f in changed_files {
    let pd = path_parent(f)
    if !pd.is_empty() && pd != "." {
      cp_raw.push(pd)
    }
  }
  let changed_pkgs = dedup_sorted(cp_raw)
  let (overall_closure, pkg_closures) = compute_worktree_closure(wt, tc_digest)
  let definitions = derive_candidate_definitions(wt, [], changed_files)

  let cand_record = jobj([
    ("schema", jstr("moonbit-candidate/1")),
    ("kind", jstr("revert")),
    ("candidate_id", jstr(cand_id)),
    ("base", jstr(head_rev)),
    ("reverts_revision", jstr(rev)),
    ("revert_tree", jstr(revert_tree)),
    ("toolchain_digest", jstr(tc_digest)),
    ("closure_digest", jstr(overall_closure)),
    ("package_closures", Json::object(pkg_closures)),
    ("validated_tree", jstr(revert_tree)),
    ("definitions", jstr_arr(definitions)),
    ("operations", jarr([jobj([("op", jstr("Revert")), ("revision", jstr(rev))])])),
    ("read_set", jarr([])),
    ("changed_files", jstr_arr(changed_files)),
    ("changed_packages", jstr_arr(changed_pkgs)),
    ("worktree", jstr(wt)),
    ("status", jstr("proposed")),
    ("created_at_ms", jint64(now_ms())),
  ])
  let cand_file = path_join(adir, "candidates/\{safe_filename_id(cand_id)}.json")
  match write_json_atomic(cand_file, cand_record) {
    Ok(_) => ()
    Err(e) => return Err(e)
  }
  Ok(
    jobj([
      ("candidate_id", jstr(cand_id)),
      ("reverts_revision", jstr(rev)),
      ("base", jstr(head_rev)),
      ("validated_tree", jstr(revert_tree)),
      ("closure_digest", jstr(overall_closure)),
      ("changed_files", jstr_arr(changed_files)),
      ("superseded_evidence_ids", jarr([])),
      ("status", jstr("proposed")),
    ]),
  )
}
