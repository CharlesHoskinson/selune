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
/// Declared per-symbol constant-time disassembly policy (`V032-H-001`, `V032-H-002`).
#derive(Eq, Debug)
pub(all) enum SymbolCtPolicy {
  StrictBranchless
  PublicCountedLoop
  DivisionFreeCt
  Excluded
}

///|
/// Exact audited compiled symbol range resolved from `objdump -d` (`V032-H-001`, `V032-H-002`).
#derive(Eq, Debug)
pub(all) struct AuditedSymbolRange {
  symbol : String
  canonical_name : String
  start_addr : UInt64
  end_addr : UInt64
  instruction_count : Int
  policy : SymbolCtPolicy
  passed : Bool
  inlined_into : String
}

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
  audited_ranges : Array[AuditedSymbolRange]
  excluded_symbols : Array[String]
  resolution_errors : Array[String]
}

///|
/// Construct a fail-closed placeholder representing an unexecuted `objdump` scan.
/// `verify_objdump_scan_gate` ALWAYS rejects this result, and `resolution_errors`
/// is populated with the explicit failure reason so empty scans never pass vacuously (`A2-05`).
pub fn ObjdumpScanResult::not_run(reason : String) -> ObjdumpScanResult {
  let detail = if reason.length() > 0 {
    "objdump scan not executed: " + reason
  } else {
    "objdump scan not executed"
  }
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
    flagged_findings: [detail],
    notes: detail,
    audited_ranges: [],
    excluded_symbols: [],
    resolution_errors: [detail],
  }
}

///|
/// Default symbol substrings identifying production cryptographic code in MoonBit/C binaries.
pub fn default_ct_symbol_substrings() -> Array[String] {
  [
    "agentic__crypto__",
    "fe9__secp__mul__small",
    "sg30__",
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
/// Required pure-MoonBit SafeGCD30 constant-time symbol families (`V032-H-002`):
/// requires compiled coverage of all four SafeGCD30 CT kernels (`sg30_update_de_30`,
/// `sg30_update_fg_30_ct`, `sg30_normalize_30`, and `sg30_invert_ct_core`).
/// Note: `V032-H-003` mathematical convergence/limb-bound proofs remain explicitly
/// model-open; this gate establishes compiled disassembly coverage (`L2` cap) only.
pub fn default_required_safegcd30_symbol_families() -> Array[
  (String, Array[String]),
] {
  [
    ("sg30_update_de_30", ["sg30__update__de__30", "sg30_update_de_30"]),
    (
      "sg30_update_fg_30_ct",
      ["sg30__update__fg__30__ct", "sg30_update_fg_30_ct"],
    ),
    ("sg30_normalize_30", ["sg30__normalize__30", "sg30_normalize_30"]),
    ("sg30_invert_ct_core", ["sg30__invert__ct__core", "sg30_invert_ct_core"]),
  ]
}

///|
/// Exact complete canonical symbol names excluded from CT secret-path scanning
/// (`V032-H-001`, `A2-08`): matched strictly by complete canonical leaf name
/// (stripping compiler clone/split suffixes `.isra.*`/`.constprop.*`/`.part.*`/
/// `.cold`/`.lto_priv.*` starting at the first `.` via `strip_compiler_clone_suffix`),
/// NEVER by prefix or substring, so `"fe9__secp__mul__small"` NEVER shadows
/// `"fe9__secp__mul__small__bounded"` or `"fe9__secp__mul__small__ct"`.
pub fn default_non_ct_excluded_exact_symbols() -> Array[String] {
  ["fe9__secp__mul__small", "sg30__update__fg__30__var"]
}

///|
/// Default non-CT public verification, harness, codec, and receipt-formatter
/// symbol substrings excluded from CT secret-path branch scanning.
/// Note: `"fe9__secp__mul__small"` was deliberately removed from substring
/// exclusion and moved to `default_non_ct_excluded_exact_symbols()` (`V032-H-001`)
/// to eliminate prefix shadowing over `__bounded` and `__ct`.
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
    "fe9__secp__sqrt",
    "fe9__p256__sqrt",
  ]
}

///|
/// Default strict zero-branch constant-time kernel symbol substrings / exact names.
/// Any conditional branch (`b.cond`, `bc.*`, `cbz`, `cbnz`, `tbz`, `tbnz`, `jcc`, `loop*`),
/// indirect branch (`br`, `braa*`, `brab*`, x86 `jmp *`), or division opcode lowered into
/// any of these symbols (including `.cold`/`.part.*`/`.isra.*`/`.constprop.*`/`.lto_priv.*`
/// fragments) is flagged immediately as a CT leak (`A2-08`).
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
    "fe9__secp__mul__small__ct",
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
    "sg30__update__de__30",
    "sg30__update__fg__30__ct",
    "sg30__normalize__30",
    "sbb__u64",
    "adc__u64",
    "mul__wide__u64",
    "mbcrypto_rfc6979_select_candidate_ct",
    "mbcrypto_ct_modinv_u256",
    "mbcrypto_safegcd62_divsteps_ct",
  ]
}

