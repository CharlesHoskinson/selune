///|
/// Pure MoonBit Draft 2020-12 structural JSON Schema validators for MARS 1.0:
/// - `mars-graph.v1.schema.json` (`urn:mars:graph:v1`)
/// - `mars-diagnostic.v1.schema.json` (`urn:mars:diagnostic:v1`)
/// - `mars-gate-sidecar.v1.schema.json` (`urn:mars:gate-sidecar:v1` / review sidecar)
///
/// Zero external schema-engine or scripting runtime dependency; compiles identically
/// across `native`, `wasm`, and `js`.

///|
fn sc_is_digit(c : Int32) -> Bool {
  c >= 48 && c <= 57
}

///|
fn sc_is_alpha(c : Int32) -> Bool {
  (c >= 65 && c <= 90) || (c >= 97 && c <= 122)
}

///|
fn sc_is_lower_hex(c : Int32) -> Bool {
  (c >= 48 && c <= 57) || (c >= 97 && c <= 102)
}

///|
fn sc_is_ws(c : Int32) -> Bool {
  c == 32 || c == 9 || c == 10 || c == 13 || c == 11 || c == 12
}

///|
fn sc_has_non_ws(s : String) -> Bool {
  for i in 0..<s.length() {
    if !sc_is_ws(s.code_unit_at(i).to_int()) {
      return true
    }
  }
  false
}

///|
/// `$defs/id`: `^[A-Za-z][A-Za-z0-9_.-]*$`
fn sc_is_id(s : String) -> Bool {
  if s.is_empty() {
    return false
  }
  if !sc_is_alpha(s.code_unit_at(0).to_int()) {
    return false
  }
  for i in 1..<s.length() {
    let c = s.code_unit_at(i).to_int()
    if !(sc_is_alpha(c) || sc_is_digit(c) || c == 95 || c == 46 || c == 45) {
      return false
    }
  }
  true
}

///|
/// `^[A-Za-z_][A-Za-z_0-9]*$`
fn sc_is_ident_seg(s : String) -> Bool {
  if s.is_empty() {
    return false
  }
  let c0 = s.code_unit_at(0).to_int()
  if !(sc_is_alpha(c0) || c0 == 95) {
    return false
  }
  for i in 1..<s.length() {
    let c = s.code_unit_at(i).to_int()
    if !(sc_is_alpha(c) || sc_is_digit(c) || c == 95) {
      return false
    }
  }
  true
}

///|
/// `$defs/declaration`: `^[A-Za-z_][A-Za-z_0-9]*(?:::[A-Za-z_][A-Za-z_0-9]*)*$`
fn sc_is_declaration(s : String) -> Bool {
  if s.is_empty() {
    return false
  }
  let n = s.length()
  let mut start = 0
  let mut i = 0
  while i < n {
    if s.code_unit_at(i).to_int() == 58 {
      if i + 1 >= n || s.code_unit_at(i + 1).to_int() != 58 {
        return false
      }
      let seg = s.unsafe_substring(start~, end=i)
      if !sc_is_ident_seg(seg) {
        return false
      }
      i = i + 2
      start = i
    } else {
      i = i + 1
    }
  }
  let last = s.unsafe_substring(start~, end=n)
  sc_is_ident_seg(last)
}

///|
/// `$defs/hash`: `^[0-9a-f]{64}$`
fn sc_is_hex64(s : String) -> Bool {
  if s.length() != 64 {
    return false
  }
  for i in 0..<64 {
    if !sc_is_lower_hex(s.code_unit_at(i).to_int()) {
      return false
    }
  }
  true
}

///|
/// `$defs/digest`: `^sha256-ears-utf8-v1:[0-9a-f]{64}$` (length 84)
fn sc_is_digest(s : String) -> Bool {
  let prefix = "sha256-ears-utf8-v1:"
  if s.length() != 84 || !s.has_prefix(prefix) {
    return false
  }
  sc_is_hex64(s.unsafe_substring(start=20, end=84))
}

