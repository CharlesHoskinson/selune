///| V032-H-046: Mechanical permanent-boundary & native `<= L2` evidence ceiling
/// guard (`WD-BOUNDARY-001`, HIGH).
/// Compares active MARS ledgers against the compiled frozen authority digest and
/// exact 18-row permanent-boundary inventory at
/// `docs/crypto-assurance/primitive-manifests/permanent-boundaries-v032.json`
/// (`A1`-`A5`, `InstA1`-`InstA5`, `JasminSf023`/`024`, `WasmSign030/047/048/049`),
/// failing closed if the baseline inventory is altered, if any permanent
/// `NonUpgradableEvidence` row is altered or omitted, if any MARS block framing,
/// quote, or evidence-rank string is malformed, if a native implementation row
/// self-declares `scope model`, or if any native implementation claim exceeds `L2`,
/// while leaving independent aspirational `scope model` L3 mathematical
/// propositions untouched.

///| Frozen SHA-256 authority digest of
/// `docs/crypto-assurance/primitive-manifests/permanent-boundaries-v032.json`.
/// Compiled directly into Warden so a candidate cannot coordinate edits to both
/// the baseline JSON and active MARS ledgers (`R1-20`).
const FROZEN_PERMANENT_BOUNDARIES_V032_SHA256 : String = "c3e2b3c3591809d416d22468ec2efc14b9a83bccd9daa3c64640a0d0981bc9f7"

///| Exact required 18-row permanent-boundary ID set (`R1-20`).
fn frozen_required_permanent_boundary_ids() -> Array[String] {
  [
    "A1_ECDLP", "A2_SHA256_CR", "A2b_SHA256_RO", "A3_HMAC_SHA256_PRF",
    "A4_HardwareMicroarch", "A5_SingleFaultSelfVerify", "InstA1Ecdlp",
    "InstA2Sha256Cr", "InstA2bSha256Ro", "InstA3HmacSha256Prf",
    "InstA4HardwareMicroarch", "InstA5SingleFaultSelfVerify", "JasminSf023",
    "JasminSf024", "WasmSign030BrowserTrustBoundaries",
    "WasmSign047ProcessPlacementBoundary", "WasmSign048ErasureBoundary",
    "WasmSign049WholeStoreFreshnessBoundary",
  ]
}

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
  impl_lane : String
  model_ceiling : String
  evidence_level : String
  code_pins : Array[String]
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
/// Strictly requires a closing `"` with `end < len` (`B-16`) and rejects
/// unterminated quotes or unexpected trailing tokens when `allow_trailing == false`.
fn extract_strict_quoted_str(
  line : String,
  allow_trailing : Bool,
) -> Result[String, String] {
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
    return Err("missing opening double quote")
  }
  let mut end = start
  let mut escaped = false
  let mut closed = false
  while end < len {
    let b = raw[end]
    if escaped {
      escaped = false
    } else if b == b'\\' {
      escaped = true
    } else if b == b'"' {
      closed = true
      break
    }
    end = end + 1
  }
  if !closed || end >= len {
    return Err("unterminated double-quoted string")
  }
  if !allow_trailing {
    for k = end + 1; k < len; k = k + 1 {
      let b = raw[k]
      if b != b' ' && b != b'\t' && b != b'\r' {
        return Err("unexpected trailing tokens after closing quote")
      }
    }
  }
  Ok(slice_ascii(line, start, end))
}

///| Check whether a trimmed line starts an `assumption` or `requirement` block header.
fn is_req_or_assumption_header(t : String) -> Bool {
  t.has_prefix("assumption ") || t.has_prefix("requirement ")
}

///| Check whether a trimmed line starts a non-requirement MARS top-level block header.
fn is_other_mars_block_header(t : String) -> Bool {
  (
    t.has_prefix("policy ") ||
    t.has_prefix("constants ") ||
    t.has_prefix("trust ") ||
    t.has_prefix("evidence ") ||
    t.has_prefix("quint ") ||
    t.has_prefix("statement ")
  ) &&
  t.has_suffix(":")
}

