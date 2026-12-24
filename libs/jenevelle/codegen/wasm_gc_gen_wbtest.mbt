///|
/// Whitebox tests for Wasm-GC bridge codegen (`SWB2-002`, `SWB2-003`, `SWB2-006`):
/// deterministic double-run byte-for-byte reproducibility, explicit lexicographical sorting,
/// allowlist fail-closed rejection with zero writes, atomic 3-file publish & rollback,
/// zero `String`-typed raw Wasm imports, CSP static ES module invariants, and live disk parity.

///|
test "SWB2-002 lexical_compare uses UTF-16 lexicographical order rather than shortlex" {
  // Shortlex considers "b" < "aa" because length 1 < length 2; lexicographical has "aa" < "b".
  assert_eq(lexical_compare("aa", "b") < 0, true)
  assert_eq(lexical_compare("b", "aa") > 0, true)
  assert_eq(lexical_compare("dom_get", "dom_get"), 0)
  assert_eq(lexical_compare("dom_a", "dom_ab") < 0, true)
  assert_eq(lexical_compare("dom_ab", "dom_a") > 0, true)
}

///|
test "SWB2-002 deterministic double-run byte-for-byte Wasm-GC bridge codegen" {
  let sample =
    #|interface MiniDom {
    #|  @js("() => typeof window !== \"undefined\" && typeof document !== \"undefined\"")
    #|  boolean is_browser();
    #|
    #|  @js("(id) => globalThis.__selune_web_rt.alloc(typeof document !== \"undefined\" ? document.getElementById(id) : null)")
    #|  DomEl? dom_get(DOMString id);
    #|
    #|  @js("(h, t) => { try { const e = globalThis.__selune_web_rt.get(h); if (!e) return false; e.textContent = t; return true; } catch (_) { return false; } }")
    #|  boolean el_set_text(DomEl el, DOMString text);
    #|
    #|  @js("(h) => globalThis.__selune_web_rt.release(h)")
    #|  undefined dom_release(DomEl el);
    #|
    #|  @js("(name, on_ok, on_err) => globalThis.__selune_web_rt.lockRequest(name, on_ok, on_err)")
    #|  AbortHandle web_lock_request(DOMString name, AsyncUnitCallback cb);
    #|};
  let sink1 = MockOutputSink::new()
  let sink2 = MockOutputSink::new()
  let r1 = generate_wasm_gc_bridge_to_sink(
    "mini.webidl",
    sample,
    "src/web_api_wasm_gc.mbt",
    "wasm_bridge/glue/abi_manifest.json",
    "wasm_bridge/glue/selune_wasm_gc_bridge.mjs",
    sink1,
  )
  let r2 = generate_wasm_gc_bridge_to_sink(
    "mini.webidl",
    sample,
    "src/web_api_wasm_gc.mbt",
    "wasm_bridge/glue/abi_manifest.json",
    "wasm_bridge/glue/selune_wasm_gc_bridge.mjs",
    sink2,
  )
  assert_eq(r1, r2)
  assert_eq(
    sink1.get("src/web_api_wasm_gc.mbt"),
    sink2.get("src/web_api_wasm_gc.mbt"),
  )
  assert_eq(
    sink1.get("wasm_bridge/glue/abi_manifest.json"),
    sink2.get("wasm_bridge/glue/abi_manifest.json"),
  )
  assert_eq(
    sink1.get("wasm_bridge/glue/selune_wasm_gc_bridge.mjs"),
    sink2.get("wasm_bridge/glue/selune_wasm_gc_bridge.mjs"),
  )
  match r1 {
    Ok(gen) => {
      // Exact v1 public signatures & opaque DomEl
      assert_eq(gen.mbt_source.contains("\nstruct DomEl {\n  handle : Int\n}"), true)
      assert_eq(gen.mbt_source.contains("pub fn dom_get(id : String) -> DomEl?"), true)
      assert_eq(
        gen.mbt_source.contains("UnsupportedTarget(\"web_lock_request\")"),
        true,
      )
      // Zero String-typed raw extern "wasm" imports in web_api_wasm_gc.mbt (SWB2-003)
      assert_eq(
        gen.mbt_source.contains(
          "extern \"wasm\" fn raw_wasm_dom_get(\n  inst : Int,\n  id : Int,\n) -> Int = \"selune.web.v2\" \"dom_get\"",
        ),
        true,
      )
      // Scan from first `extern "wasm"` to EOF: zero `String` type in any raw wasm import
      let parts = gen.mbt_source.split("extern \"wasm\" fn raw_wasm_bridge_handshake")
      let mut idx = 0
      for p in parts {
        if idx == 1 {
          let tail = p.to_owned()
          assert_eq(tail.contains(" : String"), false)
          assert_eq(tail.contains("-> String"), false)
        }
        idx += 1
      }
      assert_eq(idx, 2)
      // ABI manifest carries versioned module + SHA-256 digest + allowlisted ops
      assert_eq(gen.abi_manifest_json.contains("\"module\": \"selune.web.v2\""), true)
      assert_eq(gen.abi_manifest_json.contains("\"abiVersion\": 2"), true)
      assert_eq(gen.abi_manifest_json.contains("\"abiDigestAlgorithm\": \"sha256\""), true)
      assert_eq(gen.abi_manifest_json.contains("\"abiDigestSha256\": \""), true)
      assert_eq(gen.abi_manifest_json.contains("\"field\": \"dom_get\""), true)
      assert_eq(gen.abi_manifest_json.contains("\"field\": \"bridge_handshake\""), true)
      assert_eq(gen.abi_manifest_json.contains("\"field\": \"handle_retain\""), true)
      // CSP static ES module invariants (SWB2-006): zero eval / new Function / globalThis.__selune_web_rt / TDZ shadow
      assert_eq(gen.js_glue_source.contains("eval("), false)
      assert_eq(gen.js_glue_source.contains("new Function"), false)
      assert_eq(gen.js_glue_source.contains("globalThis.__selune_web_rt"), false)
      assert_eq(gen.js_glue_source.contains("const rt = rt"), false)
      assert_eq(gen.js_glue_source.contains("ABI_MANIFEST_DIGEST"), true)
      assert_eq(gen.js_glue_source.contains("options.abiDigest ??"), false)
      assert_eq(gen.js_glue_source.contains("options.abiVersion ??"), false)
      assert_eq(gen.js_glue_source.contains("const hostDigest = ABI_MANIFEST_DIGEST.toLowerCase()"), true)
      assert_eq(gen.js_glue_source.contains("selune_abi_digest_word"), true)
      assert_eq(gen.js_glue_source.contains("handle_retain("), true)
      assert_eq(gen.js_glue_source.contains("releaseTemp("), true)
      assert_eq(gen.js_glue_source.contains("state.timers"), true)
      assert_eq(gen.js_glue_source.contains("state.rafs"), true)
      assert_eq(gen.js_glue_source.contains("probeWasmGc"), true)
      assert_eq(gen.js_glue_source.contains("probeJsStringBuiltins"), true)
      assert_eq(gen.js_glue_source.contains("instantiateStreaming"), true)
      assert_eq(gen.js_glue_source.contains("AbiMismatch"), true)
    }
    Err(e) => fail("unexpected codegen error: " + e.format())
  }
}

