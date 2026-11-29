///|
/// Canonical JSON serialization & deserialization for `moonbit-edit-plan/1`
/// matching `agentic propose --base <rev> --plan <file>`.

///|
fn j_str(s : String) -> Json {
  Json::string(s)
}

///|
fn j_int(n : Int) -> Json {
  Json::number(n.to_double())
}

///|
fn j_opt_str(s : String?) -> Json {
  match s {
    Some(v) => Json::string(v)
    None => Json::null()
  }
}

///|
fn j_opt_int(n : Int?) -> Json {
  match n {
    Some(v) => Json::number(v.to_double())
    None => Json::null()
  }
}

///|
pub fn SourceLocRef::to_json(self : SourceLocRef) -> Json {
  let obj : Map[String, Json] = Map([])
  obj["file"] = j_str(self.file)
  obj["line"] = j_int(self.line)
  obj["col"] = j_int(self.col)
  Json::object(obj)
}

///|
pub fn SymbolHandle::to_json(self : SymbolHandle) -> Json {
  let obj : Map[String, Json] = Map([])
  obj["logical"] = j_str(self.logical)
  obj["pkg"] = j_str(self.pkg)
  obj["name"] = j_str(self.name)
  obj["kind"] = j_str(self.kind)
  obj["file"] = j_str(self.file)
  obj["loc"] = match self.loc {
    Some(l) => l.to_json()
    None => Json::null()
  }
  obj["expected_digest"] = j_opt_str(self.expected_digest)
  Json::object(obj)
}

///|
pub fn ParamSpec::to_json(self : ParamSpec) -> Json {
  let obj : Map[String, Json] = Map([])
  obj["name"] = j_str(self.name)
  obj["type_expr"] = j_str(self.type_expr)
  obj["default_value"] = j_opt_str(self.default_value)
  Json::object(obj)
}

///|
pub fn CallSiteUpdate::to_json(self : CallSiteUpdate) -> Json {
  let obj : Map[String, Json] = Map([])
  obj["file"] = j_str(self.file)
  obj["caller"] = j_str(self.caller)
  obj["old_call"] = j_str(self.old_call)
  obj["new_call"] = j_str(self.new_call)
  Json::object(obj)
}

///|
pub fn ExprPatch::to_json(self : ExprPatch) -> Json {
  let obj : Map[String, Json] = Map([])
  match self {
    WholeBody(body) => {
      obj["kind"] = j_str("whole_body")
      obj["body"] = j_str(body)
    }
    ReplaceSnippet(old~, new~) => {
      obj["kind"] = j_str("replace_snippet")
      obj["old"] = j_str(old)
      obj["new"] = j_str(new)
    }
  }
  Json::object(obj)
}

///|
pub fn SignaturePatch::to_json(self : SignaturePatch) -> Json {
  let obj : Map[String, Json] = Map([])
  obj["new_name"] = j_opt_str(self.new_name)
  obj["params"] = Json::array(self.params.map(fn(p) { p.to_json() }))
  obj["return_type"] = j_str(self.return_type)
  obj["raise_clause"] = j_opt_str(self.raise_clause)
  obj["visibility"] = j_opt_str(self.visibility)
  obj["is_async"] = Json::boolean(self.is_async)
  obj["call_site_updates"] = Json::array(
    self.call_site_updates.map(fn(c) { c.to_json() }),
  )
  Json::object(obj)
}

///|
pub fn ExprHandle::to_json(self : ExprHandle) -> Json {
  let obj : Map[String, Json] = Map([])
  obj["enclosing"] = self.enclosing.to_json()
  obj["expr_text"] = j_str(self.expr_text)
  obj["occurrence"] = j_int(self.occurrence)
  Json::object(obj)
}

///|
pub fn ExtractSpec::to_json(self : ExtractSpec) -> Json {
  let obj : Map[String, Json] = Map([])
  obj["new_fn_name"] = j_str(self.new_fn_name)
  obj["new_logical_id"] = j_str(self.new_logical_id)
  obj["visibility"] = j_str(self.visibility)
  obj["params"] = Json::array(self.params.map(fn(p) { p.to_json() }))
  obj["return_type"] = j_str(self.return_type)
  obj["call_args"] = Json::array(self.call_args.map(j_str))
  Json::object(obj)
}

///|
pub fn Anchor::to_json(self : Anchor) -> Json {
  let obj : Map[String, Json] = Map([])
  obj["text"] = j_str(self.text)
  obj["line_hint"] = j_opt_int(self.line_hint)
  Json::object(obj)
}

