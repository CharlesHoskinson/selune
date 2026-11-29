///|
/// Pure MoonBit tool inputSchema catalog (wired 1:1 from `@mcp.tool_catalog()`)
/// and strict recursive JSON Schema validator (P1-09, Gap 72).

///|
fn schema_str(min_len? : Int? = None) -> Json {
  let entries : Array[(String, Json)] = [("type", j_str("string"))]
  match min_len {
    Some(n) => entries.push(("minLength", j_int(n)))
    None => ()
  }
  j_obj(entries)
}

///|
fn schema_str_enum(vals : Array[String]) -> Json {
  let arr : Array[Json] = []
  for v in vals {
    arr.push(j_str(v))
  }
  j_obj([("type", j_str("string")), ("enum", j_arr(arr))])
}

///|
fn schema_int(min? : Int? = None, max? : Int? = None) -> Json {
  let entries : Array[(String, Json)] = [("type", j_str("integer"))]
  match min {
    Some(n) => entries.push(("minimum", j_int(n)))
    None => ()
  }
  match max {
    Some(n) => entries.push(("maximum", j_int(n)))
    None => ()
  }
  j_obj(entries)
}

///|
fn schema_bool() -> Json {
  j_obj([("type", j_str("boolean"))])
}

///|
fn schema_arr(items : Json, min_items? : Int? = None) -> Json {
  let entries : Array[(String, Json)] = [
    ("type", j_str("array")),
    ("items", items),
  ]
  match min_items {
    Some(n) => entries.push(("minItems", j_int(n)))
    None => ()
  }
  j_obj(entries)
}

///|
fn schema_obj(
  props : Array[(String, Json)],
  required? : Array[String] = [],
  additional_properties? : Bool = false,
) -> Json {
  let entries : Array[(String, Json)] = [
    ("type", j_str("object")),
    ("additionalProperties", j_bool(additional_properties)),
    ("properties", j_obj(props)),
  ]
  if required.length() > 0 {
    let req : Array[Json] = []
    for r in required {
      req.push(j_str(r))
    }
    entries.push(("required", j_arr(req)))
  }
  j_obj(entries)
}

///|
fn edit_plan_schema() -> Json {
  let op_schema = schema_obj(
    [
      (
        "op",
        schema_str_enum([
          "Rename",
          "ReplaceBody",
          "ChangeSignature",
          "ReplaceFileRegion",
          "ExtractFunction",
          "AddDependency",
          "RemoveDependency",
        ]),
      ),
      ("symbol", schema_str(min_len=Some(1))),
      ("handle", schema_str(min_len=Some(1))),
      ("old_name", schema_str(min_len=Some(1))),
      ("new_name", schema_str(min_len=Some(1))),
      ("to", schema_str(min_len=Some(1))),
      ("new_body", schema_str()),
      ("body", schema_str()),
      ("expr_patch", schema_str()),
      ("new_signature", schema_str(min_len=Some(1))),
      ("signature_patch", schema_str(min_len=Some(1))),
      ("file", schema_str(min_len=Some(1))),
      ("file_id", schema_str(min_len=Some(1))),
      ("replacement", schema_str()),
      ("old_text", schema_str()),
      ("expr", schema_str()),
      ("anchor_start", schema_str()),
      ("anchor_end", schema_str()),
      ("create_if_missing", schema_bool()),
      ("call_replacement", schema_str()),
      ("new_fn_code", schema_str()),
      ("package_file", schema_str(min_len=Some(1))),
      ("dependency", schema_str(min_len=Some(1))),
      ("alias", schema_str(min_len=Some(1))),
    ],
    required=["op"],
  )
  let read_set_item = schema_obj([
    ("logical", schema_str(min_len=Some(1))),
    ("seen", schema_str(min_len=Some(1))),
    ("logical_id", schema_str(min_len=Some(1))),
    ("seen_digest", schema_str(min_len=Some(1))),
    ("seen_version", schema_int(min=Some(0))),
  ])
  schema_obj(
    [
      ("base", schema_str(min_len=Some(1))),
      ("operations", schema_arr(op_schema, min_items=Some(1))),
      ("read_set", schema_arr(read_set_item)),
    ],
    required=["operations"],
  )
}

