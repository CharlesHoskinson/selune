///|
/// Blackbox cross-target unit tests for `hoskinson/jenevelle/v4_bench`
/// (`native`, `js`, `wasm-gc`, `wasm`). Verifies all 4 pinned workloads,
/// finite outputs, deterministic replay, staging slab checksums, and
/// positive + negative controls for the canonical output comparator.

///|
test "w1 hierarchy 10k finite and deterministic" {
  assert_eq(@v4_bench.w1_init(), @v4_bench.W1_NODE_COUNT)
  let bytes0 = @v4_bench.w1_step(17)
  assert_eq(bytes0, @v4_bench.W1_OUT_BYTES)
  let hash0 = @v4_bench.fnv1a_32_slab(0, bytes0)
  // Spot-check finiteness across root, mid, and leaf transforms
  let samples = [0, 15, 160, 80000, 159996]
  for s in samples {
    let v = @v4_bench.slab_read_f32(s * 4)
    assert_true(v.is_finite())
  }
  // Exact replay on same frame
  let bytes1 = @v4_bench.w1_step(17)
  assert_eq(bytes1, bytes0)
  assert_eq(@v4_bench.fnv1a_32_slab(0, bytes1), hash0)
  // Different frame must produce a distinct output hash
  let bytes2 = @v4_bench.w1_step(18)
  assert_eq(bytes2, bytes0)
  assert_true(@v4_bench.fnv1a_32_slab(0, bytes2) != hash0)
}

///|
test "w2 skinning 100 rigs finite, inverse-bind identity, and deterministic" {
  assert_eq(
    @v4_bench.w2_init(),
    @v4_bench.W2_RIG_COUNT * @v4_bench.W2_JOINTS_PER_RIG,
  )
  let bytes0 = @v4_bench.w2_step(23)
  assert_eq(bytes0, @v4_bench.W2_OUT_BYTES)
  let hash0 = @v4_bench.fnv1a_32_slab(0, bytes0)
  for i = 0; i < 64; i = i + 1 {
    let v = @v4_bench.slab_read_f32(i * 64 * 4)
    assert_true(v.is_finite())
  }
  // Exact replay
  let bytes1 = @v4_bench.w2_step(23)
  assert_eq(bytes1, bytes0)
  assert_eq(@v4_bench.fnv1a_32_slab(0, bytes1), hash0)
  // Affine inverse round-trip check
  let m = FixedArray::make(16, (0.0 : Float))
  let inv = FixedArray::make(16, (0.0 : Float))
  let prod = FixedArray::make(16, (0.0 : Float))
  @v4_bench.mat4_from_trs_into(
    m,
    0,
    (1.25 : Float),
    (-2.5 : Float),
    (0.75 : Float),
    (0.0 : Float),
    (0.0 : Float),
    (0.0 : Float),
    (1.0 : Float),
    (1.5 : Float),
    (0.75 : Float),
    (2.0 : Float),
  )
  assert_true(@v4_bench.mat4_invert_affine_into(inv, 0, m, 0))
  @v4_bench.mat4_mul_into(prod, 0, m, 0, inv, 0)
  let eps : Float = Float::from_double(1.0e-5)
  for c = 0; c < 4; c = c + 1 {
    for r = 0; r < 4; r = r + 1 {
      let expected : Float = if c == r { 1.0 } else { 0.0 }
      assert_true((prod[c * 4 + r] - expected).abs() <= eps)
    }
  }
}

