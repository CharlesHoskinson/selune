///|
/// Non-native (`wasm`, `wasm-gc`, `js`) fail-closed runner stubs for
/// `hoskinson/formal_bridge`. Preserves the exact public API of `runner_native.mbt`
/// and always fails closed with `ToolUnavailable` / `Err` (never fabricating `Proved`).

///|
pub fn cleanup_empty_work_dir(_dir_path : String) -> Unit {
  ()
}

///|
pub fn is_tool_available(_binary : String) -> Bool {
  false
}

///|
pub fn file_exists_host(_path : String) -> Bool {
  false
}

///|
pub fn sha256_file_host(path : String) -> Result[String, String] {
  Err("native disk hash unavailable on non-native target for \{path}")
}

///|
pub fn detect_repo_root(_hint_path : String) -> Result[String, String] {
  Err("native repo-root detection unavailable on non-native target")
}

///|
pub fn verify_receipt_bundle_on_disk(
  _json_text : String,
  _repo_root : String,
) -> Result[BundleVerifySummary, String] {
  Err("native on-disk receipt verification unavailable on non-native target")
}

///|
pub fn load_release_manifest_from_disk(
  _manifest_path : String,
) -> Result[ReleaseManifest, String] {
  Err("native release manifest loading unavailable on non-native target")
}

///|
pub fn verify_receipt_bundle_on_disk_with_manifest(
  _json_text : String,
  _manifest : ReleaseManifest,
  _repo_root : String,
) -> Result[BundleVerifySummary, String] {
  Err("native on-disk manifest verification unavailable on non-native target")
}

///|
pub fn refresh_manifest_production_pins_on_disk(
  _manifest_path : String,
  _repo_root : String,
) -> Result[Array[ManifestProductionSource], String] {
  Err("native production pin refresh unavailable on non-native target")
}

///|
pub fn verify_and_replay_bundle(
  _json_text : String,
  _manifest : ReleaseManifest,
  _repo_root : String,
  _paths : ToolPaths,
) -> Result[BundleVerifySummary, String] {
  Err("native live proof replay unavailable on non-native target")
}

///|
pub fn probe_tool_version(
  binary : String,
  _args : Array[String],
  _timeout_ms : Int64,
) -> Result[String, String] {
  Err("native subprocess probing unavailable on non-native target for \{binary}")
}

///|
pub fn run_lean_bv_obligation(
  ob : BvObligation,
  _paths : ToolPaths,
) -> ImplProofReceipt {
  let target_sha256 = sha256_utf8_hex(emit_lean_bv_file(ob))
  tool_unavailable_receipt(
    ob.obligation_id,
    LeanBvDecide,
    ob.target_path,
    target_sha256,
    ob.property_kind,
    "native Lean 4 subprocess execution unavailable on non-native target",
    "1970-01-01T00:00:00Z",
  )
}

///|
pub fn run_lean_file_on_disk(
  obligation_id : String,
  target_path : String,
  _repo_root : String,
  _theorem_name : String,
  property_kind : String,
  _paths : ToolPaths,
) -> (ImplProofReceipt, EvidenceLevel, String) {
  (
    tool_unavailable_receipt(
      obligation_id,
      LeanBvDecide,
      target_path,
      "",
      property_kind,
      "native Lean 4 subprocess execution unavailable on non-native target",
      "1970-01-01T00:00:00Z",
    ),
    L2,
    "tool-unavailable",
  )
}

///|
pub fn run_lean_file_with_expected_type_on_disk(
  obligation_id : String,
  target_path : String,
  _repo_root : String,
  _theorem_name : String,
  _expected_theorem_type : String,
  property_kind : String,
  _paths : ToolPaths,
) -> (ImplProofReceipt, EvidenceLevel, String) {
  (
    tool_unavailable_receipt(
      obligation_id,
      LeanBvDecide,
      target_path,
      "",
      property_kind,
      "native Lean 4 kernel type-equivalence check unavailable on non-native target",
      "1970-01-01T00:00:00Z",
    ),
    L2,
    "tool-unavailable",
  )
}

///|
pub fn compile_c_file_to_llvm_ir(
  _c_file_path : String,
  _tag : String,
  _paths : ToolPaths,
) -> Result[(String, String), String] {
  Err("native clang subprocess execution unavailable on non-native target")
}

///|
pub fn compile_c_to_llvm_ir(
  _c_source : String,
  _tag : String,
  _paths : ToolPaths,
) -> Result[(String, String), String] {
  Err("native clang subprocess execution unavailable on non-native target")
}

///|
pub fn compile_rust_file_to_llvm_ir(
  _rs_file_path : String,
  _tag : String,
  _paths : ToolPaths,
) -> Result[(String, String), String] {
  Err("native rustc subprocess execution unavailable on non-native target")
}