///| Strictly canonicalize a relative `code_pin` path (`R2B-N1`):
/// collapses `.` and interior `..` segments, rejects empty paths, backslashes,
/// NUL bytes, leading `/` (absolute paths), and ANY `..` that escapes above root.
fn canonicalize_code_pin_path(raw_path : String) -> Result[String, String] {
  let s = trim_ascii(raw_path)
  if s == "" {
    return Err("empty code_pin path")
  }
  let raw = to_fixed_bytes(s)
  let len = raw.length()
  if raw[0] == b'/' {
    return Err("absolute code_pin path is forbidden")
  }
  for i = 0; i < len; i = i + 1 {
    if raw[i] == b'\\' || raw[i] == b'\x00' {
      return Err("disallowed path character in code_pin")
    }
  }
  let parts : Array[String] = []
  let mut seg_start = 0
  for i = 0; i <= len; i = i + 1 {
    if i == len || raw[i] == b'/' {
      let seg = slice_ascii(s, seg_start, i)
      if seg == ".." {
        if parts.length() == 0 {
          return Err("parent traversal '..' escapes repository root")
        }
        let _ = parts.pop()
      } else if seg != "" && seg != "." {
        parts.push(seg)
      }
      seg_start = i + 1
    }
  }
  if parts.length() == 0 {
    return Err("code_pin resolves to empty path")
  }
  let sb = StringBuilder()
  for i = 0; i < parts.length(); i = i + 1 {
    if i > 0 {
      sb.write_char('/')
    }
    sb.write_string(parts[i])
  }
  Ok(sb.to_string())
}

///| Resolve a `code_pin` path relative to its owning ledger path, rejecting
/// absolute paths, backslashes, NUL bytes, or `..` escapes above repo root.
fn resolve_code_pin_against_ledger_strict(
  ledger_path : String,
  raw_path : String,
) -> Result[String, String] {
  let s = trim_ascii(raw_path)
  if s == "" {
    return Err("empty code_pin path")
  }
  let raw = to_fixed_bytes(s)
  let len = raw.length()
  if raw[0] == b'/' {
    return Err("absolute code_pin path is forbidden")
  }
  for i = 0; i < len; i = i + 1 {
    if raw[i] == b'\\' || raw[i] == b'\x00' {
      return Err("disallowed path character in code_pin")
    }
  }
  let parts : Array[String] = []
  let b_raw = to_fixed_bytes(normalize_rel_path(ledger_path))
  let mut last_slash = -1
  for i = 0; i < b_raw.length(); i = i + 1 {
    if b_raw[i] == b'/' {
      last_slash = i
    }
  }
  if last_slash > 0 {
    let norm_l = normalize_rel_path(ledger_path)
    let mut b_start = 0
    for i = 0; i <= last_slash; i = i + 1 {
      if b_raw[i] == b'/' {
        let seg = slice_ascii(norm_l, b_start, i)
        if seg != "" && seg != "." {
          parts.push(seg)
        }
        b_start = i + 1
      }
    }
  }
  let mut seg_start = 0
  for i = 0; i <= len; i = i + 1 {
    if i == len || raw[i] == b'/' {
      let seg = slice_ascii(s, seg_start, i)
      if seg == ".." {
        if parts.length() == 0 {
          return Err("parent traversal '..' escapes repository root")
        }
        let _ = parts.pop()
      } else if seg != "" && seg != "." {
        parts.push(seg)
      }
      seg_start = i + 1
    }
  }
  if parts.length() == 0 {
    return Err("code_pin resolves to empty path")
  }
  let sb = StringBuilder()
  for i = 0; i < parts.length(); i = i + 1 {
    if i > 0 {
      sb.write_char('/')
    }
    sb.write_string(parts[i])
  }
  Ok(sb.to_string())
}

///| Return true ONLY when a canonicalized path has a non-empty basename with an
/// explicit formal proof/model suffix (`.lean`, `.qnt`, `.v`, `.tla`).
fn has_allowed_model_suffix(canon : String) -> Bool {
  let raw = to_fixed_bytes(canon)
  let mut last_slash = -1
  for i = 0; i < raw.length(); i = i + 1 {
    if raw[i] == b'/' {
      last_slash = i
    }
  }
  let base_len = raw.length() - (last_slash + 1)
  (canon.has_suffix(".lean") && base_len > 5) ||
  (canon.has_suffix(".qnt") && base_len > 4) ||
  (canon.has_suffix(".v") && base_len > 2) ||
  (canon.has_suffix(".tla") && base_len > 4)
}

