///|
/// Compiled MoonBit JS ES-module bridge (`hoskinson/jenevelle/v5_browser/bridge`)
/// for the real integrated Jenevelle v5 candidate (`N10-B2` / R1 Remediation).
/// Compiles cleanly across `js`, `native`, and `wasm-gc` (`V5-R1-H05`),
/// serves strictly in the deferred compiled-payload category, never fabricates
/// runtime GPU observations (`V5-R1-H02`), and requires separate ledger-derived
/// `expected_scope`, `observed_scope`, `expected_receipt_path`, `receipt_path`,
/// `declared_receipt_sha256`, and byte-rehashed `rehashed_receipt_sha256`
/// (`V5-R1-C01`).

///|
#export_name("v5_strict_csp_policy")
pub fn v5_strict_csp_policy() -> String {
  @v5b.V5_STRICT_CSP_POLICY
}

///|
fn format_assembled_candidate_json(
  res : Result[@v5r.AssembledV5Candidate, String],
) -> String {
  match res {
    Err(reason) => "{\"ok\":false,\"error\":\"" + reason + "\"}"
    Ok(c) =>
      "{\"ok\":true,\"backend\":\"" +
      c.backend_target.label() +
      "\",\"material_digest_sha256\":\"" +
      c.material_digest_sha256 +
      "\",\"material_ubo_bytes\":" +
      c.material_ubo_bytes.to_string() +
      ",\"fragment_unit_count\":" +
      c.fragment_unit_count.to_string() +
      ",\"upload_arena_bytes_used\":" +
      c.upload_arena_bytes_used.to_string() +
      ",\"selected_light_count\":" +
      c.selected_light_count.to_string() +
      ",\"environment_mode\":\"" +
      c.environment_mode +
      "\",\"post_pass_count\":" +
      c.post_pass_count.to_string() +
      ",\"lookdev_fixture_count\":" +
      c.lookdev_fixture_count.to_string() +
      ",\"hardware_evidence_class\":\"" +
      c.hardware_evidence_class +
      "\",\"opaque_draw_count\":" +
      c.opaque_draw_count.to_string() +
      ",\"blend_draw_count\":" +
      c.blend_draw_count.to_string() +
      "}"
  }
}

///|
/// Pure frame planner across all 10 integrated MoonBit v5 packages.
/// `V5-R1-H02`: passes `RuntimeExecutionObservation::unobserved()`, so
/// `hardware_evidence_class` honestly remains `"unknown"` without live browser
/// context acquisition and pixel readback.
#export_name("v5_assemble_candidate_json")
pub fn v5_assemble_candidate_json(
  backend : String,
  tree : String,
  scene_revision : String,
  artifact_sha256 : String,
  profile_sha256 : String,
  generation : Int,
) -> String {
  let frame : @v5r.FrameInput = {
    tree,
    scene_revision,
    artifact_sha256,
    clip: "walk_cycle_01",
    rational_sample: { num: 0, den: 24 },
    scene_ticket: 1,
    renderer_generation: generation,
    profile_sha256,
  }
  let target : @v5r.CandidateBackendTarget = match backend {
    "webgpu" => @v5r.CandidateWebGpu
    _ => @v5r.CandidateWebGl2
  }
  format_assembled_candidate_json(
    @v5r.assemble_v5_candidate_frame(
      frame,
      target,
      None,
      @v5r.default_candidate_lights(),
      @v5r.default_candidate_coverage_requests(),
      4096,
    ),
  )
}

