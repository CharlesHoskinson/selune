#!/usr/bin/env bash
# Generates the 5 strict single-fault mutants from chunk_zoom_lifecycle.qnt,
# compiles base IR, checks all 5 invariants + inv_all, confirms all 5 witnesses
# are reachable, and verifies the exact 5x5 diagonal single-fault kill matrix!
set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
MODEL_DIR="${SCRIPT_DIR}/chunk_zoom_lifecycle"
BASE_QNT="${MODEL_DIR}/chunk_zoom_lifecycle.qnt"
MUT_DIR="${MODEL_DIR}/mutants"
IR_OUT="${MODEL_DIR}/chunk_zoom_lifecycle.ir.json"

mkdir -p "${MUT_DIR}"

# Generate the 5 single-fault mutants deterministically from BASE_QNT
# Mutant 1 (SWBP-016): drop_inclusive_last — drops inclusive last slot on step_negative_boundary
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
  "saw_disjoint_jump\x27 = (abs_int(nf - win_first) > MAX_CAP),",
  "saw_disjoint_jump\x27 = (abs_int(nf - win_first) > MAX_CAP),"
).replace(
  "val new_left = 1280\n    val new_vw = expected_vis_w(zoom_half)\n    val nf = floor_div(new_left, CHUNK_W) - AHEAD\n    val nl = floor_div(new_left + new_vw, CHUNK_W) + AHEAD\n    val ns = range_set(nf, nl)\n    val entering = ns.exclude(live_slots)\n    val exiting = live_slots.exclude(ns)\n    val freed_ids = exiting.map(k => slot_ids.get(k))\n    val new_ids = ns.mapBy(k => if (live_slots.contains(k)) slot_ids.get(k) else next_id + (k - nf))\n    val added_ids = entering.map(k => next_id + (k - nf))\n    all {\n      cam_left\x27 = new_left,\n      zoom_half\x27 = zoom_half,\n      vis_w\x27 = new_vw,\n      win_first\x27 = nf,\n      win_last\x27 = nl,\n      live_slots\x27 = ns,\n      last_step_allocs\x27 = size(entering),",
  "val new_left = 1280\n    val new_vw = expected_vis_w(zoom_half)\n    val nf = floor_div(new_left, CHUNK_W) - AHEAD\n    val nl = floor_div(new_left + new_vw, CHUNK_W) + AHEAD\n    val ns = range_set(nf, nl)\n    val entering = ns.exclude(live_slots)\n    val exiting = live_slots.exclude(ns)\n    val freed_ids = exiting.map(k => slot_ids.get(k))\n    val new_ids = ns.mapBy(k => if (live_slots.contains(k)) slot_ids.get(k) else next_id + (k - nf))\n    val added_ids = entering.map(k => next_id + (k - nf))\n    all {\n      cam_left\x27 = new_left,\n      zoom_half\x27 = zoom_half,\n      vis_w\x27 = new_vw,\n      win_first\x27 = nf,\n      win_last\x27 = nl,\n      live_slots\x27 = ns,\n      last_step_allocs\x27 = abs_int(nf - win_first) + size(entering),"
);
if (m2 === base) throw new Error("m2 patch failed");
fs.writeFileSync(`${outDir}/allocate_traversed_jump.qnt`, m2);

