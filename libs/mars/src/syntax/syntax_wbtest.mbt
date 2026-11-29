///|
let sample_sha : String = "b73e8044333a7f3095b20d2eb52835f874982dc810dfe0479ad4b63e098ef44e"

///|
let sample_ears : String = "sha256-ears-utf8-v1:a51aa484d29771291ffc32d175fc77ee086401e95f761b2f2b5fe2c608f02053"

///|
test "parse full module covering all 8 block kinds, directives, multiline terms, and canonical row hash" {
  let src =
    #|mars 1.0
    #|module SampleVault version 1.2.3
    #|-- Top-level comment
    #|import Core from "core.mars" sha256 "b73e8044333a7f3095b20d2eb52835f874982dc810dfe0479ad4b63e098ef44e"
    #|lean-import VaultFacts from "VaultFacts.lean" sha256 "b73e8044333a7f3095b20d2eb52835f874982dc810dfe0479ad4b63e098ef44e"
    #|source drwatt "requirements.json" identities "ids.json" sha256 "b73e8044333a7f3095b20d2eb52835f874982dc810dfe0479ad4b63e098ef44e"
    #|source markdown "spec.md" ids A-001..A-003, IL-010{A,B}
    #|ruling R-01 from "ruling.md" sha256 "b73e8044333a7f3095b20d2eb52835f874982dc810dfe0479ad4b63e098ef44e"
    #|
    #|trust RuntimeTrust:
    #|  note "Standard runtime hooks."
    #|  admits LeanStd
    #|  smt z3 "5.3.3" replayed
    #|  model-checker apalache "0.63.0" bounded { steps = 5, agents = 3 }
    #|  compiler native_decide
    #|  axiom `Classical.choice`
    #|  flag extern `Nat.add`
    #|end
    #|
    #|constants Params:
    #|  extract MaxSteps from "params.json" sha256 "b73e8044333a7f3095b20d2eb52835f874982dc810dfe0479ad4b63e098ef44e"
    #|  math 0, 1, 2
    #|end
    #|
    #|quint Proto:
    #|  file "proto.qnt" sha256 "b73e8044333a7f3095b20d2eb52835f874982dc810dfe0479ad4b63e098ef44e"
    #|  main proto_mod
    #|  version "0.35.0"
    #|  checks inv_safe, inv_all
    #|  ir "proto.ir.json" sha256 "b73e8044333a7f3095b20d2eb52835f874982dc810dfe0479ad4b63e098ef44e"
    #|  proofs "proto_proofs.lean" sha256 "b73e8044333a7f3095b20d2eb52835f874982dc810dfe0479ad4b63e098ef44e"
    #|  witness wit_ok
    #|  mode exhaustive
    #|  bounds { depth = 4 }
    #|  mutant "Drop check" file "mut.qnt" sha256 "b73e8044333a7f3095b20d2eb52835f874982dc810dfe0479ad4b63e098ef44e" expect violates inv_safe, inv_all
    #|  models inv_safe SafeReq
    #|  conjunction inv_all = inv_safe
    #|end
    #|
    #|requirement SafeReq "Vault conservation":
    #|  trust RuntimeTrust
    #|  status stubbed
    #|  priority MUST
    #|  scope model
    #|  subject bal : `Nat`
    #|  WHERE nonneg : `0 <
    #|    bal`
    #|  THE `inv_safe` SHALL PROVE `holds%
    #|    inv_safe`
    #|  proof veil `proto_mod.inv_safe_holds` from quint Proto invariant inv_safe
    #|  witness `Vault.nonnegWitness`
    #|  drop nonneg `Vault.nonnegDrop`
    #|  covers "96e708c6-1190-4f00-b2f9-90f1dcf85f96" digest "sha256-ears-utf8-v1:a51aa484d29771291ffc32d175fc77ee086401e95f761b2f2b5fe2c608f02053"
    #|  x-org.tag "critical"
    #|end
    #|
    #|statement LemmaOne:
    #|  status proved
    #|  lean `Vault.lemma_one`
    #|  proof lean `Vault.lemma_one_proof`
    #|  trust RuntimeTrust
    #|end
    #|
    #|assumption ExtPaper:
    #|  cites "Smith2026" version "1.0" theorem "Thm 2" proposition `forall x, x = x`
    #|  instantiation LemmaOne
    #|end
    #|
    #|evidence SimRun:
    #|  kind simulation
    #|  label measured
    #|  tool dst_runner
    #|  backs SafeReq
    #|  receipt "sim.json" sha256 "b73e8044333a7f3095b20d2eb52835f874982dc810dfe0479ad4b63e098ef44e" tree "tree:abc"
    #|  conforms Proto trace-dir "traces" runner "sim_cli"
    #|end
    #|
    #|policy NoUnsafeAxioms:
    #|  THE MODULE SHALL NOT DECLARE axioms
    #|  THE MODULE SHALL NOT USE `sorryAx`
    #|end
    #|
  let doc = parse_mars("sample.mars", src)
  assert_eq(doc.diagnostics, [])
  assert_eq(doc.lang_version, "1.0")
  assert_false(doc.is_delta)
  assert_eq(doc.name, "SampleVault")
  assert_eq(doc.version, "1.2.3")
  assert_eq(doc.directives.length(), 5)
  assert_eq(
    doc.directives[3].selectors,
    ["A-001", "A-002", "A-003", "IL-010A", "IL-010B"],
  )
  assert_eq(doc.blocks.length(), 8)
  for blk in doc.blocks {
    assert_eq(blk.row_hash.length(), 64)
    assert_eq(blk.row_hash, canonical_row_hash(blk))
  }
  // Row hash distinguishes Lean term object from identical prose string object
  let term_blk : Block = {
    kind: "requirement",
    id: "R1",
    title: "",
    fields: [
      {
        key: "THE",
        raw_args: ["f", "SHALL", "PROVE", "x = x", "form:term"],
        raw_tokens: ["f", "SHALL", "PROVE", "x = x"],
        token_kinds: ["term", "word", "word", "term"],
        span: Span::new("t.mars", 1, 1),
      },
    ],
    row_hash: "",
    span: Span::new("t.mars", 1, 1),
  }
  let prose_blk : Block = {
    ..term_blk,
    fields: [
      {
        key: "THE",
        raw_args: ["f", "SHALL", "PROVE", "x = x", "form:string"],
        raw_tokens: ["f", "SHALL", "PROVE", "x = x"],
        token_kinds: ["term", "word", "word", "string"],
        span: Span::new("t.mars", 1, 1),
      },
    ],
  }
  assert_true(canonical_row_hash(term_blk) != canonical_row_hash(prose_blk))
}

