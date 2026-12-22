///|
fn function_refs_json(items : Array[FunctionRef]) -> Json {
  Json::array(
    items.map(fn(item) {
      Json::object({
        "logical_id": Json::string(item.logical_id),
        "file": Json::string(item.file),
      })
    }),
  )
}

///|
/// Canonical `/2` JSON: the `/1` object with the `/2` schema and one added
/// field, `function_reservations`.
pub fn GameplanV2::to_json(self : GameplanV2) -> String {
  let base = { ..self.plan, schema: GAMEPLAN_SCHEMA_V2, }.to_json()
  let functions = Json::object({
    "host_enforced": Json::boolean(self.functions.host_enforced),
    "revision": Json::string(self.functions.revision),
    "declarations": Json::array(
      self.functions.declarations.map(fn(item) {
        Json::object({
          "task_id": Json::string(item.task_id),
          "revision": Json::string(item.revision),
          "complete": Json::boolean(item.complete),
          "body_only": Json::boolean(item.body_only),
          "reads": function_refs_json(item.reads),
          "edits": function_refs_json(item.edits),
        })
      }),
    ),
    "grants": Json::array(
      self.functions.grants.map(fn(item) {
        Json::object({
          "cell_id": Json::string(item.cell_id),
          "task_id": Json::string(item.task_id),
          "reads": function_refs_json(item.reads),
          "edits": function_refs_json(item.edits),
        })
      }),
    ),
  })
  base.unsafe_substring(start=0, end=base.length() - 1) +
  ",\"function_reservations\":" +
  functions.stringify() +
  "}"
}

///|
/// Backfill output for a `/2` plan.
pub fn BackfillV2::to_json(self : BackfillV2) -> String {
  let buf = StringBuilder()
  buf.write_string("{\"dispatched_count\":")
  buf.write_string(self.decisions.length().to_string())
  buf.write_string(",\"decisions\":[")
  for i in 0..<self.decisions.length() {
    if i > 0 {
      buf.write_char(',')
    }
    buf.write_string(self.decisions[i].to_json())
  }
  buf.write_string("],\"waiting\":")
  buf.write_string(
    Json::array(
      self.waiting.map(fn(item) {
        Json::object({
          "task_id": Json::string(item.task_id),
          "logical_id": Json::string(item.function.logical_id),
          "file": Json::string(item.function.file),
          "requested": Json::string(item.requested),
          "held": Json::string(item.held),
          "holder_cell": Json::string(item.holder_cell),
          "holder_task": Json::string(item.holder_task),
        })
      }),
    ).stringify(),
  )
  buf.write_string(",\"path_fallbacks\":")
  buf.write_string(
    Json::array(
      self.path_fallbacks.map(fn(item) {
        Json::object({
          "task_id": Json::string(item.task_id),
          "reason": Json::string(item.reason),
        })
      }),
    ).stringify(),
  )
  buf.write_string(",\"gameplan\":")
  buf.write_string(self.next.to_json())
  buf.write_char('}')
  buf.to_string()
}

///|
priv suberror DecodeError {
  DecodeError(String)
}

///|
fn[T] need(value : Result[T, String]) -> T raise DecodeError {
  match value {
    Ok(value) => value
    Err(e) => raise DecodeError(e)
  }
}

///|
fn need_object(
  value : Json,
  fields : Int32,
  name : String,
) -> Map[String, Json] raise DecodeError {
  match value {
    Object(m) if m.length() == fields => m
    _ => raise DecodeError("missing or unknown " + name + " fields")
  }
}

///|
fn need_array(
  obj : Map[String, Json],
  key : String,
) -> Array[Json] raise DecodeError {
  match obj.get(key) {
    Some(Array(items)) => items
    _ => raise DecodeError("missing or non-array field: " + key)
  }
}

///|
fn need_functions(
  obj : Map[String, Json],
  key : String,
) -> Array[FunctionRef] raise DecodeError {
  let out : Array[FunctionRef] = []
  for item in need_array(obj, key) {
    let m = need_object(item, 2, "function")
    out.push({
      logical_id: need(j_req_str(m, "logical_id")),
      file: need(j_req_str(m, "file")),
    })
  }
  out
}

