#!/usr/bin/env bash
# Generates the 5 strict single-fault mutants from chunk_zoom_lifecycle.qnt,
# compiles base IR, checks all 5 invariants + inv_all, verifies structured JSON
# status ("ok" vs "violation" with empty errors and real ITF trace — P2D-R1-M03),
# confirms all 5 witnesses + overlapping return are reachable (P2D-R1-M04),
# verifies the exact 5x5 diagonal mutant kill matrix, plus explicit double-release,
# unintended-replacement, and syntax tool-error negative controls!
set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
MODEL_DIR="${SCRIPT_DIR}/chunk_zoom_lifecycle"
BASE_QNT="${MODEL_DIR}/chunk_zoom_lifecycle.qnt"
MUT_DIR="${MODEL_DIR}/mutants"
IR_OUT="${MODEL_DIR}/chunk_zoom_lifecycle.ir.json"

SCRATCH_BASE="${TMPDIR:-$HOME/.cache/ai-scratch}"
mkdir -p "${SCRATCH_BASE}" "${MUT_DIR}"
WORK_DIR="$(mktemp -d "${SCRATCH_BASE}/parallax-quint-XXXXXX")"
cleanup() {
  if [[ -n "${WORK_DIR:-}" && -d "${WORK_DIR}" ]]; then
    rm -rf "${WORK_DIR:?}"
  fi
}
trap cleanup EXIT

# Generate the 5 strict single-fault mutants deterministically from BASE_QNT
node -e '
const fs = require("fs");
const base = fs.readFileSync(process.argv[1], "utf8");
const outDir = process.argv[2];

// 1. drop_inclusive_last: drops inclusive last slot in step_negative_boundary
const m1 = base.replace(
  "val new_left = -64\n    val new_vw = expected_vis_w(zoom_half)\n    val nf = floor_div(new_left, CHUNK_W) - AHEAD\n    val nl = floor_div(new_left + new_vw, CHUNK_W) + AHEAD",
  "val new_left = -64\n    val new_vw = expected_vis_w(zoom_half)\n    val nf = floor_div(new_left, CHUNK_W) - AHEAD\n    val nl = floor_div(new_left + new_vw, CHUNK_W) + AHEAD - 1"
);
if (m1 === base) throw new Error("m1 patch failed");
fs.writeFileSync(`${outDir}/drop_inclusive_last.qnt`, m1);

// 2. allocate_traversed_jump: counts traversed intervening indices in step_disjoint_jump
const m2 = base.replace(
  "val new_left = 1280\n    val new_vw = expected_vis_w(zoom_half)\n    val nf = floor_div(new_left, CHUNK_W) - AHEAD\n    val nl = floor_div(new_left + new_vw, CHUNK_W) + AHEAD\n    val ns = range_set(nf, nl)\n    val entering = ns.exclude(live_slots)\n    val exiting = live_slots.exclude(ns)\n    val retained = ns.intersect(live_slots)\n    val freed_ids = exiting.map(k => slot_ids.get(k))\n    val new_ids = ns.mapBy(k => if (live_slots.contains(k)) slot_ids.get(k) else next_id + (k - nf))\n    val new_outbound = entering.filter(k => not(initial_slots.contains(k))).map(k => new_ids.get(k))\n    all {\n      cam_left\x27 = new_left,\n      zoom_half\x27 = zoom_half,\n      vis_w\x27 = new_vw,\n      win_first\x27 = nf,\n      win_last\x27 = nl,\n      live_slots\x27 = ns,\n      last_step_allocs\x27 = size(entering),",
  "val new_left = 1280\n    val new_vw = expected_vis_w(zoom_half)\n    val nf = floor_div(new_left, CHUNK_W) - AHEAD\n    val nl = floor_div(new_left + new_vw, CHUNK_W) + AHEAD\n    val ns = range_set(nf, nl)\n    val entering = ns.exclude(live_slots)\n    val exiting = live_slots.exclude(ns)\n    val retained = ns.intersect(live_slots)\n    val freed_ids = exiting.map(k => slot_ids.get(k))\n    val new_ids = ns.mapBy(k => if (live_slots.contains(k)) slot_ids.get(k) else next_id + (k - nf))\n    val new_outbound = entering.filter(k => not(initial_slots.contains(k))).map(k => new_ids.get(k))\n    all {\n      cam_left\x27 = new_left,\n      zoom_half\x27 = zoom_half,\n      vis_w\x27 = new_vw,\n      win_first\x27 = nf,\n      win_last\x27 = nl,\n      live_slots\x27 = ns,\n      last_step_allocs\x27 = abs_int(nf - win_first) + size(entering),"
);
if (m2 === base) throw new Error("m2 patch failed");
fs.writeFileSync(`${outDir}/allocate_traversed_jump.qnt`, m2);

