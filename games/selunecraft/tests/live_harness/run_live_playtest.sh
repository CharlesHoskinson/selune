#!/usr/bin/env bash
# Top-level orchestrator for SeluneCraft Tier 3 Live Testing Harness
# Invoked via `./bin/selune playtest-live [OPTIONS]`.
#
# Enforces host disk STOP flag, 8G memory / 2G swap cgroup scopes, scoped scratch
# under /mnt/ai-scratch (fallback $HOME/.cache/selune-live-harness) with guarded
# `"${VAR:?}"` EXIT cleanup, and strict 5-class evidence verdicts.
set -euo pipefail

HARNESS_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
GAME_DIR="$(cd "${HARNESS_DIR}/../.." && pwd)"
REPO_ROOT="$(cd "${GAME_DIR}/../.." && pwd)"

usage() {
  cat <<'EOF'
Usage: ./bin/selune playtest-live [OPTIONS]

Tier 3 live browser, PipeWire PCM/DSP, endurance, and fault-injection harness
for SeluneCraft (SOL-NAV-AUDIO-MODELING-SPEC.md Section 6).

Profiles & Options:
  --ci                                     Headless CI profile: preflight + F1-F9 faults only.
                                           Marks host PCM/Wayland lock/GPU pacing UNSUPPORTED_ENV
                                           and physical input OPEN_HOST_REQUIRED (never closes host claims).
  --physical-check                         Run guided 15 s physical input comparison (touchpad vs
                                           W+touchpad vs W+external mouse + focus recovery).
  --audio-mode=virtual-sink|live-speaker-monitor
                                           Host PipeWire capture mode (default: virtual-sink).
                                           live-speaker-monitor runs baseline virtual-sink (1024 & 2048)
                                           PLUS SoundWire speaker graph monitor (omarchy_speaker_tuning).
  --receipt OUT.json                       Write structured 5-class verification receipt JSON to OUT.json.
  --pcm-replay-out OUT.json                Write compact replayable PCM window artifact JSON (pinned in receipt digests).
  --skip-endurance                         Skip Layer 1/2 60 s endurance & PCM capture (leaves host gates open).
  --faults-only                            Run preflight + Layer 3 F1-F9 fault suite only.
  --site-root DIR                          Serve built SeluneCraft web bundle from DIR
                                           (default: games/selunecraft/web).
  -h, --help                               Show this help and exit 0.

Examples:
  ./bin/selune playtest-live --ci --receipt /tmp/ci-receipt.json
  ./bin/selune playtest-live --receipt /tmp/host-virtual-sink.json
  ./bin/selune playtest-live --physical-check --audio-mode=live-speaker-monitor --receipt release.json

Exit Codes:
  0  Every gate applicable to the selected profile passed (CI exit 0 never closes host claims).
  1  One or more applicable gates failed, disk-governor STOP flag is active, or runtime error occurred.
  2  Invalid CLI usage or schema validation failure.
EOF
}

CI_MODE=0
PHYSICAL_CHECK=0
AUDIO_MODE="virtual-sink"
RECEIPT_OUT=""
PCM_REPLAY_OUT=""
SKIP_ENDURANCE=0
FAULTS_ONLY=0
SITE_ROOT="${REPO_ROOT}/site"

while [ $# -gt 0 ]; do
  case "$1" in
    -h|--help)
      usage
      exit 0
      ;;
    --ci)
      CI_MODE=1
      shift
      ;;
    --physical-check)
      PHYSICAL_CHECK=1
      shift
      ;;
    --audio-mode=*)
      AUDIO_MODE="${1#--audio-mode=}"
      shift
      ;;
    --audio-mode)
      AUDIO_MODE="${2:?--audio-mode requires virtual-sink or live-speaker-monitor}"
      shift 2
      ;;
    --receipt=*)
      RECEIPT_OUT="${1#--receipt=}"
      shift
      ;;
    --receipt)
      RECEIPT_OUT="${2:?--receipt requires an output file path}"
      shift 2
      ;;
    --pcm-replay-out=*)
      PCM_REPLAY_OUT="${1#--pcm-replay-out=}"
      shift
      ;;
    --pcm-replay-out)
      PCM_REPLAY_OUT="${2:?--pcm-replay-out requires an output file path}"
      shift 2
      ;;
    --skip-endurance)
      SKIP_ENDURANCE=1
      shift
      ;;
    --faults-only)
      FAULTS_ONLY=1
      shift
      ;;
    --site-root=*)
      SITE_ROOT="${1#--site-root=}"
      shift
      ;;
    --site-root)
      SITE_ROOT="${2:?--site-root requires a directory path}"
      shift 2
      ;;
    *)
      echo "[playtest-live] ERROR: unknown option '$1'" >&2
      echo "Run './bin/selune playtest-live --help' for usage." >&2
      exit 2
      ;;
  esac
