///| Native MoonBit 1.0 RC1 bridge test & M1 E2E verifier CLI (`hoskinson/agentic_syntax/cmd`).
///
/// Replaces `libs/syntax/bridge/test_bridge.py` and `libs/syntax/bridge/verify_m1_e2e.py`.
///
/// Subcommands:
///   test-bridge [--repo DIR] [--bridge PATH]
///   verify-m1   [--repo DIR] [--bridge PATH]
///   all         [--repo DIR] [--bridge PATH]

///|
struct ProcResult {
  exit_code : Int
  stdout : String
  stderr : String
}

///|
fn path_join(base : String, name : String) -> String {
  if base.is_empty() || base == "." {
    name
  } else if base.has_suffix("/") {
    base + name
  } else {
    base + "/" + name
  }
}

///|
fn path_parent(p : String) -> String {
  let clean = if p.length() > 1 && p.has_suffix("/") {
    p[0:p.length() - 1].to_owned()
  } else {
    p
  }
  let mut last_slash = -1
  for i = 0; i < clean.length(); i = i + 1 {
    if clean[i].to_int() == 47 {
      last_slash = i
    }
  }
  if last_slash < 0 {
    ""
  } else if last_slash == 0 {
    "/"
  } else {
    clean[0:last_slash].to_owned()
  }
}

///|
fn find_repo_root(start : String) -> String? {
  let mut cur = host_realpath(start)
  for _i = 0; _i < 10; _i = _i + 1 {
    if @fs.path_exists(path_join(cur, "toolchain.lock")) {
      return Some(cur)
    }
    let parent = path_parent(cur)
    if parent.is_empty() || parent == cur {
      break
    }
    cur = parent
  }
  None
}

///|
fn resolve_bridge_binary(repo_root : String, override_opt : String?) -> String? {
  match override_opt {
    Some(p) => if host_is_exec(p) { return Some(host_realpath(p)) }
    None => ()
  }
  let env_path = host_getenv("MBT_TS_BRIDGE")
  if !env_path.is_empty() && host_is_exec(env_path) {
    return Some(host_realpath(env_path))
  }
  let std_bin = path_join(repo_root, "libs/syntax/bridge/mbt-ts-bridge")
  if host_is_exec(std_bin) {
    return Some(host_realpath(std_bin))
  }
  let asan_bin = path_join(repo_root, "libs/syntax/bridge/mbt-ts-bridge-asan")
  if host_is_exec(asan_bin) {
    return Some(host_realpath(asan_bin))
  }
  None
}

///|
fn run_proc(
  argv : Array[String],
  cwd : String,
  stdin_text : String?,
) -> ProcResult {
  guard host_is_native() else {
    return { exit_code: 127, stdout: "", stderr: "native target required" }
  }
  let tmp = match host_mkdtemp("mbt-syn-proc-") {
    Some(d) => d
    None => return { exit_code: 126, stdout: "", stderr: "mkdtemp failed" }
  }
  let in_path = match stdin_text {
    Some(txt) => {
      let p = path_join(tmp, "stdin.txt")
      @fs.write_string_to_file(p, txt) catch { _ => () }
      p
    }
    None => ""
  }
  let out_path = path_join(tmp, "stdout.txt")
  let err_path = path_join(tmp, "stderr.txt")
  let env_list : Array[(String, String)] = [
    ("LC_ALL", "C"),
    ("TZ", "UTC"),
    ("NO_COLOR", "1"),
  ]
  let rc = host_run_cmd(argv, cwd, env_list, in_path, out_path, err_path)
  let stdout = @fs.read_file_to_string(out_path) catch { _ => "" }
  let stderr = @fs.read_file_to_string(err_path) catch { _ => "" }
  host_rm_rf(tmp)
  { exit_code: rc, stdout, stderr }
}

///|
fn format_syn_err(e : @syn.SyntaxJsonError) -> String {
  match e {
    InvalidJson(s) => "InvalidJson(" + s + ")"
    MissingField(s) => "MissingField(" + s + ")"
    InvalidFieldType(s) => "InvalidFieldType(" + s + ")"
  }
}

///|
fn run_bridge_parsed(
  bridge : String,
  args : Array[String],
  stdin_text : String?,
) -> Result[@syn.SyntaxExtract, String] {
  let argv : Array[String] = [bridge]
  for a in args {
    argv.push(a)
  }
  let res = run_proc(argv, "", stdin_text)
  if res.exit_code != 0 {
    return Err(
      "bridge exited " +
      res.exit_code.to_string() +
      " stderr=" +
      res.stderr,
    )
  }
  let ex = @syn.parse_bridge_json(res.stdout) catch {
    err => return Err("parse_bridge_json: " + format_syn_err(err))
  }
  Ok(ex)
}

///|
fn find_decl_kind_name(
  decls : Array[@syn.DeclInfo],
  kind : String,
  name : String,
) -> @syn.DeclInfo? {
  for d in decls {
    if d.kind == kind && d.name == name {
      return Some(d)
    }
  }
  None
}

///|
fn array_contains_str(xs : Array[String], needle : String) -> Bool {
  for x in xs {
    if x == needle {
      return true
    }
  }
  false
}

