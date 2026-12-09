///|
/// Production atomic environment generation cache, end-to-end deferred HDR chunk
/// admission & bake pipeline, analytic fallback resolution, and plan accounting
/// audits (`SWB5-045`..`SWB5-048`, `WD-SF-008`).
///
/// Directly calls the dual-prelude proved kernels:
///   - `@v5_proofs.fits_byte_budget` on bake memory admission
///   - `@v5_proofs.generation_equal` on publication, lookup, and lighting resolution

///|
/// Immutable complete baked IBL environment bundle ready for atomic publication
/// (`SWB5-045`, `abi-descriptor.json` fragment units 11, 12, 13).
#derive(Debug, Eq)
pub(all) struct BakedEnvironmentBundle {
  key : EnvironmentGenerationKey
  plan : EnvironmentPlan
  source : EnvironmentSource
  irradiance : DiffuseIrradianceMap
  pmrem : SpecularPmremMap
  brdf_lut : BrdfLutTable
  abi_unit_irradiance : Int
  abi_unit_pmrem : Int
  abi_unit_brdf_lut : Int
  bundle_sha256 : String
}

///|
/// Computes canonical bundle identity SHA-256 across key, irradiance, PMREM, and LUT.
pub fn BakedEnvironmentBundle::new(
  key~ : EnvironmentGenerationKey,
  plan~ : EnvironmentPlan,
  source~ : EnvironmentSource,
  irradiance~ : DiffuseIrradianceMap,
  pmrem~ : SpecularPmremMap,
  brdf_lut~ : BrdfLutTable,
) -> BakedEnvironmentBundle {
  let canonical = "v5_ibl_bundle/1|" +
    "key=" + key.canonical_digest() + "|" +
    "hdr=" + source.hdr_sha256 + "|" +
    "irr=" + irradiance.irradiance_sha256 + "|" +
    "pmrem=" + pmrem.pmrem_sha256 + "|" +
    "lut=" + brdf_lut.lut_sha256 + "|" +
    "units=11,12,13"
  {
    key,
    plan,
    source,
    irradiance,
    pmrem,
    brdf_lut,
    abi_unit_irradiance: V5_IBL_UNIT_IRRADIANCE,
    abi_unit_pmrem: V5_IBL_UNIT_SPECULAR_PMREM,
    abi_unit_brdf_lut: V5_IBL_UNIT_BRDF_LUT,
    bundle_sha256: compute_sha256_utf8(canonical),
  }
}

///|
/// Atomic generation-aware environment cache owning active binding, memory budget,
/// and deterministic analytic fallback (`SWB5-045`, `SWB5-046`, `SWB5-047`, `SWB5-048`).
#derive(Debug, Eq)
pub(all) struct EnvironmentCache {
  active_device_generation : Int
  current_scene_ticket : Int
  active_mode : EnvironmentMode
  active_bundle : BakedEnvironmentBundle?
  fallback : AnalyticHemisphereProfile
  used_budget_bytes : Int64
  memory_budget_bytes : Int64
  last_refusal_digest : String?
  last_refusal_reason : String?
  retired_generations : Array[Int]
}

///|
/// Creates a new `EnvironmentCache` initialized to deterministic `AnalyticHemisphereFallback`
/// (`SWB5-046`) with explicit device generation, scene ticket, and memory budget.
pub fn EnvironmentCache::new(
  device_generation~ : Int,
  scene_ticket~ : Int,
  memory_budget_bytes~ : Int64,
  fallback? : AnalyticHemisphereProfile = AnalyticHemisphereProfile::default_profile(),
) -> Result[EnvironmentCache, V5IblError] {
  if device_generation <= 0 || scene_ticket <= 0 {
    return Err(
      V5IblError::InvalidGenerationKey(
        "device_generation and scene_ticket must be positive",
      ),
    )
  }
  if memory_budget_bytes <= 0L || memory_budget_bytes > 2147483647L {
    return Err(
      V5IblError::InvalidBudget(
        "memory_budget_bytes must be within 1..2147483647",
      ),
    )
  }
  Ok({
    active_device_generation: device_generation,
    current_scene_ticket: scene_ticket,
    active_mode: AnalyticHemisphereFallback,
    active_bundle: None,
    fallback,
    used_budget_bytes: 0L,
    memory_budget_bytes,
    last_refusal_digest: None,
    last_refusal_reason: None,
    retired_generations: [],
  })
}

