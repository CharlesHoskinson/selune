///|
/// Real Jasmin (`.jazz`) and x86-64 assembly (`.s`) lexical analyzers for:
/// - `Q12-08`: SLH operator extraction (`#init_msf`, `#update_msf`, `#protect`,
///   `#protect_ptr`, `#protect_8`..`#protect_256`, `#mov_msf`) with comment/string
///   stripping so comments or strings cannot spoof SLH operators.
/// - `Q12-14`: x86-64 instruction mnemonic extraction from `.jazz` (`#MNEM(...)`
///   intrinsics) and `.s` assembly listings for new-instruction diffing.

///|
fn is_ident_start(ch : UInt16) -> Bool {
  (ch >= 'A' && ch <= 'Z') || (ch >= 'a' && ch <= 'z') || ch == '_'
}

///|
fn is_ident_char(ch : UInt16) -> Bool {
  is_ident_start(ch) || (ch >= '0' && ch <= '9')
}

///|
fn ascii_lower(s : String) -> String {
  let sb = StringBuilder(capacity=s.length())
  for i = 0; i < s.length(); i = i + 1 {
    let ch = s[i]
    if ch >= 'A' && ch <= 'Z' {
      sb.write_char(Int::unsafe_to_char(ch.to_int() + 32))
    } else {
      sb.write_char(Int::unsafe_to_char(ch.to_int()))
    }
  }
  sb.to_string()
}

///|
fn ascii_upper(s : String) -> String {
  let sb = StringBuilder(capacity=s.length())
  for i = 0; i < s.length(); i = i + 1 {
    let ch = s[i]
    if ch >= 'a' && ch <= 'z' {
      sb.write_char(Int::unsafe_to_char(ch.to_int() - 32))
    } else {
      sb.write_char(Int::unsafe_to_char(ch.to_int()))
    }
  }
  sb.to_string()
}

///|
/// Strip C/Jasmin `//` line comments, `/* ... */` block comments, and `"..."`
/// string literals, replacing them with spaces (preserving newlines).
pub fn strip_jazz_comments_and_strings(src : String) -> String {
  let n = src.length()
  let sb = StringBuilder(capacity=n)
  let mut i = 0
  while i < n {
    let ch = src[i]
    if ch == '/' && i + 1 < n && src[i + 1] == '/' {
      i = i + 2
      while i < n && src[i] != '\n' {
        i = i + 1
      }
      sb.write_char(' ')
    } else if ch == '/' && i + 1 < n && src[i + 1] == '*' {
      i = i + 2
      while i + 1 < n && !(src[i] == '*' && src[i + 1] == '/') {
        if src[i] == '\n' {
          sb.write_char('\n')
        }
        i = i + 1
      }
      if i + 1 < n {
        i = i + 2
      } else {
        i = n
      }
      sb.write_char(' ')
    } else if ch == '"' {
      i = i + 1
      while i < n && src[i] != '"' {
        if src[i] == '\\' && i + 1 < n {
          i = i + 2
        } else {
          i = i + 1
        }
      }
      if i < n {
        i = i + 1
      }
      sb.write_char(' ')
    } else {
      sb.write_char(Int::unsafe_to_char(ch.to_int()))
      i = i + 1
    }
  }
  sb.to_string()
}

///|
/// Returns `true` iff `op_lower` is a recognized Jasmin SLH intrinsic operator (`Q12-08`).
pub fn is_slh_operator_name(op_lower : String) -> Bool {
  match op_lower {
    "init_msf"
    | "update_msf"
    | "mov_msf"
    | "protect"
    | "protect_ptr"
    | "protect_8"
    | "protect_16"
    | "protect_32"
    | "protect_64"
    | "protect_128"
    | "protect_256" => true
    _ => false
  }
}

///|
/// Extract all Jasmin `#<ident>` intrinsic occurrences from `.jazz` source text
/// after stripping comments and string literals.
fn extract_jazz_hash_intrinsics(src : String) -> Array[String] {
  let clean = strip_jazz_comments_and_strings(src)
  let n = clean.length()
  let out : Array[String] = []
  let mut i = 0
  while i < n {
    if clean[i] == '#' && i + 1 < n && is_ident_start(clean[i + 1]) {
      let start = i + 1
      let mut j = start + 1
      while j < n && is_ident_char(clean[j]) {
        j = j + 1
      }
      out.push(clean[start:j].to_owned())
      i = j
    } else {
      i = i + 1
    }
  }
  out
}

