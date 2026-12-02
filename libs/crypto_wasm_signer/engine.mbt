///|
/// Single-attempt linear-memory ABI engine (`selune-wasm-signer-abi-v1`).
///
/// Enforces the exact lifecycle `IDLE(0) -> BEGUN(1) -> SIGNED_VERIFIED(2) -> CLEARED(3)`
/// (or `FAILED(4)`), ABI bounds via `@prove`, and in-module secret scratch zeroization.
/// Tested identically on `native` and `wasm`, and driven directly by the exported
/// linear-memory functions in `libs/crypto_wasm_signer/wasm_export/`.
///
/// Compiles ONLY on `["wasm", "native"]`.

///|
/// Mutable single-attempt signer session holding lifecycle state and preallocated
/// wipeable scratch buffers (zero persistent secret storage across `clear`).
pub struct WasmSignerEngine {
  priv mut state : Int
  priv mut was_cleared : Bool
  priv mut profile_id : Int
  priv mut pubkey_len : Int
  priv mut input_len : Int
  priv mut entropy_len : Int
  priv mut attempt_flags : Int
  priv mut last_sig_len : Int
  priv mut last_pubkey_len : Int
  priv secret_scratch : FixedArray[Byte]
  priv entropy_scratch : FixedArray[Byte]
}

///|
pub fn WasmSignerEngine::new() -> WasmSignerEngine {
  {
    state: WS_STATE_IDLE,
    was_cleared: false,
    profile_id: 0,
    pubkey_len: 0,
    input_len: 0,
    entropy_len: 0,
    attempt_flags: 0,
    last_sig_len: 0,
    last_pubkey_len: 0,
    secret_scratch: FixedArray::make(WS_SECRET_KEY_LEN, b'\x00'),
    entropy_scratch: FixedArray::make(WS_ENTROPY_LEN, b'\x00'),
  }
}

///|
pub fn WasmSignerEngine::state(self : WasmSignerEngine) -> Int {
  self.state
}

///|
pub fn WasmSignerEngine::last_sig_len(self : WasmSignerEngine) -> Int {
  if self.state == WS_STATE_SIGNED_VERIFIED {
    self.last_sig_len
  } else {
    0
  }
}

///|
pub fn WasmSignerEngine::last_pubkey_len(self : WasmSignerEngine) -> Int {
  if self.state == WS_STATE_CLEARED {
    0
  } else {
    self.last_pubkey_len
  }
}

///|
/// Wipe all internal mutable scratch buffers and reset session metadata.
pub fn WasmSignerEngine::wipe_internal_state(self : WasmSignerEngine) -> Unit {
  wipe_bytes(self.secret_scratch)
  wipe_bytes(self.entropy_scratch)
  self.profile_id = 0
  self.pubkey_len = 0
  self.input_len = 0
  self.entropy_len = 0
  self.attempt_flags = 0
  self.last_sig_len = 0
  self.last_pubkey_len = 0
}

///|
/// Mark the session `CLEARED` (`3`) after wiping internal scratch.
/// Callers targeting linear-memory Wasm MUST also execute Wasm `memory.fill`
/// over `[WS_SECRET_BASE, WS_SECRET_BASE + WS_SECRET_LEN)`.
pub fn WasmSignerEngine::clear(self : WasmSignerEngine) -> Int {
  self.wipe_internal_state()
  self.was_cleared = true
  self.state = WS_STATE_CLEARED
  WS_OK
}

