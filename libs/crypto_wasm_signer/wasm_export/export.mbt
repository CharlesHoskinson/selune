///|
/// Linear-memory WebAssembly (`--target wasm`) foreign-library export implementing
/// `selune-wasm-signer-abi-v1` (`ABI-CONTRACT.md`).
///
/// - Allowed imports: ONLY `("env", "memory")` (64 fixed unshared pages = 4 MiB).
/// - Allowed exports: ONLY `memory` and the 14 `ws_*` i32 ABI functions below.
/// - ZERO debug, deterministic-fixture, raw-nonce, or secret-extraction exports.

///|
extern "wasm" fn wasm_mem_load8_u(addr : Int) -> Int =
  #|(func (param $addr i32) (result i32)
  #|  (i32.load8_u (local.get $addr)))

///|
extern "wasm" fn wasm_mem_store8(addr : Int, val : Int) -> Unit =
  #|(func (param $addr i32) (param $val i32)
  #|  (i32.store8 (local.get $addr) (local.get $val)))

///|
extern "wasm" fn wasm_mem_fill(addr : Int, val : Int, len : Int) -> Unit =
  #|(func (param $addr i32) (param $val i32) (param $len i32)
  #|  (memory.fill (local.get $addr) (local.get $val) (local.get $len)))

///|
let g_engine : @signer.WasmSignerEngine = @signer.WasmSignerEngine::new()

///|
fn abi_read_byte(addr : Int) -> Byte {
  if addr < @signer.WS_SECRET_BASE || addr >= @signer.WS_HEAP_START {
    b'\x00'
  } else {
    (wasm_mem_load8_u(addr) & 0xFF).to_byte()
  }
}

///|
fn abi_write_byte(addr : Int, val : Byte) -> Unit {
  if addr >= @signer.WS_SECRET_BASE && addr < @signer.WS_HEAP_START {
    wasm_mem_store8(addr, val.to_int() & 0xFF)
  }
}

///|
#export_name("ws_abi_version")
pub fn ws_abi_version() -> Int {
  @signer.WS_ABI_VERSION
}

///|
#export_name("ws_expected_memory_bytes")
pub fn ws_expected_memory_bytes() -> Int {
  @signer.WS_EXPECTED_MEMORY_BYTES
}

///|
#export_name("ws_secret_base")
pub fn ws_secret_base() -> Int {
  @signer.WS_SECRET_BASE
}

///|
#export_name("ws_secret_len")
pub fn ws_secret_len() -> Int {
  @signer.WS_SECRET_LEN
}

///|
#export_name("ws_state")
pub fn ws_state() -> Int {
  g_engine.state()
}

///|
#export_name("ws_last_sig_len")
pub fn ws_last_sig_len() -> Int {
  g_engine.last_sig_len()
}

///|
#export_name("ws_last_pubkey_len")
pub fn ws_last_pubkey_len() -> Int {
  g_engine.last_pubkey_len()
}

///|
#export_name("ws_begin")
pub fn ws_begin(
  profile_id : Int,
  pubkey_len : Int,
  input_len : Int,
  entropy_len : Int,
  attempt_flags : Int,
) -> Int {
  g_engine.begin(profile_id, pubkey_len, input_len, entropy_len, attempt_flags)
}

///|
#export_name("ws_sign_once")
pub fn ws_sign_once() -> Int {
  let rc = g_engine.sign_once_with_mem(abi_read_byte, abi_write_byte)
  wasm_mem_fill(@signer.WS_ENTROPY_PTR, 0, @signer.WS_ENTROPY_LEN)
  rc
}

///|
#export_name("ws_verify_candidate")
pub fn ws_verify_candidate(
  profile_id : Int,
  pubkey_len : Int,
  input_len : Int,
  sig_len : Int,
) -> Int {
  @signer.verify_candidate_with_mem(
    profile_id,
    pubkey_len,
    input_len,
    sig_len,
    abi_read_byte,
  )
}

///|
#export_name("ws_derive_pubkey")
pub fn ws_derive_pubkey(profile_id : Int) -> Int {
  let rc = g_engine.derive_pubkey_with_mem(
    profile_id,
    abi_read_byte,
    abi_write_byte,
  )
  wasm_mem_fill(@signer.WS_ENTROPY_PTR, 0, @signer.WS_ENTROPY_LEN)
  rc
}

///|
#export_name("ws_keygen_secp256k1")
pub fn ws_keygen_secp256k1(profile_id : Int) -> Int {
  let rc = g_engine.keygen_secp256k1_with_mem(
    profile_id,
    abi_read_byte,
    abi_write_byte,
  )
  wasm_mem_fill(@signer.WS_ENTROPY_PTR, 0, @signer.WS_ENTROPY_LEN)
  rc
}

///|
#export_name("ws_unwrap_secp256k1_envelope")
pub fn ws_unwrap_secp256k1_envelope(aad_len : Int) -> Int {
  let rc = g_engine.unwrap_secp256k1_envelope_with_mem(
    aad_len,
    abi_read_byte,
    abi_write_byte,
  )
  wasm_mem_fill(
    @signer.WS_ENVELOPE_KEY_PTR,
    0,
    @signer.WS_ENVELOPE_SCRATCH_END - @signer.WS_ENVELOPE_KEY_PTR,
  )
  if rc != @signer.WS_OK {
    wasm_mem_fill(@signer.WS_SECRET_KEY_PTR, 0, @signer.WS_SECRET_KEY_LEN)
  }
  rc
}

///|
#export_name("ws_clear")
pub fn ws_clear() -> Int {
  let rc = g_engine.clear()
  let base = @signer.WS_SECRET_BASE
  let len = @signer.WS_SECRET_LEN
  if !@prove.abi_secret_wipe_range_ok(base, len) ||
    !@prove.abi_layout_disjoint_and_bounded() {
    return @signer.ERR_INVALID_STATE
  }
  wasm_mem_fill(base, 0, len)
  rc
}
