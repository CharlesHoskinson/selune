///|
/// Silverfire v1.0.0 Q04-09 Unified Quint Plugin Configuration & Backend Adapter.
///
/// Unifies Quint invariant simulation, reachability witness checking, and
/// `--strict-mutants` mutant refutation behind ONE canonical `QuintPluginConfig`
/// and ONE uniform `Backend` plugin (`QuintBackendPlugin`), strictly capped at
/// `L1` via the dual-prelude proved kernel `@proofs.quint_plugin_effective_cap`.

///|
pub const DEFAULT_QUINT_SEED : Int = 42

///|
pub const DEFAULT_QUINT_MAX_SAMPLES : Int = 1000

///|
pub const DEFAULT_QUINT_MAX_STEPS : Int = 20

///|
#derive(Eq, Debug)
pub(all) enum QuintRunMode {
  QuintSimulation
  QuintWitnessReachability
  QuintMutantRefutation
  QuintUnifiedAll
}

///|
pub fn QuintRunMode::as_str(self : QuintRunMode) -> String {
  match self {
    QuintSimulation => "simulation"
    QuintWitnessReachability => "witness-reachability"
    QuintMutantRefutation => "mutant-refutation"
    QuintUnifiedAll => "unified-all"
  }
}

///|
/// Single shared configuration for all Quint runs (`Q04-09`):
/// model path, main module, invariants, reachability witnesses, mutant paths,
/// canonical seed, sample/step bounds, and `--strict-mutants`.
#derive(Eq, Debug)
pub(all) struct QuintPluginConfig {
  model_path : String
  main_module : String
  invariants : Array[String]
  reachability_witnesses : Array[String]
  mutant_paths : Array[String]
  seed : Int
  max_samples : Int
  max_steps : Int
  strict_mutants : Bool
  quint_bin : String
  mode : QuintRunMode
}

///|
pub fn QuintPluginConfig::new(
  model_path~ : String,
  main_module~ : String,
  invariants~ : Array[String],
  reachability_witnesses? : Array[String] = [],
  mutant_paths? : Array[String] = [],
  seed? : Int = DEFAULT_QUINT_SEED,
  max_samples? : Int = DEFAULT_QUINT_MAX_SAMPLES,
  max_steps? : Int = DEFAULT_QUINT_MAX_STEPS,
  strict_mutants? : Bool = true,
  quint_bin? : String = "quint",
  mode? : QuintRunMode = QuintUnifiedAll,
) -> QuintPluginConfig {
  {
    model_path,
    main_module,
    invariants,
    reachability_witnesses,
    mutant_paths,
    seed,
    max_samples,
    max_steps,
    strict_mutants,
    quint_bin,
    mode,
  }
}

///|
pub fn QuintPluginConfig::validate(
  self : QuintPluginConfig,
) -> Result[Unit, BackendError] {
  if is_blank_string(self.model_path) {
    return Err(QuintConfigInvalid("model_path must be non-empty"))
  }
  if is_blank_string(self.main_module) {
    return Err(QuintConfigInvalid("main_module must be non-empty"))
  }
  if is_blank_string(self.quint_bin) {
    return Err(QuintConfigInvalid("quint_bin must be non-empty"))
  }
  if self.seed < 0 {
    return Err(QuintConfigInvalid("seed must be >= 0"))
  }
  if self.max_samples <= 0 {
    return Err(QuintConfigInvalid("max_samples must be > 0"))
  }
  if self.max_steps <= 0 {
    return Err(QuintConfigInvalid("max_steps must be > 0"))
  }
  match self.mode {
    QuintSimulation | QuintUnifiedAll =>
      if self.invariants.length() == 0 {
        return Err(
          QuintConfigInvalid(
            "invariants list must not be empty for simulation/unified run",
          ),
        )
      }
    QuintWitnessReachability =>
      if self.reachability_witnesses.length() == 0 {
        return Err(
          QuintConfigInvalid(
            "reachability_witnesses must not be empty for witness mode",
          ),
        )
      }
    QuintMutantRefutation =>
      if self.mutant_paths.length() == 0 || self.invariants.length() == 0 {
        return Err(
          QuintConfigInvalid(
            "mutant_paths and invariants must not be empty for mutant refutation",
          ),
        )
      }
  }
  let seen_invs : Map[String, Bool] = Map([])
  for inv in self.invariants {
    if is_blank_string(inv) {
      return Err(QuintConfigInvalid("invariant name must be non-empty"))
    }
    if seen_invs.contains(inv) {
      return Err(QuintConfigInvalid("duplicate invariant name: " + inv))
    }
    seen_invs[inv] = true
  }
  let seen_wits : Map[String, Bool] = Map([])
  for wit in self.reachability_witnesses {
    if is_blank_string(wit) {
      return Err(QuintConfigInvalid("witness name must be non-empty"))
    }
    if seen_wits.contains(wit) {
      return Err(QuintConfigInvalid("duplicate witness name: " + wit))
    }
    seen_wits[wit] = true
  }
  let seen_muts : Map[String, Bool] = Map([])
  for mp in self.mutant_paths {
    if is_blank_string(mp) {
      return Err(QuintConfigInvalid("mutant path must be non-empty"))
    }
    if seen_muts.contains(mp) {
      return Err(QuintConfigInvalid("duplicate mutant path: " + mp))
    }
    seen_muts[mp] = true
  }
  Ok(())
}

