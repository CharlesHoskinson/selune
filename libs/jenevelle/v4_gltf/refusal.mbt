///|
/// Structured static refusal presentation model (`SWB4-048`).
/// Produces typed refusal diagnostics (requirement code, exact 10-value verdict
/// `failed`/`counterexample`, offending subject, concrete recovery action) and
/// renders safe HTML/ARIA + viewport + workbench summaries while preserving the
/// last accepted static checkpoint.

///|
fn escape_html_text(raw : String) -> String {
  let sb = StringBuilder()
  for i = 0; i < raw.length(); i = i + 1 {
    let ch = raw[i]
    if ch == '&' {
      sb.write_string("&amp;")
    } else if ch == '<' {
      sb.write_string("&lt;")
    } else if ch == '>' {
      sb.write_string("&gt;")
    } else if ch == '"' {
      sb.write_string("&quot;")
    } else if ch == '\'' {
      sb.write_string("&#39;")
    } else {
      sb.write_char(Int::unsafe_to_char(ch.to_int()))
    }
  }
  sb.to_string()
}

///|
/// Maps a typed `V4GlbError` into a canonical `V4RefusalDiagnostic` with exact
/// requirement ID, exact 10-value verdict (`failed` or `counterexample`),
/// offending subject, and actionable recovery instruction (`SWB4-048`).
pub fn classify_refusal(
  err : V4GlbError,
  is_mutant_probe? : Bool = false,
) -> V4RefusalDiagnostic {
  let verdict = if is_mutant_probe {
    V4EvidenceVerdict::Counterexample
  } else {
    V4EvidenceVerdict::Failed
  }
  match err {
    TruncatedHeader(n) =>
      {
        requirement_id: "SWB4-041",
        verdict,
        error: err,
        reason: "GLB header truncated at \{n} bytes (minimum 12)",
        offending_subject: "glb.header(\{n}B)",
        recovery_action: "Retain active checkpoint and re-export complete GLB 2.0 binary",
        aria_live: "assertive",
      }
    BadMagic(m) =>
      {
        requirement_id: "SWB4-041",
        verdict,
        error: err,
        reason: "GLB magic \{m} does not equal 0x46546C67 ('glTF')",
        offending_subject: "glb.magic(\{m})",
        recovery_action: "Retain active checkpoint and supply a valid GLB 2.0 file",
        aria_live: "assertive",
      }
    UnsupportedVersion(v) =>
      {
        requirement_id: "SWB4-041",
        verdict,
        error: err,
        reason: "GLB format version \{v} is unsupported (required version 2)",
        offending_subject: "glb.version(\{v})",
        recovery_action: "Retain active checkpoint and export asset as glTF/GLB 2.0",
        aria_live: "assertive",
      }
    LengthMismatch(declared~, actual~) =>
      {
        requirement_id: "SWB4-041",
        verdict,
        error: err,
        reason: "GLB declared total length \{declared} differs from payload byte length \{actual}",
        offending_subject: "glb.length(\{declared}!=\{actual})",
        recovery_action: "Retain active checkpoint and re-download or re-publish uncorrupted GLB",
        aria_live: "assertive",
      }
    BadAlignment(n) =>
      {
        requirement_id: "SWB4-041",
        verdict,
        error: err,
        reason: "GLB chunk or envelope length \{n} violates 4-byte alignment",
        offending_subject: "glb.alignment(\{n})",
        recovery_action: "Retain active checkpoint and pad GLB chunks to 4-byte boundaries",
        aria_live: "assertive",
      }
    TruncatedChunk(off) =>
      {
        requirement_id: "SWB4-041",
        verdict,
        error: err,
        reason: "GLB chunk truncated at byte offset \{off}",
        offending_subject: "glb.chunk@\{off}",
        recovery_action: "Retain active checkpoint and re-fetch full GLB artifact",
        aria_live: "assertive",
      }
    BadChunkOrder(msg) =>
      {
        requirement_id: "SWB4-041",
        verdict,
        error: err,
        reason: "Invalid GLB chunk order: \{msg}",
        offending_subject: msg,
        recovery_action: "Retain active checkpoint and emit JSON chunk followed by optional BIN chunk",
        aria_live: "assertive",
      }
    DuplicateChunk(kind) =>
      {
        requirement_id: "SWB4-041",
        verdict,
        error: err,
        reason: "Duplicate GLB \{kind} chunk rejected before allocation",
        offending_subject: "chunk.\{kind}",
        recovery_action: "Retain active checkpoint and remove duplicate \{kind} chunks",
        aria_live: "assertive",
      }
    InvalidPadding(msg) =>
      {
        requirement_id: "SWB4-041",
        verdict,
        error: err,
        reason: "Invalid GLB chunk padding: \{msg}",
        offending_subject: msg,
        recovery_action: "Retain active checkpoint and pad JSON with 0x20 and BIN with 0x00",
        aria_live: "assertive",
      }
    InvalidJson(msg) =>
      {
        requirement_id: "SWB4-041",
        verdict,
        error: err,
        reason: "Invalid GLB JSON chunk: \{msg}",
        offending_subject: msg,
        recovery_action: "Retain active checkpoint and run Khronos glTF validator before publishing",
        aria_live: "assertive",
      }
    ExternalBuffer(msg) =>
      {
        requirement_id: "SWB4-043",
        verdict,
        error: err,
        reason: "External or non-embedded buffer rejected: \{msg}",
        offending_subject: msg,
        recovery_action: "Retain active checkpoint and pack all buffers into a self-contained GLB",
        aria_live: "assertive",
      }
    OutOfBounds(msg) =>
      {
        requirement_id: "SWB4-042",
        verdict,
        error: err,
        reason: "Accessor or bufferView out of bounds: \{msg}",
        offending_subject: msg,
        recovery_action: "Retain active checkpoint and fix bufferView/accessor byte spans",
        aria_live: "assertive",
      }
    ArithmeticOverflow(msg) =>
      {
        requirement_id: "SWB4-042",
        verdict,
        error: err,
        reason: "Accessor span arithmetic overflow or overrun: \{msg}",
        offending_subject: msg,
        recovery_action: "Retain active checkpoint and bound accessor count, offset, and stride within view",
        aria_live: "assertive",
      }
    BadAccessorAlignment(msg) =>
      {
        requirement_id: "SWB4-042",
        verdict,
        error: err,
        reason: "Accessor alignment violation: \{msg}",
        offending_subject: msg,
        recovery_action: "Retain active checkpoint and align accessor offsets and strides to component size",
        aria_live: "assertive",
      }
    BadAttributeFormat(msg) =>
      {
        requirement_id: "SWB4-043",
        verdict,
        error: err,
        reason: "Unsupported attribute format: \{msg}",
        offending_subject: msg,
        recovery_action: "Retain active checkpoint and export core profile attribute formats",
        aria_live: "assertive",
      }
    NonFiniteFloat(msg) =>
      {
        requirement_id: "SWB4-043",
        verdict,
        error: err,
        reason: "Non-finite IEEE-754 float rejected: \{msg}",
        offending_subject: msg,
        recovery_action: "Retain active checkpoint and sanitize NaN/Inf values before export",
        aria_live: "assertive",
      }
    IndexOutOfRange(index~, vertex_count~) =>
      {
        requirement_id: "SWB4-043",
        verdict,
        error: err,
        reason: "Triangle index \{index} out of range for \{vertex_count} vertices",
        offending_subject: "index(\{index}>=\{vertex_count})",
        recovery_action: "Retain active checkpoint and repair mesh index buffer",
        aria_live: "assertive",
      }
    InvalidNodeHierarchy(msg) =>
      {
        requirement_id: "SWB4-043",
        verdict,
        error: err,
        reason: "Invalid node hierarchy: \{msg}",
        offending_subject: msg,
        recovery_action: "Retain active checkpoint and ensure acyclic single-parent node tree",
        aria_live: "assertive",
      }
    InvalidTransform(msg) =>
      {
        requirement_id: "SWB4-043",
        verdict,
        error: err,
        reason: "Invalid node TRS transform: \{msg}",
        offending_subject: msg,
        recovery_action: "Retain active checkpoint and normalize TRS rotation quaternions",
        aria_live: "assertive",
      }
    UnsupportedSkinLayout(msg) =>
      {
        requirement_id: "SWB4-043",
        verdict,
        error: err,
        reason: "Unsupported skin layout: \{msg}",
        offending_subject: msg,
        recovery_action: "Retain active checkpoint and limit skinning to 4 core influences",
        aria_live: "assertive",
      }
    InverseBindCountMismatch(expected~, actual~) =>
      {
        requirement_id: "SWB4-043",
        verdict,
        error: err,
        reason: "inverseBindMatrices count \{actual} does not match joint count \{expected}",
        offending_subject: "inverseBindMatrices(\{actual}!=\{expected})",
        recovery_action: "Retain active checkpoint and re-export matching inverse bind matrices",
        aria_live: "assertive",
      }
    JointIndexOutOfRange(joint_slot~, joint_count~) =>
      {
        requirement_id: "SWB4-043",
        verdict,
        error: err,
        reason: "Joint index \{joint_slot} out of bounds for skin with \{joint_count} joints",
        offending_subject: "joint(\{joint_slot}>=\{joint_count})",
        recovery_action: "Retain active checkpoint and clamp vertex joint indices to skin joints",
        aria_live: "assertive",
      }
    InvalidSkinWeights(msg) =>
      {
        requirement_id: "SWB4-043",
        verdict,
        error: err,
        reason: "Invalid skin weights: \{msg}",
        offending_subject: msg,
        recovery_action: "Retain active checkpoint and normalize skin weights to sum to 1.0",
        aria_live: "assertive",
      }
    InvalidMorphTarget(msg) =>
      {
        requirement_id: "SWB4-043",
        verdict,
        error: err,
        reason: "Invalid morph target: \{msg}",
        offending_subject: msg,
        recovery_action: "Retain active checkpoint and align morph target deltas with vertex count",
        aria_live: "assertive",
      }
    InvalidClipIdentity(msg) =>
      {
        requirement_id: "SWB4-043",
        verdict,
        error: err,
        reason: "Invalid animation clip identity: \{msg}",
        offending_subject: msg,
        recovery_action: "Retain active checkpoint and bind unique clip IDs in manifest and GLB",
        aria_live: "assertive",
      }
    InvalidAnimation(msg) =>
      {
        requirement_id: "SWB4-043",
        verdict,
        error: err,
        reason: "Invalid animation track: \{msg}",
        offending_subject: msg,
        recovery_action: "Retain active checkpoint and verify animation keyframe counts and timestamps",
        aria_live: "assertive",
      }
    UnsupportedProfileFeature(msg) =>
      {
        requirement_id: "SWB4-043",
        verdict,
        error: err,
        reason: "Feature outside core GLB 2.0 profile: \{msg}",
        offending_subject: msg,
        recovery_action: "Retain active checkpoint and export using the core GLB 2.0 profile",
        aria_live: "assertive",
      }
    UnsupportedRequiredExtension(ext) =>
      {
        requirement_id: "SWB4-044",
        verdict,
        error: err,
        reason: "Required glTF extension \{ext} is not enabled in the negotiated profile",
        offending_subject: ext,
        recovery_action: "Retain active checkpoint; re-export without \{ext} or activate an audited profile supporting \{ext}",
        aria_live: "assertive",
      }
    MeshoptDecodeFailed(msg) =>
      {
        requirement_id: "SWB4-044",
        verdict,
        error: err,
        reason: "EXT_meshopt_compression decode failed: \{msg}",
        offending_subject: "EXT_meshopt_compression:\{msg}",
        recovery_action: "Retain active checkpoint and re-compress with audited meshopt settings",
        aria_live: "assertive",
      }
    InvalidManifest(msg) =>
      {
        requirement_id: "SWB4-047",
        verdict,
        error: err,
        reason: "Invalid publication manifest: \{msg}",
        offending_subject: msg,
        recovery_action: "Retain active checkpoint and republish with validated manifest metadata",
        aria_live: "assertive",
      }
    DigestMismatch(expected~, actual~) =>
      {
        requirement_id: "SWB4-047",
        verdict,
        error: err,
        reason: "Asset SHA-256 digest mismatch: expected \{expected}, actual \{actual}",
        offending_subject: expected,
        recovery_action: "Retain active checkpoint and restore payload matching pinned manifest digest",
        aria_live: "assertive",
      }
    UnexpectedEagerLoad(msg) =>
      {
        requirement_id: "SWB4-045",
        verdict,
        error: err,
        reason: "Unrequested eager asset load detected: \{msg}",
        offending_subject: msg,
        recovery_action: "Defer secondary clips, contact sheets, and optional decoders until requested",
        aria_live: "assertive",
      }
    WorkerPoolSaturated(n) =>
      {
        requirement_id: "SWB4-046",
        verdict,
        error: err,
        reason: "Worker decode pool saturated with \{n} active jobs",
        offending_subject: "worker_pool(\{n}/4)",
        recovery_action: "Retain active checkpoint and retry decode after active worker settles",
        aria_live: "assertive",
      }
    StagingBoundsFailed(msg) =>
      {
        requirement_id: "SWB4-046",
        verdict,
        error: err,
        reason: "Worker staging boundary rejected buffer slice: \{msg}",
        offending_subject: msg,
        recovery_action: "Retain active checkpoint and resize or split asset payload within staging arena bounds",
        aria_live: "assertive",
      }
    StaleTicket(msg) =>
      {
        requirement_id: "SWB4-046",
        verdict,
        error: err,
        reason: "Stale or mismatched worker ticket rejected: \{msg}",
        offending_subject: msg,
        recovery_action: "Retain active checkpoint and await reply for current active ticket",
        aria_live: "assertive",
      }
  }
}

