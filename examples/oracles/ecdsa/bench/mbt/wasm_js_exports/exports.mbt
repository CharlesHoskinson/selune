///|
/// Exported minimal `(Int) -> Int` batch entrypoints and staging cross-verifier
/// for Silverfire across `wasm-gc`, `wasm`, and `js` (ESM) targets.

///|
#export_name("bench_self_check")
pub fn bench_self_check() -> Int {
  @bench.self_check_checksum()
}

///|
#export_name("bench_sha256_32b")
pub fn bench_sha256_32b(iters : Int) -> Int {
  @bench.run_sha256_32b(iters)
}

///|
#export_name("bench_sha256_1kib")
pub fn bench_sha256_1kib(iters : Int) -> Int {
  @bench.run_sha256_1kib(iters)
}

///|
#export_name("bench_hmac_sha256_32b")
pub fn bench_hmac_sha256_32b(iters : Int) -> Int {
  @bench.run_hmac_sha256_32b(iters)
}

///|
#export_name("bench_secp256k1_verify")
pub fn bench_secp256k1_verify(iters : Int) -> Int {
  @bench.run_secp256k1_verify(iters)
}

///|
#export_name("bench_p256_verify")
pub fn bench_p256_verify(iters : Int) -> Int {
  @bench.run_p256_verify(iters)
}

///|
#export_name("bench_rfc6979_a25_p256_verify")
pub fn bench_rfc6979_a25_p256_verify(iters : Int) -> Int {
  @bench.run_rfc6979_a25_p256_verify(iters)
}

///|
#export_name("bench_wycheproof_k1_valid")
pub fn bench_wycheproof_k1_valid(reps : Int) -> Int {
  @bench.run_wycheproof_k1_valid(reps)
}

///|
#export_name("bench_wycheproof_k1_all")
pub fn bench_wycheproof_k1_all(reps : Int) -> Int {
  @bench.run_wycheproof_k1_all(reps)
}

///|
#export_name("bench_wycheproof_p256_valid")
pub fn bench_wycheproof_p256_valid(reps : Int) -> Int {
  @bench.run_wycheproof_p256_valid(reps)
}

///|
#export_name("bench_wycheproof_p256_all")
pub fn bench_wycheproof_p256_all(reps : Int) -> Int {
  @bench.run_wycheproof_p256_all(reps)
}

///|
#export_name("bench_sign_supported")
pub fn bench_sign_supported(target_tag : Int) -> Int {
  @bench.target_sign_supported_flag(target_tag)
}

///|
#export_name("xverify_reset")
pub fn xverify_reset() -> Unit {
  @bench.xverify_reset()
}

///|
#export_name("xverify_push_pub")
pub fn xverify_push_pub(b : Int) -> Unit {
  @bench.xverify_push_pub(b)
}

///|
#export_name("xverify_push_dig")
pub fn xverify_push_dig(b : Int) -> Unit {
  @bench.xverify_push_dig(b)
}

///|
#export_name("xverify_push_sig")
pub fn xverify_push_sig(b : Int) -> Unit {
  @bench.xverify_push_sig(b)
}

///|
#export_name("xverify_run")
pub fn xverify_run(profile_tag : Int) -> Int {
  @bench.xverify_run(profile_tag)
}
