///|
/// Pure-MoonBit ABI v3 Wasm-GC handshake & bootstrap exports (`SWB3-003`, `SWB3-004`, `SWB3-070`).
/// Verified by `selune_wasm_gc_bridge_v3.mjs::verifyExports` on `index_wasm_gc.html`.

///|
#export_name("selune_abi_version")
pub fn selune_abi_version() -> Int {
  3
}

///|
/// Returns word `idx` (`0..7`) of `ABI_MANIFEST_DIGEST`
/// (`53f9f56ef69046de266225634df7b70c90a01b874f35e39f51c3e94f87f28846`).
#export_name("selune_abi_digest_word")
pub fn selune_abi_digest_word(idx : Int) -> UInt {
  match idx {
    0 => 0x53f9f56eU
    1 => 0xf69046deU
    2 => 0x26622563U
    3 => 0x4df7b70cU
    4 => 0x90a01b87U
    5 => 0x4f35e39fU
    6 => 0x51c3e94fU
    7 => 0x87f28846U
    _ => 0U
  }
}

///|
/// Attaches `BrowserCanvasPort` + `ShellV3` to a verified `selune.web.v3` Wasm-GC bridge instance.
/// Returns `1` on successful bootstrap, `0` on invalid handle.
#export_name("selune_app_wasm_gc_boot")
pub fn selune_app_wasm_gc_boot(inst_id : Int, canvas_handle : Int) -> Int {
  if inst_id <= 0 || canvas_handle <= 0 {
    return 0
  }
  let canvas_port = @canvas.BrowserCanvasPort::new_headless("gl-canvas")
  canvas_port.attach_wasm_bridge(inst_id, canvas_handle)
  if !@canvas.CanvasPort::is_live(canvas_port) {
    return 0
  }
  match @shell_v3.ShellV3::new_headless(css_width=1280, css_height=720, dpr=1.0) {
    Ok(shell) => {
      let _ = shell.bootstrap(canvas_port)
      1
    }
    Err(_) => 0
  }
}
