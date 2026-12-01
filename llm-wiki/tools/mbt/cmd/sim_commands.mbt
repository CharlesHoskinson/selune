///|
/// Native SIM command implementations (`sim lint`, `sim collect`, `sim show`,
/// `sim list`, `sim status`, `sim index`, `sim new`, `sim attempt`, `sim deploy`,
/// `sim observe`, `sim recheck`, `sim observe-due`, `sim merge`, `sim audit`).

///|
fn sim_dir(wiki_root : String) -> String {
  @core.path_join(wiki_root, "sim")
}

///|
fn load_sim_entries(wiki_root : String) -> Array[@core.SimEntry] {
  let d = sim_dir(wiki_root)
  if !fs_is_dir(d) {
    return []
  }
  let out : Array[@core.SimEntry] = []
  for name in fs_list_dir_sorted(d) {
    if name.has_suffix(".md") {
      let full = @core.path_join(d, name)
      match fs_read_string_opt(full) {
        Some(text) =>
          out.push(@core.parse_sim_entry(name, @core.path_stem_md(name), text))
        None => ()
      }
    }
  }
  out
}

///|
fn build_alias_map(entries : Array[@core.SimEntry]) -> Map[String, String] {
  let am : Map[String, String] = Map([])
  for e in entries {
    for al in e.aliases() {
      am[al] = e.id()
    }
  }
  am
}

///|
fn save_sim_entry(
  wiki_root : String,
  entry : @core.SimEntry,
) -> Result[String, String] {
  let path = @core.path_join(sim_dir(wiki_root), entry.filename)
  match fs_write_string(path, entry.render()) {
    Ok(_) => Ok(path)
    Err(e) => Err(e)
  }
}

///|
fn load_sim_entry_by_id(
  wiki_root : String,
  id_or_alias : String,
) -> Result[@core.SimEntry, String] {
  let es = load_sim_entries(wiki_root)
  let am = build_alias_map(es)
  let target = match am.get(id_or_alias) {
    Some(t) => t
    None => id_or_alias
  }
  for e in es {
    if e.id() == target {
      if target != id_or_alias {
        host_eprintln("note: " + id_or_alias + " was merged into " + target)
      }
      return Ok(e)
    }
  }
  Err(
    "no SIM entry '" +
    id_or_alias +
    "': create it with `wiki-tool sim new " +
    id_or_alias +
    " --root-cause TEXT`",
  )
}

///|
fn load_sim_audits(wiki_root : String) -> Array[(String, String)] {
  let p = @core.path_join(sim_dir(wiki_root), "AUDITS.tsv")
  match fs_read_string_opt(p) {
    Some(t) => @core.parse_audits_tsv(t)
    None => []
  }
}

///|
fn current_instant_or(override_iso : String?) -> Result[@core.SimInstant, String] {
  match override_iso {
    Some(s) =>
      match @core.parse_iso_instant(s) {
        Some(inst) => Ok(inst)
        None =>
          Err(
            "bad time '" +
            @core.trim(s) +
            "': use ISO-8601 UTC/offset timestamp (for example YYYY-MM-DDTHH:MM:SSZ)",
          )
      }
    None => {
      let now_raw = host_now_utc()
      match @core.parse_iso_instant(now_raw) {
        Some(inst) => Ok(inst)
        None => Err("host UTC clock returned unparseable time '" + now_raw + "'")
      }
    }
  }
}

///|
/// Validate a caller-supplied timestamp against wall-clock `now` (S4) using full-precision
/// UTC instants (including fractional seconds and numeric timezone offsets):
/// - Rejects any timestamp strictly in the future (`> now`).
/// - Allows a past timestamp (`< now`) ONLY when `--backfilled` is explicitly passed.
/// - Canonicalizes the returned timestamp to full-precision UTC (`YYYY-MM-DDTHH:MM:SS[.fff...]Z`).
/// Returns `(canonical_utc_ts, effective_instant, written_at_utc, is_backfilled)`.
fn validate_caller_ts(
  raw_opt : String?,
  backfilled : Bool,
  now_override : String?,
) -> Result[(String, @core.SimInstant, String, Bool), String] {
  let now_inst = match current_instant_or(now_override) {
    Ok(v) => v
    Err(msg) => return Err(msg)
  }
  let written_at = now_inst.format_utc_canonical()
  match raw_opt {
    None => Ok((written_at, now_inst, written_at, backfilled))
    Some(raw) =>
      match @core.norm_iso_instant(raw) {
        Ok((ts_canon, ts_inst)) => {
          let cmp = @core.compare_iso_instants(ts_inst, now_inst)
          if cmp > 0 {
            return Err(
              "timestamp '" +
              ts_canon +
              "' is in the future (now is " +
              written_at +
              "): future timestamps are forbidden",
            )
          }
          if cmp < 0 && !backfilled {
            return Err(
              "past timestamp '" +
              ts_canon +
              "' requires --backfilled (wall-clock now is " +
              written_at +
              ")",
            )
          }
          Ok((ts_canon, ts_inst, written_at, backfilled || cmp < 0))
        }
        Err(msg) => Err(msg)
      }
  }
}

///|
fn git_short_head(repo_root : String) -> String {
  match git_toplevel_opt(repo_root) {
    None => ""
    Some(groot) => {
      let (rc, out, _) = run_git(groot, ["rev-parse", "--short", "HEAD"])
      if rc == 0 {
        @core.trim(out)
      } else {
        ""
      }
    }
  }
}

///|
fn sim_src_exists_fs(src_raw : String, repo_root : String) -> Bool {
  let p = @core.extract_src_path(src_raw)
  if p.length() == 0 {
    return false
  }
  fs_exists(resolve_repo_path(p, repo_root))
}

///|
fn sim_src_mentions_metrics_fs(
  src_raw : String,
  metrics : Array[String],
  repo_root : String,
) -> Bool {
  if metrics.length() == 0 {
    return true
  }
  let p = @core.extract_src_path(src_raw)
  if p.length() == 0 {
    return false
  }
  match fs_read_string_opt(resolve_repo_path(p, repo_root)) {
    None => false
    Some(txt) => {
      for m in metrics {
        if @core.index_of(txt, m, 0) < 0 {
          return false
        }
      }
      true
    }
  }
}

///|
/// Append a live collector measurement block to an append-only observation log file
/// under `llm-wiki/sim/observations/<YYYY-MM-DD>-collect.log` (or custom `save_path`),
/// returning the repo-relative path so observations and rechecks cite verifiable output (S10).
fn append_observation_log(
  wiki_root : String,
  repo_root : String,
  stamp : String,
  win : CollectWindow,
  pairs : Array[(String, Int)],
  custom_path : String?,
) -> Result[String, String] {
  let date_part = if stamp.length() >= 10 {
    @core.slice(stamp, 0, 10)
  } else {
    "unknown"
  }
  let full_path = match custom_path {
    Some(p) =>
      if @core.trim(p).length() > 0 {
        resolve_repo_path(p, repo_root)
      } else {
        @core.path_join(
          @core.path_join(sim_dir(wiki_root), "observations"),
          date_part + "-collect.txt",
        )
      }
    None =>
      @core.path_join(
        @core.path_join(sim_dir(wiki_root), "observations"),
        date_part + "-collect.txt",
      )
  }
  let existing = match fs_read_string_opt(full_path) {
    Some(s) => s
    None => ""
  }
  let rev_s = match win.target_rev {
    Some(r) => r
    None => git_short_head(repo_root)
  }
  let since_s = match win.since {
    Some(s) => s
    None => "none"
  }
  let until_s = match win.until {
    Some(u) => u
    None => "none"
  }
  let lines : Array[String] = [
    "=== collect " +
    stamp +
    " | commit=" +
    rev_s +
    " | scope=" +
    win.scope +
    " | since=" +
    since_s +
    " | until=" +
    until_s +
    " | window_commits=" +
    win.window_commits.to_string() +
    " ===",
  ]
  for pair in pairs {
    lines.push(pair.0 + "=" + pair.1.to_string())
  }
  let block = @core.join_strings(lines, "\n") + "\n"
  let sep = if existing.length() == 0 {
    ""
  } else if existing.has_suffix("\n\n") {
    ""
  } else if existing.has_suffix("\n") {
    "\n"
  } else {
    "\n\n"
  }
  match fs_write_string(full_path, existing + sep + block) {
    Ok(_) => Ok(repo_rel(full_path, repo_root))
    Err(msg) => Err(msg)
  }
}

