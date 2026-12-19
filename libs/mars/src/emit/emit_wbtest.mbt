///|
/// Whitebox unit tests for `libs/mars/src/emit`:
/// - RFC 8259 JSON escaping (quotes, backslashes, control chars, Unicode)
/// - `emit_diagnostics_json` conformance to `mars-diagnostic.v1.schema.json`
/// - `emit_graph_json` conformance to `mars-graph.v1.schema.json`
/// - `emit_status_json` priority/scope counts, blockers, and `ok` release gate
/// - `emit_gate_sidecar_json` conformance to `mars-gate-sidecar.v1.schema.json`
/// - `emit_lean_scaffold` typed `USES`, `conclusion` checks (never `→ True`),
///   `witness`/`drop` non-vacuity obligations, and typed `OWED` entries

///|
fn mk_span(file : String, line : Int32, col : Int32) -> @syntax.Span {
  { file, line, col, }
}

///|
fn mk_field(key : String, args : Array[String]) -> @syntax.FieldEntry {
  {
    key,
    raw_args: args,
    raw_tokens: [],
    token_kinds: [],
    span: mk_span("sample.mars", 1, 1),
  }
}

///|
let sample_hash_a : String = "aaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaa"

///|
let sample_hash_b : String = "bbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbb"

///|
let sample_hash_c : String = "cccccccccccccccccccccccccccccccccccccccccccccccccccccccccccccccc"

///|
let sample_uuid_1 : String = "96e708c6-1190-4f00-b2f9-90f1dcf85f96"

///|
let sample_ears_1 : String = "sha256-ears-utf8-v1:a51aa484d29771291ffc32d175fc77ee086401e95f761b2f2b5fe2c608f02053"

///|
test "rfc8259 json_escape handles control chars quotes backslashes and unicode" {
  let raw = "a\"b\\c\nd\re\tf\u0008g\u000ch\u0000i\u001fj∀≤→"
  let escaped = json_escape(raw)
  assert_eq(
    escaped, "\"a\\\"b\\\\c\\nd\\re\\tf\\bg\\fh\\u0000i\\u001fj∀≤→\"",
  )
  // Round-trip via MoonBit JSON parser
  let parsed = @json.parse(escaped)
  assert_eq(parsed, Json::string(raw))
}

///|
test "emit_diagnostics_json satisfies diagnostic schema ok/error invariant and non-empty fields" {
  // Clean pass: ok == true, empty diagnostics
  let ok_json = emit_diagnostics_json([])
  let ok_parsed = @json.parse(ok_json)
  match ok_parsed {
    Object(m) => {
      assert_eq(m.length(), 2)
      assert_eq(m.get("ok"), Some(Json::boolean(true)))
      assert_eq(m.get("diagnostics"), Some(Json::array([])))
    }
    _ => assert_true(false)
  }

  // Warning-only: ok == true
  let warn_diag : @syntax.Diagnostic = {
    severity: "warning",
    code: "note-overclaim",
    message: "Prose note over-claims.",
    span: mk_span("spec.mars", 12, 3),
    block_id: "Alpha",
    hint: "Bind a formal proof or soften the note.",
  }
  let warn_json = emit_diagnostics_json([warn_diag])
  match @json.parse(warn_json) {
    Object(m) => assert_eq(m.get("ok"), Some(Json::boolean(true)))
    _ => assert_true(false)
  }

  // Error with empty file/block_id/hint and 0 line/col gets safe schema defaults
  let err_diag : @syntax.Diagnostic = {
    severity: "error",
    code: "closed-prop",
    message: "Trivial True conclusion forbidden.",
    span: mk_span("", 0, 0),
    block_id: "",
    hint: "",
  }
  let err_json = emit_diagnostics_json([err_diag])
  match @json.parse(err_json) {
    Object(m) => {
      assert_eq(m.get("ok"), Some(Json::boolean(false)))
      match m.get("diagnostics") {
        Some(Array(items)) => {
          assert_eq(items.length(), 1)
          match items[0] {
            Object(d) => {
              assert_eq(d.length(), 8)
              assert_eq(d.get("file"), Some(Json::string("<input>")))
              assert_eq(d.get("line"), Some(Json::number(1.0)))
              assert_eq(d.get("col"), Some(Json::number(1.0)))
              assert_eq(d.get("code"), Some(Json::string("closed-prop")))
              assert_eq(d.get("block"), Some(Json::null()))
              assert_eq(d.get("severity"), Some(Json::string("error")))
              match d.get("hint") {
                Some(String(h)) => assert_true(h.length() > 0)
                _ => assert_true(false)
              }
            }
            _ => assert_true(false)
          }
        }
        _ => assert_true(false)
      }
    }
    _ => assert_true(false)
  }
}

