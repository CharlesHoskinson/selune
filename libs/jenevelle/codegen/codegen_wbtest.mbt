///|
/// Whitebox tests for `libs/jenevelle/codegen` (`SWB-001`, `SWB-002`, `SWB-022`):
/// parser validation, fail-closed unsupported IDL diagnostics with exact line & decl name,
/// atomic zero-partial-write contract, idempotent emission, and live disk parity against
/// `idl/jenevelle.webidl` -> `src/web_api_js.mbt` + `src/web_api_other.mbt`.

///|
test "SWB-002 idempotent generation from valid curated WebIDL subset" {
  let sample =
    #|interface Mini {
    #|  @js("() => true")
    #|  boolean is_browser();
    #|
    #|  @default("\"U\"")
    #|  @js("(k) => \"U\"")
    #|  DOMString storage_read_tagged(DOMString key);
    #|
    #|  @js("(id) => 0")
    #|  DomEl? dom_get(DOMString id);
    #|
    #|  @js("(name, on_ok, on_err) => () => {}")
    #|  AbortHandle web_lock_request(DOMString name, AsyncUnitCallback cb);
    #|};
  let r1 = generate_from_source("mini.webidl", sample)
  let r2 = generate_from_source("mini.webidl", sample)
  assert_eq(r1, r2)
  match r1 {
    Ok(gen) => {
      assert_eq(gen.js_source.contains("\nstruct DomEl {\n  handle : Int\n}"), true)
      assert_eq(gen.other_source.contains("\nstruct DomEl {\n  handle : Int\n}"), true)
      assert_eq(gen.js_source.contains("#external"), false)
      assert_eq(gen.other_source.contains("#external"), false)
      assert_eq(gen.js_source.contains("pub fn dom_get(id : String) -> DomEl?"), true)
      assert_eq(
        gen.other_source.contains("pub fn dom_get(id : String) -> DomEl?"),
        true,
      )
      assert_eq(
        gen.other_source.contains("UnsupportedTarget(\"web_lock_request\")"),
        true,
      )
    }
    Err(e) => fail("unexpected error: " + e.format())
  }
}