///|
fn compute_sim_lint(
  wiki_root : String,
  max_days : Int,
  today_override : String?,
  baseline? : BaselineConfig = default_baseline_config(),
) -> @core.SimLintReport {
  let fails : Array[String] = []
  let warns : Array[String] = []
  let mut backfilled_obs_count = 0
  let d = sim_dir(wiki_root)

  // S2 / Issue #4: Resolve trusted append-only git baseline BEFORE checking `sim/`
  // existence so deleting the entire `sim/` directory or failing baseline resolution
  // in strict mode fails closed instead of silently returning 0 failures.
  let mut baseline_sha = ""
  let baseline_sim_blobs : Map[String, String] = Map([])
  match resolve_git_baseline(wiki_root, baseline) {
    Failed(msg) => fails.push("sim baseline: " + msg)
    LocalSkip(Some(w)) => warns.push("sim baseline: " + w)
    LocalSkip(None) => ()
    Resolved(git_root, base_sha) => {
      baseline_sha = base_sha
      match git_rel_path(d, git_root) {
        None =>
          if baseline.require_baseline {
            fails.push(
              "sim baseline: cannot compute git-relative path for '" +
              d +
              "' under '" +
              git_root +
              "'",
            )
          } else {
            warns.push(
              "sim baseline: cannot compute git-relative path for '" + d + "'",
            )
          }
        Some(sim_rel_dir) =>
          match git_list_tree_entries(git_root, base_sha, sim_rel_dir) {
            Err(msg) =>
              if baseline.require_baseline {
                fails.push("sim baseline: " + msg)
              } else {
                warns.push("sim baseline: " + msg)
              }
            Ok(tree_entries) => {
              let prefix = sim_rel_dir + "/"
              for item in tree_entries {
                let (mode, typ, oid, path) = item
                if !path.has_prefix(prefix) {
                  continue
                }
                let sub = @core.slice(path, prefix.length(), path.length())
                // Only direct `sim/<id>.md` entries (exclude `observations/*` and non-.md files)
                if @core.index_of(sub, "/", 0) >= 0 || !sub.has_suffix(".md") {
                  continue
                }
                if typ != "blob" || (mode != "100644" && mode != "100755") {
                  let msg = "sim/" +
                    sub +
                    ": baseline entry at " +
                    base_sha +
                    " has non-regular mode/type '" +
                    mode +
                    " " +
                    typ +
                    "'"
                  if baseline.require_baseline {
                    fails.push(msg)
                  } else {
                    warns.push(msg)
                  }
                  continue
                }
                let (crc, content, cerr) = run_git(git_root, [
                  "cat-file", "blob", oid,
                ])
                if crc != 0 {
                  let msg = "sim/" +
                    sub +
                    ": git cat-file blob failed for " +
                    oid +
                    ": " +
                    @core.one_line(cerr)
                  if baseline.require_baseline {
                    fails.push(msg)
                  } else {
                    warns.push(msg)
                  }
                } else {
                  baseline_sim_blobs[sub] = content
                }
              }
            }
          }
      }
    }
  }

  if !fs_is_dir(d) {
    let base_names : Array[String] = []
    for fname, _ in baseline_sim_blobs {
      base_names.push(fname)
    }
    @core.sort_strings_lex(base_names)
    for fname in base_names {
      fails.push(
        "sim/" +
        fname +
        ": append-only history violation: protected SIM entry deleted from candidate (sim/ directory missing; present in baseline " +
        baseline_sha +
        ")",
      )
    }
    return {
      entries_count: 0,
      failures: fails,
      warnings: warns,
      backfilled_observations: 0,
      baseline_sha,
    }
  }
  let repo_root = @core.path_dirname(wiki_root)
  let es = load_sim_entries(wiki_root)
  let today_inst : @core.SimInstant = match current_instant_or(today_override) {
    Ok(inst) => inst
    Err(msg) => {
      fails.push("sim lint: " + msg)
      { epoch_sec: 0L, fraction: "" }
    }
  }
  let today = today_inst.to_minute_floor()
  let closed = load_sim_audits(wiki_root)
  let closed_map : Map[String, String] = Map([])
  for pair in closed {
    closed_map[pair.0] = pair.1
  }

  let seen_causes : Map[String, String] = Map([])
  let ids : Map[String, Bool] = Map([])
  let cand_by_filename : Map[String, Bool] = Map([])
  let alias_target_entry : Map[String, @core.SimEntry] = Map([])
  for e in es {
    ids[e.id()] = true
    cand_by_filename[e.filename] = true
    for al in e.aliases() {
      alias_target_entry[al] = e
    }
  }

  let reg_path = @core.path_join(d, "metrics.json")
  let reg_opt : Map[String, @core.MetricSpec]? = match
    fs_read_string_opt(reg_path) {
    None => {
      if es.length() > 0 {
        warns.push(
          "no sim/metrics.json: observe-due cannot measure any prediction",
        )
      }
      None
    }
    Some(reg_text) => {
      if @core.references_held_out_tests(reg_text) {
        fails.push(
          "sim/metrics.json: SIM memory collectors must never reference held_out_tests/ (evolve/held-out split)",
        )
      }
      match @core.parse_metrics_registry_json(reg_text) {
        Err(msg) => {
          fails.push(msg)
          Some(Map([]))
        }
        Ok(reg) => {
          let names : Array[String] = []
          for name, _ in reg {
            names.push(name)
          }
          @core.sort_strings_lex(names)
          for name in names {
            match reg.get(name) {
              Some(spec) => {
                let prob = collector_problem_fs(spec, repo_root)
                if prob.length() > 0 {
                  fails.push("sim/metrics.json " + name + ": " + prob)
                }
              }
              None => ()
            }
          }
          Some(reg)
        }
      }
    }
  }

  let used_null : Map[String, Int] = Map([])
  let legacy_no_ev : Array[String] = []
  let legacy_no_owner : Array[String] = []

  for e in es {
    let rel = "sim/" + e.filename
    let meta_id = match e.meta.get("id") {
      Some(v) => v
      None => ""
    }
    if meta_id != e.stem {
      fails.push(
        rel + ": front matter id '" + meta_id + "' differs from the file name",
      )
    }
    let root_cause = match e.meta.get("root_cause") {
      Some(v) => v
      None => ""
    }
    if root_cause.length() == 0 {
      fails.push(rel + ": no root_cause")
    }
    if @core.references_held_out_tests(root_cause) {
      fails.push(
        rel + ": SIM memory root_cause must never reference held_out_tests/",
      )
    }
    let key = @core.norm_cause(root_cause)
    if key.length() > 0 {
      match seen_causes.get(key) {
        Some(prev_id) =>
          fails.push(
            rel +
            ": same root cause as sim/" +
            prev_id +
            ".md: merge them (`wiki-tool sim merge " +
            e.id() +
            " " +
            prev_id +
            "`)",
          )
        None => seen_causes[key] = e.id()
      }
    }
    for al in e.aliases() {
      if ids.contains(al) {
        fails.push(rel + ": alias " + al + " still has its own file: merge it")
      }
    }
    // S17: Relax 60-line hard cap to advisory warning so append-only history is never truncated.
    if e.nlines > @core.sim_max_lines {
      warns.push(
        rel +
        ": " +
        e.nlines.to_string() +
        " lines (advisory >" +
        @core.sim_max_lines.to_string() +
        "): move follow-up work into new attempts without rewriting append-only history",
      )
    }
    let full_path = @core.path_join(d, e.filename)
    let mut head_text_opt : String? = None
    match fs_read_string_opt(full_path) {
      Some(text) => {
        let lines = @core.split_lines(text)
        for i = 0; i < lines.length(); i = i + 1 {
          let ln = lines[i]
          let lno = (i + 1).to_string()
          if @core.has_em_or_en_dash(ln) {
            fails.push(rel + ":" + lno + ": em or en dash")
          }
          if @core.find_emails_in_line(ln).length() > 0 {
            fails.push(rel + ":" + lno + ": email address")
          }
          if @core.has_stale_path_in_line(ln, true) {
            fails.push(rel + ":" + lno + ": absolute home path (write ~/)")
          }
        }
        // S2 / Issue #4: Enforce append-only history against trusted baseline snapshot.
        match baseline_sim_blobs.get(e.filename) {
          Some(base_txt) => {
            head_text_opt = Some(base_txt)
            for v in @core.check_sim_history_append_only(base_txt, text, rel) {
              fails.push(v)
            }
          }
          None => ()
        }
      }
      None => ()
    }
    for ln in e.notes {
      if @core.references_held_out_tests(ln) {
        fails.push(
          rel + ": SIM memory notes must never reference held_out_tests/",
        )
      }
    }

    // S14: Allow 0..N-1 iff A0 is an explicitly backfilled pre-SIM baseline attempt; else 1..N.
    let mut nums_ok = true
    let num_strs : Array[String] = []
    let start_num = if e.attempts.length() > 0 &&
      e.attempts[0].n == 0 &&
      e.attempts[0].is_backfilled() {
      0
    } else {
      1
    }
    for idx = 0; idx < e.attempts.length(); idx = idx + 1 {
      let n = e.attempts[idx].n
      num_strs.push(n.to_string())
      if n != start_num + idx {
        nums_ok = false
      }
    }
    if !nums_ok {
      fails.push(
        rel +
        ": attempt numbers [" +
        @core.join_strings(num_strs, ", ") +
        "] are not " +
        start_num.to_string() +
        ".." +
        (start_num + e.attempts.length() - 1).to_string(),
      )
    }

    for att_idx = 0; att_idx < e.attempts.length(); att_idx = att_idx + 1 {
      let x = e.attempts[att_idx]
      let is_last = att_idx == e.attempts.length() - 1
      let tag = rel + " A" + x.n.to_string()
      let preds = x.all("predict")
      if preds.length() == 0 {
        fails.push(tag + ": no prediction (write it before you deploy)")
      }
      let scalar_metrics : Array[String] = []
      for p in preds {
        if @core.references_held_out_tests(p) {
          fails.push(
            tag +
            ": prediction must never reference held_out_tests/ (evolve/held-out split)",
          )
        }
        match @core.parse_prediction_any(p) {
          Err(_) =>
            fails.push(
              tag +
              ": prediction '" +
              p +
              "' is neither 'metric op value' nor 'targets: [t1, t2, ...]'",
            )
          Ok(Targets(ts)) =>
            for t in ts {
              if @core.references_held_out_tests(t) {
                fails.push(
                  tag +
                  ": target '" +
                  t +
                  "' must never reference held_out_tests/",
                )
              }
            }
          Ok(Scalar(pr)) => {
            if !scalar_metrics.contains(pr.metric) {
              scalar_metrics.push(pr.metric)
            }
            match reg_opt {
              None =>
                if !@core.is_sim_known_metric(pr.metric) {
                  warns.push(
                    tag + ": metric '" + pr.metric + "' is not in the known list",
                  )
                }
              Some(reg) =>
                match reg.get(pr.metric) {
                  None =>
                    fails.push(
                      tag +
                      ": metric '" +
                      pr.metric +
                      "' is not in sim/metrics.json (add a collector, or null with a reason)",
                    )
                  Some(spec) =>
                    match spec.collector {
                      CollectorNull(_) => {
                        let st = x.head_or("state", "deployed")
                        if st != "abandoned" && (x.is_pending() || is_last) {
                          let prev = match used_null.get(pr.metric) {
                            Some(n) => n
                            None => 0
                          }
                          used_null[pr.metric] = prev + 1
                        }
                      }
                      _ => ()
                    }
                }
            }
          }
        }
      }
      // S19: Disallow held_out_tests/ references in any attempt field
      for pair in x.fields {
        if @core.references_held_out_tests(pair.1) {
          fails.push(
            tag +
            ": field '" +
            pair.0 +
            "' must never reference held_out_tests/ (evolve/held-out split)",
          )
        }
      }
      for k in ["date", "audit", "lane", "model", "recorded"] {
        if x.head_or(k, "").length() == 0 {
          fails.push(tag + ": provenance field '" + k + "' is empty")
        }
      }
      if x.get("edit").length() == 0 || x.get("why").length() == 0 {
        fails.push(tag + ": edit or rationale (why) is empty")
      }
      let state = x.head_or("state", "deployed")
      if !@core.is_sim_valid_state(state) {
        fails.push(
          tag +
          ": state '" +
          state +
          "' is not one of " +
          @core.join_strings(@core.sim_valid_states, ", "),
        )
      }
      let win = x.get("window")
      if win.length() > 0 {
        match @core.parse_window_seconds(win) {
          Err(msg) => fails.push(tag + ": " + msg)
          Ok(_) => ()
        }
      }

      // Issue #4 (4.3): Enforce at most one `observed:` field per attempt (even without a git baseline).
      let obs_fields = x.all("observed")
      if obs_fields.length() > 1 {
        fails.push(
          tag +
          ": duplicate observed: field (" +
          obs_fields.length().to_string() +
          " found; at most one observed: line per attempt is allowed; append recheck: lines instead)",
        )
      }

      // S12: Fail any attempt whose `recorded` timestamp is later than its OWN audit close time.
      let rec_raw = x.head_or("recorded", "")
      let rec_inst_opt = @core.parse_iso_instant(rec_raw)
      let own_audit = x.head_or("audit", "")
      match (closed_map.get(own_audit), rec_inst_opt) {
        (Some(closed_at), Some(rec_inst)) =>
          match @core.parse_iso_instant(closed_at) {
            Some(closed_inst) =>
              if @core.compare_iso_instants(rec_inst, closed_inst) > 0 {
                let committed_in_head = match head_text_opt {
                  Some(ht) =>
                    @core.index_of(ht, "## A" + x.n.to_string() + " | ", 0) >= 0 &&
                    @core.index_of(ht, "recorded=" + rec_raw, 0) >= 0
                  None => false
                }
                if committed_in_head && x.has_audit_exception(own_audit) {
                  warns.push(
                    tag +
                    ": historical post-close filing (recorded " +
                    rec_raw +
                    " > audit " +
                    own_audit +
                    " closed " +
                    closed_at +
                    ") documented via audit_exception",
                  )
                } else {
                  fails.push(
                    tag +
                    ": recorded at " +
                    rec_raw +
                    " after its own audit '" +
                    own_audit +
                    "' closed at " +
                    closed_at,
                  )
                }
              }
            None => ()
          }
        _ => ()
      }

      if !x.is_pending() {
        let obs_all = x.observations()
        let accept_src = fn(obs : @core.SimObservation) -> Bool {
          sim_src_exists_fs(obs.src_raw, repo_root)
        }
        let ev_win = x.evaluate_windows_filtered(accept_src)
        let rc_trace = x.recheck_expected_streaks(accept_src)

        // S4 & S5: Count backfilled observations, reject future timestamps, and
        // fail whenever any observation precedes the attempt's `recorded` timestamp
        // (comparing full-precision UTC instants, never floored whole seconds).
        for obs in obs_all {
          if obs.backfilled {
            backfilled_obs_count = backfilled_obs_count + 1
          }
          match @core.parse_iso_instant(obs.at) {
            Some(obs_inst) => {
              if @core.compare_iso_instants(obs_inst, today_inst) > 0 {
                fails.push(
                  tag +
                  ": " +
                  obs.kind +
                  " timestamp '" +
                  obs.at +
                  "' is in the future (now is " +
                  today_inst.format_utc_canonical() +
                  ")",
                )
              }
              match rec_inst_opt {
                Some(r_inst) =>
                  if @core.compare_iso_instants(obs_inst, r_inst) < 0 {
                    fails.push(
                      tag +
                      ": " +
                      obs.kind +
                      " timestamp '" +
                      obs.at +
                      "' precedes attempt recorded timestamp '" +
                      rec_raw +
                      "'",
                    )
                  }
                None => ()
              }
            }
            None => ()
          }
        }

        // Helper: check if a newer appended recheck exists after index `idx` with existing src
        // that mentions all scalar metrics.
        let has_valid_newer_recheck = fn(idx : Int) -> Bool {
          for j = idx + 1; j < obs_all.length(); j = j + 1 {
            let later = obs_all[j]
            if later.kind == "recheck" &&
              sim_src_exists_fs(later.src_raw, repo_root) &&
              sim_src_mentions_metrics_fs(later.src_raw, scalar_metrics, repo_root) {
              return true
            }
          }
          false
        }

        // S3 (missing src path) & S10 (src file must mention predicted metric(s))
        for i = 0; i < obs_all.length(); i = i + 1 {
          let obs = obs_all[i]
          if obs.verdict == "abandoned" || obs.verdict == "superseded" {
            continue
          }
          let exists_ok = sim_src_exists_fs(obs.src_raw, repo_root)
          if !exists_ok {
            if has_valid_newer_recheck(i) && x.has_correction_for(obs.at) {
              warns.push(
                tag +
                ": historical " +
                obs.kind +
                " at " +
                obs.at +
                " cites missing src '" +
                obs.src_path +
                "' (disqualified from valid_streak; superseded by correction and live recheck)",
              )
            } else {
              fails.push(
                tag +
                ": " +
                obs.kind +
                " at " +
                obs.at +
                " cites non-existent src path '" +
                obs.src_path +
                "'",
              )
            }
          } else if scalar_metrics.length() > 0 &&
            !sim_src_mentions_metrics_fs(obs.src_raw, scalar_metrics, repo_root) {
            if has_valid_newer_recheck(i) && x.has_correction_for(obs.at) {
              warns.push(
                tag +
                ": historical " +
                obs.kind +
                " at " +
                obs.at +
                " src '" +
                obs.src_path +
                "' does not mention metric (superseded by correction and live recheck)",
              )
            } else {
              fails.push(
                tag +
                ": " +
                obs.kind +
                " at " +
                obs.at +
                " src '" +
                obs.src_path +
                "' does not mention predicted metric(s): " +
                @core.join_strings(scalar_metrics, ", "),
              )
            }
          }
        }

        // S1: Recorded streak exceeding computed windowed streak is a HARD FAIL
        // (unless an earlier historical recheck is explicitly corrected via `- correction:`
        // and superseded by a later accurate recheck).
        for k = 0; k < rc_trace.length(); k = k + 1 {
          let (obs, expected_st, _acc) = rc_trace[k]
          match obs.recorded_streak {
            Some(rec_st) =>
              if rec_st > expected_st {
                let mut superseded_ok = false
                if k + 1 < rc_trace.length() && x.has_correction_for(obs.at) {
                  let (last_obs, last_exp, last_acc) = rc_trace[rc_trace.length() - 1]
                  match last_obs.recorded_streak {
                    Some(lst) =>
                      if last_acc && lst <= last_exp {
                        superseded_ok = true
                      }
                    None => ()
                  }
                }
                if superseded_ok {
                  warns.push(
                    tag +
                    ": historical recheck at " +
                    obs.at +
                    " recorded streak=" +
                    rec_st.to_string() +
                    " > computed streak=" +
                    expected_st.to_string() +
                    " (preserved append-only; corrected by appended correction and recheck)",
                  )
                } else {
                  fails.push(
                    tag +
                    ": recorded recheck streak=" +
                    rec_st.to_string() +
                    " exceeds computed windowed streak=" +
                    expected_st.to_string() +
                    " (elapsed < " +
                    ev_win.window_label +
                    ")",
                  )
                }
              }
            None => ()
          }
        }

        // S18: Fail any open monitoring attempt whose eligible recheck window passed
        // more than one full window ago without a recheck (`now > last_eligible_window + window_sec`).
        if state == "deployed" &&
          is_last &&
          ev_win.final_verdict == "met" &&
          !@proofs.sim_can_be_fixed(true, ev_win.valid_streak) {
          match @core.parse_iso_instant(ev_win.last_counted_at) {
            Some(base_inst) =>
              match
                base_inst
                .add_seconds(ev_win.window_sec)
                .bind(fn(mid) { mid.add_seconds(ev_win.window_sec) }) {
                Some(overdue_inst) =>
                  if @core.compare_iso_instants(today_inst, overdue_inst) > 0 {
                    fails.push(
                      tag +
                      ": overdue recheck (eligible window " +
                      ev_win.next_eligible_at +
                      " passed more than one full window (" +
                      ev_win.window_label +
                      ") ago without a recheck; run `wiki-tool sim observe-due`)",
                    )
                  }
                None => ()
              }
            None => ()
          }
        }
      }

      if state == "proposed" && !x.is_pending() {
        fails.push(
          tag + ": proposed attempt has an observation (deploy it first)",
        )
      }
      if state == "abandoned" && x.is_pending() {
        fails.push(tag + ": abandoned attempt has no closing observation")
      }
      if state == "proposed" {
        if x.get("owner").length() == 0 {
          if x.is_new_format() {
            fails.push(tag + ": proposed attempt has no owner")
          } else {
            legacy_no_owner.push(e.id() + "/A" + x.n.to_string())
          }
        }
        let due_raw_s = x.get("due")
        let due_inst_opt : @core.SimInstant? = if due_raw_s.length() > 0 {
          @core.parse_iso_instant(due_raw_s)
        } else {
          match rec_inst_opt {
            Some(ri) => ri.add_seconds((@core.sim_due_days * 86400).to_int64())
            None => None
          }
        }
        match due_inst_opt {
          None => fails.push(tag + ": bad due time '" + due_raw_s + "'")
          Some(due_inst) =>
            if @core.compare_iso_instants(today_inst, due_inst) > 0 {
              let owner_s = if x.get("owner").length() > 0 {
                x.get("owner")
              } else {
                "none"
              }
              let due_disp = due_inst.to_minute_floor().format()
              let expire_disp = match
                due_inst.add_seconds((@core.sim_abandon_days * 86400).to_int64()) {
                Some(ex) => ex.to_minute_floor().format()
                None => due_disp
              }
              warns.push(
                tag +
                ": proposed, due " +
                due_disp +
                " passed (owner " +
                owner_s +
                "): deploy it, or observe-due closes it as abandoned after " +
                expire_disp,
              )
            }
        }
      }
      // S11: Verify deploy evidence. Latest evidence must be valid (`changed` is now a HARD FAIL
      // unless superseded by a newer verified or commit-pinned `- evidence: commit:<sha>:<path>` line).
      if state == "deployed" {
        let evs = x.all("evidence")
        if evs.length() == 0 {
          if x.is_new_format() {
            fails.push(
              tag + ": deployed with no evidence (`wiki-tool sim deploy --evidence`)",
            )
          } else {
            legacy_no_ev.push(e.id() + "/A" + x.n.to_string())
          }
        } else {
          let latest_ev = evs[evs.length() - 1]
          let (st, msg) = verify_evidence_fs(latest_ev, repo_root)
          if st == "missing" {
            fails.push(tag + ": evidence not found: " + msg)
          } else if st == "changed" {
            fails.push(
              tag +
              ": stale deploy evidence: " +
              msg +
              " (refresh with `deploy --evidence` or pin `commit:<sha>:<path>`)",
            )
          }
          for ei = 0; ei + 1 < evs.length(); ei = ei + 1 {
            let (est, emsg) = verify_evidence_fs(evs[ei], repo_root)
            if est == "changed" {
              warns.push(
                tag +
                ": historical evidence superseded by newer evidence (" +
                emsg +
                ")",
              )
            }
          }
        }
      }
      if state != "deployed" || !x.is_pending() {
        continue
      }
      let since = x.start_ts()
      for pair in closed {
        let aname = pair.0
        let at = pair.1
        let audit_after_since = match
          (@core.parse_iso_instant(at), @core.parse_iso_instant(since)) {
          (Some(at_i), Some(since_i)) =>
            @core.compare_iso_instants(at_i, since_i) > 0
          _ => @core.lex_compare(at, since) > 0
        }
        if aname != x.head_or("audit", "") && audit_after_since {
          fails.push(
            tag +
            ": audit " +
            aname +
            " closed at " +
            at +
            " with no observation (`wiki-tool sim observe " +
            e.id() +
            " " +
            x.n.to_string() +
            "`)",
          )
          break
        }
      }
      match @core.parse_iso_dt(since) {
        None => fails.push(tag + ": bad recorded time '" + since + "'")
        Some(since_dt) => {
          let age = today.diff_days(since_dt)
          if age > max_days {
            fails.push(
              tag +
              ": deployed " +
              age.to_string() +
              " days ago with no observation (max " +
              max_days.to_string() +
              ")",
            )
          }
        }
      }
    }
  }

  // Issue #4 (4.2 / 4-3): Catch protected SIM files present in the trusted baseline tree
  // that were deleted or renamed in the candidate (unless merged into an alias target that
  // preserves every committed non-pending observed:/recheck: prefix).
  let base_sim_names : Array[String] = []
  for fname, _ in baseline_sim_blobs {
    base_sim_names.push(fname)
  }
  @core.sort_strings_lex(base_sim_names)
  for fname in base_sim_names {
    if cand_by_filename.contains(fname) {
      continue
    }
    let base_rel = "sim/" + fname
    let base_stem = @core.path_stem_md(fname)
    let base_txt = match baseline_sim_blobs.get(fname) {
      Some(t) => t
      None => ""
    }
    match alias_target_entry.get(base_stem) {
      Some(target_e) => {
        for err in @core.check_merged_sim_history_preserved(
          base_txt, base_stem, target_e, base_rel,
        ) {
          fails.push(err)
        }
      }
      None =>
        fails.push(
          base_rel +
          ": append-only history violation: protected SIM entry deleted from candidate (present in baseline " +
          baseline_sha +
          ")",
        )
    }
  }

  let null_names : Array[String] = []
  for name, _ in used_null {
    null_names.push(name)
  }
  @core.sort_strings_lex(null_names)
  for name in null_names {
    let n = match used_null.get(name) {
      Some(c) => c
      None => 0
    }
    let why = match reg_opt {
      Some(reg) =>
        match reg.get(name) {
          Some(spec) =>
            match spec.collector {
              CollectorNull(r) => r
              _ => ""
            }
          None => ""
        }
      None => ""
    }
    warns.push(
      "metric '" +
      name +
      "' has no collector (" +
      n.to_string() +
      " open attempts cannot be observed automatically): " +
      why,
    )
  }
  if legacy_no_ev.length() > 0 {
    warns.push(
      legacy_no_ev.length().to_string() +
      " deployed attempts from before the evidence rule have no evidence (grandfathered): " +
      @core.join_strings(legacy_no_ev, " "),
    )
  }
  if legacy_no_owner.length() > 0 {
    warns.push(
      legacy_no_owner.length().to_string() +
      " proposed attempts from before the expiry rule have no owner (due = recorded + " +
      @core.sim_due_days.to_string() +
      " days): " +
      @core.join_strings(legacy_no_owner, " "),
    )
  }

  let idx_path = @core.path_join(wiki_root, "SIM.md")
  if es.length() > 0 {
    let expected = @core.render_sim_index(es)
    match fs_read_string_opt(idx_path) {
      Some(actual) =>
        if actual != expected {
          fails.push("SIM.md is missing or out of date: run `wiki-tool sim index`")
        }
      None =>
        fails.push("SIM.md is missing or out of date: run `wiki-tool sim index`")
    }
  }

  {
    entries_count: es.length(),
    failures: fails,
    warnings: warns,
    backfilled_observations: backfilled_obs_count,
    baseline_sha,
  }
}

