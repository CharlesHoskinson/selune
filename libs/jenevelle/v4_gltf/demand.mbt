///|
/// Active asset demand scheduler and network-log auditor (`SWB4-045`).
/// Ensures initial route and scene switches schedule ONLY the selected core
/// revision and clip while secondary clips, contact sheets, and optional decoders
/// remain deferred until explicitly demanded.

///|
/// Stateful demand controller for a Jenevelle v4 route (`SWB4-045`).
pub struct V4AssetDemandController {
  priv mut route : V4RouteManifest
  priv mut selected_revision : Int
  priv mut selected_clip_id : String
  priv scheduled_resources : Array[V4ResourceKind]
  priv deferred_resources : Array[V4ResourceKind]
  priv network_log : Array[V4NetworkRequest]
  priv mut next_seq : Int
}

///|
fn build_deferred_list(route : V4RouteManifest) -> Array[V4ResourceKind] {
  let deferred : Array[V4ResourceKind] = []
  for i = 0; i < route.secondary_clip_ids.length(); i = i + 1 {
    deferred.push(
      V4ResourceKind::SecondaryClipAsset(
        revision=route.scene_revision,
        clip_id=route.secondary_clip_ids[i],
      ),
    )
  }
  for i = 0; i < route.contact_sheet_ids.length(); i = i + 1 {
    deferred.push(
      V4ResourceKind::ContactSheet(
        revision=route.scene_revision,
        shot_id=route.contact_sheet_ids[i],
      ),
    )
  }
  for i = 0; i < route.optional_decoders.length(); i = i + 1 {
    deferred.push(
      V4ResourceKind::OptionalDecoder(extension=route.optional_decoders[i]),
    )
  }
  deferred
}

///|
fn remove_from_deferred(
  deferred : Array[V4ResourceKind],
  target : V4ResourceKind,
) -> Unit {
  let mut idx = -1
  for i = 0; i < deferred.length(); i = i + 1 {
    if deferred[i] == target {
      idx = i
    }
  }
  if idx >= 0 {
    let _ = deferred.remove(idx)
  }
}

///|
/// Opens an initial route, scheduling ONLY the core active clip/revision and
/// deferring all secondary clips, contact sheets, and optional decoders (`SWB4-045`).
pub fn V4AssetDemandController::open_route(
  route : V4RouteManifest,
) -> V4AssetDemandController {
  let primary = V4ResourceKind::CoreClipAsset(
    revision=route.scene_revision,
    clip_id=route.core_clip_id,
  )
  let deferred = build_deferred_list(route)
  let log : Array[V4NetworkRequest] = [
    { seq: 1, resource: primary, explicitly_requested: true },
  ]
  {
    route,
    selected_revision: route.scene_revision,
    selected_clip_id: route.core_clip_id,
    scheduled_resources: [primary],
    deferred_resources: deferred,
    network_log: log,
    next_seq: 2,
  }
}

///|
/// Switches the active scene selection, scheduling ONLY the newly selected
/// `(revision, clip_id)` until another resource is explicitly requested (`SWB4-045`).
pub fn V4AssetDemandController::select_scene(
  self : V4AssetDemandController,
  new_route : V4RouteManifest,
) -> V4ResourceKind {
  self.route = new_route
  self.selected_revision = new_route.scene_revision
  self.selected_clip_id = new_route.core_clip_id
  self.deferred_resources.clear()
  let fresh_deferred = build_deferred_list(new_route)
  for i = 0; i < fresh_deferred.length(); i = i + 1 {
    self.deferred_resources.push(fresh_deferred[i])
  }
  let res = V4ResourceKind::CoreClipAsset(
    revision=new_route.scene_revision,
    clip_id=new_route.core_clip_id,
  )
  self.scheduled_resources.push(res)
  self.network_log.push({
    seq: self.next_seq,
    resource: res,
    explicitly_requested: true,
  })
  self.next_seq = self.next_seq + 1
  res
}

///|
/// Explicitly demands a secondary clip on the active route (`SWB4-045`).
pub fn V4AssetDemandController::request_secondary_clip(
  self : V4AssetDemandController,
  clip_id : String,
) -> Result[V4ResourceKind, V4GlbError] {
  let mut found = false
  for i = 0; i < self.route.secondary_clip_ids.length(); i = i + 1 {
    if self.route.secondary_clip_ids[i] == clip_id {
      found = true
    }
  }
  if !found {
    return Err(
      V4GlbError::InvalidClipIdentity(
        "secondary clip \{clip_id} not declared on active route",
      ),
    )
  }
  let res = V4ResourceKind::SecondaryClipAsset(
    revision=self.selected_revision,
    clip_id~,
  )
  remove_from_deferred(self.deferred_resources, res)
  self.scheduled_resources.push(res)
  self.network_log.push({
    seq: self.next_seq,
    resource: res,
    explicitly_requested: true,
  })
  self.next_seq = self.next_seq + 1
  Ok(res)
}

