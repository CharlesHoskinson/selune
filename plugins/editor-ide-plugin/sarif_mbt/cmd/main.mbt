///| Pure MoonBit SARIF 2.1.0 bridge CLI (`hoskinson/agentic_sarif/cmd`).
///
/// Usage:
///   sarif-bridge [--input PATH] [--repo DIR] [--out PATH] [--tool-version VER]

///|
fn path_join(base : String, name : String) -> String {
  if base.is_empty() || base == "." {
    name
  } else if base.has_suffix("/") {
    base + name
  } else {
    base + "/" + name
  }
}

///|
fn path_dirname(p : String) -> String {
  let mut last_slash = -1
  for i = 0; i < p.length(); i = i + 1 {
    if p[i].to_int() == 47 {
      last_slash = i
    }
  }
  if last_slash < 0 {
    "."
  } else if last_slash == 0 {
    "/"
  } else {
    p[0:last_slash].to_owned()
  }
}

///|
fn print_usage() -> Unit {
  println(
    "Usage: sarif-bridge [--input PATH] [--repo DIR] [--out PATH] [--tool-version VER]",
  )
}

///|
fn main {
  let args = @env.args()
  let mut input_opt : String? = None
  let mut repo_opt : String? = None
  let mut out_opt : String? = None
  let mut tool_version = "1.0.0"

  let mut i = 1
  while i < args.length() {
    let a = args[i]
    if a == "--input" && i + 1 < args.length() {
      input_opt = Some(args[i + 1])
      i = i + 2
    } else if a == "--repo" && i + 1 < args.length() {
      repo_opt = Some(args[i + 1])
      i = i + 2
    } else if a == "--out" && i + 1 < args.length() {
      out_opt = Some(args[i + 1])
      i = i + 2
    } else if a == "--tool-version" && i + 1 < args.length() {
      tool_version = args[i + 1]
      i = i + 2
    } else if a == "-h" || a == "--help" {
      print_usage()
      @env.exit(0)
    } else {
      i = i + 1
    }
  }

  let raw_text = match input_opt {
    Some(p) =>
      @fs.read_file_to_string(p) catch {
        _ => {
          println("ERROR: unable to read input file: " + p)
          @env.exit(1)
          ""
        }
      }
    None =>
      match repo_opt {
        Some(repo_dir) => {
          let ev_file = path_join(repo_dir, ".agentic/evidence.json")
          if @fs.path_exists(ev_file) {
            @fs.read_file_to_string(ev_file) catch { _ => "[]" }
          } else {
            "[]"
          }
        }
        None => io_read_stdin_if_piped()
      }
  }

  let rendered = match
    @sarif.convert_evidence_text_to_sarif(raw_text, tool_version~) {
    Ok(s) => s
    Err(msg) => {
      println("ERROR: " + msg)
      @env.exit(1)
      ""
    }
  }

  match out_opt {
    Some(out_path) => {
      io_mkdir_p(path_dirname(out_path))
      @fs.write_string_to_file(out_path, rendered) catch {
        _ => {
          println("ERROR: unable to write SARIF file: " + out_path)
          @env.exit(1)
        }
      }
    }
    None => io_write_stdout(rendered, @utf8.encode(rendered))
  }
}