///|
fn splice_bytes(
  orig : Bytes,
  start_byte : Int,
  end_byte : Int,
  replacement : Bytes,
) -> Bytes {
  let s = if start_byte < 0 { 0 } else if start_byte > orig.length() { orig.length() } else { start_byte }
  let e = if end_byte < s { s } else if end_byte > orig.length() { orig.length() } else { end_byte }
  let tail_len = orig.length() - e
  let total = s + replacement.length() + tail_len
  let buf = FixedArray::make(total, b'\x00')
  for i = 0; i < s; i = i + 1 {
    buf[i] = orig[i]
  }
  for i = 0; i < replacement.length(); i = i + 1 {
    buf[s + i] = replacement[i]
  }
  let tail_off = s + replacement.length()
  for i = 0; i < tail_len; i = i + 1 {
    buf[tail_off + i] = orig[e + i]
  }
  Bytes::makei(total, fn(i) { buf[i] })
}

///|
fn replace_first_brace(src : String, insert_after_brace : String) -> String {
  match src.split_once("{") {
    Some((lhs, rhs)) => lhs.to_owned() + "{" + insert_after_brace + rhs.to_owned()
    None => src
  }
}

///|
fn repeat_str(unit : String, count : Int) -> String {
  let buf = StringBuilder()
  for _i = 0; _i < count; _i = _i + 1 {
    buf.write_string(unit)
  }
  buf.to_string()
}

///|
fn test_sample_mbt(bridge : String, fixtures : String) -> Result[Unit, String] {
  let out = match
    run_bridge_parsed(bridge, ["parse", path_join(fixtures, "sample.mbt")], None) {
    Ok(v) => v
    Err(e) => return Err(e)
  }
  if out.schema != "moonbit-syntax-extract/1" {
    return Err("unexpected schema: " + out.schema)
  }
  if out.grammar != "tree-sitter-moonbit" {
    return Err("unexpected grammar: " + out.grammar)
  }
  if out.file_kind != Mbt {
    return Err("unexpected file_kind")
  }
  if out.has_error {
    return Err("unexpected parse errors in sample.mbt")
  }
  let tok = match find_decl_kind_name(out.declarations, "struct", "Token") {
    Some(d) => d
    None => return Err("missing struct Token")
  }
  if tok.visibility != "pub(all)" {
    return Err("Token visibility != pub(all)")
  }
  if tok.derives.length() != 2 ||
    !array_contains_str(tok.derives, "Show") ||
    !array_contains_str(tok.derives, "Eq") {
    return Err("Token derives mismatch")
  }
  if tok.attributes.length() != 1 || tok.attributes[0] != "#derive(Show, Eq)" {
    return Err("Token attributes mismatch")
  }
  let auth_err = match
    find_decl_kind_name(out.declarations, "enum", "AuthError") {
    Some(d) => d
    None => return Err("missing enum AuthError")
  }
  if auth_err.derives.length() != 1 || auth_err.derives[0] != "Show" {
    return Err("AuthError derives mismatch")
  }
  let clk = match find_decl_kind_name(out.declarations, "trait", "Clock") {
    Some(d) => d
    None => return Err("missing trait Clock")
  }
  if clk.visibility != "pub(open)" {
    return Err("Clock visibility != pub(open)")
  }
  if find_decl_kind_name(out.declarations, "const", "MAX_SKEW_MS") is None {
    return Err("missing const MAX_SKEW_MS")
  }
  if find_decl_kind_name(out.declarations, "val", "default_issuer") is None {
    return Err("missing val default_issuer")
  }
  let ext_fn = match
    find_decl_kind_name(out.declarations, "fn", "native_hash_len") {
    Some(d) => d
    None => return Err("missing fn native_hash_len")
  }
  if !ext_fn.is_extern ||
    ext_fn.extern_linkage != Some("extern \"c\"") ||
    ext_fn.extern_source != Some("\"c_native_hash_len\"") {
    return Err("native_hash_len extern fields mismatch")
  }
  let mut has_ext_export = false
  for fe in out.foreign_exports {
    if fe.kind == "extern_fn" && fe.symbol == "c_native_hash_len" {
      has_ext_export = true
    }
  }
  if !has_ext_export {
    return Err("missing foreign_exports extern_fn c_native_hash_len")
  }
  let meth = match
    find_decl_kind_name(out.declarations, "method", "Token::is_fresh") {
    Some(d) => d
    None => return Err("missing method Token::is_fresh")
  }
  if meth.receiver != Some("Token") ||
    !meth.has_body ||
    meth.anchors.body is None ||
    meth.anchors.name is None {
    return Err("Token::is_fresh metadata mismatch")
  }
  let vfn = match find_decl_kind_name(out.declarations, "fn", "verify") {
    Some(d) => d
    None => return Err("missing fn verify")
  }
  if !vfn.has_body || !vfn.signature_text.contains("raise AuthError") {
    return Err("verify signature/body mismatch")
  }
  let mut has_eq_impl = false
  for d in out.declarations {
    if d.kind == "impl" &&
      d.trait_name == Some("Eq") &&
      d.target_type == Some("Token") {
      has_eq_impl = true
    }
  }
  if !has_eq_impl {
    return Err("missing impl Eq for Token")
  }
  if find_decl_kind_name(out.declarations, "test", "token freshness") is None {
    return Err("missing test token freshness")
  }
  println(
    "PASS sample.mbt (" +
    out.declarations.length().to_string() +
    " declarations, 0 errors)",
  )
  Ok(())
}

