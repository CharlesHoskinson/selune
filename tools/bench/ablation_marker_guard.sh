#!/usr/bin/env bash
# Silverfire v0.4.0 — CFP-020 Ablation & Benchmark-Only Switch ELF Guard
# Requirements: CFP-020, SFC-006, SFC-036
#
# Modes:
#   --mode release   (default): Reject any ELF containing the CFP-020 non-production
#                    ablation marker (SELUNE_NONPROD_ABLATION_ARTIFACT) or any
#                    forbidden benchmark-only / test-hook posture switch.
#   --mode ablation  Verify that an ablation/instrumented ELF explicitly embeds
#                    SELUNE_NONPROD_ABLATION_ARTIFACT (symbol + section/string),
#                    has a valid GNU Build-ID, and (when --production-build-id
#                    is supplied) does NOT reuse the production Build-ID.
#
# Exit codes:
#   0  Guard passed
#   1  Guard rejected artifact (fail-closed)
#   2  Usage error

set -euo pipefail

MODE="release"
JSON_OUT=0
PROD_BUILD_ID=""
PROD_SHA256=""
TARGETS=()

while [[ $# -gt 0 ]]; do
  case "$1" in
    --mode)
      MODE="${2:-}"
      shift 2
      ;;
    --production-build-id)
      PROD_BUILD_ID="${2:-}"
      shift 2
      ;;
    --production-sha256)
      PROD_SHA256="${2:-}"
      shift 2
      ;;
    --json)
      JSON_OUT=1
      shift
      ;;
    -h|--help)
      echo "Usage: $0 [--mode release|ablation] [--production-build-id HEX] [--production-sha256 HEX] [--json] <elf-path>..."
      exit 0
      ;;
    --)
      shift
      while [[ $# -gt 0 ]]; do
        TARGETS+=("$1")
        shift
      done
      ;;
    -*)
      echo "Unknown option: $1" >&2
      exit 2
      ;;
    *)
      TARGETS+=("$1")
      shift
      ;;
  esac
done

if [[ "$MODE" != "release" && "$MODE" != "ablation" ]]; then
  echo "Invalid --mode '$MODE' (expected 'release' or 'ablation')" >&2
  exit 2
fi