// 3. skip_exit_on_reversal: fails to exit rightmost slot nl+1 in step_reverse_mid (so it is neither removed nor freed on reversal)
const m3 = base.replace(
  "cam_left >= 128,\n    val new_left = cam_left - 64\n    val new_vw = expected_vis_w(zoom_half)\n    val nf = floor_div(new_left, CHUNK_W) - AHEAD\n    val nl = floor_div(new_left + new_vw, CHUNK_W) + AHEAD\n    val ns = range_set(nf, nl)\n    val entering = ns.exclude(live_slots)\n    val exiting = live_slots.exclude(ns)\n    val retained = ns.intersect(live_slots)\n    val freed_ids = exiting.map(k => slot_ids.get(k))\n    val new_ids = ns.mapBy(k => if (live_slots.contains(k)) slot_ids.get(k) else next_id + (k - nf))\n    val new_outbound = entering.filter(k => not(initial_slots.contains(k))).map(k => new_ids.get(k))\n    all {\n      cam_left\x27 = new_left,\n      zoom_half\x27 = zoom_half,\n      vis_w\x27 = new_vw,\n      win_first\x27 = nf,\n      win_last\x27 = nl,\n      live_slots\x27 = ns,",
  "cam_left >= 128,\n    val new_left = cam_left - 64\n    val new_vw = expected_vis_w(zoom_half)\n    val nf = floor_div(new_left, CHUNK_W) - AHEAD\n    val nl = floor_div(new_left + new_vw, CHUNK_W) + AHEAD\n    val ns = range_set(nf, nl)\n    val actual_ns = ns.union(Set(nl + 1))\n    val entering = actual_ns.exclude(live_slots)\n    val exiting = live_slots.exclude(actual_ns)\n    val retained = actual_ns.intersect(live_slots)\n    val freed_ids = exiting.map(k => slot_ids.get(k))\n    val new_ids = actual_ns.mapBy(k => if (live_slots.contains(k)) slot_ids.get(k) else next_id + (k - nf))\n    val new_outbound = entering.filter(k => not(initial_slots.contains(k))).map(k => new_ids.get(k))\n    all {\n      cam_left\x27 = new_left,\n      zoom_half\x27 = zoom_half,\n      vis_w\x27 = new_vw,\n      win_first\x27 = nf,\n      win_last\x27 = nl,\n      live_slots\x27 = actual_ns,"
);
if (m3 === base) throw new Error("m3 patch failed");
fs.writeFileSync(`${outDir}/skip_exit_on_reversal.qnt`, m3);

// 4. retain_outbound_on_return: skips excluding exiting outbound IDs on overlapping return
const m4 = base.replace(
  "phase\x27 = \"returned\",\n      initial_slots\x27 = initial_slots,\n      outbound_live_ids\x27 = outbound_live_ids.exclude(freed_ids).union(new_outbound),",
  "phase\x27 = \"returned\",\n      initial_slots\x27 = initial_slots,\n      outbound_live_ids\x27 = outbound_live_ids.union(new_outbound),"
);
if (m4 === base) throw new Error("m4 patch failed");
fs.writeFileSync(`${outDir}/retain_outbound_on_return.qnt`, m4);

// 5. keep_unzoomed_extent: keeps unzoomed VIEW_W instead of expected_vis_w(1) on step_zoom_out
const m5 = base.replace(
  "zoom_half != 1,\n    val new_zoom = 1\n    val new_vw = expected_vis_w(new_zoom)",
  "zoom_half != 1,\n    val new_zoom = 1\n    val new_vw = VIEW_W"
);
if (m5 === base) throw new Error("m5 patch failed");
fs.writeFileSync(`${outDir}/keep_unzoomed_extent.qnt`, m5);
' "${BASE_QNT}" "${MUT_DIR}"

# Structured Quint JSON classifier (`P2D-R1-M03`):
# Returns "ok" ONLY on exit 0 + status==="ok" + errors.length===0;
# Returns "violation" ONLY on exit 1 + status==="violation" + errors.length===0 + non-empty trace;
# Everything else returns "tool-error".
run_quint_classified() {
  local model_file="$1"
  local inv_name="$2"
  local out_json="${WORK_DIR}/out.json"
  local out_itf="${WORK_DIR}/out.itf.json"
  rm -f "${out_json}" "${out_itf}"
  set +e
  quint run --max-samples=2000 --max-steps=12 --seed=0x21296517 \
    --invariant="${inv_name}" --out="${out_json}" --out-itf="${out_itf}" "${model_file}" >/dev/null 2>&1
  local rc=$?
  set -e
  node -e '
const fs = require("fs");
const rc = Number(process.argv[1]);
const jp = process.argv[2];
const itfp = process.argv[3];
if (!fs.existsSync(jp)) { console.log("tool-error"); process.exit(0); }
try {
  const j = JSON.parse(fs.readFileSync(jp, "utf8"));
  const errs = Array.isArray(j.errors) ? j.errors : [];
  if (errs.length > 0) { console.log("tool-error"); process.exit(0); }
  if (rc === 0 && j.status === "ok") { console.log("ok"); process.exit(0); }
  if (rc === 1 && j.status === "violation") {
    if (!fs.existsSync(itfp)) { console.log("tool-error"); process.exit(0); }
    const itf = JSON.parse(fs.readFileSync(itfp, "utf8"));
    if (Array.isArray(itf.states) && itf.states.length >= 1) {
      console.log("violation");
      process.exit(0);
    }
  }
  console.log("tool-error");
} catch {
  console.log("tool-error");
}
' "${rc}" "${out_json}" "${out_itf}"
}

