///| Comprehensive unit tests for `hoskinson/agentic_identity`:
/// - FIPS 180-4 UTF-8 SHA-256 vectors + exact `toolchain.lock` digest
/// - All 9 Sec 5 identifiers + `SymbolHandle` + `LogicalIdRegistry` rename continuity
/// - Alpha-normalization edge cases (nested blocks, shadowing, `for`, `match`, closures, struct punning, labeled args)
/// - `ClosureDigest` stability and Sec 5 invalidation classifier

///|
test "sha256 FIPS 180-4 UTF-8 vectors" {
  assert_eq(
    @agentic_identity.sha256_utf8_hex(""),
    "e3b0c44298fc1c149afbf4c8996fb92427ae41e4649b934ca495991b7852b855",
  )
  assert_eq(
    @agentic_identity.sha256_utf8_hex("a"),
    "ca978112ca1bbdcafac231b39a23dc4da786eff8147c4e72b9807785afee48bb",
  )
  assert_eq(
    @agentic_identity.sha256_utf8_hex("abc"),
    "ba7816bf8f01cfea414140de5dae2223b00361a396177a9cb410ff61f20015ad",
  )
  assert_true(@agentic_identity.is_valid_sha256_hex(@agentic_identity.sha256_utf8_hex("moonbit-agentic-platform")))
  assert_false(@agentic_identity.is_valid_sha256_hex("short"))
  assert_false(
    @agentic_identity.is_valid_sha256_hex(
      "BA7816BF8F01CFEA414140DE5DAE2223B00361A396177A9CB410FF61F20015AD",
    ),
  )
}

///|
test "exact repository toolchain.lock ToolchainDigest match" {
  let lock_content =
    #|# Canonical pinned toolchain lock for MoonBit Agentic Platform
    #|# ToolchainDigest = "tc:sha256:" + sha256(exact bytes of this file)
    #|
    #|[moonbit]
    #|arch = "linux-aarch64"
    #|core = "1.0.0-rc1+3c0520448"
    #|moon = "0.1.20261126 (ccd306a 2026-11-26)"
    #|moonc = "v1.0.0-rc1+3c0520448 (2026-11-26)"
    #|moonrun = "0.1.20261126 (ccd306a 2026-11-26)"
    #|toolchain = "1.0.0-rc1+3c0520448"
    #|x = "0.5.9"
    #|x_checksum = "410bc5f928d84944c11a2f9be22070d1785fb65e5b80917ba92b2e67c910ce86"
    #|
    #|[verification]
    #|solvers = []
    #|why3 = "1.7.2"
    #|
    #|[syntax]
    #|moonbit_agent_guide = "7fc203dfb9d0926c1b7d36ff02527cfdf4c8e442"
    #|moonbit_parser = "d7972eacc35bf9fa6eeaa0d0135096b17227270a"
    #|tree_sitter_cli = "0.26.9"
    #|tree_sitter_moonbit = "dd8c9ebab659cf5cd039342704e42aca88b2b34a"
    #|
    #|[platform]
    #|bubblewrap = "0.13.1"
    #|clang = "23.1.3"
    #|fact_extractor = "0.1.0"
    #|fact_schema = "moonbit-source-facts/1"
    #|graphify = "0.9.121"
    #|node = "26.13.1"
    #|python = "3.14.8"
    #|quint = "0.34.0"
    #|sqlite3 = "3.54.0"
    #|
  let tc = @agentic_identity.compute_toolchain_digest(lock_content)
  assert_eq(
    tc.to_string(),
    "tc:sha256:4c7b95c28c3b9dfe5e652470d93a2200485d2b70b56f278c61e6af34ea66fdeb",
  )
}

