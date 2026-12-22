///|
/// Advisory only. The cursor is per checkout and agent. No candidate, read
/// set or evidence is modified. Never copy source text into tool messages.
#borrow(path)
extern "C" fn watch_lock(path : Bytes) -> Int = "mbt_cli_watch_lock"

///|
extern "C" fn watch_unlock(fd : Int) -> Unit = "mbt_cli_watch_unlock"

///|
fn watch_defs(snap : Json) -> Map[String, Json] {
  let defs : Map[String, Json] = Map([])
  for d in jget_arr(snap, "definitions") {
    if !is_held_out_path(jget_str_or(d, "file", "")) {
      defs[jget_str_or(d, "logical_id", "")] = d
    }
  }
  defs
}

///|
fn watch_symbol(defs : Map[String, Json], symbol : String) -> Result[String, String] {
  if defs.contains(symbol) { return Ok(symbol) }
  let found : Array[String] = []
  for id, d in defs {
    if jget_str(d, "name") == Some(symbol) { found.push(id) }
  }
  if found.length() == 1 { Ok(found[0]) } else {
    Err("watch needs an unambiguous function name or exact logical ID")
  }
}

///|
fn watch_command(
  repo : String, agent : String, action : String,
  caller? : String = "", explicit? : String = "", revision? : String? = None,
) -> Result[Json, String] {
  if agent.is_empty() { return Err("set SELUNE_WATCH_AGENT or pass --name") }
  let file = path_join(repo, ".agentic/watch-" + sha256_str_hex(agent) + ".json")
  if action == "watch" {
    ignore(ensure_agentic_dir(repo))
  } else if !is_file_follow(file) {
    return Ok(jobj([("watching", jbool(false)), ("warnings", jarr([]))]))
  }
  let fd = watch_lock(cstr(file + ".lock"))
  if fd < 0 { return Err("watch state busy or unavailable") }
  defer watch_unlock(fd)
  if action == "watch-off" {
    if !unlink_path(file) { return Err("cannot remove watch") }
    return Ok(jobj([("watching", jbool(false))]))
  }
  if action == "watch" {
    let base = match git_run_ok(repo, ["rev-parse", "--verify", "--end-of-options",
      strip_watch_rev(revision.unwrap_or("HEAD")) + "^{commit}"]) {
      Ok(v) => v.trim().to_owned()
      Err(_) => return Err("unknown watch base")
    }
    let rev = Some("rev:" + base)
    let snap = match load_or_publish_snapshot(repo, revision=rev) {
      Ok(s) => s
      Err(e) => return Err(e)
    }
    let defs = watch_defs(snap)
    let root = match watch_symbol(defs, caller) {
      Ok(id) => id
      Err(e) => return Err(e)
    }
    let graph = match cmd_graph_query_mode(repo, rev, root, 1, "deps", read_only=true) {
      Ok(g) => g
      Err(e) => return Err(e)
    }
    let ids : Array[String] = []
    for d in jget_arr(graph, "definitions") {
      let id = jget_str_or(d, "logical_id", "")
      if id != root && defs.contains(id) { ids.push(id) }
    }
    let named : Array[String] = []
    for sym in split_char(explicit, ',') {
      if !sym.is_empty() {
        match watch_symbol(defs, sym) {
          Ok(id) => { named.push(id); ids.push(id) }
          Err(e) => return Err(e)
        }
      }
    }
    let state = jobj([("caller", jstr(root)), ("base", jstr(base)),
      ("cursor", jstr(base)), ("dependencies", jstr_arr(dedup_sorted(ids))),
      ("explicit", jstr_arr(dedup_sorted(named)))])
    return match write_json_atomic(file, state) {
      Ok(_) => Ok(state)
      Err(e) => Err(e)
    }
  }
  let state = match read_json_file(file) {
    Ok(Object(m)) => m
    _ => return Err("invalid watch state")
  }
  let config = Json::object(state)
  let cursor = jget_str_or(config, "cursor", "")
  let head = strip_watch_rev(get_head_revision(repo))
  if !watch_oid(cursor) || !watch_oid(head) { return Err("invalid watch cursor") }
  let warnings : Array[Json] = []
  if cursor != head && action != "watch-dismiss" {
    let list = match git_run_ok(repo, ["rev-list", "--first-parent", "--reverse",
      "--parents", cursor + ".." + head, "--"]) {
      Ok(lines) => split_lines(lines)
      Err(_) => return Err("cannot read watch history")
    }
    let mut prev = cursor
    let mut before = match watch_snapshot(repo, cursor) {
      Ok(d) => d
      Err(e) => return Err(e)
    }
    for line in list {
      if line.is_empty() { continue }
      let parts = split_char(line, ' ')
      if parts.length() < 2 || parts[1] != prev || !watch_oid(parts[0]) {
        return Err("watch history diverged, select a new base")
      }
      let after = match watch_snapshot(repo, parts[0]) {
        Ok(d) => d
        Err(e) => return Err(e)
      }
      for id in jget_str_arr(config, "dependencies") {
        let changes : Array[String] = []
        match (before.get(id), after.get(id)) {
          (Some(a), Some(b)) => {
            if jget_str(a, "name") != jget_str(b, "name") { changes.push("renamed") }
            if jget_str(a, "interface_digest") != jget_str(b, "interface_digest") { changes.push("interface") }
            if jget_str(a, "body_digest") != jget_str(b, "body_digest") { changes.push("body") }
          }
          (Some(_), None) => changes.push("removed")
          (None, Some(_)) => changes.push("added")
          _ => ()
        }
        if !changes.is_empty() {
          let named = jget_str_arr(config, "explicit").contains(id)
          let current = after.get(id).map(fn(d) { jget_str_or(d, "name", "") }).unwrap_or("")
          let (safe_name, _) = sanitize_untrusted_text(current, "dependency")
          let (safe_id, _) = sanitize_untrusted_text(id, "dependency")
          warnings.push(jobj([("commit", jstr(parts[0])), ("dependency", jstr(safe_id)),
            ("name", jstr(safe_name)), ("change", jstr(changes[0])), ("changes", jstr_arr(changes)),
            ("reason", jstr(if named { "explicit" } else { "inferred_direct_call" }))]))
        }
      }
      prev = parts[0]
      before = after
    }
    if prev != head { return Err("incomplete watch history, select a new base") }
  }
  if head != cursor {
    state["cursor"] = jstr(head)
    match write_json_atomic(file, Json::object(state)) {
      Err(e) => return Err(e)
      Ok(_) => ()
    }
  }
  Ok(jobj([("watching", jbool(true)), ("warnings", jarr(warnings)), ("cursor", jstr(head))]))
}

///|
fn strip_watch_rev(s : String) -> String {
  if s.has_prefix("rev:") { substr(s, 4, s.length()) } else { s }
}

///|
fn watch_oid(s : String) -> Bool {
  if s.length() != 40 && s.length() != 64 { return false }
  for i = 0; i < s.length(); i = i + 1 {
    if !is_hex_lower(s[i].to_int()) { return false }
  }
  true
}

///|
fn watch_snapshot(repo : String, oid : String) -> Result[Map[String, Json], String] {
  match load_or_publish_snapshot_mode(repo, revision=Some("rev:" + oid), read_only=true) {
    Ok(snap) => Ok(watch_defs(snap))
    Err(_) => Err("unindexed watch revision " + oid + ", publish its facts and retry")
  }
}
