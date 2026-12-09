///|
/// Two-phase hot-reload offer & decode-ticket coordinator (`SWB4-243`).
///
/// Enforces:
/// 1. Publish-time offer check: verifies the offered revision matches the publisher's
///    validated record, current scene epoch, and is never older than the active scene.
/// 2. Activation-time decode-ticket check: verifies the completed decode matches the
///    exact currently issued `DecodeTicket` (ticket_id, revision, epoch, scene_revision,
///    artifact_digest, clip_id) and that no newer activation has superseded it.
///    Stale completions are discarded while leaving the active revision and clip intact.

///|
pub struct HotReloadCoordinator {
  priv mut active_scene : ActiveRuntimeScene?
  priv mut pending_ticket : DecodeTicket?
  priv mut current_epoch : Int
  priv mut next_ticket_id : Int
  priv mut discarded_offer_count : Int
  priv mut discarded_completion_count : Int
}

///|
pub fn HotReloadCoordinator::new(epoch? : Int = 1) -> HotReloadCoordinator {
  {
    active_scene: None,
    pending_ticket: None,
    current_epoch: epoch,
    next_ticket_id: 1,
    discarded_offer_count: 0,
    discarded_completion_count: 0,
  }
}

///|
pub fn HotReloadCoordinator::active_scene(
  self : HotReloadCoordinator,
) -> ActiveRuntimeScene? {
  self.active_scene
}

///|
pub fn HotReloadCoordinator::pending_ticket(
  self : HotReloadCoordinator,
) -> DecodeTicket? {
  self.pending_ticket
}

///|
pub fn HotReloadCoordinator::current_epoch(self : HotReloadCoordinator) -> Int {
  self.current_epoch
}

///|
pub fn HotReloadCoordinator::advance_epoch(self : HotReloadCoordinator) -> Int {
  self.current_epoch = self.current_epoch + 1
  self.pending_ticket = None
  self.current_epoch
}

///|
pub fn HotReloadCoordinator::discarded_offer_count(
  self : HotReloadCoordinator,
) -> Int {
  self.discarded_offer_count
}

///|
pub fn HotReloadCoordinator::discarded_completion_count(
  self : HotReloadCoordinator,
) -> Int {
  self.discarded_completion_count
}

///|
fn HotReloadCoordinator::active_rev(self : HotReloadCoordinator) -> Int {
  match self.active_scene {
    Some(s) => s.revision
    None => 0
  }
}

///|
fn manifest_has_clip(manifest : ArtifactManifest, clip_id : String) -> Bool {
  for entry in manifest.clip_map {
    if entry.clip_id == clip_id {
      return true
    }
  }
  false
}

///|
/// Phase 1 (publish-time): verify hot-reload offer against publisher's validated state
/// and current scene epoch/revision; issue a fresh decode ticket on admission.
pub fn HotReloadCoordinator::admit_offer(
  self : HotReloadCoordinator,
  offer : HotReloadOffer,
  publisher : AssetPublisher,
  boundary_frame : Int,
) -> HotReloadOutcome {
  if boundary_frame < 0 {
    self.discarded_offer_count = self.discarded_offer_count + 1
    return DiscardedStaleOffer("negative activation boundary_frame")
  }
  let published = match publisher.active_reference() {
    Some(r) => r
    None => {
      self.discarded_offer_count = self.discarded_offer_count + 1
      return DiscardedStaleOffer("publisher has no active validated artifact")
    }
  }
  let offer_matches_published = published.revision == offer.revision &&
    published.epoch == offer.epoch &&
    published.scene_revision == offer.scene_revision &&
    published.artifact_digest == offer.artifact_digest &&
    published.validation_digest == offer.validation_digest &&
    manifest_has_clip(published.manifest, offer.clip_id)

  if !v4_hot_reload_offer_admissible(
      self.active_rev(),
      self.current_epoch,
      offer.revision,
      offer.epoch,
      offer_matches_published,
    ) {
    self.discarded_offer_count = self.discarded_offer_count + 1
    return DiscardedStaleOffer(
      "offer rejected at publish-time gate (stale revision/epoch or unvalidated digest)",
    )
  }

  let ticket_id = self.next_ticket_id
  self.next_ticket_id = self.next_ticket_id + 1
  let ticket : DecodeTicket = {
    ticket_id,
    revision: offer.revision,
    epoch: offer.epoch,
    scene_revision: offer.scene_revision,
    artifact_digest: offer.artifact_digest,
    clip_id: offer.clip_id,
    boundary_frame,
  }
  self.pending_ticket = Some(ticket)
  TicketIssued(ticket)
}

///|
/// Phase 2 (activation-time): verify decode completion against the active ticket and
/// publisher durable pointer before swapping the active scene at `boundary_frame`.
pub fn HotReloadCoordinator::deliver_decode_completion(
  self : HotReloadCoordinator,
  completion : DecodeCompletion,
  publisher : AssetPublisher,
) -> HotReloadOutcome {
  let ticket = match self.pending_ticket {
    Some(t) => t
    None => {
      self.discarded_completion_count = self.discarded_completion_count + 1
      return DiscardedStaleCompletion(
        "no pending decode ticket (late or duplicate completion discarded)",
      )
    }
  }

  if !v4_decode_ticket_matches(
      ticket,
      completion,
      self.current_epoch,
      self.active_rev(),
    ) {
    self.discarded_completion_count = self.discarded_completion_count + 1
    return DiscardedStaleCompletion(
      "completion does not match current decode ticket or scene epoch/revision",
    )
  }

  // Re-verify publisher still holds this validated revision/digest at activation time
  match publisher.active_reference() {
    Some(pub_ref) =>
      if pub_ref.revision != completion.revision ||
        pub_ref.artifact_digest != completion.artifact_digest ||
        pub_ref.epoch != completion.epoch {
        self.discarded_completion_count = self.discarded_completion_count + 1
        return DiscardedStaleCompletion(
          "publisher superseded completion before activation",
        )
      }
    None => {
      self.discarded_completion_count = self.discarded_completion_count + 1
      return DiscardedStaleCompletion("publisher active reference missing")
    }
  }

  let next_scene : ActiveRuntimeScene = {
    revision: ticket.revision,
    epoch: ticket.epoch,
    scene_revision: ticket.scene_revision,
    artifact_digest: ticket.artifact_digest,
    clip_id: ticket.clip_id,
    activated_frame: ticket.boundary_frame,
  }
  self.active_scene = Some(next_scene)
  self.pending_ticket = None
  Activated(next_scene)
}
