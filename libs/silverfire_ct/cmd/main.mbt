///|
/// Pure-MoonBit linked-binary `objdump -d` constant-time audit CLI (`V032-H-001`,
/// `V032-H-002`, `V032-H-004`, `V032-H-042`) backing `./bin/selune ct-gate` Stage 4.
/// Executes `@native_runner.run_objdump_scan_binary` + `@sfct.verify_objdump_scan_gate`
/// (+ optional SafeGCD30 / Fe9 small-mul identity gates) and emits canonical JSON.

///|
extern "c" fn ffi_exit(code : Int) -> Unit = "exit"

///|
fn json_escape_cli(s : String) -> String {
  let sb = StringBuilder(capacity=s.length() + 8)
  for c in s {
    if c == '"' {
      sb.write_string("\\\"")
    } else if c == '\\' {
      sb.write_string("\\\\")
    } else if c == '\n' {
      sb.write_string("\\n")
    } else if c == '\r' {
      sb.write_string("\\r")
    } else if c == '\t' {
      sb.write_string("\\t")
    } else {
      sb.write_char(c)
    }
  }
  sb.to_string()
}

///|
fn json_q(s : String) -> String {
  "\"" + json_escape_cli(s) + "\""
}

///|
fn json_str_arr(items : Array[String]) -> String {
  let sb = StringBuilder(capacity=items.length() * 24 + 4)
  sb.write_char('[')
  for i = 0; i < items.length(); i = i + 1 {
    if i > 0 {
      sb.write_char(',')
    }
    sb.write_string(json_q(items[i]))
  }
  sb.write_char(']')
  sb.to_string()
}

///|
fn split_char(s : String, sep : Char) -> Array[String] {
  let out : Array[String] = []
  let sb = StringBuilder(capacity=32)
  for c in s {
    if c == sep {
      out.push(sb.to_string())
      sb.reset()
    } else {
      sb.write_char(c)
    }
  }
  out.push(sb.to_string())
  out
}

///|
fn split_once_char(s : String, sep : Char) -> (String, String)? {
  let left = StringBuilder(capacity=32)
  let right = StringBuilder(capacity=32)
  let mut found = false
  for c in s {
    if !found && c == sep {
      found = true
    } else if !found {
      left.write_char(c)
    } else {
      right.write_char(c)
    }
  }
  if found {
    Some((left.to_string(), right.to_string()))
  } else {
    None
  }
}

///|
fn policy_name(p : @sfct.SymbolCtPolicy) -> String {
  match p {
    StrictBranchless => "StrictBranchless"
    PublicCountedLoop => "PublicCountedLoop"
    DivisionFreeCt => "DivisionFreeCt"
    Excluded => "Excluded"
  }
}

///|
fn hex_u64_cli(v : UInt64) -> String {
  if v == 0UL {
    return "0"
  }
  let lut = "0123456789abcdef"
  let digits : Array[Char] = []
  let mut cur = v
  while cur > 0UL {
    digits.push(lut.get_char((cur & 0xFUL).to_int()).unwrap())
    cur = cur >> 4
  }
  let sb = StringBuilder(capacity=digits.length())
  for i = digits.length() - 1; i >= 0; i = i - 1 {
    sb.write_char(digits[i])
  }
  sb.to_string()
}

///|
fn range_to_json(r : @sfct.AuditedSymbolRange) -> String {
  let sb = StringBuilder(capacity=192)
  sb.write_string("{\"symbol\":")
  sb.write_string(json_q(r.symbol))
  sb.write_string(",\"canonical_name\":")
  sb.write_string(json_q(r.canonical_name))
  sb.write_string(",\"start_addr\":\"0x")
  sb.write_string(hex_u64_cli(r.start_addr))
  sb.write_string("\",\"end_addr\":\"0x")
  sb.write_string(hex_u64_cli(r.end_addr))
  sb.write_string("\",\"instruction_count\":")
  sb.write_string(r.instruction_count.to_string())
  sb.write_string(",\"policy\":")
  sb.write_string(json_q(policy_name(r.policy)))
  sb.write_string(",\"passed\":")
  sb.write_string(if r.passed { "true" } else { "false" })
  sb.write_string(",\"inlined_into\":")
  sb.write_string(json_q(r.inlined_into))
  sb.write_char('}')
  sb.to_string()
}

///|
fn ranges_to_json(ranges : Array[@sfct.AuditedSymbolRange]) -> String {
  let sb = StringBuilder(capacity=ranges.length() * 128 + 4)
  sb.write_char('[')
  for i = 0; i < ranges.length(); i = i + 1 {
    if i > 0 {
      sb.write_char(',')
    }
    sb.write_string(range_to_json(ranges[i]))
  }
  sb.write_char(']')
  sb.to_string()
}

