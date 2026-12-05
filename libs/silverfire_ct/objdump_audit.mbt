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
    "sfj_arm_k1_sign_core_ct",
    "sfj_arm_k1_scalar_mul_base_ct",
    "sfj_arm_p256_sign_core_ct",
    "sfj_arm_p256_scalar_mul_base_ct",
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
    "sg30__int__is__zero__mask",
    "sg30__signed30__is__zero__mask",
    "sg30__apply__convergence__guard",
    "sg30__valid__mask__to__u64",
    "sg30__valid__mask__to__choice",
    "sbb__u64",
    "adc__u64",
    "mul__wide__u64",
    "mbcrypto_rfc6979_select_candidate_ct",
    "mbcrypto_ct_modinv_u256",
    "mbcrypto_safegcd62_divsteps_ct",
    "sfj_arm_k1_sign_core_ct_ws_stack",
    "sfj_arm_k1_scalar_mul_base_ct_ws_stack",
    "sfj_arm_p256_sign_core_ct_ws_stack",
    "sfj_arm_p256_scalar_mul_base_ct_ws_stack",
  ]
}

///|
/// Default looping / RC-boxed CT arithmetic kernels where fixed-iteration public loop
/// or MoonBit RC-drop branches (`b.le`/`b.gt`/`b.ne`/`b.eq`) are permitted, while
/// secret register zero/bit test branches (`cbz`/`cbnz`/`tbz`/`tbnz`) and ALL
/// division opcodes (`udiv`/`sdiv`/`div`/`idiv`) are strictly forbidden.
/// Includes pure-MoonBit `sg30__invert__ct__core` (fixed 20x30 public divstep loops)
/// under `V032-H-002`, checked SafeGCD30 inversion/signing wrappers (`SFC-022`),
/// and ARMv8-A Jasmin point/signing kernels (`sfj_arm_*_ct>`, distinct from
/// `StrictBranchless` `*_ws_stack` trampolines).
pub fn default_no_zero_bit_branch_substrings() -> Array[String] {
  [
    "ct__lt__",
    "fe9__table__ct__lookup",
    "mont__mul__u256",
    "scalar__mul__base__comb__ct",
    "normalize__low__s",
    "sg30__invert__ct__core",
    "inv__ct__checked",
    "ct__sign__s__from__inv",
    "safegcd30__invert__ct__alloc",
    "safegcd30__secp__n__inv__ct",
    "safegcd30__p256__n__inv__ct",
    "safegcd30__fe9__secp__inv__ct__checked",
    "safegcd30__fe9__p256__inv__ct__checked",
    "sfj_k1_sign_core_ct_x86",
    "sfj_p256_sign_core_ct_x86",
    "sfj_k1_scalar_mul_base_ct_x86",
    "sfj_p256_scalar_mul_base_ct_x86",
    "sfj_k1_sign_core_ct_arm_in_dit",
    "sfj_p256_sign_core_ct_arm_in_dit",
    "sfj_k1_scalar_mul_base_ct_arm_in_dit",
    "sfj_p256_scalar_mul_base_ct_arm_in_dit",
    "sfj_arm_k1_sign_core_ct>",
    "sfj_arm_k1_scalar_mul_base_ct>",
    "sfj_arm_p256_sign_core_ct>",
    "sfj_arm_p256_scalar_mul_base_ct>",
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
fn is_x86_prefix_token(tok : String) -> Bool {
  tok == "notrack" ||
  tok == "bnd" ||
  tok == "lock" ||
  tok == "rep" ||
  tok == "repe" ||
  tok == "repz" ||
  tok == "repne" ||
  tok == "repnz" ||
  tok == "data16" ||
  tok == "addr32" ||
  tok == "cs" ||
  tok == "ds" ||
  tok == "es" ||
  tok == "fs" ||
  tok == "gs" ||
  tok == "ss" ||
  tok == "xacquire" ||
  tok == "xrelease" ||
  tok == "rex" ||
  tok.has_prefix("rex.")
}

///|
fn is_indirect_branch_opcode(op : String, operands : String) -> Bool {
  if op == "br" ||
    op == "braa" ||
    op == "brab" ||
    op == "braaz" ||
    op == "brabz" ||
    op == "blr" ||
    op == "blraa" ||
    op == "blrab" ||
    op == "blraaz" ||
    op == "blrabz" {
    return true
  }
  (
    op == "jmp" ||
    op == "jmpq" ||
    op == "jmpl" ||
    op == "ljmp" ||
    op == "ljmpq" ||
    op == "call" ||
    op == "callq" ||
    op == "calll" ||
    op == "lcall" ||
    op == "lcallq"
  ) &&
  operands.contains("*")
}

///|
fn strip_disasm_annotations(operands : String) -> String {
  let chars = string_chars(operands)
  let n = chars.length()
  let sb = StringBuilder(capacity=n)
  let mut i = 0
  let mut in_angle = false
  while i < n {
    let c = chars[i]
    if in_angle {
      if c == '>' {
        in_angle = false
      }
      i = i + 1
      continue
    }
    if c == '<' {
      in_angle = true
      i = i + 1
      continue
    }
    if c == '/' && i + 1 < n && chars[i + 1] == '/' {
      break
    }
    // x86 AT&T objdump comments start with `# ` (whitespace after `#`),
    // whereas ARM64 immediates have `#0x...` / `#-...` / `#1` with no space.
    if c == '#' &&
      (i == 0 || chars[i - 1] == ' ' || chars[i - 1] == '\t') &&
      (i + 1 >= n || chars[i + 1] == ' ' || chars[i + 1] == '\t') {
      break
    }
    sb.write_char(c)
    i = i + 1
  }
  trim_ascii_ws(sb.to_string())
}

///|
fn trim_ascii_ws(s : String) -> String {
  let chars = string_chars(s)
  let n = chars.length()
  let mut start = 0
  while start < n && (chars[start] == ' ' || chars[start] == '\t') {
    start = start + 1
  }
  let mut end = n
  while end > start &&
    (chars[end - 1] == ' ' || chars[end - 1] == '\t' || chars[end - 1] == '\r') {
    end = end - 1
  }
  slice_chars_to_string(chars, start, end)
}

///|
fn is_ident_char(c : Char) -> Bool {
  (c >= 'a' && c <= 'z') ||
  (c >= 'A' && c <= 'Z') ||
  (c >= '0' && c <= '9') ||
  c == '_'
}

///|
fn is_bare_x86_register_name(tok : String) -> Bool {
  if tok == "rax" ||
    tok == "rbx" ||
    tok == "rcx" ||
    tok == "rdx" ||
    tok == "rsi" ||
    tok == "rdi" ||
    tok == "rbp" ||
    tok == "rsp" ||
    tok == "rip" ||
    tok == "eax" ||
    tok == "ebx" ||
    tok == "ecx" ||
    tok == "edx" ||
    tok == "esi" ||
    tok == "edi" ||
    tok == "ebp" ||
    tok == "esp" ||
    tok == "eip" ||
    tok == "ax" ||
    tok == "bx" ||
    tok == "cx" ||
    tok == "dx" ||
    tok == "si" ||
    tok == "di" ||
    tok == "bp" ||
    tok == "ah" ||
    tok == "bh" ||
    tok == "ch" ||
    tok == "dh" ||
    tok == "bl" ||
    tok == "cl" ||
    tok == "dl" ||
    tok == "sil" ||
    tok == "dil" ||
    tok == "bpl" ||
    tok == "spl" ||
    tok == "r8" ||
    tok == "r9" ||
    tok == "r10" ||
    tok == "r11" ||
    tok == "r12" ||
    tok == "r13" ||
    tok == "r14" ||
    tok == "r15" ||
    tok == "r8d" ||
    tok == "r9d" ||
    tok == "r10d" ||
    tok == "r11d" ||
    tok == "r12d" ||
    tok == "r13d" ||
    tok == "r14d" ||
    tok == "r15d" ||
    tok == "r8w" ||
    tok == "r9w" ||
    tok == "r10w" ||
    tok == "r11w" ||
    tok == "r12w" ||
    tok == "r13w" ||
    tok == "r14w" ||
    tok == "r15w" ||
    tok == "r8b" ||
    tok == "r9b" ||
    tok == "r10b" ||
    tok == "r11b" ||
    tok == "r12b" ||
    tok == "r13b" ||
    tok == "r14b" ||
    tok == "r15b" ||
    tok == "r8l" ||
    tok == "r9l" ||
    tok == "r10l" ||
    tok == "r11l" ||
    tok == "r12l" ||
    tok == "r13l" ||
    tok == "r14l" ||
    tok == "r15l" {
    return true
  }
  if tok.has_prefix("xmm") || tok.has_prefix("ymm") || tok.has_prefix("zmm") {
    let chars = string_chars(tok)
    if chars.length() >= 4 {
      let mut all_d = true
      for i = 3; i < chars.length(); i = i + 1 {
        if chars[i] < '0' || chars[i] > '9' {
          all_d = false
          break
        }
      }
      if all_d {
        return true
      }
    }
  }
  false
}

///|
fn is_x86_only_opcode(op : String) -> Bool {
  op == "jmp" ||
  op == "jmpq" ||
  op == "jmpl" ||
  op == "ljmp" ||
  op == "ljmpq" ||
  op == "call" ||
  op == "callq" ||
  op == "calll" ||
  op == "lcall" ||
  op == "lcallq" ||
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
  op == "lea" ||
  op == "leaq" ||
  op == "leal" ||
  op == "push" ||
  op == "pushq" ||
  op == "pop" ||
  op == "popq" ||
  op == "xor" ||
  op == "xorl" ||
  op == "xorq" ||
  op == "test" ||
  op == "testl" ||
  op == "testq" ||
  op == "imul" ||
  op == "imulq" ||
  op == "imull" ||
  op == "idiv" ||
  op == "idivq" ||
  op == "idivl" ||
  op == "div" ||
  op == "divq" ||
  op == "divl" ||
  op == "shl" ||
  op == "shr" ||
  op == "sar" ||
  op == "sal" ||
  op == "movzx" ||
  op == "movsx" ||
  op == "movsxd" ||
  op == "inc" ||
  op == "incl" ||
  op == "incq" ||
  op == "dec" ||
  op == "decl" ||
  op == "decq" ||
  op.has_prefix("cmov") ||
  op.has_prefix("set")
}

///|
/// Reject non-AT&T x86 disassembly syntax (e.g., Intel-syntax `jmp rax`,
/// `call QWORD PTR [rax]`, bare x86 registers without `%` prefix, or Intel
/// `[...]` memory syntax on x86 opcodes) (`A2-08`).
fn detect_non_att_x86_syntax(op : String, operands : String) -> String? {
  let clean = ascii_lower(strip_disasm_annotations(operands))
  if clean.length() == 0 {
    return None
  }
  if clean.contains("byte ptr") ||
    clean.contains("word ptr") ||
    clean.contains("dword ptr") ||
    clean.contains("qword ptr") ||
    clean.contains("xmmword ptr") ||
    clean.contains("ymmword ptr") ||
    clean.contains("zmmword ptr") ||
    clean.contains("tbyte ptr") ||
    clean.contains("fword ptr") ||
    clean.contains("oword ptr") ||
    clean.contains("ptr [") {
    return Some("non-AT&T Intel memory size specifier in `" + op + " " + clean + "`")
  }
  if (
      op == "jmp" ||
      op == "jmpq" ||
      op == "jmpl" ||
      op == "call" ||
      op == "callq" ||
      op == "calll"
    ) &&
    !clean.contains("*") {
    match parse_branch_target_addr(clean) {
      Some(_) => ()
      None =>
        return Some(
          "non-AT&T x86 indirect transfer syntax `" + op + " " + clean + "`",
        )
    }
  }
  if is_x86_only_opcode(op) && (clean.contains("[") || clean.contains("]")) {
    return Some("non-AT&T Intel bracket memory operand in `" + op + " " + clean + "`")
  }
  let chars = string_chars(clean)
  let n = chars.length()
  let mut i = 0
  while i < n {
    if is_ident_char(chars[i]) {
      let start = i
      while i < n && is_ident_char(chars[i]) {
        i = i + 1
      }
      let prev_pct = start > 0 && chars[start - 1] == '%'
      let prev_dot = start > 0 && chars[start - 1] == '.'
      if !prev_pct && !prev_dot {
        let tok = slice_chars_to_string(chars, start, i)
        if is_bare_x86_register_name(tok) {
          return Some(
            "non-AT&T bare x86 register `" + tok + "` (missing `%`) in `" + op + " " + clean + "`",
          )
        }
        if is_x86_only_opcode(op) && (tok == "al" || tok == "sp") {
          return Some(
            "non-AT&T bare x86 register `" + tok + "` (missing `%`) in `" + op + " " + clean + "`",
          )
        }
      }
    } else {
      i = i + 1
    }
  }
  None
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
/// x86 conditional branches that read `CF` (Carry Flag) (`R1-18`).
/// Unary `inc`/`dec` preserve `CF` without defining it from the public induction
/// counter, so carry-reading branches MUST require untainted `CF` provenance.
fn is_x86_carry_branch_opcode(op : String) -> Bool {
  op == "jb" ||
  op == "jc" ||
  op == "jnae" ||
  op == "jae" ||
  op == "jnb" ||
  op == "jnc" ||
  op == "jbe" ||
  op == "jna" ||
  op == "ja" ||
  op == "jnbe"
}

///|
/// x86 branches that read BOTH `CF` and `ZF` (`R1-18`).
fn is_x86_carry_and_zero_branch_opcode(op : String) -> Bool {
  op == "jbe" || op == "jna" || op == "ja" || op == "jnbe"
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
/// Exact allowed public counted-loop back-edge count per canonical symbol (`R1-18`, `A2-04`).
fn expected_public_counted_loop_count(canonical : String) -> Int? {
  if canonical == "sg30__invert__ct__core" || canonical == "sg30_invert_ct_core" {
    Some(2)
  } else {
    None
  }
}

///|
fn split_operands_top_level(clean_ops : String) -> Array[String] {
  let out : Array[String] = []
  let chars = string_chars(clean_ops)
  let n = chars.length()
  let mut start = 0
  let mut paren = 0
  let mut bracket = 0
  for i = 0; i < n; i = i + 1 {
    let c = chars[i]
    if c == '(' {
      paren = paren + 1
    } else if c == ')' && paren > 0 {
      paren = paren - 1
    } else if c == '[' {
      bracket = bracket + 1
    } else if c == ']' && bracket > 0 {
      bracket = bracket - 1
    } else if c == ',' && paren == 0 && bracket == 0 {
      let piece = trim_ascii_ws(slice_chars_to_string(chars, start, i))
      if piece.length() > 0 {
        out.push(piece)
      }
      start = i + 1
    }
  }
  let tail = trim_ascii_ws(slice_chars_to_string(chars, start, n))
  if tail.length() > 0 {
    out.push(tail)
  }
  out
}

///|
fn parse_decimal_int(s : String) -> Int? {
  let chars = string_chars(s)
  if chars.length() == 0 {
    return None
  }
  let mut acc = 0
  for c in chars {
    if c < '0' || c > '9' {
      return None
    }
    acc = acc * 10 + (c.to_int() - '0'.to_int())
    if acc > 1000 {
      return None
    }
  }
  Some(acc)
}

///|
/// Canonicalize an ARM64 (`wN`/`xN`) or x86_64 AT&T (`%reg`) GP register name
/// so sub-register widths alias to the same architectural register (`R1-18`, `A2-04`).
fn canonical_reg_name(raw_tok : String) -> String? {
  let tok = ascii_lower(trim_ascii_ws(raw_tok))
  if tok.length() == 0 {
    return None
  }
  if tok.has_prefix("%") {
    let r = slice_chars_to_string(string_chars(tok), 1, tok.length())
    if r == "rax" || r == "eax" || r == "ax" || r == "al" || r == "ah" {
      return Some("x86:ax")
    }
    if r == "rbx" || r == "ebx" || r == "bx" || r == "bl" || r == "bh" {
      return Some("x86:bx")
    }
    if r == "rcx" || r == "ecx" || r == "cx" || r == "cl" || r == "ch" {
      return Some("x86:cx")
    }
    if r == "rdx" || r == "edx" || r == "dx" || r == "dl" || r == "dh" {
      return Some("x86:dx")
    }
    if r == "rsi" || r == "esi" || r == "si" || r == "sil" {
      return Some("x86:si")
    }
    if r == "rdi" || r == "edi" || r == "di" || r == "dil" {
      return Some("x86:di")
    }
    if r == "rbp" || r == "ebp" || r == "bp" || r == "bpl" {
      return Some("x86:bp")
    }
    if r == "rsp" || r == "esp" || r == "sp" || r == "spl" {
      return Some("x86:sp")
    }
    if r.has_prefix("r") {
      let chars = string_chars(r)
      let mut end = chars.length()
      if end >= 2 {
        let last = chars[end - 1]
        if last == 'd' || last == 'w' || last == 'b' || last == 'l' {
          end = end - 1
        }
      }
      match parse_decimal_int(slice_chars_to_string(chars, 1, end)) {
        Some(num) if num >= 8 && num <= 15 =>
          return Some("x86:r" + num.to_string())
        _ => ()
      }
    }
    return None
  }
  if tok == "sp" || tok == "wsp" {
    return Some("arm:sp")
  }
  if tok == "xzr" || tok == "wzr" {
    return Some("arm:zr")
  }
  if tok == "fp" {
    return Some("arm:r29")
  }
  if tok == "lr" {
    return Some("arm:r30")
  }
  let chars = string_chars(tok)
  if chars.length() >= 2 && (chars[0] == 'x' || chars[0] == 'w') {
    match parse_decimal_int(slice_chars_to_string(chars, 1, chars.length())) {
      Some(num) if num >= 0 && num <= 30 =>
        return Some("arm:r" + num.to_string())
      _ => ()
    }
  }
  None
}

///|
/// Return `true` iff `raw_tok` is a full 32-bit or 64-bit x86_64 AT&T GP register
/// (`%e*`, `%r*`, `%r8d`..`%r15d`) whose write defines/zero-extends all 64 bits of
/// the architectural register (`R1-18`, `A2-04` H2). 8-bit (`%al`/`%ah`/`%r8b`) and
/// 16-bit (`%ax`/`%r8w`) sub-register writes preserve upper bits and return `false`.
fn is_x86_full_32_or_64_reg(raw_tok : String) -> Bool {
  let tok = ascii_lower(trim_ascii_ws(raw_tok))
  if !tok.has_prefix("%") {
    return false
  }
  let r = slice_chars_to_string(string_chars(tok), 1, tok.length())
  if r == "rax" ||
    r == "eax" ||
    r == "rbx" ||
    r == "ebx" ||
    r == "rcx" ||
    r == "ecx" ||
    r == "rdx" ||
    r == "edx" ||
    r == "rsi" ||
    r == "esi" ||
    r == "rdi" ||
    r == "edi" ||
    r == "rbp" ||
    r == "ebp" ||
    r == "rsp" ||
    r == "esp" {
    return true
  }
  if r.has_prefix("r") {
    let chars = string_chars(r)
    let mut end = chars.length()
    if end >= 2 && chars[end - 1] == 'd' {
      end = end - 1
    }
    match parse_decimal_int(slice_chars_to_string(chars, 1, end)) {
      Some(num) if num >= 8 && num <= 15 => return true
      _ => ()
    }
  }
  false
}

///|
fn is_writable_counter_reg(reg : String) -> Bool {
  reg != "arm:sp" &&
  reg != "arm:zr" &&
  reg != "arm:r29" &&
  reg != "arm:r30" &&
  reg != "x86:sp"
}

///|
fn is_callee_saved_reg(reg : String) -> Bool {
  if reg == "x86:bx" ||
    reg == "x86:bp" ||
    reg == "x86:r12" ||
    reg == "x86:r13" ||
    reg == "x86:r14" ||
    reg == "x86:r15" {
    return true
  }
  if reg.has_prefix("arm:r") {
    let chars = string_chars(reg)
    match parse_decimal_int(slice_chars_to_string(chars, 5, chars.length())) {
      Some(num) => num >= 19 && num <= 28
      None => false
    }
  } else {
    false
  }
}

///|
/// Parse an ARM64 (`#imm`) or x86_64 AT&T (`$imm`) immediate constant.
/// Returns `Some(is_nonzero)` when `tok` is strictly a pure numeric immediate.
fn parse_immediate_nonzero(raw_tok : String, prefix : Char) -> Bool? {
  let tok = trim_ascii_ws(raw_tok)
  let chars = string_chars(tok)
  let n = chars.length()
  if n < 2 || chars[0] != prefix {
    return None
  }
  let mut i = 1
  if i < n && (chars[i] == '-' || chars[i] == '+') {
    i = i + 1
  }
  if i >= n {
    return None
  }
  if i + 2 <= n && chars[i] == '0' && (chars[i + 1] == 'x' || chars[i + 1] == 'X') {
    i = i + 2
    if i >= n {
      return None
    }
    let mut nonzero = false
    while i < n {
      let c = chars[i]
      if !is_ascii_hex_char(c) {
        return None
      }
      if c != '0' {
        nonzero = true
      }
      i = i + 1
    }
    return Some(nonzero)
  }
  let mut nonzero = false
  while i < n {
    let c = chars[i]
    if c < '0' || c > '9' {
      return None
    }
    if c != '0' {
      nonzero = true
    }
    i = i + 1
  }
  Some(nonzero)
}

///|
fn is_arm_immediate(tok : String) -> Bool {
  parse_immediate_nonzero(tok, '#') is Some(_)
}

///|
fn is_arm_nonzero_immediate(tok : String) -> Bool {
  match parse_immediate_nonzero(tok, '#') {
    Some(nz) => nz
    None => false
  }
}

///|
fn is_x86_immediate(tok : String) -> Bool {
  parse_immediate_nonzero(tok, '$') is Some(_)
}

///|
fn is_x86_nonzero_immediate(tok : String) -> Bool {
  match parse_immediate_nonzero(tok, '$') {
    Some(nz) => nz
    None => false
  }
}

///|
fn extract_bracket_base_reg(opnd : String) -> String? {
  let chars = string_chars(opnd)
  let n = chars.length()
  let mut start = -1
  for i = 0; i < n; i = i + 1 {
    if chars[i] == '[' {
      start = i + 1
      break
    }
  }
  if start < 0 || start >= n {
    return None
  }
  let mut end = start
  while end < n && chars[end] != ',' && chars[end] != ']' {
    end = end + 1
  }
  canonical_reg_name(slice_chars_to_string(chars, start, end))
}

///|
fn pub_regs_add(regs : Array[String], reg : String) -> Array[String] {
  if array_contains_str(regs, reg) {
    regs.copy()
  } else {
    let out = regs.copy()
    out.push(reg)
    out
  }
}

///|
fn pub_regs_remove(regs : Array[String], reg : String) -> Array[String] {
  let out : Array[String] = []
  for r in regs {
    if r != reg {
      out.push(r)
    }
  }
  out
}

///|
fn pub_regs_intersect(a : Array[String], b : Array[String]) -> Array[String] {
  let out : Array[String] = []
  for r in a {
    if array_contains_str(b, r) {
      out.push(r)
    }
  }
  out
}

///|
fn pub_regs_eq(a : Array[String], b : Array[String]) -> Bool {
  if a.length() != b.length() {
    return false
  }
  for r in a {
    if !array_contains_str(b, r) {
      return false
    }
  }
  true
}

///|
fn is_arm_non_flag_modifying_op(op : String) -> Bool {
  op == "mov" ||
  op == "movz" ||
  op == "movk" ||
  op == "movn" ||
  op == "mvn" ||
  op == "add" ||
  op == "sub" ||
  op == "and" ||
  op == "orr" ||
  op == "orn" ||
  op == "eor" ||
  op == "eon" ||
  op == "bic" ||
  op == "mul" ||
  op == "madd" ||
  op == "msub" ||
  op == "umulh" ||
  op == "smulh" ||
  op == "umaddl" ||
  op == "smaddl" ||
  op == "umull" ||
  op == "smull" ||
  op == "lsr" ||
  op == "lsl" ||
  op == "asr" ||
  op == "ror" ||
  op == "ubfm" ||
  op == "sbfm" ||
  op == "bfm" ||
  op == "extr" ||
  op == "neg" ||
  op == "csel" ||
  op == "csinc" ||
  op == "csinv" ||
  op == "csneg" ||
  op == "cset" ||
  op == "csetm" ||
  op == "ldr" ||
  op == "ldrb" ||
  op == "ldrh" ||
  op == "ldrsb" ||
  op == "ldrsh" ||
  op == "ldrsw" ||
  op == "ldur" ||
  op == "ldp" ||
  op == "ldnp" ||
  op == "str" ||
  op == "strb" ||
  op == "strh" ||
  op == "stur" ||
  op == "stp" ||
  op == "stnp" ||
  op == "adr" ||
  op == "adrp" ||
  op == "sxtw" ||
  op == "sxth" ||
  op == "sxtb" ||
  op == "uxtw" ||
  op == "uxth" ||
  op == "uxtb" ||
  op == "rbit" ||
  op == "rev" ||
  op == "rev16" ||
  op == "rev32" ||
  op == "clz" ||
  op == "movi" ||
  op == "fmov" ||
  op == "nop" ||
  op == "hint" ||
  op == "dmb" ||
  op == "dsb" ||
  op == "isb" ||
  op == "yield"
}

///|
fn is_x86_non_flag_modifying_op(op : String) -> Bool {
  op == "mov" ||
  op == "movb" ||
  op == "movw" ||
  op == "movl" ||
  op == "movq" ||
  op == "movzbl" ||
  op == "movzwl" ||
  op == "movzbq" ||
  op == "movzwq" ||
  op == "movsbl" ||
  op == "movswl" ||
  op == "movslq" ||
  op == "lea" ||
  op == "leal" ||
  op == "leaq" ||
  op == "push" ||
  op == "pushq" ||
  op == "pop" ||
  op == "popq" ||
  op == "xchg" ||
  op == "xchgl" ||
  op == "xchgq" ||
  op == "bswap" ||
  op == "bswapl" ||
  op == "bswapq" ||
  op == "cdqe" ||
  op == "cqo" ||
  op == "nop" ||
  op == "nopl" ||
  op == "nopw" ||
  op == "endbr64" ||
  op == "endbr32" ||
  op.has_prefix("cmov") ||
  op.has_prefix("set")
}

///|
/// Return `Some(reg)` when `(op, operands)` is a constant-step immediate induction
/// update on `reg` (`subs/adds/sub/add reg, reg, #nonzero_imm` on ARM64;
/// `sub/add $nonzero_imm, %reg` or `dec/inc %reg` on x86_64 AT&T).
fn match_constant_step_update_reg(op : String, operands : String) -> String? {
  let clean = strip_disasm_annotations(operands)
  let ops = split_operands_top_level(clean)
  if (op == "subs" || op == "adds" || op == "sub" || op == "add") &&
    ops.length() == 3 {
    match (canonical_reg_name(ops[0]), canonical_reg_name(ops[1])) {
      (Some(d), Some(s)) if d == s &&
        is_writable_counter_reg(d) &&
        is_arm_nonzero_immediate(ops[2]) => return Some(d)
      _ => return None
    }
  }
  if (
      op == "sub" ||
      op == "subl" ||
      op == "subq" ||
      op == "add" ||
      op == "addl" ||
      op == "addq"
    ) &&
    ops.length() == 2 &&
    is_x86_nonzero_immediate(ops[0]) &&
    is_x86_full_32_or_64_reg(ops[1]) {
    match canonical_reg_name(ops[1]) {
      Some(d) if is_writable_counter_reg(d) => return Some(d)
      _ => return None
    }
  }
  if (
      op == "dec" ||
      op == "decl" ||
      op == "decq" ||
      op == "inc" ||
      op == "incl" ||
      op == "incq"
    ) &&
    ops.length() == 1 &&
    is_x86_full_32_or_64_reg(ops[0]) {
    match canonical_reg_name(ops[0]) {
      Some(d) if is_writable_counter_reg(d) => return Some(d)
      _ => return None
    }
  }
  None
}

///|
fn is_x86_cmov_opcode(op : String) -> Bool {
  let base = if op.has_suffix("w") || op.has_suffix("l") || op.has_suffix("q") {
    let chars = string_chars(op)
    slice_chars_to_string(chars, 0, chars.length() - 1)
  } else {
    op
  }
  base == "cmova" ||
  base == "cmovae" ||
  base == "cmovb" ||
  base == "cmovbe" ||
  base == "cmovc" ||
  base == "cmove" ||
  base == "cmovg" ||
  base == "cmovge" ||
  base == "cmovl" ||
  base == "cmovle" ||
  base == "cmovna" ||
  base == "cmovnae" ||
  base == "cmovnb" ||
  base == "cmovnbe" ||
  base == "cmovnc" ||
  base == "cmovne" ||
  base == "cmovng" ||
  base == "cmovnge" ||
  base == "cmovnl" ||
  base == "cmovnle" ||
  base == "cmovno" ||
  base == "cmovnp" ||
  base == "cmovns" ||
  base == "cmovnz" ||
  base == "cmovo" ||
  base == "cmovp" ||
  base == "cmovpe" ||
  base == "cmovpo" ||
  base == "cmovs" ||
  base == "cmovz"
}

///|
fn is_x86_setcc_opcode(op : String) -> Bool {
  op == "seta" ||
  op == "setae" ||
  op == "setb" ||
  op == "setbe" ||
  op == "setc" ||
  op == "sete" ||
  op == "setg" ||
  op == "setge" ||
  op == "setl" ||
  op == "setle" ||
  op == "setna" ||
  op == "setnae" ||
  op == "setnb" ||
  op == "setnbe" ||
  op == "setnc" ||
  op == "setne" ||
  op == "setng" ||
  op == "setnge" ||
  op == "setnl" ||
  op == "setnle" ||
  op == "setno" ||
  op == "setnp" ||
  op == "setns" ||
  op == "setnz" ||
  op == "seto" ||
  op == "setp" ||
  op == "setpe" ||
  op == "setpo" ||
  op == "sets" ||
  op == "setz"
}

///|
/// Explicit allowlist of x86_64 AT&T 1-operand instructions whose sole GP write is `ops[0]`.
fn is_x86_unary_single_dest_opcode(op : String) -> Bool {
  op == "inc" ||
  op == "incb" ||
  op == "incw" ||
  op == "incl" ||
  op == "incq" ||
  op == "dec" ||
  op == "decb" ||
  op == "decw" ||
  op == "decl" ||
  op == "decq" ||
  op == "neg" ||
  op == "negb" ||
  op == "negw" ||
  op == "negl" ||
  op == "negq" ||
  op == "not" ||
  op == "notb" ||
  op == "notw" ||
  op == "notl" ||
  op == "notq" ||
  op == "pop" ||
  op == "popq" ||
  op == "popl" ||
  op == "bswap" ||
  op == "bswapl" ||
  op == "bswapq" ||
  op == "shl" ||
  op == "shlb" ||
  op == "shlw" ||
  op == "shll" ||
  op == "shlq" ||
  op == "shr" ||
  op == "shrb" ||
  op == "shrw" ||
  op == "shrl" ||
  op == "shrq" ||
  op == "sal" ||
  op == "salb" ||
  op == "salw" ||
  op == "sall" ||
  op == "salq" ||
  op == "sar" ||
  op == "sarb" ||
  op == "sarw" ||
  op == "sarl" ||
  op == "sarq" ||
  op == "rol" ||
  op == "rolb" ||
  op == "rolw" ||
  op == "roll" ||
  op == "rolq" ||
  op == "ror" ||
  op == "rorb" ||
  op == "rorw" ||
  op == "rorl" ||
  op == "rorq" ||
  op == "rcl" ||
  op == "rclb" ||
  op == "rclw" ||
  op == "rcll" ||
  op == "rclq" ||
  op == "rcr" ||
  op == "rcrb" ||
  op == "rcrw" ||
  op == "rcrl" ||
  op == "rcrq" ||
  is_x86_setcc_opcode(op)
}

///|
/// Explicit allowlist of x86_64 AT&T 2/3-operand instructions whose sole GP write is
/// the last operand `ops[ops.length() - 1]` (never multi-dest `mulx`/`xadd`/`cmpxchg`!).
fn is_x86_single_dest_opcode(op : String) -> Bool {
  op == "mov" ||
  op == "movb" ||
  op == "movw" ||
  op == "movl" ||
  op == "movq" ||
  op == "movabs" ||
  op == "movabsq" ||
  op == "movzbl" ||
  op == "movzbq" ||
  op == "movzwl" ||
  op == "movzwq" ||
  op == "movsbl" ||
  op == "movsbq" ||
  op == "movswl" ||
  op == "movswq" ||
  op == "movslq" ||
  op == "movzx" ||
  op == "movsx" ||
  op == "movsxd" ||
  op == "lea" ||
  op == "leal" ||
  op == "leaq" ||
  op == "add" ||
  op == "addb" ||
  op == "addw" ||
  op == "addl" ||
  op == "addq" ||
  op == "adc" ||
  op == "adcb" ||
  op == "adcw" ||
  op == "adcl" ||
  op == "adcq" ||
  op == "adcx" ||
  op == "adcxl" ||
  op == "adcxq" ||
  op == "adox" ||
  op == "adoxl" ||
  op == "adoxq" ||
  op == "sub" ||
  op == "subb" ||
  op == "subw" ||
  op == "subl" ||
  op == "subq" ||
  op == "sbb" ||
  op == "sbbb" ||
  op == "sbbw" ||
  op == "sbbl" ||
  op == "sbbq" ||
  op == "and" ||
  op == "andb" ||
  op == "andw" ||
  op == "andl" ||
  op == "andq" ||
  op == "or" ||
  op == "orb" ||
  op == "orw" ||
  op == "orl" ||
  op == "orq" ||
  op == "xor" ||
  op == "xorb" ||
  op == "xorw" ||
  op == "xorl" ||
  op == "xorq" ||
  op == "imul" ||
  op == "imulw" ||
  op == "imull" ||
  op == "imulq" ||
  op == "shl" ||
  op == "shlb" ||
  op == "shlw" ||
  op == "shll" ||
  op == "shlq" ||
  op == "shr" ||
  op == "shrb" ||
  op == "shrw" ||
  op == "shrl" ||
  op == "shrq" ||
  op == "sal" ||
  op == "salb" ||
  op == "salw" ||
  op == "sall" ||
  op == "salq" ||
  op == "sar" ||
  op == "sarb" ||
  op == "sarw" ||
  op == "sarl" ||
  op == "sarq" ||
  op == "rol" ||
  op == "rolb" ||
  op == "rolw" ||
  op == "roll" ||
  op == "rolq" ||
  op == "ror" ||
  op == "rorb" ||
  op == "rorw" ||
  op == "rorl" ||
  op == "rorq" ||
  op == "rcl" ||
  op == "rclb" ||
  op == "rclw" ||
  op == "rcll" ||
  op == "rclq" ||
  op == "rcr" ||
  op == "rcrb" ||
  op == "rcrw" ||
  op == "rcrl" ||
  op == "rcrq" ||
  op == "shld" ||
  op == "shldl" ||
  op == "shldq" ||
  op == "shrd" ||
  op == "shrdl" ||
  op == "shrdq" ||
  op == "shlx" ||
  op == "shlxl" ||
  op == "shlxq" ||
  op == "shrx" ||
  op == "shrxl" ||
  op == "shrxq" ||
  op == "sarx" ||
  op == "sarxl" ||
  op == "sarxq" ||
  op == "rorx" ||
  op == "rorxl" ||
  op == "rorxq" ||
  op == "andn" ||
  op == "andnl" ||
  op == "andnq" ||
  op == "bextr" ||
  op == "bextrl" ||
  op == "bextrq" ||
  op == "blsi" ||
  op == "blsil" ||
  op == "blsiq" ||
  op == "blsmsk" ||
  op == "blsmskl" ||
  op == "blsmskq" ||
  op == "blsr" ||
  op == "blsrl" ||
  op == "blsrq" ||
  op == "bzhi" ||
  op == "bzhil" ||
  op == "bzhiq" ||
  op == "pdep" ||
  op == "pdepl" ||
  op == "pdepq" ||
  op == "pext" ||
  op == "pextl" ||
  op == "pextq" ||
  op == "bsf" ||
  op == "bsfw" ||
  op == "bsfl" ||
  op == "bsfq" ||
  op == "bsr" ||
  op == "bsrw" ||
  op == "bsrl" ||
  op == "bsrq" ||
  op == "tzcnt" ||
  op == "tzcntw" ||
  op == "tzcntl" ||
  op == "tzcntq" ||
  op == "lzcnt" ||
  op == "lzcntw" ||
  op == "lzcntl" ||
  op == "lzcntq" ||
  op == "popcnt" ||
  op == "popcntw" ||
  op == "popcntl" ||
  op == "popcntq" ||
  op == "bts" ||
  op == "btsw" ||
  op == "btsl" ||
  op == "btsq" ||
  op == "btr" ||
  op == "btrw" ||
  op == "btrl" ||
  op == "btrq" ||
  op == "btc" ||
  op == "btcw" ||
  op == "btcl" ||
  op == "btcq" ||
  op == "movd" ||
  op == "movaps" ||
  op == "movups" ||
  op == "movdqa" ||
  op == "movdqu" ||
  op == "movsd" ||
  op == "movss" ||
  op == "pxor" ||
  op == "pand" ||
  op == "por" ||
  op == "pandn" ||
  op == "pshufd" ||
  op == "pshuflw" ||
  op == "pshufhw" ||
  op == "punpcklqdq" ||
  op == "punpckhqdq" ||
  op == "punpckldq" ||
  op == "punpckhdq" ||
  op == "paddq" ||
  op == "paddd" ||
  op == "psubq" ||
  op == "psubd" ||
  op == "psrlq" ||
  op == "psllq" ||
  op == "psrldq" ||
  op == "pslldq" ||
  op == "vmovd" ||
  op == "vmovq" ||
  op == "vmovaps" ||
  op == "vmovups" ||
  op == "vmovdqa" ||
  op == "vmovdqu" ||
  op == "vpxor" ||
  op == "vpand" ||
  op == "vpor" ||
  op == "vpshufd" ||
  op == "vpunpcklqdq" ||
  is_x86_cmov_opcode(op)
}

///|
/// Explicit allowlist of ARM64 instructions whose sole GP write is `ops[0]`
/// (plus base register on pre/post-indexed writeback). Multi-destination loads
/// (`ldp`/`ldpsw`/`ldnp`/`ldxp`/`ldaxp`) and atomics (`swp*`/`ldadd*`/`casp*`)
/// are NEVER included here (`R1-18`, `A2-04` H1).
fn is_arm_single_dest_opcode(op : String) -> Bool {
  op == "mov" ||
  op == "movz" ||
  op == "movk" ||
  op == "movn" ||
  op == "mvn" ||
  op == "adr" ||
  op == "adrp" ||
  op == "movi" ||
  op == "fmov" ||
  op == "dup" ||
  op == "umov" ||
  op == "smov" ||
  op == "ldr" ||
  op == "ldrb" ||
  op == "ldrh" ||
  op == "ldrsb" ||
  op == "ldrsh" ||
  op == "ldrsw" ||
  op == "ldur" ||
  op == "ldurb" ||
  op == "ldurh" ||
  op == "ldursb" ||
  op == "ldursh" ||
  op == "ldursw" ||
  op == "ldar" ||
  op == "ldarb" ||
  op == "ldarh" ||
  op == "ldtr" ||
  op == "ldtrb" ||
  op == "ldtrh" ||
  op == "ldtrsb" ||
  op == "ldtrsh" ||
  op == "ldtrsw" ||
  op == "add" ||
  op == "adds" ||
  op == "adc" ||
  op == "adcs" ||
  op == "sub" ||
  op == "subs" ||
  op == "sbc" ||
  op == "sbcs" ||
  op == "neg" ||
  op == "negs" ||
  op == "ngc" ||
  op == "ngcs" ||
  op == "and" ||
  op == "ands" ||
  op == "orr" ||
  op == "orn" ||
  op == "eor" ||
  op == "eon" ||
  op == "bic" ||
  op == "bics" ||
  op == "mul" ||
  op == "madd" ||
  op == "msub" ||
  op == "mneg" ||
  op == "umulh" ||
  op == "smulh" ||
  op == "umaddl" ||
  op == "smaddl" ||
  op == "umsubl" ||
  op == "smsubl" ||
  op == "umull" ||
  op == "smull" ||
  op == "umnegl" ||
  op == "smnegl" ||
  op == "lsl" ||
  op == "lsr" ||
  op == "asr" ||
  op == "ror" ||
  op == "lslv" ||
  op == "lsrv" ||
  op == "asrv" ||
  op == "rorv" ||
  op == "ubfm" ||
  op == "sbfm" ||
  op == "bfm" ||
  op == "ubfx" ||
  op == "sbfx" ||
  op == "bfi" ||
  op == "bfxil" ||
  op == "ubfiz" ||
  op == "sbfiz" ||
  op == "extr" ||
  op == "sxtw" ||
  op == "sxth" ||
  op == "sxtb" ||
  op == "uxtw" ||
  op == "uxth" ||
  op == "uxtb" ||
  op == "rbit" ||
  op == "rev" ||
  op == "rev16" ||
  op == "rev32" ||
  op == "clz" ||
  op == "cls" ||
  op == "csel" ||
  op == "csinc" ||
  op == "csinv" ||
  op == "csneg" ||
  op == "cset" ||
  op == "csetm" ||
  op == "cinc" ||
  op == "cinv" ||
  op == "cneg"
}

///|
/// Return all canonical GP registers conservatively written by `(op, operands)`,
/// or `None` if the instruction is unknown or may clobber arbitrary registers
/// (strictly fail-closed explicit allowlist; `R1-18`, `A2-04` H1).
fn instruction_written_regs(op : String, operands : String) -> Array[String]? {
  if op == "nop" ||
    op == "nopl" ||
    op == "nopw" ||
    op == "hint" ||
    op == "bti" ||
    op == "dmb" ||
    op == "dsb" ||
    op == "isb" ||
    op == "yield" ||
    op == "ret" ||
    op == "retq" ||
    op == "endbr64" ||
    op == "endbr32" ||
    op == "b" ||
    op == "jmp" ||
    op == "jmpq" ||
    op == "jmpl" ||
    is_conditional_branch_opcode(op) ||
    op == "cmp" ||
    op == "cmn" ||
    op == "cmpb" ||
    op == "cmpw" ||
    op == "cmpl" ||
    op == "cmpq" ||
    op == "tst" ||
    op == "test" ||
    op == "testb" ||
    op == "testw" ||
    op == "testl" ||
    op == "testq" ||
    op == "bt" ||
    op == "btl" ||
    op == "btq" ||
    op == "ccmp" ||
    op == "ccmn" ||
    op == "fcmp" ||
    op == "fcmpe" ||
    op == "push" ||
    op == "pushq" ||
    op == "pushl" ||
    op == "prfm" ||
    op == "prefetcht0" ||
    op == "prefetcht1" ||
    op == "prefetcht2" ||
    op == "prefetchnta" ||
    op == "lfence" ||
    op == "sfence" ||
    op == "mfence" ||
    op == "pause" ||
    op == "cld" ||
    op == "std" ||
    op == "clc" ||
    op == "stc" ||
    op == "cmc" ||
    op == "vzeroupper" {
    return Some([])
  }
  // Explicit fail-closed for syscall / trap instructions that clobber multiple regs
  if op == "syscall" || op == "sysenter" || op == "svc" || op == "int" {
    return None
  }
  let clean = strip_disasm_annotations(operands)
  let ops = split_operands_top_level(clean)
  if op == "str" ||
    op == "strb" ||
    op == "strh" ||
    op == "stur" ||
    op == "sturb" ||
    op == "sturh" ||
    op == "stp" ||
    op == "stnp" ||
    op == "stlr" ||
    op == "stlrb" ||
    op == "stlrh" ||
    op == "sttr" ||
    op == "sttrb" ||
    op == "sttrh" {
    let written : Array[String] = []
    if clean.contains("]!") || clean.contains("],") {
      match extract_bracket_base_reg(clean) {
        Some(b) => push_unique_str(written, b)
        None => return None
      }
    }
    return Some(written)
  }
  if op == "ldp" ||
    op == "ldpsw" ||
    op == "ldnp" ||
    op == "ldxp" ||
    op == "ldaxp" {
    if ops.length() < 2 {
      return None
    }
    let written : Array[String] = []
    match canonical_reg_name(ops[0]) {
      Some(r) => push_unique_str(written, r)
      None => ()
    }
    match canonical_reg_name(ops[1]) {
      Some(r) => push_unique_str(written, r)
      None => ()
    }
    if clean.contains("]!") || clean.contains("],") {
      match extract_bracket_base_reg(clean) {
        Some(b) => push_unique_str(written, b)
        None => return None
      }
    }
    return Some(written)
  }
  // Explicit x86_64 multi-destination and implicit-register instructions
  if op == "mulx" || op == "mulxl" || op == "mulxq" {
    if ops.length() != 3 {
      return None
    }
    let written : Array[String] = []
    match canonical_reg_name(ops[1]) {
      Some(r) => push_unique_str(written, r)
      None => return None
    }
    match canonical_reg_name(ops[2]) {
      Some(r) => push_unique_str(written, r)
      None => return None
    }
    return Some(written)
  }
  if op == "xchg" ||
    op == "xchgb" ||
    op == "xchgw" ||
    op == "xchgl" ||
    op == "xchgq" ||
    op == "xadd" ||
    op == "xaddb" ||
    op == "xaddw" ||
    op == "xaddl" ||
    op == "xaddq" {
    if ops.length() != 2 {
      return None
    }
    let written : Array[String] = []
    for o in ops {
      if !o.contains("(") {
        match canonical_reg_name(o) {
          Some(r) => push_unique_str(written, r)
          None => ()
        }
      }
    }
    return Some(written)
  }
  if op == "cmpxchg" ||
    op == "cmpxchgb" ||
    op == "cmpxchgw" ||
    op == "cmpxchgl" ||
    op == "cmpxchgq" {
    if ops.length() != 2 {
      return None
    }
    let written : Array[String] = ["x86:ax"]
    let dst = ops[1]
    if !dst.contains("(") {
      match canonical_reg_name(dst) {
        Some(r) => push_unique_str(written, r)
        None => ()
      }
    }
    return Some(written)
  }
  if op == "cmpxchg8b" || op == "cmpxchg16b" {
    return Some(["x86:ax", "x86:dx"])
  }
  if op == "movs" ||
    op == "movsb" ||
    op == "movsw" ||
    op == "movsl" ||
    op == "movsq" ||
    op == "cmps" ||
    op == "cmpsb" ||
    op == "cmpsw" ||
    op == "cmpsl" ||
    op == "cmpsq" {
    return Some(["x86:cx", "x86:si", "x86:di"])
  }
  if op == "stos" ||
    op == "stosb" ||
    op == "stosw" ||
    op == "stosl" ||
    op == "stosq" {
    return Some(["x86:cx", "x86:di"])
  }
  if op == "lods" ||
    op == "lodsb" ||
    op == "lodsw" ||
    op == "lodsl" ||
    op == "lodsq" {
    return Some(["x86:ax", "x86:cx", "x86:si"])
  }
  if op == "scas" ||
    op == "scasb" ||
    op == "scasw" ||
    op == "scasl" ||
    op == "scasq" {
    return Some(["x86:ax", "x86:cx", "x86:di"])
  }
  if op == "cdq" ||
    op == "cqo" ||
    op == "cqto" ||
    op == "cltd" ||
    op == "cwd" ||
    op == "cbw" ||
    op == "cwde" ||
    op == "cdqe" ||
    op == "cltq" ||
    op == "cwtl" {
    return Some(["x86:ax", "x86:dx"])
  }
  if op == "cpuid" || op == "rdtsc" || op == "rdtscp" {
    return Some(["x86:ax", "x86:bx", "x86:cx", "x86:dx"])
  }
  let is_x86 = clean.contains("%") ||
    clean.contains("$") ||
    is_x86_only_opcode(op) ||
    op == "movl" ||
    op == "movq" ||
    op == "movb" ||
    op == "movw" ||
    op == "addl" ||
    op == "addq" ||
    op == "subl" ||
    op == "subq" ||
    op == "andl" ||
    op == "andq" ||
    op == "orl" ||
    op == "orq"
  if is_x86 {
    if ops.length() == 1 {
      if op == "mul" ||
        op == "mulb" ||
        op == "mulw" ||
        op == "mull" ||
        op == "mulq" ||
        op == "imul" ||
        op == "imulb" ||
        op == "imulw" ||
        op == "imull" ||
        op == "imulq" {
        return Some(["x86:ax", "x86:dx"])
      }
      if is_x86_unary_single_dest_opcode(op) {
        let written : Array[String] = []
        if !ops[0].contains("(") {
          match canonical_reg_name(ops[0]) {
            Some(r) => push_unique_str(written, r)
            None => ()
          }
        }
        return Some(written)
      }
      return None
    }
    if (ops.length() == 2 || ops.length() == 3) && is_x86_single_dest_opcode(op) {
      let written : Array[String] = []
      let dst = ops[ops.length() - 1]
      if !dst.contains("(") {
        match canonical_reg_name(dst) {
          Some(r) => push_unique_str(written, r)
          None => ()
        }
      }
      return Some(written)
    }
    return None
  }
  // ARM64 explicit single-destination allowlist: destination is ops[0] (+ base reg if writeback)
  if ops.length() >= 1 && is_arm_single_dest_opcode(op) {
    let written : Array[String] = []
    match canonical_reg_name(ops[0]) {
      Some(r) => push_unique_str(written, r)
      None => ()
    }
    if clean.contains("]!") || clean.contains("],") {
      match extract_bracket_base_reg(clean) {
        Some(b) => push_unique_str(written, b)
        None => return None
      }
    }
    return Some(written)
  }
  // Any unknown or unhandled mnemonic fails closed (taints all tracked registers).
  None
}

///|
/// Per-flag provenance for `PublicCountedLoop` def-use tracking (`R1-18`, `A2-04`).
/// Separates `ZF`/`SF`/`OF` provenance from `CF` (carry) provenance so x86 `inc`/`dec`
/// (which preserve `CF` without defining it from the public induction counter) NEVER
/// certify `CF` for carry-reading branches (`jb`, `jc`, `jnae`, `jae`, `jnb`, `jnc`,
/// `jbe`, `jna`, `ja`, `jnbe`).
#derive(Eq)
priv struct Sg30FlagProv {
  zf_sf_of : String?
  cf : String?
}

///|
fn sg30_flags_tainted() -> Sg30FlagProv {
  { zf_sf_of: None, cf: None }
}

///|
fn sg30_flags_all_from(reg : String) -> Sg30FlagProv {
  { zf_sf_of: Some(reg), cf: Some(reg) }
}

///|
fn sg30_flags_zf_sf_of_only(reg : String) -> Sg30FlagProv {
  { zf_sf_of: Some(reg), cf: None }
}

///|
fn sg30_flags_join(a : Sg30FlagProv, b : Sg30FlagProv) -> Sg30FlagProv {
  {
    zf_sf_of: if a.zf_sf_of == b.zf_sf_of { a.zf_sf_of } else { None },
    cf: if a.cf == b.cf { a.cf } else { None },
  }
}

///|
/// Execute one abstract-interpretation transfer step over `(pub_regs, flags_prov)`
/// for public counted-loop induction register def-use provenance (`R1-18`, `A2-04`).
/// A register enters `pub_regs` ONLY via immediate constant initialization (`mov r, #imm`,
/// `movz r, #imm`, `mov r, wzr|xzr`, x86 `mov $imm, %r`, or `xor %r,%r`), stays in
/// `pub_regs` across constant-step immediate arithmetic (`subs/adds/sub/add r, r, #imm`
/// or x86 `sub/add $imm, %r` / `dec/inc %r`), and is IMMEDIATELY tainted on any memory
/// load, secret/non-immediate register write, or caller-saved call clobber.
/// Tracks `ZF/SF/OF` separately from `CF`: x86 `inc`/`dec` define `ZF/SF/OF` from
/// the induction counter while leaving `CF` untrusted (`cf = None`).
fn step_sg30_defuse_state(
  op : String,
  operands : String,
  pub_regs : Array[String],
  flags_prov : Sg30FlagProv,
) -> (Array[String], Sg30FlagProv) {
  let clean = strip_disasm_annotations(operands)
  let ops = split_operands_top_level(clean)

  // 1. Direct calls clobber all caller-saved registers and flags; callee-saved survive ABI.
  if op == "bl" || op == "call" || op == "callq" || op == "calll" {
    let kept : Array[String] = []
    for r in pub_regs {
      if is_callee_saved_reg(r) {
        kept.push(r)
      }
    }
    return (kept, sg30_flags_tainted())
  }

  // 2. Immediate constant initialization (`mov reg, #imm` / `movz reg, #imm` / `mov $imm, %reg` / `xor %r,%r`)
  if (op == "mov" || op == "movz") && ops.length() == 2 {
    let op1_low = ascii_lower(ops[1])
    if is_arm_immediate(ops[1]) || op1_low == "wzr" || op1_low == "xzr" {
      match canonical_reg_name(ops[0]) {
        Some(dst) if is_writable_counter_reg(dst) =>
          return (pub_regs_add(pub_regs, dst), flags_prov)
        _ => ()
      }
    }
  }
  if (op == "mov" || op == "movl" || op == "movq") &&
    ops.length() == 2 &&
    is_x86_immediate(ops[0]) {
    if is_x86_full_32_or_64_reg(ops[1]) {
      match canonical_reg_name(ops[1]) {
        Some(dst) if is_writable_counter_reg(dst) =>
          return (pub_regs_add(pub_regs, dst), flags_prov)
        _ => ()
      }
    } else {
      // H2 (`R1-18`, `A2-04`): 8-bit/16-bit writes (`mov $0x5, %al` / `%ax`) preserve
      // secret upper bits and MUST taint the canonical register!
      match canonical_reg_name(ops[1]) {
        Some(dst) => return (pub_regs_remove(pub_regs, dst), flags_prov)
        None => ()
      }
    }
  }
  if (op == "xor" || op == "xorl" || op == "xorq") && ops.length() == 2 {
    if is_x86_full_32_or_64_reg(ops[0]) && is_x86_full_32_or_64_reg(ops[1]) {
      match (canonical_reg_name(ops[0]), canonical_reg_name(ops[1])) {
        (Some(s), Some(d)) if s == d && is_writable_counter_reg(d) =>
          return (pub_regs_add(pub_regs, d), sg30_flags_tainted())
        _ => ()
      }
    }
  }

  // 3. Constant-step immediate arithmetic on an ALREADY-public induction register
  //    ARM64 flag-setting `subs`/`adds` (defines N, Z, C, V)
  if (op == "subs" || op == "adds") && ops.length() == 3 {
    match (canonical_reg_name(ops[0]), canonical_reg_name(ops[1])) {
      // ARM64 `subs wzr, reg, #imm` is equivalent to `cmp reg, #imm`
      (Some(d), Some(s)) if d == "arm:zr" && is_arm_immediate(ops[2]) =>
        if array_contains_str(pub_regs, s) {
          return (pub_regs.copy(), sg30_flags_all_from(s))
        } else {
          return (pub_regs.copy(), sg30_flags_tainted())
        }
      (Some(d), Some(s)) if d == s &&
        is_writable_counter_reg(d) &&
        is_arm_nonzero_immediate(ops[2]) &&
        array_contains_str(pub_regs, s) =>
        return (pub_regs.copy(), sg30_flags_all_from(d))
      (Some(d), _) => return (pub_regs_remove(pub_regs, d), sg30_flags_tainted())
      _ => return ([], sg30_flags_tainted())
    }
  }
  //    ARM64 non-flag-setting `sub`/`add reg, reg, #nonzero_imm`
  if (op == "sub" || op == "add") && ops.length() == 3 {
    match (canonical_reg_name(ops[0]), canonical_reg_name(ops[1])) {
      (Some(d), Some(s)) if d == s &&
        is_writable_counter_reg(d) &&
        is_arm_nonzero_immediate(ops[2]) &&
        array_contains_str(pub_regs, s) =>
        return (pub_regs.copy(), flags_prov)
      (Some(d), _) => return (pub_regs_remove(pub_regs, d), flags_prov)
      _ => return ([], sg30_flags_tainted())
    }
  }
  //    x86_64 AT&T flag-setting `sub`/`add $nonzero_imm, %reg` (defines OF, SF, ZF, AF, PF, CF)
  if (
      op == "sub" ||
      op == "subl" ||
      op == "subq" ||
      op == "add" ||
      op == "addl" ||
      op == "addq"
    ) &&
    ops.length() == 2 {
    if is_x86_nonzero_immediate(ops[0]) && is_x86_full_32_or_64_reg(ops[1]) {
      match canonical_reg_name(ops[1]) {
        Some(d) if is_writable_counter_reg(d) && array_contains_str(pub_regs, d) =>
          return (pub_regs.copy(), sg30_flags_all_from(d))
        Some(d) => return (pub_regs_remove(pub_regs, d), sg30_flags_tainted())
        None => return (pub_regs.copy(), sg30_flags_tainted())
      }
    } else {
      match canonical_reg_name(ops[1]) {
        Some(d) => return (pub_regs_remove(pub_regs, d), sg30_flags_tainted())
        None => return (pub_regs.copy(), sg30_flags_tainted())
      }
    }
  }
  //    x86_64 AT&T unary `dec`/`inc %reg` (`R1-18`): defines ZF/SF/OF ONLY; preserves CF
  //    without defining it from the public induction counter, so `cf` MUST become None!
  if (
      op == "dec" ||
      op == "decl" ||
      op == "decq" ||
      op == "inc" ||
      op == "incl" ||
      op == "incq"
    ) &&
    ops.length() == 1 {
    if is_x86_full_32_or_64_reg(ops[0]) {
      match canonical_reg_name(ops[0]) {
        Some(d) if is_writable_counter_reg(d) && array_contains_str(pub_regs, d) =>
          return (pub_regs.copy(), sg30_flags_zf_sf_of_only(d))
        Some(d) => return (pub_regs_remove(pub_regs, d), sg30_flags_tainted())
        None => return (pub_regs.copy(), sg30_flags_tainted())
      }
    } else {
      match canonical_reg_name(ops[0]) {
        Some(d) => return (pub_regs_remove(pub_regs, d), sg30_flags_tainted())
        None => return (pub_regs.copy(), sg30_flags_tainted())
      }
    }
  }

  // 4. Immediate bound comparisons (`cmp/cmn reg, #imm` on ARM64; `cmp $imm, %reg` on x86_64)
  if (op == "cmp" || op == "cmn" || op == "cmpl" || op == "cmpq") &&
    ops.length() == 2 {
    if is_arm_immediate(ops[1]) {
      match canonical_reg_name(ops[0]) {
        Some(r) if array_contains_str(pub_regs, r) =>
          return (pub_regs.copy(), sg30_flags_all_from(r))
        _ => return (pub_regs.copy(), sg30_flags_tainted())
      }
    }
    if is_x86_immediate(ops[0]) && is_x86_full_32_or_64_reg(ops[1]) {
      match canonical_reg_name(ops[1]) {
        Some(r) if array_contains_str(pub_regs, r) =>
          return (pub_regs.copy(), sg30_flags_all_from(r))
        _ => return (pub_regs.copy(), sg30_flags_tainted())
      }
    }
    return (pub_regs.copy(), sg30_flags_tainted())
  }

  // 5. All other instructions: conservatively taint every written register and
  //    clear flags unless the opcode is explicitly non-flag-modifying.
  let next_regs = match instruction_written_regs(op, operands) {
    Some(written) => {
      let mut cur = pub_regs.copy()
      for r in written {
        cur = pub_regs_remove(cur, r)
      }
      cur
    }
    None => []
  }
  let is_x86_insn = clean.contains("%") ||
    clean.contains("$") ||
    is_x86_only_opcode(op)
  let preserves_flags = if is_conditional_branch_opcode(op) ||
    op == "b" ||
    op == "jmp" ||
    op == "jmpq" ||
    op == "jmpl" ||
    op == "ret" ||
    op == "retq" {
    true
  } else if is_x86_insn {
    is_x86_non_flag_modifying_op(op)
  } else {
    is_arm_non_flag_modifying_op(op)
  }
  let next_flags = if preserves_flags { flags_prov } else { sg30_flags_tainted() }
  (next_regs, next_flags)
}

///|
/// CFG-aware def-use provenance verifier for `PublicCountedLoop` symbols such as
/// `sg30_invert_ct_core` (`R1-18`, `A2-04`).
/// Enforces:
/// 1. Every conditional branch is a backward counted-loop edge whose target resolves
///    strictly inside `[start_addr, insn_addr)` to a valid instruction in the symbol.
/// 2. Flag provenance is reset on EVERY CFG join (every branch target address), and
///    register provenance is joined (set-intersected) across ALL predecessor paths and
///    reset on any non-backedge CFG join.
/// 3. The controlling induction counter register MUST be initialized ONLY by an
///    immediate constant (`mov reg, #imm`) and updated ONLY by constant-step immediate
///    arithmetic (`subs/adds reg, reg, #imm` or x86 `sub/add $imm, %reg` / `inc/dec %reg`)
///    with ZERO writes from memory loads, secret registers, caller-saved call clobbers,
///    or non-immediate sources along every predecessor path and within the loop body.
/// 4. Exact expected backward-branch count per symbol (e.g., `== 2` for `sg30_invert_ct_core`).
fn verify_sg30_public_counted_loops(
  sym : String,
  canonical : String,
  start_addr : UInt64,
  insns : Array[(UInt64, String, String)],
) -> Array[(String, String)] {
  let findings : Array[(String, String)] = []
  let m = insns.length()
  if m == 0 {
    return findings
  }

  let find_idx_by_addr = fn(target : UInt64) -> Int? {
    for k = 0; k < m; k = k + 1 {
      let (a, _, _) = insns[k]
      if a == target {
        return Some(k)
      }
    }
    None
  }

  // Build intra-procedural CFG predecessor lists and CFG join markers.
  let preds : Array[Array[Int]] = Array::makei(m, fn(_) { [] })
  let is_branch_target = FixedArray::make(m, false)
  let non_backedge_join = FixedArray::make(m, false)
  let backedge_target_hits = FixedArray::make(m, 0)

  for i = 0; i < m; i = i + 1 {
    let (addr, op, operands) = insns[i]
    let is_ret = op == "ret" || op == "retq"
    let is_uncond = op == "b" || op == "jmp" || op == "jmpq" || op == "jmpl"
    let is_cond = is_conditional_branch_opcode(op)
    if is_cond {
      match parse_branch_target_addr(operands) {
        Some(t_addr) =>
          match find_idx_by_addr(t_addr) {
            Some(t_idx) => {
              preds[t_idx].push(i)
              is_branch_target[t_idx] = true
              if t_addr < addr && is_sg30_counted_loop_branch_opcode(op) {
                backedge_target_hits[t_idx] = backedge_target_hits[t_idx] + 1
                if backedge_target_hits[t_idx] > 1 {
                  non_backedge_join[t_idx] = true
                }
              } else {
                non_backedge_join[t_idx] = true
              }
            }
            None => ()
          }
        None => ()
      }
      if i + 1 < m {
        preds[i + 1].push(i)
      }
    } else if is_uncond {
      match parse_branch_target_addr(operands) {
        Some(t_addr) =>
          match find_idx_by_addr(t_addr) {
            Some(t_idx) => {
              preds[t_idx].push(i)
              is_branch_target[t_idx] = true
              non_backedge_join[t_idx] = true
            }
            None => ()
          }
        None => ()
      }
    } else if !is_ret {
      if i + 1 < m {
        preds[i + 1].push(i)
      }
    }
  }

  // Forward monotone Kleene dataflow fixed-point over `(pub_regs, Sg30FlagProv)`.
  let in_reached = FixedArray::make(m, false)
  let in_regs : Array[Array[String]] = Array::makei(m, fn(_) { [] })
  let in_flags : Array[Sg30FlagProv] = Array::makei(m, fn(_) {
    sg30_flags_tainted()
  })
  let out_reached = FixedArray::make(m, false)
  let out_regs : Array[Array[String]] = Array::makei(m, fn(_) { [] })
  let out_flags : Array[Sg30FlagProv] = Array::makei(m, fn(_) {
    sg30_flags_tainted()
  })

  let max_iters = m * 8 + 32
  let mut iter = 0
  let mut changed = true
  while changed && iter < max_iters {
    changed = false
    iter = iter + 1
    for i = 0; i < m; i = i + 1 {
      let mut next_in_reached = false
      let mut next_in_regs : Array[String] = []
      let mut next_in_flags : Sg30FlagProv = sg30_flags_tainted()

      if i == 0 {
        next_in_reached = true
        // Function entry: ALL registers start Tainted ([]), all flags start Tainted.
        next_in_regs = []
        next_in_flags = sg30_flags_tainted()
      } else {
        let mut first = true
        for p in preds[i] {
          if !out_reached[p] {
            continue
          }
          next_in_reached = true
          if first {
            next_in_regs = out_regs[p].copy()
            next_in_flags = out_flags[p]
            first = false
          } else {
            next_in_regs = pub_regs_intersect(next_in_regs, out_regs[p])
            next_in_flags = sg30_flags_join(next_in_flags, out_flags[p])
          }
        }
      }

      if !next_in_reached {
        continue
      }
      // Reset flag provenance on EVERY CFG join (branch target address), and reset
      // ALL register provenance on any non-backedge CFG join (`R1-18`, `A2-04`).
      if is_branch_target[i] {
        next_in_flags = sg30_flags_tainted()
      }
      if non_backedge_join[i] {
        next_in_regs = []
        next_in_flags = sg30_flags_tainted()
      }

      let (_, op, operands) = insns[i]
      let (next_out_regs, next_out_flags) = step_sg30_defuse_state(
        op, operands, next_in_regs, next_in_flags,
      )

      if !in_reached[i] ||
        !pub_regs_eq(in_regs[i], next_in_regs) ||
        in_flags[i] != next_in_flags ||
        !out_reached[i] ||
        !pub_regs_eq(out_regs[i], next_out_regs) ||
        out_flags[i] != next_out_flags {
        in_reached[i] = true
        in_regs[i] = next_in_regs
        in_flags[i] = next_in_flags
        out_reached[i] = true
        out_regs[i] = next_out_regs
        out_flags[i] = next_out_flags
        changed = true
      }
    }
  }

  if changed {
    findings.push(
      (
        "b.cond",
        sym + ": CFG def-use dataflow did not converge for PublicCountedLoop audit",
      ),
    )
    return findings
  }

  let mut cond_count = 0
  let mut verified_backedges = 0
  for i = 0; i < m; i = i + 1 {
    let (addr, op, operands) = insns[i]
    if !is_conditional_branch_opcode(op) {
      continue
    }
    cond_count = cond_count + 1
    // Zero/bit/hinted/loop branches are already flagged in the main loop; still
    // treat any non-counted-loop conditional branch as unverified here.
    if !is_sg30_counted_loop_branch_opcode(op) {
      findings.push(
        (
          op,
          sym +
          ": forbidden non-counted-loop conditional branch `" +
          op +
          "` at 0x" +
          format_hex_u64(addr) +
          " in " +
          canonical,
        ),
      )
      continue
    }
    let target_idx = match parse_branch_target_addr(operands) {
      Some(t_addr) =>
        if t_addr >= start_addr && t_addr < addr {
          find_idx_by_addr(t_addr)
        } else {
          None
        }
      None => None
    }
    let t_idx = match target_idx {
      Some(idx) => idx
      None => {
        findings.push(
          (
            op,
            sym +
            ": conditional branch `" +
            op +
            "` at 0x" +
            format_hex_u64(addr) +
            " does not target a strictly backward instruction inside " +
            canonical,
          ),
        )
        continue
      }
    }
    if !in_reached[i] {
      findings.push(
        (
          op,
          sym +
          ": unreachable conditional branch `" +
          op +
          "` at 0x" +
          format_hex_u64(addr) +
          " in " +
          canonical,
        ),
      )
      continue
    }
    let reads_cf = is_x86_carry_branch_opcode(op) || op == "b.lo" || op == "blo"
    let branch_flag_reg : String? = if is_x86_carry_and_zero_branch_opcode(op) {
      match (in_flags[i].cf, in_flags[i].zf_sf_of) {
        (Some(r1), Some(r2)) if r1 == r2 => Some(r1)
        _ => None
      }
    } else if reads_cf {
      in_flags[i].cf
    } else {
      in_flags[i].zf_sf_of
    }
    let counter_reg = match branch_flag_reg {
      Some(r) if array_contains_str(in_regs[i], r) => r
      _ => {
        let detail = if reads_cf {
          " (carry flag CF tainted, reset across CFG join, or preserved undefined by x86 inc/dec)"
        } else {
          " (controlling register/flags tainted or reset across CFG join)"
        }
        findings.push(
          (
            op,
            sym +
            ": unverified induction counter provenance for `" +
            op +
            "` at 0x" +
            format_hex_u64(addr) +
            " in " +
            canonical +
            detail,
          ),
        )
        continue
      }
    }
    // Verify the induction counter has >= 1 constant-step immediate update inside
    // `[t_idx .. i]` and ZERO non-step writes or caller-saved call clobbers inside `[t_idx .. i]`.
    let mut step_count = 0
    let mut impure_write = false
    for k = t_idx; k <= i; k = k + 1 {
      let (_, kop, kops) = insns[k]
      if kop == "bl" || kop == "call" || kop == "callq" || kop == "calll" {
        if !is_callee_saved_reg(counter_reg) {
          impure_write = true
          break
        }
        continue
      }
      match match_constant_step_update_reg(kop, kops) {
        Some(step_reg) if step_reg == counter_reg => {
          step_count = step_count + 1
          continue
        }
        _ => ()
      }
      match instruction_written_regs(kop, kops) {
        Some(wregs) =>
          if array_contains_str(wregs, counter_reg) {
            impure_write = true
            break
          }
        None => {
          impure_write = true
          break
        }
      }
    }
    if step_count <= 0 || impure_write {
      findings.push(
        (
          op,
          sym +
          ": induction counter `" +
          counter_reg +
          "` for `" +
          op +
          "` at 0x" +
          format_hex_u64(addr) +
          " lacks pure constant-step immediate update inside loop body of " +
          canonical,
        ),
      )
      continue
    }
    verified_backedges = verified_backedges + 1
  }

  match expected_public_counted_loop_count(canonical) {
    Some(expected_cnt) =>
      if cond_count != expected_cnt || verified_backedges != expected_cnt {
        findings.push(
          (
            "b.cond",
            sym +
            ": " +
            canonical +
            " expected exactly " +
            expected_cnt.to_string() +
            " verified public counted-loop back-edges, found " +
            verified_backedges.to_string() +
            " verified (" +
            cond_count.to_string() +
            " total conditional branches)",
          ),
        )
      }
    None => ()
  }
  findings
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
  let mut op = ""
  while true {
    let op_start = i
    while i < n && is_mnemonic_char(chars[i]) {
      i = i + 1
    }
    if i <= op_start {
      if op.length() == 0 {
        return None
      }
      break
    }
    let tok = ascii_lower(slice_chars_to_string(chars, op_start, i))
    while i < n && (chars[i] == ' ' || chars[i] == '\t') {
      i = i + 1
    }
    if is_x86_prefix_token(tok) && i < n && is_mnemonic_char(chars[i]) {
      // Strip leading x86 prefixes (`notrack`, `bnd`, `rep*`, `lock`, etc.)
      // before classifying the underlying opcode (`A2-08`).
      continue
    }
    op = tok
    break
  }
  if op.length() == 0 ||
    op == ".word" ||
    op == ".inst" ||
    op == ".short" ||
    op == ".byte" {
    return None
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
    "tbnz", "jcc", "loop", "br", "blr", "jmp*", "call*", "mul", "umulh",
    "smulh", "madd", "msub", "csel",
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
  let mut sg30_core_insns : Array[(UInt64, String, String)] = []
  let mut scanned_symbol_count = 0
  let mut scanned_instruction_count = 0
  let mut branchless_kernel_count = 0
  let mut mul_instruction_count = 0
  let mut branch_leak_count = 0

  let flush_active = fn() {
    if has_active_sym && active_track_range {
      // CFG-aware public induction register def-use provenance and exact allowed
      // backward-branch count verification for `sg30_invert_ct_core` (`R1-18`, `A2-04`).
      if in_sg30_invert_core && active_insn_count > 0 {
        let sg30_findings = verify_sg30_public_counted_loops(
          active_sym, active_canonical, active_start_addr, sg30_core_insns,
        )
        for item in sg30_findings {
          let (f_op, f_msg) = item
          branch_leak_count = branch_leak_count + 1
          active_sym_violations = active_sym_violations + 1
          push_unique_str(flagged_instructions, f_op)
          flagged_findings.push(f_msg)
        }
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
        sg30_core_insns = []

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
                if in_sg30_invert_core {
                  sg30_core_insns.push((insn_addr, op, operands))
                }
                if is_mul_opcode(op) {
                  mul_instruction_count = mul_instruction_count + 1
                }
                match detect_non_att_x86_syntax(op, operands) {
                  Some(syntax_err) => {
                    let err_msg = active_sym + ": " + syntax_err
                    resolution_errors.push(err_msg)
                    branch_leak_count = branch_leak_count + 1
                    active_sym_violations = active_sym_violations + 1
                    push_unique_str(flagged_instructions, op)
                    flagged_findings.push(err_msg)
                  }
                  None => ()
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
                    ": forbidden indirect branch/call `" +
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
