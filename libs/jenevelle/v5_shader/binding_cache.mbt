///|
/// Full-key deterministic material binding cache (`SWB5-012`).
///
/// Keys every cached binding by the full `MaterialBindingCacheKey`:
/// shader variant, frozen ABI hash, material digest, effective texture and sampler
/// identities, transfer functions, format/sample profile, backend, and active device
/// generation. Refuses stale generations, ABI digest mismatches, key-shape mismatches,
/// over-budget/invalid fragment unit plans, and any digest collision deterministically.

///|
#derive(Eq, Debug)
pub(all) struct BindingCacheEntry {
  handle_id : Int
  key_digest : String
  key : MaterialBindingCacheKey
  unit_summary : UnitBudgetSummary
  active_generation : Int
}

///|
#derive(Eq, Debug)
pub(all) enum BindingCacheLookupOutcome {
  CacheHit(BindingCacheEntry)
  CacheMissCreated(BindingCacheEntry)
}

///|
#derive(Eq, Debug)
pub(all) enum BindingCacheError {
  InvalidGeneration(generation~ : Int)
  StaleDeviceGeneration(entry_gen~ : Int, active_gen~ : Int)
  NonMonotonicGeneration(current_gen~ : Int, requested_gen~ : Int)
  AbiDigestMismatch(expected~ : String, actual~ : String)
  InvalidMaterialDigest(digest~ : String)
  KeyFieldMismatch(reason~ : String)
  HashCollisionDetected(key_digest~ : String)
  UnitBudgetRejected(UnitBudgetError)
  CacheCapacityExceeded(capacity~ : Int)
  UnknownOrEvictedHandle(handle_id~ : Int)
}

///|
pub struct MaterialBindingCache {
  mut active_generation : Int
  expected_abi_sha256 : String
  max_entries : Int
  entries_by_digest : Map[String, BindingCacheEntry]
  entries_by_handle : Map[Int, BindingCacheEntry]
  mut hits : Int
  mut misses : Int
  mut evictions : Int
  mut next_handle_id : Int
}

///|
/// Constructs a fresh `MaterialBindingCache` bound to `active_generation > 0`
/// and the pinned frozen ABI descriptor SHA-256 (`ABI_DESCRIPTOR_SHA256`).
pub fn MaterialBindingCache::new(
  active_generation : Int,
  expected_abi_sha256? : String = ABI_DESCRIPTOR_SHA256,
  max_entries? : Int = 256,
) -> Result[MaterialBindingCache, BindingCacheError] {
  if active_generation <= 0 {
    return Err(InvalidGeneration(generation=active_generation))
  }
  if max_entries <= 0 {
    return Err(CacheCapacityExceeded(capacity=max_entries))
  }
  if !is_hex_sha256(expected_abi_sha256) {
    return Err(
      AbiDigestMismatch(
        expected=ABI_DESCRIPTOR_SHA256,
        actual=expected_abi_sha256,
      ),
    )
  }
  Ok({
    active_generation,
    expected_abi_sha256,
    max_entries,
    entries_by_digest: Map([]),
    entries_by_handle: Map([]),
    hits: 0,
    misses: 0,
    evictions: 0,
    next_handle_id: 1,
  })
}

///|
pub fn MaterialBindingCache::active_generation(
  self : MaterialBindingCache,
) -> Int {
  self.active_generation
}

///|
pub fn MaterialBindingCache::entry_count(self : MaterialBindingCache) -> Int {
  self.entries_by_digest.length()
}

///|
pub fn MaterialBindingCache::hit_count(self : MaterialBindingCache) -> Int {
  self.hits
}

///|
pub fn MaterialBindingCache::miss_count(self : MaterialBindingCache) -> Int {
  self.misses
}

///|
pub fn MaterialBindingCache::eviction_count(self : MaterialBindingCache) -> Int {
  self.evictions
}