///|
fn input_schema_for_tool(tool_name : String) -> Json? {
  let s1 = schema_str(min_len=Some(1))
  match tool_name {
    "agentic_commit" =>
      Some(
        schema_obj(
          [
            ("repo", s1),
            ("candidate", s1),
            ("evidence", schema_arr(s1)),
          ],
          required=["candidate"],
        ),
      )
    "agentic_context_build" =>
      Some(
        schema_obj(
          [
            ("repo", s1),
            ("task", s1),
            ("revision", s1),
            ("target", s1),
            ("max_depth", schema_int(min=Some(0), max=Some(64))),
            ("max_entities", schema_int(min=Some(1), max=Some(10000))),
            ("token_budget", schema_int(min=Some(1), max=Some(1000000))),
            ("include_knowledge", schema_bool()),
            ("knowledge_dir", s1),
            ("knowledge_stale", schema_bool()),
          ],
          required=["task"],
        ),
      )
    "agentic_context_expand" =>
      Some(
        schema_obj(
          [
            ("repo", s1),
            ("pack", s1),
            ("handles", schema_arr(s1, min_items=Some(1))),
          ],
          required=["pack", "handles"],
        ),
      )
    "agentic_dependents" | "agentic_deps" | "agentic_impact" =>
      Some(
        schema_obj(
          [
            ("repo", s1),
            ("revision", s1),
            ("def", s1),
            ("depth", schema_int(min=Some(0), max=Some(64))),
          ],
          required=["def"],
        ),
      )
    "agentic_evidence" =>
      Some(schema_obj([("repo", s1), ("subject", s1)], required=["subject"]))
    "agentic_export_ogs" =>
      Some(schema_obj([("repo", s1), ("revision", s1), ("out", s1)]))
    "agentic_export_scip" =>
      Some(
        schema_obj([
          ("repo", s1),
          ("revision", s1),
          ("out", s1),
          ("out_pb", s1),
        ]),
      )
    "agentic_find" =>
      Some(
        schema_obj([
          ("repo", s1),
          ("revision", s1),
          ("name", s1),
          ("type", s1),
          ("package", s1),
          ("kind", s1),
        ]),
      )
    "agentic_lock" | "agentic_metrics" => Some(schema_obj([("repo", s1)]))
    "agentic_propose" =>
      Some(
        schema_obj([
          ("repo", s1),
          ("base", s1),
          ("plan_path", s1),
          ("plan", edit_plan_schema()),
        ]),
      )
    "agentic_publish" =>
      Some(
        schema_obj([
          ("repo", s1),
          ("revision", s1),
          ("knowledge_dir", s1),
          ("knowledge_stale", schema_bool()),
        ]),
      )
    "agentic_revert" =>
      Some(schema_obj([("repo", s1), ("revision", s1)], required=["revision"]))
    "agentic_status" =>
      Some(schema_obj([("repo", s1), ("handle", s1)], required=["handle"]))
    "agentic_validate" =>
      Some(
        schema_obj(
          [
            ("repo", s1),
            ("candidate", s1),
            ("timeout_s", schema_int(min=Some(1), max=Some(3600))),
            ("inject_timeout", schema_bool()),
            ("no_cache", schema_bool()),
          ],
          required=["candidate"],
        ),
      )
    "agentic_wiki_index" | "agentic_wiki_lint" =>
      Some(schema_obj([("repo", s1), ("wiki_dir", s1)]))
    "agentic_wiki_query" =>
      Some(
        schema_obj(
          [
            ("repo", s1),
            ("query", s1),
            ("section", s1),
            ("max_hits", schema_int(min=Some(1), max=Some(100))),
            ("max_tokens", schema_int(min=Some(1), max=Some(100000))),
            ("wiki_dir", s1),
          ],
          required=["query"],
        ),
      )
    "agentic_wiki_sim_show" =>
      Some(schema_obj([("repo", s1), ("id", s1), ("wiki_dir", s1)]))
    _ => None
  }
}

///|
/// Build the deterministic lexicographically sorted `tools/list` JSON array
/// directly from `@mcp.tool_catalog()` (`libs/mcp/mcp.mbt`).
fn build_tools_list_json() -> Json {
  let specs = @mcp.tool_catalog()
  let arr : Array[Json] = []
  for spec in specs {
    let schema = match input_schema_for_tool(spec.name) {
      Some(s) => s
      None => schema_obj([])
    }
    arr.push(
      j_obj([
        ("name", j_str(spec.name)),
        ("description", j_str(spec.description)),
        ("inputSchema", schema),
      ]),
    )
  }
  j_arr(arr)
}

///|
fn task_get_schema() -> Json {
  let s1 = schema_str(min_len=Some(1))
  schema_obj([
    ("taskId", s1),
    ("handle", s1),
    ("repo", s1),
    ("_meta", j_obj([("type", j_str("object"))])),
  ])
}

///|
fn task_update_schema() -> Json {
  let s1 = schema_str(min_len=Some(1))
  let cancel_enum = schema_str_enum(["cancel"])
  let state_enum = schema_str_enum(["cancelled"])
  schema_obj([
    ("taskId", s1),
    ("handle", s1),
    ("action", cancel_enum),
    ("status", cancel_enum),
    ("state", state_enum),
    ("reason", s1),
    ("repo", s1),
    ("_meta", j_obj([("type", j_str("object"))])),
  ])
}