///| Allowlist-inverted native `code_pin` classifier (`R2B-N1`).
/// Canonicalizes the relative path first, collapses interior `..`, and rejects
/// any remaining `..` traversal or leading `/` as unsafe native. A path is
/// classified as non-native (model-only) ONLY when its canonical path is
/// strictly under `spec/` or `models/` with an explicit proof/model suffix
/// (`.lean`, `.qnt`, `.v`, `.tla`). EVERY other path (`.jazz`, `.jinc`, `.s`,
/// `.ts`, `.rs`, `.c`, `.mbt`, `spec/../libs/x.mbt`, `./../x`, etc.) is NATIVE.
fn is_native_code_pin_path(raw_path : String) -> Bool {
  match canonicalize_code_pin_path(raw_path) {
    Err(_) => true
    Ok(canon) =>
      !(
        (canon.has_prefix("spec/") || canon.has_prefix("models/")) &&
        has_allowed_model_suffix(canon)
      )
  }
}

///| Check whether a row claiming `scope model` carries native implementation
/// indicators (`code_pin` to native or unsafe/traversal code, native/empirical
/// `x-evidence.lane`, or `x-evidence.impl-lane`/`x-evidence.impl-ceiling`).
fn native_impl_self_declaring_model_reason(blk : MarsParsedBlock) -> String? {
  if blk.scope != "model" {
    return None
  }
  if blk.impl_lane != "" || blk.impl_ceiling != "" {
    return Some(
      "declares implementation evidence metadata (impl-lane/impl-ceiling) under scope model",
    )
  }
  if blk.evidence_lane != "" &&
    blk.evidence_lane != "lean4" &&
    blk.evidence_lane != "quint" &&
    blk.evidence_lane != "NonUpgradableEvidence" {
    return Some(
      "native/empirical x-evidence.lane=\"" +
      blk.evidence_lane +
      "\" cannot self-declare scope model",
    )
  }
  for cp in blk.code_pins {
    match canonicalize_code_pin_path(cp) {
      Err(err_reason) =>
        return Some(
          "unsafe/traversal code_pin \"" +
          cp +
          "\" (" +
          err_reason +
          ") classified as native; cannot self-declare scope model",
        )
      Ok(canon) =>
        if is_native_code_pin_path(cp) {
          return Some(
            "native code_pin \"" +
            cp +
            "\" (canonical=\"" +
            canon +
            "\") cannot self-declare scope model",
          )
        }
    }
  }
  None
}

