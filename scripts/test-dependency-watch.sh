#!/usr/bin/env bash
# Run from the project root after building the native agentic CLI.
set -euo pipefail
shopt -s inherit_errexit
export SELUNE_PLATFORM_ROOT="$PWD"
unset SELUNE_CELLS_HUB SELUNE_WATCH_AGENT
d=$(mktemp -d)
trap 'rm -rf "${d:?}"' EXIT
repo="$d/project"
mkdir "$repo"
agent() { ./bin/selune agentic --repo "$repo" "$@"; }
symbol_id() { jq -er --arg n "$1" '.definitions[]|select(.name==$n)|.logical_id' "$d/defs"; }
body() { jq -nc --arg s "$(symbol_id "$1")" --arg b "$2" '[{op:"ReplaceBody",symbol:$s,new_body:$b}]'; }
# Propose and validate an edit plan, then print its candidate ID.
candidate() {
  jq -n --arg b "$1" --argjson ops "$2" --argjson reads "${3:-[]}" \
    '{base:$b,operations:$ops,read_set:$reads}' > "$d/plan"
  local cid
  cid=$(agent propose --base "$1" --plan "$d/plan" | jq -er .candidate_id)
  agent validate --candidate "$cid" --timeout-s 120 | jq -e '.state=="completed"' > /dev/null
  echo "$cid"
}



# Step 1: the package.
git -C "$repo" init -q -b master
printf 'name = "demo/v21"\nversion = "0.1.0"\n' > "$repo/moon.mod"
printf '\n' > "$repo/moon.pkg"
printf '[moonbit]\ntoolchain = "1.0.0"\n' > "$repo/toolchain.lock"
cat > "$repo/main.mbt" <<'EOF'
///|
pub fn calc(x : Int) -> Int {
  x + 1
}

///|
pub fn spare(x : Int) -> Int {
  x + 7
}
EOF
cat > "$repo/relay.mbt" <<'EOF'
///|
pub fn relay(x : Int) -> Int {
  calc(x)
}
EOF
cat > "$repo/client.mbt" <<'EOF'
///|
pub fn result(x : Int) -> Int {
  relay(x)
}
EOF
cat > "$repo/main_test.mbt" <<'EOF'
///|
test "calc" {
  assert_true(calc(1) >= 2)
  assert_true(calc(2) >= 3)
}
EOF
git -C "$repo" add .
git -C "$repo" commit -qm base
base=$(git -C "$repo" rev-parse HEAD)
agent find > "$d/defs"

# Replay controls for #28. Re-create the repository for each row.
if [[ $# == 0 ]]; then
  for row in spare calc rename onlyrename; do
    bash "$0" "$row"
  done
else
  row=$1
  reads=$(jq -c '[.definitions[]|select(.name=="relay")|{logical:.logical_id,seen:.closure_digest}]' "$d/defs")
  target=calc
  if [[ $row == spare ]]; then target=spare; fi
  edit=$(candidate "$base" "$(body "$target" 'x + 2')")
  pending=$(candidate "$base" "$(body result 'relay(x) + 1')" "$reads")
  if [[ $row != onlyrename ]]; then
    agent commit --candidate "$edit" | jq -e '.status=="committed"'
  fi
  if [[ $row == rename || $row == onlyrename ]]; then
    ops=$(jq -nc --arg s "$(symbol_id spare)" '[{op:"Rename",symbol:$s,new_name:"spare_new"}]')
    rename=$(candidate "$(git -C "$repo" rev-parse HEAD)" "$ops")
    agent commit --candidate "$rename" | jq -e '.status=="committed"'
  fi
  head=$(git -C "$repo" rev-parse HEAD)
  if [[ $row == rename || $row == calc ]]; then
    for _ in 1 2; do
      agent commit --candidate "$pending" >"$d/response" || test -s "$d/response"
      jq -e --arg id "$(symbol_id relay)" '.status=="conflict" and
        .reason==("closure_digest_changed:" + $id)' "$d/response"
      test "$(git -C "$repo" rev-parse HEAD)" = "$head"
    done
  else
    agent commit --candidate "$pending" | jq -e '.status | endswith("committed")'
    test "$(git -C "$repo" rev-parse HEAD^)" = "$head"
  fi
  exit 0
fi

watch() { agent watch --name "$1" --revision "$base" --def "$2"; }
watch reader relay | jq -e '.dependencies | length==1'
watch independent spare | jq -e '.dependencies | length==0'
agent watch --name explicit --def spare --symbol calc | jq -e '.explicit|length==1'
land() {
  local cid
  cid=$(candidate "$(git -C "$repo" rev-parse HEAD)" "$1")
  agent commit --candidate "$cid" | jq -e '.status=="committed"'
}
land "$(body calc 'x + 2')"
land "$(body calc 'x + 3')"
land "$(jq -nc --arg s "$(symbol_id calc)" '[{op:"Rename",symbol:$s,new_name:"total_cents"}]')"
agent watch-check --name reader | jq -e '[.warnings[].change]==["body","body","renamed"]'
agent watch-check --name reader | jq -e '.warnings==[]'
agent watch-check --name explicit | jq -e 'all(.warnings[]; .reason=="explicit") and (.warnings|length==3)'
land "$(body calc 'x + 4')"
export SELUNE_BIN="$PWD/bin/selune"
hook="$PWD/scripts/selune-dependency-watch.sh"
(cd "$repo" && SELUNE_WATCH_AGENT=reader "$hook" <<<'{"tool_name":"mcp__selune__agentic_validate"}') >"$d/hook"
jq -e '.hookSpecificOutput.additionalContext | contains("total_cents")' "$d/hook"
agent watch-check --name reader | jq -e '.warnings==[]'
agent watch-check --name independent | jq -e '.warnings==[]'
land "$(body calc 'x + 5')"
if SELUNE_WATCH_AGENT=reader agent validate --candidate missing >"$d/bad"; then exit 1; fi
jq -e '.ok==false and (.dependency_warnings|length==1) and .dependency_warnings[0].changes==["body"]' "$d/bad"
agent watch-check --name reader | jq -e '.warnings==[]'
land "$(body spare 'x + 8')"
agent watch-check --name reader | jq -e '.warnings==[]'
agent watch-dismiss --name explicit | jq -e '.warnings==[]'
agent watch-off --name explicit | jq -e '.watching==false'
