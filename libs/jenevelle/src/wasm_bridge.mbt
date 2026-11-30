///|
/// Jenevelle v2 Wasm-GC Direct Browser DOM Bridge runtime (`SWB2-001`..`SWB2-006`).
/// Compiled across all targets (`native`, `js`, `wasm`, `wasm-gc`) with identical public `.mbti`.
/// Live Wasm-GC DOM access activates ONLY after explicit `bootstrap_wasm_gc_bridge(...)` or
/// `bootstrap_live_wasm_gc_bridge(...)` with a verified ABI version.

///|
pub let wasm_bridge_module_name : String = "selune.web.v2"

///|
pub let wasm_bridge_abi_version : Int = 2

///|
pub let wasm_bridge_abi_version_str : String = "selune.web.v2/2"

///|
/// Canonical SHA-256 digest of the sorted `"selune.web.v2"` import table (`abi_manifest.json`).
/// Must match `ABI_MANIFEST_DIGEST` in `selune_wasm_gc_bridge.mjs` before `_start` / `selune_start`.
pub let wasm_bridge_abi_digest_sha256 : String = "ca73ea231aafd3eb8b15943ed4944a8f7fd887fb468704743d90d567252a5f2d"

///|
fn parse_hex_nibble(cu : Int) -> Int {
  if cu >= 0x30 && cu <= 0x39 {
    cu - 0x30
  } else if cu >= 0x61 && cu <= 0x66 {
    cu - 0x61 + 10
  } else if cu >= 0x41 && cu <= 0x46 {
    cu - 0x41 + 10
  } else {
    0
  }
}

///|
/// Returns the `index`-th (`0 <= index < 8`) big-endian 32-bit word of
/// `wasm_bridge_abi_digest_sha256` for mandatory pre-start Wasm-GC ABI verification.
pub fn wasm_bridge_abi_digest_word(index : Int) -> Int {
  if index < 0 || index >= 8 {
    return 0
  }
  let base = index * 8
  let mut acc : UInt = 0U
  for i = 0; i < 8; i = i + 1 {
    let nib = parse_hex_nibble(
      wasm_bridge_abi_digest_sha256.code_unit_at(base + i).to_int(),
    )
    acc = (acc << 4) | nib.reinterpret_as_uint()
  }
  acc.reinterpret_as_int()
}

///|
pub let wasm_bridge_default_max_string_units : Int = 1048576

///|
pub let wasm_bridge_default_chunk_units : Int = 4096

///|
pub let wasm_bridge_default_max_handles : Int = 65536

///|
pub let wasm_bridge_default_generation_limit : Int = 2147483647

///|
#derive(Eq, Debug)
pub(all) enum WasmStringMode {
  JsBuiltinStrings
  ChunkedUtf16
}

///|
pub fn WasmStringMode::code(self : WasmStringMode) -> Int {
  match self {
    JsBuiltinStrings => 1
    ChunkedUtf16 => 2
  }
}

///|
pub fn WasmStringMode::label(self : WasmStringMode) -> String {
  match self {
    JsBuiltinStrings => "js-string-builtins"
    ChunkedUtf16 => "chunked-utf16"
  }
}

///|
#derive(Eq, Debug)
pub(all) enum WasmHandleKind {
  DomElKind
  AudioContextKind
  OscillatorNodeKind
  GainNodeKind
  StereoPannerNodeKind
  AudioDestinationNodeKind
}

///|
#derive(Eq, Debug)
pub(all) enum WasmHandleLifetime {
  Borrowed
  Retained
}

///|
#derive(Eq, Debug)
pub(all) enum BridgeError {
  AbiMismatch(expected~ : Int, actual~ : Int)
  NotBootstrapped
  Disposed(instance_id~ : Int)
  UnsupportedTarget(String)
  StringLimitExceeded(actual_units~ : Int, max_units~ : Int)
  StringTransferFailed(String)
  InvalidHandle(reason~ : String)
  ForeignInstanceHandle(expected_instance~ : Int, actual_instance~ : Int)
  StaleHandle(slot~ : Int, expected_gen~ : Int, actual_gen~ : Int)
  HandleKindMismatch(expected~ : WasmHandleKind, actual~ : WasmHandleKind)
  HandleCapacityExceeded(max_handles~ : Int)
  SlotRetired(slot~ : Int)
  InvalidCallback(String)
  StartupFailure(kind~ : String, message~ : String)
}

///|
pub fn BridgeError::format(self : BridgeError) -> String {
  match self {
    AbiMismatch(expected~, actual~) =>
      "AbiMismatch(expected=" +
      expected.to_string() +
      ", actual=" +
      actual.to_string() +
      ")"
    NotBootstrapped => "NotBootstrapped"
    Disposed(instance_id~) => "Disposed(instance=" + instance_id.to_string() + ")"
    UnsupportedTarget(msg) => "UnsupportedTarget(" + msg + ")"
    StringLimitExceeded(actual_units~, max_units~) =>
      "StringLimitExceeded(actual=" +
      actual_units.to_string() +
      ", max=" +
      max_units.to_string() +
      ")"
    StringTransferFailed(msg) => "StringTransferFailed(" + msg + ")"
    InvalidHandle(reason~) => "InvalidHandle(" + reason + ")"
    ForeignInstanceHandle(expected_instance~, actual_instance~) =>
      "ForeignInstanceHandle(expected=" +
      expected_instance.to_string() +
      ", actual=" +
      actual_instance.to_string() +
      ")"
    StaleHandle(slot~, expected_gen~, actual_gen~) =>
      "StaleHandle(slot=" +
      slot.to_string() +
      ", expected_gen=" +
      expected_gen.to_string() +
      ", actual_gen=" +
      actual_gen.to_string() +
      ")"
    HandleKindMismatch(..) => "HandleKindMismatch"
    HandleCapacityExceeded(max_handles~) =>
      "HandleCapacityExceeded(max=" + max_handles.to_string() + ")"
    SlotRetired(slot~) => "SlotRetired(slot=" + slot.to_string() + ")"
    InvalidCallback(msg) => "InvalidCallback(" + msg + ")"
    StartupFailure(kind~, message~) => "StartupFailure(" + kind + ": " + message + ")"
  }
}

///|
/// Guarded bridge wrapper delegating to the formally verified pure-Int kernel
/// `@proofs.advance_dom_slot_generation` (`obligations_v2.mars::KernelDomSlotGeneration`).
/// For `0 <= generation <= limit <= 2147483647` and `1 <= limit`, returns `(generation + 1, false)`
/// when `generation < limit` and `(generation, true)` at limit so retired slots never wrap.
pub fn v1_advance_dom_slot_generation(
  generation : Int,
  limit : Int,
) -> (Int, Bool) {
  if limit < 1 || generation < 0 || generation > limit {
    return (generation, true)
  }
  @proofs.advance_dom_slot_generation(generation, limit)
}

///|
#derive(Eq, Debug)
pub(all) struct WasmHandleToken {
  instance_id : Int
  kind : WasmHandleKind
  slot : Int
  generation : Int
  lifetime : WasmHandleLifetime
}

///|
#derive(Eq, Debug)
pub(all) struct WasmBridgeConfig {
  expected_abi_version : Int
  max_string_units : Int
  chunk_units : Int
  max_handles : Int
  generation_limit : Int
}

///|
pub fn WasmBridgeConfig::default() -> WasmBridgeConfig {
  {
    expected_abi_version: wasm_bridge_abi_version,
    max_string_units: wasm_bridge_default_max_string_units,
    chunk_units: wasm_bridge_default_chunk_units,
    max_handles: wasm_bridge_default_max_handles,
    generation_limit: wasm_bridge_default_generation_limit,
  }
}

///|
/// Injectable string marshaling adapter keeping `src/web_api_wasm_gc.mbt` free of direct
/// `String`-typed raw `extern "wasm"` imports so one `src` package links into both `app_fast`
/// (`use-js-builtin-string`) and `app_baseline` (chunked UTF-16 fallback) (`SWB2-003`).
pub(all) struct WasmStringAdapter {
  mode : WasmStringMode
  max_units : Int
  chunk_units : Int
  to_host : (String) -> Result[Int, BridgeError]
  from_host : (Int) -> Result[String, BridgeError]
}

