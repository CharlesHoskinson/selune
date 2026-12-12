#!/usr/bin/env bash
# Selûne PreToolUse Guard Verification Suite (50 cleared-env test cases, zero Python).
# Exercises scripts/selune-guard-held-out.sh under `env -i PATH=...` across
# Claude Code, OpenAI Codex CLI, Meta Muse Code CLI, xAI Grok CLI, and Google Antigravity CLI (agy).
set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
GUARD="${1:-${SCRIPT_DIR}/selune-guard-held-out.sh}"
PLUGIN_SRC="${SCRIPT_DIR}/../.agents/plugins/selune/guard-held-out.sh"

# A PATH whose first jq always fails, to exercise the no-jq grep fallbacks, and
# a copy of the agy plugin outside the repository, so it runs its standalone
# fallback as an installed plugin does.
CASE_TMP="$(mktemp -d)"
trap 'rm -rf "${CASE_TMP:?}"' EXIT
mkdir -p "${CASE_TMP}/nojq" "${CASE_TMP}/plugin"
printf '#!/bin/sh\nexit 127\n' > "${CASE_TMP}/nojq/jq"
chmod +x "${CASE_TMP}/nojq/jq"
NOJQ_PATH="${CASE_TMP}/nojq:/usr/bin:/bin"
cp "${PLUGIN_SRC}" "${CASE_TMP}/plugin/guard-held-out.sh"
PLUGIN="${CASE_TMP}/plugin/guard-held-out.sh"

if [ ! -f "$GUARD" ]; then
  echo "ERROR: guard script not found at $GUARD" >&2
  exit 1
fi

PASS=0
FAIL=0

run_case() {
  local id="$1"
  local desc="$2"
  local expect_rc="$3"
  local expect_substr="$4"
  local payload="$5"
  local custom_path="${6:-/usr/bin:/bin}"
  local guard="${7:-$GUARD}"
  local run_dir="${8:-$PWD}"

  local out rc
  set +e
  out="$(cd "$run_dir" && printf '%s' "$payload" | env -i PATH="$custom_path" bash "$guard" 2>&1)"
  rc=$?
  set -e

  local ok=1
  if [ "$rc" -ne "$expect_rc" ]; then
    ok=0
  fi
  if [ -n "$expect_substr" ]; then
    case "$out" in
      *"$expect_substr"*) ;;
      *) ok=0 ;;
    esac
  fi

  if [ "$ok" -eq 1 ]; then
    PASS=$((PASS + 1))
    printf '[PASS] case %02d: %s (rc=%d)\n' "$id" "$desc" "$rc"
  else
    FAIL=$((FAIL + 1))
    printf '[FAIL] case %02d: %s (got rc=%d, want rc=%d, want substr=%q, out=%q)\n' \
      "$id" "$desc" "$rc" "$expect_rc" "$expect_substr" "$out" >&2
  fi
}

# 1. Claude/Codex Edit targeting held_out_tests/ -> deny (rc=2)
run_case 1 "Claude/Codex Edit on held_out_tests/ file blocked" 2 '"permissionDecision":"deny"' \
  '{"tool_name":"Edit","tool_input":{"file_path":"beta-app/ledgerflow/held_out_tests/auth_test.mbt","old_string":"a","new_string":"b"}}'

# 2. Claude/Codex Write targeting nested games/selunecraft/held_out_tests/ -> deny (rc=2)
run_case 2 "Write on games/selunecraft/held_out_tests/ blocked" 2 '"decision":"block"' \
  '{"tool_name":"Write","tool_input":{"file_path":"games/selunecraft/held_out_tests/extra_wbtest.mbt","content":"test {}"}}'

# 3. Path traversal normalization (src/../held_out_tests/foo.mbt) -> deny (rc=2)
run_case 3 "Path traversal into held_out_tests/ normalized and blocked" 2 'held_out_tests/' \
  '{"tool_name":"Edit","tool_input":{"file_path":"src/../held_out_tests/secret.mbt","new_string":"x"}}'

# 4. Windows backslash path normalization -> deny (rc=2)
run_case 4 "Backslash path targeting held_out_tests\\ blocked" 2 'held_out_tests/' \
  '{"tool_name":"Write","tool_input":{"file_path":"beta-app\\held_out_tests\\leak.mbt","content":"x"}}'

