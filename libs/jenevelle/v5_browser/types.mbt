///|
/// Jenevelle v5 Browser Shell & Deferred-Manifest Interface Package (`N10-A`, Wave 1).
/// Defines strict-CSP constants, deferred manifest root-digest verification types,
/// asset-boundary chunk admission verification, 16,384 B Brotli q11/w22 eager
/// closure & zero-eager-edge policy enforcement (`SWB5-124`), and progressive
/// startup ordering (`SWB5-123`).

///|
pub const V5_STRICT_CSP_POLICY : String = "default-src 'self'; script-src 'self' 'wasm-unsafe-eval'; style-src 'self'; img-src 'self'; font-src 'self'; connect-src 'self'; worker-src 'self'; object-src 'none'; base-uri 'none'; frame-ancestors 'none'"

///|
pub const V5_DEFERRED_MANIFEST_SCHEMA : String = "jenevelle-v5-deferred-manifest/1"

///|
pub const V5_LOADER_BROTLI_CAP_BYTES : Int = 16384

///|
pub const V5_LOADER_MAX_EAGER_DELTA_BYTES : Int = 147

///|
#derive(Eq, Debug)
pub(all) enum DeferredModuleKind {
  GenerationHost
  CapabilityProbe
  Recovery
  ShaderPayload
  IblPmrem
  MaterialLighting
  PostPass
  CompiledPayload
  Asset
}

///|
pub fn DeferredModuleKind::label(self : DeferredModuleKind) -> String {
  match self {
    GenerationHost => "generation_host"
    CapabilityProbe => "capability_probe"
    Recovery => "recovery"
    ShaderPayload => "shader_payload"
    IblPmrem => "ibl_pmrem"
    MaterialLighting => "material_lighting"
    PostPass => "post_pass"
    CompiledPayload => "compiled_payload"
    Asset => "asset"
  }
}

///|
pub fn DeferredModuleKind::parse(raw : String) -> DeferredModuleKind? {
  match raw {
    "generation_host" => Some(GenerationHost)
    "capability_probe" => Some(CapabilityProbe)
    "recovery" => Some(Recovery)
    "shader_payload" => Some(ShaderPayload)
    "ibl_pmrem" => Some(IblPmrem)
    "material_lighting" => Some(MaterialLighting)
    "post_pass" => Some(PostPass)
    "compiled_payload" => Some(CompiledPayload)
    "asset" => Some(Asset)
    _ => None
  }
}

///|
#derive(Eq, Debug)
pub(all) struct DeferredManifestEntry {
  path : String
  sha256 : String
  feature_profile : String
  kind : DeferredModuleKind
  size_bytes : Int
  dependencies : Array[String]
}

///|
#derive(Eq, Debug)
pub(all) struct DeferredManifest {
  schema : String
  flavor : @v5_render.V5Flavor
  root_sha256 : String
  entries : Array[DeferredManifestEntry]
}

///|
#derive(Eq, Debug)
pub(all) struct EagerStubDescriptor {
  flavor : @v5_render.V5Flavor
  embedded_root_sha256 : String
  trigger_event : String
  eager_modules : Array[String]
  brotli_q11_w22_bytes : Int
  rc4_baseline_bytes : Int
}

///|
#derive(Eq, Debug)
pub(all) enum StartupStageV5 {
  FirstSemanticPaint
  ControlsHydrated
  DeferredManifestTrigger
  ModuleInstantiated
  GpuContextCreated
  SceneActivated
}

///|
pub fn StartupStageV5::order(self : StartupStageV5) -> Int {
  match self {
    FirstSemanticPaint => 0
    ControlsHydrated => 1
    DeferredManifestTrigger => 2
    ModuleInstantiated => 3
    GpuContextCreated => 4
    SceneActivated => 5
  }
}

///|
pub fn StartupStageV5::label(self : StartupStageV5) -> String {
  match self {
    FirstSemanticPaint => "first_semantic_paint"
    ControlsHydrated => "controls_hydrated"
    DeferredManifestTrigger => "deferred_manifest_trigger"
    ModuleInstantiated => "module_instantiated"
    GpuContextCreated => "gpu_context_created"
    SceneActivated => "scene_activated"
  }
}

///|
#derive(Eq, Debug)
pub(all) struct StartupMarkV5 {
  stage : StartupStageV5
  elapsed_ms : Double
}

