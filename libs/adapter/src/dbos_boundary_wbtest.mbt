///| Tests for Q06-08 DBOS adapter packaging boundary validator in `libs/adapter/src`.

///|
test "q06_08_dbos_packaging_boundary_accepts_in_tree_and_rejects_core_coupling_or_external" {
  let good_mod =
    #|name = "hoskinson/silverfire_dbos_adapter"
    #|version = "0.1.0"
    #|license = "Apache-2.0"
  let clean_core : Array[(String, String)] = [
    ("libs/evidence/moon.mod", "name = \"hoskinson/agentic_evidence\"\n"),
    ("libs/coordinator/moon.mod", "name = \"hoskinson/selune_coordinator\"\n"),
    ("libs/runtime/moon.mod", "name = \"hoskinson/agentic_runtime\"\n"),
    ("libs/mars/moon.mod", "name = \"hoskinson/agentic_mars\"\n"),
  ]

  // Acceptance: in-tree under libs/adapter/dbos outside core, zero core DBOS imports
  let ok_rep = verify_dbos_packaging_boundary(
    CANONICAL_DBOS_ADAPTER_REL_PATH,
    good_mod,
    clean_core,
  )
  assert_true(ok_rep.ok)
  assert_eq(ok_rep.violations.length(), 0)

  // Negative 1: core library embedding DBOS adapter import or runtime type rejected
  let coupled_core : Array[(String, String)] = [
    (
      "libs/evidence/moon.mod",
      "import { \"hoskinson/silverfire_dbos_adapter@0.1.0\" }\n",
    ),
    (
      "libs/runtime/replay_verifier.mbt",
      "pub struct Bad { adapter : DbosReplayAdapter }\n",
    ),
  ]
  let bad_core = verify_dbos_packaging_boundary(
    CANONICAL_DBOS_ADAPTER_REL_PATH,
    good_mod,
    coupled_core,
  )
  assert_false(bad_core.ok)
  assert_eq(bad_core.violations.length(), 2)

  // Negative 2: moving DBOS adapter outside Selune libs/ rejected
  let bad_ext = verify_dbos_packaging_boundary(
    "https://github.com/example/external-dbos-adapter",
    good_mod,
    clean_core,
  )
  assert_false(bad_ext.ok)

  // Negative 3: placing DBOS adapter inside core libs/evidence rejected
  let bad_in_core = verify_dbos_packaging_boundary(
    "libs/evidence/dbos",
    good_mod,
    clean_core,
  )
  assert_false(bad_in_core.ok)
}
