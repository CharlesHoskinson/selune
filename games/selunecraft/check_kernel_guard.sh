#!/usr/bin/env bash
set -euo pipefail

# Gap MB3 — SelûneCraft Kernel Guard Lint (pure bash, zero Python)
#
# Scans MoonBit gameplay source files under games/selunecraft/src/ (excluding
# *_wbtest.mbt, *_test.mbt, src/survival/kernel/, src/web/save.mbt, and struct
# literals) and fails non-zero if:
#   1. Any gameplay code path mutates `.health` directly outside:
#        - verified damage through `@kernel.apply_damage(...)`
#        - allowed player respawn/reset (`self.health = MAX_VITAL` in survival/vitals.mbt)
#        - allowed positive regeneration (`self.health = @kernel.clamp_vital(self.health + ...)` in survival/vitals.mbt)
#   2. Any `@kernel.apply_damage(...)` call site lacks a nearby `@kernel.clamp_vital(`
#      precondition clamp.

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
SRC_DIR="${1:-${SCRIPT_DIR}/src}"

if [[ ! -d "${SRC_DIR}" ]]; then
  echo "ERROR: source directory not found: ${SRC_DIR}" >&2
  exit 2
fi

SRC_DIR="$(cd "${SRC_DIR}" && pwd)"

scanned_files=0
allowed_mutations=0
apply_damage_sites=0
violations=0

mapfile -t mbt_files < <(find "${SRC_DIR}" -type f -name '*.mbt' | LC_ALL=C sort)

re_health_mut='\.health[[:space:]]*([+*/-]?=)([^=]|$)'
re_kernel_dmg='\.health[[:space:]]*=[[:space:]]*@kernel\.apply_damage\('
re_reset='self\.health[[:space:]]*=[[:space:]]*(MAX_VITAL|@kernel\.clamp_vital\(MAX_VITAL\))[[:space:]]*$'
re_heal='self\.health[[:space:]]*=[[:space:]]*@kernel\.clamp_vital\(self\.health[[:space:]]*\+[[:space:]]*[0-9A-Za-z_]+\)[[:space:]]*$'

for file in "${mbt_files[@]}"; do
  rel="${file#"${SRC_DIR}/"}"

  # Exclusions: unit tests, verified kernel itself, and save-restore deserializer
  case "${rel}" in
    *_wbtest.mbt|*_test.mbt) continue ;;
    survival/kernel/*|*/survival/kernel/*) continue ;;
    web/save.mbt|*/web/save.mbt) continue ;;
  esac

  scanned_files=$((scanned_files + 1))

  lineno=0
  recent_lines=("" "" "" "" "" "")

  while IFS= read -r raw_line || [[ -n "${raw_line}" ]]; do
    lineno=$((lineno + 1))
    # Strip // line comments (does not affect string-free gameplay code lines)
    code="${raw_line%%//*}"

    # Check 1: raw `.health` assignment mutation (excludes struct literals `health:` and `==`/`!=`/`<=`/`>=`)
    if [[ "${code}" =~ ${re_health_mut} ]]; then
      allowed=0

      # (a) Verified damage via @kernel.apply_damage(...)
      if [[ "${code}" =~ ${re_kernel_dmg} ]]; then
        allowed=1
      # (b) Allowed player respawn/reset in survival/vitals.mbt
      elif [[ "${rel}" == "survival/vitals.mbt" || "${rel}" == */survival/vitals.mbt ]] && \
           [[ "${code}" =~ ${re_reset} ]]; then
        allowed=1
      # (c) Allowed positive natural regeneration heal in survival/vitals.mbt
      elif [[ "${rel}" == "survival/vitals.mbt" || "${rel}" == */survival/vitals.mbt ]] && \
           [[ "${code}" =~ ${re_heal} ]]; then
        allowed=1
      fi

      if [[ "${allowed}" -eq 1 ]]; then
        allowed_mutations=$((allowed_mutations + 1))
      else
        echo "VIOLATION [raw .health mutation]: ${rel}:${lineno}: ${raw_line}" >&2
        violations=$((violations + 1))
      fi
    fi

    # Check 2: every @kernel.apply_damage(arg1, ...) call site must clamp the EXACT
    # first argument via @kernel.clamp_vital( — either inline or bound to the exact
    # variable `let <arg1> = @kernel.clamp_vital(...)` in the preceding 6 lines (`Audit3 P1-6`).
    if [[ "${code}" == *"@kernel.apply_damage("* ]]; then
      apply_damage_sites=$((apply_damage_sites + 1))
      has_clamp=0
      after_call="${code#*@kernel.apply_damage(}"
      first_arg="${after_call%%,*}"
      # Trim leading/trailing whitespace
      first_arg="${first_arg#"${first_arg%%[![:space:]]*}"}"
      first_arg="${first_arg%"${first_arg##*[![:space:]]}"}"
      if [[ "${first_arg}" == "@kernel.clamp_vital("* ]]; then
        has_clamp=1
      elif [[ "${first_arg}" =~ ^[A-Za-z_][A-Za-z0-9_]*$ ]]; then
        re_bind_exact="(^|[^A-Za-z0-9_])(let[[:space:]]+(mut[[:space:]]+)?)?${first_arg}[[:space:]]*=[[:space:]]*@kernel\.clamp_vital\("
        re_any_assign="(^|[^A-Za-z0-9_])(let[[:space:]]+(mut[[:space:]]+)?)?${first_arg}[[:space:]]*([+*/-]?=)([^=]|$)"
        # Check same-line statements preceding @kernel.apply_damage( first (`Audit5 P1-4`)
        before_call="${code%%@kernel.apply_damage(*}"
        same_line_resolved=0
        IFS=';' read -ra pre_stmts <<< "${before_call}"
        for ((sidx = ${#pre_stmts[@]} - 1; sidx >= 0; sidx--)); do
          stmt="${pre_stmts[${sidx}]}"
          if [[ "${stmt}" =~ ${re_bind_exact} ]]; then
            has_clamp=1
            same_line_resolved=1
            break
          elif [[ "${stmt}" =~ ${re_any_assign} ]]; then
            has_clamp=0
            same_line_resolved=1
            break
          fi
        done
        # Otherwise scan preceding 6 lines NEWEST -> OLDEST so a reassignment after clamping fails closed
        if [[ "${same_line_resolved}" -eq 0 ]]; then
          for ((idx = ${#recent_lines[@]} - 1; idx >= 0; idx--)); do
            prev="${recent_lines[${idx}]}"
            if [[ "${prev}" =~ ${re_bind_exact} ]]; then
              has_clamp=1
              break
            elif [[ "${prev}" =~ ${re_any_assign} ]]; then
              has_clamp=0
              break
            fi
          done
        fi
      fi
      if [[ "${has_clamp}" -eq 0 ]]; then
        echo "VIOLATION [unclamped @kernel.apply_damage arg '${first_arg}']: ${rel}:${lineno}: ${raw_line}" >&2
        violations=$((violations + 1))
      fi
    fi

    # Shift 6-line sliding window of recent non-comment code lines
    recent_lines=("${recent_lines[1]}" "${recent_lines[2]}" "${recent_lines[3]}" "${recent_lines[4]}" "${recent_lines[5]}" "${code}")
  done < "${file}"
done

echo "check_kernel_guard: scanned=${scanned_files} allowed_health_writes=${allowed_mutations} apply_damage_sites=${apply_damage_sites} violations=${violations}"
if [[ "${violations}" -ne 0 ]]; then
  echo "FAIL: ${violations} kernel guard violation(s) detected." >&2
  exit 1
fi
echo "PASS: 0 kernel guard violations."