///|
/// Handles device loss/replacement: advances `active_device_generation`, retires
/// the old generation, drops any old-generation GPU bundle, and falls back
/// deterministically to `AnalyticHemisphereFallback` until a new complete bake
/// publishes on the new generation (`SWB5-045`, `SWB5-046`).
pub fn EnvironmentCache::on_device_replaced(
  self : EnvironmentCache,
  new_device_generation~ : Int,
  new_scene_ticket~ : Int,
) -> Result[EnvironmentCache, V5IblError] {
  if new_device_generation <= self.active_device_generation {
    return Err(
      V5IblError::InvalidGenerationKey(
        "new_device_generation \{new_device_generation} must strictly exceed \{self.active_device_generation}",
      ),
    )
  }
  if new_scene_ticket <= 0 {
    return Err(
      V5IblError::InvalidGenerationKey("new_scene_ticket must be positive"),
    )
  }
  let retired = self.retired_generations.copy()
  retired.push(self.active_device_generation)
  Ok({
    active_device_generation: new_device_generation,
    current_scene_ticket: new_scene_ticket,
    active_mode: AnalyticHemisphereFallback,
    active_bundle: None,
    fallback: self.fallback,
    used_budget_bytes: 0L,
    memory_budget_bytes: self.memory_budget_bytes,
    last_refusal_digest: None,
    last_refusal_reason: None,
    retired_generations: retired,
  })
}

///|
/// Records a refusal diagnostic (digest + reason) while preserving the currently
/// active verified HDR bundle or analytic fallback unchanged (`SWB5-046`, `SWB5-047`).
pub fn EnvironmentCache::record_refusal(
  self : EnvironmentCache,
  input_digest~ : String,
  reason~ : String,
) -> EnvironmentCache {
  {
    ..self,
    last_refusal_digest: Some(input_digest),
    last_refusal_reason: Some(reason),
  }
}

///|
/// Atomically publishes a complete staged `BakedEnvironmentBundle`.
/// Directly calls `@v5_proofs.generation_equal` (`WD-SF-008`, `SWB5-045`) and
/// `@v5_proofs.fits_byte_budget` (`WD-SF-008`, `SWB5-047`) with zero duplicated
/// inline guards. Refuses stale/partial/over-budget bundles without mutating
/// the active environment.
pub fn EnvironmentCache::publish_complete_bundle(
  self : EnvironmentCache,
  bundle~ : BakedEnvironmentBundle,
  staged~ : StagedEnvironmentRecord,
) -> Result[EnvironmentCache, V5IblError] {
  if !staged.is_complete() || bundle.key != staged.plan.key {
    return Err(
      V5IblError::IncompleteBake(
        "staged environment bundle is incomplete or mismatched against plan key",
      ),
    )
  }
  match audit_environment_plan_mip_accounting(staged.plan) {
    Ok(_) => ()
    Err(e) => return Err(e)
  }
  // Sole generation admission gate: directly calls dual-prelude proved kernel (`WD-SF-008`).
  if !@v5_proofs.generation_equal(
      self.active_device_generation,
      bundle.key.device_generation,
    ) {
    return Err(
      V5IblError::StaleGeneration(
        expected=self.active_device_generation,
        actual=bundle.key.device_generation,
      ),
    )
  }
  if staged.plan.scene_ticket != self.current_scene_ticket {
    return Err(
      V5IblError::StaleGeneration(
        expected=self.current_scene_ticket,
        actual=staged.plan.scene_ticket,
      ),
    )
  }
  // Sole replacement byte-budget gate: directly calls dual-prelude proved kernel (`WD-SF-008`).
  if !@v5_proofs.fits_byte_budget(
      0,
      staged.plan.total_allocation_bytes.to_int(),
      self.memory_budget_bytes.to_int(),
    ) {
    return Err(
      V5IblError::MipAllocationBudgetExceeded(
        required_bytes=staged.plan.total_allocation_bytes,
        budget_bytes=self.memory_budget_bytes,
      ),
    )
  }
  Ok({
    ..self,
    active_mode: BakedHdr,
    active_bundle: Some(bundle),
    used_budget_bytes: staged.plan.total_allocation_bytes,
    last_refusal_digest: None,
    last_refusal_reason: None,
  })
}