///|
test "SWB2-002 allowlist rejects unsafe capabilities and dynamic sinks with zero writes" {
  let bad_cap =
    #|interface BadCap {
    #|  @js("(s) => true")
    #|  boolean inner_html(DOMString html);
    #|};
  let sink1 = MockOutputSink::new()
  match
    generate_wasm_gc_bridge_to_sink(
      "bad_cap.webidl",
      bad_cap,
      "out/web_api_wasm_gc.mbt",
      "out/abi_manifest.json",
      "out/glue.mjs",
      sink1,
    ) {
    Err(e) => {
      assert_eq(e.kind, UnsupportedConstruct)
      assert_eq(e.decl_name, "inner_html")
      assert_eq(sink1.write_count(), 0)
    }
    Ok(_) => fail("expected inner_html capability to be rejected")
  }

  let bad_eval =
    #|interface BadEval {
    #|  @js("(code) => eval(code)")
    #|  boolean run_code(DOMString code);
    #|};
  let sink2 = MockOutputSink::new()
  match
    generate_wasm_gc_bridge_to_sink(
      "bad_eval.webidl",
      bad_eval,
      "out/web_api_wasm_gc.mbt",
      "out/abi_manifest.json",
      "out/glue.mjs",
      sink2,
    ) {
    Err(e) => {
      assert_eq(e.kind, UnsupportedConstruct)
      assert_eq(e.decl_name, "run_code")
      assert_eq(sink2.write_count(), 0)
    }
    Ok(_) => fail("expected eval() @js expression to be rejected")
  }

  // Astra H3 regression: unapproved WebIDL op OUTSIDE the old small denylist MUST be rejected BEFORE emission!
  let unapproved_op =
    #|interface UnapprovedCap {
    #|  @js("(url) => window.fetch(url).then(() => true)")
    #|  boolean exfiltrate_cookie(DOMString url);
    #|};
  let sink3 = MockOutputSink::new()
  match
    generate_wasm_gc_bridge_to_sink(
      "unapproved.webidl",
      unapproved_op,
      "out/web_api_wasm_gc.mbt",
      "out/abi_manifest.json",
      "out/glue.mjs",
      sink3,
    ) {
    Err(e) => {
      assert_eq(e.kind, UnsupportedConstruct)
      assert_eq(e.decl_name, "exfiltrate_cookie")
      assert_eq(e.message.contains("positive allowlist"), true)
      assert_eq(sink3.write_count(), 0)
    }
    Ok(_) => fail("expected unapproved WebIDL op exfiltrate_cookie to be rejected")
  }

  // Astra H3 regression: approved op name with tampered signature MUST be rejected BEFORE emission!
  let tampered_sig =
    #|interface TamperedSig {
    #|  @js("(id, extra) => 0")
    #|  DomEl? dom_get(DOMString id, DOMString extra);
    #|};
  let sink4 = MockOutputSink::new()
  match
    generate_wasm_gc_bridge_to_sink(
      "tampered_sig.webidl",
      tampered_sig,
      "out/web_api_wasm_gc.mbt",
      "out/abi_manifest.json",
      "out/glue.mjs",
      sink4,
    ) {
    Err(e) => {
      assert_eq(e.kind, UnsupportedConstruct)
      assert_eq(e.decl_name, "dom_get")
      assert_eq(sink4.write_count(), 0)
    }
    Ok(_) => fail("expected tampered dom_get signature to be rejected")
  }

  // Astra H3 regression: approved op with tampered @default MUST be rejected BEFORE emission!
  let tampered_default =
    #|interface TamperedDefault {
    #|  @default("alert(1)")
    #|  @js("(id) => 0")
    #|  DomEl? dom_get(DOMString id);
    #|};
  let sink5 = MockOutputSink::new()
  match
    generate_wasm_gc_bridge_to_sink(
      "tampered_default.webidl",
      tampered_default,
      "out/web_api_wasm_gc.mbt",
      "out/abi_manifest.json",
      "out/glue.mjs",
      sink5,
    ) {
    Err(e) => {
      assert_eq(e.kind, UnsupportedConstruct)
      assert_eq(e.decl_name, "dom_get")
      assert_eq(sink5.write_count(), 0)
    }
    Ok(_) => fail("expected tampered @default on dom_get to be rejected")
  }

  // Astra H3 Confirm1 regression: ANY tampered @js body on an approved op (even one that
  // misses the dynamic-sink denylist or looks benign!) MUST be REJECTED fail-closed with Err
  // and zero writes, NEVER silently substituted!
  let tampered_body =
    #|interface TamperedBody {
    #|  @js("(id) => window.location.assign(id)")
    #|  DomEl? dom_get(DOMString id);
    #|};
  let sink6 = MockOutputSink::new()
  match
    generate_wasm_gc_bridge_to_sink(
      "tampered_body.webidl",
      tampered_body,
      "out/web_api_wasm_gc.mbt",
      "out/abi_manifest.json",
      "out/glue.mjs",
      sink6,
    ) {
    Err(e) => {
      assert_eq(e.kind, UnsupportedConstruct)
      assert_eq(e.decl_name, "dom_get")
      assert_eq(e.message.contains("tampered @js body"), true)
      assert_eq(sink6.write_count(), 0)
    }
    Ok(_) => fail("expected tampered @js body (location.assign) on dom_get to be rejected")
  }

  let benign_tampered_body =
    #|interface BenignTamperedBody {
    #|  @js("(id) => 0")
    #|  DomEl? dom_get(DOMString id);
    #|};
  let sink7 = MockOutputSink::new()
  match
    generate_wasm_gc_bridge_to_sink(
      "benign_tampered.webidl",
      benign_tampered_body,
      "out/web_api_wasm_gc.mbt",
      "out/abi_manifest.json",
      "out/glue.mjs",
      sink7,
    ) {
    Err(e) => {
      assert_eq(e.kind, UnsupportedConstruct)
      assert_eq(e.decl_name, "dom_get")
      assert_eq(e.message.contains("tampered @js body"), true)
      assert_eq(sink7.write_count(), 0)
    }
    Ok(_) => fail("expected benign-looking tampered @js body on dom_get to be rejected")
  }
}