///|
pub fn EditOp::to_json(self : EditOp) -> Json {
  let obj : Map[String, Json] = Map([])
  match self {
    Rename(sym, new_name) => {
      obj["op"] = j_str("Rename")
      obj["symbol"] = sym.to_json()
      obj["new_name"] = j_str(new_name)
    }
    ReplaceBody(sym, patch) => {
      obj["op"] = j_str("ReplaceBody")
      obj["symbol"] = sym.to_json()
      obj["patch"] = patch.to_json()
    }
    ChangeSignature(sym, patch) => {
      obj["op"] = j_str("ChangeSignature")
      obj["symbol"] = sym.to_json()
      obj["patch"] = patch.to_json()
    }
    ExtractFunction(eh, spec) => {
      obj["op"] = j_str("ExtractFunction")
      obj["expr"] = eh.to_json()
      obj["spec"] = spec.to_json()
    }
    AddDependency(pkg_id, constraint) => {
      obj["op"] = j_str("AddDependency")
      obj["package"] = j_str(pkg_id)
      obj["constraint"] = j_str(constraint)
    }
    RemoveDependency(pkg_id) => {
      obj["op"] = j_str("RemoveDependency")
      obj["package"] = j_str(pkg_id)
    }
    ReplaceFileRegion(file_id, start_a, end_a, replacement) => {
      obj["op"] = j_str("ReplaceFileRegion")
      obj["file"] = j_str(file_id)
      obj["start_anchor"] = start_a.to_json()
      obj["end_anchor"] = end_a.to_json()
      obj["replacement"] = j_str(replacement)
    }
  }
  Json::object(obj)
}

///|
pub fn ReadEntry::to_json(self : ReadEntry) -> Json {
  let obj : Map[String, Json] = Map([])
  obj["logical"] = j_str(self.logical)
  obj["seen"] = j_str(self.seen)
  Json::object(obj)
}

///|
pub fn EditPlan::to_json(self : EditPlan) -> Json {
  let obj : Map[String, Json] = Map([])
  obj["schema"] = j_str("moonbit-edit-plan/1")
  obj["base"] = j_str(self.base)
  obj["operations"] = Json::array(self.operations.map(fn(op) { op.to_json() }))
  obj["read_set"] = Json::array(self.read_set.map(fn(r) { r.to_json() }))
  obj["fallback_ratio"] = Json::number(self.fallback_ratio())
  obj["requires_full_revalidation"] = Json::boolean(
    self.requires_full_revalidation(),
  )
  Json::object(obj)
}

///|
pub fn EditPlan::to_json_string(self : EditPlan) -> String {
  self.to_json().stringify()
}

///|
/// Computes deterministic content-addressed candidate ID for an EditPlan.
pub fn EditPlan::candidate_id(self : EditPlan) -> String {
  "cand:sha256:" + sha256_utf8_hex(self.to_json_string())
}

///|
pub fn conflict_kind_to_string(k : ConflictKind) -> String {
  match k {
    ConcurrentBodyEdit => "concurrent_body_edit"
    StaleBodyRead => "stale_body_read"
    IncompatibleSignatureChange => "incompatible_signature_change"
    DivergentRename => "divergent_rename"
    ShadowingConflict => "shadowing_conflict"
    TargetDeleted => "target_deleted"
    AnchorConflict => "anchor_conflict"
    UntrackedMutation => "untracked_mutation"
    DependencyConflict => "dependency_conflict"
  }
}

///|
pub fn ChangedDefinition::to_json(self : ChangedDefinition) -> Json {
  let obj : Map[String, Json] = Map([])
  obj["logical"] = j_str(self.logical)
  obj["kind"] = j_str(conflict_kind_to_string(self.kind))
  obj["seen_digest"] = j_str(self.seen_digest)
  obj["head_digest"] = j_opt_str(self.head_digest)
  obj["landed_revision"] = j_opt_str(self.landed_revision)
  obj["detail"] = j_str(self.detail)
  Json::object(obj)
}

///|
pub fn ConflictReport::to_json(self : ConflictReport) -> Json {
  let obj : Map[String, Json] = Map([])
  obj["schema"] = j_str("moonbit-edit-conflict/1")
  obj["base"] = j_str(self.base)
  obj["head"] = j_str(self.head)
  obj["changed_definitions"] = Json::array(
    self.changed_definitions.map(fn(c) { c.to_json() }),
  )
  obj["summary"] = j_str(self.summary)
  Json::object(obj)
}