///|
test "all 9 identifier types parse and round-trip" {
  let lid = @agentic_identity.LogicalDefId::make("ledgerflow/auth", "fn", "verify")
  assert_eq(lid.to_string(), "def:ledgerflow/auth/fn/verify")
  assert_eq(lid.pkg(), "ledgerflow/auth")
  assert_eq(lid.kind(), "fn")
  assert_eq(lid.stable_id(), "verify")
  assert_eq(@agentic_identity.LogicalDefId::parse(lid.to_string()), Some(lid))
  assert_eq(@agentic_identity.LogicalDefId::parse("bad:id"), None)

  let ifd = @agentic_identity.compute_interface_digest("pub fn verify(String) -> Bool")
  assert_eq(@agentic_identity.InterfaceDigest::parse(ifd.to_string()), Some(ifd))
  assert_eq(@agentic_identity.InterfaceDigest::parse("if:sha256:short"), None)

  let bd = @agentic_identity.compute_body_digest("pub fn verify(s : String) -> Bool { s.length() > 0 }")
  assert_eq(@agentic_identity.BodyDigest::parse(bd.to_string()), Some(bd))

  let handle : @agentic_identity.SymbolHandle = { logical: lid, interface: ifd, body: bd }
  let cl = @agentic_identity.compute_closure_digest(handle, [])
  assert_eq(@agentic_identity.ClosureDigest::parse(cl.to_string()), Some(cl))

  let rev = @agentic_identity.RevisionId::from_git_sha("abcdef0123456789")
  assert_eq(@agentic_identity.RevisionId::parse(rev.to_string()), Some(rev))
  assert_eq(rev.git_sha(), "abcdef0123456789")
  assert_eq(@agentic_identity.RevisionId::parse("rev:xyz"), None)

  let ev = @agentic_identity.compute_evidence_id("{\"schema\":\"moonbit-evidence/1\"}")
  assert_eq(@agentic_identity.EvidenceId::parse(ev.to_string()), Some(ev))

  let cp = @agentic_identity.compute_context_pack_id("{\"schema\":\"moonbit-context-pack/1\"}")
  assert_eq(@agentic_identity.ContextPackId::parse(cp.to_string()), Some(cp))

  let man = @agentic_identity.compute_manifest_digest("{\"schema\":\"moonbit-graph-manifest/1\"}")
  assert_eq(@agentic_identity.ManifestDigest::parse(man.to_string()), Some(man))
}

///|
test "LogicalIdRegistry preserves id across Rename and allocates fresh id on raw replace" {
  let reg = @agentic_identity.LogicalIdRegistry::new()
  let id1 = reg.get_or_assign("ledgerflow/auth", "fn", "normalize_subject")
  let renamed = reg.record_rename(
    "ledgerflow/auth", "fn", "normalize_subject", "canonicalize_subject",
  )
  assert_eq(renamed, Some(id1))
  let lookup = reg.get_or_assign("ledgerflow/auth", "fn", "canonicalize_subject")
  assert_eq(lookup, id1)

  let fresh = reg.record_unlinked_replace(
    "ledgerflow/auth", "fn", "canonicalize_subject", "clean_subject",
  )
  assert_not_eq(fresh, id1)
}