///|
pub fn QuintPluginConfig::to_canonical_json(self : QuintPluginConfig) -> String {
  let sb = StringBuilder()
  sb.write_string("{\"invariants\":")
  write_compact_str_array(sb, self.invariants)
  sb.write_string(",\"main_module\":")
  write_quoted_json_str(sb, self.main_module)
  sb.write_string(",\"max_samples\":")
  sb.write_string(self.max_samples.to_string())
  sb.write_string(",\"max_steps\":")
  sb.write_string(self.max_steps.to_string())
  sb.write_string(",\"mode\":")
  write_quoted_json_str(sb, self.mode.as_str())
  sb.write_string(",\"model_path\":")
  write_quoted_json_str(sb, self.model_path)
  sb.write_string(",\"mutant_paths\":")
  write_compact_str_array(sb, self.mutant_paths)
  sb.write_string(",\"reachability_witnesses\":")
  write_compact_str_array(sb, self.reachability_witnesses)
  sb.write_string(",\"seed\":")
  sb.write_string(self.seed.to_string())
  sb.write_string(",\"strict_mutants\":")
  sb.write_string(if self.strict_mutants { "true" } else { "false" })
  sb.write_char('}')
  sb.to_string()
}

///|
pub fn QuintPluginConfig::config_sha256(self : QuintPluginConfig) -> String {
  sha256_utf8_hex(self.to_canonical_json())
}

///|
/// Build deterministic no-shell argv for `quint typecheck` (`W2-03`).
pub fn build_quint_typecheck_argv(
  cfg : QuintPluginConfig,
  target_path? : String = "",
) -> Array[String] {
  let path = if target_path.length() > 0 { target_path } else { cfg.model_path }
  [cfg.quint_bin, "typecheck", path]
}

///|
/// Build deterministic no-shell argv for Quint invariant simulation using the
/// shared seed and step/sample bounds (`Q04-09`).
pub fn build_quint_simulation_argv(
  cfg : QuintPluginConfig,
  invariant : String,
) -> Array[String] {
  [
    cfg.quint_bin,
    "run",
    "--main",
    cfg.main_module,
    "--invariant",
    invariant,
    "--seed",
    cfg.seed.to_string(),
    "--max-samples",
    cfg.max_samples.to_string(),
    "--max-steps",
    cfg.max_steps.to_string(),
    cfg.model_path,
  ]
}

///|
/// Build deterministic no-shell argv for Quint reachability witness checking
/// using the exact same canonical seed and bounds (`Q04-09`).
/// Witness invariants are negated predicates expected to emit `[violation]`.
pub fn build_quint_witness_argv(
  cfg : QuintPluginConfig,
  negated_witness_invariant : String,
) -> Array[String] {
  [
    cfg.quint_bin,
    "run",
    "--main",
    cfg.main_module,
    "--invariant",
    negated_witness_invariant,
    "--seed",
    cfg.seed.to_string(),
    "--max-samples",
    cfg.max_samples.to_string(),
    "--max-steps",
    cfg.max_steps.to_string(),
    cfg.model_path,
  ]
}

///|
/// Build deterministic no-shell argv for single-fault mutant refutation under
/// the exact same canonical seed and bounds (`Q04-09`, `--strict-mutants`).
pub fn build_quint_mutant_argv(
  cfg : QuintPluginConfig,
  mutant_path : String,
  mutant_module : String,
  invariant : String,
) -> Array[String] {
  [
    cfg.quint_bin,
    "run",
    "--main",
    mutant_module,
    "--invariant",
    invariant,
    "--seed",
    cfg.seed.to_string(),
    "--max-samples",
    cfg.max_samples.to_string(),
    "--max-steps",
    cfg.max_steps.to_string(),
    mutant_path,
  ]
}