///|
/// Validates UTF-16 code unit length against `max_units` identically for builtins and fallback.
pub fn validate_string_units_limit(
  s : String,
  max_units : Int,
) -> Result[Int, BridgeError] {
  let limit = if max_units < 0 { 0 } else { max_units }
  let len = s.length()
  if len > limit {
    Err(StringLimitExceeded(actual_units=len, max_units=limit))
  } else {
    Ok(len)
  }
}

///|
/// Extracts exact unsigned 16-bit UTF-16 code units from a MoonBit `String`,
/// preserving `\u0000`, BMP, astral surrogate pairs, lone surrogates, and reversed surrogates.
pub fn string_to_utf16_units(s : String) -> Array[Int] {
  let n = s.length()
  let out : Array[Int] = []
  for i = 0; i < n; i = i + 1 {
    out.push(s.code_unit_at(i).to_int())
  }
  out
}

///|
/// Constructs a MoonBit `String` from raw 16-bit UTF-16 code units without surrogate alteration.
pub fn string_from_utf16_units(units : Array[Int]) -> String {
  let buf = StringBuilder()
  for i = 0; i < units.length(); i = i + 1 {
    let cu = units[i] & 0xFFFF
    buf.write_char(cu.unsafe_to_char())
  }
  buf.to_string()
}

///|
/// Applies WHATWG WebIDL `USVString` scalar-value normalization (replacing lone surrogates with
/// `U+FFFD`). MUST be invoked ONLY for WebIDL entries declared `USVString`, NEVER for `DOMString`.
pub fn normalize_usv_string(s : String) -> String {
  let n = s.length()
  let buf = StringBuilder()
  let mut i = 0
  while i < n {
    let cu = s.code_unit_at(i).to_int()
    if cu >= 0xD800 && cu <= 0xDBFF {
      if i + 1 < n {
        let lo = s.code_unit_at(i + 1).to_int()
        if lo >= 0xDC00 && lo <= 0xDFFF {
          buf.write_char(cu.unsafe_to_char())
          buf.write_char(lo.unsafe_to_char())
          i += 2
          continue
        }
      }
      buf.write_char((0xFFFD).unsafe_to_char())
      i += 1
    } else if cu >= 0xDC00 && cu <= 0xDFFF {
      buf.write_char((0xFFFD).unsafe_to_char())
      i += 1
    } else {
      buf.write_char(cu.unsafe_to_char())
      i += 1
    }
  }
  buf.to_string()
}

///|
/// Builds the fast JS String Builtins `WasmStringAdapter` (`SWB2-003`).
/// Enforces identical `StringLimitExceeded` semantics before crossing the boundary.
pub fn make_js_builtin_string_adapter(
  max_units~ : Int = wasm_bridge_default_max_string_units,
  intern_js : (String) -> Int,
  take_js : (Int) -> String,
) -> WasmStringAdapter {
  let bounded_max = if max_units < 0 { 0 } else { max_units }
  {
    mode: JsBuiltinStrings,
    max_units: bounded_max,
    chunk_units: bounded_max,
    to_host: fn(s) {
      match validate_string_units_limit(s, bounded_max) {
        Err(e) => Err(e)
        Ok(_) => {
          let sid = intern_js(s)
          if sid > 0 {
            Ok(sid)
          } else if sid == -1 {
            Err(StringLimitExceeded(actual_units=s.length(), max_units=bounded_max))
          } else {
            Err(StringTransferFailed("str_intern_js failed: " + sid.to_string()))
          }
        }
      }
    },
    from_host: fn(sid) {
      if sid == 0 {
        return Ok("")
      }
      if sid < 0 {
        return Err(StringTransferFailed("invalid host string id: " + sid.to_string()))
      }
      let s = take_js(sid)
      match validate_string_units_limit(s, bounded_max) {
        Ok(_) => Ok(s)
        Err(e) => Err(e)
      }
    },
  }
}

///|
/// Builds the baseline bounded chunked UTF-16 `WasmStringAdapter` (`SWB2-003`).
/// Packs two exact 16-bit code units per `Int` across JS-owned typed transfer buffers,
/// checks bounds before every copy, isolates nested transfers by per-transfer `tx_id`,
/// and always releases transfer storage via `finish_*` / `abort_write`.
pub fn make_chunked_utf16_string_adapter(
  max_units~ : Int = wasm_bridge_default_max_string_units,
  chunk_units~ : Int = wasm_bridge_default_chunk_units,
  begin_write : (Int) -> Int,
  write_pack2 : (Int, Int, Int, Int) -> Int,
  finish_write : (Int) -> Int,
  abort_write : (Int) -> Unit,
  begin_read : (Int) -> Int,
  read_len : (Int) -> Int,
  read_pack2 : (Int, Int) -> Int,
  finish_read : (Int) -> Unit,
) -> WasmStringAdapter {
  let bounded_max = if max_units < 0 { 0 } else { max_units }
  let bounded_chunk = if chunk_units < 2 { 2 } else { chunk_units }
  {
    mode: ChunkedUtf16,
    max_units: bounded_max,
    chunk_units: bounded_chunk,
    to_host: fn(s) {
      let total = match validate_string_units_limit(s, bounded_max) {
        Ok(n) => n
        Err(e) => return Err(e)
      }
      let tx = begin_write(total)
      if tx == -1 {
        return Err(StringLimitExceeded(actual_units=total, max_units=bounded_max))
      }
      if tx <= 0 {
        return Err(StringTransferFailed("str_buf_begin_write failed: " + tx.to_string()))
      }
      let mut offset = 0
      while offset < total {
        let chunk_end = if offset + bounded_chunk < total {
          offset + bounded_chunk
        } else {
          total
        }
        let mut i = offset
        while i < chunk_end {
          let u0 = s.code_unit_at(i).to_int() & 0xFFFF
          let (count, packed) = if i + 1 < chunk_end {
            let u1 = s.code_unit_at(i + 1).to_int() & 0xFFFF
            (2, u0 | (u1 << 16))
          } else {
            (1, u0)
          }
          let rc = write_pack2(tx, i, count, packed)
          if rc < 0 {
            abort_write(tx)
            return Err(StringTransferFailed("str_buf_write_pack2 bounds/state error"))
          }
          i += count
        }
        offset = chunk_end
      }
      let sid = finish_write(tx)
      if sid > 0 {
        Ok(sid)
      } else if sid == -1 {
        Err(StringLimitExceeded(actual_units=total, max_units=bounded_max))
      } else {
        Err(StringTransferFailed("str_buf_finish_write failed: " + sid.to_string()))
      }
    },
    from_host: fn(sid) {
      if sid == 0 {
        return Ok("")
      }
      if sid < 0 {
        return Err(StringTransferFailed("invalid host string id: " + sid.to_string()))
      }
      let tx = begin_read(sid)
      if tx == -1 {
        return Err(StringLimitExceeded(actual_units=bounded_max + 1, max_units=bounded_max))
      }
      if tx <= 0 {
        return Err(StringTransferFailed("str_buf_begin_read failed: " + tx.to_string()))
      }
      let total = read_len(tx)
      if total < 0 {
        finish_read(tx)
        return Err(StringTransferFailed("str_buf_read_len failed"))
      }
      if total > bounded_max {
        finish_read(tx)
        return Err(StringLimitExceeded(actual_units=total, max_units=bounded_max))
      }
      let buf = StringBuilder()
      let mut offset = 0
      while offset < total {
        let chunk_end = if offset + bounded_chunk < total {
          offset + bounded_chunk
        } else {
          total
        }
        let mut i = offset
        while i < chunk_end {
          let packed = read_pack2(tx, i)
          let u0 = packed & 0xFFFF
          buf.write_char(u0.unsafe_to_char())
          if i + 1 < chunk_end {
            let u1 = (packed.reinterpret_as_uint() >> 16).reinterpret_as_int() & 0xFFFF
            buf.write_char(u1.unsafe_to_char())
            i += 2
          } else {
            i += 1
          }
        }
        offset = chunk_end
      }
      finish_read(tx)
      Ok(buf.to_string())
    },
  }
}