///|
fn build_sample_check_result() -> @checker.CheckResult {
  let sp = mk_span("sample.mars", 1, 1)
  let directives : Array[@syntax.Directive] = [
    {
      kind: "source-drwatt",
      alias_name: "drwatt",
      target_path: "requirements.json",
      sha256: "",
      identities_path: "",
      identities_sha256: "",
      selectors: [],
      span: sp,
    },
    {
      kind: "source-markdown",
      alias_name: "markdown",
      target_path: "design.md",
      sha256: "",
      identities_path: "",
      identities_sha256: "",
      selectors: ["REQ-001"],
      span: sp,
    },
    {
      kind: "lean-import",
      alias_name: "SampleFacts",
      target_path: "SampleFacts.lean",
      sha256: sample_hash_a,
      identities_path: "",
      identities_sha256: "",
      selectors: [],
      span: sp,
    },
    {
      kind: "ruling",
      alias_name: "Ruling1",
      target_path: "rulings/r1.md",
      sha256: sample_hash_b,
      identities_path: "",
      identities_sha256: "",
      selectors: [],
      span: sp,
    },
  ]

  let trust_block : @syntax.Block = {
    kind: "trust",
    id: "CoreRuntime",
    title: "",
    fields: [mk_field("flag", ["extern", "`Nat.add`"])],
    row_hash: sample_hash_a,
    span: sp,
  }
  let const_block : @syntax.Block = {
    kind: "constants",
    id: "Numerals",
    title: "",
    fields: [mk_field("math", ["0", ",", "1"])],
    row_hash: sample_hash_a,
    span: sp,
  }
  let policy_block : @syntax.Block = {
    kind: "policy",
    id: "NoUnsafeBridge",
    title: "",
    fields: [
      mk_field("THE", ["MODULE", "SHALL", "NOT", "USE", "`Lib.unsafeBridge`"]),
    ],
    row_hash: sample_hash_a,
    span: sp,
  }
  let quint_block : @syntax.Block = {
    kind: "quint",
    id: "ModelSpec",
    title: "",
    fields: [
      mk_field("main", ["sample_model"]),
      mk_field("models", ["inv_safe", "ModelSafety"]),
    ],
    row_hash: sample_hash_b,
    span: sp,
  }
  let veil_req : @syntax.Block = {
    kind: "requirement",
    id: "ModelSafety",
    title: "Safety invariant in model",
    fields: [
      mk_field("trust", ["CoreRuntime"]),
      mk_field("status", ["stubbed"]),
      mk_field("scope", ["model"]),
      mk_field("priority", ["MUST"]),
      mk_field("THE", ["`inv_safe`", "SHALL", "PROVE", "`holds% inv_safe`"]),
      mk_field("proof", [
        "veil", "`sample_model.inv_safe_holds`", "from", "quint", "ModelSpec", "invariant",
        "inv_safe",
      ]),
      mk_field("covers", [sample_uuid_1, "digest", sample_ears_1]),
    ],
    row_hash: sample_hash_a,
    span: sp,
  }
  let base_req : @syntax.Block = {
    kind: "requirement",
    id: "BasePositive",
    title: "",
    fields: [
      mk_field("trust", ["CoreRuntime"]),
      mk_field("status", ["stubbed"]),
      mk_field("scope", ["implementation"]),
      mk_field("priority", ["MUST"]),
      mk_field("subject", ["amount", ":", "`Nat`"]),
      mk_field("WHERE", ["funded", ":", "`0 < amount`"]),
      mk_field("THE", ["`debit`", "SHALL", "PROVE", "`amount - 1 < amount`"]),
      mk_field("proof", ["lean", "`SampleFacts.debit`"]),
      mk_field("witness", ["`SampleFacts.fundedWitness`"]),
      mk_field("drop", ["funded", "`SampleFacts.fundedDrop`"]),
      mk_field("covers", ["REQ-001"]),
    ],
    row_hash: sample_hash_b,
    span: sp,
  }
  let child_gap : @syntax.Block = {
    kind: "requirement",
    id: "DerivedStep",
    title: "",
    fields: [
      mk_field("trust", ["CoreRuntime"]),
      mk_field("status", ["signature"]),
      mk_field("scope", ["implementation"]),
      mk_field("priority", ["MUST"]),
      mk_field("role", ["gap"]),
      mk_field("owner", ["\"Core maintainers\""]),
      mk_field("USES", ["BasePositive"]),
      mk_field("subject", ["amount", ":", "`Nat`"]),
      mk_field("THE", [
        "`step`", "SHALL", "PROVE", "`SampleFacts.step amount <= amount`",
      ]),
      mk_field("conclusion", ["`SampleFacts.step amount <= amount`"]),
      mk_field("note", [
        "\"Depends on @row(BasePositive) under @ruling(Ruling1).\"",
      ]),
    ],
    row_hash: sample_hash_c,
    span: sp,
  }
  let prose_may : @syntax.Block = {
    kind: "requirement",
    id: "NiceToHave",
    title: "",
    fields: [
      mk_field("status", ["open"]),
      mk_field("scope", ["implementation"]),
      mk_field("priority", ["MAY"]),
      mk_field("THE", [
        "`telemetry`", "SHALL", "PROVE", "\"Telemetry records every transition cleanly.\"",
      ]),
    ],
    row_hash: sample_hash_c,
    span: sp,
  }

  let doc : @syntax.MarsDocument = {
    lang_version: "1.0",
    is_delta: false,
    name: "SampleModule",
    version: "1.2.3",
    source_sha256: sample_hash_a,
    directives,
    blocks: [
      trust_block, const_block, policy_block, quint_block, veil_req, child_gap, base_req,
      prose_may,
    ],
    delta_items: [],
    diagnostics: [],
  }

  let rows : Array[@checker.RowStatus] = [
    {
      id: "CoreRuntime",
      local_id: "CoreRuntime",
      prefix: "",
      module_sha256: sample_hash_a,
      kind: "trust",
      status: "recorded",
      priority: "MUST",
      scope: "implementation",
      closure: "recorded",
      evidence_level: "L0",
      row_hash: sample_hash_a,
      covers: [],
      uses: [],
      given: [],
      proof_kind: "",
      proof_target: "",
      proof_direction: "",
      uses_any: [],
      selected_uses_any: [],
      stale_source: false,
      has_waiver: false,
    },
    {
      id: "Numerals",
      local_id: "Numerals",
      prefix: "",
      module_sha256: sample_hash_a,
      kind: "constants",
      status: "recorded",
      priority: "MUST",
      scope: "implementation",
      closure: "recorded",
      evidence_level: "L0",
      row_hash: sample_hash_a,
      covers: [],
      uses: [],
      given: [],
      proof_kind: "",
      proof_target: "",
      proof_direction: "",
      uses_any: [],
      selected_uses_any: [],
      stale_source: false,
      has_waiver: false,
    },
    {
      id: "NoUnsafeBridge",
      local_id: "NoUnsafeBridge",
      prefix: "",
      module_sha256: sample_hash_a,
      kind: "policy",
      status: "recorded",
      priority: "MUST",
      scope: "implementation",
      closure: "recorded",
      evidence_level: "L0",
      row_hash: sample_hash_a,
      covers: [],
      uses: [],
      given: [],
      proof_kind: "",
      proof_target: "",
      proof_direction: "",
      uses_any: [],
      selected_uses_any: [],
      stale_source: false,
      has_waiver: false,
    },
    {
      id: "ModelSpec",
      local_id: "ModelSpec",
      prefix: "",
      module_sha256: sample_hash_a,
      kind: "quint",
      status: "recorded",
      priority: "MUST",
      scope: "model",
      closure: "recorded",
      evidence_level: "L0",
      row_hash: sample_hash_b,
      covers: [],
      uses: [],
      given: [],
      proof_kind: "",
      proof_target: "",
      proof_direction: "",
      uses_any: [],
      selected_uses_any: [],
      stale_source: false,
      has_waiver: false,
    },
    {
      id: "ModelSafety",
      local_id: "ModelSafety",
      prefix: "",
      module_sha256: sample_hash_a,
      kind: "requirement",
      status: "stubbed",
      priority: "MUST",
      scope: "model",
      closure: "model-proved",
      evidence_level: "L3",
      row_hash: sample_hash_a,
      covers: [sample_uuid_1],
      uses: [],
      given: [],
      proof_kind: "veil",
      proof_target: "sample_model.inv_safe_holds",
      proof_direction: "",
      uses_any: [],
      selected_uses_any: [],
      stale_source: false,
      has_waiver: false,
    },
    {
      id: "DerivedStep",
      local_id: "DerivedStep",
      prefix: "",
      module_sha256: sample_hash_a,
      kind: "requirement",
      status: "signature",
      priority: "MUST",
      scope: "implementation",
      closure: "owed",
      evidence_level: "L0",
      row_hash: sample_hash_c,
      covers: [],
      uses: ["BasePositive"],
      given: [],
      proof_kind: "",
      proof_target: "",
      proof_direction: "",
      uses_any: [],
      selected_uses_any: [],
      stale_source: false,
      has_waiver: false,
    },
    {
      id: "BasePositive",
      local_id: "BasePositive",
      prefix: "",
      module_sha256: sample_hash_a,
      kind: "requirement",
      status: "stubbed",
      priority: "MUST",
      scope: "implementation",
      closure: "implementation-proved",
      evidence_level: "L3",
      row_hash: sample_hash_b,
      covers: ["REQ-001"],
      uses: [],
      given: [],
      proof_kind: "lean",
      proof_target: "SampleFacts.debit",
      proof_direction: "",
      uses_any: [],
      selected_uses_any: [],
      stale_source: false,
      has_waiver: false,
    },
    {
      id: "NiceToHave",
      local_id: "NiceToHave",
      prefix: "",
      module_sha256: sample_hash_a,
      kind: "requirement",
      status: "open",
      priority: "MAY",
      scope: "implementation",
      closure: "open",
      evidence_level: "L0",
      row_hash: sample_hash_c,
      covers: [],
      uses: [],
      given: [],
      proof_kind: "",
      proof_target: "",
      proof_direction: "",
      uses_any: [],
      selected_uses_any: [],
      stale_source: false,
      has_waiver: false,
    },
  ]

  {
    doc,
    rows,
    resolved_blocks: [],
    imported_modules: [],
    resolved_sources: [],
    gates: [],
    audited_rows: ["ModelSafety", "BasePositive"],
    diagnostics: [],
    ok: true,
    uncovered_sources: [],
    stale_sources: [],
  }
}