///|
/// Builds the static refusal presentation for HTML, viewport status, and Operate workbench
/// WITHOUT clearing `prior_checkpoint` (`SWB4-048`).
pub fn build_refusal_presentation(
  prior_checkpoint : V4StaticCheckpoint?,
  refusal : V4RefusalDiagnostic,
) -> V4AssetViewPresentation {
  let verdict_str = refusal.verdict.as_str()
  let ckpt_summary = match prior_checkpoint {
    Some(cp) =>
      "Retained checkpoint rev-\{cp.scene_revision} clip=\{cp.clip_id} digest=\{cp.artifact_digest} (\{cp.static_preview_label})"
    None => "No prior accepted checkpoint available"
  }
  let html = "<section class=\"selune-asset-refusal\" role=\"alert\" aria-live=\"\{escape_html_text(refusal.aria_live)}\" data-requirement=\"\{escape_html_text(refusal.requirement_id)}\" data-verdict=\"\{escape_html_text(verdict_str)}\">" +
    "<p class=\"selune-refusal-checkpoint\">\{escape_html_text(ckpt_summary)}</p>" +
    "<p class=\"selune-refusal-reason\">[\{escape_html_text(refusal.requirement_id)} / \{escape_html_text(verdict_str)}] \{escape_html_text(refusal.reason)}</p>" +
    "<p class=\"selune-refusal-recovery\">Recovery: \{escape_html_text(refusal.recovery_action)}</p>" +
    "</section>"
  let viewport = match prior_checkpoint {
    Some(cp) =>
      "STATIC CHECKPOINT rev-\{cp.scene_revision}:\{cp.clip_id} | REFUSED [\{refusal.requirement_id} \{verdict_str}] \{refusal.reason}"
    None =>
      "REFUSED [\{refusal.requirement_id} \{verdict_str}] \{refusal.reason}"
  }
  let workbench = "Requirement=\{refusal.requirement_id} Verdict=\{verdict_str} Subject=\{refusal.offending_subject} Reason=\{refusal.reason} Recovery=\{refusal.recovery_action} Checkpoint=\{ckpt_summary}"
  {
    checkpoint: prior_checkpoint,
    refusal: Some(refusal),
    html_status_region: html,
    viewport_status_line: viewport,
    workbench_detail: workbench,
    scene_cleared: false,
  }
}