///|
fn validate_cache_key(
  cache : MaterialBindingCache,
  key : MaterialBindingCacheKey,
) -> Result[Unit, BindingCacheError] {
  if key.device_generation != cache.active_generation {
    return Err(
      StaleDeviceGeneration(
        entry_gen=key.device_generation,
        active_gen=cache.active_generation,
      ),
    )
  }
  if key.abi_sha256 != cache.expected_abi_sha256 {
    return Err(
      AbiDigestMismatch(
        expected=cache.expected_abi_sha256,
        actual=key.abi_sha256,
      ),
    )
  }
  if !is_hex_sha256(key.material_digest_sha256) {
    return Err(InvalidMaterialDigest(digest=key.material_digest_sha256))
  }
  if key.shader_variant.length() == 0 {
    return Err(KeyFieldMismatch(reason="shader_variant must be non-empty"))
  }
  if key.format_sample_profile.length() == 0 {
    return Err(
      KeyFieldMismatch(reason="format_sample_profile must be non-empty"),
    )
  }
  if key.backend != "webgpu" && key.backend != "webgl2" {
    return Err(
      KeyFieldMismatch(reason="backend must be \"webgpu\" or \"webgl2\""),
    )
  }
  let tex_n = key.texture_identities.length()
  if key.sampler_identities.length() != tex_n ||
    key.transfer_functions.length() != tex_n {
    return Err(
      KeyFieldMismatch(
        reason="texture_identities, sampler_identities, and transfer_functions must have equal length",
      ),
    )
  }
  for i = 0; i < tex_n; i = i + 1 {
    if key.texture_identities[i].length() == 0 ||
      key.sampler_identities[i].length() == 0 ||
      key.transfer_functions[i].length() == 0 {
      return Err(
        KeyFieldMismatch(
          reason="texture, sampler, and transfer entries must be non-empty",
        ),
      )
    }
  }
  Ok(())
}

///|
/// Resolves an existing cache entry for `key` or validates `variant_plan` against
/// `observed_limits` and inserts a new entry (`SWB5-012`).
///
/// Guarantees:
/// - Identical full keys reuse the same `handle_id` (`CacheHit`).
/// - Changed sampler, transfer function, texture, format, backend, ABI hash, or
///   device generation never aliases an existing binding.
/// - Over-budget or invalid fragment unit plans are refused before cache insertion.
pub fn MaterialBindingCache::resolve_or_insert(
  self : MaterialBindingCache,
  key : MaterialBindingCacheKey,
  variant_plan : FragmentVariantPlan,
  observed_limits : ObservedStageLimits,
) -> Result[BindingCacheLookupOutcome, BindingCacheError] {
  match validate_cache_key(self, key) {
    Ok(_) => ()
    Err(e) => return Err(e)
  }
  // Ensure backend matches observed_limits.backend
  let expected_backend = match observed_limits.backend {
    WebGpu => "webgpu"
    WebGl2 => "webgl2"
  }
  if key.backend != expected_backend {
    return Err(
      KeyFieldMismatch(
        reason="key.backend does not match observed_limits.backend",
      ),
    )
  }
  // Validate fragment unit budget before admission (blocks over-budget & SPEC-R2-L01 violations)
  let summary = match validate_fragment_unit_plan(variant_plan, observed_limits) {
    Ok(s) => s
    Err(e) => return Err(UnitBudgetRejected(e))
  }
  let digest = material_binding_cache_key_digest(key)
  match self.entries_by_digest.get(digest) {
    Some(existing) => {
      if existing.key != key {
        return Err(HashCollisionDetected(key_digest=digest))
      }
      if existing.active_generation != self.active_generation {
        return Err(
          StaleDeviceGeneration(
            entry_gen=existing.active_generation,
            active_gen=self.active_generation,
          ),
        )
      }
      self.hits = self.hits + 1
      Ok(CacheHit(existing))
    }
    None => {
      if self.entries_by_digest.length() >= self.max_entries {
        return Err(CacheCapacityExceeded(capacity=self.max_entries))
      }
      let handle_id = self.next_handle_id
      self.next_handle_id = handle_id + 1
      let entry : BindingCacheEntry = {
        handle_id,
        key_digest: digest,
        key,
        unit_summary: summary,
        active_generation: self.active_generation,
      }
      self.entries_by_digest[digest] = entry
      self.entries_by_handle[handle_id] = entry
      self.misses = self.misses + 1
      Ok(CacheMissCreated(entry))
    }
  }
}

///|
/// Advances the active device generation after device loss/restore, purging all
/// bindings from superseded generations and returning the number of evicted entries.
pub fn MaterialBindingCache::advance_generation(
  self : MaterialBindingCache,
  new_generation : Int,
) -> Result[Int, BindingCacheError] {
  if new_generation <= self.active_generation {
    return Err(
      NonMonotonicGeneration(
        current_gen=self.active_generation,
        requested_gen=new_generation,
      ),
    )
  }
  let evicted = self.entries_by_digest.length()
  self.entries_by_digest.clear()
  self.entries_by_handle.clear()
  self.evictions = self.evictions + evicted
  self.active_generation = new_generation
  Ok(evicted)
}