///|
/// `$defs/uuid`: `^[0-9a-f]{8}-[0-9a-f]{4}-4[0-9a-f]{3}-[89ab][0-9a-f]{3}-[0-9a-f]{12}$`
fn sc_is_uuid_v4(s : String) -> Bool {
  if s.length() != 36 {
    return false
  }
  for i in 0..<36 {
    let c = s.code_unit_at(i).to_int()
    if i == 8 || i == 13 || i == 18 || i == 23 {
      if c != 45 {
        return false
      }
    } else if i == 14 {
      if c != 52 { // '4'
        return false
      }
    } else if i == 19 {
      if c != 56 && c != 57 && c != 97 && c != 98 { // '8','9','a','b'
        return false
      }
    } else if !sc_is_lower_hex(c) {
      return false
    }
  }
  true
}

///|
fn sc_is_nat_no_leading_zero(s : String) -> Bool {
  if s.is_empty() {
    return false
  }
  if s == "0" {
    return true
  }
  let c0 = s.code_unit_at(0).to_int()
  if c0 < 49 || c0 > 57 {
    return false
  }
  for i in 1..<s.length() {
    if !sc_is_digit(s.code_unit_at(i).to_int()) {
      return false
    }
  }
  true
}

///|
fn sc_is_semver_ident_char(c : Int32) -> Bool {
  sc_is_alpha(c) || sc_is_digit(c) || c == 45
}

///|
fn sc_find_char(s : String, target : Int32) -> Int32 {
  for i in 0..<s.length() {
    if s.code_unit_at(i).to_int() == target {
      return i
    }
  }
  -1
}

///|
/// Exact SemVer 2.0.0 pattern from `mars-graph.v1.schema.json`.
fn sc_is_semver(s : String) -> Bool {
  let plus_idx = sc_find_char(s, 43) // '+'
  let before_build = if plus_idx >= 0 {
    let build = s.unsafe_substring(start=plus_idx + 1, end=s.length())
    if build.is_empty() || sc_find_char(build, 43) >= 0 {
      return false
    }
    for part in build.split(".") {
      let ps = part.to_owned()
      if ps.is_empty() {
        return false
      }
      for i in 0..<ps.length() {
        if !sc_is_semver_ident_char(ps.code_unit_at(i).to_int()) {
          return false
        }
      }
    }
    s.unsafe_substring(start=0, end=plus_idx)
  } else {
    s
  }
  let dash_idx = sc_find_char(before_build, 45) // '-'
  let core = if dash_idx >= 0 {
    let pre = before_build.unsafe_substring(
      start=dash_idx + 1,
      end=before_build.length(),
    )
    if pre.is_empty() {
      return false
    }
    for part in pre.split(".") {
      let ps = part.to_owned()
      if ps.is_empty() {
        return false
      }
      let mut all_digits = true
      for i in 0..<ps.length() {
        let c = ps.code_unit_at(i).to_int()
        if !sc_is_semver_ident_char(c) {
          return false
        }
        if !sc_is_digit(c) {
          all_digits = false
        }
      }
      if all_digits && !sc_is_nat_no_leading_zero(ps) {
        return false
      }
    }
    before_build.unsafe_substring(start=0, end=dash_idx)
  } else {
    before_build
  }
  let parts : Array[String] = []
  for p in core.split(".") {
    parts.push(p.to_owned())
  }
  parts.length() == 3 &&
  sc_is_nat_no_leading_zero(parts[0]) &&
  sc_is_nat_no_leading_zero(parts[1]) &&
  sc_is_nat_no_leading_zero(parts[2])
}

///|
fn sc_as_int64(v : Json) -> Int64? {
  match v {
    Number(n, ..) =>
      if n >= -9007199254740991.0 && n <= 9007199254740991.0 {
        let iv = n.to_int64()
        if iv.to_double() == n {
          Some(iv)
        } else {
          None
        }
      } else {
        None
      }
    _ => None
  }
}

///|
fn sc_in_list(s : String, xs : Array[String]) -> Bool {
  for x in xs {
    if x == s {
      return true
    }
  }
  false
}

///|
fn sc_check_keys(
  m : Map[String, Json],
  required : Array[String],
  allowed : Array[String],
  path : String,
  errs : Array[String],
) -> Unit {
  for k in required {
    if !m.contains(k) {
      errs.push(path + ": missing required property '" + k + "'")
    }
  }
  for k, _ in m {
    if !sc_in_list(k, allowed) {
      errs.push(path + ": unexpected additional property '" + k + "'")
    }
  }
}