///|
test "M3 canonical row hash matches reference byte-for-byte including extension and multiline terms" {
  let ext_src = "mars 1.0\nmodule Test version 1.0.0\nrequirement R:\n status open\n intent \"Draft\"\n x-acme.flag \"value\"\nend\n"
  let doc = parse_mars("extension.mars", ext_src)
  assert_eq(doc.diagnostics, [])
  assert_eq(doc.blocks.length(), 1)
  assert_true(doc.blocks[0].row_hash.has_prefix("f7652d29"))
  assert_true(doc.source_sha256.has_prefix("91fd2566"))
  // Interior whitespace and newlines in multiline backtick terms are preserved verbatim!
  let multi_src = "mars 1.0\nmodule Test version 1.0.0\nrequirement A--B:\n status open -- inline comment\n subject n : `Nat`\n THE `f` SHALL PROVE `n ≤\n n`\nend\n"
  let mdoc = parse_mars("multi.mars", multi_src)
  assert_eq(mdoc.diagnostics, [])
  assert_eq(mdoc.blocks[0].id, "A--B")
  let mut found_nl = false
  for f in mdoc.blocks[0].fields {
    if f.key == "THE" {
      assert_eq(f.raw_tokens, ["f", "SHALL", "PROVE", "n ≤\n n"])
      assert_eq(f.token_kinds, ["term", "word", "word", "term"])
      found_nl = true
    }
  }
  assert_true(found_nl)
}

///|
test "parse delta file with ADDED, MODIFIED (+ authorized-by), REMOVED, and RENAMED" {
  let src =
    #|mars 1.0
    #|delta Change01:
    #|  ADDED
    #|  requirement NewReq:
    #|    status open
    #|    priority SHOULD
    #|    THE `svc` SHALL PROVE "New property holds."
    #|  end
    #|  MODIFIED
    #|  requirement UpdatedReq:
    #|    status signature
    #|    priority MUST
    #|    THE `svc` SHALL PROVE `p`
    #|    conclusion `p`
    #|  end
    #|  authorized-by R-01 sha256 "b73e8044333a7f3095b20d2eb52835f874982dc810dfe0479ad4b63e098ef44e"
    #|  REMOVED
    #|  OldReq reason "Superseded by redesign"
    #|  LegacyReq successor NewReq
    #|  RENAMED
    #|  DraftReq to FinalReq
    #|end
    #|
  let doc = parse_mars("change.mars", src)
  assert_eq(doc.diagnostics, [])
  assert_true(doc.is_delta)
  assert_eq(doc.name, "Change01")
  assert_eq(doc.delta_items.length(), 5)
  assert_eq(doc.delta_items[0].section, "ADDED")
  assert_eq(doc.delta_items[0].target_id, "NewReq")
  assert_eq(doc.delta_items[1].section, "MODIFIED")
  assert_eq(doc.delta_items[1].auth_id, "R-01")
  assert_eq(doc.delta_items[1].auth_sha256, sample_sha)
  assert_eq(doc.delta_items[2].section, "REMOVED")
  assert_eq(doc.delta_items[2].reason, "Superseded by redesign")
  assert_eq(doc.delta_items[3].successor, "NewReq")
  assert_eq(doc.delta_items[4].section, "RENAMED")
  assert_eq(doc.delta_items[4].rename_to, "FinalReq")
}

