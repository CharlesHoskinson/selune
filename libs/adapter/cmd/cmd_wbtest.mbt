///| Whitebox tests for CLI argument and path helpers in hoskinson/agentic_adapter/cmd.

///|
test "join_path joins directories cleanly without duplicate slashes" {
  assert_eq(join_path("plugins", "moonbit.adapter.json"), "plugins/moonbit.adapter.json")
  assert_eq(join_path("plugins/", "rust.adapter.json"), "plugins/rust.adapter.json")
  assert_eq(join_path(".", "go.adapter.json"), "go.adapter.json")
}

///|
test "is_adapter_json_filename matches only *.adapter.json" {
  assert_true(is_adapter_json_filename("moonbit.adapter.json"))
  assert_true(is_adapter_json_filename("threejs-r170.adapter.json"))
  assert_false(is_adapter_json_filename("README.md"))
  assert_false(is_adapter_json_filename("package.json"))
}

///|
test "positional_args and has_flag parse CLI flags cleanly" {
  let argv = ["adapter", "resolve-ext", "plugins", ".rs", "--json"]
  assert_true(has_flag(argv, "--json"))
  assert_false(has_flag(argv, "--quiet"))
  let pos = positional_args(argv, 2)
  assert_eq(pos.length(), 2)
  assert_eq(pos[0], "plugins")
  assert_eq(pos[1], ".rs")
}