///|
fn run_sim_lint(
  wiki_root : String,
  max_days : Int,
  as_json : Bool,
  baseline? : BaselineConfig = default_baseline_config(),
) -> Int {
  let rep = compute_sim_lint(wiki_root, max_days, None, baseline~)
  if as_json {
    println(rep.to_json().stringify(indent=2))
  } else {
    println(rep.format_text())
  }
  if rep.failures.length() > 0 {
    1
  } else {
    0
  }
}

///|
fn run_sim_collect(
  wiki_root : String,
  metric_opt : String?,
  since_opt : String?,
  until_opt : String?,
  save_opt : String?,
  as_json : Bool,
) -> Int {
  let repo_root = @core.path_dirname(wiki_root)
  let win = resolve_collect_window(repo_root, since_opt, until_opt)
  if win.insufficient_coverage {
    host_eprintln("sim collect: nocover: " + win.coverage_reason)
    return 5
  }
  let now_stamp = host_now_utc()
  match metric_opt {
    Some(name) =>
      match collect_builtin_metric_windowed(repo_root, name, win) {
        None => {
          host_eprintln(
            "unknown metric '" +
            name +
            "'; expected one of: " +
            @core.join_strings(builtin_metric_names, ", "),
          )
          2
        }
        Some(v) => {
          let saved_to : String? = match save_opt {
            Some(p) =>
              match
                append_observation_log(
                  wiki_root,
                  repo_root,
                  now_stamp,
                  win,
                  [(name, v)],
                  Some(p),
                ) {
                Ok(rel) => Some(rel)
                Err(msg) => {
                  host_eprintln("sim collect --save: " + msg)
                  return 1
                }
              }
            None => None
          }
          if as_json {
            let obj : Map[String, Json] = Map([])
            obj["metric"] = Json::string(name)
            obj["value"] = Json::number(v.to_double())
            obj["scope"] = Json::string(win.scope)
            obj["window_commits"] = Json::number(win.window_commits.to_double())
            match win.since {
              Some(s) => obj["since"] = Json::string(s)
              None => obj["since"] = Json::null()
            }
            match win.until {
              Some(u) => obj["until"] = Json::string(u)
              None => obj["until"] = Json::null()
            }
            match win.target_rev {
              Some(r) => obj["target_rev"] = Json::string(r)
              None => obj["target_rev"] = Json::null()
            }
            match saved_to {
              Some(p) => obj["saved_to"] = Json::string(p)
              None => ()
            }
            println(Json::object(obj).stringify(indent=2))
          } else {
            println(v.to_string())
          }
          0
        }
      }
    None => {
      let results = collect_all_builtin_metrics_windowed(repo_root, win)
      let saved_to : String? = match save_opt {
        Some(p) =>
          match
            append_observation_log(
              wiki_root,
              repo_root,
              now_stamp,
              win,
              results,
              Some(p),
            ) {
            Ok(rel) => Some(rel)
            Err(msg) => {
              host_eprintln("sim collect --save: " + msg)
              return 1
            }
          }
        None => None
      }
      if as_json {
        let m : Map[String, Json] = Map([])
        for pair in results {
          m[pair.0] = Json::number(pair.1.to_double())
        }
        let root : Map[String, Json] = Map([])
        root["repo"] = Json::string(repo_rel(repo_root, repo_root))
        root["scope"] = Json::string(win.scope)
        root["window_commits"] = Json::number(win.window_commits.to_double())
        match win.since {
          Some(s) => root["since"] = Json::string(s)
          None => root["since"] = Json::null()
        }
        match win.until {
          Some(u) => root["until"] = Json::string(u)
          None => root["until"] = Json::null()
        }
        match win.target_rev {
          Some(r) => root["target_rev"] = Json::string(r)
          None => root["target_rev"] = Json::null()
        }
        match saved_to {
          Some(p) => root["saved_to"] = Json::string(p)
          None => ()
        }
        root["metrics"] = Json::object(m)
        println(Json::object(root).stringify(indent=2))
      } else {
        if win.since is Some(_) || win.until is Some(_) {
          let s_str = match win.since {
            Some(s) => s
            None => "none"
          }
          let u_str = match win.until {
            Some(u) => u
            None => "none"
          }
          let r_str = match win.target_rev {
            Some(r) => r
            None => "none"
          }
          println(
            "# window scope=" +
            win.scope +
            " since=" +
            s_str +
            " until=" +
            u_str +
            " window_commits=" +
            win.window_commits.to_string() +
            " target_rev=" +
            r_str,
          )
        }
        for pair in results {
          println(pair.0 + "=" + pair.1.to_string())
        }
        match saved_to {
          Some(p) => println("# saved_to=" + p)
          None => ()
        }
      }
      0
    }
  }
}

