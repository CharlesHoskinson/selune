///|
/// Baseline Wasm-GC application artifact linked WITHOUT `use-js-builtin-string` (zero
/// `wasm:js-string.*` imports, zero `_.` string constants), transferring strings via the
/// bounded chunked UTF-16 code-unit adapter (`SWB2-003`).

///|
extern "wasm" fn base_buf_begin_write(inst : Int, total : Int) -> Int = "selune.web.v2" "str_buf_begin_write"

///|
extern "wasm" fn base_buf_write_pack2(
  inst : Int,
  tx : Int,
  off : Int,
  count : Int,
  packed : Int,
) -> Int = "selune.web.v2" "str_buf_write_pack2"

///|
extern "wasm" fn base_buf_finish_write(inst : Int, tx : Int) -> Int = "selune.web.v2" "str_buf_finish_write"

///|
extern "wasm" fn base_buf_abort_write(inst : Int, tx : Int) -> Unit = "selune.web.v2" "str_buf_abort_write"

///|
extern "wasm" fn base_buf_begin_read(inst : Int, sid : Int) -> Int = "selune.web.v2" "str_buf_begin_read"

///|
extern "wasm" fn base_buf_read_len(inst : Int, tx : Int) -> Int = "selune.web.v2" "str_buf_read_len"

///|
extern "wasm" fn base_buf_read_pack2(inst : Int, tx : Int, off : Int) -> Int = "selune.web.v2" "str_buf_read_pack2"

///|
extern "wasm" fn base_buf_finish_read(inst : Int, tx : Int) -> Unit = "selune.web.v2" "str_buf_finish_read"

///|
let host_inst_id : Ref[Int] = Ref(0)

///|
let boot_status : Ref[Int] = Ref(0)

///|
let click_count : Ref[Int] = Ref(0)

///|
#export_name("selune_abi_version")
pub fn selune_abi_version() -> Int {
  @web.wasm_bridge_abi_version
}

///|
#export_name("selune_abi_digest_word")
pub fn selune_abi_digest_word(index : Int) -> Int {
  @web.wasm_bridge_abi_digest_word(index)
}

///|
#export_name("selune_string_mode")
pub fn selune_string_mode() -> Int {
  2
}

///|
#export_name("selune_bootstrap_status")
pub fn selune_bootstrap_status() -> Int {
  boot_status.val
}

///|
#export_name("selune_live_handles")
pub fn selune_live_handles() -> Int {
  match @web.active_wasm_gc_bridge() {
    Some(b) => b.live_handle_count()
    None => 0
  }
}

///|
#export_name("selune_live_listeners")
pub fn selune_live_listeners() -> Int {
  match @web.active_wasm_gc_bridge() {
    Some(b) => b.live_listener_count()
    None => 0
  }
}

///|
#export_name("selune_click_count")
pub fn selune_click_count() -> Int {
  click_count.val
}

///|
/// Explicit browser bootstrap entry point (`SWB2-001`, `SWB2-003`).
#export_name("selune_start")
pub fn selune_start() -> Int {
  let adapter = @web.make_chunked_utf16_string_adapter(
    max_units=@web.wasm_bridge_default_max_string_units,
    chunk_units=@web.wasm_bridge_default_chunk_units,
    fn(total) { base_buf_begin_write(host_inst_id.val, total) },
    fn(tx, off, cnt, packed) {
      base_buf_write_pack2(host_inst_id.val, tx, off, cnt, packed)
    },
    fn(tx) { base_buf_finish_write(host_inst_id.val, tx) },
    fn(tx) { base_buf_abort_write(host_inst_id.val, tx) },
    fn(sid) { base_buf_begin_read(host_inst_id.val, sid) },
    fn(tx) { base_buf_read_len(host_inst_id.val, tx) },
    fn(tx, off) { base_buf_read_pack2(host_inst_id.val, tx, off) },
    fn(tx) { base_buf_finish_read(host_inst_id.val, tx) },
  )
  match @web.bootstrap_live_wasm_gc_bridge(@web.WasmBridgeConfig::default(), adapter) {
    Ok(bridge) => {
      host_inst_id.val = bridge.host_instance_id()
      boot_status.val = 1
      1
    }
    Err(_) => {
      boot_status.val = -1
      -1
    }
  }
}

///|
/// Round-trips an arbitrary UTF-16 `DOMString` through a real DOM element's `textContent`
/// over the bounded chunked UTF-16 transfer buffer adapter.
#export_name("selune_roundtrip_text")
pub fn selune_roundtrip_text(el_id_sid : Int, text_sid : Int) -> Int {
  let bridge = match @web.active_wasm_gc_bridge() {
    Some(b) => b
    None => return -2
  }
  let el_id = match bridge.decode_string(el_id_sid) {
    Ok(s) => s
    Err(_) => return -1
  }
  let text = match bridge.decode_string(text_sid) {
    Ok(s) => s
    Err(_) => return -1
  }
  match @web.dom_get(el_id) {
    Some(el) => {
      let ok = @web.el_set_text(el, text)
      let out = if ok { @web.el_get_text(el) } else { "" }
      @web.dom_release(el)
      if !ok {
        return -3
      }
      match bridge.encode_string(out) {
        Ok(sid) => sid
        Err(_) => -1
      }
    }
    None => 0
  }
}

///|
/// Mounts a real DOM node and click listener under `#app` via `@web.BrowserHost`,
/// demonstrating exact DOM & event parity with `app_fast` and the JS host.
#export_name("selune_mount_demo")
pub fn selune_mount_demo() -> Int {
  if !@web.is_browser() {
    return 0
  }
  let host = @web.BrowserHost::new()
  match host.mount_by_id("app", tag="div") {
    Ok(root) =>
      match @web.Host::create_element(host, "button") {
        Ok(btn) => {
          ignore(@web.Host::set_attr(host, btn, "id", "selune-wasm-btn"))
          ignore(
            @web.Host::set_text(host, btn, "count=" + click_count.val.to_string()),
          )
          ignore(@web.Host::append_child(host, root, btn))
          ignore(
            @web.Host::add_listener(
              host,
              btn,
              "click",
              false,
              false,
              fn(_ev) {
                click_count.val += 1
                ignore(
                  @web.Host::set_text(
                    host,
                    btn,
                    "count=" + click_count.val.to_string(),
                  ),
                )
                true
              },
            ),
          )
          1
        }
        Err(_) => -2
      }
    Err(_) => 0
  }
}

///|
#export_name("selune_dispose")
pub fn selune_dispose() -> Unit {
  @web.teardown_wasm_gc_bridge()
  host_inst_id.val = 0
  boot_status.val = 0
}
