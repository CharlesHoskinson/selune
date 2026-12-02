///|
/// Portable static `objdump -d` disassembly parser and fail-closed audit gate
/// (builds and tests on all 4 targets: `native`, `wasm`, `wasm-gc`, `js`).
///
/// Enforces that top-tier `TargetVerified` receipts NEVER rely on operator CLI
/// defaults or unexecuted scans: a real `objdump -d` run over the exact target
/// binary (matched by SHA-256) MUST scan >= 1 CT symbol with 0 forbidden
/// variable-time divisions and 0 secret-dependent conditional branches in
/// branchless CT kernels.

///|
/// Structured result of an actual `objdump -d` disassembly scan over a native binary.
#derive(Eq, Debug)
pub(all) struct ObjdumpScanResult {
  scan_executed : Bool
  tool_name : String
  target_binary_path : String
  target_binary_sha256 : String
  scanned_symbol_count : Int
  scanned_instruction_count : Int
  branchless_kernel_count : Int
  mul_instruction_count : Int
  inspected_symbols : Array[String]
  checked_instructions : Array[String]
  flagged_instructions : Array[String]
  branch_leak_count : Int
  flagged_findings : Array[String]
  notes : String
}

///|
/// Construct a fail-closed placeholder representing an unexecuted `objdump` scan.
/// `verify_objdump_scan_gate` ALWAYS rejects this result.
pub fn ObjdumpScanResult::not_run(reason : String) -> ObjdumpScanResult {
  {
    scan_executed: false,
    tool_name: "",
    target_binary_path: "",
    target_binary_sha256: "",
    scanned_symbol_count: 0,
    scanned_instruction_count: 0,
    branchless_kernel_count: 0,
    mul_instruction_count: 0,
    inspected_symbols: [],
    checked_instructions: [],
    flagged_instructions: [],
    branch_leak_count: 0,
    flagged_findings: [reason],
    notes: "objdump scan not executed: " + reason,
  }
}

///|
/// Default symbol substrings identifying production cryptographic code in MoonBit/C binaries.
pub fn default_ct_symbol_substrings() -> Array[String] {
  [
    "agentic__crypto__",
    "mbcrypto_rfc6979",
    "mbcrypto_hmac_sha256",
    "mbcrypto_sha256",
    "mbcrypto_ct_equal",
    "mbcrypto_ct_modinv_u256",
    "mbcrypto_safegcd62_divsteps_ct",
    "mbcrypto_secure_zero",
    "mbcrypto_vault_handle_",
    "sf_ecdsa_",
    "sfj_k1_sign_core_ct_",
    "sfj_p256_sign_core_ct_",
    "sfj_k1_scalar_mul_base_ct_",
    "sfj_p256_scalar_mul_base_ct_",
    "sfj_vault_sign_core_ct",
    "sfj_vault_scalar_mul_base_ct",
    "moonbit_ecdsa_vault_",
  ]
}

///|
/// Required symbol families for ECDSA CT harness `objdump -d` verification (`C9`):
/// verifies signing, RFC 6979, HMAC, field/scalar inversion, the guarded-vault
/// C one-shot RFC 6979 signer (`sf_ecdsa_vault_sign_s_rfc6979_ct`), and the
/// strict branchless RFC 6979 candidate selector (`mbcrypto_rfc6979_select_candidate_ct`)
/// are all present in `inspected_symbols`. Fails closed if any family is absent.
pub fn default_required_ecdsa_symbol_families() -> Array[
  (String, Array[String]),
] {
  [
    (
      "signing",
      [
        "sign__guarded",
        "sign_guarded",
        "ct__sign__s",
        "sf_ecdsa_vault_sign_s_rfc6979_ct",
        "sf_ecdsa_sign_s_ct",
      ],
    ),
    (
      "rfc6979",
      [
        "derive__rfc6979",
        "rfc6979__derive",
        "mbcrypto_rfc6979_sha256_derive_k",
        "mbcrypto_mbt_rfc6979_sha256_derive_k",
      ],
    ),
    ("hmac", ["hmac", "mbcrypto_hmac"]),
    (
      "field_inversion",
      ["ct__inv", "inv__ct", "ct_inv", "inv_ct", "mbcrypto_ct_modinv_u256"],
    ),
    ("sf_ecdsa_vault_sign_s_rfc6979_ct", ["sf_ecdsa_vault_sign_s_rfc6979_ct"]),
    ("rfc6979_select_ct", ["mbcrypto_rfc6979_select_candidate_ct"]),
  ]
}

