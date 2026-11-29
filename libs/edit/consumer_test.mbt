///|
test "public blackbox consumer API for runtime-queue and cli-mcp-plugins" {
  let sym : @agentic_edit.SymbolHandle = {
    logical: "def:auth/fn/verify",
    pkg: "packages/auth",
    name: "verify",
    kind: "fn",
    file: "packages/auth/auth.mbt",
    loc: None,
    expected_digest: None,
  }
  let plan : @agentic_edit.EditPlan = {
    base: "rev:base",
    operations: [@agentic_edit.ReplaceBody(sym, @agentic_edit.WholeBody("  true"))],
    read_set: [{ logical: "def:auth/fn/verify", seen: "body:sha256:v0" }],
  }
  let files : Map[String, String] = Map([])
  files["packages/auth/auth.mbt"] = "pub fn verify() -> Bool {\n  false\n}\n"
  let defs : Map[String, @agentic_edit.DefState] = Map([])
  defs["def:auth/fn/verify"] = {
    logical: "def:auth/fn/verify",
    pkg: "packages/auth",
    name: "verify",
    file: "packages/auth/auth.mbt",
    interface_digest: "if:sha256:i0",
    body_digest: "body:sha256:v0",
    deleted: false,
  }
  let snap : @agentic_edit.WorkspaceSnapshot = {
    revision: "rev:base",
    defs,
    files,
  }
  let engine = @agentic_edit.ReplayEngine::new(@agentic_edit.OperationLog::new())
  match engine.propose(plan, snap) {
    @agentic_edit.Applied(candidate_id~, fallback_ratio~, requires_full_revalidation~, ..) => {
      assert_true(candidate_id.has_prefix("cand:sha256:"))
      assert_eq(fallback_ratio, 0.0)
      assert_eq(requires_full_revalidation, false)
    }
    _ => fail("expected Applied")
  }
}