///|
pub fn AppliedRename::to_json(self : AppliedRename) -> Json {
  let obj : Map[String, Json] = Map([])
  obj["logical"] = j_str(self.logical)
  obj["pkg"] = j_str(self.pkg)
  obj["old_name"] = j_str(self.old_name)
  obj["new_name"] = j_str(self.new_name)
  obj["landed_revision"] = j_str(self.landed_revision)
  Json::object(obj)
}

///|
pub fn EditError::to_json(self : EditError) -> Json {
  let obj : Map[String, Json] = Map([])
  obj["code"] = j_str(self.code)
  obj["message"] = j_str(self.message)
  obj["expected"] = j_opt_str(self.expected)
  obj["actual"] = j_opt_str(self.actual)
  obj["logical"] = j_opt_str(self.logical)
  Json::object(obj)
}

///|
pub fn EditResult::to_json(self : EditResult) -> Json {
  let obj : Map[String, Json] = Map([])
  match self {
    Applied(
      plan~,
      candidate_id~,
      modified_files~,
      applied_renames~,
      fallback_ratio~,
      requires_full_revalidation~,
      diagnostics~,
    ) => {
      obj["status"] = j_str("applied")
      obj["candidate_id"] = j_str(candidate_id)
      obj["plan"] = plan.to_json()
      obj["modified_files"] = Json::array(modified_files.map(j_str))
      obj["applied_renames"] = Json::array(
        applied_renames.map(fn(a) { a.to_json() }),
      )
      obj["fallback_ratio"] = Json::number(fallback_ratio)
      obj["requires_full_revalidation"] = Json::boolean(
        requires_full_revalidation,
      )
      obj["diagnostics"] = Json::array(diagnostics.map(j_str))
    }
    Conflict(report) => {
      obj["status"] = j_str("conflict")
      obj["conflict"] = report.to_json()
    }
    Error(err) => {
      obj["status"] = j_str("error")
      obj["error"] = err.to_json()
    }
  }
  Json::object(obj)
}

///|
pub fn LandedRecord::to_json(self : LandedRecord) -> Json {
  let obj : Map[String, Json] = Map([])
  obj["seq"] = j_int(self.seq)
  obj["base_revision"] = j_str(self.base_revision)
  obj["landed_revision"] = j_str(self.landed_revision)
  obj["candidate_id"] = j_str(self.candidate_id)
  obj["plan"] = self.plan.to_json()
  obj["rename_affected_defs"] = Json::array(
    self.rename_affected_defs.map(j_str),
  )
  obj["touched_bodies"] = Json::array(self.touched_bodies.map(j_str))
  obj["touched_signatures"] = Json::array(self.touched_signatures.map(j_str))
  obj["deleted_defs"] = Json::array(self.deleted_defs.map(j_str))
  obj["dep_changes"] = Json::array(self.dep_changes.map(j_str))
  Json::object(obj)
}

///|
pub fn OperationLog::to_json(self : OperationLog) -> Json {
  let obj : Map[String, Json] = Map([])
  obj["schema"] = j_str("moonbit-edit-oplog/1")
  obj["records"] = Json::array(self.records.map(fn(r) { r.to_json() }))
  Json::object(obj)
}

// =========================================================================
// JSON Parsing (Deserialization for `agentic propose --base <rev> --plan <file>`)
// =========================================================================

///|
fn parse_err(msg : String) -> EditError {
  { code: "EDIT001", message: msg, expected: None, actual: None, logical: None }
}

///|
fn req_obj(j : Json, ctx : String) -> Result[Map[String, Json], EditError] {
  match j {
    Object(m) => Ok(m)
    _ => Err(parse_err(ctx + ": expected JSON object"))
  }
}

///|
fn req_str(
  m : Map[String, Json],
  key : String,
  ctx : String,
) -> Result[String, EditError] {
  match m.get(key) {
    Some(String(s)) => Ok(s)
    Some(_) => Err(parse_err(ctx + "." + key + ": expected string"))
    None => Err(parse_err(ctx + ": missing required field '" + key + "'"))
  }
}

///|
fn opt_str(m : Map[String, Json], key : String) -> String? {
  match m.get(key) {
    Some(String(s)) => Some(s)
    _ => None
  }
}

///|
fn opt_int(m : Map[String, Json], key : String) -> Int? {
  match m.get(key) {
    Some(Number(n, ..)) => Some(n.to_int())
    _ => None
  }
}

///|
fn opt_bool(m : Map[String, Json], key : String, default : Bool) -> Bool {
  match m.get(key) {
    Some(True) => true
    Some(False) => false
    _ => default
  }
}

