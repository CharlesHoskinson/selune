///|
fn identifier(s : String, revision~ : Bool = false) -> Bool {
  if s.is_empty() || s.length() > 96 || s.has_prefix("-") || s.has_prefix(".") {
    return false
  }
  for c in s {
    match c {
      'a'..<='z' | 'A'..<='Z' | '0'..<='9' | '_' | '-' => ()
      '.' if revision => ()
      _ => return false
    }
  }
  true
}

///|
// Bind the idempotency key to both the requested suite and the source revision.
pub fn plan(
  command : String,
  suite : String,
  revision : String,
  run : String,
) -> String {
  if !identifier(suite) ||
    !identifier(run) ||
    !identifier(revision, revision=true) {
    return ""
  }
  let steps : Array[Json] = match command {
    "test" => ["test"]
    "dreamscape" if suite == "status" => ["dreamscape"]
    "verify" if suite == "dbos" ||
      suite == "queue" ||
      suite == "coordinator" ||
      suite == "ramdisk" => ["test", "prove"]
    _ => return ""
  }
  let id = "selune:v1:\{revision}:\{command}:\{suite}:\{run}"
  let request : Json = { "id": id, "steps": Json::array(steps), "suite": suite }
  request.stringify()
}

///|
pub fn outcome(exit_code : Int32) -> String {
  let category = @proofs.category(exit_code)
  if category == 0 {
    "passed"
  } else if category > 0 {
    "failed"
  } else {
    "tool-error"
  }
}

///|
// A completed DBOS workflow can contain a failing Selune process.
pub fn evidence(status : String, result : String) -> String {
  if @proofs.can_certify(status == "SUCCESS", result == "passed") {
    return "passed"
  }
  match status {
    "SUCCESS" =>
      match result {
        "failed" | "tool-error" => result
        _ => "unknown"
      }
    "CANCELLED" => "cancelled"
    "ERROR" | "MAX_RECOVERY_ATTEMPTS_EXCEEDED" => "tool-error"
    _ => "unknown"
  }
}