///|
pub fn compile_rust_to_llvm_ir(
  _rs_source : String,
  _tag : String,
  _paths : ToolPaths,
) -> Result[(String, String), String] {
  Err("native rustc subprocess execution unavailable on non-native target")
}

///|
pub fn run_llvm_ct_verification(
  obligation_id : String,
  ir_text : String,
  target_path : String,
  _fn_name : String,
  _secret_param_indices : Array[Int],
  solver_name : String,
  _paths : ToolPaths,
) -> ImplProofReceipt {
  tool_unavailable_receipt(
    obligation_id,
    LlvmCtSmt,
    target_path,
    sha256_utf8_hex(ir_text),
    "llvm_ir_relational_ct_kernel_model",
    "native SMT solver `\{solver_name}` unavailable on non-native target",
    "1970-01-01T00:00:00Z",
  )
}

///|
pub fn run_c_file_ct_verification(
  obligation_id : String,
  target_path : String,
  _repo_root : String,
  _fn_name : String,
  _secret_param_indices : Array[Int],
  property_kind : String,
  solver_name : String,
  _paths : ToolPaths,
) -> ImplProofReceipt {
  tool_unavailable_receipt(
    obligation_id,
    LlvmCtSmt,
    target_path,
    "",
    property_kind,
    "native clang + `\{solver_name}` unavailable on non-native target",
    "1970-01-01T00:00:00Z",
  )
}

///|
pub fn run_c_ct_verification(
  obligation_id : String,
  c_source : String,
  target_path : String,
  _fn_name : String,
  _secret_param_indices : Array[Int],
  solver_name : String,
  _paths : ToolPaths,
) -> ImplProofReceipt {
  tool_unavailable_receipt(
    obligation_id,
    LlvmCtSmt,
    target_path,
    sha256_utf8_hex(c_source),
    "llvm_ir_relational_ct_kernel_model",
    "native clang + `\{solver_name}` unavailable on non-native target",
    "1970-01-01T00:00:00Z",
  )
}

///|
pub fn run_ll_file_ct_verification(
  obligation_id : String,
  target_path : String,
  _repo_root : String,
  _fn_name : String,
  _secret_param_indices : Array[Int],
  property_kind : String,
  solver_name : String,
  _paths : ToolPaths,
) -> ImplProofReceipt {
  tool_unavailable_receipt(
    obligation_id,
    LlvmCtSmt,
    target_path,
    "",
    property_kind,
    "native LLVM-IR file verification + `\{solver_name}` unavailable on non-native target",
    "1970-01-01T00:00:00Z",
  )
}

///|
pub fn run_rust_file_ct_verification(
  obligation_id : String,
  target_path : String,
  _repo_root : String,
  _fn_name : String,
  _secret_param_indices : Array[Int],
  property_kind : String,
  solver_name : String,
  _paths : ToolPaths,
) -> ImplProofReceipt {
  tool_unavailable_receipt(
    obligation_id,
    LlvmCtSmt,
    target_path,
    "",
    property_kind,
    "native rustc + `\{solver_name}` unavailable on non-native target",
    "1970-01-01T00:00:00Z",
  )
}

///|
pub fn run_rust_ct_verification(
  obligation_id : String,
  rs_source : String,
  target_path : String,
  _fn_name : String,
  _secret_param_indices : Array[Int],
  solver_name : String,
  _paths : ToolPaths,
) -> ImplProofReceipt {
  tool_unavailable_receipt(
    obligation_id,
    LlvmCtSmt,
    target_path,
    sha256_utf8_hex(rs_source),
    "llvm_ir_relational_ct_kernel_model",
    "native rustc + `\{solver_name}` unavailable on non-native target",
    "1970-01-01T00:00:00Z",
  )
}

///|
pub fn run_llvm_ct_file_verification(
  obligation_id : String,
  target_path : String,
  _repo_root : String,
  _fn_name : String,
  _secret_param_indices : Array[Int],
  property_kind : String,
  solver_name : String,
  _paths : ToolPaths,
) -> ImplProofReceipt {
  tool_unavailable_receipt(
    obligation_id,
    LlvmCtSmt,
    target_path,
    "",
    property_kind,
    "native LLVM-IR CT verification + `\{solver_name}` unavailable on non-native target",
    "1970-01-01T00:00:00Z",
  )
}

///|
pub fn run_external_backend(
  obligation_id : String,
  backend : ImplProofBackend,
  target_path : String,
  target_content : String,
  _entry_fn : String,
  _extra_args : Array[String],
  _paths : ToolPaths,
) -> ImplProofReceipt {
  let spec = external_tool_spec(backend)
  tool_unavailable_receipt(
    obligation_id,
    backend,
    target_path,
    sha256_utf8_hex(target_content),
    spec.property_kind,
    "native external tool `\{spec.default_binary}` unavailable on non-native target",
    "1970-01-01T00:00:00Z",
  )
}