///|
test "emit_graph_json emits exact mars-graph.v1 top-level keys rows edges and sources" {
  let res = build_sample_check_result()
  let raw_json = emit_graph_json(res)
  match @json.parse(raw_json) {
    Object(root) => {
      assert_eq(root.length(), 8)
      assert_eq(root.get("schema_version"), Some(Json::number(1.0)))
      assert_eq(root.get("module"), Some(Json::string("SampleModule")))
      assert_eq(root.get("version"), Some(Json::string("1.2.3")))
      match root.get("rows") {
        Some(Array(rows)) => {
          assert_eq(rows.length(), 8)
          // Check prose requirement has the_form == "prose" and term requirement has "term"
          let mut found_term = false
          let mut found_prose = false
          let mut found_null = false
          for r in rows {
            match r {
              Object(rm) => {
                assert_eq(rm.length(), 13)
                if rm.get("id") == Some(Json::string("BasePositive")) {
                  assert_eq(rm.get("the_form"), Some(Json::string("term")))
                  assert_eq(
                    rm.get("status"),
                    Some(Json::string("implementation-proved")),
                  )
                  found_term = true
                }
                if rm.get("id") == Some(Json::string("NiceToHave")) {
                  assert_eq(rm.get("the_form"), Some(Json::string("prose")))
                  found_prose = true
                }
                if rm.get("id") == Some(Json::string("CoreRuntime")) {
                  assert_eq(rm.get("the_form"), Some(Json::null()))
                  found_null = true
                }
              }
              _ => assert_true(false)
            }
          }
          assert_true(found_term)
          assert_true(found_prose)
          assert_true(found_null)
        }
        _ => assert_true(false)
      }
      match root.get("edges") {
        Some(Array(edges)) => assert_true(edges.length() >= 5)
        _ => assert_true(false)
      }
      match root.get("rulings") {
        Some(Array(rulings)) => assert_eq(rulings.length(), 1)
        _ => assert_true(false)
      }
      match root.get("sources") {
        Some(Array(sources)) => assert_eq(sources.length(), 2)
        _ => assert_true(false)
      }
    }
    _ => assert_true(false)
  }
}

