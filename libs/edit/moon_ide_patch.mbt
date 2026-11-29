///|
/// Parsed file edit emitted by `moon ide rename` preview (`*** Begin Patch` format).
#derive(Eq, @debug.Debug)
pub(all) struct MoonIdePatchLine {
  kind : Char // ' ', '-', '+'
  text : String
}

///|
#derive(Eq, @debug.Debug)
pub(all) struct MoonIdeFilePatch {
  path : FileId
  lines : Array[MoonIdePatchLine]
  removed_count : Int
  added_count : Int
}

///|
/// Builds exact CLI argv for `moon ide rename` matching MoonBit 1.0 RC1.
pub fn build_moon_ide_rename_args(
  sym : SymbolHandle,
  new_name : String,
  apply? : Bool = false,
  no_check? : Bool = false,
) -> Array[String] {
  let args : Array[String] = ["ide", "rename", sym.name, new_name]
  match sym.loc {
    Some(loc) => {
      let loc_str = if loc.line > 0 && loc.col > 0 {
        loc.file + ":" + loc.line.to_string() + ":" + loc.col.to_string()
      } else if loc.line > 0 {
        loc.file + ":" + loc.line.to_string()
      } else {
        loc.file
      }
      args.push("--loc")
      args.push(loc_str)
    }
    None =>
      if sym.file != "" {
        args.push("--loc")
        args.push(sym.file)
      }
  }
  if no_check {
    args.push("--no-check")
  }
  if apply {
    args.push("--apply")
  }
  args
}

///|
/// Parses `moon ide rename` preview output (`*** Begin Patch` ... `*** End Patch`).
pub fn parse_moon_ide_patch(
  output : String,
) -> Result[Array[MoonIdeFilePatch], EditError] {
  let raw_lines : Array[String] = output.split("\n").map(fn(v) { v.to_owned() }).collect()
  let mut in_patch = false
  let mut saw_end = false
  let patches : Array[MoonIdeFilePatch] = []
  let mut current_path : String? = None
  let mut current_lines : Array[MoonIdePatchLine] = []
  let mut rem_count = 0
  let mut add_count = 0

  fn flush_current() -> Unit {
    match current_path {
      Some(p) => {
        patches.push({
          path: p,
          lines: current_lines,
          removed_count: rem_count,
          added_count: add_count,
        })
        current_path = None
        current_lines = []
        rem_count = 0
        add_count = 0
      }
      None => ()
    }
  }

  for line in raw_lines {
    if line == "*** Begin Patch" {
      in_patch = true
      continue
    }
    if line == "*** End Patch" {
      flush_current()
      saw_end = true
      in_patch = false
      continue
    }
    if !in_patch {
      continue
    }
    if line.has_prefix("*** Update File: ") {
      flush_current()
      current_path = Some(line.clamped_view(start=17).trim().to_owned())
      continue
    }
    if line.has_prefix("@@") {
      continue
    }
    if current_path is Some(_) {
      let chars = line.to_array()
      if !chars.is_empty() {
        let prefix = chars[0]
        let rest = if chars.length() > 1 {
          slice_chars(chars, 1, chars.length())
        } else {
          ""
        }
        if prefix == '-' {
          rem_count = rem_count + 1
          current_lines.push({ kind: '-', text: rest })
        } else if prefix == '+' {
          add_count = add_count + 1
          current_lines.push({ kind: '+', text: rest })
        } else if prefix == ' ' {
          current_lines.push({ kind: ' ', text: rest })
        }
      }
    }
  }

  if !saw_end {
    return Err({
      code: "EDIT008",
      message: "moon ide rename output missing '*** End Patch' sentinel",
      expected: Some("*** Begin Patch ... *** End Patch"),
      actual: Some(output),
      logical: None,
    })
  }
  Ok(patches)
}
