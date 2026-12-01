///|
/// Live Engine 2: Strictly Fail-Closed LLVM-IR Relational Constant-Time Analyzer
/// + `QF_BV` SMT-LIB2 Verifier (`Z3` & `cvc5`), capped at `L2` (`ir_only: true`).
///
/// Enforces a STRICT CLOSED supported scalar SSA subset (`SOL-08` / `CR-03`):
///   - Supported ONLY: scalar integer ALU (`add`/`sub`/`mul`/`and`/`or`/`xor`/
///     `shl`/`lshr`/`ashr`), `icmp` (scalar integer or non-tainted `ptr null` check),
///     scalar `select`, scalar `zext`/`sext`/`trunc`, scalar-indexed `getelementptr`,
///     read-only scalar `load` (when function has ZERO `store`s), public-constant/
///     untainted `store` (ONLY when function has ZERO `load`s), acyclic scalar `phi`,
///     `br`, `switch`, `ret`, and division (`udiv`/`sdiv`/`urem`/`srem`, always flagged).
///   - Fails CLOSED as `Unsupported` (NEVER `Proved`) on:
///       * Any unrecognized/garbage IR, empty body, or unterminated function;
///       * Empty or out-of-range `secret_param_indices`;
///       * Any `call`/`tail call`/`musttail call`/`invoke`/`callbr`;
///       * Any `indirectbr`, `inttoptr`, `ptrtoint`, `bitcast`, `alloca`, inline `asm`;
///       * Any vector (`<N x T>`) or aggregate (`{...}`) type operation;
///       * Any `store` of a secret value OR any function combining `store` and `load`
///         (blocks aliasing attacks such as `D-alias`);
///       * Any cyclic loop `phi`;
///   - NEVER emits bare `(= x_a x_b)` in SMT for unproved `load`/`call`/`phi` values.
///   - NEVER emits vacuous `(assert false)` for empty, unparsed, or unsupported IR.

///|
#derive(Eq, Debug)
pub(all) enum CtLeakKind {
  SecretDependentBranch
  SecretDependentMemoryAddress
  VariableTimeDivision
}

///|
#derive(Eq, Debug)
pub(all) struct CtViolation {
  kind : CtLeakKind
  block_label : String
  instruction : String
  detail : String
}

///|
#derive(Eq, Debug)
pub(all) struct LlvmCtAnalysis {
  fn_name : String
  found : Bool
  closed_brace : Bool
  parse_error : String
  param_names : Array[String]
  secret_value_regs : Array[String]
  secret_pointee_regs : Array[String]
  instruction_count : Int
  branch_count : Int
  gep_count : Int
  div_count : Int
  violations : Array[CtViolation]
  unsupported_reasons : Array[String]
  smt2_query : String
}

///|
pub fn CtLeakKind::canonical_name(self : CtLeakKind) -> String {
  match self {
    SecretDependentBranch => "secret_dependent_branch"
    SecretDependentMemoryAddress => "secret_dependent_memory_address"
    VariableTimeDivision => "variable_time_division"
  }
}

///|
pub fn LlvmCtAnalysis::is_supported(self : LlvmCtAnalysis) -> Bool {
  self.found &&
  self.closed_brace &&
  self.instruction_count > 0 &&
  self.parse_error.length() == 0 &&
  self.unsupported_reasons.length() == 0
}

///|
pub fn LlvmCtAnalysis::is_clean(self : LlvmCtAnalysis) -> Bool {
  self.is_supported() && self.violations.length() == 0
}

///|
priv struct IrParam {
  name : String
  is_ptr : Bool
  bit_width : Int
  is_unsupported_type : Bool
}

///|
priv enum IrInstrKind {
  BinOp(String, Int, String, String)
  DivOp(String, Int, String, String)
  IcmpOp(String, Int, String, String)
  PtrNullIcmpOp(String)
  SelectOp(Int, String, String, String)
  CastOp(String, Int, Int, String)
  GepOp(String, Array[(Int, String)])
  LoadOp(Int, String)
  StoreOp(String, String)
  PhiOp(Int, Array[String])
  CondBranchOp(String)
  UncondBranchOp
  SwitchOp(Int, String)
  RetOp
  UnsupportedOp(String)
}

///|
priv struct IrInstr {
  block_label : String
  raw_text : String
  dst : String
  kind : IrInstrKind
}

///|
fn is_ascii_space(cu : Int) -> Bool {
  cu == 32 || cu == 9 || cu == 10 || cu == 13
}

///|
fn is_llvm_ident_char(cu : Int) -> Bool {
  (cu >= 48 && cu <= 57) ||
  (cu >= 65 && cu <= 90) ||
  (cu >= 97 && cu <= 122) ||
  cu == 95 ||
  cu == 46 ||
  cu == 36 ||
  cu == 45
}

///|
fn substr_range(s : String, start : Int, stop : Int) -> String {
  let lo = if start < 0 { 0 } else { start }
  let hi = if stop > s.length() { s.length() } else { stop }
  if hi <= lo {
    return ""
  }
  let sb = StringBuilder(capacity=hi - lo)
  for i = lo; i < hi; i = i + 1 {
    sb.write_char(Int::unsafe_to_char(s.code_unit_at(i).to_int()))
  }
  sb.to_string()
}

///|
fn find_substring_from(haystack : String, needle : String, start : Int) -> Int {
  let hlen = haystack.length()
  let nlen = needle.length()
  if nlen == 0 {
    return start
  }
  if start < 0 || start + nlen > hlen {
    return -1
  }
  let limit = hlen - nlen
  for i = start; i <= limit; i = i + 1 {
    let mut ok = true
    for j = 0; j < nlen; j = j + 1 {
      if haystack.code_unit_at(i + j) != needle.code_unit_at(j) {
        ok = false
        break
      }
    }
    if ok {
      return i
    }
  }
  -1
}

///|
fn starts_with_str(s : String, prefix : String) -> Bool {
  let plen = prefix.length()
  if s.length() < plen {
    return false
  }
  for i = 0; i < plen; i = i + 1 {
    if s.code_unit_at(i) != prefix.code_unit_at(i) {
      return false
    }
  }
  true
}

///|
fn strip_llvm_comment(line : String) -> String {
  let len = line.length()
  let mut in_quotes = false
  for i = 0; i < len; i = i + 1 {
    let cu = line.code_unit_at(i).to_int()
    if cu == 34 && (i == 0 || line.code_unit_at(i - 1).to_int() != 92) {
      in_quotes = !in_quotes
    } else if cu == 59 && !in_quotes {
      return substr_range(line, 0, i)
    }
  }
  line
}

///|
fn strip_llvm_metadata(line : String) -> String {
  let len = line.length()
  let mut in_quotes = false
  let mut paren_depth = 0
  let mut bracket_depth = 0
  for i = 0; i < len; i = i + 1 {
    let cu = line.code_unit_at(i).to_int()
    if cu == 34 && (i == 0 || line.code_unit_at(i - 1).to_int() != 92) {
      in_quotes = !in_quotes
    } else if !in_quotes {
      if cu == 40 {
        paren_depth = paren_depth + 1
      } else if cu == 41 && paren_depth > 0 {
        paren_depth = paren_depth - 1
      } else if cu == 91 {
        bracket_depth = bracket_depth + 1
      } else if cu == 93 && bracket_depth > 0 {
        bracket_depth = bracket_depth - 1
      } else if cu == 44 && paren_depth == 0 && bracket_depth == 0 {
        let mut j = i + 1
        while j < len && is_ascii_space(line.code_unit_at(j).to_int()) {
          j = j + 1
        }
        if j < len && line.code_unit_at(j).to_int() == 33 {
          return trim_ascii(substr_range(line, 0, i))
        }
      }
    }
  }
  trim_ascii(line)
}

