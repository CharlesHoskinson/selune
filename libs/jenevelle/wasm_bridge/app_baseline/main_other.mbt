///|
/// Non-Wasm-GC target stub for `wasm_bridge/app_baseline` preserving exact cross-target `.mbti` parity.

///|
pub fn selune_abi_version() -> Int {
  @web.wasm_bridge_abi_version
}

///|
pub fn selune_abi_digest_word(index : Int) -> Int {
  @web.wasm_bridge_abi_digest_word(index)
}

///|
pub fn selune_string_mode() -> Int {
  2
}

///|
pub fn selune_bootstrap_status() -> Int {
  0
}

///|
pub fn selune_live_handles() -> Int {
  0
}

///|
pub fn selune_live_listeners() -> Int {
  0
}

///|
pub fn selune_click_count() -> Int {
  0
}

///|
pub fn selune_start() -> Int {
  0
}

///|
pub fn selune_roundtrip_text(el_id_sid : Int, text_sid : Int) -> Int {
  ignore(el_id_sid)
  ignore(text_sid)
  0
}

///|
pub fn selune_mount_demo() -> Int {
  0
}

///|
pub fn selune_dispose() -> Unit {
  ()
}
