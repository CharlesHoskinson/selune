///|
/// Generate a plan only. The caller supplies a source identifier.
/// No check is executed or stored here.
fn main {
  match @env.args() {
    [_, "plan", kind, suite, revision, key] => {
      let raw = @selune_dbos.plan(kind, suite, revision, key)
      if raw.is_empty() {
        @env.exit(2)
      }
      println(raw)
    }
    _ => @env.exit(2)
  }
}
