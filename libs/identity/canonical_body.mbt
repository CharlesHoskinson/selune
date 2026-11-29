///| BodyDigest alpha-normalizing canonicalizer (`mbt-body/1`, Architecture Sec 5).
/// Ignores: whitespace, comments, source positions, and local variable/parameter names.
/// Preserves: logic, literals, nominal type identity, struct field & member names,
/// labeled call keys, imported definition versions, foreign names, external JSON/protocol keys,
/// build target, feature flags, and post-expansion derived/macro code.

///| Explicit semantic environment bound into every `BodyDigest` (Sec 5).
#derive(Debug, Eq)
pub(all) struct BodyContext {
  kind : String
  nominal_types : Array[String]
  imported_versions : Map[String, String]
  foreign_names : Array[String]
  external_keys : Array[String]
  build_target : String
  feature_flags : Array[String]
  expanded_derives : String
}

///| Default `BodyContext` for native MoonBit functions with no extra metadata.
pub fn BodyContext::default() -> BodyContext {
  {
    kind: "fn",
    nominal_types: [],
    imported_versions: Map([]),
    foreign_names: [],
    external_keys: [],
    build_target: "native",
    feature_flags: [],
    expanded_derives: "",
  }
}

///| Lexical scope table assigning deterministic `$v0`, `$v1`, ... alpha-normalized names.
priv struct AlphaEnv {
  scopes : Array[Map[String, String]]
  mut next_id : Int
}

///|
fn AlphaEnv::new() -> AlphaEnv {
  { scopes: [Map([])], next_id: 0 }
}

///|
fn AlphaEnv::push_scope(self : AlphaEnv) -> Unit {
  self.scopes.push(Map([]))
}

///|
fn AlphaEnv::pop_scope(self : AlphaEnv) -> Unit {
  if self.scopes.length() > 1 {
    ignore(self.scopes.pop())
  }
}

///|
fn AlphaEnv::bind(self : AlphaEnv, name : String) -> String {
  if name == "_" {
    return "_"
  }
  let canon = "$v" + self.next_id.to_string()
  self.next_id = self.next_id + 1
  self.scopes[self.scopes.length() - 1].set(name, canon)
  canon
}

///|
fn AlphaEnv::lookup(self : AlphaEnv, name : String) -> String? {
  let mut idx = self.scopes.length() - 1
  while idx >= 0 {
    match self.scopes[idx].get(name) {
      Some(v) => return Some(v)
      None => idx = idx - 1
    }
  }
  None
}