///|
fn split_top_level_commas(s : String) -> Array[String] {
  let out : Array[String] = []
  let len = s.length()
  let mut paren = 0
  let mut bracket = 0
  let mut brace = 0
  let mut angle = 0
  let mut in_quotes = false
  let mut start = 0
  for i = 0; i < len; i = i + 1 {
    let cu = s.code_unit_at(i).to_int()
    if cu == 34 && (i == 0 || s.code_unit_at(i - 1).to_int() != 92) {
      in_quotes = !in_quotes
    } else if !in_quotes {
      if cu == 40 {
        paren = paren + 1
      } else if cu == 41 && paren > 0 {
        paren = paren - 1
      } else if cu == 91 {
        bracket = bracket + 1
      } else if cu == 93 && bracket > 0 {
        bracket = bracket - 1
      } else if cu == 123 {
        brace = brace + 1
      } else if cu == 125 && brace > 0 {
        brace = brace - 1
      } else if cu == 60 {
        angle = angle + 1
      } else if cu == 62 && angle > 0 {
        angle = angle - 1
      } else if cu == 44 && paren == 0 && bracket == 0 && brace == 0 && angle == 0 {
        out.push(trim_ascii(substr_range(s, start, i)))
        start = i + 1
      }
    }
  }
  let tail = trim_ascii(substr_range(s, start, len))
  if tail.length() > 0 {
    out.push(tail)
  }
  out
}

///|
fn split_top_level_spaces(s : String) -> Array[String] {
  let out : Array[String] = []
  let len = s.length()
  let mut paren = 0
  let mut bracket = 0
  let mut angle = 0
  let mut brace = 0
  let mut in_quotes = false
  let mut i = 0
  while i < len {
    while i < len && is_ascii_space(s.code_unit_at(i).to_int()) {
      i = i + 1
    }
    if i >= len {
      break
    }
    let start = i
    while i < len {
      let cu = s.code_unit_at(i).to_int()
      if cu == 34 && (i == 0 || s.code_unit_at(i - 1).to_int() != 92) {
        in_quotes = !in_quotes
      } else if !in_quotes {
        if cu == 40 {
          paren = paren + 1
        } else if cu == 41 && paren > 0 {
          paren = paren - 1
        } else if cu == 91 {
          bracket = bracket + 1
        } else if cu == 93 && bracket > 0 {
          bracket = bracket - 1
        } else if cu == 60 {
          angle = angle + 1
        } else if cu == 62 && angle > 0 {
          angle = angle - 1
        } else if cu == 123 {
          brace = brace + 1
        } else if cu == 125 && brace > 0 {
          brace = brace - 1
        } else if is_ascii_space(cu) &&
          paren == 0 &&
          bracket == 0 &&
          angle == 0 &&
          brace == 0 {
          break
        }
      }
      i = i + 1
    }
    out.push(substr_range(s, start, i))
  }
  out
}

///|
fn parse_int_type_width(tok : String) -> Int {
  let clean = trim_ascii(tok)
  if clean.length() < 2 || clean.code_unit_at(0).to_int() != 105 {
    return 0
  }
  let mut val = 0
  for i = 1; i < clean.length(); i = i + 1 {
    let cu = clean.code_unit_at(i).to_int()
    if cu < 48 || cu > 57 {
      return 0
    }
    val = val * 10 + (cu - 48)
  }
  val
}

///|
fn is_ptr_type_token(tok : String) -> Bool {
  let clean = trim_ascii(tok)
  if clean == "ptr" {
    return true
  }
  if clean.length() > 0 && clean.code_unit_at(clean.length() - 1).to_int() == 42 {
    return true
  }
  false
}

///|
fn has_vector_or_aggregate_syntax(s : String) -> Bool {
  let len = s.length()
  let mut in_quotes = false
  for i = 0; i < len; i = i + 1 {
    let cu = s.code_unit_at(i).to_int()
    if cu == 34 && (i == 0 || s.code_unit_at(i - 1).to_int() != 92) {
      in_quotes = !in_quotes
    } else if !in_quotes {
      if cu == 60 || cu == 123 {
        return true
      }
    }
  }
  false
}

///|
fn is_ssa_reg(tok : String) -> Bool {
  if tok.length() < 2 || tok.code_unit_at(0).to_int() != 37 {
    return false
  }
  for i = 1; i < tok.length(); i = i + 1 {
    if !is_llvm_ident_char(tok.code_unit_at(i).to_int()) {
      return false
    }
  }
  true
}

///|
fn parse_typed_operand(chunk : String) -> (Int, Bool, String) {
  let tokens = split_top_level_spaces(trim_ascii(chunk))
  if tokens.length() == 0 {
    return (0, false, "")
  }
  let mut width = 0
  let mut is_ptr = false
  for i = 0; i < tokens.length(); i = i + 1 {
    let t = tokens[i]
    if is_ptr_type_token(t) {
      is_ptr = true
    } else {
      let w = parse_int_type_width(t)
      if w > 0 && width == 0 {
        width = w
      }
    }
  }
  let last = tokens[tokens.length() - 1]
  (width, is_ptr, last)
}

///|
fn parse_ir_params(param_str : String) -> Array[IrParam] {
  let params : Array[IrParam] = []
  let trimmed = trim_ascii(param_str)
  if trimmed.length() == 0 {
    return params
  }
  let chunks = split_top_level_commas(trimmed)
  for i = 0; i < chunks.length(); i = i + 1 {
    let chunk = chunks[i]
    if chunk == "..." {
      params.push({
        name: "%varargs",
        is_ptr: false,
        bit_width: 0,
        is_unsupported_type: true,
      })
      continue
    }
    let tokens = split_top_level_spaces(chunk)
    let mut is_ptr = false
    let mut width = 0
    let mut name = ""
    let mut unsupported_ty = has_vector_or_aggregate_syntax(chunk)
    for j = 0; j < tokens.length(); j = j + 1 {
      let t = tokens[j]
      if j == 0 {
        if is_ptr_type_token(t) {
          is_ptr = true
        } else {
          width = parse_int_type_width(t)
          if width == 0 {
            unsupported_ty = true
          }
        }
      }
      if is_ssa_reg(t) {
        name = t
      }
    }
    if name.length() == 0 {
      name = "%\{i}"
    }
    params.push({ name, is_ptr, bit_width: width, is_unsupported_type: unsupported_ty })
  }
  params
}

///|
fn parse_llvm_function(
  ir_text : String,
  fn_name : String,
) -> (Bool, Bool, String, Array[IrParam], Array[IrInstr]) {
  let lines = split_lines(ir_text)
  let needle = "@" + fn_name + "("
  let mut header_idx = -1
  for i = 0; i < lines.length(); i = i + 1 {
    let cleaned = trim_ascii(strip_llvm_comment(lines[i]))
    if starts_with_str(cleaned, "define ") && find_substring_from(cleaned, needle, 0) >= 0 {
      header_idx = i
      break
    }
  }
  if header_idx < 0 {
    return (false, false, "function @\{fn_name} not found in LLVM IR", [], [])
  }
  let header_line = trim_ascii(strip_llvm_comment(lines[header_idx]))
  let at_pos = find_substring_from(header_line, needle, 0)
  let open_paren = at_pos + needle.length() - 1
  let mut depth = 0
  let mut close_paren = -1
  for i = open_paren; i < header_line.length(); i = i + 1 {
    let cu = header_line.code_unit_at(i).to_int()
    if cu == 40 {
      depth = depth + 1
    } else if cu == 41 {
      depth = depth - 1
      if depth == 0 {
        close_paren = i
        break
      }
    }
  }
  if close_paren < 0 {
    return (false, false, "malformed parameter list in @\{fn_name}", [], [])
  }
  let param_str = substr_range(header_line, open_paren + 1, close_paren)
  let params = parse_ir_params(param_str)
  let instrs : Array[IrInstr] = []
  let mut current_block = "entry"
  let mut in_body = find_substring_from(header_line, "{", close_paren) >= 0
  let mut closed_brace = false
  for i = header_idx + 1; i < lines.length(); i = i + 1 {
    let raw_no_comment = strip_llvm_comment(lines[i])
    let trimmed = trim_ascii(raw_no_comment)
    if trimmed.length() == 0 {
      continue
    }
    if !in_body {
      if trimmed == "{" {
        in_body = true
      }
      continue
    }
    if trimmed == "}" {
      closed_brace = true
      break
    }
    if trimmed.code_unit_at(trimmed.length() - 1).to_int() == 58 {
      current_block = substr_range(trimmed, 0, trimmed.length() - 1)
      continue
    }
    let clean_instr = strip_llvm_metadata(trimmed)
    if clean_instr.length() == 0 {
      continue
    }
    instrs.push(parse_ir_instruction(current_block, clean_instr))
  }
  (true, closed_brace, "", params, instrs)
}