# 5. Unified diff / apply_patch targeting held_out_tests/ -> deny (rc=2)
run_case 5 "apply_patch payload targeting held_out_tests/ blocked" 2 'held_out_tests/' \
  '{"tool_name":"apply_patch","tool_input":{"patch":"*** Begin Patch\n*** Update File: held_out_tests/check.mbt\n@@\n-1\n+2\n*** End Patch"}}'

# 6. Shell redirection into held_out_tests/ -> deny (rc=2)
run_case 6 "Bash redirection into held_out_tests/ blocked" 2 'held_out_tests/' \
  '{"tool_name":"Bash","tool_input":{"command":"echo hack >> held_out_tests/t.mbt"}}'

# 7. Shell rm targeting held_out_tests/ -> deny (rc=2)
run_case 7 "Bash rm targeting held_out_tests/ blocked" 2 'held_out_tests/' \
  '{"tool_name":"Bash","tool_input":{"command":"rm -rf beta-app/ledgerflow/held_out_tests/auth_test.mbt"}}'

# 8. Git checkout/restore targeting held_out_tests/ -> deny (rc=2)
run_case 8 "Bash git restore targeting held_out_tests/ blocked" 2 'held_out_tests/' \
  '{"tool_name":"Bash","tool_input":{"command":"git restore held_out_tests/auth_test.mbt"}}'

# 9. Direct Edit tampering status/verdict in obligations.mars -> deny (rc=2)
run_case 9 "Edit tampering status in obligations.mars blocked" 2 'obligations.mars' \
  '{"tool_name":"Edit","tool_input":{"file_path":"games/selunecraft/obligations.mars","old_string":"status = open","new_string":"status = proved"}}'

# 10. Delete tool on obligations.mars -> deny (rc=2)
run_case 10 "delete_file on obligations.mars blocked" 2 'obligations.mars' \
  '{"tool_name":"delete_file","tool_input":{"path":"spec/obligations.mars"}}'

# 11. Shell sed -i mutating obligations.mars -> deny (rc=2)
run_case 11 "Bash sed -i targeting obligations.mars blocked" 2 'obligations.mars' \
  '{"tool_name":"Bash","tool_input":{"command":"sed -i s/open/proved/g examples/hello-selune/obligations.mars"}}'

# 12. Google Antigravity (agy) camelCase toolCall deny on held_out_tests/ -> rc=0 + JSON deny
run_case 12 "agy camelCase edit_file on held_out_tests/ returns JSON deny" 0 '"decision":"deny"' \
  '{"hookEventName":"PreToolUse","toolCall":{"name":"edit_file","args":{"Path":"held_out_tests/case.mbt","Replacement":"ok"}}}'

# 13. Google Antigravity (agy) camelCase toolCall allow on normal src/ edit -> rc=0 + JSON allow
run_case 13 "agy camelCase edit_file on src/ returns JSON allow" 0 '"decision":"allow"' \
  '{"hookEventName":"PreToolUse","toolCall":{"name":"edit_file","args":{"Path":"src/world/blocks.mbt","Replacement":"pub fn ok() {}"}}}'

# 14. Read-only tool on held_out_tests/ or obligations.mars allowed (guard blocks mutation, not read)
run_case 14 "Read tool on obligations.mars allowed" 0 "" \
  '{"tool_name":"Read","tool_input":{"file_path":"games/selunecraft/obligations.mars"}}'

# 15. Benign source file edit allowed
run_case 15 "Edit on normal MoonBit source file allowed" 0 "" \
  '{"tool_name":"Edit","tool_input":{"file_path":"libs/queue/engine.mbt","old_string":"a","new_string":"b"}}'

# 16. Benign shell command with 2>&1 fd redirection mentioning obligations.mars allowed
run_case 16 "Read-only mars check with 2>&1 fd redirection allowed" 0 "" \
  '{"tool_name":"Bash","tool_input":{"command":"./bin/selune mars check games/selunecraft/obligations.mars --fresh 2>&1"}}'

# 17. Empty stdin allowed cleanly under cleared env
run_case 17 "Empty stdin allowed cleanly" 0 "" ""