///|
/// Execution phase tag for structured Quint step outcomes (`W2-03`).
#derive(Eq, Debug)
pub(all) enum QuintStepPhase {
  PhaseTypecheck
  PhaseInvariant
  PhaseWitness
  PhaseMutant
}

///|
/// One observed Quint subprocess step bound to its phase, target name, exit code,
/// stdout/stderr diagnostics, and timeout flag (`W2-03`).
#derive(Eq, Debug)
pub(all) struct QuintStepOutcome {
  phase : QuintStepPhase
  target_name : String
  exit_code : Int
  stdout : String
  stderr : String
  timed_out : Bool
}

///|
/// Classification of a single Quint subprocess step from BOTH `exit_code` AND
/// expected Quint diagnostic text (`W2-03`).
#derive(Eq, Debug)
pub(all) enum QuintStepClass {
  StepPassed
  StepViolated
  StepFailed(String)
  StepTimeout
  StepToolError(String)
}

///|
fn quint_diag_has_tool_error(combined : String) -> Bool {
  combined.contains("error: [QNT") ||
  combined.contains("Argument error") ||
  combined.contains("Syntax error") ||
  combined.contains("Type error") ||
  combined.contains("does not exist") ||
  combined.contains("Unknown argument") ||
  combined.contains("Parse error") ||
  combined.contains("ENOENT") ||
  combined.contains("EACCES") ||
  combined.contains("command not found") ||
  combined.contains("not found (given with") ||
  combined.contains("Failed to parse")
}

///|
fn quint_diag_has_violation(combined : String) -> Bool {
  combined.contains("[violation]") || combined.contains("Invariant violated")
}

///|
fn quint_diag_has_ok(combined : String) -> Bool {
  combined.contains("[ok]")
}

///|
/// Classify one Quint subprocess step using BOTH `exit_code` AND expected
/// diagnostic text (`W2-03`).
/// - Typecheck: `exit_code == 0` with zero error diagnostics => `StepPassed`, else `StepToolError`.
/// - Invariant: `exit_code == 0` with `[ok]` => `StepPassed`; `exit_code != 0` with `[violation]`
///   and no tool error => `StepViolated`; any unrelated `exit_code != 0` or missing `[ok]` => `StepToolError`.
/// - Witness / Mutant: `exit_code != 0` with `[violation]` and no tool error => `StepPassed`
///   (witness reached / mutant killed); `exit_code == 0` with `[ok]` => `StepFailed` (unreached / survived);
///   any unrelated `exit_code != 0` (parse error, missing file, bad CLI flag) => `StepToolError` (NEVER passed!).
pub fn classify_quint_step(step : QuintStepOutcome) -> QuintStepClass {
  if step.timed_out {
    return StepTimeout
  }
  let combined = step.stdout + "\n" + step.stderr
  match step.phase {
    PhaseTypecheck =>
      if step.exit_code != 0 ||
        quint_diag_has_tool_error(combined) ||
        combined.contains("error:") {
        StepToolError(
          "quint typecheck failed for " +
          step.target_name +
          " (exit_code=" +
          step.exit_code.to_string() +
          ")",
        )
      } else {
        StepPassed
      }
    PhaseInvariant =>
      if step.exit_code == 0 {
        if quint_diag_has_ok(combined) &&
          !quint_diag_has_violation(combined) &&
          !quint_diag_has_tool_error(combined) {
          StepPassed
        } else {
          StepToolError(
            "quint invariant " +
            step.target_name +
            " exited 0 without expected [ok] diagnostic",
          )
        }
      } else if quint_diag_has_violation(combined) &&
        !quint_diag_has_tool_error(combined) {
        StepViolated
      } else {
        StepToolError(
          "quint invariant " +
          step.target_name +
          " exited " +
          step.exit_code.to_string() +
          " with tool/parse error",
        )
      }
    PhaseWitness =>
      if step.exit_code != 0 {
        if quint_diag_has_violation(combined) &&
          !quint_diag_has_tool_error(combined) {
          StepPassed
        } else {
          StepToolError(
            "quint witness " +
            step.target_name +
            " exited " +
            step.exit_code.to_string() +
            " without [violation] diagnostic (tool/parse error)",
          )
        }
      } else if quint_diag_has_ok(combined) &&
        !quint_diag_has_tool_error(combined) {
        StepFailed("reachability witness not reached: " + step.target_name)
      } else {
        StepToolError(
          "quint witness " +
          step.target_name +
          " exited 0 without expected diagnostic",
        )
      }
    PhaseMutant =>
      if step.exit_code != 0 {
        if quint_diag_has_violation(combined) &&
          !quint_diag_has_tool_error(combined) {
          StepPassed
        } else {
          StepToolError(
            "quint mutant " +
            step.target_name +
            " exited " +
            step.exit_code.to_string() +
            " without [violation] diagnostic (tool/parse error)",
          )
        }
      } else if quint_diag_has_ok(combined) &&
        !quint_diag_has_tool_error(combined) {
        StepFailed("mutant survived: " + step.target_name)
      } else {
        StepToolError(
          "quint mutant " +
          step.target_name +
          " exited 0 without expected diagnostic",
        )
      }
  }
}