///|
fn parse_ir_instruction(block_label : String, line : String) -> IrInstr {
  let mut dst = ""
  let mut rhs = line
  let eq_pos = find_substring_from(line, " = ", 0)
  if eq_pos > 0 && line.code_unit_at(0).to_int() == 37 {
    let lhs = trim_ascii(substr_range(line, 0, eq_pos))
    if is_ssa_reg(lhs) && find_substring_from(lhs, " ", 0) < 0 {
      dst = lhs
      rhs = trim_ascii(substr_range(line, eq_pos + 3, line.length()))
    }
  }
  if has_vector_or_aggregate_syntax(rhs) {
    return {
      block_label,
      raw_text: line,
      dst,
      kind: UnsupportedOp("vector or aggregate operand/type outside closed scalar CT subset: \{line}"),
    }
  }
  let tokens = split_top_level_spaces(rhs)
  if tokens.length() == 0 {
    return {
      block_label,
      raw_text: line,
      dst,
      kind: UnsupportedOp("empty or malformed LLVM IR statement"),
    }
  }
  let op = tokens[0]
  if op == "br" {
    let rest = trim_ascii(substr_range(rhs, 2, rhs.length()))
    if starts_with_str(rest, "label ") {
      return { block_label, raw_text: line, dst, kind: UncondBranchOp }
    }
    let parts = split_top_level_commas(rest)
    if parts.length() == 3 {
      let (w, _, cond_tok) = parse_typed_operand(parts[0])
      if w == 1 && (is_ssa_reg(cond_tok) || cond_tok == "true" || cond_tok == "false") {
        return { block_label, raw_text: line, dst, kind: CondBranchOp(cond_tok) }
      }
    }
    return {
      block_label,
      raw_text: line,
      dst,
      kind: UnsupportedOp("malformed `br` instruction: \{line}"),
    }
  }
  if op == "switch" {
    let body = trim_ascii(substr_range(rhs, 6, rhs.length()))
    let parts = split_top_level_commas(body)
    if parts.length() >= 1 {
      let (w, _, val_tok) = parse_typed_operand(parts[0])
      if w > 0 {
        return { block_label, raw_text: line, dst, kind: SwitchOp(w, val_tok) }
      }
    }
    return {
      block_label,
      raw_text: line,
      dst,
      kind: UnsupportedOp("malformed `switch` instruction: \{line}"),
    }
  }
  if op == "ret" {
    let rest = trim_ascii(substr_range(rhs, 3, rhs.length()))
    if rest == "void" {
      return { block_label, raw_text: line, dst, kind: RetOp }
    }
    let (w, is_ptr, _) = parse_typed_operand(rest)
    if w > 0 || is_ptr {
      return { block_label, raw_text: line, dst, kind: RetOp }
    }
    return {
      block_label,
      raw_text: line,
      dst,
      kind: UnsupportedOp("unsupported `ret` type: \{line}"),
    }
  }
  if op == "udiv" || op == "sdiv" || op == "urem" || op == "srem" {
    let rest = trim_ascii(substr_range(rhs, op.length(), rhs.length()))
    let parts = split_top_level_commas(rest)
    if parts.length() == 2 {
      let (w, _, lhs_tok) = parse_typed_operand(parts[0])
      let rhs_tok = trim_ascii(parts[1])
      if w > 0 {
        return { block_label, raw_text: line, dst, kind: DivOp(op, w, lhs_tok, rhs_tok) }
      }
    }
    return { block_label, raw_text: line, dst, kind: DivOp(op, 64, "0", "1") }
  }
  if op == "add" || op == "sub" || op == "mul" || op == "and" || op == "or" ||
    op == "xor" || op == "shl" || op == "lshr" || op == "ashr" {
    let rest = trim_ascii(substr_range(rhs, op.length(), rhs.length()))
    let parts = split_top_level_commas(rest)
    if parts.length() == 2 {
      let (w, is_ptr, lhs_tok) = parse_typed_operand(parts[0])
      let rhs_tok = trim_ascii(parts[1])
      if w > 0 && !is_ptr && lhs_tok.length() > 0 && rhs_tok.length() > 0 {
        return { block_label, raw_text: line, dst, kind: BinOp(op, w, lhs_tok, rhs_tok) }
      }
    }
    return {
      block_label,
      raw_text: line,
      dst,
      kind: UnsupportedOp("unsupported integer ALU form: \{line}"),
    }
  }
  if op == "icmp" {
    if tokens.length() >= 4 {
      let pred = tokens[1]
      let rest = trim_ascii(substr_range(rhs, 4, rhs.length()))
      let parts = split_top_level_commas(rest)
      if parts.length() == 2 {
        let (w, is_ptr, lhs_tok) = parse_typed_operand(parts[0])
        let rhs_tok = trim_ascii(parts[1])
        if w > 0 && !is_ptr {
          return { block_label, raw_text: line, dst, kind: IcmpOp(pred, w, lhs_tok, rhs_tok) }
        }
        if is_ptr && (pred == "eq" || pred == "ne") &&
          (rhs_tok == "null" || lhs_tok == "null") {
          let ptr_tok = if rhs_tok == "null" { lhs_tok } else { rhs_tok }
          return { block_label, raw_text: line, dst, kind: PtrNullIcmpOp(ptr_tok) }
        }
      }
    }
    return {
      block_label,
      raw_text: line,
      dst,
      kind: UnsupportedOp("unsupported `icmp` form: \{line}"),
    }
  }
  if op == "select" {
    let rest = trim_ascii(substr_range(rhs, 6, rhs.length()))
    let parts = split_top_level_commas(rest)
    if parts.length() == 3 {
      let (cw, _, cond_tok) = parse_typed_operand(parts[0])
      let (w, is_ptr, tv_tok) = parse_typed_operand(parts[1])
      let (w2, is_ptr2, fv_tok) = parse_typed_operand(parts[2])
      if cw == 1 && !is_ptr && !is_ptr2 && w > 0 && w == w2 {
        return {
          block_label,
          raw_text: line,
          dst,
          kind: SelectOp(w, cond_tok, tv_tok, fv_tok),
        }
      }
    }
    return {
      block_label,
      raw_text: line,
      dst,
      kind: UnsupportedOp("unsupported `select` (pointer or non-scalar): \{line}"),
    }
  }
  if op == "zext" || op == "sext" || op == "trunc" {
    let to_pos = find_substring_from(rhs, " to ", 0)
    if to_pos > 0 {
      let left = trim_ascii(substr_range(rhs, op.length(), to_pos))
      let right = trim_ascii(substr_range(rhs, to_pos + 4, rhs.length()))
      let (src_w, is_ptr, src_tok) = parse_typed_operand(left)
      let dst_w = parse_int_type_width(right)
      if !is_ptr && src_w > 0 && dst_w > 0 {
        return {
          block_label,
          raw_text: line,
          dst,
          kind: CastOp(op, src_w, dst_w, src_tok),
        }
      }
    }
    return {
      block_label,
      raw_text: line,
      dst,
      kind: UnsupportedOp("unsupported integer cast: \{line}"),
    }
  }
  if op == "getelementptr" {
    let rest = trim_ascii(substr_range(rhs, 13, rhs.length()))
    let parts = split_top_level_commas(rest)
    if parts.length() >= 3 {
      let (_, base_is_ptr, base_tok) = parse_typed_operand(parts[1])
      if base_is_ptr && is_ssa_reg(base_tok) {
        let idxs : Array[(Int, String)] = []
        let mut all_scalar = true
        for i = 2; i < parts.length(); i = i + 1 {
          let (w, idx_ptr, idx_tok) = parse_typed_operand(parts[i])
          if w <= 0 || idx_ptr || idx_tok.length() == 0 {
            all_scalar = false
            break
          }
          idxs.push((w, idx_tok))
        }
        if all_scalar && idxs.length() > 0 {
          return { block_label, raw_text: line, dst, kind: GepOp(base_tok, idxs) }
        }
      }
    }
    return {
      block_label,
      raw_text: line,
      dst,
      kind: UnsupportedOp("unsupported `getelementptr` form: \{line}"),
    }
  }
  if op == "load" {
    let rest = trim_ascii(substr_range(rhs, 4, rhs.length()))
    let parts = split_top_level_commas(rest)
    if parts.length() >= 2 {
      let (w, is_ptr, _) = parse_typed_operand(parts[0])
      let (_, p_is_ptr, ptr_tok) = parse_typed_operand(parts[1])
      if !is_ptr && w > 0 && p_is_ptr && is_ssa_reg(ptr_tok) {
        return { block_label, raw_text: line, dst, kind: LoadOp(w, ptr_tok) }
      }
    }
    return {
      block_label,
      raw_text: line,
      dst,
      kind: UnsupportedOp("unsupported `load` (pointer/non-scalar): \{line}"),
    }
  }
  if op == "store" {
    let rest = trim_ascii(substr_range(rhs, 5, rhs.length()))
    let parts = split_top_level_commas(rest)
    if parts.length() >= 2 {
      let (w, val_is_ptr, val_tok) = parse_typed_operand(parts[0])
      let (_, p_is_ptr, ptr_tok) = parse_typed_operand(parts[1])
      if !val_is_ptr && w > 0 && p_is_ptr && is_ssa_reg(ptr_tok) {
        return { block_label, raw_text: line, dst, kind: StoreOp(val_tok, ptr_tok) }
      }
    }
    return {
      block_label,
      raw_text: line,
      dst,
      kind: UnsupportedOp("unsupported `store` form: \{line}"),
    }
  }
  if op == "phi" {
    let rest = trim_ascii(substr_range(rhs, 3, rhs.length()))
    let first_br = find_substring_from(rest, "[", 0)
    if first_br > 0 {
      let ty_str = trim_ascii(substr_range(rest, 0, first_br))
      let w = parse_int_type_width(ty_str)
      if w > 0 && !is_ptr_type_token(ty_str) {
        let incoming : Array[String] = []
        let mut pos = 0
        while pos < rest.length() {
          let lb = find_substring_from(rest, "[", pos)
          if lb < 0 {
            break
          }
          let rb = find_substring_from(rest, "]", lb + 1)
          if rb < 0 {
            return {
              block_label,
              raw_text: line,
              dst,
              kind: UnsupportedOp("malformed `phi` bracket: \{line}"),
            }
          }
          let inner = substr_range(rest, lb + 1, rb)
          let pair = split_top_level_commas(inner)
          if pair.length() != 2 {
            return {
              block_label,
              raw_text: line,
              dst,
              kind: UnsupportedOp("malformed `phi` incoming pair: \{line}"),
            }
          }
          incoming.push(trim_ascii(pair[0]))
          pos = rb + 1
        }
        if incoming.length() > 0 {
          return { block_label, raw_text: line, dst, kind: PhiOp(w, incoming) }
        }
      }
    }
    return {
      block_label,
      raw_text: line,
      dst,
      kind: UnsupportedOp("unsupported `phi` (pointer or malformed): \{line}"),
    }
  }
  // Explicitly reject opaque calls, indirect branches, pointer casts, allocas, and all unknown ops
  if op == "call" || op == "tail" || op == "musttail" || op == "notail" {
    return {
      block_label,
      raw_text: line,
      dst,
      kind: UnsupportedOp("unmodeled opaque call outside closed CT subset: \{line}"),
    }
  }
  if op == "indirectbr" || op == "invoke" || op == "callbr" {
    return {
      block_label,
      raw_text: line,
      dst,
      kind: UnsupportedOp("disallowed control-flow instruction `\{op}`: \{line}"),
    }
  }
  if op == "inttoptr" || op == "ptrtoint" || op == "bitcast" || op == "alloca" {
    return {
      block_label,
      raw_text: line,
      dst,
      kind: UnsupportedOp("disallowed pointer/stack instruction `\{op}` outside closed CT subset"),
    }
  }
  {
    block_label,
    raw_text: line,
    dst,
    kind: UnsupportedOp("unrecognized/unsupported LLVM IR instruction `\{op}`: \{line}"),
  }
}

