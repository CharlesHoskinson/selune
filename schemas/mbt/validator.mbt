///| Pure MoonBit Draft 2020-12 JSON Schema validator, structural meta-schema
/// checker (`check_schema`), and Neo4j OGS 1.1.0 semantic rules validator (`validate_ogs_rules`).

///| A single JSON Schema validation failure with its JSON Pointer instance path.
#derive(Eq, Debug)
pub struct ValidationError {
  path : String
  message : String
}

///|
pub fn ValidationError::format(self : ValidationError) -> String {
  let p = if self.path.length() == 0 { "$" } else { self.path }
  p + ": " + self.message
}

///| Count Unicode scalar values in a string (Draft 2020-12 minLength/maxLength semantics).
pub fn unicode_char_count(s : String) -> Int {
  let mut n = 0
  for _ch in s {
    n = n + 1
  }
  n
}

///| Check whether a JSON value is a mathematical integer per Draft 2020-12.
pub fn is_json_integer(v : Json) -> Bool {
  match v {
    Number(d, ..) => !d.is_nan() && !d.is_inf() && @double.floor(d) == d
    _ => false
  }
}

///| Deep structural JSON equality per JSON Schema Draft 2020-12 (numeric equality ignores repr).
pub fn json_equal(a : Json, b : Json) -> Bool {
  match (a, b) {
    (Null, Null) => true
    (True, True) => true
    (False, False) => true
    (Number(x, ..), Number(y, ..)) => x == y
    (String(x), String(y)) => x == y
    (Array(xs), Array(ys)) => {
      if xs.length() != ys.length() {
        return false
      }
      for i = 0; i < xs.length(); i = i + 1 {
        if !json_equal(xs[i], ys[i]) {
          return false
        }
      }
      true
    }
    (Object(xm), Object(ym)) => {
      if xm.length() != ym.length() {
        return false
      }
      for k, xv in xm {
        match ym.get(k) {
          None => return false
          Some(yv) => if !json_equal(xv, yv) { return false }
        }
      }
      true
    }
    _ => false
  }
}

///| Deep-clone a JSON value so mutable Map/Array updates never alias the original.
pub fn json_deep_clone(v : Json) -> Json {
  match v {
    Null => Json::null()
    True => Json::boolean(true)
    False => Json::boolean(false)
    Number(d, repr~) =>
      match repr {
        Some(r) => Json::number(d, repr=r)
        None => Json::number(d)
      }
    String(s) => Json::string(s)
    Array(arr) => {
      let out : Array[Json] = []
      for item in arr {
        out.push(json_deep_clone(item))
      }
      Json::array(out)
    }
    Object(map) => {
      let out : Map[String, Json] = Map([])
      for k, mv in map {
        out[k] = json_deep_clone(mv)
      }
      Json::object(out)
    }
  }
}

///|
fn unescape_json_pointer_token(token : String) -> String {
  let chars = str_to_chars(token)
  let buf = StringBuilder()
  let mut i = 0
  while i < chars.length() {
    if chars[i] == '~' && i + 1 < chars.length() {
      if chars[i + 1] == '1' {
        buf.write_char('/')
        i = i + 2
        continue
      } else if chars[i + 1] == '0' {
        buf.write_char('~')
        i = i + 2
        continue
      }
    }
    buf.write_char(chars[i])
    i = i + 1
  }
  buf.to_string()
}

///| Resolve a local JSON Pointer reference (`#` or `#/path/to/def`) against `root`.
pub fn resolve_json_pointer(root : Json, ref_str : String) -> Result[Json, String] {
  if ref_str == "#" {
    return Ok(root)
  }
  if !ref_str.has_prefix("#/") {
    return Err("unsupported non-local $ref: " + ref_str)
  }
  let chars = str_to_chars(ref_str)
  let parts : Array[String] = []
  let buf = StringBuilder()
  let mut i = 2
  while i < chars.length() {
    if chars[i] == '/' {
      parts.push(unescape_json_pointer_token(buf.to_string()))
      buf.reset()
    } else {
      buf.write_char(chars[i])
    }
    i = i + 1
  }
  parts.push(unescape_json_pointer_token(buf.to_string()))

  let mut cur = root
  for part in parts {
    match cur {
      Object(map) =>
        match map.get(part) {
          Some(next_v) => cur = next_v
          None => return Err("unresolved $ref '" + ref_str + "' (missing key '" + part + "')")
        }
      Array(arr) => {
        let idx_opt : Int? = Some(@string.parse_int(part)) catch { _ => None }
        match idx_opt {
          Some(idx) if idx >= 0 && idx < arr.length() => cur = arr[idx]
          _ => return Err("unresolved $ref '" + ref_str + "' (invalid array index '" + part + "')")
        }
      }
      _ => return Err("unresolved $ref '" + ref_str + "' (cannot traverse scalar at '" + part + "')")
    }
  }
  Ok(cur)
}