done

case "${AUDIO_MODE}" in
  virtual-sink|live-speaker-monitor) ;;
  *)
    echo "[playtest-live] ERROR: invalid --audio-mode '${AUDIO_MODE}' (expected virtual-sink or live-speaker-monitor)" >&2
    exit 2
    ;;
esac

if [ "${CI_MODE}" -eq 1 ] && [ "${PHYSICAL_CHECK}" -eq 1 ]; then
  echo "[playtest-live] ERROR: --ci cannot be combined with --physical-check" >&2
  exit 2
fi

# 1. Disk safety STOP flag check (mandatory before starting any work!)
RUNTIME_DIR="${XDG_RUNTIME_DIR:-/run/user/$(id -u)}"
for stop_flag in "/run/user/1000/disk-governor/STOP" "${RUNTIME_DIR}/disk-governor/STOP"; do
  if [ -e "${stop_flag}" ]; then
    echo "[playtest-live] BLOCKED: disk-governor STOP flag exists at ${stop_flag}. Free disk space first." >&2
    exit 1
  fi
done

if [ ! -d "${SITE_ROOT}" ]; then
  echo "[playtest-live] ERROR: --site-root directory does not exist: ${SITE_ROOT}" >&2
  exit 1
fi

# Determine profile & effective audio mode
if [ "${CI_MODE}" -eq 1 ]; then
  PROFILE="ci"
  EFFECTIVE_AUDIO_MODE="none"
elif [ "${FAULTS_ONLY}" -eq 1 ]; then
  PROFILE="faults_only"
  EFFECTIVE_AUDIO_MODE="none"
elif [ "${PHYSICAL_CHECK}" -eq 1 ] && [ "${AUDIO_MODE}" = "live-speaker-monitor" ]; then
  PROFILE="host_full_release"
  EFFECTIVE_AUDIO_MODE="live-speaker-monitor"
else
  PROFILE="host_virtual_sink"
  EFFECTIVE_AUDIO_MODE="${AUDIO_MODE}"
fi

# 2. Pick scoped scratch directory (/mnt/ai-scratch when healthy <80% used, else ~/.cache/selune-live-harness)
RUN_ID="run-$(date -u +%Y%m%dT%H%M%SZ)-$$"
SCRATCH_BASE=""
if [ -d "/mnt/ai-scratch" ] && [ -w "/mnt/ai-scratch" ]; then
  USE_PCT="$(df -P /mnt/ai-scratch 2>/dev/null | awk 'NR==2 {gsub("%","",$5); print $5}')"
  AVAIL_KB="$(df -Pk /mnt/ai-scratch 2>/dev/null | awk 'NR==2 {print $4}')"
  if [ -n "${USE_PCT}" ] && [ "${USE_PCT}" -lt 80 ] && [ -n "${AVAIL_KB}" ] && [ "${AVAIL_KB}" -ge 524288 ]; then
    SCRATCH_BASE="/mnt/ai-scratch/selune-live-harness"
  fi
fi
if [ -z "${SCRATCH_BASE}" ]; then
  SCRATCH_BASE="${HOME}/.cache/selune-live-harness"
fi

SCRATCH_DIR="${SCRATCH_BASE}/${RUN_ID}"
mkdir -p "${SCRATCH_DIR}/profile" "${SCRATCH_DIR}/wav" "${SCRATCH_DIR}/logs" "${SCRATCH_DIR}/results"

# Cleanup ONLY our own scoped scratch dir on every exit path (guarded ${VAR:?})
cleanup() {
  if [ -n "${SCRATCH_DIR:-}" ] && [ -d "${SCRATCH_DIR}" ]; then
    rm -rf "${SCRATCH_DIR:?}"
  fi
}
trap cleanup EXIT INT TERM

# 3. Capped scope runner (8G memory / 2G swap via systemd-run --user --scope)
MEMORY_CAPPED=0
if command -v systemd-run >/dev/null 2>&1 && systemd-run --user --scope -p MemoryMax=8G -p MemorySwapMax=2G -- true >/dev/null 2>&1; then
  MEMORY_CAPPED=1
fi

run_capped() {
  if [ "${MEMORY_CAPPED}" -eq 1 ]; then
    systemd-run --user --scope -p MemoryMax=8G -p MemorySwapMax=2G -- "$@"
  else
    "$@"
  fi
}