///|
fn sim_entry_to_json(e : @core.SimEntry) -> Json {
  let mut pend = 0
  let att_json : Array[Json] = []
  for a in e.attempts {
    if a.is_pending() {
      pend = pend + 1
    }
    let am : Map[String, Json] = Map([])
    am["n"] = Json::number(a.n.to_double())
    am["state"] = Json::string(a.head_or("state", "deployed"))
    am["date"] = Json::string(a.head_or("date", ""))
    am["audit"] = Json::string(a.head_or("audit", ""))
    am["lane"] = Json::string(a.head_or("lane", ""))
    am["model"] = Json::string(a.head_or("model", ""))
    am["recorded"] = Json::string(a.head_or("recorded", ""))
    am["deployed_at"] = Json::string(a.head_or("deployed_at", ""))
    am["written_at"] = Json::string(a.head_or("written_at", ""))
    am["commit"] = Json::string(a.head_or("commit", ""))
    am["backfilled"] = Json::boolean(a.is_backfilled())
    am["context"] = Json::string(a.head_or("context", ""))
    am["carried_from"] = Json::string(a.head_or("carried_from", ""))
    am["edit"] = Json::string(a.get("edit"))
    am["why"] = Json::string(a.get("why"))
    am["predict"] = @core.json_str_array(a.all("predict"))
    let pred_targets = a.predicted_targets()
    let fixed_t = a.fixed_targets()
    let missed_t = a.missed_targets()
    am["targets"] = @core.json_str_array(pred_targets)
    am["fixed"] = @core.json_str_array(fixed_t)
    am["missed"] = @core.json_str_array(missed_t)
    am["passed"] = Json::number(fixed_t.length().to_double())
    am["total"] = Json::number(pred_targets.length().to_double())
    am["pass_rate"] = Json::string(
      if a.get("pass_rate").length() > 0 {
        a.get("pass_rate")
      } else if pred_targets.length() > 0 {
        fixed_t.length().to_string() + "/" + pred_targets.length().to_string()
      } else {
        ""
      },
    )
    let ev = a.evaluate_windows()
    am["observed"] = Json::string(a.observed())
    am["rechecks"] = @core.json_str_array(a.all("recheck"))
    am["corrections"] = @core.json_str_array(a.all("correction"))
    am["audit_exceptions"] = @core.json_str_array(a.all("audit_exception"))
    am["verdict"] = Json::string(ev.final_verdict)
    am["streak"] = Json::number(ev.valid_streak.to_double())
    am["valid_streak"] = Json::number(ev.valid_streak.to_double())
    am["window"] = Json::string(ev.window_label)
    am["window_sec"] = Json::number(ev.window_sec.to_double())
    am["next_eligible_window"] = Json::string(ev.next_eligible_at)
    am["same_window_rechecks"] = Json::number(
      ev.same_window_rechecks.to_double(),
    )
    let ev_all = a.all("evidence")
    am["evidence"] = Json::string(
      if ev_all.length() > 0 { ev_all[ev_all.length() - 1] } else { "" },
    )
    am["evidence_all"] = @core.json_str_array(ev_all)
    att_json.push(Json::object(am))
  }
  let obj : Map[String, Json] = Map([])
  obj["id"] = Json::string(e.id())
  obj["status"] = Json::string(e.status())
  obj["monitoring"] = Json::boolean(e.is_monitoring())
  obj["root_cause"] = Json::string(
    match e.meta.get("root_cause") {
      Some(v) => v
      None => ""
    },
  )
  obj["opened"] = Json::string(
    match e.meta.get("opened") {
      Some(v) => v
      None => ""
    },
  )
  obj["context"] = Json::string(
    match e.meta.get("context") {
      Some(v) => v
      None => ""
    },
  )
  obj["carried_from"] = Json::string(
    match e.meta.get("carried_from") {
      Some(v) => v
      None => ""
    },
  )
  obj["aliases"] = @core.json_str_array(e.aliases())
  obj["attempts_count"] = Json::number(e.attempts.length().to_double())
  obj["pending_count"] = Json::number(pend.to_double())
  obj["notes"] = @core.json_str_array(e.notes)
  obj["attempts"] = Json::array(att_json)
  obj["truncated"] = Json::boolean(false)
  obj["raw_markdown"] = Json::string(e.render())
  Json::object(obj)
}

///|
fn run_sim_show(
  wiki_root : String,
  id_opt : String?,
  show_all : Bool,
  as_json : Bool,
) -> Int {
  if show_all || id_opt is None {
    let es = load_sim_entries(wiki_root)
    if as_json {
      let arr : Array[Json] = []
      for e in es {
        arr.push(sim_entry_to_json(e))
      }
      println(Json::array(arr).stringify(indent=2))
      return 0
    }
    let idx_p = @core.path_join(wiki_root, "SIM.md")
    match fs_read_string_opt(idx_p) {
      Some(text) => {
        println(@core.trim_end_newlines(text))
        0
      }
      None => {
        println(@core.trim_end_newlines(@core.render_sim_index(es)))
        0
      }
    }
  } else {
    match id_opt {
      Some(id) =>
        match load_sim_entry_by_id(wiki_root, id) {
          Err(msg) => {
            host_eprintln("sim: " + msg)
            2
          }
          Ok(entry) => {
            if as_json {
              println(sim_entry_to_json(entry).stringify(indent=2))
            } else {
              println(@core.trim_end_newlines(entry.render()))
            }
            0
          }
        }
      None => 0
    }
  }
}

///|
/// Emit the complete, untruncated SIM memory prompt pack ready for proposer/selector
/// agent system prompts and `libs/cli` context packing (S16 & S17).
fn run_sim_prompt_pack(wiki_root : String, as_json : Bool) -> Int {
  let es = load_sim_entries(wiki_root)
  let rendered = @core.render_sim_index(es)
  if !as_json {
    println(@core.trim_end_newlines(rendered))
    return 0
  }
  let open_ids : Array[String] = []
  let regressed_ids : Array[String] = []
  let fixed_ids : Array[String] = []
  let entries_json : Array[Json] = []
  for e in es {
    match e.status() {
      "open" => open_ids.push(e.id())
      "regressed" => regressed_ids.push(e.id())
      "fixed" => fixed_ids.push(e.id())
      _ => ()
    }
    entries_json.push(sim_entry_to_json(e))
  }
  let obj : Map[String, Json] = Map([])
  obj["provenance"] = Json::string("sim_memory")
  obj["truncated"] = Json::boolean(false)
  obj["entries_count"] = Json::number(es.length().to_double())
  obj["open_ids"] = @core.json_str_array(open_ids)
  obj["regressed_ids"] = @core.json_str_array(regressed_ids)
  obj["fixed_ids"] = @core.json_str_array(fixed_ids)
  obj["entries"] = Json::array(entries_json)
  obj["full_markdown"] = Json::string(rendered)
  println(Json::object(obj).stringify(indent=2))
  0
}

///|
fn run_sim_list(wiki_root : String, as_json : Bool) -> Int {
  let es = load_sim_entries(wiki_root)
  if as_json {
    let arr : Array[Json] = []
    for e in es {
      let mut pend = 0
      for a in e.attempts {
        if a.is_pending() {
          pend = pend + 1
        }
      }
      let m : Map[String, Json] = Map([])
      m["id"] = Json::string(e.id())
      m["status"] = Json::string(e.status())
      m["attempts"] = Json::number(e.attempts.length().to_double())
      m["pending"] = Json::number(pend.to_double())
      m["root_cause"] = Json::string(
        match e.meta.get("root_cause") {
          Some(v) => v
          None => ""
        },
      )
      arr.push(Json::object(m))
    }
    println(Json::array(arr).stringify(indent=2))
  } else {
    println("| id | status | attempts | pending | last attempt | root cause |")
    println("|---|---|---|---|---|---|")
    for e in es {
      println(@core.sim_summary_row(e))
    }
  }
  0
}