///| Extract leading function/method/impl parameter names and start index of `{ ... }` body.
/// Returns `(param_names, body_start_token_idx)`. If the source is already a body/expression
/// or an `extern ... = "..."` declaration, returns `([], 0)`.
fn split_header_and_body(tokens : Array[Token]) -> (Array[String], Int) {
  let n = tokens.length()
  if n == 0 {
    return ([], 0)
  }
  // Skip leading attributes `#...`
  let mut i = 0
  while i < n && tokens[i].kind == AttrPrefix {
    i = i + 1
    while i < n &&
      (tokens[i].kind == LowerIdent ||
        tokens[i].kind == UpperIdent ||
        tokens[i].text == ".") {
      i = i + 1
    }
    if i < n && tokens[i].text == "(" {
      let mut d = 1
      i = i + 1
      while i < n && d > 0 {
        if tokens[i].text == "(" {
          d = d + 1
        } else if tokens[i].text == ")" {
          d = d - 1
        }
        i = i + 1
      }
    }
  }
  // Check if this looks like a top-level fn / impl / test header before `{`
  let mut saw_fn_or_impl = false
  let mut params_start = -1
  let mut params_end = -1
  let mut brace_idx = -1
  let mut j = i
  while j < n {
    let t = tokens[j].text
    if t == "fn" || t == "impl" {
      saw_fn_or_impl = true
    } else if t == "extern" {
      // External declaration: preserve entire extern linkage/source verbatim!
      return ([], 0)
    } else if saw_fn_or_impl && params_start < 0 && t == "(" {
      params_start = j
      let mut d = 1
      let mut k = j + 1
      while k < n && d > 0 {
        if tokens[k].text == "(" {
          d = d + 1
        } else if tokens[k].text == ")" {
          d = d - 1
          if d == 0 {
            params_end = k
            break
          }
        }
        k = k + 1
      }
      j = k
    } else if t == "{" {
      brace_idx = j
      break
    } else if t == "=" && params_start < 0 {
      return ([], 0)
    }
    j = j + 1
  }
  if !(saw_fn_or_impl) || brace_idx < 0 {
    return ([], 0)
  }
  let params : Array[String] = []
  if params_start >= 0 && params_end > params_start {
    let mut p = params_start + 1
    let mut depth = 0
    while p < params_end {
      let pt = tokens[p].text
      if pt == "(" || pt == "[" || pt == "{" {
        depth = depth + 1
        p = p + 1
        continue
      }
      if pt == ")" || pt == "]" || pt == "}" {
        depth = depth - 1
        p = p + 1
        continue
      }
      if depth == 0 {
        if pt == "mut" || pt == "," {
          p = p + 1
          continue
        }
        // Pattern: `name~ as local : T` -> bind `local`
        // Pattern: `name~ : T` or `name? : T` or `name : T` or `name` -> bind `name`
        if tokens[p].kind == LowerIdent || tokens[p].text == "self" {
          let pname = tokens[p].text
          if p + 3 < params_end &&
            (tokens[p + 1].text == "~" || tokens[p + 1].text == "?") &&
            tokens[p + 2].text == "as" &&
            tokens[p + 3].kind == LowerIdent {
            params.push(tokens[p + 3].text)
          } else {
            params.push(pname)
          }
          // Skip to next top-level comma
          while p < params_end {
            let kt = tokens[p].text
            if kt == "(" || kt == "[" || kt == "{" {
              depth = depth + 1
            } else if kt == ")" || kt == "]" || kt == "}" {
              depth = depth - 1
            } else if depth == 0 && kt == "," {
              p = p + 1
              break
            }
            p = p + 1
          }
          continue
        }
      }
      p = p + 1
    }
  }
  (params, brace_idx)
}

///| Bind all pattern variables in `tokens[start..end)` (e.g., `let` / `match` / `catch` patterns)
/// while preserving nominal constructors (`UpperIdent`), struct field keys (`field :`),
/// literals, and operators. Appends canonical pattern tokens to `out`.
fn emit_and_bind_pattern(
  tokens : Array[Token],
  start : Int,
  end : Int,
  env : AlphaEnv,
  out : Array[String],
) -> Unit {
  let mut i = start
  let mut brace_depth = 0
  while i < end {
    let tok = tokens[i]
    let prev_text = if i > start { tokens[i - 1].text } else { "" }
    let next_text = if i + 1 < end { tokens[i + 1].text } else { "" }
    if tok.text == "{" {
      brace_depth = brace_depth + 1
      out.push("{")
      i = i + 1
      continue
    }
    if tok.text == "}" {
      brace_depth = brace_depth - 1
      out.push("}")
      i = i + 1
      continue
    }
    // Skip type annotations inside `let x : Type` so nominal types are preserved verbatim!
    if tok.text == ":" && brace_depth == 0 {
      out.push(":")
      i = i + 1
      // Everything up to `,` or `)` or end at depth 0 is a type expression
      let mut tdepth = 0
      while i < end {
        let tt = tokens[i].text
        if tt == "(" || tt == "[" || tt == "{" {
          tdepth = tdepth + 1
        } else if tt == ")" || tt == "]" || tt == "}" {
          if tdepth == 0 {
            break
          }
          tdepth = tdepth - 1
        } else if tdepth == 0 && (tt == "," || tt == "=" || tt == "=>") {
          break
        }
        out.push(tt)
        i = i + 1
      }
      continue
    }
    if tok.kind == LowerIdent {
      // Nominal struct field key in struct pattern `{ field: binder }`
      if brace_depth > 0 && next_text == ":" {
        out.push(tok.text)
        i = i + 1
        continue
      }
      // Struct pattern pun `{ field }` -> canonicalize as `{ field : $vN }`
      if brace_depth > 0 && (next_text == "," || next_text == "}") && prev_text != ":" && prev_text != ".." {
        out.push(tok.text)
        out.push(":")
        out.push(env.bind(tok.text))
        i = i + 1
        continue
      }
      // Member / qualified access should never be bound
      if prev_text == "." || prev_text == "::" {
        out.push(tok.text)
        i = i + 1
        continue
      }
      // Local pattern variable binder
      out.push(env.bind(tok.text))
      i = i + 1
      continue
    }
    out.push(tok.text)
    i = i + 1
  }
}