///|
test "SWB-022 rejects unsupported WebIDL constructs with exact line and decl name" {
  // 1. interface mixin
  let mixin_idl = "// header\ninterface mixin BadMixin {\n  boolean f();\n};\n"
  match parse_idl("bad_mixin.webidl", mixin_idl) {
    Err(e) => {
      assert_eq(e.kind, UnsupportedConstruct)
      assert_eq(e.path, "bad_mixin.webidl")
      assert_eq(e.line, 2)
      assert_eq(e.decl_name, "BadMixin")
    }
    Ok(_) => fail("expected mixin rejection")
  }
  // 2. callback interface
  let cb_idl = "\n\ncallback interface EventListener {\n  undefined handle();\n};\n"
  match parse_idl("bad_cb.webidl", cb_idl) {
    Err(e) => {
      assert_eq(e.kind, UnsupportedConstruct)
      assert_eq(e.line, 3)
      assert_eq(e.decl_name, "EventListener")
    }
    Ok(_) => fail("expected callback interface rejection")
  }
  // 3. union type
  let union_idl = "interface U {\n  @js(\"() => 0\")\n  (DOMString or long) bad_union();\n};\n"
  match parse_idl("bad_union.webidl", union_idl) {
    Err(e) => {
      assert_eq(e.kind, UnsupportedType)
      assert_eq(e.line, 3)
    }
    Ok(_) => fail("expected union rejection")
  }
  // 4. variadic parameter
  let var_idl = "interface V {\n  @js(\"() => {}\")\n  undefined log_all(DOMString... items);\n};\n"
  match parse_idl("bad_var.webidl", var_idl) {
    Err(e) => {
      assert_eq(e.kind, UnsupportedConstruct)
      assert_eq(e.line, 3)
      assert_eq(e.decl_name, "log_all")
    }
    Ok(_) => fail("expected variadic rejection")
  }
  // 5. Promise<T> return type forbidden
  let prom_idl = "interface P {\n  @js(\"() => null\")\n  Promise<DOMString> load_async();\n};\n"
  match parse_idl("bad_prom.webidl", prom_idl) {
    Err(e) => {
      assert_eq(e.kind, UnsupportedType)
      assert_eq(e.line, 3)
    }
    Ok(_) => fail("expected Promise rejection")
  }
  // 6. unknown type
  let unk_idl = "interface K {\n  @js(\"() => null\")\n  HTMLElement raw_el();\n};\n"
  match parse_idl("bad_unk.webidl", unk_idl) {
    Err(e) => {
      assert_eq(e.kind, UnsupportedType)
      assert_eq(e.line, 3)
      assert_eq(e.decl_name, "K.raw_el")
    }
    Ok(_) => fail("expected unknown type rejection")
  }
  // 7. partial interface, dictionary, includes, extended attribute
  match parse_idl("p.webidl", "partial interface Window {};\n") {
    Err(e) => {
      assert_eq(e.kind, UnsupportedConstruct)
      assert_eq(e.decl_name, "Window")
    }
    Ok(_) => fail("expected partial rejection")
  }
  match parse_idl("d.webidl", "dictionary Init { boolean x; };\n") {
    Err(e) => {
      assert_eq(e.kind, UnsupportedConstruct)
      assert_eq(e.decl_name, "Init")
    }
    Ok(_) => fail("expected dictionary rejection")
  }
  match parse_idl("i.webidl", "Window includes GlobalEventHandlers;\n") {
    Err(e) => {
      assert_eq(e.kind, UnsupportedConstruct)
      assert_eq(e.decl_name, "Window")
    }
    Ok(_) => fail("expected includes rejection")
  }
  match parse_idl("e.webidl", "[Exposed=Window]\ninterface W {};\n") {
    Err(e) => assert_eq(e.kind, UnsupportedConstruct)
    Ok(_) => fail("expected extended attribute rejection")
  }
  // 8. missing @js annotation
  let no_js = "interface M {\n  boolean check();\n};\n"
  match parse_idl("no_js.webidl", no_js) {
    Err(e) => {
      assert_eq(e.kind, MissingAnnotation)
      assert_eq(e.line, 2)
      assert_eq(e.decl_name, "check")
    }
    Ok(_) => fail("expected missing @js rejection")
  }
  // 9. duplicate operation across interfaces
  let dup_idl = "interface A {\n  @js(\"() => true\")\n  boolean ping();\n};\ninterface B {\n  @js(\"() => false\")\n  boolean ping();\n};\n"
  match parse_idl("dup.webidl", dup_idl) {
    Err(e) => {
      assert_eq(e.kind, DuplicateOperation)
      assert_eq(e.line, 7)
      assert_eq(e.decl_name, "ping")
    }
    Ok(_) => fail("expected duplicate operation rejection")
  }
  // 10. invalid async signature (AbortHandle without AsyncCallback)
  let bad_async = "interface A {\n  @js(\"() => () => {}\")\n  AbortHandle bad_op(DOMString name);\n};\n"
  match parse_idl("bad_async.webidl", bad_async) {
    Err(e) => {
      assert_eq(e.kind, InvalidSignature)
      assert_eq(e.decl_name, "bad_op")
    }
    Ok(_) => fail("expected invalid async signature rejection")
  }
}

///|
test "SWB-022 atomic generate_to_sink leaves prior outputs untouched on error" {
  let sink = MockOutputSink::new()
  sink.seed("src/web_api_js.mbt", "// prior js content")
  sink.seed("src/web_api_other.mbt", "// prior other content")
  let bad_idl =
    #|interface Good {
    #|  @js("() => true")
    #|  boolean ok_fn();
    #|};
    #|interface mixin BadAfterGood {
    #|  boolean nope();
    #|};
  let res = generate_to_sink(
    "broken.webidl",
    bad_idl,
    "src/web_api_js.mbt",
    "src/web_api_other.mbt",
    sink,
  )
  match res {
    Err(e) => {
      assert_eq(e.kind, UnsupportedConstruct)
      assert_eq(e.decl_name, "BadAfterGood")
      assert_eq(e.line, 5)
    }
    Ok(_) => fail("expected failure on mixin after valid interface")
  }
  // Zero partial writes performed; both existing files remain untouched
  assert_eq(sink.write_count(), 0)
  assert_eq(sink.get("src/web_api_js.mbt"), Some("// prior js content"))
  assert_eq(sink.get("src/web_api_other.mbt"), Some("// prior other content"))
}

