#!/usr/bin/env bash
# DrWatt isolates this change directory. Point it to the checkout under review.
set -euo pipefail
cd "${SELUNE_DBOS_ROOT:-$(dirname "$0")/../../..}"
test -x bin/selune
node openspec/changes/dbos-sqlite/extract.mjs
case "${1:?requirement ID}" in
  DBOS-001|DBOS-002|DBOS-003|DBOS-004|DBOS-005)
    (cd spec && quint test dbos_workflow.qnt && lake build dbos_workflow_proofs)
    ;;
  DBOS-006) ./bin/selune test dbos ;;
  DBOS-007|DBOS-009|DBOS-010|DBOS-011|DBOS-012|DBOS-016|DBOS-019) libs/dbos/smoke.sh ;;
  DBOS-008|DBOS-014|DBOS-017|DBOS-018)
    ./bin/selune dbos plan verify queue fixture
    libs/dbos/recovery.sh ;;
  DBOS-013)
    ./bin/selune dbos plan verify queue fixture
    (cd libs/dbos/host && go test -count=1 ./...)
    ./bin/selune prove dbos ;;
  DBOS-015)
    test "$(sha256sum skills/dbos/SKILL.md | cut -d' ' -f1)" = "$(jq -r '.skills[]|select(.id=="dbos")|.sha256' skills/MANIFEST.json)"
    grep -q herdr-lanes skills/dbos/SKILL.md
    ./bin/selune halmos-lint --strict skills/dbos/SKILL.md ;;
  DBOS-020) ./bin/selune adapter validate plugins/library-adapters/dbos.adapter.json ;;
  DBOS-021|DBOS-022|DBOS-023|DBOS-024|DBOS-025|DBOS-026|DBOS-027|DBOS-033)
    ./bin/selune dbos agenda build
    (cd libs/dbos/host && go test -count=1 ./agenda) ;;
  DBOS-028|DBOS-029|DBOS-030|DBOS-032) ./bin/selune dbos agenda build && libs/dbos/agenda-smoke.sh ;;
  DBOS-031|DBOS-034) libs/dbos/transfer-test.sh ;;
  *) exit 2 ;;
esac
