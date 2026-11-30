#!/usr/bin/env python3
"""Receipt aggregator and verdict gate for SeluneCraft Tier 3 live harness.

Aggregates preflight, PipeWire PCM/DSP (1024 & 2048 quanta + optional live
speaker monitor), 60 s headed endurance, F1-F9 fault suite, and optional
physical input witness into the exact 5 evidence classes:
  - reducer_injection
  - trusted_chromium_input
  - physical_host_input
  - in_page_audio_meter
  - host_pipewire_pcm

Each class reports PASS | FAIL | OPEN_HOST_REQUIRED | UNSUPPORTED_ENV with
independent subgates, scope, reason, and artifact/Chromium/tool digests.
Exits 0 iff every applicable gate passes. A CI exit 0 NEVER closes host claims.
"""

from __future__ import annotations

import argparse
import datetime as dt
import hashlib
import json
import math
import sys
from pathlib import Path
from typing import Any

EVIDENCE_CLASSES = (
    "reducer_injection",
    "trusted_chromium_input",
    "physical_host_input",
    "in_page_audio_meter",
    "host_pipewire_pcm",
)
VALID_STATUSES = ("PASS", "FAIL", "OPEN_HOST_REQUIRED", "UNSUPPORTED_ENV")
REQUIRED_FAULTS = ("F1", "F2", "F3", "F4", "F5", "F6", "F7", "F8", "F9")

SPEC_THRESHOLDS = {
    "pcm_music_dropout_max_ms": 40.0,
    "pcm_music_dropout_floor_dbfs": -55.0,
    "pcm_music_mean_active_min_dbfs": -32.0,
    "pcm_music_p05_active_min_dbfs": -46.0,
    "pcm_zero_fill_max_consecutive_frames": 63,
    "pcm_pw_top_err_delta_max": 0,
    "pcm_clipping_max_samples": 0,
    "pcm_headroom_margin_min_db": 1.0,
    "in_page_duck_db_range": [-3.5, -2.5],
    "pcm_sync_spacing_nominal_ms": 500.0,
    "pcm_sync_spacing_tol_ms": 25.0,
    "pcm_sync_alignment_max_ms": 10.0,
    "pcm_isolated_baseline_max_dbfs": -65.0,
    "pcm_isolated_footstep_min_count": 4,
    "pcm_isolated_footstep_min_dbfs": -32.0,
    "pcm_isolated_air_swing_min_dbfs": -30.0,
    "pcm_isolated_mob_hit_min_dbfs": -28.0,
    "pcm_isolated_mining_stage_min_count": 2,
    "pcm_isolated_mining_stage_min_dbfs": -30.0,
    "pcm_isolated_mining_break_min_dbfs": -30.0,
    "pcm_isolated_cue_window_ms": 150.0,
    "pcm_mixed_bp_hz": [1500.0, 8000.0],
    "pcm_mixed_baseline_ms": 500.0,
    "pcm_mixed_step_mining_min_crest_db": 3.0,
    "pcm_mixed_combat_min_crest_db": 3.5,
    "legacy_bed_max_gain_after_ost": 0.05,
    "gpu_frame_p95_max_ms": 20.0,
    "gpu_frame_p99_max_ms": 33.3,
    "gpu_frame_max_ms": 80.0,
    "gpu_frames_over_33_3ms_max_pct": 1.0,
    "save_dom_slice_max_ms": 8.0,
    "ost_full_decodes_max": 0,
    "decode_correlated_over_50ms_frames_max": 0,
    "short_cue_decode_stall_max_ms": 35.0,
    "yaw_target_error_max_rad": 1e-4,
    "pitch_abs_max_rad": 1.54,
    "underwater_cutoff_max_hz": 1200.0,
}


def _as_dict(val: Any) -> dict[str, Any]:
    return val if isinstance(val, dict) else {}


def load_json_opt(path: str | None) -> dict[str, Any] | None:
    if not path:
        return None
    p = Path(path)
    if not p.is_file():
        return None
    try:
        data = json.loads(p.read_text(encoding="utf-8"))
        return data if isinstance(data, dict) else {"raw": data}
    except (OSError, json.JSONDecodeError) as exc:
        return {"_load_error": str(exc), "_path": str(p)}


def check_runtime_hygiene(obj: dict[str, Any] | None) -> tuple[bool, str, dict[str, Any]]:
    if not obj:
        return True, "no browser telemetry provided", {}
    if "_load_error" in obj:
        return False, f"failed to parse JSON: {obj['_load_error']}", {}
    diag = _as_dict(obj.get("diagnostics"))
    ce_list = diag.get("consoleErrors")
    ue_list = diag.get("pageErrors")
    hf_list = diag.get("httpErrors")
    csp_list = diag.get("cspViolations")
    ce = int(obj.get("unintendedConsoleErrors", obj.get("consoleErrorCount", len(ce_list) if isinstance(ce_list, list) else 0)) or 0)
    ue = int(obj.get("uncaughtExceptions", obj.get("pageErrorCount", len(ue_list) if isinstance(ue_list, list) else 0)) or 0)
    hf = int(obj.get("unintendedHttpFailures", obj.get("httpFailureCount", len(hf_list) if isinstance(hf_list, list) else 0)) or 0)
    csp = int(obj.get("cspViolations", obj.get("cspViolationCount", len(csp_list) if isinstance(csp_list, list) else 0)) or 0)
    ok = (ce == 0) and (ue == 0) and (hf == 0) and (csp == 0)
    detail = (
        "zero unintended console errors, uncaught exceptions, HTTP failures, and CSP violations"
        if ok
        else f"consoleErrors={ce}, uncaughtExceptions={ue}, httpFailures={hf}, cspViolations={csp}"
    )
    return ok, detail, {
        "unintendedConsoleErrors": ce,
        "uncaughtExceptions": ue,
        "unintendedHttpFailures": hf,
        "cspViolations": csp,
    }


def eval_reducer_injection(faults: dict[str, Any] | None) -> dict[str, Any]:
    if faults is None:
        return {
            "status": "FAIL",
            "scope": "cdp_fault_matrix_f1_f9",
            "reason": "fault_suite.mjs result JSON is missing",
            "subgates": {
                "f1_f9_matrix": {"status": "FAIL", "detail": "fault_suite output not found"}
            },
        }
    if "_load_error" in faults:
        return {
            "status": "FAIL",
            "scope": "cdp_fault_matrix_f1_f9",
            "reason": f"malformed fault_suite JSON: {faults['_load_error']}",
            "subgates": {},
        }

    subgates: dict[str, dict[str, Any]] = {}
    scenarios = faults.get("scenarios", {})
    if isinstance(scenarios, list):
        scenarios = {
            str(item.get("id", f"S{i}")): item
            for i, item in enumerate(scenarios)
            if isinstance(item, dict)
        }

    all_pass = True
    passed_count = 0
    for fid in REQUIRED_FAULTS:
        entry = scenarios.get(fid) if isinstance(scenarios, dict) else None
        if not isinstance(entry, dict):
            all_pass = False
            subgates[fid] = {"status": "FAIL", "detail": f"scenario {fid} missing from fault report"}
            continue
        ok = bool(entry.get("passed", entry.get("status") == "PASS"))
        if ok:
            passed_count += 1
            subgates[fid] = {
                "status": "PASS",
                "detail": str(entry.get("detail") or entry.get("reason") or "passed"),
            }
        else:
            all_pass = False
            subgates[fid] = {
                "status": "FAIL",
                "detail": str(entry.get("detail") or entry.get("reason") or entry.get("error") or "failed"),
            }

    hygiene_ok, hygiene_detail, hygiene_metrics = check_runtime_hygiene(faults)
    subgates["console_and_csp"] = {
        "status": "PASS" if hygiene_ok else "FAIL",
        "detail": hygiene_detail,
        "metrics": hygiene_metrics,
    }
    if not hygiene_ok:
        all_pass = False

    if faults.get("passed") is False:
        all_pass = False

    return {
        "status": "PASS" if all_pass else "FAIL",
        "scope": "cdp_fault_matrix_f1_f9",
        "reason": (
            f"all {passed_count}/9 deterministic fault scenarios (F1-F9) and hygiene checks passed"
            if all_pass
            else f"fault matrix failed ({passed_count}/9 scenarios passed; hygiene_ok={hygiene_ok})"
        ),
        "subgates": subgates,
    }