///|
/// Structured result returned by a Quint runner phase execution (`W2-03`).
#derive(Eq, Debug)
pub(all) struct QuintPhaseOutcome {
  typecheck_step : QuintStepOutcome?
  invariant_steps : Array[QuintStepOutcome]
  witness_steps : Array[QuintStepOutcome]
  mutant_steps : Array[QuintStepOutcome]
  invariants_checked : Int
  invariants_passed : Int
  invariant_counterexample : String?
  witnesses_checked : Int
  witnesses_reached : Int
  mutants_checked : Int
  mutants_killed : Int
  timed_out : Bool
  tool_error : String?
  exit_code : Int
  started_at : String
  finished_at : String
  host : String
}

///|
/// Deterministically assemble a `QuintPhaseOutcome` from observed per-phase step
/// outcomes (`W2-03`). Derives counts, counterexample, timeout, tool_error, and
/// aggregate exit_code directly from `classify_quint_step`.
pub fn QuintPhaseOutcome::from_steps(
  typecheck_step~ : QuintStepOutcome?,
  invariant_steps~ : Array[QuintStepOutcome],
  witness_steps~ : Array[QuintStepOutcome],
  mutant_steps~ : Array[QuintStepOutcome],
  started_at~ : String,
  finished_at~ : String,
  host~ : String,
) -> QuintPhaseOutcome {
  let mut inv_checked = 0
  let mut inv_passed = 0
  let mut inv_cex : String? = None
  let mut wit_checked = 0
  let mut wit_reached = 0
  let mut mut_checked = 0
  let mut mut_killed = 0
  let mut any_timeout = false
  let mut first_tool_err : String? = None
  let mut agg_rc = 0
  match typecheck_step {
    Some(tc) =>
      match classify_quint_step(tc) {
        StepPassed => ()
        StepTimeout => {
          any_timeout = true
          if agg_rc == 0 {
            agg_rc = 124
          }
        }
        StepToolError(msg) => {
          if first_tool_err is None {
            first_tool_err = Some(msg)
          }
          if agg_rc == 0 {
            agg_rc = if tc.exit_code != 0 { tc.exit_code } else { 1 }
          }
        }
        _ => if agg_rc == 0 { agg_rc = 1 }
      }
    None => ()
  }
  for step in invariant_steps {
    inv_checked = inv_checked + 1
    match classify_quint_step(step) {
      StepPassed => inv_passed = inv_passed + 1
      StepViolated => {
        if inv_cex is None {
          inv_cex = Some(step.target_name + " violated")
        }
        if agg_rc == 0 {
          agg_rc = 1
        }
      }
      StepTimeout => {
        any_timeout = true
        if agg_rc == 0 {
          agg_rc = 124
        }
      }
      StepToolError(msg) => {
        if first_tool_err is None {
          first_tool_err = Some(msg)
        }
        if agg_rc == 0 {
          agg_rc = if step.exit_code != 0 { step.exit_code } else { 1 }
        }
      }
      StepFailed(_) => if agg_rc == 0 { agg_rc = 1 }
    }
  }
  for step in witness_steps {
    wit_checked = wit_checked + 1
    match classify_quint_step(step) {
      StepPassed => wit_reached = wit_reached + 1
      StepTimeout => {
        any_timeout = true
        if agg_rc == 0 {
          agg_rc = 124
        }
      }
      StepToolError(msg) => {
        if first_tool_err is None {
          first_tool_err = Some(msg)
        }
        if agg_rc == 0 {
          agg_rc = if step.exit_code != 0 { step.exit_code } else { 1 }
        }
      }
      _ => ()
    }
  }
  for step in mutant_steps {
    mut_checked = mut_checked + 1
    match classify_quint_step(step) {
      StepPassed => mut_killed = mut_killed + 1
      StepTimeout => {
        any_timeout = true
        if agg_rc == 0 {
          agg_rc = 124
        }
      }
      StepToolError(msg) => {
        if first_tool_err is None {
          first_tool_err = Some(msg)
        }
        if agg_rc == 0 {
          agg_rc = if step.exit_code != 0 { step.exit_code } else { 1 }
        }
      }
      _ => ()
    }
  }
  {
    typecheck_step,
    invariant_steps,
    witness_steps,
    mutant_steps,
    invariants_checked: inv_checked,
    invariants_passed: inv_passed,
    invariant_counterexample: inv_cex,
    witnesses_checked: wit_checked,
    witnesses_reached: wit_reached,
    mutants_checked: mut_checked,
    mutants_killed: mut_killed,
    timed_out: any_timeout,
    tool_error: first_tool_err,
    exit_code: agg_rc,
    started_at,
    finished_at,
    host,
  }
}