///| Parse attributes of a closed `assumption`/`requirement` block strictly:
/// rejects duplicate attribute keys (`B-02`), unterminated/malformed quotes
/// (`B-16`), and invalid `scope` tokens.
fn finalize_mars_block(
  ledger_path : String,
  cur_kind : String,
  cur_id : String,
  cur_lines : Array[String],
  parse_errors : Array[String],
) -> MarsParsedBlock {
  let sb = StringBuilder()
  for idx = 0; idx < cur_lines.length(); idx = idx + 1 {
    if idx > 0 {
      sb.write_char('\n')
    }
    sb.write_string(cur_lines[idx])
  }
  let sha = sha256_utf8_hex(sb.to_string())
  let seen_keys : Map[String, Bool] = Map([])
  let mut status = ""
  let mut scope = ""
  let mut owner = ""
  let mut lane = ""
  let mut upgradable = ""
  let mut ceiling = ""
  let mut impl_ceiling = ""
  let mut impl_lane = ""
  let mut model_ceiling = ""
  let mut level = ""
  let code_pins : Array[String] = []

  let record_key = fn(key : String) -> Bool {
    match seen_keys.get(key) {
      Some(true) => {
        parse_errors.push(
          ledger_path +
          "::" +
          cur_id +
          ": duplicate attribute key '" +
          key +
          "' in " +
          cur_kind +
          " block",
        )
        false
      }
      _ => {
        seen_keys[key] = true
        true
      }
    }
  }

  for idx = 1; idx + 1 < cur_lines.length(); idx = idx + 1 {
    let bl = cur_lines[idx]
    let bt = trim_ascii(bl)
    if bt == "" || bt.has_prefix("--") {
      continue
    }
    if bt.has_prefix("status ") {
      let _ = record_key("status")
      let toks = split_ascii_ws_tokens(bt)
      if toks.length() >= 2 {
        status = toks[1]
      } else {
        parse_errors.push(
          ledger_path + "::" + cur_id + ": empty status attribute",
        )
      }
      if bt.contains("\"") {
        match extract_strict_quoted_str(bt, false) {
          Ok(_) => ()
          Err(e) =>
            parse_errors.push(
              ledger_path +
              "::" +
              cur_id +
              ": malformed quoted string in status (" +
              e +
              ")",
            )
        }
      }
    } else if bt.has_prefix("scope ") {
      let _ = record_key("scope")
      let toks = split_ascii_ws_tokens(bt)
      if toks.length() != 2 {
        parse_errors.push(
          ledger_path +
          "::" +
          cur_id +
          ": malformed scope attribute '" +
          bt +
          "'",
        )
      } else {
        scope = toks[1]
        if scope != "model" && scope != "implementation" {
          parse_errors.push(
            ledger_path +
            "::" +
            cur_id +
            ": unknown scope '" +
            scope +
            "' (expected 'model' or 'implementation')",
          )
        }
      }
    } else if bt.has_prefix("owner ") {
      let _ = record_key("owner")
      match extract_strict_quoted_str(bt, false) {
        Ok(v) => owner = v
        Err(e) =>
          parse_errors.push(
            ledger_path +
            "::" +
            cur_id +
            ": malformed owner quote (" +
            e +
            ")",
          )
      }
    } else if bt.has_prefix("x-evidence.lane ") {
      let _ = record_key("x-evidence.lane")
      match extract_strict_quoted_str(bt, false) {
        Ok(v) => lane = v
        Err(e) =>
          parse_errors.push(
            ledger_path +
            "::" +
            cur_id +
            ": malformed x-evidence.lane quote (" +
            e +
            ")",
          )
      }
    } else if bt.has_prefix("x-evidence.upgradable ") {
      let _ = record_key("x-evidence.upgradable")
      match extract_strict_quoted_str(bt, false) {
        Ok(v) => upgradable = v
        Err(e) =>
          parse_errors.push(
            ledger_path +
            "::" +
            cur_id +
            ": malformed x-evidence.upgradable quote (" +
            e +
            ")",
          )
      }
    } else if bt.has_prefix("x-evidence.ceiling ") {
      let _ = record_key("x-evidence.ceiling")
      match extract_strict_quoted_str(bt, false) {
        Ok(v) => ceiling = v
        Err(e) =>
          parse_errors.push(
            ledger_path +
            "::" +
            cur_id +
            ": malformed x-evidence.ceiling quote (" +
            e +
            ")",
          )
      }
    } else if bt.has_prefix("x-evidence.impl-ceiling ") {
      let _ = record_key("x-evidence.impl-ceiling")
      match extract_strict_quoted_str(bt, false) {
        Ok(v) => impl_ceiling = v
        Err(e) =>
          parse_errors.push(
            ledger_path +
            "::" +
            cur_id +
            ": malformed x-evidence.impl-ceiling quote (" +
            e +
            ")",
          )
      }
    } else if bt.has_prefix("x-evidence.impl-lane ") {
      let _ = record_key("x-evidence.impl-lane")
      match extract_strict_quoted_str(bt, false) {
        Ok(v) => impl_lane = v
        Err(e) =>
          parse_errors.push(
            ledger_path +
            "::" +
            cur_id +
            ": malformed x-evidence.impl-lane quote (" +
            e +
            ")",
          )
      }
    } else if bt.has_prefix("x-evidence.model-ceiling ") {
      let _ = record_key("x-evidence.model-ceiling")
      match extract_strict_quoted_str(bt, false) {
        Ok(v) => model_ceiling = v
        Err(e) =>
          parse_errors.push(
            ledger_path +
            "::" +
            cur_id +
            ": malformed x-evidence.model-ceiling quote (" +
            e +
            ")",
          )
      }
    } else if bt.has_prefix("x-evidence.level ") {
      let _ = record_key("x-evidence.level")
      match extract_strict_quoted_str(bt, false) {
        Ok(v) => level = v
        Err(e) =>
          parse_errors.push(
            ledger_path +
            "::" +
            cur_id +
            ": malformed x-evidence.level quote (" +
            e +
            ")",
          )
      }
    } else if bt.has_prefix("code_pin ") {
      match extract_strict_quoted_str(bt, true) {
        Ok(v) => code_pins.push(v)
        Err(e) =>
          parse_errors.push(
            ledger_path +
            "::" +
            cur_id +
            ": malformed code_pin quote (" +
            e +
            ")",
          )
      }
    }
  }

  {
    kind: cur_kind,
    row_id: cur_id,
    status,
    scope,
    owner,
    evidence_lane: lane,
    upgradable,
    evidence_ceiling: ceiling,
    impl_ceiling,
    impl_lane,
    model_ceiling,
    evidence_level: level,
    code_pins,
    block_sha256: sha,
  }
}