///|
/// Extract SLH operator occurrence counts from actual `.jazz` source text (`Q12-08`).
pub fn extract_slh_operator_counts(jazz_source : String) -> Map[String, Int] {
  let counts : Map[String, Int] = Map([])
  for raw_op in extract_jazz_hash_intrinsics(jazz_source) {
    let op = ascii_lower(raw_op)
    if is_slh_operator_name(op) {
      let prev = match counts.get(op) {
        Some(v) => v
        None => 0
      }
      counts[op] = prev + 1
    }
  }
  counts
}

///|
/// Compare frozen reference vs candidate `.jazz` SLH operators (`Q12-08`).
/// Returns `(missing_ops, shortfall_ops)` where:
/// - `missing_ops`: SLH operator names present in reference but completely absent from candidate.
/// - `shortfall_ops`: SLH operator names present in candidate with strictly fewer occurrences than reference.
pub fn diff_slh_operators(
  ref_jazz : String,
  cand_jazz : String,
) -> (Array[String], Array[String]) {
  let ref_counts = extract_slh_operator_counts(ref_jazz)
  let cand_counts = extract_slh_operator_counts(cand_jazz)
  let missing : Array[String] = []
  let shortfalls : Array[String] = []
  let keys : Array[String] = []
  ref_counts.each(fn(k, _v) { keys.push(k) })
  let sorted_keys = @ev.sort_strings_lex(keys, dedup=true)
  for op in sorted_keys {
    let need = match ref_counts.get(op) {
      Some(v) => v
      None => 0
    }
    let have = match cand_counts.get(op) {
      Some(v) => v
      None => 0
    }
    if need > 0 && have == 0 {
      missing.push("#" + op)
    } else if have < need {
      shortfalls.push("#" + op)
    }
  }
  (missing, shortfalls)
}

///|
fn is_asm_space(ch : UInt16) -> Bool {
  ch == ' ' || ch == '\t' || ch == '\r'
}

///|
/// Extract x86-64 assembly instruction mnemonics from `.s` text (skipping directives,
/// labels, and comments).
pub fn extract_asm_mnemonics(asm_source : String) -> Array[String] {
  let clean = strip_jazz_comments_and_strings(asm_source)
  let raw : Array[String] = []
  for line_view in clean.split("\n") {
    let line = line_view.to_owned()
    let n = line.length()
    // Strip '#' assembly line comments
    let mut end = n
    for k = 0; k < n; k = k + 1 {
      if line[k] == '#' || line[k] == ';' {
        end = k
        break
      }
    }
    let mut i = 0
    while i < end && is_asm_space(line[i]) {
      i = i + 1
    }
    if i >= end {
      continue
    }
    // Skip assembler directives (.globl, .text, .p2align, etc.)
    if line[i] == '.' {
      continue
    }
    let tok_start = i
    while i < end && !is_asm_space(line[i]) && line[i] != ':' {
      i = i + 1
    }
    if i <= tok_start {
      continue
    }
    // Skip labels ("foo:")
    if i < end && line[i] == ':' {
      continue
    }
    let tok = line[tok_start:i].to_owned()
    if is_ident_start(tok[0]) {
      raw.push(ascii_upper(tok))
    }
  }
  @ev.sort_strings_lex(raw, dedup=true)
}

///|
/// Extract all x86-64 instruction mnemonics from `.jazz` (excluding SLH intrinsics)
/// and optional `.s` assembly text, sorted and deduplicated (`Q12-14`).
pub fn extract_x86_64_instructions(
  jazz_source : String,
  asm_source : String,
) -> Array[String] {
  let out : Array[String] = []
  for raw_op in extract_jazz_hash_intrinsics(jazz_source) {
    let low = ascii_lower(raw_op)
    if !is_slh_operator_name(low) {
      out.push(ascii_upper(raw_op))
    }
  }
  if asm_source != "" {
    for mnem in extract_asm_mnemonics(asm_source) {
      out.push(mnem)
    }
  }
  @ev.sort_strings_lex(out, dedup=true)
}

///|
/// Compute sorted deduplicated list of instructions introduced by candidate
/// that are NOT present in frozen reference (`Q12-14`).
pub fn compute_new_instructions(
  ref_jazz : String,
  ref_asm : String,
  cand_jazz : String,
  cand_asm : String,
) -> Array[String] {
  let ref_set : Map[String, Bool] = Map([])
  for m in extract_x86_64_instructions(ref_jazz, ref_asm) {
    ref_set[m] = true
  }
  let added : Array[String] = []
  for m in extract_x86_64_instructions(cand_jazz, cand_asm) {
    if !ref_set.contains(m) {
      added.push(m)
    }
  }
  @ev.sort_strings_lex(added, dedup=true)
}