///|
test "emit_status_json tracks priority/scope buckets blockers and ok release gate" {
  let res = build_sample_check_result()
  let status_json = emit_status_json(res)
  match @json.parse(status_json) {
    Object(root) => {
      // DerivedStep is MUST + owed -> blocker -> release gate ok == false
      assert_eq(root.get("ok"), Some(Json::boolean(false)))
      assert_eq(root.get("check_ok"), Some(Json::boolean(true)))
      assert_eq(root.get("release_ready"), Some(Json::boolean(false)))
      match root.get("blockers") {
        Some(Array(b)) => {
          assert_eq(b.length(), 1)
          assert_eq(b[0], Json::string("DerivedStep"))
        }
        _ => assert_true(false)
      }
    }
    _ => assert_true(false)
  }

  // Flip DerivedStep to implementation-proved -> MAY open row does NOT block -> ok == true!
  let closed_rows = res.rows.copy()
  closed_rows[5] = { ..closed_rows[5], closure: "implementation-proved", }
  let closed_res : @checker.CheckResult = { ..res, rows: closed_rows, }
  match @json.parse(emit_status_json(closed_res)) {
    Object(root) => {
      assert_eq(root.get("ok"), Some(Json::boolean(true)))
      assert_eq(root.get("release_ready"), Some(Json::boolean(true)))
      assert_eq(root.get("blockers"), Some(Json::array([])))
    }
    _ => assert_true(false)
  }
}