///|
/// Pre-submission gate verifying that `handle_id` belongs to the current active
/// device generation and matches the full requested `expected_key` (`SWB5-012`
/// negative control: refuses stale handles or sampler-drifted bindings before draw).
pub fn MaterialBindingCache::validate_handle_for_submission(
  self : MaterialBindingCache,
  handle_id : Int,
  expected_key : MaterialBindingCacheKey,
) -> Result[BindingCacheEntry, BindingCacheError] {
  match validate_cache_key(self, expected_key) {
    Ok(_) => ()
    Err(e) => return Err(e)
  }
  match self.entries_by_handle.get(handle_id) {
    None => Err(UnknownOrEvictedHandle(handle_id~))
    Some(entry) => {
      if entry.active_generation != self.active_generation {
        return Err(
          StaleDeviceGeneration(
            entry_gen=entry.active_generation,
            active_gen=self.active_generation,
          ),
        )
      }
      if entry.key != expected_key {
        return Err(
          KeyFieldMismatch(
            reason="submitted binding handle key does not match requested full key",
          ),
        )
      }
      Ok(entry)
    }
  }
}

///|
/// Full structural pipeline variant cache descriptor (`SWB6-042`).
/// Covers structural IR digest, binding layout, color & depth attachment formats,
/// MSAA sample count, specialization constants, ABI digest, backend, and active
/// device generation.
#derive(Eq, Debug)
pub(all) struct PipelineVariantCacheKey {
  ir_descriptor_digest : String
  binding_layout_signature : String
  color_attachment_formats : Array[String]
  depth_attachment_format : String
  sample_count : Int
  specialization_constants : Array[(String, String)]
  abi_sha256 : String
  backend : String
  device_generation : Int
}

///|
#derive(Eq, Debug)
pub(all) struct PipelineVariantCacheEntry {
  pipeline_id : Int
  short_hash : String
  full_digest : String
  key : PipelineVariantCacheKey
  active_generation : Int
}

///|
#derive(Eq, Debug)
pub(all) enum PipelineCacheLookupOutcome {
  PipelineHit(PipelineVariantCacheEntry)
  PipelineMissAllocated(PipelineVariantCacheEntry)
}

///|
/// Computes the full 64-char SHA-256 structural digest of a `PipelineVariantCacheKey`.
pub fn pipeline_variant_cache_key_digest(key : PipelineVariantCacheKey) -> String {
  let sb = StringBuilder()
  sb.write_string("v6-pipe-key/1|ir=")
  sb.write_string(key.ir_descriptor_digest)
  sb.write_string("|layout=")
  sb.write_string(key.binding_layout_signature)
  sb.write_string("|colors=[")
  for i = 0; i < key.color_attachment_formats.length(); i = i + 1 {
    if i > 0 {
      sb.write_char(',')
    }
    sb.write_string(key.color_attachment_formats[i])
  }
  sb.write_string("]|depth=")
  sb.write_string(key.depth_attachment_format)
  sb.write_string("|samples=")
  sb.write_string(key.sample_count.to_string())
  sb.write_string("|spec=[")
  for i = 0; i < key.specialization_constants.length(); i = i + 1 {
    if i > 0 {
      sb.write_char(',')
    }
    let (k, v) = key.specialization_constants[i]
    sb.write_string(k + "=" + v)
  }
  sb.write_string("]|abi=")
  sb.write_string(key.abi_sha256)
  sb.write_string("|backend=")
  sb.write_string(key.backend)
  sb.write_string("|gen=")
  sb.write_string(key.device_generation.to_string())
  sha256_string_hex(sb.to_string())
}

///|
fn compute_short_bucket_hash(full_digest : String) -> String {
  // Truncated 8-hex-char bucket key; full structural equality is ALWAYS verified on lookup!
  let sb = StringBuilder()
  let n = if full_digest.length() < 8 { full_digest.length() } else { 8 }
  for i = 0; i < n; i = i + 1 {
    sb.write_char(full_digest[i].to_int().unsafe_to_char())
  }
  sb.to_string()
}

///|
/// Structural pipeline variant cache (`SWB6-042`).
/// Buckets entries by truncated short hash while enforcing FULL structural key equality
/// (`entry.key == key`) on every lookup so colliding short hashes NEVER falsely reuse
/// unequal descriptors and instead allocate distinct compiled pipeline entries.
pub struct PipelineVariantCache {
  mut active_generation : Int
  expected_abi_sha256 : String
  max_entries : Int
  buckets_by_short_hash : Map[String, Array[PipelineVariantCacheEntry]]
  entries_by_id : Map[Int, PipelineVariantCacheEntry]
  mut entry_total : Int
  mut hits : Int
  mut misses : Int
  mut evictions : Int
  mut short_hash_collision_rejections : Int
  mut next_pipeline_id : Int
}