if [[ ${#TARGETS[@]} -eq 0 ]]; then
  echo "No ELF target paths provided" >&2
  exit 2
fi

for tool in readelf nm strings sha256sum grep awk; do
  if ! command -v "$tool" >/dev/null 2>&1; then
    echo "Required tool missing: $tool" >&2
    exit 1
  fi
done

PRIMARY_MARKER="SELUNE_NONPROD_ABLATION_ARTIFACT"
ABLATION_SECTION=".selune_nonprod_ablation"

# Digest-pinned CFP-020 inventory of forbidden non-production / benchmark-only
# posture switches and test fault-injection hooks.
FORBIDDEN_RELEASE_SYMBOLS=(
  "SELUNE_NONPROD_ABLATION_ARTIFACT"
  "SELUNE_ABLATION_STAGE_HOOK"
  "SELUNE_BENCH_ONLY_SWITCH"
  "SELUNE_NONPROD_SYNTHETIC_ONLY"
  "mbcrypto_test_sign_scalar_with_verify_r_flag"
  "mbcrypto_test_set_force_mlock_fail"
  "mbcrypto_test_set_force_scratch_wipe_verify_fail"
  "mbcrypto_test_set_force_wipe_verify_fail_mask"
  "mbcrypto_test_set_skip_wipe_mask"
  "sfj_test_set_arm_dit_override"
)

json_escape() {
  local s="$1"
  s="${s//\\/\\\\}"
  s="${s//\"/\\\"}"
  s="${s//$'\n'/\\n}"
  printf '%s' "$s"
}

OVERALL_RC=0
RESULT_ENTRIES=()

for elf in "${TARGETS[@]}"; do
  reasons=()
  sym_hits=()
  str_hits=()
  sec_hits=()
  build_id=""
  elf_sha=""

  if [[ ! -f "$elf" || ! -r "$elf" ]]; then
    reasons+=("unreadable_or_missing_file")
    OVERALL_RC=1
  else
    elf_sha="$(sha256sum "$elf" | awk '{print $1}')"
    if ! readelf -h "$elf" >/dev/null 2>&1; then
      reasons+=("not_valid_elf")
      OVERALL_RC=1
    else
      build_id="$(readelf -n "$elf" 2>/dev/null | awk '/Build ID:/ {print $3; exit}' || true)"

      # Gather symbol tables (static + dynamic; tolerate stripped binaries cleanly).
      all_syms="$({
        nm -a "$elf" 2>/dev/null || true
        nm -D "$elf" 2>/dev/null || true
        readelf -Ws "$elf" 2>/dev/null || true
      })"
      all_secs="$(readelf -SW "$elf" 2>/dev/null || true)"
      all_strs="$(strings -a "$elf" 2>/dev/null || true)"

      if grep -Fq "$ABLATION_SECTION" <<< "$all_secs"; then
        sec_hits+=("$ABLATION_SECTION")
      fi

      for tok in "${FORBIDDEN_RELEASE_SYMBOLS[@]}"; do
        if grep -Fq "$tok" <<< "$all_syms"; then
          sym_hits+=("$tok")
        fi
        if grep -Fq "$tok" <<< "$all_strs"; then
          str_hits+=("$tok")
        fi
      done

      if [[ "$MODE" == "release" ]]; then
        if [[ ${#sym_hits[@]} -gt 0 ]]; then
          reasons+=("forbidden_symbol_in_release_elf:${sym_hits[*]}")
          OVERALL_RC=1
        fi
        if [[ ${#str_hits[@]} -gt 0 ]]; then
          reasons+=("forbidden_marker_string_in_release_elf:${str_hits[*]}")
          OVERALL_RC=1
        fi
        if [[ ${#sec_hits[@]} -gt 0 ]]; then
          reasons+=("forbidden_ablation_section_in_release_elf:${sec_hits[*]}")
          OVERALL_RC=1
        fi
      else
        # ablation mode: require explicit CFP-020 marker presence + distinct identity.
        has_marker_sym=0
        for h in "${sym_hits[@]}"; do
          if [[ "$h" == "$PRIMARY_MARKER" ]]; then
            has_marker_sym=1
            break
          fi
        done
        has_marker_str=0
        for h in "${str_hits[@]}"; do
          if [[ "$h" == "$PRIMARY_MARKER" ]]; then
            has_marker_str=1
            break
          fi
        done
        if [[ "$has_marker_sym" -ne 1 ]]; then
          reasons+=("missing_ablation_marker_symbol:$PRIMARY_MARKER")
          OVERALL_RC=1
        fi
        if [[ "$has_marker_str" -ne 1 ]]; then
          reasons+=("missing_ablation_marker_string:$PRIMARY_MARKER")
          OVERALL_RC=1
        fi
        if [[ ${#sec_hits[@]} -eq 0 ]]; then
          reasons+=("missing_ablation_section:$ABLATION_SECTION")
          OVERALL_RC=1
        fi
        if [[ -z "$build_id" ]]; then
          reasons+=("missing_ablation_gnu_build_id")
          OVERALL_RC=1
        fi
        if [[ -n "$PROD_BUILD_ID" && "$build_id" == "$PROD_BUILD_ID" ]]; then
          reasons+=("ablation_reuses_production_build_id")
          OVERALL_RC=1
        fi
        if [[ -n "$PROD_SHA256" && "$elf_sha" == "$PROD_SHA256" ]]; then
          reasons+=("ablation_reuses_production_sha256")
          OVERALL_RC=1
        fi
      fi
    fi
  fi

  status="pass"
  if [[ ${#reasons[@]} -gt 0 ]]; then
    status="rejected"
  fi

  if [[ "$JSON_OUT" -eq 1 ]]; then
    reasons_json="["
    for i in "${!reasons[@]}"; do
      [[ $i -gt 0 ]] && reasons_json+=","
      reasons_json+="\"$(json_escape "${reasons[$i]}")\""
    done
    reasons_json+="]"

    syms_json="["
    for i in "${!sym_hits[@]}"; do
      [[ $i -gt 0 ]] && syms_json+=","
      syms_json+="\"$(json_escape "${sym_hits[$i]}")\""
    done
    syms_json+="]"

    strs_json="["
    for i in "${!str_hits[@]}"; do
      [[ $i -gt 0 ]] && strs_json+=","
      strs_json+="\"$(json_escape "${str_hits[$i]}")\""
    done
    strs_json+="]"

    secs_json="["
    for i in "${!sec_hits[@]}"; do
      [[ $i -gt 0 ]] && secs_json+=","
      secs_json+="\"$(json_escape "${sec_hits[$i]}")\""
    done
    secs_json+="]"

    RESULT_ENTRIES+=("{\"path\":\"$(json_escape "$elf")\",\"mode\":\"$MODE\",\"status\":\"$status\",\"sha256\":\"$elf_sha\",\"gnu_build_id\":\"$build_id\",\"matched_symbols\":$syms_json,\"matched_strings\":$strs_json,\"matched_sections\":$secs_json,\"reasons\":$reasons_json}")
  else
    if [[ "$status" == "pass" ]]; then
      echo "CFP-020 GUARD PASS [mode=$MODE] $elf (sha256=${elf_sha:0:16}..., build_id=${build_id:-none})"
    else
      echo "CFP-020 GUARD REJECT [mode=$MODE] $elf: ${reasons[*]}" >&2
    fi
  fi
done

if [[ "$JSON_OUT" -eq 1 ]]; then
  overall_status="pass"
  [[ "$OVERALL_RC" -ne 0 ]] && overall_status="rejected"
  printf '{"schema":"silverfire.cfp020.ablation-guard.v1","mode":"%s","status":"%s","primary_marker":"%s","artifacts":[' "$MODE" "$overall_status" "$PRIMARY_MARKER"
  for i in "${!RESULT_ENTRIES[@]}"; do
    [[ $i -gt 0 ]] && printf ','
    printf '%s' "${RESULT_ENTRIES[$i]}"
  done
  printf ']}\n'
fi

exit "$OVERALL_RC"