///|
fn decode_reservations(value : Json) -> FunctionReservations raise DecodeError {
  // A host that does not state its support has none.
  let (m, host_enforced) = match value {
    Object(m) if !m.contains("host_enforced") =>
      (need_object(value, 3, "function_reservations"), false)
    _ => {
      let m = need_object(value, 4, "function_reservations")
      (m, need(j_req_bool(m, "host_enforced")))
    }
  }
  let declarations : Array[FunctionDeclaration] = []
  for item in need_array(m, "declarations") {
    let d = need_object(item, 6, "declaration")
    declarations.push({
      task_id: need(j_req_str(d, "task_id")),
      revision: need(j_req_str(d, "revision")),
      complete: need(j_req_bool(d, "complete")),
      body_only: need(j_req_bool(d, "body_only")),
      reads: need_functions(d, "reads"),
      edits: need_functions(d, "edits"),
    })
  }
  let grants : Array[FunctionReservation] = []
  for item in need_array(m, "grants") {
    let g = need_object(item, 4, "grant")
    grants.push({
      cell_id: need(j_req_str(g, "cell_id")),
      task_id: need(j_req_str(g, "task_id")),
      reads: need_functions(g, "reads"),
      edits: need_functions(g, "edits"),
    })
  }
  {
    host_enforced,
    revision: need(j_req_str(m, "revision")),
    declarations,
    grants,
  }
}

///|
/// Strict parser for `selune-coordinator-gameplan/2`.
pub fn parse_gameplan_v2_json(raw : String) -> Result[GameplanV2, String] {
  match parse_gameplan_root(raw) {
    Ok(root) => decode_gameplan_v2(root)
    Err(e) => Err(e)
  }
}

///|
fn decode_gameplan_v2(root : Map[String, Json]) -> Result[GameplanV2, String] {
  match root.get("schema") {
    Some(String(schema)) if schema == GAMEPLAN_SCHEMA_V2 => ()
    Some(String(schema)) => return Err("unsupported schema: " + schema)
    _ => return Err("missing or non-string field: schema")
  }
  let value = match root.get("function_reservations") {
    Some(value) => value
    None => return Err("missing function_reservations object")
  }
  let functions = decode_reservations(value) catch {
    DecodeError(e) => return Err(e)
  }
  let base : Map[String, Json] = Map([])
  for key, item in root {
    if key != "function_reservations" {
      base[key] = item
    }
  }
  base["schema"] = Json::string(GAMEPLAN_SCHEMA)
  match parse_gameplan_object(base) {
    Ok(plan) => Ok({ plan, functions, })
    Err(e) => Err(e)
  }
}

///|
/// A decoded plan that remembers its schema, so output keeps that schema.
pub(all) enum AnyGameplan {
  V1(Gameplan)
  V2(GameplanV2)
}

///|
/// Parses either schema. Any other schema is an error.
pub fn parse_any_gameplan_json(raw : String) -> Result[AnyGameplan, String] {
  let root = match parse_gameplan_root(raw) {
    Ok(root) => root
    Err(e) => return Err(e)
  }
  match root.get("schema") {
    Some(String(schema)) if schema == GAMEPLAN_SCHEMA_V2 =>
      decode_gameplan_v2(root).map(fn(gp) { V2(gp) })
    _ => parse_gameplan_object(root).map(fn(gp) { V1(gp) })
  }
}

///|
/// The `/1` record of either schema.
pub fn AnyGameplan::plan(self : AnyGameplan) -> Gameplan {
  match self {
    V1(gp) => gp
    V2(gp) => gp.plan
  }
}

///|
pub fn AnyGameplan::lint(self : AnyGameplan) -> Array[CoordFinding] {
  match self {
    V1(gp) => lint_gameplan(gp)
    V2(gp) => lint_gameplan_v2(gp)
  }
}

///|
pub fn AnyGameplan::audit(self : AnyGameplan, now_s : Int64) -> AuditReport {
  match self {
    V1(gp) => evaluate_coordinator_warden_i64(gp, now_s)
    V2(gp) => evaluate_gameplan_v2(gp, now_s)
  }
}
