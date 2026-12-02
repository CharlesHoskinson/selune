///| V032-H-046: Mechanical permanent-boundary & native `<= L2` evidence ceiling
/// guard (`WD-BOUNDARY-001`, HIGH).
/// Compares active MARS ledgers against the SHA-256-pinned baseline inventory at
/// `docs/crypto-assurance/primitive-manifests/permanent-boundaries-v032.json`
/// (`A1`-`A5`, `JasminSf023`/`024`, `WasmSign030/047/048/049`), failing closed
/// if any permanent `NonUpgradableEvidence` row is altered or omitted, or if any
/// native implementation claim exceeds `L2`, while leaving independent
/// aspirational `scope model` L3 mathematical propositions untouched.

///|
priv struct MarsParsedBlock {
  kind : String
  row_id : String
  status : String
  scope : String
  owner : String
  evidence_lane : String
  upgradable : String
  evidence_ceiling : String
  impl_ceiling : String
  evidence_level : String
  block_sha256 : String
}

///| Trim trailing ASCII spaces and tabs (keeping leading indentation exact).
fn trim_trailing_ws(line : String) -> String {
  let raw = to_fixed_bytes(line)
  let mut end = raw.length()
  while end > 0 &&
        (raw[end - 1] == b' ' || raw[end - 1] == b'\t' || raw[end - 1] == b'\r') {
    end = end - 1
  }
  slice_ascii(line, 0, end)
}

///| Extract the first double-quoted string value on a trimmed MARS attribute line.
fn extract_first_quoted_str(line : String) -> String {
  let raw = to_fixed_bytes(line)
  let len = raw.length()
  let mut start = -1
  for i = 0; i < len; i = i + 1 {
    if raw[i] == b'"' {
      start = i + 1
      break
    }
  }
  if start < 0 {
    return ""
  }
  let mut end = start
  while end < len && raw[end] != b'"' {
    end = end + 1
  }
  if end <= len {
    slice_ascii(line, start, end)
  } else {
    ""
  }
}

///| Parse all `assumption <ID>` and `requirement <ID>` blocks in a MARS file,
/// matching the canonical trailing-ws-trimmed LF SHA-256 digest of each block.
fn parse_mars_blocks(content : String) -> Array[MarsParsedBlock] {
  let out : Array[MarsParsedBlock] = []
  let lines = split_lines(content)
  let mut in_block = false
  let mut cur_kind = ""
  let mut cur_id = ""
  let mut cur_lines : Array[String] = []

  for raw_line in lines {
    let line = trim_trailing_ws(raw_line)
    let t = trim_ascii(line)
    if !in_block {
      if t.has_prefix("assumption ") || t.has_prefix("requirement ") {
        let toks = split_ascii_ws_tokens(t)
        if toks.length() >= 2 {
          let mut id_tok = toks[1]
          if id_tok.has_suffix(":") {
            let ib = to_fixed_bytes(id_tok)
            id_tok = slice_ascii(id_tok, 0, ib.length() - 1)
          }
          if id_tok != "" {
            in_block = true
            cur_kind = toks[0]
            cur_id = id_tok
            cur_lines = [line]
          }
        }
      }
    } else {
      cur_lines.push(line)
      if t == "end" {
        let sb = StringBuilder()
        for idx = 0; idx < cur_lines.length(); idx = idx + 1 {
          if idx > 0 {
            sb.write_char('\n')
          }
          sb.write_string(cur_lines[idx])
        }
        let sha = sha256_utf8_hex(sb.to_string())
        let mut status = ""
        let mut scope = ""
        let mut owner = ""
        let mut lane = ""
        let mut upgradable = ""
        let mut ceiling = ""
        let mut impl_ceiling = ""
        let mut level = ""
        for bl in cur_lines {
          let bt = trim_ascii(bl)
          if bt.has_prefix("status ") && status == "" {
            let toks = split_ascii_ws_tokens(bt)
            if toks.length() >= 2 {
              status = toks[1]
            }
          } else if bt.has_prefix("scope ") && scope == "" {
            let toks = split_ascii_ws_tokens(bt)
            if toks.length() >= 2 {
              scope = toks[1]
            }
          } else if bt.has_prefix("owner ") && owner == "" {
            owner = extract_first_quoted_str(bt)
          } else if bt.has_prefix("x-evidence.lane ") && lane == "" {
            lane = extract_first_quoted_str(bt)
          } else if bt.has_prefix("x-evidence.upgradable ") && upgradable == "" {
            upgradable = extract_first_quoted_str(bt)
          } else if bt.has_prefix("x-evidence.ceiling ") && ceiling == "" {
            ceiling = extract_first_quoted_str(bt)
          } else if bt.has_prefix("x-evidence.impl-ceiling ") &&
            impl_ceiling == "" {
            impl_ceiling = extract_first_quoted_str(bt)
          } else if bt.has_prefix("x-evidence.level ") && level == "" {
            level = extract_first_quoted_str(bt)
          }
        }
        out.push({
          kind: cur_kind,
          row_id: cur_id,
          status,
          scope,
          owner,
          evidence_lane: lane,
          upgradable,
          evidence_ceiling: ceiling,
          impl_ceiling,
          evidence_level: level,
          block_sha256: sha,
        })
        in_block = false
        cur_kind = ""
        cur_id = ""
        cur_lines = []
      }
    }
  }
  out
}