///|
/// Validate and begin one single-use signing attempt (`IDLE -> BEGUN`).
/// `CLEARED` (`3`) is permanently terminal; calling `begin` in any state other
/// than `IDLE` returns `ERR_SINGLE_ATTEMPT_VIOLATION` (`-10`).
pub fn WasmSignerEngine::begin(
  self : WasmSignerEngine,
  profile_id : Int,
  pubkey_len : Int,
  input_len : Int,
  entropy_len : Int,
  attempt_flags : Int,
) -> Int {
  if self.was_cleared {
    self.state = WS_STATE_CLEARED
    self.last_sig_len = 0
    return ERR_SINGLE_ATTEMPT_VIOLATION
  }
  let (admitted, next_state) = @prove.lifecycle_begin_transition(self.state)
  if !admitted {
    self.state = next_state
    self.last_sig_len = 0
    return ERR_SINGLE_ATTEMPT_VIOLATION
  }
  if !@prove.abi_layout_disjoint_and_bounded() {
    self.state = WS_STATE_FAILED
    return ERR_INVALID_STATE
  }
  let profile = match SigningProfile::from_id(profile_id) {
    Some(p) => p
    None => {
      self.state = WS_STATE_FAILED
      return ERR_UNSUPPORTED_PROFILE
    }
  }
  // Only bit 0 (prehash capability) is defined in v1.
  if (attempt_flags & -2) != 0 {
    self.state = WS_STATE_FAILED
    return ERR_INVALID_REQUEST
  }
  let has_prehash = (attempt_flags & WS_FLAG_PREHASH_CAP) != 0
  if profile.requires_prehash_flag() {
    if !has_prehash {
      self.state = WS_STATE_FAILED
      return ERR_UNAUTHORIZED_PREHASH
    }
  } else if has_prehash {
    self.state = WS_STATE_FAILED
    return ERR_UNAUTHORIZED_PREHASH
  }

  // Validate exact public key length per profile.
  let pk_ok = match profile {
    P256TranscriptP1363 | P256TranscriptStrictDer =>
      pubkey_len == 33 || pubkey_len == 65
    Secp256k1TranscriptP1363
    | Secp256k1TranscriptStrictDer
    | Secp256k1Cip49Digest => pubkey_len == 33
    Bip340Message32 => pubkey_len == 32
  }
  if !pk_ok {
    self.state = WS_STATE_FAILED
    return ERR_INVALID_REQUEST
  }

  // Validate exact input length per profile.
  let input_ok = if profile.uses_digest_input() {
    input_len == WS_DIGEST_IN_LEN
  } else {
    @prove.abi_transcript_len_ok(input_len)
  }
  if !input_ok {
    self.state = WS_STATE_FAILED
    return ERR_INVALID_REQUEST
  }

  // Validate entropy length per profile.
  if profile.is_secp256k1() {
    if entropy_len != WS_ENTROPY_LEN {
      self.state = WS_STATE_FAILED
      return ERR_ENTROPY_INVALID
    }
  } else if entropy_len != 0 && entropy_len != WS_ENTROPY_LEN {
    self.state = WS_STATE_FAILED
    return ERR_ENTROPY_INVALID
  }

  self.profile_id = profile_id
  self.pubkey_len = pubkey_len
  self.input_len = input_len
  self.entropy_len = entropy_len
  self.attempt_flags = attempt_flags
  self.last_sig_len = 0
  self.state = next_state
  WS_OK
}

