///|
/// Entry point for the pure MoonBit (`--target js`) `site/` Chromium verifier.

///|
fn join_csv(items : Array[String]) -> String {
  let sb = StringBuilder(capacity=64)
  for i = 0; i < items.length(); i = i + 1 {
    if i > 0 {
      sb.write_string(", ")
    }
    sb.write_string(items[i])
  }
  sb.to_string()
}

///|
fn run_svg_fixtures_mode(site_dir : String) -> Unit {
  let fixtures_dir = resolve_fixtures_dir(site_dir)
  let fixtures : Array[(String, Bool)] = [
    ("pos-clean-reflow.html", true),
    ("neg-shrunk-text.html", false),
    ("neg-overlap-text.html", false),
    ("neg-clipped-text.html", false),
    ("neg-duplicate-id.html", false),
    ("neg-broken-ref.html", false),
  ]
  let names : Array[String] = []
  for f in fixtures {
    names.push(f.0)
  }
  let names_json = @sv.encode_string_array_json(names)
  start_http_server_ffi(
    fixtures_dir,
    (server, _port, base_url) => {
      run_playwright_svg_fixtures_ffi(base_url, names_json, raw_json => {
        stop_http_server_ffi(server)
        let parsed = @json.parse(raw_json) catch {
          err => {
            println("[FAIL] Failed to parse SVG fixture telemetry: \{err}")
            exit_process(1)
            return
          }
        }
        let items = match parsed {
          Array(xs) => xs
          _ => {
            println("[FAIL] SVG fixture telemetry is not a JSON array")
            exit_process(1)
            return
          }
        }
        let policy = @sv.SvgVisualPolicy::strict()
        let mut mismatches = 0
        for i = 0; i < fixtures.length(); i = i + 1 {
          let (fname, expect_pass) = fixtures[i]
          if i >= items.length() {
            println("[FAIL] Missing fixture result for \{fname}")
            mismatches = mismatches + 1
            continue
          }
          match items[i] {
            Object(o) =>
              match o.get("svg_visual") {
                Some(Object(svo)) => {
                  let telem = @sv.parse_svg_visual_telemetry(fname, svo)
                  let res = @sv.evaluate_svg_visual_gate(telem, policy)
                  println(
                    "  fixture \{@sv.format_svg_telemetry_line(telem)} passed=\{res.passed} expected=\{expect_pass}",
                  )
                  if res.passed != expect_pass {
                    println(
                      "[FAIL] Fixture \{fname}: expected passed=\{expect_pass}, got \{res.passed}",
                    )
                    mismatches = mismatches + 1
                  }
                }
                _ => {
                  println("[FAIL] Fixture \{fname} missing svg_visual object")
                  mismatches = mismatches + 1
                }
              }
            _ => {
              println("[FAIL] Invalid fixture entry for \{fname}")
              mismatches = mismatches + 1
            }
          }
        }
        if mismatches > 0 {
          println(
            "[FAIL] SVG fixture verification failed (\{mismatches} mismatch(es))",
          )
          exit_process(1)
        } else {
          println(
            "[PASS] All 6 Chromium SVG visual fixtures verified (1 positive control + 5 negative controls)!",
          )
          exit_process(0)
        }
      })
    },
    err => {
      println("[FAIL] Failed to start fixture HTTP server: \{err}")
      exit_process(1)
    },
  )
}