///|
fn parse_symbol_handle(j : Json) -> Result[SymbolHandle, EditError] {
  let m = match req_obj(j, "symbol") {
    Ok(x) => x
    Err(e) => return Err(e)
  }
  let logical = match req_str(m, "logical", "symbol") {
    Ok(x) => x
    Err(e) => return Err(e)
  }
  let pkg = opt_str(m, "pkg").unwrap_or("root")
  let name = match req_str(m, "name", "symbol") {
    Ok(x) => x
    Err(e) => return Err(e)
  }
  let kind = opt_str(m, "kind").unwrap_or("fn")
  let file = opt_str(m, "file").unwrap_or("")
  let loc : SourceLocRef? = match m.get("loc") {
    Some(Object(lm)) =>
      Some({
        file: opt_str(lm, "file").unwrap_or(file),
        line: opt_int(lm, "line").unwrap_or(0),
        col: opt_int(lm, "col").unwrap_or(0),
      })
    _ => None
  }
  let expected_digest = opt_str(m, "expected_digest")
  Ok({ logical, pkg, name, kind, file, loc, expected_digest })
}

///|
fn parse_param_specs(j : Json) -> Result[Array[ParamSpec], EditError] {
  let arr = match j {
    Array(a) => a
    _ => return Err(parse_err("params: expected array"))
  }
  let out : Array[ParamSpec] = []
  for item in arr {
    let m = match req_obj(item, "param") {
      Ok(x) => x
      Err(e) => return Err(e)
    }
    let name = match req_str(m, "name", "param") {
      Ok(x) => x
      Err(e) => return Err(e)
    }
    let type_expr = match req_str(m, "type_expr", "param") {
      Ok(x) => x
      Err(e) => return Err(e)
    }
    out.push({ name, type_expr, default_value: opt_str(m, "default_value") })
  }
  Ok(out)
}