///|
fn test_sample_mbti(bridge : String, fixtures : String) -> Result[Unit, String] {
  let out = match
    run_bridge_parsed(
      bridge,
      ["parse", path_join(fixtures, "sample.mbti")],
      None,
    ) {
    Ok(v) => v
    Err(e) => return Err(e)
  }
  if out.file_kind != Mbti || out.has_error {
    return Err("sample.mbti file_kind/error mismatch")
  }
  if out.package_name != Some("hoskinson/ledgerflow/auth") {
    return Err("sample.mbti package_name mismatch")
  }
  if out.imports.length() != 2 ||
    out.imports[0].pkg != "moonbitlang/core/builtin" ||
    out.imports[1].pkg != "hoskinson/ledgerflow/clock" {
    return Err("sample.mbti imports mismatch")
  }
  let mut impl_decls = 0
  let mut has_err_type = false
  let mut has_meth = false
  let mut has_verify = false
  for d in out.declarations {
    if d.kind == "impl_decl" {
      impl_decls = impl_decls + 1
    }
    if d.kind == "error_type" && d.name == "AuthError" {
      has_err_type = true
    }
    if d.kind == "method" && d.name == "Token::is_fresh" && !d.has_body {
      has_meth = true
    }
    if d.kind == "fn" && d.name == "verify" && !d.has_body {
      has_verify = true
    }
  }
  if impl_decls != 3 || !has_err_type || !has_meth || !has_verify {
    return Err("sample.mbti declarations mismatch")
  }
  println(
    "PASS sample.mbti (" +
    out.declarations.length().to_string() +
    " declarations, " +
    impl_decls.to_string() +
    " impl_decls)",
  )
  Ok(())
}

///|
fn test_sample_moon_pkg(
  bridge : String,
  fixtures : String,
) -> Result[Unit, String] {
  let out = match
    run_bridge_parsed(
      bridge,
      ["parse", path_join(fixtures, "sample.moon.pkg")],
      None,
    ) {
    Ok(v) => v
    Err(e) => return Err(e)
  }
  if out.file_kind != MoonPkg || out.has_error {
    return Err("sample.moon.pkg file_kind/error mismatch")
  }
  if out.imports.length() != 3 {
    return Err("sample.moon.pkg expected 3 imports")
  }
  let mut clk_ok = false
  let mut qc_ok = false
  for imp in out.imports {
    if imp.pkg == "hoskinson/ledgerflow/clock" &&
      imp.alias_ == Some("@clk") &&
      imp.for_kind == "main" {
      clk_ok = true
    }
    if imp.pkg == "moonbitlang/core/quickcheck" && imp.for_kind == "test" {
      qc_ok = true
    }
  }
  if !clk_ok || !qc_ok {
    return Err("sample.moon.pkg import metadata mismatch")
  }
  let mut js_verify = false
  let mut js_fresh = false
  let mut wasm_verify = false
  for fe in out.foreign_exports {
    if fe.target == "js" && fe.symbol == "verify" {
      js_verify = true
    }
    if fe.target == "js" && fe.symbol == "is_fresh" {
      js_fresh = true
    }
    if fe.target == "wasm-gc" && fe.symbol == "verify" {
      wasm_verify = true
    }
  }
  if !js_verify || !js_fresh || !wasm_verify {
    return Err("sample.moon.pkg foreign exports mismatch")
  }
  println(
    "PASS sample.moon.pkg (" +
    out.imports.length().to_string() +
    " imports, " +
    out.foreign_exports.length().to_string() +
    " foreign exports)",
  )
  Ok(())
}

///|
fn test_sample_mbtp(bridge : String, fixtures : String) -> Result[Unit, String] {
  let out = match
    run_bridge_parsed(
      bridge,
      ["parse", path_join(fixtures, "sample.mbtp")],
      None,
    ) {
    Ok(v) => v
    Err(e) => return Err(e)
  }
  if out.grammar != "tree-sitter-moonbit-mbtp" ||
    out.file_kind != Mbtp ||
    out.has_error {
    return Err("sample.mbtp header/error mismatch")
  }
  if find_decl_kind_name(out.declarations, "predicate", "is_non_negative") is None ||
    find_decl_kind_name(out.declarations, "logic_fn", "balance_sum") is None ||
    find_decl_kind_name(out.declarations, "lemma", "balance_non_neg") is None {
    return Err("sample.mbtp missing predicate/logic_fn/lemma")
  }
  println(
    "PASS sample.mbtp (" +
    out.declarations.length().to_string() +
    " predicate/logic/lemma decls)",
  )
  Ok(())
}