///|
/// Negative-control helper (`SWB4-048`): constructs a broken refusal mutant that
/// clears the scene checkpoint and emits only a generic error string.
pub fn build_refusal_clear_and_generic_mutant() -> V4AssetViewPresentation {
  {
    checkpoint: None,
    refusal: None,
    html_status_region: "<div class=\"error\">Error loading asset</div>",
    viewport_status_line: "Error",
    workbench_detail: "Generic load failure",
    scene_cleared: true,
  }
}

///|
fn string_contains(haystack : String, needle : String) -> Bool {
  if needle.is_empty() {
    return true
  }
  if needle.length() > haystack.length() {
    return false
  }
  let limit = haystack.length() - needle.length()
  for i = 0; i <= limit; i = i + 1 {
    let mut matched = true
    for j = 0; j < needle.length(); j = j + 1 {
      if haystack[i + j] != needle[j] {
        matched = false
        break
      }
    }
    if matched {
      return true
    }
  }
  false
}

///|
/// Audits a static refusal presentation against `SWB4-048`, returning a list of
/// concrete defects (empty iff BOTH the prior static checkpoint AND the precise
/// typed refusal diagnostic are preserved in HTML and viewport status).
pub fn audit_refusal_presentation(
  prior_checkpoint : V4StaticCheckpoint,
  presentation : V4AssetViewPresentation,
  expected_requirement_id : String,
  expected_subject : String,
) -> Array[String] {
  let defects : Array[String] = []
  // 1. Detect loss of checkpoint
  if presentation.scene_cleared || presentation.checkpoint != Some(prior_checkpoint) {
    defects.push("checkpoint_lost: prior static checkpoint was cleared or altered")
  }
  if !string_contains(presentation.html_status_region, prior_checkpoint.clip_id) ||
    !string_contains(
      presentation.html_status_region,
      prior_checkpoint.artifact_digest,
    ) {
    defects.push("checkpoint_missing_from_html: HTML status omits retained checkpoint")
  }
  if !string_contains(presentation.viewport_status_line, prior_checkpoint.clip_id) {
    defects.push("checkpoint_missing_from_viewport: viewport status omits retained checkpoint")
  }
  // 2. Detect loss of diagnostic
  match presentation.refusal {
    None =>
      defects.push("diagnostic_lost: typed V4RefusalDiagnostic missing")
    Some(diag) => {
      if diag.requirement_id != expected_requirement_id {
        defects.push(
          "diagnostic_requirement_mismatch: got \{diag.requirement_id}, expected \{expected_requirement_id}",
        )
      }
      let verdict_ok = diag.verdict == V4EvidenceVerdict::Failed ||
        diag.verdict == V4EvidenceVerdict::Counterexample
      if !verdict_ok {
        defects.push("diagnostic_invalid_verdict: verdict must be failed or counterexample")
      }
      if !string_contains(diag.reason, expected_subject) &&
        !string_contains(diag.offending_subject, expected_subject) {
        defects.push(
          "diagnostic_generic: refusal does not name expected subject \{expected_subject}",
        )
      }
      if diag.recovery_action.is_empty() {
        defects.push("diagnostic_missing_recovery: recovery_action is empty")
      }
    }
  }
  if !string_contains(presentation.html_status_region, expected_requirement_id) ||
    !string_contains(presentation.html_status_region, expected_subject) {
    defects.push("diagnostic_missing_from_html: HTML status lacks precise refusal details")
  }
  if !string_contains(presentation.viewport_status_line, expected_requirement_id) ||
    !string_contains(presentation.viewport_status_line, expected_subject) {
    defects.push("diagnostic_missing_from_viewport: viewport status lacks precise refusal details")
  }
  defects
}