///|
#derive(Eq, Debug)
pub(all) enum ManifestVerifyError {
  InvalidSchema(String)
  FlavorMismatch(expected~ : String, actual~ : String)
  InvalidRootDigest(String)
  RootDigestMismatch(expected~ : String, actual~ : String)
  EmptyManifest
  DuplicateEntryPath(String)
  InvalidEntryPath(String)
  InvalidEntryDigest(path~ : String, digest~ : String)
  InvalidEntrySize(path~ : String, size_bytes~ : Int)
  UnknownDependency(path~ : String, dependency~ : String)
  ChunkNotFound(String)
  ChunkDigestMismatch(path~ : String, expected~ : String, actual~ : String)
  ChunkSizeMismatch(path~ : String, expected~ : Int, actual~ : Int)
  EagerEdgeToDeferred(module_path~ : String)
  BrotliCapExceeded(actual~ : Int, cap~ : Int)
  EagerDeltaExceeded(delta~ : Int, max_allowed_delta~ : Int)
  InvalidStartupTrigger(String)
}

///|
#derive(Eq, Debug)
pub(all) enum StartupOrderError {
  MissingStage(String)
  OutOfOrder(before~ : String, after~ : String)
  NegativeTimestamp(String)
}

///|
fn has_prefix(s : String, prefix : String) -> Bool {
  if s.length() < prefix.length() {
    return false
  }
  for i = 0; i < prefix.length(); i = i + 1 {
    if s.code_unit_at(i) != prefix.code_unit_at(i) {
      return false
    }
  }
  true
}

///|
fn has_suffix(s : String, suffix : String) -> Bool {
  if s.length() < suffix.length() {
    return false
  }
  let offset = s.length() - suffix.length()
  for i = 0; i < suffix.length(); i = i + 1 {
    if s.code_unit_at(offset + i) != suffix.code_unit_at(i) {
      return false
    }
  }
  true
}

