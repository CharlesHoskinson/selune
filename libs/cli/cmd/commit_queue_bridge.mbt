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
fn merge_rename_transforms(
  primary : Array[(String, String, String)],
  extra : Array[(String, String, String)],
) -> Array[(String, String, String)] {
  let out : Array[(String, String, String)] = []
  let seen : Map[String, Bool] = Map([])
  for tr in primary {
    let key = "\{tr.0}\u0000\{tr.1}\u0000\{tr.2}"
    if seen.get(key) is None {
      seen[key] = true
      out.push(tr)
    }
  }
  for tr in extra {
    let key = "\{tr.0}\u0000\{tr.1}\u0000\{tr.2}"
    if seen.get(key) is None {
      seen[key] = true
      out.push(tr)
    }
  }
  out
}

///|
fn load_op_log_renames(
  repo : String,
  since_rev : String,
) -> Array[(String, String, String)] {
  ignore(ensure_agentic_dir(repo))
  let log_entries = sqlite_list_op_log(repo)
  if log_entries.is_empty() {
    return load_persisted_rename_transforms(repo, since_rev)
  }
  let reg_state = load_logical_id_registry(repo)
  let persisted_by_landing : Map[String, Array[(String, String, String)]] = Map([])
  for r in reg_state.renames {
    if !r.landing_id.is_empty() {
      let arr = match persisted_by_landing.get(r.landing_id) {
        Some(a) => a
        None => {
          let a : Array[(String, String, String)] = []
          persisted_by_landing[r.landing_id] = a
          a
        }
      }
      arr.push((r.pkg, r.old_name, r.new_name))
    }
  }
  let renames : Array[(String, String, String)] = []
  let mut recording = since_rev.is_empty()
  for e in log_entries {
    if jget_str_or(e, "parent_revision", "") == since_rev {
      recording = true
    }
    if recording {
      let lid = jget_str_or(e, "landing_id", "")
      match persisted_by_landing.get(lid) {
        Some(resolved_list) =>
          if !resolved_list.is_empty() {
            for item in resolved_list {
              renames.push(item)
            }
            continue
          }
        None => ()
      }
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
  merge_rename_transforms(
    renames,
    load_persisted_rename_transforms(repo, since_rev),
  )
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
  strict_proof_gate? : Bool = false,
) -> (Bool, String?, Array[Json]) {
  let adir = ensure_agentic_dir(repo)
  let (_, superseded_map) = load_evidence_events(repo)
  let loaded : Array[Json] = []
  let satisfied : Map[String, Bool] = Map([])

  for eid in ev_ids {
    let ev = match sqlite_load_evidence(repo, eid) {
      Ok(j) => j
      Err(e) =>
        if e.has_prefix("evidence_not_found:") {
          return (false, Some("evidence_not_found:\{eid}"), [])
        } else {
          return (false, Some("evidence_corrupt:\{eid}"), [])
        }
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
    let claim = jget(ev, "claim").unwrap_or(jobj([]))
    let ob = jget_str_or(claim, "obligation", "")
    let meth = jget_str_or(ev, "method", "")
    let res = jget_str_or(ev, "result", "")
    // V2-5 / O1: Proof contracts must come from `moon-prove` and NEVER accept
    // refutations (`failed`, `disproved`, `counterexample`) or execution errors
    // (`cancelled`, `tool-error`) even in advisory mode (`strict_proof_gate == false`).
    // When `strict_proof_gate == true`, ONLY `proved` is accepted.
    if ob == "proof_contracts" {
      if meth != "moon-prove" {
        return (false, Some("evidence_method_mismatch:\{ob}:\{meth}"), [])
      }
      if strict_proof_gate {
        if res != "proved" {
          return (false, Some("unacceptable_proof_status_strict:\{res}"), [])
        }
      } else {
        let advisory_ok = res == "proved" ||
          res == "unknown" ||
          res == "unsupported" ||
          res == "timeout"
        if !advisory_ok {
          return (false, Some("unacceptable_proof_status:\{res}"), [])
        }
      }
    } else if !is_acceptable_evidence_status(res) {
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
    if array_contains_str(mandatory_obligations, ob) {
      if !expected_obligation_method_ok(ob, meth, is_replay) {
        return (false, Some("evidence_method_mismatch:\{ob}:\{meth}"), [])
      }
      if jget_str_or(claim, "specification_digest", "") !=
        expected_obligation_spec_digest(ob) {
        return (false, Some("evidence_specification_mismatch:\{ob}"), [])
      }
      satisfied[ob] = true
    }
    // Gap 56: verify keyed HMAC-SHA256 attestation MAC when present (or when repo key provisioned)
    let key_file = path_join(adir, "keys/evidence_hmac.key")
    let has_env_key = !get_env_or("AGENTIC_EVIDENCE_HMAC_KEY", "").trim().is_empty()
    let has_att = jget(ev, "attestation") is Some(Object(_))
    if has_att || has_env_key || is_file_follow(key_file) {
      if !verify_evidence_attestation_mac(repo, ev) {
        return (false, Some("evidence_mac_invalid:\{eid}"), [])
      }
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
  for rec in sqlite_list_evidence_events(repo) {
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
  false
}

///|
fn has_op_log_entry(
  repo : String,
  landing_id : String,
  revision : String,
) -> Bool {
  sqlite_has_op_log_entry(repo, landing_id, revision)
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
  ignore(ensure_agentic_dir(repo))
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

  // Record any landed Rename (or reverted Rename) in `.agentic/logical_ids.json`
  // BEFORE Phase 2 publishes facts for `new_rev` so LogicalDefId is preserved across renames!
  if is_revert {
    let target_rev = jget_str_or(Json::object(jm), "reverts_revision", "")
    ignore(apply_revert_renames_to_registry(repo, landing_id, new_rev, target_rev))
  } else {
    ignore(
      apply_landed_renames_to_registry(
        repo,
        landing_id,
        new_rev,
        jget_arr(Json::object(jm), "operations"),
        wt=jget_str(Json::object(jm), "worktree"),
      ),
    )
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
    ignore(
      sqlite_append_op_log(
        repo,
        landing_id,
        new_rev,
        jget_str_or(Json::object(jm), "previous_head", ""),
        cand_id,
        jget_arr(Json::object(jm), "operations"),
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

  // Phase 4: Idempotent candidate record update in SQLite `candidate_overlays`
  match sqlite_load_candidate(repo, cand_id) {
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
      ignore(
        sqlite_update_committed_candidate_metadata(
          repo,
          cand_id,
          Json::object(out_c),
        ),
      )
    }
    _ => ()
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
/// Map all 10 canonical evidence statuses cleanly into `@rt.EvidenceStatus`.
fn map_cli_evidence_status(s : String) -> @rt.EvidenceStatus {
  if s == "proved" {
    @rt.EvidenceStatus::Proved
  } else if s == "passed" {
    @rt.EvidenceStatus::Passed
  } else if s == "failed" {
    @rt.EvidenceStatus::Failed
  } else if s == "disproved" {
    @rt.EvidenceStatus::Disproved
  } else if s == "counterexample" {
    @rt.EvidenceStatus::Counterexample
  } else if s == "timeout" {
    @rt.EvidenceStatus::Timeout
  } else if s == "unsupported" {
    @rt.EvidenceStatus::Unsupported
  } else if s == "cancelled" {
    @rt.EvidenceStatus::Cancelled
  } else if s == "tool-error" {
    @rt.EvidenceStatus::ToolError
  } else {
    @rt.EvidenceStatus::Unknown
  }
}

///|
/// Gap G1: Real ephemeral CommitQueue worktree cleanup helper.
/// Only removes ephemeral `_cq_` directories inside `<repo>/.agentic/worktrees/`
/// and fails closed if removal fails or the path persists on disk.
pub fn remove_cq_worktree(adir : String, wt_path : String) -> Result[Unit, String] {
  let wt_root = realpath_or(path_join(adir, "worktrees"))
  let base = path_basename(wt_path)
  if !base.has_prefix("_cq_") {
    return Err("refusing to remove non-ephemeral worktree: \{wt_path}")
  }
  if !path_exists_any(wt_path) {
    return Ok(())
  }
  let resolved = realpath_or(wt_path)
  if path_relative_to(resolved, wt_root) is None {
    return Err("worktree path escapes .agentic/worktrees: \{wt_path}")
  }
  if !rmtree(wt_path) {
    return Err("failed to remove worktree: \{wt_path}")
  }
  if path_exists_any(wt_path) {
    Err("worktree still exists after removal: \{wt_path}")
  } else {
    Ok(())
  }
}

///|
/// Gap 9: Run real sandboxed `moon check` inside `bwrap` for `CommitQueue::CompilerService`.
pub fn run_cq_bwrap_moon_check(
  repo : String,
  wt_path : String,
  pkg_opt : String?,
  cand_id : String,
  closure_digest : String,
  tc_digest : String,
) -> @rt.CheckResult {
  let t0 = now_ms()
  let has_mc = path_exists_any(path_join(wt_path, ".mooncakes")) ||
    path_exists_any(path_join(repo, ".mooncakes"))
  let target_pkg : String? = match pkg_opt {
    Some(p) =>
      if p.is_empty() || p == "." || p == "workspace" || p == "default" {
        None
      } else {
        Some(p)
      }
    None => None
  }
  let chk_spec = @tc.cmd_check(
    frozen=has_mc,
    output_json=true,
    target_dir="/work/build",
    path?=target_pkg,
  )
  let run = run_moon_in_bwrap_checked(
    wt_path,
    chk_spec.args,
    repo=Some(repo),
    timeout_s=120,
  )
  let status_str = if !run.verified { "tool-error" } else { run.status }
  let diags : Array[String] = []
  let parsed_diags : Array[String] = try {
    let cr = @tc.parse_check_json(run.output)
    let out : Array[String] = []
    for d in cr.diagnostics {
      out.push("\{d.level}[\{d.error_code}]: \{d.path}: \{d.message}")
    }
    out
  } catch {
    _ => []
  }
  for d in parsed_diags {
    diags.push(d)
  }
  if diags.is_empty() && status_str != "passed" && !run.output.trim().is_empty() {
    diags.push(substr(run.output.trim().to_owned(), 0, 500))
  }
  let elapsed = now_ms() - t0
  {
    subject_candidate: cand_id,
    closure_digest,
    status: map_cli_evidence_status(status_str),
    toolchain_digest: tc_digest,
    receipt_digest: "sha256:" + sha256_str_hex(run.output),
    diagnostics: diags,
    duration_ms: if elapsed < 1L { 1L } else { elapsed },
  }
}

///|
/// Gap 28: Run real sandboxed `moon prove` inside `bwrap` for `CommitQueue::ProofService`.
pub fn run_cq_bwrap_moon_prove(
  repo : String,
  wt_path : String,
  spec : @rt.ObligationSpec,
  tc_digest : String,
) -> @rt.EvidenceVerdict {
  let t0 = now_ms()
  let proof_pkgs = discover_proof_packages(wt_path)
  if proof_pkgs.is_empty() {
    return {
      evidence_id: "ev:proof:\{spec.id}:none",
      subject_candidate: spec.subject_candidate,
      closure_digest: spec.closure_digest,
      obligation_id: spec.id,
      status: @rt.EvidenceStatus::Unsupported,
      verification_method: "moon-prove",
      toolchain_digest: tc_digest,
      receipt_digest: "sha256:" + sha256_str_hex("no_proof_packages_found"),
      duration_ms: 1L,
      superseded: false,
    }
  }
  let target_pkgs : Array[String] = if !spec.target_pkg.is_empty() &&
    spec.target_pkg != "workspace" &&
    spec.target_pkg != "default" &&
    array_contains_str(proof_pkgs, spec.target_pkg) {
    [spec.target_pkg]
  } else {
    proof_pkgs
  }
  let mut overall_status = "proved"
  let outputs : Array[String] = []
  for ppk in target_pkgs {
    let (st, run) = run_sandboxed_moon_prove(repo, wt_path, Some(ppk), timeout_s=120)
    outputs.push("\{ppk}:\{st}:\{run.output}")
    if st != "proved" {
      if overall_status == "proved" || st == "counterexample" || st == "disproved" {
        overall_status = st
      }
    }
  }
  let combined = join_strings(outputs, "\n---\n")
  let rcpt = "sha256:" + sha256_str_hex(combined)
  let elapsed = now_ms() - t0
  {
    evidence_id: "ev:sha256:" +
    sha256_str_hex("\{spec.subject_candidate}|\{spec.id}|\{overall_status}|\{rcpt}"),
    subject_candidate: spec.subject_candidate,
    closure_digest: spec.closure_digest,
    obligation_id: spec.id,
    status: map_cli_evidence_status(overall_status),
    verification_method: "moon-prove",
    toolchain_digest: tc_digest,
    receipt_digest: rcpt,
    duration_ms: if elapsed < 1L { 1L } else { elapsed },
    superseded: false,
  }
}

///|
/// Execute the production commit landing THROUGH the verified MoonBit `hoskinson/agentic_queue::CommitQueue`!
/// CLOSES Opus 01b Gap #2 (`R17.3`), Gap 9 (real bwrap CompilerService), Gap 28 (real bwrap ProofService),
/// and Gap G1 (real ephemeral worktree creation & cleanup in `remove_worktree`)!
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
  before_publish_hook? : (() -> Unit)? = None,
) -> Result[String, String] {
  let adir = ensure_agentic_dir(repo)
  let cas_error_ref : Ref[String?] = { val: None }
  let crash_err_ref : Ref[String?] = { val: None }
  let head_ref : Ref[String] = { val: head_rev }
  let wt_seq : Ref[Int] = { val: 0 }

  let store : @rt.ProjectStore = {
    head_revision: () => head_ref.val,
    digest_at: (_rev, lid) => head_digests_map.get(lid),
    head_digests: () => head_digests_map.copy(),
    create_worktree: (cid, base) => {
      wt_seq.val = wt_seq.val + 1
      let cq_wt = path_join(
        adir,
        "worktrees/_cq_\{safe_filename_id(cand_id)}_\{safe_filename_id(cid)}_\{wt_seq.val}",
      )
      let mat_res = if has_git_repo(repo) && !active_tree.is_empty() {
        extract_git_tree_to_dir(repo, active_tree, cq_wt)
      } else {
        copy_tree_filtered(active_wt, cq_wt, [".git", ".agentic", "_build"])
      }
      match mat_res {
        Ok(_) => Ok({ id: cid, path: cq_wt, base_rev: base })
        Err(e) => Err({ code: "WORKTREE_CREATE_FAILED", message: e })
      }
    },
    remove_worktree: wt =>
      match remove_cq_worktree(adir, wt.path) {
        Ok(_) => Ok(())
        Err(e) => Err({ code: "WORKTREE_REMOVE_FAILED", message: e })
      },
    publish_atomic: (expected_head, new_rev, _cids, _new_digests) => {
      if expected_head != head_ref.val {
        return Err({ code: "CAS_HEAD_MISMATCH", message: "cas_head_mismatch" })
      }
      match before_publish_hook {
        Some(hook) => hook()
        None => ()
      }
      // P1 #1: Serialize against concurrent cancellation via SQLite BEGIN IMMEDIATE
      // and recheck candidate status IMMEDIATELY BEFORE `git update-ref`!
      let lock_db = match
        sqlite_begin_commit_ref_critical_section(repo, cand_id) {
        Ok(d) => d
        Err(err_msg) => {
          let jm = journal_ref.val
          ignore(@cproofs.wal_transition_valid(0, 5))
          jm["phase"] = jstr("aborted_before_ref_update")
          jm["error"] = jstr(err_msg)
          ignore(write_json_atomic(jpath, Json::object(jm)))
          cas_error_ref.val = Some(err_msg)
          return Err({
            code: if err_msg == "candidate_cancelled" {
              "CANDIDATE_CANCELLED"
            } else {
              "COMMIT_CRITICAL_SECTION_FAILED"
            },
            message: err_msg,
          })
        }
      }
      if has_git_repo(repo) {
        match git_run(repo, ["update-ref", branch_ref, intended_sha, head_sha]) {
          Ok(cas) =>
            if cas.exit_code != 0 {
              sqlite_finish_commit_ref_critical_section(lock_db, cand_id, false)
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
              sqlite_finish_commit_ref_critical_section(lock_db, cand_id, true)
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
            sqlite_finish_commit_ref_critical_section(lock_db, cand_id, false)
            cas_error_ref.val = Some(e)
            return Err({ code: "GIT_EXEC_FAILED", message: e })
          }
        }
      } else {
        sqlite_finish_commit_ref_critical_section(lock_db, cand_id, true)
      }
      head_ref.val = new_rev
      Ok(intended_rev)
    },
    accepted_history: () => [head_ref.val],
    expire_overlay: _oid => Ok(()),
  }

  // Gap 9: real sandboxed bwrap `moon check` wired into CompilerService!
  let compiler : @rt.CompilerService = {
    check_package: (wt, cid, pkg, cl) =>
      run_cq_bwrap_moon_check(repo, wt.path, Some(pkg), cid, cl, tc_digest),
    check_whole_program: (wt, _cids, batch_closure) =>
      run_cq_bwrap_moon_check(repo, wt.path, None, cand_id, batch_closure, tc_digest),
  }

  let tests_svc : @rt.TestService = {
    run_obligation: (wt, spec) => {
      let t0 = now_ms()
      let has_mc = path_exists_any(path_join(wt.path, ".mooncakes")) ||
        path_exists_any(path_join(repo, ".mooncakes"))
      let args : Array[String] = ["test"]
      if has_mc {
        args.push("--frozen")
      }
      args.push("-v")
      args.push("--target-dir")
      args.push("/work/build")
      if !spec.target_pkg.is_empty() &&
        spec.target_pkg != "workspace" &&
        spec.target_pkg != "default" {
        args.push(spec.target_pkg)
      }
      let run = run_moon_in_bwrap_checked(wt.path, args, repo=Some(repo), timeout_s=120)
      let st = if !run.verified { "tool-error" } else { run.status }
      let rcpt = "sha256:" + sha256_str_hex(run.output)
      let elapsed = now_ms() - t0
      {
        evidence_id: "ev:sha256:" +
        sha256_str_hex("\{spec.subject_candidate}|\{spec.id}|\{st}|\{rcpt}"),
        subject_candidate: spec.subject_candidate,
        closure_digest: spec.closure_digest,
        obligation_id: spec.id,
        status: map_cli_evidence_status(st),
        verification_method: "moon-test",
        toolchain_digest: tc_digest,
        receipt_digest: rcpt,
        duration_ms: if elapsed < 1L { 1L } else { elapsed },
        superseded: false,
      }
    },
  }

  // Gap 28: real sandboxed bwrap `moon prove` wired into ProofService!
  let proofs_svc : @rt.ProofService = {
    run_proof: (wt, spec) => run_cq_bwrap_moon_prove(repo, wt.path, spec, tc_digest),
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
  let _ = is_revert_cand
  run_commit_queue_bridge_with_services(
    repo,
    cand_id,
    head_rev,
    active_closure,
    tc_digest,
    loaded_ev,
    read_set_entries,
    svcs,
    intended_rev,
    strict_proof_gate,
    cas_error_ref~,
    crash_err_ref~,
  )
}

///|
/// Gap M2: Persist all in-memory `CommitQueue` trace spans to
/// `<repo>/.agentic/traces/commit_queue.jsonl` whenever `.agentic/` exists.
pub fn persist_commit_queue_traces(
  repo : String,
  trace : @rt.TraceService,
) -> Unit {
  let adir = path_join(repo, ".agentic")
  if !is_dir_follow(adir) {
    return
  }
  let traces_dir = path_join(adir, "traces")
  ignore(mkdir_p(traces_dir))
  let trace_file = path_join(traces_dir, "commit_queue.jsonl")
  let sb = StringBuilder()
  for ev in (trace.events)() {
    let cid_json = match ev.candidate_id {
      Some(c) => jstr(c)
      None => jnull()
    }
    let rec = jobj([
      ("timestamp_ms", jint64(ev.timestamp_ms)),
      ("span", jstr(ev.span)),
      ("kind", jstr(ev.kind)),
      ("candidate_id", cid_json),
      ("detail", jstr(ev.detail)),
    ])
    sb.write_string(canonical_json(rec))
    sb.write_string("\n")
  }
  let payload = sb.to_string()
  if !payload.is_empty() {
    ignore(append_file_str(trace_file, payload))
  }
}

///|
fn format_cleanup_failures_list(cfs : Array[@rt.CleanupFailure]) -> String {
  let sb = StringBuilder()
  sb.write_string("[")
  for i in 0..<cfs.length() {
    if i > 0 {
      sb.write_string(" | ")
    }
    let cf = cfs[i]
    sb.write_string(cf.resource)
    sb.write_string(": ")
    sb.write_string(cf.message)
    sb.write_string(" (timed_out=")
    sb.write_string(cf.timed_out.to_string())
    sb.write_string(")")
  }
  sb.write_string("]")
  sb.to_string()
}

///|
/// Gap M1 & M2: Core CommitQueue landing execution accepting injected `ValidationServices`
/// so both production CLI commits and whitebox fault-injection tests exercise the exact
/// same `worktree:<cand_id>` bracket, `eval_spec_batch_detailed` dual-error preservation
/// (validation failure FIRST, cleanup failures SECOND), and `.agentic/traces/commit_queue.jsonl`
/// trace persistence!
pub fn run_commit_queue_bridge_with_services(
  repo : String,
  cand_id : String,
  head_rev : String,
  active_closure : String,
  tc_digest : String,
  loaded_ev : Array[Json],
  read_set_entries : Array[@q.ReadEntry],
  svcs : @rt.ValidationServices,
  intended_rev : String,
  strict_proof_gate : Bool,
  cas_error_ref? : Ref[String?] = { val: None },
  crash_err_ref? : Ref[String?] = { val: None },
) -> Result[String, String] {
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
    Err(e) => {
      persist_commit_queue_traces(repo, svcs.trace)
      return Err("commit_queue_propose_failed:\{@debug.to_string(e)}")
    }
  }
  match cq.validate_candidate(cand_id, external_verdicts=verdicts) {
    Ok(_) => ()
    Err(@q.QueueError::ValidationFailedWithCleanup(primary, cfs)) => {
      let msg = "commit_queue_validate_failed: validation_failure=\{@debug.to_string(primary)}; cleanup_failures=\{format_cleanup_failures_list(cfs)}"
      persist_commit_queue_traces(repo, svcs.trace)
      write_stderr(msg + "\n")
      return Err(msg)
    }
    Err(e) => {
      persist_commit_queue_traces(repo, svcs.trace)
      return Err("commit_queue_validate_failed:\{@debug.to_string(e)}")
    }
  }
  match cq.enqueue_candidate(cand_id) {
    Ok(_) => ()
    Err(e) => {
      persist_commit_queue_traces(repo, svcs.trace)
      return Err("commit_queue_enqueue_failed:\{@debug.to_string(e)}")
    }
  }
  match cq.eval_spec_batch_detailed(1) {
    Ok(report) =>
      if report.outcome != @q.SpecOutcome::SpecPass {
        let msg = "commit_queue_spec_failed:" + report.format_operator_summary()
        persist_commit_queue_traces(repo, svcs.trace)
        write_stderr(msg + "\n")
        return Err(msg)
      }
    Err(e) => {
      persist_commit_queue_traces(repo, svcs.trace)
      return Err("commit_queue_eval_failed:\{@debug.to_string(e)}")
    }
  }
  let res = match cq.publish_batch(1) {
    Ok(records) => {
      let violations = cq.check_invariants()
      if !violations.is_empty() {
        Err(
          "commit_queue_invariant_violation:\{violations[0].name}:\{violations[0].detail}",
        )
      } else if records.is_empty() {
        Err("commit_queue_empty_publish")
      } else {
        Ok(intended_rev)
      }
    }
    Err(e) => {
      match crash_err_ref.val {
        Some(ce) => Err(ce)
        None =>
          match cas_error_ref.val {
            Some(ce) => Err(ce)
            None => Err("commit_queue_publish_failed:\{@debug.to_string(e)}")
          }
      }
    }
  }
  persist_commit_queue_traces(repo, svcs.trace)
  res
}

///|
/// Gaps 4, 5, G6, G8: Build a `@edit.WorkspaceSnapshot` from `wt` and published `snap`.
fn build_edit_workspace_snapshot(
  wt : String,
  snap : Json,
) -> @edit.WorkspaceSnapshot {
  let rev = jget_str_or(snap, "revision", "")
  let defs : Map[@edit.LogicalDefId, @edit.DefState] = Map([])
  for d in jget_arr(snap, "definitions") {
    let lid = jget_str_or(d, "logical_id", "")
    if lid.is_empty() {
      continue
    }
    defs[lid] = {
      logical: lid,
      pkg: jget_str_or(d, "package", "."),
      name: jget_str_or(d, "name", ""),
      file: jget_str_or(d, "file", ""),
      interface_digest: jget_str_or(d, "interface_digest", ""),
      body_digest: jget_str_or(d, "body_digest", ""),
      deleted: false,
    }
  }
  let files : Map[@edit.FileId, String] = Map([])
  let entries : Array[(String, String, Int)] = []
  walk_tree_no_follow(wt, [".git", ".agentic", "_build", ".mooncakes"], entries)
  for item in entries {
    let (abs_f, rel, kind) = item
    if kind != 1 {
      continue
    }
    let base = path_basename(rel)
    if base.has_suffix(".mbt") ||
      base.has_suffix(".mbti") ||
      base.has_suffix(".mbtp") ||
      base == "moon.pkg" ||
      base == "moon.mod" {
      match read_file_str(abs_f) {
        Ok(txt) => files[rel] = txt
        Err(_) => ()
      }
    }
  }
  { revision: rev, defs, files }
}

///|
fn find_def_json_in_snap(snap : Json, raw_sym : String) -> Json? {
  let resolved = resolve_def_id(snap, raw_sym)
  for d in jget_arr(snap, "definitions") {
    if jget_str_or(d, "logical_id", "") == resolved {
      return Some(d)
    }
  }
  let (full_pkg, pkg_leaf, _kind_opt, fn_name) = parse_symbol_ref_with_kind(raw_sym)
  for d in jget_arr(snap, "definitions") {
    let dn = jget_str_or(d, "name", "")
    let dp = jget_str_or(d, "package", "")
    if dn == fn_name {
      match (full_pkg, pkg_leaf) {
        (Some(fp), _) => if dp == fp || path_basename(dp) == path_basename(fp) { return Some(d) }
        (None, Some(pl)) => if dp == pl || path_basename(dp) == pl { return Some(d) }
        (None, None) => return Some(d)
      }
    }
  }
  None
}

///|
fn resolve_cli_symbol_handle(
  op : Json,
  base_snap : Json,
  head_snap : Json,
) -> @edit.SymbolHandle {
  // Support native `@edit.SymbolHandle` JSON objects as well as CLI string symbol refs!
  match jget(op, "symbol") {
    Some(Object(sm)) => {
      let sobj = Json::object(sm)
      let raw_lid = jget_str_or(sobj, "logical", "")
      let lid = resolve_def_id(base_snap, raw_lid)
      return {
        logical: if lid.is_empty() { raw_lid } else { lid },
        pkg: jget_str_or(sobj, "pkg", "."),
        name: jget_str_or(sobj, "name", ""),
        kind: jget_str_or(sobj, "kind", "fn"),
        file: jget_str_or(sobj, "file", ""),
        loc: None,
        expected_digest: jget_str(sobj, "expected_digest"),
      }
    }
    _ => ()
  }
  let sym_raw = {
    let s1 = jget_str_or(op, "symbol", "")
    if !s1.is_empty() {
      s1
    } else {
      let s2 = jget_str_or(op, "handle", "")
      if !s2.is_empty() { s2 } else { jget_str_or(op, "old_name", "") }
    }
  }
  match find_def_json_in_snap(base_snap, sym_raw) {
    Some(d) =>
      return {
        logical: jget_str_or(d, "logical_id", sym_raw),
        pkg: jget_str_or(d, "package", "."),
        name: jget_str_or(d, "name", ""),
        kind: jget_str_or(d, "kind", "fn"),
        file: jget_str_or(d, "file", ""),
        loc: None,
        expected_digest: None,
      }
    None => ()
  }
  match find_def_json_in_snap(head_snap, sym_raw) {
    Some(d) =>
      return {
        logical: jget_str_or(d, "logical_id", sym_raw),
        pkg: jget_str_or(d, "package", "."),
        name: jget_str_or(d, "name", ""),
        kind: jget_str_or(d, "kind", "fn"),
        file: jget_str_or(d, "file", ""),
        loc: None,
        expected_digest: None,
      }
    None => ()
  }
  let (full_pkg, pkg_leaf, kind_opt, fn_name) = parse_symbol_ref_with_kind(sym_raw)
  let pkg = match full_pkg {
    Some(fp) => fp
    None => pkg_leaf.unwrap_or(".")
  }
  let kind = kind_opt.unwrap_or("fn")
  {
    logical: if sym_raw.has_prefix("def:") { sym_raw } else { "def:\{pkg}/\{kind}/\{fn_name}" },
    pkg,
    name: fn_name,
    kind,
    file: "",
    loc: None,
    expected_digest: None,
  }
}

///|
fn strip_outer_braces_for_edit_body(raw : String) -> String {
  let t = raw.trim().to_owned()
  if t.length() >= 2 && t.has_prefix("{") && t.has_suffix("}") {
    substr(t, 1, t.length() - 1).trim().to_owned()
  } else {
    t
  }
}

///|
/// Convert CLI JSON operations and read_set into a typed `@edit.EditPlan` (Gap 5).
fn cli_ops_to_edit_plan(
  base_rev : String,
  operations : Array[Json],
  read_set_json : Array[Json],
  base_snap : Json,
  head_snap : Json,
) -> @edit.EditPlan {
  let ops : Array[@edit.EditOp] = []
  for op in operations {
    let kind = {
      let k1 = jget_str_or(op, "op", "")
      if !k1.is_empty() {
        k1
      } else {
        let k2 = jget_str_or(op, "kind", "")
        if !k2.is_empty() { k2 } else { jget_str_or(op, "type", "") }
      }
    }
    if kind == "Rename" {
      let sym = resolve_cli_symbol_handle(op, base_snap, head_snap)
      let new_name = {
        let n1 = jget_str_or(op, "new_name", "")
        if !n1.is_empty() { n1 } else { jget_str_or(op, "to", "") }
      }
      ops.push(@edit.EditOp::Rename(sym, new_name))
    } else if kind == "ReplaceBody" {
      let sym = resolve_cli_symbol_handle(op, base_snap, head_snap)
      let raw_body = match jget_str(op, "new_body") {
        Some(v) => v
        None =>
          match jget_str(op, "body") {
            Some(v) => v
            None => jget_str_or(op, "expr_patch", "")
          }
      }
      ops.push(
        @edit.EditOp::ReplaceBody(
          sym,
          @edit.ExprPatch::WholeBody(strip_outer_braces_for_edit_body(raw_body)),
        ),
      )
    } else if kind == "ChangeSignature" {
      let sym = resolve_cli_symbol_handle(op, base_snap, head_snap)
      let csu : Array[@edit.CallSiteUpdate] = []
      for cu in jget_arr(op, "call_site_updates") {
        csu.push({
          file: jget_str_or(cu, "file", ""),
          caller: jget_str_or(cu, "caller", sym.logical),
          old_call: jget_str_or(cu, "old_call", ""),
          new_call: jget_str_or(cu, "new_call", ""),
        })
      }
      let patch : @edit.SignaturePatch = {
        new_name: jget_str(op, "new_name"),
        params: [],
        return_type: jget_str_or(op, "return_type", "Unit"),
        raise_clause: None,
        visibility: None,
        is_async: false,
        call_site_updates: csu,
      }
      ops.push(@edit.EditOp::ChangeSignature(sym, patch))
    } else if kind == "ExtractFunction" {
      let enc_sym = match jget_str(op, "enclosing_symbol") {
        Some(es) =>
          resolve_cli_symbol_handle(jobj([("symbol", jstr(es))]), base_snap, head_snap)
        None =>
          {
            logical: "def:workspace/fn/enclosing",
            pkg: path_parent(jget_str_or(op, "file", "")),
            name: "",
            kind: "fn",
            file: jget_str_or(op, "file", ""),
            loc: None,
            expected_digest: None,
          }
      }
      let expr_text = {
        let e1 = jget_str_or(op, "old_text", "")
        if !e1.is_empty() { e1 } else { jget_str_or(op, "expr", "") }
      }
      ops.push(
        @edit.EditOp::ExtractFunction(
          {
            enclosing: enc_sym,
            expr_text,
            occurrence: jget_int(op, "occurrence").unwrap_or(1),
          },
          {
            new_fn_name: jget_str_or(op, "new_fn_name", "extracted_helper"),
            new_logical_id: "def:\{enc_sym.pkg}/fn/extracted_helper",
            visibility: "",
            params: [],
            return_type: "Unit",
            call_args: [],
          },
        ),
      )
    } else if kind == "AddDependency" {
      ops.push(
        @edit.EditOp::AddDependency(
          jget_str_or(op, "dependency", ""),
          jget_str_or(op, "version", "*"),
        ),
      )
    } else if kind == "RemoveDependency" {
      ops.push(@edit.EditOp::RemoveDependency(jget_str_or(op, "dependency", "")))
    } else if kind == "ReplaceFileRegion" {
      let rel_file = {
        let f1 = jget_str_or(op, "file", "")
        if !f1.is_empty() { f1 } else { jget_str_or(op, "file_id", "") }
      }
      let repl = jget_str_or(op, "replacement", "")
      match jget_str(op, "old_text") {
        Some(ot) =>
          if !ot.is_empty() {
            ops.push(
              @edit.EditOp::ReplaceFileRegion(
                rel_file,
                { text: ot, line_hint: None },
                { text: ot, line_hint: None },
                repl,
              ),
            )
          }
        None =>
          match (jget_str(op, "anchor_start"), jget_str(op, "anchor_end")) {
            (Some(a1), Some(a2)) =>
              if !a1.is_empty() && !a2.is_empty() {
                ops.push(
                  @edit.EditOp::ReplaceFileRegion(
                    rel_file,
                    { text: a1, line_hint: None },
                    { text: a2, line_hint: None },
                    repl,
                  ),
                )
              }
            _ => ()
          }
      }
    }
  }
  let read_set : Array[@edit.ReadEntry] = []
  for re in read_set_json {
    let raw_lid = jget_str_or(re, "logical", "")
    let seen = jget_str_or(re, "seen", "")
    if raw_lid.is_empty() || seen.is_empty() {
      continue
    }
    let resolved_base = resolve_def_id(base_snap, raw_lid)
    let lid = if find_def_json_in_snap(base_snap, resolved_base) is Some(_) {
      resolved_base
    } else {
      resolve_def_id(head_snap, raw_lid)
    }
    read_set.push({ logical: lid, seen })
  }
  { base: base_rev, operations: ops, read_set }
}

///|
/// Build a `@edit.OperationLog` from `.agentic/op_log.jsonl` + `.agentic/logical_ids.json`
/// so `@edit.ReplayEngine` can detect all 9 semantic conflict kinds (Gaps 4, 5, G6, G8).
fn load_cli_edit_operation_log(
  repo : String,
  base_snap : Json,
  head_snap : Json,
) -> @edit.OperationLog {
  let oplog = @edit.OperationLog::new()
  ignore(ensure_agentic_dir(repo))
  let log_entries = sqlite_list_op_log(repo)
  if log_entries.is_empty() {
    return oplog
  }
  let reg_state = load_logical_id_registry(repo)
  let persisted_by_landing : Map[String, Array[PersistedRename]] = Map([])
  for r in reg_state.renames {
    if !r.landing_id.is_empty() {
      match persisted_by_landing.get(r.landing_id) {
        Some(arr) => arr.push(r)
        None => persisted_by_landing[r.landing_id] = [r]
      }
    }
  }
  // Precompute all logical IDs in head_snap per package so rename-affected callers are tracked
  let head_lids_by_pkg : Map[String, Array[String]] = Map([])
  for d in jget_arr(head_snap, "definitions") {
    let pk = jget_str_or(d, "package", ".")
    let lid = jget_str_or(d, "logical_id", "")
    if !lid.is_empty() {
      match head_lids_by_pkg.get(pk) {
        Some(arr) => arr.push(lid)
        None => head_lids_by_pkg[pk] = [lid]
      }
    }
  }

  for e in log_entries {
    let lid_land = jget_str_or(e, "landing_id", "")
    let parent_rev = jget_str_or(e, "parent_revision", "")
    let landed_rev = jget_str_or(e, "revision", "")
    let cid = jget_str_or(e, "candidate_id", lid_land)
    let ops_json = jget_arr(e, "operations")
    let snap_for_parent = if !parent_rev.is_empty() && parent_rev != jget_str_or(base_snap, "revision", "") {
      match load_or_publish_snapshot(repo, revision=Some(parent_rev)) {
        Ok(ps) => ps
        Err(_) => base_snap
      }
    } else {
      base_snap
    }
    let landed_plan = cli_ops_to_edit_plan(
      parent_rev,
      ops_json,
      [],
      snap_for_parent,
      head_snap,
    )
    // Collect rename_affected_defs (same package & importing defs) and exact persisted renames
    let rename_affected : Array[String] = []
    let fixed_ops : Array[@edit.EditOp] = []
    let mut has_rename = false
    for op in landed_plan.operations {
      match op {
        @edit.EditOp::Rename(sym, new_name) => {
          has_rename = true
          let mut matched_persisted = false
          match persisted_by_landing.get(lid_land) {
            Some(plist) =>
              for pr in plist {
                if pr.new_name == new_name &&
                  (pr.old_name == sym.name || pr.logical_id == sym.logical) {
                  fixed_ops.push(
                    @edit.EditOp::Rename(
                      { ..sym, logical: pr.logical_id, pkg: pr.pkg, name: pr.old_name },
                      pr.new_name,
                    ),
                  )
                  for def_lid in head_lids_by_pkg.get(pr.pkg).unwrap_or([]) {
                    if def_lid != pr.logical_id {
                      rename_affected.push(def_lid)
                    }
                  }
                  matched_persisted = true
                  break
                }
              }
            None => ()
          }
          if !matched_persisted {
            fixed_ops.push(@edit.EditOp::Rename(sym, new_name))
            for def_lid in head_lids_by_pkg.get(sym.pkg).unwrap_or([]) {
              if def_lid != sym.logical {
                rename_affected.push(def_lid)
              }
            }
          }
        }
        other => fixed_ops.push(other)
      }
    }
    if has_rename {
      // Also include callers across all packages in head_snap as potentially rename-affected
      // when the landed commit performed ONLY renames (compiler-resolved call-site updates).
      let mut only_renames = true
      for op in fixed_ops {
        match op {
          @edit.EditOp::Rename(_, _) => ()
          _ => only_renames = false
        }
      }
      if only_renames {
        for d in jget_arr(head_snap, "definitions") {
          let dlid = jget_str_or(d, "logical_id", "")
          if !dlid.is_empty() {
            rename_affected.push(dlid)
          }
        }
      }
    }
    let final_plan : @edit.EditPlan = { ..landed_plan, operations: fixed_ops }
    ignore(
      oplog.record_landed(
        parent_rev,
        landed_rev,
        cid,
        final_plan,
        rename_affected_defs=dedup_sorted(rename_affected),
      ),
    )
  }
  oplog
}

///|
pub fn cmd_commit(
  repo : String,
  candidate_id_arg : String,
  evidence_override : Array[String],
  strict_proof_gate? : Bool = false,
  cell_hub? : String? = None,
) -> Result[Json, String] {
  cmd_commit_with_hook(
    repo,
    candidate_id_arg,
    evidence_override,
    strict_proof_gate~,
    cell_hub~,
    before_publish_hook=None,
  )
}

///|
fn cmd_commit_with_hook(
  repo : String,
  candidate_id_arg : String,
  evidence_override : Array[String],
  strict_proof_gate? : Bool = false,
  cell_hub? : String? = None,
  before_publish_hook? : (() -> Unit)? = None,
) -> Result[Json, String] {
  let adir = ensure_agentic_dir(repo)
  recover_pending_landings(repo)
  let q_start = now_ms()
  let cand = match sqlite_load_candidate(repo, candidate_id_arg) {
    Ok(j) => j
    Err(e) => return Err(e)
  }
  let cand_id = jget_str_or(cand, "candidate_id", candidate_id_arg)
  // Retry after a lost reply or interrupted publication. Never land a second
  // edit, or trust journal paths to run a hub command during recovery.
  if jget_str(cand, "status") == Some("committed") {
    match (jget_str(cand, "landing_id"), jget_str(cand, "landed_revision")) {
      (Some(landing), Some(rev)) => {
        let path = path_join(adir, "journal/\{safe_filename_id(landing)}.json")
        match read_json_file(path) {
          Ok(j) if jget_str(j, "candidate_id") == Some(cand_id) &&
            jget_str(j, "intended_revision") == Some(rev) &&
            jget_str(j, "cell_id") is Some(_) => return Ok(cell_commit_receipt(j))
          _ => ()
        }
      }
      _ => ()
    }
  }
  let val_ms = jget_int(cand, "validation_compute_ms").unwrap_or(0)
  let active_cell_hub : String? = match jget_str(cand, "cell_hub") {
    Some(h) if !h.is_empty() => Some(h)
    _ => resolve_cell_hub(repo, cell_hub)
  }
  let mut active_cell_id : String? = jget_str(cand, "cell_id")
  let mut active_cell_ref : String? = jget_str(cand, "cell_candidate_ref")
  let mut active_cell_state : String? = jget_str(cand, "cell_state")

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
    strict_proof_gate~,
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
  let mut active_read_set_entries : Array[@edit.ReadEntry] = []

  // Replay can translate an interface across a rename. It cannot replace
  // a closure read with an interface read, even if another symbol changed.
  for mismatch in mismatches {
    if jget_str_or(mismatch, "seen", "").has_prefix("cl:sha256:") {
      let lid = jget_str_or(mismatch, "logical", "")
      return Ok(jobj([
        ("status", jstr("conflict")),
        ("candidate_id", jstr(cand_id)),
        ("head", jstr(head_rev)),
        ("mismatches", jarr(mismatches)),
        ("reason", jstr("closure_digest_changed:" + lid)),
      ]))
    }
  }

  // Fast-path stale read-set check (Gap 4 / Gap 5): reject stale body or interface reads
  // even when HEAD == cand_base!
  if head_rev == cand_base && !read_set_json.is_empty() && !mismatches.is_empty() {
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
        ("reason", jstr("stale_read_set_at_base")),
      ]),
    )
  }

  if head_rev != cand_base {
    let tail8 = substr(
      head_rev,
      if head_rev.length() > 8 { head_rev.length() - 8 } else { 0 },
      head_rev.length(),
    )
    let mut replay_wt = path_join(
      adir,
      "worktrees/\{safe_filename_id(cand_id)}_replay_\{tail8}",
    )

    // Gap G7: Replay inverse revert onto the moved HEAD via 3-way `git merge-tree`
    // and full revalidation instead of immediately rejecting every moved-head revert!
    if is_revert_cand {
      let target_rev = jget_str_or(cand, "reverts_revision", "")
      let rev_sha = if target_rev.has_prefix("rev:") {
        substr(target_rev, 4, target_rev.length())
      } else {
        target_rev
      }
      let parent_sha = match git_run(repo, ["rev-parse", "--verify", "\{rev_sha}^"]) {
        Ok(r) =>
          if r.exit_code == 0 {
            r.stdout.trim().to_owned()
          } else {
            return Ok(
              jobj([
                ("status", jstr("conflict")),
                ("candidate_id", jstr(cand_id)),
                ("head", jstr(head_rev)),
                ("reason", jstr("revert_replay_missing_parent:\{target_rev}")),
              ]),
            )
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
            ("reason", jstr("revert_replay_merge_tree_conflict:\{target_rev}")),
          ]),
        )
      }
      let mt_lines = split_lines(mt.stdout)
      let replayed_revert_tree = if mt_lines.is_empty() {
        ""
      } else {
        mt_lines[0].trim().to_owned()
      }
      if replayed_revert_tree.is_empty() {
        return Ok(
          jobj([
            ("status", jstr("conflict")),
            ("candidate_id", jstr(cand_id)),
            ("head", jstr(head_rev)),
            ("reason", jstr("revert_replay_empty_tree")),
          ]),
        )
      }
      match extract_git_tree_to_dir(repo, replayed_revert_tree, replay_wt) {
        Ok(_) => ()
        Err(e) => return Err(e)
      }
      let diff_out = match
        git_run_ok(repo, ["diff", "--name-only", head_sha, replayed_revert_tree]) {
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
      active_wt = replay_wt
      active_changed = dedup_sorted(cf_raw)
      active_tree = Some(replayed_revert_tree)
      replayed = true
      let (ac, new_pkg_closures) = compute_worktree_closure(active_wt, current_tc)
      active_closure = ac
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
          is_revert=true,
          check_method="replay-check",
        ) {
        Ok(r) => r
        Err(e) => return Err(e)
      }
      replay_cache_hits = rval.cache_hits
      replay_cache_misses = rval.cache_misses
      if rval.state != "completed" {
        return Ok(
          jobj([
            ("status", jstr("conflict")),
            ("candidate_id", jstr(cand_id)),
            ("head", jstr(head_rev)),
            ("replayed", jbool(true)),
            ("reason", jstr("revert_replay_validation_failed")),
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
        true,
        strict_proof_gate~,
      )
      if !ok_rev_ev {
        return Ok(
          jobj([
            ("status", jstr("rejected")),
            ("candidate_id", jstr(cand_id)),
            ("head", jstr(head_rev)),
            ("replayed", jbool(true)),
            ("reason", jstr(rev_ev_err.unwrap_or("revert_replay_evidence_rejected"))),
          ]),
        )
      }
      active_loaded_ev = rev_loaded
      active_ev_ids = rval.evidence_ids
    } else {
      let mut replay_cell : CellProvisioned? = None
      match active_cell_hub {
        Some(chub) if has_git_repo(repo) =>
          match provision_worktree_cell(repo, chub, cand_id + "-replay", head_rev) {
            Ok(rcp) => {
              replay_cell = Some(rcp)
              replay_wt = rcp.cell_path
            }
            Err(e) => return Err(e)
          }
        _ =>
          match extract_git_tree_to_dir(repo, head_rev, replay_wt) {
            Ok(_) => ()
            Err(e) => return Err(e)
          }
      }
      // Gaps 4, 5, G6, G8, 48: Run typed `@edit.ReplayEngine::replay` against HEAD + OperationLog
      // to detect ALL 9 semantic conflict kinds (ConcurrentBodyEdit, StaleBodyRead,
      // IncompatibleSignatureChange, DivergentRename, ShadowingConflict, TargetDeleted,
      // AnchorConflict, UntrackedMutation, DependencyConflict) and refresh read_set!
      let base_snap = match load_or_publish_snapshot(repo, revision=Some(cand_base)) {
        Ok(bs) => bs
        Err(_) => head_snap
      }
      let head_edit_snap = build_edit_workspace_snapshot(replay_wt, head_snap)
      // The typed replayer tracks interface and body digests only. Closure
      // reads are checked against head_snap above and pinned in the queue below.
      let replay_reads = read_set_json.filter(fn(entry) {
        !jget_str_or(entry, "seen", "").has_prefix("cl:sha256:")
      })
      let edit_plan = cli_ops_to_edit_plan(
        cand_base,
        operations,
        replay_reads,
        base_snap,
        head_snap,
      )
      let edit_oplog = load_cli_edit_operation_log(repo, base_snap, head_snap)
      let replay_engine = @edit.ReplayEngine::new(edit_oplog)
      let replay_outcome = replay_engine.replay(edit_plan, head_edit_snap)
      let engine_renames : Array[(String, String, String)] = []
      match replay_outcome {
        @edit.ReplayOutcome::Conflict(report) => {
          emit_metric_event(
            repo,
            [
              ("event", jstr("candidate_outcome")),
              ("outcome", jstr("aborted")),
              ("validation_compute_ms", jint(val_ms)),
              ("queue_latency_ms", jint((now_ms() - q_start).to_int())),
            ],
          )
          let first_kind = if report.changed_definitions.is_empty() {
            "conflict"
          } else {
            @edit.conflict_kind_to_string(report.changed_definitions[0].kind)
          }
          return Ok(
            jobj([
              ("status", jstr("conflict")),
              ("candidate_id", jstr(cand_id)),
              ("head", jstr(head_rev)),
              ("mismatches", jarr(mismatches)),
              ("conflict_kind", jstr(first_kind)),
              ("conflict_report", report.to_json()),
              ("reason", jstr("semantic_replay_conflict:\{first_kind}:\{report.summary}")),
            ]),
          )
        }
        @edit.ReplayOutcome::Replayed(lifted_plan~, applied_renames~, ..) => {
          active_read_set_entries = lifted_plan.read_set
          for ar in applied_renames {
            engine_renames.push((ar.pkg, ar.old_name, ar.new_name))
          }
          if !applied_renames.is_empty() {
            replayed = true
          }
        }
        @edit.ReplayOutcome::NoReplayNeeded(plan~, ..) =>
          active_read_set_entries = plan.read_set
        @edit.ReplayOutcome::Error(_err) => {
          // For CLI-only fallback forms (e.g. create_if_missing/allow_whole_file/AddDependency on moon.pkg),
          // refresh read_set directly from head_snap and proceed to CLI apply_operation below.
          for re in edit_plan.read_set {
            match head_edit_snap.digest_for_read(re) {
              Some(cur_d) =>
                active_read_set_entries.push({ logical: re.logical, seen: cur_d })
              None => ()
            }
          }
        }
      }

      let available_renames = merge_rename_transforms(
        engine_renames,
        load_op_log_renames(repo, cand_base),
      )
      if !mismatches.is_empty() || !engine_renames.is_empty() {
        replayed = true
        replay_renames = available_renames
      }
      let rename_used : Ref[Bool] = { val: false }
      let new_changed_raw : Array[String] = []
      let mut replay_err : String? = None
      for op in operations {
        match
          apply_operation(
            replay_wt,
            op,
            rename_transforms=available_renames,
            repo=Some(repo),
            rename_applied=Some(rename_used),
            target_revision=Some(head_rev),
          ) {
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
      if rename_used.val && !replayed {
        replayed = true
        replay_renames = available_renames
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
      let info_spec = @tc.cmd_info(
        frozen=path_exists_any(path_join(replay_wt, ".mooncakes")),
        target_dir="/work/build",
      )
      ignore(
        run_moon_in_bwrap_checked(
          replay_wt,
          info_spec.args,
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
      let replay_staged = dedup_sorted(replay_staged_raw)
      active_tree = match
        materialize_git_tree(
          repo,
          active_wt,
          base_ref=Some(head_rev),
          changed_paths=Some(replay_staged),
        ) {
        Ok(t) => t
        Err(e) => return Err(e)
      }
      // Gap QS3: recompute active_changed from actual git diff against post-`moon info` replay tree!
      let sem_changed = active_changed
      active_changed = compute_tree_diff_changed_files(
        repo,
        head_rev,
        active_tree,
        replay_staged,
      )
      let changed_pkgs_raw : Array[String] = []
      for f in sem_changed {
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
        strict_proof_gate~,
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
      // Gap V2-1 / O2: Commit & submit the replayed cell, and reclaim the superseded cell.
      match replay_cell {
        Some(rcp) => {
          match commit_cell_changes(rcp.hub_dir, rcp.cell_path, "selune replay \{cand_id}") {
            Ok(_) => ()
            Err(e) => {
              abandon_and_reclaim_cell(rcp.hub_dir, rcp.cell_id, "replay_commit_failed")
              return Err(e)
            }
          }
          match submit_worktree_cell(rcp.hub_dir, rcp.cell_id, "agentic_replay") {
            Ok(cref) => {
              match active_cell_id {
                Some(old_cid) if !old_cid.is_empty() && old_cid != rcp.cell_id =>
                  abandon_and_reclaim_cell(rcp.hub_dir, old_cid, "superseded_by_replay")
                _ => ()
              }
              active_cell_id = Some(rcp.cell_id)
              active_cell_ref = Some(cref)
              active_cell_state = Some("submitted")
            }
            Err(e) => {
              abandon_and_reclaim_cell(rcp.hub_dir, rcp.cell_id, "replay_submit_failed")
              return Err(e)
            }
          }
        }
        None => ()
      }
    }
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
  match (active_cell_hub, active_cell_id) {
    (Some(hub), Some(id)) if !hub.is_empty() && !id.is_empty() => {
      journal_m["cell_hub"] = jstr(hub)
      journal_m["cell_id"] = jstr(id)
      journal_m["cell_sync_status"] = jstr("reconciliation_required")
    }
    _ => ()
  }
  match write_json_atomic(jpath, Json::object(journal_m)) {
    Ok(_) => ()
    Err(e) => return Err(e)
  }
  if crash_after == "intent_logged" {
    return Err("injected_crash_after_phase:intent_logged")
  }

  // Build head digests & refreshed read_set (both InterfaceDigest & BodyDigest!)
  // for the verified `CommitQueue` (Gap 48: pass refreshed read set after replay!).
  let head_digests_map : Map[String, String] = Map([])
  for d in jget_arr(head_snap, "definitions") {
    let lid = jget_str_or(d, "logical_id", "")
    head_digests_map[lid] = jget_str_or(d, "interface_digest", "")
    head_digests_map[lid + "#body"] = jget_str_or(d, "body_digest", "")
    head_digests_map[lid + "#closure"] = jget_str_or(d, "closure_digest", "")
  }
  let q_read_set : Array[@q.ReadEntry] = []
  if !active_read_set_entries.is_empty() {
    for re in active_read_set_entries {
      let lid = resolve_def_id(head_snap, re.logical)
      if re.seen.has_prefix("if:sha256:") {
        q_read_set.push({ logical_id: lid, seen_digest: re.seen, seen_version: 0 })
      } else if re.seen.has_prefix("body:sha256:") {
        q_read_set.push({
          logical_id: lid + "#body",
          seen_digest: re.seen,
          seen_version: 0,
        })
      }
    }
  } else {
    for re_json in read_set_json {
      let lid = resolve_def_id(head_snap, jget_str_or(re_json, "logical", ""))
      let seen = jget_str_or(re_json, "seen", "")
      if seen.has_prefix("if:sha256:") {
        let effective = if replayed {
          head_digests_map.get(lid).unwrap_or(seen)
        } else {
          seen
        }
        q_read_set.push({ logical_id: lid, seen_digest: effective, seen_version: 0 })
      } else if seen.has_prefix("body:sha256:") {
        let effective = if replayed {
          head_digests_map.get(lid + "#body").unwrap_or(seen)
        } else {
          seen
        }
        q_read_set.push({
          logical_id: lid + "#body",
          seen_digest: effective,
          seen_version: 0,
        })
      }
    }
  }
  for entry in read_set_json {
    let seen = jget_str_or(entry, "seen", "")
    if seen.has_prefix("cl:sha256:") {
      let lid = resolve_def_id(head_snap, jget_str_or(entry, "logical", ""))
      q_read_set.push({ logical_id: lid + "#closure", seen_digest: seen, seen_version: 0 })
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
      before_publish_hook~,
    ) {
    Ok(_) => ()
    Err(e) => {
      if journal_ref.val.get("cell_id") is Some(_) &&
        jget_str(Json::object(journal_ref.val), "phase") == Some("ref_updated") {
        return Ok(cell_commit_receipt(Json::object(journal_ref.val), failure=Some(e)))
      }
      if e == "candidate_cancelled" {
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
            ("status", jstr("cancelled")),
            ("candidate_id", jstr(cand_id)),
            ("head", jstr(head_rev)),
            ("reason", jstr("candidate_cancelled")),
          ]),
        )
      }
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
      if e.has_prefix("commit_queue_validate_failed:") && strict_proof_gate {
        return Ok(
          jobj([
            ("status", jstr("rejected")),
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
    Err(e) if journal_ref.val.get("cell_id") is Some(_) =>
      return Ok(cell_commit_receipt(Json::object(journal_ref.val), failure=Some(e)))
    Err(e) => return Err(e)
  }

  // Gap V2-1 / O2: Land and reclaim the submitted `libs/cells` worktree cell cleanly.
  let mut cell_landed = false
  let mut cell_reclaimed = false
  let mut cell_error : String? = None
  // Project CAS and journal completion have already succeeded. Do not
  // report a failed project commit or invite a duplicate edit on retry.
  match (active_cell_hub, active_cell_id) {
    (Some(chub), Some(cid_cell)) if !chub.is_empty() && !cid_cell.is_empty() => {
      if active_cell_state != Some("submitted") || active_cell_ref is None {
        match submit_worktree_cell(chub, cid_cell, "agentic_commit") {
          Ok(cref) => active_cell_ref = Some(cref)
          Err(e) => cell_error = Some(e)
        }
      }
      if cell_error is None {
        match land_submitted_cell(chub, cid_cell) {
          Ok(hub_head) => {
            cell_landed = true
            // Bind this hub merge to the project revision. The controller
            // independently checks tree equality and ancestry before use.
            if !hub_head.is_empty() {
              let env = moon_env_map()
              env["CELL_ROLE"] = "queue"
              match import_hub_revision(repo, path_join(chub, "hub.git"),
                "refs/selune/landings/" + hub_head, intended_sha, env) {
                Err(e) => cell_error = Some("landing mapping: " + e)
                Ok(_) => ()
              }
            }
            match reclaim_landed_cell(chub, cid_cell, "agentic_commit_landed") {
              Ok(r) => cell_reclaimed = r
              Err(e) => cell_error = Some(cell_error.map(fn(msg) { msg + ", " }).unwrap_or("") + e)
            }
          }
          Err(e) => cell_error = Some(e)
        }
      }
    }
    _ => ()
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
  // Gap QS3: ensure reported `changed_files` matches actual landed git diff (including regenerated pkg.generated.mbti)
  let final_commit_changed = compute_tree_diff_changed_files(
    repo,
    head_rev,
    Some(active_tree_str),
    active_changed,
  )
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
    ("changed_files", jstr_arr(final_commit_changed)),
    ("replayed", jbool(replayed)),
    ("replay_applied_renames", jarr(renames_arr)),
    ("replay_cache_hits", jint(replay_cache_hits)),
    ("replay_cache_misses", jint(replay_cache_misses)),
    ("refreshed_read_set_count", jint(q_read_set.length())),
    ("commit_queue_verified", jbool(true)),
  ]
  match (active_cell_hub, active_cell_id) {
    (Some(chub), Some(cid_cell)) if !chub.is_empty() && !cid_cell.is_empty() => {
      let sync = if !cell_landed { "reconciliation_required" }
        else if cell_error is Some(_) { "maintenance_required" } else { "landed" }
      let saved = match read_json_file(jpath) {
        Ok(Object(record)) if record.get("landing_id") == Some(jstr(landing_id)) &&
          record.get("phase") == Some(jstr("completed")) => {
          record["cell_sync_status"] = jstr(sync)
          record["cell_landed"] = jbool(cell_landed)
          record["cell_reclaimed"] = jbool(cell_reclaimed)
          match cell_error {
            Some(msg) => record["cell_sync_error"] = jstr(msg)
            None => ()
          }
          write_json_atomic(jpath, Json::object(record))
        }
        _ => Err("missing or incomplete landing journal")
      }
      if saved is Err(e) {
        cell_error = Some(cell_error.map(fn(msg) { msg + ", " }).unwrap_or("") + "sync receipt: " + e)
      }
      out_entries.push(("cell_hub", jstr(chub)))
      out_entries.push(("cell_id", jstr(cid_cell)))
      match active_cell_ref {
        Some(cref) => out_entries.push(("cell_candidate_ref", jstr(cref)))
        None => ()
      }
      out_entries.push(("cell_landed", jbool(cell_landed)))
      out_entries.push(("cell_reclaimed", jbool(cell_reclaimed)))
      match cell_error {
        Some(msg) => {
          out_entries.push(("cell_sync_error", jstr(msg)))
          out_entries.push(("cell_sync_status", jstr(if cell_landed { "maintenance_required" } else { "reconciliation_required" })))
        }
        None => out_entries.push(("cell_sync_status", jstr("landed")))
      }
    }
    _ => ()
  }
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
  match sqlite_save_candidate(repo, cand_record) {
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

///|
/// Only called after a confirmed project ref update. Until the controller
/// reports a landing, the hub needs reconciliation, even after WAL recovery.
fn cell_commit_receipt(journal : Json, failure? : String? = None) -> Json {
  let out : Map[String, Json] = Map([])
  for field in ["landing_id", "candidate_id", "cell_id", "cell_hub", "cell_sync_status",
    "cell_sync_error", "cell_landed", "cell_reclaimed"] {
    match jget(journal, field) {
      Some(v) => out[field] = v
      None => ()
    }
  }
  out["status"] = jstr("committed")
  out["revision"] = jstr(jget_str_or(journal, "intended_revision", ""))
  if failure is Some(msg) {
    out["project_sync_status"] = jstr("recovery_required")
    out["project_sync_error"] = jstr(msg)
  } else {
    out["project_sync_status"] = jstr(if jget_str(journal, "phase") == Some("completed") {
      "completed"
    } else { "recovery_required" })
  }
  Json::object(out)
}
