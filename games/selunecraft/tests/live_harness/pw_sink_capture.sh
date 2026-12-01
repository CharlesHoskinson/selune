#!/usr/bin/env bash
# Layer 1a: Isolated PipeWire virtual-sink (or live speaker monitor) audio capture
# and 1 Hz pw-top xrun logger for SeluneCraft Tier 3 live harness.
#
# Creates a private 48 kHz stereo s16le null sink via `pactl load-module module-null-sink`,
# routes ONLY the wrapped test command via PULSE_SINK + PIPEWIRE_LATENCY, captures its
# monitor stream to a 48 kHz stereo s16le WAV, logs 1 Hz `pw-top -b -n 1` snapshots,
# and unloads ONLY its own module ID on every exit path.
set -euo pipefail

usage() {
  cat <<'EOF'
Usage: pw_sink_capture.sh [OPTIONS] -- <command> [args...]

Options:
  --mode <virtual-sink|live-speaker-monitor>  Capture mode (default: virtual-sink)
  --quantum <frames>                          Nominal PipeWire quantum (default: 1024; e.g. 1024 or 2048)
  --rate <hz>                                 Sample rate in Hz (default: 48000)
  --out-wav <path>                            Output 48 kHz stereo s16le WAV path (required)
  --pw-top-log <path>                         Output 1 Hz pw-top snapshot log path (required)
  --meta-out <path>                           Optional JSON metadata output path
  --sink-name <name>                          Explicit sink name (default: private null sink or omarchy_speaker_tuning)
  --recorder <parec|pw-record>                Capture tool (default: auto, prefers pw-record)
  -h, --help                                  Show this help and exit 0
EOF
}

MODE="virtual-sink"
QUANTUM="1024"
RATE="48000"
OUT_WAV=""
PW_TOP_LOG=""
META_OUT=""
SINK_NAME=""
RECORDER="auto"

while [ $# -gt 0 ]; do
  case "$1" in
    -h|--help)
      usage
      exit 0
      ;;
    --mode)
      MODE="${2:?--mode requires a value}"
      shift 2
      ;;
    --mode=*)
      MODE="${1#--mode=}"
      shift
      ;;
    --quantum)
      QUANTUM="${2:?--quantum requires a value}"
      shift 2
      ;;
    --quantum=*)
      QUANTUM="${1#--quantum=}"
      shift
      ;;
    --rate)
      RATE="${2:?--rate requires a value}"
      shift 2
      ;;
    --rate=*)
      RATE="${1#--rate=}"
      shift
      ;;
    --out-wav)
      OUT_WAV="${2:?--out-wav requires a path}"
      shift 2
      ;;
    --out-wav=*)
      OUT_WAV="${1#--out-wav=}"
      shift
      ;;
    --pw-top-log)
      PW_TOP_LOG="${2:?--pw-top-log requires a path}"
      shift 2
      ;;
    --pw-top-log=*)
      PW_TOP_LOG="${1#--pw-top-log=}"
      shift
      ;;
    --meta-out)
      META_OUT="${2:?--meta-out requires a path}"
      shift 2
      ;;
    --meta-out=*)
      META_OUT="${1#--meta-out=}"
      shift
      ;;
    --sink-name)
      SINK_NAME="${2:?--sink-name requires a name}"
      shift 2
      ;;
    --sink-name=*)
      SINK_NAME="${1#--sink-name=}"
      shift
      ;;
    --recorder)
      RECORDER="${2:?--recorder requires parec or pw-record}"
      shift 2
      ;;
    --recorder=*)
      RECORDER="${1#--recorder=}"
      shift
      ;;
    --)
      shift
      break
      ;;
    *)
      echo "[pw_sink_capture] ERROR: unknown option '$1'" >&2
      usage >&2
      exit 2
      ;;
  esac
done

