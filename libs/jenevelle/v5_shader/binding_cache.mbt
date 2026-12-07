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
    entries_by_digest: {},
    entries_by_handle: {},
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