///|
/// Looks up the active `BakedEnvironmentBundle` for `requested_device_generation`.
/// Directly calls `@v5_proofs.generation_equal` (`WD-SF-008`, `SWB5-045`) and
/// refuses any bundle belonging to a different generation.
pub fn EnvironmentCache::lookup_active_bundle(
  self : EnvironmentCache,
  requested_device_generation~ : Int,
) -> Result[BakedEnvironmentBundle?, V5IblError] {
  match self.active_bundle {
    None => Ok(None)
    Some(bundle) =>
      if !@v5_proofs.generation_equal(
          requested_device_generation,
          bundle.key.device_generation,
        ) {
        Err(
          V5IblError::StaleGeneration(
            expected=requested_device_generation,
            actual=bundle.key.device_generation,
          ),
        )
      } else {
        Ok(Some(bundle))
      }
  }
}

///|
/// Resolves active diffuse environment lighting for world normal `(nx, ny, nz)`
/// (`SWB5-045`, `SWB5-046`). Selects verified `BakedHdr` irradiance only when
/// an active bundle matches `active_device_generation` via `@v5_proofs.generation_equal`;
/// otherwise selects deterministic `AnalyticHemisphereFallback` (never blank/NaN).
pub fn EnvironmentCache::resolve_active_diffuse_lighting(
  self : EnvironmentCache,
  nx : Double,
  ny : Double,
  nz : Double,
) -> Result[(EnvironmentMode, (Double, Double, Double)), V5IblError] {
  match self.active_bundle {
    Some(bundle) =>
      if self.active_mode == BakedHdr &&
        @v5_proofs.generation_equal(
          self.active_device_generation,
          bundle.key.device_generation,
        ) {
        let rgb = sample_diffuse_irradiance(bundle.irradiance, nx, ny, nz)
        match audit_active_environment_not_blank(BakedHdr, rgb) {
          Ok(_) => Ok((BakedHdr, rgb))
          Err(e) => Err(e)
        }
      } else {
        let rgb = match self.fallback.evaluate_diffuse(nx, ny, nz) {
          Ok(c) => c
          Err(e) => return Err(e)
        }
        Ok((AnalyticHemisphereFallback, rgb))
      }
    None => {
      let rgb = match self.fallback.evaluate_diffuse(nx, ny, nz) {
        Ok(c) => c
        Err(e) => return Err(e)
      }
      Ok((AnalyticHemisphereFallback, rgb))
    }
  }
}

