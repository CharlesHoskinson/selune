///|
/// Fast Wasm-GC application artifact using JS String Builtins (`use-js-builtin-string: true`,
/// `imported-string-constants: "_"`) over the shared `hoskinson/jenevelle/src` package (`SWB2-003`).

///|
extern "wasm" fn fast_str_intern(inst : Int, s : String) -> Int = "selune.web.v2" "str_intern_js"

///|
extern "wasm" fn fast_str_take(inst : Int, sid : Int) -> String = "selune.web.v2" "str_take_js"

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
  1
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
  let adapter = @web.make_js_builtin_string_adapter(
    max_units=@web.wasm_bridge_default_max_string_units,
    fn(s) { fast_str_intern(host_inst_id.val, s) },
    fn(sid) { fast_str_take(host_inst_id.val, sid) },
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
/// (preserving empty, NUL, BMP, astral pairs, lone surrogates, reversed surrogates, and long strings).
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
/// demonstrating live Wasm-GC DOM parity with the JS host (`SWB2-001`, `SWB2-005`).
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