///|
fn map_has_true(m : Map[String, Bool], key : String) -> Bool {
  match m.get(key) {
    Some(true) => true
    _ => false
  }
}

///|
fn mark_true(m : Map[String, Bool], key : String) -> Bool {
  if key.length() == 0 || map_has_true(m, key) {
    return false
  }
  m.set(key, true)
  true
}

///|
fn sanitize_smt_reg(reg : String) -> String {
  let sb = StringBuilder(capacity=reg.length() + 4)
  sb.write_string("r_")
  let start = if reg.length() > 0 && reg.code_unit_at(0).to_int() == 37 { 1 } else { 0 }
  for i = start; i < reg.length(); i = i + 1 {
    let cu = reg.code_unit_at(i).to_int()
    let ok = (cu >= 48 && cu <= 57) ||
      (cu >= 65 && cu <= 90) ||
      (cu >= 97 && cu <= 122) ||
      cu == 95
    if ok {
      sb.write_char(Int::unsafe_to_char(cu))
    } else {
      sb.write_char('_')
    }
  }
  sb.to_string()
}

///|
fn is_decimal_literal(tok : String) -> Bool {
  if tok.length() == 0 {
    return false
  }
  let mut i = 0
  if tok.code_unit_at(0).to_int() == 45 {
    if tok.length() == 1 {
      return false
    }
    i = 1
  }
  while i < tok.length() {
    let cu = tok.code_unit_at(i).to_int()
    if cu < 48 || cu > 57 {
      return false
    }
    i = i + 1
  }
  true
}

///|
fn smt_bv_operand(
  tok : String,
  width : Int,
  suffix : String,
  declared : Map[String, Int],
) -> String {
  let w = if width > 0 { width } else { 64 }
  let clean = trim_ascii(tok)
  if clean == "true" {
    return if w == 1 { "#b1" } else { "(_ bv1 \{w})" }
  }
  if clean == "false" || clean == "zeroinitializer" || clean == "null" {
    return if w == 1 { "#b0" } else { "(_ bv0 \{w})" }
  }
  if is_ssa_reg(clean) {
    match declared.get(clean) {
      Some(dw) => {
        let base = sanitize_smt_reg(clean) + suffix
        if dw == w {
          return base
        } else if dw < w {
          return "((_ zero_extend \{w - dw}) \{base})"
        } else {
          return "((_ extract \{w - 1} 0) \{base})"
        }
      }
      None => return if w == 1 { "#b0" } else { "(_ bv0 \{w})" }
    }
  }
  if is_decimal_literal(clean) {
    if clean.code_unit_at(0).to_int() == 45 {
      let abs_part = substr_range(clean, 1, clean.length())
      return "(bvneg (_ bv\{abs_part} \{w}))"
    }
    if w == 1 {
      return if clean == "0" { "#b0" } else { "#b1" }
    }
    return "(_ bv\{clean} \{w})"
  }
  if w == 1 { "#b0" } else { "(_ bv0 \{w})" }
}