///|
test "emit_gate_sidecar_json produces exact 8 required schema keys" {
  let sidecar = emit_gate_sidecar_json(
    "SampleModule", "BasePositive", sample_hash_b, sample_hash_a, "critic-a", "family-1",
    "PASS",
  )
  match @json.parse(sidecar) {
    Object(m) => {
      assert_eq(m.length(), 8)
      assert_eq(m.get("schema_version"), Some(Json::number(1.0)))
      assert_eq(m.get("module"), Some(Json::string("SampleModule")))
      assert_eq(m.get("row"), Some(Json::string("BasePositive")))
      assert_eq(m.get("verdict"), Some(Json::string("PASS")))
    }
    _ => assert_true(false)
  }
}

///|
test "emit_lean_scaffold emits typed USES, non-vacuity witness/drop, OWED entries, and never -> True" {
  let res = build_sample_check_result()
  let lean = emit_lean_scaffold(res)

  // Clean Lean 4.36.0 headers & imports
  assert_true(lean.contains("import MarsAudit"))
  assert_true(lean.contains("import SampleFacts"))
  assert_true(lean.contains("set_option autoImplicit false"))
  assert_true(lean.contains("set_option linter.unusedVariables false"))

  // Veil row stays commented for independent Veil audit
  assert_true(
    lean.contains(
      "-- MARS-VEIL ModelSafety binds sample_model.inv_safe_holds from quint ModelSpec invariant inv_safe",
    ),
  )

  // Topological order: BasePositive is emitted BEFORE DerivedStep (which USES BasePositive)
  let base_pos = lean.find("-- MARS-ROW BasePositive")
  let child_pos = lean.find("-- MARS-ROW DerivedStep")
  match (base_pos, child_pos) {
    (Some(bp), Some(cp)) => assert_true(bp < cp)
    _ => assert_true(false)
  }

  // Bound BasePositive has #mars_origin, #mars_audit, #mars_depends, Witness, Drop, #mars_literals, allow/deny
  assert_true(
    lean.contains(
      "#mars_origin \"BasePositive\" SampleFacts.debit [SampleFacts]",
    ),
  )
  assert_true(
    lean.contains("#mars_audit \"BasePositive\" SampleFacts.debit against"),
  )
  assert_true(lean.contains("#mars_literals \"BasePositive\""))
  assert_true(lean.contains("[0, 1]"))
  assert_true(lean.contains("allow [\"extern Nat.add\"]"))
  assert_true(lean.contains("deny [\"dependency Lib.unsafeBridge\"]"))
  assert_true(lean.contains("#mars_depends \"BasePositive\""))
  assert_true(lean.contains("-- MARS-ROW BasePositive/witness"))
  assert_true(lean.contains("SampleFacts.fundedWitness"))
  assert_true(lean.contains("-- MARS-ROW BasePositive/drop/funded"))
  assert_true(lean.contains("SampleFacts.fundedDrop"))

  // Partial signature row DerivedStep has typed USES hypothesis, conclusion equality check, AND typed OWED entry!
  assert_true(lean.contains("-- OWED DerivedStep "))
  assert_true(lean.contains("#mars_owed \"DerivedStep\""))
  assert_true(
    lean.contains(
      "(SampleFacts.step amount <= amount) = (SampleFacts.step amount <= amount) := rfl",
    ),
  )
  assert_true(
    lean.contains("At amount) → (SampleFacts.step amount <= amount)"),
  )

  // Prose-only open requirement emits -- OPEN, NEVER -> True
  assert_true(lean.contains("-- OPEN NiceToHave"))
  assert_false(lean.contains("→ True"))
  assert_false(lean.contains("-> True"))
  assert_false(lean.contains(":= True"))
}