///| Emit a normalized expression slice `[start, end)` using current `AlphaEnv`
/// (recursively handles nested scopes, `let`, `for`, `match`, `catch`, closures).
fn normalize_range(
  tokens : Array[Token],
  start : Int,
  end : Int,
  env : AlphaEnv,
  out : Array[String],
  preserve_semis : Bool,
) -> Unit {
  let mut i = start
  while i < end {
    let tok = tokens[i]
    let prev_text = if i > start { tokens[i - 1].text } else { "" }
    let next_text = if i + 1 < end { tokens[i + 1].text } else { "" }

    // Drop formatting-only semicolons outside `for` headers
    if tok.text == ";" && !(preserve_semis) {
      i = i + 1
      continue
    }

    // `let [mut] <pattern> = <rhs>`
    // Crucial: evaluate RHS before binding LHS so `let x = x + 1` stays sound!
    if tok.text == "let" {
      out.push("let")
      i = i + 1
      if i < end && tokens[i].text == "mut" {
        out.push("mut")
        i = i + 1
      }
      let pat_start = i
      let mut eq_idx = -1
      let mut depth = 0
      while i < end {
        let t = tokens[i].text
        if t == "(" || t == "[" || t == "{" {
          depth = depth + 1
        } else if t == ")" || t == "]" || t == "}" {
          depth = depth - 1
        } else if depth == 0 && t == "=" {
          eq_idx = i
          break
        }
        i = i + 1
      }
      if eq_idx < 0 {
        emit_and_bind_pattern(tokens, pat_start, end, env, out)
        break
      }
      // Find end of RHS statement (next top-level `let`/`if`/`for`/`while`/`match`/`return`/`}`/etc.
      // is handled naturally by capturing bindings first on a shadow env? Actually even cleaner:
      // we can capture pattern tokens, normalize the RHS if it's simple, OR bind AFTER normalizing
      // the single RHS expression? In MoonBit statements are newline-delimited without mandatory `;`,
      // so finding exact RHS end without full parser is subtle; instead, record any shadowed old binding
      // only if RHS references the exact same name? No — we CAN find the RHS end accurately or use
      // two-step: let's check if the pattern name appears before the next statement starter!
      // Actually: remember in MoonBit `let x = ...` only ends at statement boundary, which is before
      // `let`, `return`, `break`, `continue`, `for`, `while`, `guard`, `defer`, or `}` at depth 0,
      // OR when an expression finishes and another expression starts!
      // Even simpler & 100% deterministic: collect pattern binders, reserve their `$vN` names in order,
      // emit the pattern tokens with those `$vN` names, emit `=`, and only commit them into `env`
      // after the RHS expression? Wait: for `let a = f(x); let b = g(a)`, we MUST commit `a` into `env`
      // BEFORE `let b`! Since `let`, `if`, `for`, `while`, `match`, `return`, `guard`, `}`, `;`
      // clearly terminate the RHS, what about `let a = 1\n f(a)`? Here `a` is used on the next line!
      // Wait: if we commit `a` immediately UNLESS the token immediately after `=` up to the next
      // binder-usage is a self-shadow `let x = x + 1`? Wait: in our lexer we stripped newlines, so
      // `let a = 1` followed by `f(a)` has `1` followed by `f`!
      // Let's check: when does an expression end at depth 0?
      // Whenever a complete operand (`ident`, `literal`, `)`, `]`, `}`) is followed by a token that
      // CANNOT continue an expression (not an operator, not `.`, not `(`, not `[`, not `::`, not `{`
      // after uppercase/keyword, not `else`, not `catch`, not `as`, not `is`)!
      // That rule is EXACT for MoonBit expressions!!
      let rhs_start = eq_idx + 1
      let rhs_end = find_expr_end(tokens, rhs_start, end)
      let pat_buf : Array[String] = []
      // Collect bindings on a temporary overlay first so RHS sees outer scope!
      let pending : Array[(String, String)] = []
      emit_pattern_deferred(tokens, pat_start, eq_idx, env, pat_buf, pending)
      for pt in pat_buf {
        out.push(pt)
      }
      out.push("=")
      normalize_range(tokens, rhs_start, rhs_end, env, out, false)
      // Now commit the newly bound names into current lexical scope!
      let top = env.scopes[env.scopes.length() - 1]
      for pair in pending {
        top.set(pair.0, pair.1)
      }
      i = rhs_end
      continue
    }

    // `for ... { ... }` loop scopes
    if tok.text == "for" {
      out.push("for")
      i = i + 1
      // Find matching `{` of loop body at depth 0
      let header_start = i
      let mut body_brace = -1
      let mut depth = 0
      let mut k = i
      while k < end {
        let kt = tokens[k].text
        if kt == "(" || kt == "[" {
          depth = depth + 1
        } else if kt == ")" || kt == "]" {
          depth = depth - 1
        } else if depth == 0 && kt == "{" {
          body_brace = k
          break
        }
        k = k + 1
      }
      if body_brace < 0 {
        continue
      }
      // Find matching `}` of loop body
      let body_end = find_matching_delim(tokens, body_brace, end, "{", "}")
      env.push_scope()
      // Check if `for k, v in iter` vs `for i = init; cond; step`
      let mut in_idx = -1
      let mut semi1 = -1
      depth = 0
      for h = header_start; h < body_brace; h = h + 1 {
        let ht = tokens[h].text
        if ht == "(" || ht == "[" {
          depth = depth + 1
        } else if ht == ")" || ht == "]" {
          depth = depth - 1
        } else if depth == 0 {
          if ht == "in" && in_idx < 0 {
            in_idx = h
          } else if ht == ";" && semi1 < 0 {
            semi1 = h
          }
        }
      }
      if in_idx >= 0 {
        // `for x in iter` / `for k, v in iter`: normalize `iter` in outer-ish scope first?
        // Bind loop vars first in child scope after normalizing iter?
        // Emit loop vars (bound), `in`, then iter (using outer scope for any same-named var!)
        let iter_buf : Array[String] = []
        // Pop temporarily to normalize iter in outer scope, then re-push
        env.pop_scope()
        normalize_range(tokens, in_idx + 1, body_brace, env, iter_buf, false)
        env.push_scope()
        emit_and_bind_pattern(tokens, header_start, in_idx, env, out)
        out.push("in")
        for it in iter_buf {
          out.push(it)
        }
      } else if semi1 >= 0 {
        // `for i = 0, j = 1; cond; step`
        // Bind init variables (init expressions evaluated before binding)
        let mut cur = header_start
        while cur < semi1 {
          if tokens[cur].text == "," {
            out.push(",")
            cur = cur + 1
            continue
          }
          if tokens[cur].kind == LowerIdent && cur + 1 < semi1 && tokens[cur + 1].text == "=" {
            let vname = tokens[cur].text
            let mut v_end = cur + 2
            let mut d = 0
            while v_end < semi1 {
              let vt = tokens[v_end].text
              if vt == "(" || vt == "[" || vt == "{" {
                d = d + 1
              } else if vt == ")" || vt == "]" || vt == "}" {
                d = d - 1
              } else if d == 0 && vt == "," {
                break
              }
              v_end = v_end + 1
            }
            let init_buf : Array[String] = []
            normalize_range(tokens, cur + 2, v_end, env, init_buf, false)
            let canon = env.bind(vname)
            out.push(canon)
            out.push("=")
            for bt in init_buf {
              out.push(bt)
            }
            cur = v_end
          } else {
            out.push(tokens[cur].text)
            cur = cur + 1
          }
        }
        normalize_range(tokens, semi1, body_brace, env, out, true)
      } else {
        normalize_range(tokens, header_start, body_brace, env, out, true)
      }
      out.push("{")
      normalize_range(tokens, body_brace + 1, body_end, env, out, false)
      out.push("}")
      env.pop_scope()
      i = if body_end < end { body_end + 1 } else { end }
      continue
    }

    // `match <expr> { pat => body ... }` and `catch { pat => body ... }`
    if tok.text == "match" || tok.text == "catch" {
      out.push(tok.text)
      i = i + 1
      if tok.text == "match" {
        let mut brace = i
        let mut d = 0
        while brace < end {
          let bt = tokens[brace].text
          if bt == "(" || bt == "[" {
            d = d + 1
          } else if bt == ")" || bt == "]" {
            d = d - 1
          } else if d == 0 && bt == "{" {
            break
          }
          brace = brace + 1
        }
        normalize_range(tokens, i, brace, env, out, false)
        i = brace
      }
      if i < end && tokens[i].text == "{" {
        let close = find_matching_delim(tokens, i, end, "{", "}")
        out.push("{")
        normalize_match_arms(tokens, i + 1, close, env, out)
        out.push("}")
        i = if close < end { close + 1 } else { end }
      }
      continue
    }

    // Closure or local nested function: `fn [name] (params) [-> R] { body }`
    if tok.text == "fn" {
      out.push("fn")
      i = i + 1
      // Optional nested local function name
      if i < end && tokens[i].kind == LowerIdent && i + 1 < end && tokens[i + 1].text == "(" {
        out.push(env.bind(tokens[i].text))
        i = i + 1
      }
      if i < end && tokens[i].text == "(" {
        let pclose = find_matching_delim(tokens, i, end, "(", ")")
        env.push_scope()
        out.push("(")
        emit_and_bind_pattern(tokens, i + 1, pclose, env, out)
        out.push(")")
        i = if pclose < end { pclose + 1 } else { end }
        // Optional return type before `{`
        while i < end && tokens[i].text != "{" {
          out.push(tokens[i].text)
          i = i + 1
        }
        if i < end && tokens[i].text == "{" {
          let bclose = find_matching_delim(tokens, i, end, "{", "}")
          out.push("{")
          normalize_range(tokens, i + 1, bclose, env, out, false)
          out.push("}")
          i = if bclose < end { bclose + 1 } else { end }
        }
        env.pop_scope()
      }
      continue
    }

    // Single-param arrow function: `x => expr`
    if tok.kind == LowerIdent && next_text == "=>" && prev_text != "." && prev_text != "::" {
      env.push_scope()
      out.push(env.bind(tok.text))
      out.push("=>")
      let rhs_start = i + 2
      let rhs_end = find_expr_end(tokens, rhs_start, end)
      normalize_range(tokens, rhs_start, rhs_end, env, out, false)
      env.pop_scope()
      i = rhs_end
      continue
    }

    // Nested block `{ ... }` (not struct literal!) gets a lexical scope
    if tok.text == "{" {
      let close = find_matching_delim(tokens, i, end, "{", "}")
      env.push_scope()
      out.push("{")
      normalize_range(tokens, i + 1, close, env, out, false)
      out.push("}")
      env.pop_scope()
      i = if close < end { close + 1 } else { end }
      continue
    }

    // Lowercase identifier occurrence: alpha-substitute ONLY if lexically bound AND not a member/label/field key!
    if tok.kind == LowerIdent {
      // Never rename after `.` or `::` (member access / qualified call)
      if prev_text == "." || prev_text == "::" {
        out.push(tok.text)
        i = i + 1
        continue
      }
      // Labeled argument `label=expr` (not `==`) -> preserve label name!
      if next_text == "=" && (prev_text == "(" || prev_text == ",") {
        out.push(tok.text)
        i = i + 1
        continue
      }
      // Labeled argument pun `label~` -> preserve external label `label`, normalize value!
      if next_text == "~" && (prev_text == "(" || prev_text == ",") {
        match env.lookup(tok.text) {
          Some(canon) => {
            out.push(tok.text)
            out.push("=")
            out.push(canon)
            i = i + 2
            continue
          }
          None => {
            out.push(tok.text)
            out.push("~")
            i = i + 2
            continue
          }
        }
      }
      // Struct literal field key `{ field : expr }` -> preserve nominal field key!
      if next_text == ":" && (prev_text == "{" || prev_text == ",") {
        out.push(tok.text)
        i = i + 1
        continue
      }
      // Substitute if lexically bound; otherwise preserve unbound package/imported call target!
      match env.lookup(tok.text) {
        Some(canon) => out.push(canon)
        None => out.push(tok.text)
      }
      i = i + 1
      continue
    }

    // `self` keyword: also substitute if bound in scope (e.g., method parameter)
    if tok.text == "self" && prev_text != "." && prev_text != "::" {
      match env.lookup("self") {
        Some(canon) => out.push(canon)
        None => out.push("self")
      }
      i = i + 1
      continue
    }

    out.push(tok.text)
    i = i + 1
  }
}

