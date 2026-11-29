///|
/// Native SIM command implementations (`sim lint`, `sim collect`, `sim show`,
/// `sim list`, `sim status`, `sim index`, `sim new`, `sim attempt`, `sim deploy`,
/// `sim observe`, `sim observe-due`, `sim merge`, `sim audit`).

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
fn current_dt_or(override_iso : String?) -> @core.SimDateTime {
  match override_iso {
    Some(s) =>
      match @core.parse_iso_dt(s) {
        Some(dt) => dt
        None =>
          match @core.parse_iso_dt(host_now_local()) {
            Some(dt) => dt
            None => { year: 1970, month: 1, day: 1, hour: 0, minute: 0 }
          }
      }
    None =>
      match @core.parse_iso_dt(host_now_local()) {
        Some(dt) => dt
        None => { year: 1970, month: 1, day: 1, hour: 0, minute: 0 }
      }
  }
}

///|
fn compute_sim_lint(
  wiki_root : String,
  max_days : Int,
  today_override : String?,
) -> @core.SimLintReport {
  let fails : Array[String] = []
  let warns : Array[String] = []
  let d = sim_dir(wiki_root)
  if !fs_is_dir(d) {
    return { entries_count: 0, failures: fails, warnings: warns }
  }
  let repo_root = @core.path_dirname(wiki_root)
  let es = load_sim_entries(wiki_root)
  let today = current_dt_or(today_override)
  let closed = load_sim_audits(wiki_root)

  let seen_causes : Map[String, String] = Map([])
  let ids : Map[String, Bool] = Map([])
  for e in es {
    ids[e.id()] = true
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
    Some(reg_text) =>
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
    if e.nlines > @core.sim_max_lines {
      fails.push(
        rel +
        ": " +
        e.nlines.to_string() +
        " lines (max " +
        @core.sim_max_lines.to_string() +
        "): shorten the notes or split the root cause",
      )
    }
    let full_path = @core.path_join(d, e.filename)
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
      }
      None => ()
    }

    let mut nums_ok = true
    let num_strs : Array[String] = []
    for idx = 0; idx < e.attempts.length(); idx = idx + 1 {
      let n = e.attempts[idx].n
      num_strs.push(n.to_string())
      if n != idx + 1 {
        nums_ok = false
      }
    }
    if !nums_ok {
      fails.push(
        rel +
        ": attempt numbers [" +
        @core.join_strings(num_strs, ", ") +
        "] are not 1.." +
        e.attempts.length().to_string(),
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
      for p in preds {
        match @core.parse_prediction(p) {
          Err(_) =>
            fails.push(
              tag + ": prediction '" + p + "' is not 'metric op value'",
            )
          Ok(pr) =>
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
        match @core.parse_window_minutes(win) {
          Err(msg) => fails.push(tag + ": " + msg)
          Ok(_) => ()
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
        match x.proposed_due() {
          None => fails.push(tag + ": bad due time '" + x.get("due") + "'")
          Some(due) =>
            if today.to_epoch_minutes() > due.to_epoch_minutes() {
              let owner_s = if x.get("owner").length() > 0 {
                x.get("owner")
              } else {
                "none"
              }
              let expire = due.add_minutes(
                (@core.sim_abandon_days * 1440).to_int64(),
              )
              warns.push(
                tag +
                ": proposed, due " +
                due.format() +
                " passed (owner " +
                owner_s +
                "): deploy it, or observe-due closes it as abandoned after " +
                expire.format(),
              )
            }
        }
      }
      if state == "deployed" {
        let ev = x.get("evidence")
        if ev.length() == 0 {
          if x.is_new_format() {
            fails.push(
              tag + ": deployed with no evidence (`wiki-tool sim deploy --evidence`)",
            )
          } else {
            legacy_no_ev.push(e.id() + "/A" + x.n.to_string())
          }
        } else {
          let (st, msg) = verify_evidence_fs(ev, repo_root)
          if st == "missing" {
            fails.push(tag + ": evidence not found: " + msg)
          } else if st == "changed" {
            warns.push(tag + ": " + msg)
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
        if aname != x.head_or("audit", "") && @core.lex_compare(at, since) > 0 {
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

  { entries_count: es.length(), failures: fails, warnings: warns }
}

///|
fn run_sim_lint(wiki_root : String, max_days : Int, as_json : Bool) -> Int {
  let rep = compute_sim_lint(wiki_root, max_days, None)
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
  as_json : Bool,
) -> Int {
  let repo_root = @core.path_dirname(wiki_root)
  match metric_opt {
    Some(name) =>
      match collect_builtin_metric(repo_root, name) {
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
          if as_json {
            let obj : Map[String, Json] = Map([])
            obj["metric"] = Json::string(name)
            obj["value"] = Json::number(v.to_double())
            println(Json::object(obj).stringify(indent=2))
          } else {
            println(v.to_string())
          }
          0
        }
      }
    None => {
      let results = collect_all_builtin_metrics(repo_root)
      if as_json {
        let m : Map[String, Json] = Map([])
        for pair in results {
          m[pair.0] = Json::number(pair.1.to_double())
        }
        let root : Map[String, Json] = Map([])
        root["repo"] = Json::string(repo_rel(repo_root, repo_root))
        root["metrics"] = Json::object(m)
        println(Json::object(root).stringify(indent=2))
      } else {
        for pair in results {
          println(pair.0 + "=" + pair.1.to_string())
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
    am["edit"] = Json::string(a.get("edit"))
    am["why"] = Json::string(a.get("why"))
    am["predict"] = @core.json_str_array(a.all("predict"))
    am["observed"] = Json::string(a.observed())
    am["verdict"] = Json::string(a.final_verdict())
    am["streak"] = Json::number(a.streak().to_double())
    am["evidence"] = Json::string(a.get("evidence"))
    att_json.push(Json::object(am))
  }
  let obj : Map[String, Json] = Map([])
  obj["id"] = Json::string(e.id())
  obj["status"] = Json::string(e.status())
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
  obj["aliases"] = @core.json_str_array(e.aliases())
  obj["attempts_count"] = Json::number(e.attempts.length().to_double())
  obj["pending_count"] = Json::number(pend.to_double())
  obj["notes"] = @core.json_str_array(e.notes)
  obj["attempts"] = Json::array(att_json)
  Json::object(obj)
}

///|
fn run_sim_show(wiki_root : String, id_opt : String?, as_json : Bool) -> Int {
  match id_opt {
    None => {
      let idx_p = @core.path_join(wiki_root, "SIM.md")
      match fs_read_string_opt(idx_p) {
        Some(text) => {
          if as_json {
            let es = load_sim_entries(wiki_root)
            let arr : Array[Json] = []
            for e in es {
              arr.push(sim_entry_to_json(e))
            }
            println(Json::array(arr).stringify(indent=2))
          } else {
            println(@core.trim_end_newlines(text))
          }
          0
        }
        None => {
          host_eprintln("SIM.md not found in " + wiki_root)
          2
        }
      }
    }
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
  }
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
          " before its window was judged | src wiki-tool",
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
) -> Int {
  if !@core.is_valid_sim_id(id) {
    host_eprintln(
      "sim: id '" + id + "' must match ^[a-z0-9][a-z0-9-]{1,60}$",
    )
    return 2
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
    None => @core.slice(host_now_local(), 0, 10)
  }
  let meta : Map[String, String] = Map([])
  meta["id"] = id
  meta["root_cause"] = cause
  meta["opened"] = opened_date
  meta["aliases"] = ""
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
  for p in predicts {
    match @core.parse_prediction(p) {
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
  let mut max_n = 0
  for a in e.attempts {
    if a.n > max_n {
      max_n = a.n
    }
  }
  let next_n = max_n + 1
  let recorded = match recorded_raw {
    Some(r) =>
      match @core.norm_ts(r) {
        Ok(ts) => ts
        Err(msg) => {
          host_eprintln("sim: " + msg)
          return 2
        }
      }
    None => host_now_local()
  }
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
        match @core.norm_ts(d) {
          Ok(ts) => ts
          Err(msg) => {
            host_eprintln("sim: " + msg)
            return 2
          }
        }
      None =>
        match @core.parse_iso_dt(recorded) {
          Some(dt) =>
            dt.add_minutes((@core.sim_due_days * 1440).to_int64()).format()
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
          "sim: a deployed attempt needs --evidence (commit:SHA[@REPO] | unit:NAME | path:PATH | ledger:ID); record a planned edit with --proposed --owner WHO",
        )
        return 2
      }
    }
    let repo_root = @core.path_dirname(wiki_root)
    let ev = match canonical_evidence_fs(ev_in, repo_root) {
      Ok(v) => v
      Err(msg) => {
        host_eprintln("sim: " + msg)
        return 3
      }
    }
    extra.push(("evidence", ev))
    match supersede_attempts(e, supersedes, next_n, recorded) {
      Err(msg) => {
        host_eprintln("sim: " + msg)
        return 3
      }
      Ok(_) => ()
    }
  }
  let head : Map[String, String] = Map([])
  for k, v in prov {
    head[k] = v
  }
  let state_s = if proposed { "proposed" } else { "deployed" }
  head["state"] = state_s
  head["recorded"] = recorded
  let flags : Array[String] = if backfilled { ["backfilled"] } else { [] }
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
  e.attempts.push({ n: next_n, head, flags, fields })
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
  if x.head_or("state", "deployed") != "proposed" {
    host_eprintln(
      "sim: " + e.id() + " A" + n.to_string() + " is already " + x.head_or("state", ""),
    )
    return 3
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
  let repo_root = @core.path_dirname(wiki_root)
  let ev = match canonical_evidence_fs(evidence_raw, repo_root) {
    Ok(v) => v
    Err(msg) => {
      host_eprintln("sim: " + msg)
      return 3
    }
  }
  let at = match at_raw {
    Some(s) =>
      match @core.norm_ts(s) {
        Ok(ts) => ts
        Err(msg) => {
          host_eprintln("sim: " + msg)
          return 2
        }
      }
    None => host_now_local()
  }
  match supersede_attempts(e, supersedes, n, at) {
    Err(msg) => {
      host_eprintln("sim: " + msg)
      return 3
    }
    Ok(_) => ()
  }
  x.head["state"] = "deployed"
  x.head["deployed_at"] = at
  let win = match window_opt {
    Some(w) => w
    None => if x.get("window").length() > 0 { x.get("window") } else { @core.sim_default_window }
  }
  x.set("window", win)
  x.set("evidence", ev)
  match save_sim_entry(wiki_root, e) {
    Err(msg) => {
      host_eprintln("sim: " + msg)
      1
    }
    Ok(_) => {
      println(e.id() + " A" + n.to_string() + " deployed at " + at + " (evidence " + ev + ")")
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
      " already has an observation (pass --force to replace it)",
    )
    return 3
  }
  let (judged_verdict, shown) = match
    @core.judge_predictions(x.all("predict"), metric_values) {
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
  let at = match at_raw {
    Some(s) =>
      match @core.norm_ts(s) {
        Ok(ts) => ts
        Err(msg) => {
          host_eprintln("sim: " + msg)
          return 2
        }
      }
    None => host_now_local()
  }
  let repo_root = @core.path_dirname(wiki_root)
  let src = repo_rel(source, repo_root)
  let shown_s = if shown.length() > 0 {
    @core.join_strings(shown, " ")
  } else {
    "no-value"
  }
  x.set(
    "observed",
    @core.join_strings(
      [at, verdict, shown_s, @core.one_line(observed_text), "src " + src],
      " | ",
    ),
  )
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
  // Prefer pure MoonBit in-process collection when collector invokes wiki-tool for a builtin metric.
  if argv.length() > 0 &&
    (
      @core.index_of(argv[0], "wiki-tool", 0) >= 0 ||
      @core.index_of(argv[0], "selune_metrics", 0) >= 0
    ) {
    match collect_builtin_metric(repo_root, metric) {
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
  start : @core.SimDateTime,
  end : @core.SimDateTime,
  repo_root : String,
) -> (String, Array[String], String, String) {
  let preds = x.all("predict")
  for p in preds {
    let metric = match @core.parse_prediction(p) {
      Ok(pr) => pr.metric
      Err(msg) => return ("error", [], msg, "")
    }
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
  for p in preds {
    let metric = match @core.parse_prediction(p) {
      Ok(pr) => pr.metric
      Err(_) => ""
    }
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
              start.format(),
              end.format(),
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
  let now = current_dt_or(now_override)
  let stamp = now.format()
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
        match x.proposed_due() {
          Some(due) => {
            let abandon_at = due.add_minutes(
              (@core.sim_abandon_days * 1440).to_int64(),
            )
            let owner_s = if x.get("owner").length() > 0 {
              x.get("owner")
            } else {
              "no owner"
            }
            if now.to_epoch_minutes() > abandon_at.to_epoch_minutes() {
              c_abandoned = c_abandoned + 1
              x.head["state"] = "abandoned"
              x.set(
                "observed",
                stamp +
                " | abandoned | no-value | proposed and not deployed by due+" +
                @core.sim_abandon_days.to_string() +
                "d (due " +
                due.format() +
                ", owner " +
                owner_s +
                ") | src wiki-tool sim observe-due",
              )
              report.push(
                "  abandoned " + tag + " (due " + due.format() + ", owner " + owner_s + ")",
              )
              changed = true
            } else if now.to_epoch_minutes() > due.to_epoch_minutes() {
              c_overdue = c_overdue + 1
              report.push(
                "  overdue proposed " +
                tag +
                " (due " +
                due.format() +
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
      let is_recheck = !x.is_pending() &&
        x.n == latest_judged_n &&
        x.final_verdict() == "met"
      let start_dt = if x.is_pending() {
        c_deployed = c_deployed + 1
        match @core.parse_iso_dt(x.start_ts()) {
          Some(dt) => dt
          None => {
            c_error = c_error + 1
            report.push("  error " + tag + ": bad start time '" + x.start_ts() + "'")
            continue
          }
        }
      } else if is_recheck {
        match @core.parse_iso_dt(x.last_window_end()) {
          Some(dt) => dt
          None => continue
        }
      } else {
        continue
      }
      let win_mins = match
        @core.parse_window_minutes(
          if x.get("window").length() > 0 {
            x.get("window")
          } else {
            @core.sim_default_window
          },
        ) {
        Ok(m) => m
        Err(_) => 1440L
      }
      let end_dt = start_dt.add_minutes(win_mins)
      if end_dt.to_epoch_minutes() > now.to_epoch_minutes() {
        if x.is_pending() {
          c_waiting = c_waiting + 1
        }
        continue
      }
      c_due = c_due + 1
      let (kind0, vals0, detail, src0) = measure_attempt_collectors(
        x, reg, start_dt, end_dt, repo_root,
      )
      let span = "window " + start_dt.format() + ".." + end_dt.format()
      let (kind, vals, src) = if (
          kind0 == "nodata" || (kind0 == "nocover" && is_recheck)
        ) &&
        now.to_epoch_minutes() >=
        end_dt.add_minutes(win_mins).to_epoch_minutes() {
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
      if x.is_pending() {
        match verdict {
          "met" => c_met = c_met + 1
          "missed" => c_missed = c_missed + 1
          _ => c_unknown = c_unknown + 1
        }
        x.set(
          "observed",
          @core.join_strings(
            [stamp, verdict, shown_s, "auto observe-due " + span, "src " + src],
            " | ",
          ),
        )
      } else {
        c_rechecked = c_rechecked + 1
        let prev_st = if x.streak() < 0 { 0 } else { x.streak() }
        let next_st = @proofs.sim_next_streak(prev_st, verdict == "met")
        x.set(
          "recheck",
          @core.join_strings(
            [
              stamp,
              verdict,
              shown_s,
              span,
              "streak=" + next_st.to_string(),
              "src " + src,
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
    host_now_local() +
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
      match @core.norm_ts(s) {
        Ok(ts) => ts
        Err(msg) => {
          host_eprintln("sim: " + msg)
          return 2
        }
      }
    None => host_now_local()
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