///|
fn sc_check_id_prop(
  m : Map[String, Json],
  key : String,
  path : String,
  errs : Array[String],
) -> Unit {
  match m.get(key) {
    Some(String(s)) =>
      if !sc_is_id(s) {
        errs.push(path + "." + key + ": invalid MARS id '" + s + "'")
      }
    Some(_) => errs.push(path + "." + key + ": expected string")
    None => ()
  }
}

///|
fn sc_check_hash_prop(
  m : Map[String, Json],
  key : String,
  path : String,
  errs : Array[String],
) -> Unit {
  match m.get(key) {
    Some(String(s)) =>
      if !sc_is_hex64(s) {
        errs.push(path + "." + key + ": expected 64 lowercase hex chars")
      }
    Some(_) => errs.push(path + "." + key + ": expected string")
    None => ()
  }
}

///|
fn sc_check_nonempty_str_prop(
  m : Map[String, Json],
  key : String,
  path : String,
  errs : Array[String],
) -> Unit {
  match m.get(key) {
    Some(String(s)) =>
      if s.is_empty() {
        errs.push(path + "." + key + ": must be non-empty string")
      }
    Some(_) => errs.push(path + "." + key + ": expected string")
    None => ()
  }
}

///|
fn sc_check_uid_digest_oneof(
  m : Map[String, Json],
  path : String,
  errs : Array[String],
) -> Unit {
  let branch_uuid = match (m.get("uid"), m.get("digest")) {
    (Some(String(u)), Some(String(d))) => sc_is_uuid_v4(u) && sc_is_digest(d)
    _ => false
  }
  let branch_id_null = match (m.get("uid"), m.get("digest")) {
    (Some(String(u)), Some(Null)) => sc_is_id(u)
    _ => false
  }
  if !(branch_uuid != branch_id_null) {
    errs.push(
      path +
      ": (uid, digest) must match exactly one of (UUIDv4, ears-digest) or (id, null)",
    )
  }
}