def eval_trusted_chromium_input(
    profile: str,
    skip_endurance: bool,
    endurance: dict[str, Any] | None,
    faults: dict[str, Any] | None,
) -> dict[str, Any]:
    if profile in ("ci", "faults_only"):
        subgates: dict[str, dict[str, Any]] = {}
        # Verify trusted CDP input scenarios from fault_suite (F1, F7, F8, F9)
        scenarios = (faults or {}).get("scenarios", {})
        if isinstance(scenarios, list):
            scenarios = {
                str(x.get("id")): x for x in scenarios if isinstance(x, dict) and "id" in x
            }
        cdp_ids = ("F1", "F7", "F8", "F9")
        cdp_ok = isinstance(faults, dict) and "_load_error" not in faults
        failed_ids: list[str] = []
        for fid in cdp_ids:
            entry = scenarios.get(fid) if isinstance(scenarios, dict) else None
            if not (isinstance(entry, dict) and bool(entry.get("passed", entry.get("status") == "PASS"))):
                cdp_ok = False
                failed_ids.append(fid)

        synth_used = bool((faults or {}).get("syntheticDomInputMasquerade", False))
        if synth_used:
            cdp_ok = False

        subgates["cdp_trusted_input_faults"] = {
            "status": "PASS" if cdp_ok else "FAIL",
            "detail": (
                "trusted CDP input passed F1/F7/F8/F9 without synthetic DOM spoofing"
                if cdp_ok
                else f"trusted CDP input check failed (failed={failed_ids}, synthetic_masquerade={synth_used})"
            ),
        }
        subgates["pointer_lock_real"] = {
            "status": "UNSUPPORTED_ENV",
            "detail": "real Wayland pointer lock is unsupported in headless CI / faults-only profile",
        }
        subgates["gpu_60hz_pacing"] = {
            "status": "UNSUPPORTED_ENV",
            "detail": "hardware GPU 60 Hz pacing is unsupported in headless CI / faults-only profile",
        }
        return {
            "status": "PASS" if cdp_ok else "FAIL",
            "scope": f"{profile}_trusted_cdp_subset",
            "reason": (
                "CI trusted CDP input subset passed; real Wayland pointer lock and GPU pacing remain UNSUPPORTED_ENV"
                if cdp_ok
                else "CI trusted CDP input subset failed"
            ),
            "subgates": subgates,
        }

    if skip_endurance:
        return {
            "status": "OPEN_HOST_REQUIRED",
            "scope": "headed_wayland_gpu_60s_skipped",
            "reason": "--skip-endurance requested; headed 60 s endurance & real pointer-lock input remain open",
            "subgates": {
                "pointer_lock_real": {"status": "OPEN_HOST_REQUIRED", "detail": "skipped via --skip-endurance"},
                "gpu_60hz_pacing": {"status": "OPEN_HOST_REQUIRED", "detail": "skipped via --skip-endurance"},
            },
        }

    if endurance is None or "_load_error" in endurance:
        err = endurance.get("_load_error") if isinstance(endurance, dict) else "missing endurance JSON"
        return {
            "status": "FAIL",
            "scope": "headed_wayland_gpu_60s",
            "reason": f"endurance result unavailable: {err}",
            "subgates": {
                "pointer_lock_real": {"status": "FAIL", "detail": "endurance run missing"},
                "gpu_60hz_pacing": {"status": "FAIL", "detail": "endurance run missing"},
            },
        }

    subgates = {}
    all_ok = True

    # 1. GPU 60 Hz pacing + real budgeted autosave telemetry
    frames = _as_dict(endurance.get("frames") or endurance.get("framePacing"))
    env_end = _as_dict(endurance.get("environment"))
    renderer = str(
        endurance.get("webglRenderer")
        or endurance.get("renderer")
        or env_end.get("webglRenderer")
        or ""
    )
    is_software_gl = any(tok in renderer.lower() for tok in ("swiftshader", "llvmpipe", "softpipe"))
    p95 = frames.get("p95Ms")
    p99 = frames.get("p99Ms")
    fmax = frames.get("maxMs")
    pct_over = frames.get("pctOver33_3Ms", frames.get("over33_3MsPct", frames.get("pctOver33Ms")))
    max_frame_dom = frames.get("maxFrameDomMs")
    max_combined_save_dom = frames.get("maxCombinedSaveDomMs")
    max_autosave_slice = frames.get("maxAutosaveSliceMs")
    save_slice = endurance.get("maxSaveDomSliceMs", frames.get("maxSaveDomSliceMs", frames.get("maxCombinedSaveDomMs", frames.get("maxSaveDomMs"))))
    autosave_slices = int(frames.get("autosaveSliceCount", 0) or 0)
    dur_sec = float(endurance.get("durationSec", 60) or 60)

    gpu_errs: list[str] = []
    if is_software_gl or not renderer:
        gpu_errs.append(f"non-hardware WebGL renderer '{renderer or 'missing'}'")
    if p95 is None or float(p95) > 20.0:
        gpu_errs.append(f"p95={p95}ms (>20.0)")
    if p99 is None or float(p99) > 33.3:
        gpu_errs.append(f"p99={p99}ms (>33.3)")
    if fmax is None or float(fmax) > 80.0:
        gpu_errs.append(f"max={fmax}ms (>80.0)")
    if pct_over is None or float(pct_over) >= 1.0:
        gpu_errs.append(f"pctOver33.3ms={pct_over}% (>=1.0%)")
    if dur_sec >= 30.0:
        if autosave_slices < 1:
            gpu_errs.append(f"autosaveSliceCount={autosave_slices} (<1; live budgeted autosave never ran)")
        if max_frame_dom is None or float(max_frame_dom) <= 0.0:
            gpu_errs.append(f"maxFrameDomMs={max_frame_dom}ms (missing or <=0; SOL-R1-04 / Fable N-3)")
        if max_combined_save_dom is None or float(max_combined_save_dom) <= 0.0:
            gpu_errs.append(f"maxCombinedSaveDomMs={max_combined_save_dom}ms (missing or <=0; SOL-R1-04 / Fable N-3)")
        if save_slice is None or float(save_slice) <= 0.0:
            gpu_errs.append(f"saveDomSlice={save_slice}ms (<=0; missing real autosave+DOM measurement)")
    if max_frame_dom is not None and float(max_frame_dom) > 8.0:
        gpu_errs.append(f"maxFrameDomMs={max_frame_dom}ms (>8.0)")
    if max_combined_save_dom is not None and float(max_combined_save_dom) > 8.0:
        gpu_errs.append(f"maxCombinedSaveDomMs={max_combined_save_dom}ms (>8.0)")
    if save_slice is not None and float(save_slice) > 8.0:
        gpu_errs.append(f"saveDomSlice={save_slice}ms (>8.0)")

    gpu_ok = len(gpu_errs) == 0
    if not gpu_ok:
        all_ok = False
    subgates["gpu_60hz_pacing"] = {
        "status": "PASS" if gpu_ok else "FAIL",
        "detail": (
            f"real GPU '{renderer}', p95={p95}ms, p99={p99}ms, max={fmax}ms, >33.3ms={pct_over}%, "
            f"maxFrameDom={max_frame_dom}ms, maxCombinedSaveDom={max_combined_save_dom}ms (slices={autosave_slices})"
            if gpu_ok
            else "; ".join(gpu_errs)
        ),
        "metrics": {
            "renderer": renderer,
            "p95Ms": p95,
            "p99Ms": p99,
            "maxMs": fmax,
            "pctOver33_3Ms": pct_over,
            "maxSaveDomSliceMs": save_slice,
            "maxAutosaveSliceMs": max_autosave_slice,
            "maxAutosaveSlicePerfMs": frames.get("maxAutosaveSlicePerfMs"),
            "maxFrameDomMs": max_frame_dom,
            "maxFrameDomPerfMs": frames.get("maxFrameDomPerfMs"),
            "maxCombinedSaveDomMs": max_combined_save_dom,
            "maxCombinedSaveDomPerfMs": frames.get("maxCombinedSaveDomPerfMs"),
            "autosaveSliceCount": autosave_slices,
            "autosaveCommitCount": frames.get("autosaveCommitCount"),
        },
    }

    # 2. Decode stalls
    dec = _as_dict(endurance.get("decode"))
    cue_reg = _as_dict(endurance.get("cueRegistry"))
    ost_decodes = int(dec.get("fullOstDecodes", cue_reg.get("ostFullTrackDecodes", 0)) or 0)
    dec_over_50 = int(dec.get("decodeCorrelatedFramesOver50Ms", 0) or 0)
    max_cue_stall = float(dec.get("maxShortCueDecodeStallMs", 0.0) or 0.0)
    dec_ok = ost_decodes == 0 and dec_over_50 == 0 and max_cue_stall <= 35.0
    if not dec_ok:
        all_ok = False
    subgates["decode_stalls"] = {
        "status": "PASS" if dec_ok else "FAIL",
        "detail": (
            f"fullOstDecodes={ost_decodes}, framesOver50ms={dec_over_50}, maxShortCueStall={max_cue_stall}ms"
        ),
    }

    # 3. Real Wayland pointer lock & ALL 3 full 360-degree yaw/pitch paths (SOL-R1-10 / Fable H-2)
    inp = _as_dict(endurance.get("input"))
    cam_inp = _as_dict(endurance.get("cameraAndInput"))
    locked_sw = _as_dict(cam_inp.get("lockedSweep"))
    drag_sw = _as_dict(cam_inp.get("unlockedDragSweep"))
    kb_sw = _as_dict(cam_inp.get("keyboardSweep"))
    lock_acquired = bool(
        inp.get(
            "nativePointerLockAcquired",
            locked_sw.get("domLockedSeen") and locked_sw.get("effectiveLockedSeen"),
        )
    )
    lock_drops = int(inp.get("unexpectedLockDrops", cam_inp.get("lockDropsUnexplained", 0)) or 0)
    yaw_err = inp.get("maxYawTargetErrorRad", cam_inp.get("maxYawTargetErrorRad"))
    locked_sweep_rad = locked_sw.get("yawDeltaRad")
    drag_sweep_rad = drag_sw.get("yawDeltaRad")
    kb_sweep_rad = inp.get("unwrappedYawSweepRad", kb_sw.get("yawDeltaRad"))
    max_pitch = inp.get("maxAbsPitchRad", cam_inp.get("maxAbsPitchRad"))
    synth_fallback = bool(
        inp.get("syntheticDomFallbackUsed", cam_inp.get("syntheticDomFallbackUsed", frames.get("syntheticDomFallbackUsed", False)))
    )

    min_full_turn = 2.0 * math.pi - 0.05
    inp_errs: list[str] = []
    if not lock_acquired:
        inp_errs.append("native Wayland pointer lock not acquired")
    if lock_drops > 0:
        inp_errs.append(f"unexpectedLockDrops={lock_drops}")
    if yaw_err is None or float(yaw_err) >= 1e-4:
        inp_errs.append(f"maxYawTargetErrorRad={yaw_err} (>=1e-4)")
    if locked_sweep_rad is None or abs(float(locked_sweep_rad)) < min_full_turn:
        inp_errs.append(f"lockedSweepRad={locked_sweep_rad} (<2*pi)")
    if drag_sweep_rad is None or abs(float(drag_sweep_rad)) < min_full_turn:
        inp_errs.append(f"unlockedDragSweepRad={drag_sweep_rad} (<2*pi)")
    if kb_sweep_rad is None or abs(float(kb_sweep_rad)) < min_full_turn:
        inp_errs.append(f"keyboardSweepRad={kb_sweep_rad} (<2*pi)")
    if max_pitch is not None and float(max_pitch) > 1.54 + 1e-4:
        inp_errs.append(f"maxAbsPitchRad={max_pitch} (>1.54)")
    if synth_fallback:
        inp_errs.append("synthetic DOM input fallback detected")

    lock_ok = len(inp_errs) == 0
    if not lock_ok:
        all_ok = False
    subgates["pointer_lock_real"] = {
        "status": "PASS" if lock_ok else "FAIL",
        "detail": (
            f"native lock acquired, drops=0, yawErr={yaw_err}, "
            f"sweeps(locked={locked_sweep_rad}, drag={drag_sweep_rad}, kb={kb_sweep_rad})rad"
            if lock_ok
            else "; ".join(inp_errs)
        ),
    }

    # 4. Biomes & endurance itinerary checks
    itin = _as_dict(endurance.get("itinerary"))
    phases = _as_dict(endurance.get("phases"))
    p3 = _as_dict(phases.get("phase3_biomes_seam"))
    p4 = _as_dict(phases.get("phase4_cave_water"))
    p5 = _as_dict(phases.get("phase5_toggles_mixed"))
    biomes = itin.get("biomesVisited", p3.get("rawBiomesSeen", []))
    seam_switches = int(itin.get("seamSpuriousOstSwitches", p3.get("seamOscillationSwitches", 0)) or 0)
    cave_ok = bool(itin.get("caveVisited", p4.get("sawActualCave", False)))
    water_ok = bool(itin.get("waterExitVerified", p4.get("waterEntered") and p4.get("waterExited")))
    day_night_ok = bool(itin.get("dayNightRepeatSingleFlip", p5.get("skyFlippedOnce", False)))
    itin_ok = (
        isinstance(biomes, list)
        and len(biomes) >= 3
        and seam_switches == 0
        and cave_ok
        and water_ok
        and day_night_ok
    )
    if not itin_ok:
        all_ok = False
    subgates["endurance_itinerary"] = {
        "status": "PASS" if itin_ok else "FAIL",
        "detail": (
            f"biomes={len(biomes)}/3 ({biomes}), seamSwitches={seam_switches}, "
            f"cave={cave_ok}, waterExit={water_ok}, "
            f"dayNightSingleFlip={day_night_ok}"
        ),
    }

    # 5. Runtime console / CSP hygiene
    hyg_ok, hyg_detail, hyg_metrics = check_runtime_hygiene(endurance)
    subgates["console_and_csp"] = {
        "status": "PASS" if hyg_ok else "FAIL",
        "detail": hyg_detail,
        "metrics": hyg_metrics,
    }
    if not hyg_ok:
        all_ok = False

    if endurance.get("passed") is False or endurance.get("overallPassed") is False:
        all_ok = False

    return {
        "status": "PASS" if all_ok else "FAIL",
        "scope": "headed_wayland_gpu_60s",
        "reason": (
            "headed 60 s endurance, real GPU pacing, and native Wayland pointer lock passed"
            if all_ok
            else "one or more headed endurance / trusted input subgates failed"
        ),
        "subgates": subgates,
    }