///|
fn smt_binop_name(op : String) -> String {
  match op {
    "add" => "bvadd"
    "sub" => "bvsub"
    "mul" => "bvmul"
    "and" => "bvand"
    "or" => "bvor"
    "xor" => "bvxor"
    "shl" => "bvshl"
    "lshr" => "bvlshr"
    "ashr" => "bvashr"
    "udiv" => "bvudiv"
    "sdiv" => "bvsdiv"
    "urem" => "bvurem"
    "srem" => "bvsrem"
    _ => "bvadd"
  }
}

///|
fn smt_icmp_expr(pred : String, lhs : String, rhs : String) -> String {
  let cmp = match pred {
    "eq" => "(= \{lhs} \{rhs})"
    "ne" => "(distinct \{lhs} \{rhs})"
    "ult" => "(bvult \{lhs} \{rhs})"
    "ule" => "(bvule \{lhs} \{rhs})"
    "ugt" => "(bvugt \{lhs} \{rhs})"
    "uge" => "(bvuge \{lhs} \{rhs})"
    "slt" => "(bvslt \{lhs} \{rhs})"
    "sle" => "(bvsle \{lhs} \{rhs})"
    "sgt" => "(bvsgt \{lhs} \{rhs})"
    "sge" => "(bvsge \{lhs} \{rhs})"
    _ => "(= \{lhs} \{rhs})"
  }
  "(ite \{cmp} #b1 #b0)"
}

///|
fn detect_cyclic_ssa(instrs : Array[IrInstr]) -> Bool {
  let deps : Map[String, Array[String]] = Map([])
  for i = 0; i < instrs.length(); i = i + 1 {
    let ins = instrs[i]
    if ins.dst.length() == 0 {
      continue
    }
    let refs : Array[String] = []
    match ins.kind {
      BinOp(_, _, l, r) | DivOp(_, _, l, r) | IcmpOp(_, _, l, r) => {
        if is_ssa_reg(l) { refs.push(l) }
        if is_ssa_reg(r) { refs.push(r) }
      }
      SelectOp(_, c, tv, fv) => {
        if is_ssa_reg(c) { refs.push(c) }
        if is_ssa_reg(tv) { refs.push(tv) }
        if is_ssa_reg(fv) { refs.push(fv) }
      }
      CastOp(_, _, _, s) => if is_ssa_reg(s) { refs.push(s) }
      PhiOp(_, incoming) =>
        for j = 0; j < incoming.length(); j = j + 1 {
          if is_ssa_reg(incoming[j]) {
            refs.push(incoming[j])
          }
        }
      GepOp(base, idxs) => {
        if is_ssa_reg(base) { refs.push(base) }
        for j = 0; j < idxs.length(); j = j + 1 {
          let (_, tok) = idxs[j]
          if is_ssa_reg(tok) { refs.push(tok) }
        }
      }
      LoadOp(_, ptr_tok) => if is_ssa_reg(ptr_tok) { refs.push(ptr_tok) }
      _ => ()
    }
    deps.set(ins.dst, refs)
  }
  // Standard 3-color DFS (0=unvisited, 1=visiting, 2=done)
  let color : Map[String, Int] = Map([])
  fn dfs(node : String, deps : Map[String, Array[String]], color : Map[String, Int]) -> Bool {
    match color.get(node) {
      Some(1) => return true
      Some(2) => return false
      _ => ()
    }
    color.set(node, 1)
    match deps.get(node) {
      Some(children) =>
        for j = 0; j < children.length(); j = j + 1 {
          if dfs(children[j], deps, color) {
            return true
          }
        }
      None => ()
    }
    color.set(node, 2)
    false
  }
  for i = 0; i < instrs.length(); i = i + 1 {
    let dst = instrs[i].dst
    if dst.length() > 0 && dfs(dst, deps, color) {
      return true
    }
  }
  false
}