///|
/// Validate a parsed JSON value against `mars-graph.v1.schema.json`.
/// Returns an empty array on conformance, or human-readable violation messages.
pub fn validate_graph_json(val : Json) -> Array[String] {
  let errs : Array[String] = []
  let root = match val {
    Object(m) => m
    _ => {
      errs.push("$: expected JSON object")
      return errs
    }
  }
  let top_keys = [
    "schema_version", "module", "version", "rows", "imports", "edges", "rulings",
    "sources",
  ]
  sc_check_keys(root, top_keys, top_keys, "$", errs)
  match root.get("schema_version") {
    Some(v) =>
      if sc_as_int64(v) != Some(1L) {
        errs.push("$.schema_version: must equal integer 1")
      }
    None => ()
  }
  sc_check_id_prop(root, "module", "$", errs)
  match root.get("version") {
    Some(String(v)) =>
      if !sc_is_semver(v) {
        errs.push("$.version: invalid SemVer 2.0.0 '" + v + "'")
      }
    Some(_) => errs.push("$.version: expected string")
    None => ()
  }

  // rows
  let row_keys = [
    "id", "local_id", "module_sha256", "kind", "title", "the_form", "hash", "priority",
    "scope", "status", "fields", "uses", "covers",
  ]
  let kind_enum = [
    "requirement", "statement", "assumption", "trust", "policy", "evidence", "quint",
    "constants",
  ]
  let prio_enum = ["MUST", "SHOULD", "MAY"]
  let scope_enum = ["model", "implementation"]
  let status_enum = [
    "open", "owed", "blocked", "stale-source", "not-audited", "model-proved",
    "implementation-proved", "evidence", "assumed", "refuted", "recorded",
    "proved", "failed",
  ]
  match root.get("rows") {
    Some(Array(rows)) =>
      for i = 0; i < rows.length(); i = i + 1 {
        let p = "$.rows[" + i.to_string() + "]"
        match rows[i] {
          Object(r) => {
            sc_check_keys(r, row_keys, row_keys, p, errs)
            sc_check_id_prop(r, "id", p, errs)
            sc_check_id_prop(r, "local_id", p, errs)
            sc_check_hash_prop(r, "module_sha256", p, errs)
            sc_check_hash_prop(r, "hash", p, errs)
            match r.get("kind") {
              Some(String(k)) =>
                if !sc_in_list(k, kind_enum) {
                  errs.push(p + ".kind: invalid enum '" + k + "'")
                }
              Some(_) => errs.push(p + ".kind: expected string")
              None => ()
            }
            match r.get("title") {
              Some(String(_)) => ()
              Some(_) => errs.push(p + ".title: expected string")
              None => ()
            }
            match r.get("the_form") {
              Some(Null) => ()
              Some(String(tf)) =>
                if tf != "prose" && tf != "term" {
                  errs.push(p + ".the_form: expected 'prose', 'term', or null")
                }
              Some(_) => errs.push(p + ".the_form: expected string or null")
              None => ()
            }
            match r.get("priority") {
              Some(String(pr)) =>
                if !sc_in_list(pr, prio_enum) {
                  errs.push(p + ".priority: invalid enum '" + pr + "'")
                }
              Some(_) => errs.push(p + ".priority: expected string")
              None => ()
            }
            match r.get("scope") {
              Some(String(sc)) =>
                if !sc_in_list(sc, scope_enum) {
                  errs.push(p + ".scope: invalid enum '" + sc + "'")
                }
              Some(_) => errs.push(p + ".scope: expected string")
              None => ()
            }
            match r.get("status") {
              Some(String(st)) =>
                if !sc_in_list(st, status_enum) {
                  errs.push(p + ".status: invalid enum '" + st + "'")
                }
              Some(_) => errs.push(p + ".status: expected string")
              None => ()
            }
            match r.get("fields") {
              Some(Object(fm)) =>
                for fk, fv in fm {
                  let fp = p + ".fields." + fk
                  match fv {
                    Array(entries) =>
                      if entries.is_empty() {
                        errs.push(fp + ": field entry array must be non-empty")
                      } else {
                        for ei = 0; ei < entries.length(); ei = ei + 1 {
                          match entries[ei] {
                            Array(toks) =>
                              for ti = 0; ti < toks.length(); ti = ti + 1 {
                                match toks[ti] {
                                  String(_) => ()
                                  _ =>
                                    errs.push(
                                      fp +
                                      "[" +
                                      ei.to_string() +
                                      "][" +
                                      ti.to_string() +
                                      "]: expected string token",
                                    )
                                }
                              }
                            _ =>
                              errs.push(
                                fp +
                                "[" +
                                ei.to_string() +
                                "]: expected array of strings",
                              )
                          }
                        }
                      }
                    _ => errs.push(fp + ": expected non-empty array")
                  }
                }
              Some(_) => errs.push(p + ".fields: expected object")
              None => ()
            }
            match r.get("uses") {
              Some(Array(us)) =>
                for ui = 0; ui < us.length(); ui = ui + 1 {
                  match us[ui] {
                    String(u) =>
                      if !sc_is_id(u) {
                        errs.push(
                          p +
                          ".uses[" +
                          ui.to_string() +
                          "]: invalid id '" +
                          u +
                          "'",
                        )
                      }
                    _ =>
                      errs.push(
                        p + ".uses[" + ui.to_string() + "]: expected string",
                      )
                  }
                }
              Some(_) => errs.push(p + ".uses: expected array")
              None => ()
            }
            match r.get("covers") {
              Some(Array(cs)) =>
                for ci = 0; ci < cs.length(); ci = ci + 1 {
                  let cp = p + ".covers[" + ci.to_string() + "]"
                  match cs[ci] {
                    Object(cm) => {
                      let ck = ["uid", "digest"]
                      sc_check_keys(cm, ck, ck, cp, errs)
                      sc_check_uid_digest_oneof(cm, cp, errs)
                    }
                    _ => errs.push(cp + ": expected object")
                  }
                }
              Some(_) => errs.push(p + ".covers: expected array")
              None => ()
            }
          }
          _ => errs.push(p + ": expected object")
        }
      }
    Some(_) => errs.push("$.rows: expected array")
    None => ()
  }

  // imports
  let imp_keys = ["alias", "module", "path", "sha256"]
  match root.get("imports") {
    Some(Array(imps)) =>
      for i = 0; i < imps.length(); i = i + 1 {
        let p = "$.imports[" + i.to_string() + "]"
        match imps[i] {
          Object(im) => {
            sc_check_keys(im, imp_keys, imp_keys, p, errs)
            sc_check_id_prop(im, "alias", p, errs)
            sc_check_id_prop(im, "module", p, errs)
            sc_check_nonempty_str_prop(im, "path", p, errs)
            sc_check_hash_prop(im, "sha256", p, errs)
          }
          _ => errs.push(p + ": expected object")
        }
      }
    Some(_) => errs.push("$.imports: expected array")
    None => ()
  }

  // edges
  let edge_keys = ["from", "kind", "to"]
  match root.get("edges") {
    Some(Array(edges)) =>
      for i = 0; i < edges.length(); i = i + 1 {
        let p = "$.edges[" + i.to_string() + "]"
        match edges[i] {
          Object(em) => {
            sc_check_keys(em, edge_keys, edge_keys, p, errs)
            sc_check_id_prop(em, "from", p, errs)
            sc_check_id_prop(em, "kind", p, errs)
            sc_check_id_prop(em, "to", p, errs)
          }
          _ => errs.push(p + ": expected object")
        }
      }
    Some(_) => errs.push("$.edges: expected array")
    None => ()
  }

  // rulings
  let rul_keys = ["id", "path", "sha256"]
  match root.get("rulings") {
    Some(Array(ruls)) =>
      for i = 0; i < ruls.length(); i = i + 1 {
        let p = "$.rulings[" + i.to_string() + "]"
        match ruls[i] {
          Object(rm) => {
            sc_check_keys(rm, rul_keys, rul_keys, p, errs)
            sc_check_id_prop(rm, "id", p, errs)
            sc_check_nonempty_str_prop(rm, "path", p, errs)
            sc_check_hash_prop(rm, "sha256", p, errs)
          }
          _ => errs.push(p + ": expected object")
        }
      }
    Some(_) => errs.push("$.rulings: expected array")
    None => ()
  }

  // sources
  let src_keys = ["module", "path", "label", "uid", "digest"]
  match root.get("sources") {
    Some(Array(srcs)) =>
      for i = 0; i < srcs.length(); i = i + 1 {
        let p = "$.sources[" + i.to_string() + "]"
        match srcs[i] {
          Object(sm) => {
            sc_check_keys(sm, src_keys, src_keys, p, errs)
            match sm.get("module") {
              Some(String(ms)) =>
                if ms != "" && !sc_is_id(ms) {
                  errs.push(p + ".module: expected empty string or valid id")
                }
              Some(_) => errs.push(p + ".module: expected string")
              None => ()
            }
            sc_check_nonempty_str_prop(sm, "path", p, errs)
            sc_check_id_prop(sm, "label", p, errs)
            sc_check_uid_digest_oneof(sm, p, errs)
          }
          _ => errs.push(p + ": expected object")
        }
      }
    Some(_) => errs.push("$.sources: expected array")
    None => ()
  }

  errs
}