def eval_physical_host_input(
    physical_requested: bool,
    physical: dict[str, Any] | None,
    preflight: dict[str, Any] | None,
) -> dict[str, Any]:
    hypr = (preflight or {}).get("hyprland", {})
    dwt_verdict = hypr.get("dwt_verdict") or hypr.get("dwt_status") or "unknown"

    if not physical_requested:
        return {
            "status": "OPEN_HOST_REQUIRED",
            "scope": "physical_host_not_requested",
            "reason": (
                f"physical input comparison not run (--physical-check omitted); "
                f"Hyprland DWT preflight={dwt_verdict}"
            ),
            "subgates": {
                "hyprland_dwt_preflight": {
                    "status": "OPEN_HOST_REQUIRED",
                    "detail": f"dwt_verdict={dwt_verdict}; requires live physical witness to close",
                },
                "touchpad_vs_mouse_w_look": {
                    "status": "OPEN_HOST_REQUIRED",
                    "detail": "run with --physical-check for 15 s guided physical comparison",
                },
            },
        }

    if physical is None or "_load_error" in physical:
        err = physical.get("_load_error") if isinstance(physical, dict) else "physical check output missing"
        return {
            "status": "FAIL",
            "scope": "physical_host_15s_comparison",
            "reason": f"--physical-check requested but result unavailable: {err}",
            "subgates": {
                "touchpad_vs_mouse_w_look": {"status": "FAIL", "detail": str(err)},
            },
        }

    ok = bool(physical.get("passed", False))
    subgates = {
        "touchpad_alone": {
            "status": "PASS" if physical.get("touchpadAloneOk") else "FAIL",
            "detail": str(physical.get("touchpadAloneDetail", "")),
        },
        "physical_w_plus_touchpad": {
            "status": "PASS" if physical.get("wPlusTouchpadOk") else "FAIL",
            "detail": str(physical.get("wPlusTouchpadDetail", "")),
        },
        "physical_w_plus_mouse": {
            "status": "PASS" if physical.get("wPlusMouseOk") else "FAIL",
            "detail": str(physical.get("wPlusMouseDetail", "")),
        },
        "compositor_focus_recovery": {
            "status": "PASS" if physical.get("focusRecoveryOk") else "FAIL",
            "detail": str(physical.get("focusRecoveryDetail", "")),
        },
    }
    if any(sg["status"] != "PASS" for sg in subgates.values()):
        ok = False

    return {
        "status": "PASS" if ok else "FAIL",
        "scope": "physical_host_15s_comparison",
        "reason": (
            "guided physical input comparison passed (touchpad, W+touchpad, W+mouse, focus recovery)"
            if ok
            else "one or more physical input witness checks failed"
        ),
        "subgates": subgates,
    }