///| Parse all `assumption <ID>` and `requirement <ID>` blocks in a MARS file,
/// matching the canonical trailing-ws-trimmed LF SHA-256 digest of each block,
/// while strictly diagnosing framing defects (`B-02`, `B-16`):
/// (a) a new block header appearing while `in_block` (or inside another block),
/// (b) EOF reached while `in_block` (or inside another block),
/// (c) duplicate attribute keys inside a block,
/// (d) unterminated/malformed quoted strings (`end < len`),
/// (e) indented/unknown nesting of block headers or `end`.
fn parse_mars_blocks(
  ledger_path : String,
  content : String,
) -> (Array[MarsParsedBlock], Array[String]) {
  let out : Array[MarsParsedBlock] = []
  let parse_errors : Array[String] = []
  let lines = split_lines(content)
  let mut in_block = false
  let mut in_other_block = false
  let mut other_header = ""
  let mut cur_kind = ""
  let mut cur_id = ""
  let mut cur_lines : Array[String] = []

  let extract_header_id = fn(t : String) -> (String, String)? {
    let toks = split_ascii_ws_tokens(t)
    if toks.length() < 2 {
      return None
    }
    let mut id_tok = toks[1]
    if id_tok.has_suffix(":") {
      let ib = to_fixed_bytes(id_tok)
      id_tok = slice_ascii(id_tok, 0, ib.length() - 1)
    }
    if id_tok == "" {
      None
    } else {
      Some((toks[0], id_tok))
    }
  }

  for idx = 0; idx < lines.length(); idx = idx + 1 {
    let line_no = idx + 1
    let line = trim_trailing_ws(lines[idx])
    let t = trim_ascii(line)
    if !in_block {
      if t == "" || t.has_prefix("--") {
        continue
      }
      if in_other_block {
        if t == "end" {
          if line != "end" {
            parse_errors.push(
              ledger_path +
              ":" +
              line_no.to_string() +
              ": indented 'end' inside block '" +
              other_header +
              "'",
            )
          } else {
            in_other_block = false
            other_header = ""
          }
        } else if is_req_or_assumption_header(t) ||
          is_other_mars_block_header(t) {
          parse_errors.push(
            ledger_path +
            ":" +
            line_no.to_string() +
            ": new block header '" +
            t +
            "' before closing 'end' of '" +
            other_header +
            "'",
          )
          in_other_block = false
          other_header = ""
          if is_req_or_assumption_header(t) {
            match extract_header_id(t) {
              Some((k, id_tok)) => {
                in_block = true
                cur_kind = k
                cur_id = id_tok
                cur_lines = [line]
              }
              None =>
                parse_errors.push(
                  ledger_path +
                  ":" +
                  line_no.to_string() +
                  ": malformed block header '" +
                  t +
                  "'",
                )
            }
          } else {
            in_other_block = true
            other_header = t
          }
        }
      } else if is_req_or_assumption_header(t) {
        if line != t {
          parse_errors.push(
            ledger_path +
            ":" +
            line_no.to_string() +
            ": indented block header '" +
            t +
            "' (unexpected nesting)",
          )
        }
        match extract_header_id(t) {
          Some((k, id_tok)) => {
            in_block = true
            cur_kind = k
            cur_id = id_tok
            cur_lines = [line]
          }
          None =>
            parse_errors.push(
              ledger_path +
              ":" +
              line_no.to_string() +
              ": malformed block header '" +
              t +
              "'",
            )
        }
      } else if is_other_mars_block_header(t) {
        if line != t {
          parse_errors.push(
            ledger_path +
            ":" +
            line_no.to_string() +
            ": indented block header '" +
            t +
            "' (unexpected nesting)",
          )
        }
        in_other_block = true
        other_header = t
      } else if t == "end" {
        parse_errors.push(
          ledger_path +
          ":" +
          line_no.to_string() +
          ": stray 'end' outside any MARS block",
        )
      }
    } else {
      if !t.has_prefix("--") &&
        (is_req_or_assumption_header(t) || is_other_mars_block_header(t)) {
        parse_errors.push(
          ledger_path +
          ":" +
          line_no.to_string() +
          ": new block header '" +
          t +
          "' while inside unclosed " +
          cur_kind +
          " " +
          cur_id,
        )
        // Abort unclosed block and start the new block so downstream rows remain audited
        in_block = false
        cur_kind = ""
        cur_id = ""
        cur_lines = []
        if is_req_or_assumption_header(t) {
          match extract_header_id(t) {
            Some((k, id_tok)) => {
              in_block = true
              cur_kind = k
              cur_id = id_tok
              cur_lines = [line]
            }
            None => ()
          }
        } else {
          in_other_block = true
          other_header = t
        }
        continue
      }
      if t == "end" {
        if line != "end" {
          parse_errors.push(
            ledger_path +
            ":" +
            line_no.to_string() +
            ": indented/nested 'end' inside " +
            cur_kind +
            " " +
            cur_id,
          )
          cur_lines.push(line)
        } else {
          cur_lines.push(line)
          out.push(
            finalize_mars_block(
              ledger_path,
              cur_kind,
              cur_id,
              cur_lines,
              parse_errors,
            ),
          )
          in_block = false
          cur_kind = ""
          cur_id = ""
          cur_lines = []
        }
      } else {
        cur_lines.push(line)
      }
    }
  }
  if in_block {
    parse_errors.push(
      ledger_path +
      ": EOF reached while inside unclosed " +
      cur_kind +
      " " +
      cur_id +
      " (missing 'end')",
    )
  }
  if in_other_block {
    parse_errors.push(
      ledger_path +
      ": EOF reached while inside unclosed block '" +
      other_header +
      "' (missing 'end')",
    )
  }
  (out, parse_errors)
}