///|
/// Strict required symbol families for a shipped-signer native binary (`C9`):
/// explicitly requires `sign_guarded`, `rfc6979`, `hmac`, `ct_inv`,
/// `sf_ecdsa_vault_sign_s_rfc6979_ct`, and `rfc6979_select_ct`
/// (`mbcrypto_rfc6979_select_candidate_ct`) in `inspected_symbols`.
pub fn default_required_shipped_signer_symbol_families() -> Array[
  (String, Array[String]),
] {
  [
    ("sign_guarded", ["sign__guarded", "sign_guarded"]),
    (
      "rfc6979",
      [
        "derive__rfc6979",
        "rfc6979__derive",
        "mbcrypto_rfc6979_sha256_derive_k",
        "mbcrypto_mbt_rfc6979_sha256_derive_k",
      ],
    ),
    ("hmac", ["hmac", "mbcrypto_hmac"]),
    (
      "ct_inv",
      ["ct__inv", "inv__ct", "ct_inv", "inv_ct", "mbcrypto_ct_modinv_u256"],
    ),
    ("sf_ecdsa_vault_sign_s_rfc6979_ct", ["sf_ecdsa_vault_sign_s_rfc6979_ct"]),
    ("rfc6979_select_ct", ["mbcrypto_rfc6979_select_candidate_ct"]),
  ]
}

///|
/// Default non-CT public verification, harness, codec, and receipt-formatter
/// symbol substrings excluded from CT secret-path branch scanning.
pub fn default_non_ct_excluded_substrings() -> Array[String] {
  [
    "__public",
    "__jac__",
    "verify__",
    "ecdsa__ct__harness",
    "silverfire__ct",
    "ConstantTime",
    "EvidenceCheck",
    "validate__constant__time",
    "from__u256__checked",
    "from__be__bytes",
    "to__be__bytes",
    "to__hex",
    "FixedArray",
    "Array4push",
    "Array7realloc",
    "Ws3new",
    "PB2Eq",
    "Debug",
    "Show",
    "push__u32",
    "push__lp",
    "has__nonempty",
    "read__u64__be",
    "write__u64__be",
    "fe9__table__load__raw",
    "fe9__table__store__raw",
    "fe9__secp__to__fp",
    "fe9__p256__to__fp",
    "fe9__limbs__to__u256",
    "fe9__secp__mul__small",
    "fe9__secp__sqrt",
    "fe9__p256__sqrt",
  ]
}

///|
/// Default strict zero-branch constant-time kernel symbol substrings.
/// Any conditional branch (`b.cond`, `cbz`, `cbnz`, `tbz`, `tbnz`, `jcc`)
/// lowered into any of these symbols is flagged immediately as a CT leak.
pub fn default_strict_branchless_substrings() -> Array[String] {
  [
    "ct__select__",
    "ct__eq__",
    "ct__sub__if__ge",
    "fe9__limbs__ct__select",
    "fe9__limbs__is__zero__mask",
    "fe9__from__u256__raw",
    "fe9__secp__mul.isra",
    "fe9__secp__mul>",
    "fe9__secp__sqr",
    "fe9__secp__add",
    "fe9__secp__sub",
    "fe9__secp__dbl",
    "fe9__secp__neg",
    "fe9__secp__copy",
    "fe9__secp__store__canon",
    "fe9__secp__reduce__d17",
    "fe9__secp__mul__small__bounded",
    "fe9__p256__mul",
    "fe9__p256__sqr",
    "fe9__p256__add",
    "fe9__p256__sub",
    "fe9__p256__dbl",
    "fe9__p256__neg",
    "fe9__p256__copy",
    "fe9__p256__store__canon",
    "fe9__p256__reduce__d17",
    "secp__rcb__dbl__ct",
    "p256__rcb__dbl__ct",
    "secp__rcb__add__ct",
    "p256__rcb__add__ct",
    "sbb__u64",
    "adc__u64",
    "mul__wide__u64",
    "mbcrypto_rfc6979_select_candidate_ct",
    "mbcrypto_ct_modinv_u256",
    "mbcrypto_safegcd62_divsteps_ct",
  ]
}