def eval_in_page_audio_meter(
    profile: str,
    skip_endurance: bool,
    endurance: dict[str, Any] | None,
    faults: dict[str, Any] | None,
    pcm_1024: dict[str, Any] | None = None,
    pcm_2048: dict[str, Any] | None = None,
) -> dict[str, Any]:
    subgates: dict[str, dict[str, Any]] = {}
    all_ok = True

    # Fault matrix audio scenarios F1-F6 always contribute when present
    if isinstance(faults, dict) and "_load_error" not in faults:
        scenarios = faults.get("scenarios", {})
        if isinstance(scenarios, list):
            scenarios = {str(x.get("id")): x for x in scenarios if isinstance(x, dict) and "id" in x}
        aud_fids = ("F1", "F2", "F3", "F4", "F5", "F6")
        f_failed = [
            fid
            for fid in aud_fids
            if not (isinstance(scenarios.get(fid), dict) and bool(scenarios[fid].get("passed", scenarios[fid].get("status") == "PASS")))
        ]
        f_ok = len(f_failed) == 0
        if not f_ok:
            all_ok = False
        subgates["audio_faults_f1_f6"] = {
            "status": "PASS" if f_ok else "FAIL",
            "detail": "F1-F6 audio state & meter gates passed" if f_ok else f"failed: {f_failed}",
        }
    else:
        all_ok = False
        subgates["audio_faults_f1_f6"] = {
            "status": "FAIL",
            "detail": "fault_suite results missing for F1-F6 audio verification",
        }

    if profile in ("ci", "faults_only"):
        return {
            "status": "PASS" if all_ok else "FAIL",
            "scope": f"{profile}_in_page_audio_faults",
            "reason": (
                "in-page audio meter and state machine verified across F1-F6"
                if all_ok
                else "in-page audio fault checks failed"
            ),
            "subgates": subgates,
        }

    if skip_endurance:
        subgates["endurance_in_page_audio"] = {
            "status": "OPEN_HOST_REQUIRED",
            "detail": "skipped via --skip-endurance",
        }
        return {
            "status": "OPEN_HOST_REQUIRED" if all_ok else "FAIL",
            "scope": "endurance_skipped_f1_f6_only",
            "reason": "60 s endurance in-page audio meter checks skipped",
            "subgates": subgates,
        }

    if endurance is None or "_load_error" in endurance:
        all_ok = False
        subgates["endurance_in_page_audio"] = {
            "status": "FAIL",
            "detail": "endurance JSON missing",
        }
        return {
            "status": "FAIL",
            "scope": "headed_60s_in_page_audio",
            "reason": "endurance in-page audio telemetry missing",
            "subgates": subgates,
        }

    aud = _as_dict(endurance.get("audio"))
    pre_neg = _as_dict(endurance.get("preGestureNegativeControl"))
    cue_reg = _as_dict(endurance.get("cueRegistry"))
    aud_sum = _as_dict(endurance.get("audioSummary"))
    dur_sec = float(endurance.get("durationSec", 60) or 60)
    errs: list[str] = []
    strict_neg_ok = bool(aud.get("strictNegativeControlPassed", pre_neg.get("passed", False)))
    if not strict_neg_ok:
        errs.append("pre-gesture strict autoplay negative control failed")
    ctx_state = aud.get("contextState")
    if ctx_state is None and cue_reg.get("passed"):
        ctx_state = "running"
    if ctx_state != "running":
        errs.append(f"contextState={ctx_state} (!= running)")
    failed_dec_ids = cue_reg.get("failedDecodeIds")
    failed_dec = int(aud.get("failedDecodeCount", len(failed_dec_ids) if isinstance(failed_dec_ids, list) else 0) or 0)
    if failed_dec > 0:
        errs.append(f"failedDecodeCount={failed_dec}")
    missing_cue_ids = cue_reg.get("missingCueIds")
    missing_cues = int(aud.get("missingCueCount", len(missing_cue_ids) if isinstance(missing_cue_ids, list) else 0) or 0)
    if missing_cues > 0:
        errs.append(f"missingCueCount={missing_cues}")
    ost_dec = int(aud.get("ostFullTrackDecodes", cue_reg.get("ostFullTrackDecodes", 0)) or 0)
    if ost_dec > 0:
        errs.append(f"ostFullTrackDecodes={ost_dec} (>0)")
    ost_routed = int(aud.get("ostRoutedNodes", cue_reg.get("ostRoutedNodes", 0)) or 0)
    if ost_routed > 0:
        errs.append(f"ostRoutedNodes={ost_routed} (>0)")
    pan_model = aud.get("spatialPanningModel", cue_reg.get("spatialPanningModel"))
    if pan_model not in (None, "equalpower"):
        errs.append(f"spatialPanningModel={pan_model} (!= equalpower)")
    uw_hz = aud.get("underwaterCutoffHz", aud_sum.get("underwaterCutoffObservedHz"))
    if uw_hz is not None and float(uw_hz) > 1200.0:
        errs.append(f"underwaterCutoffHz={uw_hz} (>1200)")
    legacy_gain = aud.get("maxLegacyBedGainAfterOst", aud_sum.get("maxLegacyBedGainAfterOst"))
    if legacy_gain is not None and float(legacy_gain) > 0.05:
        errs.append(f"maxLegacyBedGainAfterOst={legacy_gain} (>0.05)")
    if dur_sec >= 30.0:
        ost_switches = int(aud.get("ostSwitchCount", aud_sum.get("ostSwitchCount", 0)) or 0)
        ost_seen = aud_sum.get("ostActiveIdsSeen")
        seen_count = len(ost_seen) if isinstance(ost_seen, list) else 0
        if ost_switches < 1:
            errs.append(f"ostSwitchCount={ost_switches} (<1; no live adaptive A->B OST transition observed)")
        if seen_count < 2:
            errs.append(f"ostActiveIdsSeen={ost_seen} (<2 distinct tracks observed)")

    e_ok = len(errs) == 0
    if not e_ok:
        all_ok = False
    subgates["endurance_in_page_audio"] = {
        "status": "PASS" if e_ok else "FAIL",
        "detail": (
            "in-page audio registry, meters, underwater lowpass, and zero legacy bleed passed"
            if e_ok
            else "; ".join(errs)
        ),
    }

    # Event-driven non-stacking OST ducking in [-3.5, -2.5] dB gated under in_page_audio_meter (Fable R-5)
    duck_errs: list[str] = []
    observed_ducks: list[float] = []
    for pass_label, pcm_obj in (("1024", pcm_1024), ("2048", pcm_2048)):
        if not isinstance(pcm_obj, dict) or "_load_error" in pcm_obj:
            continue
        mx = _as_dict(_as_dict(pcm_obj.get("gates")).get("mixed_sfx"))
        if mx.get("in_page_duck_checked") is True:
            for c in mx.get("cues", []) if isinstance(mx.get("cues"), list) else []:
                if not isinstance(c, dict):
                    continue
                dv = c.get("in_page_duck_db")
                if isinstance(dv, (int, float)) and not isinstance(dv, bool):
                    observed_ducks.append(float(dv))
                if c.get("in_page_duck_passed") is not True:
                    duck_errs.append(
                        f"pass {pass_label} {c.get('category')}@{c.get('cue_id')} in_page_duck_db={dv} outside [-3.5, -2.5] dB"
                    )
            if mx.get("in_page_duck_passed") is not True and not duck_errs:
                duck_errs.append(f"pass {pass_label} mixed_sfx in_page_duck_passed=False")

    p5_end = _as_dict(_as_dict(endurance.get("phases")).get("phase5_toggles_mixed"))
    end_duck = p5_end.get("duckGainDbObserved")
    if isinstance(end_duck, (int, float)) and not isinstance(end_duck, bool):
        observed_ducks.append(float(end_duck))
        if not (-3.5 <= float(end_duck) <= -2.5):
            duck_errs.append(f"endurance phase5 duckGainDbObserved={end_duck} outside [-3.5, -2.5] dB")

    if dur_sec >= 30.0 and len(observed_ducks) == 0:
        duck_errs.append("no in-page OST ducking measurement observed during mixed SFX")

    duck_ok = len(duck_errs) == 0
    if not duck_ok:
        all_ok = False
    subgates["duck_envelope"] = {
        "status": "PASS" if duck_ok else "FAIL",
        "detail": (
            f"in-page OST ducking observed in [-3.5, -2.5] dB ({len(observed_ducks)} samples, values={sorted(set(round(v, 2) for v in observed_ducks))})"
            if duck_ok
            else "; ".join(duck_errs)
        ),
        "metrics": {
            "observed_duck_db": [round(v, 2) for v in observed_ducks],
            "range_db": [-3.5, -2.5],
        },
    }

    return {
        "status": "PASS" if all_ok else "FAIL",
        "scope": "headed_60s_plus_f1_f6_in_page_audio",
        "reason": (
            "in-page audio meters, duck envelope, and F1-F6 state checks passed"
            if all_ok
            else "one or more in-page audio checks failed"
        ),
        "subgates": subgates,
    }