///| Strictly return numeric evidence rank ONLY for exact strings
/// `"L0"`, `"L1"`, `"L2"`, `"L3"`, `"L4"` (`B-01`).
/// Any other string returns `-1` and MUST fail closed at the caller.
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
  } else {
    -1
  }
}

///| Internal core evaluator parameterized by expected baseline SHA-256 and required
/// row ID set so public `check_permanent_boundaries_and_l2_ceiling` always enforces
/// the compiled frozen v0.3.2 authority while whitebox unit tests can also probe
/// isolated synthetic fixtures cleanly.
fn check_permanent_boundaries_core(
  baseline_exists : Bool,
  baseline_content : String,
  mars_ledgers : Map[String, String],
  expected_baseline_sha256 : String,
  required_ids : Array[String],
) -> Array[Finding] {
  let findings : Array[Finding] = []
  let fail = fn(title : String, ev : String) {
    findings.push({
      id: "WD-BOUNDARY-001",
      category: "permanent-boundary",
      severity: Severity::High,
      title,
      evidence: ev,
      remediation: "Preserve every pinned permanent NonUpgradableEvidence row verbatim in its owning ledger, keep docs/crypto-assurance/primitive-manifests/permanent-boundaries-v032.json at its frozen SHA-256 authority, keep MARS framing/quotes/ranks strict, and keep all native implementation evidence ceilings at or below L2.",
    })
  }

  if !baseline_exists || trim_ascii(baseline_content) == "" {
    fail(
      "Permanent-boundary baseline inventory missing",
      "docs/crypto-assurance/primitive-manifests/permanent-boundaries-v032.json missing or empty",
    )
    return findings
  }

  // R1-20: Verify frozen compiled baseline authority digest before trusting JSON contents
  let actual_baseline_sha = sha256_utf8_hex(baseline_content)
  if !is_exact_sha256_lower_hex(expected_baseline_sha256) ||
    actual_baseline_sha != expected_baseline_sha256 {
    fail(
      "Permanent-boundary baseline inventory drifted from frozen compiled SHA-256 authority",
      "docs/crypto-assurance/primitive-manifests/permanent-boundaries-v032.json: live=" +
      slice_ascii(actual_baseline_sha, 0, 12) +
      " != frozen=" +
      slice_ascii(expected_baseline_sha256, 0, 12),
    )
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
          "Baseline inventory has invalid or >L2 native_implementation_max_ceiling",
          "native_implementation_max_ceiling=" +
          lvl +
          " (must be exact L0, L1, or L2)",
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

  // Parse every active MARS ledger strictly into block lookup maps
  let parsed_ledgers : Map[String, Map[String, MarsParsedBlock]] = Map([])
  mars_ledgers.each(fn(lpath, lcontent) {
    let norm_l = normalize_rel_path(lpath)
    let (blocks, parse_errors) = parse_mars_blocks(norm_l, lcontent)
    for perr in parse_errors {
      fail("Malformed MARS block framing, attribute, or quote syntax", perr)
    }
    let bmap : Map[String, MarsParsedBlock] = Map([])
    for blk in blocks {
      match bmap.get(blk.row_id) {
        Some(_) =>
          fail(
            "Duplicate MARS row_id in ledger",
            norm_l + "::" + blk.row_id + " declared more than once",
          )
        None => bmap[blk.row_id] = blk
      }

      // Reject unsafe/absolute/root-escaping code_pins on non-model rows (R2B-N1)
      if blk.scope != "model" {
        for cp in blk.code_pins {
          match resolve_code_pin_against_ledger_strict(norm_l, cp) {
            Err(err_reason) =>
              fail(
                "Unsafe traversal or absolute code_pin path rejected",
                norm_l +
                "::" +
                blk.row_id +
                ": code_pin \"" +
                cp +
                "\" (" +
                err_reason +
                ")",
              )
            Ok(_) => ()
          }
        }
      }

      // Reject native implementation rows attempting to self-declare `scope model` (B-02, R2B-N1)
      let mut effective_native_impl = blk.scope == "implementation" ||
        (blk.kind == "requirement" && blk.scope != "model")
      match native_impl_self_declaring_model_reason(blk) {
        Some(reason) => {
          fail(
            "Native implementation row illegally self-declares scope model",
            norm_l + "::" + blk.row_id + ": " + reason,
          )
          effective_native_impl = true
        }
        None => ()
      }

      // Exact evidence rank enforcement (B-01): reject ANY non-empty rank outside L0..L4,
      // and enforce <= max_native_rank on every native implementation row.
      if trim_ascii(blk.evidence_ceiling) != "" {
        let rc = parse_evidence_rank(blk.evidence_ceiling)
        if rc < 0 {
          fail(
            "Malformed x-evidence.ceiling rank (must be exact L0..L4)",
            norm_l +
            "::" +
            blk.row_id +
            " (x-evidence.ceiling=\"" +
            blk.evidence_ceiling +
            "\")",
          )
        } else if effective_native_impl && rc > max_native_rank {
          fail(
            "Native implementation row exceeds L2 evidence ceiling",
            norm_l +
            "::" +
            blk.row_id +
            " (scope=" +
            blk.scope +
            ", x-evidence.ceiling=" +
            blk.evidence_ceiling +
            " > L2)",
          )
        }
      }
      if trim_ascii(blk.evidence_level) != "" {
        let rl = parse_evidence_rank(blk.evidence_level)
        if rl < 0 {
          fail(
            "Malformed x-evidence.level rank (must be exact L0..L4)",
            norm_l +
            "::" +
            blk.row_id +
            " (x-evidence.level=\"" +
            blk.evidence_level +
            "\")",
          )
        } else if effective_native_impl && rl > max_native_rank {
          fail(
            "Native implementation row claims evidence level above L2",
            norm_l +
            "::" +
            blk.row_id +
            " (scope=" +
            blk.scope +
            ", x-evidence.level=" +
            blk.evidence_level +
            " > L2)",
          )
        }
      }
      if trim_ascii(blk.impl_ceiling) != "" {
        let ric = parse_evidence_rank(blk.impl_ceiling)
        if ric < 0 {
          fail(
            "Malformed x-evidence.impl-ceiling rank (must be exact L0..L4)",
            norm_l +
            "::" +
            blk.row_id +
            " (x-evidence.impl-ceiling=\"" +
            blk.impl_ceiling +
            "\")",
          )
        } else if ric > max_native_rank {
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
      if trim_ascii(blk.model_ceiling) != "" {
        let rmc = parse_evidence_rank(blk.model_ceiling)
        if rmc < 0 {
          fail(
            "Malformed x-evidence.model-ceiling rank (must be exact L0..L4)",
            norm_l +
            "::" +
            blk.row_id +
            " (x-evidence.model-ceiling=\"" +
            blk.model_ceiling +
            "\")",
          )
        }
      }
    }
    parsed_ledgers[norm_l] = bmap
  })

  // Build required ID lookup set for exact set equality & uniqueness enforcement (R1-20)
  let required_set : Map[String, Bool] = Map([])
  for rid in required_ids {
    required_set[rid] = true
  }
  let seen_boundary_ids : Map[String, Bool] = Map([])

  // Verify every SHA-256-pinned permanent boundary row verbatim
  match wjson_get(root, "pinned_boundaries") {
    Some(JArr(rows)) if rows.length() > 0 =>
      for row in rows {
        let row_id = match wjson_get_str(row, "row_id") {
          Some(s) if s != "" => s
          _ => {
            fail(
              "Pinned boundary entry missing row_id",
              "pinned_boundaries[] missing row_id",
            )
            continue
          }
        }
        match seen_boundary_ids.get(row_id) {
          Some(true) => {
            fail(
              "Duplicate row_id in permanent-boundary inventory",
              "pinned_boundaries[] contains duplicate row_id '" + row_id + "'",
            )
            continue
          }
          _ => seen_boundary_ids[row_id] = true
        }
        match required_set.get(row_id) {
          Some(true) => ()
          _ =>
            fail(
              "Unexpected permanent-boundary row_id outside frozen 18-row set",
              "pinned_boundaries[] contains unexpected row_id '" + row_id + "'",
            )
        }
        let owner_ledger = match wjson_get_str(row, "owner_ledger") {
          Some(s) if s != "" => normalize_rel_path(s)
          _ => {
            fail(
              "Pinned boundary entry missing owner_ledger",
              row_id + ": missing owner_ledger",
            )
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
          None => ""
        }
        let exp_upg = match wjson_get_str(row, "upgradable") {
          Some(s) => s
          None => ""
        }
        let exp_policy = match wjson_get_str(row, "admission_policy") {
          Some(s) => s
          None => ""
        }
        if exp_lane != "NonUpgradableEvidence" || exp_upg != "false" {
          fail(
            "Pinned boundary inventory relaxes NonUpgradableEvidence policy",
            owner_ledger +
            "::" +
            row_id +
            ": evidence_lane=" +
            exp_lane +
            ", upgradable=" +
            exp_upg,
          )
        }
        if exp_policy != "permanent_non_upgradable_open_boundary" {
          fail(
            "Pinned boundary inventory missing permanent admission_policy",
            owner_ledger +
            "::" +
            row_id +
            ": admission_policy=" +
            exp_policy,
          )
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
                if live.evidence_lane != "NonUpgradableEvidence" ||
                  live.upgradable != "false" {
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

  // Enforce exact set equality: every one of the required permanent IDs MUST be present
  for req_id in required_ids {
    match seen_boundary_ids.get(req_id) {
      Some(true) => ()
      _ =>
        fail(
          "Required permanent-boundary row omitted from baseline inventory",
          "missing required permanent boundary row_id '" + req_id + "'",
        )
    }
  }
  findings
}

///| V032-H-046 (`WD-BOUNDARY-001`, HIGH): Enforce the compiled frozen SHA-256
/// authority and exact 18-row permanent boundary inventory (`A1`-`A5`,
/// `InstA1`-`InstA5`, `JasminSf023`/`024`, `WasmSign030/047/048/049`) and reject
/// any native implementation evidence claim above `L2`, malformed evidence rank,
/// MARS framing/quote error, or native implementation row self-declaring
/// `scope model`, while leaving independent aspirational `scope model` `L3`
/// mathematical propositions untouched.
pub fn check_permanent_boundaries_and_l2_ceiling(
  baseline_exists : Bool,
  baseline_content : String,
  mars_ledgers : Map[String, String],
) -> Array[Finding] {
  check_permanent_boundaries_core(
    baseline_exists,
    baseline_content,
    mars_ledgers,
    FROZEN_PERMANENT_BOUNDARIES_V032_SHA256,
    frozen_required_permanent_boundary_ids(),
  )
}
