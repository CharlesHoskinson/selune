///|
/// Deterministic command invocation specification for host runners.
#derive(Debug, Eq)
pub(all) struct CommandSpec {
  program : String
  args : Array[String]
  cwd : String?
  env : Array[(String, String)]
}

///|
/// Reproducible locale and timezone environment variables required by M0.
pub fn reproducible_env(moon_bin_path? : String) -> Array[(String, String)] {
  let env : Array[(String, String)] = [
    ("LC_ALL", "C"),
    ("TZ", "UTC"),
    ("NO_COLOR", "1"),
  ]
  match moon_bin_path {
    Some(p) => env.push(("MOON_BIN_DIR", p))
    None => ()
  }
  env
}

///|
fn make_moon_cmd(args : Array[String], cwd? : String) -> CommandSpec {
  { program: "moon", args, cwd, env: reproducible_env(), }
}

///|
/// Build a deterministic `moon check` invocation.
pub fn cmd_check(
  cwd? : String,
  target_dir? : String,
  frozen~ : Bool = false,
  deny_warn~ : Bool = false,
  output_json~ : Bool = true,
  target? : String,
  path? : String,
) -> CommandSpec {
  let args : Array[String] = ["check"]
  if frozen {
    args.push("--frozen")
  }
  if deny_warn {
    args.push("--deny-warn")
  }
  if output_json {
    args.push("--output-json")
  }
  match target {
    Some(t) => {
      args.push("--target")
      args.push(t)
    }
    None => ()
  }
  match target_dir {
    Some(td) => {
      args.push("--target-dir")
      args.push(td)
    }
    None => ()
  }
  match path {
    Some(p) => args.push(p)
    None => ()
  }
  make_moon_cmd(args, cwd?)
}

///|
/// Build a deterministic `moon test` invocation.
pub fn cmd_test(
  cwd? : String,
  target_dir? : String,
  frozen~ : Bool = false,
  test_failure_json~ : Bool = true,
  outline~ : Bool = false,
  filter? : String,
  target? : String,
  path? : String,
) -> CommandSpec {
  let args : Array[String] = ["test"]
  if frozen {
    args.push("--frozen")
  }
  if test_failure_json {
    args.push("--test-failure-json")
  }
  if outline {
    args.push("--outline")
  }
  match filter {
    Some(f) => {
      args.push("-f")
      args.push(f)
    }
    None => ()
  }
  match target {
    Some(t) => {
      args.push("--target")
      args.push(t)
    }
    None => ()
  }
  match target_dir {
    Some(td) => {
      args.push("--target-dir")
      args.push(td)
    }
    None => ()
  }
  match path {
    Some(p) => args.push(p)
    None => ()
  }
  make_moon_cmd(args, cwd?)
}

///|
/// Build a deterministic `moon info` invocation.
pub fn cmd_info(
  cwd? : String,
  target_dir? : String,
  frozen~ : Bool = false,
  target? : String,
  pkg? : String,
  path? : String,
) -> CommandSpec {
  let args : Array[String] = ["info"]
  if frozen {
    args.push("--frozen")
  }
  match target {
    Some(t) => {
      args.push("--target")
      args.push(t)
    }
    None => ()
  }
  match pkg {
    Some(p) => {
      args.push("-p")
      args.push(p)
    }
    None => ()
  }
  match target_dir {
    Some(td) => {
      args.push("--target-dir")
      args.push(td)
    }
    None => ()
  }
  match path {
    Some(p) => args.push(p)
    None => ()
  }
  make_moon_cmd(args, cwd?)
}

///|
/// Build a deterministic `moon prove` invocation.
pub fn cmd_prove(
  cwd? : String,
  target_dir? : String,
  frozen~ : Bool = false,
  output_json~ : Bool = true,
  why3_config? : String,
  path? : String,
) -> CommandSpec {
  let args : Array[String] = ["prove"]
  if frozen {
    args.push("--frozen")
  }
  if output_json {
    args.push("--output-json")
  }
  match why3_config {
    Some(cfg) => {
      args.push("--why3-config")
      args.push(cfg)
    }
    None => ()
  }
  match target_dir {
    Some(td) => {
      args.push("--target-dir")
      args.push(td)
    }
    None => ()
  }
  match path {
    Some(p) => args.push(p)
    None => ()
  }
  make_moon_cmd(args, cwd?)
}

///|
fn push_ide_common(
  args : Array[String],
  no_check : Bool,
  target : String?,
) -> Unit {
  if no_check {
    args.push("--no-check")
  }
  match target {
    Some(t) => {
      args.push("--target")
      args.push(t)
    }
    None => ()
  }
}