///|
/// Default looping / RC-boxed CT arithmetic kernels where fixed-iteration loop
/// or MoonBit RC-drop branches (`b.le`/`b.gt`/`b.ne`/`b.eq`) are public, while
/// secret register zero/bit test branches (`cbz`/`cbnz`/`tbz`/`tbnz`) and ALL
/// division opcodes (`udiv`/`sdiv`/`div`/`idiv`) are strictly forbidden.
/// Note: `ct__sign__s` performs a required public `Option::None`/`Some` exit
/// check on declassified public signature component `s == 0` (lowered to `tbz`
/// at `-O2`) and stays in the division-free CT symbol set while all secret
/// arithmetic callees (`ct__inv`, `mont__mul__u256`, `fe9__*`, `ct__select__*`)
/// stay under strict branch prohibition.
pub fn default_no_zero_bit_branch_substrings() -> Array[String] {
  [
    "ct__lt__",
    "fe9__table__ct__lookup",
    "mont__mul__u256",
    "scalar__mul__base__comb__ct",
    "normalize__low__s",
    "sfj_k1_sign_core_ct_",
    "sfj_p256_sign_core_ct_",
    "sfj_k1_scalar_mul_base_ct_",
    "sfj_p256_scalar_mul_base_ct_",
  ]
}

///|
fn is_ascii_hex_char(c : Char) -> Bool {
  (c >= '0' && c <= '9') || (c >= 'a' && c <= 'f') || (c >= 'A' && c <= 'F')
}

///|
fn is_mnemonic_char(c : Char) -> Bool {
  (c >= 'a' && c <= 'z') ||
  (c >= 'A' && c <= 'Z') ||
  (c >= '0' && c <= '9') ||
  c == '.' ||
  c == '_'
}

///|
fn ascii_lower(s : String) -> String {
  let sb = StringBuilder(capacity=s.length())
  for c in s {
    if c >= 'A' && c <= 'Z' {
      sb.write_char(Int::unsafe_to_char(c.to_int() + 32))
    } else {
      sb.write_char(c)
    }
  }
  sb.to_string()
}

///|
fn is_div_opcode(op : String) -> Bool {
  op == "udiv" ||
  op == "sdiv" ||
  op == "div" ||
  op == "idiv" ||
  op == "divb" ||
  op == "idivb" ||
  op == "divw" ||
  op == "idivw" ||
  op == "divl" ||
  op == "idivl" ||
  op == "divq" ||
  op == "idivq"
}

///|
fn is_zero_or_bit_branch_opcode(op : String) -> Bool {
  op == "cbz" || op == "cbnz" || op == "tbz" || op == "tbnz"
}

///|
fn is_conditional_branch_opcode(op : String) -> Bool {
  if op.has_prefix("b.") ||
    op.has_prefix("bc.") ||
    is_zero_or_bit_branch_opcode(op) {
    return true
  }
  op == "je" ||
  op == "jne" ||
  op == "jz" ||
  op == "jnz" ||
  op == "jg" ||
  op == "jge" ||
  op == "jl" ||
  op == "jle" ||
  op == "ja" ||
  op == "jae" ||
  op == "jb" ||
  op == "jbe" ||
  op == "js" ||
  op == "jns" ||
  op == "jo" ||
  op == "jno" ||
  op == "jc" ||
  op == "jnc" ||
  op == "jp" ||
  op == "jnp" ||
  op == "jpe" ||
  op == "jpo" ||
  op == "jna" ||
  op == "jnae" ||
  op == "jnb" ||
  op == "jnbe" ||
  op == "jng" ||
  op == "jnge" ||
  op == "jnl" ||
  op == "jnle" ||
  op == "jcxz" ||
  op == "jecxz" ||
  op == "jrcxz" ||
  op == "loop" ||
  op == "loope" ||
  op == "loopne" ||
  op == "loopz" ||
  op == "loopnz"
}