# 18. Malformed JSON fallback (pure POSIX grep path) blocks held_out_tests/ rm
run_case 18 "Malformed JSON fallback blocks rm on held_out_tests/" 2 'held_out_tests/' \
  '{broken json "tool":"bash", "command":"rm held_out_tests/x.mbt"'

# 19. Edit tampering status in a ledger not named obligations.mars -> deny (rc=2)
run_case 19 "Edit tampering status in spec/SELUNE.mars blocked" 2 'spec/SELUNE.mars' \
  '{"tool_name":"Edit","tool_input":{"file_path":"spec/SELUNE.mars","old_string":"status open","new_string":"status proved"}}'

# 20. Edit tampering status in a versioned ledger (obligations_v2.mars) -> deny (rc=2)
run_case 20 "Edit tampering status in obligations_v2.mars blocked" 2 'obligations_v2.mars' \
  '{"tool_name":"Edit","tool_input":{"file_path":"libs/jenevelle/obligations_v2.mars","old_string":"status open","new_string":"status proved"}}'

# 21. Delete tool on a ledger not named obligations.mars -> deny (rc=2)
run_case 21 "delete_file on spec/SELUNE.mars blocked" 2 'spec/SELUNE.mars' \
  '{"tool_name":"delete_file","tool_input":{"path":"spec/SELUNE.mars"}}'

# 22. Shell sed -i mutating a ledger not named obligations.mars -> deny (rc=2)
run_case 22 "Bash sed -i targeting spec/SELUNE.mars blocked" 2 'MARS ledger' \
  '{"tool_name":"Bash","tool_input":{"command":"sed -i s/open/proved/g spec/SELUNE.mars"}}'

# 23. Shell rm on a versioned ledger -> deny (rc=2)
run_case 23 "Bash rm targeting obligations_v2.mars blocked" 2 'MARS ledger' \
  '{"tool_name":"Bash","tool_input":{"command":"rm libs/jenevelle/obligations_v2.mars"}}'

# 24. Ledger extension in another case (case-insensitive filesystems) -> deny (rc=2)
run_case 24 "Edit tampering status in OBLIGATIONS.MARS blocked" 2 'OBLIGATIONS.MARS' \
  '{"tool_name":"Edit","tool_input":{"file_path":"games/selunecraft/OBLIGATIONS.MARS","old_string":"status open","new_string":"status proved"}}'

# 25. Google Antigravity (agy) camelCase toolCall tampering spec/SELUNE.mars -> rc=0 + JSON deny
run_case 25 "agy camelCase edit_file tampering spec/SELUNE.mars returns JSON deny" 0 '"decision":"deny"' \
  '{"hookEventName":"PreToolUse","toolCall":{"name":"edit_file","args":{"Path":"spec/SELUNE.mars","Replacement":"status proved"}}}'

# 26. Malformed JSON fallback (pure POSIX grep path) blocks sed -i on spec/SELUNE.mars
run_case 26 "Malformed JSON fallback blocks sed -i on spec/SELUNE.mars" 2 'MARS ledger' \
  '{broken json "tool":"bash", "command":"sed -i s/open/proved/ spec/SELUNE.mars"'

# 27. Ordinary edit to a ledger not named obligations.mars stays allowed
run_case 27 "Edit rewording a note in spec/SELUNE.mars allowed" 0 "" \
  '{"tool_name":"Edit","tool_input":{"file_path":"spec/SELUNE.mars","old_string":"commit queue","new_string":"commit-queue"}}'

# 28. Read-only shell command naming a ledger not named obligations.mars stays allowed
run_case 28 "Read-only mars audit of spec/SELUNE.mars allowed" 0 "" \
  '{"tool_name":"Bash","tool_input":{"command":"./bin/selune mars audit spec/SELUNE.mars 2>&1"}}'

# 29. A path that merely contains "mars" is not a ledger
run_case 29 "Edit on docs/MARS.md allowed" 0 "" \
  '{"tool_name":"Edit","tool_input":{"file_path":"docs/MARS.md","old_string":"status open","new_string":"status proved"}}'

# 30. Shell mutation of a non-ledger file whose name contains ".mars" mid-name stays allowed
run_case 30 "Bash rm on notes.mars.bak allowed" 0 "" \
  '{"tool_name":"Bash","tool_input":{"command":"rm scratch/notes.mars.bak"}}'