def _pcm_subgate(
    label: str,
    pcm: dict[str, Any] | None,
    expected_quantum: int | None = None,
) -> dict[str, Any]:
    if pcm is None:
        return {"status": "FAIL", "detail": f"{label} PCM analysis output missing"}
    if "_load_error" in pcm:
        return {"status": "FAIL", "detail": f"{label} parse error: {pcm['_load_error']}"}
    ok = bool(pcm.get("passed", False))
    failing = list(pcm.get("failing_gates", [])) if isinstance(pcm.get("failing_gates"), list) else []
    gates = _as_dict(pcm.get("gates"))
    mc = _as_dict(gates.get("music_continuity"))
    pw = _as_dict(gates.get("pw_top_xruns"))
    sb = _as_dict(gates.get("stream_binding"))
    clip = _as_dict(gates.get("clipping"))

    # Fail closed in host mode if ANY of all 10 applicable PCM gates is missing, unchecked, or failed (SOL-R1-11)
    required_checked_gates = (
        "sync_pulses",
        "ost_crossfade_continuity",
        "pw_top_xruns",
        "stream_binding",
        "isolated_sfx",
        "mixed_sfx",
        "legacy_bed_leakage",
    )
    for gname in required_checked_gates:
        gobj = _as_dict(gates.get(gname))
        if gobj.get("checked") is not True or gobj.get("passed") is not True:
            ok = False
            tag = f"{gname}(unchecked_or_failed)"
            if tag not in failing:
                failing.append(tag)

    required_always_gates = (
        "music_continuity",
        "zero_fill_runs",
        "clipping",
    )
    for gname in required_always_gates:
        gobj = _as_dict(gates.get(gname))
        if gobj.get("passed") is not True:
            ok = False
            tag = f"{gname}(missing_or_failed)"
            if tag not in failing:
                failing.append(tag)

    if int(mc.get("active_window_count", 0) or 0) <= 0:
        ok = False
        if "music_continuity_zero_active_windows" not in failing:
            failing.append("music_continuity_zero_active_windows")

    if clip.get("clipped_sample_count") != 0 or clip.get("headroom_margin_ok") is not True:
        ok = False
        if "clipping_or_headroom_margin_lt_1db" not in failing:
            failing.append("clipping_or_headroom_margin_lt_1db")

    chrom_nodes = pw.get("chromium_nodes")
    sink_nodes = pw.get("selected_sink_nodes")
    if not isinstance(chrom_nodes, list) or len(chrom_nodes) == 0:
        ok = False
        if "pw_top_missing_chromium_node" not in failing:
            failing.append("pw_top_missing_chromium_node")
    if not isinstance(sink_nodes, list) or len(sink_nodes) == 0:
        ok = False
        if "pw_top_missing_selected_sink_node" not in failing:
            failing.append("pw_top_missing_selected_sink_node")
    if pw.get("selected_sink_rate_ok") is not True:
        ok = False
        if "pw_top_selected_sink_rate_not_48khz" not in failing:
            failing.append("pw_top_selected_sink_rate_not_48khz")
    if int(pw.get("chromium_err_delta", 0) or 0) != 0 or int(pw.get("selected_sink_err_delta", 0) or 0) != 0:
        ok = False
        if "pw_top_nonzero_err_delta" not in failing:
            failing.append("pw_top_nonzero_err_delta")
    if expected_quantum is not None:
        sink_quanta = pw.get("selected_sink_quanta")
        if pw.get("selected_sink_quantum_ok") is not True or not (
            isinstance(sink_quanta, list) and expected_quantum in sink_quanta
        ):
            ok = False
            tag = f"pw_top_missing_expected_quantum_{expected_quantum}"
            if tag not in failing:
                failing.append(tag)

    if sb.get("pid_in_launched_tree") is not True:
        ok = False
        if "stream_binding_pid_not_in_launched_tree" not in failing:
            failing.append("stream_binding_pid_not_in_launched_tree")

    # SOL-R1-11 / Fable F-1: require nonempty captured PipeWire node-ID join on production host subgates
    # and verify exact ID agreement between stream_binding and pw_top_xruns counter rows.
    if pw.get("bound_node_id_join_enforced") is not True:
        ok = False
        if "pw_top_bound_node_id_join_not_enforced" not in failing:
            failing.append("pw_top_bound_node_id_join_not_enforced")
    sb_sink_node_id = sb.get("sink_pw_node_id")
    sb_chrom_node_ids = sb.get("chromium_pw_node_ids_in_launched_tree")
    if not (isinstance(sb_sink_node_id, int) and not isinstance(sb_sink_node_id, bool)):
        ok = False
        if "stream_binding_missing_sink_pw_node_id" not in failing:
            failing.append("stream_binding_missing_sink_pw_node_id")
    if not (
        isinstance(sb_chrom_node_ids, list)
        and len(sb_chrom_node_ids) > 0
        and all(isinstance(x, int) and not isinstance(x, bool) for x in sb_chrom_node_ids)
    ):
        ok = False
        if "stream_binding_missing_chromium_pw_node_ids" not in failing:
            failing.append("stream_binding_missing_chromium_pw_node_ids")
    else:
        if isinstance(chrom_nodes, list) and chrom_nodes:
            obs_chrom_ids = {r.get("id") for r in chrom_nodes if isinstance(r, dict)}
            bound_chrom_set = set(sb_chrom_node_ids)
            if not obs_chrom_ids.issubset(bound_chrom_set):
                ok = False
                if "pw_top_chromium_node_id_mismatch" not in failing:
                    failing.append("pw_top_chromium_node_id_mismatch")
            if not bound_chrom_set.issubset(obs_chrom_ids):
                ok = False
                if "pw_top_missing_bound_chromium_counter_row" not in failing:
                    failing.append("pw_top_missing_bound_chromium_counter_row")
    if isinstance(sb_sink_node_id, int) and not isinstance(sb_sink_node_id, bool):
        sb_sink_name = sb.get("sink_name")
        if isinstance(sink_nodes, list) and sink_nodes:
            if not all(
                isinstance(r, dict)
                and r.get("id") == sb_sink_node_id
                and ((not sb_sink_name) or r.get("name") == sb_sink_name)
                for r in sink_nodes
            ):
                ok = False
                if "pw_top_sink_node_id_mismatch" not in failing:
                    failing.append("pw_top_sink_node_id_mismatch")

    return {
        "status": "PASS" if ok else "FAIL",
        "detail": (
            f"{label} passed (mean={mc.get('mean_active_rms_dbfs')}dBFS, "
            f"p05={mc.get('p05_active_rms_dbfs')}dBFS, dropouts={mc.get('dropout_count_over_40ms')}, "
            f"headroom={clip.get('headroom_margin_db')}dB, sink_quanta={pw.get('selected_sink_quanta')}, "
            f"sink_pw_id={sb_sink_node_id}, chrom_pw_ids={sb_chrom_node_ids}, "
            f"pid_in_tree={sb.get('pid_in_launched_tree')})"
            if ok
            else f"{label} failed gates: {failing}"
        ),
        "metrics": {
            "failing_gates": failing,
            "mean_active_rms_dbfs": mc.get("mean_active_rms_dbfs"),
            "p05_active_rms_dbfs": mc.get("p05_active_rms_dbfs"),
            "dropout_count_over_40ms": mc.get("dropout_count_over_40ms"),
            "reconstructed_peak_dbfs": clip.get("reconstructed_peak_dbfs"),
            "headroom_margin_db": clip.get("headroom_margin_db"),
            "headroom_margin_ok": clip.get("headroom_margin_ok"),
            "observed_quanta": pw.get("observed_quanta"),
            "observed_rates": pw.get("observed_rates"),
            "selected_sink_quanta": pw.get("selected_sink_quanta"),
            "selected_sink_rates": pw.get("selected_sink_rates"),
            "selected_sink_rate_ok": pw.get("selected_sink_rate_ok"),
            "selected_sink_quantum_ok": pw.get("selected_sink_quantum_ok"),
            "bound_node_id_join_enforced": pw.get("bound_node_id_join_enforced"),
            "sink_pw_node_id": sb_sink_node_id,
            "chromium_pw_node_ids_in_launched_tree": sb_chrom_node_ids if isinstance(sb_chrom_node_ids, list) else [],
            "chromium_err_delta": pw.get("chromium_err_delta"),
            "selected_sink_err_delta": pw.get("selected_sink_err_delta"),
            "stream_binding_passed": sb.get("passed"),
            "pid_in_launched_tree": sb.get("pid_in_launched_tree"),
            "root_cmd_pid": sb.get("root_cmd_pid"),
        },
    }