///|
test "alpha-normalizer handles shadowing, loops, match, closures, and nominal preservation" {
  // 1. Nested scope + shadowing + self-referencing let `let x = x + 1`
  let a =
    #|pub fn shadow(x : Int) -> Int {
    #|  let x = x + 1
    #|  {
    #|    let y = x * 2
    #|    y + x
    #|  }
    #|}
  let b =
    #|pub fn shadow(val : Int) -> Int {
    #|  let val = val + 1
    #|  {
    #|    let tmp = val * 2
    #|    tmp + val
    #|  }
    #|}
  assert_eq(@agentic_identity.canonicalize_body(a), @agentic_identity.canonicalize_body(b))
  assert_eq(@agentic_identity.compute_body_digest(a), @agentic_identity.compute_body_digest(b))

  // 2. For loop + match arm pattern alpha renaming
  let loop1 =
    #|pub fn sum_opts(xs : Array[Int?]) -> Int {
    #|  let mut acc = 0
    #|  for item in xs {
    #|    match item {
    #|      Some(v) => acc = acc + v
    #|      None => ()
    #|    }
    #|  }
    #|  acc
    #|}
  let loop2 =
    #|pub fn sum_opts(items : Array[Int?]) -> Int {
    #|  let mut total = 0
    #|  for elem in items {
    #|    match elem {
    #|      Some(n) => total = total + n
    #|      None => ()
    #|    }
    #|  }
    #|  total
    #|}
  assert_eq(@agentic_identity.compute_body_digest(loop1), @agentic_identity.compute_body_digest(loop2))

  // 3. Closure + arrow function alpha renaming
  let clos1 =
    #|pub fn map_inc(xs : Array[Int]) -> Array[Int] {
    #|  xs.map(fn(x) { x + 1 })
    #|}
  let clos2 =
    #|pub fn map_inc(arr : Array[Int]) -> Array[Int] {
    #|  arr.map(fn(n) { n + 1 })
    #|}
  assert_eq(@agentic_identity.compute_body_digest(clos1), @agentic_identity.compute_body_digest(clos2))

  // 4. Labeled argument punning `f(x~)` vs `f(x=y)`
  let pun1 =
    #|pub fn call_labeled(x : Int) -> Int {
    #|  helper(x~)
    #|}
  let pun2 =
    #|pub fn call_labeled(amount : Int) -> Int {
    #|  helper(x=amount)
    #|}
  assert_eq(@agentic_identity.compute_body_digest(pun1), @agentic_identity.compute_body_digest(pun2))

  // 5. Changing label name MUST change BodyDigest!
  let diff_label =
    #|pub fn call_labeled(amount : Int) -> Int {
    #|  helper(y=amount)
    #|}
  assert_not_eq(@agentic_identity.compute_body_digest(pun1), @agentic_identity.compute_body_digest(diff_label))

  // 6. Changing nominal constructor Some -> Ok MUST change BodyDigest!
  let nom1 = "pub fn wrap(x : Int) -> Int? { Some(x) }"
  let nom2 = "pub fn wrap(x : Int) -> Result[Int, Unit] { Ok(x) }"
  assert_not_eq(@agentic_identity.compute_body_digest(nom1), @agentic_identity.compute_body_digest(nom2))
}

