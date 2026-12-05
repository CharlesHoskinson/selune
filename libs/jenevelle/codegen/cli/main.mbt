///|
/// CLI entry point for the Jenevelle WebIDL subset generator (`SWB-002`, `SWB-022`, `SWB2-002`).
/// Run with:
///   - v1 JS + headless targets: `moon run --frozen --target js codegen/cli`
///   - v2 Wasm-GC bridge artifacts: `moon run --frozen --target js codegen/cli -- --wasm-gc-bridge`
///   - both v1 + v2 outputs: `moon run --frozen --target js codegen/cli -- --all`
fn main {
  let args = @codegen.cli_args()
  let mut emit_wasm_gc = false
  let mut emit_v3 = false
  let mut emit_v3_loader = false
  let mut loader_out = ""
  let mut loader_bridge_url = "./selune_wasm_gc_bridge_v3.mjs"
  let mut loader_wasm_url = "./app_wasm_gc.wasm"
  let mut loader_app_url = "./app_mbt.mjs"
  let mut loader_boot_export = ""
  let mut emit_v1 = true
  let mut i = 0
  while i < args.length() {
    let arg = args[i]
    if arg == "--wasm-gc-bridge" {
      emit_wasm_gc = true
      emit_v1 = false
    } else if arg == "--abi-v3" {
      emit_v3 = true
      emit_v1 = false
    } else if arg == "--abi-v3-loader" {
      emit_v3_loader = true
      emit_v1 = false
      if i + 4 < args.length() {
        loader_out = args[i + 1]
        loader_bridge_url = args[i + 2]
        loader_wasm_url = args[i + 3]
        loader_app_url = args[i + 4]
        i = i + 4
        if i + 1 < args.length() && !args[i + 1].has_prefix("--") {
          loader_boot_export = args[i + 1]
          i = i + 1
        }
      }
    } else if arg == "--all" {
      emit_wasm_gc = true
      emit_v3 = true
      emit_v1 = true
    }
    i = i + 1
  }
  if emit_v1 {
    match
      @codegen.emit_manifest_to_disk(
        "idl/jenevelle.webidl",
        "src/web_api_js.mbt",
        "src/web_api_other.mbt",
      ) {
      Ok(_) => println("generated src/web_api_js.mbt and src/web_api_other.mbt")
      Err(e) => {
        println("webidl codegen error: " + e.format())
        @codegen.exit_process(1)
      }
    }
  }
  if emit_wasm_gc {
    match
      @codegen.emit_wasm_gc_bridge_to_disk(
        "idl/jenevelle.webidl",
        "src/web_api_wasm_gc.mbt",
        "wasm_bridge/glue/abi_manifest.json",
        "wasm_bridge/glue/selune_wasm_gc_bridge.mjs",
      ) {
      Ok(_) =>
        println(
          "generated src/web_api_wasm_gc.mbt, wasm_bridge/glue/abi_manifest.json, and wasm_bridge/glue/selune_wasm_gc_bridge.mjs",
        )
      Err(e) => {
        println("wasm-gc bridge codegen error: " + e.format())
        @codegen.exit_process(1)
      }
    }
  }
  if emit_v3 {
    match
      @codegen.emit_abi_v3_to_disk(
        "wasm_bridge/glue/abi_v3_manifest.json",
        "wasm_bridge/glue/selune_wasm_gc_bridge_v3.mjs",
      ) {
      Ok(gen) =>
        println(
          "generated ABI v3 (" +
          gen.op_count.to_string() +
          " ops, sha256=" +
          gen.digest_sha256 +
          ")",
        )
      Err(e) => {
        println("abi v3 codegen error: " + e.format())
        @codegen.exit_process(1)
      }
    }
  }
  if emit_v3_loader {
    if loader_out.length() == 0 {
      println(
        "abi v3 loader codegen error: expected --abi-v3-loader <out> <bridge_url> <wasm_url> <app_url> [boot_export]",
      )
      @codegen.exit_process(1)
    }
    match
      @codegen.emit_abi_v3_loader_to_disk(
        loader_out, loader_bridge_url, loader_wasm_url, loader_app_url, loader_boot_export,
      ) {
      Ok(src) =>
        println(
          "generated ABI v3 loader " +
          loader_out +
          " (" +
          src.length().to_string() +
          " bytes)",
        )
      Err(e) => {
        println("abi v3 loader codegen error: " + e.format())
        @codegen.exit_process(1)
      }
    }
  }
}