// 3. skip_exit_on_reversal: fails to remove exiting rightmost slot in step_reverse_mid
const m3 = base.replace(
  "cam_left >= 128,\n    val new_left = cam_left - 64\n    val new_vw = expected_vis_w(zoom_half)\n    val nf = floor_div(new_left, CHUNK_W) - AHEAD\n    val nl = floor_div(new_left + new_vw, CHUNK_W) + AHEAD\n    val ns = range_set(nf, nl)\n    val entering = ns.exclude(live_slots)\n    val exiting = live_slots.exclude(ns)\n    val freed_ids = exiting.map(k => slot_ids.get(k))\n    val new_ids = ns.mapBy(k => if (live_slots.contains(k)) slot_ids.get(k) else next_id + (k - nf))\n    val added_ids = entering.map(k => next_id + (k - nf))\n    all {\n      cam_left\x27 = new_left,\n      zoom_half\x27 = zoom_half,\n      vis_w\x27 = new_vw,\n      win_first\x27 = nf,\n      win_last\x27 = nl,\n      live_slots\x27 = ns,",
  "cam_left >= 128,\n    val new_left = cam_left - 64\n    val new_vw = expected_vis_w(zoom_half)\n    val nf = floor_div(new_left, CHUNK_W) - AHEAD\n    val nl = floor_div(new_left + new_vw, CHUNK_W) + AHEAD\n    val ns = range_set(nf, nl)\n    val entering = ns.exclude(live_slots)\n    val exiting = live_slots.exclude(ns)\n    val freed_ids = exiting.map(k => slot_ids.get(k))\n    val new_ids = ns.union(Set(nl + 1)).mapBy(k => if (live_slots.contains(k)) slot_ids.get(k) else next_id + (k - nf))\n    val added_ids = entering.map(k => next_id + (k - nf))\n    all {\n      cam_left\x27 = new_left,\n      zoom_half\x27 = zoom_half,\n      vis_w\x27 = new_vw,\n      win_first\x27 = nf,\n      win_last\x27 = nl,\n      live_slots\x27 = ns.union(Set(nl + 1)),"
);
if (m3 === base) throw new Error("m3 patch failed");
fs.writeFileSync(`${outDir}/skip_exit_on_reversal.qnt`, m3);

// 4. retain_outbound_on_return: fails to clear outbound_live_ids on step_complete_return
const m4 = base.replace(
  "phase\x27 = \"returned\",\n      initial_slots\x27 = initial_slots,\n      outbound_live_ids\x27 = Set(),",
  "phase\x27 = \"returned\",\n      initial_slots\x27 = initial_slots,\n      outbound_live_ids\x27 = outbound_live_ids,"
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

echo "=== 1. TYPECHECK & COMPILE BASE IR ==="
quint typecheck "${BASE_QNT}"
quint compile "${BASE_QNT}" --out "${IR_OUT}"

INVS=(
  "inv_inclusive_window"
  "inv_bounded_live_window"
  "inv_bidirectional_live_set"
  "inv_return_lifetime_balance"
  "inv_zoom_adjusted_coverage"
  "inv_all"
)

echo "=== 2. BASE MODEL INVARIANTS (max-samples=2000, max-steps=12) ==="
for inv in "${INVS[@]}"; do
  quint run --max-samples=2000 --max-steps=12 --seed=0x21296517 --invariant="${inv}" "${BASE_QNT}" >/dev/null
  echo "  PASS base::${inv}"
done

echo "=== 3. BASE MODEL REACHABILITY WITNESSES (expect counterexample to negation) ==="
WITS=(
  "not_wit_inclusive"
  "not_wit_disjoint_jump"
  "not_wit_bidirectional"
  "not_wit_return_balance"
  "not_wit_zoom_widened"
)
for wit in "${WITS[@]}"; do
  if quint run --max-samples=2000 --max-steps=12 --seed=0x21296517 --invariant="${wit}" "${BASE_QNT}" >/dev/null 2>&1; then
    echo "FAIL: witness ${wit} was NOT reached!" >&2
    exit 1
  else
    echo "  REACHED base::${wit}"
  fi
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
    if quint run --max-samples=2000 --max-steps=12 --seed=0x21296517 --invariant="${inv}" "${MUT_FILE}" >/dev/null 2>&1; then
      RESULT="PASS"
    else
      RESULT="KILL"
    fi
    if [ "${inv}" = "${TARGET}" ] || [ "${inv}" = "inv_all" ]; then
      if [ "${RESULT}" != "KILL" ]; then
        echo "FAIL: mutant ${mut} did NOT kill expected invariant ${inv}!" >&2
        exit 1
      fi
    else
      if [ "${RESULT}" != "PASS" ]; then
        echo "FAIL: mutant ${mut} leaked collateral kill onto non-target invariant ${inv}!" >&2
        exit 1
      fi
    fi
  done
  echo "  STRICT_SINGLE_FAULT_OK: ${mut} kills ONLY {${TARGET}, inv_all}"
done

echo "PARALLAX_QUINT_ALL_PASS"