///|
/// Strict recursive JSON Schema validator for MCP tool & task arguments (P1-09).
fn validate_against_schema(
  value : Json,
  schema : Json,
  field_path : String,
) -> String? {
  let sm = match schema {
    Object(m) => m
    _ => return None
  }
  let expected_type = match sm.get("type") {
    Some(String(t)) => t
    _ => return None
  }
  if expected_type == "object" {
    let vm = match value {
      Object(m) => m
      _ => return Some("Invalid type for '\{field_path}': expected object")
    }
    match sm.get("required") {
      Some(Array(reqs)) =>
        for r in reqs {
          match r {
            String(req_key) =>
              match vm.get(req_key) {
                None | Some(Null) => {
                  let full = if field_path == "arguments" {
                    req_key
                  } else {
                    "\{field_path}.\{req_key}"
                  }
                  return Some("Missing required argument '\{full}'")
                }
                Some(_) => ()
              }
            _ => ()
          }
        }
      _ => ()
    }
    let props : Map[String, Json] = match sm.get("properties") {
      Some(Object(pm)) => pm
      _ => Map([])
    }
    let forbid_extra = match sm.get("additionalProperties") {
      Some(False) => true
      _ => false
    }
    for pair in vm {
      let (k, v) = pair
      let child_path = if field_path == "arguments" {
        k
      } else {
        "\{field_path}.\{k}"
      }
      match props.get(k) {
        None =>
          if forbid_extra {
            return Some(
              "Unexpected argument '\{child_path}' not permitted by inputSchema",
            )
          }
        Some(child_schema) =>
          match validate_against_schema(v, child_schema, child_path) {
            Some(err) => return Some(err)
            None => ()
          }
      }
    }
    return None
  }
  if expected_type == "string" {
    let s = match value {
      String(sv) => sv
      _ => return Some("Invalid type for '\{field_path}': expected string")
    }
    match sm.get("minLength") {
      Some(Number(mn, ..)) =>
        if s.length() < mn.to_int() {
          return Some(
            "Invalid value for '\{field_path}': string length must be >= \{mn.to_int()}",
          )
        }
      _ => ()
    }
    match sm.get("maxLength") {
      Some(Number(mx, ..)) =>
        if s.length() > mx.to_int() {
          return Some(
            "Invalid value for '\{field_path}': string length must be <= \{mx.to_int()}",
          )
        }
      _ => ()
    }
    match sm.get("enum") {
      Some(Array(allowed)) => {
        let mut found = false
        let labels : Array[String] = []
        for a in allowed {
          match a {
            String(av) => {
              labels.push(av)
              if av == s {
                found = true
              }
            }
            _ => ()
          }
        }
        if !found {
          let buf = StringBuilder()
          for i = 0; i < labels.length(); i = i + 1 {
            if i > 0 {
              buf.write_string(", ")
            }
            buf.write_string(labels[i])
          }
          return Some(
            "Invalid value for '\{field_path}': expected one of [\{buf.to_string()}]",
          )
        }
      }
      _ => ()
    }
    return None
  }
  if expected_type == "integer" {
    let d = match value {
      Number(dv, ..) => dv
      _ => return Some("Invalid type for '\{field_path}': expected integer")
    }
    if d != d || d < -9007199254740991.0 || d > 9007199254740991.0 {
      return Some("Invalid type for '\{field_path}': expected integer")
    }
    let i64 = d.to_int64()
    if i64.to_double() != d {
      return Some("Invalid type for '\{field_path}': expected integer")
    }
    match sm.get("minimum") {
      Some(Number(mn, ..)) =>
        if d < mn {
          return Some(
            "Invalid value for '\{field_path}': expected integer >= \{mn.to_int()}",
          )
        }
      _ => ()
    }
    match sm.get("maximum") {
      Some(Number(mx, ..)) =>
        if d > mx {
          return Some(
            "Invalid value for '\{field_path}': expected integer <= \{mx.to_int()}",
          )
        }
      _ => ()
    }
    return None
  }
  if expected_type == "number" {
    let d = match value {
      Number(dv, ..) => dv
      _ => return Some("Invalid type for '\{field_path}': expected finite number")
    }
    if d != d || d.is_inf() {
      return Some("Invalid type for '\{field_path}': expected finite number")
    }
    match sm.get("minimum") {
      Some(Number(mn, ..)) =>
        if d < mn {
          return Some("Invalid value for '\{field_path}': expected number >= \{mn}")
        }
      _ => ()
    }
    match sm.get("maximum") {
      Some(Number(mx, ..)) =>
        if d > mx {
          return Some("Invalid value for '\{field_path}': expected number <= \{mx}")
        }
      _ => ()
    }
    return None
  }
  if expected_type == "boolean" {
    match value {
      True | False => return None
      _ => return Some("Invalid type for '\{field_path}': expected boolean")
    }
  }
  if expected_type == "array" {
    let arr = match value {
      Array(a) => a
      _ => return Some("Invalid type for '\{field_path}': expected array")
    }
    match sm.get("minItems") {
      Some(Number(mn, ..)) =>
        if arr.length() < mn.to_int() {
          return Some(
            "Invalid value for '\{field_path}': array length must be >= \{mn.to_int()}",
          )
        }
      _ => ()
    }
    match sm.get("maxItems") {
      Some(Number(mx, ..)) =>
        if arr.length() > mx.to_int() {
          return Some(
            "Invalid value for '\{field_path}': array length must be <= \{mx.to_int()}",
          )
        }
      _ => ()
    }
    match sm.get("items") {
      Some(item_schema) =>
        for i = 0; i < arr.length(); i = i + 1 {
          match validate_against_schema(arr[i], item_schema, "\{field_path}[\{i}]") {
            Some(err) => return Some(err)
            None => ()
          }
        }
      None => ()
    }
    return None
  }
  None
}