if [ $# -eq 0 ]; then
  echo "[pw_sink_capture] ERROR: missing command after --" >&2
  usage >&2
  exit 2
fi

if [ -z "${OUT_WAV}" ] || [ -z "${PW_TOP_LOG}" ]; then
  echo "[pw_sink_capture] ERROR: --out-wav and --pw-top-log are required" >&2
  exit 2
fi

case "${MODE}" in
  virtual-sink|live-speaker-monitor) ;;
  *)
    echo "[pw_sink_capture] ERROR: invalid --mode '${MODE}' (use virtual-sink or live-speaker-monitor)" >&2
    exit 2
    ;;
esac

if ! [[ "${QUANTUM}" =~ ^[0-9]+$ ]] || ! [[ "${RATE}" =~ ^[0-9]+$ ]]; then
  echo "[pw_sink_capture] ERROR: --quantum and --rate must be positive integers" >&2
  exit 2
fi

if [ "${RECORDER}" = "auto" ]; then
  if command -v pw-record >/dev/null 2>&1; then
    RECORDER="pw-record"
  elif command -v parec >/dev/null 2>&1; then
    RECORDER="parec"
  else
    echo "[pw_sink_capture] ERROR: neither pw-record nor parec found in PATH" >&2
    exit 1
  fi
fi

command -v pactl >/dev/null 2>&1 || { echo "[pw_sink_capture] ERROR: pactl not found" >&2; exit 1; }
command -v pw-top >/dev/null 2>&1 || { echo "[pw_sink_capture] ERROR: pw-top not found" >&2; exit 1; }

mkdir -p "$(dirname "${OUT_WAV}")" "$(dirname "${PW_TOP_LOG}")"
[ -n "${META_OUT}" ] && mkdir -p "$(dirname "${META_OUT}")"

MOD_ID=""
REC_PID=""
PWTOP_PID=""
LINK_PID=""
LINK_LOG=""
RAW_PCM=""
CAPTURED_SINK_ID=""
CLEANED_UP=0

cleanup() {
  if [ "${CLEANED_UP}" -eq 1 ]; then
    return 0
  fi
  CLEANED_UP=1

  if [ -n "${REC_PID}" ] && kill -0 "${REC_PID}" 2>/dev/null; then
    kill -INT "${REC_PID}" 2>/dev/null || true
    for _ in 1 2 3 4 5; do
      kill -0 "${REC_PID}" 2>/dev/null || break
      sleep 0.1
    done
    kill -TERM "${REC_PID}" 2>/dev/null || true
    wait "${REC_PID}" 2>/dev/null || true
  fi

  if [ -n "${PWTOP_PID}" ] && kill -0 "${PWTOP_PID}" 2>/dev/null; then
    kill -TERM "${PWTOP_PID}" 2>/dev/null || true
    wait "${PWTOP_PID}" 2>/dev/null || true
  fi

  if [ -n "${LINK_PID}" ] && kill -0 "${LINK_PID}" 2>/dev/null; then
    kill -TERM "${LINK_PID}" 2>/dev/null || true
    wait "${LINK_PID}" 2>/dev/null || true
  fi

  if [ -n "${RAW_PCM}" ] && [ -f "${RAW_PCM}" ]; then
    rm -f "${RAW_PCM:?}"
  fi

  if [ -n "${LINK_LOG}" ] && [ -f "${LINK_LOG}" ]; then
    rm -f "${LINK_LOG:?}"
  fi

  # Unload ONLY our own privately loaded PipeWire null sink module!
  if [ -n "${MOD_ID}" ]; then
    pactl unload-module "${MOD_ID}" >/dev/null 2>&1 || true
    MOD_ID=""
  fi
}
trap cleanup EXIT INT TERM

if [ "${MODE}" = "virtual-sink" ]; then
  if [ -z "${SINK_NAME}" ]; then
    SINK_NAME="selune_live_sink_$$_${QUANTUM}"
  fi
  MOD_ID="$(pactl load-module module-null-sink \
    "sink_name=${SINK_NAME}" \
    "rate=${RATE}" \
    channels=2 \
    format=s16le \
    "sink_properties=device.description=SeluneCraftLiveSink_${QUANTUM} node.pause-on-idle=false node.latency=${QUANTUM}/${RATE} node.force-quantum=${QUANTUM}")"
  if ! [[ "${MOD_ID}" =~ ^[0-9]+$ ]]; then
    echo "[pw_sink_capture] ERROR: failed to load module-null-sink (got '${MOD_ID}')" >&2
    MOD_ID=""
    exit 1
  fi
  MONITOR_SOURCE="${SINK_NAME}.monitor"