///|
fn emit_relational_qf_bv_smt2(
  fn_name : String,
  params : Array[IrParam],
  instrs : Array[IrInstr],
  secret_param_set : Map[Int, Bool],
  addr_tainted : Map[String, Bool],
) -> String {
  let sb = StringBuilder(capacity=2048)
  sb.write_string("; Relational 2-execution QF_BV Constant-Time check for @")
  sb.write_string(fn_name)
  sb.write_string(" (closed scalar SSA subset; ir_only=true; L2)\n")
  sb.write_string("(set-logic QF_BV)\n")

  let declared : Map[String, Int] = Map([])
  for i = 0; i < params.length(); i = i + 1 {
    let p = params[i]
    if !p.is_ptr && p.bit_width > 0 {
      let sym = sanitize_smt_reg(p.name)
      let w = p.bit_width
      sb.write_string("(declare-const \{sym}_a (_ BitVec \{w}))\n")
      sb.write_string("(declare-const \{sym}_b (_ BitVec \{w}))\n")
      declared.set(p.name, w)
      if !map_has_true_int(secret_param_set, i) {
        sb.write_string("(assert (= \{sym}_a \{sym}_b))\n")
      }
    }
  }

  for i = 0; i < instrs.length(); i = i + 1 {
    let ins = instrs[i]
    if ins.dst.length() == 0 {
      continue
    }
    let width = match ins.kind {
      BinOp(_, w, _, _) => w
      DivOp(_, w, _, _) => w
      IcmpOp(_, _, _, _) => 1
      PtrNullIcmpOp(_) => 1
      SelectOp(w, _, _, _) => w
      CastOp(_, _, dst_w, _) => dst_w
      LoadOp(w, _) => w
      PhiOp(w, _) => w
      _ => 0
    }
    if width > 0 {
      match declared.get(ins.dst) {
        Some(_) => ()
        None => {
          let sym = sanitize_smt_reg(ins.dst)
          sb.write_string("(declare-const \{sym}_a (_ BitVec \{width}))\n")
          sb.write_string("(declare-const \{sym}_b (_ BitVec \{width}))\n")
          declared.set(ins.dst, width)
        }
      }
    }
  }

  // Collect all branch condition equality guards for sound acyclic phi implication
  let branch_eq_guards : Array[String] = []
  for i = 0; i < instrs.length(); i = i + 1 {
    match instrs[i].kind {
      CondBranchOp(cond_tok) =>
        if is_ssa_reg(cond_tok) {
          let ca = smt_bv_operand(cond_tok, 1, "_a", declared)
          let cb = smt_bv_operand(cond_tok, 1, "_b", declared)
          branch_eq_guards.push("(= \{ca} \{cb})")
        }
      SwitchOp(w, val_tok) =>
        if is_ssa_reg(val_tok) {
          let va = smt_bv_operand(val_tok, w, "_a", declared)
          let vb = smt_bv_operand(val_tok, w, "_b", declared)
          branch_eq_guards.push("(= \{va} \{vb})")
        }
      _ => ()
    }
  }

  let leak_preds : Array[String] = []
  for i = 0; i < instrs.length(); i = i + 1 {
    let ins = instrs[i]
    match ins.kind {
      BinOp(op, w, lhs, rhs) =>
        if ins.dst.length() > 0 {
          let sym = sanitize_smt_reg(ins.dst)
          let bop = smt_binop_name(op)
          let la = smt_bv_operand(lhs, w, "_a", declared)
          let ra = smt_bv_operand(rhs, w, "_a", declared)
          let lb = smt_bv_operand(lhs, w, "_b", declared)
          let rb = smt_bv_operand(rhs, w, "_b", declared)
          sb.write_string("(assert (= \{sym}_a (\{bop} \{la} \{ra})))\n")
          sb.write_string("(assert (= \{sym}_b (\{bop} \{lb} \{rb})))\n")
        }
      DivOp(op, w, lhs, rhs) => {
        if ins.dst.length() > 0 {
          let sym = sanitize_smt_reg(ins.dst)
          let bop = smt_binop_name(op)
          let la = smt_bv_operand(lhs, w, "_a", declared)
          let ra = smt_bv_operand(rhs, w, "_a", declared)
          let lb = smt_bv_operand(lhs, w, "_b", declared)
          let rb = smt_bv_operand(rhs, w, "_b", declared)
          sb.write_string("(assert (= \{sym}_a (\{bop} \{la} \{ra})))\n")
          sb.write_string("(assert (= \{sym}_b (\{bop} \{lb} \{rb})))\n")
        }
        leak_preds.push("(= #b1 #b1)")
      }
      IcmpOp(pred, w, lhs, rhs) =>
        if ins.dst.length() > 0 {
          let sym = sanitize_smt_reg(ins.dst)
          let la = smt_bv_operand(lhs, w, "_a", declared)
          let ra = smt_bv_operand(rhs, w, "_a", declared)
          let lb = smt_bv_operand(lhs, w, "_b", declared)
          let rb = smt_bv_operand(rhs, w, "_b", declared)
          let ea = smt_icmp_expr(pred, la, ra)
          let eb = smt_icmp_expr(pred, lb, rb)
          sb.write_string("(assert (= \{sym}_a \{ea}))\n")
          sb.write_string("(assert (= \{sym}_b \{eb}))\n")
        }
      PtrNullIcmpOp(ptr_tok) =>
        // Public base pointer nullness is identical across runs iff ptr is NOT addr-tainted
        if ins.dst.length() > 0 && !map_has_true(addr_tainted, ptr_tok) {
          let sym = sanitize_smt_reg(ins.dst)
          sb.write_string("(assert (= \{sym}_a \{sym}_b))\n")
        }
      SelectOp(w, cond, tv, fv) =>
        if ins.dst.length() > 0 {
          let sym = sanitize_smt_reg(ins.dst)
          let ca = smt_bv_operand(cond, 1, "_a", declared)
          let ta = smt_bv_operand(tv, w, "_a", declared)
          let fa = smt_bv_operand(fv, w, "_a", declared)
          let cb = smt_bv_operand(cond, 1, "_b", declared)
          let tb = smt_bv_operand(tv, w, "_b", declared)
          let fb = smt_bv_operand(fv, w, "_b", declared)
          sb.write_string("(assert (= \{sym}_a (ite (= \{ca} #b1) \{ta} \{fa})))\n")
          sb.write_string("(assert (= \{sym}_b (ite (= \{cb} #b1) \{tb} \{fb})))\n")
        }
      CastOp(op, src_w, dst_w, src) =>
        if ins.dst.length() > 0 {
          let sym = sanitize_smt_reg(ins.dst)
          let sa = smt_bv_operand(src, src_w, "_a", declared)
          let sb_op = smt_bv_operand(src, src_w, "_b", declared)
          let ea = if dst_w == src_w {
            sa
          } else if op == "zext" && dst_w > src_w {
            "((_ zero_extend \{dst_w - src_w}) \{sa})"
          } else if op == "sext" && dst_w > src_w {
            "((_ sign_extend \{dst_w - src_w}) \{sa})"
          } else {
            "((_ extract \{dst_w - 1} 0) \{sa})"
          }
          let eb = if dst_w == src_w {
            sb_op
          } else if op == "zext" && dst_w > src_w {
            "((_ zero_extend \{dst_w - src_w}) \{sb_op})"
          } else if op == "sext" && dst_w > src_w {
            "((_ sign_extend \{dst_w - src_w}) \{sb_op})"
          } else {
            "((_ extract \{dst_w - 1} 0) \{sb_op})"
          }
          sb.write_string("(assert (= \{sym}_a \{ea}))\n")
          sb.write_string("(assert (= \{sym}_b \{eb}))\n")
        }
      LoadOp(_, ptr_tok) =>
        // NEVER assert dst_a = dst_b for any load (leave loaded values unconstrained!)
        if map_has_true(addr_tainted, ptr_tok) {
          leak_preds.push("(= #b1 #b1)")
        }
      StoreOp(_, ptr_tok) =>
        if map_has_true(addr_tainted, ptr_tok) {
          leak_preds.push("(= #b1 #b1)")
        }
      PhiOp(w, incoming) =>
        // Sound acyclic phi implication: NEVER assert bare `dst_a = dst_b`!
        // Only imply `dst_a = dst_b` when ALL branch decisions AND ALL incoming operands match.
        if ins.dst.length() > 0 {
          let sym = sanitize_smt_reg(ins.dst)
          let guards : Array[String] = []
          for g = 0; g < branch_eq_guards.length(); g = g + 1 {
            guards.push(branch_eq_guards[g])
          }
          for j = 0; j < incoming.length(); j = j + 1 {
            let tok = incoming[j]
            if is_ssa_reg(tok) {
              let ia = smt_bv_operand(tok, w, "_a", declared)
              let ib = smt_bv_operand(tok, w, "_b", declared)
              guards.push("(= \{ia} \{ib})")
            }
          }
          if guards.length() == 1 {
            sb.write_string("(assert (=> \{guards[0]} (= \{sym}_a \{sym}_b)))\n")
          } else if guards.length() > 1 {
            sb.write_string("(assert (=> (and")
            for j = 0; j < guards.length(); j = j + 1 {
              sb.write_string(" ")
              sb.write_string(guards[j])
            }
            sb.write_string(") (= \{sym}_a \{sym}_b)))\n")
          }
        }
      CondBranchOp(cond_tok) =>
        if is_ssa_reg(cond_tok) {
          let ca = smt_bv_operand(cond_tok, 1, "_a", declared)
          let cb = smt_bv_operand(cond_tok, 1, "_b", declared)
          leak_preds.push("(distinct \{ca} \{cb})")
        }
      SwitchOp(w, val_tok) =>
        if is_ssa_reg(val_tok) {
          let va = smt_bv_operand(val_tok, w, "_a", declared)
          let vb = smt_bv_operand(val_tok, w, "_b", declared)
          leak_preds.push("(distinct \{va} \{vb})")
        }
      GepOp(base_tok, idxs) => {
        if map_has_true(addr_tainted, base_tok) {
          leak_preds.push("(= #b1 #b1)")
        }
        for j = 0; j < idxs.length(); j = j + 1 {
          let (w, idx_tok) = idxs[j]
          if is_ssa_reg(idx_tok) {
            let ia = smt_bv_operand(idx_tok, w, "_a", declared)
            let ib = smt_bv_operand(idx_tok, w, "_b", declared)
            leak_preds.push("(distinct \{ia} \{ib})")
          }
        }
      }
      _ => ()
    }
  }

  if leak_preds.length() == 0 {
    // Only reachable when ALL instructions were certified in the closed straight-line subset
    sb.write_string("; Closed-subset straight-line kernel: zero branch/dynamic-address/division observation sites\n")
    sb.write_string("(assert (distinct (_ bv0 1) (_ bv0 1)))\n")
  } else if leak_preds.length() == 1 {
    sb.write_string("(assert \{leak_preds[0]})\n")
  } else {
    sb.write_string("(assert (or")
    for i = 0; i < leak_preds.length(); i = i + 1 {
      sb.write_string(" ")
      sb.write_string(leak_preds[i])
    }
    sb.write_string("))\n")
  }
  sb.write_string("(check-sat)\n")
  sb.to_string()
}

///|
/// Convert a `QF_BV` SMT-LIB2 check into a model-producing query for extracting
/// concrete secret counterexample assignments when `check-sat` returns `sat`.
pub fn emit_ct_qf_bv_smt2_with_model(smt2_query : String) -> String {
  "(set-option :produce-models true)\n" + smt2_query + "(get-model)\n"
}