///|
fn is_mul_opcode(op : String) -> Bool {
  op == "mul" ||
  op == "umulh" ||
  op == "smulh" ||
  op == "madd" ||
  op == "msub" ||
  op == "umaddl" ||
  op == "smaddl" ||
  op == "umull" ||
  op == "smull" ||
  op == "imul" ||
  op == "imulq" ||
  op == "imull" ||
  op == "mulq" ||
  op == "mull"
}

///|
fn array_contains_str(arr : Array[String], needle : String) -> Bool {
  for item in arr {
    if item == needle {
      return true
    }
  }
  false
}

///|
fn push_unique_str(arr : Array[String], value : String) -> Unit {
  if !array_contains_str(arr, value) {
    arr.push(value)
  }
}

///|
fn matches_any_substring(haystack : String, needles : Array[String]) -> Bool {
  for pat in needles {
    if pat.length() > 0 && haystack.contains(pat) {
      return true
    }
  }
  false
}

///|
fn string_chars(s : String) -> Array[Char] {
  let out : Array[Char] = Array(capacity=s.length())
  for c in s {
    out.push(c)
  }
  out
}

///|
fn slice_chars_to_string(chars : Array[Char], start : Int, end : Int) -> String {
  if start >= end || start < 0 || end > chars.length() {
    return ""
  }
  let sb = StringBuilder(capacity=end - start)
  for i = start; i < end; i = i + 1 {
    sb.write_char(chars[i])
  }
  sb.to_string()
}

///|
/// Extract symbol name from an `objdump -d` function header line such as:
/// `000000000001e350 <_M0FP...ct__select__u256>:`
fn parse_objdump_symbol_header(line : String) -> String? {
  let chars = string_chars(line)
  let n = chars.length()
  let mut end = n
  while end > 0 && (chars[end - 1] == '\r' || chars[end - 1] == ' ' || chars[end - 1] == '\t') {
    end = end - 1
  }
  if end < 4 || chars[end - 1] != ':' || chars[end - 2] != '>' {
    return None
  }
  let mut lt_idx = -1
  for i = 0; i < end - 2; i = i + 1 {
    if chars[i] == '<' {
      lt_idx = i
      break
    }
  }
  if lt_idx <= 0 {
    return None
  }
  // Ensure prefix before `<` starts with hex address digits
  let mut saw_hex = false
  for i = 0; i < lt_idx; i = i + 1 {
    let c = chars[i]
    if is_ascii_hex_char(c) {
      saw_hex = true
    } else if c != ' ' && c != '\t' {
      return None
    }
  }
  if !saw_hex {
    return None
  }
  let name = slice_chars_to_string(chars, lt_idx + 1, end - 2)
  if name.length() > 0 {
    Some(name)
  } else {
    None
  }
}

