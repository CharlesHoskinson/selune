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

# Convert raw s16le PCM from parec to a finalized 48 kHz stereo s16le WAV
if [ "${RECORDER}" = "parec" ]; then
  python3 - "${RAW_PCM}" "${OUT_WAV}" "${RATE}" <<'PY'
import os, sys, wave

raw_path, wav_path, rate = sys.argv[1], sys.argv[2], int(sys.argv[3])
frame_bytes = 4  # stereo s16le
with wave.open(wav_path, "wb") as wf:
    wf.setnchannels(2)
    wf.setsampwidth(2)
    wf.setframerate(rate)
    if os.path.isfile(raw_path):
        with open(raw_path, "rb") as rf:
            rem = b""
            while True:
                chunk = rf.read(1024 * 1024)
                if not chunk:
                    break
                buf = rem + chunk
                usable = (len(buf) // frame_bytes) * frame_bytes
                if usable > 0:
                    wf.writeframes(buf[:usable])
                rem = buf[usable:]
PY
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
  python3 - "${META_OUT}" "${MODE}" "${SINK_NAME}" "${MONITOR_SOURCE}" \
    "${RECORDED_MOD_ID}" "${QUANTUM}" "${RATE}" "${RECORDER}" \
    "${START_EPOCH_MS}" "${END_EPOCH_MS}" "${CMD_EXIT}" "${OUT_WAV}" "${PW_TOP_LOG}" \
    "${CAPTURED_SINK_ID}" "${LINK_LOG}" "${CMD_PID:-0}" "${CAPTURED_SINK_PW_ID}" <<'PY'
import json, os, re, sys
from pathlib import Path

(
    meta_out, mode, sink_name, monitor_source, mod_id,
    quantum, rate, recorder, start_ms, end_ms, cmd_exit,
    out_wav, pw_top_log, captured_sink_id, link_log, root_cmd_pid_str,
    captured_sink_pw_id_str
) = sys.argv[1:18]

sink_pw_node_id = int(captured_sink_pw_id_str) if captured_sink_pw_id_str.isdigit() else None

root_cmd_pid = int(root_cmd_pid_str) if root_cmd_pid_str.isdigit() else 0
launched_tree_pids = set()
if root_cmd_pid > 0:
    launched_tree_pids.add(root_cmd_pid)

raw_samples_text = ""
if link_log and os.path.isfile(link_log):
    raw_samples_text = Path(link_log).read_text(encoding="utf-8", errors="replace")
    # Pass 1: build union of all PIDs descended from root_cmd_pid across every 1 Hz sample
    # so stale host Chromium PIDs (e.g. PID 4172/4321) can NEVER satisfy stream_binding (SOL-R1-11).
    in_tree = False
    cur_edges = []
    def flush_tree():
        if not cur_edges or root_cmd_pid <= 0:
            return
        children = {}
        for pid, ppid in cur_edges:
            children.setdefault(ppid, []).append(pid)
        stack = [root_cmd_pid]
        seen = {root_cmd_pid}
        while stack:
            p = stack.pop()
            for ch in children.get(p, ()):
                if ch not in seen:
                    seen.add(ch)
                    stack.append(ch)
        launched_tree_pids.update(seen)

    for raw_line in raw_samples_text.splitlines():
        line = raw_line.strip()
        if line.startswith("--- TREE_PIDS ---"):
            flush_tree()
            cur_edges = []
            in_tree = True
            continue
        if line.startswith("---") or line.startswith("==="):
            flush_tree()
            cur_edges = []
            in_tree = False
            continue
        if in_tree and line:
            parts = line.split()
            if len(parts) >= 2 and parts[0].isdigit() and parts[1].isdigit():
                cur_edges.append((int(parts[0]), int(parts[1])))
    flush_tree()

matched_inputs = {}
matched_links = []
chromium_pids = set()
chromium_pids_in_tree = set()
chromium_pw_node_ids_in_tree = set()
chromium_linked = False
pid_in_launched_tree = False

if raw_samples_text:
    # Parse pactl list sink-inputs blocks
    cur_id = None
    cur_sink = None
    cur_pid = None
    cur_pw_node_id = None
    cur_app = ""
    cur_node = ""
    def flush_input():
        global chromium_linked, pid_in_launched_tree
        if cur_id is None:
            return
        is_chrom = ("chrom" in cur_app.lower()) or ("chrom" in cur_node.lower())
        same_sink = bool(captured_sink_id) and (str(cur_sink) == str(captured_sink_id))
        in_tree_flag = (cur_pid is not None) and (cur_pid in launched_tree_pids)
        if same_sink or is_chrom:
            key = f"{cur_id}:{cur_sink}:{cur_pid}:{cur_pw_node_id}:{cur_node}"
            matched_inputs[key] = {
                "sink_input_id": cur_id,
                "pw_node_id": cur_pw_node_id,
                "sink_id": cur_sink,
                "matches_captured_sink": same_sink,
                "app_pid": cur_pid,
                "pid_in_launched_tree": in_tree_flag,
                "app_name": cur_app,
                "node_name": cur_node,
            }
            if is_chrom and cur_pid is not None:
                chromium_pids.add(cur_pid)
                if in_tree_flag:
                    chromium_pids_in_tree.add(cur_pid)
            if is_chrom and same_sink and in_tree_flag:
                chromium_linked = True
                pid_in_launched_tree = True
                if cur_pw_node_id is not None:
                    chromium_pw_node_ids_in_tree.add(cur_pw_node_id)

    section = "none"
    cur_link_src = ""
    for raw_line in raw_samples_text.splitlines():
        line = raw_line.rstrip("\n")
        if line.startswith("--- SINK_INPUTS ---"):
            flush_input()
            cur_id = cur_sink = cur_pid = cur_pw_node_id = None
            cur_app = cur_node = ""
            section = "sink_inputs"
            continue
        if line.startswith("--- PW_LINKS ---"):
            flush_input()
            cur_id = cur_sink = cur_pid = cur_pw_node_id = None
            cur_app = cur_node = ""
            section = "pw_links"
            cur_link_src = ""
            continue
        if line.startswith("--- TREE_PIDS ---") or line.startswith("=== SAMPLE "):
            flush_input()
            cur_id = cur_sink = cur_pid = cur_pw_node_id = None
            cur_app = cur_node = ""
            section = "other"
            continue
        if section == "sink_inputs":
            m_si = re.match(r"^Sink Input #(\d+)", line)
            if m_si:
                flush_input()
                cur_id = int(m_si.group(1))
                cur_sink = cur_pid = cur_pw_node_id = None
                cur_app = cur_node = ""
                continue
            m_sk = re.match(r"^\s*Sink:\s*(\d+)", line)
            if m_sk:
                cur_sink = int(m_sk.group(1))
                continue
            m_pid = re.search(r'application\.process\.id\s*=\s*"(\d+)"', line)
            if m_pid:
                cur_pid = int(m_pid.group(1))
                continue
            m_oid = re.search(r'^\s*object\.id\s*=\s*"(\d+)"', line)
            if m_oid:
                cur_pw_node_id = int(m_oid.group(1))
                continue
            m_app = re.search(r'application\.name\s*=\s*"([^"]*)"', line)
            if m_app:
                cur_app = m_app.group(1)
                continue
            m_node = re.search(r'node\.name\s*=\s*"([^"]*)"', line)
            if m_node:
                cur_node = m_node.group(1)
                continue
        elif section == "pw_links":
            if not line.startswith(" ") and line.strip():
                cur_link_src = line.strip()
            elif "|->" in line and cur_link_src:
                dst = line.split("|->", 1)[1].strip()
                if (sink_name in cur_link_src or sink_name in dst) and (
                    "chrom" in cur_link_src.lower() or "chrom" in dst.lower()
                ):
                    edge = f"{cur_link_src} -> {dst}"
                    if edge not in matched_links:
                        matched_links.append(edge)
    flush_input()

wav_bytes = os.path.getsize(out_wav) if os.path.isfile(out_wav) else 0
data = {
    "schema": "selunecraft.live_harness.capture_meta.v1",
    "mode": mode,
    "sink_name": sink_name,
    "sink_id": int(captured_sink_id) if captured_sink_id.isdigit() else None,
    "monitor_source": monitor_source,
    "module_id": int(mod_id) if mod_id.isdigit() else None,
    "requested_quantum": int(quantum),
    "requested_rate_hz": int(rate),
    "pipewire_latency_env": f"{quantum}/{rate}",
    "recorder": recorder,
    "start_epoch_ms": int(start_ms),
    "end_epoch_ms": int(end_ms),
    "duration_ms": int(end_ms) - int(start_ms),
    "cmd_exit_code": int(cmd_exit),
    "root_cmd_pid": root_cmd_pid,
    "launched_tree_pids_count": len(launched_tree_pids),
    "wav_path": out_wav,
    "wav_bytes": wav_bytes,
    "pw_top_log_path": pw_top_log,
    "stream_bindings": {
        "sink_name": sink_name,
        "sink_id": int(captured_sink_id) if captured_sink_id.isdigit() else None,
        "sink_pw_node_id": sink_pw_node_id,
        "root_cmd_pid": root_cmd_pid,
        "pid_in_launched_tree": pid_in_launched_tree,
        "chromium_linked_to_sink": chromium_linked and pid_in_launched_tree,
        "chromium_pids_observed": sorted(chromium_pids),
        "chromium_pids_in_launched_tree": sorted(chromium_pids_in_tree),
        "chromium_pw_node_ids_in_launched_tree": sorted(chromium_pw_node_ids_in_tree),
        "matched_sink_inputs": list(matched_inputs.values())[:24],
        "matched_pw_links": matched_links[:24],
    },
}
Path(meta_out).write_text(json.dumps(data, indent=2) + "\n", encoding="utf-8")
PY
fi

if [ -n "${LINK_LOG}" ] && [ -f "${LINK_LOG}" ]; then
  rm -f "${LINK_LOG:?}"
  LINK_LOG=""
fi

exit "${CMD_EXIT}"