///|
/// Explicitly demands a contact sheet on the active route (`SWB4-045`).
pub fn V4AssetDemandController::request_contact_sheet(
  self : V4AssetDemandController,
  shot_id : String,
) -> Result[V4ResourceKind, V4GlbError] {
  let mut found = false
  for i = 0; i < self.route.contact_sheet_ids.length(); i = i + 1 {
    if self.route.contact_sheet_ids[i] == shot_id {
      found = true
    }
  }
  if !found {
    return Err(
      V4GlbError::OutOfBounds("contact sheet \{shot_id} not declared on route"),
    )
  }
  let res = V4ResourceKind::ContactSheet(
    revision=self.selected_revision,
    shot_id~,
  )
  remove_from_deferred(self.deferred_resources, res)
  self.scheduled_resources.push(res)
  self.network_log.push({
    seq: self.next_seq,
    resource: res,
    explicitly_requested: true,
  })
  self.next_seq = self.next_seq + 1
  Ok(res)
}

///|
/// Explicitly demands an optional decoder on the active route (`SWB4-045`).
pub fn V4AssetDemandController::request_optional_decoder(
  self : V4AssetDemandController,
  extension : V4ExtensionId,
  profile : V4ExtensionProfile,
) -> Result[V4ResourceKind, V4GlbError] {
  if !profile.supports_name(extension.as_str()) {
    return Err(V4GlbError::UnsupportedRequiredExtension(extension.as_str()))
  }
  let res = V4ResourceKind::OptionalDecoder(extension~)
  remove_from_deferred(self.deferred_resources, res)
  self.scheduled_resources.push(res)
  self.network_log.push({
    seq: self.next_seq,
    resource: res,
    explicitly_requested: true,
  })
  self.next_seq = self.next_seq + 1
  Ok(res)
}

///|
/// Returns the currently selected scene revision.
pub fn V4AssetDemandController::selected_revision(
  self : V4AssetDemandController,
) -> Int {
  self.selected_revision
}

///|
/// Returns the currently selected core clip identity.
pub fn V4AssetDemandController::selected_clip_id(
  self : V4AssetDemandController,
) -> String {
  self.selected_clip_id
}

///|
/// Returns the immutable copy of all recorded network scheduling requests.
pub fn V4AssetDemandController::recorded_network_log(
  self : V4AssetDemandController,
) -> Array[V4NetworkRequest] {
  let out : Array[V4NetworkRequest] = []
  for i = 0; i < self.network_log.length(); i = i + 1 {
    out.push(self.network_log[i])
  }
  out
}

///|
/// Returns all currently deferred (unloaded) resources on the active route.
pub fn V4AssetDemandController::deferred(
  self : V4AssetDemandController,
) -> Array[V4ResourceKind] {
  let out : Array[V4ResourceKind] = []
  for i = 0; i < self.deferred_resources.length(); i = i + 1 {
    out.push(self.deferred_resources[i])
  }
  out
}

///|
/// Negative-control helper (`SWB4-045`): simulates an eager-load mutant that
/// preloads secondary clips, contact sheets, or optional decoders unrequested.
pub fn open_route_eager_mutant(
  route : V4RouteManifest,
) -> V4AssetDemandController {
  let ctrl = V4AssetDemandController::open_route(route)
  let deferred = ctrl.deferred()
  for i = 0; i < deferred.length(); i = i + 1 {
    let res = deferred[i]
    ctrl.scheduled_resources.push(res)
    ctrl.network_log.push({
      seq: ctrl.next_seq,
      resource: res,
      explicitly_requested: false,
    })
    ctrl.next_seq = ctrl.next_seq + 1
  }
  ctrl.deferred_resources.clear()
  ctrl
}

///|
/// Audits the network request log against the exact list of explicitly requested
/// resources, returning `Err(UnexpectedEagerLoad(...))` if any unrequested work occurred (`SWB4-045`).
pub fn audit_demand_network_log(
  log : Array[V4NetworkRequest],
  expected_demands : Array[V4ResourceKind],
) -> Result[Unit, V4GlbError] {
  if log.length() != expected_demands.length() {
    return Err(
      V4GlbError::UnexpectedEagerLoad(
        "network log recorded \{log.length()} requests; expected exactly \{expected_demands.length()}",
      ),
    )
  }
  for i = 0; i < log.length(); i = i + 1 {
    let entry = log[i]
    if !entry.explicitly_requested {
      return Err(
        V4GlbError::UnexpectedEagerLoad(
          "unrequested eager fetch at seq \{entry.seq}",
        ),
      )
    }
    if entry.resource != expected_demands[i] {
      return Err(
        V4GlbError::UnexpectedEagerLoad(
          "network log entry \{i} diverged from demanded resource",
        ),
      )
    }
  }
  Ok(())
}