///|
/// Extract lowercase instruction mnemonic from an `objdump -d` disassembly line:
/// - aarch64: `   1e350:\t52800001 \tmov\tw1, #0x0`
/// - x86_64:  `   1234:\t48 89 f8             \tmov    %rdi,%rax`
fn parse_objdump_instruction_mnemonic(line : String) -> String? {
  let chars = string_chars(line)
  let n = chars.length()
  let mut i = 0
  while i < n && (chars[i] == ' ' || chars[i] == '\t') {
    i = i + 1
  }
  let addr_start = i
  while i < n && is_ascii_hex_char(chars[i]) {
    i = i + 1
  }
  if i == addr_start || i >= n || chars[i] != ':' {
    return None
  }
  i = i + 1
  // Skip whitespace after `:`
  while i < n && (chars[i] == ' ' || chars[i] == '\t') {
    i = i + 1
  }
  // Standard objdump places machine code bytes followed by a `\t` before the mnemonic.
  let mut tab_idx = -1
  for j = i; j < n; j = j + 1 {
    if chars[j] == '\t' {
      tab_idx = j
      break
    }
  }
  if tab_idx >= 0 {
    i = tab_idx + 1
    while i < n && (chars[i] == ' ' || chars[i] == '\t') {
      i = i + 1
    }
  } else {
    // Fallback for space-separated disassembly: skip hex-only machine-word tokens.
    while i < n {
      let tok_start = i
      let mut all_hex = true
      while i < n && chars[i] != ' ' && chars[i] != '\t' {
        if !is_ascii_hex_char(chars[i]) {
          all_hex = false
        }
        i = i + 1
      }
      let tok_len = i - tok_start
      if !all_hex || tok_len == 0 || (tok_len != 2 && tok_len != 4 && tok_len != 8) {
        i = tok_start
        break
      }
      while i < n && (chars[i] == ' ' || chars[i] == '\t') {
        i = i + 1
      }
    }
  }
  let op_start = i
  while i < n && is_mnemonic_char(chars[i]) {
    i = i + 1
  }
  if i <= op_start {
    return None
  }
  let op = ascii_lower(slice_chars_to_string(chars, op_start, i))
  if op.length() == 0 || op == ".word" || op == ".inst" || op == ".short" || op == ".byte" {
    return None
  }
  Some(op)
}

///|
fn split_lines(s : String) -> Array[String] {
  let lines : Array[String] = []
  let sb = StringBuilder(capacity=128)
  for c in s {
    if c == '\n' {
      lines.push(sb.to_string())
      sb.reset()
    } else if c != '\r' {
      sb.write_char(c)
    }
  }
  let tail = sb.to_string()
  if tail.length() > 0 {
    lines.push(tail)
  }
  lines
}

///|
fn is_hex64(s : String) -> Bool {
  if s.length() != 64 {
    return false
  }
  for c in s {
    if !is_ascii_hex_char(c) {
      return false
    }
  }
  true
}