///|
/// Low-level primitive transport connecting `web_api_wasm_gc.mbt` to either live `"selune.web.v2"`
/// Wasm-GC host imports or deterministic in-memory mocks across all 3 targets.
/// Contains ZERO `String`-typed imports: all strings travel as transfer IDs (`Int`).
pub(all) struct WasmHostTransport {
  bridge_handshake : (Int, Int) -> Int
  bridge_dispose : (Int) -> Unit
  handle_release : (Int, Int) -> Unit
  handle_retain : (Int, Int) -> Int
  cancel_async : (Int, Int) -> Unit
  str_drop : (Int, Int) -> Unit
  is_browser : (Int) -> Bool
  now_ms : (Int) -> Double
  set_timeout : (Int, () -> Unit, Int) -> Int
  clear_timeout : (Int, Int) -> Unit
  request_animation_frame : (Int, (Double) -> Unit) -> Int
  cancel_animation_frame : (Int, Int) -> Unit
  queue_microtask : (Int, () -> Unit) -> Unit
  microtask_supported : (Int) -> Bool
  random_hex : (Int) -> Int
  storage_read_tagged : (Int, Int) -> Int
  storage_write_code : (Int, Int, Int) -> Int
  storage_remove_code : (Int, Int) -> Int
  storage_len : (Int) -> Int
  storage_key : (Int, Int) -> Int
  web_lock_supported : (Int) -> Bool
  web_lock_request : (Int, Int, () -> Unit, (Int, Int) -> Unit) -> Int
  dom_head : (Int) -> Int
  dom_body : (Int) -> Int
  dom_get : (Int, Int) -> Int
  dom_exists : (Int, Int) -> Bool
  dom_create : (Int, Int) -> Int
  dom_create_text : (Int, Int) -> Int
  dom_release : (Int, Int) -> Unit
  el_set_text : (Int, Int, Int) -> Bool
  el_get_text : (Int, Int) -> Int
  el_set_class : (Int, Int, Int) -> Bool
  el_set_attr : (Int, Int, Int, Int) -> Bool
  el_remove_attr : (Int, Int, Int) -> Bool
  el_get_attr : (Int, Int, Int) -> Int
  el_set_prop_str : (Int, Int, Int, Int) -> Bool
  el_get_prop_str : (Int, Int, Int) -> Int
  el_set_prop_bool : (Int, Int, Int, Bool) -> Bool
  el_get_prop_bool : (Int, Int, Int) -> Bool
  el_append_child : (Int, Int, Int) -> Bool
  el_insert_before : (Int, Int, Int, Int) -> Bool
  el_remove_child : (Int, Int, Int) -> Bool
  el_parent : (Int, Int) -> Int
  el_child_count : (Int, Int) -> Int
  el_child_at : (Int, Int, Int) -> Int
  el_node_type : (Int, Int) -> Int
  el_tag_name : (Int, Int) -> Int
  el_is_connected : (Int, Int) -> Bool
  el_matches_doc_id : (Int, Int, Int) -> Bool
  el_attr_names_json : (Int, Int) -> Int
  el_same : (Int, Int, Int) -> Bool
  el_canonical : (Int, Int) -> Int
  el_remove : (Int, Int) -> Unit
  el_click : (Int, Int) -> Unit
  el_focus : (Int, Int) -> Unit
  el_blur : (Int, Int) -> Unit
  el_set_selection : (Int, Int, Int, Int, Bool) -> Bool
  el_set_selection_dir : (Int, Int, Int, Int, Int) -> Bool
  el_get_selection_start : (Int, Int) -> Int
  el_get_selection_end : (Int, Int) -> Int
  el_get_selection_direction : (Int, Int) -> Int
  el_scroll_into_view : (Int, Int, Bool) -> Unit
  el_measure_rect_json : (Int, Int) -> Int
  el_show_modal : (Int, Int) -> Bool
  el_close_dialog : (Int, Int) -> Unit
  el_show_popover : (Int, Int) -> Bool
  el_hide_popover : (Int, Int) -> Unit
  doc_active_element : (Int) -> Int
  canvas_create : (Int, Int, Int) -> Int
  canvas_resize : (Int, Int, Int, Int) -> Bool
  el_add_event_listener : (Int, Int, Int, Bool, Bool, (Int) -> Bool) -> Int
  doc_add_event_listener : (Int, Int, Bool, Bool, (Int, Int) -> Bool) -> Int
  el_remove_event_listener : (Int, Int) -> Unit
  window_scroll_to : (Int, Int, Int) -> Unit
  history_push_state : (Int, Int) -> Bool
  history_replace_state : (Int, Int) -> Bool
  location_href : (Int) -> Int
  location_origin : (Int) -> Int
  window_on_popstate : (Int, (Int) -> Unit) -> Int
  window_on_storage : (Int, (Int, Int) -> Unit) -> Int
  window_remove_listener : (Int, Int) -> Unit
  media_query_matches : (Int, Int) -> Bool
  media_query_subscribe : (Int, Int, (Bool) -> Unit) -> Int
  media_query_unsubscribe : (Int, Int) -> Unit
  audio_unlock_supported : (Int) -> Bool
  audio_context_create : (Int) -> Int
  audio_context_state : (Int, Int) -> Int
  audio_context_current_time : (Int, Int) -> Double
  audio_context_destination : (Int, Int) -> Int
  audio_context_resume : (Int, Int, () -> Unit, (Int, Int) -> Unit) -> Int
  audio_context_create_oscillator : (Int, Int) -> Int
  audio_context_create_gain : (Int, Int) -> Int
  audio_context_create_stereo_panner : (Int, Int) -> Int
  oscillator_set_frequency : (Int, Int, Double) -> Bool
  gain_set_value : (Int, Int, Double) -> Bool
  stereo_panner_set_pan : (Int, Int, Double) -> Bool
  oscillator_connect_gain : (Int, Int, Int) -> Bool
  gain_connect_panner : (Int, Int, Int) -> Bool
  gain_connect_destination : (Int, Int, Int) -> Bool
  panner_connect_destination : (Int, Int, Int) -> Bool
  oscillator_start : (Int, Int) -> Bool
  oscillator_stop_at : (Int, Int, Double) -> Bool
  audio_context_release : (Int, Int) -> Unit
  oscillator_release : (Int, Int) -> Unit
  gain_release : (Int, Int) -> Unit
  stereo_panner_release : (Int, Int) -> Unit
  audio_destination_release : (Int, Int) -> Unit
  blob_create_url : (Int, Int, Int) -> Int
  blob_revoke_url : (Int, Int) -> Unit
  file_read_text_async : (Int, Int, (Int) -> Unit, (Int, Int) -> Unit) -> Int
}