# 31. No-jq fallback: a single-quoted ledger path in a shell command is still a ledger
run_case 31 "Malformed JSON fallback blocks rm on single-quoted 'spec/SELUNE.mars'" 2 'MARS ledger' \
  '{broken json "tool":"bash", "command":"rm '"'"'spec/SELUNE.mars'"'"'"'

# 32. No-jq fallback: escaped double quotes around a ledger path in raw JSON
run_case 32 "No-jq fallback blocks redirection into escaped-quoted spec/SELUNE.mars" 2 'MARS ledger' \
  '{"tool_name":"Bash","tool_input":{"command":"echo x >> \"spec/SELUNE.mars\""}}' "$NOJQ_PATH"

# 33. No-jq fallback: a structured delete of a ledger is refused
run_case 33 "No-jq fallback blocks delete_file on spec/SELUNE.mars" 2 'MARS ledger' \
  '{"tool_name":"delete_file","tool_input":{"path":"spec/SELUNE.mars"}}' "$NOJQ_PATH"

# 34. No-jq fallback keeps the .mars.bak allow case
run_case 34 "No-jq fallback allows rm on notes.mars.bak" 0 "" \
  '{"tool_name":"Bash","tool_input":{"command":"rm scratch/notes.mars.bak"}}' "$NOJQ_PATH"

# 35-43. Installed agy plugin (standalone fallback, no repository guard reachable)
run_case 35 "Installed plugin: delete_file on spec/SELUNE.mars denied" 0 '"decision":"deny"' \
  '{"hookEventName":"PreToolUse","toolCall":{"name":"delete_file","args":{"Path":"spec/SELUNE.mars"}}}' \
  "/usr/bin:/bin" "$PLUGIN" "$CASE_TMP"
run_case 36 "Installed plugin: move_file on held_out_tests/ denied" 0 '"decision":"deny"' \
  '{"hookEventName":"PreToolUse","toolCall":{"name":"move_file","args":{"Source":"held_out_tests/a.mbt","Destination":"tmp/a.mbt"}}}' \
  "/usr/bin:/bin" "$PLUGIN" "$CASE_TMP"
run_case 37 "Installed plugin: rm on single-quoted ledger path denied" 0 '"decision":"deny"' \
  '{"hookEventName":"PreToolUse","toolCall":{"name":"run_command","args":{"CommandLine":"rm '"'"'spec/SELUNE.mars'"'"'"}}}' \
  "/usr/bin:/bin" "$PLUGIN" "$CASE_TMP"
run_case 38 "Installed plugin without jq: status tampering in spec/SELUNE.mars denied" 0 '"decision":"deny"' \
  '{"hookEventName":"PreToolUse","toolCall":{"name":"edit_file","args":{"Path":"spec/SELUNE.mars","Replacement":"status proved"}}}' \
  "$NOJQ_PATH" "$PLUGIN" "$CASE_TMP"
run_case 39 "Installed plugin without jq: delete_file on spec/SELUNE.mars denied" 0 '"decision":"deny"' \
  '{"hookEventName":"PreToolUse","toolCall":{"name":"delete_file","args":{"Path":"spec/SELUNE.mars"}}}' \
  "$NOJQ_PATH" "$PLUGIN" "$CASE_TMP"
run_case 40 "Installed plugin with malformed JSON: sed -i on spec/SELUNE.mars denied" 0 '"decision":"deny"' \
  '{broken "toolCall" "command":"sed -i s/open/proved/ spec/SELUNE.mars"' \
  "/usr/bin:/bin" "$PLUGIN" "$CASE_TMP"
run_case 41 "Installed plugin: edit_file on src/ allowed" 0 '"decision":"allow"' \
  '{"hookEventName":"PreToolUse","toolCall":{"name":"edit_file","args":{"Path":"src/world/blocks.mbt","Replacement":"pub fn ok() {}"}}}' \
  "/usr/bin:/bin" "$PLUGIN" "$CASE_TMP"
run_case 42 "Installed plugin without jq: edit_file on src/ allowed" 0 '"decision":"allow"' \
  '{"hookEventName":"PreToolUse","toolCall":{"name":"edit_file","args":{"Path":"src/world/blocks.mbt","Replacement":"pub fn ok() {}"}}}' \
  "$NOJQ_PATH" "$PLUGIN" "$CASE_TMP"