def eval_host_pipewire_pcm(
    profile: str,
    audio_mode: str,
    skip_endurance: bool,
    preflight: dict[str, Any] | None,
    pcm_1024: dict[str, Any] | None,
    pcm_2048: dict[str, Any] | None,
    pcm_speaker: dict[str, Any] | None,
) -> dict[str, Any]:
    if profile in ("ci", "faults_only"):
        return {
            "status": "UNSUPPORTED_ENV",
            "scope": f"{profile}_no_pipewire_capture",
            "reason": "host PipeWire PCM capture is not supported in headless CI / faults-only profile",
            "subgates": {
                "quantum_1024": {"status": "UNSUPPORTED_ENV", "detail": "no PipeWire sink in CI"},
                "quantum_2048": {"status": "UNSUPPORTED_ENV", "detail": "no PipeWire sink in CI"},
                "speaker_monitor": {"status": "UNSUPPORTED_ENV", "detail": "no SoundWire graph in CI"},
            },
        }

    if skip_endurance:
        return {
            "status": "OPEN_HOST_REQUIRED",
            "scope": "host_pipewire_skipped",
            "reason": "--skip-endurance requested; PipeWire PCM captures were not run",
            "subgates": {
                "quantum_1024": {"status": "OPEN_HOST_REQUIRED", "detail": "skipped via --skip-endurance"},
                "quantum_2048": {"status": "OPEN_HOST_REQUIRED", "detail": "skipped via --skip-endurance"},
                "speaker_monitor": {"status": "OPEN_HOST_REQUIRED", "detail": "skipped via --skip-endurance"},
            },
        }

    subgates: dict[str, dict[str, Any]] = {}
    all_ok = True

    pw_pre = (preflight or {}).get("pipewire", {})
    pw_48k_ok = bool(pw_pre.get("available")) and bool(pw_pre.get("clock_rate_48khz_ok", True))
    subgates["pipewire_preflight_48khz"] = {
        "status": "PASS" if pw_48k_ok else "FAIL",
        "detail": (
            f"PipeWire healthy at 48 kHz (default_sink={pw_pre.get('pactl_info', {}).get('Default Sink')})"
            if pw_48k_ok
            else "PipeWire unavailable or clock.rate != 48000"
        ),
    }
    if not pw_48k_ok:
        all_ok = False

    # Verify asset manifest SHA-256 digests from preflight (fail closed if < 36 assets!)
    assets = _as_dict(_as_dict(_as_dict(preflight).get("artifacts")).get("asset_digests"))
    mismatched_assets = [
        k for k, v in assets.items() if isinstance(v, dict) and v.get("matches_manifest") is not True
    ]
    asset_ok = len(assets) >= 36 and len(mismatched_assets) == 0
    subgates["asset_manifest_digests"] = {
        "status": "PASS" if asset_ok else "FAIL",
        "detail": (
            f"verified {len(assets)} audio/OST asset SHA-256 digests against manifests"
            if asset_ok
            else (
                f"incomplete audio/OST asset digests ({len(assets)}/36 expected)"
                if len(assets) < 36
                else f"SHA-256 mismatch or unverified assets: {mismatched_assets[:10]}"
            )
        ),
    }
    if not asset_ok:
        all_ok = False

    sg_1024 = _pcm_subgate("virtual-sink 1024/48000", pcm_1024, expected_quantum=1024)
    sg_2048 = _pcm_subgate("virtual-sink 2048/48000", pcm_2048, expected_quantum=2048)
    subgates["quantum_1024"] = sg_1024
    subgates["quantum_2048"] = sg_2048
    if sg_1024["status"] != "PASS" or sg_2048["status"] != "PASS":
        all_ok = False

    if audio_mode == "live-speaker-monitor":
        sg_spk = _pcm_subgate("live-speaker-monitor", pcm_speaker, expected_quantum=None)
        subgates["speaker_monitor"] = sg_spk
        if sg_spk["status"] != "PASS":
            all_ok = False
        scope = "virtual_sink_1024_2048_plus_live_speaker_monitor"
    else:
        subgates["speaker_monitor"] = {
            "status": "OPEN_HOST_REQUIRED",
            "detail": "run with --audio-mode=live-speaker-monitor to monitor SoundWire speaker path",
        }
        scope = "virtual_sink_1024_2048"

    return {
        "status": "PASS" if all_ok else "FAIL",
        "scope": scope,
        "reason": (
            f"PipeWire PCM and DSP gates passed ({scope})"
            if all_ok
            else "one or more PipeWire PCM/DSP gates failed"
        ),
        "subgates": subgates,
    }