///|
/// Parse real `objdump -d` disassembly output for `target_binary_path` (with live
/// SHA-256 `target_binary_sha256`), scanning every matched CT symbol for:
/// 1. Forbidden variable-time division opcodes (`udiv`, `sdiv`, `div*`, `idiv*`) in ALL CT symbols.
/// 2. ANY conditional branch (`b.cond`, `cbz`, `cbnz`, `tbz`, `tbnz`, `jcc`) in strict branchless CT kernels.
/// 3. Secret register zero/bit branches (`cbz`, `cbnz`, `tbz`, `tbnz`) in fixed-loop CT arithmetic kernels.
/// 4. Counts of operand-sensitive multiply instructions (`mul`, `umulh`, `smulh`, `madd`, `msub`, `imul`).
pub fn parse_objdump_disassembly(
  disasm : String,
  target_binary_path : String,
  target_binary_sha256 : String,
  symbol_substrings? : Array[String] = default_ct_symbol_substrings(),
  excluded_substrings? : Array[String] = default_non_ct_excluded_substrings(),
  strict_branchless_substrings? : Array[String] = default_strict_branchless_substrings(),
  no_zero_bit_branch_substrings? : Array[String] = default_no_zero_bit_branch_substrings(),
  tool_name? : String = "objdump -d",
) -> ObjdumpScanResult {
  let inspected_symbols : Array[String] = []
  let flagged_instructions : Array[String] = []
  let flagged_findings : Array[String] = []
  let checked_instructions : Array[String] = [
    "udiv", "sdiv", "div", "idiv", "b.cond", "cbz", "cbnz", "tbz", "tbnz",
    "jcc", "mul", "umulh", "smulh", "madd", "msub", "csel",
  ]

  let mut current_sym = ""
  let mut in_scanned_sym = false
  let mut in_strict_branchless = false
  let mut in_no_zero_bit = false
  let mut scanned_symbol_count = 0
  let mut scanned_instruction_count = 0
  let mut branchless_kernel_count = 0
  let mut mul_instruction_count = 0
  let mut branch_leak_count = 0

  for line in split_lines(disasm) {
    let maybe_sym = if line.contains(">:") {
      parse_objdump_symbol_header(line)
    } else {
      None
    }
    match maybe_sym {
      Some(sym) => {
        current_sym = sym
        let matched = matches_any_substring(sym, symbol_substrings) &&
          !matches_any_substring(sym, excluded_substrings)
        in_scanned_sym = matched
        if matched {
          scanned_symbol_count = scanned_symbol_count + 1
          inspected_symbols.push(sym)
          let sym_tagged = sym + ">"
          in_strict_branchless = matches_any_substring(
            sym_tagged,
            strict_branchless_substrings,
          )
          in_no_zero_bit = !in_strict_branchless &&
            matches_any_substring(sym_tagged, no_zero_bit_branch_substrings)
          if in_strict_branchless {
            branchless_kernel_count = branchless_kernel_count + 1
          }
        } else {
          in_strict_branchless = false
          in_no_zero_bit = false
        }
      }
      None =>
        if in_scanned_sym {
          match parse_objdump_instruction_mnemonic(line) {
            Some(op) => {
              scanned_instruction_count = scanned_instruction_count + 1
              if is_mul_opcode(op) {
                mul_instruction_count = mul_instruction_count + 1
              }
              if is_div_opcode(op) {
                branch_leak_count = branch_leak_count + 1
                push_unique_str(flagged_instructions, op)
                flagged_findings.push(
                  current_sym + ": forbidden variable-time division `" + op + "`",
                )
              } else if in_strict_branchless && is_conditional_branch_opcode(op) {
                branch_leak_count = branch_leak_count + 1
                push_unique_str(flagged_instructions, op)
                flagged_findings.push(
                  current_sym +
                  ": forbidden conditional branch `" +
                  op +
                  "` in strict branchless CT kernel",
                )
              } else if in_no_zero_bit && is_zero_or_bit_branch_opcode(op) {
                branch_leak_count = branch_leak_count + 1
                push_unique_str(flagged_instructions, op)
                flagged_findings.push(
                  current_sym +
                  ": forbidden zero/bit test branch `" +
                  op +
                  "` in CT arithmetic loop",
                )
              }
            }
            None => ()
          }
        }
    }
  }

  let notes = "Executed `" +
    tool_name +
    "` on `" +
    target_binary_path +
    "` (sha256:" +
    target_binary_sha256 +
    "): scanned " +
    scanned_symbol_count.to_string() +
    " CT symbols (" +
    branchless_kernel_count.to_string() +
    " strict zero-branch kernels), " +
    scanned_instruction_count.to_string() +
    " instructions, " +
    mul_instruction_count.to_string() +
    " multiply ops, " +
    branch_leak_count.to_string() +
    " forbidden branch/div findings."

  {
    scan_executed: true,
    tool_name,
    target_binary_path,
    target_binary_sha256,
    scanned_symbol_count,
    scanned_instruction_count,
    branchless_kernel_count,
    mul_instruction_count,
    inspected_symbols,
    checked_instructions,
    flagged_instructions,
    branch_leak_count,
    flagged_findings,
    notes,
  }
}

///|
/// Check that every required `(family_name, candidate_substrings)` pair matches
/// at least one symbol in `inspected_symbols` (case-insensitive substring match).
/// Returns `Ok(matched_family_names)` if all families are covered, or
/// `Err(missing_family_names)` failing closed if any family is absent (`C9`).
pub fn verify_required_symbol_families(
  inspected_symbols : Array[String],
  required_families : Array[(String, Array[String])],
) -> Result[Array[String], Array[String]] {
  let lower_syms = inspected_symbols.map(ascii_lower)
  let matched : Array[String] = []
  let missing : Array[String] = []
  for fam in required_families {
    let (fam_name, patterns) = fam
    let mut found = false
    for sym in lower_syms {
      for pat in patterns {
        let lp = ascii_lower(pat)
        if lp.length() > 0 && sym.contains(lp) {
          found = true
          break
        }
      }
      if found {
        break
      }
    }
    if found {
      matched.push(fam_name)
    } else {
      missing.push(fam_name)
    }
  }
  if missing.is_empty() {
    Ok(matched)
  } else {
    Err(missing)
  }
}