///|
/// Default looping / RC-boxed CT arithmetic kernels where fixed-iteration public loop
/// or MoonBit RC-drop branches (`b.le`/`b.gt`/`b.ne`/`b.eq`) are permitted, while
/// secret register zero/bit test branches (`cbz`/`cbnz`/`tbz`/`tbnz`) and ALL
/// division opcodes (`udiv`/`sdiv`/`div`/`idiv`) are strictly forbidden.
/// Includes pure-MoonBit `sg30__invert__ct__core` (fixed 20x30 public divstep loops)
/// under `V032-H-002`.
pub fn default_no_zero_bit_branch_substrings() -> Array[String] {
  [
    "ct__lt__",
    "fe9__table__ct__lookup",
    "mont__mul__u256",
    "scalar__mul__base__comb__ct",
    "normalize__low__s",
    "sg30__invert__ct__core",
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
fn is_loop_opcode(op : String) -> Bool {
  op == "loop" ||
  op == "loope" ||
  op == "loopne" ||
  op == "loopz" ||
  op == "loopnz" ||
  op == "loopw" ||
  op == "loopl" ||
  op == "loopq" ||
  op == "loopew" ||
  op == "loopnew" ||
  op == "loopzw" ||
  op == "loopnzw"
}

///|
fn is_indirect_branch_opcode(op : String, operands : String) -> Bool {
  if op == "br" ||
    op == "braa" ||
    op == "brab" ||
    op == "braaz" ||
    op == "brabz" {
    return true
  }
  (op == "jmp" || op == "jmpq") && operands.contains("*")
}

///|
fn is_conditional_branch_opcode(op : String) -> Bool {
  if op.has_prefix("b.") ||
    op.has_prefix("bc.") ||
    is_zero_or_bit_branch_opcode(op) ||
    is_loop_opcode(op) {
    return true
  }
  op == "beq" ||
  op == "bne" ||
  op == "bcs" ||
  op == "bhs" ||
  op == "bcc" ||
  op == "blo" ||
  op == "bmi" ||
  op == "bpl" ||
  op == "bvs" ||
  op == "bvc" ||
  op == "bhi" ||
  op == "bls" ||
  op == "bge" ||
  op == "blt" ||
  op == "bgt" ||
  op == "ble" ||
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
  op == "jrcxz"
}

///|
/// Expected counted-loop back-edge predicate for `sg30_invert_ct_core` (`R1-18`, `A2-04`).
fn is_sg30_counted_loop_branch_opcode(op : String) -> Bool {
  op == "b.ne" ||
  op == "bne" ||
  op == "jne" ||
  op == "jnz" ||
  op == "b.lt" ||
  op == "blt" ||
  op == "jl" ||
  op == "b.lo" ||
  op == "blo" ||
  op == "jb"
}

///|
/// Return `Some(true)` if `(op, operands)` sets architectural flags from a public
/// immediate induction-counter step or bound comparison (`subs/adds/cmp/cmn ... #imm`
/// on ARM64; `sub/add/cmp ... $imm` or `dec/inc` on x86_64), `Some(false)` if it
/// clobbers or sets flags from non-immediate/register operands or calls, and `None`
/// if it does not modify flags (so previous flag provenance persists).
fn classify_flag_setter_for_public_loop(
  op : String,
  operands : String,
) -> Bool? {
  // ARM64 immediate counter decrement/increment/compare
  if op == "subs" || op == "adds" || op == "cmp" || op == "cmn" {
    if operands.contains("#") || operands.contains("$") {
      return Some(true)
    }
    return Some(false)
  }
  // x86_64 immediate counter step/compare or unary inc/dec
  if op == "sub" ||
    op == "subl" ||
    op == "subq" ||
    op == "add" ||
    op == "addl" ||
    op == "addq" ||
    op == "cmpl" ||
    op == "cmpq" {
    if operands.contains("$") {
      return Some(true)
    }
    // Note: ARM64 `sub`/`add` (without `s`) do NOT modify NZCV flags!
    // Distinguish ARM64 `sub w18, w18, #0x1` (`#` or ARM registers) from x86 `sub %reg,%reg` (`%`).
    if operands.contains("%") {
      return Some(false)
    }
    return None
  }
  if op == "dec" ||
    op == "decl" ||
    op == "decq" ||
    op == "inc" ||
    op == "incl" ||
    op == "incq" {
    return Some(true)
  }
  // Non-public flag-setting / flag-clobbering instructions
  if op == "ands" ||
    op == "bics" ||
    op == "adcs" ||
    op == "sbcs" ||
    op == "ngcs" ||
    op == "tst" ||
    op == "ccmp" ||
    op == "ccmn" ||
    op == "fcmp" ||
    op == "fcmpe" ||
    op == "bl" ||
    op == "blr" ||
    op == "call" ||
    op == "callq" ||
    op == "test" ||
    op == "testl" ||
    op == "testq" ||
    op == "testb" ||
    op == "msr" {
    return Some(false)
  }
  None
}

///|
/// Parse the first hexadecimal branch target address from an `objdump -d` operand string,
/// e.g. `1f300 <_M0FP...sg30__invert__ct__core+0x54>` or `26200` or `0x26200`.
fn parse_branch_target_addr(operands : String) -> UInt64? {
  let chars = string_chars(operands)
  let n = chars.length()
  let mut i = 0
  while i < n && (chars[i] == ' ' || chars[i] == '\t') {
    i = i + 1
  }
  if i >= n {
    return None
  }
  // Strip optional `0x` / `0X` prefix
  if i + 2 <= n &&
    chars[i] == '0' &&
    (chars[i + 1] == 'x' || chars[i + 1] == 'X') {
    i = i + 2
  }
  let start = i
  while i < n && is_ascii_hex_char(chars[i]) {
    i = i + 1
  }
  if i <= start {
    return None
  }
  if i < n &&
    chars[i] != ' ' &&
    chars[i] != '\t' &&
    chars[i] != '<' &&
    chars[i] != ',' &&
    chars[i] != '/' {
    return None
  }
  parse_hex_u64(slice_chars_to_string(chars, start, i))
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
/// Strip compiler clone suffixes (`.isra.0`, `.constprop.0`, `.part.0`, `.cold`,
/// `.lto_priv.0`) starting at the first `.` character.
pub fn strip_compiler_clone_suffix(sym : String) -> String {
  let chars = string_chars(sym)
  let n = chars.length()
  for i = 0; i < n; i = i + 1 {
    if chars[i] == '.' {
      return slice_chars_to_string(chars, 0, i)
    }
  }
  sym
}

///|
fn parse_mangled_leaf_from(chars : Array[Char], start : Int) -> String? {
  let n = chars.length()
  let mut pos = start
  let mut last_seg = ""
  let mut seg_count = 0
  while pos < n {
    if chars[pos] == 'G' && seg_count > 0 {
      // MoonBit generic specialization suffix (`GRP...E`) follows the leaf name.
      return Some(last_seg)
    }
    let digit_start = pos
    let mut seg_len = 0
    while pos < n && chars[pos] >= '0' && chars[pos] <= '9' {
      seg_len = seg_len * 10 + (chars[pos].to_int() - '0'.to_int())
      pos = pos + 1
      if seg_len > n {
        return None
      }
    }
    if pos == digit_start || seg_len <= 0 || pos + seg_len > n {
      return None
    }
    last_seg = slice_chars_to_string(chars, pos, pos + seg_len)
    pos = pos + seg_len
    seg_count = seg_count + 1
  }
  if seg_count > 0 && last_seg.length() > 0 {
    Some(last_seg)
  } else {
    None
  }
}

///|
fn strip_mbt_dyncall_suffix(leaf : String) -> String {
  if leaf.has_suffix("_2edyncall") {
    let chars = string_chars(leaf)
    let n = chars.length()
    if n > 10 {
      return slice_chars_to_string(chars, 0, n - 10)
    }
  }
  leaf
}

///|
/// Extract the complete canonical leaf symbol name from an emitted ELF symbol
/// (`V032-H-001`, `A2-08`):
/// - Strips compiler clone/split suffixes (`.isra.*`, `.constprop.*`, `.part.*`,
///   `.cold`, `.lto_priv.*`, and any suffix starting at the first `.`) via
///   `strip_compiler_clone_suffix`.
/// - For MoonBit mangled names (`_M0FP...`, `_M0MP...`, `_M0FPC...`), decodes the
///   length-prefixed path segments, strips MoonBit's `.dyncall` (`_2edyncall`) thunk
///   suffix when present, and returns the complete leaf function name
///   (e.g. `fe9__secp__mul__small` vs `fe9__secp__mul__small__bounded` vs
///   `fe9__secp__mul__small__ct`).
/// - For C / assembly symbols, returns the complete base symbol name verbatim.
pub fn extract_canonical_symbol_name(sym : String) -> String {
  let base = strip_compiler_clone_suffix(sym)
  if !base.has_prefix("_M0") {
    return base
  }
  let chars = string_chars(base)
  let n = chars.length()
  let mut idx = 3
  while idx < n && chars[idx] >= 'A' && chars[idx] <= 'Z' {
    idx = idx + 1
  }
  // MoonBit mangling prefixes the package-segment list with a single tag digit
  // (e.g. `_M0FP29hoskinson...` -> tag `2`, then `9hoskinson`...). Try skipping
  // the single tag digit first, then direct segment list.
  if idx + 1 < n && chars[idx] >= '0' && chars[idx] <= '9' {
    match parse_mangled_leaf_from(chars, idx + 1) {
      Some(leaf) => return strip_mbt_dyncall_suffix(leaf)
      None => ()
    }
  }
  match parse_mangled_leaf_from(chars, idx) {
    Some(leaf) => strip_mbt_dyncall_suffix(leaf)
    None => base
  }
}

///|
/// Match an emitted ELF symbol strictly by complete canonical identity (`V032-H-001`),
/// never by prefix or substring.
pub fn matches_exact_symbol_name(
  sym : String,
  exact_names : Array[String],
) -> Bool {
  let base = strip_compiler_clone_suffix(sym)
  let leaf = extract_canonical_symbol_name(sym)
  for exact in exact_names {
    if exact.length() > 0 && (sym == exact || base == exact || leaf == exact) {
      return true
    }
  }
  false
}

///|
fn hex_nibble_u64(c : Char) -> UInt64? {
  if c >= '0' && c <= '9' {
    Some((c.to_int() - '0'.to_int()).to_uint64())
  } else if c >= 'a' && c <= 'f' {
    Some((c.to_int() - 'a'.to_int() + 10).to_uint64())
  } else if c >= 'A' && c <= 'F' {
    Some((c.to_int() - 'A'.to_int() + 10).to_uint64())
  } else {
    None
  }
}

///|
fn parse_hex_u64(s : String) -> UInt64? {
  let chars = string_chars(s)
  let n = chars.length()
  let mut start = 0
  while start < n && (chars[start] == ' ' || chars[start] == '\t') {
    start = start + 1
  }
  let mut end = n
  while end > start && (chars[end - 1] == ' ' || chars[end - 1] == '\t') {
    end = end - 1
  }
  let len = end - start
  if len <= 0 || len > 16 {
    return None
  }
  let mut acc = 0UL
  for i = start; i < end; i = i + 1 {
    match hex_nibble_u64(chars[i]) {
      Some(d) => acc = (acc << 4) | d
      None => return None
    }
  }
  Some(acc)
}

///|
fn format_hex_u64(v : UInt64) -> String {
  if v == 0UL {
    return "0"
  }
  let lut = "0123456789abcdef"
  let digits : Array[Char] = []
  let mut cur = v
  while cur > 0UL {
    let nib = (cur & 0xFUL).to_int()
    digits.push(lut.get_char(nib).unwrap())
    cur = cur >> 4
  }
  let sb = StringBuilder(capacity=digits.length())
  for i = digits.length() - 1; i >= 0; i = i - 1 {
    sb.write_char(digits[i])
  }
  sb.to_string()
}

///|
/// Extract `(start_addr, symbol_name)` from an `objdump -d` function header line:
/// `000000000001e350 <_M0FP...ct__select__u256>:`
fn parse_objdump_symbol_header_with_addr(line : String) -> (UInt64, String)? {
  let chars = string_chars(line)
  let n = chars.length()
  let mut end = n
  while end > 0 &&
    (chars[end - 1] == '\r' || chars[end - 1] == ' ' || chars[end - 1] == '\t') {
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
  let addr_str = slice_chars_to_string(chars, 0, lt_idx)
  let addr = match parse_hex_u64(addr_str) {
    Some(a) => a
    None => return None
  }
  let name = slice_chars_to_string(chars, lt_idx + 1, end - 2)
  if name.length() > 0 {
    Some((addr, name))
  } else {
    None
  }
}

///|
/// Extract `(insn_addr, lowercase_mnemonic, operands)` from an `objdump -d` disassembly line:
/// - aarch64: `   1e350:\t52800001 \tmov\tw1, #0x0`
/// - x86_64:  `   1234:\t48 89 f8             \tmov    %rdi,%rax`
fn parse_objdump_instruction_detail(line : String) -> (UInt64, String, String)? {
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
  let addr = match parse_hex_u64(slice_chars_to_string(chars, addr_start, i)) {
    Some(a) => a
    None => return None
  }
  i = i + 1
  while i < n && (chars[i] == ' ' || chars[i] == '\t') {
    i = i + 1
  }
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
      if !all_hex ||
        tok_len == 0 ||
        (tok_len != 2 && tok_len != 4 && tok_len != 8) {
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
  if op.length() == 0 ||
    op == ".word" ||
    op == ".inst" ||
    op == ".short" ||
    op == ".byte" {
    return None
  }
  while i < n && (chars[i] == ' ' || chars[i] == '\t') {
    i = i + 1
  }
  let operands = slice_chars_to_string(chars, i, n)
  Some((addr, op, operands))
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
fn has_prefix_shadowing_conflict(
  sym_tagged : String,
  excluded_substrings : Array[String],
  ct_policy_patterns : Array[String],
) -> String? {
  for ex in excluded_substrings {
    if ex.length() == 0 || !sym_tagged.contains(ex) {
      continue
    }
    for ct in ct_policy_patterns {
      if ct.length() > ex.length() &&
        ct.has_prefix(ex) &&
        sym_tagged.contains(ct) {
        return Some(ex + " shadows " + ct)
      }
    }
  }
  None
}

///|
/// Parse real `objdump -d` disassembly output for `target_binary_path` (with live
/// SHA-256 `target_binary_sha256`), resolving complete emitted symbol names and
/// exact address spans before applying allow/deny policies (`V032-H-001`, `V032-H-002`):
/// 1. Exact exclusion (`excluded_exact_symbols`) never prefix-shadows extended CT names
///    (e.g. `fe9__secp__mul__small` never shadows `fe9__secp__mul__small__bounded` or `__ct`).
/// 2. Rejects conflicting policies (e.g. exclusion vs CT policy, prefix-shadowing exclusions,
///    or simultaneous `StrictBranchless` + `PublicCountedLoop`), duplicate symbol resolutions,
///    duplicate/aliased start addresses, overlapping address spans, and empty CT symbol bodies.
/// 3. Forbidden variable-time division opcodes (`udiv`, `sdiv`, `div*`, `idiv*`) in ALL CT symbols.
/// 4. ANY conditional branch (`b.cond`, `bc.*`, `cbz`, `cbnz`, `tbz`, `tbnz`, `jcc`, `loop*`)
///    in strict branchless CT kernels.
/// 5. Secret register zero/bit branches (`cbz`, `cbnz`, `tbz`, `tbnz`) in fixed-loop CT kernels
///    (`PublicCountedLoop`, including `sg30__invert__ct__core`).
/// 6. Counts of operand-sensitive multiply instructions (`mul`, `umulh`, `smulh`, `madd`, `msub`, `imul`).
pub fn parse_objdump_disassembly(
  disasm : String,
  target_binary_path : String,
  target_binary_sha256 : String,
  symbol_substrings? : Array[String] = default_ct_symbol_substrings(),
  excluded_substrings? : Array[String] = default_non_ct_excluded_substrings(),
  strict_branchless_substrings? : Array[String] = default_strict_branchless_substrings(),
  no_zero_bit_branch_substrings? : Array[String] = default_no_zero_bit_branch_substrings(),
  tool_name? : String = "objdump -d",
  excluded_exact_symbols? : Array[String] = default_non_ct_excluded_exact_symbols(),
) -> ObjdumpScanResult {
  let inspected_symbols : Array[String] = []
  let excluded_symbols : Array[String] = []
  let audited_ranges : Array[AuditedSymbolRange] = []
  let flagged_instructions : Array[String] = []
  let flagged_findings : Array[String] = []
  let resolution_errors : Array[String] = []
  let checked_instructions : Array[String] = [
    "udiv", "sdiv", "div", "idiv", "b.cond", "bc.cond", "cbz", "cbnz", "tbz",
    "tbnz", "jcc", "loop", "br", "jmp*", "mul", "umulh", "smulh", "madd",
    "msub", "csel",
  ]

  let mut has_active_sym = false
  let mut active_sym = ""
  let mut active_canonical = ""
  let mut active_start_addr = 0UL
  let mut active_max_addr = 0UL
  let mut active_insn_count = 0
  let mut active_sym_violations = 0
  let mut active_policy : SymbolCtPolicy = SymbolCtPolicy::Excluded
  let mut active_track_range = false
  let mut in_scanned_sym = false
  let mut in_strict_branchless = false
  let mut in_no_zero_bit = false
  let mut in_sg30_invert_core = false
  let mut sg30_core_cond_branches = 0
  let mut sg30_core_last_flag_is_public_counter = false
  let mut scanned_symbol_count = 0
  let mut scanned_instruction_count = 0
  let mut branchless_kernel_count = 0
  let mut mul_instruction_count = 0
  let mut branch_leak_count = 0

  let flush_active = fn() {
    if has_active_sym && active_track_range {
      // Exact public counted-loop back-edge count verification for `sg30_invert_ct_core`
      // (`R1-18`, `A2-04`): must match the exact 2 public counted loops (20 outer batches
      // x 30 inner divsteps), rejecting any extra secret branch or missing loop structure.
      if in_sg30_invert_core && active_insn_count > 0 &&
        sg30_core_cond_branches != 2 {
        branch_leak_count = branch_leak_count + 1
        active_sym_violations = active_sym_violations + 1
        push_unique_str(flagged_instructions, "b.cond")
        flagged_findings.push(
          active_sym +
          ": sg30_invert_ct_core expected exactly 2 public counted-loop back-edges, found " +
          sg30_core_cond_branches.to_string(),
        )
      }
      let end_addr = if active_insn_count > 0 {
        active_max_addr + 1UL
      } else {
        active_start_addr
      }
      let passed = match active_policy {
        SymbolCtPolicy::Excluded => active_sym_violations == 0
        _ => active_sym_violations == 0 && active_insn_count > 0
      }
      audited_ranges.push({
        symbol: active_sym,
        canonical_name: active_canonical,
        start_addr: active_start_addr,
        end_addr,
        instruction_count: active_insn_count,
        policy: active_policy,
        passed,
        inlined_into: "",
      })
    }
  }

  for line in split_lines(disasm) {
    let maybe_sym = if line.contains(">:") {
      parse_objdump_symbol_header_with_addr(line)
    } else {
      None
    }
    match maybe_sym {
      Some((start_addr, sym)) => {
        flush_active()
        has_active_sym = true
        active_sym = sym
        active_canonical = extract_canonical_symbol_name(sym)
        active_start_addr = start_addr
        active_max_addr = start_addr
        active_insn_count = 0
        active_sym_violations = 0
        sg30_core_cond_branches = 0
        sg30_core_last_flag_is_public_counter = false

        let in_ct_scope = matches_any_substring(sym, symbol_substrings)
        let exact_excluded = matches_exact_symbol_name(
          sym, excluded_exact_symbols,
        )
        let substr_excluded = matches_any_substring(sym, excluded_substrings)
        let sym_tagged = sym + ">"
        let base_tagged = strip_compiler_clone_suffix(sym) + ">"
        let matches_strict = matches_any_substring(
            sym_tagged, strict_branchless_substrings,
          ) ||
          matches_any_substring(base_tagged, strict_branchless_substrings) ||
          matches_exact_symbol_name(sym, strict_branchless_substrings)
        let matches_no_zb = matches_any_substring(
            sym_tagged, no_zero_bit_branch_substrings,
          ) ||
          matches_any_substring(base_tagged, no_zero_bit_branch_substrings) ||
          matches_exact_symbol_name(sym, no_zero_bit_branch_substrings)

        if in_ct_scope {
          if exact_excluded && (matches_strict || matches_no_zb) {
            let err_msg = "conflicting exact exclusion and CT policy for symbol `" +
              sym +
              "`"
            resolution_errors.push(err_msg)
            flagged_findings.push(err_msg)
            active_sym_violations = active_sym_violations + 1
          }
          match
            has_prefix_shadowing_conflict(
              sym_tagged, excluded_substrings, strict_branchless_substrings,
            ) {
            Some(detail) => {
              let err_msg = "prefix-shadowing exclusion conflict (" +
                detail +
                ") for symbol `" +
                sym +
                "`"
              resolution_errors.push(err_msg)
              flagged_findings.push(err_msg)
              active_sym_violations = active_sym_violations + 1
            }
            None => ()
          }
          match
            has_prefix_shadowing_conflict(
              sym_tagged, excluded_substrings, no_zero_bit_branch_substrings,
            ) {
            Some(detail) => {
              let err_msg = "prefix-shadowing exclusion conflict (" +
                detail +
                ") for symbol `" +
                sym +
                "`"
              resolution_errors.push(err_msg)
              flagged_findings.push(err_msg)
              active_sym_violations = active_sym_violations + 1
            }
            None => ()
          }
        }

        let excluded = exact_excluded || substr_excluded
        let matched = in_ct_scope && !excluded
        in_scanned_sym = matched
        active_track_range = in_ct_scope
        if matched {
          scanned_symbol_count = scanned_symbol_count + 1
          inspected_symbols.push(sym)
          if matches_strict && matches_no_zb {
            let err_msg = "conflicting CT policies (StrictBranchless and PublicCountedLoop) for symbol `" +
              sym +
              "`"
            resolution_errors.push(err_msg)
            flagged_findings.push(err_msg)
            active_sym_violations = active_sym_violations + 1
          }
          // Fail closed on any non-excluded `sg30__*` / `sg30_*` symbol absent from
          // both explicit policy lists (`A2-08`): never silently downgrade to DivisionFreeCt.
          let is_unclassified_sg30 = !matches_strict &&
            !matches_no_zb &&
            (
              active_canonical.has_prefix("sg30__") ||
              active_canonical.has_prefix("sg30_")
            )
          if is_unclassified_sg30 {
            let err_msg = "unclassified SafeGCD30 symbol `" +
              sym +
              "` lacks explicit StrictBranchless or PublicCountedLoop policy"
            resolution_errors.push(err_msg)
            flagged_findings.push(err_msg)
            active_sym_violations = active_sym_violations + 1
          }
          in_strict_branchless = matches_strict || is_unclassified_sg30
          in_no_zero_bit = !in_strict_branchless && matches_no_zb
          in_sg30_invert_core = in_no_zero_bit &&
            (
              active_canonical == "sg30__invert__ct__core" ||
              active_canonical == "sg30_invert_ct_core"
            )
          active_policy = if in_strict_branchless {
            SymbolCtPolicy::StrictBranchless
          } else if matches_no_zb {
            SymbolCtPolicy::PublicCountedLoop
          } else {
            SymbolCtPolicy::DivisionFreeCt
          }
          if in_strict_branchless {
            branchless_kernel_count = branchless_kernel_count + 1
          }
        } else {
          if in_ct_scope && excluded {
            excluded_symbols.push(sym)
          }
          in_strict_branchless = false
          in_no_zero_bit = false
          in_sg30_invert_core = false
          active_policy = SymbolCtPolicy::Excluded
        }
      }
      None =>
        if has_active_sym && active_track_range {
          match parse_objdump_instruction_detail(line) {
            Some((insn_addr, op, operands)) => {
              if active_insn_count == 0 {
                if insn_addr < active_start_addr {
                  let err_msg = active_sym +
                    ": instruction address 0x" +
                    format_hex_u64(insn_addr) +
                    " precedes symbol start 0x" +
                    format_hex_u64(active_start_addr)
                  resolution_errors.push(err_msg)
                  flagged_findings.push(err_msg)
                  active_sym_violations = active_sym_violations + 1
                }
                active_max_addr = insn_addr
              } else if insn_addr > active_max_addr {
                active_max_addr = insn_addr
              } else if insn_addr < active_start_addr {
                let err_msg = active_sym +
                  ": instruction address 0x" +
                  format_hex_u64(insn_addr) +
                  " precedes symbol start 0x" +
                  format_hex_u64(active_start_addr)
                resolution_errors.push(err_msg)
                flagged_findings.push(err_msg)
                active_sym_violations = active_sym_violations + 1
              }
              active_insn_count = active_insn_count + 1

              if in_scanned_sym {
                scanned_instruction_count = scanned_instruction_count + 1
                if is_mul_opcode(op) {
                  mul_instruction_count = mul_instruction_count + 1
                }
                if is_div_opcode(op) {
                  branch_leak_count = branch_leak_count + 1
                  active_sym_violations = active_sym_violations + 1
                  push_unique_str(flagged_instructions, op)
                  flagged_findings.push(
                    active_sym + ": forbidden variable-time division `" + op + "`",
                  )
                } else if (in_strict_branchless || in_no_zero_bit) &&
                  is_indirect_branch_opcode(op, operands) {
                  branch_leak_count = branch_leak_count + 1
                  active_sym_violations = active_sym_violations + 1
                  push_unique_str(flagged_instructions, op)
                  flagged_findings.push(
                    active_sym +
                    ": forbidden indirect branch `" +
                    op +
                    "` in CT kernel",
                  )
                } else if in_strict_branchless &&
                  is_conditional_branch_opcode(op) {
                  branch_leak_count = branch_leak_count + 1
                  active_sym_violations = active_sym_violations + 1
                  push_unique_str(flagged_instructions, op)
                  flagged_findings.push(
                    active_sym +
                    ": forbidden conditional branch `" +
                    op +
                    "` in strict branchless CT kernel",
                  )
                } else if in_no_zero_bit &&
                  (
                    is_zero_or_bit_branch_opcode(op) ||
                    op.has_prefix("bc.") ||
                    is_loop_opcode(op)
                  ) {
                  branch_leak_count = branch_leak_count + 1
                  active_sym_violations = active_sym_violations + 1
                  push_unique_str(flagged_instructions, op)
                  flagged_findings.push(
                    active_sym +
                    ": forbidden zero/bit/hinted/loop branch `" +
                    op +
                    "` in CT arithmetic loop",
                  )
                } else if in_sg30_invert_core &&
                  is_conditional_branch_opcode(op) {
                  sg30_core_cond_branches = sg30_core_cond_branches + 1
                  let backward_intra = match parse_branch_target_addr(operands) {
                    Some(target) =>
                      target >= active_start_addr && target < insn_addr
                    None => false
                  }
                  if !is_sg30_counted_loop_branch_opcode(op) ||
                    !backward_intra ||
                    !sg30_core_last_flag_is_public_counter {
                    branch_leak_count = branch_leak_count + 1
                    active_sym_violations = active_sym_violations + 1
                    push_unique_str(flagged_instructions, op)
                    flagged_findings.push(
                      active_sym +
                      ": forbidden non-counted-loop or unverified conditional branch `" +
                      op +
                      "` at 0x" +
                      format_hex_u64(insn_addr) +
                      " in sg30_invert_ct_core",
                    )
                  }
                }
                if in_sg30_invert_core {
                  match classify_flag_setter_for_public_loop(op, operands) {
                    Some(is_pub) =>
                      sg30_core_last_flag_is_public_counter = is_pub
                    None => ()
                  }
                }
              }
            }
            None => ()
          }
        }
    }
  }
  flush_active()

  // Post-scan symbol identity & address-span integrity check (`V032-H-001`):
  // reject empty CT bodies, duplicate symbol resolutions, aliased start addresses,
  // and overlapping compiled address spans.
  let ct_ranges : Array[AuditedSymbolRange] = []
  for r in audited_ranges {
    if r.policy != SymbolCtPolicy::Excluded {
      ct_ranges.push(r)
      if r.instruction_count == 0 {
        let err_msg = "empty instruction body for CT symbol `" + r.symbol + "`"
        resolution_errors.push(err_msg)
        flagged_findings.push(err_msg)
      }
    }
  }
  for i = 0; i < ct_ranges.length(); i = i + 1 {
    let a = ct_ranges[i]
    for j = i + 1; j < ct_ranges.length(); j = j + 1 {
      let b = ct_ranges[j]
      if a.symbol == b.symbol {
        let err_msg = "ambiguous duplicate symbol resolution `" + a.symbol + "`"
        resolution_errors.push(err_msg)
        flagged_findings.push(err_msg)
      }
      if a.start_addr == b.start_addr {
        let err_msg = "ambiguous aliased symbol span at 0x" +
          format_hex_u64(a.start_addr) +
          ": `" +
          a.symbol +
          "` vs `" +
          b.symbol +
          "`"
        resolution_errors.push(err_msg)
        flagged_findings.push(err_msg)
      } else if a.instruction_count > 0 &&
        b.instruction_count > 0 &&
        a.start_addr < b.end_addr &&
        b.start_addr < a.end_addr {
        let err_msg = "overlapping symbol spans: `" +
          a.symbol +
          "` [0x" +
          format_hex_u64(a.start_addr) +
          ", 0x" +
          format_hex_u64(a.end_addr) +
          ") vs `" +
          b.symbol +
          "` [0x" +
          format_hex_u64(b.start_addr) +
          ", 0x" +
          format_hex_u64(b.end_addr) +
          ")"
        resolution_errors.push(err_msg)
        flagged_findings.push(err_msg)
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
    " forbidden branch/div findings, " +
    resolution_errors.length().to_string() +
    " symbol resolution errors."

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
    audited_ranges,
    excluded_symbols,
    resolution_errors,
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
/// symbol, observed zero forbidden division/branch instructions, had zero symbol
/// identity / address-span / policy resolution errors (`V032-H-001`), and covered
/// every required symbol family when `required_symbol_families` is non-empty (`C9`, `V032-H-004`).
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
    return Err(
      "objdump scan target_binary_sha256 is not a valid 64-hex SHA-256",
    )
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
  if scan.audited_ranges.is_empty() {
    return Err("objdump scan audited_ranges is empty")
  }
  if !scan.resolution_errors.is_empty() {
    return Err(
      "objdump scan symbol resolution errors: " +
      join_csv_strings(scan.resolution_errors),
    )
  }
  if scan.branch_leak_count != 0 || !scan.flagged_instructions.is_empty() {
    return Err(
      "objdump scan detected " +
      scan.branch_leak_count.to_string() +
      " forbidden branch/division findings",
    )
  }
  let mut passing_ct_ranges = 0
  for r in scan.audited_ranges {
    if r.policy != SymbolCtPolicy::Excluded {
      if r.instruction_count <= 0 {
        return Err(
          "audited CT symbol `" + r.symbol + "` has 0 scanned instructions",
        )
      }
      if !r.passed {
        return Err(
          "audited CT symbol `" + r.symbol + "` failed constant-time policy",
        )
      }
      if r.policy == SymbolCtPolicy::StrictBranchless &&
        r.inlined_into.length() > 0 {
        return Err(
          "StrictBranchless symbol `" +
          r.symbol +
          "` must not have non-empty inlined_into (`" +
          r.inlined_into +
          "`)",
        )
      }
      passing_ct_ranges = passing_ct_ranges + 1
    }
  }
  if passing_ct_ranges <= 0 {
    return Err("objdump scan contains 0 non-excluded passing audited ranges")
  }
  if !required_symbol_families.is_empty() {
    match
      verify_required_symbol_families(
        scan.inspected_symbols,
        required_symbol_families,
      ) {
      Ok(_) => ()
      Err(missing) => {
        let suppressed : Array[String] = []
        let lower_excl = scan.excluded_symbols.map(ascii_lower)
        for fam in required_symbol_families {
          let (fam_name, patterns) = fam
          if array_contains_str(missing, fam_name) {
            let mut in_excl = false
            for ex in lower_excl {
              for pat in patterns {
                let lp = ascii_lower(pat)
                if lp.length() > 0 && ex.contains(lp) {
                  in_excl = true
                  break
                }
              }
              if in_excl {
                break
              }
            }
            if in_excl {
              suppressed.push(fam_name)
            }
          }
        }
        if !suppressed.is_empty() {
          return Err(
            "objdump scan missing required symbol families (suppressed by exclusion: " +
            join_csv_strings(suppressed) +
            "): " +
            join_csv_strings(missing),
          )
        }
        return Err(
          "objdump scan missing required symbol families: " +
          join_csv_strings(missing),
        )
      }
    }
    // Enforce A2-05: every required family must also be backed by at least one
    // passing non-excluded AuditedSymbolRange with `instruction_count > 0`.
    let missing_backed : Array[String] = []
    for fam in required_symbol_families {
      let (fam_name, patterns) = fam
      let mut backed = false
      for r in scan.audited_ranges {
        if r.policy == SymbolCtPolicy::Excluded ||
          !r.passed ||
          r.instruction_count <= 0 {
          continue
        }
        let lsym = ascii_lower(r.symbol)
        let lcan = ascii_lower(r.canonical_name)
        for pat in patterns {
          let lp = ascii_lower(pat)
          if lp.length() > 0 && (lsym.contains(lp) || lcan.contains(lp)) {
            backed = true
            break
          }
        }
        if backed {
          break
        }
      }
      if !backed {
        missing_backed.push(fam_name)
      }
    }
    if !missing_backed.is_empty() {
      return Err(
        "objdump scan required symbol families lack non-empty passing audited ranges: " +
        join_csv_strings(missing_backed),
      )
    }
  }
  Ok(())
}

///|
/// Fail-closed Fe9 small-multiplication exact symbol identity gate (`V032-H-001`, `R1-17`):
/// verifies `fe9__secp__mul__small__bounded` and `fe9__secp__mul__small__ct` both
/// resolve independently as distinct standalone `StrictBranchless` compiled ranges
/// with non-zero instructions, empty `inlined_into`, and zero policy shadowing by
/// `fe9__secp__mul__small`.
pub fn verify_fe9_mul_small_identity_gate(
  scan : ObjdumpScanResult,
  expected_binary_digest : String,
) -> Result[Array[AuditedSymbolRange], String] {
  match verify_objdump_scan_gate(scan, expected_binary_digest) {
    Err(e) => return Err(e)
    Ok(_) => ()
  }
  let required : Array[String] = [
    "fe9__secp__mul__small__bounded",
    "fe9__secp__mul__small__ct",
  ]
  let resolved : Array[AuditedSymbolRange] = []
  for req_name in required {
    let mut found : AuditedSymbolRange? = None
    for r in scan.audited_ranges {
      if r.canonical_name == req_name {
        match found {
          Some(_) =>
            return Err("ambiguous duplicate Fe9 small-mul symbol: " + req_name)
          None => found = Some(r)
        }
      }
    }
    match found {
      None => return Err("missing required Fe9 small-mul CT symbol: " + req_name)
      Some(r) => {
        if r.policy != SymbolCtPolicy::StrictBranchless {
          return Err(
            "Fe9 small-mul CT symbol `" +
            req_name +
            "` was suppressed or did not resolve under StrictBranchless policy",
          )
        }
        if r.inlined_into.length() > 0 {
          return Err(
            "Fe9 small-mul StrictBranchless symbol `" +
            req_name +
            "` must not have non-empty inlined_into (`" +
            r.inlined_into +
            "`)",
          )
        }
        if !r.passed || r.instruction_count <= 0 {
          return Err(
            "Fe9 small-mul CT symbol `" +
            req_name +
            "` failed strict branchless verification",
          )
        }
        resolved.push(r)
      }
    }
  }
  // Also include the general symbol range if emitted (following its declared policy).
  for r in scan.audited_ranges {
    if r.canonical_name == "fe9__secp__mul__small" {
      resolved.push(r)
    }
  }
  Ok(resolved)
}

///|
/// Fail-closed native SafeGCD30 compiled disassembly coverage gate (`V032-H-002`,
/// `R1-18`, `A2-04`):
/// resolves all four SafeGCD30 CT kernels (`sg30_update_de_30`, `sg30_update_fg_30_ct`,
/// `sg30_normalize_30`, `sg30_invert_ct_core`) to independent standalone compiled
/// ranges under their own declared policies:
/// - `StrictBranchless` kernels (`sg30_update_de_30`, `sg30_update_fg_30_ct`,
///   `sg30_normalize_30`) MUST NEVER inherit a `PublicCountedLoop` host policy via
///   `inlined_into`; any `inlined_bindings` entry or non-empty `inlined_into` on a
///   `StrictBranchless` routine fails closed immediately.
/// - `sg30_invert_ct_core` (`PublicCountedLoop`) requires exact standalone compiled
///   identity and exact counted-loop back-edge provenance (2 backward public counter loops).
/// Evidence ceiling: `L2` (compiled disassembly). `V032-H-003` remains model-open.
pub fn verify_safegcd30_objdump_scan_gate(
  scan : ObjdumpScanResult,
  expected_binary_digest : String,
  inlined_bindings? : Array[(String, String)] = [],
) -> Result[Array[AuditedSymbolRange], String] {
  match verify_objdump_scan_gate(scan, expected_binary_digest) {
    Err(e) => return Err(e)
    Ok(_) => ()
  }
  let required : Array[(String, Array[String], SymbolCtPolicy)] = [
    (
      "sg30_update_de_30",
      ["sg30__update__de__30", "sg30_update_de_30"],
      SymbolCtPolicy::StrictBranchless,
    ),
    (
      "sg30_update_fg_30_ct",
      ["sg30__update__fg__30__ct", "sg30_update_fg_30_ct"],
      SymbolCtPolicy::StrictBranchless,
    ),
    (
      "sg30_normalize_30",
      ["sg30__normalize__30", "sg30_normalize_30"],
      SymbolCtPolicy::StrictBranchless,
    ),
    (
      "sg30_invert_ct_core",
      ["sg30__invert__ct__core", "sg30_invert_ct_core"],
      SymbolCtPolicy::PublicCountedLoop,
    ),
  ]
  // Reject ANY inlined_bindings entry targeting a StrictBranchless routine or attempting
  // unbacked host-policy inheritance (`R1-18`, `A2-04`).
  for b in inlined_bindings {
    let (b_routine, b_host) = b
    for item in required {
      let (routine_id, names, expected_policy) = item
      if b_routine == routine_id || array_contains_str(names, b_routine) {
        if expected_policy == SymbolCtPolicy::StrictBranchless {
          return Err(
            "StrictBranchless SafeGCD30 routine `" +
            routine_id +
            "` cannot use inlined_into binding (`" +
            b_host +
            "`) or inherit a host policy; exact standalone compiled symbol is required",
          )
        }
        return Err(
          "SafeGCD30 routine `" +
          routine_id +
          "` rejects unbacked inlined_into binding (`" +
          b_host +
          "`); exact standalone compiled symbol is required",
        )
      }
    }
    return Err(
      "unknown SafeGCD30 inlined_into binding `" +
      b_routine +
      "` -> `" +
      b_host +
      "` rejected fail-closed",
    )
  }
  let resolved : Array[AuditedSymbolRange] = []
  for item in required {
    let (routine_id, names, expected_policy) = item
    let mut direct : AuditedSymbolRange? = None
    for r in scan.audited_ranges {
      if array_contains_str(names, r.canonical_name) {
        match direct {
          Some(_) =>
            return Err(
              "ambiguous duplicate SafeGCD30 routine resolution: " + routine_id,
            )
          None => direct = Some(r)
        }
      }
    }
    match direct {
      Some(r) => {
        if r.policy != expected_policy {
          return Err(
            "SafeGCD30 routine `" +
            routine_id +
            "` resolved under unexpected policy",
          )
        }
        if r.inlined_into.length() > 0 {
          return Err(
            "SafeGCD30 routine `" +
            routine_id +
            "` has forbidden non-empty inlined_into (`" +
            r.inlined_into +
            "`)",
          )
        }
        if !r.passed || r.instruction_count <= 0 {
          return Err(
            "SafeGCD30 routine `" + routine_id + "` failed compiled CT audit",
          )
        }
        resolved.push(r)
      }
      None =>
        return Err(
          "SafeGCD30 routine `" +
          routine_id +
          "` absent as standalone compiled symbol (inlined host inheritance forbidden)",
        )
    }
  }
  Ok(resolved)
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