///|
test "end-to-end parse_mars -> check_document -> emit json and lean scaffold" {
  let src =
    #|mars 1.0
    #|module EndToEndDemo version 1.0.0
    #|source drwatt "requirements.json"
    #|lean-import DemoFacts from "DemoFacts.lean" sha256 "aaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaa"
    #|
    #|trust DemoRuntime:
    #|  flag extern `Nat.add`
    #|end
    #|
    #|constants DemoNums:
    #|  math 0, 1
    #|end
    #|
    #|requirement BoundCheck:
    #|  trust DemoRuntime
    #|  status stubbed
    #|  scope implementation
    #|  priority MUST
    #|  subject n : `Nat`
    #|  WHERE pos : `0 < n`
    #|  THE `dec` SHALL PROVE `n - 1 < n`
    #|  proof lean `DemoFacts.dec`
    #|  witness `DemoFacts.posWitness`
    #|  drop pos `DemoFacts.posDrop`
    #|  covers "96e708c6-1190-4f00-b2f9-90f1dcf85f96" digest "sha256-ears-utf8-v1:a51aa484d29771291ffc32d175fc77ee086401e95f761b2f2b5fe2c608f02053"
    #|end
    #|
    #|requirement OwedGap:
    #|  trust DemoRuntime
    #|  status signature
    #|  scope implementation
    #|  priority MUST
    #|  role gap
    #|  owner "Core team"
    #|  USES BoundCheck
    #|  subject n : `Nat`
    #|  THE `step` SHALL PROVE `DemoFacts.step n <= n`
    #|  conclusion `DemoFacts.step n <= n`
    #|end
    #|
  let doc = @syntax.parse_mars("demo.mars", src)
  assert_eq(doc.diagnostics.length(), 0)
  let ctx = @checker.CheckContext::empty()
  let res = @checker.check_document(doc, ctx)
  // Diagnostics JSON parses cleanly
  let diag_json = emit_diagnostics_json(res.diagnostics)
  let _ = @json.parse(diag_json)
  // Graph JSON has exact 8 top-level keys and parsed rows
  let graph_json = emit_graph_json(res)
  match @json.parse(graph_json) {
    Object(root) => {
      assert_eq(root.length(), 8)
      assert_eq(root.get("module"), Some(Json::string("EndToEndDemo")))
      match root.get("rows") {
        Some(Array(rows)) => assert_eq(rows.length(), 4)
        _ => assert_true(false)
      }
    }
    _ => assert_true(false)
  }
  // Status JSON parses cleanly and flags OwedGap as blocker
  let status_json = emit_status_json(res)
  match @json.parse(status_json) {
    Object(root) => assert_eq(root.get("ok"), Some(Json::boolean(false)))
    _ => assert_true(false)
  }
  // Lean scaffold emits typed OWED entry for OwedGap and non-vacuity checks for BoundCheck
  let lean = emit_lean_scaffold(res)
  assert_true(lean.contains("import DemoFacts"))
  assert_true(lean.contains("-- MARS-ROW BoundCheck/witness"))
  assert_true(lean.contains("-- MARS-ROW BoundCheck/drop/pos"))
  assert_true(lean.contains("-- OWED OwedGap "))
  assert_true(lean.contains("#mars_owed \"OwedGap\""))
  assert_false(lean.contains("→ True"))
  // Pure MoonBit schema validators pass on emitted graph and diagnostics
  assert_eq(validate_graph_schema(graph_json).length(), 0)
  assert_eq(validate_diagnostic_schema(diag_json).length(), 0)
}

