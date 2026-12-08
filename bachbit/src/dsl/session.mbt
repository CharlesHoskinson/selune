///|
#derive(Debug, Eq)
pub(all) struct EditResult {
  accepted : Bool
  compiled_ok : Bool
  doc_rev : String
  generation : Int
  active_program : CompiledProgram?
  diagnostics : Array[Diagnostic]
}

///|
pub struct LiveSession {
  priv mut current_source : String
  priv mut current_rev : String
  priv mut last_good_source : String?
  priv mut active_program : CompiledProgram?
  priv mut generation : Int
  priv mut last_diagnostics : Array[Diagnostic]
  priv fuel_limit : Int
}

///|
pub fn LiveSession::new(
  initial_source : String,
  fuel_limit? : Int = 100000,
) -> LiveSession {
  let out = compile_wzr(initial_source, fuel_limit~)
  let (last_good, active_prog, gen) = match out.program {
    Some(prog) => (Some(initial_source), Some(prog), 1)
    None => (None, None, 0)
  }
  {
    current_source: initial_source,
    current_rev: out.doc_rev,
    last_good_source: last_good,
    active_program: active_prog,
    generation: gen,
    last_diagnostics: out.diagnostics,
    fuel_limit,
  }
}

///|
pub fn LiveSession::current_rev(self : LiveSession) -> String {
  self.current_rev
}

///|
pub fn LiveSession::current_source(self : LiveSession) -> String {
  self.current_source
}

///|
pub fn LiveSession::last_good_source(self : LiveSession) -> String? {
  self.last_good_source
}

///|
pub fn LiveSession::active_program(self : LiveSession) -> CompiledProgram? {
  self.active_program
}

///|
pub fn LiveSession::generation(self : LiveSession) -> Int {
  self.generation
}

///|
pub fn LiveSession::last_diagnostics(self : LiveSession) -> Array[Diagnostic] {
  self.last_diagnostics
}

///|
pub fn LiveSession::apply_edit(
  self : LiveSession,
  expected_rev : String,
  new_source : String,
) -> EditResult {
  if expected_rev != self.current_rev {
    let diag : Diagnostic = {
      code: StaleRevision,
      severity: Error,
      message: "Stale document revision: expected '" +
      expected_rev +
      "', but current revision is '" +
      self.current_rev +
      "'.",
      primary_span: TextSpan::new(0, 0),
      secondary_spans: [],
      notes: [
        "Refresh current_rev before mutating the live buffer.",
      ],
      fixes: [],
    }
    return {
      accepted: false,
      compiled_ok: false,
      doc_rev: self.current_rev,
      generation: self.generation,
      active_program: self.active_program,
      diagnostics: [diag],
    }
  }
  let out = compile_wzr(new_source, fuel_limit=self.fuel_limit)
  self.current_source = new_source
  self.current_rev = out.doc_rev
  self.last_diagnostics = out.diagnostics
  match out.program {
    Some(prog) if out.ok => {
      self.active_program = Some(prog)
      self.last_good_source = Some(new_source)
      self.generation = self.generation + 1
      {
        accepted: true,
        compiled_ok: true,
        doc_rev: self.current_rev,
        generation: self.generation,
        active_program: self.active_program,
        diagnostics: out.diagnostics,
      }
    }
    _ =>
      // Retain last valid compiled program & generation untouched!
      {
        accepted: true,
        compiled_ok: false,
        doc_rev: self.current_rev,
        generation: self.generation,
        active_program: self.active_program,
        diagnostics: out.diagnostics,
      }
  }
}

///|
pub fn LiveSession::apply_suggested_fix(
  self : LiveSession,
  expected_rev : String,
  fix : SuggestedFix,
) -> EditResult {
  if expected_rev != self.current_rev {
    return self.apply_edit(expected_rev, self.current_source)
  }
  let patched = apply_text_edits(self.current_source, fix.edits)
  self.apply_edit(expected_rev, patched)
}