///|
/// Default headless/no-op `WasmHostTransport` useful as a base for deterministic mocks.
pub fn WasmHostTransport::noop() -> WasmHostTransport {
  {
    bridge_handshake: fn(abi, _mode) {
      if abi == wasm_bridge_abi_version {
        1
      } else {
        -1
      }
    },
    bridge_dispose: fn(_) { () },
    handle_release: fn(_, _) { () },
    handle_retain: fn(_, href) { if href > 0 { href } else { 0 } },
    cancel_async: fn(_, _) { () },
    str_drop: fn(_, _) { () },
    is_browser: fn(_) { false },
    now_ms: fn(_) { 0.0 },
    set_timeout: fn(_, _, _) { 0 },
    clear_timeout: fn(_, _) { () },
    request_animation_frame: fn(_, _) { 0 },
    cancel_animation_frame: fn(_, _) { () },
    queue_microtask: fn(_, _) { () },
    microtask_supported: fn(_) { false },
    random_hex: fn(_) { 0 },
    storage_read_tagged: fn(_, _) { 0 },
    storage_write_code: fn(_, _, _) { 3 },
    storage_remove_code: fn(_, _) { 3 },
    storage_len: fn(_) { -1 },
    storage_key: fn(_, _) { 0 },
    web_lock_supported: fn(_) { false },
    web_lock_request: fn(_, _, _, _) { 0 },
    dom_head: fn(_) { 0 },
    dom_body: fn(_) { 0 },
    dom_get: fn(_, _) { 0 },
    dom_exists: fn(_, _) { false },
    dom_create: fn(_, _) { 0 },
    dom_create_text: fn(_, _) { 0 },
    dom_release: fn(_, _) { () },
    el_set_text: fn(_, _, _) { false },
    el_get_text: fn(_, _) { 0 },
    el_set_class: fn(_, _, _) { false },
    el_set_attr: fn(_, _, _, _) { false },
    el_remove_attr: fn(_, _, _) { false },
    el_get_attr: fn(_, _, _) { 0 },
    el_set_prop_str: fn(_, _, _, _) { false },
    el_get_prop_str: fn(_, _, _) { 0 },
    el_set_prop_bool: fn(_, _, _, _) { false },
    el_get_prop_bool: fn(_, _, _) { false },
    el_append_child: fn(_, _, _) { false },
    el_insert_before: fn(_, _, _, _) { false },
    el_remove_child: fn(_, _, _) { false },
    el_parent: fn(_, _) { 0 },
    el_child_count: fn(_, _) { 0 },
    el_child_at: fn(_, _, _) { 0 },
    el_node_type: fn(_, _) { 0 },
    el_tag_name: fn(_, _) { 0 },
    el_is_connected: fn(_, _) { false },
    el_matches_doc_id: fn(_, _, _) { false },
    el_attr_names_json: fn(_, _) { 0 },
    el_same: fn(_, _, _) { false },
    el_canonical: fn(_, _) { 0 },
    el_remove: fn(_, _) { () },
    el_click: fn(_, _) { () },
    el_focus: fn(_, _) { () },
    el_blur: fn(_, _) { () },
    el_set_selection: fn(_, _, _, _, _) { false },
    el_set_selection_dir: fn(_, _, _, _, _) { false },
    el_get_selection_start: fn(_, _) { -1 },
    el_get_selection_end: fn(_, _) { -1 },
    el_get_selection_direction: fn(_, _) { 0 },
    el_scroll_into_view: fn(_, _, _) { () },
    el_measure_rect_json: fn(_, _) { 0 },
    el_show_modal: fn(_, _) { false },
    el_close_dialog: fn(_, _) { () },
    el_show_popover: fn(_, _) { false },
    el_hide_popover: fn(_, _) { () },
    doc_active_element: fn(_) { 0 },
    canvas_create: fn(_, _, _) { 0 },
    canvas_resize: fn(_, _, _, _) { false },
    el_add_event_listener: fn(_, _, _, _, _, _) { 0 },
    doc_add_event_listener: fn(_, _, _, _, _) { 0 },
    el_remove_event_listener: fn(_, _) { () },
    window_scroll_to: fn(_, _, _) { () },
    history_push_state: fn(_, _) { false },
    history_replace_state: fn(_, _) { false },
    location_href: fn(_) { 0 },
    location_origin: fn(_) { 0 },
    window_on_popstate: fn(_, _) { 0 },
    window_on_storage: fn(_, _) { 0 },
    window_remove_listener: fn(_, _) { () },
    media_query_matches: fn(_, _) { false },
    media_query_subscribe: fn(_, _, _) { 0 },
    media_query_unsubscribe: fn(_, _) { () },
    audio_unlock_supported: fn(_) { false },
    audio_context_create: fn(_) { 0 },
    audio_context_state: fn(_, _) { 0 },
    audio_context_current_time: fn(_, _) { 0.0 },
    audio_context_destination: fn(_, _) { 0 },
    audio_context_resume: fn(_, _, _, _) { 0 },
    audio_context_create_oscillator: fn(_, _) { 0 },
    audio_context_create_gain: fn(_, _) { 0 },
    audio_context_create_stereo_panner: fn(_, _) { 0 },
    oscillator_set_frequency: fn(_, _, _) { false },
    gain_set_value: fn(_, _, _) { false },
    stereo_panner_set_pan: fn(_, _, _) { false },
    oscillator_connect_gain: fn(_, _, _) { false },
    gain_connect_panner: fn(_, _, _) { false },
    gain_connect_destination: fn(_, _, _) { false },
    panner_connect_destination: fn(_, _, _) { false },
    oscillator_start: fn(_, _) { false },
    oscillator_stop_at: fn(_, _, _) { false },
    audio_context_release: fn(_, _) { () },
    oscillator_release: fn(_, _) { () },
    gain_release: fn(_, _) { () },
    stereo_panner_release: fn(_, _) { () },
    audio_destination_release: fn(_, _) { () },
    blob_create_url: fn(_, _, _) { 0 },
    blob_revoke_url: fn(_, _) { () },
    file_read_text_async: fn(_, _, _, _) { 0 },
  }
}

///|
priv struct HandleSlotEntry {
  mut alive : Bool
  mut retired : Bool
  mut generation : Int
  mut kind : WasmHandleKind
  mut lifetime : WasmHandleLifetime
  mut host_ref : Int
  mut public_id : Int
}

///|
priv enum ListenerKind {
  DomListener
  WindowListener
  MediaListener
}

///|
priv struct ListenerEntry {
  kind : ListenerKind
  mut host_lid : Int
  mut active : Bool
}

///|
priv struct AsyncOpEntry {
  mut host_cancel_id : Int
  mut done : Bool
}

///|
priv struct QueuedDispatch {
  listener_id : Int
  run : () -> Unit
}

///|
let next_bridge_instance_id : Ref[Int] = Ref(1)

///|
let next_public_handle_seq : Ref[Int] = Ref(1)

///|
/// Per-instance Wasm-GC bridge state owning scoped handles, listeners, async cancellations,
/// FIFO reentrant dispatch queue, and deterministic disposal (`SWB2-001`..`SWB2-005`).
pub struct WasmBridgeInstance {
  priv instance_id : Int
  priv host_instance_id : Int
  priv abi_version : Int
  priv max_handles : Int
  priv generation_limit : Int
  priv string_adapter : WasmStringAdapter
  priv transport : WasmHostTransport
  priv mut disposed : Bool
  priv slots : Array[HandleSlotEntry]
  priv free_slots : Array[Int]
  priv public_handles : Map[Int, WasmHandleToken]
  priv host_ref_to_public : Map[Int, Int]
  priv mut live_handle_count : Int
  priv mut retired_slot_count : Int
  priv listeners : Map[Int, ListenerEntry]
  priv mut next_listener_id : Int
  priv mut live_listener_count : Int
  priv async_ops : Map[Int, AsyncOpEntry]
  priv mut next_async_id : Int
  priv mut live_async_count : Int
  priv mut dispatch_depth : Int
  priv pending_dispatches : Array[QueuedDispatch]
  priv mut last_error : BridgeError?
}

///|
let active_bridge_ref : Ref[WasmBridgeInstance?] = Ref(None)

///|
/// Returns the currently active bootstrapped Wasm-GC bridge instance, or `None` in headless mode.
pub fn active_wasm_gc_bridge() -> WasmBridgeInstance? {
  active_bridge_ref.val
}

///|
/// Returns `true` iff a live (non-disposed) Wasm-GC bridge is currently active.
pub fn is_wasm_gc_bridge_active() -> Bool {
  match active_bridge_ref.val {
    Some(b) => !b.disposed
    None => false
  }
}

///|
/// Creates and handshakes a standalone per-instance `WasmBridgeInstance` without activating it globally.
/// Rejects mismatched ABI versions BEFORE any DOM call (`SWB2-002`).
pub fn WasmBridgeInstance::create(
  config : WasmBridgeConfig,
  string_adapter : WasmStringAdapter,
  transport : WasmHostTransport,
) -> Result[WasmBridgeInstance, BridgeError] {
  if config.expected_abi_version != wasm_bridge_abi_version {
    return Err(
      AbiMismatch(
        expected=wasm_bridge_abi_version,
        actual=config.expected_abi_version,
      ),
    )
  }
  let host_inst = (transport.bridge_handshake)(
    config.expected_abi_version,
    string_adapter.mode.code(),
  )
  if host_inst <= 0 {
    return Err(
      AbiMismatch(
        expected=config.expected_abi_version,
        actual=if host_inst == 0 { 0 } else { -host_inst },
      ),
    )
  }
  let inst_id = next_bridge_instance_id.val
  next_bridge_instance_id.val += 1
  let max_h = if config.max_handles < 1 { 1 } else { config.max_handles }
  let gen_lim = if config.generation_limit < 1 {
    1
  } else {
    config.generation_limit
  }
  // Slot 0 is permanently reserved sentinel for absent lookup (`None`).
  let sentinel : HandleSlotEntry = {
    alive: false,
    retired: true,
    generation: 0,
    kind: DomElKind,
    lifetime: Borrowed,
    host_ref: 0,
    public_id: 0,
  }
  Ok({
    instance_id: inst_id,
    host_instance_id: host_inst,
    abi_version: config.expected_abi_version,
    max_handles: max_h,
    generation_limit: gen_lim,
    string_adapter,
    transport,
    disposed: false,
    slots: [sentinel],
    free_slots: [],
    public_handles: Map([]),
    host_ref_to_public: Map([]),
    live_handle_count: 0,
    retired_slot_count: 0,
    listeners: Map([]),
    next_listener_id: 1,
    live_listener_count: 0,
    async_ops: Map([]),
    next_async_id: 1,
    live_async_count: 0,
    dispatch_depth: 0,
    pending_dispatches: [],
    last_error: None,
  })
}

