///|
/// Wall-clock benchmark of the public operations.
///
/// Run: `moon run --release --target wasm-gc cmd/bls_bench`
/// The program prints the mean time of one call, in milliseconds.

///|
/// Print the best mean time of 5 rounds of `count` calls. The best round is
/// the round with the least disturbance from the host.
fn time_ms(name : String, count : Int, f : () -> Unit) -> Unit {
  // One call before the measurement, so that lazy tables exist.
  f()
  let mut best = 1.0e30
  for round = 0; round < 5; round = round + 1 {
    let start = @bench.monotonic_clock_start()
    for i = 0; i < count; i = i + 1 {
      f()
    }
    // `monotonic_clock_end` returns microseconds.
    let t = @bench.monotonic_clock_end(start) / count.to_double() / 1000.0
    if t < best {
      best = t
    }
  }
  println(name + ": " + best.to_string() + " ms")
}

///|
fn main {
  let k = @bigint.BigInt::from_octets(
    b"\x5a\x11\x22\x33\x44\x55\x66\x77\x88\x99\xaa\xbb\xcc\xdd\xee\xff\x01\x23\x45\x67\x89\xab\xcd\xef\x10\x32\x54\x76\x98\xba\xdc\xfe",
  )
  let g1 = @bls.g1_generator()
  let g2 = @bls.g2_generator()
  let p = @bls.g1_scalar_mul(k, g1)
  let q = @bls.g2_scalar_mul(k, g2)
  let pc = @bls.g1_compress(p)
  let qc = @bls.g2_compress(q)
  let msg = b"an 80-byte message for the benchmark of hash to curve, padded to length ......."
  let dst = b"BLS_SIG_BLS12381G2_XMD:SHA-256_SSWU_RO_NUL_"
  let ml = @bls.miller_loop(p, q)
  let ml2 = @bls.miller_loop(@bls.g1_neg(p), q)
  let mut sink = 0
  time_ms("g1_scalar_mul (255-bit scalar)", 50, fn() {
    sink = sink + @bls.g1_compress(@bls.g1_scalar_mul(k, p)).length()
  })
  time_ms("g2_scalar_mul (255-bit scalar)", 20, fn() {
    sink = sink + @bls.g2_compress(@bls.g2_scalar_mul(k, q)).length()
  })
  let two = @bigint.BigInt::from_int(2)
  let ks : Array[@bigint.BigInt] = []
  let p1s : Array[@bls.G1] = []
  let p2s : Array[@bls.G2] = []
  let mut kk = k
  for i = 0; i < 100; i = i + 1 {
    kk = kk * kk + two
    kk = kk % (two << 254)
    ks.push(kk)
    // The points have z = 1, as the points that `uncompress` returns.
    p1s.push(@bls.g1_uncompress(@bls.g1_compress(@bls.g1_scalar_mul(kk, g1))).unwrap())
    p2s.push(@bls.g2_uncompress(@bls.g2_compress(@bls.g2_scalar_mul(kk, g2))).unwrap())
  }
  for n in [10, 100] {
    let kn = ks.iter().take(n).collect()
    let a1 = p1s.iter().take(n).collect()
    let a2 = p2s.iter().take(n).collect()
    time_ms("g1_multi_scalar_mul (n = " + n.to_string() + ")", 5, fn() {
      sink = sink + @bls.g1_compress(@bls.g1_multi_scalar_mul(kn, a1)).length()
    })
    time_ms("g2_multi_scalar_mul (n = " + n.to_string() + ")", 3, fn() {
      sink = sink + @bls.g2_compress(@bls.g2_multi_scalar_mul(kn, a2)).length()
    })
  }
  time_ms("g1_add", 2000, fn() { ignore(@bls.g1_add(p, g1)) })
  time_ms("g2_add", 2000, fn() { ignore(@bls.g2_add(q, g2)) })
  time_ms("g1_compress", 200, fn() { sink = sink + @bls.g1_compress(p).length() })
  time_ms("g2_compress", 200, fn() { sink = sink + @bls.g2_compress(q).length() })
  time_ms("g1_uncompress", 50, fn() { ignore(@bls.g1_uncompress(pc)) })
  time_ms("g2_uncompress", 20, fn() { ignore(@bls.g2_uncompress(qc)) })
  time_ms("g1_hash_to_group", 50, fn() {
    ignore(@bls.g1_hash_to_group(msg, dst))
  })
  time_ms("g2_hash_to_group", 20, fn() {
    ignore(@bls.g2_hash_to_group(msg, dst))
  })
  time_ms("miller_loop", 20, fn() { ignore(@bls.miller_loop(p, q)) })
  time_ms("ml_mul", 2000, fn() { ignore(@bls.ml_mul(ml, ml2)) })
  time_ms("final_verify", 20, fn() {
    if @bls.final_verify(ml, ml2) {
      sink = sink + 1
    }
  })
  time_ms("pairing check: 2 miller_loop + final_verify", 10, fn() {
    let a = @bls.miller_loop(p, q)
    let b = @bls.miller_loop(g1, @bls.g2_scalar_mul(k, q))
    if @bls.final_verify(a, b) {
      sink = sink + 1
    }
  })
  println("sink: " + sink.to_string())
}