///|
/// Frame planner + runtime hardware classification driven strictly by ACTUAL
/// browser/native context acquisition and live pixel readback (`V5-R1-H02`).
/// `webgpu_is_fallback_code`: `-1` = None, `0` = Some(false), `1` = Some(true).
#export_name("v5_classify_runtime_observation_json")
pub fn v5_classify_runtime_observation_json(
  backend : String,
  tree : String,
  scene_revision : String,
  artifact_sha256 : String,
  profile_sha256 : String,
  generation : Int,
  execution_id : String,
  webgl2_context_acquired : Bool,
  webgl2_live_pixels_verified : Bool,
  webgl2_renderer_string : String,
  webgpu_adapter_present : Bool,
  webgpu_is_fallback_code : Int,
  webgpu_vendor : String,
  webgpu_architecture : String,
  webgpu_native_submit_verified : Bool,
  host_graphics_corroborated : Bool,
) -> String {
  let frame : @v5r.FrameInput = {
    tree,
    scene_revision,
    artifact_sha256,
    clip: "walk_cycle_01",
    rational_sample: { num: 0, den: 24 },
    scene_ticket: 1,
    renderer_generation: generation,
    profile_sha256,
  }
  let target : @v5r.CandidateBackendTarget = match backend {
    "webgpu" => @v5r.CandidateWebGpu
    _ => @v5r.CandidateWebGl2
  }
  let fallback_opt : Bool? = if webgpu_is_fallback_code == 0 {
    Some(false)
  } else if webgpu_is_fallback_code == 1 {
    Some(true)
  } else {
    None
  }
  let obs : @v5r.RuntimeExecutionObservation = {
    execution_id,
    webgpu_adapter_present,
    webgpu_is_fallback_adapter: fallback_opt,
    webgpu_vendor,
    webgpu_architecture,
    webgpu_device: "",
    webgpu_description: "",
    webgpu_native_submit_verified,
    webgl2_context_acquired,
    webgl2_live_pixels_verified,
    webgl2_renderer_string,
    host_graphics_corroborated,
    webgpu_explicitly_unsupported: false,
  }
  format_assembled_candidate_json(
    @v5r.assemble_v5_candidate_frame(
      frame,
      target,
      None,
      @v5r.default_candidate_lights(),
      @v5r.default_candidate_coverage_requests(),
      4096,
      runtime_obs=obs,
    ),
  )
}

///|
fn format_evidence_error_reason(err : @v5r.EvidenceGateError) -> String {
  match err {
    @v5r.EmptyRequirementId => "empty_requirement_id"
    @v5r.EmptyReceiptPath => "empty_or_invalid_receipt_path"
    @v5r.InvalidReceiptSha256(_) => "invalid_receipt_sha256"
    @v5r.RequirementIdMismatch(..) => "requirement_id_mismatch"
    @v5r.DuplicateRequirementId(_) => "duplicate_requirement_id"
    @v5r.MissingLedgerRequirement(_) => "missing_ledger_requirement"
    @v5r.UnexpectedRequirementId(_) => "unexpected_requirement_id"
    @v5r.ReceiptPathMismatch(..) => "receipt_path_mismatch"
    @v5r.ReceiptDigestMismatch(..) => "receipt_digest_mismatch"
    @v5r.KernelAttachmentRefused(reason~, ..) => reason
  }
}

///|
/// Byte-bound, requirement-level, ledger-scope-verified evidence admission
/// (`SWB5-127`, `V5-R1-C01`, `V5-R2-C01`).
/// Takes SEPARATE `requirement_id` (from ledger) and `observed_requirement_id`
/// (parsed from inside the receipt row), SEPARATE `expected_scope_str` (from
/// `obligations_v5.mars`) and `observed_scope_str` (from receipt row), real
/// canonical `expected_receipt_path` and `receipt_path`, and BOTH
/// `declared_receipt_sha256` and independently `rehashed_receipt_sha256`.
#export_name("v5_admit_evidence_json")
pub fn v5_admit_evidence_json(
  requirement_id : String,
  observed_requirement_id : String,
  candidate_tree : String,
  receipt_tree : String,
  expected_scope_str : String,
  observed_scope_str : String,
  observed_verdict_str : String,
  claimed_verdict_str : String,
  observed_tier_str : String,
  claimed_tier_str : String,
  expected_receipt_path : String,
  receipt_path : String,
  declared_receipt_sha256 : String,
  rehashed_receipt_sha256 : String,
) -> String {
  let exp_scope = match @v5r.EvidenceScope::parse(expected_scope_str) {
    None => return "{\"ok\":false,\"reason\":\"invalid_expected_scope\"}"
    Some(s) => s
  }
  let obs_scope = match @v5r.EvidenceScope::parse(observed_scope_str) {
    None => return "{\"ok\":false,\"reason\":\"invalid_observed_scope\"}"
    Some(s) => s
  }
  let obs_v = match @v5r.EvidenceVerdict::parse(observed_verdict_str) {
    None => return "{\"ok\":false,\"reason\":\"invalid_observed_verdict\"}"
    Some(v) => v
  }
  let clm_v = match @v5r.EvidenceVerdict::parse(claimed_verdict_str) {
    None => return "{\"ok\":false,\"reason\":\"invalid_claimed_verdict\"}"
    Some(v) => v
  }
  let obs_t = match @v5r.EvidenceTier::parse(observed_tier_str) {
    None => return "{\"ok\":false,\"reason\":\"invalid_observed_tier\"}"
    Some(t) => t
  }
  let clm_t = match @v5r.EvidenceTier::parse(claimed_tier_str) {
    None => return "{\"ok\":false,\"reason\":\"invalid_claimed_tier\"}"
    Some(t) => t
  }
  let item : @v5r.VerifiedReceiptAttachment = {
    request: {
      requirement_id,
      candidate_tree,
      receipt_tree,
      expected_scope: exp_scope,
      receipt_scope: obs_scope,
      observed_verdict: obs_v,
      claimed_verdict: clm_v,
      observed_tier: obs_t,
      claimed_tier: clm_t,
      receipt_path,
      receipt_sha256: declared_receipt_sha256,
    },
    observed_requirement_id,
    expected_receipt_path,
    rehashed_receipt_sha256,
  }
  match @v5r.admit_verified_evidence_receipt(item) {
    Err(e) =>
      "{\"ok\":false,\"reason\":\"" + format_evidence_error_reason(e) + "\"}"
    Ok(rec) =>
      "{\"ok\":true,\"requirement_id\":\"" +
      rec.requirement_id +
      "\",\"scope\":\"" +
      rec.scope.label() +
      "\",\"verdict\":\"" +
      rec.verdict.label() +
      "\",\"tier\":\"" +
      rec.tier.label() +
      "\",\"receipt_path\":\"" +
      rec.receipt_path +
      "\",\"receipt_sha256\":\"" +
      rec.receipt_sha256 +
      "\"}"
  }
}