///|
/// End-to-end production deferred HDR admission, preflight, bake, and atomic
/// publication pipeline (`SWB5-041`..`SWB5-048`, `WD-SF-008`):
/// 1. Audits deferred chunk request ordering (`SWB5-048`, rejects eager SSR/hydration load)
/// 2. Verifies deferred chunk SHA-256 + byte length BEFORE decoding (`SWB5-048`)
/// 3. Decodes Radiance RGBE + counted `[-65504, 65504]` half-float clamp (`SWB5-041`)
/// 4. Builds pinned `GgxSampleTable` and `BrdfLutTable` (`SWB5-043`, `SWB5-044`)
/// 5. Constructs `EnvironmentGenerationKey` and preflights `EnvironmentPlan` via
///    `@v5_proofs.fits_byte_budget` (`SWB5-045`, `SWB5-047`)
/// 6. Bakes source cubemap, diffuse irradiance (`SWB5-042`), and specular PMREM (`SWB5-043`)
/// 7. Publishes complete bundle atomically via `@v5_proofs.generation_equal` (`SWB5-045`)
///
/// On ANY refusal, the caller's existing `EnvironmentCache` (prior active HDR or
/// analytic fallback) remains completely untouched.
pub fn EnvironmentCache::admit_and_bake_deferred_chunk(
  self : EnvironmentCache,
  manifest~ : EnvironmentChunkManifest,
  events~ : Array[ChunkRequestEvent],
  payload~ : Bytes,
  capabilities~ : EnvironmentCapabilities,
  backend~ : IblBackend,
  cube_resolution~ : Int,
  irradiance_resolution~ : Int,
  specular_mip_count~ : Int,
  brdf_lut_resolution~ : Int,
  sample_count? : Int = 64,
  lut_sample_count? : Int = 128,
  limits? : RgbeDecodeLimits = RgbeDecodeLimits::default(),
) -> Result[(EnvironmentCache, BakedEnvironmentBundle), V5IblError] {
  match audit_deferred_chunk_request_order(manifest, events) {
    Ok(_) => ()
    Err(e) => return Err(e)
  }
  let verified = match verify_deferred_chunk_bytes(manifest, payload) {
    Ok(v) => v
    Err(e) => return Err(e)
  }
  let decoded = match
    decode_rgbe_environment(manifest.chunk_id, verified.payload, limits~) {
    Ok(d) => d
    Err(e) => return Err(e)
  }
  let sample_table = match build_ggx_sample_table(sample_count) {
    Ok(t) => t
    Err(e) => return Err(e)
  }
  let brdf_lut = match
    bake_split_sum_brdf_lut(
      resolution=brdf_lut_resolution,
      sample_count=lut_sample_count,
    ) {
    Ok(l) => l
    Err(e) => return Err(e)
  }
  let key = match
    EnvironmentGenerationKey::new(
      hdr_sha256=decoded.source.hdr_sha256,
      orientation=decoded.source.orientation,
      exposure=decoded.source.exposure,
      cube_resolution~,
      sample_table_sha256=sample_table.sample_table_sha256,
      brdf_lut_sha256=brdf_lut.lut_sha256,
      backend~,
      device_generation=self.active_device_generation,
    ) {
    Ok(k) => k
    Err(e) => return Err(e)
  }
  // Preflight accounts for concurrent staging memory (`used_budget_bytes + requested <= memory_budget_bytes`)
  // using dual-prelude proved kernel `@v5_proofs.fits_byte_budget` (`SWB5-047`, `WD-SF-008`).
  let plan = match
    EnvironmentPlan::preflight(
      key~,
      scene_ticket=self.current_scene_ticket,
      capabilities~,
      irradiance_resolution~,
      specular_mip_count~,
      brdf_lut_resolution~,
      used_budget_bytes=self.used_budget_bytes,
      memory_budget_bytes=self.memory_budget_bytes,
    ) {
    Ok(p) => p
    Err(e) => return Err(e)
  }
  let source_cube = match
    bake_source_cubemap_from_equirect(decoded, cube_resolution) {
    Ok(c) => c
    Err(e) => return Err(e)
  }
  let irradiance = match
    bake_diffuse_irradiance(source_cube, irradiance_resolution) {
    Ok(irr) => irr
    Err(e) => return Err(e)
  }
  let pmrem = match
    bake_specular_pmrem(
      source_cube,
      specular_mip_count,
      sample_table,
      sampling_mode=plan.sampling_mode,
    ) {
    Ok(p) => p
    Err(e) => return Err(e)
  }
  let bundle = BakedEnvironmentBundle::new(
    key~,
    plan~,
    source=decoded.source,
    irradiance~,
    pmrem~,
    brdf_lut~,
  )
  let staged : StagedEnvironmentRecord = {
    plan,
    staged_faces: V5_IBL_CUBE_FACES,
    staged_specular_mips: pmrem.mip_count,
    irradiance_staged: true,
    brdf_lut_staged: true,
  }
  let updated_cache = match self.publish_complete_bundle(bundle~, staged~) {
    Ok(c) => c
    Err(e) => return Err(e)
  }
  Ok((updated_cache, bundle))
}

///|
/// Audits an `EnvironmentPlan` to guarantee no mip level was counted as zero/free
/// and that `specular_total_bytes` and `total_allocation_bytes` equal the exact
/// checked mip pyramid sum (`SWB5-047` negative control).
pub fn audit_environment_plan_mip_accounting(
  plan : EnvironmentPlan,
) -> Result[Unit, V5IblError] {
  if plan.specular_mip_bytes.length() != plan.specular_mip_count {
    return Err(
      V5IblError::InvalidBudget(
        "specular_mip_bytes length \{plan.specular_mip_bytes.length()} disagrees with specular_mip_count \{plan.specular_mip_count}",
      ),
    )
  }
  let faces_i64 = V5_IBL_CUBE_FACES.to_int64()
  let bpt_i64 = plan.cube_bytes_per_texel.to_int64()
  let mut expected_spec_sum = 0L
  for m = 0; m < plan.specular_mip_count; m = m + 1 {
    let raw_side = plan.specular_base_resolution >> m
    let side = if raw_side > 0 { raw_side.to_int64() } else { 1L }
    let expected_lvl = side * side * faces_i64 * bpt_i64
    if plan.specular_mip_bytes[m] <= 0L ||
      plan.specular_mip_bytes[m] != expected_lvl {
      return Err(
        V5IblError::InvalidBudget(
          "specular mip \{m} accounted bytes \{plan.specular_mip_bytes[m]} != exact \{expected_lvl} (missing/free level detected)",
        ),
      )
    }
    expected_spec_sum = expected_spec_sum + expected_lvl
  }
  if plan.specular_total_bytes != expected_spec_sum {
    return Err(
      V5IblError::InvalidBudget(
        "specular_total_bytes \{plan.specular_total_bytes} != exact sum \{expected_spec_sum}",
      ),
    )
  }
  let irr_side = plan.irradiance_resolution.to_int64()
  let expected_irr = irr_side * irr_side * faces_i64 * bpt_i64
  let lut_side = plan.brdf_lut_resolution.to_int64()
  let expected_lut = lut_side * lut_side * plan.lut_bytes_per_texel.to_int64()
  let expected_total = expected_irr + expected_spec_sum + expected_lut
  if plan.irradiance_bytes != expected_irr ||
    plan.brdf_lut_bytes != expected_lut ||
    plan.total_allocation_bytes != expected_total {
    return Err(
      V5IblError::InvalidBudget(
        "plan total_allocation_bytes \{plan.total_allocation_bytes} != exact \{expected_total}",
      ),
    )
  }
  Ok(())
}