///|
fn run_sim_status(wiki_root : String, as_json : Bool) -> Int {
  let es = load_sim_entries(wiki_root)
  let rep = compute_sim_lint(wiki_root, 7, None)
  let mut open_n = 0
  let mut reg_n = 0
  let mut fixed_n = 0
  for e in es {
    match e.status() {
      "open" => open_n = open_n + 1
      "regressed" => reg_n = reg_n + 1
      "fixed" => fixed_n = fixed_n + 1
      _ => ()
    }
  }
  if as_json {
    let obj : Map[String, Json] = Map([])
    obj["entries"] = Json::number(es.length().to_double())
    obj["open"] = Json::number(open_n.to_double())
    obj["regressed"] = Json::number(reg_n.to_double())
    obj["fixed"] = Json::number(fixed_n.to_double())
    obj["lint"] = rep.to_json()
    println(Json::object(obj).stringify(indent=2))
  } else {
    let idx_p = @core.path_join(wiki_root, "SIM.md")
    match fs_read_string_opt(idx_p) {
      Some(text) => {
        let lines = @core.split_lines(text)
        let cap = if lines.length() < 45 { lines.length() } else { 45 }
        for i = 0; i < cap; i = i + 1 {
          println(lines[i])
        }
        println("")
      }
      None => ()
    }
    println(rep.format_text())
  }
  if rep.failures.length() > 0 {
    1
  } else {
    0
  }
}

///|
fn run_sim_index(wiki_root : String) -> Int {
  let es = load_sim_entries(wiki_root)
  let rendered = @core.render_sim_index(es)
  let target = @core.path_join(wiki_root, "SIM.md")
  match fs_write_string(target, rendered) {
    Err(msg) => {
      host_eprintln("sim: " + msg)
      1
    }
    Ok(_) => {
      println(
        "wrote " +
        home_rel(target) +
        " (" +
        es.length().to_string() +
        " entries)",
      )
      0
    }
  }
}

///|
fn open_deployed_attempts(
  e : @core.SimEntry,
  skip_n : Int,
) -> Array[@core.SimAttempt] {
  let out : Array[@core.SimAttempt] = []
  for x in e.attempts {
    if x.n != skip_n && x.head_or("state", "deployed") == "deployed" && x.is_pending() {
      out.push(x)
    }
  }
  out
}

///|
fn get_attempt_mut(
  e : @core.SimEntry,
  n : Int,
) -> Result[@core.SimAttempt, String] {
  for x in e.attempts {
    if x.n == n {
      return Ok(x)
    }
  }
  Err(e.id() + " has no attempt A" + n.to_string())
}

///|
fn supersede_attempts(
  e : @core.SimEntry,
  ns : Array[Int],
  by : Int,
  at : String,
) -> Result[Unit, String] {
  for n in ns {
    match get_attempt_mut(e, n) {
      Err(msg) => return Err(msg)
      Ok(x) =>
        if x.head_or("state", "deployed") != "deployed" || !x.is_pending() {
          return Err(
            e.id() +
            " A" +
            n.to_string() +
            " is not a deployed attempt without an observation: cannot supersede it",
          )
        }
    }
  }
  let left : Array[String] = []
  for x in open_deployed_attempts(e, by) {
    let mut covered = false
    for n in ns {
      if n == x.n {
        covered = true
        break
      }
    }
    if !covered {
      left.push("A" + x.n.to_string())
    }
  }
  if left.length() > 0 {
    return Err(
      e.id() +
      " has deployed attempts with no observation (" +
      @core.join_strings(left, " ") +
      "): observe them first (`wiki-tool sim observe` or `wiki-tool sim observe-due`) or pass --supersedes N for each",
    )
  }
  for n in ns {
    match get_attempt_mut(e, n) {
      Ok(x) =>
        x.set(
          "observed",
          at +
          " | superseded | no-value | superseded by A" +
          by.to_string() +
          " before its window was judged | src llm-wiki/tools/wiki-tool",
        )
      Err(_) => ()
    }
  }
  Ok(())
}

///|
fn run_sim_new(
  wiki_root : String,
  id : String,
  root_cause : String,
  note : String?,
  opened : String?,
  context_opt? : String? = None,
  carried_from_opt? : String? = None,
) -> Int {
  if !@core.is_valid_sim_id(id) {
    host_eprintln(
      "sim: id '" + id + "' must match ^[a-z0-9][a-z0-9-]{1,60}$",
    )
    return 2
  }
  if @core.references_held_out_tests(root_cause) {
    host_eprintln("sim: root_cause must never reference held_out_tests/")
    return 2
  }
  match note {
    Some(n) =>
      if @core.references_held_out_tests(n) {
        host_eprintln("sim: note must never reference held_out_tests/")
        return 2
      }
    None => ()
  }
  let es = load_sim_entries(wiki_root)
  let am = build_alias_map(es)
  match am.get(id) {
    Some(target) => {
      host_eprintln("sim: '" + id + "' is an alias of " + target + ": cite " + target)
      return 3
    }
    None => ()
  }
  let cause = @core.one_line(root_cause)
  for e in es {
    if e.id() == id {
      host_eprintln("sim: entry " + id + " exists: add an attempt instead")
      return 3
    }
    let existing_cause = match e.meta.get("root_cause") {
      Some(v) => v
      None => ""
    }
    if @core.norm_cause(existing_cause) == @core.norm_cause(cause) {
      host_eprintln(
        "sim: identical root cause exists in " +
        e.id() +
        ": cite " +
        e.id() +
        " (or `wiki-tool sim merge`)",
      )
      return 3
    }
  }
  ignore(host_mkdir_p(sim_dir(wiki_root)))
  let opened_date = match opened {
    Some(d) => d
    None => @core.slice(host_now_utc(), 0, 10)
  }
  let meta : Map[String, String] = Map([])
  meta["id"] = id
  meta["root_cause"] = cause
  meta["opened"] = opened_date
  meta["aliases"] = ""
  match context_opt {
    Some(c) => if @core.trim(c).length() > 0 { meta["context"] = @core.one_line(c) }
    None => ()
  }
  match carried_from_opt {
    Some(cf) =>
      if @core.trim(cf).length() > 0 {
        meta["carried_from"] = @core.one_line(cf)
      }
    None => ()
  }
  let notes : Array[String] = match note {
    Some(n) => [@core.one_line(n)]
    None => []
  }
  let entry : @core.SimEntry = {
    filename: id + ".md",
    stem: id,
    meta,
    notes,
    attempts: [],
    nlines: 0,
  }
  match save_sim_entry(wiki_root, entry) {
    Err(msg) => {
      host_eprintln("sim: " + msg)
      1
    }
    Ok(path) => {
      println("new " + id + " -> " + home_rel(path))
      0
    }
  }
}

///|
fn run_sim_attempt(
  wiki_root : String,
  id : String,
  edit_text : String,
  rationale : String,
  predicts : Array[String],
  prov_raw : String,
  proposed : Bool,
  owner : String?,
  due_raw : String?,
  evidence_raw : String?,
  window_opt : String?,
  supersedes : Array[Int],
  backfilled : Bool,
  recorded_raw : String?,
  context_opt? : String? = None,
  carried_from_opt? : String? = None,
  attempt_num_opt? : Int? = None,
  now_override? : String? = None,
) -> Int {
  let e = match load_sim_entry_by_id(wiki_root, id) {
    Ok(v) => v
    Err(msg) => {
      host_eprintln("sim: " + msg)
      return 2
    }
  }
  if predicts.length() == 0 {
    host_eprintln("sim: at least one --predict is required")
    return 2
  }
  if @core.references_held_out_tests(edit_text) ||
    @core.references_held_out_tests(rationale) {
    host_eprintln("sim: attempt edit/rationale must never reference held_out_tests/")
    return 2
  }
  for p in predicts {
    if @core.references_held_out_tests(p) {
      host_eprintln("sim: prediction must never reference held_out_tests/")
      return 2
    }
    match @core.parse_prediction_any(p) {
      Err(msg) => {
        host_eprintln("sim: " + msg)
        return 2
      }
      Ok(_) => ()
    }
  }
  let prov = match @core.parse_prov(prov_raw) {
    Ok(v) => v
    Err(msg) => {
      host_eprintln("sim: " + msg)
      return 2
    }
  }
  let window = match window_opt {
    Some(w) => w
    None => @core.sim_default_window
  }
  match @core.parse_window_minutes(window) {
    Err(msg) => {
      host_eprintln("sim: " + msg)
      return 2
    }
    Ok(_) => ()
  }
  // S4: Reject future --recorded and require --backfilled for past timestamps
  let (recorded, rec_inst, written_at, is_backfilled) = match
    validate_caller_ts(recorded_raw, backfilled, now_override) {
    Ok(v) => v
    Err(msg) => {
      host_eprintln("sim: " + msg)
      return 2
    }
  }
  let mut max_n = 0
  let mut has_a0 = false
  for a in e.attempts {
    if a.n == 0 {
      has_a0 = true
    }
    if a.n > max_n {
      max_n = a.n
    }
  }
  let next_n = match attempt_num_opt {
    Some(0) => {
      if !is_backfilled {
        host_eprintln("sim: --attempt-num 0 requires --backfilled")
        return 2
      }
      if has_a0 {
        host_eprintln("sim: " + e.id() + " already has attempt A0")
        return 3
      }
      0
    }
    Some(other) => {
      host_eprintln(
        "sim: unsupported --attempt-num " +
        other.to_string() +
        " (only 0 is allowed for backfilled pre-SIM baselines)",
      )
      return 2
    }
    None => max_n + 1
  }
  let repo_root = @core.path_dirname(wiki_root)
  let extra : Array[(String, String)] = [("window", window)]
  if proposed {
    match evidence_raw {
      Some(_) => {
        host_eprintln(
          "sim: --evidence belongs to a deployed attempt: give it to `wiki-tool sim deploy`",
        )
        return 2
      }
      None => ()
    }
    match supersede_attempts(e, supersedes, next_n, recorded) {
      Err(msg) => {
        host_eprintln("sim: " + msg)
        return 3
      }
      Ok(_) => ()
    }
    let owner_s = match owner {
      Some(o) =>
        if o.length() == 0 || @core.index_of(o, "|", 0) >= 0 {
          host_eprintln(
            "sim: --proposed needs --owner WHO (the lane or role that ships it)",
          )
          return 2
        } else {
          o
        }
      None => {
        host_eprintln(
          "sim: --proposed needs --owner WHO (the lane or role that ships it)",
        )
        return 2
      }
    }
    let due = match due_raw {
      Some(d) =>
        match @core.norm_iso_instant(d) {
          Ok((ts, _)) => ts
          Err(msg) => {
            host_eprintln("sim: " + msg)
            return 2
          }
        }
      None =>
        match rec_inst.add_seconds((@core.sim_due_days * 86400).to_int64()) {
          Some(di) => di.format_utc_canonical()
          None => recorded
        }
    }
    extra.push(("owner", @core.one_line(owner_s)))
    extra.push(("due", due))
  } else {
    match (owner, due_raw) {
      (Some(_), _) | (_, Some(_)) => {
        host_eprintln("sim: --owner and --due belong to a --proposed attempt")
        return 2
      }
      _ => ()
    }
    let ev_in = match evidence_raw {
      Some(ev) => ev
      None => {
        host_eprintln(
          "sim: a deployed attempt needs --evidence (commit:SHA[:PATH] | unit:NAME | path:PATH | ledger:ID); record a planned edit with --proposed --owner WHO",
        )
        return 2
      }
    }
    if @core.references_held_out_tests(ev_in) {
      host_eprintln("sim: evidence must never reference held_out_tests/")
      return 2
    }
    let ev = match canonical_evidence_fs(ev_in, repo_root) {
      Ok(v) => v
      Err(msg) => {
        host_eprintln("sim: " + msg)
        return 3
      }
    }
    extra.push(("evidence", ev))
    if next_n > 0 {
      match supersede_attempts(e, supersedes, next_n, recorded) {
        Err(msg) => {
          host_eprintln("sim: " + msg)
          return 3
        }
        Ok(_) => ()
      }
    }
  }
  let head : Map[String, String] = Map([])
  for k, v in prov {
    head[k] = v
  }
  let state_s = if proposed { "proposed" } else { "deployed" }
  head["state"] = state_s
  head["recorded"] = recorded
  if !proposed {
    head["deployed_at"] = recorded
  }
  head["written_at"] = written_at
  let pred_commit = git_short_head(repo_root)
  if pred_commit.length() > 0 {
    head["commit"] = pred_commit
  }
  if is_backfilled {
    head["backfilled"] = "true"
  }
  match context_opt {
    Some(c) => if @core.trim(c).length() > 0 { head["context"] = @core.one_line(c) }
    None => ()
  }
  match carried_from_opt {
    Some(cf) =>
      if @core.trim(cf).length() > 0 {
        head["carried_from"] = @core.one_line(cf)
      }
    None => ()
  }
  let flags : Array[String] = []
  let fields : Array[(String, String)] = [
    ("edit", @core.one_line(edit_text)),
    ("why", @core.one_line(rationale)),
  ]
  for p in predicts {
    fields.push(("predict", @core.one_line(p)))
  }
  fields.push(("observed", @core.sim_pending))
  for pair in extra {
    fields.push(pair)
  }
  let new_att : @core.SimAttempt = { n: next_n, head, flags, fields }
  if next_n == 0 {
    let reordered : Array[@core.SimAttempt] = [new_att]
    for a in e.attempts {
      reordered.push(a)
    }
    e.attempts.clear()
    for a in reordered {
      e.attempts.push(a)
    }
  } else {
    e.attempts.push(new_att)
  }
  match save_sim_entry(wiki_root, e) {
    Err(msg) => {
      host_eprintln("sim: " + msg)
      1
    }
    Ok(_) => {
      println(
        e.id() +
        " A" +
        next_n.to_string() +
        " recorded (" +
        state_s +
        "): predict " +
        @core.join_strings(predicts, " and "),
      )
      0
    }
  }
}