///|
/// Parse and validate a JSON string against `mars-graph.v1.schema.json`.
pub fn validate_graph_schema(json_text : String) -> Array[String] {
  let parsed = @json.parse(json_text) catch {
    _ => return ["$: invalid JSON syntax"]
  }
  validate_graph_json(parsed)
}

///|
fn sc_validate_exploration(
  val : Json,
  path : String,
  errs : Array[String],
) -> Unit {
  let m = match val {
    Object(x) => x
    _ => {
      errs.push(path + ": expected object")
      return
    }
  }
  let keys = ["mode", "bounds", "witness", "constraints", "ir_hash", "matrix"]
  sc_check_keys(m, keys, keys, path, errs)
  let mode = match m.get("mode") {
    Some(String(s)) =>
      if s == "bounded" || s == "exhaustive" || s == "simulation" {
        s
      } else {
        errs.push(path + ".mode: invalid enum '" + s + "'")
        ""
      }
    Some(_) => {
      errs.push(path + ".mode: expected string")
      ""
    }
    None => ""
  }
  match m.get("bounds") {
    Some(Object(bm)) => {
      for bk, bv in bm {
        let bp = path + ".bounds." + bk
        if bk == "max-steps" || bk == "seed" {
          match sc_as_int64(bv) {
            Some(iv) if iv >= 0L => ()
            _ => errs.push(bp + ": expected integer >= 0")
          }
        } else if bk == "max-samples" {
          match sc_as_int64(bv) {
            Some(iv) if iv >= 1L => ()
            _ => errs.push(bp + ": expected integer >= 1")
          }
        } else if sc_is_ident_seg(bk) {
          match sc_as_int64(bv) {
            Some(iv) if iv >= 0L => ()
            _ => errs.push(bp + ": expected integer >= 0")
          }
        } else {
          errs.push(bp + ": unexpected bounds key '" + bk + "'")
        }
      }
      let has_steps = bm.contains("max-steps")
      let has_samples = bm.contains("max-samples")
      let has_seed = bm.contains("seed")
      if mode == "bounded" {
        if !has_steps || has_seed || has_samples {
          errs.push(
            path +
            ".bounds: mode 'bounded' requires 'max-steps' and forbids 'max-samples'/'seed'",
          )
        }
      } else if mode == "exhaustive" {
        if has_steps || has_samples || has_seed {
          errs.push(
            path +
            ".bounds: mode 'exhaustive' forbids 'max-steps'/'max-samples'/'seed'",
          )
        }
      } else if mode == "simulation" {
        if !has_steps || !has_samples || !has_seed {
          errs.push(
            path +
            ".bounds: mode 'simulation' requires 'max-steps', 'max-samples', and 'seed'",
          )
        }
      }
    }
    Some(_) => errs.push(path + ".bounds: expected object")
    None => ()
  }
  match m.get("witness") {
    Some(Null) => ()
    Some(String(w)) =>
      if !sc_is_declaration(w) {
        errs.push(path + ".witness: invalid declaration '" + w + "'")
      }
    Some(_) => errs.push(path + ".witness: expected declaration string or null")
    None => ()
  }
  match m.get("constraints") {
    Some(Array(cs)) =>
      for i = 0; i < cs.length(); i = i + 1 {
        match cs[i] {
          String(c) =>
            if !sc_is_declaration(c) {
              errs.push(
                path +
                ".constraints[" +
                i.to_string() +
                "]: invalid declaration '" +
                c +
                "'",
              )
            }
          _ =>
            errs.push(
              path + ".constraints[" + i.to_string() + "]: expected string",
            )
        }
      }
    Some(_) => errs.push(path + ".constraints: expected array")
    None => ()
  }
  sc_check_hash_prop(m, "ir_hash", path, errs)
  let cell_keys = ["mutant", "invariant", "outcome"]
  match m.get("matrix") {
    Some(Array(mat)) =>
      if mat.is_empty() {
        errs.push(path + ".matrix: must contain at least 1 item")
      } else {
        for i = 0; i < mat.length(); i = i + 1 {
          let cp = path + ".matrix[" + i.to_string() + "]"
          match mat[i] {
            Object(cm) => {
              sc_check_keys(cm, cell_keys, cell_keys, cp, errs)
              match cm.get("mutant") {
                Some(Null) | Some(String(_)) => ()
                Some(_) => errs.push(cp + ".mutant: expected string or null")
                None => ()
              }
              match cm.get("invariant") {
                Some(String(inv)) =>
                  if !sc_is_declaration(inv) {
                    errs.push(
                      cp + ".invariant: invalid declaration '" + inv + "'",
                    )
                  }
                Some(_) => errs.push(cp + ".invariant: expected string")
                None => ()
              }
              match cm.get("outcome") {
                Some(String(o)) =>
                  if o != "holds" && o != "violated" {
                    errs.push(cp + ".outcome: invalid enum '" + o + "'")
                  }
                Some(_) => errs.push(cp + ".outcome: expected string")
                None => ()
              }
            }
            _ => errs.push(cp + ": expected object")
          }
        }
      }
    Some(_) => errs.push(path + ".matrix: expected array")
    None => ()
  }
}

