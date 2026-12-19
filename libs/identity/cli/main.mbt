///| Native/Wasm/JS CLI runner for `hoskinson/agentic_identity`.
/// Subcommands:
///   toolchain-digest <toolchain.lock>
///   pkg-interface-digest <pkg.generated.mbti>
///   interface-digest <mbti_entry> [--coherence <impl1> ...]
///   body-digest <source_file>
///   verify-corpus <m1_mutation_corpus.json>
///   ears-digest <statement>
///   drwatt-slug <heading>
///   emit-ears-vectors
///   verify-ears-vectors <ears_digest_vectors.json>

///|
fn j_obj(j : Json) -> Map[String, Json] {
  match j {
    Object(m) => m
    _ => abort("expected JSON object")
  }
}

///|
fn j_str(m : Map[String, Json], key : String, default_val : String) -> String {
  match m.get(key) {
    Some(String(s)) => s
    _ => default_val
  }
}

///|
fn j_bool(m : Map[String, Json], key : String) -> Bool {
  match m.get(key) {
    Some(True) => true
    Some(False) => false
    _ => abort("expected JSON bool for " + key)
  }
}

///|
fn j_str_arr(
  m : Map[String, Json],
  key : String,
  fallback : Array[String],
) -> Array[String] {
  match m.get(key) {
    Some(Array(xs)) => {
      let out : Array[String] = []
      for x in xs {
        match x {
          String(s) => out.push(s)
          _ => ()
        }
      }
      out
    }
    _ => fallback
  }
}

///|
fn j_str_map(
  m : Map[String, Json],
  key : String,
  fallback : Map[String, String],
) -> Map[String, String] {
  match m.get(key) {
    Some(Object(obj)) => {
      let out : Map[String, String] = Map([])
      obj.each(fn(k, v) {
        match v {
          String(s) => out.set(k, s)
          _ => ()
        }
      })
      out
    }
    _ => fallback
  }
}

///|
fn verify_corpus_file(path : String) -> Unit {
  let raw = @fs.read_file_to_string(path) catch {
    _ => {
      println("ERROR reading corpus: " + path)
      abort("io error")
    }
  }
  let root = @json.parse(raw) catch {
    err => {
      println("ERROR parsing corpus JSON: " + err.to_string())
      abort("json error")
    }
  }
  let rm = j_obj(root)
  let base_m = j_obj(rm.get("baseline").unwrap())
  let base_target = j_str(base_m, "build_target", "native")
  let base_flags = j_str_arr(base_m, "feature_flags", [])
  let base_imports = j_str_map(base_m, "imported_versions", Map([]))
  let base_foreign = j_str_arr(base_m, "foreign_names", [])
  let base_ext_keys = j_str_arr(base_m, "external_keys", [])
  let base_derives = j_str(base_m, "expanded_derives", "")
  let base_coh = j_str_arr(base_m, "trait_coherence_set", [])
  let base_mbti = j_str(base_m, "mbti_entry", "")
  let base_src = j_str(base_m, "source", "")

  let base_ctx : @id.BodyContext = {
    kind: "fn",
    nominal_types: ["Claims", "Token"],
    imported_versions: base_imports,
    foreign_names: base_foreign,
    external_keys: base_ext_keys,
    build_target: base_target,
    feature_flags: base_flags,
    expanded_derives: base_derives,
  }
  let base_if = @id.compute_interface_digest(
    base_mbti,
    trait_coherence_set=base_coh,
  )
  let base_body = @id.compute_body_digest(base_src, ctx=base_ctx)

  let cases = match rm.get("cases") {
    Some(Array(xs)) => xs
    _ => abort("missing cases array")
  }

  let mut total = 0
  let mut passed = 0
  let mut failed = 0
  let failures : Array[String] = []

  for item in cases {
    total = total + 1
    let cm = j_obj(item)
    let cid = j_str(cm, "id", "unknown")
    let exp_if = j_bool(cm, "expect_interface_changed")
    let exp_body = j_bool(cm, "expect_body_changed")

    let ref_if = match cm.get("base_mbti_override") {
      Some(String(ov)) =>
        @id.compute_interface_digest(ov, trait_coherence_set=base_coh)
      _ => base_if
    }
    let ref_body = match cm.get("base_source_override") {
      Some(String(ov)) => @id.compute_body_digest(ov, ctx=base_ctx)
      _ => base_body
    }
    let mut_mbti = j_str(cm, "mbti_entry", base_mbti)
    let mut_coh = j_str_arr(cm, "trait_coherence_set", base_coh)
    let mut_src = j_str(cm, "source", base_src)
    let mut_ctx : @id.BodyContext = {
      kind: "fn",
      nominal_types: ["Claims", "Token"],
      imported_versions: j_str_map(cm, "imported_versions", base_imports),
      foreign_names: j_str_arr(cm, "foreign_names", base_foreign),
      external_keys: j_str_arr(cm, "external_keys", base_ext_keys),
      build_target: j_str(cm, "build_target", base_target),
      feature_flags: j_str_arr(cm, "feature_flags", base_flags),
      expanded_derives: j_str(cm, "expanded_derives", base_derives),
    }

    let got_if = @id.compute_interface_digest(
      mut_mbti,
      trait_coherence_set=mut_coh,
    )
    let got_body = @id.compute_body_digest(mut_src, ctx=mut_ctx)

    let if_changed = got_if != ref_if
    let body_changed = got_body != ref_body

    if if_changed == exp_if && body_changed == exp_body {
      passed = passed + 1
    } else {
      failed = failed + 1
      failures.push(
        cid +
        " (if_changed=" +
        if_changed.to_string() +
        " exp=" +
        exp_if.to_string() +
        ", body_changed=" +
        body_changed.to_string() +
        " exp=" +
        exp_body.to_string() +
        ")",
      )
    }
  }

  println(
    "{\"status\":\"" +
    (if failed == 0 { "M1_GATE_PASS" } else { "M1_GATE_FAIL" }) +
    "\",\"total\":" +
    total.to_string() +
    ",\"passed\":" +
    passed.to_string() +
    ",\"failed\":" +
    failed.to_string() +
    ",\"baseline_interface\":\"" +
    base_if.to_string() +
    "\",\"baseline_body\":\"" +
    base_body.to_string() +
    "\"}",
  )
  if failed > 0 {
    for f in failures {
      println("FAIL: " + f)
    }
    abort("M1 corpus gate failed")
  }
}

