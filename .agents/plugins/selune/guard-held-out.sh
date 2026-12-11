#!/usr/bin/env bash
# Antigravity (agy) native plugin wrapper for Selûne's PreToolUse safety guard.
# Delegates to the repository's scripts/selune-guard-held-out.sh when present,
# with a standalone zero-Python camelCase fallback for installed plugins.
set -euo pipefail

case ":${PATH:-}:" in
  *":/usr/bin:"*) ;;
  *) PATH="${PATH:+${PATH}:}/usr/local/bin:/usr/bin:/bin" ;;
esac
export PATH

PLUGIN_DIR="${PLUGIN_ROOT:-$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)}"

# Prefer repository shared guard (3 levels up from .agents/plugins/selune)
for candidate in \
  "${PLUGIN_DIR}/../../../scripts/selune-guard-held-out.sh" \
  "./scripts/selune-guard-held-out.sh"
do
  if [ -x "${candidate}" ]; then
    exec "${candidate}"
  fi
done

# Standalone camelCase fallback (zero Python, jq or POSIX grep)
PAYLOAD="$(cat || true)"
if [ -z "${PAYLOAD//[[:space:]]/}" ]; then
  printf '{"decision":"allow"}\n'
  exit 0
fi

# Use jq only when it runs and the payload is a JSON object; otherwise take the
# grep fallback below instead of allowing by default.
if command -v jq >/dev/null 2>&1 \
   && printf '%s' "${PAYLOAD}" | jq -e 'type == "object"' >/dev/null 2>&1; then
  TOOL="$(printf '%s' "${PAYLOAD}" | jq -r '(.toolCall.name // .tool_name // "") | ascii_downcase' 2>/dev/null || true)"
  ARGS_JSON="$(printf '%s' "${PAYLOAD}" | jq -c '.toolCall.args // .tool_input // {}' 2>/dev/null || printf '{}')"
  case "${TOOL}" in
    *delete*|*remove*|*move*|*rename*)
      if printf '%s' "${ARGS_JSON}" | grep -Eq '(^|[/"[:space:]])held_out_tests(/|["[:space:]]|$)'; then
        MSG="Blocked by selune-held-out-guard: deleting or moving held_out_tests/ is forbidden."
        jq -nc --arg reason "${MSG}" '{decision:"deny",reason:$reason}'
        printf '%s\n' "${MSG}" >&2
        exit 0
      fi
      if printf '%s' "${ARGS_JSON}" | grep -Eiq '\.mars([^[:alnum:]_./-]|$)'; then
        MSG="Blocked by selune-held-out-guard: deleting or moving a MARS ledger (obligations.mars or any other *.mars file) is forbidden."
        jq -nc --arg reason "${MSG}" '{decision:"deny",reason:$reason}'
        printf '%s\n' "${MSG}" >&2
        exit 0
      fi
      ;;
    write_file|edit_file|replace_file_content|multi_replace_file_content|write_to_file|write|edit)
      if printf '%s' "${ARGS_JSON}" | grep -Eq '(^|[/"[:space:]])held_out_tests(/|["[:space:]]|$)'; then
        MSG="Blocked by selune-held-out-guard: modifying immutable held_out_tests/ is forbidden."
        jq -nc --arg reason "${MSG}" '{decision:"deny",reason:$reason}'
        printf '%s\n' "${MSG}" >&2
        exit 0
      fi
      if printf '%s' "${ARGS_JSON}" | grep -Eiq '\.mars([^[:alnum:]_./-]|$)' \
         && printf '%s' "${ARGS_JSON}" | grep -Eiq '(status|verdict|result|proved|passed|waived|exempt|skip)'; then
        MSG="Blocked by selune-held-out-guard: status tampering in a MARS ledger (obligations.mars or any other *.mars file) is forbidden."
        jq -nc --arg reason "${MSG}" '{decision:"deny",reason:$reason}'
        printf '%s\n' "${MSG}" >&2
        exit 0
      fi
      ;;
    run_command|bash|shell)
      CMD="$(printf '%s' "${ARGS_JSON}" | jq -r '.CommandLine // .command // .cmd // ""' 2>/dev/null || true)"
      if printf '%s' "${CMD}" | grep -Eq '(^|[/"[:space:]=;])held_out_tests(/|["[:space:];)&|]|$)' \
         && printf '%s' "${CMD}" | grep -Eq '(>>?|tee|sed[[:space:]]+-i|perl[[:space:]]+-i|\b(rm|mv|cp|touch|truncate|patch|unlink)\b)'; then
        MSG="Blocked by selune-held-out-guard: shell mutation targeting held_out_tests/ is forbidden."
        jq -nc --arg reason "${MSG}" '{decision:"deny",reason:$reason}'
        printf '%s\n' "${MSG}" >&2
        exit 0
      fi
      if printf '%s' "${CMD}" | grep -Eiq '\.mars([^[:alnum:]_./-]|$)' \
         && printf '%s' "${CMD}" | grep -Eq '(>>?|tee|sed[[:space:]]+-i|perl[[:space:]]+-i|\b(rm|mv|cp|truncate|patch)\b)'; then
        MSG="Blocked by selune-held-out-guard: shell mutation targeting a MARS ledger (obligations.mars or any other *.mars file) is forbidden."
        jq -nc --arg reason "${MSG}" '{decision:"deny",reason:$reason}'
        printf '%s\n' "${MSG}" >&2
        exit 0
      fi
      ;;
  esac
  printf '{"decision":"allow"}\n'
  exit 0
fi

if printf '%s' "${PAYLOAD}" | grep -Eq 'held_out_tests/' \
   && printf '%s' "${PAYLOAD}" | grep -Eiq '(write_file|edit_file|run_command|delete_file|remove_file|move_file|rename_file|>>?|sed[[:space:]]+-i|rm[[:space:]]|mv[[:space:]])'; then
  MSG="Blocked by selune-held-out-guard: held_out_tests/ is immutable."
  printf '{"decision":"deny","reason":"%s"}\n' "${MSG}"
  printf '%s\n' "${MSG}" >&2
  exit 0
fi

if printf '%s' "${PAYLOAD}" | grep -Eiq '\.mars([^[:alnum:]_./-]|$)' \
   && printf '%s' "${PAYLOAD}" | grep -Eiq '(status|verdict|result|proved|passed|waived|exempt|skip|>>?|tee|sed[[:space:]]+-i|perl[[:space:]]+-i|rm[[:space:]]|mv[[:space:]]|cp[[:space:]]|truncate|patch|delete_file|remove_file|move_file|rename_file)'; then
  MSG="Blocked by selune-held-out-guard: status tampering, deletion or moves in a MARS ledger (obligations.mars or any other *.mars file) are forbidden."
  printf '{"decision":"deny","reason":"%s"}\n' "${MSG}"
  printf '%s\n' "${MSG}" >&2
  exit 0
fi

printf '{"decision":"allow"}\n'
exit 0