///|
/// Validate a parsed JSON value against `mars-diagnostic.v1.schema.json`.
pub fn validate_diagnostic_json(val : Json) -> Array[String] {
  let errs : Array[String] = []
  let root = match val {
    Object(m) => m
    _ => {
      errs.push("$: expected JSON object")
      return errs
    }
  }
  let req_keys = ["ok", "diagnostics"]
  let allowed_keys = [
    "ok", "diagnostics", "exercise", "replays", "diffo", "differential",
  ]
  sc_check_keys(root, req_keys, allowed_keys, "$", errs)
  for field in ["diffo", "differential"] {
    if root.get(field) is Some(v) {
      guard v is Object(entries) && !entries.is_empty() else {
        errs.push(field + ": expected evidence keyed by row")
        continue
      }
      for id, row in entries {
        guard row is Object(r) else {
          errs.push(field + "." + id + ": expected object")
          continue
        }
        if field == "diffo" {
          if r.get("scope") != Some(Json::string("derived")) ||
            !(r.get("status") is Some(String(s)) &&
            ["passed", "unknown", "counterexample"].contains(s)) {
            errs.push(id + ": invalid derived campaign")
          }
        } else if r.get("scope") != Some(Json::string("empirical")) ||
          !(r.get("traces") is Some(Array(xs)) && !xs.is_empty()) {
          errs.push(id + ": invalid empirical comparison")
        }
      }
    }
  }
  if root.contains("differential") && !root.contains("exercise") {
    errs.push("$.differential requires exercise")
  }
  if root.contains("replays") && !root.contains("exercise") {
    errs.push("$.replays: dependentRequired 'exercise' is missing")
  }
  let ok_val : Bool? = match root.get("ok") {
    Some(True) => Some(true)
    Some(False) => Some(false)
    Some(_) => {
      errs.push("$.ok: expected boolean")
      None
    }
    None => None
  }
  let diag_req = [
    "file", "line", "col", "code", "block", "severity", "message", "hint",
  ]
  let diag_allowed = [
    "file", "line", "col", "code", "block", "row_hash", "severity", "message", "hint",
  ]
  let sev_enum = ["error", "warning", "info"]
  let mut has_error = false
  match root.get("diagnostics") {
    Some(Array(ds)) =>
      for i = 0; i < ds.length(); i = i + 1 {
        let p = "$.diagnostics[" + i.to_string() + "]"
        match ds[i] {
          Object(dm) => {
            sc_check_keys(dm, diag_req, diag_allowed, p, errs)
            sc_check_nonempty_str_prop(dm, "file", p, errs)
            match dm.get("line") {
              Some(v) =>
                match sc_as_int64(v) {
                  Some(iv) if iv >= 1L => ()
                  _ => errs.push(p + ".line: expected integer >= 1")
                }
              None => ()
            }
            match dm.get("col") {
              Some(v) =>
                match sc_as_int64(v) {
                  Some(iv) if iv >= 1L => ()
                  _ => errs.push(p + ".col: expected integer >= 1")
                }
              None => ()
            }
            sc_check_nonempty_str_prop(dm, "code", p, errs)
            match dm.get("block") {
              Some(Null) => ()
              Some(String(b)) =>
                if b.is_empty() {
                  errs.push(p + ".block: must be null or non-empty string")
                }
              Some(_) => errs.push(p + ".block: expected string or null")
              None => ()
            }
            if dm.contains("row_hash") {
              sc_check_hash_prop(dm, "row_hash", p, errs)
            }
            match dm.get("severity") {
              Some(String(s)) => {
                if !sc_in_list(s, sev_enum) {
                  errs.push(p + ".severity: invalid enum '" + s + "'")
                }
                if s == "error" {
                  has_error = true
                }
              }
              Some(_) => errs.push(p + ".severity: expected string")
              None => ()
            }
            sc_check_nonempty_str_prop(dm, "message", p, errs)
            sc_check_nonempty_str_prop(dm, "hint", p, errs)
          }
          _ => errs.push(p + ": expected object")
        }
      }
    Some(_) => errs.push("$.diagnostics: expected array")
    None => ()
  }
  match ok_val {
    Some(true) =>
      if has_error {
        errs.push("$.ok: true is forbidden when diagnostics contain an error")
      }
    Some(false) =>
      if !has_error {
        errs.push(
          "$.ok: false requires at least one diagnostic with severity 'error'",
        )
      }
    None => ()
  }
  match root.get("exercise") {
    Some(Object(em)) =>
      for ek, ev in em {
        if !sc_is_id(ek) {
          errs.push("$.exercise: invalid property name '" + ek + "'")
        }
        sc_validate_exploration(ev, "$.exercise." + ek, errs)
      }
    Some(_) => errs.push("$.exercise: expected object")
    None => ()
  }
  let rep_keys = ["states", "sha256"]
  match root.get("replays") {
    Some(Object(rm)) =>
      if rm.is_empty() {
        errs.push("$.replays: must contain at least 1 property")
      } else {
        for rk, rv in rm {
          if !sc_is_id(rk) {
            errs.push("$.replays: invalid property name '" + rk + "'")
          }
          let rp = "$.replays." + rk
          match rv {
            Array(items) =>
              if items.is_empty() {
                errs.push(rp + ": must contain at least 1 replay")
              } else {
                for ri = 0; ri < items.length(); ri = ri + 1 {
                  let ip = rp + "[" + ri.to_string() + "]"
                  match items[ri] {
                    Object(im) => {
                      sc_check_keys(im, rep_keys, rep_keys, ip, errs)
                      match im.get("states") {
                        Some(v) =>
                          match sc_as_int64(v) {
                            Some(iv) if iv >= 1L => ()
                            _ =>
                              errs.push(ip + ".states: expected integer >= 1")
                          }
                        None => ()
                      }
                      sc_check_hash_prop(im, "sha256", ip, errs)
                    }
                    _ => errs.push(ip + ": expected object")
                  }
                }
              }
            _ => errs.push(rp + ": expected array")
          }
        }
      }
    Some(_) => errs.push("$.replays: expected object")
    None => ()
  }
  errs
}

