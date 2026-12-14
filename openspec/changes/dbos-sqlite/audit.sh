#!/usr/bin/env bash
# Run from the checkout under review. Use one writer for the SQLite integration tests.
set -euo pipefail
cd "$(dirname "$0")/../../.."
export SELUNE_DBOS_ROOT=$PWD GIT_NO_LAZY_FETCH=1
change=openspec/changes/dbos-sqlite
ledger=$change/obligations.mars
drwatt version
node "$change/extract.mjs"
drwatt --root "$change" validate
drwatt --root "$change" ears --strict
node --input-type=module <<'JS'
import fs from 'node:fs'
import assert from 'node:assert/strict'
const dir='openspec/changes/dbos-sqlite/'
const req=JSON.parse(fs.readFileSync(dir+'requirements.json')).requirements
const sections=fs.readFileSync(dir+'specs/dbos/spec.md','utf8').split(/^### Requirement: /m).slice(1)
assert(req.length>0)
assert.equal(sections.length,req.length)
for(const [i,{id,statement}] of req.entries()){
  assert(sections[i].startsWith(id+' '))
  assert.equal(sections[i].split('\n')[2],statement)
  assert(sections[i].includes('#### Scenario:'))
}
JS
./bin/selune spec-build
./bin/selune dbos agenda build
node "$change/conformance.mjs"
(
  cd spec
  inv=inv_order,inv_evidence,inv_once,inv_failure,inv_all
  ir=$(mktemp)
  trap 'rm -- "${ir:?}"' EXIT
  quint compile --target json --flatten=false --main dbos_workflow --init init --step step --invariant "$inv" dbos_workflow.qnt > "$ir"
  cmp "$ir" ir/dbos_workflow.ir.json
  quint verify dbos_workflow.qnt --backend veil --main dbos_workflow --invariants "$inv"
  quint test dbos_delivery.qnt
  quint compile --target json --flatten=false --main dbos_delivery --init init --step step --invariant inv_unique,inv_cursor dbos_delivery.qnt > "$ir"
  cmp "$ir" ir/dbos_delivery.ir.json
  quint verify dbos_delivery.qnt --backend veil --main dbos_delivery --invariants inv_unique,inv_cursor
)
drwatt --root "$change" verify --jobs 1
./bin/selune mars check "$ledger" --fresh --exercise --strict-mutants
./bin/selune mars prove "$ledger"
./bin/selune mars audit "$ledger"
node "$change/extract.mjs"
./bin/selune mars status "$ledger" --fresh --audit --json | jq -e '
  if .check_ok and .release_ready and
     .by_scope.model.proved == 8 and .by_scope.implementation.proved == 29 and
     (.closure.unconditional | length) == 37 and
     (.stale_sources | length) == 0 and (.uncovered_sources | length) == 0
  then . else error("DBOS implementation or model obligations remain") end'
