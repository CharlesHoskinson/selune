#!/usr/bin/env bash
# Selûne PreToolUse safety guard — protects held_out_tests/ and MARS ledgers (*.mars)
# Portable across Claude Code, OpenAI Codex CLI, Meta Muse Code CLI, xAI Grok CLI,
# and Google Antigravity CLI (agy, camelCase toolCall.args payloads).
#
# Security design:
#   - Zero external runtime dependencies beyond POSIX bash + jq (with pure POSIX
#     grep fallback when jq is unavailable).
#   - Works outside sandboxes with a cleared environment (no network, no $HOME
#     reads, no hardcoded repository paths).
#   - Defense-in-depth client-side pattern guard (backed by server-side
#     libs/policy diff verification and libs/cells validation gates) that blocks
#     direct file writes/edits/patches/deletes and common mutating shell/git
#     commands targeting:
#       1. held_out_tests/ (immutable held-out evaluation suite)
#       2. status/verdict/evidence tampering or deletion in any MARS ledger
#          (obligations.mars, obligations_v2.mars, spec/SELUNE.mars, ...)
#   - Cleanly allows safe edits (e.g. src/world/blocks.mbt) and read-only checks
#     (including harmless fd redirections such as 2>&1).

set -euo pipefail

# Ensure standard POSIX utilities (including jq) are reachable even under Muse's
# cleared environment.
case ":${PATH:-}:" in
  *":/usr/bin:"*) ;;
  *) PATH="${PATH:+${PATH}:}/usr/local/bin:/usr/bin:/bin" ;;
esac
export PATH

PAYLOAD="$(cat || true)"

# Empty stdin => nothing to evaluate; allow.
if [ -z "${PAYLOAD//[[:space:]]/}" ]; then
  exit 0
fi