///| Normalize match/catch arms inside `{ pat [if guard] => expr ... }`.
fn normalize_match_arms(
  tokens : Array[Token],
  start : Int,
  end : Int,
  env : AlphaEnv,
  out : Array[String],
) -> Unit {
  let mut i = start
  while i < end {
    if tokens[i].text == ";" || tokens[i].text == "," {
      i = i + 1
      continue
    }
    // Find `=>` at depth 0
    let pat_start = i
    let mut arrow = -1
    let mut depth = 0
    let mut k = i
    while k < end {
      let kt = tokens[k].text
      if kt == "(" || kt == "[" || kt == "{" {
        depth = depth + 1
      } else if kt == ")" || kt == "]" || kt == "}" {
        depth = depth - 1
      } else if depth == 0 && kt == "=>" {
        arrow = k
        break
      }
      k = k + 1
    }
    if arrow < 0 {
      normalize_range(tokens, i, end, env, out, false)
      break
    }
    // Check for `if` guard between `pat_start` and `arrow` at depth 0
    let mut guard_idx = -1
    depth = 0
    for g = pat_start; g < arrow; g = g + 1 {
      let gt = tokens[g].text
      if gt == "(" || gt == "[" || gt == "{" {
        depth = depth + 1
      } else if gt == ")" || gt == "]" || gt == "}" {
        depth = depth - 1
      } else if depth == 0 && gt == "if" {
        guard_idx = g
        break
      }
    }
    env.push_scope()
    if guard_idx >= 0 {
      emit_and_bind_pattern(tokens, pat_start, guard_idx, env, out)
      out.push("if")
      normalize_range(tokens, guard_idx + 1, arrow, env, out, false)
    } else {
      emit_and_bind_pattern(tokens, pat_start, arrow, env, out)
    }
    out.push("=>")
    let arm_start = arrow + 1
    // Arm body runs until end of expression (or matching block `{ ... }`)
    let arm_end = if arm_start < end && tokens[arm_start].text == "{" {
      let close = find_matching_delim(tokens, arm_start, end, "{", "}")
      if close < end { close + 1 } else { end }
    } else {
      find_match_arm_end(tokens, arm_start, end)
    }
    normalize_range(tokens, arm_start, arm_end, env, out, false)
    env.pop_scope()
    out.push(";")
    i = arm_end
  }
}