///| Return numeric evidence rank (`L0` -> 0, `L1` -> 1, `L2` -> 2, `L3` -> 3, `L4` -> 4),
/// or `-1` if empty/unrecognized.
fn parse_evidence_rank(level : String) -> Int {
  let t = trim_ascii(level)
  if t == "L0" {
    0
  } else if t == "L1" {
    1
  } else if t == "L2" {
    2
  } else if t == "L3" {
    3
  } else if t == "L4" {
    4
  } else if t.has_prefix("L") && t.length() >= 2 {
    let raw = to_fixed_bytes(t)
    if is_ascii_digit(raw[1]) {
      raw[1].to_int() - 48
    } else {
      -1
    }
  } else {
    -1
  }
}

///| V032-H-046 (`WD-BOUNDARY-001`, HIGH): Enforce the SHA-256-pinned permanent
/// boundary inventory (`A1`-`A5`, `JasminSf023`/`024`, `WasmSign030/047/048/049`)
/// and reject any native implementation evidence claim above `L2` across all
/// active `.mars` ledgers, while leaving independent aspirational `scope model`
/// `L3` mathematical propositions untouched.
pub fn check_permanent_boundaries_and_l2_ceiling(
  baseline_exists : Bool,
  baseline_content : String,
  mars_ledgers : Map[String, String],
) -> Array[Finding] {
  let findings : Array[Finding] = []
  let fail = fn(title : String, ev : String) {
    findings.push({
      id: "WD-BOUNDARY-001",
      category: "permanent-boundary",
      severity: Severity::High,
      title,
      evidence: ev,
      remediation: "Preserve every pinned permanent NonUpgradableEvidence row verbatim in its owning ledger and keep all native implementation evidence ceilings at or below L2.",
    })
  }

  if !baseline_exists || trim_ascii(baseline_content) == "" {
    fail(
      "Permanent-boundary baseline inventory missing",
      "docs/crypto-assurance/primitive-manifests/permanent-boundaries-v032.json missing or empty",
    )
    return findings
  }
  let root = match wjson_parse(baseline_content) {
    Ok(v) => v
    Err(e) => {
      fail("Permanent-boundary baseline inventory invalid JSON", e)
      return findings
    }
  }
  match wjson_get_str(root, "schema_version") {
    Some("selune.permanent-boundaries.v1") => ()
    _ =>
      fail(
        "Permanent-boundary inventory schema mismatch",
        "expected schema_version=\"selune.permanent-boundaries.v1\"",
      )
  }
  let max_native_rank = match
    wjson_get_str(root, "native_implementation_max_ceiling") {
    Some(lvl) => {
      let r = parse_evidence_rank(lvl)
      if r < 0 || r > 2 {
        fail(
          "Baseline inventory raises native implementation ceiling above L2",
          "native_implementation_max_ceiling=" + lvl + " (must be <= L2)",
        )
        2
      } else {
        r
      }
    }
    None => {
      fail(
        "Baseline inventory missing native_implementation_max_ceiling",
        "expected native_implementation_max_ceiling=\"L2\"",
      )
      2
    }
  }

  // Parse every active MARS ledger once into block lookup maps
  let parsed_ledgers : Map[String, Map[String, MarsParsedBlock]] = Map([])
  mars_ledgers.each(fn(lpath, lcontent) {
    let norm_l = normalize_rel_path(lpath)
    let blocks = parse_mars_blocks(lcontent)
    let bmap : Map[String, MarsParsedBlock] = Map([])
    for blk in blocks {
      bmap[blk.row_id] = blk
      // Native <= L2 implementation ceiling enforcement across ALL ledgers!
      // Independent `scope model` L3 mathematical propositions (e.g. SafeGcdModel)
      // are explicitly untouched.
      if blk.scope == "implementation" {
        let rc = parse_evidence_rank(blk.evidence_ceiling)
        if rc > max_native_rank {
          fail(
            "Native implementation row exceeds L2 evidence ceiling",
            norm_l +
            "::" +
            blk.row_id +
            " (scope=implementation, x-evidence.ceiling=" +
            blk.evidence_ceiling +
            " > L2)",
          )
        }
        let rl = parse_evidence_rank(blk.evidence_level)
        if rl > max_native_rank {
          fail(
            "Native implementation row claims evidence level above L2",
            norm_l +
            "::" +
            blk.row_id +
            " (scope=implementation, x-evidence.level=" +
            blk.evidence_level +
            " > L2)",
          )
        }
      }
      let ric = parse_evidence_rank(blk.impl_ceiling)
      if ric > max_native_rank {
        fail(
          "Row raises x-evidence.impl-ceiling above L2",
          norm_l +
          "::" +
          blk.row_id +
          " (x-evidence.impl-ceiling=" +
          blk.impl_ceiling +
          " > L2)",
        )
      }
    }
    parsed_ledgers[norm_l] = bmap
  })

  // Verify every SHA-256-pinned permanent boundary row verbatim
  match wjson_get(root, "pinned_boundaries") {
    Some(JArr(rows)) if rows.length() > 0 =>
      for row in rows {
        let row_id = match wjson_get_str(row, "row_id") {
          Some(s) if s != "" => s
          _ => {
            fail("Pinned boundary entry missing row_id", "pinned_boundaries[] missing row_id")
            continue
          }
        }
        let owner_ledger = match wjson_get_str(row, "owner_ledger") {
          Some(s) if s != "" => normalize_rel_path(s)
          _ => {
            fail("Pinned boundary entry missing owner_ledger", row_id + ": missing owner_ledger")
            continue
          }
        }
        let exp_kind = match wjson_get_str(row, "kind") {
          Some(s) => s
          None => ""
        }
        let exp_status = match wjson_get_str(row, "status") {
          Some(s) => s
          None => ""
        }
        let exp_scope = match wjson_get_str(row, "scope") {
          Some(s) => s
          None => ""
        }
        let exp_owner = match wjson_get_str(row, "owner") {
          Some(s) => s
          None => ""
        }
        let exp_lane = match wjson_get_str(row, "evidence_lane") {
          Some(s) => s
          None => "NonUpgradableEvidence"
        }
        let exp_upg = match wjson_get_str(row, "upgradable") {
          Some(s) => s
          None => "false"
        }
        let exp_sha = match wjson_get_str(row, "block_sha256") {
          Some(s) => s
          None => ""
        }
        if !is_exact_sha256_lower_hex(exp_sha) {
          fail(
            "Pinned permanent boundary lacks valid 64-hex block_sha256",
            owner_ledger + "::" + row_id + ": invalid block_sha256",
          )
          continue
        }
        match parsed_ledgers.get(owner_ledger) {
          None =>
            fail(
              "Owning ledger missing for pinned permanent boundary",
              owner_ledger + " missing for permanent row " + row_id,
            )
          Some(bmap) =>
            match bmap.get(row_id) {
              None =>
                fail(
                  "Pinned permanent NonUpgradableEvidence row omitted from ledger",
                  owner_ledger + "::" + row_id + " not found",
                )
              Some(live) => {
                if exp_kind != "" && live.kind != exp_kind {
                  fail(
                    "Permanent boundary row kind altered",
                    owner_ledger +
                    "::" +
                    row_id +
                    ": kind=" +
                    live.kind +
                    " != " +
                    exp_kind,
                  )
                }
                if live.status != exp_status {
                  fail(
                    "Permanent boundary row status altered",
                    owner_ledger +
                    "::" +
                    row_id +
                    ": status=" +
                    live.status +
                    " != " +
                    exp_status,
                  )
                }
                if live.scope != exp_scope {
                  fail(
                    "Permanent boundary row scope altered",
                    owner_ledger +
                    "::" +
                    row_id +
                    ": scope=" +
                    live.scope +
                    " != " +
                    exp_scope,
                  )
                }
                if live.owner != exp_owner {
                  fail(
                    "Permanent boundary row owner altered",
                    owner_ledger +
                    "::" +
                    row_id +
                    ": owner=" +
                    live.owner +
                    " != " +
                    exp_owner,
                  )
                }
                if live.evidence_lane != exp_lane || live.upgradable != exp_upg {
                  fail(
                    "Permanent boundary NonUpgradableEvidence policy tampered",
                    owner_ledger +
                    "::" +
                    row_id +
                    ": lane=" +
                    live.evidence_lane +
                    ", upgradable=" +
                    live.upgradable,
                  )
                }
                if live.block_sha256 != exp_sha {
                  fail(
                    "Permanent boundary block SHA-256 tampered",
                    owner_ledger +
                    "::" +
                    row_id +
                    ": live=" +
                    slice_ascii(live.block_sha256, 0, 12) +
                    " != pinned=" +
                    slice_ascii(exp_sha, 0, 12),
                  )
                }
              }
            }
        }
      }
    _ =>
      fail(
        "Permanent-boundary baseline inventory has empty pinned_boundaries",
        "pinned_boundaries[] missing or empty",
      )
  }
  findings
}