///|
test "w3 voxel 64^3 mesher deterministic and sensitive to single-voxel mutation" {
  assert_eq(@v4_bench.w3_init(), @v4_bench.W3_VOLUME)
  let bytes0 = @v4_bench.w3_step(0)
  let quads0 = @v4_bench.w3_quad_count()
  assert_true(quads0 > 4000)
  assert_true(quads0 < @v4_bench.W3_MAX_QUADS)
  assert_eq(bytes0, quads0 * 56)
  let hash0 = @v4_bench.fnv1a_32_slab(0, bytes0)
  // Replay matches identically
  let bytes1 = @v4_bench.w3_step(0)
  assert_eq(bytes1, bytes0)
  assert_eq(@v4_bench.fnv1a_32_slab(0, bytes1), hash0)
  // Variant mutation changes geometry deterministically
  let bytes_mut = @v4_bench.w3_step(1)
  assert_true(@v4_bench.fnv1a_32_slab(0, bytes_mut) != hash0)
  // Canonical variant restores exact hash
  let bytes2 = @v4_bench.w3_step(0)
  assert_eq(bytes2, bytes0)
  assert_eq(@v4_bench.fnv1a_32_slab(0, bytes2), hash0)
}

///|
test "w4 particles 100k deterministic from seed and finite" {
  assert_eq(@v4_bench.w4_init(@v4_bench.W4_SEED), @v4_bench.W4_PARTICLE_COUNT)
  let bytes0 = @v4_bench.w4_step(5)
  assert_eq(bytes0, @v4_bench.W4_OUT_BYTES)
  let hash0 = @v4_bench.fnv1a_32_slab(0, bytes0)
  for idx = 0; idx < 1000; idx = idx + 1 {
    let v = @v4_bench.slab_read_f32(idx * 400 * 4)
    assert_true(v.is_finite())
  }
  // Resetting with the same seed reproduces exact output
  assert_eq(@v4_bench.w4_init(@v4_bench.W4_SEED), @v4_bench.W4_PARTICLE_COUNT)
  let bytes1 = @v4_bench.w4_step(5)
  assert_eq(bytes1, bytes0)
  assert_eq(@v4_bench.fnv1a_32_slab(0, bytes1), hash0)
  // Different seed diverges
  assert_eq(
    @v4_bench.w4_init(@v4_bench.W4_SEED ^ 1U),
    @v4_bench.W4_PARTICLE_COUNT,
  )
  let bytes2 = @v4_bench.w4_step(5)
  assert_true(@v4_bench.fnv1a_32_slab(0, bytes2) != hash0)
}

///|
test "canonical comparator positive and negative controls" {
  let a = FixedArray::make(8, (1.0 : Float))
  let b = FixedArray::make(8, (1.0 : Float))
  let tol : Float = Float::from_double(1.0e-5)
  // Positive control: exact match
  let r_ok = @v4_bench.compare_f32_arrays(a, b, 8, tol)
  assert_true(r_ok.equivalent)
  assert_eq(r_ok.mismatch_count, 0)
  // Negative control 1: single element exceeds tolerance
  b[5] = Float::from_double(1.001)
  let r_div = @v4_bench.compare_f32_arrays(a, b, 8, tol)
  assert_false(r_div.equivalent)
  assert_eq(r_div.mismatch_count, 1)
  assert_eq(r_div.first_mismatch_idx, 5)
  // Negative control 2: NaN injected
  b[5] = (0.0 : Float) / (0.0 : Float)
  let r_nan = @v4_bench.compare_f32_arrays(a, b, 8, tol)
  assert_false(r_nan.equivalent)
  assert_eq(r_nan.non_finite_count, 1)
  // Exact integer comparator positive + negative controls
  let ua = FixedArray::make(4, 42U)
  let ub = FixedArray::make(4, 42U)
  assert_true(@v4_bench.compare_u32_arrays(ua, ub, 4).equivalent)
  ub[2] = 43U
  let r_u = @v4_bench.compare_u32_arrays(ua, ub, 4)
  assert_false(r_u.equivalent)
  assert_eq(r_u.first_mismatch_idx, 2)
}

///|
test "staging pattern probe and opaque gc array length" {
  let h = @v4_bench.probe_staging_write_pattern(64)
  assert_true(h != 0U)
  assert_eq(@v4_bench.fnv1a_32_slab(0, 256), h)
  let arr = @v4_bench.probe_opaque_gc_array()
  assert_eq(arr.length(), 256)
}