///|
fn run_sim_deploy(
  wiki_root : String,
  id : String,
  n : Int,
  evidence_raw : String,
  window_opt : String?,
  supersedes : Array[Int],
  at_raw : String?,
  backfilled? : Bool = false,
  now_override? : String? = None,
) -> Int {
  let e = match load_sim_entry_by_id(wiki_root, id) {
    Ok(v) => v
    Err(msg) => {
      host_eprintln("sim: " + msg)
      return 2
    }
  }
  let x = match get_attempt_mut(e, n) {
    Ok(v) => v
    Err(msg) => {
      host_eprintln("sim: " + msg)
      return 2
    }
  }
  let cur_state = x.head_or("state", "deployed")
  let is_evidence_refresh = cur_state == "deployed"
  if cur_state != "proposed" && !is_evidence_refresh {
    host_eprintln(
      "sim: " + e.id() + " A" + n.to_string() + " is already " + cur_state,
    )
    return 3
  }
  if @core.references_held_out_tests(evidence_raw) {
    host_eprintln("sim: evidence must never reference held_out_tests/")
    return 2
  }
  match window_opt {
    Some(w) =>
      match @core.parse_window_minutes(w) {
        Err(msg) => {
          host_eprintln("sim: " + msg)
          return 2
        }
        Ok(_) => ()
      }
    None => ()
  }
  let (at, _at_inst, written_at, is_bf) = match
    validate_caller_ts(at_raw, backfilled, now_override) {
    Ok(v) => v
    Err(msg) => {
      host_eprintln("sim: " + msg)
      return 2
    }
  }
  let repo_root = @core.path_dirname(wiki_root)
  let ev = match canonical_evidence_fs(evidence_raw, repo_root) {
    Ok(v) => v
    Err(msg) => {
      host_eprintln("sim: " + msg)
      return 3
    }
  }
  if !is_evidence_refresh {
    match supersede_attempts(e, supersedes, n, at) {
      Err(msg) => {
        host_eprintln("sim: " + msg)
        return 3
      }
      Ok(_) => ()
    }
    x.head["state"] = "deployed"
    x.head["deployed_at"] = at
    x.head["deploy_written_at"] = written_at
    if is_bf {
      x.head["backfilled"] = "true"
    }
    let win = match window_opt {
      Some(w) => w
      None =>
        if x.get("window").length() > 0 {
          x.get("window")
        } else {
          @core.sim_default_window
        }
    }
    x.set("window", win)
    x.set("evidence", ev)
  } else {
    // Append refreshed evidence without overwriting historical evidence lines (S11 + S2)
    x.fields.push(("evidence", ev))
  }
  match save_sim_entry(wiki_root, e) {
    Err(msg) => {
      host_eprintln("sim: " + msg)
      1
    }
    Ok(_) => {
      println(
        e.id() +
        " A" +
        n.to_string() +
        " deployed at " +
        at +
        " (evidence " +
        ev +
        ")",
      )
      0
    }
  }
}

///|
fn run_sim_observe(
  wiki_root : String,
  id : String,
  n : Int,
  observed_text : String,
  metric_values : Array[String],
  source : String,
  met_override : String?,
  at_raw : String?,
  force : Bool,
  backfilled? : Bool = false,
  allow_uncommitted? : Bool = false,
  fixed_targets? : Array[String] = [],
  missed_targets? : Array[String] = [],
  now_override? : String? = None,
) -> Int {
  let e = match load_sim_entry_by_id(wiki_root, id) {
    Ok(v) => v
    Err(msg) => {
      host_eprintln("sim: " + msg)
      return 2
    }
  }
  let x = match get_attempt_mut(e, n) {
    Ok(v) => v
    Err(msg) => {
      host_eprintln("sim: " + msg)
      return 2
    }
  }
  if x.head_or("state", "deployed") == "proposed" {
    host_eprintln(
      "sim: " +
      e.id() +
      " A" +
      n.to_string() +
      " is proposed, not deployed: run `wiki-tool sim deploy " +
      e.id() +
      " " +
      n.to_string() +
      "` first",
    )
    return 3
  }
  if !x.is_pending() && !force {
    host_eprintln(
      "sim: " +
      e.id() +
      " A" +
      n.to_string() +
      " already has an observation (append a recheck instead; do not rewrite history)",
    )
    return 3
  }
  if @core.references_held_out_tests(observed_text) ||
    @core.references_held_out_tests(source) {
    host_eprintln("sim: observation and source must never reference held_out_tests/")
    return 2
  }
  // S4: Validate timestamp against wall-clock `now` and canonicalize to full-precision UTC
  let (at, at_inst, written_at, is_bf) = match
    validate_caller_ts(at_raw, backfilled, now_override) {
    Ok(v) => v
    Err(msg) => {
      host_eprintln("sim: " + msg)
      return 2
    }
  }
  // S5: Observation cannot precede recorded timestamp (full-precision UTC comparison)
  match @core.parse_iso_instant(x.head_or("recorded", "")) {
    Some(rec_inst) =>
      if @core.compare_iso_instants(at_inst, rec_inst) < 0 {
        host_eprintln(
          "sim: observation timestamp '" +
          at +
          "' precedes attempt recorded timestamp '" +
          x.head_or("recorded", "") +
          "'",
        )
        return 2
      }
    None => ()
  }
  // S5: Verify prediction commit exists and attempt prediction was committed in HEAD
  // unless --backfilled or --allow-uncommitted is explicitly passed.
  let repo_root = @core.path_dirname(wiki_root)
  let mut used_uncommitted_bypass = false
  if !is_bf && !allow_uncommitted {
    let pred_commit = x.head_or("commit", "")
    if pred_commit.length() == 0 {
      host_eprintln(
        "sim: " +
        e.id() +
        " A" +
        n.to_string() +
        " has no prediction commit recorded (commit the prediction before observing, or pass --backfilled / --allow-uncommitted)",
      )
      return 3
    }
    match git_toplevel_opt(wiki_root) {
      Some(groot) => {
        let (crc, _, _) = run_git(groot, [
          "cat-file",
          "-e",
          pred_commit + "^{commit}",
        ])
        let git_rel = match
          git_rel_path(@core.path_join(sim_dir(wiki_root), e.filename), groot) {
          Some(r) => r
          None =>
            repo_rel(@core.path_join(sim_dir(wiki_root), e.filename), repo_root)
        }
        let (hrc, head_txt, _) = run_git(groot, ["show", "HEAD:" + git_rel])
        let pred_in_head = hrc == 0 &&
          @core.index_of(head_txt, "## A" + n.to_string() + " | ", 0) >= 0 &&
          @core.index_of(head_txt, "- predict:", 0) >= 0
        if crc != 0 || !pred_in_head {
          host_eprintln(
            "sim: " +
            e.id() +
            " A" +
            n.to_string() +
            " prediction is not committed in git HEAD (commit prediction first, or pass --backfilled / --allow-uncommitted)",
          )
          return 3
        }
      }
      None => ()
    }
  } else if allow_uncommitted {
    used_uncommitted_bypass = true
  }

  let all_vals : Array[String] = []
  for v in metric_values {
    all_vals.push(v)
  }
  if fixed_targets.length() > 0 {
    all_vals.push("fixed=" + @core.join_strings(fixed_targets, ","))
  }
  if missed_targets.length() > 0 {
    all_vals.push("missed=" + @core.join_strings(missed_targets, ","))
  }
  let (judged_verdict, shown) = match
    @core.judge_predictions(x.all("predict"), all_vals) {
    Ok(v) => v
    Err(msg) => {
      host_eprintln("sim: " + msg)
      return 2
    }
  }
  let verdict = match met_override {
    Some("yes") => "met"
    Some("no") => "missed"
    Some("unknown") => "unknown"
    Some(other) => {
      host_eprintln("sim: --met must be yes|no|unknown, got '" + other + "'")
      return 2
    }
    None => judged_verdict
  }
  let src = repo_rel(source, repo_root)
  let shown_s = if shown.length() > 0 {
    @core.join_strings(shown, " ")
  } else {
    "no-value"
  }
  let cols : Array[String] = [
    at,
    verdict,
    shown_s,
    @core.one_line(observed_text),
    "written_at=" + written_at,
  ]
  if is_bf {
    cols.push("backfilled=true")
  }
  if used_uncommitted_bypass {
    cols.push("uncommitted_prediction=true")
  }
  cols.push("src " + src)
  x.set("observed", @core.join_strings(cols, " | "))

  // S15: Store explicit fixed/missed/pass_rate fields when target-list predictions are present
  let pred_targets = x.predicted_targets()
  if pred_targets.length() > 0 {
    match @core.judge_target_predictions(pred_targets, all_vals) {
      Ok((_, outcome, _)) => {
        x.set("fixed", "[" + @core.join_strings(outcome.fixed, ", ") + "]")
        x.set("missed", "[" + @core.join_strings(outcome.missed, ", ") + "]")
        x.set(
          "pass_rate",
          outcome.passed.to_string() + "/" + outcome.total.to_string(),
        )
      }
      Err(_) => ()
    }
  }
  match save_sim_entry(wiki_root, e) {
    Err(msg) => {
      host_eprintln("sim: " + msg)
      1
    }
    Ok(_) => {
      println(
        e.id() +
        " A" +
        n.to_string() +
        " observed: " +
        verdict +
        " (" +
        @core.join_strings(shown, " ") +
        "); status now " +
        e.status(),
      )
      0
    }
  }
}

///|
fn run_collector_for_metric(
  metric : String,
  argv : Array[String],
  since : String,
  until : String,
  repo_root : String,
) -> (String, String) {
  // Prefer pure MoonBit in-process window-scoped collection when collector invokes wiki-tool for a builtin metric.
  if argv.length() > 0 && @core.index_of(argv[0], "wiki-tool", 0) >= 0 {
    let win = resolve_collect_window(repo_root, Some(since), Some(until))
    if win.insufficient_coverage {
      return ("nocover", win.coverage_reason)
    }
    match collect_builtin_metric_windowed(repo_root, metric, win) {
      Some(v) => return ("ok", v.to_string())
      None => ()
    }
  }
  let full : Array[String] = []
  for x in argv {
    if x.has_prefix("~") ||
      x.has_suffix(".py") ||
      x.has_suffix(".sh") ||
      x.has_suffix(".pl") ||
      @core.index_of(x, "/", 0) >= 0 {
      full.push(resolve_repo_path(x, repo_root))
    } else {
      full.push(x)
    }
  }
  full.push("--since")
  full.push(since)
  full.push("--until")
  full.push(until)
  let (rc, stdout, stderr) = run_capture(full, repo_root)
  let home = env_home()
  if rc == 3 {
    let reason = @core.tidy_text(stderr, home)
    return (
      "nodata",
      if reason.length() > 0 { @core.slice(reason, 0, 200) } else { "no data" },
    )
  }
  if rc == 5 {
    let reason = @core.tidy_text(stderr, home)
    return (
      "nocover",
      if reason.length() > 0 {
        @core.slice(reason, 0, 200)
      } else {
        "source does not cover the window"
      },
    )
  }
  let out_toks = @core.split_whitespace(stdout)
  if rc != 0 || out_toks.length() != 1 {
    let raw_err = if stderr.length() > 0 { stderr } else { stdout }
    return (
      "error",
      "exit " +
      rc.to_string() +
      ": " +
      @core.slice(@core.tidy_text(raw_err, home), 0, 200),
    )
  }
  match @core.parse_double_opt(out_toks[0]) {
    None =>
      ("error", "output '" + @core.slice(out_toks[0], 0, 40) + "' is not a number")
    Some(_) => ("ok", out_toks[0])
  }
}

