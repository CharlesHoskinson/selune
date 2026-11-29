///|
/// Entry point for the pure MoonBit (`--target js`) `site/` Chromium verifier.

///|
fn main {
  let site_dir = resolve_site_dir()
  let syntax_json = check_js_syntax_ffi(
    site_dir,
    @sv.encode_string_array_json(@sv.js_modules),
  )
  if syntax_json != "[]" {
    println("[FAIL] JS syntax check failed: \{syntax_json}")
    exit_process(1)
    return
  }
  println(
    "[PASS] JS syntax verified via node --check (\{@sv.js_modules.length()} files)",
  )

  let assets : Array[String] = []
  for a in @sv.required_assets {
    assets.push(a)
  }
  let has_mars_3d = file_exists_rel(site_dir, "mars-3d/index.html")
  if has_mars_3d {
    assets.push("mars-3d/index.html")
  }
  let assets_json = @sv.encode_string_array_json(assets)
  let docs_json = @sv.encode_string_array_json(@sv.doc_pages)

  start_http_server_ffi(
    site_dir,
    (server, _port, base_url) => probe_assets_ffi(
      base_url,
      assets_json,
      probe_raw => {
        let (n_assets, asset_errs) = @sv.evaluate_asset_probes(probe_raw)
        if !asset_errs.is_empty() {
          stop_http_server_ffi(server)
          println("[FAIL] HTTP asset probes failed:")
          for e in asset_errs {
            println("  - \{e}")
          }
          exit_process(1)
          return
        }
        println("[PASS] HTTP 200 OK verified for all \{n_assets} site & play assets")

        run_playwright_site_audit_ffi(
          base_url,
          docs_json,
          has_mars_3d,
          audit_raw => {
            stop_http_server_ffi(server)
            let summary = @sv.evaluate_site_audit(audit_raw, base_url, n_assets)
            if !summary.passed {
              println("[FAIL] MoonBit site verification gate FAILED:")
              for f in summary.failures {
                println("  - \{f}")
              }
              exit_process(1)
              return
            }
            println(
              "[PASS] Pure MoonBit (--target js) site verification gate PASSED!",
            )
            println(
              "       pages=\{summary.pages_checked} assets=\{summary.assets_checked} console=\{summary.console_errors} page=\{summary.page_errors} http=\{summary.http_errors} external=\{summary.external_requests} failed=\{summary.failed_requests} overflow=\{summary.overflow_count}",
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