def validate_against_schema(report: dict[str, Any], schema_path: Path | None) -> list[str]:
    """Zero-dependency structural validation against report.schema.json."""
    errors: list[str] = []
    if schema_path and schema_path.is_file():
        schema = json.loads(schema_path.read_text(encoding="utf-8"))
        for key in schema.get("required", []):
            if key not in report:
                errors.append(f"missing top-level required key: {key}")
        allowed_top = set(schema.get("properties", {}).keys())
        if schema.get("additionalProperties") is False:
            extra = set(report.keys()) - allowed_top
            if extra:
                errors.append(f"unexpected top-level keys: {sorted(extra)}")
        if report.get("schema_version") != schema["properties"]["schema_version"]["const"]:
            errors.append("schema_version const mismatch")

    ev = report.get("evidence_classes", {})
    if set(ev.keys()) != set(EVIDENCE_CLASSES):
        errors.append(f"evidence_classes keys must be exactly {EVIDENCE_CLASSES}, got {sorted(ev.keys())}")
    for cls_name in EVIDENCE_CLASSES:
        obj = ev.get(cls_name)
        if not isinstance(obj, dict):
            errors.append(f"evidence_classes.{cls_name} must be an object")
            continue
        if obj.get("status") not in VALID_STATUSES:
            errors.append(f"evidence_classes.{cls_name}.status invalid: {obj.get('status')}")
        for req_k in ("status", "scope", "reason", "subgates"):
            if req_k not in obj:
                errors.append(f"evidence_classes.{cls_name} missing '{req_k}'")
    return errors