///|
/// Parse and validate a JSON string against `mars-diagnostic.v1.schema.json`.
pub fn validate_diagnostic_schema(json_text : String) -> Array[String] {
  let parsed = @json.parse(json_text) catch {
    _ => return ["$: invalid JSON syntax"]
  }
  validate_diagnostic_json(parsed)
}

///|
/// Validate a parsed JSON value against `mars-gate-sidecar.v1.schema.json`
/// (MARS 1.0 review of one resolved row).
pub fn validate_gate_sidecar_json(val : Json) -> Array[String] {
  let errs : Array[String] = []
  let root = match val {
    Object(m) => m
    _ => {
      errs.push("$: expected JSON object")
      return errs
    }
  }
  let keys = [
    "schema_version", "module", "row", "row_hash", "module_sha256", "seat", "family",
    "verdict",
  ]
  sc_check_keys(root, keys, keys, "$", errs)
  match root.get("schema_version") {
    Some(v) =>
      if sc_as_int64(v) != Some(1L) {
        errs.push("$.schema_version: must equal integer 1")
      }
    None => ()
  }
  sc_check_id_prop(root, "module", "$", errs)
  sc_check_id_prop(root, "row", "$", errs)
  sc_check_hash_prop(root, "row_hash", "$", errs)
  sc_check_hash_prop(root, "module_sha256", "$", errs)
  match root.get("seat") {
    Some(String(s)) =>
      if !sc_has_non_ws(s) {
        errs.push("$.seat: must contain non-whitespace character")
      }
    Some(_) => errs.push("$.seat: expected string")
    None => ()
  }
  match root.get("family") {
    Some(String(s)) =>
      if !sc_has_non_ws(s) {
        errs.push("$.family: must contain non-whitespace character")
      }
    Some(_) => errs.push("$.family: expected string")
    None => ()
  }
  match root.get("verdict") {
    Some(String(v)) =>
      if v != "PASS" && v != "FAIL" && v != "ABSTAIN" {
        errs.push("$.verdict: expected 'PASS', 'FAIL', or 'ABSTAIN'")
      }
    Some(_) => errs.push("$.verdict: expected string")
    None => ()
  }
  errs
}

///|
/// Parse and validate a JSON string against `mars-gate-sidecar.v1.schema.json`.
pub fn validate_gate_sidecar_schema(json_text : String) -> Array[String] {
  let parsed = @json.parse(json_text) catch {
    _ => return ["$: invalid JSON syntax"]
  }
  validate_gate_sidecar_json(parsed)
}

///|
/// Alias for `validate_gate_sidecar_json` (MARS 1.0 review sidecar schema).
pub fn validate_review_json(val : Json) -> Array[String] {
  validate_gate_sidecar_json(val)
}

///|
/// Alias for `validate_gate_sidecar_schema` (MARS 1.0 review sidecar schema).
pub fn validate_review_schema(json_text : String) -> Array[String] {
  validate_gate_sidecar_schema(json_text)
}