///|
fn test_stdin_and_errors(bridge : String) -> Result[Unit, String] {
  let good = match
    run_bridge_parsed(
      bridge,
      ["parse-stdin", "--kind", "mbt", "--path", "inline.mbt"],
      Some("pub fn add(a : Int, b : Int) -> Int { a + b }\n"),
    ) {
    Ok(v) => v
    Err(e) => return Err(e)
  }
  if good.has_error ||
    good.declarations.is_empty() ||
    good.declarations[0].name != "add" {
    return Err("stdin valid parse mismatch")
  }
  let bad = match
    run_bridge_parsed(
      bridge,
      ["parse-stdin", "--kind", "mbt"],
      Some("pub fn broken( -> ??? {\n"),
    ) {
    Ok(v) => v
    Err(e) => return Err(e)
  }
  if !bad.has_error || bad.error_count < 1 {
    return Err("stdin syntax error was not reported")
  }
  println("PASS stdin & syntax error detection")
  Ok(())
}

///|
fn test_real_moonbit_files(
  bridge : String,
  repo_root : String,
) -> Result[Unit, String] {
  let candidates : Array[(String, @syn.FileKind)] = [
    ("tools/vendor/parser/top.mbt", Mbt),
    ("tools/vendor/parser/pkg.generated.mbti", Mbti),
    ("tools/vendor/parser/moon.pkg", MoonPkg),
    ("tools/vendor/parser/mbti_ast/pkg.generated.mbti", Mbti),
    ("tools/vendor/parser/mbti_parser/pkg.generated.mbti", Mbti),
    ("libs/syntax/types.mbt", Mbt),
    ("libs/syntax/pkg.generated.mbti", Mbti),
    ("libs/syntax/moon.pkg", MoonPkg),
    ("libs/toolchain/lock.mbt", Mbt),
    ("libs/toolchain/pkg.generated.mbti", Mbti),
  ]
  let mut checked = 0
  for pair in candidates {
    let full = path_join(repo_root, pair.0)
    if !@fs.path_exists(full) {
      continue
    }
    let out = match run_bridge_parsed(bridge, ["parse", full], None) {
      Ok(v) => v
      Err(e) => return Err(pair.0 + ": " + e)
    }
    if out.file_kind != pair.1 || out.has_error {
      return Err("parse error or file_kind mismatch in " + pair.0)
    }
    checked = checked + 1
  }
  if checked < 5 {
    return Err("expected >=5 real MoonBit files, checked " + checked.to_string())
  }
  println("PASS real MoonBit files (" + checked.to_string() + " files, 0 errors)")
  Ok(())
}

///|
fn test_determinism(bridge : String, fixtures : String) -> Result[Unit, String] {
  let sample = path_join(fixtures, "sample.mbt")
  let a = run_proc([bridge, "parse", sample], "", None)
  let b = run_proc([bridge, "parse", sample], "", None)
  if a.exit_code != 0 || b.exit_code != 0 || a.stdout != b.stdout {
    return Err("bridge output is not byte-identical across runs")
  }
  println("PASS byte-identical determinism")
  Ok(())
}

///|
fn test_p1_11_hardening(bridge : String) -> Result[Unit, String] {
  // 1. Oversized stdin rejected with exit 4 and empty stdout
  let big_stdin = "pub fn f() -> Int { 1 }\n// " + repeat_str("a", 100) + "\n"
  let r_stdin = run_proc(
    [bridge, "parse-stdin", "--kind", "mbt", "--max-bytes", "64"],
    "",
    Some(big_stdin),
  )
  if r_stdin.exit_code != 4 ||
    !r_stdin.stderr.contains("exceeds maximum supported size") ||
    !r_stdin.stdout.is_empty() {
    return Err(
      "P1-11 oversized stdin mismatch exit=" +
      r_stdin.exit_code.to_string() +
      " stderr=" +
      r_stdin.stderr,
    )
  }

  let td = match host_mkdtemp("mbt-syn-p1-11-") {
    Some(d) => d
    None => return Err("mkdtemp failed for P1-11")
  }
  // 2. Oversized regular file rejected before allocation
  let big_file = path_join(td, "over_cap.mbt")
  @fs.write_string_to_file(big_file, repeat_str("pub fn f() -> Int { 1 }\n", 20)) catch {
    _ => {
      host_rm_rf(td)
      return Err("failed writing over_cap.mbt")
    }
  }
  let r_file = run_proc(
    [bridge, "parse", big_file, "--max-bytes", "64"],
    "",
    None,
  )
  if r_file.exit_code != 4 ||
    !r_file.stderr.contains("exceeds maximum supported size") {
    host_rm_rf(td)
    return Err("P1-11 oversized file mismatch exit=" + r_file.exit_code.to_string())
  }

  // 3. >4 GiB sparse file (> UINT32_MAX, 0 disk blocks) rejected with exit 4
  let sparse_file = path_join(td, "over_4gib.mbt")
  let over_4gib : Int64 = (1L << 32) + 4096L
  if !host_make_sparse(sparse_file, over_4gib) {
    host_rm_rf(td)
    return Err("failed creating sparse file")
  }
  let r_sparse = run_proc([bridge, "parse", sparse_file], "", None)
  if r_sparse.exit_code != 4 ||
    !r_sparse.stderr.contains("exceeds maximum supported size") {
    host_rm_rf(td)
    return Err(
      "P1-11 >4GiB sparse file mismatch exit=" +
      r_sparse.exit_code.to_string() +
      " stderr=" +
      r_sparse.stderr,
    )
  }

  // 4. Directory passed to parse rejected cleanly
  let r_dir = run_proc([bridge, "parse", td], "", None)
  host_rm_rf(td)
  if r_dir.exit_code == 0 || !r_dir.stderr.contains("is a directory") {
    return Err("P1-11 directory parse was not rejected cleanly")
  }

  // 5. Missing file rejected cleanly
  let r_miss = run_proc(
    [bridge, "parse", "/nonexistent/does_not_exist_12345.mbt"],
    "",
    None,
  )
  if r_miss.exit_code == 0 {
    return Err("P1-11 missing file returned exit 0")
  }

  // 6. Invalid --max-bytes values rejected with exit 2
  let bad_caps = ["0", "-1", "4294967295", "99999999999", "notanumber"]
  for cap in bad_caps {
    let r_bad = run_proc(
      [bridge, "parse-stdin", "--max-bytes", cap],
      "",
      Some(""),
    )
    if r_bad.exit_code != 2 {
      return Err(
        "P1-11 bad --max-bytes " +
        cap +
        " returned exit " +
        r_bad.exit_code.to_string(),
      )
    }
  }
  println("PASS P1-11 bounds/32-bit-limit/error-input hardening")
  Ok(())
}