///|
fn find_unique_step(
  steps : Array[QuintStepOutcome],
  phase : QuintStepPhase,
  target_name : String,
) -> Result[QuintStepOutcome, String] {
  let mut found : QuintStepOutcome? = None
  for s in steps {
    if s.phase == phase && s.target_name == target_name {
      match found {
        Some(_) => return Err("duplicate step for " + target_name)
        None => found = Some(s)
      }
    }
  }
  match found {
    Some(s) => Ok(s)
    None => Err("missing step for " + target_name)
  }
}

///|
/// Classify a unified Quint execution outcome strictly into the 10-word
/// Silverfire `EvidenceVerdict` vocabulary (`Q04-01`, `Q04-09`, `W2-03`).
/// Binds EVERY expected phase (`typecheck`, `invariants`, `witnesses`, `mutants`)
/// AND every configured named invariant, witness, and mutant to its actual observed
/// `QuintStepOutcome`, inspecting BOTH `exit_code` AND expected diagnostic text.
/// Never reports `passed` on partial execution, omitted phases, or tool/parse errors.
pub fn classify_quint_phase_verdict(
  cfg : QuintPluginConfig,
  outcome : QuintPhaseOutcome,
) -> EvidenceVerdict {
  match outcome.tool_error {
    Some(_) => return VerdictToolError
    None => ()
  }
  if outcome.timed_out {
    return VerdictTimeout
  }
  // 1. Typecheck phase is ALWAYS required (W2-03)
  match outcome.typecheck_step {
    None => return VerdictFailed
    Some(tc) => {
      if tc.phase != PhaseTypecheck || tc.target_name != cfg.model_path {
        return VerdictFailed
      }
      match classify_quint_step(tc) {
        StepPassed => ()
        StepTimeout => return VerdictTimeout
        StepToolError(_) => return VerdictToolError
        _ => return VerdictFailed
      }
    }
  }
  // 2. Check invariants phase coverage & per-item diagnostics
  let require_invs = match cfg.mode {
    QuintSimulation | QuintUnifiedAll | QuintMutantRefutation => true
    QuintWitnessReachability => false
  }
  if require_invs {
    if cfg.invariants.length() == 0 ||
      outcome.invariants_checked < cfg.invariants.length() {
      return VerdictFailed
    }
    let mut had_cex = outcome.invariant_counterexample is Some(_) ||
      outcome.invariants_passed < outcome.invariants_checked
    for inv in cfg.invariants {
      match find_unique_step(outcome.invariant_steps, PhaseInvariant, inv) {
        Err(_) => return VerdictFailed
        Ok(step) =>
          match classify_quint_step(step) {
            StepPassed => ()
            StepViolated => had_cex = true
            StepTimeout => return VerdictTimeout
            StepToolError(_) => return VerdictToolError
            StepFailed(_) => return VerdictFailed
          }
      }
    }
    if had_cex {
      return VerdictCounterexample
    }
    if outcome.invariants_passed < cfg.invariants.length() {
      return VerdictFailed
    }
  }
  // 3. Check reachability witnesses phase coverage & per-item diagnostics
  let require_wits = match cfg.mode {
    QuintWitnessReachability => true
    QuintUnifiedAll => cfg.reachability_witnesses.length() > 0
    QuintSimulation | QuintMutantRefutation => false
  }
  if require_wits {
    if cfg.reachability_witnesses.length() == 0 ||
      outcome.witnesses_checked < cfg.reachability_witnesses.length() {
      return VerdictFailed
    }
    let mut any_wit_failed = false
    for wit in cfg.reachability_witnesses {
      match find_unique_step(outcome.witness_steps, PhaseWitness, wit) {
        Err(_) => return VerdictFailed
        Ok(step) =>
          match classify_quint_step(step) {
            StepPassed => ()
            StepTimeout => return VerdictTimeout
            StepToolError(_) => return VerdictToolError
            StepFailed(_) | StepViolated => any_wit_failed = true
          }
      }
    }
    if any_wit_failed ||
      outcome.witnesses_reached < cfg.reachability_witnesses.length() {
      return VerdictFailed
    }
  }
  // 4. Check strict mutants phase coverage & per-item diagnostics
  let require_muts = match cfg.mode {
    QuintMutantRefutation => true
    QuintUnifiedAll => cfg.mutant_paths.length() > 0
    QuintSimulation | QuintWitnessReachability => false
  }
  if require_muts {
    if cfg.mutant_paths.length() == 0 ||
      outcome.mutants_checked < cfg.mutant_paths.length() {
      return VerdictFailed
    }
    let mut any_mut_survived = false
    for mp in cfg.mutant_paths {
      match find_unique_step(outcome.mutant_steps, PhaseMutant, mp) {
        Err(_) => return VerdictFailed
        Ok(step) =>
          match classify_quint_step(step) {
            StepPassed => ()
            StepTimeout => return VerdictTimeout
            StepToolError(_) => return VerdictToolError
            StepFailed(_) | StepViolated => any_mut_survived = true
          }
      }
    }
    if cfg.strict_mutants &&
      (any_mut_survived || outcome.mutants_killed < cfg.mutant_paths.length()) {
      return VerdictFailed
    }
  }
  // 5. Inspect aggregate exit_code (W2-03: non-zero exit never classifies as passed)
  if outcome.exit_code != 0 {
    return VerdictToolError
  }
  if outcome.invariants_checked == 0 &&
    outcome.witnesses_checked == 0 &&
    outcome.mutants_checked == 0 {
    return VerdictUnknown
  }
  VerdictPassed
}