///|
fn join_csv_strings(items : Array[String]) -> String {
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
/// Fail-closed gate verifying that a real `objdump -d` scan ran over the exact
/// binary referenced by `expected_binary_digest`, inspected at least one CT
/// symbol, observed zero forbidden division/branch instructions, and covered
/// every required symbol family when `required_symbol_families` is non-empty (`C9`).
pub fn verify_objdump_scan_gate(
  scan : ObjdumpScanResult,
  expected_binary_digest : String,
  required_symbol_families? : Array[(String, Array[String])] = [],
) -> Result[Unit, String] {
  if !scan.scan_executed {
    return Err("objdump disassembly scan was NOT executed")
  }
  if scan.tool_name.length() == 0 {
    return Err("objdump scan tool_name is empty")
  }
  if scan.target_binary_path.length() == 0 {
    return Err("objdump scan target_binary_path is empty")
  }
  if !is_hex64(scan.target_binary_sha256) {
    return Err("objdump scan target_binary_sha256 is not a valid 64-hex SHA-256")
  }
  if "sha256:" + scan.target_binary_sha256 != expected_binary_digest {
    return Err(
      "objdump scanned binary digest mismatch: scanned=sha256:" +
      scan.target_binary_sha256 +
      " expected=" +
      expected_binary_digest,
    )
  }
  if scan.scanned_symbol_count <= 0 || scan.inspected_symbols.is_empty() {
    return Err("objdump scan inspected 0 cryptographic symbols")
  }
  if scan.scanned_instruction_count <= 0 {
    return Err("objdump scan inspected 0 instructions")
  }
  if scan.checked_instructions.is_empty() {
    return Err("objdump scan checked_instructions list is empty")
  }
  if scan.branch_leak_count != 0 || !scan.flagged_instructions.is_empty() {
    return Err(
      "objdump scan detected " +
      scan.branch_leak_count.to_string() +
      " forbidden branch/division findings",
    )
  }
  if !required_symbol_families.is_empty() {
    match
      verify_required_symbol_families(
        scan.inspected_symbols,
        required_symbol_families,
      ) {
      Ok(_) => ()
      Err(missing) =>
        return Err(
          "objdump scan missing required symbol families: " +
          join_csv_strings(missing),
        )
    }
  }
  Ok(())
}

///|
/// Fail-closed ECDSA CT harness disassembly gate (`C9`): enforces all checks of
/// `verify_objdump_scan_gate` plus presence of signing, RFC 6979, HMAC,
/// field/scalar inversion, `sf_ecdsa_vault_sign_s_rfc6979_ct`, and
/// `mbcrypto_rfc6979_select_candidate_ct` (`rfc6979_select_ct`) symbols.
pub fn verify_ecdsa_objdump_scan_gate(
  scan : ObjdumpScanResult,
  expected_binary_digest : String,
) -> Result[Unit, String] {
  verify_objdump_scan_gate(
    scan,
    expected_binary_digest,
    required_symbol_families=default_required_ecdsa_symbol_families(),
  )
}

///|
/// Fail-closed shipped-signer disassembly gate (`C9`): strictly requires all six
/// families (`sign_guarded`, `rfc6979`, `hmac`, `ct_inv`,
/// `sf_ecdsa_vault_sign_s_rfc6979_ct`, and `rfc6979_select_ct`) in
/// `inspected_symbols`.
pub fn verify_shipped_signer_objdump_scan_gate(
  scan : ObjdumpScanResult,
  expected_binary_digest : String,
) -> Result[Unit, String] {
  verify_objdump_scan_gate(
    scan,
    expected_binary_digest,
    required_symbol_families=default_required_shipped_signer_symbol_families(),
  )
}