///|
fn run_test_bridge(repo_root : String, bridge : String) -> Int {
  let fixtures = path_join(repo_root, "libs/syntax/fixtures")
  let checks : Array[() -> Result[Unit, String]] = [
    fn() { test_sample_mbt(bridge, fixtures) },
    fn() { test_sample_mbti(bridge, fixtures) },
    fn() { test_sample_moon_pkg(bridge, fixtures) },
    fn() { test_sample_mbtp(bridge, fixtures) },
    fn() { test_stdin_and_errors(bridge) },
    fn() { test_real_moonbit_files(bridge, repo_root) },
    fn() { test_determinism(bridge, fixtures) },
    fn() { test_p1_11_hardening(bridge) },
  ]
  for chk in checks {
    match chk() {
      Ok(_) => ()
      Err(msg) => {
        println("FAIL test-bridge: " + msg)
        return 1
      }
    }
  }
  println("ALL TREE-SITTER BRIDGE TESTS PASSED (8/8 suites)")
  0
}

///|
fn run_id_cli(id_dir : String, args : Array[String]) -> Result[String, String] {
  let argv : Array[String] = [
    "moon",
    "run",
    "--frozen",
    "--target",
    "native",
    "cli",
    "--",
  ]
  for a in args {
    argv.push(a)
  }
  let res = run_proc(argv, id_dir, None)
  if res.exit_code != 0 {
    return Err(
      "identity cli failed exit=" +
      res.exit_code.to_string() +
      " stderr=" +
      res.stderr,
    )
  }
  Ok(res.stdout.trim().to_owned())
}

///|
fn collect_mbt_family_files(
  root : String,
  rel_prefix : String,
  out : Array[String],
) -> Unit {
  let cur_dir = if rel_prefix.is_empty() {
    root
  } else {
    path_join(root, rel_prefix)
  }
  let entries = @fs.read_dir(cur_dir) catch { _ => return }
  let sorted : Array[String] = []
  for e in entries {
    sorted.push(e)
  }
  sorted.sort()
  for name in sorted {
    if name == "_build" || name == ".mooncakes" || name == ".git" {
      continue
    }
    let rel = if rel_prefix.is_empty() { name } else { rel_prefix + "/" + name }
    let full = path_join(root, rel)
    let is_d = @fs.is_dir(full) catch { _ => false }
    if is_d {
      collect_mbt_family_files(root, rel, out)
    } else if name.has_suffix(".mbt") ||
      name.has_suffix(".mbti") ||
      name.has_suffix(".mbtp") ||
      name == "moon.pkg" {
      out.push(full)
    }
  }
}

///|
fn moon_info_and_digests(
  bridge : String,
  id_dir : String,
  repo_dir : String,
) -> Result[(Bytes, String, String), String] {
  let inf = run_proc(["moon", "info", "--frozen"], repo_dir, None)
  if inf.exit_code != 0 {
    return Err("moon info --frozen failed: " + inf.stderr)
  }
  let auth_mbt = path_join(repo_dir, "packages/auth/auth.mbt")
  let auth_mbti = path_join(repo_dir, "packages/auth/pkg.generated.mbti")
  let ex = match run_bridge_parsed(bridge, ["parse", auth_mbt], None) {
    Ok(v) => v
    Err(e) => return Err(e)
  }
  if ex.has_error {
    return Err("parse error in mutated auth.mbt")
  }
  let mut verify_decl : @syn.DeclInfo? = None
  for d in ex.declarations {
    if d.name == "verify" {
      verify_decl = Some(d)
      break
    }
  }
  let vd = match verify_decl {
    Some(d) => d
    None => return Err("verify declaration not found in auth.mbt")
  }
  let body_txt = match vd.body_text {
    Some(b) => b
    None => return Err("verify has no body_text")
  }
  let tmp_fn = path_join(repo_dir, "_verify_fn.mbt")
  @fs.write_string_to_file(tmp_fn, vd.signature_text + " " + body_txt + "\n") catch {
    _ => return Err("failed writing _verify_fn.mbt")
  }
  let pkg_if = match run_id_cli(id_dir, ["pkg-interface-digest", auth_mbti]) {
    Ok(v) => v
    Err(e) => return Err(e)
  }
  let fn_body = match run_id_cli(id_dir, ["body-digest", tmp_fn]) {
    Ok(v) => v
    Err(e) => return Err(e)
  }
  let mbti_bytes = @fs.read_file_to_bytes(auth_mbti) catch {
    _ => return Err("failed reading auth pkg.generated.mbti")
  }
  Ok((mbti_bytes, pkg_if, fn_body))
}