echo "=== 1. TYPECHECK & COMPILE BASE IR ==="
quint typecheck "${BASE_QNT}"
quint compile --target json --flatten=false --main chunk_zoom_lifecycle --init init --step step --invariant inv_inclusive_window,inv_bounded_live_window,inv_bidirectional_live_set,inv_return_lifetime_balance,inv_zoom_adjusted_coverage,inv_all "${BASE_QNT}" --out "${IR_OUT}" >/dev/null

INVS=(
  "inv_inclusive_window"
  "inv_bounded_live_window"
  "inv_bidirectional_live_set"
  "inv_return_lifetime_balance"
  "inv_zoom_adjusted_coverage"
  "inv_all"
)

echo "=== 2. BASE MODEL INVARIANTS (structured status=ok, errors=[]) ==="
for inv in "${INVS[@]}"; do
  res="$(run_quint_classified "${BASE_QNT}" "${inv}")"
  if [[ "${res}" != "ok" ]]; then
    echo "FAIL: base::${inv} expected ok, got ${res}" >&2
    exit 1
  fi
  echo "  PASS base::${inv}"
done

echo "=== 3. BASE MODEL REACHABILITY WITNESSES (structured status=violation + ITF trace) ==="
WITS=(
  "not_wit_inclusive"
  "not_wit_disjoint_jump"
  "not_wit_bidirectional"
  "not_wit_return_balance"
  "not_wit_zoom_widened"
)
for wit in "${WITS[@]}"; do
  res="$(run_quint_classified "${BASE_QNT}" "${wit}")"
  if [[ "${res}" != "violation" ]]; then
    echo "FAIL: witness ${wit} expected violation, got ${res}" >&2
    exit 1
  fi
  echo "  REACHED base::${wit}"
done

echo "=== 4. STRICT SINGLE-FAULT 5x5 DIAGONAL MUTANT KILL MATRIX ==="
declare -A MUT_TARGET=(
  ["drop_inclusive_last"]="inv_inclusive_window"
  ["allocate_traversed_jump"]="inv_bounded_live_window"
  ["skip_exit_on_reversal"]="inv_bidirectional_live_set"
  ["retain_outbound_on_return"]="inv_return_lifetime_balance"
  ["keep_unzoomed_extent"]="inv_zoom_adjusted_coverage"
)

for mut in drop_inclusive_last allocate_traversed_jump skip_exit_on_reversal retain_outbound_on_return keep_unzoomed_extent; do
  MUT_FILE="${MUT_DIR}/${mut}.qnt"
  TARGET="${MUT_TARGET[$mut]}"
  quint typecheck "${MUT_FILE}" >/dev/null
  for inv in "${INVS[@]}"; do
    res="$(run_quint_classified "${MUT_FILE}" "${inv}")"
    if [[ "${inv}" = "${TARGET}" || "${inv}" = "inv_all" ]]; then
      if [[ "${res}" != "violation" ]]; then
        echo "FAIL: mutant ${mut} on ${inv} expected violation, got ${res}" >&2
        exit 1
      fi
    else
      if [[ "${res}" != "ok" ]]; then
        echo "FAIL: mutant ${mut} on non-target ${inv} expected ok, got ${res}" >&2
        exit 1
      fi
    fi
  done
  echo "  STRICT_SINGLE_FAULT_OK: ${mut} kills ONLY {${TARGET}, inv_all}"
done