PREFLIGHT_JSON="${SCRATCH_DIR}/results/preflight.json"
PCM_1024_JSON="${SCRATCH_DIR}/results/pcm_1024.json"
PCM_2048_JSON="${SCRATCH_DIR}/results/pcm_2048.json"
PCM_SPEAKER_JSON="${SCRATCH_DIR}/results/pcm_speaker.json"
PCM_REPLAY_1024_JSON="${SCRATCH_DIR}/results/pcm_replay_1024.json"
PCM_REPLAY_2048_JSON="${SCRATCH_DIR}/results/pcm_replay_2048.json"
PCM_REPLAY_SPEAKER_JSON="${SCRATCH_DIR}/results/pcm_replay_speaker.json"
ENDURANCE_JSON="${SCRATCH_DIR}/results/endurance.json"
FAULTS_JSON="${SCRATCH_DIR}/results/faults.json"
PHYSICAL_JSON="${SCRATCH_DIR}/results/physical.json"

echo "[playtest-live] run_id=${RUN_ID} profile=${PROFILE} audio_mode=${EFFECTIVE_AUDIO_MODE} memory_capped=${MEMORY_CAPPED}" >&2
echo "[playtest-live] scratch=${SCRATCH_DIR} site_root=${SITE_ROOT}" >&2

# 4. Step 1: Read-only host preflight
set +e
python3 "${HARNESS_DIR}/preflight_host.py" \
  --site-root "${SITE_ROOT}" \
  --out "${PREFLIGHT_JSON}" >/dev/null
PREFLIGHT_RC=$?
set -e
if [ "${PREFLIGHT_RC}" -ne 0 ]; then
  echo "[playtest-live] WARNING: preflight_host.py exited ${PREFLIGHT_RC} (see preflight JSON in receipt)" >&2
fi

PLAYTEST_BOT="${HARNESS_DIR}/playtest_bot.mjs"
FAULT_SUITE="${HARNESS_DIR}/fault_suite.mjs"
PW_CAPTURE="${HARNESS_DIR}/pw_sink_capture.sh"
ANALYZE_PCM="${HARNESS_DIR}/analyze_pcm.py"
VERDICT_PY="${HARNESS_DIR}/verdict.py"

run_pcm_endurance_pass() {
  local mode="$1"
  local quantum="$2"
  local tag="$3"
  local out_pcm_json="$4"
  local out_endurance_json="$5"
  local out_replay_json="$6"

  local wav_path="${SCRATCH_DIR}/wav/${tag}.wav"
  local pw_log="${SCRATCH_DIR}/logs/pw_top_${tag}.log"
  local meta_json="${SCRATCH_DIR}/logs/capture_meta_${tag}.json"
  local timeline_json="${SCRATCH_DIR}/logs/timeline_${tag}.json"
  local prof_dir="${SCRATCH_DIR}/profile/${tag}"
  local sink_name=""
  if [ "${mode}" = "virtual-sink" ]; then
    sink_name="selune_live_sink_$$_${quantum}"
  fi

  mkdir -p "${prof_dir}"

  if [ ! -f "${PLAYTEST_BOT}" ]; then
    python3 - "${out_endurance_json}" "${out_pcm_json}" "${PLAYTEST_BOT}" <<'PY'
import json, sys
from pathlib import Path
e_out, p_out, bot = sys.argv[1:4]
msg = f"Layer 2 driver missing: {bot} (expected from Cell 12)"
Path(e_out).write_text(json.dumps({"passed": False, "error": msg}, indent=2) + "\n", encoding="utf-8")
Path(p_out).write_text(json.dumps({"passed": False, "failing_gates": ["missing_playtest_bot"], "error": msg}, indent=2) + "\n", encoding="utf-8")
PY
    return 0
  fi

  local cap_args=(
    --mode "${mode}"
    --quantum "${quantum}"
    --rate 48000
    --out-wav "${wav_path}"
    --pw-top-log "${pw_log}"
    --meta-out "${meta_json}"
  )
  if [ -n "${sink_name}" ]; then
    cap_args+=(--sink-name "${sink_name}")
  fi

  echo "[playtest-live] Layer 1+2 (${tag}): mode=${mode} quantum=${quantum}/48000" >&2
  set +e
  SELUNE_SITE_ROOT="${SITE_ROOT}" \
  SELUNE_OUT_JSON="${out_endurance_json}" \
  SELUNE_TIMELINE_JSON="${timeline_json}" \
  SELUNE_PROFILE_DIR="${prof_dir}" \
  SELUNE_AUDIO_MODE="${mode}" \
  SELUNE_QUANTUM="${quantum}" \
    run_capped "${PW_CAPTURE}" "${cap_args[@]}" -- \
      node "${PLAYTEST_BOT}" \
        --site-root "${SITE_ROOT}" \
        --out "${out_endurance_json}" \
        --timeline-out "${timeline_json}" \
        --profile-dir "${prof_dir}" \
        --quantum "${quantum}" \
        --audio-mode "${mode}"
  local bot_rc=$?
  set -e
  echo "[playtest-live] Layer 1+2 (${tag}) completed (exit=${bot_rc}); running analyze_pcm.py" >&2

  # Resolve effective sink name from capture metadata if live-speaker-monitor
  if [ -z "${sink_name}" ] && [ -f "${meta_json}" ]; then
    sink_name="$(python3 -c 'import json,sys; print(json.load(open(sys.argv[1])).get("sink_name",""))' "${meta_json}" 2>/dev/null || true)"
  fi

  local analyze_args=(
    --wav "${wav_path}"
    --pw-top-log "${pw_log}"
    --audio-mode "${mode}"
    --require-sync
    --out "${out_pcm_json}"
    --replay-out "${out_replay_json}"
    --quiet
  )
  if [ "${mode}" = "virtual-sink" ]; then
    analyze_args+=(--expected-quantum "${quantum}")
  fi
  [ -n "${sink_name}" ] && analyze_args+=(--sink-name "${sink_name}")
  [ -f "${timeline_json}" ] && analyze_args+=(--timeline "${timeline_json}")
  [ -f "${meta_json}" ] && analyze_args+=(--capture-meta "${meta_json}")

  if [ -f "${wav_path}" ] && [ -s "${wav_path}" ]; then
    set +e
    python3 "${ANALYZE_PCM}" "${analyze_args[@]}"
    set -e
  else
    python3 - "${out_pcm_json}" "${wav_path}" <<'PY'
import json, sys
from pathlib import Path
Path(sys.argv[1]).write_text(
    json.dumps({"passed": False, "failing_gates": ["missing_capture_wav"], "error": f"missing or empty WAV: {sys.argv[2]}"}, indent=2) + "\n",
    encoding="utf-8",
)
PY
  fi

  # Remove temporary WAV & browser profile immediately after analysis to keep scratch lean
  [ -f "${wav_path}" ] && rm -f "${wav_path:?}"
  [ -d "${prof_dir}" ] && rm -rf "${prof_dir:?}"
}