else
  if [ -z "${SINK_NAME}" ]; then
    if pactl list short sinks 2>/dev/null | awk '{print $2}' | grep -qx "omarchy_speaker_tuning"; then
      SINK_NAME="omarchy_speaker_tuning"
    else
      SINK_NAME="$(pactl info 2>/dev/null | awk -F': ' '/^Default Sink:/{print $2; exit}')"
    fi
  fi
  if [ -z "${SINK_NAME}" ]; then
    echo "[pw_sink_capture] ERROR: could not determine speaker sink for live-speaker-monitor mode" >&2
    exit 1
  fi
  MONITOR_SOURCE="${SINK_NAME}.monitor"
fi

# Resolve PipeWire/Pulse sink numeric ID while sink is active and launch a lightweight 2s
# sink-input + pw-link binding logger so receipts prove Chromium routed to this exact sink.
CAPTURED_SINK_ID="$(pactl list short sinks 2>/dev/null | awk -v s="${SINK_NAME}" '$2 == s {print $1; exit}' || true)"
CAPTURED_SINK_PW_ID="$(pactl list sinks 2>/dev/null | awk -v s="${SINK_NAME}" '
  /^[[:space:]]*Name:[[:space:]]*/ { match_name = ($2 == s) }
  match_name && /^[[:space:]]*object\.id[[:space:]]*=/ {
    gsub(/[^0-9]/, "", $0); if ($0 != "") { print $0; exit }
  }
' || true)"
LINK_LOG="${PW_TOP_LOG}.links.$$"
: > "${LINK_LOG}"
(
  trap - EXIT INT TERM
  while true; do
    printf -- '=== SAMPLE %s ===\n' "$(date +%s%3N)"
    printf -- '--- TREE_PIDS ---\n'
    ps -eo pid=,ppid= 2>/dev/null || true
    printf -- '--- SINK_INPUTS ---\n'
    pactl list sink-inputs 2>/dev/null || true
    printf -- '--- PW_LINKS ---\n'
    if command -v pw-link >/dev/null 2>&1; then
      pw-link -l 2>/dev/null || true
    fi
    sleep 1
  done
) >> "${LINK_LOG}" 2>/dev/null &
LINK_PID=$!

# Start continuous 1 Hz pw-top -b snapshot logger (iteration 2+ reports live QUANT/RATE/ERR)
: > "${PW_TOP_LOG}"
if command -v stdbuf >/dev/null 2>&1; then
  stdbuf -oL pw-top -b >> "${PW_TOP_LOG}" 2>/dev/null &
else
  pw-top -b >> "${PW_TOP_LOG}" 2>/dev/null &
fi
PWTOP_PID=$!

START_EPOCH_MS="$(date +%s%3N)"

# Start 48 kHz stereo s16le monitor capture
if [ "${RECORDER}" = "parec" ]; then
  RAW_PCM="${OUT_WAV}.raw.$$"
  PIPEWIRE_LATENCY="${QUANTUM}/${RATE}" \
  parec --device="${MONITOR_SOURCE}" \
    --rate="${RATE}" \
    --channels=2 \
    --format=s16le \
    --latency-msec=20 \
    --process-time-msec=10 \
    --no-remix \
    --no-remap \
    --client-name="selune_live_capture_${QUANTUM}" \
    "${RAW_PCM}" 2>/dev/null &
  REC_PID=$!
else
  PIPEWIRE_LATENCY="${QUANTUM}/${RATE}" \
  pw-record \
    --target="${SINK_NAME}" \
    --rate="${RATE}" \
    --channels=2 \
    --format=s16 \
    -P stream.capture.sink=true \
    "${OUT_WAV}" >/dev/null 2>&1 &
  REC_PID=$!
fi

# Allow capture stream to attach to the monitor before starting workload
sleep 0.25