///|
test "P1-07/C14: string interpolation alpha-normalizes bound expressions and preserves literal text" {
  // Exact C14 repro: single-parameter function interpolating its parameter
  let f1 =
    #|pub fn render_user(name : String) -> String {
    #|  "user:\{name}"
    #|}
  let f2 =
    #|pub fn render_user(subject : String) -> String {
    #|  "user:\{subject}"
    #|}
  assert_eq(@agentic_identity.canonicalize_body(f1), @agentic_identity.canonicalize_body(f2))
  assert_eq(@agentic_identity.compute_body_digest(f1), @agentic_identity.compute_body_digest(f2))

  // Changing literal text MUST change BodyDigest!
  let f_lit =
    #|pub fn render_user(name : String) -> String {
    #|  "account:\{name}"
    #|}
  assert_not_eq(@agentic_identity.compute_body_digest(f1), @agentic_identity.compute_body_digest(f_lit))

  // Complex expressions + member access + multiple interpolations + let bindings
  let c1 =
    #|pub fn fmt_entry(acct : Account, amt : Int) -> String {
    #|  let label = "tx:\{acct.id}=\{(amt + 1).to_string()}"
    #|  "ok:\{label}"
    #|}
  let c2 =
    #|pub fn fmt_entry(target : Account, delta : Int) -> String {
    #|  let msg = "tx:\{target.id}=\{(delta + 1).to_string()}"
    #|  "ok:\{msg}"
    #|}
  assert_eq(@agentic_identity.compute_body_digest(c1), @agentic_identity.compute_body_digest(c2))

  // Changing member field `.id` -> `.code` inside interpolation MUST change BodyDigest!
  let c_field =
    #|pub fn fmt_entry(acct : Account, amt : Int) -> String {
    #|  let label = "tx:\{acct.code}=\{(amt + 1).to_string()}"
    #|  "ok:\{label}"
    #|}
  assert_not_eq(@agentic_identity.compute_body_digest(c1), @agentic_identity.compute_body_digest(c_field))

  // Escaped `\\{name}` is literal text (NOT interpolation): renaming `name` does NOT rewrite literal!
  let esc1 =
    #|pub fn literal_braces(name : String) -> String {
    #|  ignore(name)
    #|  "raw:\\{name}"
    #|}
  let esc2 =
    #|pub fn literal_braces(other : String) -> String {
    #|  ignore(other)
    #|  "raw:\\{name}"
    #|}
  let esc_diff =
    #|pub fn literal_braces(other : String) -> String {
    #|  ignore(other)
    #|  "raw:\\{other}"
    #|}
  assert_eq(@agentic_identity.compute_body_digest(esc1), @agentic_identity.compute_body_digest(esc2))
  assert_not_eq(@agentic_identity.compute_body_digest(esc1), @agentic_identity.compute_body_digest(esc_diff))

  // Multiline `$|` interpolation alpha-normalizes local variable too
  let ml1 =
    #|pub fn banner(user : String) -> String {
    #|  $|hello \{user}!
    #|}
  let ml2 =
    #|pub fn banner(actor : String) -> String {
    #|  $|hello \{actor}!
    #|}
  assert_eq(@agentic_identity.compute_body_digest(ml1), @agentic_identity.compute_body_digest(ml2))
}

///|
test "ClosureDigest is order-independent and sensitive to transitive body edits" {
  let id_auth = @agentic_identity.LogicalDefId::make("ledgerflow/auth", "fn", "verify")
  let id_clk = @agentic_identity.LogicalDefId::make("ledgerflow/clock", "fn", "now_ms")
  let id_codec = @agentic_identity.LogicalDefId::make("ledgerflow/codec", "fn", "parse")

  let h_auth : @agentic_identity.SymbolHandle = {
    logical: id_auth,
    interface: @agentic_identity.compute_interface_digest("pub fn verify(String) -> Bool"),
    body: @agentic_identity.compute_body_digest("pub fn verify(t : String) -> Bool { t.length() > 0 }"),
  }
  let dep_clk : @agentic_identity.DepDigestEntry = {
    logical: id_clk,
    interface: @agentic_identity.compute_interface_digest("pub fn now_ms() -> Int64"),
    body: @agentic_identity.compute_body_digest("pub fn now_ms() -> Int64 { 100L }"),
  }
  let dep_codec : @agentic_identity.DepDigestEntry = {
    logical: id_codec,
    interface: @agentic_identity.compute_interface_digest("pub fn parse(String) -> Int"),
    body: @agentic_identity.compute_body_digest("pub fn parse(s : String) -> Int { s.length() }"),
  }

  let cl1 = @agentic_identity.compute_closure_digest(h_auth, [dep_clk, dep_codec])
  let cl2 = @agentic_identity.compute_closure_digest(h_auth, [dep_codec, dep_clk, dep_clk])
  assert_eq(cl1, cl2)

  // Body-only change in transitive dep `dep_clk` MUST change ClosureDigest!
  let dep_clk_v2 : @agentic_identity.DepDigestEntry = {
    logical: id_clk,
    interface: dep_clk.interface,
    body: @agentic_identity.compute_body_digest("pub fn now_ms() -> Int64 { 200L }"),
  }
  let cl3 = @agentic_identity.compute_closure_digest(h_auth, [dep_clk_v2, dep_codec])
  assert_not_eq(cl1, cl3)
}