///|
fn run_verify_m1(repo_root : String, bridge : String) -> Int {
  let id_dir = path_join(repo_root, "libs/identity")
  let ledgerflow = path_join(repo_root, "beta-app/ledgerflow")

  // 1. toolchain-digest cross-check
  let lock_path = path_join(repo_root, "toolchain.lock")
  let lock_bytes = @fs.read_file_to_bytes(lock_path) catch {
    _ => {
      println("FAIL verify-m1: cannot read " + lock_path)
      return 1
    }
  }
  let expected_tc = "tc:sha256:" +
    @crypto.bytes_to_hex_string(@crypto.sha256(lock_bytes))
  let got_tc = match run_id_cli(id_dir, ["toolchain-digest", lock_path]) {
    Ok(v) => v
    Err(e) => {
      println("FAIL verify-m1: " + e)
      return 1
    }
  }
  if got_tc != expected_tc {
    println(
      "FAIL verify-m1: toolchain-digest mismatch got=" +
      got_tc +
      " expected=" +
      expected_tc,
    )
    return 1
  }
  println("PASS toolchain-digest cross-check: " + got_tc)

  // 2. M1 JSON corpus CLI (36/36)
  let corpus_path = path_join(id_dir, "corpus/m1_mutation_corpus.json")
  let corpus_raw = match run_id_cli(id_dir, ["verify-corpus", corpus_path]) {
    Ok(v) => v
    Err(e) => {
      println("FAIL verify-m1: " + e)
      return 1
    }
  }
  let corpus_json = @json.parse(corpus_raw) catch {
    err => {
      println("FAIL verify-m1: invalid corpus JSON: " + err.to_string())
      return 1
    }
  }
  guard corpus_json is Object(cm) else {
    println("FAIL verify-m1: expected JSON object from verify-corpus")
    return 1
  }
  let status_ok = match cm.get("status") {
    Some(String("M1_GATE_PASS")) => true
    _ => false
  }
  let total_n = match cm.get("total") {
    Some(Number(n, ..)) => n.to_int()
    _ => -1
  }
  let passed_n = match cm.get("passed") {
    Some(Number(n, ..)) => n.to_int()
    _ => -1
  }
  let failed_n = match cm.get("failed") {
    Some(Number(n, ..)) => n.to_int()
    _ => -1
  }
  if !status_ok || failed_n != 0 || passed_n != total_n || total_n != 36 {
    println("FAIL verify-m1: unexpected corpus output: " + corpus_raw)
    return 1
  }
  println(
    "PASS MoonBit CLI M1 JSON corpus: " +
    passed_n.to_string() +
    "/" +
    total_n.to_string() +
    " (M1_GATE_PASS)",
  )

  // 3. P1-07 CLI interpolation alpha-rename invariance
  let p107_dir = match host_mkdtemp("mbt-m1-p107-") {
    Some(d) => d
    None => {
      println("FAIL verify-m1: mkdtemp failed")
      return 1
    }
  }
  let f1 = path_join(p107_dir, "f1.mbt")
  let f2 = path_join(p107_dir, "f2.mbt")
  let f3 = path_join(p107_dir, "f3.mbt")
  @fs.write_string_to_file(
    f1,
    "pub fn fmt(name : String) -> String {\n  \"hello \\{name}!\"\n}\n",
  ) catch {
    _ => {
      host_rm_rf(p107_dir)
      println("FAIL verify-m1: write f1 failed")
      return 1
    }
  }
  @fs.write_string_to_file(
    f2,
    "pub fn fmt(user : String) -> String {\n  \"hello \\{user}!\"\n}\n",
  ) catch {
    _ => {
      host_rm_rf(p107_dir)
      println("FAIL verify-m1: write f2 failed")
      return 1
    }
  }
  @fs.write_string_to_file(
    f3,
    "pub fn fmt(user : String) -> String {\n  \"bye \\{user}!\"\n}\n",
  ) catch {
    _ => {
      host_rm_rf(p107_dir)
      println("FAIL verify-m1: write f3 failed")
      return 1
    }
  }
  let d1 = run_id_cli(id_dir, ["body-digest", f1])
  let d2 = run_id_cli(id_dir, ["body-digest", f2])
  let d3 = run_id_cli(id_dir, ["body-digest", f3])
  host_rm_rf(p107_dir)
  match (d1, d2, d3) {
    (Ok(v1), Ok(v2), Ok(v3)) => {
      if v1 != v2 || v1 == v3 {
        println("FAIL verify-m1: P1-07 interpolation invariance failed")
        return 1
      }
      println("PASS P1-07/C14 CLI interpolation alpha-rename invariance (" + v1 + ")")
    }
    _ => {
      println("FAIL verify-m1: P1-07 body-digest invocation failed")
      return 1
    }
  }

  // 4. Tree-sitter bridge on beta-app/ledgerflow
  let beta_files : Array[String] = []
  collect_mbt_family_files(ledgerflow, "", beta_files)
  if beta_files.length() < 12 {
    println(
      "FAIL verify-m1: expected >=12 files in beta-app/ledgerflow, got " +
      beta_files.length().to_string(),
    )
    return 1
  }
  let mut total_decls = 0
  for bf in beta_files {
    let ex = match run_bridge_parsed(bridge, ["parse", bf], None) {
      Ok(v) => v
      Err(e) => {
        println("FAIL verify-m1: " + bf + ": " + e)
        return 1
      }
    }
    if ex.has_error {
      println("FAIL verify-m1: parse error in " + bf)
      return 1
    }
    total_decls = total_decls + ex.declarations.length()
  }
  println(
    "PASS tree-sitter bridge on beta-app/ledgerflow: " +
    beta_files.length().to_string() +
    " files, " +
    total_decls.to_string() +
    " decls, 0 errors",
  )

  // 5. Live beta-app/ledgerflow mutations in private temp copy
  let scratch_parent = match host_mkdtemp("mbt-m1-ledgerflow-") {
    Some(d) => d
    None => {
      println("FAIL verify-m1: mkdtemp failed for ledgerflow")
      return 1
    }
  }
  let scratch = path_join(scratch_parent, "ledgerflow")
  if !host_copy_tree(ledgerflow, scratch) {
    host_rm_rf(scratch_parent)
    println("FAIL verify-m1: copy_tree failed for ledgerflow")
    return 1
  }
  let mut_rc = run_live_ledgerflow_mutations(bridge, id_dir, scratch)
  host_rm_rf(scratch_parent)
  if mut_rc != 0 {
    return mut_rc
  }
  println("ALL END-TO-END M1 ACCEPTANCE GATE CHECKS PASSED (5/5 suites)")
  0
}

