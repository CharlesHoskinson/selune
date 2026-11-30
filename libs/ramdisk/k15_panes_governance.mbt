///|
/// K15 Governance, Pane/Model Control & Git/Disk Guards (`SRC-051`–`SRC-059`)
/// for Dreamscape (`hoskinson/agentic_ramdisk`).
///
/// Covers:
/// - SRC-051: Independent review, blind isolation, non-author fix confirmation,
///   council quorum (>=3 seats, >=2 model families), strict-value numeric synthesis,
///   infrastructure failure exclusion, and authenticated 2-0 cross-family exception.
/// - SRC-052: Dr Watt plan execution order & standing plan gates (blocks freeze/cut
///   on absent, stale, or failing Dr Watt, oracle, Preview, or standing workstream
///   gates even when omitted from a handwritten checklist).
/// - SRC-053: Durable `PaneRegistry` with stable pane_id + session incarnation,
///   alias drift detection, occupied owner-input & open-dialog blocking, and stale
///   swarm-board protection.
/// - SRC-054: Transactional per-target batch-start reconciliation with idempotent
///   operation IDs, startup-dialog flagging, and safe partial-start recovery.
/// - SRC-055: Model/effort footer drift guard (rejects Luna/unapproved drift before
///   dispatch and withholds acceptance of drifted output), quota stall & same-model
///   account switch control, and audited escalation after repeated audit loops.
/// - SRC-056: Swarm stall watchdog (>2 parked workers with unblocked work, 30-min
///   hung worker detection, 5-min heartbeat check, DONE-file vs idle-coordinator
///   completion rule) and measured-rate ETA calculator (typed insufficient-data).
/// - SRC-057: Trusted workspace & main-checkout protection (prevents stop-hook
///   clippy hazards in main checkouts; classifies untrusted headless CLI refusals
///   as retryable infrastructure failures without votes).
/// - SRC-058: Git, disk & worktree resource admission (disk-governor STOP, btrfs
///   metadata headroom, shared `CARGO_TARGET_DIR`, worktree cap <=20,
///   `GIT_NO_LAZY_FETCH=1`, lazy/partial-clone rejection, `systemd-run` caps).
/// - SRC-059: Referenced artifact retention (Cargo-pinned fork branches, private
///   refs, active cell leases, external job-body file references, unknown-ref
///   fail-closed denial) and audited graph relocation under stop/transfer fences.

// ============================================================================
// Private `k15g_` Helpers
// ============================================================================

///|
fn k15g_to_lower(s : String) -> String {
  let sb = StringBuilder()
  for c in s.to_array() {
    let code = c.to_int()
    if code >= 65 && code <= 90 {
      match (code + 32).to_char() {
        Some(lc) => sb.write_char(lc)
        None => sb.write_char(c)
      }
    } else {
      sb.write_char(c)
    }
  }
  sb.to_string()
}