///|
/// Strictly fail-closed LLVM-IR relational constant-time analyzer.
/// Any construct outside the closed scalar SSA subset, empty/out-of-range
/// `secret_param_indices`, empty/garbage/unterminated IR, opaque calls,
/// indirect branches, secret stores, store/load aliasing, or cyclic phis
/// populates `unsupported_reasons` (causing `Unsupported`, NEVER `Proved`).
pub fn analyze_llvm_ir_ct(
  ir_text : String,
  fn_name : String,
  secret_param_indices : Array[Int],
) -> LlvmCtAnalysis {
  let (found, closed_brace, parse_error, params, instrs) = parse_llvm_function(
    ir_text,
    fn_name,
  )
  if !found {
    return {
      fn_name,
      found: false,
      closed_brace: false,
      parse_error,
      param_names: [],
      secret_value_regs: [],
      secret_pointee_regs: [],
      instruction_count: 0,
      branch_count: 0,
      gep_count: 0,
      div_count: 0,
      violations: [],
      unsupported_reasons: [parse_error],
      smt2_query: "",
    }
  }
  let unsupported_reasons : Array[String] = []
  if !closed_brace {
    unsupported_reasons.push("unterminated LLVM IR function body for @\{fn_name}")
  }
  if instrs.length() == 0 {
    unsupported_reasons.push("empty LLVM IR function body (0 instructions) for @\{fn_name}")
  }
  if secret_param_indices.length() == 0 {
    unsupported_reasons.push(
      "empty secret_param_indices: must specify at least one secret parameter index",
    )
  }
  for i = 0; i < secret_param_indices.length(); i = i + 1 {
    let idx = secret_param_indices[i]
    if idx < 0 || idx >= params.length() {
      unsupported_reasons.push(
        "secret parameter index \{idx} out of range for @\{fn_name} (param_count=\{params.length()})",
      )
    }
  }

  let param_names : Array[String] = []
  let secret_param_set : Map[Int, Bool] = Map([])
  for i = 0; i < secret_param_indices.length(); i = i + 1 {
    let idx = secret_param_indices[i]
    if idx >= 0 && idx < params.length() {
      secret_param_set.set(idx, true)
    }
  }
  let value_tainted : Map[String, Bool] = Map([])
  let pointee_tainted : Map[String, Bool] = Map([])
  let addr_tainted : Map[String, Bool] = Map([])
  for i = 0; i < params.length(); i = i + 1 {
    let p = params[i]
    param_names.push(p.name)
    if p.is_unsupported_type {
      unsupported_reasons.push(
        "unsupported parameter type on \{p.name} in @\{fn_name}",
      )
    }
    if map_has_true_int(secret_param_set, i) {
      if p.is_ptr {
        pointee_tainted.set(p.name, true)
      } else {
        value_tainted.set(p.name, true)
      }
    }
  }

  // Fixed-point forward taint propagation
  let mut changed = true
  let mut iters = 0
  let max_iters = instrs.length() + 8
  while changed && iters < max_iters {
    changed = false
    iters = iters + 1
    for i = 0; i < instrs.length(); i = i + 1 {
      let ins = instrs[i]
      match ins.kind {
        BinOp(_, _, lhs, rhs) | DivOp(_, _, lhs, rhs) | IcmpOp(_, _, lhs, rhs) =>
          if map_has_true(value_tainted, lhs) || map_has_true(value_tainted, rhs) {
            if mark_true(value_tainted, ins.dst) {
              changed = true
            }
          }
        PtrNullIcmpOp(ptr_tok) =>
          if map_has_true(addr_tainted, ptr_tok) {
            if mark_true(value_tainted, ins.dst) {
              changed = true
            }
          }
        SelectOp(_, cond, tv, fv) =>
          if map_has_true(value_tainted, cond) ||
            map_has_true(value_tainted, tv) ||
            map_has_true(value_tainted, fv) {
            if mark_true(value_tainted, ins.dst) {
              changed = true
            }
          }
        CastOp(_, _, _, src) =>
          if map_has_true(value_tainted, src) {
            if mark_true(value_tainted, ins.dst) {
              changed = true
            }
          }
        GepOp(base_ptr, idxs) => {
          if map_has_true(pointee_tainted, base_ptr) {
            if mark_true(pointee_tainted, ins.dst) {
              changed = true
            }
          }
          let mut idx_secret = map_has_true(addr_tainted, base_ptr)
          for j = 0; j < idxs.length(); j = j + 1 {
            let (_, idx_tok) = idxs[j]
            if map_has_true(value_tainted, idx_tok) {
              idx_secret = true
            }
          }
          if idx_secret {
            if mark_true(addr_tainted, ins.dst) {
              changed = true
            }
          }
        }
        LoadOp(_, ptr_tok) =>
          if map_has_true(pointee_tainted, ptr_tok) || map_has_true(addr_tainted, ptr_tok) {
            if mark_true(value_tainted, ins.dst) {
              changed = true
            }
          }
        StoreOp(val_tok, ptr_tok) =>
          if map_has_true(value_tainted, val_tok) || map_has_true(addr_tainted, val_tok) {
            if mark_true(pointee_tainted, ptr_tok) {
              changed = true
            }
          }
        PhiOp(_, incoming) =>
          for j = 0; j < incoming.length(); j = j + 1 {
            if map_has_true(value_tainted, incoming[j]) {
              if mark_true(value_tainted, ins.dst) {
                changed = true
              }
            }
          }
        _ => ()
      }
    }
  }

  // Collect violations, unsupported constructs, and aliasing/cycle checks
  let violations : Array[CtViolation] = []
  let mut branch_count = 0
  let mut gep_count = 0
  let mut div_count = 0
  let mut load_count = 0
  let mut store_count = 0
  let gep_flagged : Map[String, Bool] = Map([])
  for i = 0; i < instrs.length(); i = i + 1 {
    let ins = instrs[i]
    match ins.kind {
      UnsupportedOp(reason) => unsupported_reasons.push(reason)
      CondBranchOp(cond_tok) => {
        branch_count = branch_count + 1
        if map_has_true(value_tainted, cond_tok) || map_has_true(addr_tainted, cond_tok) {
          violations.push({
            kind: SecretDependentBranch,
            block_label: ins.block_label,
            instruction: ins.raw_text,
            detail: "secret-tainted conditional branch on \{cond_tok}",
          })
        }
      }
      SwitchOp(_, val_tok) => {
        branch_count = branch_count + 1
        if map_has_true(value_tainted, val_tok) || map_has_true(addr_tainted, val_tok) {
          violations.push({
            kind: SecretDependentBranch,
            block_label: ins.block_label,
            instruction: ins.raw_text,
            detail: "secret-tainted switch selector \{val_tok}",
          })
        }
      }
      GepOp(base_ptr, idxs) => {
        gep_count = gep_count + 1
        let mut bad_idx = ""
        for j = 0; j < idxs.length(); j = j + 1 {
          let (_, idx_tok) = idxs[j]
          if map_has_true(value_tainted, idx_tok) {
            bad_idx = idx_tok
            break
          }
        }
        if bad_idx.length() > 0 || map_has_true(addr_tainted, base_ptr) {
          if ins.dst.length() > 0 {
            gep_flagged.set(ins.dst, true)
          }
          let detail = if bad_idx.length() > 0 {
            "secret-tainted getelementptr index \{bad_idx}"
          } else {
            "secret-tainted getelementptr base pointer \{base_ptr}"
          }
          violations.push({
            kind: SecretDependentMemoryAddress,
            block_label: ins.block_label,
            instruction: ins.raw_text,
            detail,
          })
        }
      }
      LoadOp(_, ptr_tok) => {
        load_count = load_count + 1
        if map_has_true(addr_tainted, ptr_tok) && !map_has_true(gep_flagged, ptr_tok) {
          violations.push({
            kind: SecretDependentMemoryAddress,
            block_label: ins.block_label,
            instruction: ins.raw_text,
            detail: "load through secret-dependent pointer \{ptr_tok}",
          })
        }
      }
      StoreOp(val_tok, ptr_tok) => {
        store_count = store_count + 1
        if map_has_true(addr_tainted, ptr_tok) && !map_has_true(gep_flagged, ptr_tok) {
          violations.push({
            kind: SecretDependentMemoryAddress,
            block_label: ins.block_label,
            instruction: ins.raw_text,
            detail: "store through secret-dependent pointer \{ptr_tok}",
          })
        }
        if map_has_true(value_tainted, val_tok) || map_has_true(addr_tainted, val_tok) {
          unsupported_reasons.push(
            "memory store of secret value `\{val_tok}` to `\{ptr_tok}` outside closed read-only/register CT subset",
          )
        }
      }
      DivOp(op, _, _, _) => {
        div_count = div_count + 1
        violations.push({
          kind: VariableTimeDivision,
          block_label: ins.block_label,
          instruction: ins.raw_text,
          detail: "variable-time hardware division instruction `\{op}`",
        })
      }
      BinOp(_, _, _, _) | IcmpOp(_, _, _, _) | PtrNullIcmpOp(_) | SelectOp(_, _, _, _) |
      CastOp(_, _, _, _) | PhiOp(_, _) | UncondBranchOp | RetOp => ()
    }
  }

  // Block D-alias: unmodeled store + load memory aliasing
  if store_count > 0 && load_count > 0 {
    unsupported_reasons.push(
      "unmodeled store/load memory aliasing (stores=\{store_count}, loads=\{load_count}) outside closed CT subset",
    )
  }

  // Block cyclic loop phi dependencies outside acyclic SSA subset
  if detect_cyclic_ssa(instrs) {
    unsupported_reasons.push(
      "cyclic SSA/phi dependency outside closed acyclic CT subset",
    )
  }

  let secret_value_regs : Array[String] = []
  let secret_pointee_regs : Array[String] = []
  for i = 0; i < params.length(); i = i + 1 {
    let p = params[i]
    if map_has_true(value_tainted, p.name) {
      secret_value_regs.push(p.name)
    }
    if map_has_true(pointee_tainted, p.name) {
      secret_pointee_regs.push(p.name)
    }
  }
  for i = 0; i < instrs.length(); i = i + 1 {
    let dst = instrs[i].dst
    if dst.length() > 0 {
      if map_has_true(value_tainted, dst) {
        secret_value_regs.push(dst)
      }
      if map_has_true(pointee_tainted, dst) {
        secret_pointee_regs.push(dst)
      }
    }
  }

  // Emit SMT-LIB2 ONLY when the function is inside the closed subset OR has concrete violations to witness
  let smt2_query = if unsupported_reasons.length() == 0 || violations.length() > 0 {
    if closed_brace && instrs.length() > 0 {
      emit_relational_qf_bv_smt2(
        fn_name,
        params,
        instrs,
        secret_param_set,
        addr_tainted,
      )
    } else {
      ""
    }
  } else {
    ""
  }
  {
    fn_name,
    found: true,
    closed_brace,
    parse_error: "",
    param_names,
    secret_value_regs,
    secret_pointee_regs,
    instruction_count: instrs.length(),
    branch_count,
    gep_count,
    div_count,
    violations,
    unsupported_reasons,
    smt2_query,
  }
}