///|
test "expand_selector handles plain IDs, zero-padded ranges, brace patterns, and rejects invalid ranges" {
  assert_eq(expand_selector("REQ-01"), ["REQ-01"])
  assert_eq(
    expand_selector("A-001..A-004"),
    ["A-001", "A-002", "A-003", "A-004"],
  )
  assert_eq(expand_selector("IL-010{A,B,C}"), ["IL-010A", "IL-010B", "IL-010C"])
  // Invalid: decreasing range, prefix mismatch, decimal width mismatch
  assert_eq(expand_selector("A-010..A-001"), [])
  assert_eq(expand_selector("A-001..B-002"), [])
  assert_eq(expand_selector("A-01..A-002"), [])
}

///|
test "negative syntax tests: wrong version, trailing tokens, unclosed term/block, duplicate block ID" {
  // 1. Wrong MARS version
  let bad_ver = parse_mars(
    "bad_ver.mars", "mars 0.4\nmodule M version 1.0.0\n",
  )
  assert_true(bad_ver.diagnostics.length() >= 1)
  assert_eq(bad_ver.diagnostics[0].code, "E_PARSE_UNSUPPORTED_VERSION")

  // 2. Trailing token on field line
  let trailing = parse_mars(
    "trailing.mars",
    "mars 1.0\nmodule M version 1.0.0\nrequirement R1:\n  status open extra_junk\nend\n",
  )
  assert_true(
    trailing.diagnostics.iter().any(d => d.code == "E_PARSE_TRAILING_TOKEN"),
  )

  // 3. Unclosed backtick term
  let unclosed_term = parse_mars(
    "unclosed_term.mars",
    "mars 1.0\nmodule M version 1.0.0\nrequirement R1:\n  conclusion `x + 1\nend\n",
  )
  assert_true(
    unclosed_term.diagnostics.iter().any(d => d.code == "E_LEX_UNCLOSED_TERM"),
  )

  // 4. Unclosed block (missing end)
  let unclosed_blk = parse_mars(
    "unclosed_blk.mars",
    "mars 1.0\nmodule M version 1.0.0\nrequirement R1:\n  status open\n",
  )
  assert_true(
    unclosed_blk.diagnostics.iter().any(d => d.code == "E_PARSE_UNCLOSED_BLOCK"),
  )

  // 5. Duplicate block ID
  let dup = parse_mars(
    "dup.mars",
    "mars 1.0\nmodule M version 1.0.0\nrequirement R1:\n  status open\nend\nstatement R1:\n  status open\nend\n",
  )
  assert_true(
    dup.diagnostics.iter().any(d => d.code == "E_PARSE_DUPLICATE_BLOCK_ID"),
  )

  // 6. Trailing token on `end` line
  let trail_end = parse_mars(
    "trail_end.mars",
    "mars 1.0\nmodule M version 1.0.0\nrequirement R1:\n  status open\nend trailing\n",
  )
  assert_true(
    trail_end.diagnostics.iter().any(d => d.code == "E_PARSE_TRAILING_TOKEN"),
  )

  // 7. Strict SemVer 2.0.0 rejections (leading zeros, illegal build char, empty prerelease part)
  for bad_ver in ["01.0.0", "1.0.0-01", "1.0.0+_", "1.0.0-alpha..x"] {
    let sv_doc = parse_mars(
      "bad_semver.mars",
      "mars 1.0\nmodule M version " + bad_ver + "\n",
    )
    assert_true(sv_doc.diagnostics.iter().any(d => d.severity == "error"))
  }

  // 8. Identifier containing double-hyphen (`A--B`), inline comment, escaped quote, multiline THE term
  let lex_doc = parse_mars(
    "lex_edge.mars",
    "mars 1.0\nmodule Test version 1.0.0\nrequirement A--B \"A -- B\":\n  status open -- comment\n  THE `f` SHALL PROVE `∀ n : Nat,\n n = n`\n  note \"An escaped \\\"quote\\\"\"\nend\n",
  )
  assert_eq(lex_doc.diagnostics.length(), 0)
  assert_eq(lex_doc.blocks.length(), 1)
  assert_eq(lex_doc.blocks[0].id, "A--B")
  assert_eq(lex_doc.blocks[0].title, "A -- B")

  let _ = sample_ears
}
