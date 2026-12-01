///|
/// Exported ESM entrypoint for `site/ecdsa-lab/ecdsa_mbt.mjs`.
/// Accepts `(profile_id, pub_hex, digest_hex, sig_hex)` and returns JSON:
/// `{"outcome":"Valid"|"InvalidSignature"|"MalformedInputError","code":<int>,"reason":"<str>"}`.
#export_name("ecdsa_verify_profile")
pub fn ecdsa_verify_profile(
  profile_id : String,
  pub_hex : String,
  digest_hex : String,
  sig_hex : String,
) -> String {
  @ecdsa.verify_profile_hex_json(profile_id, pub_hex, digest_hex, sig_hex)
}