///|
/// Unified Quint Backend plugin (`Q04-09`) implementing the uniform `Backend` trait.
/// Strictly capped at `L1` via `@proofs.quint_plugin_effective_cap`.
pub struct QuintBackendPlugin {
  tool_id : String
  config : QuintPluginConfig
  declared_max : LatticeLevel
  plugin_version : String
  executor : (QuintPluginConfig, BackendRequest) -> QuintPhaseOutcome
}

///|
pub fn QuintBackendPlugin::new(
  tool_id~ : String,
  config~ : QuintPluginConfig,
  declared_max? : LatticeLevel = LatticeLevel::TierL1,
  plugin_version? : String = "1.0.0",
  executor~ : (QuintPluginConfig, BackendRequest) -> QuintPhaseOutcome,
) -> QuintBackendPlugin {
  { tool_id, config, declared_max, plugin_version, executor }
}

///|
pub impl Backend for QuintBackendPlugin with manifest(self) {
  {
    tool_id: self.tool_id,
    backend_family: BackendFamily::FamilyQuint,
    max_evidence_level: Some(self.declared_max),
    supported_modes: [
      BackendMode::ModeSimulation,
      BackendMode::ModeWitnessReachability,
      BackendMode::ModeMutantRefutation,
    ],
    plugin_version: self.plugin_version,
  }
}