///|
/// Explicitly bootstraps and activates the Wasm-GC bridge (`SWB2-001`, `SWB2-002`).
/// Prior to this call, `web_api_wasm_gc.mbt` stays strictly in headless mode.
pub fn bootstrap_wasm_gc_bridge(
  config : WasmBridgeConfig,
  string_adapter : WasmStringAdapter,
  transport : WasmHostTransport,
) -> Result[WasmBridgeInstance, BridgeError] {
  match WasmBridgeInstance::create(config, string_adapter, transport) {
    Ok(inst) => {
      match active_bridge_ref.val {
        Some(prev) => if !prev.disposed { prev.dispose() }
        None => ()
      }
      active_bridge_ref.val = Some(inst)
      Ok(inst)
    }
    Err(e) => Err(e)
  }
}

///|
/// Deactivates and disposes the active Wasm-GC bridge, returning to headless mode (`SWB2-001`, `SWB2-004`).
pub fn teardown_wasm_gc_bridge() -> Unit {
  match active_bridge_ref.val {
    Some(b) => {
      b.dispose()
      active_bridge_ref.val = None
    }
    None => ()
  }
}

///|
/// Returns the live `"selune.web.v2"` Wasm-GC host transport on `wasm-gc`, or `UnsupportedTarget`
/// on `native`/`js`/`wasm`. Identical public signature across all targets (`SWB2-001`).
#cfg(target="wasm-gc")
pub fn live_wasm_gc_host_transport() -> Result[WasmHostTransport, BridgeError] {
  Ok(wasm_gc_build_live_transport())
}

///|
#cfg(not(target="wasm-gc"))
pub fn live_wasm_gc_host_transport() -> Result[WasmHostTransport, BridgeError] {
  Err(UnsupportedTarget("live_wasm_gc_host_transport requires wasm-gc target"))
}

///|
/// Convenience explicit browser entry point combining `live_wasm_gc_host_transport()`
/// and `bootstrap_wasm_gc_bridge(...)`.
pub fn bootstrap_live_wasm_gc_bridge(
  config : WasmBridgeConfig,
  string_adapter : WasmStringAdapter,
) -> Result[WasmBridgeInstance, BridgeError] {
  match live_wasm_gc_host_transport() {
    Ok(transport) => bootstrap_wasm_gc_bridge(config, string_adapter, transport)
    Err(e) => Err(e)
  }
}

///|
pub fn WasmBridgeInstance::instance_id(self : WasmBridgeInstance) -> Int {
  self.instance_id
}

///|
pub fn WasmBridgeInstance::host_instance_id(self : WasmBridgeInstance) -> Int {
  self.host_instance_id
}

///|
pub fn WasmBridgeInstance::abi_version(self : WasmBridgeInstance) -> Int {
  self.abi_version
}

///|
pub fn WasmBridgeInstance::string_mode(self : WasmBridgeInstance) -> WasmStringMode {
  self.string_adapter.mode
}

///|
pub fn WasmBridgeInstance::is_disposed(self : WasmBridgeInstance) -> Bool {
  self.disposed
}

///|
pub fn WasmBridgeInstance::live_handle_count(self : WasmBridgeInstance) -> Int {
  self.live_handle_count
}

///|
pub fn WasmBridgeInstance::retired_slot_count(self : WasmBridgeInstance) -> Int {
  self.retired_slot_count
}

///|
pub fn WasmBridgeInstance::live_listener_count(self : WasmBridgeInstance) -> Int {
  self.live_listener_count
}

///|
pub fn WasmBridgeInstance::live_async_count(self : WasmBridgeInstance) -> Int {
  self.live_async_count
}

///|
pub fn WasmBridgeInstance::last_error(self : WasmBridgeInstance) -> BridgeError? {
  self.last_error
}

///|
pub fn WasmBridgeInstance::clear_last_error(self : WasmBridgeInstance) -> Unit {
  self.last_error = None
}

///|
pub fn WasmBridgeInstance::transport(self : WasmBridgeInstance) -> WasmHostTransport {
  self.transport
}

///|
pub fn WasmBridgeInstance::record_error(
  self : WasmBridgeInstance,
  err : BridgeError,
) -> Unit {
  self.last_error = Some(err)
}

///|
/// Encodes a MoonBit `String` to a host transfer string ID via the configured `WasmStringAdapter`.
pub fn WasmBridgeInstance::encode_string(
  self : WasmBridgeInstance,
  s : String,
) -> Result[Int, BridgeError] {
  if self.disposed {
    let err = Disposed(instance_id=self.instance_id)
    self.last_error = Some(err)
    return Err(err)
  }
  match (self.string_adapter.to_host)(s) {
    Ok(sid) => Ok(sid)
    Err(e) => {
      self.last_error = Some(e)
      Err(e)
    }
  }
}

///|
/// Decodes a host transfer string ID into a MoonBit `String` via the configured `WasmStringAdapter`.
pub fn WasmBridgeInstance::decode_string(
  self : WasmBridgeInstance,
  sid : Int,
) -> Result[String, BridgeError] {
  if self.disposed {
    let err = Disposed(instance_id=self.instance_id)
    self.last_error = Some(err)
    return Err(err)
  }
  match (self.string_adapter.from_host)(sid) {
    Ok(s) => Ok(s)
    Err(e) => {
      self.last_error = Some(e)
      Err(e)
    }
  }
}

///|
/// Releases an unconsumed host transfer string ID cleanly.
pub fn WasmBridgeInstance::drop_string(
  self : WasmBridgeInstance,
  sid : Int,
) -> Unit {
  if sid > 0 && !self.disposed {
    (self.transport.str_drop)(self.host_instance_id, sid)
  }
}

///|
/// Allocates a per-instance tracked handle slot (slot 0 reserved for absent lookup `None`),
/// reusing non-retired free slots with strictly monotonic generation (`SWB2-004`).
pub fn WasmBridgeInstance::alloc_handle(
  self : WasmBridgeInstance,
  kind : WasmHandleKind,
  lifetime : WasmHandleLifetime,
  host_ref : Int,
) -> Result[WasmHandleToken, BridgeError] {
  if self.disposed {
    let err = Disposed(instance_id=self.instance_id)
    self.last_error = Some(err)
    return Err(err)
  }
  if host_ref <= 0 {
    let err = BridgeError::InvalidHandle(reason="slot 0 reserved for absent lookup")
    self.last_error = Some(err)
    return Err(err)
  }
  let mut chosen_slot = 0
  while !self.free_slots.is_empty() {
    match self.free_slots.pop() {
      Some(s) =>
        if s > 0 && s < self.slots.length() && !self.slots[s].retired && !self.slots[s].alive {
          chosen_slot = s
          break
        }
      None => break
    }
  }
  let public_id = next_public_handle_seq.val
  next_public_handle_seq.val += 1
  if chosen_slot > 0 {
    let entry = self.slots[chosen_slot]
    entry.alive = true
    entry.kind = kind
    entry.lifetime = lifetime
    entry.host_ref = host_ref
    entry.public_id = public_id
    let tok : WasmHandleToken = {
      instance_id: self.instance_id,
      kind,
      slot: chosen_slot,
      generation: entry.generation,
      lifetime,
    }
    self.public_handles[public_id] = tok
    if !self.host_ref_to_public.contains(host_ref) {
      self.host_ref_to_public[host_ref] = public_id
    }
    self.live_handle_count += 1
    Ok(tok)
  } else {
    let next_slot = self.slots.length()
    if next_slot > self.max_handles {
      let err = HandleCapacityExceeded(max_handles=self.max_handles)
      self.last_error = Some(err)
      return Err(err)
    }
    let entry : HandleSlotEntry = {
      alive: true,
      retired: false,
      generation: 1,
      kind,
      lifetime,
      host_ref,
      public_id,
    }
    self.slots.push(entry)
    let tok : WasmHandleToken = {
      instance_id: self.instance_id,
      kind,
      slot: next_slot,
      generation: 1,
      lifetime,
    }
    self.public_handles[public_id] = tok
    if !self.host_ref_to_public.contains(host_ref) {
      self.host_ref_to_public[host_ref] = public_id
    }
    self.live_handle_count += 1
    Ok(tok)
  }
}

