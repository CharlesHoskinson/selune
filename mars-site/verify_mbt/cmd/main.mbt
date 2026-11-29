///|
/// Entry point for the pure MoonBit (`--target js`) `mars-site/` Chromium + WebGL2 verifier.

///|
fn main {
  let mars_dir = resolve_mars_site_dir()
  let syntax_json = check_js_syntax_ffi(
    mars_dir,
    @mv.encode_string_array_json(@mv.js_modules),
  )
  if syntax_json != "[]" {
    println("[FAIL] JS syntax check failed: \{syntax_json}")
    exit_process(1)
    return
  }
  println(
    "[PASS] JS syntax verified via node --check (\{@mv.js_modules.length()} modules)",
  )

  let assets_json = @mv.encode_string_array_json(@mv.required_assets)
  let tabs_json = @mv.encode_string_array_json(@mv.grammar_tab_keys)

  start_http_server_ffi(
    mars_dir,
    (server, _port, base_url) => probe_assets_ffi(
      base_url,
      assets_json,
      probe_raw => {
        let (n_assets, asset_errs) = @mv.evaluate_asset_probes(probe_raw)
        if !asset_errs.is_empty() {
          stop_http_server_ffi(server)
          println("[FAIL] HTTP asset probes failed:")
          for e in asset_errs {
            println("  - \{e}")
          }
          exit_process(1)
          return
        }
        println("[PASS] HTTP 200 OK verified for all \{n_assets} local assets")

        run_playwright_mars_audit_ffi(
          base_url,
          tabs_json,
          audit_raw => {
            stop_http_server_ffi(server)
            let summary = @mv.evaluate_mars_audit(audit_raw, base_url, n_assets)
            if !summary.passed {
              println("[FAIL] MoonBit MARS 1.0 verification gate FAILED:")
              for f in summary.failures {
                println("  - \{f}")
              }
              exit_process(1)
              return
            }
            println(
              "[PASS] Pure MoonBit (--target js) MARS 1.0 WebGL2 verification gate PASSED!",
            )
            println(
              "       backend=\{summary.webgl_backend} assets=\{summary.assets_checked} console=\{summary.console_errors} page=\{summary.page_errors} http=\{summary.http_errors} failed=\{summary.request_failures} external=\{summary.external_requests} overflow=\{summary.overflow_count} lum_delta=\{summary.clear_color_lum_delta}",
            )
            exit_process(0)
          },
        )
      },
    ),
    err => {
      println("[FAIL] Failed to start local static HTTP server: \{err}")
      exit_process(1)
    },
  )
}