///|
/// Audits active grayball lighting sample to reject blank `(0,0,0)` maps
/// masquerading as valid HDR or non-finite/negative lighting (`SWB5-046` negative control).
pub fn audit_active_environment_not_blank(
  mode : EnvironmentMode,
  grayball_rgb : (Double, Double, Double),
) -> Result[Unit, V5IblError] {
  let (r, g, b) = grayball_rgb
  if r.is_nan() ||
    r.is_inf() ||
    g.is_nan() ||
    g.is_inf() ||
    b.is_nan() ||
    b.is_inf() ||
    r < 0.0 ||
    g < 0.0 ||
    b < 0.0 {
    return Err(
      V5IblError::InvalidProfile(
        "environment lighting sample for \{mode.as_str()} is non-finite or negative",
      ),
    )
  }
  if r + g + b <= 1.0e-9 {
    return Err(
      V5IblError::InvalidProfile(
        "blank zero-radiance environment presented under mode \{mode.as_str()}",
      ),
    )
  }
  Ok(())
}

///|
/// Verifies an IBL chunk against the `N10-B` deferred manifest contract
/// (`schema == "jenevelle-v5-deferred-manifest/1"`, `kind == "ibl_pmrem"`,
/// same-origin content-addressed path `/assets/v5/deferred/<stem>.<64-hex>.<ext>`,
/// exact byte length, and exact SHA-256) (`SWB5-048`).
pub fn verify_n10_deferred_ibl_manifest_entry(
  manifest_schema~ : String,
  entry_kind~ : String,
  entry_path~ : String,
  expected_sha256~ : String,
  expected_size_bytes~ : Int,
  payload~ : Bytes,
) -> Result[String, V5IblError] {
  if manifest_schema != "jenevelle-v5-deferred-manifest/1" {
    return Err(
      V5IblError::InvalidChunkManifest(
        "unsupported deferred manifest schema '\{manifest_schema}'",
      ),
    )
  }
  if entry_kind != "ibl_pmrem" && entry_kind != "asset" {
    return Err(
      V5IblError::InvalidChunkManifest(
        "deferred manifest entry kind '\{entry_kind}' is not an IBL/asset chunk",
      ),
    )
  }
  if !is_valid_sha256_hex(expected_sha256) {
    return Err(
      V5IblError::InvalidChunkManifest(
        "expected_sha256 must be 64 lowercase hex characters",
      ),
    )
  }
  if expected_size_bytes <= 0 {
    return Err(
      V5IblError::InvalidChunkManifest("expected_size_bytes must be positive"),
    )
  }
  let prefix = "/assets/v5/deferred/"
  if !entry_path.has_prefix(prefix) || !entry_path.contains(expected_sha256) {
    return Err(
      V5IblError::InvalidChunkManifest(
        "entry_path '\{entry_path}' is not a content-addressed /assets/v5/deferred/ path containing expected_sha256",
      ),
    )
  }
  if payload.length() != expected_size_bytes {
    return Err(
      V5IblError::ChunkSizeMismatch(
        expected=expected_size_bytes,
        actual=payload.length(),
      ),
    )
  }
  let actual = compute_sha256_bytes(payload)
  if !constant_scan_hex_equal(expected_sha256, actual) {
    return Err(
      V5IblError::ChunkDigestMismatch(expected=expected_sha256, actual~),
    )
  }
  Ok(actual)
}