///|
/// Validates instance ownership, slot bounds, liveness, generation, and kind (`SWB2-004`).
/// Returns the underlying host reference ID on success.
pub fn WasmBridgeInstance::resolve_handle(
  self : WasmBridgeInstance,
  token : WasmHandleToken,
  expected_kind : WasmHandleKind,
) -> Result[Int, BridgeError] {
  if self.disposed {
    let err = Disposed(instance_id=self.instance_id)
    self.last_error = Some(err)
    return Err(err)
  }
  if token.instance_id != self.instance_id {
    let err = ForeignInstanceHandle(
      expected_instance=self.instance_id,
      actual_instance=token.instance_id,
    )
    self.last_error = Some(err)
    return Err(err)
  }
  if token.slot <= 0 || token.slot >= self.slots.length() {
    let err = BridgeError::InvalidHandle(reason="slot out of range: " + token.slot.to_string())
    self.last_error = Some(err)
    return Err(err)
  }
  let entry = self.slots[token.slot]
  if !entry.alive || entry.generation != token.generation {
    let err = StaleHandle(
      slot=token.slot,
      expected_gen=entry.generation,
      actual_gen=token.generation,
    )
    self.last_error = Some(err)
    return Err(err)
  }
  if entry.kind != expected_kind {
    let err = HandleKindMismatch(expected=expected_kind, actual=entry.kind)
    self.last_error = Some(err)
    return Err(err)
  }
  Ok(entry.host_ref)
}

///|
/// Promotes a `Borrowed` handle to `Retained` lifetime after ownership and generation checks,
/// transferring ownership of (or allocating an independent) host slot via `transport.handle_retain`
/// so callback-return cleanup cannot release or alias the retained element (`SWB2-004`).
pub fn WasmBridgeInstance::retain_handle(
  self : WasmBridgeInstance,
  token : WasmHandleToken,
) -> Result[WasmHandleToken, BridgeError] {
  match self.resolve_handle(token, token.kind) {
    Err(e) => Err(e)
    Ok(host_ref) => {
      let entry = self.slots[token.slot]
      let promoted : WasmHandleToken = {
        instance_id: token.instance_id,
        kind: token.kind,
        slot: token.slot,
        generation: token.generation,
        lifetime: Retained,
      }
      if entry.lifetime == Retained {
        self.public_handles[entry.public_id] = promoted
        return Ok(promoted)
      }
      let retained_ref = (self.transport.handle_retain)(
        self.host_instance_id,
        host_ref,
      )
      if retained_ref <= 0 {
        let err = BridgeError::InvalidHandle(
          reason="host refused retain for slot: " + host_ref.to_string(),
        )
        self.last_error = Some(err)
        return Err(err)
      }
      if retained_ref != host_ref {
        match self.host_ref_to_public.get(host_ref) {
          Some(mapped) =>
            if mapped == entry.public_id {
              self.host_ref_to_public.remove(host_ref)
            }
          None => ()
        }
        entry.host_ref = retained_ref
        if !self.host_ref_to_public.contains(retained_ref) {
          self.host_ref_to_public[retained_ref] = entry.public_id
        }
      }
      entry.lifetime = Retained
      self.public_handles[entry.public_id] = promoted
      Ok(promoted)
    }
  }
}

///|
/// Retains a borrowed v1 public handle ID (e.g. from `doc_add_event_listener`),
/// transferring host slot ownership so callback return cannot free or alias it (`SWB2-004`).
pub fn WasmBridgeInstance::retain_public_handle(
  self : WasmBridgeInstance,
  public_id : Int,
  expected_kind : WasmHandleKind,
) -> Result[WasmHandleToken, BridgeError] {
  if self.disposed {
    let err = Disposed(instance_id=self.instance_id)
    self.last_error = Some(err)
    return Err(err)
  }
  if public_id <= 0 {
    let err = BridgeError::InvalidHandle(reason="invalid public handle id: " + public_id.to_string())
    self.last_error = Some(err)
    return Err(err)
  }
  match self.public_handles.get(public_id) {
    Some(tok) =>
      if tok.kind == expected_kind {
        self.retain_handle(tok)
      } else {
        let err = HandleKindMismatch(expected=expected_kind, actual=tok.kind)
        self.last_error = Some(err)
        Err(err)
      }
    None => {
      let err = BridgeError::InvalidHandle(
        reason="unknown or stale public handle: " + public_id.to_string(),
      )
      self.last_error = Some(err)
      Err(err)
    }
  }
}

///|
/// Returns the current slot lifetime (`Borrowed` or `Retained`) for a live handle token.
pub fn WasmBridgeInstance::handle_lifetime(
  self : WasmBridgeInstance,
  token : WasmHandleToken,
) -> Result[WasmHandleLifetime, BridgeError] {
  match self.resolve_handle(token, token.kind) {
    Ok(_) => Ok(self.slots[token.slot].lifetime)
    Err(e) => Err(e)
  }
}

///|
/// Returns whether `slot` has reached `generation_limit` and been permanently retired.
pub fn WasmBridgeInstance::is_slot_retired(
  self : WasmBridgeInstance,
  slot : Int,
) -> Bool {
  if slot <= 0 || slot >= self.slots.length() {
    false
  } else {
    self.slots[slot].retired
  }
}

///|
/// Releases a handle owned by this instance (`SWB2-004`).
/// - Foreign-instance handles fail with `Err(ForeignInstanceHandle)` without touching any slot.
/// - Double release (or releasing a stale handle of this instance after reuse) is an idempotent
///   no-op returning `Ok(false)` without affecting any live replacement in that slot.
/// - First live release invokes `transport.handle_release`, advances generation via
///   `v1_advance_dom_slot_generation`, retires exhausted slots permanently, and returns `Ok(true)`.
pub fn WasmBridgeInstance::release_handle(
  self : WasmBridgeInstance,
  token : WasmHandleToken,
) -> Result[Bool, BridgeError] {
  if token.instance_id != self.instance_id {
    let err = ForeignInstanceHandle(
      expected_instance=self.instance_id,
      actual_instance=token.instance_id,
    )
    self.last_error = Some(err)
    return Err(err)
  }
  if self.disposed {
    return Ok(false)
  }
  if token.slot <= 0 || token.slot >= self.slots.length() {
    let err = BridgeError::InvalidHandle(reason="slot out of range: " + token.slot.to_string())
    self.last_error = Some(err)
    return Err(err)
  }
  let entry = self.slots[token.slot]
  if !entry.alive || entry.generation != token.generation {
    // Idempotent double release / stale release: never disturbs any live replacement.
    return Ok(false)
  }
  if entry.kind != token.kind {
    let err = HandleKindMismatch(expected=entry.kind, actual=token.kind)
    self.last_error = Some(err)
    return Err(err)
  }
  let host_ref = entry.host_ref
  let pub_id = entry.public_id
  let (next_gen, retired) = if self.generation_limit < 1 ||
    entry.generation < 0 ||
    entry.generation > self.generation_limit {
    (entry.generation, true)
  } else {
    @proofs.advance_dom_slot_generation(
      entry.generation,
      self.generation_limit,
    )
  }
  entry.alive = false
  entry.generation = next_gen
  entry.retired = retired
  entry.host_ref = 0
  entry.public_id = 0
  self.public_handles.remove(pub_id)
  match self.host_ref_to_public.get(host_ref) {
    Some(mapped) => if mapped == pub_id { self.host_ref_to_public.remove(host_ref) }
    None => ()
  }
  self.live_handle_count -= 1
  if retired {
    self.retired_slot_count += 1
  } else {
    self.free_slots.push(token.slot)
  }
  if host_ref > 0 {
    (self.transport.handle_release)(self.host_instance_id, host_ref)
  }
  Ok(true)
}

///|
/// Allocates a v1 public integer handle (`DomEl.handle`, `AudioContext.handle`, etc.)
/// backed by a tracked per-instance `WasmHandleToken` slot (`0` on absent/error).
pub fn WasmBridgeInstance::alloc_public_handle(
  self : WasmBridgeInstance,
  kind : WasmHandleKind,
  lifetime : WasmHandleLifetime,
  host_ref : Int,
) -> Int {
  if host_ref <= 0 {
    return 0
  }
  match self.alloc_handle(kind, lifetime, host_ref) {
    Ok(tok) => self.slots[tok.slot].public_id
    Err(_) => 0
  }
}