///|
test "pure MoonBit schema validator enforces mars-graph, mars-diagnostic, and mars-gate-sidecar" {
  // 1. Valid gate sidecar / review schema passes
  let sidecar = emit_gate_sidecar_json(
    "DemoMod", "RowOne", sample_hash_a, sample_hash_b, "critic-a", "family-x", "PASS",
  )
  assert_eq(validate_gate_sidecar_schema(sidecar).length(), 0)
  assert_eq(validate_review_schema(sidecar).length(), 0)

  // 2. Reject gate sidecar with boolean schema_version, whitespace seat, extra key, or bad verdict
  let bad_sv = "{\"schema_version\":true,\"module\":\"DemoMod\",\"row\":\"RowOne\",\"row_hash\":\"" +
    sample_hash_a +
    "\",\"module_sha256\":\"" +
    sample_hash_b +
    "\",\"seat\":\"s\",\"family\":\"f\",\"verdict\":\"PASS\"}"
  assert_true(validate_gate_sidecar_schema(bad_sv).length() > 0)

  let bad_seat = "{\"schema_version\":1,\"module\":\"DemoMod\",\"row\":\"RowOne\",\"row_hash\":\"" +
    sample_hash_a +
    "\",\"module_sha256\":\"" +
    sample_hash_b +
    "\",\"seat\":\"   \",\"family\":\"family-x\",\"verdict\":\"PASS\"}"
  assert_true(validate_gate_sidecar_schema(bad_seat).length() > 0)

  let bad_verdict = "{\"schema_version\":1,\"module\":\"DemoMod\",\"row\":\"RowOne\",\"row_hash\":\"" +
    sample_hash_a +
    "\",\"module_sha256\":\"" +
    sample_hash_b +
    "\",\"seat\":\"seat\",\"family\":\"family\",\"verdict\":\"MAYBE\"}"
  assert_true(validate_gate_sidecar_schema(bad_verdict).length() > 0)

  let extra_key = "{\"schema_version\":1,\"module\":\"DemoMod\",\"row\":\"RowOne\",\"row_hash\":\"" +
    sample_hash_a +
    "\",\"module_sha256\":\"" +
    sample_hash_b +
    "\",\"seat\":\"seat\",\"family\":\"family\",\"verdict\":\"PASS\",\"extra\":1}"
  assert_true(validate_gate_sidecar_schema(extra_key).length() > 0)

  // 3. Diagnostic schema: ok/error invariant, dependentRequired replays->exercise, exploration mode bounds
  assert_eq(
    validate_diagnostic_schema("{\"ok\":true,\"diagnostics\":[]}").length(),
    0,
  )
  // ok:false without error diagnostic must fail
  assert_true(
    validate_diagnostic_schema("{\"ok\":false,\"diagnostics\":[]}").length() > 0,
  )
  // ok:true with error diagnostic must fail
  let bad_ok = "{\"ok\":true,\"diagnostics\":[{\"file\":\"a.mars\",\"line\":1,\"col\":1,\"code\":\"E\",\"block\":null,\"severity\":\"error\",\"message\":\"m\",\"hint\":\"h\"}]}"
  assert_true(validate_diagnostic_schema(bad_ok).length() > 0)
  // replays without exercise must fail
  let bad_rep = "{\"ok\":true,\"diagnostics\":[],\"replays\":{\"P\":[{\"states\":2,\"sha256\":\"" +
    sample_hash_a +
    "\"}]}}"
  assert_true(validate_diagnostic_schema(bad_rep).length() > 0)
  // valid exercise + replays passes
  let good_ex = "{\"ok\":true,\"diagnostics\":[],\"exercise\":{\"Protocol\":{\"mode\":\"exhaustive\",\"bounds\":{},\"witness\":\"wit_settled\",\"constraints\":[],\"ir_hash\":\"" +
    sample_hash_a +
    "\",\"matrix\":[{\"mutant\":null,\"invariant\":\"inv_all\",\"outcome\":\"holds\"}]}},\"replays\":{\"Protocol\":[{\"states\":3,\"sha256\":\"" +
    sample_hash_b +
    "\"}]}}"
  assert_eq(validate_diagnostic_schema(good_ex).length(), 0)
  // exhaustive mode with max-steps violates oneOf
  let bad_ex_bounds = "{\"ok\":true,\"diagnostics\":[],\"exercise\":{\"Protocol\":{\"mode\":\"exhaustive\",\"bounds\":{\"max-steps\":5},\"witness\":null,\"constraints\":[],\"ir_hash\":\"" +
    sample_hash_a +
    "\",\"matrix\":[{\"mutant\":null,\"invariant\":\"inv_all\",\"outcome\":\"holds\"}]}}}"
  assert_true(validate_diagnostic_schema(bad_ex_bounds).length() > 0)

  // 4. Graph schema: forged row hash, bad semver, extra property rejected
  let doc = @syntax.parse_mars(
    "t.mars", "mars 1.0\nmodule ValidMod version 1.0.0\nrequirement R:\n  status open\n  intent \"Draft\"\nend\n",
  )
  let res = @checker.check_document(doc, @checker.CheckContext::empty())
  let g_ok = emit_graph_json(res)
  assert_eq(validate_graph_schema(g_ok).length(), 0)
  let forged = g_ok.replace(old=res.rows[0].row_hash, new="forged")
  assert_true(validate_graph_schema(forged).length() > 0)
  let bad_ver = g_ok.replace(
    old="\"version\":\"1.0.0\"",
    new="\"version\":\"01.0.0\"",
  )
  assert_true(validate_graph_schema(bad_ver).length() > 0)
}