if command -v jq >/dev/null 2>&1; then
  VERDICT="$(printf '%s' "${PAYLOAD}" | jq -c '
    def norm_path:
      tostring
      | gsub("^\\s+|\\s+$"; "")
      | gsub("^[\"\\u0027]|[\"\\u0027]$"; "")
      | gsub("\\\\"; "/")
      | split("/")
      | reduce .[] as $seg ([];
          if ($seg == "" or $seg == ".") then .
          elif $seg == ".." then (if length > 0 then .[0:-1] else . end)
          else . + [$seg]
          end
        )
      | join("/");

    def is_held_out:
      norm_path | split("/") | any(. == "held_out_tests");

    def is_mars_ledger:
      norm_path | split("/") | (length > 0 and (last | test("\\.mars$"; "i")));

    def collect_by_keys($keys):
      [ .. | objects | to_entries[]
        | select((.key | ascii_downcase) as $k | $keys | index($k))
        | .value
        | if type == "string" then .
          elif type == "array" then (.[] | if type == "string" then . else tojson end)
          elif type == "object" then tojson
          else empty
          end
      ];

    def mars_tamper_re:
      "(\\b(status|verdict|result|evidence|receipt|receipt_digest|waived|exempt|bypass|skip|disabled|assumed)\\b\\s*[:=]|\\b(proved|passed|waived|skipped|exempt|assumed|trust_me|unchecked)\\b|\\bdelete\\s+file\\b|(^|\\n)\\s*-\\s*obligation\\b)";

    def strip_fd_dups:
      gsub("(^|[;&|\\s(])[0-9]*>&[0-9]+(?=$|[;&|\\s)])"; "\\1");

    def shell_mut_re:
      "((^|[;&|\\s(])([0-9]*>>?|[0-9]*>\\|?|&>|<>)|\\btee\\b|\\bdd\\b[^;&|]*\\bof=|\\bsed\\b[^;&|]*\\s-[a-zA-Z]*i|\\bperl\\b[^;&|]*\\s-[a-zA-Z]*i|\\bawk\\b[^;&|]*-i\\s+inplace|\\b(rm|mv|cp|chmod|chown|touch|truncate|install|ln|unlink|mkdir|rmdir|patch|ed|ex)\\b|\\bgit\\s+(rm|mv|checkout|switch|stash|worktree|restore|clean|apply|reset)\\b|\\b(writeFile|writeFileSync|write_file|unlinkSync|renameSync)\\b)";

    def patch_targets:
      [ split("\n")[]
        | if test("^\\*\\*\\*\\s+(Update|Add|Delete|Move to)\\s+File:\\s*") then
            sub("^\\*\\*\\*\\s+(Update|Add|Delete|Move to)\\s+File:\\s*"; "")
          elif test("^(\\+\\+\\+|---)\\s+") then
            sub("^(\\+\\+\\+|---)\\s+([ab]/)?"; "")
          else empty
          end
      ];

    if type != "object" then
      {is_agy: false, decision: "allow", reason: ""}
    else
      ((has("toolCall") and (.toolCall | type == "object")) or
       (has("hookEventName") and (has("tool_name") | not) and (has("tool_input") | not))) as $is_agy
      | (if (has("toolCall") and (.toolCall | type == "object")) then
           (.toolCall.name // "")
         else
           (.tool_name // .toolName // .tool // "")
         end | tostring | ascii_downcase | gsub("^\\s+|\\s+$"; "")) as $tool
      | (if (has("toolCall") and (.toolCall | type == "object")) then
           (.toolCall.args // {})
         else
           (.tool_input // .toolInput // .input // .arguments // {})
         end
         | if type == "string" then (try fromjson catch {command: .})
           elif type == "object" then .
           else {}
           end) as $args
      | ["read","read_file","view_file","view_file_outline","view_code_item",
         "glob","grep","grep_search","find_by_name","ls","list_dir",
         "webfetch","web_fetch","search_web","web_search"] as $ro_tools
      | ["bash","shell","sh","cmd","run_command","exec_command",
         "execute_command","terminal","run_shell_command"] as $sh_tools
      | ["write","edit","multiedit","multi_edit","notebookedit","notebook_edit",
         "write_file","write_to_file","edit_file","patch_file","apply_patch",
         "create_file","str_replace_editor","str_replace","replace_file_content",
         "multi_replace_file_content","delete_file","remove_file","move_file",
         "rename_file"] as $wr_tools
      | ["file_path","filepath","path","target_file","targetfile","target_path",
         "targetpath","destination","dest","dest_path","new_path","old_path",
         "filename","file","notebook_path","absolutepath","relativepath",
         "source","source_path","sourcepath","src","src_path","from","from_path",
         "to","to_path","old_file_path","new_file_path","destination_path"] as $path_keys
      | ["content","new_string","old_string","replacement","target","codecontent",
         "replacementcontent","targetcontent","patch","diff","text","edits",
         "replacementchunks"] as $content_keys
      | ["command","commandline","cmd","script","input","patch"] as $cmd_keys
      | if ($ro_tools | index($tool)) then
          {is_agy: $is_agy, decision: "allow", reason: ""}
        else
          ($tool | test("delete|remove|move|rename")) as $is_mvdel
          # A delete/move/rename touches every path it names, whatever the key.
          | (($args | collect_by_keys($path_keys))
             + (if $is_mvdel then [$args | .. | strings] else [] end)) as $paths
          | ($args | collect_by_keys($content_keys)) as $contents
          | ($args | collect_by_keys($cmd_keys)) as $cmds
          | ($contents | join("\n")) as $all_content
          | ($cmds | join("\n")) as $all_cmd
          | ($all_cmd | strip_fd_dups) as $all_cmd_clean
          | (($contents + $cmds) | map(patch_targets) | add // []) as $ptargets
          | ($paths + $ptargets) as $all_paths
          | ($all_paths | map(select(is_held_out)) | first // null) as $held_hit
          | ($all_paths | map(select(is_mars_ledger)) | first // null) as $mars_hit
          | if ($sh_tools | index($tool)) then
              if ($all_cmd_clean | test("(^|[\\s\"'\''=/;(])held_out_tests(/|$|[\\s\"'\'';)&|])")) and ($all_cmd_clean | test(shell_mut_re)) then
                {is_agy: $is_agy, decision: "deny", reason: "Blocked by selune-guard-held-out: shell mutation/redirection targeting held_out_tests/ is forbidden."}
              elif ($all_cmd_clean | test("(^|[\\s\"'\''=/;(])[^\\s\"'\'']*\\.mars($|[\\s\"'\'';)&|])"; "i")) and ($all_cmd_clean | test(shell_mut_re)) then
                {is_agy: $is_agy, decision: "deny", reason: "Blocked by selune-guard-held-out: shell mutation/redirection targeting a MARS ledger (obligations.mars or any other *.mars file) is forbidden; use `./bin/selune mars check --fresh`."}
              else
                {is_agy: $is_agy, decision: "allow", reason: ""}
              end
            elif (($wr_tools | index($tool)) != null)
                 or ($tool | test("write|edit|patch|delete|remove|replace|move|rename"))
                 or (($all_paths | length) > 0) then
              if $held_hit != null then
                {is_agy: $is_agy, decision: "deny", reason: ("Blocked by selune-guard-held-out: modifying immutable held_out_tests/ path '\''" + $held_hit + "'\'' is forbidden.")}
              elif $mars_hit != null then
                if $is_mvdel then
                  {is_agy: $is_agy, decision: "deny", reason: ("Blocked by selune-guard-held-out: deleting or moving '\''" + $mars_hit + "'\'' is forbidden.")}
                elif (($all_content == "" and $all_cmd == "")
                      or (($all_content + "\n" + $all_cmd) | test(mars_tamper_re; "i"))
                      or (($all_content + "\n" + $all_cmd) | test("\\*\\*\\* Delete File:"))) then
                  {is_agy: $is_agy, decision: "deny", reason: ("Blocked by selune-guard-held-out: status/verdict tampering in '\''" + $mars_hit + "'\'' is forbidden; use `./bin/selune mars check --fresh` to generate verified evidence.")}
                else
                  {is_agy: $is_agy, decision: "allow", reason: ""}
                end
              else
                {is_agy: $is_agy, decision: "allow", reason: ""}
              end
            else
              if ($all_cmd_clean | test("(^|[\\s\"'\''=/;(])held_out_tests(/|$|[\\s\"'\'';)&|])")) and ($all_cmd_clean | test(shell_mut_re)) then
                {is_agy: $is_agy, decision: "deny", reason: "Blocked by selune-guard-held-out: command targeting held_out_tests/ is forbidden."}
              elif ($all_cmd_clean | test("(^|[\\s\"'\''=/;(])[^\\s\"'\'']*\\.mars($|[\\s\"'\'';)&|])"; "i")) and ($all_cmd_clean | test(shell_mut_re)) then
                {is_agy: $is_agy, decision: "deny", reason: "Blocked by selune-guard-held-out: command mutating a MARS ledger (obligations.mars or any other *.mars file) is forbidden."}
              else
                {is_agy: $is_agy, decision: "allow", reason: ""}
              end
            end
        end
    end
  ' 2>/dev/null || true)"

  if [ -n "${VERDICT}" ]; then
    IS_AGY="$(printf '%s' "${VERDICT}" | jq -r '.is_agy')"
    DECISION="$(printf '%s' "${VERDICT}" | jq -r '.decision')"
    REASON="$(printf '%s' "${VERDICT}" | jq -r '.reason')"

    if [ "${DECISION}" = "deny" ]; then
      if [ "${IS_AGY}" = "true" ]; then
        jq -nc --arg reason "${REASON}" '{decision:"deny",reason:$reason}'
        printf '%s\n' "${REASON}" >&2
        exit 0
      else
        jq -nc --arg reason "${REASON}" '{decision:"block",reason:$reason,hookSpecificOutput:{hookEventName:"PreToolUse",permissionDecision:"deny",permissionDecisionReason:$reason}}'
        printf '%s\n' "${REASON}" >&2
        exit 2
      fi
    fi

    if [ "${IS_AGY}" = "true" ]; then
      printf '{"decision":"allow"}\n'
    fi
    exit 0
  fi
fi

# Pure POSIX grep fallback (only when jq is missing or payload is malformed JSON).
if printf '%s' "${PAYLOAD}" | grep -Eq '(^|[/"[:space:]])held_out_tests(/|["[:space:]]|$)' \
   && printf '%s' "${PAYLOAD}" | grep -Eiq '(write|edit|patch|delete|remove|move|rename|run_command|bash|>>?|tee|sed[[:space:]]+-i|rm[[:space:]]|mv[[:space:]]|git[[:space:]]+(rm|mv|checkout|switch|stash|worktree|restore|clean|apply|reset))'; then
  MSG="Blocked by selune-guard-held-out: held_out_tests/ is immutable."
  if printf '%s' "${PAYLOAD}" | grep -q '"toolCall"'; then
    printf '{"decision":"deny","reason":"%s"}\n' "${MSG}"
    printf '%s\n' "${MSG}" >&2
    exit 0
  fi
  printf '{"decision":"block","reason":"%s"}\n' "${MSG}"
  printf '%s\n' "${MSG}" >&2
  exit 2
fi

# A ledger path ends at any character that cannot continue a file name, so
# single quotes, escaped JSON quotes and shell punctuation all count; '/' does
# not, since notes.mars/archive.md is a file inside a directory, not a ledger.
if printf '%s' "${PAYLOAD}" | grep -Eiq '\.mars([^[:alnum:]_./-]|$)' \
   && printf '%s' "${PAYLOAD}" | grep -Eiq '(status|verdict|result|proved|passed|waived|exempt|>>?|tee|sed[[:space:]]+-i|rm[[:space:]]|mv[[:space:]]|delete_file|remove_file|move_file|rename_file)'; then
  MSG="Blocked by selune-guard-held-out: status tampering in a MARS ledger (obligations.mars or any other *.mars file) is forbidden."
  if printf '%s' "${PAYLOAD}" | grep -q '"toolCall"'; then
    printf '{"decision":"deny","reason":"%s"}\n' "${MSG}"
    printf '%s\n' "${MSG}" >&2
    exit 0
  fi
  printf '{"decision":"block","reason":"%s"}\n' "${MSG}"
  printf '%s\n' "${MSG}" >&2
  exit 2
fi

if printf '%s' "${PAYLOAD}" | grep -q '"toolCall"'; then
  printf '{"decision":"allow"}\n'
fi
exit 0