///|
test "Sec 5 invalidation classifier: body-only vs interface change" {
  let id_auth = @agentic_identity.LogicalDefId::make("ledgerflow/auth", "fn", "verify")
  let id_rate = @agentic_identity.LogicalDefId::make("ledgerflow/ratelimit", "fn", "allow")
  let id_api = @agentic_identity.LogicalDefId::make("ledgerflow/api", "fn", "handle")
  let id_ledger = @agentic_identity.LogicalDefId::make("ledgerflow/ledger", "fn", "post")

  let if_auth = @agentic_identity.compute_interface_digest("pub fn verify(String) -> Bool")
  let h_auth_v1 : @agentic_identity.SymbolHandle = {
    logical: id_auth,
    interface: if_auth,
    body: @agentic_identity.compute_body_digest("pub fn verify(t : String) -> Bool { t.length() > 0 }"),
  }
  let h_auth_body_edit : @agentic_identity.SymbolHandle = {
    logical: id_auth,
    interface: if_auth,
    body: @agentic_identity.compute_body_digest("pub fn verify(t : String) -> Bool { t.length() > 3 }"),
  }
  let h_auth_if_edit : @agentic_identity.SymbolHandle = {
    logical: id_auth,
    interface: @agentic_identity.compute_interface_digest("pub fn verify(String, Int64) -> Bool"),
    body: h_auth_body_edit.body,
  }

  assert_eq(@agentic_identity.classify_change(h_auth_v1, h_auth_v1), @agentic_identity.Unchanged)
  assert_eq(@agentic_identity.classify_change(h_auth_v1, h_auth_body_edit), @agentic_identity.BodyOnly)
  assert_eq(@agentic_identity.classify_change(h_auth_v1, h_auth_if_edit), @agentic_identity.InterfaceChanged)

  let rev_deps : Map[String, Array[@agentic_identity.LogicalDefId]] = Map([])
  rev_deps.set(id_auth.to_string(), [id_rate, id_api])

  let obligations : Array[@agentic_identity.ObligationRef] = [
    { id: "test:auth_verify", closure: [id_auth] },
    { id: "test:api_e2e", closure: [id_api, id_rate, id_auth] },
    { id: "test:ledger_conservation", closure: [id_ledger] },
  ]

  let before : Map[String, @agentic_identity.SymbolHandle] = Map([])
  before.set(id_auth.to_string(), h_auth_v1)

  // Case A: Body-only edit -> ZERO dependents rechecked, ONLY covering obligations rerun!
  let after_body : Map[String, @agentic_identity.SymbolHandle] = Map([])
  after_body.set(id_auth.to_string(), h_auth_body_edit)
  let plan_body = @agentic_identity.compute_invalidation_plan(before, after_body, rev_deps, obligations)
  assert_eq(plan_body.changed_interfaces.length(), 0)
  assert_eq(plan_body.changed_bodies, [id_auth])
  assert_eq(plan_body.recheck_dependents.length(), 0)
  assert_eq(plan_body.unaffected_dependents, [id_api, id_rate])
  assert_eq(plan_body.rerun_obligations, ["test:api_e2e", "test:auth_verify"])
  assert_eq(plan_body.unaffected_obligations, ["test:ledger_conservation"])

  // Case B: Interface edit -> ALL dependents rechecked AND covering obligations rerun!
  let after_if : Map[String, @agentic_identity.SymbolHandle] = Map([])
  after_if.set(id_auth.to_string(), h_auth_if_edit)
  let plan_if = @agentic_identity.compute_invalidation_plan(before, after_if, rev_deps, obligations)
  assert_eq(plan_if.changed_interfaces, [id_auth])
  assert_eq(plan_if.recheck_dependents, [id_api, id_rate])
  assert_eq(plan_if.unaffected_dependents.length(), 0)
  assert_eq(plan_if.rerun_obligations, ["test:api_e2e", "test:auth_verify"])
  assert_eq(plan_if.unaffected_obligations, ["test:ledger_conservation"])
}