///|
fn main {
  let site_dir = resolve_site_dir()
  if has_cli_flag_ffi("--verify-svg-fixtures") {
    run_svg_fixtures_mode(site_dir)
    return
  }

  let has_manifest = file_exists_rel(site_dir, @sv.manifest_filename)
  let raw_manifest_opt : String? = if has_manifest {
    Some(read_file_rel_ffi(site_dir, @sv.manifest_filename))
  } else {
    None
  }
  let manifest = @sv.load_site_manifest_or_default(raw_manifest_opt) catch {
    @sv.ManifestError(msg) => {
      println("[FAIL] Invalid site manifest (\{@sv.manifest_filename}): \{msg}")
      exit_process(1)
      return
    }
  }
  if has_manifest {
    println(
      "[PASS] Loaded site manifest (\{@sv.manifest_filename}, schema v\{manifest.schema_version})",
    )
  } else {
    println(
      "[INFO] \{@sv.manifest_filename} not found; using built-in defaults",
    )
  }

  let discovered_raw = discover_lab_subdirs_ffi(site_dir)
  let discovered_dirs = @sv.parse_string_array_json(discovered_raw) catch {
    @sv.ManifestError(msg) => {
      println("[FAIL] Lab directory discovery failed: \{msg}")
      exit_process(1)
      return
    }
  }
  let lab_pages = @sv.resolve_lab_pages(manifest, discovered_dirs)
  println(
    "[PASS] Resolved \{lab_pages.length()} lab page(s): \{join_csv(lab_pages)}",
  )

  let retired_in_manifest = @sv.find_retired_play_js(manifest.js_modules)
  if !retired_in_manifest.is_empty() {
    println(
      "[FAIL] Retired hand-written play JS listed in manifest: \{join_csv(retired_in_manifest)}",
    )
    exit_process(1)
    return
  }
  let retired_on_disk : Array[String] = []
  for rel in @sv.retired_play_js_files {
    if file_exists_rel(site_dir, rel) {
      retired_on_disk.push(rel)
    }
  }
  if !retired_on_disk.is_empty() {
    println(
      "[FAIL] Retired hand-written play JS present on disk: \{join_csv(retired_on_disk)}",
    )
    exit_process(1)
    return
  }
  println(
    "[PASS] Zero retired hand-written play JS files in manifest or on disk (\{@sv.retired_play_js_files.length()} checked)",
  )

  let syntax_json = check_js_syntax_ffi(
    site_dir,
    @sv.encode_string_array_json(manifest.js_modules),
  )
  if syntax_json != "[]" {
    println("[FAIL] JS syntax check failed: \{syntax_json}")
    exit_process(1)
    return
  }
  println(
    "[PASS] JS syntax verified via node --check (\{manifest.js_modules.length()} files)",
  )

  let has_mars_3d = file_exists_rel(site_dir, "mars-3d/index.html")
  let assets = @sv.collect_probe_assets(manifest, lab_pages, has_mars_3d)
  let assets_json = @sv.encode_string_array_json(assets)
  let docs_json = @sv.encode_string_array_json(manifest.doc_pages)
  let labs_json = @sv.encode_string_array_json(lab_pages)

  start_http_server_ffi(
    site_dir,
    (server, _port, base_url) => {
      probe_assets_ffi(base_url, assets_json, probe_raw => {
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
        println(
          "[PASS] HTTP 200 OK verified for all \{n_assets} site, play & lab assets",
        )

        run_playwright_site_audit_ffi(
          base_url,
          docs_json,
          labs_json,
          has_mars_3d,
          audit_raw => {
            stop_http_server_ffi(server)
            let summary = @sv.evaluate_site_audit_for_manifest(
              audit_raw, base_url, n_assets, manifest, lab_pages,
            )
            for rep in summary.svg_reports {
              if rep.svg_count > 0 ||
                rep.duplicate_dom_ids > 0 ||
                rep.csp_violations > 0 ||
                rep.page.contains("-lab/") ||
                rep.page.contains("silverfire-cat/") {
                println("[SVG] \{@sv.format_svg_telemetry_line(rep)}")
              }
            }
            for w in summary.warnings {
              println("[WARN] \{w}")
            }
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
              "       pages=\{summary.pages_checked} labs=\{lab_pages.length()} assets=\{summary.assets_checked} svg_fails=\{summary.svg_visual_failures} console=\{summary.console_errors} page=\{summary.page_errors} http=\{summary.http_errors} external=\{summary.external_requests} failed=\{summary.failed_requests} overflow=\{summary.overflow_count}",
            )
            exit_process(0)
          },
        )
      })
    },
    err => {
      println("[FAIL] Failed to start local static HTTP server: \{err}")
      exit_process(1)
    },
  )
}