///|
fn map_has_true_int(m : Map[Int, Bool], key : Int) -> Bool {
  match m.get(key) {
    Some(true) => true
    _ => false
  }
}

///|
/// Parse Z3 or cvc5 SMT-LIB2 output (`unsat` => `Proved`, `sat` => `Refuted`,
/// `unknown`/timeout => `BudgetExceeded`). Strictly fail-closed on errors.
pub fn parse_smt_solver_output(
  exit_code : Int,
  timed_out : Bool,
  stdout : String,
  stderr : String,
) -> (ImplProofStatus, String) {
  if timed_out {
    return (BudgetExceeded("SMT solver timed out"), "")
  }
  let lines = split_lines(stdout)
  let mut verdict = ""
  let model_lines : Array[String] = []
  for i = 0; i < lines.length(); i = i + 1 {
    let t = trim_ascii(lines[i])
    if t.length() == 0 {
      continue
    }
    if verdict.length() == 0 && (t == "unsat" || t == "sat" || t == "unknown") {
      verdict = t
    } else if verdict == "sat" && model_lines.length() < 12 {
      model_lines.push(t)
    }
  }
  if verdict == "unsat" && exit_code == 0 {
    return (Proved, "")
  }
  if verdict == "sat" {
    let summary = if model_lines.length() > 0 {
      let sb = StringBuilder(capacity=256)
      sb.write_string("sat counterexample: ")
      for i = 0; i < model_lines.length(); i = i + 1 {
        if i > 0 {
          sb.write_string(" ")
        }
        sb.write_string(model_lines[i])
      }
      sb.to_string()
    } else {
      "sat: relational constant-time violation exists"
    }
    return (Refuted(summary), summary)
  }
  if verdict == "unknown" || str_contains(stdout, "timeout") || str_contains(stderr, "timeout") {
    return (BudgetExceeded("SMT solver returned unknown/timeout"), "")
  }
  let combined = trim_ascii(if stderr.length() > 0 { stderr } else { stdout })
  let diag = if combined.length() > 0 {
    combined
  } else {
    "SMT solver exited with code \{exit_code}"
  }
  (Refuted("SMT solver error: \{diag}"), diag)
}

///|
/// Embedded mirror of `libs/formal_bridge/fixtures/silverfire_ct_kernels.c`
/// (portable helper for 4-target unit tests). Production receipts MUST always
/// compile and hash the real on-disk fixture file.
pub fn silverfire_ct_clean_c_source() -> String {
  let src =
    #|#include <stdint.h>
    #|
    #|uint64_t sf_ct_select_u64(uint64_t choice, uint64_t if_true, uint64_t if_false) {
    #|    uint64_t c = choice & 1ULL;
    #|    uint64_t mask = (uint64_t)0 - c;
    #|    return if_false ^ (mask & (if_true ^ if_false));
    #|}
    #|
    #|uint64_t sf_fe9_eq_mask(const uint64_t a[9], const uint64_t b[9]) {
    #|    uint64_t diff = 0ULL;
    #|    diff |= a[0] ^ b[0];
    #|    diff |= a[1] ^ b[1];
    #|    diff |= a[2] ^ b[2];
    #|    diff |= a[3] ^ b[3];
    #|    diff |= a[4] ^ b[4];
    #|    diff |= a[5] ^ b[5];
    #|    diff |= a[6] ^ b[6];
    #|    diff |= a[7] ^ b[7];
    #|    diff |= a[8] ^ b[8];
    #|    uint64_t nz = (diff | ((uint64_t)0 - diff)) >> 63;
    #|    return (uint64_t)0 - (nz ^ 1ULL);
    #|}
    #|
    #|uint64_t sf_branch_on_flag(uint64_t secret_data, uint64_t flag, volatile uint64_t *sink) {
    #|    if (flag & 1ULL) {
    #|        *sink = 1ULL;
    #|        return secret_data ^ 0x5555ULL;
    #|    }
    #|    return secret_data ^ 0xAAAAULL;
    #|}
    #|
  src
}

///|
/// Embedded mirror of `libs/formal_bridge/fixtures/negative_controls/silverfire_ct_leaky_mutant.c`
/// for portable unit tests.
pub fn silverfire_ct_leaky_negative_control_c_source() -> String {
  let src =
    #|#include <stdint.h>
    #|
    #|uint64_t sf_leaky_kernel(
    #|    uint64_t secret,
    #|    const uint64_t table[16],
    #|    uint64_t pub_div,
    #|    volatile uint64_t *sink
    #|) {
    #|    uint64_t acc = 0;
    #|    if (secret & 1ULL) {
    #|        *sink = table[secret & 15ULL];
    #|        acc = secret / (pub_div | 1ULL);
    #|    } else {
    #|        *sink = 0;
    #|        acc = table[0];
    #|    }
    #|    return acc;
    #|}
    #|
  src
}