///|
fn parse_interface_digest_args(
  args : Array[String],
) -> Result[(String, Array[String]), String] {
  if args.length() < 3 {
    return Err(
      "Usage: identity-cli interface-digest <mbti_entry> [--coherence <impl1> ...]",
    )
  }
  let mbti_entry = args[2]
  if mbti_entry == "--coherence" {
    return Err("missing <mbti_entry> before --coherence")
  }
  let coherence : Array[String] = []
  let mut in_coherence = false
  let mut seen_coherence = false
  let mut i = 3
  while i < args.length() {
    let a = args[i]
    if a == "--coherence" {
      in_coherence = true
      seen_coherence = true
    } else if in_coherence {
      coherence.push(a)
    } else {
      return Err("unexpected argument for interface-digest: " + a)
    }
    i += 1
  }
  if seen_coherence && coherence.is_empty() {
    return Err("missing coherence impl after --coherence")
  }
  Ok((mbti_entry, coherence))
}

///|
fn compute_interface_digest_cli(args : Array[String]) -> Result[String, String] {
  match parse_interface_digest_args(args) {
    Err(msg) => Err(msg)
    Ok((mbti_entry, coherence)) =>
      Ok(
        @id.compute_interface_digest(mbti_entry, trait_coherence_set=coherence).to_string(),
      )
  }
}

///|
fn verify_ears_vectors_file(path : String) -> Result[Int, String] {
  let raw = @fs.read_file_to_string(path) catch {
    _ => return Err("io error reading " + path)
  }
  let parsed = match @id.parse_conformance_vectors_json(raw) {
    Ok(vs) => vs
    Err(e) => return Err("parse error: " + e.to_string())
  }
  match @id.verify_conformance_vectors(parsed) {
    Ok(n) => Ok(n)
    Err(errs) => Err("verification failed: " + errs.join("; "))
  }
}

///|
fn main {
  let args = @env.args()
  if args.length() >= 2 && args[1] == "emit-ears-vectors" {
    let j = @id.published_conformance_vectors_json()
    let trimmed = if j.has_suffix("\n") {
      j[0:j.length() - 1].to_owned()
    } else {
      j
    }
    println(trimmed)
    return
  }
  if args.length() < 3 {
    println(
      "Usage: identity-cli <toolchain-digest|pkg-interface-digest|interface-digest|body-digest|verify-corpus|ears-digest|drwatt-slug|emit-ears-vectors|verify-ears-vectors> [arg] [--coherence <impl1> ...]",
    )
    return
  }
  let cmd = args[1]
  let target = args[2]
  match cmd {
    "toolchain-digest" => {
      let data = @fs.read_file_to_string(target) catch {
        _ => abort("io error reading " + target)
      }
      println(@id.compute_toolchain_digest(data).to_string())
    }
    "pkg-interface-digest" => {
      let data = @fs.read_file_to_string(target) catch {
        _ => abort("io error reading " + target)
      }
      println(@id.compute_package_interface_digest(data).to_string())
    }
    "interface-digest" =>
      match compute_interface_digest_cli(args) {
        Ok(digest) => println(digest)
        Err(msg) => abort(msg)
      }
    "body-digest" => {
      let data = @fs.read_file_to_string(target) catch {
        _ => abort("io error reading " + target)
      }
      println(@id.compute_body_digest(data).to_string())
    }
    "verify-corpus" => verify_corpus_file(target)
    "ears-digest" =>
      println(@id.compute_ears_statement_digest(target).to_string())
    "drwatt-slug" => println(@id.compute_drwatt_slug(target))
    "verify-ears-vectors" =>
      match verify_ears_vectors_file(target) {
        Ok(count) =>
          println(
            "{\"status\":\"EARS_VECTORS_PASS\",\"verified\":" +
            count.to_string() +
            "}",
          )
        Err(msg) => abort(msg)
      }
    _ => abort("unknown command: " + cmd)
  }
}
