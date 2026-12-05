///|
/// Public non-secret ABI constants, closed profile enum, lifecycle states, and
/// stable error codes for `selune-wasm-signer-abi-v1`.
///
/// All secret signing entry points live exclusively in `["wasm", "native"]`-gated
/// files so importing or calling any secret signing function on `--target wasm-gc`
/// or `--target js` fails compilation cleanly (`WASM-SIGN-001`).

///|
pub const WS_ABI_VERSION : Int = 1

///|
pub const WS_EXPECTED_MEMORY_BYTES : Int = @prove.ABI_MEMORY_BYTES

///|
pub const WS_SECRET_BASE : Int = @prove.ABI_SECRET_BASE

///|
pub const WS_SECRET_LEN : Int = @prove.ABI_SECRET_LEN

///|
pub const WS_SECRET_KEY_PTR : Int = @prove.ABI_SECRET_KEY_PTR

///|
pub const WS_SECRET_KEY_LEN : Int = @prove.ABI_SECRET_KEY_LEN

///|
pub const WS_ENTROPY_PTR : Int = @prove.ABI_ENTROPY_PTR

///|
pub const WS_ENTROPY_LEN : Int = @prove.ABI_ENTROPY_LEN

///|
pub const WS_SENTINEL_PTR : Int = @prove.ABI_SENTINEL_PTR

///|
pub const WS_SENTINEL_LEN : Int = @prove.ABI_SENTINEL_LEN

///|
/// Disjoint in-module AES-256-GCM envelope unwrap arena strictly inside the
/// `[WS_SECRET_BASE, WS_SECRET_BASE + WS_SECRET_LEN)` (`[4096..12288)`) secret arena
/// so `ws_unwrap_secp256k1_envelope` and `ws_clear` wipe all envelope scratch (`R1-14`).
pub const WS_ENVELOPE_KEY_PTR : Int = 4736

///|
pub const WS_ENVELOPE_KEY_LEN : Int = 32

///|
pub const WS_ENVELOPE_IV_PTR : Int = 4800

///|
pub const WS_ENVELOPE_IV_LEN : Int = 12

///|
pub const WS_ENVELOPE_CT_PTR : Int = 4864

///|
pub const WS_ENVELOPE_CT_LEN : Int = 48

///|
pub const WS_ENVELOPE_AAD_PTR : Int = 5120

///|
pub const WS_ENVELOPE_AAD_MAX : Int = 4096

///|
pub const WS_ENVELOPE_SCRATCH_END : Int = 9216

///|
pub const WS_PUBKEY_IN_PTR : Int = @prove.ABI_PUBKEY_IN_PTR

///|
pub const WS_PUBKEY_IN_MAX : Int = @prove.ABI_PUBKEY_IN_MAX

///|
pub const WS_DIGEST_IN_PTR : Int = @prove.ABI_DIGEST_IN_PTR

///|
pub const WS_DIGEST_IN_LEN : Int = @prove.ABI_DIGEST_IN_LEN

///|
pub const WS_RAW_SIG_IN_PTR : Int = @prove.ABI_RAW_SIG_IN_PTR

///|
pub const WS_RAW_SIG_IN_LEN : Int = @prove.ABI_RAW_SIG_IN_LEN

///|
pub const WS_SIG_OUT_PTR : Int = @prove.ABI_SIG_OUT_PTR

///|
pub const WS_SIG_OUT_MAX : Int = @prove.ABI_SIG_OUT_MAX

///|
pub const WS_PUBKEY_OUT_PTR : Int = @prove.ABI_PUBKEY_OUT_PTR

///|
pub const WS_PUBKEY_OUT_MAX : Int = @prove.ABI_PUBKEY_OUT_MAX

///|
pub const WS_TRANSCRIPT_PTR : Int = @prove.ABI_TRANSCRIPT_PTR

///|
pub const WS_TRANSCRIPT_MAX : Int = @prove.ABI_TRANSCRIPT_MAX

///|
pub const WS_HEAP_START : Int = @prove.ABI_HEAP_START

///|
pub const WS_FLAG_PREHASH_CAP : Int = 1

///|
pub const WS_STATE_IDLE : Int = @prove.STATE_IDLE

///|
pub const WS_STATE_BEGUN : Int = @prove.STATE_BEGUN

///|
pub const WS_STATE_SIGNED_VERIFIED : Int = @prove.STATE_SIGNED_VERIFIED

///|
pub const WS_STATE_CLEARED : Int = @prove.STATE_CLEARED

///|
pub const WS_STATE_FAILED : Int = @prove.STATE_FAILED

///|
pub const WS_OK : Int = 0

///|
pub const ERR_SINGLE_ATTEMPT_VIOLATION : Int = -10

///|
pub const ERR_INVALID_STATE : Int = -11

///|
pub const ERR_UNSUPPORTED_PROFILE : Int = -12

///|
pub const ERR_INVALID_REQUEST : Int = -13

///|
pub const ERR_KEY_MISMATCH : Int = -14

///|
pub const ERR_UNAUTHORIZED_PREHASH : Int = -15

///|
pub const ERR_ENTROPY_INVALID : Int = -16

///|
pub const ERR_ZERO_COMPONENT : Int = -17

///|
pub const ERR_VERIFY_FAILED : Int = -18

///|
pub const ERR_ENCODING_FAILED : Int = -19

///|
pub const ERR_ENVELOPE_AUTH_FAILED : Int = -20

///|
/// Closed signing profiles binding curve, algorithm, input semantics, and output encoding.
#derive(Eq, Debug)
pub(all) enum SigningProfile {
  P256TranscriptP1363
  P256TranscriptStrictDer
  Secp256k1TranscriptP1363
  Secp256k1TranscriptStrictDer
  Secp256k1Cip49Digest
  Bip340Message32
}

///|
pub fn SigningProfile::from_id(profile_id : Int) -> SigningProfile? {
  match profile_id {
    1 => Some(P256TranscriptP1363)
    2 => Some(P256TranscriptStrictDer)
    3 => Some(Secp256k1TranscriptP1363)
    4 => Some(Secp256k1TranscriptStrictDer)
    5 => Some(Secp256k1Cip49Digest)
    6 => Some(Bip340Message32)
    _ => None
  }
}

///|
pub fn SigningProfile::to_id(self : SigningProfile) -> Int {
  match self {
    P256TranscriptP1363 => 1
    P256TranscriptStrictDer => 2
    Secp256k1TranscriptP1363 => 3
    Secp256k1TranscriptStrictDer => 4
    Secp256k1Cip49Digest => 5
    Bip340Message32 => 6
  }
}

///|
pub fn SigningProfile::is_p256(self : SigningProfile) -> Bool {
  match self {
    P256TranscriptP1363 | P256TranscriptStrictDer => true
    _ => false
  }
}

///|
pub fn SigningProfile::is_secp256k1(self : SigningProfile) -> Bool {
  !self.is_p256()
}

///|
pub fn SigningProfile::requires_prehash_flag(self : SigningProfile) -> Bool {
  match self {
    Secp256k1Cip49Digest => true
    _ => false
  }
}

///|
pub fn SigningProfile::uses_digest_input(self : SigningProfile) -> Bool {
  match self {
    Secp256k1Cip49Digest | Bip340Message32 => true
    _ => false
  }
}

///|
pub fn SigningProfile::uses_strict_der(self : SigningProfile) -> Bool {
  match self {
    P256TranscriptStrictDer | Secp256k1TranscriptStrictDer => true
    _ => false
  }
}