///|
fn is_valid_schema_type_name(t : String) -> Bool {
  t == "null" ||
  t == "boolean" ||
  t == "object" ||
  t == "array" ||
  t == "number" ||
  t == "string" ||
  t == "integer"
}

///|
fn json_matches_type_name(instance : Json, type_name : String) -> Bool {
  match type_name {
    "null" =>
      match instance {
        Null => true
        _ => false
      }
    "boolean" =>
      match instance {
        True | False => true
        _ => false
      }
    "object" =>
      match instance {
        Object(_) => true
        _ => false
      }
    "array" =>
      match instance {
        Array(_) => true
        _ => false
      }
    "string" =>
      match instance {
        String(_) => true
        _ => false
      }
    "number" =>
      match instance {
        Number(d, ..) => !d.is_nan() && !d.is_inf()
        _ => false
      }
    "integer" => is_json_integer(instance)
    _ => false
  }
}

///|
fn json_type_label(v : Json) -> String {
  match v {
    Null => "null"
    True | False => "boolean"
    Number(_, ..) => if is_json_integer(v) { "integer" } else { "number" }
    String(_) => "string"
    Array(_) => "array"
    Object(_) => "object"
  }
}

///|
fn check_non_neg_int_kw(
  val : Json,
  kw : String,
  path : String,
  errors : Array[String],
) -> Unit {
  match val {
    Number(d, ..) =>
      if !is_json_integer(val) || d < 0.0 {
        errors.push(path + "." + kw + ": must be a non-negative integer")
      }
    _ => errors.push(path + "." + kw + ": must be a non-negative integer")
  }
}

///|
fn check_schema_node(
  root : Json,
  node : Json,
  path : String,
  errors : Array[String],
) -> Unit {
  match node {
    True | False => return
    Object(map) => {
      for k, v in map {
        if k.has_prefix("x-") {
          continue
        }
        match k {
          "$schema" | "$id" | "title" | "description" | "$comment" | "$anchor" | "format" =>
            match v {
              String(_) => ()
              _ => errors.push(path + "." + k + ": must be a string")
            }
          "$ref" =>
            match v {
              String(r) =>
                if r.has_prefix("#") {
                  match resolve_json_pointer(root, r) {
                    Ok(_) => ()
                    Err(e) => errors.push(path + ".$ref: " + e)
                  }
                }
              _ => errors.push(path + ".$ref: must be a string")
            }
          "$defs" | "definitions" =>
            match v {
              Object(defs_map) =>
                for dk, dv in defs_map {
                  check_schema_node(root, dv, path + "." + k + "." + dk, errors)
                }
              _ => errors.push(path + "." + k + ": must be an object")
            }
          "type" =>
            match v {
              String(t) =>
                if !is_valid_schema_type_name(t) {
                  errors.push(path + ".type: unknown JSON Schema type '" + t + "'")
                }
              Array(arr) => {
                if arr.length() == 0 {
                  errors.push(path + ".type: array must not be empty")
                }
                let seen : Map[String, Bool] = Map([])
                for item in arr {
                  match item {
                    String(t) => {
                      if !is_valid_schema_type_name(t) {
                        errors.push(path + ".type: unknown JSON Schema type '" + t + "'")
                      }
                      if seen.contains(t) {
                        errors.push(path + ".type: duplicate type '" + t + "'")
                      }
                      seen[t] = true
                    }
                    _ => errors.push(path + ".type: array items must be strings")
                  }
                }
              }
              _ => errors.push(path + ".type: must be a string or array of strings")
            }
          "enum" =>
            match v {
              Array(arr) =>
                if arr.length() == 0 {
                  errors.push(path + ".enum: must not be empty")
                }
              _ => errors.push(path + ".enum: must be an array")
            }
          "const" | "default" | "examples" => ()
          "properties" =>
            match v {
              Object(pmap) =>
                for pk, pv in pmap {
                  check_schema_node(root, pv, path + ".properties." + pk, errors)
                }
              _ => errors.push(path + ".properties: must be an object")
            }
          "patternProperties" =>
            match v {
              Object(pmap) =>
                for pat, pv in pmap {
                  match compile_regex(pat) {
                    Ok(_) => ()
                    Err(e) =>
                      errors.push(
                        path + ".patternProperties['" + pat + "']: invalid regex: " + e,
                      )
                  }
                  check_schema_node(
                    root,
                    pv,
                    path + ".patternProperties['" + pat + "']",
                    errors,
                  )
                }
              _ => errors.push(path + ".patternProperties: must be an object")
            }
          "additionalProperties" | "propertyNames" | "items" | "not" | "if" | "then" | "else" | "contains" =>
            check_schema_node(root, v, path + "." + k, errors)
          "required" =>
            match v {
              Array(arr) => {
                let seen : Map[String, Bool] = Map([])
                for item in arr {
                  match item {
                    String(s) => {
                      if seen.contains(s) {
                        errors.push(path + ".required: duplicate key '" + s + "'")
                      }
                      seen[s] = true
                    }
                    _ => errors.push(path + ".required: items must be strings")
                  }
                }
              }
              _ => errors.push(path + ".required: must be an array of strings")
            }
          "allOf" | "anyOf" | "oneOf" | "prefixItems" =>
            match v {
              Array(arr) => {
                if arr.length() == 0 {
                  errors.push(path + "." + k + ": must not be empty")
                }
                for i = 0; i < arr.length(); i = i + 1 {
                  check_schema_node(
                    root,
                    arr[i],
                    path + "." + k + "[" + i.to_string() + "]",
                    errors,
                  )
                }
              }
              _ => errors.push(path + "." + k + ": must be an array of schemas")
            }
          "minItems" | "maxItems" | "minLength" | "maxLength" | "minProperties" | "maxProperties" =>
            check_non_neg_int_kw(v, k, path, errors)
          "uniqueItems" | "readOnly" | "writeOnly" | "deprecated" =>
            match v {
              True | False => ()
              _ => errors.push(path + "." + k + ": must be a boolean")
            }
          "pattern" =>
            match v {
              String(pat) =>
                match compile_regex(pat) {
                  Ok(_) => ()
                  Err(e) => errors.push(path + ".pattern: invalid regex '" + pat + "': " + e)
                }
              _ => errors.push(path + ".pattern: must be a string")
            }
          "minimum" | "maximum" | "exclusiveMinimum" | "exclusiveMaximum" =>
            match v {
              Number(d, ..) if !d.is_nan() && !d.is_inf() => ()
              _ => errors.push(path + "." + k + ": must be a finite number")
            }
          "multipleOf" =>
            match v {
              Number(d, ..) if !d.is_nan() && !d.is_inf() && d > 0.0 => ()
              _ => errors.push(path + ".multipleOf: must be a positive number")
            }
          _ => ()
        }
      }
    }
    _ => errors.push(path + ": schema must be a boolean or an object")
  }
}

