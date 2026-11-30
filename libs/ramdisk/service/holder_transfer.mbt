///|
/// Certified Cross-Model Holder Transfer (`epoch 0 -> 1`), Workspace K15 Head
/// Chaining, Outgoing Writer/Delegation Fencing, and Provider Reservation
/// Retention & `sign.recover` Reconciliation (`DMT-024`, `SCR-035`, `SCR-037`).

///|
pub const K15_TRANSFER_EVENT_DOMAIN : String = "dreamscape.k15.handoff_transfer.v1"

///|
#derive(Eq, Debug)
pub(all) struct WorkspaceControlState {
  tenant_id : String
  workspace_id : String
  mut active_holder_id : String
  mut holder_epoch : Int64
  mut k15_head_sha256_hex : String
  mut active_writer_cert_hex : String
  mut active_writer_spki_hex : String
  mut signing_delegation_active : Bool
  mut generation : Int64
  mut target_revision_hex : String
  mut live_plan_hex : String
  mut used_bytes : Int64
  mut used_inodes : Int64
  mut effect_count : Int64
}

///|
#derive(Eq, Debug)
pub(all) struct HandoffEpochTransferEvent {
  transfer_id_hex : String
  tenant_id : String
  workspace_id : String
  from_epoch : Int64
  to_epoch : Int64
  prev_k15_head_hex : String
  new_k15_head_hex : String
  outgoing_writer_cert_hex : String
  incoming_writer_cert_hex : String
  authorizing_cert_hex : String
  committed_utc_s : Int64
}

///|
/// Native provider signing reservation tracked across holder transfer (`DMT-024` Scenario 2).
#derive(Eq, Debug)
pub(all) enum ProviderReservationStatus {
  Reserved
  Reconciled
  Released
}

///|
pub fn ProviderReservationStatus::label(self : ProviderReservationStatus) -> String {
  match self {
    Reserved => "reserved"
    Reconciled => "reconciled"
    Released => "released"
  }
}

///|
pub fn parse_provider_reservation_status(s : String) -> ProviderReservationStatus {
  match s {
    "reconciled" => ProviderReservationStatus::Reconciled
    "released" => ProviderReservationStatus::Released
    _ => ProviderReservationStatus::Reserved
  }
}

///|
#derive(Eq, Debug)
pub(all) struct ProviderReservation {
  reservation_id : String
  tenant_id : String
  workspace_id : String
  intent_digest_hex : String
  owner_holder_epoch : Int64
  owner_cert_hex : String
  mut status : ProviderReservationStatus
  cost_units : Int64
  mut recovered_by_cert_hex : String
}

///|
/// Compute the deterministic next K15 head digest for a committed holder transfer event.
pub fn compute_next_k15_head_hex(
  prev_head_hex : String,
  transfer_id_hex : String,
  tenant_id : String,
  workspace_id : String,
  from_epoch : Int64,
  to_epoch : Int64,
  outgoing_cert_hex : String,
  incoming_cert_hex : String,
  authorizing_cert_hex : String,
) -> String {
  let sb = StringBuilder(capacity=512)
  sb.write_string(K15_TRANSFER_EVENT_DOMAIN)
  sb.write_char('\u0000')
  sb.write_string(prev_head_hex)
  sb.write_char('|')
  sb.write_string(transfer_id_hex)
  sb.write_char('|')
  sb.write_string(tenant_id)
  sb.write_char('|')
  sb.write_string(workspace_id)
  sb.write_char('|')
  sb.write_string(from_epoch.to_string())
  sb.write_char('|')
  sb.write_string(to_epoch.to_string())
  sb.write_char('|')
  sb.write_string(outgoing_cert_hex)
  sb.write_char('|')
  sb.write_string(incoming_cert_hex)
  sb.write_char('|')
  sb.write_string(authorizing_cert_hex)
  sha256_hex(sb.to_string())
}

///|
/// Pure validation of epoch monotonicity without Int64 wrap (`epoch_advance`).
pub fn validate_epoch_advance(
  current_epoch : Int64,
  expected_epoch : Int64,
  next_epoch : Int64,
) -> Result[Int64, ServiceDenial] {
  if current_epoch < 0L || expected_epoch < 0L {
    return Err(
      make_denial(
        @contracts.DenialCode::InvalidInput,
        "NEGATIVE_HOLDER_EPOCH",
        "holder epoch cannot be negative",
      ),
    )
  }
  if expected_epoch != current_epoch {
    return Err(
      make_denial(
        @contracts.DenialCode::AuthorizationDenied,
        "STALE_HOLDER_EPOCH",
        "transfer expected_epoch does not match live holder epoch",
      ),
    )
  }
  if current_epoch == 0x7FFFFFFFFFFFFFFFL {
    return Err(
      make_denial(
        @contracts.DenialCode::AuthorizationDenied,
        "HOLDER_EPOCH_OVERFLOW",
        "holder epoch overflow prevented",
      ),
    )
  }
  if next_epoch != expected_epoch + 1L {
    return Err(
      make_denial(
        @contracts.DenialCode::AuthorizationDenied,
        "INVALID_NEXT_EPOCH",
        "next_epoch must equal expected_epoch + 1 without wrap",
      ),
    )
  }
  Ok(next_epoch)
}