///|
pub impl Backend for QuintBackendPlugin with invoke(self, req) {
  match self.config.validate() {
    Ok(_) => ()
    Err(e) => return Err(e)
  }
  let clamped_rank = @proofs.quint_plugin_effective_cap(
    self.declared_max.to_rank(),
  )
  let effective_lvl = LatticeLevel::from_rank(clamped_rank)
  let outcome = (self.executor)(self.config, req)
  let verdict = classify_quint_phase_verdict(self.config, outcome)
  let first_inv = if self.config.invariants.length() > 0 {
    self.config.invariants[0]
  } else {
    "inv_all"
  }
  let cmd = build_quint_simulation_argv(self.config, first_inv)
  let typecheck_ok = match outcome.typecheck_step {
    Some(tc) => classify_quint_step(tc) == StepPassed
    None => false
  }
  let exts : Array[BackendExtensionSlot] = [
    { key: "x-q04.quint_config_sha256", value: ExtString(self.config.config_sha256()) },
    { key: "x-q04.quint_invariants_checked", value: ExtInt(outcome.invariants_checked) },
    { key: "x-q04.quint_invariants_expected", value: ExtInt(self.config.invariants.length()) },
    { key: "x-q04.quint_invariants_passed", value: ExtInt(outcome.invariants_passed) },
    { key: "x-q04.quint_max_samples", value: ExtInt(self.config.max_samples) },
    { key: "x-q04.quint_max_steps", value: ExtInt(self.config.max_steps) },
    { key: "x-q04.quint_mutants_checked", value: ExtInt(outcome.mutants_checked) },
    { key: "x-q04.quint_mutants_expected", value: ExtInt(self.config.mutant_paths.length()) },
    { key: "x-q04.quint_mutants_killed", value: ExtInt(outcome.mutants_killed) },
    { key: "x-q04.quint_seed", value: ExtInt(self.config.seed) },
    { key: "x-q04.quint_strict_mutants", value: ExtBool(self.config.strict_mutants) },
    { key: "x-q04.quint_typecheck_passed", value: ExtBool(typecheck_ok) },
    { key: "x-q04.quint_witnesses_checked", value: ExtInt(outcome.witnesses_checked) },
    { key: "x-q04.quint_witnesses_expected", value: ExtInt(self.config.reachability_witnesses.length()) },
    { key: "x-q04.quint_witnesses_reached", value: ExtInt(outcome.witnesses_reached) },
  ]
  BackendReceipt::create(
    kind=BackendReceiptKind::Evidence,
    result=verdict,
    evidence_level=effective_lvl,
    tree=req.tree,
    dirty_count=req.dirty_count,
    dirty_paths=req.dirty_paths,
    row=req.row,
    method_name=req.method_name,
    backend=self.tool_id,
    checker_digest=req.checker_digest,
    toolchain_digest=req.toolchain_digest,
    limits=req.limits,
    reads=req.reads,
    issuer={ id: self.tool_id, role: BackendIssuerRole::BackendLane },
    provenance={
      started_at: outcome.started_at,
      finished_at: outcome.finished_at,
      exit_code: outcome.exit_code,
      tool: self.config.quint_bin,
      command: cmd,
      host: outcome.host,
    },
    extensions=exts,
  )
}

///|
fn find_ext_int(
  exts : Array[BackendExtensionSlot],
  key : String,
) -> Int? {
  for e in exts {
    if e.key == key {
      match e.value {
        ExtInt(n) => return Some(n)
        _ => return None
      }
    }
  }
  None
}

///|
fn find_ext_str(
  exts : Array[BackendExtensionSlot],
  key : String,
) -> String? {
  for e in exts {
    if e.key == key {
      match e.value {
        ExtString(s) => return Some(s)
        _ => return None
      }
    }
  }
  None
}