CMD_EXIT=0
CMD_PID=""
set +e
PULSE_SINK="${SINK_NAME}" \
PIPEWIRE_LATENCY="${QUANTUM}/${RATE}" \
SELUNE_CAPTURE_MODE="${MODE}" \
SELUNE_CAPTURE_SINK="${SINK_NAME}" \
SELUNE_CAPTURE_QUANTUM="${QUANTUM}" \
SELUNE_CAPTURE_RATE="${RATE}" \
  "$@" &
CMD_PID=$!
wait "${CMD_PID}"
CMD_EXIT=$?
set -e

# Flush tail buffers before stopping capture
sleep 0.30
END_EPOCH_MS="$(date +%s%3N)"

# Stop recorder cleanly so all samples flush
if [ -n "${REC_PID}" ] && kill -0 "${REC_PID}" 2>/dev/null; then
  kill -INT "${REC_PID}" 2>/dev/null || true
  for _ in 1 2 3 4 5 6 7 8 9 10; do
    kill -0 "${REC_PID}" 2>/dev/null || break
    sleep 0.1
  done
  kill -TERM "${REC_PID}" 2>/dev/null || true
  wait "${REC_PID}" 2>/dev/null || true
  REC_PID=""
fi

# Capture one final pw-top snapshot before stopping monitor loop
if [ -n "${PWTOP_PID}" ] && kill -0 "${PWTOP_PID}" 2>/dev/null; then
  kill -TERM "${PWTOP_PID}" 2>/dev/null || true
  wait "${PWTOP_PID}" 2>/dev/null || true
  PWTOP_PID=""
fi
if [ -n "${LINK_PID}" ] && kill -0 "${LINK_PID}" 2>/dev/null; then
  kill -TERM "${LINK_PID}" 2>/dev/null || true
  wait "${LINK_PID}" 2>/dev/null || true
  LINK_PID=""
fi
{
  printf '### SNAPSHOT %s %s\n' "$(date +%s%3N)" "$(date -u +%Y-%m-%dT%H:%M:%SZ)"
  pw-top -b -n 1 2>/dev/null || true
} >> "${PW_TOP_LOG}"

# Convert raw s16le PCM from parec to a finalized 48 kHz stereo s16le WAV (pure MoonBit)
CAP_HARNESS_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
CAP_MBT_JS="${CAP_HARNESS_DIR}/mbt/_build/js/debug/build/selunecraft_live_harness.js"
if [ ! -f "${CAP_MBT_JS}" ]; then
  (cd "${CAP_HARNESS_DIR}/mbt" && moon build --target js --quiet)
fi

if [ "${RECORDER}" = "parec" ]; then
  node "${CAP_MBT_JS}" raw-to-wav "${RAW_PCM}" "${OUT_WAV}" "${RATE}"
  rm -f "${RAW_PCM:?}"
  RAW_PCM=""
fi

# Unload our private sink now (and clear MOD_ID so EXIT trap is idempotent)
RECORDED_MOD_ID="${MOD_ID}"
if [ -n "${MOD_ID}" ]; then
  pactl unload-module "${MOD_ID}" >/dev/null 2>&1 || true
  MOD_ID=""
fi

if [ -n "${META_OUT}" ]; then
  node "${CAP_MBT_JS}" capture-meta \
    "${META_OUT}" "${MODE}" "${SINK_NAME}" "${MONITOR_SOURCE}" \
    "${RECORDED_MOD_ID}" "${QUANTUM}" "${RATE}" "${RECORDER}" \
    "${START_EPOCH_MS}" "${END_EPOCH_MS}" "${CMD_EXIT}" "${OUT_WAV}" "${PW_TOP_LOG}" \
    "${CAPTURED_SINK_ID}" "${LINK_LOG}" "${CMD_PID:-0}" "${CAPTURED_SINK_PW_ID}"
fi

if [ -n "${LINK_LOG}" ] && [ -f "${LINK_LOG}" ]; then
  rm -f "${LINK_LOG:?}"
  LINK_LOG=""
fi

exit "${CMD_EXIT}"