///|
fn run_live_ledgerflow_mutations(
  bridge : String,
  id_dir : String,
  scratch : String,
) -> Int {
  let auth_mbt = path_join(scratch, "packages/auth/auth.mbt")
  let orig_bytes = @fs.read_file_to_bytes(auth_mbt) catch {
    _ => {
      println("FAIL verify-m1: cannot read auth.mbt")
      return 1
    }
  }
  let orig_src = @utf8.decode_lossy(orig_bytes)

  let (mbti_base, if_base, body_base) = match
    moon_info_and_digests(bridge, id_dir, scratch) {
    Ok(v) => v
    Err(e) => {
      println("FAIL verify-m1 baseline: " + e)
      return 1
    }
  }

  let ex_base = match run_bridge_parsed(bridge, ["parse", auth_mbt], None) {
    Ok(v) => v
    Err(e) => {
      println("FAIL verify-m1 parse base: " + e)
      return 1
    }
  }
  let mut vdecl : @syn.DeclInfo? = None
  for d in ex_base.declarations {
    if d.name == "verify" {
      vdecl = Some(d)
      break
    }
  }
  let vd = match vdecl {
    Some(d) => d
    None => {
      println("FAIL verify-m1: verify not found")
      return 1
    }
  }
  let (orig_body, bspan) = match (vd.body_text, vd.body_span) {
    (Some(bt), Some(bs)) => (bt, bs)
    _ => {
      println("FAIL verify-m1: verify missing body_text/body_span")
      return 1
    }
  }

  // Mutation 1: cosmetic comment inside verify(...)
  let commented_body = replace_first_brace(
    orig_body,
    "\n  // M1 cosmetic comment\n",
  )
  let cos_bytes = splice_bytes(
    orig_bytes,
    bspan.start_byte,
    bspan.end_byte,
    @utf8.encode(commented_body),
  )
  @fs.write_bytes_to_file(auth_mbt, cos_bytes) catch {
    _ => {
      println("FAIL verify-m1: write mutation 1 failed")
      return 1
    }
  }
  let (mbti_cos, if_cos, body_cos) = match
    moon_info_and_digests(bridge, id_dir, scratch) {
    Ok(v) => v
    Err(e) => {
      println("FAIL verify-m1 mutation 1: " + e)
      return 1
    }
  }
  if mbti_cos != mbti_base || if_cos != if_base || body_cos != body_base {
    println("FAIL verify-m1 mutation 1: cosmetic edit changed digests")
    return 1
  }
  println(
    "PASS live ledgerflow mutation 1 (cosmetic/comment): .mbti, InterfaceDigest, BodyDigest ALL identical",
  )

  // Mutation 2: body-only logic change inside verify(...)
  let logic_body = replace_first_brace(
    orig_body,
    "\n  let _m1_probe = 1 + 1\n  ignore(_m1_probe)\n",
  )
  let log_bytes = splice_bytes(
    orig_bytes,
    bspan.start_byte,
    bspan.end_byte,
    @utf8.encode(logic_body),
  )
  @fs.write_bytes_to_file(auth_mbt, log_bytes) catch {
    _ => {
      println("FAIL verify-m1: write mutation 2 failed")
      return 1
    }
  }
  let (mbti_log, if_log, body_log) = match
    moon_info_and_digests(bridge, id_dir, scratch) {
    Ok(v) => v
    Err(e) => {
      println("FAIL verify-m1 mutation 2: " + e)
      return 1
    }
  }
  if mbti_log != mbti_base || if_log != if_base || body_log == body_base {
    println("FAIL verify-m1 mutation 2: body logic edit digest mismatch")
    return 1
  }
  println(
    "PASS live ledgerflow mutation 2 (body logic edit): .mbti & InterfaceDigest identical, BodyDigest changed",
  )

  // Mutation 3: trait impl addition (coherence change)
  @fs.write_string_to_file(
    auth_mbt,
    orig_src +
    "\n///|\npub impl Hash for Token with fn hash_combine(self, hasher) {\n  hasher.combine(self.raw)\n}\n",
  ) catch {
    _ => {
      println("FAIL verify-m1: write mutation 3 failed")
      return 1
    }
  }
  let (mbti_impl, if_impl, _) = match
    moon_info_and_digests(bridge, id_dir, scratch) {
    Ok(v) => v
    Err(e) => {
      println("FAIL verify-m1 mutation 3: " + e)
      return 1
    }
  }
  if mbti_impl == mbti_base || if_impl == if_base {
    println("FAIL verify-m1 mutation 3: trait impl failed to change interface")
    return 1
  }
  println(
    "PASS live ledgerflow mutation 3 (trait impl added): .mbti & InterfaceDigest changed",
  )

  // Mutation 4: public API addition
  @fs.write_string_to_file(
    auth_mbt,
    orig_src +
    "\n///|\npub fn verify_strict_v2(token : Token) -> Bool {\n  token.raw.length() > 0\n}\n",
  ) catch {
    _ => {
      println("FAIL verify-m1: write mutation 4 failed")
      return 1
    }
  }
  let (mbti_pub, if_pub, _) = match
    moon_info_and_digests(bridge, id_dir, scratch) {
    Ok(v) => v
    Err(e) => {
      println("FAIL verify-m1 mutation 4: " + e)
      return 1
    }
  }
  if mbti_pub == mbti_base || if_pub == if_base {
    println("FAIL verify-m1 mutation 4: public API failed to change interface")
    return 1
  }
  println(
    "PASS live ledgerflow mutation 4 (public API change): .mbti & InterfaceDigest changed",
  )
  0
}