///|
fn parse_edit_op(j : Json) -> Result[EditOp, EditError] {
  let m = match req_obj(j, "op") {
    Ok(x) => x
    Err(e) => return Err(e)
  }
  let op_name = match req_str(m, "op", "operation") {
    Ok(x) => x
    Err(e) => return Err(e)
  }
  match op_name {
    "Rename" => {
      let sym = match m.get("symbol") {
        Some(sj) =>
          match parse_symbol_handle(sj) {
            Ok(x) => x
            Err(e) => return Err(e)
          }
        None => return Err(parse_err("Rename: missing 'symbol'"))
      }
      let new_name = match req_str(m, "new_name", "Rename") {
        Ok(x) => x
        Err(e) => return Err(e)
      }
      Ok(Rename(sym, new_name))
    }
    "ReplaceBody" => {
      let sym = match m.get("symbol") {
        Some(sj) =>
          match parse_symbol_handle(sj) {
            Ok(x) => x
            Err(e) => return Err(e)
          }
        None => return Err(parse_err("ReplaceBody: missing 'symbol'"))
      }
      let pj = match m.get("patch") {
        Some(x) => x
        None => return Err(parse_err("ReplaceBody: missing 'patch'"))
      }
      let pm = match req_obj(pj, "ReplaceBody.patch") {
        Ok(x) => x
        Err(e) => return Err(e)
      }
      let kind = opt_str(pm, "kind").unwrap_or("whole_body")
      let expr_patch = match kind {
        "whole_body" => {
          let body = match req_str(pm, "body", "ReplaceBody.patch") {
            Ok(x) => x
            Err(e) => return Err(e)
          }
          WholeBody(body)
        }
        "replace_snippet" => {
          let old = match req_str(pm, "old", "ReplaceBody.patch") {
            Ok(x) => x
            Err(e) => return Err(e)
          }
          let new = match req_str(pm, "new", "ReplaceBody.patch") {
            Ok(x) => x
            Err(e) => return Err(e)
          }
          ReplaceSnippet(old~, new~)
        }
        _ => return Err(parse_err("ReplaceBody: unknown patch kind '" + kind + "'"))
      }
      Ok(ReplaceBody(sym, expr_patch))
    }
    "ChangeSignature" => {
      let sym = match m.get("symbol") {
        Some(sj) =>
          match parse_symbol_handle(sj) {
            Ok(x) => x
            Err(e) => return Err(e)
          }
        None => return Err(parse_err("ChangeSignature: missing 'symbol'"))
      }
      let pj = match m.get("patch") {
        Some(x) => x
        None => return Err(parse_err("ChangeSignature: missing 'patch'"))
      }
      let pm = match req_obj(pj, "ChangeSignature.patch") {
        Ok(x) => x
        Err(e) => return Err(e)
      }
      let params = match pm.get("params") {
        Some(pr) =>
          match parse_param_specs(pr) {
            Ok(x) => x
            Err(e) => return Err(e)
          }
        None => []
      }
      let return_type = match req_str(pm, "return_type", "ChangeSignature.patch") {
        Ok(x) => x
        Err(e) => return Err(e)
      }
      let call_site_updates : Array[CallSiteUpdate] = []
      match pm.get("call_site_updates") {
        Some(Array(arr)) =>
          for item in arr {
            let cm = match req_obj(item, "call_site_update") {
              Ok(x) => x
              Err(e) => return Err(e)
            }
            let file = match req_str(cm, "file", "call_site_update") {
              Ok(x) => x
              Err(e) => return Err(e)
            }
            let caller = opt_str(cm, "caller").unwrap_or("def:unknown")
            let old_call = match req_str(cm, "old_call", "call_site_update") {
              Ok(x) => x
              Err(e) => return Err(e)
            }
            let new_call = match req_str(cm, "new_call", "call_site_update") {
              Ok(x) => x
              Err(e) => return Err(e)
            }
            call_site_updates.push({ file, caller, old_call, new_call })
          }
        Some(_) => return Err(parse_err("call_site_updates: expected array"))
        None => ()
      }
      Ok(
        ChangeSignature(sym, {
          new_name: opt_str(pm, "new_name"),
          params,
          return_type,
          raise_clause: opt_str(pm, "raise_clause"),
          visibility: opt_str(pm, "visibility"),
          is_async: opt_bool(pm, "is_async", false),
          call_site_updates,
        }),
      )
    }
    "ExtractFunction" => {
      let ej = match m.get("expr") {
        Some(x) => x
        None => return Err(parse_err("ExtractFunction: missing 'expr'"))
      }
      let em = match req_obj(ej, "ExtractFunction.expr") {
        Ok(x) => x
        Err(e) => return Err(e)
      }
      let enc = match em.get("enclosing") {
        Some(sj) =>
          match parse_symbol_handle(sj) {
            Ok(x) => x
            Err(e) => return Err(e)
          }
        None => return Err(parse_err("ExtractFunction.expr: missing 'enclosing'"))
      }
      let expr_text = match req_str(em, "expr_text", "ExtractFunction.expr") {
        Ok(x) => x
        Err(e) => return Err(e)
      }
      let occurrence = opt_int(em, "occurrence").unwrap_or(0)
      let sj = match m.get("spec") {
        Some(x) => x
        None => return Err(parse_err("ExtractFunction: missing 'spec'"))
      }
      let sm = match req_obj(sj, "ExtractFunction.spec") {
        Ok(x) => x
        Err(e) => return Err(e)
      }
      let new_fn_name = match req_str(sm, "new_fn_name", "ExtractFunction.spec") {
        Ok(x) => x
        Err(e) => return Err(e)
      }
      let new_logical_id = opt_str(sm, "new_logical_id").unwrap_or(
        "def:" + enc.pkg + "/fn/" + new_fn_name,
      )
      let visibility = opt_str(sm, "visibility").unwrap_or("")
      let params = match sm.get("params") {
        Some(pr) =>
          match parse_param_specs(pr) {
            Ok(x) => x
            Err(e) => return Err(e)
          }
        None => []
      }
      let return_type = match req_str(sm, "return_type", "ExtractFunction.spec") {
        Ok(x) => x
        Err(e) => return Err(e)
      }
      let call_args : Array[String] = []
      match sm.get("call_args") {
        Some(Array(arr)) =>
          for a in arr {
            match a {
              String(s) => call_args.push(s)
              _ => return Err(parse_err("call_args: expected string"))
            }
          }
        Some(_) => return Err(parse_err("call_args: expected array"))
        None => ()
      }
      Ok(
        ExtractFunction(
          { enclosing: enc, expr_text, occurrence },
          {
            new_fn_name,
            new_logical_id,
            visibility,
            params,
            return_type,
            call_args,
          },
        ),
      )
    }
    "AddDependency" => {
      let pkg = match req_str(m, "package", "AddDependency") {
        Ok(x) => x
        Err(e) => return Err(e)
      }
      let constraint = opt_str(m, "constraint").unwrap_or("")
      Ok(AddDependency(pkg, constraint))
    }
    "RemoveDependency" => {
      let pkg = match req_str(m, "package", "RemoveDependency") {
        Ok(x) => x
        Err(e) => return Err(e)
      }
      Ok(RemoveDependency(pkg))
    }
    "ReplaceFileRegion" => {
      let file = match req_str(m, "file", "ReplaceFileRegion") {
        Ok(x) => x
        Err(e) => return Err(e)
      }
      let sa = match m.get("start_anchor") {
        Some(aj) =>
          match req_obj(aj, "start_anchor") {
            Ok(am) =>
              match req_str(am, "text", "start_anchor") {
                Ok(t) => { text: t, line_hint: opt_int(am, "line_hint") }
                Err(e) => return Err(e)
              }
            Err(e) => return Err(e)
          }
        None => return Err(parse_err("ReplaceFileRegion: missing 'start_anchor'"))
      }
      let ea = match m.get("end_anchor") {
        Some(aj) =>
          match req_obj(aj, "end_anchor") {
            Ok(am) =>
              match req_str(am, "text", "end_anchor") {
                Ok(t) => { text: t, line_hint: opt_int(am, "line_hint") }
                Err(e) => return Err(e)
              }
            Err(e) => return Err(e)
          }
        None => return Err(parse_err("ReplaceFileRegion: missing 'end_anchor'"))
      }
      let replacement = match req_str(m, "replacement", "ReplaceFileRegion") {
        Ok(x) => x
        Err(e) => return Err(e)
      }
      Ok(ReplaceFileRegion(file, sa, ea, replacement))
    }
    _ => Err(parse_err("unknown EditOp variant '" + op_name + "'"))
  }
}