///|
fn k15g_str_contains(haystack : String, needle : String) -> Bool {
  let h = haystack.to_array()
  let n = needle.to_array()
  if n.length() == 0 {
    return true
  }
  if n.length() > h.length() {
    return false
  }
  let limit = h.length() - n.length()
  for i = 0; i <= limit; i = i + 1 {
    let mut matched = true
    for j = 0; j < n.length(); j = j + 1 {
      if h[i + j] != n[j] {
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
fn k15g_str_contains_ci(haystack : String, needle : String) -> Bool {
  k15g_str_contains(k15g_to_lower(haystack), k15g_to_lower(needle))
}

///|
fn k15g_str_starts_with(s : String, prefix : String) -> Bool {
  let sc = s.to_array()
  let pc = prefix.to_array()
  if pc.length() > sc.length() {
    return false
  }
  for i = 0; i < pc.length(); i = i + 1 {
    if sc[i] != pc[i] {
      return false
    }
  }
  true
}

///|
fn k15g_normalize_path(path : String) -> String {
  let raw = path.to_array()
  if raw.length() == 0 {
    return ""
  }
  let is_abs = raw[0] == '/'
  let parts : Array[String] = []
  for seg in path.split("/") {
    let s = seg.to_owned()
    if s.length() == 0 || s == "." {
      continue
    }
    if s == ".." {
      if parts.length() > 0 && parts[parts.length() - 1] != ".." {
        let _ = parts.pop()
      } else if !is_abs {
        parts.push("..")
      }
    } else {
      parts.push(s)
    }
  }
  let sb = StringBuilder()
  if is_abs {
    sb.write_char('/')
  }
  for i = 0; i < parts.length(); i = i + 1 {
    if i > 0 {
      sb.write_char('/')
    }
    sb.write_string(parts[i])
  }
  sb.to_string()
}

///|
fn k15g_path_is_same_or_under(candidate : String, root : String) -> Bool {
  let nc = k15g_normalize_path(candidate)
  let nr = k15g_normalize_path(root)
  if nc.length() == 0 || nr.length() == 0 {
    return false
  }
  if nc == nr {
    return true
  }
  if nr == "/" {
    return k15g_str_starts_with(nc, "/")
  }
  k15g_str_starts_with(nc, nr + "/")
}

///|
fn k15g_array_contains_str(items : Array[String], target : String) -> Bool {
  for x in items {
    if x == target {
      return true
    }
  }
  false
}

///|
fn k15g_sort_strings(items : Array[String]) -> Array[String] {
  let out : Array[String] = []
  for x in items {
    out.push(x)
  }
  out.sort_by(fn(a, b) { a.compare(b) })
  out
}

///|
fn k15g_is_blank(s : String) -> Bool {
  for c in s.to_array() {
    if c != ' ' && c != '\t' && c != '\n' && c != '\r' {
      return false
    }
  }
  true
}

// ============================================================================
// SRC-051: Independent Review and Council Decisions
// ============================================================================

///|
#derive(Eq, Debug)
pub(all) enum ModelFamily {
  FamilyClaude
  FamilyCodexSol
  FamilyGeminiNeon
  FamilyGrok
  FamilyMuse
  FamilyOther(String)
}

///|
pub fn ModelFamily::label(self : ModelFamily) -> String {
  match self {
    FamilyClaude => "claude"
    FamilyCodexSol => "codex_sol"
    FamilyGeminiNeon => "gemini_neon"
    FamilyGrok => "grok"
    FamilyMuse => "muse"
    FamilyOther(name) => "other:" + k15g_to_lower(name)
  }
}

///|
#derive(Eq, Debug)
pub(all) enum CouncilVoteChoice {
  VoteApprove
  VoteReject
  VoteAbstain
}

///|
#derive(Eq, Debug)
pub(all) enum CouncilSeatStatus {
  SeatCompleted(
    choice~ : CouncilVoteChoice,
    numeric_value~ : Int64?,
    safety_min~ : Int64?,
    safety_max~ : Int64?,
    rationale_digest~ : String,
  )
  SeatInfraFailure(reason~ : String, retryable~ : Bool)
  SeatMissing(reason~ : String)
}

///|
#derive(Eq, Debug)
pub(all) struct CouncilSeatSubmission {
  seat_id : String
  family : ModelFamily
  prompt_digest : String
  isolated_before_submit : Bool
  status : CouncilSeatStatus
}

///|
#derive(Eq, Debug)
pub(all) enum StrictnessDirection {
  LowerIsStricter
  HigherIsStricter
}

///|
#derive(Eq, Debug)
pub(all) struct StandingTwoZeroException {
  rule_id : String
  source_digest : String
  authorized : Bool
}

///|
#derive(Eq, Debug)
pub(all) struct CouncilPolicy {
  expected_prompt_digest : String
  min_agreeing_seats : Int
  min_distinct_families : Int
  strictness : StrictnessDirection
  two_zero_exception : StandingTwoZeroException?
}

///|
pub fn default_k15_council_policy(
  expected_prompt_digest : String,
  strictness? : StrictnessDirection = LowerIsStricter,
  two_zero_exception? : StandingTwoZeroException? = None,
) -> CouncilPolicy {
  {
    expected_prompt_digest,
    min_agreeing_seats: 3,
    min_distinct_families: 2,
    strictness,
    two_zero_exception,
  }
}

///|
#derive(Eq, Debug)
pub(all) enum CouncilVerdict {
  CouncilBindingFinal(CouncilVoteChoice)
  CouncilProvisionalReversible(choice~ : CouncilVoteChoice, rule_id~ : String)
  CouncilNoQuorum(String)
  CouncilRejectedInvalid(String)
}

///|
#derive(Eq, Debug)
pub(all) struct CouncilEvaluation {
  verdict : CouncilVerdict
  prompt_digest : String
  agreeing_seats : Array[String]
  dissenting_seats : Array[String]
  abstained_seats : Array[String]
  distinct_agreeing_families : Int
  excluded_infra_failures : Array[String]
  retryable_seats : Array[String]
  missing_seats : Array[String]
  rejected_submissions : Array[String]
  selected_numeric_value : Int64?
  reversible_only : Bool
  followup_required : Bool
  reasons : Array[String]
}

///|
fn k15g_distinct_family_count(families : Array[String]) -> Int {
  let seen : Map[String, Bool] = Map([])
  for f in families {
    seen[f] = true
  }
  seen.length()
}

///|
fn k15g_synthesize_strict_numeric(
  values : Array[Int64],
  bounds : Array[(Int64?, Int64?)],
  direction : StrictnessDirection,
) -> Result[Int64?, String] {
  if values.length() == 0 {
    return Ok(None)
  }
  let mut selected = values[0]
  for i = 1; i < values.length(); i = i + 1 {
    let v = values[i]
    match direction {
      LowerIsStricter => if v < selected { selected = v }
      HigherIsStricter => if v > selected { selected = v }
    }
  }
  // Verify the chosen value satisfies every agreeing seat's recorded safety bounds.
  for b in bounds {
    match b.0 {
      Some(lo) =>
        if selected < lo {
          return Err(
            "strict numeric value " +
            selected.to_string() +
            " violates seat safety_min " +
            lo.to_string(),
          )
        }
      None => ()
    }
    match b.1 {
      Some(hi) =>
        if selected > hi {
          return Err(
            "strict numeric value " +
            selected.to_string() +
            " violates seat safety_max " +
            hi.to_string(),
          )
        }
      None => ()
    }
  }
  Ok(Some(selected))
}

///|
/// SRC-051: Evaluates independent blinded council JSON votes bound to one
/// prompt digest. Excludes infrastructure failures from vote counts (marking
/// them retryable), enforces >=3 agreeing seats across >=2 distinct model
/// families for final binding decisions, synthesizes the strictest safe numeric
/// value, and supports an authenticated 2-0 cross-family provisional exception
/// restricted to reversible actions with mandatory follow-up.
pub fn evaluate_council_votes(
  policy : CouncilPolicy,
  submissions : Array[CouncilSeatSubmission],
) -> CouncilEvaluation {
  let reasons : Array[String] = []
  let rejected_submissions : Array[String] = []
  let excluded_infra_failures : Array[String] = []
  let retryable_seats : Array[String] = []
  let missing_seats : Array[String] = []

  if k15g_is_blank(policy.expected_prompt_digest) {
    reasons.push("expected_prompt_digest must be non-empty")
    return {
      verdict: CouncilRejectedInvalid("missing expected prompt digest"),
      prompt_digest: policy.expected_prompt_digest,
      agreeing_seats: [],
      dissenting_seats: [],
      abstained_seats: [],
      distinct_agreeing_families: 0,
      excluded_infra_failures,
      retryable_seats,
      missing_seats,
      rejected_submissions,
      selected_numeric_value: None,
      reversible_only: true,
      followup_required: true,
      reasons,
    }
  }
  if policy.min_agreeing_seats < 3 || policy.min_distinct_families < 2 {
    reasons.push("K15 standard council policy requires >=3 seats and >=2 families")
    return {
      verdict: CouncilRejectedInvalid("policy quorum below K15 floor"),
      prompt_digest: policy.expected_prompt_digest,
      agreeing_seats: [],
      dissenting_seats: [],
      abstained_seats: [],
      distinct_agreeing_families: 0,
      excluded_infra_failures,
      retryable_seats,
      missing_seats,
      rejected_submissions,
      selected_numeric_value: None,
      reversible_only: true,
      followup_required: true,
      reasons,
    }
  }

  let seen_seats : Map[String, Bool] = Map([])
  let approve_seats : Array[String] = []
  let approve_families : Array[String] = []
  let approve_nums : Array[Int64] = []
  let approve_bounds : Array[(Int64?, Int64?)] = []

  let reject_seats : Array[String] = []
  let reject_families : Array[String] = []
  let reject_nums : Array[Int64] = []
  let reject_bounds : Array[(Int64?, Int64?)] = []

  let abstained_seats : Array[String] = []

  for sub in submissions {
    if k15g_is_blank(sub.seat_id) {
      rejected_submissions.push("<blank_seat_id>")
      reasons.push("submission rejected: blank seat_id")
      continue
    }
    if seen_seats.contains(sub.seat_id) {
      rejected_submissions.push(sub.seat_id)
      reasons.push("duplicate seat submission rejected: " + sub.seat_id)
      continue
    }
    seen_seats[sub.seat_id] = true

    match sub.status {
      SeatInfraFailure(reason~, retryable~) => {
        excluded_infra_failures.push(sub.seat_id)
        if retryable {
          retryable_seats.push(sub.seat_id)
        }
        reasons.push(
          "infra failure excluded from votes for " + sub.seat_id + ": " + reason,
        )
      }
      SeatMissing(reason~) => {
        missing_seats.push(sub.seat_id)
        retryable_seats.push(sub.seat_id)
        reasons.push("missing seat " + sub.seat_id + ": " + reason)
      }
      SeatCompleted(
        choice~,
        numeric_value~,
        safety_min~,
        safety_max~,
        rationale_digest~,
      ) => {
        if !sub.isolated_before_submit {
          rejected_submissions.push(sub.seat_id)
          reasons.push(
            "blind isolation violated by seat " + sub.seat_id,
          )
          continue
        }
        if !constant_time_eq_str(
            sub.prompt_digest,
            policy.expected_prompt_digest,
          ) {
          rejected_submissions.push(sub.seat_id)
          reasons.push("prompt digest mismatch for seat " + sub.seat_id)
          continue
        }
        if k15g_is_blank(rationale_digest) {
          rejected_submissions.push(sub.seat_id)
          reasons.push("missing rationale_digest for seat " + sub.seat_id)
          continue
        }
        let fam_label = sub.family.label()
        match choice {
          VoteApprove => {
            approve_seats.push(sub.seat_id)
            approve_families.push(fam_label)
            match numeric_value {
              Some(v) => approve_nums.push(v)
              None => ()
            }
            approve_bounds.push((safety_min, safety_max))
          }
          VoteReject => {
            reject_seats.push(sub.seat_id)
            reject_families.push(fam_label)
            match numeric_value {
              Some(v) => reject_nums.push(v)
              None => ()
            }
            reject_bounds.push((safety_min, safety_max))
          }
          VoteAbstain => abstained_seats.push(sub.seat_id)
        }
      }
    }
  }

  let approve_fam_count = k15g_distinct_family_count(approve_families)
  let reject_fam_count = k15g_distinct_family_count(reject_families)

  // Determine winning side (Approve vs Reject). Ties have no quorum.
  let (
    leading_choice,
    agree_seats,
    dissent_seats,
    agree_fam_count,
    agree_nums,
    agree_bounds,
  ) = if approve_seats.length() > reject_seats.length() {
    (
      Some(VoteApprove),
      approve_seats,
      reject_seats,
      approve_fam_count,
      approve_nums,
      approve_bounds,
    )
  } else if reject_seats.length() > approve_seats.length() {
    (
      Some(VoteReject),
      reject_seats,
      approve_seats,
      reject_fam_count,
      reject_nums,
      reject_bounds,
    )
  } else {
    (None, approve_seats, reject_seats, 0, [], [])
  }

  match leading_choice {
    None => {
      reasons.push("no majority between approve and reject seats")
      {
        verdict: CouncilNoQuorum("tied or zero valid votes"),
        prompt_digest: policy.expected_prompt_digest,
        agreeing_seats: k15g_sort_strings(agree_seats),
        dissenting_seats: k15g_sort_strings(dissent_seats),
        abstained_seats: k15g_sort_strings(abstained_seats),
        distinct_agreeing_families: 0,
        excluded_infra_failures: k15g_sort_strings(excluded_infra_failures),
        retryable_seats: k15g_sort_strings(retryable_seats),
        missing_seats: k15g_sort_strings(missing_seats),
        rejected_submissions: k15g_sort_strings(rejected_submissions),
        selected_numeric_value: None,
        reversible_only: true,
        followup_required: retryable_seats.length() > 0 ||
        missing_seats.length() > 0,
        reasons,
      }
    }
    Some(winner) => {
      // Check standard binding quorum (>=3 seats, >=2 distinct families)
      if agree_seats.length() >= policy.min_agreeing_seats &&
        agree_fam_count >= policy.min_distinct_families {
        match
          k15g_synthesize_strict_numeric(
            agree_nums,
            agree_bounds,
            policy.strictness,
          ) {
          Err(err_msg) => {
            reasons.push(err_msg)
            {
              verdict: CouncilNoQuorum("numeric safety bounds incompatible"),
              prompt_digest: policy.expected_prompt_digest,
              agreeing_seats: k15g_sort_strings(agree_seats),
              dissenting_seats: k15g_sort_strings(dissent_seats),
              abstained_seats: k15g_sort_strings(abstained_seats),
              distinct_agreeing_families: agree_fam_count,
              excluded_infra_failures: k15g_sort_strings(
                excluded_infra_failures,
              ),
              retryable_seats: k15g_sort_strings(retryable_seats),
              missing_seats: k15g_sort_strings(missing_seats),
              rejected_submissions: k15g_sort_strings(rejected_submissions),
              selected_numeric_value: None,
              reversible_only: true,
              followup_required: true,
              reasons,
            }
          }
          Ok(sel_val) => {
            let followup = retryable_seats.length() > 0 ||
              missing_seats.length() > 0
            {
              verdict: CouncilBindingFinal(winner),
              prompt_digest: policy.expected_prompt_digest,
              agreeing_seats: k15g_sort_strings(agree_seats),
              dissenting_seats: k15g_sort_strings(dissent_seats),
              abstained_seats: k15g_sort_strings(abstained_seats),
              distinct_agreeing_families: agree_fam_count,
              excluded_infra_failures: k15g_sort_strings(
                excluded_infra_failures,
              ),
              retryable_seats: k15g_sort_strings(retryable_seats),
              missing_seats: k15g_sort_strings(missing_seats),
              rejected_submissions: k15g_sort_strings(rejected_submissions),
              selected_numeric_value: sel_val,
              reversible_only: false,
              followup_required: followup,
              reasons,
            }
          }
        }
      } else {
        // Check authenticated standing 2-0 cross-family exception (Owner ruling R2)
        let unavailable_seat = missing_seats.length() > 0 ||
          excluded_infra_failures.length() > 0
        match policy.two_zero_exception {
          Some(exc) =>
            if exc.authorized &&
              !k15g_is_blank(exc.rule_id) &&
              !k15g_is_blank(exc.source_digest) &&
              unavailable_seat &&
              agree_seats.length() == 2 &&
              dissent_seats.length() == 0 &&
              agree_fam_count >= 2 {
              match
                k15g_synthesize_strict_numeric(
                  agree_nums,
                  agree_bounds,
                  policy.strictness,
                ) {
                Err(err_msg) => {
                  reasons.push(err_msg)
                  {
                    verdict: CouncilNoQuorum(
                      "2-0 exception blocked: numeric safety bounds incompatible",
                    ),
                    prompt_digest: policy.expected_prompt_digest,
                    agreeing_seats: k15g_sort_strings(agree_seats),
                    dissenting_seats: k15g_sort_strings(dissent_seats),
                    abstained_seats: k15g_sort_strings(abstained_seats),
                    distinct_agreeing_families: agree_fam_count,
                    excluded_infra_failures: k15g_sort_strings(
                      excluded_infra_failures,
                    ),
                    retryable_seats: k15g_sort_strings(retryable_seats),
                    missing_seats: k15g_sort_strings(missing_seats),
                    rejected_submissions: k15g_sort_strings(
                      rejected_submissions,
                    ),
                    selected_numeric_value: None,
                    reversible_only: true,
                    followup_required: true,
                    reasons,
                  }
                }
                Ok(sel_val) => {
                  reasons.push(
                    "standing 2-0 cross-family exception applied under rule " +
                    exc.rule_id +
                    "; actions restricted to reversible until missing seat dissent reviewed",
                  )
                  {
                    verdict: CouncilProvisionalReversible(
                      choice=winner,
                      rule_id=exc.rule_id,
                    ),
                    prompt_digest: policy.expected_prompt_digest,
                    agreeing_seats: k15g_sort_strings(agree_seats),
                    dissenting_seats: k15g_sort_strings(dissent_seats),
                    abstained_seats: k15g_sort_strings(abstained_seats),
                    distinct_agreeing_families: agree_fam_count,
                    excluded_infra_failures: k15g_sort_strings(
                      excluded_infra_failures,
                    ),
                    retryable_seats: k15g_sort_strings(retryable_seats),
                    missing_seats: k15g_sort_strings(missing_seats),
                    rejected_submissions: k15g_sort_strings(
                      rejected_submissions,
                    ),
                    selected_numeric_value: sel_val,
                    reversible_only: true,
                    followup_required: true,
                    reasons,
                  }
                }
              }
            } else {
              reasons.push(
                "quorum not met (seats=" +
                agree_seats.length().to_string() +
                ", families=" +
                agree_fam_count.to_string() +
                ", dissent=" +
                dissent_seats.length().to_string() +
                ")",
              )
              {
                verdict: CouncilNoQuorum("insufficient quorum or family diversity"),
                prompt_digest: policy.expected_prompt_digest,
                agreeing_seats: k15g_sort_strings(agree_seats),
                dissenting_seats: k15g_sort_strings(dissent_seats),
                abstained_seats: k15g_sort_strings(abstained_seats),
                distinct_agreeing_families: agree_fam_count,
                excluded_infra_failures: k15g_sort_strings(
                  excluded_infra_failures,
                ),
                retryable_seats: k15g_sort_strings(retryable_seats),
                missing_seats: k15g_sort_strings(missing_seats),
                rejected_submissions: k15g_sort_strings(rejected_submissions),
                selected_numeric_value: None,
                reversible_only: true,
                followup_required: true,
                reasons,
              }
            }
          None => {
            reasons.push(
              "standard quorum requires >=" +
              policy.min_agreeing_seats.to_string() +
              " agreeing seats and >=" +
              policy.min_distinct_families.to_string() +
              " families (got " +
              agree_seats.length().to_string() +
              " seats, " +
              agree_fam_count.to_string() +
              " families)",
            )
            {
              verdict: CouncilNoQuorum("insufficient quorum or family diversity"),
              prompt_digest: policy.expected_prompt_digest,
              agreeing_seats: k15g_sort_strings(agree_seats),
              dissenting_seats: k15g_sort_strings(dissent_seats),
              abstained_seats: k15g_sort_strings(abstained_seats),
              distinct_agreeing_families: agree_fam_count,
              excluded_infra_failures: k15g_sort_strings(
                excluded_infra_failures,
              ),
              retryable_seats: k15g_sort_strings(retryable_seats),
              missing_seats: k15g_sort_strings(missing_seats),
              rejected_submissions: k15g_sort_strings(rejected_submissions),
              selected_numeric_value: None,
              reversible_only: true,
              followup_required: true,
              reasons,
            }
          }
        }
      }
    }
  }
}

///|
#derive(Eq, Debug)
pub(all) struct BlindReviewSubmission {
  reviewer_id : String
  family : ModelFamily
  isolated_from_peers : Bool
  finding_ids : Array[String]
  primary_evidence_refs : Array[String]
}

///|
#derive(Eq, Debug)
pub(all) struct FixConfirmation {
  fix_id : String
  author_seat_id : String
  author_family : ModelFamily
  confirmer_seat_id : String
  confirmer_family : ModelFamily
  confirmed : Bool
  evidence_digest : String
}

///|
#derive(Eq, Debug)
pub(all) struct ReviewCycleEvaluation {
  admitted : Bool
  isolated_ok : Bool
  evidence_grounded : Bool
  independent_fix_confirmed : Bool
  merged_finding_ids : Array[String]
  distinct_families : Int
  reasons : Array[String]
}

///|
/// SRC-051 Scenario 1: Validates blind multi-family review collection, primary
/// evidence grounding on merge, deduplication, and independent non-author fix
/// confirmation.
pub fn evaluate_blind_review_cycle(
  submissions : Array[BlindReviewSubmission],
  confirmation : FixConfirmation?,
  min_families? : Int = 2,
) -> ReviewCycleEvaluation {
  let reasons : Array[String] = []
  let mut isolated_ok = true
  let mut evidence_grounded = true
  let fam_seen : Map[String, Bool] = Map([])
  let finding_seen : Map[String, Bool] = Map([])
  let merged_findings : Array[String] = []

  if submissions.length() == 0 {
    reasons.push("no review submissions provided")
    return {
      admitted: false,
      isolated_ok: false,
      evidence_grounded: false,
      independent_fix_confirmed: false,
      merged_finding_ids: [],
      distinct_families: 0,
      reasons,
    }
  }

  for sub in submissions {
    if !sub.isolated_from_peers {
      isolated_ok = false
      reasons.push("reviewer " + sub.reviewer_id + " was not isolated from peers")
    }
    if sub.finding_ids.length() > 0 && sub.primary_evidence_refs.length() == 0 {
      evidence_grounded = false
      reasons.push(
        "reviewer " + sub.reviewer_id + " reported findings without primary evidence",
      )
    }
    for ev in sub.primary_evidence_refs {
      if k15g_is_blank(ev) {
        evidence_grounded = false
        reasons.push("blank primary evidence citation from " + sub.reviewer_id)
      }
    }
    fam_seen[sub.family.label()] = true
    for fid in sub.finding_ids {
      if !k15g_is_blank(fid) && !finding_seen.contains(fid) {
        finding_seen[fid] = true
        merged_findings.push(fid)
      }
    }
  }

  let distinct_families = fam_seen.length()
  if distinct_families < min_families {
    reasons.push(
      "review cycle needs >=" +
      min_families.to_string() +
      " distinct model families (got " +
      distinct_families.to_string() +
      ")",
    )
  }

  let independent_fix_confirmed = match confirmation {
    None => {
      reasons.push("fix confirmation missing")
      false
    }
    Some(c) =>
      if !c.confirmed {
        reasons.push("fix " + c.fix_id + " was not confirmed")
        false
      } else if k15g_is_blank(c.confirmer_seat_id) ||
        k15g_is_blank(c.author_seat_id) {
        reasons.push("author or confirmer seat identity missing")
        false
      } else if c.confirmer_seat_id == c.author_seat_id {
        reasons.push(
          "author " + c.author_seat_id + " cannot self-confirm fix " + c.fix_id,
        )
        false
      } else if k15g_is_blank(c.evidence_digest) {
        reasons.push("fix confirmation missing evidence_digest")
        false
      } else {
        true
      }
  }

  let admitted = isolated_ok &&
    evidence_grounded &&
    distinct_families >= min_families &&
    independent_fix_confirmed
  {
    admitted,
    isolated_ok,
    evidence_grounded,
    independent_fix_confirmed,
    merged_finding_ids: k15g_sort_strings(merged_findings),
    distinct_families,
    reasons,
  }
}

// ============================================================================
// SRC-052: Dr Watt Plan and Standing Gates
// ============================================================================

///|
#derive(Eq, Debug)
pub(all) enum StandingGateKind {
  GateDrWatt
  GateOracle
  GatePreview
  GateSoundness
  GateWorkstream(String)
}

///|
#derive(Eq, Debug)
pub(all) struct StandingGateSpec {
  gate_id : String
  kind : StandingGateKind
  required_set : String
  required_for_cut : Bool
  max_age_ms : Int64
}

///|
#derive(Eq, Debug)
pub(all) enum StandingGateStatus {
  GatePassed
  GateFailed(String)
  GatePending
  GateUnknown
}

///|
#derive(Eq, Debug)
pub(all) struct StandingGateObservation {
  gate_id : String
  required_set : String
  tree_sha : String
  ruling_epoch : Int64
  observed_at_ms : Int64
  status : StandingGateStatus
  evidence_digest : String
  check_passed : Bool
  verify_passed : Bool
}

///|
#derive(Eq, Debug)
pub(all) struct StandingGateEvaluation {
  admitted : Bool
  blocked : Bool
  tree_sha : String
  ruling_epoch : Int64
  passed_gates : Array[String]
  missing_gates : Array[String]
  stale_gates : Array[String]
  failing_gates : Array[String]
  omitted_in_checklist : Array[String]
  reasons : Array[String]
}

///|
/// SRC-052: Enforces every registered required standing gate (Dr Watt, oracle,
/// Preview, soundness, workstreams) against current tree SHA, ruling epoch,
/// and freshness window — even when a loop prompt or handwritten checklist
/// omits that gate.
pub fn evaluate_standing_gates(
  required_gates : Array[StandingGateSpec],
  observations : Array[StandingGateObservation],
  checklist_mentioned_gates : Array[String],
  current_tree_sha : String,
  current_ruling_epoch : Int64,
  now_ms : Int64,
) -> StandingGateEvaluation {
  let passed_gates : Array[String] = []
  let missing_gates : Array[String] = []
  let stale_gates : Array[String] = []
  let failing_gates : Array[String] = []
  let omitted_in_checklist : Array[String] = []
  let reasons : Array[String] = []

  if k15g_is_blank(current_tree_sha) || current_ruling_epoch < 0L || now_ms < 0L {
    reasons.push("invalid cut tree_sha, ruling_epoch, or timestamp")
    return {
      admitted: false,
      blocked: true,
      tree_sha: current_tree_sha,
      ruling_epoch: current_ruling_epoch,
      passed_gates,
      missing_gates,
      stale_gates,
      failing_gates,
      omitted_in_checklist,
      reasons,
    }
  }

  let obs_map : Map[String, StandingGateObservation] = Map([])
  for obs in observations {
    match obs_map.get(obs.gate_id) {
      None => obs_map[obs.gate_id] = obs
      Some(prev) =>
        if obs.observed_at_ms >= prev.observed_at_ms {
          obs_map[obs.gate_id] = obs
        }
    }
  }

  let mut required_count = 0
  for spec in required_gates {
    if !spec.required_for_cut {
      continue
    }
    required_count = required_count + 1
    if !k15g_array_contains_str(checklist_mentioned_gates, spec.gate_id) {
      omitted_in_checklist.push(spec.gate_id)
    }

    match obs_map.get(spec.gate_id) {
      None => {
        missing_gates.push(spec.gate_id)
        reasons.push(
          "required standing gate absent: " +
          spec.gate_id +
          " (set=" +
          spec.required_set +
          ")",
        )
      }
      Some(obs) => {
        if obs.required_set != spec.required_set {
          failing_gates.push(spec.gate_id)
          reasons.push(
            "standing gate " +
            spec.gate_id +
            " verified wrong set " +
            obs.required_set +
            " (expected " +
            spec.required_set +
            ")",
          )
          continue
        }
        if obs.tree_sha != current_tree_sha {
          stale_gates.push(spec.gate_id)
          reasons.push(
            "standing gate " +
            spec.gate_id +
            " stale tree " +
            obs.tree_sha +
            " != " +
            current_tree_sha,
          )
          continue
        }
        if obs.ruling_epoch != current_ruling_epoch {
          stale_gates.push(spec.gate_id)
          reasons.push(
            "standing gate " +
            spec.gate_id +
            " stale ruling epoch " +
            obs.ruling_epoch.to_string() +
            " != " +
            current_ruling_epoch.to_string(),
          )
          continue
        }
        if obs.observed_at_ms < 0L ||
          obs.observed_at_ms > now_ms ||
          (spec.max_age_ms > 0L && now_ms - obs.observed_at_ms > spec.max_age_ms) {
          stale_gates.push(spec.gate_id)
          reasons.push(
            "standing gate " + spec.gate_id + " observation outside freshness window",
          )
          continue
        }
        if k15g_is_blank(obs.evidence_digest) {
          failing_gates.push(spec.gate_id)
          reasons.push("standing gate " + spec.gate_id + " missing evidence_digest")
          continue
        }
        match obs.status {
          GatePassed =>
            if obs.check_passed && obs.verify_passed {
              passed_gates.push(spec.gate_id)
            } else {
              failing_gates.push(spec.gate_id)
              reasons.push(
                "standing gate " +
                spec.gate_id +
                " requires both check_passed and verify_passed",
              )
            }
          GateFailed(why) => {
            failing_gates.push(spec.gate_id)
            reasons.push("standing gate " + spec.gate_id + " failed: " + why)
          }
          GatePending => {
            failing_gates.push(spec.gate_id)
            reasons.push("standing gate " + spec.gate_id + " still pending")
          }
          GateUnknown => {
            failing_gates.push(spec.gate_id)
            reasons.push("standing gate " + spec.gate_id + " status unknown")
          }
        }
      }
    }
  }

  if required_count == 0 {
    reasons.push("no required standing gates registered")
    return {
      admitted: false,
      blocked: true,
      tree_sha: current_tree_sha,
      ruling_epoch: current_ruling_epoch,
      passed_gates,
      missing_gates,
      stale_gates,
      failing_gates,
      omitted_in_checklist,
      reasons,
    }
  }

  let blocked = missing_gates.length() > 0 ||
    stale_gates.length() > 0 ||
    failing_gates.length() > 0
  {
    admitted: !blocked,
    blocked,
    tree_sha: current_tree_sha,
    ruling_epoch: current_ruling_epoch,
    passed_gates: k15g_sort_strings(passed_gates),
    missing_gates: k15g_sort_strings(missing_gates),
    stale_gates: k15g_sort_strings(stale_gates),
    failing_gates: k15g_sort_strings(failing_gates),
    omitted_in_checklist: k15g_sort_strings(omitted_in_checklist),
    reasons,
  }
}

///|
#derive(Eq, Debug)
pub(all) struct DrWattPlanItem {
  item_id : String
  named_set : String
  ears_uid : String
  ears_digest : String
  depends_on : Array[String]
  pre_change_check_failed : Bool
  trace_links : Array[String]
  final_check_tree : String
  final_check_passed : Bool
  final_verify_tree : String
  final_verify_passed : Bool
}

///|
#derive(Eq, Debug)
pub(all) enum DrWattNextResult {
  DrWattNextEligible(String)
  DrWattBlockedByDeps(item_id~ : String, unmet~ : Array[String])
  DrWattAllCompleted
}

///|
/// SRC-052 Scenario 1: Selects the next eligible Dr Watt plan item whose
/// dependencies are all satisfied.
pub fn select_next_drwatt_item(
  items : Array[DrWattPlanItem],
  completed_ids : Array[String],
) -> DrWattNextResult {
  let mut first_blocked : (String, Array[String])? = None
  for item in items {
    if k15g_array_contains_str(completed_ids, item.item_id) {
      continue
    }
    let unmet : Array[String] = []
    for dep in item.depends_on {
      if !k15g_array_contains_str(completed_ids, dep) {
        unmet.push(dep)
      }
    }
    if unmet.length() == 0 {
      return DrWattNextEligible(item.item_id)
    } else if first_blocked is None {
      first_blocked = Some((item.item_id, k15g_sort_strings(unmet)))
    }
  }
  match first_blocked {
    Some((id, unmet)) => DrWattBlockedByDeps(item_id=id, unmet~)
    None => DrWattAllCompleted
  }
}

///|
/// SRC-052 Scenario 1: Verifies that a Dr Watt item recorded its typed EARS
/// identity, pre-change failing check, trace links, and final check + verify
/// against the exact current tree SHA.
pub fn verify_drwatt_item_completion(
  item : DrWattPlanItem,
  current_tree_sha : String,
) -> Result[Unit, DreamscapeError] {
  if k15g_is_blank(item.ears_uid) || k15g_is_blank(item.ears_digest) {
    return Err(
      InvalidInput(
        "Dr Watt item " + item.item_id + " missing typed EARS uid or digest",
      ),
    )
  }
  if !item.pre_change_check_failed {
    return Err(
      AdmissionDenied(
        "Dr Watt item " + item.item_id + " missing pre-change failing check record",
      ),
    )
  }
  if item.trace_links.length() == 0 {
    return Err(
      AdmissionDenied(
        "Dr Watt item " + item.item_id + " missing implementation trace links",
      ),
    )
  }
  if !item.final_check_passed || item.final_check_tree != current_tree_sha {
    return Err(
      StaleGeneration(
        "Dr Watt item " +
        item.item_id +
        " final check not green on current tree " +
        current_tree_sha,
      ),
    )
  }
  if !item.final_verify_passed || item.final_verify_tree != current_tree_sha {
    return Err(
      StaleGeneration(
        "Dr Watt item " +
        item.item_id +
        " final verify not green on current tree " +
        current_tree_sha,
      ),
    )
  }
  Ok(())
}

// ============================================================================
// SRC-053: Durable Pane Identity, Alias & Occupied-Input Guard (`PaneRegistry`)
// ============================================================================

///|
#derive(Eq, Debug)
pub(all) enum PaneInputState {
  PaneInputEmpty
  PaneOwnerTextPresent(preview_len~ : Int)
  PaneOpenDialog(dialog_label~ : String)
  PaneInputUnknown
}

///|
#derive(Eq, Debug)
pub(all) enum PaneDispatchKind {
  DispatchAgentPrompt
  DispatchLeadTokenPass
  DispatchSwarmControl
}

///|
#derive(Eq, Debug)
pub(all) struct PaneObservation {
  pane_id : String
  session_incarnation : Int64
  observed_alias : String?
  input_state : PaneInputState
  stale_board_visible : Bool
  screen_digest : String
  observed_at_ms : Int64
  current_typed_observation : Bool
}

///|
#derive(Eq, Debug)
pub(all) struct RegisteredPane {
  pane_id : String
  registered_alias : String
  session_incarnation : Int64
  model_label : String
  effort_label : String
  last_input_state : PaneInputState
  last_observed_at_ms : Int64
  last_screen_digest : String
  stale_board_visible : Bool
  alias_drifted : Bool
  incarnation_changed : Bool
  observation_current : Bool
}

///|
#derive(Eq, Debug)
pub(all) struct PaneAdmissionDecision {
  admitted : Bool
  pane_id : String
  block_code : String
  reason : String
  buffer_untouched : Bool
}

///|
pub struct PaneRegistry {
  panes_by_id : Map[String, RegisteredPane]
  alias_to_id : Map[String, String]
  max_observation_age_ms : Int64
}

///|
pub fn PaneRegistry::new(max_observation_age_ms? : Int64 = 60_000L) -> PaneRegistry {
  { panes_by_id: Map([]), alias_to_id: Map([]), max_observation_age_ms }
}

///|
pub fn PaneRegistry::register_pane(
  self : PaneRegistry,
  pane_id : String,
  alias_name : String,
  session_incarnation : Int64,
  model_label : String,
  effort_label : String,
  now_ms : Int64,
) -> Result[Unit, DreamscapeError] {
  if k15g_is_blank(pane_id) || k15g_is_blank(alias_name) || session_incarnation < 0L {
    return Err(InvalidInput("pane_id, alias_name, and non-negative incarnation required"))
  }
  match self.alias_to_id.get(alias_name) {
    Some(existing_id) =>
      if existing_id != pane_id {
        return Err(
          AuthorityConflict(
            "alias " + alias_name + " already bound to pane " + existing_id,
          ),
        )
      }
    None => ()
  }
  let rec : RegisteredPane = {
    pane_id,
    registered_alias: alias_name,
    session_incarnation,
    model_label,
    effort_label,
    last_input_state: PaneInputUnknown,
    last_observed_at_ms: now_ms,
    last_screen_digest: "",
    stale_board_visible: false,
    alias_drifted: false,
    incarnation_changed: false,
    observation_current: false,
  }
  self.panes_by_id[pane_id] = rec
  self.alias_to_id[alias_name] = pane_id
  Ok(())
}

///|
/// Records a live herdr observation in the durable pane roster. Detects dropped
/// aliases (e.g. `soundness-astra` lost), alias drift, reused session names with
/// changed incarnation, occupied owner input, and stale swarm boards.
pub fn PaneRegistry::record_observation(
  self : PaneRegistry,
  obs : PaneObservation,
) -> Result[RegisteredPane, DreamscapeError] {
  match self.panes_by_id.get(obs.pane_id) {
    None => Err(InvalidInput("unregistered pane_id: " + obs.pane_id))
    Some(prev) => {
      let alias_drifted = match obs.observed_alias {
        None => true
        Some(al) => al != prev.registered_alias
      }
      let incarnation_changed = obs.session_incarnation !=
        prev.session_incarnation
      let updated : RegisteredPane = {
        pane_id: prev.pane_id,
        registered_alias: prev.registered_alias,
        session_incarnation: prev.session_incarnation,
        model_label: prev.model_label,
        effort_label: prev.effort_label,
        last_input_state: obs.input_state,
        last_observed_at_ms: obs.observed_at_ms,
        last_screen_digest: obs.screen_digest,
        stale_board_visible: obs.stale_board_visible,
        alias_drifted,
        incarnation_changed,
        observation_current: obs.current_typed_observation &&
        !k15g_is_blank(obs.screen_digest),
      }
      self.panes_by_id[obs.pane_id] = updated
      Ok(updated)
    }
  }
}

///|
/// Explicitly rebinds a pane after an authorized alias restore or verified new
/// session incarnation, clearing drift flags and requiring a fresh observation.
pub fn PaneRegistry::rebind_verified_pane(
  self : PaneRegistry,
  pane_id : String,
  alias_name : String,
  new_incarnation : Int64,
  now_ms : Int64,
) -> Result[RegisteredPane, DreamscapeError] {
  if k15g_is_blank(alias_name) || new_incarnation < 0L {
    return Err(InvalidInput("valid alias_name and non-negative incarnation required"))
  }
  match self.panes_by_id.get(pane_id) {
    None => Err(InvalidInput("unregistered pane_id: " + pane_id))
    Some(prev) => {
      let updated : RegisteredPane = {
        pane_id: prev.pane_id,
        registered_alias: alias_name,
        session_incarnation: new_incarnation,
        model_label: prev.model_label,
        effort_label: prev.effort_label,
        last_input_state: PaneInputUnknown,
        last_observed_at_ms: now_ms,
        last_screen_digest: "",
        stale_board_visible: false,
        alias_drifted: false,
        incarnation_changed: false,
        observation_current: false,
      }
      self.panes_by_id[pane_id] = updated
      self.alias_to_id[alias_name] = pane_id
      Ok(updated)
    }
  }
}

///|
/// SRC-053: Guards prompt and token-pass dispatches against occupied owner text,
/// open dialogs, unknown input states, dropped aliases, incarnation drift, stale
/// observations, and stale swarm boards on screen. Never mutates pane buffers
/// on denial.
pub fn PaneRegistry::admit_dispatch(
  self : PaneRegistry,
  target_alias_or_id : String,
  kind : PaneDispatchKind,
  expected_incarnation : Int64,
  now_ms : Int64,
) -> PaneAdmissionDecision {
  let kind_tag = match kind {
    DispatchAgentPrompt => "prompt"
    DispatchLeadTokenPass => "token_pass"
    DispatchSwarmControl => "swarm_control"
  }
  let resolved_id = match self.panes_by_id.get(target_alias_or_id) {
    Some(_) => Some(target_alias_or_id)
    None => self.alias_to_id.get(target_alias_or_id)
  }
  match resolved_id {
    None =>
      {
        admitted: false,
        pane_id: "",
        block_code: "PANE_NOT_REGISTERED",
        reason: "unknown pane or dropped alias for " +
        kind_tag +
        ": " +
        target_alias_or_id,
        buffer_untouched: true,
      }
    Some(pid) =>
      match self.panes_by_id.get(pid) {
        None =>
          {
            admitted: false,
            pane_id: pid,
            block_code: "PANE_NOT_REGISTERED",
            reason: "pane record missing for " + pid,
            buffer_untouched: true,
          }
        Some(pane) => {
          if pane.alias_drifted {
            return {
              admitted: false,
              pane_id: pid,
              block_code: "ALIAS_DRIFT_OR_LOST",
              reason: "pane " +
              pid +
              " alias drifted or dropped (expected " +
              pane.registered_alias +
              "); refusing " +
              kind_tag,
              buffer_untouched: true,
            }
          }
          if pane.incarnation_changed ||
            pane.session_incarnation != expected_incarnation {
            return {
              admitted: false,
              pane_id: pid,
              block_code: "INCARNATION_MISMATCH",
              reason: "pane " +
              pid +
              " session incarnation changed or mismatched (expected " +
              expected_incarnation.to_string() +
              ", registered " +
              pane.session_incarnation.to_string() +
              ")",
              buffer_untouched: true,
            }
          }
          if !pane.observation_current {
            return {
              admitted: false,
              pane_id: pid,
              block_code: "NO_CURRENT_TYPED_OBSERVATION",
              reason: "pane " +
              pid +
              " lacks a current typed observation before " +
              kind_tag,
              buffer_untouched: true,
            }
          }
          if now_ms < pane.last_observed_at_ms ||
            now_ms - pane.last_observed_at_ms > self.max_observation_age_ms {
            return {
              admitted: false,
              pane_id: pid,
              block_code: "STALE_OBSERVATION",
              reason: "pane " + pid + " observation expired; refresh before dispatch",
              buffer_untouched: true,
            }
          }
          if pane.stale_board_visible {
            return {
              admitted: false,
              pane_id: pid,
              block_code: "STALE_SWARM_BOARD",
              reason: "pane " +
              pid +
              " displays an old swarm board; confirm live state before " +
              kind_tag,
              buffer_untouched: true,
            }
          }
          match pane.last_input_state {
            PaneOwnerTextPresent(preview_len~) =>
              {
                admitted: false,
                pane_id: pid,
                block_code: "OCCUPIED_OWNER_INPUT",
                reason: "pane " +
                pid +
                " holds unsent owner text (" +
                preview_len.to_string() +
                " chars); refusing " +
                kind_tag,
                buffer_untouched: true,
              }
            PaneOpenDialog(dialog_label~) =>
              {
                admitted: false,
                pane_id: pid,
                block_code: "OPEN_DIALOG_BLOCKED",
                reason: "pane " +
                pid +
                " has open dialog '" +
                dialog_label +
                "'; refusing " +
                kind_tag,
                buffer_untouched: true,
              }
            PaneInputUnknown =>
              {
                admitted: false,
                pane_id: pid,
                block_code: "UNKNOWN_INPUT_STATE",
                reason: "pane " +
                pid +
                " input state is unknown; refusing " +
                kind_tag,
                buffer_untouched: true,
              }
            PaneInputEmpty =>
              {
                admitted: true,
                pane_id: pid,
                block_code: "",
                reason: "admitted",
                buffer_untouched: false,
              }
          }
        }
      }
  }
}

///|
/// Returns the durable pane roster sorted deterministically by `pane_id`.
pub fn PaneRegistry::roster_snapshot(
  self : PaneRegistry,
) -> Array[RegisteredPane] {
  let ids : Array[String] = []
  self.panes_by_id.each(fn(k, _v) { ids.push(k) })
  let sorted_ids = k15g_sort_strings(ids)
  let out : Array[RegisteredPane] = []
  for pid in sorted_ids {
    match self.panes_by_id.get(pid) {
      Some(p) => out.push(p)
      None => ()
    }
  }
  out
}

// ============================================================================
// SRC-054: Partial Pane Batch Reconciliation
// ============================================================================

///|
#derive(Eq, Debug)
pub(all) struct BatchTargetRequest {
  op_id : String
  target_pane_id : String
  agent_label : String
}

///|
#derive(Eq, Debug)
pub(all) enum ObservedTargetOutcome {
  BatchTargetStarted(incarnation~ : Int64)
  BatchTargetBlockedOnDialog(dialog_label~ : String)
  BatchTargetNotStarted
  BatchTargetFailed(reason~ : String)
  BatchTargetUnknown
}

///|
#derive(Eq, Debug)
pub(all) struct BatchTargetObservation {
  op_id : String
  target_pane_id : String
  outcome : ObservedTargetOutcome
}

///|
#derive(Eq, Debug)
pub(all) enum BatchDisposition {
  BatchFullyApplied
  BatchPartiallyApplied
  BatchCleanlyRejected
  BatchNeedsReconciliation
}

///|
#derive(Eq, Debug)
pub(all) struct ReconciledTargetState {
  op_id : String
  target_pane_id : String
  outcome : ObservedTargetOutcome
  retry_eligible : Bool
  needs_probe : Bool
  dialog_blocked : Bool
  duplicate_request_ignored : Bool
}

///|
#derive(Eq, Debug)
pub(all) struct BatchReconciliationReport {
  batch_id : String
  batch_rejected_or_interrupted : Bool
  halt_further_starts : Bool
  disposition : BatchDisposition
  targets : Array[ReconciledTargetState]
  started_targets : Array[String]
  dialog_blocked_targets : Array[String]
  unknown_to_reconcile : Array[String]
  retry_eligible_op_ids : Array[String]
  duplicate_op_ids : Array[String]
}

///|
/// SRC-054: Reconciles a batch pane start after rejection, interruption, or
/// partial execution. Deduplicates stable per-target `op_id`s, preserves every
/// already-started pane, flags startup dialogs and unobserved targets, halts
/// further starts on rejection, and selects only authorized unresolved targets
/// for idempotent retry.
pub fn reconcile_batch_start(
  batch_id : String,
  requests : Array[BatchTargetRequest],
  observations : Array[BatchTargetObservation],
  batch_rejected : Bool,
  retry_authorized : Bool,
) -> BatchReconciliationReport {
  let obs_by_op : Map[String, BatchTargetObservation] = Map([])
  for obs in observations {
    obs_by_op[obs.op_id] = obs
  }

  let seen_ops : Map[String, Bool] = Map([])
  let targets : Array[ReconciledTargetState] = []
  let started_targets : Array[String] = []
  let dialog_blocked_targets : Array[String] = []
  let unknown_to_reconcile : Array[String] = []
  let retry_eligible_op_ids : Array[String] = []
  let duplicate_op_ids : Array[String] = []
  let mut not_started_count = 0
  let mut failed_count = 0

  let allow_retry = retry_authorized && !batch_rejected

  for req in requests {
    if seen_ops.contains(req.op_id) {
      duplicate_op_ids.push(req.op_id)
      continue
    }
    seen_ops[req.op_id] = true

    let outcome = match obs_by_op.get(req.op_id) {
      Some(obs) =>
        if obs.target_pane_id == req.target_pane_id {
          obs.outcome
        } else {
          BatchTargetUnknown
        }
      None => BatchTargetUnknown
    }

    match outcome {
      BatchTargetStarted(_) => {
        started_targets.push(req.target_pane_id)
        targets.push({
          op_id: req.op_id,
          target_pane_id: req.target_pane_id,
          outcome,
          retry_eligible: false,
          needs_probe: false,
          dialog_blocked: false,
          duplicate_request_ignored: false,
        })
      }
      BatchTargetBlockedOnDialog(_) => {
        dialog_blocked_targets.push(req.target_pane_id)
        targets.push({
          op_id: req.op_id,
          target_pane_id: req.target_pane_id,
          outcome,
          retry_eligible: false,
          needs_probe: false,
          dialog_blocked: true,
          duplicate_request_ignored: false,
        })
      }
      BatchTargetUnknown => {
        unknown_to_reconcile.push(req.target_pane_id)
        targets.push({
          op_id: req.op_id,
          target_pane_id: req.target_pane_id,
          outcome,
          retry_eligible: false,
          needs_probe: true,
          dialog_blocked: false,
          duplicate_request_ignored: false,
        })
      }
      BatchTargetNotStarted => {
        not_started_count = not_started_count + 1
        if allow_retry {
          retry_eligible_op_ids.push(req.op_id)
        }
        targets.push({
          op_id: req.op_id,
          target_pane_id: req.target_pane_id,
          outcome,
          retry_eligible: allow_retry,
          needs_probe: false,
          dialog_blocked: false,
          duplicate_request_ignored: false,
        })
      }
      BatchTargetFailed(_) => {
        failed_count = failed_count + 1
        if allow_retry {
          retry_eligible_op_ids.push(req.op_id)
        }
        targets.push({
          op_id: req.op_id,
          target_pane_id: req.target_pane_id,
          outcome,
          retry_eligible: allow_retry,
          needs_probe: false,
          dialog_blocked: false,
          duplicate_request_ignored: false,
        })
      }
    }
  }

  let has_applied_effect = started_targets.length() > 0 ||
    dialog_blocked_targets.length() > 0
  let total_unique = targets.length()
  let disposition = if total_unique > 0 && started_targets.length() == total_unique {
    BatchFullyApplied
  } else if has_applied_effect {
    BatchPartiallyApplied
  } else if unknown_to_reconcile.length() > 0 {
    BatchNeedsReconciliation
  } else if batch_rejected && not_started_count + failed_count == total_unique {
    BatchCleanlyRejected
  } else {
    BatchNeedsReconciliation
  }

  let halt_further_starts = batch_rejected ||
    dialog_blocked_targets.length() > 0 ||
    unknown_to_reconcile.length() > 0

  {
    batch_id,
    batch_rejected_or_interrupted: batch_rejected,
    halt_further_starts,
    disposition,
    targets,
    started_targets: k15g_sort_strings(started_targets),
    dialog_blocked_targets: k15g_sort_strings(dialog_blocked_targets),
    unknown_to_reconcile: k15g_sort_strings(unknown_to_reconcile),
    retry_eligible_op_ids: k15g_sort_strings(retry_eligible_op_ids),
    duplicate_op_ids: k15g_sort_strings(duplicate_op_ids),
  }
}

// ============================================================================
// SRC-055: Model/Effort Footer Drift, Quota Control & Audited Escalation
// ============================================================================

///|
#derive(Eq, Debug)
pub(all) enum SessionTransitionEvent {
  TransitionStart
  TransitionResume
  TransitionReset
  TransitionAccountSwitch
  TransitionSteady
}

///|
#derive(Eq, Debug)
pub(all) struct AuthorizedModelProfile {
  lane_id : String
  expected_model : String
  expected_effort : String
  banned_models : Array[String]
  require_footer_after_transition : Bool
}

///|
pub fn codex_sol_high_profile(lane_id : String) -> AuthorizedModelProfile {
  {
    lane_id,
    expected_model: "gpt-6.2-sol",
    expected_effort: "high",
    banned_models: ["luna", "gpt-6-luna", "astra"],
    require_footer_after_transition: true,
  }
}

///|
#derive(Eq, Debug)
pub(all) struct ObservedFooter {
  model : String
  effort : String
  observed_after_transition : Bool
  observed_at_ms : Int64
}

///|
#derive(Eq, Debug)
pub(all) struct ModelProfileVerdict {
  dispatch_allowed : Bool
  output_acceptable : Bool
  drift_detected : Bool
  banned_model_detected : Bool
  block_code : String
  reason : String
}

///|
/// SRC-055: Compares observed CLI pane footer model and effort against the
/// authorized lane profile before protected dispatch. Blocks Luna/unapproved
/// fallback drift and withholds acceptance of drifted output.
pub fn verify_pane_model_profile(
  profile : AuthorizedModelProfile,
  transition : SessionTransitionEvent,
  footer : ObservedFooter?,
) -> ModelProfileVerdict {
  let is_transition = match transition {
    TransitionSteady => false
    TransitionStart
    | TransitionResume
    | TransitionReset
    | TransitionAccountSwitch => true
  }
  match footer {
    None =>
      {
        dispatch_allowed: false,
        output_acceptable: false,
        drift_detected: true,
        banned_model_detected: false,
        block_code: "FOOTER_MISSING",
        reason: "no observed footer for lane " + profile.lane_id,
      }
    Some(f) => {
      if is_transition &&
        profile.require_footer_after_transition &&
        !f.observed_after_transition {
        return {
          dispatch_allowed: false,
          output_acceptable: false,
          drift_detected: true,
          banned_model_detected: false,
          block_code: "FOOTER_NOT_REREAD_AFTER_TRANSITION",
          reason: "footer must be re-read after start/resume/reset/account-switch for " +
          profile.lane_id,
        }
      }
      let obs_model = k15g_to_lower(f.model)
      let obs_effort = k15g_to_lower(f.effort)
      let exp_model = k15g_to_lower(profile.expected_model)
      let exp_effort = k15g_to_lower(profile.expected_effort)

      if k15g_is_blank(obs_model) || obs_model == "unknown" {
        return {
          dispatch_allowed: false,
          output_acceptable: false,
          drift_detected: true,
          banned_model_detected: false,
          block_code: "UNKNOWN_MODEL",
          reason: "observed model is unknown for lane " + profile.lane_id,
        }
      }
      for banned in profile.banned_models {
        if !k15g_is_blank(banned) && k15g_str_contains_ci(obs_model, banned) {
          return {
            dispatch_allowed: false,
            output_acceptable: false,
            drift_detected: true,
            banned_model_detected: true,
            block_code: "BANNED_MODEL_DRIFT",
            reason: "lane " +
            profile.lane_id +
            " drifted to banned model '" +
            f.model +
            "' (expected '" +
            profile.expected_model +
            "'); output withheld as unchecked draft",
          }
        }
      }
      if obs_model != exp_model {
        return {
          dispatch_allowed: false,
          output_acceptable: false,
          drift_detected: true,
          banned_model_detected: false,
          block_code: "MODEL_MISMATCH",
          reason: "lane " +
          profile.lane_id +
          " model '" +
          f.model +
          "' != expected '" +
          profile.expected_model +
          "'",
        }
      }
      if k15g_is_blank(obs_effort) ||
        obs_effort == "unknown" ||
        obs_effort != exp_effort {
        return {
          dispatch_allowed: false,
          output_acceptable: false,
          drift_detected: true,
          banned_model_detected: false,
          block_code: "EFFORT_DRIFT",
          reason: "lane " +
          profile.lane_id +
          " effort '" +
          f.effort +
          "' != expected '" +
          profile.expected_effort +
          "'",
        }
      }
      {
        dispatch_allowed: true,
        output_acceptable: true,
        drift_detected: false,
        banned_model_detected: false,
        block_code: "",
        reason: "authorized profile verified",
      }
    }
  }
}

///|
#derive(Eq, Debug)
pub(all) struct QuotaState {
  lane_id : String
  model : String
  account_id : String
  exhausted : Bool
  authenticated_reset_confirmed : Bool
  raw_usage_display_only : Bool
}

///|
#derive(Eq, Debug)
pub(all) enum QuotaRecoveryAction {
  QuotaProceedAfterFooterCheck
  QuotaWaitOrSwitchSameModelAccount(required_model~ : String, reason~ : String)
  QuotaRejectModelSwap(attempted_model~ : String, expected_model~ : String)
}

///|
/// SRC-055 Scenario 2: Records quota blocks, forbids mid-session model swaps,
/// distrusts unauthenticated `/usage` percentages, requires authenticated reset
/// or same-model account switch, and demands footer re-verification before
/// redispatch.
pub fn evaluate_quota_recovery(
  state : QuotaState,
  proposed_model : String,
  proposed_account_id : String,
  footer_reverified : Bool,
) -> QuotaRecoveryAction {
  if k15g_to_lower(proposed_model) != k15g_to_lower(state.model) {
    return QuotaRejectModelSwap(
      attempted_model=proposed_model,
      expected_model=state.model,
    )
  }
  let switched_account = !k15g_is_blank(proposed_account_id) &&
    proposed_account_id != state.account_id
  if state.exhausted {
    if !state.authenticated_reset_confirmed && !switched_account {
      let note = if state.raw_usage_display_only {
        "quota exhausted; unauthenticated /usage display does not prove reset — wait for reset or switch account on same model"
      } else {
        "quota exhausted; wait for authenticated reset or switch account on same model"
      }
      return QuotaWaitOrSwitchSameModelAccount(
        required_model=state.model,
        reason=note,
      )
    }
  }
  if !footer_reverified {
    return QuotaWaitOrSwitchSameModelAccount(
      required_model=state.model,
      reason="re-verify pane footer model and effort before redispatch",
    )
  }
  QuotaProceedAfterFooterCheck
}

///|
#derive(Eq, Debug)
pub(all) struct EscalationPolicy {
  policy_id : String
  stalled_model_pattern : String
  max_nonprogress_cycles : Int
  authorized_takeover_model : String
  required_auditor : String
  authorized : Bool
}

///|
#derive(Eq, Debug)
pub(all) struct EscalationDecision {
  escalated : Bool
  new_dispatch_id : String
  approved_model : String
  required_auditor : String
  dissent_retained : Bool
  independent_audit_required : Bool
  reason : String
}

///|
/// SRC-055 Scenario 3: Enforces registered escalation policy after repeated
/// non-progress audit cycles (e.g. Astra -> Opus takeover with Fable audit),
/// creating a distinct dispatch ID, retaining dissent, and requiring
/// independent audit of the replacement result.
pub fn evaluate_loop_escalation(
  policy : EscalationPolicy,
  original_dispatch_id : String,
  current_model : String,
  nonprogress_cycles : Int,
  prior_dissent_digest : String,
) -> EscalationDecision {
  if !policy.authorized || k15g_is_blank(policy.policy_id) {
    return {
      escalated: false,
      new_dispatch_id: "",
      approved_model: current_model,
      required_auditor: "",
      dissent_retained: !k15g_is_blank(prior_dissent_digest),
      independent_audit_required: true,
      reason: "escalation policy not authorized",
    }
  }
  if !k15g_str_contains_ci(current_model, policy.stalled_model_pattern) {
    return {
      escalated: false,
      new_dispatch_id: "",
      approved_model: current_model,
      required_auditor: "",
      dissent_retained: !k15g_is_blank(prior_dissent_digest),
      independent_audit_required: false,
      reason: "current model does not match escalation policy target",
    }
  }
  if nonprogress_cycles <= policy.max_nonprogress_cycles {
    return {
      escalated: false,
      new_dispatch_id: "",
      approved_model: current_model,
      required_auditor: "",
      dissent_retained: !k15g_is_blank(prior_dissent_digest),
      independent_audit_required: false,
      reason: "non-progress cycle threshold not exceeded",
    }
  }
  if k15g_is_blank(policy.required_auditor) ||
    k15g_to_lower(policy.required_auditor) ==
    k15g_to_lower(policy.authorized_takeover_model) {
    return {
      escalated: false,
      new_dispatch_id: "",
      approved_model: current_model,
      required_auditor: "",
      dissent_retained: !k15g_is_blank(prior_dissent_digest),
      independent_audit_required: true,
      reason: "escalation requires an independent auditor distinct from takeover model",
    }
  }
  if k15g_is_blank(prior_dissent_digest) {
    return {
      escalated: false,
      new_dispatch_id: "",
      approved_model: current_model,
      required_auditor: policy.required_auditor,
      dissent_retained: false,
      independent_audit_required: true,
      reason: "prior dissent digest must be retained on escalation",
    }
  }
  let distinct_id = original_dispatch_id +
    ":escalated:" +
    policy.policy_id +
    ":cycle-" +
    nonprogress_cycles.to_string()
  {
    escalated: true,
    new_dispatch_id: distinct_id,
    approved_model: policy.authorized_takeover_model,
    required_auditor: policy.required_auditor,
    dissent_retained: true,
    independent_audit_required: true,
    reason: "escalated after " +
    nonprogress_cycles.to_string() +
    " non-progress cycles under " +
    policy.policy_id,
  }
}

// ============================================================================
// SRC-056: Swarm Stall Watchdog & Measured-Rate ETA
// ============================================================================

///|
pub const K15_MAX_PARKED_WORKERS : Int = 2

///|
pub const K15_WORKER_HUNG_MS : Int64 = 1_800_000L // 30 minutes

///|
pub const K15_HEARTBEAT_MAX_MS : Int64 = 300_000L // 5 minutes

///|
#derive(Eq, Debug)
pub(all) enum WorkerRunState {
  SwarmWorkerRunning
  SwarmWorkerParked
  SwarmWorkerCompleted
  SwarmWorkerFailed
}

///|
#derive(Eq, Debug)
pub(all) struct SwarmWorkerStatus {
  worker_id : String
  state : WorkerRunState
  last_activity_ms : Int64
  done_file_present : Bool
  done_dispatch_id : String
  declared_outputs_verified : Bool
}

///|
#derive(Eq, Debug)
pub(all) struct SwarmSnapshot {
  swarm_id : String
  current_dispatch_id : String
  coordinator_idle : Bool
  last_heartbeat_ms : Int64
  now_ms : Int64
  unblocked_work_count : Int
  workers : Array[SwarmWorkerStatus]
}

///|
#derive(Eq, Debug)
pub(all) enum SwarmHealthAction {
  SwarmNoAction
  SwarmReassignParked(Int)
  SwarmRedispatchHung(Array[String])
  SwarmForceHeartbeatCheck
  SwarmKeepOpenWorkersRunning
}

///|
#derive(Eq, Debug)
pub(all) struct SwarmHealthReport {
  complete : Bool
  stalled : Bool
  parked_count : Int
  parked_threshold_violated : Bool
  hung_workers : Array[String]
  heartbeat_missed : Bool
  stale_done_workers : Array[String]
  unverified_output_workers : Array[String]
  running_workers : Array[String]
  actions : Array[SwarmHealthAction]
  reasons : Array[String]
}

///|
/// SRC-056: Evaluates swarm liveness and completion. Enforces:
/// - Coordinator idle NEVER equals completion while workers run or lack verified
///   current-dispatch DONE artifacts and declared outputs.
/// - Parked workers > 2 while unblocked work exists triggers reassignment.
/// - Any active worker unchanged for >= 30 minutes is hung (end & redispatch).
/// - Missed 5-minute heartbeat flags stall.
pub fn check_swarm_health(snap : SwarmSnapshot) -> SwarmHealthReport {
  let hung_workers : Array[String] = []
  let stale_done_workers : Array[String] = []
  let unverified_output_workers : Array[String] = []
  let running_workers : Array[String] = []
  let actions : Array[SwarmHealthAction] = []
  let reasons : Array[String] = []

  let mut parked_count = 0
  let mut completed_verified_count = 0

  for w in snap.workers {
    match w.state {
      SwarmWorkerRunning => {
        running_workers.push(w.worker_id)
        if snap.now_ms >= w.last_activity_ms &&
          snap.now_ms - w.last_activity_ms >= K15_WORKER_HUNG_MS {
          hung_workers.push(w.worker_id)
          reasons.push("worker " + w.worker_id + " unchanged >=30 min (hung)")
        }
        if w.done_file_present && w.done_dispatch_id != snap.current_dispatch_id {
          stale_done_workers.push(w.worker_id)
          reasons.push(
            "worker " + w.worker_id + " has stale DONE file from prior dispatch",
          )
        }
      }
      SwarmWorkerParked => {
        parked_count = parked_count + 1
        if snap.now_ms >= w.last_activity_ms &&
          snap.now_ms - w.last_activity_ms >= K15_WORKER_HUNG_MS {
          hung_workers.push(w.worker_id)
          reasons.push("parked worker " + w.worker_id + " unchanged >=30 min")
        }
      }
      SwarmWorkerFailed => {
        hung_workers.push(w.worker_id)
        reasons.push("worker " + w.worker_id + " failed and needs redispatch")
      }
      SwarmWorkerCompleted =>
        if !w.done_file_present {
          unverified_output_workers.push(w.worker_id)
          reasons.push("worker " + w.worker_id + " missing DONE artifact")
        } else if w.done_dispatch_id != snap.current_dispatch_id {
          stale_done_workers.push(w.worker_id)
          reasons.push(
            "worker " +
            w.worker_id +
            " DONE artifact belongs to prior dispatch " +
            w.done_dispatch_id,
          )
        } else if !w.declared_outputs_verified {
          unverified_output_workers.push(w.worker_id)
          reasons.push(
            "worker " + w.worker_id + " declared outputs not yet verified",
          )
        } else {
          completed_verified_count = completed_verified_count + 1
        }
    }
  }

  let complete = snap.workers.length() > 0 &&
    snap.unblocked_work_count == 0 &&
    completed_verified_count == snap.workers.length() &&
    stale_done_workers.length() == 0 &&
    unverified_output_workers.length() == 0

  let parked_threshold_violated = snap.unblocked_work_count > 0 &&
    parked_count > K15_MAX_PARKED_WORKERS
  let heartbeat_missed = !complete &&
    snap.now_ms >= snap.last_heartbeat_ms &&
    snap.now_ms - snap.last_heartbeat_ms > K15_HEARTBEAT_MAX_MS

  if parked_threshold_violated {
    actions.push(SwarmReassignParked(parked_count))
    reasons.push(
      parked_count.to_string() +
      " workers parked while " +
      snap.unblocked_work_count.to_string() +
      " unblocked items remain (limit 2)",
    )
  }
  let sorted_hung = k15g_sort_strings(hung_workers)
  if sorted_hung.length() > 0 {
    actions.push(SwarmRedispatchHung(sorted_hung))
  }
  if heartbeat_missed {
    actions.push(SwarmForceHeartbeatCheck)
    reasons.push("coordinator missed 5-minute heartbeat")
  }
  if !complete &&
    snap.coordinator_idle &&
    (running_workers.length() > 0 ||
    stale_done_workers.length() > 0 ||
    unverified_output_workers.length() > 0) {
    actions.push(SwarmKeepOpenWorkersRunning)
    reasons.push(
      "coordinator idle is not completion; current DONE and verified outputs required",
    )
  }
  if actions.length() == 0 {
    actions.push(SwarmNoAction)
  }

  let stalled = parked_threshold_violated ||
    sorted_hung.length() > 0 ||
    heartbeat_missed
  {
    complete,
    stalled,
    parked_count,
    parked_threshold_violated,
    hung_workers: sorted_hung,
    heartbeat_missed,
    stale_done_workers: k15g_sort_strings(stale_done_workers),
    unverified_output_workers: k15g_sort_strings(unverified_output_workers),
    running_workers: k15g_sort_strings(running_workers),
    actions,
    reasons,
  }
}

///|
#derive(Eq, Debug)
pub(all) enum MeasuredEtaResult {
  EtaMeasured(
    estimated_remaining_ms~ : Int64,
    mean_work_ms~ : Int64,
    mean_review_ms~ : Int64,
    sample_count~ : Int,
  )
  EtaInsufficientData(String)
}

///|
/// SRC-056: Computes remaining ETA strictly from recorded real work and review
/// durations. Never guesses; returns `EtaInsufficientData` when samples are
/// missing, invalid, or below `min_samples`.
pub fn calculate_measured_eta(
  work_durations_ms : Array[Int64],
  review_durations_ms : Array[Int64],
  remaining_items : Int,
  parallel_lanes : Int,
  min_samples? : Int = 1,
) -> MeasuredEtaResult {
  if remaining_items < 0 || parallel_lanes <= 0 || min_samples <= 0 {
    return EtaInsufficientData("invalid remaining_items, parallel_lanes, or min_samples")
  }
  if remaining_items == 0 {
    return EtaMeasured(
      estimated_remaining_ms=0L,
      mean_work_ms=0L,
      mean_review_ms=0L,
      sample_count=work_durations_ms.length(),
    )
  }
  if work_durations_ms.length() < min_samples {
    return EtaInsufficientData(
      "insufficient work duration samples (" +
      work_durations_ms.length().to_string() +
      " < " +
      min_samples.to_string() +
      ")",
    )
  }
  let mut work_sum = 0L
  for d in work_durations_ms {
    if d <= 0L {
      return EtaInsufficientData("non-positive work duration sample")
    }
    work_sum = work_sum + d
  }
  let mean_work_ms = work_sum / work_durations_ms.length().to_int64()

  let mean_review_ms = if review_durations_ms.length() == 0 {
    0L
  } else {
    let mut rev_sum = 0L
    for d in review_durations_ms {
      if d < 0L {
        return EtaInsufficientData("negative review duration sample")
      }
      rev_sum = rev_sum + d
    }
    rev_sum / review_durations_ms.length().to_int64()
  }

  let per_item_ms = mean_work_ms + mean_review_ms
  let waves = ((remaining_items + parallel_lanes - 1) / parallel_lanes).to_int64()
  let estimated_remaining_ms = waves * per_item_ms
  EtaMeasured(
    estimated_remaining_ms~,
    mean_work_ms~,
    mean_review_ms~,
    sample_count=work_durations_ms.length() + review_durations_ms.length(),
  )
}

// ============================================================================
// SRC-057: Trusted Launch & Main Checkout Protection
// ============================================================================

///|
#derive(Eq, Debug)
pub(all) enum LaunchMode {
  LaunchInteractiveHerdrPane
  LaunchHeadlessOneShotSeat
}

///|
#derive(Eq, Debug)
pub(all) struct WorkspaceLaunchRequest {
  seat_id : String
  read_only : Bool
  requested_path : String
  resolved_real_path : String
  mode : LaunchMode
  trusted_workspace_registered : Bool
  has_cwd_sensitive_stop_hook : Bool
  skip_git_repo_check_allowed : Bool
}

///|
#derive(Eq, Debug)
pub(all) struct WorkspaceLaunchPolicy {
  protected_main_checkouts : Array[String]
  approved_isolated_roots : Array[String]
}

///|
#derive(Eq, Debug)
pub(all) struct WorkspaceLaunchDecision {
  admitted : Bool
  infra_failure_retryable : Bool
  counts_as_vote : Bool
  block_code : String
  reason : String
}

///|
/// SRC-057: Validates managed agent launch directory, preventing main-checkout
/// stop-hook hazards (e.g. clippy on `~/sherlock` even for read-only seats) and
/// enforcing trusted workspace verification before headless CLI launches.
pub fn check_managed_workspace_launch(
  policy : WorkspaceLaunchPolicy,
  req : WorkspaceLaunchRequest,
) -> WorkspaceLaunchDecision {
  if k15g_is_blank(req.requested_path) || k15g_is_blank(req.resolved_real_path) {
    return {
      admitted: false,
      infra_failure_retryable: false,
      counts_as_vote: false,
      block_code: "INVALID_WORKSPACE_PATH",
      reason: "requested_path and resolved_real_path must be non-empty",
    }
  }
  for main_checkout in policy.protected_main_checkouts {
    if k15g_path_is_same_or_under(req.requested_path, main_checkout) ||
      k15g_path_is_same_or_under(req.resolved_real_path, main_checkout) {
      let hook_note = if req.has_cwd_sensitive_stop_hook {
        " (cwd-sensitive stop hook hazard)"
      } else {
        ""
      }
      return {
        admitted: false,
        infra_failure_retryable: false,
        counts_as_vote: false,
        block_code: "MAIN_CHECKOUT_FORBIDDEN",
        reason: "managed seat " +
        req.seat_id +
        " refused in protected main checkout " +
        main_checkout +
        hook_note,
      }
    }
  }
  if policy.approved_isolated_roots.length() > 0 {
    let mut in_approved = false
    for root in policy.approved_isolated_roots {
      if k15g_path_is_same_or_under(req.resolved_real_path, root) {
        in_approved = true
        break
      }
    }
    if !in_approved {
      return {
        admitted: false,
        infra_failure_retryable: false,
        counts_as_vote: false,
        block_code: "UNAPPROVED_CHECKOUT_ROOT",
        reason: "resolved path " +
        req.resolved_real_path +
        " is outside approved isolated roots",
      }
    }
  }
  match req.mode {
    LaunchHeadlessOneShotSeat =>
      if !req.trusted_workspace_registered && !req.skip_git_repo_check_allowed {
        return {
          admitted: false,
          infra_failure_retryable: true,
          counts_as_vote: false,
          block_code: "UNTRUSTED_HEADLESS_WORKSPACE",
          reason: "headless CLI seat " +
          req.seat_id +
          " refused in untrusted workspace; retry in authorized trusted mode",
        }
      }
    LaunchInteractiveHerdrPane =>
      if !req.trusted_workspace_registered {
        return {
          admitted: false,
          infra_failure_retryable: false,
          counts_as_vote: false,
          block_code: "UNTRUSTED_WORKSPACE",
          reason: "interactive pane workspace not registered as trusted",
        }
      }
  }
  {
    admitted: true,
    infra_failure_retryable: false,
    counts_as_vote: false,
    block_code: "",
    reason: "approved isolated checkout verified",
  }
}

///|
/// SRC-057 Scenario 2: Classifies a CLI launch refusal in an untrusted
/// directory as a retryable infrastructure failure with no output or vote.
pub fn classify_cli_launch_refusal(
  stderr : String,
  exit_code : Int,
) -> WorkspaceLaunchDecision {
  if exit_code != 0 &&
    (k15g_str_contains_ci(stderr, "trusted directory") ||
    k15g_str_contains_ci(stderr, "skip-git-repo-check") ||
    k15g_str_contains_ci(stderr, "untrusted workspace")) {
    return {
      admitted: false,
      infra_failure_retryable: true,
      counts_as_vote: false,
      block_code: "HEADLESS_TRUST_REFUSAL_INFRA",
      reason: "CLI refused untrusted directory; recorded as retryable infra failure without vote",
    }
  }
  {
    admitted: exit_code == 0,
    infra_failure_retryable: false,
    counts_as_vote: false,
    block_code: if exit_code == 0 { "" } else { "LAUNCH_FAILED" },
    reason: if exit_code == 0 { "launch succeeded" } else { "non-trust launch failure" },
  }
}

// ============================================================================
// SRC-058: Git, Disk & Worktree Resource Admission
// ============================================================================

///|
#derive(Eq, Debug)
pub(all) struct HostDiskSnapshot {
  stop_flag_present : Bool
  free_gib : Int64
  unalloc_gib : Int64
  btrfs_meta_pct : Int
  global_reserve_used_bytes : Int64
}

///|
#derive(Eq, Debug)
pub(all) struct GitDiskPolicy {
  min_free_gib : Int64
  min_unalloc_gib : Int64
  max_meta_pct_when_low_unalloc : Int
  low_unalloc_meta_guard_gib : Int64
  max_worktrees_per_repo : Int
  shared_cargo_target_dir : String
  max_git_memory_gib : Int64
  max_git_tasks : Int
}

///|
pub fn default_muninn_git_disk_policy(
  shared_cargo_target_dir : String,
) -> GitDiskPolicy {
  {
    min_free_gib: 50L,
    min_unalloc_gib: 10L,
    max_meta_pct_when_low_unalloc: 80,
    low_unalloc_meta_guard_gib: 50L,
    max_worktrees_per_repo: 20,
    shared_cargo_target_dir,
    max_git_memory_gib: 8L,
    max_git_tasks: 512,
  }
}

///|
#derive(Eq, Debug)
pub(all) struct ResourceAdmissionRequest {
  is_heavy_operation : Bool
  adding_worktree : Bool
  current_worktree_count : Int
  cargo_target_dir : String?
  is_git_job : Bool
  git_args : Array[String]
  git_no_lazy_fetch_env : Bool
  wrapped_in_systemd_scope : Bool
  scope_memory_max_gib : Int64
  scope_tasks_max : Int
}

///|
#derive(Eq, Debug)
pub(all) struct ResourceAdmissionResult {
  admitted : Bool
  worktree_count_reported : Int
  worktree_over_limit : Bool
  violations : Array[String]
  effective_cargo_target_dir : String
}

///|
fn k15g_has_lazy_or_partial_git_flag(args : Array[String]) -> String? {
  for arg in args {
    let low = k15g_to_lower(arg)
    if low == "--filter" ||
      k15g_str_starts_with(low, "--filter=") ||
      k15g_str_contains(low, "blob:none") ||
      k15g_str_contains(low, "tree:0") ||
      k15g_str_contains(low, "partialclonefilter") ||
      k15g_str_contains(low, "promisor") ||
      low == "--depth" ||
      k15g_str_starts_with(low, "--depth=") ||
      k15g_str_starts_with(low, "--shallow-") {
      return Some(arg)
    }
  }
  None
}

///|
/// SRC-058: Enforces disk-governor STOP, btrfs metadata exhaustion thresholds,
/// single shared `CARGO_TARGET_DIR`, worktree inventory cap (<=20),
/// `GIT_NO_LAZY_FETCH=1`, partial/lazy-fetch rejection, and capped
/// `systemd-run` memory/task scopes.
pub fn check_git_disk_admission(
  policy : GitDiskPolicy,
  disk : HostDiskSnapshot,
  req : ResourceAdmissionRequest,
) -> ResourceAdmissionResult {
  let violations : Array[String] = []

  if disk.stop_flag_present {
    violations.push("DISK_GOVERNOR_STOP: STOP flag is active")
  }
  if disk.free_gib < policy.min_free_gib {
    violations.push(
      "DISK_FREE_BELOW_FLOOR: free_gib=" +
      disk.free_gib.to_string() +
      " < " +
      policy.min_free_gib.to_string(),
    )
  }
  if disk.unalloc_gib < policy.min_unalloc_gib {
    violations.push(
      "BTRFS_UNALLOC_BELOW_FLOOR: unalloc_gib=" +
      disk.unalloc_gib.to_string() +
      " < " +
      policy.min_unalloc_gib.to_string(),
    )
  }
  if disk.global_reserve_used_bytes > 0L {
    violations.push("BTRFS_GLOBAL_RESERVE_IN_USE")
  }
  if disk.btrfs_meta_pct > policy.max_meta_pct_when_low_unalloc &&
    disk.unalloc_gib < policy.low_unalloc_meta_guard_gib {
    violations.push(
      "BTRFS_METADATA_PRESSURE: meta_pct=" +
      disk.btrfs_meta_pct.to_string() +
      "% with unalloc_gib=" +
      disk.unalloc_gib.to_string(),
    )
  }

  let worktree_over_limit = if req.adding_worktree {
    req.current_worktree_count >= policy.max_worktrees_per_repo
  } else {
    req.current_worktree_count > policy.max_worktrees_per_repo
  }
  if req.adding_worktree && worktree_over_limit {
    violations.push(
      "WORKTREE_LIMIT_EXCEEDED: count=" +
      req.current_worktree_count.to_string() +
      " limit=" +
      policy.max_worktrees_per_repo.to_string(),
    )
  }

  let effective_target = match req.cargo_target_dir {
    None => policy.shared_cargo_target_dir
    Some(dir) => {
      let norm_req = k15g_normalize_path(dir)
      let norm_shared = k15g_normalize_path(policy.shared_cargo_target_dir)
      if !k15g_is_blank(norm_shared) && norm_req != norm_shared {
        violations.push(
          "CARGO_TARGET_DIR_NOT_SHARED: got " +
          dir +
          ", expected " +
          policy.shared_cargo_target_dir,
        )
      }
      dir
    }
  }

  if req.is_git_job {
    if !req.git_no_lazy_fetch_env {
      violations.push("GIT_NO_LAZY_FETCH_REQUIRED: must set GIT_NO_LAZY_FETCH=1")
    }
    match k15g_has_lazy_or_partial_git_flag(req.git_args) {
      Some(bad_flag) =>
        violations.push("GIT_LAZY_OR_PARTIAL_FETCH_FORBIDDEN: " + bad_flag)
      None => ()
    }
    if !req.wrapped_in_systemd_scope {
      violations.push("SYSTEMD_SCOPE_REQUIRED: git job must run in capped scope")
    } else {
      if req.scope_memory_max_gib <= 0L ||
        req.scope_memory_max_gib > policy.max_git_memory_gib {
        violations.push(
          "GIT_MEMORY_CAP_INVALID: scope_memory_max_gib=" +
          req.scope_memory_max_gib.to_string() +
          " (max " +
          policy.max_git_memory_gib.to_string() +
          "G)",
        )
      }
      if req.scope_tasks_max <= 0 || req.scope_tasks_max > policy.max_git_tasks {
        violations.push(
          "GIT_TASKS_CAP_INVALID: scope_tasks_max=" +
          req.scope_tasks_max.to_string() +
          " (max " +
          policy.max_git_tasks.to_string() +
          ")",
        )
      }
    }
  } else if req.is_heavy_operation && !req.wrapped_in_systemd_scope {
    violations.push("SYSTEMD_SCOPE_REQUIRED: heavy build/job requires MemoryMax scope")
  }

  {
    admitted: violations.length() == 0,
    worktree_count_reported: req.current_worktree_count,
    worktree_over_limit,
    violations,
    effective_cargo_target_dir: effective_target,
  }
}

// ============================================================================
// SRC-059: Referenced Artifact Retention & Audited Graph Relocation
// ============================================================================

///|
#derive(Eq, Debug)
pub(all) enum ArtifactRetentionKind {
  RetentionGitBranch
  RetentionGitWorktree
  RetentionBoundFile
  RetentionGraphSnapshot
}

///|
#derive(Eq, Debug)
pub(all) struct ArtifactPurgeCandidate {
  id : String
  kind : ArtifactRetentionKind
  cargo_pinned : Bool
  private_unrecovered_ref : Bool
  active_cell_lease : Bool
  external_job_refs : Array[String]
  reference_inventory_known : Bool
  merged_into_integration : Bool
  remote_provenance_verified : Bool
}

///|
#derive(Eq, Debug)
pub(all) struct PurgeEvaluationItem {
  id : String
  kind : ArtifactRetentionKind
  eligible_to_retire : Bool
  protected_reasons : Array[String]
  dependencies : Array[String]
  local_outcome : String
  remote_outcome : String
}

///|
#derive(Eq, Debug)
pub(all) struct PurgePlanResult {
  retained : Array[PurgeEvaluationItem]
  eligible_retirements : Array[PurgeEvaluationItem]
  refused_unknown_refs : Array[String]
}

///|
/// SRC-059: Inventories branch/worktree/file purge candidates. Protects
/// Cargo-pinned fork branches (e.g. `forks/openvm-k15`,
/// `forks/stark-backend-k15`), private unrecovered refs, active cell leases,
/// files referenced by external job bodies, and refuses any deletion whose
/// reference inventory is unknown.
pub fn evaluate_artifact_purge(
  candidates : Array[ArtifactPurgeCandidate],
  protected_branch_pins : Array[String],
) -> PurgePlanResult {
  let retained : Array[PurgeEvaluationItem] = []
  let eligible_retirements : Array[PurgeEvaluationItem] = []
  let refused_unknown_refs : Array[String] = []

  for c in candidates {
    let protected_reasons : Array[String] = []
    let deps : Array[String] = []
    for ext in c.external_job_refs {
      deps.push("external_job:" + ext)
    }

    if !c.reference_inventory_known {
      protected_reasons.push("UNKNOWN_REFERENCE_SET")
      refused_unknown_refs.push(c.id)
    }
    if c.cargo_pinned || k15g_array_contains_str(protected_branch_pins, c.id) {
      protected_reasons.push("CARGO_PINNED_REF")
      deps.push("cargo_pin:" + c.id)
    }
    if c.private_unrecovered_ref {
      protected_reasons.push("PRIVATE_UNRECOVERED_REF")
    }
    if c.active_cell_lease {
      protected_reasons.push("ACTIVE_CELL_LEASE")
      deps.push("active_cell_lease")
    }
    if c.external_job_refs.length() > 0 {
      protected_reasons.push("EXTERNAL_JOB_BODY_REFERENCED")
    }
    match c.kind {
      RetentionGitBranch => {
        if !c.merged_into_integration {
          protected_reasons.push("UNMERGED_BRANCH")
        }
        if !c.remote_provenance_verified {
          protected_reasons.push("UNVERIFIED_REMOTE_PROVENANCE")
        }
      }
      RetentionGitWorktree =>
        if !c.merged_into_integration {
          protected_reasons.push("WORKTREE_NOT_MERGED")
        }
      RetentionBoundFile | RetentionGraphSnapshot => ()
    }

    let eligible = protected_reasons.length() == 0
    let (local_outcome, remote_outcome) = if eligible {
      match c.kind {
        RetentionGitBranch => ("delete_local_safe_d", "delete_remote_verified")
        RetentionGitWorktree => ("remove_worktree", "none")
        RetentionBoundFile | RetentionGraphSnapshot => ("retire_local", "none")
      }
    } else {
      ("retained", "retained")
    }

    let item : PurgeEvaluationItem = {
      id: c.id,
      kind: c.kind,
      eligible_to_retire: eligible,
      protected_reasons,
      dependencies: k15g_sort_strings(deps),
      local_outcome,
      remote_outcome,
    }
    if eligible {
      eligible_retirements.push(item)
    } else {
      retained.push(item)
    }
  }

  {
    retained,
    eligible_retirements,
    refused_unknown_refs: k15g_sort_strings(refused_unknown_refs),
  }
}

///|
#derive(Eq, Debug)
pub(all) struct GraphRelocationProposal {
  snapshot_id : String
  prior_path : String
  new_path : String
  prior_digest : String
  new_digest : String
  referenced_by_cut : Bool
  stop_or_transfer_fence_active : Bool
  audit_approved : Bool
  audit_record_id : String
}

///|
#derive(Eq, Debug)
pub(all) struct GraphRelocationDecision {
  admitted : Bool
  atomic_publish_allowed : Bool
  preserved_identity : String
  preserved_digest : String
  block_code : String
  reason : String
}

///|
/// SRC-059 Scenario 2: Guards graph snapshot relocations (e.g. preventing
/// unaudited graph folder moves during a lead stop or transfer fence). Requires
/// fence clearance, authorized audit approval, and preserved snapshot digest
/// and identity.
pub fn evaluate_graph_relocation(
  prop : GraphRelocationProposal,
) -> GraphRelocationDecision {
  if k15g_is_blank(prop.snapshot_id) ||
    k15g_is_blank(prop.prior_path) ||
    k15g_is_blank(prop.new_path) {
    return {
      admitted: false,
      atomic_publish_allowed: false,
      preserved_identity: prop.snapshot_id,
      preserved_digest: prop.prior_digest,
      block_code: "INVALID_RELOCATION",
      reason: "snapshot_id, prior_path, and new_path must be non-empty",
    }
  }
  if prop.stop_or_transfer_fence_active {
    return {
      admitted: false,
      atomic_publish_allowed: false,
      preserved_identity: prop.snapshot_id,
      preserved_digest: prop.prior_digest,
      block_code: "STOP_FENCE_ACTIVE",
      reason: "graph relocation blocked while lead stop or transfer fence is active",
    }
  }
  if !prop.audit_approved || k15g_is_blank(prop.audit_record_id) {
    return {
      admitted: false,
      atomic_publish_allowed: false,
      preserved_identity: prop.snapshot_id,
      preserved_digest: prop.prior_digest,
      block_code: "UNAUDITED_GRAPH_MOVE",
      reason: "graph relocation requires authorized audit approval and record ID",
    }
  }
  if k15g_is_blank(prop.prior_digest) ||
    k15g_is_blank(prop.new_digest) ||
    !constant_time_eq_str(prop.prior_digest, prop.new_digest) {
    return {
      admitted: false,
      atomic_publish_allowed: false,
      preserved_identity: prop.snapshot_id,
      preserved_digest: prop.prior_digest,
      block_code: "DIGEST_MISMATCH",
      reason: "relocated graph snapshot digest does not match registered digest",
    }
  }
  {
    admitted: true,
    atomic_publish_allowed: true,
    preserved_identity: prop.snapshot_id,
    preserved_digest: prop.prior_digest,
    block_code: "",
    reason: if prop.referenced_by_cut {
      "cut-referenced graph relocation audited and approved for atomic publication"
    } else {
      "graph relocation audited and approved for atomic publication"
    },
  }
}