///|
/// Resolves a v1 public integer handle to its underlying host ref, verifying instance,
/// liveness, generation, and kind (`0` on stale/foreign/wrong-kind).
pub fn WasmBridgeInstance::resolve_public_handle(
  self : WasmBridgeInstance,
  public_id : Int,
  expected_kind : WasmHandleKind,
) -> Int {
  if self.disposed || public_id <= 0 {
    return 0
  }
  match self.public_handles.get(public_id) {
    Some(tok) =>
      match self.resolve_handle(tok, expected_kind) {
        Ok(href) => href
        Err(_) => 0
      }
    None => {
      self.last_error = Some(
        BridgeError::InvalidHandle(reason="unknown or stale public handle: " + public_id.to_string()),
      )
      0
    }
  }
}

///|
/// Maps a canonical host ref returned by `el_canonical` back to its existing public handle ID,
/// allocating a new tracked slot only if needed.
pub fn WasmBridgeInstance::public_handle_for_canonical(
  self : WasmBridgeInstance,
  host_ref : Int,
) -> Int {
  if self.disposed || host_ref <= 0 {
    return 0
  }
  match self.host_ref_to_public.get(host_ref) {
    Some(pid) =>
      if self.resolve_public_handle(pid, DomElKind) == host_ref {
        pid
      } else {
        self.alloc_public_handle(DomElKind, Retained, host_ref)
      }
    None => self.alloc_public_handle(DomElKind, Retained, host_ref)
  }
}

///|
/// Releases a v1 public integer handle idempotently (`dom_release`, `audio_*_release`).
pub fn WasmBridgeInstance::release_public_handle(
  self : WasmBridgeInstance,
  public_id : Int,
  expected_kind : WasmHandleKind,
) -> Unit {
  if self.disposed || public_id <= 0 {
    return
  }
  match self.public_handles.get(public_id) {
    Some(tok) =>
      if tok.kind == expected_kind {
        ignore(self.release_handle(tok))
      } else {
        self.last_error = Some(
          HandleKindMismatch(expected=expected_kind, actual=tok.kind),
        )
      }
    None => ()
  }
}

///|
/// Returns the underlying `WasmHandleToken` for a live v1 public handle ID (for inspection/tests).
pub fn WasmBridgeInstance::token_for_public_handle(
  self : WasmBridgeInstance,
  public_id : Int,
) -> WasmHandleToken? {
  self.public_handles.get(public_id)
}

///|
/// Registers a tracked DOM/window/media listener entry and returns its bridge listener ID.
pub fn WasmBridgeInstance::register_listener(
  self : WasmBridgeInstance,
  kind_code : Int,
) -> Int {
  if self.disposed {
    return 0
  }
  let id = self.next_listener_id
  self.next_listener_id += 1
  let kind = if kind_code == 1 {
    WindowListener
  } else if kind_code == 2 {
    MediaListener
  } else {
    DomListener
  }
  self.listeners[id] = { kind, host_lid: 0, active: true }
  self.live_listener_count += 1
  id
}

///|
/// Binds the host-side listener ID to a registered bridge listener entry.
/// If registration failed (`host_lid <= 0`), cleans up the bridge entry immediately.
pub fn WasmBridgeInstance::bind_listener_host_id(
  self : WasmBridgeInstance,
  bridge_lid : Int,
  host_lid : Int,
) -> Int {
  match self.listeners.get(bridge_lid) {
    Some(entry) =>
      if host_lid <= 0 || self.disposed || !entry.active {
        if entry.active {
          entry.active = false
          self.live_listener_count -= 1
        }
        self.listeners.remove(bridge_lid)
        if host_lid > 0 && !self.disposed {
          match entry.kind {
            DomListener =>
              (self.transport.el_remove_event_listener)(
                self.host_instance_id,
                host_lid,
              )
            WindowListener =>
              (self.transport.window_remove_listener)(
                self.host_instance_id,
                host_lid,
              )
            MediaListener =>
              (self.transport.media_query_unsubscribe)(
                self.host_instance_id,
                host_lid,
              )
          }
        }
        0
      } else {
        entry.host_lid = host_lid
        bridge_lid
      }
    None => 0
  }
}

///|
/// Checks whether a registered listener is still active (not aborted and bridge not disposed).
pub fn WasmBridgeInstance::is_listener_active(
  self : WasmBridgeInstance,
  bridge_lid : Int,
) -> Bool {
  if self.disposed || bridge_lid <= 0 {
    return false
  }
  match self.listeners.get(bridge_lid) {
    Some(e) => e.active
    None => false
  }
}

///|
/// Removes a listener at most once and suppresses any late or queued callbacks (`SWB2-005`).
pub fn WasmBridgeInstance::remove_listener(
  self : WasmBridgeInstance,
  bridge_lid : Int,
) -> Unit {
  if bridge_lid <= 0 {
    return
  }
  match self.listeners.get(bridge_lid) {
    Some(entry) =>
      if entry.active {
        entry.active = false
        self.live_listener_count -= 1
        let hlid = entry.host_lid
        entry.host_lid = 0
        self.listeners.remove(bridge_lid)
        if hlid > 0 && !self.disposed {
          match entry.kind {
            DomListener =>
              (self.transport.el_remove_event_listener)(
                self.host_instance_id,
                hlid,
              )
            WindowListener =>
              (self.transport.window_remove_listener)(
                self.host_instance_id,
                hlid,
              )
            MediaListener =>
              (self.transport.media_query_unsubscribe)(
                self.host_instance_id,
                hlid,
              )
          }
        }
      }
    None => ()
  }
}

///|
/// Registers a cancelable async operation with one-shot terminal-state guarding (`SWB2-005`).
pub fn WasmBridgeInstance::register_async_op(self : WasmBridgeInstance) -> Int {
  if self.disposed {
    return 0
  }
  let id = self.next_async_id
  self.next_async_id += 1
  self.async_ops[id] = { host_cancel_id: 0, done: false }
  self.live_async_count += 1
  id
}

///|
pub fn WasmBridgeInstance::bind_async_host_id(
  self : WasmBridgeInstance,
  op_id : Int,
  host_cancel_id : Int,
) -> Unit {
  match self.async_ops.get(op_id) {
    Some(entry) =>
      if entry.done || self.disposed {
        if host_cancel_id > 0 && !self.disposed {
          (self.transport.cancel_async)(self.host_instance_id, host_cancel_id)
        }
      } else {
        entry.host_cancel_id = host_cancel_id
      }
    None =>
      if host_cancel_id > 0 && !self.disposed {
        (self.transport.cancel_async)(self.host_instance_id, host_cancel_id)
      }
  }
}

///|
/// Atomically claims terminal completion for `op_id`; returns `true` only once and never after
/// abort or bridge disposal (`SWB2-005`).
pub fn WasmBridgeInstance::complete_async_op(
  self : WasmBridgeInstance,
  op_id : Int,
) -> Bool {
  if self.disposed || op_id <= 0 {
    return false
  }
  match self.async_ops.get(op_id) {
    Some(entry) =>
      if entry.done {
        false
      } else {
        entry.done = true
        entry.host_cancel_id = 0
        self.live_async_count -= 1
        self.async_ops.remove(op_id)
        true
      }
    None => false
  }
}

///|
/// Cancels a pending async op at most once and suppresses any subsequent completion (`SWB2-005`).
pub fn WasmBridgeInstance::cancel_async_op(
  self : WasmBridgeInstance,
  op_id : Int,
) -> Unit {
  if op_id <= 0 {
    return
  }
  match self.async_ops.get(op_id) {
    Some(entry) =>
      if !entry.done {
        entry.done = true
        self.live_async_count -= 1
        let cid = entry.host_cancel_id
        entry.host_cancel_id = 0
        self.async_ops.remove(op_id)
        if cid > 0 && !self.disposed {
          (self.transport.cancel_async)(self.host_instance_id, cid)
        }
      }
    None => ()
  }
}

///|
/// Runs a callback delivery through the v1 FIFO reentrancy queue (`SWB2-005`).
/// If another delivery is currently executing (`dispatch_depth > 0`), enqueues the work FIFO
/// and suppresses it automatically if `listener_id` is aborted or the bridge is disposed
/// before the queue drains.
pub fn WasmBridgeInstance::dispatch_fifo(
  self : WasmBridgeInstance,
  listener_id : Int,
  run : () -> Unit,
) -> Unit {
  if self.disposed || (listener_id > 0 && !self.is_listener_active(listener_id)) {
    return
  }
  if self.dispatch_depth > 0 {
    self.pending_dispatches.push({ listener_id, run })
    return
  }
  self.dispatch_depth = 1
  run()
  let mut idx = 0
  while idx < self.pending_dispatches.length() {
    let item = self.pending_dispatches[idx]
    idx += 1
    if !self.disposed &&
      (item.listener_id <= 0 || self.is_listener_active(item.listener_id)) {
      (item.run)()
    }
  }
  self.pending_dispatches.clear()
  self.dispatch_depth = 0
}

