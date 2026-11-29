///|
/// Content-addressed evidence cache key (Architecture Sec 8).
#derive(Eq, Debug)
pub(all) struct EvidenceCacheKey {
  closure_digest : String
  obligation_id : String
  verification_method : String
  toolchain_digest : String
}

///|
pub fn EvidenceCacheKey::canonical_string(self : EvidenceCacheKey) -> String {
  "\{self.toolchain_digest}|\{self.closure_digest}|\{self.obligation_id}|\{self.verification_method}"
}

///|
/// Closure-injectable content-addressed evidence cache adapter.
/// Returning `Err(msg)` models cache outage, forcing graceful fallback to fresh
/// sandbox validation (Architecture Sec 22: "Evidence cache unavailable -> Run the checks fresh").
pub(all) struct EvidenceCacheAdapter {
  lookup : (EvidenceCacheKey) -> Result[@rt.EvidenceVerdict?, String]
  put : (EvidenceCacheKey, @rt.EvidenceVerdict) -> Result[Unit, String]
  mark_superseded_by_closure : (String) -> Int
}

///|
/// Strictly verify that an `EvidenceVerdict` is validly bound to the exact candidate,
/// closure digest, and toolchain digest, is not superseded, and carries an acceptable
/// terminal status (`Proved` or `Passed` only — NEVER upgrades `Timeout`, `Unknown`, etc.).
pub fn verify_evidence_binding(
  verdict : @rt.EvidenceVerdict,
  expected_candidate : String,
  expected_closure : String,
  expected_toolchain : String,
) -> Result[Unit, QueueError] {
  if verdict.subject_candidate != expected_candidate {
    return Err(
      WrongCandidateEvidence(expected_candidate, verdict.subject_candidate),
    )
  }
  if verdict.closure_digest != expected_closure || expected_closure.is_empty() {
    return Err(
      EvidenceClosureMismatch(
        expected_candidate,
        expected_closure,
        verdict.closure_digest,
      ),
    )
  }
  if verdict.toolchain_digest != expected_toolchain {
    return Err(
      EvidenceToolchainMismatch(expected_toolchain, verdict.toolchain_digest),
    )
  }
  if verdict.superseded {
    return Err(EvidenceSuperseded(verdict.evidence_id))
  }
  if !verdict.status.is_acceptable_terminal() {
    return Err(EvidenceNotAcceptable(verdict.obligation_id, verdict.status))
  }
  Ok(())
}

///|
/// Deterministic in-memory content-addressed evidence cache with fault-injection toggle.
pub struct InMemoryEvidenceCache {
  entries : Map[String, @rt.EvidenceVerdict]
  mut unavailable : Bool
}

///|
pub fn InMemoryEvidenceCache::new() -> InMemoryEvidenceCache {
  { entries: Map([]), unavailable: false }
}

///|
pub fn InMemoryEvidenceCache::set_unavailable(
  self : InMemoryEvidenceCache,
  flag : Bool,
) -> Unit {
  self.unavailable = flag
}

///|
pub fn InMemoryEvidenceCache::as_adapter(
  self : InMemoryEvidenceCache,
) -> EvidenceCacheAdapter {
  {
    lookup: key => {
      if self.unavailable {
        return Err("evidence cache unavailable")
      }
      match self.entries.get(key.canonical_string()) {
        Some(v) => if v.superseded { Ok(None) } else { Ok(Some(v)) }
        None => Ok(None)
      }
    },
    put: (key, verdict) => {
      if self.unavailable {
        return Err("evidence cache unavailable")
      }
      self.entries[key.canonical_string()] = verdict
      Ok(())
    },
    mark_superseded_by_closure: closure_digest => {
      let mut count = 0
      let keys : Array[String] = []
      self.entries.each((k, v) => {
        if v.closure_digest == closure_digest && !v.superseded {
          keys.push(k)
        }
      })
      for k in keys {
        match self.entries.get(k) {
          Some(v) => {
            self.entries[k] = { ..v, superseded: true }
            count = count + 1
          }
          None => ()
        }
      }
      count
    },
  }
}