///|
test "SWB-022 atomic generate_to_sink propagates IoError and preserves prior outputs on 1st write, 2nd write, and 2nd rename failure" {
  let valid_idl =
    #|interface Tiny {
    #|  @js("() => true")
    #|  boolean ok_fn();
    #|};
  // 1. Injected failure on 1st temp write
  let s1 = MockOutputSink::new()
  s1.seed("src/web_api_js.mbt", "// prior js 1")
  s1.seed("src/web_api_other.mbt", "// prior other 1")
  s1.set_fail_write_at(1)
  match
    generate_to_sink(
      "tiny.webidl",
      valid_idl,
      "src/web_api_js.mbt",
      "src/web_api_other.mbt",
      s1,
    ) {
    Err(e) => assert_eq(e.kind, IoError)
    Ok(_) => fail("expected IoError on 1st write failure")
  }
  assert_eq(s1.get("src/web_api_js.mbt"), Some("// prior js 1"))
  assert_eq(s1.get("src/web_api_other.mbt"), Some("// prior other 1"))
  assert_eq(s1.file_count(), 2)

  // 2. Injected failure on 2nd temp write cleans up 1st temp file and leaves both outputs intact
  let s2 = MockOutputSink::new()
  s2.seed("src/web_api_js.mbt", "// prior js 2")
  s2.seed("src/web_api_other.mbt", "// prior other 2")
  s2.set_fail_write_at(2)
  match
    generate_to_sink(
      "tiny.webidl",
      valid_idl,
      "src/web_api_js.mbt",
      "src/web_api_other.mbt",
      s2,
    ) {
    Err(e) => assert_eq(e.kind, IoError)
    Ok(_) => fail("expected IoError on 2nd write failure")
  }
  assert_eq(s2.get("src/web_api_js.mbt"), Some("// prior js 2"))
  assert_eq(s2.get("src/web_api_other.mbt"), Some("// prior other 2"))
  assert_eq(s2.get("src/web_api_js.mbt.selune.tmp"), None)
  assert_eq(s2.file_count(), 2)

  // 3. Injected failure on 2nd rename rolls back 1st published file and cleans up 2nd temp file
  let s3 = MockOutputSink::new()
  s3.seed("src/web_api_js.mbt", "// prior js 3")
  s3.seed("src/web_api_other.mbt", "// prior other 3")
  s3.set_fail_rename_at(2)
  match
    generate_to_sink(
      "tiny.webidl",
      valid_idl,
      "src/web_api_js.mbt",
      "src/web_api_other.mbt",
      s3,
    ) {
    Err(e) => assert_eq(e.kind, IoError)
    Ok(_) => fail("expected IoError on 2nd rename failure")
  }
  assert_eq(s3.get("src/web_api_js.mbt"), Some("// prior js 3"))
  assert_eq(s3.get("src/web_api_other.mbt"), Some("// prior other 3"))
  assert_eq(s3.get("src/web_api_other.mbt.selune.tmp"), None)
  assert_eq(s3.file_count(), 2)

  // 4. Generated JS prelude uses monotonic non-reused handles and ZERO bundled audio/download orchestration (A09)
  match generate_from_source("tiny.webidl", valid_idl) {
    Ok(gen) => {
      assert_eq(gen.js_source.contains("free: []"), false)
      assert_eq(gen.js_source.contains("free.pop"), false)
      assert_eq(gen.js_source.contains("downloadJson"), false)
      assert_eq(gen.js_source.contains("playTone"), false)
      assert_eq(gen.js_source.contains("unlockAudio"), false)
      assert_eq(gen.js_source.contains("createOscillator"), false)
      assert_eq(gen.js_source.contains("audio: null"), false)
    }
    Err(e) => fail("unexpected error: " + e.format())
  }
}

