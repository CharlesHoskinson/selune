///| Native MoonBit 1.0 RC1 CLI for SeluneCraft v2 audio validation & generation.

///|
fn print_usage() -> Unit {
  println("selunecraft-tools — SeluneCraft v2 native audio cue-sheet CLI")
  println("Usage:")
  println("  selunecraft-tools validate <sheet_path> [--manifest <manifest_path>]")
  println(
    "  selunecraft-tools validate-album <album_sheet_path> [--manifest <manifest_path>]",
  )
  println(
    "  selunecraft-tools generate [--cue-sheet <path>] [--out-dir <path>] [--only <cue_id>] [--force] [--delete-runtime-key]",
  )
}

///|
fn main {
  let args = @env.args()
  if args.length() < 2 {
    print_usage()
    @env.exit(2)
  }
  let code = match args[1] {
    "validate" => cmd_validate(args)
    "validate-album" => cmd_validate_album(args)
    "generate" => cmd_generate(args)
    "--help" | "-h" | "help" => {
      print_usage()
      0
    }
    other => {
      println("error: unknown subcommand '" + other + "'")
      print_usage()
      2
    }
  }
  if code != 0 {
    @env.exit(code)
  }
}