///| Validate a JSON Schema document itself against Draft 2020-12 meta-schema rules.
pub fn check_schema(schema : Json) -> Array[String] {
  let errors : Array[String] = []
  check_schema_node(schema, schema, "$", errors)
  errors
}

///|
fn validate_node(
  root : Json,
  schema : Json,
  instance : Json,
  path : String,
  depth : Int,
  errors : Array[ValidationError],
) -> Unit {
  if depth > 64 {
    errors.push({ path, message: "maximum schema recursion depth exceeded" })
    return
  }
  match schema {
    True => return
    False => {
      errors.push({ path, message: "disallowed by false schema" })
      return
    }
    Object(smap) => {
      // 1. $ref (Draft 2020-12: evaluate $ref AND sibling keywords)
      match smap.get("$ref") {
        Some(String(ref_str)) =>
          match resolve_json_pointer(root, ref_str) {
            Ok(target) =>
              validate_node(root, target, instance, path, depth + 1, errors)
            Err(e) => errors.push({ path, message: e })
          }
        _ => ()
      }

      // 2. type
      match smap.get("type") {
        Some(String(t)) =>
          if !json_matches_type_name(instance, t) {
            errors.push({
              path,
              message: "expected type '" + t + "', got '" + json_type_label(instance) + "'",
            })
          }
        Some(Array(types)) => {
          let mut ok = false
          for t_json in types {
            match t_json {
              String(t) =>
                if json_matches_type_name(instance, t) {
                  ok = true
                  break
                }
              _ => ()
            }
          }
          if !ok {
            errors.push({
              path,
              message: "value of type '" + json_type_label(instance) + "' does not match any allowed type",
            })
          }
        }
        _ => ()
      }

      // 3. const
      match smap.get("const") {
        Some(expected) =>
          if !json_equal(instance, expected) {
            errors.push({
              path,
              message: "value does not equal const " + expected.stringify(),
            })
          }
        None => ()
      }

      // 4. enum
      match smap.get("enum") {
        Some(Array(allowed)) => {
          let mut found = false
          for cand in allowed {
            if json_equal(instance, cand) {
              found = true
              break
            }
          }
          if !found {
            errors.push({
              path,
              message: "value " + instance.stringify() + " is not in enum",
            })
          }
        }
        _ => ()
      }

      // 5. String keywords: minLength, maxLength, pattern
      match instance {
        String(s) => {
          let clen = unicode_char_count(s)
          match smap.get("minLength") {
            Some(Number(min_d, ..)) =>
              if clen < min_d.to_int() {
                errors.push({
                  path,
                  message: "string length " + clen.to_string() + " < minLength " + min_d.to_int().to_string(),
                })
              }
            _ => ()
          }
          match smap.get("maxLength") {
            Some(Number(max_d, ..)) =>
              if clen > max_d.to_int() {
                errors.push({
                  path,
                  message: "string length " + clen.to_string() + " > maxLength " + max_d.to_int().to_string(),
                })
              }
            _ => ()
          }
          match smap.get("pattern") {
            Some(String(pat)) =>
              match compile_regex(pat) {
                Ok(re) =>
                  if !re.is_match(s) {
                    errors.push({
                      path,
                      message: "string '" + s + "' does not match pattern '" + pat + "'",
                    })
                  }
                Err(e) =>
                  errors.push({
                    path,
                    message: "invalid schema pattern '" + pat + "': " + e,
                  })
              }
            _ => ()
          }
        }
        _ => ()
      }

      // 6. Numeric keywords: minimum, maximum, exclusiveMinimum, exclusiveMaximum, multipleOf
      match instance {
        Number(n, ..) => {
          match smap.get("minimum") {
            Some(Number(min_v, ..)) =>
              if n < min_v {
                errors.push({
                  path,
                  message: "number " + n.to_string() + " < minimum " + min_v.to_string(),
                })
              }
            _ => ()
          }
          match smap.get("maximum") {
            Some(Number(max_v, ..)) =>
              if n > max_v {
                errors.push({
                  path,
                  message: "number " + n.to_string() + " > maximum " + max_v.to_string(),
                })
              }
            _ => ()
          }
          match smap.get("exclusiveMinimum") {
            Some(Number(min_v, ..)) =>
              if n <= min_v {
                errors.push({
                  path,
                  message: "number " + n.to_string() + " <= exclusiveMinimum " + min_v.to_string(),
                })
              }
            _ => ()
          }
          match smap.get("exclusiveMaximum") {
            Some(Number(max_v, ..)) =>
              if n >= max_v {
                errors.push({
                  path,
                  message: "number " + n.to_string() + " >= exclusiveMaximum " + max_v.to_string(),
                })
              }
            _ => ()
          }
          match smap.get("multipleOf") {
            Some(Number(m, ..)) if m > 0.0 => {
              let q = n / m
              let nearest = @double.floor(q + 0.5)
              let diff = if q > nearest { q - nearest } else { nearest - q }
              if diff > 1.0e-9 {
                errors.push({
                  path,
                  message: "number " + n.to_string() + " is not a multiple of " + m.to_string(),
                })
              }
            }
            _ => ()
          }
        }
        _ => ()
      }

      // 7. Array keywords: minItems, maxItems, uniqueItems, prefixItems, items
      match instance {
        Array(arr) => {
          match smap.get("minItems") {
            Some(Number(min_d, ..)) =>
              if arr.length() < min_d.to_int() {
                errors.push({
                  path,
                  message: "array length " + arr.length().to_string() + " < minItems " + min_d.to_int().to_string(),
                })
              }
            _ => ()
          }
          match smap.get("maxItems") {
            Some(Number(max_d, ..)) =>
              if arr.length() > max_d.to_int() {
                errors.push({
                  path,
                  message: "array length " + arr.length().to_string() + " > maxItems " + max_d.to_int().to_string(),
                })
              }
            _ => ()
          }
          match smap.get("uniqueItems") {
            Some(True) => {
              let mut dup_found = false
              for i = 0; i < arr.length() && !dup_found; i = i + 1 {
                for j = i + 1; j < arr.length(); j = j + 1 {
                  if json_equal(arr[i], arr[j]) {
                    errors.push({
                      path,
                      message: "array contains duplicate item at indices " + i.to_string() + " and " + j.to_string(),
                    })
                    dup_found = true
                    break
                  }
                }
              }
            }
            _ => ()
          }
          let mut items_start = 0
          match smap.get("prefixItems") {
            Some(Array(prefix_schemas)) => {
              items_start = prefix_schemas.length()
              let lim = if arr.length() < prefix_schemas.length() {
                arr.length()
              } else {
                prefix_schemas.length()
              }
              for i = 0; i < lim; i = i + 1 {
                validate_node(
                  root,
                  prefix_schemas[i],
                  arr[i],
                  path + "[" + i.to_string() + "]",
                  depth + 1,
                  errors,
                )
              }
            }
            _ => ()
          }
          match smap.get("items") {
            Some(item_schema) =>
              for i = items_start; i < arr.length(); i = i + 1 {
                validate_node(
                  root,
                  item_schema,
                  arr[i],
                  path + "[" + i.to_string() + "]",
                  depth + 1,
                  errors,
                )
              }
            None => ()
          }
        }
        _ => ()
      }

      // 8. Object keywords: required, minProperties, maxProperties, properties,
      //    patternProperties, additionalProperties, propertyNames
      match instance {
        Object(imap) => {
          match smap.get("minProperties") {
            Some(Number(min_d, ..)) =>
              if imap.length() < min_d.to_int() {
                errors.push({
                  path,
                  message: "object has " + imap.length().to_string() + " properties < minProperties " + min_d.to_int().to_string(),
                })
              }
            _ => ()
          }
          match smap.get("maxProperties") {
            Some(Number(max_d, ..)) =>
              if imap.length() > max_d.to_int() {
                errors.push({
                  path,
                  message: "object has " + imap.length().to_string() + " properties > maxProperties " + max_d.to_int().to_string(),
                })
              }
            _ => ()
          }
          match smap.get("required") {
            Some(Array(req_list)) =>
              for r in req_list {
                match r {
                  String(rk) =>
                    if !imap.contains(rk) {
                      errors.push({
                        path,
                        message: "missing required property '" + rk + "'",
                      })
                    }
                  _ => ()
                }
              }
            _ => ()
          }
          let known_props : Map[String, Bool] = Map([])
          match smap.get("properties") {
            Some(Object(props_map)) =>
              for pk, pschema in props_map {
                known_props[pk] = true
                match imap.get(pk) {
                  Some(val) =>
                    validate_node(
                      root,
                      pschema,
                      val,
                      path + "." + pk,
                      depth + 1,
                      errors,
                    )
                  None => ()
                }
              }
            _ => ()
          }
          let matched_by_pattern : Map[String, Bool] = Map([])
          match smap.get("patternProperties") {
            Some(Object(pat_map)) =>
              for pat, pschema in pat_map {
                match compile_regex(pat) {
                  Ok(re) =>
                    for ik, iv in imap {
                      if re.is_match(ik) {
                        matched_by_pattern[ik] = true
                        validate_node(
                          root,
                          pschema,
                          iv,
                          path + "." + ik,
                          depth + 1,
                          errors,
                        )
                      }
                    }
                  Err(e) =>
                    errors.push({
                      path,
                      message: "invalid patternProperties regex '" + pat + "': " + e,
                    })
                }
              }
            _ => ()
          }
          match smap.get("additionalProperties") {
            Some(add_schema) =>
              for ik, iv in imap {
                if !known_props.contains(ik) && !matched_by_pattern.contains(ik) {
                  match add_schema {
                    False =>
                      errors.push({
                        path: path + "." + ik,
                        message: "additional property '" + ik + "' is not allowed",
                      })
                    True => ()
                    _ =>
                      validate_node(
                        root,
                        add_schema,
                        iv,
                        path + "." + ik,
                        depth + 1,
                        errors,
                      )
                  }
                }
              }
            None => ()
          }
          match smap.get("propertyNames") {
            Some(pn_schema) =>
              for ik, _iv in imap {
                validate_node(
                  root,
                  pn_schema,
                  Json::string(ik),
                  path + ".<propertyName:" + ik + ">",
                  depth + 1,
                  errors,
                )
              }
            None => ()
          }
        }
        _ => ()
      }

      // 9. Composition: allOf, anyOf, oneOf, not
      match smap.get("allOf") {
        Some(Array(subs)) =>
          for sub in subs {
            validate_node(root, sub, instance, path, depth + 1, errors)
          }
        _ => ()
      }
      match smap.get("anyOf") {
        Some(Array(subs)) => {
          let mut any_ok = false
          for sub in subs {
            let sub_errs : Array[ValidationError] = []
            validate_node(root, sub, instance, path, depth + 1, sub_errs)
            if sub_errs.length() == 0 {
              any_ok = true
              break
            }
          }
          if !any_ok {
            errors.push({
              path,
              message: "value did not satisfy any subschema in anyOf",
            })
          }
        }
        _ => ()
      }
      match smap.get("oneOf") {
        Some(Array(subs)) => {
          let mut match_count = 0
          for sub in subs {
            let sub_errs : Array[ValidationError] = []
            validate_node(root, sub, instance, path, depth + 1, sub_errs)
            if sub_errs.length() == 0 {
              match_count = match_count + 1
            }
          }
          if match_count != 1 {
            errors.push({
              path,
              message: "value matched " + match_count.to_string() + " subschemas in oneOf (expected exactly 1)",
            })
          }
        }
        _ => ()
      }
      match smap.get("not") {
        Some(sub) => {
          let sub_errs : Array[ValidationError] = []
          validate_node(root, sub, instance, path, depth + 1, sub_errs)
          if sub_errs.length() == 0 {
            errors.push({
              path,
              message: "value must not satisfy 'not' subschema",
            })
          }
        }
        None => ()
      }

      // 10. Conditional: if / then / else
      match smap.get("if") {
        Some(if_schema) => {
          let cond_errs : Array[ValidationError] = []
          validate_node(root, if_schema, instance, path, depth + 1, cond_errs)
          if cond_errs.length() == 0 {
            match smap.get("then") {
              Some(then_schema) =>
                validate_node(root, then_schema, instance, path, depth + 1, errors)
              None => ()
            }
          } else {
            match smap.get("else") {
              Some(else_schema) =>
                validate_node(root, else_schema, instance, path, depth + 1, errors)
              None => ()
            }
          }
        }
        None => ()
      }
    }
    _ => errors.push({ path, message: "invalid schema value (not boolean or object)" })
  }
}