///|
/// Execute the single signing attempt against abstract linear-memory load/store
/// callbacks (`read_byte(addr) -> Byte`, `write_byte(addr, b) -> Unit`).
pub fn WasmSignerEngine::sign_once_with_mem(
  self : WasmSignerEngine,
  read_byte : (Int) -> Byte,
  write_byte : (Int, Byte) -> Unit,
) -> Int {
  if self.was_cleared {
    return ERR_SINGLE_ATTEMPT_VIOLATION
  }
  let lrc = @prove.lifecycle_sign_check(self.state)
  if lrc != WS_OK {
    return lrc
  }
  let profile = match SigningProfile::from_id(self.profile_id) {
    Some(p) => p
    None => {
      self.state = WS_STATE_FAILED
      return ERR_UNSUPPORTED_PROFILE
    }
  }

  // Read public key from PUBKEY_IN_PTR[0..pubkey_len).
  if !@prove.abi_region_slice_ok(
      0,
      self.pubkey_len,
      WS_PUBKEY_IN_PTR,
      WS_PUBKEY_IN_MAX,
    ) {
    self.state = WS_STATE_FAILED
    return ERR_INVALID_REQUEST
  }
  let pk_arr = FixedArray::make(self.pubkey_len, b'\x00')
  for i = 0; i < self.pubkey_len; i = i + 1 {
    pk_arr[i] = read_byte(WS_PUBKEY_IN_PTR + i)
  }
  let pubkey = Bytes::from_array(pk_arr)

  // Read approved input (DIGEST_IN_PTR or TRANSCRIPT_PTR).
  let input_base = if profile.uses_digest_input() {
    WS_DIGEST_IN_PTR
  } else {
    WS_TRANSCRIPT_PTR
  }
  let input_cap = if profile.uses_digest_input() {
    WS_DIGEST_IN_LEN
  } else {
    WS_TRANSCRIPT_MAX
  }
  if !@prove.abi_region_slice_ok(0, self.input_len, input_base, input_cap) {
    self.state = WS_STATE_FAILED
    return ERR_INVALID_REQUEST
  }
  let in_arr = FixedArray::make(self.input_len, b'\x00')
  for i = 0; i < self.input_len; i = i + 1 {
    in_arr[i] = read_byte(input_base + i)
  }
  let input = Bytes::from_array(in_arr)

  let sig_res = if profile.is_p256() {
    if (self.attempt_flags & WS_FLAG_PREHASH_CAP) != 0 {
      self.state = WS_STATE_FAILED
      return ERR_UNAUTHORIZED_PREHASH
    }
    let raw_arr = FixedArray::make(WS_RAW_SIG_IN_LEN, b'\x00')
    for i = 0; i < WS_RAW_SIG_IN_LEN; i = i + 1 {
      raw_arr[i] = read_byte(WS_RAW_SIG_IN_PTR + i)
    }
    postprocess_p256_signature(
      profile,
      pubkey,
      input,
      Bytes::from_array(raw_arr),
    )
  } else {
    if self.entropy_len != WS_ENTROPY_LEN {
      self.state = WS_STATE_FAILED
      return ERR_ENTROPY_INVALID
    }
    if profile.requires_prehash_flag() &&
      (self.attempt_flags & WS_FLAG_PREHASH_CAP) == 0 {
      self.state = WS_STATE_FAILED
      return ERR_UNAUTHORIZED_PREHASH
    }
    for i = 0; i < WS_SECRET_KEY_LEN; i = i + 1 {
      self.secret_scratch[i] = read_byte(WS_SECRET_KEY_PTR + i)
    }
    for i = 0; i < WS_ENTROPY_LEN; i = i + 1 {
      self.entropy_scratch[i] = read_byte(WS_ENTROPY_PTR + i)
      // Immediately consume & wipe ENTROPY_PTR[0..256) in linear memory so no
      // second consuming call can ever reuse stale entropy (fail closed -16).
      write_byte(WS_ENTROPY_PTR + i, b'\x00')
    }
    let res = match profile {
      Bip340Message32 =>
        sign_bip340_blinded(
          self.secret_scratch,
          self.entropy_scratch,
          pubkey,
          input,
        )
      _ =>
        sign_secp256k1_ecdsa_blinded(
          profile,
          self.secret_scratch,
          self.entropy_scratch,
          pubkey,
          input,
        )
    }
    wipe_bytes(self.secret_scratch)
    wipe_bytes(self.entropy_scratch)
    res
  }

  match sig_res {
    Ok(sig) => {
      let sig_len = sig.length()
      if !@prove.abi_region_slice_ok(0, sig_len, WS_SIG_OUT_PTR, WS_SIG_OUT_MAX) {
        self.state = WS_STATE_FAILED
        return ERR_ENCODING_FAILED
      }
      for i = 0; i < sig_len; i = i + 1 {
        write_byte(WS_SIG_OUT_PTR + i, sig[i])
      }
      self.last_sig_len = sig_len
      self.state = WS_STATE_SIGNED_VERIFIED
      WS_OK
    }
    Err(code) => {
      self.last_sig_len = 0
      self.state = WS_STATE_FAILED
      code
    }
  }
}