///|
/// Gate audit (`Q04-09` negative control): verify that a Quint runner output
/// conforms to `silverfire-evidence/2`, stays capped at `<= L1`, and matches the
/// canonical shared `QuintPluginConfig` seed, sample/step bounds, and config digest.
/// Rejects legacy duplicate Quint runner outputs with divergent seeds/bounds or
/// bespoke JSON formats.
pub fn audit_quint_runner_output(
  canonical_cfg : QuintPluginConfig,
  raw_json : String,
) -> Result[BackendReceipt, BackendError] {
  match canonical_cfg.validate() {
    Ok(_) => ()
    Err(e) => return Err(e)
  }
  let rec = match parse_backend_receipt_json(raw_json) {
    Ok(r) => r
    Err(e) =>
      return Err(
        LegacyQuintRunnerRejected(
          "non-silverfire-evidence/2 Quint runner output rejected: " +
          e.to_string(),
        ),
      )
  }
  if !@proofs.backend_receipt_kind_allowed(
      rec.kind.code(),
      rec.issuer.role.code(),
    ) {
    return Err(
      ForbiddenReceiptKind(
        kind=rec.kind.as_str(),
        issuer_role=rec.issuer.role.as_str(),
      ),
    )
  }
  let cap_rank = @proofs.quint_plugin_effective_cap(3)
  if !@proofs.receipt_level_within_cap(rec.evidence_level.to_rank(), cap_rank) {
    return Err(
      EvidenceLevelExceedsCap(
        claimed=rec.evidence_level,
        effective_cap=LatticeLevel::TierL1,
      ),
    )
  }
  match find_ext_int(rec.extensions, "x-q04.quint_seed") {
    Some(s) =>
      if s != canonical_cfg.seed {
        return Err(
          LegacyQuintRunnerRejected(
            "divergent Quint seed " +
            s.to_string() +
            " != canonical " +
            canonical_cfg.seed.to_string(),
          ),
        )
      }
    None =>
      return Err(
        LegacyQuintRunnerRejected("missing x-q04.quint_seed in Quint receipt"),
      )
  }
  match find_ext_int(rec.extensions, "x-q04.quint_max_samples") {
    Some(ms) =>
      if ms != canonical_cfg.max_samples {
        return Err(
          LegacyQuintRunnerRejected(
            "divergent Quint max_samples " +
            ms.to_string() +
            " != canonical " +
            canonical_cfg.max_samples.to_string(),
          ),
        )
      }
    None =>
      return Err(
        LegacyQuintRunnerRejected(
          "missing x-q04.quint_max_samples in Quint receipt",
        ),
      )
  }
  match find_ext_int(rec.extensions, "x-q04.quint_max_steps") {
    Some(st) =>
      if st != canonical_cfg.max_steps {
        return Err(
          LegacyQuintRunnerRejected(
            "divergent Quint max_steps " +
            st.to_string() +
            " != canonical " +
            canonical_cfg.max_steps.to_string(),
          ),
        )
      }
    None =>
      return Err(
        LegacyQuintRunnerRejected(
          "missing x-q04.quint_max_steps in Quint receipt",
        ),
      )
  }
  match find_ext_str(rec.extensions, "x-q04.quint_config_sha256") {
    Some(h) =>
      if h != canonical_cfg.config_sha256() {
        return Err(
          LegacyQuintRunnerRejected(
            "divergent Quint config digest " +
            h +
            " != canonical " +
            canonical_cfg.config_sha256(),
          ),
        )
      }
    None =>
      return Err(
        LegacyQuintRunnerRejected(
          "missing x-q04.quint_config_sha256 in Quint receipt",
        ),
      )
  }
  // W2-03: require explicit deterministic --seed in provenance command
  let mut has_seed_flag = false
  let seed_str = canonical_cfg.seed.to_string()
  for i = 0; i < rec.provenance.command.length(); i = i + 1 {
    let tok = rec.provenance.command[i]
    if tok == "--seed=" + seed_str {
      has_seed_flag = true
      break
    }
    if tok == "--seed" &&
      i + 1 < rec.provenance.command.length() &&
      rec.provenance.command[i + 1] == seed_str {
      has_seed_flag = true
      break
    }
  }
  if !has_seed_flag {
    return Err(
      LegacyQuintRunnerRejected(
        "Quint command missing explicit deterministic --seed " + seed_str,
      ),
    )
  }
  // W2-03: require complete phase/item coverage when receipt claims passed
  if rec.result == VerdictPassed {
    if fb_ext_bool(
        rec.extensions, "x-q04.quint_typecheck_passed", "x-q04.quint_typecheck_passed",
      ) !=
      Some(true) {
      return Err(
        LegacyQuintRunnerRejected(
          "Quint receipt claims passed without typecheck phase passing",
        ),
      )
    }
    match find_ext_int(rec.extensions, "x-q04.quint_invariants_checked") {
      Some(n) =>
        if n < canonical_cfg.invariants.length() {
          return Err(
            LegacyQuintRunnerRejected(
              "Quint receipt claims passed with incomplete invariant coverage",
            ),
          )
        }
      None =>
        return Err(
          LegacyQuintRunnerRejected(
            "missing x-q04.quint_invariants_checked in Quint receipt",
          ),
        )
    }
    match find_ext_int(rec.extensions, "x-q04.quint_witnesses_checked") {
      Some(n) =>
        if n < canonical_cfg.reachability_witnesses.length() {
          return Err(
            LegacyQuintRunnerRejected(
              "Quint receipt claims passed with incomplete witness coverage",
            ),
          )
        }
      None =>
        return Err(
          LegacyQuintRunnerRejected(
            "missing x-q04.quint_witnesses_checked in Quint receipt",
          ),
        )
    }
    match find_ext_int(rec.extensions, "x-q04.quint_mutants_checked") {
      Some(n) =>
        if n < canonical_cfg.mutant_paths.length() {
          return Err(
            LegacyQuintRunnerRejected(
              "Quint receipt claims passed with incomplete mutant coverage",
            ),
          )
        }
      None =>
        return Err(
          LegacyQuintRunnerRejected(
            "missing x-q04.quint_mutants_checked in Quint receipt",
          ),
        )
    }
  }
  Ok(rec)
}