///| Validate a JSON instance against a Draft 2020-12 JSON Schema.
/// Returns an empty array if and only if the instance is valid.
pub fn validate_schema(schema : Json, instance : Json) -> Array[ValidationError] {
  let errors : Array[ValidationError] = []
  validate_node(schema, schema, instance, "$", 0, errors)
  errors
}

// ============================================================================
// Neo4j Ontology Graph Specification (OGS 1.1.0) semantic rules (rules.adoc)
// ============================================================================

///| OGS extensions.adoc: Custom data cannot contain null in maps or lists.
fn check_ogs_no_nulls(v : Json, path : String, errors : Array[String]) -> Unit {
  match v {
    Null => errors.push(path + ": null value forbidden inside OGS custom data")
    Object(map) =>
      for k, mv in map {
        check_ogs_no_nulls(mv, path + "." + k, errors)
      }
    Array(arr) =>
      for i = 0; i < arr.length(); i = i + 1 {
        check_ogs_no_nulls(arr[i], path + "[" + i.to_string() + "]", errors)
      }
    _ => ()
  }
}

///|
fn check_ogs_no_dup_strings(
  arr : Array[Json],
  path : String,
  errors : Array[String],
) -> Unit {
  let seen : Map[String, Bool] = Map([])
  for item in arr {
    match item {
      String(s) => {
        if seen.contains(s) {
          errors.push(path + ": duplicate entry '" + s + "'")
        }
        seen[s] = true
      }
      _ => ()
    }
  }
}