///| Emit pattern into `pat_buf` and record `(orig_name, canon_name)` in `pending`
/// without mutating `env.scopes` yet (allocating sequential `$vN` ids on `env`).
fn emit_pattern_deferred(
  tokens : Array[Token],
  start : Int,
  end : Int,
  env : AlphaEnv,
  pat_buf : Array[String],
  pending : Array[(String, String)],
) -> Unit {
  let mut i = start
  let mut brace_depth = 0
  while i < end {
    let tok = tokens[i]
    let prev_text = if i > start { tokens[i - 1].text } else { "" }
    let next_text = if i + 1 < end { tokens[i + 1].text } else { "" }
    if tok.text == "{" {
      brace_depth = brace_depth + 1
      pat_buf.push("{")
      i = i + 1
      continue
    }
    if tok.text == "}" {
      brace_depth = brace_depth - 1
      pat_buf.push("}")
      i = i + 1
      continue
    }
    if tok.text == ":" && brace_depth == 0 {
      pat_buf.push(":")
      i = i + 1
      let mut tdepth = 0
      while i < end {
        let tt = tokens[i].text
        if tt == "(" || tt == "[" || tt == "{" {
          tdepth = tdepth + 1
        } else if tt == ")" || tt == "]" || tt == "}" {
          if tdepth == 0 {
            break
          }
          tdepth = tdepth - 1
        } else if tdepth == 0 && (tt == "," || tt == "=") {
          break
        }
        pat_buf.push(tt)
        i = i + 1
      }
      continue
    }
    if tok.kind == LowerIdent {
      if brace_depth > 0 && next_text == ":" {
        pat_buf.push(tok.text)
        i = i + 1
        continue
      }
      if brace_depth > 0 && (next_text == "," || next_text == "}") && prev_text != ":" && prev_text != ".." {
        let canon = "$v" + env.next_id.to_string()
        env.next_id = env.next_id + 1
        pending.push((tok.text, canon))
        pat_buf.push(tok.text)
        pat_buf.push(":")
        pat_buf.push(canon)
        i = i + 1
        continue
      }
      if prev_text == "." || prev_text == "::" {
        pat_buf.push(tok.text)
        i = i + 1
        continue
      }
      if tok.text == "_" {
        pat_buf.push("_")
      } else {
        let canon = "$v" + env.next_id.to_string()
        env.next_id = env.next_id + 1
        pending.push((tok.text, canon))
        pat_buf.push(canon)
      }
      i = i + 1
      continue
    }
    pat_buf.push(tok.text)
    i = i + 1
  }
}