///|
test "C7: emit_lean never emits REJECTED-STUB and emit_status_json exposes L0-L3 lattice" {
  let src =
    #|mars 1.0
    #|module EmitLattice version 1.0.0
    #|trust NonUpgradableAssumptions:
    #|  admits A1_ECDLP, A4_HardwareMicroarch
    #|end
    #|assumption A1_ECDLP "ECDLP":
    #|  x-evidence.lane "NonUpgradableEvidence"
    #|  cites "SEC2" version "2.0" theorem "ECDLP" proposition `True`
    #|  instantiation InstA1
    #|end
    #|assumption A4_HardwareMicroarch "CT boundary":
    #|  x-evidence.lane "NonUpgradableEvidence"
    #|  x-ecdsa.assumption "A4"
    #|  cites "Threat" version "1.0" theorem "A4" proposition `True`
    #|  instantiation InstA4
    #|end
    #|requirement InstA1:
    #|  trust NonUpgradableAssumptions
    #|  GIVEN A1_ECDLP
    #|  status open
    #|  scope model
    #|  priority MUST
    #|  owner "assurance"
    #|  role gap
    #|  x-evidence.lane "NonUpgradableEvidence"
    #|  intent "A1 hardness"
    #|end
    #|requirement InstA4:
    #|  trust NonUpgradableAssumptions
    #|  GIVEN A4_HardwareMicroarch
    #|  status open
    #|  scope model
    #|  priority MUST
    #|  owner "assurance"
    #|  role gap
    #|  x-evidence.lane "NonUpgradableEvidence"
    #|  intent "A4 boundary"
    #|end
    #|requirement RowCt:
    #|  trust NonUpgradableAssumptions
    #|  GIVEN A4_HardwareMicroarch
    #|  status open
    #|  scope implementation
    #|  priority MUST
    #|  owner "assurance"
    #|  role gap
    #|  x-evidence.lane "ct-receipt"
    #|  intent "constant-time"
    #|end
    #|evidence EvCt:
    #|  kind x-ecdsa.ct-receipt
    #|  label derived
    #|  backs RowCt
    #|end
  let crypto_pack_json =
    #|{
    #|  "schema": "silverfire-domain-pack/1",
    #|  "pack_name": "test-emit-crypto",
    #|  "version": "1.0.0",
    #|  "license": "Apache-2.0",
    #|  "evidence_kinds": [
    #|    {"name": "x-ecdsa.ct-receipt", "backend": "dudect", "level": "L0", "compatible_lanes": ["ct-receipt", "dudect"]}
    #|  ],
    #|  "ext_fields": [
    #|    {"name": "x-ecdsa.assumption", "type": "enum(A1|A2|A3|A4|A5)", "checking_effect": "trust-assumption-binding", "allowed_blocks": ["assumption"]}
    #|  ]
    #|}
  let crypto_pack = match @checker.parse_and_validate_domain_pack_json(crypto_pack_json) {
    Ok(pk) => pk
    Err(e) => fail("crypto_pack failed: " + e)
  }
  let doc = @syntax.parse_mars("emit_lattice.mars", src)
  let res = @checker.check_document(doc, { ..@checker.CheckContext::empty(), loaded_packs: [crypto_pack] })
  if !res.ok {
    fail("emit_lattice failed: " + emit_diagnostics_json(res.diagnostics))
  }
  let lean_out = emit_lean_scaffold(res)
  assert_false(lean_out.contains("REJECTED-STUB"))
  if !lean_out.contains("opaque ") || !lean_out.contains("Prop : Prop") {
    fail("expected opaque Prop in emit-lean output, got:\n" + lean_out)
  }
  let st_json = emit_status_json(res)
  assert_true(st_json.contains("\"evidence_lattice\""))
  // Under Q02-17 / Q02-26 / Q02-41, open empirical `RowCt` stays in L0 (never upgraded to L1)
  assert_true(st_json.contains("\"RowCt\""))
  assert_false(st_json.contains("\"L1\":[\"RowCt\"]"))
  assert_true(st_json.contains("\"L1\":[]"))
}