///|
/// Subscribes to a DOM event on a tracked `WasmHandleToken` with an `AbortHandle`,
/// synchronous `NormalizedEvent` decoding, `decide_event_dispatch` `preventDefault` semantics,
/// FIFO reentrant delivery, and at-most-once listener removal (`SWB2-005`).
pub fn WasmBridgeInstance::subscribe_dom_event(
  self : WasmBridgeInstance,
  target : WasmHandleToken,
  event_type : String,
  capture : Bool,
  options : EventOptions,
  on_event : (NormalizedEvent) -> Bool,
) -> Result[AbortHandle, BridgeError] {
  match validate_event_options(options) {
    Err(msg) => {
      let err = InvalidCallback(msg)
      self.last_error = Some(err)
      return Err(err)
    }
    Ok(_) => ()
  }
  let host_ref = match self.resolve_handle(target, DomElKind) {
    Ok(r) => r
    Err(e) => return Err(e)
  }
  let ev_sid = match self.encode_string(event_type) {
    Ok(s) => s
    Err(e) => return Err(e)
  }
  let bridge_lid = self.register_listener(0)
  if bridge_lid <= 0 {
    self.drop_string(ev_sid)
    return Err(Disposed(instance_id=self.instance_id))
  }
  let host_lid = (self.transport.el_add_event_listener)(
    self.host_instance_id,
    host_ref,
    ev_sid,
    capture,
    options.passive,
    fn(payload_sid) {
      if self.disposed || !self.is_listener_active(bridge_lid) {
        self.drop_string(payload_sid)
        return false
      }
      let raw = match self.decode_string(payload_sid) {
        Ok(s) => s
        Err(_) => return false
      }
      let ev = decode_normalized_event(event_type, raw)
      if self.dispatch_depth > 0 {
        if options.prevent_default {
          // Always evaluate `on_event` synchronously when `prevent_default` is requested
          // so a reentrant callback returning `true` suppresses the default action at any
          // reentrancy depth (`SWB2-005`). Deferring to the FIFO queue would return `false`
          // immediately — too late to suppress default action. Any nested
          // `prevent_default=false` or `subscribe_dom_handler` deliveries remain queued
          // FIFO behind the outer dispatch.
          self.dispatch_depth += 1
          let handled = on_event(ev)
          self.dispatch_depth -= 1
          decide_event_dispatch(handled, options).prevent_default
        } else {
          self.dispatch_fifo(bridge_lid, fn() { ignore(on_event(ev)) })
          false
        }
      } else {
        let mut handled = false
        self.dispatch_fifo(bridge_lid, fn() { handled = on_event(ev) })
        let decision = decide_event_dispatch(handled, options)
        decision.prevent_default
      }
    },
  )
  let bound = self.bind_listener_host_id(bridge_lid, host_lid)
  if bound <= 0 {
    return Err(InvalidCallback("host refused DOM event listener registration"))
  }
  Ok(AbortHandle::new(fn() { self.remove_listener(bridge_lid) }))
}

///|
/// Subscribes a v1 `EventHandler[Msg]` on a tracked `WasmHandleToken` with an `AbortHandle`
/// (`SWB2-005`). Computes the pure v1 handling decision (`handler.decode` + `decide_event_dispatch`)
/// synchronously on every event — including reentrant events — so `preventDefault` is applied if
/// and only if the handler produces a message and `options` permit it, while delivering the
/// resulting message strictly through the FIFO reentrancy queue.
pub fn[Msg] WasmBridgeInstance::subscribe_dom_handler(
  self : WasmBridgeInstance,
  target : WasmHandleToken,
  capture : Bool,
  handler : EventHandler[Msg],
  on_msg : (Msg) -> Unit,
) -> Result[AbortHandle, BridgeError] {
  match validate_event_options(handler.options) {
    Err(msg) => {
      let err = InvalidCallback(msg)
      self.last_error = Some(err)
      return Err(err)
    }
    Ok(_) => ()
  }
  let host_ref = match self.resolve_handle(target, DomElKind) {
    Ok(r) => r
    Err(e) => return Err(e)
  }
  let ev_sid = match self.encode_string(handler.event_name) {
    Ok(s) => s
    Err(e) => return Err(e)
  }
  let bridge_lid = self.register_listener(0)
  if bridge_lid <= 0 {
    self.drop_string(ev_sid)
    return Err(Disposed(instance_id=self.instance_id))
  }
  let host_lid = (self.transport.el_add_event_listener)(
    self.host_instance_id,
    host_ref,
    ev_sid,
    capture,
    handler.options.passive,
    fn(payload_sid) {
      if self.disposed || !self.is_listener_active(bridge_lid) {
        self.drop_string(payload_sid)
        return false
      }
      let raw = match self.decode_string(payload_sid) {
        Ok(s) => s
        Err(_) => return false
      }
      let ev = decode_normalized_event(handler.event_name, raw)
      let msg_opt = (handler.decode)(ev)
      let decision = decide_event_dispatch(
        match msg_opt {
          Some(_) => true
          None => false
        },
        handler.options,
      )
      match msg_opt {
        Some(msg) => self.dispatch_fifo(bridge_lid, fn() { on_msg(msg) })
        None => ()
      }
      decision.prevent_default
    },
  )
  let bound = self.bind_listener_host_id(bridge_lid, host_lid)
  if bound <= 0 {
    return Err(InvalidCallback("host refused DOM event listener registration"))
  }
  Ok(AbortHandle::new(fn() { self.remove_listener(bridge_lid) }))
}

///|
/// Deterministically disposes the Wasm-GC bridge instance (`SWB2-004`, `SWB2-005`):
/// - Cancels all pending async ops and removes all listeners (at most once each).
/// - Clears all queued reentrant dispatches.
/// - Releases all live handles, advances slot generations (retiring slots at limit),
///   clears strong host references, and invokes `transport.bridge_dispose`.
/// - Drives `live_handle_count`, `live_listener_count`, and `live_async_count` to `0`
///   with zero reliance on `FinalizationRegistry`.
pub fn WasmBridgeInstance::dispose(self : WasmBridgeInstance) -> Unit {
  if self.disposed {
    return
  }
  // 1. Remove all active listeners before marking disposed so host receives exact removals.
  let listener_ids : Array[Int] = []
  self.listeners.each(fn(id, _e) { listener_ids.push(id) })
  for i = 0; i < listener_ids.length(); i = i + 1 {
    self.remove_listener(listener_ids[i])
  }
  self.listeners.clear()
  self.live_listener_count = 0

  // 2. Cancel all pending async operations.
  let async_ids : Array[Int] = []
  self.async_ops.each(fn(id, _e) { async_ids.push(id) })
  for i = 0; i < async_ids.length(); i = i + 1 {
    self.cancel_async_op(async_ids[i])
  }
  self.async_ops.clear()
  self.live_async_count = 0

  // 3. Drop any queued reentrant dispatches.
  self.pending_dispatches.clear()

  // 4. Release all live handles deterministically and clear host references.
  for s = 1; s < self.slots.length(); s = s + 1 {
    let entry = self.slots[s]
    if entry.alive {
      let href = entry.host_ref
      let (next_gen, retired) = if self.generation_limit < 1 ||
        entry.generation < 0 ||
        entry.generation > self.generation_limit {
        (entry.generation, true)
      } else {
        @proofs.advance_dom_slot_generation(
          entry.generation,
          self.generation_limit,
        )
      }
      entry.alive = false
      entry.generation = next_gen
      entry.retired = retired
      entry.host_ref = 0
      entry.public_id = 0
      if retired {
        self.retired_slot_count += 1
      }
      if href > 0 {
        (self.transport.handle_release)(self.host_instance_id, href)
      }
    }
  }
  self.public_handles.clear()
  self.host_ref_to_public.clear()
  self.free_slots.clear()
  self.live_handle_count = 0

  // 5. Notify host to clear its entire per-instance arena and mark disposed.
  (self.transport.bridge_dispose)(self.host_instance_id)
  self.disposed = true
  match active_bridge_ref.val {
    Some(cur) => if cur.instance_id == self.instance_id { active_bridge_ref.val = None }
    None => ()
  }
}