///|
test "A08 F-08 codegen distinguishes absence vs read IO error, uses unique staging paths, and protects backup on rollback failure" {
  let valid_idl =
    #|interface Tiny {
    #|  @js("() => true")
    #|  boolean ok_fn();
    #|};
  // 1. Read I/O error on pre-existing first output fails closed BEFORE writing or deleting anything!
  let s_read = MockOutputSink::new()
  s_read.seed("src/web_api_js.mbt", "// prior js intact")
  s_read.seed("src/web_api_other.mbt", "// prior other intact")
  s_read.set_fail_read_path(Some("src/web_api_js.mbt"))
  match
    generate_to_sink(
      "tiny.webidl",
      valid_idl,
      "src/web_api_js.mbt",
      "src/web_api_other.mbt",
      s_read,
    ) {
    Err(e) => {
      assert_eq(e.kind, IoError)
      assert_eq(e.message.contains("read failure"), true)
    }
    Ok(_) => fail("expected IoError on read failure")
  }
  assert_eq(s_read.write_count(), 0)
  assert_eq(s_read.rename_count(), 0)
  assert_eq(s_read.get("src/web_api_js.mbt"), Some("// prior js intact"))
  assert_eq(s_read.get("src/web_api_other.mbt"), Some("// prior other intact"))

  // 2. Two runs use strictly unique per-run temp staging paths (never fixed `.selune.tmp`)
  let s_u1 = MockOutputSink::new()
  assert_eq(
    generate_to_sink(
      "tiny.webidl",
      valid_idl,
      "out_js.mbt",
      "out_other.mbt",
      s_u1,
    )
    is Ok(_),
    true,
  )
  let s_u2 = MockOutputSink::new()
  assert_eq(
    generate_to_sink(
      "tiny.webidl",
      valid_idl,
      "out_js.mbt",
      "out_other.mbt",
      s_u2,
    )
    is Ok(_),
    true,
  )
  assert_eq(s_u1.written_paths().length() >= 2, true)
  assert_eq(s_u2.written_paths().length() >= 2, true)
  assert_eq(s_u1.written_paths()[0] != "out_js.mbt.selune.tmp", true)
  assert_eq(s_u1.written_paths()[0] != s_u2.written_paths()[0], true)

  // 3. If BOTH 2nd rename AND rollback rename fail, error explicitly reports rollback failure
  //    and leaves the `.bak` backup file intact with the original prior output!
  let s_rb = MockOutputSink::new()
  s_rb.seed("src/web_api_js.mbt", "// precious prior js")
  s_rb.seed("src/web_api_other.mbt", "// precious prior other")
  s_rb.set_fail_rename_from(2)
  match
    generate_to_sink(
      "tiny.webidl",
      valid_idl,
      "src/web_api_js.mbt",
      "src/web_api_other.mbt",
      s_rb,
    ) {
    Err(e) => {
      assert_eq(e.kind, IoError)
      assert_eq(e.message.contains("rollback rename failed"), true)
      assert_eq(e.message.contains("first output may remain replaced"), true)
    }
    Ok(_) => fail("expected IoError when 2nd rename and rollback fail")
  }
  // Backup file MUST remain intact with original content (never deleted/lost!)
  assert_eq(s_rb.written_paths().length(), 3)
  let bak_path = s_rb.written_paths()[2]
  assert_eq(bak_path.has_suffix(".bak"), true)
  assert_eq(s_rb.get(bak_path), Some("// precious prior js"))

  // 4. On disk-enabled JS target, read_text_file distinguishes ENOENT (Ok(None)) from I/O error (Err)
  if disk_io_supported() {
    assert_eq(read_text_file("does_not_exist_987654321.txt"), Ok(None))
    match read_text_file("src") {
      Err(io_err) => assert_eq(io_err.path, "src")
      Ok(_) => fail("reading directory 'src' must return Err(IoError), not Ok(None)")
    }
  }
}

