///| Cross-target (native, wasm, js) unit tests for `libs/toolchain/cmd` helpers.

///|
test "path_join and path_parent normalize POSIX paths" {
  assert_eq(path_join("/repo/libs", "toolchain"), "/repo/libs/toolchain")
  assert_eq(path_join("/repo/libs/", "toolchain"), "/repo/libs/toolchain")
  assert_eq(path_join(".", "lock.mbt"), "lock.mbt")
  assert_eq(path_parent("/repo/libs/toolchain"), "/repo/libs")
  assert_eq(path_parent("/repo/"), "/")
  assert_eq(path_parent("lock.mbt"), "")
}

///|
test "build_ide_args adds --json only for JSON-capable moon ide subcommands" {
  let peek = build_ide_args(
    "peek-def",
    ["foo"],
    [],
    false,
    false,
    true,
    None,
  )
  assert_eq(peek, ["ide", "peek-def", "foo", "--json", "--no-check"])
  let ren = build_ide_args(
    "rename",
    ["old", "new"],
    [],
    false,
    false,
    true,
    None,
  )
  assert_eq(ren, ["ide", "rename", "old", "new", "--no-check"])
  let hov = build_ide_args(
    "hover",
    [],
    ["./lock.mbt:10:4"],
    false,
    false,
    true,
    Some("native"),
  )
  assert_eq(hov, [
    "ide", "hover", "--loc", "./lock.mbt:10:4", "--json", "--no-check", "--target",
    "native",
  ])
}

///|
test "parse_ide_to_json renders structured outline and prove status JSON" {
  let out_json = parse_ide_to_json(
    "outline",
    ["./lock.mbt"],
    "L45 | pub fn canonical_toolchain_digest(lock_text : String) -> String\n",
  )
  assert_true(out_json.contains("canonical_toolchain_digest"))
  assert_true(out_json.contains("\"line\":45"))
  let (st, det) = prove_status_strings(MissingSolver("no solver"))
  assert_eq(st, "tool-error")
  assert_eq(det, "missing_solver")
}