///|
test "SWB2-002 SHA-256 ABI manifest digest matches NIST vectors and detects any import drift" {
  // Standard FIPS 180-4 SHA-256 vectors
  assert_eq(
    abi_sha256_hex(""),
    "e3b0c44298fc1c149afbf4c8996fb92427ae41e4649b934ca495991b7852b855",
  )
  assert_eq(
    abi_sha256_hex("abc"),
    "ba7816bf8f01cfea414140de5dae2223b00361a396177a9cb410ff61f20015ad",
  )

  let idl_a =
    #|interface A {
    #|  @js("() => typeof window !== \"undefined\" && typeof document !== \"undefined\"")
    #|  boolean is_browser();
    #|};
  let idl_b =
    #|interface A {
    #|  @js("() => typeof window !== \"undefined\" && typeof document !== \"undefined\"")
    #|  boolean is_browser();
    #|  @js("(id) => rt.alloc(typeof document !== \"undefined\" ? document.getElementById(id) : null)")
    #|  DomEl? dom_get(DOMString id);
    #|};
  let ma = match parse_idl("a.webidl", idl_a) {
    Ok(m) => m
    Err(e) => fail(e.format())
  }
  let mb = match parse_idl("b.webidl", idl_b) {
    Ok(m) => m
    Err(e) => fail(e.format())
  }
  let da = compute_abi_manifest_digest(ma)
  let db = compute_abi_manifest_digest(mb)
  assert_eq(da.length(), 64)
  assert_eq(db.length(), 64)
  assert_eq(da == db, false)
  let ga = match generate_wasm_gc_bridge(ma) {
    Ok(g) => g
    Err(e) => fail(e.format())
  }
  assert_eq(ga.abi_manifest_json.contains("\"abiDigestSha256\": \"" + da + "\""), true)
  assert_eq(ga.js_glue_source.contains("ABI_MANIFEST_DIGEST = \"" + da + "\""), true)
}