///|
fn contains_substring(haystack : String, needle : String) -> Bool {
  if needle.length() == 0 {
    return true
  }
  if haystack.length() < needle.length() {
    return false
  }
  let limit = haystack.length() - needle.length()
  for i = 0; i <= limit; i = i + 1 {
    let mut matched = true
    for j = 0; j < needle.length(); j = j + 1 {
      if haystack.code_unit_at(i + j) != needle.code_unit_at(j) {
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
/// Checks that a deferred module endpoint is a clean same-origin
/// content-addressed path under `/assets/v5/deferred/` with no traversal,
/// scheme, query, or fragment injection.
pub fn is_same_origin_content_addressed_path(p : String) -> Bool {
  if !has_prefix(p, "/assets/v5/deferred/") {
    return false
  }
  if contains_substring(p, "..") ||
    contains_substring(p, "://") ||
    contains_substring(p, "?") ||
    contains_substring(p, "#") ||
    contains_substring(p, "\\") ||
    contains_substring(p, " ") {
    return false
  }
  has_suffix(p, ".mjs") ||
  has_suffix(p, ".json") ||
  has_suffix(p, ".wasm") ||
  has_suffix(p, ".wgsl") ||
  has_suffix(p, ".glsl")
}

///|
/// Admitted delta on each remeasured flavor is at most `min(147, 16384 - rc4_baseline_bytes)`
/// (`openspec/changes/jenevelle-v5/design.md` line 174).
pub fn admitted_max_delta(rc4_baseline_bytes : Int) -> Int {
  let headroom = V5_LOADER_BROTLI_CAP_BYTES - rc4_baseline_bytes
  if headroom <= 0 {
    0
  } else if headroom < V5_LOADER_MAX_EAGER_DELTA_BYTES {
    headroom
  } else {
    V5_LOADER_MAX_EAGER_DELTA_BYTES
  }
}

///|
fn find_entry_index(
  entries : Array[DeferredManifestEntry],
  target_path : String,
) -> Int {
  for i = 0; i < entries.length(); i = i + 1 {
    if entries[i].path == target_path {
      return i
    }
  }
  -1
}

///|
pub fn validate_deferred_manifest(
  manifest : DeferredManifest,
) -> Result[Unit, ManifestVerifyError] {
  if manifest.schema != V5_DEFERRED_MANIFEST_SCHEMA {
    return Err(InvalidSchema(manifest.schema))
  }
  if !@v5_render.is_valid_sha256_hex(manifest.root_sha256) {
    return Err(InvalidRootDigest(manifest.root_sha256))
  }
  if manifest.entries.length() == 0 {
    return Err(EmptyManifest)
  }
  for i = 0; i < manifest.entries.length(); i = i + 1 {
    let e = manifest.entries[i]
    if !is_same_origin_content_addressed_path(e.path) {
      return Err(InvalidEntryPath(e.path))
    }
    if !@v5_render.is_valid_sha256_hex(e.sha256) {
      return Err(InvalidEntryDigest(path=e.path, digest=e.sha256))
    }
    if e.size_bytes <= 0 {
      return Err(InvalidEntrySize(path=e.path, size_bytes=e.size_bytes))
    }
    for j = 0; j < i; j = j + 1 {
      if manifest.entries[j].path == e.path {
        return Err(DuplicateEntryPath(e.path))
      }
    }
  }
  for i = 0; i < manifest.entries.length(); i = i + 1 {
    let e = manifest.entries[i]
    for k = 0; k < e.dependencies.length(); k = k + 1 {
      let dep = e.dependencies[k]
      if find_entry_index(manifest.entries, dep) < 0 {
        return Err(UnknownDependency(path=e.path, dependency=dep))
      }
    }
  }
  Ok(())
}

///|
/// Validates a fetched deferred manifest against the single SHA-256 root digest
/// embedded in the eager stub before enabling any profile entries.
pub fn verify_manifest_root(
  stub : EagerStubDescriptor,
  manifest : DeferredManifest,
  actual_manifest_sha256 : String,
) -> Result[Unit, ManifestVerifyError] {
  if !@v5_render.is_valid_sha256_hex(stub.embedded_root_sha256) {
    return Err(InvalidRootDigest(stub.embedded_root_sha256))
  }
  if !@v5_render.is_valid_sha256_hex(actual_manifest_sha256) {
    return Err(InvalidRootDigest(actual_manifest_sha256))
  }
  match validate_deferred_manifest(manifest) {
    Err(e) => return Err(e)
    Ok(_) => ()
  }
  if stub.flavor != manifest.flavor {
    return Err(
      FlavorMismatch(
        expected=stub.flavor.label(),
        actual=manifest.flavor.label(),
      ),
    )
  }
  if actual_manifest_sha256 != stub.embedded_root_sha256 ||
    manifest.root_sha256 != stub.embedded_root_sha256 {
    return Err(
      RootDigestMismatch(
        expected=stub.embedded_root_sha256,
        actual=actual_manifest_sha256,
      ),
    )
  }
  Ok(())
}

///|
/// Verifies fetched chunk bytes at the asset boundary against the manifest entry
/// before allowing admission or dynamic execution.
pub fn verify_deferred_chunk_admission(
  manifest : DeferredManifest,
  chunk_path : String,
  actual_sha256 : String,
  actual_size_bytes : Int,
) -> Result[DeferredManifestEntry, ManifestVerifyError] {
  let idx = find_entry_index(manifest.entries, chunk_path)
  if idx < 0 {
    return Err(ChunkNotFound(chunk_path))
  }
  let entry = manifest.entries[idx]
  if actual_size_bytes != entry.size_bytes {
    return Err(
      ChunkSizeMismatch(
        path=chunk_path,
        expected=entry.size_bytes,
        actual=actual_size_bytes,
      ),
    )
  }
  if !@v5_render.is_valid_sha256_hex(actual_sha256) ||
    actual_sha256 != entry.sha256 {
    return Err(
      ChunkDigestMismatch(
        path=chunk_path,
        expected=entry.sha256,
        actual=actual_sha256,
      ),
    )
  }
  Ok(entry)
}

///|
/// Enforces `SWB5-124` eager loader gate policy:
/// 1. Post-hydration trigger event must be `"controls_hydrated"`.
/// 2. Zero eager edges into ANY deferred manifest entry (checked even when under cap).
/// 3. Eager closure Brotli q11/w22 bytes strictly `<= 16,384 B`.
/// 4. Delta relative to RC4 baseline strictly `<= min(147, 16384 - rc4_baseline_bytes)`.
pub fn verify_eager_closure_gate(
  stub : EagerStubDescriptor,
  manifest : DeferredManifest,
) -> Result[Int, ManifestVerifyError] {
  if stub.trigger_event != "controls_hydrated" {
    return Err(InvalidStartupTrigger(stub.trigger_event))
  }
  match validate_deferred_manifest(manifest) {
    Err(e) => return Err(e)
    Ok(_) => ()
  }
  if stub.flavor != manifest.flavor {
    return Err(
      FlavorMismatch(
        expected=stub.flavor.label(),
        actual=manifest.flavor.label(),
      ),
    )
  }
  for i = 0; i < stub.eager_modules.length(); i = i + 1 {
    let m = stub.eager_modules[i]
    if find_entry_index(manifest.entries, m) >= 0 {
      return Err(EagerEdgeToDeferred(module_path=m))
    }
  }
  if stub.brotli_q11_w22_bytes < 0 ||
    stub.brotli_q11_w22_bytes > V5_LOADER_BROTLI_CAP_BYTES {
    return Err(
      BrotliCapExceeded(
        actual=stub.brotli_q11_w22_bytes,
        cap=V5_LOADER_BROTLI_CAP_BYTES,
      ),
    )
  }
  let delta = stub.brotli_q11_w22_bytes - stub.rc4_baseline_bytes
  let max_delta = admitted_max_delta(stub.rc4_baseline_bytes)
  if delta > max_delta {
    return Err(EagerDeltaExceeded(delta~, max_allowed_delta=max_delta))
  }
  Ok(delta)
}

///|
/// Validates the v5 progressive startup sequence (`SWB5-123`):
/// `FirstSemanticPaint <= ControlsHydrated <= DeferredManifestTrigger`
/// and every subsequent mark is non-decreasing with non-negative timestamps.
pub fn validate_v5_startup_order(
  marks : Array[StartupMarkV5],
) -> Result[Unit, StartupOrderError] {
  let mut t_paint = -1.0
  let mut t_hydrate = -1.0
  let mut t_trigger = -1.0
  let mut t_module = -1.0
  let mut t_gpu = -1.0
  let mut t_active = -1.0
  for i = 0; i < marks.length(); i = i + 1 {
    let m = marks[i]
    if m.elapsed_ms < 0.0 {
      return Err(NegativeTimestamp(m.stage.label()))
    }
    match m.stage {
      FirstSemanticPaint => t_paint = m.elapsed_ms
      ControlsHydrated => t_hydrate = m.elapsed_ms
      DeferredManifestTrigger => t_trigger = m.elapsed_ms
      ModuleInstantiated => t_module = m.elapsed_ms
      GpuContextCreated => t_gpu = m.elapsed_ms
      SceneActivated => t_active = m.elapsed_ms
    }
  }
  if t_paint < 0.0 {
    return Err(MissingStage("first_semantic_paint"))
  }
  if t_hydrate < 0.0 {
    return Err(MissingStage("controls_hydrated"))
  }
  if t_trigger < 0.0 {
    return Err(MissingStage("deferred_manifest_trigger"))
  }
  if t_hydrate < t_paint {
    return Err(
      OutOfOrder(before="first_semantic_paint", after="controls_hydrated"),
    )
  }
  if t_trigger < t_hydrate {
    return Err(
      OutOfOrder(before="controls_hydrated", after="deferred_manifest_trigger"),
    )
  }
  if t_module >= 0.0 && t_module < t_trigger {
    return Err(
      OutOfOrder(
        before="deferred_manifest_trigger",
        after="module_instantiated",
      ),
    )
  }
  if t_gpu >= 0.0 && t_gpu < t_hydrate {
    return Err(
      OutOfOrder(before="controls_hydrated", after="gpu_context_created"),
    )
  }
  if t_active >= 0.0 && t_active < t_trigger {
    return Err(
      OutOfOrder(before="deferred_manifest_trigger", after="scene_activated"),
    )
  }
  Ok(())
}

///|
/// Bridges `v5_render` frame-input validation with `v5_browser` flavor stub
/// digest verification at the integration shell boundary.
pub fn bind_v5_frame_shell_state(
  frame : @v5_render.FrameInput,
  stub : EagerStubDescriptor,
) -> Result[(@v5_render.FrameInput, @v5_render.V5Flavor), String] {
  match @v5_render.validate_frame_input(frame) {
    Err(_) => return Err("invalid_v5_frame_input")
    Ok(_) => ()
  }
  if !@v5_render.is_valid_sha256_hex(stub.embedded_root_sha256) {
    return Err("invalid_embedded_manifest_root_sha256")
  }
  Ok((frame, stub.flavor))
}