///|
fn measure_attempt_collectors(
  x : @core.SimAttempt,
  reg : Map[String, @core.MetricSpec],
  start : @core.SimInstant,
  end : @core.SimInstant,
  repo_root : String,
) -> (String, Array[String], String, String) {
  if @core.compare_iso_instants(end, start) < 0 {
    return (
      "nocover",
      [],
      "window end '" +
      end.format_utc_canonical() +
      "' precedes start '" +
      start.format_utc_canonical() +
      "'",
      "",
    )
  }
  let since_utc = start.format_utc_canonical()
  let until_utc = end.format_utc_canonical()
  let preds = x.all("predict")
  let scalar_metrics : Array[String] = []
  for p in preds {
    match @core.parse_prediction_any(p) {
      Ok(Scalar(pr)) => scalar_metrics.push(pr.metric)
      Ok(Targets(_)) =>
        return (
          "nocollector",
          [],
          "target-list prediction requires explicit per-target `sim observe --fixed/--missed`",
          "",
        )
      Err(msg) => return ("error", [], msg, "")
    }
  }
  for metric in scalar_metrics {
    match reg.get(metric) {
      None => return ("nocollector", [], metric + ": not in sim/metrics.json", "")
      Some(spec) => {
        let prob = collector_problem_fs(spec, repo_root)
        match spec.collector {
          CollectorNull(reason) =>
            return ("nocollector", [], metric + ": " + reason, "")
          CollectorInvalid(msg) =>
            return ("nocollector", [], metric + ": " + msg, "")
          CollectorArgv(_) =>
            if prob.length() > 0 {
              return ("nocollector", [], metric + ": " + prob, "")
            }
        }
      }
    }
  }
  let vals : Array[String] = []
  let srcs : Array[String] = []
  let seen_src : Map[String, Bool] = Map([])
  for metric in scalar_metrics {
    match reg.get(metric) {
      Some(spec) =>
        match spec.collector {
          CollectorArgv(argv) => {
            let src_parts : Array[String] = []
            for v in argv {
              if v.has_prefix("~") || v.has_prefix("/") {
                src_parts.push(repo_rel(v, repo_root))
              } else {
                src_parts.push(v)
              }
            }
            let src_str = @core.join_strings(src_parts, " ")
            if !seen_src.contains(src_str) {
              seen_src[src_str] = true
              srcs.push(src_str)
            }
            let (kind, out) = run_collector_for_metric(
              metric,
              argv,
              since_utc,
              until_utc,
              repo_root,
            )
            if kind != "ok" {
              return (
                kind,
                [],
                metric + ": " + out,
                @core.join_strings(srcs, "; "),
              )
            }
            vals.push(metric + "=" + out)
          }
          _ => ()
        }
      None => ()
    }
  }
  ("ok", vals, "", @core.join_strings(srcs, "; "))
}

///|
fn run_sim_observe_due(
  wiki_root : String,
  now_override : String?,
  dry_run : Bool,
) -> Int {
  let now_inst = match current_instant_or(now_override) {
    Ok(v) => v
    Err(msg) => {
      host_eprintln("sim: " + msg)
      return 2
    }
  }
  let stamp = now_inst.format_utc_canonical()
  let repo_root = @core.path_dirname(wiki_root)
  let reg_path = @core.path_join(sim_dir(wiki_root), "metrics.json")
  let reg : Map[String, @core.MetricSpec] = match fs_read_string_opt(reg_path) {
    Some(txt) =>
      match @core.parse_metrics_registry_json(txt) {
        Ok(m) => m
        Err(msg) => {
          host_eprintln("sim: " + msg)
          return 2
        }
      }
    None => Map([])
  }
  let mut c_deployed = 0
  let mut c_due = 0
  let mut c_met = 0
  let mut c_missed = 0
  let mut c_unknown = 0
  let mut c_rechecked = 0
  let mut c_waiting = 0
  let mut c_nocollector = 0
  let mut c_nodata = 0
  let mut c_nocover = 0
  let mut c_error = 0
  let mut c_overdue = 0
  let mut c_abandoned = 0
  let mut any_saved = false
  let report : Array[String] = []

  for e in load_sim_entries(wiki_root) {
    let mut changed = false
    let mut latest_judged_n = -1
    for x in e.attempts {
      let fv = x.final_verdict()
      if fv == "met" || fv == "missed" {
        latest_judged_n = x.n
      }
    }
    for x in e.attempts {
      let tag = e.id() + " A" + x.n.to_string()
      let state = x.head_or("state", "deployed")
      if state == "proposed" {
        let due_raw_s = x.get("due")
        let due_inst_opt : @core.SimInstant? = if due_raw_s.length() > 0 {
          @core.parse_iso_instant(due_raw_s)
        } else {
          match @core.parse_iso_instant(x.head_or("recorded", "")) {
            Some(ri) => ri.add_seconds((@core.sim_due_days * 86400).to_int64())
            None => None
          }
        }
        match due_inst_opt {
          Some(due_inst) => {
            let due_disp = due_inst.to_minute_floor().format()
            let abandon_opt = due_inst.add_seconds(
              (@core.sim_abandon_days * 86400).to_int64(),
            )
            let owner_s = if x.get("owner").length() > 0 {
              x.get("owner")
            } else {
              "no owner"
            }
            let is_abandoned = match abandon_opt {
              Some(ab_inst) => @core.compare_iso_instants(now_inst, ab_inst) > 0
              None => false
            }
            if is_abandoned {
              c_abandoned = c_abandoned + 1
              x.head["state"] = "abandoned"
              x.set(
                "observed",
                stamp +
                " | abandoned | no-value | proposed and not deployed by due+" +
                @core.sim_abandon_days.to_string() +
                "d (due " +
                due_disp +
                ", owner " +
                owner_s +
                ") | src llm-wiki/tools/wiki-tool sim observe-due",
              )
              report.push(
                "  abandoned " + tag + " (due " + due_disp + ", owner " + owner_s + ")",
              )
              changed = true
            } else if @core.compare_iso_instants(now_inst, due_inst) > 0 {
              c_overdue = c_overdue + 1
              report.push(
                "  overdue proposed " +
                tag +
                " (due " +
                due_disp +
                ", owner " +
                owner_s +
                ")",
              )
            }
          }
          None => ()
        }
        continue
      }
      if state != "deployed" {
        continue
      }
      let ev_win = x.evaluate_windows()
      let win_sec = ev_win.window_sec
      let win_i32 = @core.clamp_window_sec_i32(win_sec)
      let is_recheck = !x.is_pending() &&
        x.n == latest_judged_n &&
        ev_win.final_verdict == "met"
      let start_inst : @core.SimInstant = if x.is_pending() {
        c_deployed = c_deployed + 1
        match @core.parse_iso_instant(x.start_ts()) {
          Some(inst) => inst
          None => {
            c_error = c_error + 1
            report.push("  error " + tag + ": bad start time '" + x.start_ts() + "'")
            continue
          }
        }
      } else if is_recheck {
        let base_str = if ev_win.last_counted_at.length() > 0 {
          ev_win.last_counted_at
        } else {
          x.last_window_end()
        }
        match @core.parse_iso_instant(base_str) {
          Some(inst) => inst
          None => {
            c_error = c_error + 1
            report.push(
              "  error " +
              tag +
              ": bad last counted timestamp '" +
              base_str +
              "'",
            )
            continue
          }
        }
      } else {
        continue
      }
      let end_inst = match start_inst.add_seconds(win_sec) {
        Some(ei) => ei
        None => {
          c_error = c_error + 1
          report.push(
            "  error " + tag + ": window deadline exceeds supported UTC range",
          )
          continue
        }
      }
      let elapsed_sec = now_inst.elapsed_seconds_since(start_inst)
      let elapsed_i32 = @core.clamp_elapsed_against_window(
        elapsed_sec,
        win_sec,
        win_i32,
      )
      if !@proofs.sim_window_elapsed(elapsed_i32, win_i32) {
        if x.is_pending() {
          c_waiting = c_waiting + 1
        }
        continue
      }
      c_due = c_due + 1
      let (kind0, vals0, detail, src0) = measure_attempt_collectors(
        x, reg, start_inst, end_inst, repo_root,
      )
      let span_start = start_inst.format_utc_canonical()
      let span_end = end_inst.format_utc_canonical()
      let span = "window " + span_start + ".." + span_end
      let grace_passed = match end_inst.add_seconds(win_sec) {
        Some(grace_end) => @core.compare_iso_instants(now_inst, grace_end) >= 0
        None => false
      }
      let (kind, vals, src) = if (
          kind0 == "nodata" || (kind0 == "nocover" && is_recheck)
        ) &&
        grace_passed {
        let nodata_vals : Array[String] = []
        for p in x.all("predict") {
          match @core.parse_prediction(p) {
            Ok(pr) => nodata_vals.push(pr.metric + "=nodata")
            Err(_) => ()
          }
        }
        (
          "ok",
          nodata_vals,
          src0 + " (no data for a full window after the window: " + detail + ")",
        )
      } else {
        (kind0, vals0, src0)
      }
      if kind != "ok" {
        match kind {
          "nocollector" => c_nocollector = c_nocollector + 1
          "nodata" => c_nodata = c_nodata + 1
          "nocover" => c_nocover = c_nocover + 1
          _ => c_error = c_error + 1
        }
        let suffix = if is_recheck { " recheck" } else { "" }
        report.push("  " + kind + " " + tag + suffix + ": " + detail)
        continue
      }
      let (verdict, shown) = match
        @core.judge_predictions(x.all("predict"), vals) {
        Ok(v) => v
        Err(msg) => {
          c_error = c_error + 1
          report.push("  error " + tag + ": " + msg)
          continue
        }
      }
      let shown_s = @core.join_strings(shown, " ")
      let logged_src = if !dry_run {
        let log_pairs : Array[(String, Int)] = []
        for mv in vals {
          let (mk, has_eq, mv_s) = @core.partition(mv, "=")
          if has_eq {
            match @core.parse_int_opt(mv_s) {
              Some(iv) => log_pairs.push((mk, iv))
              None => ()
            }
          }
        }
        let win_meta = resolve_collect_window(
          repo_root,
          Some(span_start),
          Some(span_end),
        )
        match
          append_observation_log(
            wiki_root, repo_root, stamp, win_meta, log_pairs, None,
          ) {
          Ok(rel_log) => rel_log
          Err(_) => src
        }
      } else {
        src
      }
      if x.is_pending() {
        match verdict {
          "met" => c_met = c_met + 1
          "missed" => c_missed = c_missed + 1
          _ => c_unknown = c_unknown + 1
        }
        x.set(
          "observed",
          @core.join_strings(
            [
              stamp,
              verdict,
              shown_s,
              "auto observe-due " + span,
              "written_at=" + stamp,
              "src " + logged_src,
            ],
            " | ",
          ),
        )
      } else {
        c_rechecked = c_rechecked + 1
        let prev_st = if ev_win.valid_streak < 0 {
          0
        } else if ev_win.valid_streak >= 999999 {
          999999
        } else {
          ev_win.valid_streak
        }
        let next_st = @proofs.sim_next_streak_windowed(
          prev_st,
          verdict == "met",
          elapsed_i32,
          win_i32,
        )
        x.insert_recheck(
          @core.join_strings(
            [
              stamp,
              verdict,
              shown_s,
              span,
              "streak=" + next_st.to_string(),
              "written_at=" + stamp,
              "src " + logged_src,
            ],
            " | ",
          ),
        )
      }
      changed = true
      let suffix = if is_recheck { " recheck" } else { "" }
      report.push(
        "  " + verdict + " " + tag + suffix + ": " + shown_s + " (" + span + ")",
      )
    }
    if changed && !dry_run {
      ignore(save_sim_entry(wiki_root, e))
      any_saved = true
    }
  }
  for ln in report {
    println(ln)
  }
  let dry_txt = if dry_run { " (dry run: nothing written)" } else { "" }
  println(
    "observe-due " +
    stamp +
    dry_txt +
    ": " +
    c_deployed.to_string() +
    " deployed pending, " +
    c_due.to_string() +
    " windows due, observed " +
    (c_met + c_missed + c_unknown).to_string() +
    " (met " +
    c_met.to_string() +
    ", missed " +
    c_missed.to_string() +
    ", unknown " +
    c_unknown.to_string() +
    "), rechecked " +
    c_rechecked.to_string() +
    ", waiting " +
    c_waiting.to_string() +
    ", no collector " +
    c_nocollector.to_string() +
    ", no data " +
    c_nodata.to_string() +
    ", no coverage " +
    c_nocover.to_string() +
    ", errors " +
    c_error.to_string() +
    ", proposed overdue " +
    c_overdue.to_string() +
    ", abandoned " +
    c_abandoned.to_string() +
    ", events off",
  )
  if !dry_run && (any_saved || c_abandoned > 0) {
    ignore(run_sim_index(wiki_root))
  }
  0
}

