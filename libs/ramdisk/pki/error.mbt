///|
/// Structured error types for Dreamscape X.509 PKI, PureEdDSA, CBOR, and Vault custody.
/// Every error maps deterministically to the frozen `@authority_contracts.DenialCode` contract.

///|
#derive(Eq, Debug)
pub(all) enum PkiError {
  VaultLocked(String)
  RuntimeUnavailable(String)
  DerMalformed(String)
  DerNonCanonical(String)
  CborNonCanonical(String)
  PemMalformed(String)
  InvalidInput(String)
  SizeLimitExceeded(String)
  SignatureInvalid(String)
  UnpinnedAnchor(String)
  WrongIssuer(String)
  DuplicateExtension(String)
  UnknownCriticalExtension(String)
  WrongEku(String)
  ExcessPathLen(String)
  InvalidRoleOrder(String)
  AttenuationViolation(String)
  NameConstraintViolation(String)
  CertificateExpired(String)
  ClockRollback(String)
  TicketReplayed(String)
  LaunchRevoked(String)
  PeerMismatch(String)
  KeyMismatch(String)
  QuorumInsufficient(String)
  UnauthorizedCaller(String)
  TrustEpochRollback(String)
  HolderChanged(String)
  UnsupportedProvider(String)
  BootstrapConflict(String)
  SessionRevokedOrClosed(String)
}

///|
pub fn PkiError::denial_code(self : PkiError) -> @authority_contracts.DenialCode {
  match self {
    VaultLocked(_) | RuntimeUnavailable(_) =>
      @authority_contracts.DenialCode::RuntimeUnavailable
    DerMalformed(_)
    | DerNonCanonical(_)
    | CborNonCanonical(_)
    | PemMalformed(_)
    | InvalidInput(_)
    | SizeLimitExceeded(_) => @authority_contracts.DenialCode::InvalidInput
    SignatureInvalid(_)
    | UnpinnedAnchor(_)
    | WrongIssuer(_)
    | DuplicateExtension(_)
    | UnknownCriticalExtension(_)
    | WrongEku(_)
    | ExcessPathLen(_)
    | InvalidRoleOrder(_)
    | AttenuationViolation(_)
    | NameConstraintViolation(_)
    | CertificateExpired(_)
    | ClockRollback(_)
    | TicketReplayed(_)
    | LaunchRevoked(_)
    | PeerMismatch(_)
    | KeyMismatch(_)
    | QuorumInsufficient(_)
    | UnauthorizedCaller(_)
    | TrustEpochRollback(_)
    | HolderChanged(_)
    | UnsupportedProvider(_)
    | BootstrapConflict(_)
    | SessionRevokedOrClosed(_) =>
      @authority_contracts.DenialCode::AuthorizationDenied
  }
}

///|
pub fn PkiError::exit_code(self : PkiError) -> Int {
  self.denial_code().exit_code()
}