///|
fn print_usage() -> Unit {
  println(
    "Usage: syntax-cli <test-bridge|verify-m1|all> [--repo DIR] [--bridge PATH]",
  )
}

///|
fn main {
  let args = @env.args()
  if args.length() < 2 {
    print_usage()
    @env.exit(2)
  }
  let mut subcmd = ""
  let mut repo_opt : String? = None
  let mut bridge_opt : String? = None
  let mut i = 1
  while i < args.length() {
    let a = args[i]
    if a == "--repo" && i + 1 < args.length() {
      repo_opt = Some(args[i + 1])
      i = i + 2
    } else if a == "--bridge" && i + 1 < args.length() {
      bridge_opt = Some(args[i + 1])
      i = i + 2
    } else if a == "-h" || a == "--help" {
      print_usage()
      @env.exit(0)
    } else if subcmd.is_empty() {
      subcmd = a
      i = i + 1
    } else {
      i = i + 1
    }
  }
  if subcmd.is_empty() {
    print_usage()
    @env.exit(2)
  }
  if !host_is_native() {
    println("ERROR: syntax-cli requires native target")
    @env.exit(1)
  }
  let repo_root = match repo_opt {
    Some(r) => host_realpath(r)
    None =>
      match find_repo_root(".") {
        Some(r) => r
        None => {
          println("ERROR: could not locate repository root (toolchain.lock)")
          @env.exit(1)
          ""
        }
      }
  }
  let bridge = match resolve_bridge_binary(repo_root, bridge_opt) {
    Some(b) => b
    None => {
      println(
        "ERROR: could not locate executable mbt-ts-bridge or mbt-ts-bridge-asan",
      )
      @env.exit(1)
      ""
    }
  }
  let rc = match subcmd {
    "test-bridge" => run_test_bridge(repo_root, bridge)
    "verify-m1" => run_verify_m1(repo_root, bridge)
    "all" => {
      let r1 = run_test_bridge(repo_root, bridge)
      if r1 != 0 {
        r1
      } else {
        run_verify_m1(repo_root, bridge)
      }
    }
    _ => {
      println("ERROR: unknown subcommand: " + subcmd)
      print_usage()
      2
    }
  }
  @env.exit(rc)
}