# 5. Layer 1 + Layer 2 host passes (skipped in --ci, --faults-only, --skip-endurance)
if [ "${CI_MODE}" -eq 0 ] && [ "${FAULTS_ONLY}" -eq 0 ] && [ "${SKIP_ENDURANCE}" -eq 0 ]; then
  run_pcm_endurance_pass "virtual-sink" 1024 "virtual_1024" "${PCM_1024_JSON}" "${ENDURANCE_JSON}" "${PCM_REPLAY_1024_JSON}"
  run_pcm_endurance_pass "virtual-sink" 2048 "virtual_2048" "${PCM_2048_JSON}" "${SCRATCH_DIR}/results/endurance_2048.json" "${PCM_REPLAY_2048_JSON}"

  if [ "${EFFECTIVE_AUDIO_MODE}" = "live-speaker-monitor" ]; then
    run_pcm_endurance_pass "live-speaker-monitor" 1024 "speaker_1024" "${PCM_SPEAKER_JSON}" "${SCRATCH_DIR}/results/endurance_speaker.json" "${PCM_REPLAY_SPEAKER_JSON}"
  fi
fi

# 6. Optional guided 15 s physical input check (--physical-check)
if [ "${PHYSICAL_CHECK}" -eq 1 ]; then
  PHYS_PROF="${SCRATCH_DIR}/profile/physical"
  mkdir -p "${PHYS_PROF}"
  if [ -f "${PLAYTEST_BOT}" ]; then
    echo "[playtest-live] Running guided 15 s physical input comparison..." >&2
    set +e
    SELUNE_SITE_ROOT="${SITE_ROOT}" \
    SELUNE_OUT_JSON="${PHYSICAL_JSON}" \
    SELUNE_PROFILE_DIR="${PHYS_PROF}" \
    SELUNE_PHYSICAL_CHECK=1 \
      run_capped node "${PLAYTEST_BOT}" \
        --site-root "${SITE_ROOT}" \
        --out "${PHYSICAL_JSON}" \
        --profile-dir "${PHYS_PROF}" \
        --physical-check
    set -e
  else
    python3 - "${PHYSICAL_JSON}" "${PLAYTEST_BOT}" <<'PY'
