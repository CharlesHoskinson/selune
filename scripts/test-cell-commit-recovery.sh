#!/usr/bin/env bash
set -euo pipefail

export SELUNE_PLATFORM_ROOT="$PWD"
export SELUNE_CELLS_BIN="$PWD/libs/cells/_build/native/release/build/hoskinson/agentic_cells/cmd/cmd.exe"
unset SELUNE_CELLS_HUB
RUN=$(mktemp -d)
trap 'rm -rf "${RUN:?}"' EXIT
printf 'Fixture directory: %s\n' "$RUN"
REPO="$RUN/project"
HUB="$RUN/hub"
mkdir "$REPO" "$HUB"
git -C "$REPO" init -q -b master
printf 'name = "demo/v21"\nversion = "0.1.0"\n' > "$REPO/moon.mod"
printf '\n' > "$REPO/moon.pkg"
printf '[moonbit]\ntoolchain = "1.0.0"\n' > "$REPO/toolchain.lock"
printf '///|\npub fn calc(x : Int) -> Int {\n  x + 1\n}\n' > "$REPO/main.mbt"
printf '///|\ntest "calc" {\n  assert_true(calc(1) >= 2)\n  assert_true(calc(2) >= 3)\n}\n' > "$REPO/main_test.mbt"
printf '///|\npub fn other(x : Int) -> Int {\n  x + 1\n}\n' > "$REPO/other.mbt"
git -C "$REPO" add .
git -C "$REPO" commit -qm base
BASE=$(git -C "$REPO" rev-parse HEAD)


# Only the replacement body changes between the two plans.
SYMBOL=$(./bin/selune agentic --repo "$REPO" find --name calc |
  jq -er '.definitions[] | select(.name == "calc") | .logical_id')
jq -n --arg base "$BASE" --arg symbol "$SYMBOL" '{
  base: $base,
  operations: [{op: "ReplaceBody", symbol: $symbol, new_body: "x + 2"}],
  read_set: []
}' > "$RUN/first.json"
jq '.operations[0].new_body = "x + 3"' "$RUN/first.json" > "$RUN/second.json"

# Record the hub tip after the CLI confirms the first landing.
CANDIDATE=$(./bin/selune agentic --repo "$REPO" propose \
  --base "$BASE" --plan "$RUN/first.json" --cell-hub "$HUB" | jq -er '.candidate_id')
./bin/selune agentic --repo "$REPO" validate --candidate "$CANDIDATE" --timeout-s 120 |
  jq -e '.state == "completed" and .cell_state == "submitted"'
commit() { ./bin/selune agentic --repo "$REPO" commit --candidate "$CANDIDATE"; }
AGENTIC_CRASH_AFTER_PHASE=facts_published commit >"$RUN/interrupted"
tip=$(git -C "$REPO" rev-parse HEAD)
test "$tip" != "$BASE"
jq -e --arg rev "rev:$tip" '.status=="committed" and .revision==$rev and
  .project_sync_status=="recovery_required" and .cell_sync_status=="reconciliation_required"' "$RUN/interrupted"
for attempt in 1 2; do
  commit >"$RUN/retry"
  jq -e --arg rev "rev:$tip" '.status=="committed" and .revision==$rev and
    .project_sync_status=="completed" and .cell_sync_status=="reconciliation_required" and
    .cell_id!=null and .cell_hub!=null' "$RUN/retry"
  test "$tip" = "$(git -C "$REPO" rev-parse HEAD)"
  test "$BASE" = "$(git --git-dir="$HUB/hub.git" rev-parse main)"
done