///|
fn check_ogs_property(
  prop_map : Map[String, Json],
  base_path : String,
  errors : Array[String],
) -> Unit {
  match prop_map.get("description") {
    Some(String(d)) if unicode_char_count(d) > 1024 =>
      errors.push(base_path + ".description exceeds 1024 chars")
    _ => ()
  }
  match prop_map.get("name") {
    Some(String(n)) if unicode_char_count(n) > 256 =>
      errors.push(base_path + ".name exceeds 256 chars")
    _ => ()
  }
  match prop_map.get("aliases") {
    Some(Array(al)) => check_ogs_no_dup_strings(al, base_path + ".aliases", errors)
    _ => ()
  }
  if prop_map.contains("pattern") && prop_map.contains("one_of") {
    errors.push(base_path + ": cannot set both pattern and one_of")
  }
  match prop_map.get("extensions") {
    Some(Object(ext)) =>
      match ext.get("custom") {
        Some(custom) => check_ogs_no_nulls(custom, base_path + ".extensions.custom", errors)
        None => ()
      }
    _ => ()
  }
}

///|
fn check_ogs_constraint(
  con_map : Map[String, Json],
  owner_props : Map[String, Json],
  base_path : String,
  errors : Array[String],
) -> Unit {
  match con_map.get("name") {
    Some(String(n)) if unicode_char_count(n) > 800 =>
      errors.push(base_path + ".name exceeds 800 chars")
    _ => ()
  }
  let cprops = match con_map.get("properties") {
    Some(Array(arr)) => arr
    _ => []
  }
  check_ogs_no_dup_strings(cprops, base_path + ".properties", errors)
  for p in cprops {
    match p {
      String(ps) =>
        if !owner_props.contains(ps) {
          errors.push(base_path + ": unknown property '" + ps + "'")
        }
      _ => ()
    }
  }
  match con_map.get("type") {
    Some(String(t)) if (t == "EXISTS" || t == "PROPERTY_TYPE") && cprops.length() != 1 =>
      errors.push(base_path + ": " + t + " must cover exactly 1 property")
    _ => ()
  }
  match con_map.get("extensions") {
    Some(Object(ext)) =>
      match ext.get("custom") {
        Some(custom) => check_ogs_no_nulls(custom, base_path + ".extensions.custom", errors)
        None => ()
      }
    _ => ()
  }
}