import json, sys
from pathlib import Path
Path(sys.argv[1]).write_text(
    json.dumps({"passed": False, "error": f"Layer 2 driver missing for --physical-check: {sys.argv[2]}"}, indent=2) + "\n",
    encoding="utf-8",
)
PY
  fi
  [ -d "${PHYS_PROF}" ] && rm -rf "${PHYS_PROF:?}"
fi

# 7. Layer 3: Deterministic Fault Matrix (F1-F9)
FAULTS_PROF="${SCRATCH_DIR}/profile/faults"
mkdir -p "${FAULTS_PROF}"
if [ -f "${FAULT_SUITE}" ]; then
  echo "[playtest-live] Layer 3: running fault_suite.mjs (F1-F9)..." >&2
  fault_args=(
    --site-root "${SITE_ROOT}"
    --out "${FAULTS_JSON}"
    --profile-dir "${FAULTS_PROF}"
  )
  [ "${CI_MODE}" -eq 1 ] && fault_args+=(--ci)
  set +e
  SELUNE_SITE_ROOT="${SITE_ROOT}" \
  SELUNE_OUT_JSON="${FAULTS_JSON}" \
  SELUNE_PROFILE_DIR="${FAULTS_PROF}" \
  SELUNE_CI="${CI_MODE}" \
    run_capped node "${FAULT_SUITE}" "${fault_args[@]}"
  set -e
else
  python3 - "${FAULTS_JSON}" "${FAULT_SUITE}" <<'PY'
import json, sys
from pathlib import Path
Path(sys.argv[1]).write_text(
    json.dumps({"passed": False, "error": f"Layer 3 driver missing: {sys.argv[2]} (expected from Cell 12)", "scenarios": {}}, indent=2) + "\n",
    encoding="utf-8",
)
PY
fi
[ -d "${FAULTS_PROF}" ] && rm -rf "${FAULTS_PROF:?}"

# 8. Aggregate 5-class verdict & write final receipt
VERDICT_ARGS=(
  --profile "${PROFILE}"
  --audio-mode "${EFFECTIVE_AUDIO_MODE}"
  --run-id "${RUN_ID}"
  --site-root "${SITE_ROOT}"
  --preflight "${PREFLIGHT_JSON}"
  --faults "${FAULTS_JSON}"
  --schema "${HARNESS_DIR}/schemas/report.schema.json"
)
[ "${PHYSICAL_CHECK}" -eq 1 ] && VERDICT_ARGS+=(--physical-check)
[ "${SKIP_ENDURANCE}" -eq 1 ] && VERDICT_ARGS+=(--skip-endurance)
[ "${MEMORY_CAPPED}" -eq 1 ] && VERDICT_ARGS+=(--memory-capped)
[ -f "${PCM_1024_JSON}" ] && VERDICT_ARGS+=(--pcm-1024 "${PCM_1024_JSON}")
[ -f "${PCM_2048_JSON}" ] && VERDICT_ARGS+=(--pcm-2048 "${PCM_2048_JSON}")
[ -f "${PCM_SPEAKER_JSON}" ] && VERDICT_ARGS+=(--pcm-speaker "${PCM_SPEAKER_JSON}")
[ -f "${PCM_REPLAY_1024_JSON}" ] && VERDICT_ARGS+=(--pcm-replay-1024 "${PCM_REPLAY_1024_JSON}")
[ -f "${PCM_REPLAY_2048_JSON}" ] && VERDICT_ARGS+=(--pcm-replay-2048 "${PCM_REPLAY_2048_JSON}")
[ -f "${PCM_REPLAY_SPEAKER_JSON}" ] && VERDICT_ARGS+=(--pcm-replay-speaker "${PCM_REPLAY_SPEAKER_JSON}")
[ -n "${PCM_REPLAY_OUT}" ] && VERDICT_ARGS+=(--pcm-replay-out "${PCM_REPLAY_OUT}")
[ -f "${ENDURANCE_JSON}" ] && VERDICT_ARGS+=(--endurance "${ENDURANCE_JSON}")
[ -f "${PHYSICAL_JSON}" ] && VERDICT_ARGS+=(--physical "${PHYSICAL_JSON}")

if [ -n "${RECEIPT_OUT}" ]; then
  VERDICT_ARGS+=(--out "${RECEIPT_OUT}" --quiet)
fi

set +e
python3 "${VERDICT_PY}" "${VERDICT_ARGS[@]}"
VERDICT_RC=$?
set -e

if [ -n "${RECEIPT_OUT}" ] && [ -f "${RECEIPT_OUT}" ]; then
  echo "[playtest-live] receipt written to ${RECEIPT_OUT} (exit=${VERDICT_RC})" >&2
fi

exit "${VERDICT_RC}"