///|
pub fn PipelineVariantCache::new(
  active_generation : Int,
  expected_abi_sha256? : String = ABI_DESCRIPTOR_SHA256,
  max_entries? : Int = 512,
) -> Result[PipelineVariantCache, BindingCacheError] {
  if active_generation <= 0 {
    return Err(InvalidGeneration(generation=active_generation))
  }
  if max_entries <= 0 {
    return Err(CacheCapacityExceeded(capacity=max_entries))
  }
  if !is_hex_sha256(expected_abi_sha256) {
    return Err(
      AbiDigestMismatch(
        expected=ABI_DESCRIPTOR_SHA256,
        actual=expected_abi_sha256,
      ),
    )
  }
  Ok({
    active_generation,
    expected_abi_sha256,
    max_entries,
    buckets_by_short_hash: Map([]),
    entries_by_id: Map([]),
    entry_total: 0,
    hits: 0,
    misses: 0,
    evictions: 0,
    short_hash_collision_rejections: 0,
    next_pipeline_id: 1,
  })
}

///|
pub fn PipelineVariantCache::active_generation(
  self : PipelineVariantCache,
) -> Int {
  self.active_generation
}

///|
pub fn PipelineVariantCache::entry_count(self : PipelineVariantCache) -> Int {
  self.entry_total
}

///|
pub fn PipelineVariantCache::hit_count(self : PipelineVariantCache) -> Int {
  self.hits
}

///|
pub fn PipelineVariantCache::miss_count(self : PipelineVariantCache) -> Int {
  self.misses
}

///|
pub fn PipelineVariantCache::eviction_count(self : PipelineVariantCache) -> Int {
  self.evictions
}

///|
pub fn PipelineVariantCache::collision_rejection_count(
  self : PipelineVariantCache,
) -> Int {
  self.short_hash_collision_rejections
}

///|
fn validate_pipeline_cache_key(
  cache : PipelineVariantCache,
  key : PipelineVariantCacheKey,
) -> Result[Unit, BindingCacheError] {
  if key.device_generation != cache.active_generation {
    return Err(
      StaleDeviceGeneration(
        entry_gen=key.device_generation,
        active_gen=cache.active_generation,
      ),
    )
  }
  if key.abi_sha256 != cache.expected_abi_sha256 {
    return Err(
      AbiDigestMismatch(
        expected=cache.expected_abi_sha256,
        actual=key.abi_sha256,
      ),
    )
  }
  if !is_hex_sha256(key.ir_descriptor_digest) {
    return Err(
      KeyFieldMismatch(
        reason="ir_descriptor_digest must be a 64-char lowercase SHA-256 hex digest",
      ),
    )
  }
  if key.binding_layout_signature.length() == 0 {
    return Err(
      KeyFieldMismatch(reason="binding_layout_signature must be non-empty"),
    )
  }
  if key.sample_count <= 0 {
    return Err(KeyFieldMismatch(reason="sample_count must be positive"))
  }
  if key.backend != "webgpu" && key.backend != "webgl2" {
    return Err(
      KeyFieldMismatch(reason="backend must be \"webgpu\" or \"webgl2\""),
    )
  }
  Ok(())
}