///|
/// Independent public verification over linear memory (`ws_verify_candidate`).
pub fn verify_candidate_with_mem(
  profile_id : Int,
  pubkey_len : Int,
  input_len : Int,
  sig_len : Int,
  read_byte : (Int) -> Byte,
) -> Int {
  let profile = match SigningProfile::from_id(profile_id) {
    Some(p) => p
    None => return ERR_UNSUPPORTED_PROFILE
  }
  if !@prove.abi_region_slice_ok(0, pubkey_len, WS_PUBKEY_IN_PTR, WS_PUBKEY_IN_MAX) {
    return ERR_INVALID_REQUEST
  }
  let input_base = if profile.uses_digest_input() {
    WS_DIGEST_IN_PTR
  } else {
    WS_TRANSCRIPT_PTR
  }
  let input_cap = if profile.uses_digest_input() {
    WS_DIGEST_IN_LEN
  } else {
    WS_TRANSCRIPT_MAX
  }
  if !@prove.abi_region_slice_ok(0, input_len, input_base, input_cap) {
    return ERR_INVALID_REQUEST
  }
  if !@prove.abi_region_slice_ok(0, sig_len, WS_SIG_OUT_PTR, WS_SIG_OUT_MAX) {
    return ERR_INVALID_REQUEST
  }
  let pk_arr = FixedArray::make(pubkey_len, b'\x00')
  for i = 0; i < pubkey_len; i = i + 1 {
    pk_arr[i] = read_byte(WS_PUBKEY_IN_PTR + i)
  }
  let in_arr = FixedArray::make(input_len, b'\x00')
  for i = 0; i < input_len; i = i + 1 {
    in_arr[i] = read_byte(input_base + i)
  }
  let sig_arr = FixedArray::make(sig_len, b'\x00')
  for i = 0; i < sig_len; i = i + 1 {
    sig_arr[i] = read_byte(WS_SIG_OUT_PTR + i)
  }
  verify_candidate_bytes(
    profile,
    Bytes::from_array(pk_arr),
    Bytes::from_array(in_arr),
    Bytes::from_array(sig_arr),
  )
}

///|
/// Derive secp256k1 public key from `SECRET_KEY_PTR[0..32]` and `ENTROPY_PTR[0..256]`
/// into `PUBKEY_OUT_PTR` (`ws_derive_pubkey`). Works in `IDLE` before `ws_clear()`.
pub fn WasmSignerEngine::derive_pubkey_with_mem(
  self : WasmSignerEngine,
  profile_id : Int,
  read_byte : (Int) -> Byte,
  write_byte : (Int, Byte) -> Unit,
) -> Int {
  if self.state == WS_STATE_CLEARED {
    return ERR_SINGLE_ATTEMPT_VIOLATION
  }
  if self.state != WS_STATE_IDLE {
    return ERR_INVALID_STATE
  }
  let profile = match SigningProfile::from_id(profile_id) {
    Some(p) => p
    None => return ERR_UNSUPPORTED_PROFILE
  }
  if !profile.is_secp256k1() {
    return ERR_UNSUPPORTED_PROFILE
  }
  for i = 0; i < WS_SECRET_KEY_LEN; i = i + 1 {
    self.secret_scratch[i] = read_byte(WS_SECRET_KEY_PTR + i)
  }
  for i = 0; i < WS_ENTROPY_LEN; i = i + 1 {
    self.entropy_scratch[i] = read_byte(WS_ENTROPY_PTR + i)
    // Consume & zero ENTROPY_PTR[0..256) immediately on read.
    write_byte(WS_ENTROPY_PTR + i, b'\x00')
  }
  let res = derive_pubkey_secp256k1_blinded(
    profile,
    self.secret_scratch,
    self.entropy_scratch,
  )
  wipe_bytes(self.secret_scratch)
  wipe_bytes(self.entropy_scratch)
  match res {
    Ok(pk) => {
      let pk_len = pk.length()
      if !@prove.abi_region_slice_ok(
          0,
          pk_len,
          WS_PUBKEY_OUT_PTR,
          WS_PUBKEY_OUT_MAX,
        ) {
        return ERR_ENCODING_FAILED
      }
      for i = 0; i < pk_len; i = i + 1 {
        write_byte(WS_PUBKEY_OUT_PTR + i, pk[i])
      }
      self.last_pubkey_len = pk_len
      WS_OK
    }
    Err(e) => e
  }
}