///|
test "SWB-001 SWB-002 manifest codegen matches libs/jenevelle/src/web_api_js.mbt and web_api_other.mbt byte-for-byte" {
  if !disk_io_supported() {
    return
  }
  let idl_src = match read_text_file("idl/jenevelle.webidl") {
    Ok(Some(s)) => s
    _ => fail("failed to read idl/jenevelle.webidl")
  }
  let disk_js = match read_text_file("src/web_api_js.mbt") {
    Ok(Some(s)) => s
    _ => fail("failed to read src/web_api_js.mbt")
  }
  let disk_other = match read_text_file("src/web_api_other.mbt") {
    Ok(Some(s)) => s
    _ => fail("failed to read src/web_api_other.mbt")
  }
  let gen1 = match generate_from_source("idl/jenevelle.webidl", idl_src) {
    Ok(g) => g
    Err(e) => fail("manifest parse/codegen failed: " + e.format())
  }
  let gen2 = match generate_from_source("idl/jenevelle.webidl", idl_src) {
    Ok(g) => g
    Err(e) => fail("manifest second pass failed: " + e.format())
  }
  // Idempotency
  assert_eq(gen1, gen2)
  // Exact byte-for-byte match with checked-in generated files
  assert_eq(gen1.js_source, disk_js)
  assert_eq(gen1.other_source, disk_other)
}