///| Find matching closing delimiter index, or `end` if unbalanced.
fn find_matching_delim(
  tokens : Array[Token],
  open_idx : Int,
  end : Int,
  open_ch : String,
  close_ch : String,
) -> Int {
  let mut depth = 0
  let mut i = open_idx
  while i < end {
    if tokens[i].text == open_ch {
      depth = depth + 1
    } else if tokens[i].text == close_ch {
      depth = depth - 1
      if depth == 0 {
        return i
      }
    }
    i = i + 1
  }
  end
}

///| Return true if token can end an expression operand.
fn can_end_expr(tok : Token) -> Bool {
  match tok.kind {
    LowerIdent | UpperIdent | StringLit | BytesLit | CharLit | NumberLit => true
    Keyword =>
      tok.text == "true" || tok.text == "false" || tok.text == "self"
    Punct => tok.text == ")" || tok.text == "]" || tok.text == "}" || tok.text == "\\}"
    _ => false
  }
}

///| Return true if token can continue an expression after an operand.
fn can_continue_expr(tok : Token) -> Bool {
  match tok.kind {
    Operator => true
    Punct =>
      tok.text == "." ||
      tok.text == "(" ||
      tok.text == "[" ||
      tok.text == "?"
    Keyword =>
      tok.text == "else" ||
      tok.text == "catch" ||
      tok.text == "as" ||
      tok.text == "is"
    _ => false
  }
}

