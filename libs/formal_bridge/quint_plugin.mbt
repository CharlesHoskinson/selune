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
  for inv in self.invariants {
    if is_blank_string(inv) {
      return Err(QuintConfigInvalid("invariant name must be non-empty"))
    }
  }
  for wit in self.reachability_witnesses {
    if is_blank_string(wit) {
      return Err(QuintConfigInvalid("witness name must be non-empty"))
    }
  }
  for mp in self.mutant_paths {
    if is_blank_string(mp) {
      return Err(QuintConfigInvalid("mutant path must be non-empty"))
    }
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
/// Structured result returned by a Quint runner phase execution.
#derive(Eq, Debug)
pub(all) struct QuintPhaseOutcome {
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
/// Classify a unified Quint execution outcome strictly into the 10-word
/// Silverfire `EvidenceVerdict` vocabulary (`Q04-01`, `Q04-09`).
/// - Tool failure => `tool-error`
/// - Timeout => `timeout`
/// - Invariant violation => `counterexample`
/// - Missing witness or surviving mutant (under `strict_mutants`) => `failed`
/// - All checked invariants passed, witnesses reached, mutants killed => `passed`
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
  if outcome.invariant_counterexample is Some(_) ||
    outcome.invariants_passed < outcome.invariants_checked {
    return VerdictCounterexample
  }
  if outcome.witnesses_reached < outcome.witnesses_checked {
    return VerdictFailed
  }
  if cfg.strict_mutants && outcome.mutants_killed < outcome.mutants_checked {
    return VerdictFailed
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
  let exts : Array[BackendExtensionSlot] = [
    { key: "x-q04.quint_config_sha256", value: ExtString(self.config.config_sha256()) },
    { key: "x-q04.quint_max_samples", value: ExtInt(self.config.max_samples) },
    { key: "x-q04.quint_max_steps", value: ExtInt(self.config.max_steps) },
    { key: "x-q04.quint_mutants_checked", value: ExtInt(outcome.mutants_checked) },
    { key: "x-q04.quint_mutants_killed", value: ExtInt(outcome.mutants_killed) },
    { key: "x-q04.quint_seed", value: ExtInt(self.config.seed) },
    { key: "x-q04.quint_strict_mutants", value: ExtBool(self.config.strict_mutants) },
    { key: "x-q04.quint_witnesses_checked", value: ExtInt(outcome.witnesses_checked) },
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
  Ok(rec)
}