///|
/// Parses a JSON string representing an EditPlan (`agentic propose --base <rev> --plan <file>`).
/// If `base_override` is provided (from `--base`), it overrides or supplies the plan's `base`.
pub fn parse_edit_plan_json(
  json_text : String,
  base_override? : RevisionId? = None,
) -> Result[EditPlan, EditError] {
  let parsed = @json.parse(json_text) catch {
    e => return Err(parse_err("invalid JSON: " + e.to_string()))
  }
  let m = match req_obj(parsed, "EditPlan") {
    Ok(x) => x
    Err(e) => return Err(e)
  }
  match opt_str(m, "schema") {
    Some(s) =>
      if s != "moonbit-edit-plan/1" {
        return Err({
          code: "EDIT001",
          message: "unsupported edit plan schema",
          expected: Some("moonbit-edit-plan/1"),
          actual: Some(s),
          logical: None,
        })
      }
    None => ()
  }
  let base = match base_override {
    Some(b) => b
    None =>
      match req_str(m, "base", "EditPlan") {
        Ok(x) => x
        Err(e) => return Err(e)
      }
  }
  let ops : Array[EditOp] = []
  match m.get("operations") {
    Some(Array(arr)) =>
      for item in arr {
        match parse_edit_op(item) {
          Ok(op) => ops.push(op)
          Err(e) => return Err(e)
        }
      }
    Some(_) => return Err(parse_err("EditPlan.operations: expected array"))
    None => return Err(parse_err("EditPlan: missing 'operations'"))
  }
  let read_set : Array[ReadEntry] = []
  match m.get("read_set") {
    Some(Array(arr)) =>
      for item in arr {
        let rm = match req_obj(item, "ReadEntry") {
          Ok(x) => x
          Err(e) => return Err(e)
        }
        let logical = match req_str(rm, "logical", "ReadEntry") {
          Ok(x) => x
          Err(e) => return Err(e)
        }
        let seen = match req_str(rm, "seen", "ReadEntry") {
          Ok(x) => x
          Err(e) => return Err(e)
        }
        read_set.push({ logical, seen })
      }
    Some(_) => return Err(parse_err("EditPlan.read_set: expected array"))
    None => ()
  }
  Ok({ base, operations: ops, read_set })
}

///|
pub fn DefState::to_json(self : DefState) -> Json {
  let obj : Map[String, Json] = Map([])
  obj["logical"] = j_str(self.logical)
  obj["pkg"] = j_str(self.pkg)
  obj["name"] = j_str(self.name)
  obj["file"] = j_str(self.file)
  obj["interface_digest"] = j_str(self.interface_digest)
  obj["body_digest"] = j_str(self.body_digest)
  obj["deleted"] = Json::boolean(self.deleted)
  Json::object(obj)
}

///|
pub fn WorkspaceSnapshot::to_json(self : WorkspaceSnapshot) -> Json {
  let obj : Map[String, Json] = Map([])
  obj["schema"] = j_str("moonbit-edit-snapshot/1")
  obj["revision"] = j_str(self.revision)
  let defs_arr : Array[Json] = []
  let def_keys : Array[String] = []
  self.defs.each(fn(k, _) { def_keys.push(k) })
  def_keys.sort()
  for k in def_keys {
    defs_arr.push(self.defs[k].to_json())
  }
  obj["defs"] = Json::array(defs_arr)
  let files_obj : Map[String, Json] = Map([])
  let file_keys : Array[String] = []
  self.files.each(fn(k, _) { file_keys.push(k) })
  file_keys.sort()
  for k in file_keys {
    files_obj[k] = j_str(self.files[k])
  }
  obj["files"] = Json::object(files_obj)
  Json::object(obj)
}