///|
/// Explicitly recheck a deployed, observed attempt using its registered pure-MoonBit collectors
/// while enforcing wall-clock timestamp validation (S4), append-only observation logging (S10),
/// and the proved observation-window rule (`elapsed_sec >= window_sec`).
fn run_sim_recheck(
  wiki_root : String,
  id : String,
  n_opt : Int?,
  at_raw : String?,
  dry_run : Bool,
  backfilled? : Bool = false,
  now_override? : String? = None,
) -> Int {
  // S4: Validate caller-supplied `--at` against wall-clock BEFORE running any collector or dry-run,
  // canonicalizing to full-precision UTC (never writing raw space-separated or unnormalized text).
  let (at_stamp, at_inst, written_at, is_bf) = match
    validate_caller_ts(at_raw, backfilled, now_override) {
    Ok(v) => v
    Err(msg) => {
      host_eprintln("sim: " + msg)
      return 2
    }
  }
  let e = match load_sim_entry_by_id(wiki_root, id) {
    Ok(v) => v
    Err(msg) => {
      host_eprintln("sim: " + msg)
      return 2
    }
  }
  let target_n = match n_opt {
    Some(n) => n
    None => {
      let mut latest = -1
      for a in e.attempts {
        if a.head_or("state", "deployed") == "deployed" && !a.is_pending() {
          latest = a.n
        }
      }
      if latest < 0 {
        host_eprintln("sim: " + e.id() + " has no observed deployed attempt to recheck")
        return 3
      }
      latest
    }
  }
  let x = match get_attempt_mut(e, target_n) {
    Ok(v) => v
    Err(msg) => {
      host_eprintln("sim: " + msg)
      return 2
    }
  }
  if x.is_pending() {
    host_eprintln(
      "sim: " +
      e.id() +
      " A" +
      target_n.to_string() +
      " has no initial observation yet (run `wiki-tool sim observe` first)",
    )
    return 3
  }
  match @core.parse_iso_instant(x.head_or("recorded", "")) {
    Some(rec_inst) =>
      if @core.compare_iso_instants(at_inst, rec_inst) < 0 {
        host_eprintln(
          "sim: recheck timestamp '" +
          at_stamp +
          "' precedes attempt recorded timestamp '" +
          x.head_or("recorded", "") +
          "'",
        )
        return 2
      }
    None => ()
  }
  let repo_root = @core.path_dirname(wiki_root)
  let reg_path = @core.path_join(sim_dir(wiki_root), "metrics.json")
  let reg : Map[String, @core.MetricSpec] = match fs_read_string_opt(reg_path) {
    Some(txt) =>
      match @core.parse_metrics_registry_json(txt) {
        Ok(m) => m
        Err(msg) => {
          host_eprintln("sim: " + msg)
          return 2
        }
      }
    None => Map([])
  }
  let accept_src = fn(obs : @core.SimObservation) -> Bool {
    sim_src_exists_fs(obs.src_raw, repo_root)
  }
  let ev_win = x.evaluate_windows_filtered(accept_src)
  let win_sec = ev_win.window_sec
  let win_i32 = @core.clamp_window_sec_i32(win_sec)
  let base_at = if ev_win.last_counted_at.length() > 0 {
    ev_win.last_counted_at
  } else {
    x.last_window_end()
  }
  let start_inst = match @core.parse_iso_instant(base_at) {
    Some(inst) => inst
    None => {
      host_eprintln(
        "sim recheck: cannot parse prior window boundary timestamp '" +
        base_at +
        "'",
      )
      return 2
    }
  }
  let start_utc = start_inst.format_utc_canonical()
  let (kind, vals, detail, src) = measure_attempt_collectors(
    x, reg, start_inst, at_inst, repo_root,
  )
  if kind != "ok" {
    host_eprintln("sim recheck: " + kind + ": " + detail)
    return 3
  }
  let (verdict, shown) = match @core.judge_predictions(x.all("predict"), vals) {
    Ok(v) => v
    Err(msg) => {
      host_eprintln("sim recheck: " + msg)
      return 2
    }
  }
  let prev_st = if ev_win.valid_streak < 0 {
    0
  } else if ev_win.valid_streak >= 999999 {
    999999
  } else {
    ev_win.valid_streak
  }
  let elapsed_i32 = if prev_st == 0 {
    win_i32
  } else {
    match @core.parse_iso_instant(ev_win.last_counted_at) {
      Some(last_inst) =>
        @core.clamp_elapsed_against_window(
          at_inst.elapsed_seconds_since(last_inst),
          win_sec,
          win_i32,
        )
      None => 0
    }
  }
  let next_st = @proofs.sim_next_streak_windowed(
    prev_st,
    verdict == "met",
    elapsed_i32,
    win_i32,
  )
  let in_same_window = verdict == "met" &&
    prev_st > 0 &&
    !@proofs.sim_window_elapsed(elapsed_i32, win_i32)
  let span = if in_same_window {
    "window " +
    start_utc +
    ".." +
    at_stamp +
    " (same-window <" +
    ev_win.window_label +
    ")"
  } else {
    "window " + start_utc + ".." + at_stamp
  }
  let shown_s = @core.join_strings(shown, " ")
  let logged_src = if !dry_run {
    let log_pairs : Array[(String, Int)] = []
    for mv in vals {
      let (mk, has_eq, mv_s) = @core.partition(mv, "=")
      if has_eq {
        match @core.parse_int_opt(mv_s) {
          Some(iv) => log_pairs.push((mk, iv))
          None => ()
        }
      }
    }
    let win_meta = resolve_collect_window(
      repo_root,
      Some(start_utc),
      Some(at_stamp),
    )
    match
      append_observation_log(
        wiki_root, repo_root, written_at, win_meta, log_pairs, None,
      ) {
      Ok(rel_log) => rel_log
      Err(_) => src
    }
  } else {
    src
  }
  let rc_cols : Array[String] = [
    at_stamp,
    verdict,
    shown_s,
    span,
    "streak=" + next_st.to_string(),
    "written_at=" + written_at,
  ]
  if is_bf {
    rc_cols.push("backfilled=true")
  }
  rc_cols.push("src " + logged_src)
  let recheck_line = @core.join_strings(rc_cols, " | ")
  x.insert_recheck(recheck_line)
  let new_status = e.status()
  let dry_txt = if dry_run { " (dry run)" } else { "" }
  let note_txt = if in_same_window {
    " [same-window <" +
    ev_win.window_label +
    ": streak unchanged; next eligible window >= +" +
    ev_win.window_label +
    (if ev_win.next_eligible_at.length() > 0 {
      " at " + ev_win.next_eligible_at
    } else {
      ""
    }) +
    "]"
  } else {
    ""
  }
  if !dry_run {
    match save_sim_entry(wiki_root, e) {
      Err(msg) => {
        host_eprintln("sim: " + msg)
        return 1
      }
      Ok(_) => ignore(run_sim_index(wiki_root))
    }
  }
  println(
    e.id() +
    " A" +
    target_n.to_string() +
    " recheck" +
    dry_txt +
    ": " +
    verdict +
    " (" +
    shown_s +
    "), streak=" +
    next_st.to_string() +
    ", status=" +
    new_status +
    note_txt,
  )
  0
}

///|
fn run_sim_merge(wiki_root : String, src_id : String, dst_id : String) -> Int {
  let src = match load_sim_entry_by_id(wiki_root, src_id) {
    Ok(v) => v
    Err(msg) => {
      host_eprintln("sim: " + msg)
      return 2
    }
  }
  let dst = match load_sim_entry_by_id(wiki_root, dst_id) {
    Ok(v) => v
    Err(msg) => {
      host_eprintln("sim: " + msg)
      return 2
    }
  }
  if src.id() == dst.id() {
    host_eprintln("sim: an entry cannot merge into itself")
    return 3
  }
  let mut max_n = 0
  for x in dst.attempts {
    if x.n > max_n {
      max_n = x.n
    }
  }
  for x in src.attempts {
    max_n = max_n + 1
    x.fields.push(("merged_from", src.id() + "/A" + x.n.to_string()))
    x.n = max_n
    dst.attempts.push(x)
  }
  let merged_aliases : Array[String] = []
  let seen_al : Map[String, Bool] = Map([])
  for al in dst.aliases() {
    if !seen_al.contains(al) {
      seen_al[al] = true
      merged_aliases.push(al)
    }
  }
  if !seen_al.contains(src.id()) {
    seen_al[src.id()] = true
    merged_aliases.push(src.id())
  }
  for al in src.aliases() {
    if !seen_al.contains(al) {
      seen_al[al] = true
      merged_aliases.push(al)
    }
  }
  dst.meta["aliases"] = @core.join_strings(merged_aliases, ", ")
  let src_rc = match src.meta.get("root_cause") {
    Some(v) => v
    None => ""
  }
  dst.notes.push(
    "Merged " +
    src.id() +
    " (" +
    host_now_utc() +
    "): its root cause was \"" +
    src_rc +
    "\".",
  )
  for ln in src.notes {
    if @core.trim(ln).length() > 0 {
      dst.notes.push(ln)
    }
  }
  match save_sim_entry(wiki_root, dst) {
    Err(msg) => {
      host_eprintln("sim: " + msg)
      return 1
    }
    Ok(_) => ()
  }
  fs_remove_file_opt(@core.path_join(sim_dir(wiki_root), src.filename))
  println(
    "merged " +
    src.id() +
    " into " +
    dst.id() +
    ": " +
    src.attempts.length().to_string() +
    " attempts kept, alias recorded",
  )
  0
}

///|
fn run_sim_audit(wiki_root : String, name : String, at_raw : String?) -> Int {
  ignore(host_mkdir_p(sim_dir(wiki_root)))
  let p = @core.path_join(sim_dir(wiki_root), "AUDITS.tsv")
  let existing = match fs_read_string_opt(p) {
    Some(t) => t
    None => "audit\tclosed_at\n"
  }
  for pair in @core.parse_audits_tsv(existing) {
    if pair.0 == name {
      host_eprintln("sim: audit " + name + " is already recorded")
      return 3
    }
  }
  let at = match at_raw {
    Some(s) =>
      match @core.norm_iso_instant(s) {
        Ok((ts, _)) => ts
        Err(msg) => {
          host_eprintln("sim: " + msg)
          return 2
        }
      }
    None => host_now_utc()
  }
  let prefix = if existing.has_suffix("\n") { existing } else { existing + "\n" }
  match fs_write_string(p, prefix + name + "\t" + at + "\n") {
    Err(msg) => {
      host_eprintln("sim: " + msg)
      1
    }
    Ok(_) => {
      println(
        "audit " +
        name +
        " closed at " +
        at +
        ": every older deployed attempt must now have an observation",
      )
      0
    }
  }
}