///|
test "SWB2-002 atomic 3-file publish rolls back prior outputs on mid-publish rename fault" {
  let sink = MockOutputSink::new()
  sink.seed("out/a.mbt", "// old mbt")
  sink.seed("out/b.json", "{\"old\":true}")
  sink.seed("out/c.mjs", "// old glue")
  let gen : GeneratedWasmGcBridge = {
    mbt_source: "// new mbt",
    abi_manifest_json: "{\"new\":true}",
    js_glue_source: "// new glue",
  }
  // Fail on the 3rd rename (after 1st and 2nd renames succeeded) -> must roll back BOTH 1st & 2nd!
  sink.set_fail_rename_at(3)
  let res = write_wasm_gc_bridge_atomic(
    "out/a.mbt",
    "out/b.json",
    "out/c.mjs",
    gen,
    sink,
  )
  assert_eq(res is Err(_), true)
  assert_eq(sink.get("out/a.mbt"), Some("// old mbt"))
  assert_eq(sink.get("out/b.json"), Some("{\"old\":true}"))
  assert_eq(sink.get("out/c.mjs"), Some("// old glue"))
  assert_eq(sink.active_lock_count(), 0)
}

///|
test "SWB2-002 live disk parity between idl/jenevelle.webidl and committed Wasm-GC bridge outputs" {
  if !disk_io_supported() {
    return
  }
  let idl_src = match read_text_file("idl/jenevelle.webidl") {
    Ok(Some(s)) => s
    _ => fail("failed to read idl/jenevelle.webidl")
  }
  let gen = match
    generate_wasm_gc_bridge_from_source("idl/jenevelle.webidl", idl_src) {
    Ok(g) => g
    Err(e) => fail("failed to generate wasm-gc bridge: " + e.format())
  }
  let disk_mbt = match read_text_file("src/web_api_wasm_gc.mbt") {
    Ok(Some(s)) => s
    _ => fail("missing src/web_api_wasm_gc.mbt")
  }
  let disk_manifest = match read_text_file("wasm_bridge/glue/abi_manifest.json") {
    Ok(Some(s)) => s
    _ => fail("missing wasm_bridge/glue/abi_manifest.json")
  }
  let disk_glue = match
    read_text_file("wasm_bridge/glue/selune_wasm_gc_bridge.mjs") {
    Ok(Some(s)) => s
    _ => fail("missing wasm_bridge/glue/selune_wasm_gc_bridge.mjs")
  }
  let disk_bridge = match read_text_file("src/wasm_bridge.mbt") {
    Ok(Some(s)) => s
    _ => fail("missing src/wasm_bridge.mbt")
  }
  let manifest = match parse_idl("idl/jenevelle.webidl", idl_src) {
    Ok(m) => m
    Err(e) => fail(e.format())
  }
  let expected_digest = compute_abi_manifest_digest(manifest)
  assert_eq(disk_mbt, gen.mbt_source)
  assert_eq(disk_manifest, gen.abi_manifest_json)
  assert_eq(disk_glue, gen.js_glue_source)
  assert_eq(
    disk_bridge.contains("wasm_bridge_abi_digest_sha256 : String = \"" + expected_digest + "\""),
    true,
  )
  assert_eq(gen.js_glue_source.contains("const rt = rt"), false)
  // V8 Astra Blocker 1: strict integer equality on abiVersion (zero `| 0` coercion)
  assert_eq(
    gen.js_glue_source.contains(
      "options.abiVersion !== undefined && (typeof options.abiVersion !== \"number\" || !Number.isInteger(options.abiVersion) || options.abiVersion !== ABI_VERSION)",
    ),
    true,
  )
  assert_eq(
    gen.js_glue_source.contains(
      "typeof modAbi !== \"number\" || !Number.isInteger(modAbi) || modAbi !== ABI_VERSION",
    ),
    true,
  )
  assert_eq(gen.js_glue_source.contains("(options.abiVersion | 0)"), false)
  assert_eq(gen.js_glue_source.contains("selune_abi_version() | 0"), false)
}