///|
pub fn ReplayOutcome::to_json(self : ReplayOutcome) -> Json {
  let obj : Map[String, Json] = Map([])
  match self {
    NoReplayNeeded(
      plan~,
      modified_files~,
      modified_paths~,
      fallback_ratio~,
      requires_full_revalidation~,
    ) => {
      obj["status"] = j_str("no_replay_needed")
      obj["candidate_id"] = j_str(plan.candidate_id())
      obj["plan"] = plan.to_json()
      obj["modified_paths"] = Json::array(modified_paths.map(j_str))
      let fm : Map[String, Json] = Map([])
      for p in modified_paths {
        match modified_files.get(p) {
          Some(c) => fm[p] = j_str(c)
          None => ()
        }
      }
      obj["modified_files"] = Json::object(fm)
      obj["applied_renames"] = Json::array([])
      obj["fallback_ratio"] = Json::number(fallback_ratio)
      obj["requires_full_revalidation"] = Json::boolean(
        requires_full_revalidation,
      )
    }
    Replayed(
      original_base~,
      new_head~,
      lifted_plan~,
      applied_renames~,
      modified_files~,
      modified_paths~,
      fallback_ratio~,
      requires_full_revalidation~,
    ) => {
      obj["status"] = j_str("replayed")
      obj["original_base"] = j_str(original_base)
      obj["new_head"] = j_str(new_head)
      obj["candidate_id"] = j_str(lifted_plan.candidate_id())
      obj["lifted_plan"] = lifted_plan.to_json()
      obj["applied_renames"] = Json::array(
        applied_renames.map(fn(a) { a.to_json() }),
      )
      obj["modified_paths"] = Json::array(modified_paths.map(j_str))
      let fm : Map[String, Json] = Map([])
      for p in modified_paths {
        match modified_files.get(p) {
          Some(c) => fm[p] = j_str(c)
          None => ()
        }
      }
      obj["modified_files"] = Json::object(fm)
      obj["fallback_ratio"] = Json::number(fallback_ratio)
      obj["requires_full_revalidation"] = Json::boolean(
        requires_full_revalidation,
      )
    }
    Conflict(report) => {
      obj["status"] = j_str("conflict")
      obj["conflict"] = report.to_json()
    }
    Error(err) => {
      obj["status"] = j_str("error")
      obj["error"] = err.to_json()
    }
  }
  Json::object(obj)
}

///|
fn parse_edit_plan_obj(
  m : Map[String, Json],
  base_override : RevisionId?,
) -> Result[EditPlan, EditError] {
  match opt_str(m, "schema") {
    Some(s) =>
      if s != "moonbit-edit-plan/1" {
        return Err({
          code: "EDIT001",
          message: "unsupported edit plan schema",
          expected: Some("moonbit-edit-plan/1"),
          actual: Some(s),
          logical: None,
        })
      }
    None => ()
  }
  let base = match base_override {
    Some(b) => b
    None =>
      match req_str(m, "base", "EditPlan") {
        Ok(x) => x
        Err(e) => return Err(e)
      }
  }
  let ops : Array[EditOp] = []
  match m.get("operations") {
    Some(Array(arr)) =>
      for item in arr {
        match parse_edit_op(item) {
          Ok(op) => ops.push(op)
          Err(e) => return Err(e)
        }
      }
    Some(_) => return Err(parse_err("EditPlan.operations: expected array"))
    None => return Err(parse_err("EditPlan: missing 'operations'"))
  }
  let read_set : Array[ReadEntry] = []
  match m.get("read_set") {
    Some(Array(arr)) =>
      for item in arr {
        let rm = match req_obj(item, "ReadEntry") {
          Ok(x) => x
          Err(e) => return Err(e)
        }
        let logical = match req_str(rm, "logical", "ReadEntry") {
          Ok(x) => x
          Err(e) => return Err(e)
        }
        let seen = match req_str(rm, "seen", "ReadEntry") {
          Ok(x) => x
          Err(e) => return Err(e)
        }
        read_set.push({ logical, seen })
      }
    Some(_) => return Err(parse_err("EditPlan.read_set: expected array"))
    None => ()
  }
  Ok({ base, operations: ops, read_set })
}