///|
fn json_field_string(
  obj : Map[String, Json],
  key : String,
) -> Result[String, String] {
  match obj.get(key) {
    Some(String(s)) => Ok(s)
    _ => Err("missing_or_non_string_field:" + key)
  }
}

///|
/// Compiled MoonBit release evidence assembler (`SWB5-127`, `V5-R1-C01`, `V5-R2-C01`).
/// Parses a JSON array of canonical required ledger requirement IDs and a JSON
/// array of requirement-level byte-verified candidate receipts, invoking
/// `@v5r.assemble_verified_release_evidence` to enforce ledger completeness,
/// uniqueness, per-row requirement ID match, independent canonical path match,
/// rehashed-digest match, tree match, ledger-vs-observed scope match, exact
/// 10-value verdict, and non-upgraded L0-L3 tier.
#export_name("v5_assemble_release_evidence_json")
pub fn v5_assemble_release_evidence_json(
  candidate_tree : String,
  required_ids_json : String,
  manifest_json : String,
) -> String {
  let parsed_req : Json = try @json.parse(required_ids_json) catch {
    _ => return "{\"ok\":false,\"reason\":\"invalid_required_ids_json\"}"
  }
  let req_arr = match parsed_req {
    Array(a) => a
    _ => return "{\"ok\":false,\"reason\":\"required_ids_not_json_array\"}"
  }
  let required_ids : Array[String] = []
  for i = 0; i < req_arr.length(); i = i + 1 {
    match req_arr[i] {
      String(s) => required_ids.push(s)
      _ => return "{\"ok\":false,\"reason\":\"required_id_not_string\"}"
    }
  }
  let parsed : Json = try @json.parse(manifest_json) catch {
    _ => return "{\"ok\":false,\"reason\":\"invalid_manifest_json\"}"
  }
  let arr = match parsed {
    Array(a) => a
    _ => return "{\"ok\":false,\"reason\":\"manifest_not_json_array\"}"
  }
  let items : Array[@v5r.VerifiedReceiptAttachment] = []
  for i = 0; i < arr.length(); i = i + 1 {
    let obj = match arr[i] {
      Object(m) => m
      _ => return "{\"ok\":false,\"reason\":\"manifest_entry_not_object\"}"
    }
    let requirement_id = match json_field_string(obj, "requirement_id") {
      Err(e) => return "{\"ok\":false,\"reason\":\"" + e + "\"}"
      Ok(v) => v
    }
    let observed_requirement_id = match
      json_field_string(obj, "observed_requirement_id") {
      Err(e) => return "{\"ok\":false,\"reason\":\"" + e + "\"}"
      Ok(v) => v
    }
    let receipt_tree = match json_field_string(obj, "receipt_tree") {
      Err(e) => return "{\"ok\":false,\"reason\":\"" + e + "\"}"
      Ok(v) => v
    }
    let exp_scope_str = match json_field_string(obj, "expected_scope") {
      Err(e) => return "{\"ok\":false,\"reason\":\"" + e + "\"}"
      Ok(v) => v
    }
    let obs_scope_str = match json_field_string(obj, "observed_scope") {
      Err(e) => return "{\"ok\":false,\"reason\":\"" + e + "\"}"
      Ok(v) => v
    }
    let obs_verdict_str = match json_field_string(obj, "observed_verdict") {
      Err(e) => return "{\"ok\":false,\"reason\":\"" + e + "\"}"
      Ok(v) => v
    }
    let clm_verdict_str = match json_field_string(obj, "claimed_verdict") {
      Err(e) => return "{\"ok\":false,\"reason\":\"" + e + "\"}"
      Ok(v) => v
    }
    let obs_tier_str = match json_field_string(obj, "observed_tier") {
      Err(e) => return "{\"ok\":false,\"reason\":\"" + e + "\"}"
      Ok(v) => v
    }
    let clm_tier_str = match json_field_string(obj, "claimed_tier") {
      Err(e) => return "{\"ok\":false,\"reason\":\"" + e + "\"}"
      Ok(v) => v
    }
    let expected_receipt_path = match
      json_field_string(obj, "expected_receipt_path") {
      Err(e) => return "{\"ok\":false,\"reason\":\"" + e + "\"}"
      Ok(v) => v
    }
    let receipt_path = match json_field_string(obj, "receipt_path") {
      Err(e) => return "{\"ok\":false,\"reason\":\"" + e + "\"}"
      Ok(v) => v
    }
    let declared_sha = match json_field_string(obj, "declared_receipt_sha256") {
      Err(e) => return "{\"ok\":false,\"reason\":\"" + e + "\"}"
      Ok(v) => v
    }
    let rehashed_sha = match json_field_string(obj, "rehashed_receipt_sha256") {
      Err(e) => return "{\"ok\":false,\"reason\":\"" + e + "\"}"
      Ok(v) => v
    }
    let exp_scope = match @v5r.EvidenceScope::parse(exp_scope_str) {
      None => return "{\"ok\":false,\"reason\":\"invalid_expected_scope\"}"
      Some(s) => s
    }
    let obs_scope = match @v5r.EvidenceScope::parse(obs_scope_str) {
      None => return "{\"ok\":false,\"reason\":\"invalid_observed_scope\"}"
      Some(s) => s
    }
    let obs_v = match @v5r.EvidenceVerdict::parse(obs_verdict_str) {
      None => return "{\"ok\":false,\"reason\":\"invalid_observed_verdict\"}"
      Some(v) => v
    }
    let clm_v = match @v5r.EvidenceVerdict::parse(clm_verdict_str) {
      None => return "{\"ok\":false,\"reason\":\"invalid_claimed_verdict\"}"
      Some(v) => v
    }
    let obs_t = match @v5r.EvidenceTier::parse(obs_tier_str) {
      None => return "{\"ok\":false,\"reason\":\"invalid_observed_tier\"}"
      Some(t) => t
    }
    let clm_t = match @v5r.EvidenceTier::parse(clm_tier_str) {
      None => return "{\"ok\":false,\"reason\":\"invalid_claimed_tier\"}"
      Some(t) => t
    }
    items.push({
      request: {
        requirement_id,
        candidate_tree,
        receipt_tree,
        expected_scope: exp_scope,
        receipt_scope: obs_scope,
        observed_verdict: obs_v,
        claimed_verdict: clm_v,
        observed_tier: obs_t,
        claimed_tier: clm_t,
        receipt_path,
        receipt_sha256: declared_sha,
      },
      observed_requirement_id,
      expected_receipt_path,
      rehashed_receipt_sha256: rehashed_sha,
    })
  }
  match
    @v5r.assemble_verified_release_evidence(candidate_tree, required_ids, items) {
    Err(e) =>
      "{\"ok\":false,\"reason\":\"" + format_evidence_error_reason(e) + "\"}"
    Ok(admitted) =>
      "{\"ok\":true,\"admitted_count\":" +
      admitted.length().to_string() +
      ",\"required_count\":" +
      required_ids.length().to_string() +
      ",\"candidate_tree\":\"" +
      candidate_tree +
      "\"}"
  }
}