///|
pub fn current_utc_timestamp_iso8601() -> String {
  "1970-01-01T00:00:00Z"
}

///|
pub fn write_text_file_host(_path : String, _content : String) -> Result[Unit, String] {
  Err("native file write unavailable on non-native target")
}

///|
pub fn read_text_file_host(_path : String) -> Result[String, String] {
  Err("native file read unavailable on non-native target")
}

///|
pub fn write_stderr_line(_msg : String) -> Unit {
  ()
}

///|
pub fn exit_process(_code : Int) -> Unit {
  ()
}

///|
pub fn default_work_dir(leaf : String) -> String {
  "/tmp/" + leaf
}

///|
pub fn default_tool_paths_host() -> ToolPaths {
  ToolPaths::default()
}

///|
pub fn probe_all_host_tools(paths : ToolPaths) -> Array[ToolProbeRecord] {
  [
    { tool: "lean", backend: LeanBvDecide, binary: paths.lean_bin, available: false, version: "" },
    { tool: "clang", backend: LlvmCtSmt, binary: paths.clang_bin, available: false, version: "" },
    { tool: "rustc", backend: LlvmCtSmt, binary: "rustc", available: false, version: "" },
    { tool: "z3", backend: LlvmCtSmt, binary: paths.z3_bin, available: false, version: "" },
    { tool: "cvc5", backend: LlvmCtSmt, binary: paths.cvc5_bin, available: false, version: "" },
    { tool: "cbmc", backend: Cbmc, binary: paths.cbmc_bin, available: false, version: "" },
    { tool: "binsec", backend: BinsecRel, binary: "binsec", available: false, version: "" },
    { tool: "cryptoline", backend: CryptoLine, binary: "cv", available: false, version: "" },
    { tool: "saw", backend: Saw, binary: "saw", available: false, version: "" },
    { tool: "bitwuzla", backend: Bitwuzla, binary: "bitwuzla", available: false, version: "" },
  ]
}

///|
pub fn run_silverfire_dogfood_bundle(
  paths : ToolPaths,
  _repo_root : String,
) -> ImplReceiptBundle {
  {
    schema_version: RECEIPT_BUNDLE_SCHEMA_V1,
    generated_utc: "1970-01-01T00:00:00Z",
    manifest_sha256: "",
    shipped_symbols_covered: [],
    tool_probes: probe_all_host_tools(paths),
    positive_proofs: [],
    negative_controls: [],
    external_backend_probes: [],
  }
}

///|
pub fn run_manifest_bundle(
  _manifest : ReleaseManifest,
  _manifest_sha256 : String,
  _paths : ToolPaths,
  _repo_root : String,
) -> Result[ImplReceiptBundle, String] {
  Err("run_manifest_bundle requires native target")
}

///|
pub fn execute_quint_plugin_live(
  _cfg : QuintPluginConfig,
  _req : BackendRequest,
) -> QuintPhaseOutcome {
  {
    typecheck_step: None,
    invariant_steps: [],
    witness_steps: [],
    mutant_steps: [],
    invariants_checked: 0,
    invariants_passed: 0,
    invariant_counterexample: None,
    witnesses_checked: 0,
    witnesses_reached: 0,
    mutants_checked: 0,
    mutants_killed: 0,
    timed_out: false,
    tool_error: Some("native Quint subprocess execution unavailable on non-native target"),
    exit_code: 127,
    started_at: "1970-01-01T00:00:00Z",
    finished_at: "1970-01-01T00:00:00Z",
    host: "nonnative",
  }
}

///|
pub fn QuintBackendPlugin::new_live(
  tool_id~ : String,
  config~ : QuintPluginConfig,
  declared_max? : LatticeLevel = LatticeLevel::TierL1,
  plugin_version? : String = "1.0.0",
) -> QuintBackendPlugin {
  QuintBackendPlugin::new(
    tool_id~,
    config~,
    declared_max~,
    plugin_version~,
    executor=execute_quint_plugin_live,
  )
}

///|
pub fn resolve_live_git_workspace_host(
  _path_hint : String,
) -> Result[LiveGitWorkspaceState, String] {
  Err("native git workspace resolution unavailable on non-native target")
}

///|
pub fn resolve_and_validate_prove_all_git_workspace_host(
  _model_path : String,
  _mutant_paths : Array[String],
  repo_hint? : String = "",
) -> Result[LiveGitWorkspaceState, String] {
  ignore(repo_hint)
  Err("native git workspace resolution unavailable on non-native target")
}