///|
/// Parses a JSON string representing an OperationLog (`moonbit-edit-oplog/1`).
pub fn parse_operation_log_json(
  json_text : String,
) -> Result[OperationLog, EditError] {
  let parsed = @json.parse(json_text) catch {
    e => return Err(parse_err("invalid oplog JSON: " + e.to_string()))
  }
  let m = match req_obj(parsed, "OperationLog") {
    Ok(x) => x
    Err(e) => return Err(e)
  }
  let log = OperationLog::new()
  match m.get("records") {
    Some(Array(arr)) =>
      for item in arr {
        let rm = match req_obj(item, "LandedRecord") {
          Ok(x) => x
          Err(e) => return Err(e)
        }
        let base_rev = match req_str(rm, "base_revision", "LandedRecord") {
          Ok(x) => x
          Err(e) => return Err(e)
        }
        let landed_rev = match req_str(rm, "landed_revision", "LandedRecord") {
          Ok(x) => x
          Err(e) => return Err(e)
        }
        let cand_id = opt_str(rm, "candidate_id").unwrap_or("cand:unknown")
        let plan_j = match rm.get("plan") {
          Some(pj) => pj
          None => return Err(parse_err("LandedRecord: missing 'plan'"))
        }
        let plan_m = match req_obj(plan_j, "LandedRecord.plan") {
          Ok(x) => x
          Err(e) => return Err(e)
        }
        let plan = match parse_edit_plan_obj(plan_m, None) {
          Ok(p) => p
          Err(e) => return Err(e)
        }
        let rename_affected_defs : Array[LogicalDefId] = []
        match rm.get("rename_affected_defs") {
          Some(Array(rarr)) =>
            for d in rarr {
              match d {
                String(s) => rename_affected_defs.push(s)
                _ => ()
              }
            }
          _ => ()
        }
        let deleted_defs : Array[LogicalDefId] = []
        match rm.get("deleted_defs") {
          Some(Array(darr)) =>
            for d in darr {
              match d {
                String(s) => deleted_defs.push(s)
                _ => ()
              }
            }
          _ => ()
        }
        let _ = log.record_landed(
          base_rev,
          landed_rev,
          cand_id,
          plan,
          rename_affected_defs~,
          deleted_defs~,
        )
      }
    Some(_) => return Err(parse_err("OperationLog.records: expected array"))
    None => ()
  }
  Ok(log)
}

///|
/// Parses a JSON string representing a WorkspaceSnapshot (`moonbit-edit-snapshot/1`).
pub fn parse_workspace_snapshot_json(
  json_text : String,
) -> Result[WorkspaceSnapshot, EditError] {
  let parsed = @json.parse(json_text) catch {
    e => return Err(parse_err("invalid snapshot JSON: " + e.to_string()))
  }
  let m = match req_obj(parsed, "WorkspaceSnapshot") {
    Ok(x) => x
    Err(e) => return Err(e)
  }
  let revision = match req_str(m, "revision", "WorkspaceSnapshot") {
    Ok(x) => x
    Err(e) => return Err(e)
  }
  let defs : Map[LogicalDefId, DefState] = Map([])
  match m.get("defs") {
    Some(Array(arr)) =>
      for item in arr {
        let dm = match req_obj(item, "DefState") {
          Ok(x) => x
          Err(e) => return Err(e)
        }
        let logical = match req_str(dm, "logical", "DefState") {
          Ok(x) => x
          Err(e) => return Err(e)
        }
        let pkg = opt_str(dm, "pkg").unwrap_or("root")
        let name = match req_str(dm, "name", "DefState") {
          Ok(x) => x
          Err(e) => return Err(e)
        }
        let file = opt_str(dm, "file").unwrap_or("")
        let interface_digest = opt_str(dm, "interface_digest").unwrap_or("")
        let body_digest = opt_str(dm, "body_digest").unwrap_or("")
        let deleted = opt_bool(dm, "deleted", false)
        defs[logical] = {
          logical,
          pkg,
          name,
          file,
          interface_digest,
          body_digest,
          deleted,
        }
      }
    Some(_) => return Err(parse_err("WorkspaceSnapshot.defs: expected array"))
    None => ()
  }
  let files : Map[FileId, String] = Map([])
  match m.get("files") {
    Some(Object(fm)) =>
      fm.each(fn(k, v) {
        match v {
          String(s) => files[k] = s
          _ => ()
        }
      })
    Some(_) => return Err(parse_err("WorkspaceSnapshot.files: expected object"))
    None => ()
  }
  Ok({ revision, defs, files })
}