///|
/// Resolves a compiled pipeline entry only under EXACT structural equality of
/// `PipelineVariantCacheKey` (`SWB6-042`).
///
/// When `forced_short_hash` is supplied (for the `SWB6-042` negative control forcing
/// truncated short-hash collisions), unequal descriptors landing in the same bucket
/// are NEVER aliased: the cache detects structural inequality, increments
/// `collision_rejection_count()`, and allocates a distinct `pipeline_id`.
pub fn PipelineVariantCache::resolve_or_compile(
  self : PipelineVariantCache,
  key : PipelineVariantCacheKey,
  forced_short_hash? : String? = None,
) -> Result[PipelineCacheLookupOutcome, BindingCacheError] {
  match validate_pipeline_cache_key(self, key) {
    Ok(_) => ()
    Err(e) => return Err(e)
  }
  let full_digest = pipeline_variant_cache_key_digest(key)
  let bucket_key = match forced_short_hash {
    Some(sh) => sh
    None => compute_short_bucket_hash(full_digest)
  }
  match self.buckets_by_short_hash.get(bucket_key) {
    Some(bucket) => {
      for i = 0; i < bucket.length(); i = i + 1 {
        let existing = bucket[i]
        let core_match = @v6p.pipeline_cache_key_match(
          existing.key.ir_descriptor_digest == key.ir_descriptor_digest,
          existing.key.binding_layout_signature == key.binding_layout_signature,
          existing.key.color_attachment_formats == key.color_attachment_formats &&
          existing.key.depth_attachment_format == key.depth_attachment_format,
          existing.key.sample_count == key.sample_count,
          existing.active_generation == self.active_generation &&
          existing.key.device_generation == key.device_generation,
        )
        if core_match &&
          existing.key.specialization_constants == key.specialization_constants &&
          existing.key.abi_sha256 == key.abi_sha256 &&
          existing.key.backend == key.backend {
          self.hits = self.hits + 1
          return Ok(PipelineHit(existing))
        }
      }
      // Short-hash bucket already populated, but none matched structurally!
      if bucket.length() > 0 {
        self.short_hash_collision_rejections = self.short_hash_collision_rejections +
          1
      }
      if self.entry_total >= self.max_entries {
        return Err(CacheCapacityExceeded(capacity=self.max_entries))
      }
      let pipeline_id = self.next_pipeline_id
      self.next_pipeline_id = pipeline_id + 1
      let entry : PipelineVariantCacheEntry = {
        pipeline_id,
        short_hash: bucket_key,
        full_digest,
        key,
        active_generation: self.active_generation,
      }
      bucket.push(entry)
      self.entries_by_id[pipeline_id] = entry
      self.entry_total = self.entry_total + 1
      self.misses = self.misses + 1
      Ok(PipelineMissAllocated(entry))
    }
    None => {
      if self.entry_total >= self.max_entries {
        return Err(CacheCapacityExceeded(capacity=self.max_entries))
      }
      let pipeline_id = self.next_pipeline_id
      self.next_pipeline_id = pipeline_id + 1
      let entry : PipelineVariantCacheEntry = {
        pipeline_id,
        short_hash: bucket_key,
        full_digest,
        key,
        active_generation: self.active_generation,
      }
      self.buckets_by_short_hash[bucket_key] = [entry]
      self.entries_by_id[pipeline_id] = entry
      self.entry_total = self.entry_total + 1
      self.misses = self.misses + 1
      Ok(PipelineMissAllocated(entry))
    }
  }
}

///|
/// Advances device generation on device loss/restore, purging all superseded entries.
pub fn PipelineVariantCache::advance_generation(
  self : PipelineVariantCache,
  new_generation : Int,
) -> Result[Int, BindingCacheError] {
  if new_generation <= self.active_generation {
    return Err(
      NonMonotonicGeneration(
        current_gen=self.active_generation,
        requested_gen=new_generation,
      ),
    )
  }
  let evicted = self.entry_total
  self.buckets_by_short_hash.clear()
  self.entries_by_id.clear()
  self.entry_total = 0
  self.evictions = self.evictions + evicted
  self.active_generation = new_generation
  Ok(evicted)
}

///|
/// Verifies a cached `pipeline_id` still belongs to the active generation and matches `expected_key` structurally.
pub fn PipelineVariantCache::validate_pipeline_for_draw(
  self : PipelineVariantCache,
  pipeline_id : Int,
  expected_key : PipelineVariantCacheKey,
) -> Result[PipelineVariantCacheEntry, BindingCacheError] {
  match validate_pipeline_cache_key(self, expected_key) {
    Ok(_) => ()
    Err(e) => return Err(e)
  }
  match self.entries_by_id.get(pipeline_id) {
    None => Err(UnknownOrEvictedHandle(handle_id=pipeline_id))
    Some(entry) => {
      if entry.active_generation != self.active_generation {
        return Err(
          StaleDeviceGeneration(
            entry_gen=entry.active_generation,
            active_gen=self.active_generation,
          ),
        )
      }
      let core_match = @v6p.pipeline_cache_key_match(
        entry.key.ir_descriptor_digest == expected_key.ir_descriptor_digest,
        entry.key.binding_layout_signature ==
        expected_key.binding_layout_signature,
        entry.key.color_attachment_formats ==
        expected_key.color_attachment_formats &&
        entry.key.depth_attachment_format ==
        expected_key.depth_attachment_format,
        entry.key.sample_count == expected_key.sample_count,
        entry.key.device_generation == expected_key.device_generation,
      )
      if !core_match ||
        entry.key.specialization_constants !=
        expected_key.specialization_constants ||
        entry.key.abi_sha256 != expected_key.abi_sha256 ||
        entry.key.backend != expected_key.backend {
        return Err(
          KeyFieldMismatch(
            reason="submitted pipeline_id structural descriptor does not match requested key",
          ),
        )
      }
      Ok(entry)
    }
  }
}