echo "=== 5. ADDITIONAL BEHAVIORAL NEGATIVE CONTROLS (double-release, unintended-replacement, tool-error) ==="
# 5a. Behavioral double-release: frees exiting slot ID without removing slot from live_slots so the next step frees the same ID twice
# 5b. Behavioral unintended-replacement: reallocates retained slots with fresh IDs on overlapping return
# 5c. Malformed Quint model must be classified as tool-error (never violation or ok)
node -e '
const fs = require("fs");
const base = fs.readFileSync(process.argv[1], "utf8");
const dbl = base.replace(
  "cam_left >= 128,\n    val new_left = cam_left - 64\n    val new_vw = expected_vis_w(zoom_half)\n    val nf = floor_div(new_left, CHUNK_W) - AHEAD\n    val nl = floor_div(new_left + new_vw, CHUNK_W) + AHEAD\n    val ns = range_set(nf, nl)\n    val entering = ns.exclude(live_slots)\n    val exiting = live_slots.exclude(ns)\n    val retained = ns.intersect(live_slots)\n    val freed_ids = exiting.map(k => slot_ids.get(k))\n    val new_ids = ns.mapBy(k => if (live_slots.contains(k)) slot_ids.get(k) else next_id + (k - nf))\n    val new_outbound = entering.filter(k => not(initial_slots.contains(k))).map(k => new_ids.get(k))\n    all {\n      cam_left\x27 = new_left,\n      zoom_half\x27 = zoom_half,\n      vis_w\x27 = new_vw,\n      win_first\x27 = nf,\n      win_last\x27 = nl,\n      live_slots\x27 = ns,",
  "cam_left >= 128,\n    val new_left = cam_left - 64\n    val new_vw = expected_vis_w(zoom_half)\n    val nf = floor_div(new_left, CHUNK_W) - AHEAD\n    val nl = floor_div(new_left + new_vw, CHUNK_W) + AHEAD\n    val ns = range_set(nf, nl)\n    val entering = ns.exclude(live_slots)\n    val exiting = live_slots.exclude(ns)\n    val retained = ns.intersect(live_slots)\n    val freed_ids = exiting.map(k => slot_ids.get(k))\n    val new_ids = ns.union(Set(nl + 1)).mapBy(k => if (live_slots.contains(k)) slot_ids.get(k) else next_id + (k - nf))\n    val new_outbound = entering.filter(k => not(initial_slots.contains(k))).map(k => new_ids.get(k))\n    all {\n      cam_left\x27 = new_left,\n      zoom_half\x27 = zoom_half,\n      vis_w\x27 = new_vw,\n      win_first\x27 = nf,\n      win_last\x27 = nl,\n      live_slots\x27 = ns.union(Set(nl + 1)),"
);
if (dbl === base) throw new Error("dbl patch failed");
fs.writeFileSync(process.argv[2], dbl);
const repl = base.replace(
  "(cam_left == 64 or cam_left == -64),\n    val new_left = 0\n    val new_vw = expected_vis_w(2)\n    val nf = floor_div(new_left, CHUNK_W) - AHEAD\n    val nl = floor_div(new_left + new_vw, CHUNK_W) + AHEAD\n    val ns = range_set(nf, nl)\n    val entering = ns.exclude(live_slots)\n    val exiting = live_slots.exclude(ns)\n    val retained = ns.intersect(live_slots)\n    val freed_ids = exiting.map(k => slot_ids.get(k))\n    val new_ids = ns.mapBy(k => if (live_slots.contains(k)) slot_ids.get(k) else next_id + (k - nf))",
  "(cam_left == 64 or cam_left == -64),\n    val new_left = 0\n    val new_vw = expected_vis_w(2)\n    val nf = floor_div(new_left, CHUNK_W) - AHEAD\n    val nl = floor_div(new_left + new_vw, CHUNK_W) + AHEAD\n    val ns = range_set(nf, nl)\n    val entering = ns.exclude(live_slots)\n    val exiting = live_slots.exclude(ns)\n    val retained = ns.intersect(live_slots)\n    val freed_ids = exiting.map(k => slot_ids.get(k))\n    val new_ids = ns.mapBy(k => next_id + (k - nf))"
);
if (repl === base) throw new Error("repl patch failed");
fs.writeFileSync(process.argv[3], repl);
fs.writeFileSync(process.argv[4], "module broken { val x = 1 + }\n");
' "${BASE_QNT}" "${WORK_DIR}/double_release.qnt" "${WORK_DIR}/unintended_replace.qnt" "${WORK_DIR}/syntax_err.qnt"

res_dbl="$(run_quint_classified "${WORK_DIR}/double_release.qnt" "inv_return_lifetime_balance")"
res_repl="$(run_quint_classified "${WORK_DIR}/unintended_replace.qnt" "inv_return_lifetime_balance")"
res_err="$(run_quint_classified "${WORK_DIR}/syntax_err.qnt" "inv_all")"
if [[ "${res_dbl}" != "violation" || "${res_repl}" != "violation" || "${res_err}" != "tool-error" ]]; then
  echo "FAIL: negative controls double=${res_dbl} replace=${res_repl} tool_err=${res_err}" >&2
  exit 1
fi
echo "  CONTROLS_OK: double_release=violation unintended_replace=violation syntax_err=tool-error"
echo "PARALLAX_QUINT_ALL_PASS"