///| Find end index of a single MoonBit expression starting at `start` within `[start, end)`.
fn find_expr_end(tokens : Array[Token], start : Int, end : Int) -> Int {
  let mut i = start
  let mut depth = 0
  while i < end {
    let tok = tokens[i]
    let t = tok.text
    if t == "(" || t == "[" || t == "{" || t == "\\{" {
      depth = depth + 1
      i = i + 1
      continue
    }
    if t == ")" || t == "]" || t == "}" || t == "\\}" {
      if depth == 0 {
        return i
      }
      depth = depth - 1
      if depth == 0 {
        // After closing delimiter, keep going only if next token continues expression
        if i + 1 >= end || !can_continue_expr(tokens[i + 1]) {
          return i + 1
        }
      }
      i = i + 1
      continue
    }
    if depth == 0 {
      if t == ";" || t == "," {
        return i
      }
      if i > start && can_end_expr(tokens[i - 1]) && !can_continue_expr(tok) {
        // Allow `{` right after `if <cond>`, `match <scrut>`, `while <cond>`, or `UpperIdent` struct literal
        if t == "{" {
          depth = depth + 1
          i = i + 1
          continue
        }
        return i
      }
    }
    i = i + 1
  }
  end
}

///| Find end of a match arm body (stops before the next arm's pattern or `;`/`,`).
fn find_match_arm_end(tokens : Array[Token], start : Int, end : Int) -> Int {
  // Look ahead for the next `=>` at depth 0; stop at the expression boundary before it
  let expr_end = find_expr_end(tokens, start, end)
  expr_end
}