///|
/// Build `moon ide peek-def` invocation.
pub fn cmd_ide_peek_def(
  cwd? : String,
  symbol? : String,
  loc? : String,
  json~ : Bool = true,
  no_check~ : Bool = false,
  target? : String,
) -> CommandSpec {
  let args : Array[String] = ["ide", "peek-def"]
  match symbol {
    Some(s) => args.push(s)
    None => ()
  }
  match loc {
    Some(l) => {
      args.push("--loc")
      args.push(l)
    }
    None => ()
  }
  if json {
    args.push("--json")
  }
  push_ide_common(args, no_check, target)
  make_moon_cmd(args, cwd?)
}

///|
/// Build `moon ide find-references` invocation.
pub fn cmd_ide_find_references(
  cwd? : String,
  symbol? : String,
  loc? : String,
  include_definition~ : Bool = false,
  json~ : Bool = true,
  no_check~ : Bool = false,
  target? : String,
) -> CommandSpec {
  let args : Array[String] = ["ide", "find-references"]
  match symbol {
    Some(s) => args.push(s)
    None => ()
  }
  match loc {
    Some(l) => {
      args.push("--loc")
      args.push(l)
    }
    None => ()
  }
  if include_definition {
    args.push("--include-definition")
  }
  if json {
    args.push("--json")
  }
  push_ide_common(args, no_check, target)
  make_moon_cmd(args, cwd?)
}

///|
/// Build `moon ide rename` invocation.
pub fn cmd_ide_rename(
  symbol : String,
  new_name : String,
  cwd? : String,
  loc? : String,
  apply~ : Bool = false,
  no_check~ : Bool = false,
  target? : String,
) -> CommandSpec {
  let args : Array[String] = ["ide", "rename", symbol, new_name]
  match loc {
    Some(l) => {
      args.push("--loc")
      args.push(l)
    }
    None => ()
  }
  if apply {
    args.push("--apply")
  }
  push_ide_common(args, no_check, target)
  make_moon_cmd(args, cwd?)
}

///|
/// Build `moon ide hover` invocation (supports batch `--loc` entries).
pub fn cmd_ide_hover(
  locs : Array[String],
  cwd? : String,
  token? : String,
  json~ : Bool = true,
  no_check~ : Bool = false,
  target? : String,
) -> CommandSpec {
  let args : Array[String] = ["ide", "hover"]
  match token {
    Some(tok) => args.push(tok)
    None => ()
  }
  for loc in locs {
    args.push("--loc")
    args.push(loc)
  }
  if json {
    args.push("--json")
  }
  push_ide_common(args, no_check, target)
  make_moon_cmd(args, cwd?)
}

///|
/// Build `moon ide outline` invocation.
pub fn cmd_ide_outline(
  path : String,
  cwd? : String,
  no_check~ : Bool = false,
  target? : String,
) -> CommandSpec {
  let args : Array[String] = ["ide", "outline", path]
  push_ide_common(args, no_check, target)
  make_moon_cmd(args, cwd?)
}

///|
/// Build `moon ide analyze` invocation.
pub fn cmd_ide_analyze(
  package_dirs~ : Array[String] = [],
  cwd? : String,
  no_check~ : Bool = false,
  target? : String,
) -> CommandSpec {
  let args : Array[String] = ["ide", "analyze"]
  for d in package_dirs {
    args.push(d)
  }
  push_ide_common(args, no_check, target)
  make_moon_cmd(args, cwd?)
}

///|
/// Build `moon ide doc` invocation.
pub fn cmd_ide_doc(
  query : String,
  cwd? : String,
  no_registry~ : Bool = false,
  no_check~ : Bool = false,
  target? : String,
) -> CommandSpec {
  let args : Array[String] = ["ide", "doc", query]
  if no_registry {
    args.push("--no-registry")
  }
  push_ide_common(args, no_check, target)
  make_moon_cmd(args, cwd?)
}

///|
/// Build `moon ide workspace-symbols` invocation.
pub fn cmd_ide_workspace_symbols(
  query : String,
  cwd? : String,
  json~ : Bool = true,
  no_check~ : Bool = false,
  target? : String,
) -> CommandSpec {
  let args : Array[String] = ["ide", "workspace-symbols", query]
  if json {
    args.push("--json")
  }
  push_ide_common(args, no_check, target)
  make_moon_cmd(args, cwd?)
}

///|
/// Build `moon ide codelens` invocation (always outputs JSON).
pub fn cmd_ide_codelens(
  file : String,
  cwd? : String,
  no_check~ : Bool = false,
  target? : String,
) -> CommandSpec {
  let args : Array[String] = ["ide", "codelens", file, "--json"]
  push_ide_common(args, no_check, target)
  make_moon_cmd(args, cwd?)
}

///|
/// Build `moon ide gen-symbols` invocation (module-only).
pub fn cmd_ide_gen_symbols(
  cwd? : String,
  no_check~ : Bool = false,
  target? : String,
) -> CommandSpec {
  let args : Array[String] = ["ide", "gen-symbols"]
  push_ide_common(args, no_check, target)
  make_moon_cmd(args, cwd?)
}