///| Enforce every semantic rule from neo4j/ontology-graph-spec rules.adoc and
/// MoonBit Agentic ontology invariants (forbidding unqualified PROVES/VERIFIES).
pub fn validate_ogs_rules(doc : Json) -> Array[String] {
  let errors : Array[String] = []
  let root = match doc {
    Object(m) => m
    _ => {
      errors.push("OGS document root must be an object")
      return errors
    }
  }

  match root.get("name") {
    Some(String(n)) if unicode_char_count(n) > 256 =>
      errors.push("model.name exceeds 256 chars")
    _ => ()
  }
  match root.get("description") {
    Some(String(d)) if unicode_char_count(d) > 65536 =>
      errors.push("model.description exceeds 65,536 chars")
    _ => ()
  }
  match root.get("extensions") {
    Some(Object(exts)) =>
      match exts.get("custom") {
        Some(custom) => check_ogs_no_nulls(custom, "extensions.custom", errors)
        None => ()
      }
    _ => ()
  }

  let nodes : Map[String, Json] = match root.get("nodes") {
    Some(Object(m)) => m
    _ => Map([])
  }
  let rels : Map[String, Json] = match root.get("relationships") {
    Some(Object(m)) => m
    _ => Map([])
  }

  for nid, node_json in nodes {
    let node = match node_json {
      Object(m) => m
      _ => continue
    }
    let nprefix = "nodes." + nid
    match node.get("description") {
      Some(String(d)) if unicode_char_count(d) > 1024 =>
        errors.push(nprefix + ".description exceeds 1024 chars")
      _ => ()
    }
    match node.get("aliases") {
      Some(Array(al)) => check_ogs_no_dup_strings(al, nprefix + ".aliases", errors)
      _ => ()
    }
    match node.get("labels") {
      Some(Object(lmap)) => {
        match lmap.get("implied") {
          Some(Array(imp)) =>
            check_ogs_no_dup_strings(imp, nprefix + ".labels.implied", errors)
          _ => ()
        }
        match lmap.get("optional") {
          Some(Array(opt)) =>
            check_ogs_no_dup_strings(opt, nprefix + ".labels.optional", errors)
          _ => ()
        }
        match lmap.get("extensions") {
          Some(Object(lext)) =>
            match lext.get("custom") {
              Some(custom) =>
                check_ogs_no_nulls(custom, nprefix + ".labels.extensions.custom", errors)
              None => ()
            }
          _ => ()
        }
      }
      _ => ()
    }

    let nprops : Map[String, Json] = match node.get("properties") {
      Some(Object(m)) => m
      _ => Map([])
    }
    for pid, prop_json in nprops {
      match prop_json {
        Object(pmap) =>
          check_ogs_property(pmap, nprefix + ".properties." + pid, errors)
        _ => ()
      }
    }

    match node.get("constraints") {
      Some(Object(cmap)) =>
        for cid, cjson in cmap {
          match cjson {
            Object(con_map) =>
              check_ogs_constraint(
                con_map,
                nprops,
                nprefix + ".constraints." + cid,
                errors,
              )
            _ => ()
          }
        }
      _ => ()
    }

    match node.get("extensions") {
      Some(Object(nexts)) => {
        match nexts.get("custom") {
          Some(custom) =>
            check_ogs_no_nulls(custom, nprefix + ".extensions.custom", errors)
          None => ()
        }
        match nexts.get("display") {
          Some(Object(dmap)) =>
            match dmap.get("custom") {
              Some(custom) =>
                check_ogs_no_nulls(custom, nprefix + ".extensions.display.custom", errors)
              None => ()
            }
          _ => ()
        }
        match nexts.get("indexes") {
          Some(Object(imap)) =>
            for idx_id, idx_json in imap {
              match idx_json {
                Object(idx) => {
                  let ipath = nprefix + ".extensions.indexes." + idx_id
                  match idx.get("name") {
                    Some(String(n)) if unicode_char_count(n) > 800 =>
                      errors.push(ipath + ".name exceeds 800 chars")
                    _ => ()
                  }
                  match idx.get("labels") {
                    Some(Array(lbls)) =>
                      check_ogs_no_dup_strings(lbls, ipath + ".labels", errors)
                    _ => ()
                  }
                  match idx.get("properties") {
                    Some(Array(iprops)) => {
                      check_ogs_no_dup_strings(iprops, ipath + ".properties", errors)
                      for p in iprops {
                        match p {
                          String(ps) =>
                            if !nprops.contains(ps) {
                              errors.push(ipath + ": unknown property '" + ps + "'")
                            }
                          _ => ()
                        }
                      }
                    }
                    _ => ()
                  }
                  match idx.get("options") {
                    Some(Object(opts)) =>
                      match (opts.get("type"), idx.get("type")) {
                        (Some(ot), Some(it)) =>
                          if !json_equal(ot, it) {
                            errors.push(ipath + ": options.type != index.type")
                          }
                        _ => errors.push(ipath + ": options.type != index.type")
                      }
                    _ => ()
                  }
                  match idx.get("custom") {
                    Some(custom) => check_ogs_no_nulls(custom, ipath + ".custom", errors)
                    None => ()
                  }
                }
                _ => ()
              }
            }
          _ => ()
        }
      }
      _ => ()
    }
  }

  for rid, rel_json in rels {
    let rel = match rel_json {
      Object(m) => m
      _ => continue
    }
    let rprefix = "relationships." + rid
    match rel.get("type") {
      Some(String(rt)) => {
        let lower_rt = rt.to_lower()
        if lower_rt == "proves" || lower_rt == "verifies" {
          errors.push(
            rprefix + ": unqualified '" + rt + "' relationship forbidden",
          )
        }
      }
      _ => ()
    }
    match rel.get("description") {
      Some(String(d)) if unicode_char_count(d) > 1024 =>
        errors.push(rprefix + ".description exceeds 1024 chars")
      _ => ()
    }
    match rel.get("aliases") {
      Some(Array(al)) => check_ogs_no_dup_strings(al, rprefix + ".aliases", errors)
      _ => ()
    }

    let ends = ["from", "to"]
    for end_name in ends {
      match rel.get(end_name) {
        Some(Object(end_map)) => {
          let epath = rprefix + "." + end_name
          match end_map.get("node") {
            Some(String(target_nid)) =>
              if !nodes.contains(target_nid) {
                errors.push(
                  epath + ".node '" + target_nid + "' not in nodes",
                )
              }
            _ => ()
          }
          let cnt : Double? = match end_map.get("count") {
            Some(Number(v, ..)) => Some(v)
            _ => None
          }
          let mn : Double? = match end_map.get("min_count") {
            Some(Number(v, ..)) => Some(v)
            _ => None
          }
          let mx : Double? = match end_map.get("max_count") {
            Some(Number(v, ..)) => Some(v)
            _ => None
          }
          match cnt {
            Some(c) => {
              if mn is Some(_) || mx is Some(_) {
                errors.push(epath + ": cannot set count with min_count/max_count")
              }
              if c < 0.0 {
                errors.push(epath + ".count must not be negative")
              }
            }
            None => ()
          }
          match mn {
            Some(v) if v < 0.0 => errors.push(epath + ".min_count must not be negative")
            _ => ()
          }
          match mx {
            Some(v) if v < 0.0 => errors.push(epath + ".max_count must not be negative")
            _ => ()
          }
          match (mn, mx) {
            (Some(lo), Some(hi)) if lo > hi =>
              errors.push(epath + ": min_count > max_count")
            _ => ()
          }
        }
        _ => ()
      }
    }

    let rprops : Map[String, Json] = match rel.get("properties") {
      Some(Object(m)) => m
      _ => Map([])
    }
    for pid, prop_json in rprops {
      match prop_json {
        Object(pmap) =>
          check_ogs_property(pmap, rprefix + ".properties." + pid, errors)
        _ => ()
      }
    }

    match rel.get("constraints") {
      Some(Object(cmap)) =>
        for cid, cjson in cmap {
          match cjson {
            Object(con_map) =>
              check_ogs_constraint(
                con_map,
                rprops,
                rprefix + ".constraints." + cid,
                errors,
              )
            _ => ()
          }
        }
      _ => ()
    }

    match rel.get("extensions") {
      Some(Object(rexts)) => {
        match rexts.get("custom") {
          Some(custom) =>
            check_ogs_no_nulls(custom, rprefix + ".extensions.custom", errors)
          None => ()
        }
        match rexts.get("indexes") {
          Some(Object(imap)) =>
            for idx_id, idx_json in imap {
              match idx_json {
                Object(idx) => {
                  let ipath = rprefix + ".extensions.indexes." + idx_id
                  match idx.get("name") {
                    Some(String(n)) if unicode_char_count(n) > 800 =>
                      errors.push(ipath + ".name exceeds 800 chars")
                    _ => ()
                  }
                  match idx.get("properties") {
                    Some(Array(iprops)) => {
                      check_ogs_no_dup_strings(iprops, ipath + ".properties", errors)
                      for p in iprops {
                        match p {
                          String(ps) =>
                            if !rprops.contains(ps) {
                              errors.push(ipath + ": unknown property '" + ps + "'")
                            }
                          _ => ()
                        }
                      }
                    }
                    _ => ()
                  }
                  match idx.get("options") {
                    Some(Object(opts)) =>
                      match (opts.get("type"), idx.get("type")) {
                        (Some(ot), Some(it)) =>
                          if !json_equal(ot, it) {
                            errors.push(ipath + ": options.type != index.type")
                          }
                        _ => errors.push(ipath + ": options.type != index.type")
                      }
                    _ => ()
                  }
                  match idx.get("custom") {
                    Some(custom) => check_ogs_no_nulls(custom, ipath + ".custom", errors)
                    None => ()
                  }
                }
                _ => ()
              }
            }
          _ => ()
        }
      }
      _ => ()
    }
  }

  errors
}