def main(argv: list[str] | None = None) -> int:
    parser = argparse.ArgumentParser(
        description="Aggregate Tier 3 live harness layer outputs into 5-class receipt."
    )
    parser.add_argument(
        "--profile",
        choices=["ci", "host_virtual_sink", "host_full_release", "faults_only"],
        required=True,
    )
    parser.add_argument(
        "--audio-mode",
        choices=["none", "virtual-sink", "live-speaker-monitor"],
        default="virtual-sink",
    )
    parser.add_argument("--physical-check", action="store_true")
    parser.add_argument("--skip-endurance", action="store_true")
    parser.add_argument("--memory-capped", action="store_true")
    parser.add_argument("--run-id", default=None)
    parser.add_argument("--site-root", default="")
    parser.add_argument("--preflight", default=None)
    parser.add_argument("--pcm-1024", default=None)
    parser.add_argument("--pcm-2048", default=None)
    parser.add_argument("--pcm-speaker", default=None)
    parser.add_argument("--pcm-replay-1024", default=None)
    parser.add_argument("--pcm-replay-2048", default=None)
    parser.add_argument("--pcm-replay-speaker", default=None)
    parser.add_argument("--pcm-replay-out", default=None, help="Output combined compact PCM replay JSON file")
    parser.add_argument("--endurance", default=None)
    parser.add_argument("--faults", default=None)
    parser.add_argument("--physical", default=None)
    parser.add_argument(
        "--schema",
        default=str(Path(__file__).resolve().parent / "schemas" / "report.schema.json"),
    )
    parser.add_argument("--out", default=None, help="Output receipt JSON file")
    parser.add_argument("--quiet", action="store_true", help="Do not print receipt JSON to stdout")
    args = parser.parse_args(argv)

    preflight = load_json_opt(args.preflight)
    pcm_1024 = load_json_opt(args.pcm_1024)
    pcm_2048 = load_json_opt(args.pcm_2048)
    pcm_speaker = load_json_opt(args.pcm_speaker)
    pcm_replay_1024 = load_json_opt(args.pcm_replay_1024)
    pcm_replay_2048 = load_json_opt(args.pcm_replay_2048)
    pcm_replay_speaker = load_json_opt(args.pcm_replay_speaker)
    endurance = load_json_opt(args.endurance)
    faults = load_json_opt(args.faults)
    physical = load_json_opt(args.physical)

    ev_classes = {
        "reducer_injection": eval_reducer_injection(faults),
        "trusted_chromium_input": eval_trusted_chromium_input(
            args.profile, args.skip_endurance, endurance, faults
        ),
        "physical_host_input": eval_physical_host_input(
            args.physical_check, physical, preflight
        ),
        "in_page_audio_meter": eval_in_page_audio_meter(
            args.profile, args.skip_endurance, endurance, faults, pcm_1024, pcm_2048
        ),
        "host_pipewire_pcm": eval_host_pipewire_pcm(
            args.profile,
            args.audio_mode,
            args.skip_endurance,
            preflight,
            pcm_1024,
            pcm_2048,
            pcm_speaker,
        ),
    }

    # Determine applicable gates for this profile
    if args.profile in ("ci", "faults_only"):
        applicable = ["reducer_injection", "trusted_chromium_input", "in_page_audio_meter"]
    elif args.profile == "host_full_release":
        applicable = list(EVIDENCE_CLASSES)
    else:
        # host_virtual_sink
        applicable = ["reducer_injection", "in_page_audio_meter"]
        if not args.skip_endurance:
            applicable.extend(["trusted_chromium_input", "host_pipewire_pcm"])
        if args.physical_check:
            applicable.append("physical_host_input")

    failing_gates: list[str] = []
    open_gates: list[str] = []

    for cls_name, cls_obj in ev_classes.items():
        st = cls_obj["status"]
        if st == "FAIL":
            failing_gates.append(cls_name)
        elif st in ("OPEN_HOST_REQUIRED", "UNSUPPORTED_ENV"):
            open_gates.append(f"{cls_name}:{st}")
            if cls_name in applicable:
                failing_gates.append(f"{cls_name}({st})")
        for sg_name, sg_obj in cls_obj.get("subgates", {}).items():
            sgs = sg_obj.get("status")
            if sgs == "FAIL" and cls_name not in failing_gates:
                failing_gates.append(f"{cls_name}.{sg_name}")
            elif sgs in ("OPEN_HOST_REQUIRED", "UNSUPPORTED_ENV"):
                open_gates.append(f"{cls_name}.{sg_name}:{sgs}")
                if args.profile == "host_full_release":
                    failing_gates.append(f"{cls_name}.{sg_name}({sgs})")

    overall_pass = len(failing_gates) == 0
    # Host claim is closed ONLY if all 5 classes AND all subgates are PASS (zero open/unsupported/fail)
    host_claim_closed = (
        args.profile != "ci"
        and overall_pass
        and len(open_gates) == 0
        and all(ev_classes[c]["status"] == "PASS" for c in EVIDENCE_CLASSES)
    )

    chrom_pre = _as_dict(_as_dict(preflight).get("chromium"))
    art_pre = _as_dict(_as_dict(preflight).get("artifacts"))
    host_pre = _as_dict(_as_dict(preflight).get("host"))
    pw_pre = _as_dict(_as_dict(preflight).get("pipewire"))
    hypr_pre = _as_dict(_as_dict(preflight).get("hyprland"))

    end_env = _as_dict(_as_dict(endurance).get("environment"))
    flt_env = _as_dict(_as_dict(faults).get("environment"))
    browser_ver = (
        _as_dict(endurance).get("browserVersion")
        or end_env.get("browserVersion")
        or _as_dict(faults).get("browserVersion")
        or flt_env.get("browserVersion")
        or chrom_pre.get("version")
    )
    if isinstance(browser_ver, dict):
        browser_ver = str(browser_ver.get("product") or browser_ver.get("userAgent") or json.dumps(browser_ver))
    webgl_renderer = (
        _as_dict(endurance).get("webglRenderer")
        or end_env.get("webglRenderer")
        or _as_dict(faults).get("webglRenderer")
        or flt_env.get("webglRenderer")
    )
    fixture_seed = _as_dict(endurance).get("seed") or _as_dict(faults).get("seed")
    exec_pid = end_env.get("chromiumPid") or flt_env.get("chromiumPid")
    exec_exe_path = end_env.get("executingExePath") or flt_env.get("executingExePath")
    exec_exe_sha = end_env.get("executingExeSha256") or flt_env.get("executingExeSha256")

    now_iso = dt.datetime.now(dt.timezone.utc).strftime("%Y-%m-%dT%H:%M:%SZ")
    run_id = args.run_id or f"playtest-{dt.datetime.now(dt.timezone.utc).strftime('%Y%m%dT%H%M%SZ')}"

    # Emit compact combined PCM replay artifact and pin its SHA-256 in receipt digests (SOL-R1-13)
    pcm_replay_path_str: str | None = None
    pcm_replay_sha256: str | None = None
    replay_passes: dict[str, Any] = {}
    if isinstance(pcm_replay_1024, dict) and "_load_error" not in pcm_replay_1024:
        replay_passes["quantum_1024"] = pcm_replay_1024
    if isinstance(pcm_replay_2048, dict) and "_load_error" not in pcm_replay_2048:
        replay_passes["quantum_2048"] = pcm_replay_2048
    if isinstance(pcm_replay_speaker, dict) and "_load_error" not in pcm_replay_speaker:
        replay_passes["speaker_monitor"] = pcm_replay_speaker
    if args.pcm_replay_out and replay_passes:
        rp_out = Path(args.pcm_replay_out)
        rp_out.parent.mkdir(parents=True, exist_ok=True)
        fp_src = _as_dict(_as_dict(endurance).get("framePacing")) or _as_dict(_as_dict(endurance).get("frames"))
        replay_bundle = {
            "schema_version": "selunecraft.live_harness.pcm_replay_bundle.v3",
            "run_id": run_id,
            "timestamp_utc": now_iso,
            "git_head": _as_dict(preflight).get("git_head"),
            "git_dirty": _as_dict(preflight).get("git_dirty"),
            "profile": args.profile,
            "audio_mode": args.audio_mode,
            "replay_scope_limits": {
                "raw_wav_archived": False,
                "continuity_and_crossfade_source": "native_10ms_hop_20ms_rms_quantized_0p1_db",
                "true_peak_source": "cropped_17_sample_int16_neighborhoods_around_L_R_extrema_plus_global_true_peak",
                "cue_windows_source": "pre_filtered_10ms_baseline_and_5ms_20ms_rms_series_quantized_0p1_db",
                "frame_budget_source": "per_frame_raf_wall_tenths_ms_and_mbt_per_frame_dom_hundredths_ms_and_per_slice_trace",
                "wav_provenance": "pinned_by_wav_sha256_in_each_pass_wav_metadata",
            },
            "frame_budget_trace": {
                "p95Ms": fp_src.get("p95Ms"),
                "p99Ms": fp_src.get("p99Ms"),
                "maxMs": fp_src.get("maxMs"),
                "over33_3MsPct": fp_src.get("over33_3MsPct"),
                "maxFrameDomMs": fp_src.get("maxFrameDomMs"),
                "maxFrameDomPerfMs": fp_src.get("maxFrameDomPerfMs"),
                "maxAutosaveSliceMs": fp_src.get("maxAutosaveSliceMs"),
                "maxCombinedSaveDomMs": fp_src.get("maxCombinedSaveDomMs"),
                "maxCombinedSaveDomPerfMs": fp_src.get("maxCombinedSaveDomPerfMs"),
                "pacingWindowStartPerfMs": fp_src.get("pacingWindowStartPerfMs"),
                "autosaveSliceCount": fp_src.get("autosaveSliceCount"),
                "autosaveCommitCount": fp_src.get("autosaveCommitCount"),
                "frame_wall_ms_tenths": fp_src.get("frameWallMsTenths", []),
                "frame_dom_ms_hundredths": fp_src.get("frameDomMsHundredths", []),
                "autosave_slice_trace": fp_src.get("autosaveSliceTrace", []),
            } if fp_src else None,
            "passes": replay_passes,
        }
        replay_bytes = (json.dumps(replay_bundle, separators=(",", ":")) + "\n").encode("utf-8")
        rp_out.write_bytes(replay_bytes)
        pcm_replay_path_str = str(rp_out)
        pcm_replay_sha256 = hashlib.sha256(replay_bytes).hexdigest()

    # Determine CSP scope truthfully from preflight static <meta> CSP check (Fable L-4)
    meta_csp = _as_dict(art_pre.get("static_meta_csp"))
    play_csp_ok = bool(_as_dict(meta_csp.get("play_index_html")).get("strict_no_unsafe_tokens"))
    launcher_csp_ok = bool(_as_dict(meta_csp.get("launcher_html")).get("strict_no_unsafe_tokens"))
    if play_csp_ok and launcher_csp_ok:
        csp_scope = "static_meta_csp_on_play_and_launcher_plus_strict_http_headers"
    elif play_csp_ok:
        csp_scope = "static_meta_csp_on_play_plus_strict_http_headers"
    else:
        csp_scope = "http_response_headers_only_no_meta_csp_in_static_html"

    receipt: dict[str, Any] = {
        "schema_version": "selunecraft.live_harness.report.v1",
        "run_id": run_id,
        "timestamp_utc": now_iso,
        "profile": args.profile,
        "audio_mode": args.audio_mode,
        "physical_check_requested": bool(args.physical_check),
        "overall_verdict": "PASS" if overall_pass else "FAIL",
        "host_claim_closed": host_claim_closed,
        "exit_code": 0 if overall_pass else 1,
        "applicable_gates": applicable,
        "failing_gates": failing_gates,
        "open_gates": open_gates,
        "evidence_classes": ev_classes,
        "digests": {
            "git_head": _as_dict(preflight).get("git_head"),
            "git_dirty": _as_dict(preflight).get("git_dirty"),
            "site_root": args.site_root or art_pre.get("site_root", ""),
            "chromium_launcher_path": chrom_pre.get("launcher_path"),
            "chromium_launcher_sha256": chrom_pre.get("launcher_sha256"),
            "chromium_binary_path": chrom_pre.get("resolved_binary_path"),
            "chromium_binary_sha256": chrom_pre.get("resolved_binary_sha256"),
            "chromium_executing_pid": int(exec_pid) if isinstance(exec_pid, int) else None,
            "chromium_executing_exe_path": exec_exe_path,
            "chromium_executing_exe_sha256": exec_exe_sha,
            "chromium_browser_version": browser_ver,
            "chromium_stale_running_detected": bool(chrom_pre.get("stale_running_detected", False)),
            "audio_manifest_sha256": art_pre.get("audio_manifest_sha256"),
            "ost_manifest_sha256": art_pre.get("ost_manifest_sha256"),
            "pcm_replay_artifact_path": pcm_replay_path_str,
            "pcm_replay_artifact_sha256": pcm_replay_sha256,
            "bundle_digests": art_pre.get("bundle_digests", {}),
            "source_and_harness_digests": art_pre.get("source_and_harness_digests", {}),
            "asset_digests": art_pre.get("asset_digests", {}),
            "tool_versions": _as_dict(preflight).get("tool_versions", {}),
        },
        "environment": {
            "hostname": host_pre.get("hostname"),
            "kernel": host_pre.get("kernel"),
            "arch": host_pre.get("arch"),
            "compositor": host_pre.get("compositor"),
            "backend": host_pre.get("xdg_session_type"),
            "webgl_renderer": webgl_renderer,
            "fixture_seed": int(fixture_seed) if isinstance(fixture_seed, int) else None,
            "dwt_status": hypr_pre.get("dwt_verdict") or hypr_pre.get("dwt_status"),
            "csp_scope": csp_scope,
            "memory_capped": bool(args.memory_capped),
            "pipewire_settings": pw_pre.get("settings", {}),
            "preflight_warnings": _as_dict(preflight).get("warnings", []),
        },
        "layer_results": {
            "preflight": preflight,
            "pcm_1024": pcm_1024,
            "pcm_2048": pcm_2048,
            "pcm_speaker_monitor": pcm_speaker,
            "endurance_60s": endurance,
            "fault_matrix": faults,
            "physical_check": physical,
        },
        "thresholds": SPEC_THRESHOLDS,
    }

    schema_errors = validate_against_schema(receipt, Path(args.schema) if args.schema else None)
    if schema_errors:
        sys.stderr.write(f"[verdict] SCHEMA VALIDATION ERROR: {schema_errors}\n")
        return 2

    encoded = json.dumps(receipt, indent=2)
    if args.out:
        out_p = Path(args.out)
        out_p.parent.mkdir(parents=True, exist_ok=True)
        out_p.write_text(encoded + "\n", encoding="utf-8")
    if not args.quiet:
        sys.stdout.write(encoded + "\n")
    return 0 if overall_pass else 1


if __name__ == "__main__":
    raise SystemExit(main())