///| Alpha-normalize a MoonBit function or body source string into a canonical token string.
pub fn canonicalize_body(source : String) -> String {
  let tokens = lex_moonbit(source)
  let (params, body_start) = split_header_and_body(tokens)
  let env = AlphaEnv::new()
  let out : Array[String] = []
  if params.length() > 0 {
    out.push("params(")
    for p in params {
      out.push(env.bind(p))
    }
    out.push(")")
  }
  normalize_range(tokens, body_start, tokens.length(), env, out, false)
  let buf = StringBuilder()
  for k = 0; k < out.length(); k = k + 1 {
    if k > 0 {
      buf.write_string(" ")
    }
    buf.write_string(out[k])
  }
  buf.to_string()
}

///| Alpha-normalize a body snippet given explicit bound parameter names.
pub fn canonicalize_body_with_params(
  param_names : Array[String],
  body_source : String,
) -> String {
  let tokens = lex_moonbit(body_source)
  let env = AlphaEnv::new()
  let out : Array[String] = []
  if param_names.length() > 0 {
    out.push("params(")
    for p in param_names {
      out.push(env.bind(p))
    }
    out.push(")")
  }
  normalize_range(tokens, 0, tokens.length(), env, out, false)
  let buf = StringBuilder()
  for k = 0; k < out.length(); k = k + 1 {
    if k > 0 {
      buf.write_string(" ")
    }
    buf.write_string(out[k])
  }
  buf.to_string()
}

///| Build the full canonical `mbt-body/1` payload envelope (useful for debugging and audits).
pub fn build_canonical_body_payload(
  source : String,
  ctx : BodyContext,
) -> String {
  let buf = StringBuilder()
  buf.write_string("kind:")
  buf.write_string(ctx.kind)
  buf.write_string("\ntarget:")
  buf.write_string(ctx.build_target)
  let flags = sort_dedup(ctx.feature_flags)
  buf.write_string("\nflags:")
  for k = 0; k < flags.length(); k = k + 1 {
    if k > 0 {
      buf.write_string(",")
    }
    buf.write_string(flags[k])
  }
  let nom = sort_dedup(ctx.nominal_types)
  buf.write_string("\nnominal_types:")
  for k = 0; k < nom.length(); k = k + 1 {
    if k > 0 {
      buf.write_string(",")
    }
    buf.write_string(nom[k])
  }
  let imp_keys : Array[String] = []
  ctx.imported_versions.each(fn(k, _v) { imp_keys.push(k) })
  imp_keys.sort()
  buf.write_string("\nimports:")
  for k in imp_keys {
    buf.write_string("\n  ")
    buf.write_string(k)
    buf.write_string("=")
    match ctx.imported_versions.get(k) {
      Some(v) => buf.write_string(v)
      None => ()
    }
  }
  let foreign = sort_dedup(ctx.foreign_names)
  buf.write_string("\nforeign_names:")
  for k = 0; k < foreign.length(); k = k + 1 {
    if k > 0 {
      buf.write_string(",")
    }
    buf.write_string(foreign[k])
  }
  let ext_keys = sort_dedup(ctx.external_keys)
  buf.write_string("\nexternal_keys:")
  for k = 0; k < ext_keys.length(); k = k + 1 {
    if k > 0 {
      buf.write_string(",")
    }
    buf.write_string(ext_keys[k])
  }
  buf.write_string("\nexpanded_derives:")
  buf.write_string(canonicalize_body(ctx.expanded_derives))
  buf.write_string("\nbody:")
  buf.write_string(canonicalize_body(source))
  buf.to_string()
}

///| Compute `BodyDigest` (`"body:sha256:<hex>"`) for a definition body and its semantic environment.
pub fn compute_body_digest(
  source : String,
  ctx? : BodyContext = BodyContext::default(),
) -> BodyDigest {
  let payload = build_canonical_body_payload(source, ctx)
  BodyDigest::from_hex(sha256_domain_hex("mbt-body/1", payload))
}