///|
/// Generate a secp256k1 keypair from `ENTROPY_PTR[0..256]`, writing secret `d` to
/// `SECRET_KEY_PTR[0..32]` and public key to `PUBKEY_OUT_PTR` (`ws_keygen_secp256k1`).
pub fn WasmSignerEngine::keygen_secp256k1_with_mem(
  self : WasmSignerEngine,
  profile_id : Int,
  read_byte : (Int) -> Byte,
  write_byte : (Int, Byte) -> Unit,
) -> Int {
  if self.state == WS_STATE_CLEARED {
    return ERR_SINGLE_ATTEMPT_VIOLATION
  }
  if self.state != WS_STATE_IDLE {
    return ERR_INVALID_STATE
  }
  let profile = match SigningProfile::from_id(profile_id) {
    Some(p) => p
    None => return ERR_UNSUPPORTED_PROFILE
  }
  if !profile.is_secp256k1() {
    return ERR_UNSUPPORTED_PROFILE
  }
  for i = 0; i < WS_ENTROPY_LEN; i = i + 1 {
    self.entropy_scratch[i] = read_byte(WS_ENTROPY_PTR + i)
    // Consume & zero ENTROPY_PTR[0..256) immediately on read so subsequent
    // ws_derive_pubkey or ws_sign_once calls MUST refill fresh entropy.
    write_byte(WS_ENTROPY_PTR + i, b'\x00')
  }
  let res = keygen_secp256k1_blinded(
    profile,
    self.entropy_scratch,
    self.secret_scratch,
  )
  wipe_bytes(self.entropy_scratch)
  match res {
    Ok(pk) => {
      let pk_len = pk.length()
      if !@prove.abi_region_slice_ok(
          0,
          pk_len,
          WS_PUBKEY_OUT_PTR,
          WS_PUBKEY_OUT_MAX,
        ) {
        wipe_bytes(self.secret_scratch)
        return ERR_ENCODING_FAILED
      }
      for i = 0; i < WS_SECRET_KEY_LEN; i = i + 1 {
        write_byte(WS_SECRET_KEY_PTR + i, self.secret_scratch[i])
      }
      wipe_bytes(self.secret_scratch)
      for i = 0; i < pk_len; i = i + 1 {
        write_byte(WS_PUBKEY_OUT_PTR + i, pk[i])
      }
      self.last_pubkey_len = pk_len
      WS_OK
    }
    Err(e) => {
      wipe_bytes(self.secret_scratch)
      e
    }
  }
}

