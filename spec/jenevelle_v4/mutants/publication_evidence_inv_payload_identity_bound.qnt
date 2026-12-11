// Jenevelle v4 PublicationEvidenceModel (SWB4-241).
// Covers: requiring matching Khronos/profile validation evidence for the exact
// payload digest and scene identity prior to activating a publication.
// Out of scope: cryptographic SHA-256 implementation and OPFS file I/O.
module publication_evidence {
  pure val defect = 2

  type PubGate = {
    stagedPayload: int,
    stagedScene: int,
    validatedPayload: int,
    validatedScene: int,
    validationPassed: bool,
    activePayload: int,
    activeScene: int,
    activeValPayload: int,
    activeValScene: int,
    activeValidated: bool
  }

  var s: PubGate

  action init = s' = {
    stagedPayload: 1,
    stagedScene: 1,
    validatedPayload: 0,
    validatedScene: 0,
    validationPassed: false,
    activePayload: 0,
    activeScene: 0,
    activeValPayload: 0,
    activeValScene: 0,
    activeValidated: false
  }

  action stageCandidate = all {
    s.stagedPayload < 3,
    s.stagedScene < 3,
    s' = s.with("stagedPayload", s.stagedPayload + 1)
          .with("stagedScene", s.stagedScene + 1)
          .with("validationPassed", false)
  }

  action validateStaged = all {
    s' = s.with("validatedPayload", s.stagedPayload)
          .with("validatedScene", s.stagedScene)
          .with("validationPassed", true)
  }

  // Payload mutates after staging so validatedPayload no longer matches stagedPayload.
  action mutateStagedPayload = all {
    s.validationPassed,
    s.stagedPayload < 4,
    s' = s.with("stagedPayload", s.stagedPayload + 1)
  }

  action publishValid = all {
    s.validationPassed,
    s.validatedPayload == s.stagedPayload,
    s.validatedScene == s.stagedScene,
    s' = s.with("activePayload", s.stagedPayload)
          .with("activeScene", s.stagedScene)
          .with("activeValPayload", s.validatedPayload)
          .with("activeValScene", s.validatedScene)
          .with("activeValidated", true)
  }

  // Attempt to publish without validation passing.
  action publishUnvalidatedAttempt = all {
    not(s.validationPassed),
    val admit = if (defect == 1) true else s.validationPassed
    s' = if (admit)
      s.with("activePayload", s.stagedPayload)
       .with("activeScene", s.stagedScene)
       .with("activeValPayload", s.stagedPayload)
       .with("activeValScene", s.stagedScene)
       .with("activeValidated", false)
    else s
  }

  // Attempt to publish after staged bytes drifted from validatedPayload.
  action publishMismatchedPayloadAttempt = all {
    s.validationPassed,
    s.validatedPayload != s.stagedPayload,
    val matches = (s.validatedPayload == s.stagedPayload and s.validatedScene == s.stagedScene)
    val admit = if (defect == 2) true else matches
    s' = if (admit)
      s.with("activePayload", s.stagedPayload)
       .with("activeScene", s.stagedScene)
       .with("activeValPayload", s.validatedPayload)
       .with("activeValScene", s.validatedScene)
       .with("activeValidated", true)
    else s
  }

  action idle = s' = s

  action step = any {
    stageCandidate,
    validateStaged,
    mutateStagedPayload,
    publishValid,
    publishUnvalidatedAttempt,
    publishMismatchedPayloadAttempt,
    idle
  }

  val inv_validation_required = (s.activePayload == 0) or s.activeValidated
  val inv_payload_identity_bound =
    (s.activePayload == 0) or
    (s.activePayload == s.activeValPayload and s.activeScene == s.activeValScene)
  val inv_all = and { inv_validation_required, inv_payload_identity_bound }
  val wit_validated_publication =
    s.activePayload >= 2 and s.activeValidated and
    s.activePayload == s.activeValPayload and s.activeScene == s.activeValScene
  val not_wit_validated_publication = not(wit_validated_publication)
}