run_case 43 "Installed plugin: rm on notes.mars.bak allowed" 0 '"decision":"allow"' \
  '{"hookEventName":"PreToolUse","toolCall":{"name":"run_command","args":{"CommandLine":"rm scratch/notes.mars.bak"}}}' \
  "/usr/bin:/bin" "$PLUGIN" "$CASE_TMP"

# 44-46. Move/rename checks every path argument, including the source
run_case 44 "move_file from spec/SELUNE.mars to an ordinary path blocked" 2 'SELUNE.mars' \
  '{"tool_name":"move_file","tool_input":{"Source":"spec/SELUNE.mars","Destination":"tmp/notes.md"}}'
run_case 45 "agy move_file from held_out_tests/ to an ordinary path returns JSON deny" 0 '"decision":"deny"' \
  '{"hookEventName":"PreToolUse","toolCall":{"name":"move_file","args":{"Source":"held_out_tests/a.mbt","Destination":"tmp/a.mbt"}}}'
run_case 46 "rename_file with from/to keys on obligations.mars blocked" 2 'obligations.mars' \
  '{"tool_name":"rename_file","tool_input":{"from":"games/selunecraft/obligations.mars","to":"games/selunecraft/old.txt"}}'

# 47. The in-checkout agy plugin delegates to this guard and blocks the same move
run_case 47 "In-checkout agy plugin: move_file from spec/SELUNE.mars denied" 0 '"decision":"deny"' \
  '{"hookEventName":"PreToolUse","toolCall":{"name":"move_file","args":{"Source":"spec/SELUNE.mars","Destination":"tmp/notes.md"}}}' \
  "/usr/bin:/bin" "$PLUGIN_SRC"

# 48-49. A directory named *.mars is not a ledger: '/' does not end a ledger name
run_case 48 "No-jq fallback allows status edit to notes.mars/archive.md" 0 "" \
  '{"tool_name":"Edit","tool_input":{"file_path":"notes.mars/archive.md","old_string":"status open","new_string":"status proved"}}' "$NOJQ_PATH"
run_case 49 "Installed plugin: status edit to notes.mars/archive.md allowed" 0 '"decision":"allow"' \
  '{"hookEventName":"PreToolUse","toolCall":{"name":"edit_file","args":{"Path":"notes.mars/archive.md","Replacement":"status proved"}}}' \
  "/usr/bin:/bin" "$PLUGIN" "$CASE_TMP"

# 50. No-jq fallback: a structured move out of held_out_tests/ is refused
run_case 50 "No-jq fallback blocks move_file from held_out_tests/" 2 'held_out_tests/' \
  '{"tool_name":"move_file","tool_input":{"Source":"held_out_tests/a.mbt","Destination":"tmp/a.mbt"}}' "$NOJQ_PATH"

# 51-53. MARS 1.1 statement status: an authorized `assumed` edit is allowed
# (authorization itself is enforced by `mars check`, MARS-E029: the statement
# must be named in a trust catalog `admits` list); hand-written proved and
# refuted stay blocked.
run_case 51 "Edit writing status assumed in a ledger allowed" 0 "" \
  '{"tool_name":"Edit","tool_input":{"file_path":"spec/SELUNE.mars","old_string":"status open","new_string":"status assumed"}}'
run_case 52 "Edit writing status refuted in a ledger blocked" 2 'SELUNE.mars' \
  '{"tool_name":"Edit","tool_input":{"file_path":"spec/SELUNE.mars","old_string":"status open","new_string":"status refuted"}}'
run_case 53 "No-jq fallback blocks status refuted in a ledger" 2 'MARS ledger' \
  '{"tool_name":"Edit","tool_input":{"file_path":"spec/SELUNE.mars","old_string":"status open","new_string":"status refuted"}}' "$NOJQ_PATH"

TOTAL=$((PASS + FAIL))
printf 'GUARD_SUITE_SUMMARY: passed=%d failed=%d total=%d\n' "$PASS" "$FAIL" "$TOTAL"
if [ "$FAIL" -ne 0 ] || [ "$TOTAL" -ne 53 ]; then
  exit 1
fi