///|
/// Authenticate and decrypt a 32-byte secp256k1 secret scalar envelope strictly
/// inside linear WASM memory (`ws_unwrap_secp256k1_envelope`, `R1-14`).
///
/// Reads `key[32]` (`WS_ENVELOPE_KEY_PTR`), `iv[12]` (`WS_ENVELOPE_IV_PTR`),
/// `ct||tag[48]` (`WS_ENVELOPE_CT_PTR`), and `aad[aad_len]` (`WS_ENVELOPE_AAD_PTR`),
/// wipes all envelope input slots immediately on read, verifies the 128-bit GCM tag
/// in constant time, validates `1 <= d < secp256k1.n`, and writes plaintext `d`
/// solely to `WS_SECRET_KEY_PTR[0..32)`. Fails closed to `WS_STATE_FAILED` and
/// zeros `WS_SECRET_KEY_PTR` on any authentication or validation failure.
pub fn WasmSignerEngine::unwrap_secp256k1_envelope_with_mem(
  self : WasmSignerEngine,
  aad_len : Int,
  read_byte : (Int) -> Byte,
  write_byte : (Int, Byte) -> Unit,
) -> Int {
  if self.was_cleared || self.state == WS_STATE_CLEARED {
    return ERR_SINGLE_ATTEMPT_VIOLATION
  }
  if self.state != WS_STATE_IDLE {
    return ERR_INVALID_STATE
  }
  if !@prove.abi_layout_disjoint_and_bounded() ||
    !@prove.abi_region_slice_ok(
      0,
      WS_ENVELOPE_KEY_LEN,
      WS_ENVELOPE_KEY_PTR,
      WS_ENVELOPE_KEY_LEN,
    ) ||
    !@prove.abi_region_slice_ok(
      0,
      WS_ENVELOPE_IV_LEN,
      WS_ENVELOPE_IV_PTR,
      WS_ENVELOPE_IV_LEN,
    ) ||
    !@prove.abi_region_slice_ok(
      0,
      WS_ENVELOPE_CT_LEN,
      WS_ENVELOPE_CT_PTR,
      WS_ENVELOPE_CT_LEN,
    ) ||
    !@prove.abi_region_slice_ok(
      0,
      aad_len,
      WS_ENVELOPE_AAD_PTR,
      WS_ENVELOPE_AAD_MAX,
    ) {
    self.state = WS_STATE_FAILED
    return ERR_INVALID_REQUEST
  }

  let key32 = FixedArray::make(WS_ENVELOPE_KEY_LEN, b'\x00')
  let iv12 = FixedArray::make(WS_ENVELOPE_IV_LEN, b'\x00')
  let ct48 = FixedArray::make(WS_ENVELOPE_CT_LEN, b'\x00')
  let aad_buf = FixedArray::make(if aad_len > 0 { aad_len } else { 1 }, b'\x00')

  for i = 0; i < WS_ENVELOPE_KEY_LEN; i = i + 1 {
    key32[i] = read_byte(WS_ENVELOPE_KEY_PTR + i)
    write_byte(WS_ENVELOPE_KEY_PTR + i, b'\x00')
  }
  for i = 0; i < WS_ENVELOPE_IV_LEN; i = i + 1 {
    iv12[i] = read_byte(WS_ENVELOPE_IV_PTR + i)
    write_byte(WS_ENVELOPE_IV_PTR + i, b'\x00')
  }
  for i = 0; i < WS_ENVELOPE_CT_LEN; i = i + 1 {
    ct48[i] = read_byte(WS_ENVELOPE_CT_PTR + i)
    write_byte(WS_ENVELOPE_CT_PTR + i, b'\x00')
  }
  for i = 0; i < aad_len; i = i + 1 {
    aad_buf[i] = read_byte(WS_ENVELOPE_AAD_PTR + i)
    write_byte(WS_ENVELOPE_AAD_PTR + i, b'\x00')
  }

  let res = aes256_gcm_open_32(
    key32,
    iv12,
    ct48,
    aad_buf,
    aad_len,
    self.secret_scratch,
  )
  wipe_bytes(key32)
  wipe_bytes(iv12)
  wipe_bytes(ct48)
  wipe_bytes(aad_buf)

  match res {
    Ok(_) => {
      for i = 0; i < WS_SECRET_KEY_LEN; i = i + 1 {
        write_byte(WS_SECRET_KEY_PTR + i, self.secret_scratch[i])
      }
      wipe_bytes(self.secret_scratch)
      WS_OK
    }
    Err(code) => {
      wipe_bytes(self.secret_scratch)
      for i = 0; i < WS_SECRET_KEY_LEN; i = i + 1 {
        write_byte(WS_SECRET_KEY_PTR + i, b'\x00')
      }
      self.state = WS_STATE_FAILED
      code
    }
  }
}
