///|
/// Errors raised during end-to-end sandboxed validation.
#derive(Eq, Debug)
pub(all) enum ValidationError {
  SandboxPolicy(SandboxPolicyError)
  CacheFailure(@cache.CacheError)
  EvidenceFailure(@ev.EvidenceError)
}

///|
/// Request to validate a single obligation against a scoped candidate worktree.
#derive(Eq, Debug)
pub(all) struct ValidationRequest {
  candidate : String
  candidate_dir : String
  closure_digest : String
  definitions : Array[String]
  obligation : String
  specification_digest : String
  method_kind : ValidationMethod
  toolchain_digest : String
  flags : Array[String]
  timeout_s : Int
  memory_mb : Int?
  mount_mode : CandidateMountMode
  solver_bins : Array[String]
}

///|
/// Complete validation deliverable: immutable record, DSSE in-toto/SLSA envelope,
/// OASIS SARIF v2.1.0 report, cache outcome, cache key, and audited bwrap argv.
#derive(Eq, Debug)
pub(all) struct ValidationBundle {
  record : @ev.EvidenceRecord
  attestation : @ev.DsseEnvelope
  sarif_json : String
  cache_outcome : @cache.LookupOutcome
  cache_key : String
  bwrap_argv : Array[String]
}

///|
/// Trusted sandboxed validation worker orchestrating:
/// - Hardened Bubblewrap (`--unshare-net`) invocation construction & security audit
/// - Content-addressed evidence cache keyed on (obligation, method, spec_digest, closure, toolchain, flags, execution_policy)
/// - Immutable schema-validated `moonbit-evidence/1` recording in an append-only ledger
/// - DSSE in-toto/SLSA provenance attestation signing with supervisor-provisioned key
/// - OASIS SARIF v2.1.0 diagnostic export
pub struct ValidationWorker {
  priv worker_id : String
  priv writer_secret : Bytes
  priv attestation_keyid : String
  priv attestation_key : Bytes
  priv moon_home : String
  priv cache : @cache.EvidenceCache
  priv ledger : @ev.EvidenceLedger
}

///|
pub fn ValidationWorker::new(
  worker_id~ : String,
  writer_secret~ : Bytes,
  attestation_keyid~ : String,
  attestation_key~ : Bytes,
  moon_home~ : String,
  cache~ : @cache.EvidenceCache,
  ledger~ : @ev.EvidenceLedger,
) -> ValidationWorker {
  {
    worker_id,
    writer_secret,
    attestation_keyid,
    attestation_key,
    moon_home,
    cache,
    ledger,
  }
}

///|
/// Execute or reuse cached validation for `req`, using `exec_sandbox` to invoke `bwrap_argv`.
pub fn ValidationWorker::validate(
  self : ValidationWorker,
  req : ValidationRequest,
  exec_sandbox : (Array[String], Int) -> RawExecutionResult,
) -> Result[ValidationBundle, ValidationError] {
  let mem = req.memory_mb.unwrap_or(2048)
  let spec = SandboxSpec::default(
    candidate_dir=req.candidate_dir,
    moon_home=self.moon_home,
    timeout_s=req.timeout_s,
    memory_mb=mem,
    mount_mode=req.mount_mode,
    solver_bins=req.solver_bins,
  )
  let bwrap_argv = match build_bwrap_argv(spec, req.method_kind, req.flags) {
    Ok(a) => a
    Err(e) => return Err(SandboxPolicy(e))
  }
  match verify_bwrap_argv_hermetic(bwrap_argv) {
    Ok(_) => ()
    Err(e) => return Err(SandboxPolicy(e))
  }

  let key_input : @cache.CacheKeyInput = {
    obligation: req.obligation,
    method_name: req.method_kind.as_str(),
    specification_digest: req.specification_digest,
    closure_digest: req.closure_digest,
    toolchain_digest: req.toolchain_digest,
    flags: req.flags,
    execution_policy: spec.execution_policy(),
  }
  let cache_key = @cache.compute_cache_key(key_input)
  let captured_diags : Array[@ev.Diagnostic] = []

  let run_fresh = fn() -> @ev.EvidenceRecord {
    let raw = exec_sandbox(bwrap_argv, req.timeout_s)
    let (status, extra_assumptions) = classify_execution(req.method_kind, raw)
    let diags = parse_moon_diagnostics(
      raw.stdout + "\n" + raw.stderr,
      req.method_kind,
    )
    captured_diags.clear()
    for d in diags {
      captured_diags.push(d)
    }
    let assumptions : Array[String] = [
      "sandbox:bwrap-unshare-net", "locale:C", "tz:UTC",
    ]
    for a in extra_assumptions {
      assumptions.push(a)
    }
    let receipt = compute_receipt_digest(req.method_kind, req.flags, raw)
    @ev.EvidenceRecord::create(
      subject=@ev.EvidenceSubject::new(
        req.candidate,
        req.closure_digest,
        req.definitions,
      ),
      claim=@ev.EvidenceClaim::new(req.obligation, req.specification_digest),
      method_name=req.method_kind.as_str(),
      toolchain_digest=req.toolchain_digest,
      limits=@ev.EvidenceLimits::new(req.timeout_s, memory_mb=req.memory_mb),
      assumptions~,
      result=status,
      receipt_digest=receipt,
    )
  }

  let (cache_outcome, record) = match
    self.cache.lookup_or_run(
      writer_id=self.worker_id,
      writer_secret=self.writer_secret,
      key_input~,
      candidate=req.candidate,
      definitions=req.definitions,
      run_fresh~,
    ) {
    Ok(pair) => pair
    Err(e) => return Err(CacheFailure(e))
  }

  match record.validate_schema_v1() {
    Ok(_) => ()
    Err(e) => return Err(EvidenceFailure(e))
  }

  match self.ledger.append(record) {
    Ok(_) => ()
    Err(e) => return Err(EvidenceFailure(e))
  }

  let attestation = @ev.sign_intoto_slsa(
    record,
    self.attestation_key,
    self.attestation_keyid,
    req.flags,
  )
  let sarif_json = @ev.export_sarif_v2_1_0(record, captured_diags)
  Ok({ record, attestation, sarif_json, cache_outcome, cache_key, bwrap_argv })
}