///|
fn usage_cli() -> Unit {
  println(
    "Usage: sf_ct_audit --binary <PATH> --expected-sha256 sha256:<HEX> [--profile generic|ecdsa|shipped-signer|safegcd30] [--require-family NAME=p1,p2] [--require-safegcd30] [--inlined-binding ROUTINE=HOST] [--require-fe9-small] [--symbol-substr PAT] [--strict-branchless PAT] [--no-zero-bit PAT]",
  )
}

///|
fn main {
  let args = @env.args()
  let mut binary_path = ""
  let mut expected_sha256_arg = ""
  let mut profile = "generic"
  let mut require_safegcd30 = false
  let mut require_fe9_small = false
  let custom_families : Array[(String, Array[String])] = []
  let inlined_bindings : Array[(String, String)] = []
  let extra_symbol_substrings : Array[String] = []
  let extra_strict_substrings : Array[String] = []
  let extra_no_zb_substrings : Array[String] = []

  let mut i = 1
  while i < args.length() {
    let a = args[i]
    if a == "-h" || a == "--help" {
      usage_cli()
      return
    } else if a == "--binary" && i + 1 < args.length() {
      binary_path = args[i + 1]
      i = i + 2
    } else if a == "--expected-sha256" && i + 1 < args.length() {
      expected_sha256_arg = args[i + 1]
      i = i + 2
    } else if a == "--profile" && i + 1 < args.length() {
      profile = args[i + 1]
      i = i + 2
    } else if a == "--require-family" && i + 1 < args.length() {
      match split_once_char(args[i + 1], '=') {
        Some((fname, pats_csv)) =>
          custom_families.push((fname, split_char(pats_csv, ',')))
        None => {
          println(
            "{\"passed\":false,\"gate_error\":\"invalid --require-family format (expected NAME=p1,p2)\"}",
          )
          ffi_exit(2)
        }
      }
      i = i + 2
    } else if a == "--require-safegcd30" {
      require_safegcd30 = true
      i = i + 1
    } else if a == "--require-fe9-small" {
      require_fe9_small = true
      i = i + 1
    } else if a == "--inlined-binding" && i + 1 < args.length() {
      match split_once_char(args[i + 1], '=') {
        Some((routine, host)) => inlined_bindings.push((routine, host))
        None => {
          println(
            "{\"passed\":false,\"gate_error\":\"invalid --inlined-binding format (expected ROUTINE=HOST)\"}",
          )
          ffi_exit(2)
        }
      }
      i = i + 2
    } else if a == "--symbol-substr" && i + 1 < args.length() {
      extra_symbol_substrings.push(args[i + 1])
      i = i + 2
    } else if a == "--strict-branchless" && i + 1 < args.length() {
      extra_strict_substrings.push(args[i + 1])
      i = i + 2
    } else if a == "--no-zero-bit" && i + 1 < args.length() {
      extra_no_zb_substrings.push(args[i + 1])
      i = i + 2
    } else {
      println(
        "{\"passed\":false,\"gate_error\":" +
        json_q("unknown or incomplete argument: " + a) +
        "}",
      )
      ffi_exit(2)
    }
  }

  if binary_path.length() == 0 {
    println(
      "{\"passed\":false,\"scan_executed\":false,\"gate_errors\":[\"--binary <PATH> is required\"]}",
    )
    ffi_exit(2)
  }
  if expected_sha256_arg.length() == 0 {
    println(
      "{\"passed\":false,\"scan_executed\":false,\"gate_errors\":[\"--expected-sha256 sha256:<64-hex> is required (refusing to substitute observed binary digest as expected)\"]}",
    )
    ffi_exit(2)
  }
  let expected_digest = if expected_sha256_arg.has_prefix("sha256:") {
    expected_sha256_arg
  } else {
    "sha256:" + expected_sha256_arg
  }
  if expected_digest.length() != 71 {
    println(
      "{\"passed\":false,\"scan_executed\":false,\"gate_errors\":[" +
      json_q(
        "malformed --expected-sha256 pin (expected sha256:<64-hex>): " +
        expected_digest,
      ) +
      "]}",
    )
    ffi_exit(2)
  }

  let sym_substrings = @sfct.default_ct_symbol_substrings()
  for p in extra_symbol_substrings {
    sym_substrings.push(p)
  }
  let strict_substrings = @sfct.default_strict_branchless_substrings()
  for p in extra_strict_substrings {
    strict_substrings.push(p)
  }
  let no_zb_substrings = @sfct.default_no_zero_bit_branch_substrings()
  for p in extra_no_zb_substrings {
    no_zb_substrings.push(p)
  }

  let objdump_path = @native_runner.resolve_objdump_path()
  let objdump_sha256 = match @native_runner.objdump_sha256_hex() {
    Some(h) => "sha256:" + h
    None => ""
  }
  let objdump_version = @native_runner.objdump_version()

  let scan = @native_runner.run_objdump_scan_binary(
    binary_path,
    symbol_substrings=sym_substrings,
    strict_branchless_substrings=strict_substrings,
    no_zero_bit_branch_substrings=no_zb_substrings,
  )

  let required_families : Array[(String, Array[String])] = if profile == "ecdsa" {
    @sfct.default_required_ecdsa_symbol_families()
  } else if profile == "shipped-signer" {
    @sfct.default_required_shipped_signer_symbol_families()
  } else if profile == "safegcd30" {
    @sfct.default_required_safegcd30_symbol_families()
  } else if profile == "generic" {
    []
  } else {
    println(
      "{\"passed\":false,\"gate_error\":" +
      json_q("unknown --profile: " + profile) +
      "}",
    )
    ffi_exit(2)
    []
  }
  for fam in custom_families {
    required_families.push(fam)
  }

  let gate_errors : Array[String] = []
  match
    @sfct.verify_objdump_scan_gate(
      scan,
      expected_digest,
      required_symbol_families=required_families,
    ) {
    Ok(_) => ()
    Err(e) => gate_errors.push(e)
  }

  let mut safegcd30_ranges : Array[@sfct.AuditedSymbolRange] = []
  if require_safegcd30 {
    match
      @sfct.verify_safegcd30_objdump_scan_gate(
        scan,
        expected_digest,
        inlined_bindings~,
      ) {
      Ok(rs) => safegcd30_ranges = rs
      Err(e) => gate_errors.push(e)
    }
  }

  let mut fe9_ranges : Array[@sfct.AuditedSymbolRange] = []
  if require_fe9_small {
    match @sfct.verify_fe9_mul_small_identity_gate(scan, expected_digest) {
      Ok(rs) => fe9_ranges = rs
      Err(e) => gate_errors.push(e)
    }
  }

  let passed = gate_errors.is_empty()
  let family_names : Array[String] = []
  for fam in required_families {
    let (fname, _) = fam
    family_names.push(fname)
  }

  let sb = StringBuilder(capacity=2048)
  sb.write_string("{\"passed\":")
  sb.write_string(if passed { "true" } else { "false" })
  sb.write_string(",\"profile\":")
  sb.write_string(json_q(profile))
  sb.write_string(",\"target_binary_path\":")
  sb.write_string(json_q(scan.target_binary_path))
  sb.write_string(",\"target_binary_sha256\":")
  sb.write_string(json_q(scan.target_binary_sha256))
  sb.write_string(",\"expected_binary_sha256\":")
  sb.write_string(json_q(expected_digest))
  sb.write_string(",\"tool_name\":")
  sb.write_string(json_q(scan.tool_name))
  sb.write_string(",\"objdump_path\":")
  sb.write_string(json_q(objdump_path))
  sb.write_string(",\"objdump_sha256\":")
  sb.write_string(json_q(objdump_sha256))
  sb.write_string(",\"objdump_version\":")
  sb.write_string(json_q(objdump_version))
  sb.write_string(",\"scan_executed\":")
  sb.write_string(if scan.scan_executed { "true" } else { "false" })
  sb.write_string(",\"scanned_symbol_count\":")
  sb.write_string(scan.scanned_symbol_count.to_string())
  sb.write_string(",\"scanned_instruction_count\":")
  sb.write_string(scan.scanned_instruction_count.to_string())
  sb.write_string(",\"branchless_kernel_count\":")
  sb.write_string(scan.branchless_kernel_count.to_string())
  sb.write_string(",\"mul_instruction_count\":")
  sb.write_string(scan.mul_instruction_count.to_string())
  sb.write_string(",\"branch_leak_count\":")
  sb.write_string(scan.branch_leak_count.to_string())
  sb.write_string(",\"required_families_checked\":")
  sb.write_string(json_str_arr(family_names))
  sb.write_string(",\"gate_errors\":")
  sb.write_string(json_str_arr(gate_errors))
  sb.write_string(",\"resolution_errors\":")
  sb.write_string(json_str_arr(scan.resolution_errors))
  sb.write_string(",\"flagged_instructions\":")
  sb.write_string(json_str_arr(scan.flagged_instructions))
  sb.write_string(",\"flagged_findings\":")
  sb.write_string(json_str_arr(scan.flagged_findings))
  sb.write_string(",\"safegcd30_ranges\":")
  sb.write_string(ranges_to_json(safegcd30_ranges))
  sb.write_string(",\"fe9_small_ranges\":")
  sb.write_string(ranges_to_json(fe9_ranges))
  sb.write_char('}')
  println(sb.to_string())
  if !passed {
    ffi_exit(1)
  }
}