///|
test "A08 F-08 exclusive publish lock serializes interleaved two-writer runs and prevents mixed-generation pairs or cross-writer rollback deletion" {
  let gen_a : GeneratedTargets = {
    js_source: "// gen A js",
    other_source: "// gen A other",
  }
  let gen_b : GeneratedTargets = {
    js_source: "// gen B js",
    other_source: "// gen B other",
  }

  // 1. Interleaved writer B attempts to publish right after writer A renames js_out_path
  //    (the exact A08 race window). Exclusive publish lock rejects B before any read/write,
  //    A completes cleanly with pure gen A pair, and B succeeds cleanly once A releases lock!
  let shared = MockOutputSink::new()
  shared.seed("src/web_api_js.mbt", "// prior js")
  shared.seed("src/web_api_other.mbt", "// prior other")
  let b_interleaved_res : Ref[Result[Unit, IoError]?] = Ref(None)
  shared.set_on_after_rename(
    Some(fn(call_idx, _from, to) {
      if call_idx == 1 && to == "src/web_api_js.mbt" {
        b_interleaved_res.val = Some(
          write_generated_atomic(
            "src/web_api_js.mbt",
            "src/web_api_other.mbt",
            gen_b,
            shared,
          ),
        )
      }
    }),
  )
  assert_eq(
    write_generated_atomic(
      "src/web_api_js.mbt",
      "src/web_api_other.mbt",
      gen_a,
      shared,
    ),
    Ok(()),
  )
  // Interleaved writer B MUST have failed closed on the exclusive publish lock!
  match b_interleaved_res.val {
    Some(Err(e)) => assert_eq(e.message.contains("publish lock contended"), true)
    _ => fail("expected interleaved writer B to fail closed on publish lock")
  }
  // Disk holds pure generation A pair (ZERO mixed A/B pair!) and lock is released
  assert_eq(shared.get("src/web_api_js.mbt"), Some("// gen A js"))
  assert_eq(shared.get("src/web_api_other.mbt"), Some("// gen A other"))
  assert_eq(shared.active_lock_count(), 0)
  assert_eq(shared.lock_acquire_count(), 1)
  assert_eq(shared.lock_release_count(), 1)

  // After A finishes and releases lock, writer B publishes pure generation B cleanly!
  shared.set_on_after_rename(None)
  assert_eq(
    write_generated_atomic(
      "src/web_api_js.mbt",
      "src/web_api_other.mbt",
      gen_b,
      shared,
    ),
    Ok(()),
  )
  assert_eq(shared.get("src/web_api_js.mbt"), Some("// gen B js"))
  assert_eq(shared.get("src/web_api_other.mbt"), Some("// gen B other"))
  assert_eq(shared.active_lock_count(), 0)
  assert_eq(shared.lock_acquire_count(), 2)
  assert_eq(shared.lock_release_count(), 2)

  // 2. Rollback window stays serialized: writer A sees initial ENOENT, writer B tries to
  //    publish during A's window (rejected by lock), A's 2nd rename fails and rolls back
  //    safely without touching B, lock releases, then B publishes cleanly!
  let rb_shared = MockOutputSink::new()
  rb_shared.set_fail_rename_at(2)
  let b_during_rb : Ref[Result[Unit, IoError]?] = Ref(None)
  rb_shared.set_on_after_rename(
    Some(fn(call_idx, _from, to) {
      if call_idx == 1 && to == "src/web_api_js.mbt" {
        b_during_rb.val = Some(
          write_generated_atomic(
            "src/web_api_js.mbt",
            "src/web_api_other.mbt",
            gen_b,
            rb_shared,
          ),
        )
      }
    }),
  )
  assert_eq(
    write_generated_atomic(
      "src/web_api_js.mbt",
      "src/web_api_other.mbt",
      gen_a,
      rb_shared,
    )
    is Err(_),
    true,
  )
  match b_during_rb.val {
    Some(Err(e)) => assert_eq(e.message.contains("publish lock contended"), true)
    _ => fail("expected writer B during rollback window to fail closed on publish lock")
  }
  assert_eq(rb_shared.get("src/web_api_js.mbt"), None)
  assert_eq(rb_shared.get("src/web_api_other.mbt"), None)
  assert_eq(rb_shared.active_lock_count(), 0)
  assert_eq(rb_shared.lock_acquire_count(), 1)
  assert_eq(rb_shared.lock_release_count(), 1)

  // 3. On JS disk target, verify real `fs.openSync(lockPath, "wx")` exclusive lock & release
  if disk_io_supported() {
    let tmp_base = match @env.get_env_var("TMPDIR") {
      Some(d) => if d.is_empty() { "/tmp" } else { d }
      None =>
        match @env.get_env_var("TEMP") {
          Some(d) => if d.is_empty() { "/tmp" } else { d }
          None =>
            match @env.get_env_var("TMP") {
              Some(d) => if d.is_empty() { "/tmp" } else { d }
              None => "/tmp"
            }
        }
    }
    let last_cu = tmp_base.code_unit_at(tmp_base.length() - 1).to_int()
    let sep = if last_cu == 0x2F || last_cu == 0x5C { "" } else { "/" }
    let lock_file = tmp_base + sep + "jenevelle_test_publish_" + staging_nonce() + ".lock"
    let tok = match acquire_publish_lock(lock_file) {
      Ok(t) => t
      Err(e) => fail("initial disk publish lock failed: " + e.message)
    }
    // Second concurrent acquire on same path MUST fail closed with contended error
    match acquire_publish_lock(lock_file) {
      Err(e) => assert_eq(e.message.contains("publish lock contended"), true)
      Ok(_) => {
        ignore(release_publish_lock(lock_file, tok))
        fail("second concurrent acquire_publish_lock must fail closed")
      }
    }
    // Wrong token MUST fail closed and keep lock intact
    assert_eq(release_publish_lock(lock_file, "wrong-owner-token") is Err(_), true)
    // Correct token releases lock cleanly so subsequent acquire succeeds
    assert_eq(release_publish_lock(lock_file, tok), Ok(()))
    let tok2 = match acquire_publish_lock(lock_file) {
      Ok(t) => t
      Err(e) => fail("re-acquire after release failed: " + e.message)
    }
    assert_eq(release_publish_lock(lock_file, tok2), Ok(()))
  }
}
