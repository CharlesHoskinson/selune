#!/usr/bin/env python3
"""Pure Python 3 stdlib PipeWire PCM & DSP analyzer for SeluneCraft live harness.

Implements Layer 1 DSP gates from SOL-NAV-AUDIO-MODELING-SPEC.md Section 6:
  1. Two-pulse UI sync detector (500 ms spacing within 25 ms, alignment <10 ms).
  2. 20 ms window / 10 ms hop stereo (L & R) and mono RMS music continuity
     (zero unexpected active dropouts >40 ms below -55 dBFS checking BOTH L & R,
     mean active RMS >= -32 dBFS, p05 >= -46 dBFS).
  3. Bounded zero-sample run detector (zero runs >= 64 consecutive zero frames
     bounded by active PCM).
  4. Clipping detector (samples >= 32766 or <= -32767 or reconstructed peak >= 0 dBFS).
  5. Isolated SFX gate (baseline < -65 dBFS; >=4 footsteps > -32, air swing > -30,
     mob hit > -28, mining contact + >=2 stages + break > -30 within 150 ms windows).
  6. Mixed SFX 1.5-8 kHz biquad bandpass transient crest (>= +3.0 dB steps/mining,
     >= +3.5 dB combat vs local 500 ms pre-cue OST baseline).
  7. pw-top 1 Hz snapshot parser checking Chromium & selected sink error deltas == 0.
"""

from __future__ import annotations

import argparse
import array
import hashlib
import json
import math
import operator
import re
import struct
import sys
import wave
from pathlib import Path
from typing import Any

EPS_POWER = 1e-12
FULL_SCALE = 32768.0
FULL_SCALE_SQ = FULL_SCALE * FULL_SCALE


def power_to_dbfs(mean_sq: float) -> float:
    ratio = mean_sq / FULL_SCALE_SQ
    if ratio <= EPS_POWER:
        return -120.0
    return 10.0 * math.log10(ratio)


def amp_to_dbfs(amp: float) -> float:
    ratio = abs(amp) / FULL_SCALE
    if ratio <= 1e-6:
        return -120.0
    return 20.0 * math.log10(ratio)


def percentile(sorted_vals: list[float], p: float) -> float:
    if not sorted_vals:
        return -120.0
    if len(sorted_vals) == 1:
        return sorted_vals[0]
    idx = (p / 100.0) * (len(sorted_vals) - 1)
    lo = int(math.floor(idx))
    hi = min(len(sorted_vals) - 1, lo + 1)
    frac = idx - lo
    return sorted_vals[lo] * (1.0 - frac) + sorted_vals[hi] * frac


def read_wav_s16(path: str | Path) -> dict[str, Any]:
    with wave.open(str(path), "rb") as wf:
        nchannels = wf.getnchannels()
        sampwidth = wf.getsampwidth()
        framerate = wf.getframerate()
        nframes = wf.getnframes()
        raw_bytes = wf.readframes(nframes)

    if sampwidth != 2:
        raise ValueError(f"Expected 16-bit PCM (sampwidth=2), got sampwidth={sampwidth}")
    if nchannels not in (1, 2):
        raise ValueError(f"Expected mono or stereo WAV, got nchannels={nchannels}")

    samples = array.array("h")
    samples.frombytes(raw_bytes)
    if sys.byteorder != "little":
        samples.byteswap()

    if nchannels == 2:
        left = samples[0::2]
        right = samples[1::2]
    else:
        left = samples
        right = samples

    actual_frames = len(left)
    return {
        "path": str(path),
        "nchannels": nchannels,
        "sampwidth": sampwidth,
        "framerate": framerate,
        "nframes": actual_frames,
        "duration_ms": (actual_frames / float(framerate)) * 1000.0 if framerate > 0 else 0.0,
        "raw_bytes": raw_bytes,
        "samples": samples,
        "left": left,
        "right": right,
    }


def make_biquad_butterworth(kind: str, fc_hz: float, fs_hz: float) -> tuple[float, float, float, float, float]:
    """Return normalized RBJ Butterworth biquad coefficients (b0, b1, b2, a1, a2)."""
    w0 = 2.0 * math.pi * fc_hz / fs_hz
    cos_w0 = math.cos(w0)
    sin_w0 = math.sin(w0)
    q = 1.0 / math.sqrt(2.0)
    alpha = sin_w0 / (2.0 * q)

    if kind == "hpf":
        b0 = (1.0 + cos_w0) * 0.5
        b1 = -(1.0 + cos_w0)
        b2 = (1.0 + cos_w0) * 0.5
    elif kind == "lpf":
        b0 = (1.0 - cos_w0) * 0.5
        b1 = 1.0 - cos_w0
        b2 = (1.0 - cos_w0) * 0.5
    else:
        raise ValueError(f"Unsupported biquad kind: {kind}")

    a0 = 1.0 + alpha
    a1 = -2.0 * cos_w0
    a2 = 1.0 - alpha
    return (b0 / a0, b1 / a0, b2 / a0, a1 / a0, a2 / a0)


def apply_biquad(signal: array.array | list[float], coeffs: tuple[float, float, float, float, float]) -> list[float]:
    """Direct Form II Transposed biquad filter."""
    b0, b1, b2, a1, a2 = coeffs
    z1 = 0.0
    z2 = 0.0
    out = [0.0] * len(signal)
    for i, x in enumerate(signal):
        xf = float(x)
        y = b0 * xf + z1
        z1 = b1 * xf - a1 * y + z2
        z2 = b2 * xf - a2 * y
        out[i] = y
    return out


def bandpass_1500_8000(signal: array.array | list[float], fs_hz: float) -> list[float]:
    hpf = make_biquad_butterworth("hpf", 1500.0, fs_hz)
    lpf = make_biquad_butterworth("lpf", 8000.0, fs_hz)
    return apply_biquad(apply_biquad(signal, hpf), lpf)


def bandpass_60_600(signal: array.array | list[float], fs_hz: float) -> list[float]:
    """2nd-order Butterworth 60-600 Hz bandpass isolating OST low/mid bed energy in PCM."""
    hpf = make_biquad_butterworth("hpf", 60.0, fs_hz)
    lpf = make_biquad_butterworth("lpf", 600.0, fs_hz)
    return apply_biquad(apply_biquad(signal, hpf), lpf)


def detect_sync_pulses(
    left: array.array,
    right: array.array,
    fs: int,
    timeline: dict[str, Any] | None,
) -> dict[str, Any]:
    """Detect 2-pulse (500 ms) or 3-pulse asymmetric (500 ms + 750 ms) sync train and align game clock to WAV clock."""
    t_pulses = (timeline or {}).get("sync_pulses_ms")
    t0_game: float | None = None
    t1_game: float | None = None
    t2_game: float | None = None
    expected_spacing2: float | None = None
    if isinstance(t_pulses, list) and len(t_pulses) >= 3:
        t0_game = float(t_pulses[0])
        t1_game = float(t_pulses[1])
        t2_game = float(t_pulses[2])
        expected_spacing = t1_game - t0_game
        expected_spacing2 = t2_game - t1_game
    elif isinstance(t_pulses, list) and len(t_pulses) >= 2:
        t0_game = float(t_pulses[0])
        t1_game = float(t_pulses[1])
        expected_spacing = t1_game - t0_game
    else:
        expected_spacing = 500.0

    nframes = len(left)
    duration_ms = (nframes / float(fs)) * 1000.0
    search_win = (timeline or {}).get("sync_search_window_ms")
    if isinstance(search_win, list) and len(search_win) == 2:
        search_start_ms = max(0.0, float(search_win[0]))
        search_end_ms = min(duration_ms, float(search_win[1]))
    else:
        search_start_ms = 0.0
        search_end_ms = min(duration_ms, 15000.0)

    hop_frames = max(1, int(round(fs * 0.001)))  # 1 ms hop (48 frames at 48 kHz)
    win_hops = 5  # 5 ms sliding RMS window
    start_f = int(round(search_start_ms * fs / 1000.0))
    end_f = min(nframes, int(round(search_end_ms * fs / 1000.0)))
    n_hops = max(0, (end_f - start_f) // hop_frames)

    if n_hops < win_hops + 10:
        return {
            "checked": True,
            "passed": False,
            "reason": "audio too short for sync pulse detection",
            "expected_spacing_ms": expected_spacing,
            "detected_pulses_wav_ms": [],
            "offset_ms": 0.0,
            "spacing_ms": None,
            "spacing_error_ms": None,
            "alignment_error_ms": None,
        }

    # Compute 1 ms chunk sum-of-squares for L and R
    mul = operator.mul
    ss_l = [0.0] * n_hops
    ss_r = [0.0] * n_hops
    for h in range(n_hops):
        a = start_f + h * hop_frames
        b = a + hop_frames
        lc = left[a:b]
        rc = right[a:b]
        ss_l[h] = float(sum(map(mul, lc, lc)))
        ss_r[h] = float(sum(map(mul, rc, rc)))

    # 5 ms sliding RMS (stereo max of L and R)
    win_frames = win_hops * hop_frames
    env_db: list[float] = []
    acc_l = sum(ss_l[:win_hops])
    acc_r = sum(ss_r[:win_hops])
    for h in range(n_hops - win_hops + 1):
        if h > 0:
            acc_l += ss_l[h + win_hops - 1] - ss_l[h - 1]
            acc_r += ss_r[h + win_hops - 1] - ss_r[h - 1]
        db_l = power_to_dbfs(acc_l / win_frames)
        db_r = power_to_dbfs(acc_r / win_frames)
        env_db.append(db_l if db_l >= db_r else db_r)

    # Identify discrete short bursts (5 ms .. 220 ms) rising sharply above local pre-burst floor
    sorted_env = sorted(env_db)
    floor_db = percentile(sorted_env, 25.0)
    thresh_db = max(floor_db + 12.0, -40.0)

    bursts: list[dict[str, float]] = []
    i = 0
    n_env = len(env_db)
    while i < n_env:
        if env_db[i] >= thresh_db:
            j = i
            peak_db = env_db[i]
            while j < n_env and env_db[j] >= thresh_db - 4.0:
                if env_db[j] > peak_db:
                    peak_db = env_db[j]
                j += 1
            burst_len_ms = j - i
            # Short pulse burst check: 5..250 ms and sharp rise over preceding 40 ms
            pre_start = max(0, i - 45)
            pre_end = max(0, i - 5)
            pre_floor = (
                percentile(sorted(env_db[pre_start:pre_end]), 50.0)
                if pre_end > pre_start
                else floor_db
            )
            if 5 <= burst_len_ms <= 250 and (peak_db - pre_floor) >= 10.0:
                # Find rising-edge onset crossing (peak_db - 6 dB)
                onset_idx = i
                edge_thresh = max(thresh_db, peak_db - 6.0)
                for k in range(i, min(j, i + 30)):
                    if env_db[k] >= edge_thresh:
                        onset_idx = k
                        break
                # Add +2.5 ms? No: 5 ms window centered at onset_idx + 2.5 ms first crosses -6 dB
                # right when ~25% of the window overlaps the pulse, i.e., onset is near onset_idx + 2 ms.
                # Even better: refine onset to exact 1 ms sub-chunk crossing -6 dB of burst peak!
                chunk_peak = max(
                    max(ss_l[i : min(j + win_hops, n_hops)]),
                    max(ss_r[i : min(j + win_hops, n_hops)]),
                )
                chunk_edge = chunk_peak * 0.25  # -6 dB power
                exact_hop = onset_idx
                for k in range(max(0, i - 2), min(n_hops, j + win_hops)):
                    if max(ss_l[k], ss_r[k]) >= chunk_edge:
                        exact_hop = k
                        break
                onset_ms = search_start_ms + (exact_hop * hop_frames / float(fs)) * 1000.0
                bursts.append(
                    {
                        "onset_ms": round(onset_ms, 2),
                        "duration_ms": float(burst_len_ms),
                        "peak_dbfs": round(peak_db, 2),
                    }
                )
            i = j + 1
        else:
            i += 1

    want_triple = expected_spacing2 is not None and t2_game is not None
    min_needed = 3 if want_triple else 2
    if len(bursts) < min_needed:
        return {
            "checked": True,
            "passed": False,
            "reason": f"expected {min_needed} sync pulses, detected {len(bursts)}",
            "expected_spacing_ms": expected_spacing,
            "expected_spacing2_ms": expected_spacing2,
            "detected_pulses_wav_ms": [b["onset_ms"] for b in bursts],
            "candidate_bursts": bursts,
            "offset_ms": 0.0,
            "spacing_ms": None,
            "spacing_error_ms": None,
            "spacing2_ms": None,
            "spacing2_error_ms": None,
            "alignment_error_ms": None,
        }

    if want_triple and expected_spacing2 is not None and t0_game is not None and t1_game is not None and t2_game is not None:
        best_triple: tuple[dict[str, float], dict[str, float], dict[str, float]] | None = None
        best_err = float("inf")
        for idx_a in range(len(bursts)):
            for idx_b in range(idx_a + 1, len(bursts)):
                sp1 = bursts[idx_b]["onset_ms"] - bursts[idx_a]["onset_ms"]
                if sp1 < 150.0 or sp1 > expected_spacing + 250.0:
                    continue
                for idx_c in range(idx_b + 1, len(bursts)):
                    sp2 = bursts[idx_c]["onset_ms"] - bursts[idx_b]["onset_ms"]
                    if sp2 < 150.0 or sp2 > expected_spacing2 + 250.0:
                        continue
                    err = abs(sp1 - expected_spacing) + abs(sp2 - expected_spacing2)
                    if err < best_err:
                        best_err = err
                        best_triple = (bursts[idx_a], bursts[idx_b], bursts[idx_c])

        if best_triple is None:
            return {
                "checked": True,
                "passed": False,
                "reason": "no valid 3-pulse asymmetric sync train detected",
                "expected_spacing_ms": expected_spacing,
                "expected_spacing2_ms": expected_spacing2,
                "detected_pulses_wav_ms": [b["onset_ms"] for b in bursts],
                "offset_ms": 0.0,
                "spacing_ms": None,
                "spacing_error_ms": None,
                "spacing2_ms": None,
                "spacing2_error_ms": None,
                "alignment_error_ms": None,
            }

        p0 = best_triple[0]["onset_ms"]
        p1 = best_triple[1]["onset_ms"]
        p2 = best_triple[2]["onset_ms"]
        spacing_ms = p1 - p0
        spacing2_ms = p2 - p1
        spacing_err = abs(spacing_ms - expected_spacing)
        spacing2_err = abs(spacing2_ms - expected_spacing2)
        spacing_nominal_err = abs(spacing_ms - 500.0)
        offset_ms = ((p0 - t0_game) + (p1 - t1_game) + (p2 - t2_game)) / 3.0
        align_err = max(
            abs((p0 - offset_ms) - t0_game),
            abs((p1 - offset_ms) - t1_game),
            abs((p2 - offset_ms) - t2_game),
        )
        exp_wav = (timeline or {}).get("expected_wav_pulses_ms")
        if isinstance(exp_wav, list) and len(exp_wav) >= 3:
            wav_err = max(
                abs(p0 - float(exp_wav[0])),
                abs(p1 - float(exp_wav[1])),
                abs(p2 - float(exp_wav[2])),
            )
            align_err = max(align_err, wav_err)

        passed = (
            spacing_err <= 25.0
            and spacing2_err <= 25.0
            and spacing_nominal_err <= 25.0
            and align_err < 10.0
        )
        reason = (
            "3-pulse asymmetric sync train spacing and alignment within spec"
            if passed
            else f"sp1_err={spacing_err:.2f}ms, sp2_err={spacing2_err:.2f}ms (max 25), align_err={align_err:.2f}ms (max <10)"
        )
        return {
            "checked": True,
            "passed": passed,
            "reason": reason,
            "pulse_count": 3,
            "expected_spacing_ms": round(expected_spacing, 2),
            "expected_spacing2_ms": round(expected_spacing2, 2),
            "detected_pulses_wav_ms": [round(p0, 2), round(p1, 2), round(p2, 2)],
            "spacing_ms": round(spacing_ms, 2),
            "spacing_error_ms": round(spacing_err, 2),
            "spacing2_ms": round(spacing2_ms, 2),
            "spacing2_error_ms": round(spacing2_err, 2),
            "offset_ms": round(offset_ms, 2),
            "alignment_error_ms": round(align_err, 2),
            "candidate_burst_count": len(bursts),
        }

    # 2-pulse mode: find pair closest to expected_spacing (~500 ms) with minimum separation >= 150 ms
    best_pair: tuple[dict[str, float], dict[str, float]] | None = None
    best_err = float("inf")
    for idx_a in range(len(bursts)):
        for idx_b in range(idx_a + 1, len(bursts)):
            sp = bursts[idx_b]["onset_ms"] - bursts[idx_a]["onset_ms"]
            if sp < 150.0:
                continue
            err = abs(sp - expected_spacing)
            if err < best_err:
                best_err = err
                best_pair = (bursts[idx_a], bursts[idx_b])

    if best_pair is None:
        return {
            "checked": True,
            "passed": False,
            "reason": "no valid sync pulse pair separated by >=150 ms",
            "expected_spacing_ms": expected_spacing,
            "detected_pulses_wav_ms": [b["onset_ms"] for b in bursts],
            "offset_ms": 0.0,
            "spacing_ms": None,
            "spacing_error_ms": None,
            "alignment_error_ms": None,
        }

    p0 = best_pair[0]["onset_ms"]
    p1 = best_pair[1]["onset_ms"]
    spacing_ms = p1 - p0
    spacing_err = abs(spacing_ms - expected_spacing)
    spacing_nominal_err = abs(spacing_ms - 500.0)

    if t0_game is not None and t1_game is not None:
        offset_ms = 0.5 * ((p0 - t0_game) + (p1 - t1_game))
        align_err = max(abs((p0 - offset_ms) - t0_game), abs((p1 - offset_ms) - t1_game))
    else:
        offset_ms = 0.0
        align_err = spacing_err * 0.5

    # If timeline also specifies an expected WAV pulse pair (for calibration tests), verify it too
    exp_wav = (timeline or {}).get("expected_wav_pulses_ms")
    if isinstance(exp_wav, list) and len(exp_wav) >= 2:
        wav_err = max(abs(p0 - float(exp_wav[0])), abs(p1 - float(exp_wav[1])))
        align_err = max(align_err, wav_err)

    passed = spacing_err <= 25.0 and spacing_nominal_err <= 25.0 and align_err < 10.0
    reason = (
        "sync pulse spacing and alignment within spec"
        if passed
        else f"spacing_err={spacing_err:.2f}ms (max 25), align_err={align_err:.2f}ms (max <10)"
    )

    return {
        "checked": True,
        "passed": passed,
        "reason": reason,
        "pulse_count": 2,
        "expected_spacing_ms": expected_spacing,
        "detected_pulses_wav_ms": [round(p0, 2), round(p1, 2)],
        "spacing_ms": round(spacing_ms, 2),
        "spacing_error_ms": round(spacing_err, 2),
        "offset_ms": round(offset_ms, 2),
        "alignment_error_ms": round(align_err, 2),
        "candidate_burst_count": len(bursts),
    }


def compute_rms_windows(
    left: array.array, right: array.array, fs: int
) -> list[dict[str, float]]:
    """Compute 20 ms window / 10 ms hop L, R, mono, and stereo RMS in dBFS."""
    hop_frames = int(round(fs * 0.010))  # 480 frames at 48 kHz
    win_frames = hop_frames * 2  # 960 frames (20 ms)
    nframes = len(left)
    n_hops = nframes // hop_frames
    if n_hops < 2:
        return []

    mul = operator.mul
    ss_l = [0.0] * n_hops
    ss_r = [0.0] * n_hops
    ss_m = [0.0] * n_hops

    for h in range(n_hops):
        a = h * hop_frames
        b = a + hop_frames
        lc = left[a:b]
        rc = right[a:b]
        sl = float(sum(map(mul, lc, lc)))
        sr = float(sum(map(mul, rc, rc)))
        slr = float(sum(map(mul, lc, rc)))
        ss_l[h] = sl
        ss_r[h] = sr
        # mono = 0.5 * (L + R) => mono^2 = 0.25 * (L^2 + R^2 + 2*L*R)
        ss_m[h] = max(0.0, 0.25 * (sl + sr + 2.0 * slr))

    windows: list[dict[str, float]] = []
    inv_win = 1.0 / float(win_frames)
    for w in range(n_hops - 1):
        pl = (ss_l[w] + ss_l[w + 1]) * inv_win
        pr = (ss_r[w] + ss_r[w + 1]) * inv_win
        pm = (ss_m[w] + ss_m[w + 1]) * inv_win
        p_stereo = 0.5 * (pl + pr)

        db_l = power_to_dbfs(pl)
        db_r = power_to_dbfs(pr)
        db_m = power_to_dbfs(pm)
        db_max = db_l if db_l >= db_r else db_r
        db_stereo = power_to_dbfs(p_stereo)

        start_ms = w * 10.0
        windows.append(
            {
                "start_ms": start_ms,
                "end_ms": start_ms + 20.0,
                "mid_ms": start_ms + 10.0,
                "rms_l_db": db_l,
                "rms_r_db": db_r,
                "rms_mono_db": db_m,
                "stereo_max_db": db_max,
                "stereo_power_db": db_stereo,
                "stereo_power": p_stereo,
            }
        )
    return windows


def _interval_contains(intervals: list[tuple[float, float]], t_ms: float) -> bool:
    for a, b in intervals:
        if a <= t_ms <= b:
            return True
    return False


def _intervals_overlap(a0: float, a1: float, b0: float, b1: float) -> bool:
    return a0 < b1 and b0 < a1


def resolve_intervals(
    raw_list: list[Any] | None, offset_ms: float, already_wav_clock: bool
) -> list[tuple[float, float]]:
    shift = 0.0 if already_wav_clock else offset_ms
    out: list[tuple[float, float]] = []
    if not isinstance(raw_list, list):
        return out
    for item in raw_list:
        if isinstance(item, dict) and "start_ms" in item and "end_ms" in item:
            out.append((float(item["start_ms"]) + shift, float(item["end_ms"]) + shift))
        elif isinstance(item, list) and len(item) == 2:
            out.append((float(item[0]) + shift, float(item[1]) + shift))
    return out


def analyze_music_continuity(
    windows: list[dict[str, float]],
    active_intervals: list[tuple[float, float]],
    excluded_intervals: list[tuple[float, float]],
    sync_end_ms: float,
) -> dict[str, Any]:
    if not windows:
        return {
            "passed": False,
            "reason": "no 20 ms RMS windows computed",
            "active_window_count": 0,
            "unexpected_dropouts_over_40ms": [],
            "downmix_cancellation_windows": 0,
            "mean_active_rms_dbfs": -120.0,
            "p05_active_rms_dbfs": -120.0,
        }

    # If no explicit active intervals were supplied, auto-detect from active span after sync pulses
    effective_active = list(active_intervals)
    auto_detected = False
    if not effective_active:
        auto_detected = True
        loud_indices = [
            idx
            for idx, w in enumerate(windows)
            if w["mid_ms"] >= sync_end_ms
            and not _interval_contains(excluded_intervals, w["mid_ms"])
            and w["stereo_max_db"] >= -55.0
        ]
        if loud_indices:
            effective_active = [
                (windows[loud_indices[0]]["start_ms"], windows[loud_indices[-1]]["end_ms"])
            ]

    active_windows: list[dict[str, float]] = []
    dropouts: list[dict[str, Any]] = []
    downmix_cancel_count = 0

    for iv_start, iv_end in effective_active:
        iv_wins = [
            w
            for w in windows
            if w["start_ms"] >= iv_start - 1e-6
            and w["end_ms"] <= iv_end + 1e-6
            and not _interval_contains(excluded_intervals, w["mid_ms"])
        ]
        if not iv_wins:
            continue
        active_windows.extend(iv_wins)

        run_start: int | None = None
        for idx, w in enumerate(iv_wins):
            # Check BOTH L and R before flagging dropout!
            if w["rms_mono_db"] < -55.0 and w["stereo_max_db"] >= -55.0:
                downmix_cancel_count += 1
            is_drop = w["rms_l_db"] < -55.0 and w["rms_r_db"] < -55.0
            if is_drop:
                if run_start is None:
                    run_start = idx
            else:
                if run_start is not None:
                    run_len = idx - run_start
                    dur_ms = (run_len - 1) * 10.0 + 20.0
                    if dur_ms > 40.0:
                        seg = iv_wins[run_start:idx]
                        dropouts.append(
                            {
                                "start_ms": round(seg[0]["start_ms"], 1),
                                "end_ms": round(seg[-1]["end_ms"], 1),
                                "duration_ms": round(dur_ms, 1),
                                "min_stereo_max_dbfs": round(
                                    min(x["stereo_max_db"] for x in seg), 2
                                ),
                            }
                        )
                    run_start = None
        if run_start is not None:
            run_len = len(iv_wins) - run_start
            dur_ms = (run_len - 1) * 10.0 + 20.0
            if dur_ms > 40.0:
                seg = iv_wins[run_start:]
                dropouts.append(
                    {
                        "start_ms": round(seg[0]["start_ms"], 1),
                        "end_ms": round(seg[-1]["end_ms"], 1),
                        "duration_ms": round(dur_ms, 1),
                        "min_stereo_max_dbfs": round(
                            min(x["stereo_max_db"] for x in seg), 2
                        ),
                    }
                )

    if not active_windows:
        return {
            "passed": False,
            "reason": "no active windows found in audio",
            "auto_detected_active_intervals": auto_detected,
            "active_window_count": 0,
            "unexpected_dropouts_over_40ms": [],
            "downmix_cancellation_windows": downmix_cancel_count,
            "mean_active_rms_dbfs": -120.0,
            "p05_active_rms_dbfs": -120.0,
        }

    mean_power = sum(w["stereo_power"] for w in active_windows) / float(len(active_windows))
    mean_rms_db = power_to_dbfs(mean_power)
    sorted_db = sorted(w["stereo_power_db"] for w in active_windows)
    p05_db = percentile(sorted_db, 5.0)
    min_db = sorted_db[0]

    passed = (
        len(dropouts) == 0
        and mean_rms_db >= -32.0
        and p05_db >= -46.0
    )
    failures: list[str] = []
    if dropouts:
        failures.append(f"{len(dropouts)} dropout(s) >40ms below -55 dBFS")
    if mean_rms_db < -32.0:
        failures.append(f"mean active RMS {mean_rms_db:.2f} dBFS < -32.0 dBFS")
    if p05_db < -46.0:
        failures.append(f"p05 active RMS {p05_db:.2f} dBFS < -46.0 dBFS")

    return {
        "passed": passed,
        "reason": "music continuity within thresholds" if passed else "; ".join(failures),
        "auto_detected_active_intervals": auto_detected,
        "active_window_count": len(active_windows),
        "unexpected_dropouts_over_40ms": dropouts,
        "dropout_count_over_40ms": len(dropouts),
        "downmix_cancellation_windows": downmix_cancel_count,
        "mean_active_rms_dbfs": round(mean_rms_db, 2),
        "p05_active_rms_dbfs": round(p05_db, 2),
        "min_active_rms_dbfs": round(min_db, 2),
    }


def detect_bounded_zero_runs(
    raw_bytes: bytes,
    left: array.array,
    right: array.array,
    nchannels: int,
    fs: int,
    active_intervals: list[tuple[float, float]],
    excluded_intervals: list[tuple[float, float]],
    min_run_frames: int = 64,
) -> dict[str, Any]:
    """Detect runs of >= 64 consecutive zero frames bounded by active PCM."""
    frame_bytes = nchannels * 2
    nframes = len(left)
    zero_frame = b"\x00" * frame_bytes
    needle = zero_frame * min_run_frames
    active_sample_thresh = 58  # ~ -55 dBFS peak

    bounded_runs: list[dict[str, Any]] = []
    search_pos = 0
    total_bytes = nframes * frame_bytes

    while search_pos < total_bytes:
        hit = raw_bytes.find(needle, search_pos)
        if hit == -1:
            break

        # Align hit upward to frame boundary
        rem = hit % frame_bytes
        start_f = (hit + (frame_bytes - rem if rem else 0)) // frame_bytes
        # Verify start_f is actually a zero frame and expand backward
        while start_f > 0 and left[start_f - 1] == 0 and right[start_f - 1] == 0:
            start_f -= 1
        end_f = start_f
        while end_f < nframes and left[end_f] == 0 and right[end_f] == 0:
            end_f += 1

        run_len = end_f - start_f
        search_pos = max(hit + frame_bytes, end_f * frame_bytes)

        if run_len < min_run_frames:
            continue

        start_ms = (start_f / float(fs)) * 1000.0
        end_ms = (end_f / float(fs)) * 1000.0

        # Skip runs inside excluded intervals (intentional mute / stop / isolated-SFX quiet bed)
        if any(_intervals_overlap(start_ms, end_ms, ex0, ex1) for ex0, ex1 in excluded_intervals):
            continue

        # If explicit active intervals exist, check whether run falls inside an active interval
        if active_intervals and not any(
            _intervals_overlap(start_ms, end_ms, a0, a1) for a0, a1 in active_intervals
        ):
            continue

        # Check bounded by active PCM both before start_f and after end_f
        look = fs * 5  # up to 5 seconds on each side
        pre_lo = max(0, start_f - look)
        post_hi = min(nframes, end_f + look)
        pre_l = left[pre_lo:start_f]
        pre_r = right[pre_lo:start_f]
        post_l = left[end_f:post_hi]
        post_r = right[end_f:post_hi]

        has_pre = bool(pre_l) and (
            max(abs(max(pre_l)), abs(min(pre_l)), abs(max(pre_r)), abs(min(pre_r)))
            >= active_sample_thresh
        )
        has_post = bool(post_l) and (
            max(abs(max(post_l)), abs(min(post_l)), abs(max(post_r)), abs(min(post_r)))
            >= active_sample_thresh
        )

        if has_pre and has_post:
            bounded_runs.append(
                {
                    "start_frame": start_f,
                    "end_frame": end_f,
                    "length_frames": run_len,
                    "start_ms": round(start_ms, 2),
                    "end_ms": round(end_ms, 2),
                    "duration_ms": round((run_len / float(fs)) * 1000.0, 2),
                }
            )

    passed = len(bounded_runs) == 0
    return {
        "passed": passed,
        "min_run_threshold_frames": min_run_frames,
        "bounded_zero_runs_count": len(bounded_runs),
        "bounded_zero_runs": bounded_runs[:50],
        "reason": (
            "zero bounded >=64-sample zero-fill runs"
            if passed
            else f"detected {len(bounded_runs)} bounded zero-fill run(s) >= {min_run_frames} frames"
        ),
    }


def _catmull_rom_4x_peak(samples: list[int] | array.array, initial_peak: float = 0.0) -> float:
    """Single shared 4x Catmull-Rom inter-sample true peak interpolator (Fable F-5)."""
    peak = float(initial_peak)
    n = len(samples)
    if n < 4:
        for v in samples:
            av = abs(float(v))
            if av > peak:
                peak = av
        return peak
    for v in samples:
        av = abs(float(v))
        if av > peak:
            peak = av
    for i in range(1, n - 2):
        y0 = float(samples[i - 1])
        y1 = float(samples[i])
        y2 = float(samples[i + 1])
        y3 = float(samples[i + 2])
        for t in (0.25, 0.5, 0.75):
            t2 = t * t
            t3 = t2 * t
            val = 0.5 * (
                (2.0 * y1)
                + (-y0 + y2) * t
                + (2.0 * y0 - 5.0 * y1 + 4.0 * y2 - y3) * t2
                + (-y0 + 3.0 * y1 - 3.0 * y2 + y3) * t3
            )
            av = abs(val)
            if av > peak:
                peak = av
    return peak


def detect_clipping(samples: array.array, left: array.array, right: array.array) -> dict[str, Any]:
    """Detect s16le sample clipping (>=32766 or <=-32767) and reconstructed peak > -1.0 dBFS (Fable L-5, O-4, F-5)."""
    if not samples or not left or not right:
        return {
            "passed": False,
            "clipped_sample_count": 0,
            "max_sample": 0,
            "min_sample": 0,
            "sample_peak_dbfs": -120.0,
            "reconstructed_peak_dbfs": -120.0,
            "headroom_margin_db": 0.0,
            "headroom_margin_ok": False,
            "min_required_headroom_margin_db": 1.0,
            "reconstructed_clip_detected": False,
            "peak_neighborhood_l": [],
            "peak_neighborhood_r": [],
            "true_peak_neighborhood": [],
            "reason": "empty PCM capture (fail-closed)",
        }

    max_s = max(samples)
    min_s = min(samples)
    peak_abs = max(abs(max_s), abs(min_s))
    sample_peak_db = amp_to_dbfs(float(peak_abs))

    def extract_peak_neighborhood(ch: array.array) -> list[int]:
        if not ch:
            return []
        cmax = max(ch)
        cmin = min(ch)
        target = cmax if abs(cmax) >= abs(cmin) else cmin
        try:
            idx = ch.index(target)
        except ValueError:
            idx = 0
        lo = max(0, idx - 8)
        hi = min(len(ch), idx + 9)
        return [int(v) for v in ch[lo:hi]]

    peak_nb_l = extract_peak_neighborhood(left)
    peak_nb_r = extract_peak_neighborhood(right)

    clipped_count = 0
    if max_s >= 32766 or min_s <= -32767:
        # Fast block scan in 4096-sample chunks so we only iterate hot blocks
        n = len(samples)
        step = 4096
        for i in range(0, n, step):
            blk = samples[i : i + step]
            if max(blk) >= 32766 or min(blk) <= -32767:
                for v in blk:
                    if v >= 32766 or v <= -32767:
                        clipped_count += 1

    # Always run the exact shared 4x Catmull-Rom interpolator on both peak neighborhoods so live
    # analyzer and replay verifier agree to 0.001 dB, plus exact branch-and-bound scan of ALL blocks
    # that could mathematically beat `reconstructed_peak` (`SOL-R1-13`, `SOL-R6-03`, `Fable F-5`).
    # Mathematical bound: max L1 norm of 4-point Catmull-Rom weights at t in {0.25, 0.5, 0.75} is
    # |-1/16| + |9/16| + |9/16| + |-1/16| = 1.25. Thus no 4-sample stencil whose max |sample| is
    # < reconstructed_peak / 1.25 (0.80 * reconstructed_peak) can exceed reconstructed_peak.
    peak_l_isp = _catmull_rom_4x_peak(peak_nb_l, float(peak_abs))
    peak_r_isp = _catmull_rom_4x_peak(peak_nb_r, float(peak_abs))
    if peak_r_isp > peak_l_isp:
        reconstructed_peak = peak_r_isp
        true_peak_nb = list(peak_nb_r)
    else:
        reconstructed_peak = peak_l_isp
        true_peak_nb = list(peak_nb_l)

    best_isp_ch: array.array | None = None
    best_isp_idx = -1
    if peak_abs > 0:
        isp_scan_thresh = max(1, int(reconstructed_peak * 0.79))
        for ch in (left, right):
            n = len(ch)
            step = 4096
            for base in range(0, n, step):
                # SOL-R7-01: include the 1 sample before `base` and 2 samples after `base + step - 1`
                # so no 4-sample Catmull-Rom stencil [idx-1, idx, idx+1, idx+2] owned by [base, base+step)
                # can be pruned across a block boundary.
                blk = ch[max(0, base - 1) : min(n, base + step + 2)]
                if not blk:
                    continue
                if max(blk) < isp_scan_thresh and min(blk) > -isp_scan_thresh:
                    continue
                end = min(n - 2, base + step)
                start = max(1, base)
                for idx in range(start, end):
                    v0 = int(ch[idx - 1])
                    v1 = int(ch[idx])
                    v2 = int(ch[idx + 1])
                    v3 = int(ch[idx + 2])
                    if (
                        abs(v0) < isp_scan_thresh
                        and abs(v1) < isp_scan_thresh
                        and abs(v2) < isp_scan_thresh
                        and abs(v3) < isp_scan_thresh
                    ):
                        continue
                    cand = _catmull_rom_4x_peak([v0, v1, v2, v3], reconstructed_peak)
                    if cand > reconstructed_peak:
                        reconstructed_peak = cand
                        best_isp_ch = ch
                        best_isp_idx = idx
                        isp_scan_thresh = max(1, int(reconstructed_peak * 0.79))
    if best_isp_ch is not None and best_isp_idx >= 0:
        lo = max(0, best_isp_idx - 8)
        hi = min(len(best_isp_ch), best_isp_idx + 9)
        true_peak_nb = [int(v) for v in best_isp_ch[lo:hi]]

    reconstructed_db = amp_to_dbfs(reconstructed_peak)
    reconstructed_clip = reconstructed_peak >= FULL_SCALE
    headroom_margin_db = -reconstructed_db
    headroom_margin_ok = headroom_margin_db >= 1.0

    passed = clipped_count == 0 and (not reconstructed_clip) and headroom_margin_ok
    return {
        "passed": passed,
        "clipped_sample_count": clipped_count,
        "max_sample": max_s,
        "min_sample": min_s,
        "sample_peak_dbfs": round(sample_peak_db, 3),
        "reconstructed_peak_dbfs": round(reconstructed_db, 3),
        "headroom_margin_db": round(headroom_margin_db, 3),
        "headroom_margin_ok": headroom_margin_ok,
        "min_required_headroom_margin_db": 1.0,
        "reconstructed_clip_detected": reconstructed_clip,
        "peak_neighborhood_l": peak_nb_l,
        "peak_neighborhood_r": peak_nb_r,
        "true_peak_neighborhood": true_peak_nb,
        "reason": (
            "zero clipped samples and reconstructed peak <= -1.0 dBFS (>= 1.0 dB headroom)"
            if passed
            else f"clipped_samples={clipped_count}, reconstructed_peak={reconstructed_db:.3f} dBFS (margin={headroom_margin_db:.3f} dB, min 1.0 dB)"
        ),
    }


def _window_rms_series_in_range(
    left: array.array,
    right: array.array,
    fs: int,
    start_ms: float,
    end_ms: float,
    win_ms: float = 20.0,
    hop_ms: float = 5.0,
) -> tuple[float, list[int]]:
    """Return `(peak_dbfs, series_tenth_db)` for 20 ms windows stepping by 5 ms across `[start_ms, end_ms]`."""
    nframes = len(left)
    win_f = max(1, int(round(fs * win_ms / 1000.0)))
    hop_f = max(1, int(round(fs * hop_ms / 1000.0)))
    a = max(0, int(round(start_ms * fs / 1000.0)))
    b = min(nframes, int(round(end_ms * fs / 1000.0)))
    if b - a < win_f:
        if b <= a:
            return (-120.0, [])
        lc = left[a:b]
        rc = right[a:b]
        mul = operator.mul
        pl = sum(map(mul, lc, lc)) / float(b - a)
        pr = sum(map(mul, rc, rc)) / float(b - a)
        db = max(power_to_dbfs(pl), power_to_dbfs(pr))
        return (db, [int(round(db * 10.0))])

    mul = operator.mul
    best_db = -120.0
    series: list[int] = []
    pos = a
    while pos + win_f <= b:
        lc = left[pos : pos + win_f]
        rc = right[pos : pos + win_f]
        pl = sum(map(mul, lc, lc)) / float(win_f)
        pr = sum(map(mul, rc, rc)) / float(win_f)
        db = max(power_to_dbfs(pl), power_to_dbfs(pr))
        series.append(int(round(db * 10.0)))
        if db > best_db:
            best_db = db
        pos += hop_f
    return (best_db, series)


def analyze_isolated_sfx(
    left: array.array,
    right: array.array,
    fs: int,
    iso_cfg: dict[str, Any],
    offset_ms: float,
    already_wav_clock: bool,
) -> dict[str, Any]:
    shift = 0.0 if already_wav_clock else offset_ms
    cues_raw = iso_cfg.get("cues", [])
    cues_wav: list[dict[str, Any]] = []
    for c in cues_raw:
        if not isinstance(c, dict) or "time_ms" not in c:
            continue
        t_wav = float(c["time_ms"]) + shift
        cues_wav.append({**c, "wav_ms": t_wav})

    # Compute baseline RMS (music=0, ambience=0, SFX=100)
    mul = operator.mul
    baseline_windows = resolve_intervals(
        iso_cfg.get("baseline_windows_ms"), offset_ms, already_wav_clock
    )
    baseline_powers: list[float] = []
    nframes = len(left)

    if baseline_windows:
        for b0, b1 in baseline_windows:
            fa = max(0, int(round(b0 * fs / 1000.0)))
            fb = min(nframes, int(round(b1 * fs / 1000.0)))
            if fb > fa:
                lc = left[fa:fb]
                rc = right[fa:fb]
                pl = sum(map(mul, lc, lc)) / float(fb - fa)
                pr = sum(map(mul, rc, rc)) / float(fb - fa)
                baseline_powers.append(max(pl, pr))
    elif isinstance(iso_cfg.get("window_ms"), list) and len(iso_cfg["window_ms"]) == 2:
        w0 = float(iso_cfg["window_ms"][0]) + shift
        w1 = float(iso_cfg["window_ms"][1]) + shift
        t = w0
        while t + 50.0 <= w1:
            if all(abs((t + 25.0) - c["wav_ms"]) > 220.0 for c in cues_wav):
                fa = max(0, int(round(t * fs / 1000.0)))
                fb = min(nframes, int(round((t + 50.0) * fs / 1000.0)))
                if fb > fa:
                    lc = left[fa:fb]
                    rc = right[fa:fb]
                    pl = sum(map(mul, lc, lc)) / float(fb - fa)
                    pr = sum(map(mul, rc, rc)) / float(fb - fa)
                    baseline_powers.append(max(pl, pr))
            t += 50.0

    baseline_db = (
        power_to_dbfs(sum(baseline_powers) / len(baseline_powers))
        if baseline_powers
        else -120.0
    )
    baseline_ok = bool(baseline_powers) and baseline_db < -65.0

    # Measure each cue within <= 150 ms association window: [wav_ms - 10, wav_ms + 140]
    results: list[dict[str, Any]] = []
    counts = {
        "footstep_pass": 0,
        "air_swing_pass": 0,
        "mob_hit_pass": 0,
        "mining_contact_pass": 0,
        "mining_stage_pass": 0,
        "mining_break_pass": 0,
    }
    thresholds_by_cat = {
        "footstep": -32.0,
        "air_swing": -30.0,
        "combat_swing": -30.0,
        "mob_hit": -28.0,
        "mob_impact": -28.0,
        "hurt_impact": -28.0,
        "mining_contact": max(baseline_db + 10.0, -45.0),
        "mining_stage": -30.0,
        "mining_break": -30.0,
    }

    for c in cues_wav:
        cat = str(c.get("category", "")).lower()
        t_wav = c["wav_ms"]
        peak_db, series_tenth_db = _window_rms_series_in_range(
            left, right, fs, t_wav - 10.0, t_wav + 140.0
        )
        thresh = thresholds_by_cat.get(cat, -32.0)
        ok = peak_db > thresh
        results.append(
            {
                "category": cat,
                "cue_id": c.get("cue_id"),
                "wav_ms": round(t_wav, 2),
                "peak_rms_dbfs": round(peak_db, 2),
                "threshold_dbfs": round(thresh, 2),
                "window_rms_tenth_db": series_tenth_db,
                "passed": ok,
            }
        )
        if not ok:
            continue
        if cat == "footstep":
            counts["footstep_pass"] += 1
        elif cat in ("air_swing", "combat_swing"):
            counts["air_swing_pass"] += 1
        elif cat in ("mob_hit", "mob_impact", "hurt_impact"):
            counts["mob_hit_pass"] += 1
        elif cat == "mining_contact":
            counts["mining_contact_pass"] += 1
        elif cat == "mining_stage":
            counts["mining_stage_pass"] += 1
        elif cat == "mining_break":
            counts["mining_break_pass"] += 1

    failures: list[str] = []
    if not baseline_ok:
        failures.append(f"isolated baseline {baseline_db:.2f} dBFS (require < -65.0 dBFS)")
    if counts["footstep_pass"] < 4:
        failures.append(f"footsteps > -32 dBFS: {counts['footstep_pass']}/4")
    if counts["air_swing_pass"] < 1:
        failures.append(f"air swing > -30 dBFS: {counts['air_swing_pass']}/1")
    if counts["mob_hit_pass"] < 1:
        failures.append(f"mob hit > -28 dBFS: {counts['mob_hit_pass']}/1")
    if counts["mining_contact_pass"] < 1:
        failures.append(f"mining contact evidence: {counts['mining_contact_pass']}/1")
    if counts["mining_stage_pass"] < 2:
        failures.append(f"mining stages > -30 dBFS: {counts['mining_stage_pass']}/2")
    if counts["mining_break_pass"] < 1:
        failures.append(f"mining break > -30 dBFS: {counts['mining_break_pass']}/1")

    baseline_windows_rms_tenth_db = [int(round(power_to_dbfs(p) * 10.0)) for p in baseline_powers]
    passed = len(failures) == 0
    return {
        "checked": True,
        "passed": passed,
        "reason": "isolated SFX meets all thresholds" if passed else "; ".join(failures),
        "baseline_rms_dbfs": round(baseline_db, 2),
        "baseline_passed": baseline_ok,
        "baseline_windows_rms_tenth_db": baseline_windows_rms_tenth_db,
        "counts": counts,
        "cues": results,
    }


def analyze_mixed_sfx(
    left: array.array,
    right: array.array,
    fs: int,
    mixed_cfg: dict[str, Any],
    offset_ms: float,
    already_wav_clock: bool,
) -> dict[str, Any]:
    """Evaluate 1.5-8 kHz biquad bandpass transient crest over local 500 ms OST baseline."""
    shift = 0.0 if already_wav_clock else offset_ms
    cues_raw = mixed_cfg.get("cues", [])
    nframes = len(left)
    mul = operator.mul

    results: list[dict[str, Any]] = []
    failures: list[str] = []

    for c in cues_raw:
        if not isinstance(c, dict) or "time_ms" not in c:
            continue
        cat = str(c.get("category", "footstep")).lower()
        t_wav = float(c["time_ms"]) + shift

        # Extract slice [t_wav - 620ms, t_wav + 200ms] (100 ms filter settle + 500 ms baseline + 150 ms cue)
        slice_start_ms = max(0.0, t_wav - 620.0)
        slice_end_ms = min((nframes / float(fs)) * 1000.0, t_wav + 200.0)
        fa = int(round(slice_start_ms * fs / 1000.0))
        fb = int(round(slice_end_ms * fs / 1000.0))
        if fb - fa < int(fs * 0.25):
            failures.append(f"mixed cue {cat}@{t_wav:.1f}ms out of WAV bounds")
            results.append({"category": cat, "wav_ms": round(t_wav, 2), "passed": False, "reason": "out of bounds"})
            continue

        bp_l = bandpass_1500_8000(left[fa:fb], float(fs))
        bp_r = bandpass_1500_8000(right[fa:fb], float(fs))
        # Also measure 60-600 Hz OST low-band level directly from captured PCM (Fable R-5)
        lo_l = bandpass_60_600(left[fa:fb], float(fs))
        lo_r = bandpass_60_600(right[fa:fb], float(fs))

        # Baseline: 500 ms pre-cue window [t_wav - 520, t_wav - 20] + 10 ms sub-window RMS series for replay derivation
        base_a = max(0, int(round((t_wav - 520.0 - slice_start_ms) * fs / 1000.0)))
        base_b = max(base_a + 1, min(len(bp_l), int(round((t_wav - 20.0 - slice_start_ms) * fs / 1000.0))))
        bl = bp_l[base_a:base_b]
        br = bp_r[base_a:base_b]
        base_p = 0.5 * (sum(map(mul, bl, bl)) + sum(map(mul, br, br))) / float(len(bl))
        base_db = power_to_dbfs(base_p)
        sub_10ms_f = max(1, int(round(fs * 0.010)))
        baseline_10ms_bp_tenth_db: list[int] = []
        bpos = base_a
        while bpos + sub_10ms_f <= base_b:
            sbl = bp_l[bpos : bpos + sub_10ms_f]
            sbr = bp_r[bpos : bpos + sub_10ms_f]
            sbp = 0.5 * (sum(map(mul, sbl, sbl)) + sum(map(mul, sbr, sbr))) / float(sub_10ms_f)
            baseline_10ms_bp_tenth_db.append(int(round(power_to_dbfs(sbp) * 10.0)))
            bpos += sub_10ms_f

        lo_bl = lo_l[base_a:base_b]
        lo_br = lo_r[base_a:base_b]
        lo_base_p = 0.5 * (sum(map(mul, lo_bl, lo_bl)) + sum(map(mul, lo_br, lo_br))) / float(len(lo_bl))
        pcm_ost_band_pre_db = power_to_dbfs(lo_base_p)

        # Peak 20 ms window (5 ms hop) inside 150 ms cue window [t_wav - 10, t_wav + 140]
        cue_a = max(0, int(round((t_wav - 10.0 - slice_start_ms) * fs / 1000.0)))
        cue_b = min(len(bp_l), int(round((t_wav + 140.0 - slice_start_ms) * fs / 1000.0)))
        win_f = int(round(fs * 0.020))
        hop_f = int(round(fs * 0.005))
        peak_db = -120.0
        cue_5ms_bp_tenth_db: list[int] = []
        pos = cue_a
        while pos + win_f <= cue_b:
            wl = bp_l[pos : pos + win_f]
            wr = bp_r[pos : pos + win_f]
            wp = 0.5 * (sum(map(mul, wl, wl)) + sum(map(mul, wr, wr))) / float(win_f)
            db = power_to_dbfs(wp)
            cue_5ms_bp_tenth_db.append(int(round(db * 10.0)))
            if db > peak_db:
                peak_db = db
            pos += hop_f

        # Measure 60-600 Hz PCM OST-band RMS during cue duck window [t_wav + 10, t_wav + 160]
        lo_ca = max(0, int(round((t_wav + 10.0 - slice_start_ms) * fs / 1000.0)))
        lo_cb = max(lo_ca + 1, min(len(lo_l), int(round((t_wav + 160.0 - slice_start_ms) * fs / 1000.0))))
        lo_cl = lo_l[lo_ca:lo_cb]
        lo_cr = lo_r[lo_ca:lo_cb]
        lo_cue_p = 0.5 * (sum(map(mul, lo_cl, lo_cl)) + sum(map(mul, lo_cr, lo_cr))) / float(len(lo_cl))
        pcm_ost_band_cue_db = power_to_dbfs(lo_cue_p)
        pcm_ost_band_delta_db = pcm_ost_band_cue_db - pcm_ost_band_pre_db

        crest_db = peak_db - base_db
        is_combat = cat in ("combat", "combat_swing", "combat_glance", "mob_hit", "mob_impact", "hurt_impact")
        thresh_db = 3.5 if is_combat else 3.0
        crest_ok = crest_db >= thresh_db
        if not crest_ok:
            failures.append(
                f"{cat}@{t_wav:.1f}ms crest {crest_db:.2f} dB < +{thresh_db:.1f} dB"
            )

        # Record in-page JS ducking telemetry separately (gated under in_page_audio_meter in verdict.py, NOT host_pipewire_pcm! Fable R-5)
        duck_raw = c.get("duck_db")
        duck_val: float | None = None
        if isinstance(duck_raw, (int, float)) and not isinstance(duck_raw, bool):
            duck_val = float(duck_raw)
        duck_ok = duck_val is not None and (-3.5 <= duck_val <= -2.5)

        results.append(
            {
                "category": cat,
                "cue_id": c.get("cue_id"),
                "engine_event": c.get("engine_event"),
                "in_page_duck_db": duck_val,
                "in_page_duck_passed": duck_ok,
                "wav_ms": round(t_wav, 2),
                "baseline_500ms_bp_dbfs": round(base_db, 2),
                "peak_bp_dbfs": round(peak_db, 2),
                "crest_db": round(crest_db, 2),
                "threshold_db": thresh_db,
                "crest_passed": crest_ok,
                "baseline_10ms_bp_tenth_db": baseline_10ms_bp_tenth_db,
                "cue_5ms_bp_tenth_db": cue_5ms_bp_tenth_db,
                "pcm_ost_band_pre_dbfs": round(pcm_ost_band_pre_db, 2),
                "pcm_ost_band_cue_dbfs": round(pcm_ost_band_cue_db, 2),
                "pcm_ost_band_delta_db": round(pcm_ost_band_delta_db, 2),
                "passed": crest_ok,
            }
        )

    if not results:
        return {
            "checked": True,
            "passed": False,
            "in_page_duck_checked": True,
            "in_page_duck_passed": False,
            "in_page_duck_values_db": [],
            "reason": "mixed_sfx configured with zero cues",
            "cues": [],
        }

    passed = len(failures) == 0
    all_duck_ok = all(bool(r.get("in_page_duck_passed")) for r in results)
    duck_values = [r.get("in_page_duck_db") for r in results]
    return {
        "checked": True,
        "passed": passed,
        "in_page_duck_checked": True,
        "in_page_duck_passed": all_duck_ok,
        "in_page_duck_values_db": duck_values,
        "reason": "all mixed SFX cues meet captured-PCM 1.5-8 kHz bandpass crest thresholds" if passed else "; ".join(failures),
        "cues": results,
    }


def analyze_ost_crossfades(
    windows: list[dict[str, float]],
    xfade_cfg: list[Any],
    offset_ms: float,
    already_wav_clock: bool,
) -> dict[str, Any]:
    """Verify continuous equal-power 4.0 s dual-deck OST crossfade windows in captured PCM."""
    shift = 0.0 if already_wav_clock else offset_ms
    results: list[dict[str, Any]] = []
    failures: list[str] = []

    for entry in xfade_cfg:
        if not isinstance(entry, dict) or "start_ms" not in entry or "end_ms" not in entry:
            continue
        start_wav = float(entry["start_ms"]) + shift
        end_wav = float(entry["end_ms"]) + shift
        dur_ms = end_wav - start_wav
        iv_wins = [w for w in windows if w["start_ms"] >= start_wav - 1e-6 and w["end_ms"] <= end_wav + 1e-6]
        if not iv_wins:
            failures.append(f"crossfade {entry.get('from_track_id')}->{entry.get('to_track_id')} outside WAV bounds")
            results.append({
                "from_track_id": entry.get("from_track_id"),
                "to_track_id": entry.get("to_track_id"),
                "duration_ms": round(dur_ms, 1),
                "window_count": 0,
                "passed": False,
            })
            continue
        mean_p = sum(w["stereo_power"] for w in iv_wins) / float(len(iv_wins))
        mean_db = power_to_dbfs(mean_p)
        min_db = min(w["stereo_max_db"] for w in iv_wins)
        drop_run = 0
        max_drop_ms = 0.0
        for w in iv_wins:
            if w["rms_l_db"] < -55.0 and w["rms_r_db"] < -55.0:
                drop_run += 1
                cur_drop = (drop_run - 1) * 10.0 + 20.0
                if cur_drop > max_drop_ms:
                    max_drop_ms = cur_drop
            else:
                drop_run = 0
        ok = dur_ms >= 3500.0 and max_drop_ms <= 40.0 and mean_db >= -34.0
        if not ok:
            failures.append(
                f"crossfade {entry.get('from_track_id')}->{entry.get('to_track_id')} dur={dur_ms:.0f}ms mean={mean_db:.2f}dBFS maxDrop={max_drop_ms:.0f}ms"
            )
        results.append({
            "from_track_id": entry.get("from_track_id"),
            "to_track_id": entry.get("to_track_id"),
            "start_wav_ms": round(start_wav, 1),
            "end_wav_ms": round(end_wav, 1),
            "duration_ms": round(dur_ms, 1),
            "window_count": len(iv_wins),
            "mean_rms_dbfs": round(mean_db, 2),
            "min_stereo_max_dbfs": round(min_db, 2),
            "max_dropout_ms": round(max_drop_ms, 1),
            "passed": ok,
        })

    if not results:
        return {"checked": False, "passed": True, "reason": "no valid crossfade windows", "crossfades": []}
    passed = len(failures) == 0
    return {
        "checked": True,
        "passed": passed,
        "reason": "all OST crossfade windows continuous" if passed else "; ".join(failures),
        "crossfades": results,
    }


def parse_pw_top_log(
    log_path: str | Path,
    sink_name: str | None,
    audio_mode: str,
    expected_quantum: int = 0,
    bound_chromium_node_ids: set[int] | None = None,
    bound_sink_node_id: int | None = None,
    require_bound_ids: bool = False,
) -> dict[str, Any]:
    """Parse 1 Hz pw-top -b snapshot log and verify zero xrun deltas + exact selected sink & launched-tree Chromium join (SOL-R1-11)."""
    text = Path(log_path).read_text(encoding="utf-8", errors="replace")
    fmt_re = re.compile(
        r"^(F32LE|F32P|F32BE|S16LE|S16BE|S24LE|S32LE|S24_32LE|U8|S8|IEC958)\s+\d+\s+\d+\s+(.*)$"
    )

    snapshots = 0
    nodes: dict[str, dict[str, Any]] = {}
    quanta_seen: set[int] = set()
    rates_seen: set[int] = set()

    for raw_line in text.splitlines():
        s = raw_line.strip()
        if not s:
            continue
        if s.startswith("### SNAPSHOT"):
            snapshots += 1
            continue
        if s.startswith("S ") and "QUANT" in s and "NAME" in s:
            snapshots += 1
            continue
        parts = s.split(None, 9)
        if len(parts) < 9:
            continue
        state, id_s, quant_s, rate_s, _wait, _busy, _wq, _bq, err_s = parts[:9]
        if not id_s.isdigit():
            continue
        tail = parts[9].strip() if len(parts) > 9 else ""
        name = tail
        m_fmt = fmt_re.match(tail)
        if m_fmt:
            name = m_fmt.group(2).strip()
        try:
            err_val = int(err_s)
        except ValueError:
            err_val = 0
        quant_val = int(quant_s) if quant_s.isdigit() else 0
        rate_val = int(rate_s) if rate_s.isdigit() else 0

        key = f"{id_s}:{name}"
        if key not in nodes:
            nodes[key] = {
                "id": int(id_s),
                "name": name,
                "first_err": err_val,
                "last_err": err_val,
                "max_err": err_val,
                "min_err": err_val,
                "err_delta": 0,
                "quanta": set(),
                "rates": set(),
                "states": set(),
            }
        rec = nodes[key]
        rec["last_err"] = err_val
        if err_val > rec["max_err"]:
            rec["max_err"] = err_val
        if err_val < rec["min_err"]:
            rec["min_err"] = err_val
        rec["err_delta"] = rec["max_err"] - rec["first_err"]
        rec["states"].add(state)
        if quant_val > 0:
            rec["quanta"].add(quant_val)
        if rate_val > 0:
            rec["rates"].add(rate_val)

    bound_chrom_nonempty = bool(bound_chromium_node_ids)
    bound_sink_present = bound_sink_node_id is not None

    def matches_chromium(rec: dict[str, Any]) -> bool:
        # When require_bound_ids is enabled (all production host captures with capture_meta),
        # NEVER fall back to name matching on empty/missing bound Chromium node IDs (`SOL-R1-11`).
        if require_bound_ids:
            if not bound_chrom_nonempty or bound_chromium_node_ids is None:
                return False
            return rec["id"] in bound_chromium_node_ids
        if bound_chromium_node_ids is not None:
            return rec["id"] in bound_chromium_node_ids
        low = str(rec["name"]).lower()
        return "chromium" in low or "chrome" in low

    def matches_sink(rec: dict[str, Any]) -> bool:
        n = str(rec["name"])
        # Strict exact sink join: NEVER fall through from a mismatched explicit sink node ID
        # to a name match, and fail closed when bound sink ID is required but absent (`SOL-R1-11`).
        if require_bound_ids and not bound_sink_present:
            return False
        if bound_sink_node_id is not None:
            if rec["id"] != bound_sink_node_id:
                return False
            if sink_name:
                return n == sink_name
            return True
        if sink_name:
            return n == sink_name
        return "selune_live_sink" in n

    def matches_speaker_graph(n: str) -> bool:
        low = n.lower()
        return (
            "omarchy_speaker_tuning" in low
            or "p14_xover" in low
            or "p14_all_speakers" in low
            or ("mtk_sdw" in low and "speaker" in low)
        )

    tracked_chromium: list[dict[str, Any]] = []
    tracked_sink: list[dict[str, Any]] = []
    tracked_speaker: list[dict[str, Any]] = []

    for rec in nodes.values():
        summary = {
            "id": rec["id"],
            "name": rec["name"],
            "first_err": rec["first_err"],
            "last_err": rec["last_err"],
            "err_delta": rec["err_delta"],
            "quanta": sorted(rec["quanta"]),
            "rates": sorted(rec["rates"]),
        }
        is_c = matches_chromium(rec)
        is_s = matches_sink(rec)
        is_sp = matches_speaker_graph(rec["name"])
        if is_c:
            tracked_chromium.append(summary)
            quanta_seen.update(rec["quanta"])
            rates_seen.update(rec["rates"])
        if is_s:
            tracked_sink.append(summary)
            quanta_seen.update(rec["quanta"])
            rates_seen.update(rec["rates"])
        if is_sp:
            tracked_speaker.append(summary)
            if audio_mode == "live-speaker-monitor":
                quanta_seen.update(rec["quanta"])
                rates_seen.update(rec["rates"])

    chromium_err_delta = sum(x["err_delta"] for x in tracked_chromium)
    sink_err_delta = sum(x["err_delta"] for x in tracked_sink)
    speaker_err_delta = sum(x["err_delta"] for x in tracked_speaker)

    sink_rates_seen: set[int] = set()
    sink_quanta_seen: set[int] = set()
    for x in tracked_sink:
        sink_rates_seen.update(x["rates"])
        sink_quanta_seen.update(x["quanta"])

    selected_sink_rate_ok = (48000 in sink_rates_seen) and all(r == 48000 for r in sink_rates_seen)
    selected_sink_quantum_ok = (
        (expected_quantum in sink_quanta_seen)
        if expected_quantum > 0
        else (len(sink_quanta_seen) > 0)
    )

    observed_chrom_ids = {int(x["id"]) for x in tracked_chromium}
    missing_bound_chrom_ids = (
        sorted(bound_chromium_node_ids - observed_chrom_ids)
        if bound_chromium_node_ids
        else []
    )

    failures: list[str] = []
    if require_bound_ids and not bound_chrom_nonempty:
        failures.append("missing bound launched-tree Chromium PipeWire node IDs (fail-closed)")
    if require_bound_ids and not bound_sink_present:
        failures.append("missing bound sink PipeWire node ID (fail-closed)")
    if missing_bound_chrom_ids:
        failures.append(
            f"missing pw-top counter rows for bound Chromium node IDs {missing_bound_chrom_ids} (fail-closed)"
        )
    if len(tracked_chromium) == 0:
        failures.append("no bound Chromium node observed in pw-top log (fail-closed)")
    if len(tracked_sink) == 0:
        failures.append(
            f"selected sink '{sink_name or 'selune_live_sink'}' (bound_id={bound_sink_node_id}) not observed in pw-top log (fail-closed)"
        )
    else:
        if not selected_sink_rate_ok:
            failures.append(f"selected sink rates={sorted(sink_rates_seen)} (require 48000 Hz)")
        if expected_quantum > 0 and not selected_sink_quantum_ok:
            failures.append(
                f"selected sink quanta={sorted(sink_quanta_seen)} missing expected quantum {expected_quantum}"
            )
    if audio_mode == "live-speaker-monitor" and len(tracked_speaker) == 0:
        failures.append("speaker graph nodes not observed in pw-top log (fail-closed)")
    if chromium_err_delta > 0:
        failures.append(f"Chromium pw-top err delta={chromium_err_delta} (require 0)")
    if sink_err_delta > 0:
        failures.append(f"selected sink pw-top err delta={sink_err_delta} (require 0)")
    if audio_mode == "live-speaker-monitor" and speaker_err_delta > 0:
        failures.append(f"speaker graph pw-top err delta={speaker_err_delta} (require 0)")

    passed = len(failures) == 0
    return {
        "checked": True,
        "passed": passed,
        "reason": "monitored Chromium and sink nodes observed at 48 kHz with zero pw-top error deltas" if passed else "; ".join(failures),
        "snapshots_parsed": snapshots,
        "expected_quantum": expected_quantum if expected_quantum > 0 else None,
        "bound_node_id_join_enforced": bool(require_bound_ids),
        "bound_sink_node_id": bound_sink_node_id,
        "bound_chromium_node_ids": sorted(bound_chromium_node_ids) if bound_chromium_node_ids else [],
        "missing_bound_chromium_node_ids": missing_bound_chrom_ids,
        "bound_chromium_coverage_complete": (len(missing_bound_chrom_ids) == 0 and len(tracked_chromium) > 0),
        "chromium_nodes": tracked_chromium,
        "selected_sink_nodes": tracked_sink,
        "speaker_graph_nodes": tracked_speaker,
        "chromium_err_delta": chromium_err_delta,
        "selected_sink_err_delta": sink_err_delta,
        "speaker_graph_err_delta": speaker_err_delta,
        "selected_sink_rates": sorted(sink_rates_seen),
        "selected_sink_quanta": sorted(sink_quanta_seen),
        "selected_sink_rate_ok": selected_sink_rate_ok,
        "selected_sink_quantum_ok": selected_sink_quantum_ok,
        "observed_quanta": sorted(quanta_seen),
        "observed_rates": sorted(rates_seen),
        "quantum_changed": len(quanta_seen) > 1,
    }


def build_pcm_replay_artifact(
    wav: dict[str, Any],
    windows: list[dict[str, float]],
    report: dict[str, Any],
    expected_quantum: int = 0,
    active_intervals_wav_ms: list[tuple[float, float]] | None = None,
    excluded_intervals_wav_ms: list[tuple[float, float]] | None = None,
    sync_end_ms: float = 0.0,
) -> dict[str, Any]:
    """Build a compact replayable PCM & native-resolution 10 ms timing artifact enabling
    independent recomputation of release thresholds (`SOL-R1-13`)."""
    fs = int(wav["framerate"])
    left = wav["left"]
    right = wav["right"]
    nframes = len(left)
    gates = report["gates"]
    wav_sha256 = hashlib.sha256(Path(wav["path"]).read_bytes()).hexdigest() if Path(wav["path"]).is_file() else None

    # 250 ms binned RMS/peak envelope across full capture
    bin_ms = 250.0
    bin_frames = max(1, int(round(fs * bin_ms / 1000.0)))
    env_250ms: list[list[float]] = []
    win_idx = 0
    n_wins = len(windows)
    n_bins = (nframes + bin_frames - 1) // bin_frames
    for b in range(n_bins):
        fa = b * bin_frames
        fb = min(nframes, fa + bin_frames)
        if fb <= fa:
            break
        t0_ms = (fa / float(fs)) * 1000.0
        t1_ms = (fb / float(fs)) * 1000.0
        lc = left[fa:fb]
        rc = right[fa:fb]
        peak_abs = max(abs(max(lc)), abs(min(lc)), abs(max(rc)), abs(min(rc)))
        peak_db = round(amp_to_dbfs(float(peak_abs)), 2)

        # Aggregate 20 ms windows overlapping [t0_ms, t1_ms)
        while win_idx < n_wins and windows[win_idx]["mid_ms"] < t0_ms:
            win_idx += 1
        j = win_idx
        p_sum = 0.0
        cnt = 0
        min_st_db = 0.0
        while j < n_wins and windows[j]["mid_ms"] < t1_ms:
            p_sum += windows[j]["stereo_power"]
            sdb = windows[j]["stereo_max_db"]
            if cnt == 0 or sdb < min_st_db:
                min_st_db = sdb
            cnt += 1
            j += 1
        mean_db = round(power_to_dbfs(p_sum / cnt), 2) if cnt > 0 else -120.0
        min_st_round = round(min_st_db, 2) if cnt > 0 else -120.0
        env_250ms.append([round(t0_ms, 1), mean_db, min_st_round, peak_db])

    # Native 10 ms hop / 20 ms window quantized (0.1 dB int) arrays for exact 40 ms continuity & crossfade recomputation
    native_stereo_max_tenth_db = [int(round(w["stereo_max_db"] * 10.0)) for w in windows]
    native_stereo_mean_tenth_db = [int(round(power_to_dbfs(w["stereo_power"]) * 10.0)) for w in windows]
    first_mid_ms = round(windows[0]["mid_ms"], 2) if windows else 10.0

    # Detailed 50 ms binned envelopes for each OST crossfade window
    xfade_replays: list[dict[str, Any]] = []
    xf_gate = gates.get("ost_crossfade_continuity", {})
    for xf in xf_gate.get("crossfades", []):
        if not isinstance(xf, dict) or "start_wav_ms" not in xf or "end_wav_ms" not in xf:
            continue
        x0 = float(xf["start_wav_ms"])
        x1 = float(xf["end_wav_ms"])
        bins_50ms: list[list[float]] = []
        t = x0
        while t < x1:
            sub = [w for w in windows if t <= w["mid_ms"] < t + 50.0]
            if sub:
                mp = sum(w["stereo_power"] for w in sub) / float(len(sub))
                ml = min(w["rms_l_db"] for w in sub)
                mr = min(w["rms_r_db"] for w in sub)
                bins_50ms.append([round(t - x0, 1), round(power_to_dbfs(mp), 2), round(ml, 2), round(mr, 2)])
            t += 50.0
        xfade_replays.append({
            "from_track_id": xf.get("from_track_id"),
            "to_track_id": xf.get("to_track_id"),
            "start_wav_ms": xf.get("start_wav_ms"),
            "end_wav_ms": xf.get("end_wav_ms"),
            "duration_ms": xf.get("duration_ms"),
            "passed": xf.get("passed"),
            "bins_50ms_rel_mean_minL_minR_dbfs": bins_50ms,
        })

    return {
        "schema": "selunecraft.live_harness.pcm_replay.v2",
        "audio_mode": report.get("audio_mode"),
        "sink_name": report.get("sink_name"),
        "expected_quantum": expected_quantum if expected_quantum > 0 else None,
        "passed": report.get("passed"),
        "failing_gates": report.get("failing_gates", []),
        "wav_metadata": {
            "sample_rate_hz": wav["framerate"],
            "channels": wav["nchannels"],
            "sample_width_bytes": wav["sampwidth"],
            "frames": wav["nframes"],
            "duration_ms": round(wav["duration_ms"], 2),
            "wav_sha256": wav_sha256,
        },
        "native_10ms_windows": {
            "step_ms": 10.0,
            "window_ms": 20.0,
            "first_mid_ms": first_mid_ms,
            "count": len(windows),
            "sync_end_ms": round(sync_end_ms, 2),
            "active_intervals_wav_ms": [[round(a, 2), round(b, 2)] for a, b in (active_intervals_wav_ms or [])],
            "excluded_intervals_wav_ms": [[round(a, 2), round(b, 2)] for a, b in (excluded_intervals_wav_ms or [])],
            "stereo_max_tenth_db": native_stereo_max_tenth_db,
            "stereo_mean_tenth_db": native_stereo_mean_tenth_db,
        },
        "sync_pulses": gates.get("sync_pulses"),
        "music_continuity": gates.get("music_continuity"),
        "envelope_250ms_t_mean_minStereo_peak_dbfs": env_250ms,
        "ost_crossfade_windows": xfade_replays,
        "isolated_sfx_windows": gates.get("isolated_sfx"),
        "mixed_sfx_windows": gates.get("mixed_sfx"),
        "clipping": gates.get("clipping"),
        "zero_fill_runs": gates.get("zero_fill_runs"),
        "pw_top_summary": {
            "passed": gates.get("pw_top_xruns", {}).get("passed"),
            "expected_quantum": gates.get("pw_top_xruns", {}).get("expected_quantum"),
            "bound_node_id_join_enforced": gates.get("pw_top_xruns", {}).get("bound_node_id_join_enforced"),
            "bound_sink_node_id": gates.get("pw_top_xruns", {}).get("bound_sink_node_id"),
            "bound_chromium_node_ids": gates.get("pw_top_xruns", {}).get("bound_chromium_node_ids", []),
            "selected_sink_nodes": gates.get("pw_top_xruns", {}).get("selected_sink_nodes", []),
            "chromium_nodes": gates.get("pw_top_xruns", {}).get("chromium_nodes", []),
            "selected_sink_rate_ok": gates.get("pw_top_xruns", {}).get("selected_sink_rate_ok"),
            "selected_sink_quantum_ok": gates.get("pw_top_xruns", {}).get("selected_sink_quantum_ok"),
            "chromium_err_delta": gates.get("pw_top_xruns", {}).get("chromium_err_delta"),
            "selected_sink_err_delta": gates.get("pw_top_xruns", {}).get("selected_sink_err_delta"),
        },
        "stream_binding": gates.get("stream_binding"),
        "replay_scope_limits": {
            "raw_wav_archived": False,
            "continuity_and_crossfade_source": "native_10ms_hop_20ms_rms_quantized_0p1_db",
            "true_peak_source": "cropped_17_sample_int16_neighborhoods_around_L_R_extrema_plus_global_true_peak",
            "cue_windows_source": "pre_filtered_10ms_baseline_and_5ms_20ms_rms_series_quantized_0p1_db",
            "wav_provenance": "pinned_by_wav_sha256_in_wav_metadata",
        },
    }


def _is_real_num(v: Any) -> bool:
    return isinstance(v, (int, float)) and not isinstance(v, bool) and math.isfinite(float(v))


def verify_pcm_replay_artifact(
    replay_data: dict[str, Any],
    expected_profile: str = "host_virtual_sink",
    allow_single_pass: bool = False,
) -> dict[str, Any]:
    """Fail-closed independent recomputation of host release thresholds from a tracked PCM replay JSON (`SOL-R1-13`, `SOL-R6-01..03`, `Fable F-4/R5-2/R6-3/R6-5`)."""
    schema_ver = str(replay_data.get("schema_version", ""))
    is_bundle = (
        schema_ver == "selunecraft.live_harness.pcm_replay_bundle.v3"
        and isinstance(replay_data.get("passes"), dict)
    )
    passes: dict[str, Any] = {}
    errors: list[str] = []
    pass_reports: dict[str, Any] = {}

    if is_bundle:
        passes = replay_data["passes"]
    elif allow_single_pass and str(replay_data.get("schema", "")).startswith("selunecraft.live_harness.pcm_replay"):
        passes = {"single": replay_data}
    else:
        errors.append(
            f"replay artifact must be a v3 bundle (schema_version='{schema_ver}', passes_dict={isinstance(replay_data.get('passes'), dict)}; single-pass downgrade rejected fail-closed)"
        )

    if not passes:
        errors.append("no passes found in replay artifact (fail-closed)")

    # Enforce mandatory host bundle schema, profile, clean-tree status, dual quanta, and scope limits
    # NEVER trust the artifact's own profile field or single-pass shape to downgrade required checks.
    required_scope_str_keys = (
        "continuity_and_crossfade_source",
        "true_peak_source",
        "cue_windows_source",
        "frame_budget_source",
        "wav_provenance",
    )
    scope_limits = replay_data.get("replay_scope_limits")
    required_slot_quanta: dict[str, int] = {"quantum_1024": 1024, "quantum_2048": 2048}
    if is_bundle:
        if replay_data.get("profile") != expected_profile:
            errors.append(
                f"replay bundle profile='{replay_data.get('profile')}' != expected '{expected_profile}' (fail-closed)"
            )
        if replay_data.get("git_dirty") is not False:
            errors.append(f"replay bundle git_dirty={replay_data.get('git_dirty')} (require false)")
        scope_ok = (
            isinstance(scope_limits, dict)
            and scope_limits.get("raw_wav_archived") is False
            and all(
                isinstance(scope_limits.get(k), str) and len(str(scope_limits.get(k)).strip()) > 0
                for k in required_scope_str_keys
            )
        )
        if not scope_ok:
            errors.append("replay bundle missing or invalid replay_scope_limits (require raw_wav_archived=false and non-empty scope strings)")
        for req_pass in required_slot_quanta:
            if req_pass not in passes:
                errors.append(f"host replay bundle missing required pass '{req_pass}' (fail-closed)")

    seen_wav_digests: dict[str, str] = {}
    for pname, pdata in passes.items():
        if not isinstance(pdata, dict):
            errors.append(f"{pname}: non-dict pass entry")
            continue

        # 0. Verify pass stored verdict, required slot quantum, strict hex wav_sha256, and sync_pulses (`SOL-R6-01`, `Fable R5-2`)
        stored_pass_ok = pdata.get("passed") is True
        if not stored_pass_ok:
            errors.append(f"{pname}: pass stored passed={pdata.get('passed')} (require true)")

        req_slot_q = required_slot_quanta.get(pname)
        pass_exp_q = pdata.get("expected_quantum")
        slot_q_ok = True
        if req_slot_q is not None:
            slot_q_ok = (
                isinstance(pass_exp_q, int)
                and not isinstance(pass_exp_q, bool)
                and pass_exp_q == req_slot_q
            )
            if not slot_q_ok:
                errors.append(f"{pname}: expected_quantum={pass_exp_q} != required slot quantum {req_slot_q} (fail-closed)")

        wmeta = pdata.get("wav_metadata")
        wsha_raw = wmeta.get("wav_sha256") if isinstance(wmeta, dict) else None
        wsha_hex_ok = isinstance(wsha_raw, str) and bool(re.fullmatch(r"[0-9a-f]{64}", wsha_raw))
        wmeta_ok = (
            isinstance(wmeta, dict)
            and int(wmeta.get("sample_rate_hz", 0) or 0) == 48000
            and int(wmeta.get("frames", 0) or 0) > 0
            and wsha_hex_ok
        )
        if not wmeta_ok:
            errors.append(f"{pname}: invalid or missing wav_metadata / lowercase 64-hex wav_sha256 (fail-closed)")
        elif isinstance(wsha_raw, str):
            if wsha_raw in seen_wav_digests:
                wmeta_ok = False
                errors.append(
                    f"{pname}: duplicate wav_sha256 matching '{seen_wav_digests[wsha_raw]}' (cannot reuse one capture across multiple quantum slots)"
                )
            else:
                seen_wav_digests[wsha_raw] = pname

        sync = pdata.get("sync_pulses")
        sync_ok = False
        if not isinstance(sync, dict) or sync.get("checked") is not True or sync.get("passed") is not True:
            errors.append(f"{pname}: missing, unchecked, or failed sync_pulses (fail-closed)")
        else:
            det_pulses = sync.get("detected_pulses_wav_ms")
            exp_sp1 = sync.get("expected_spacing_ms")
            exp_sp2 = sync.get("expected_spacing2_ms")
            decl_pulse_cnt = sync.get("pulse_count")
            if (
                isinstance(det_pulses, list)
                and len(det_pulses) == 3
                and isinstance(decl_pulse_cnt, int)
                and not isinstance(decl_pulse_cnt, bool)
                and decl_pulse_cnt == len(det_pulses)
                and all(_is_real_num(x) for x in det_pulses)
                and float(det_pulses[0]) < float(det_pulses[1]) < float(det_pulses[2])
                and _is_real_num(exp_sp1)
                and _is_real_num(exp_sp2)
            ):
                sp1_recomp = float(det_pulses[1]) - float(det_pulses[0])
                sp1_err = abs(sp1_recomp - float(exp_sp1))
                sp2_recomp = float(det_pulses[2]) - float(det_pulses[1])
                sp2_err = abs(sp2_recomp - float(exp_sp2))
                sp2_ok = sp2_err <= 25.0 and abs(sp2_recomp - 750.0) <= 25.0
                align_err = sync.get("alignment_error_ms")
                align_ok = _is_real_num(align_err) and float(align_err) < 10.0
                sync_ok = sp1_err <= 25.0 and abs(sp1_recomp - 500.0) <= 25.0 and sp2_ok and align_ok
                if not sync_ok:
                    errors.append(
                        f"{pname}: recomputed sync_pulses FAIL (sp1_err={sp1_err:.2f}ms, sp2_err={sp2_err:.2f}ms, align_err={align_err})"
                    )
            else:
                errors.append(
                    f"{pname}: sync_pulses requires pulse_count==3 matching 3 strictly increasing detected_pulses_wav_ms and expected spacings (fail-closed)"
                )

        nat = pdata.get("native_10ms_windows")
        if not isinstance(nat, dict):
            errors.append(f"{pname}: missing native_10ms_windows")
            continue
        smax = nat.get("stereo_max_tenth_db")
        smean = nat.get("stereo_mean_tenth_db")
        if not isinstance(smax, list) or not isinstance(smean, list) or len(smax) != len(smean) or not smax:
            errors.append(f"{pname}: invalid native 10 ms arrays")
            continue
        step_ms = float(nat.get("step_ms", 10.0))
        first_mid = float(nat.get("first_mid_ms", 10.0))
        sync_end = float(nat.get("sync_end_ms", 0.0))
        act_ivs = [(float(a), float(b)) for a, b in nat.get("active_intervals_wav_ms", [])]
        exc_ivs = [(float(a), float(b)) for a, b in nat.get("excluded_intervals_wav_ms", [])]

        def in_ivs(t: float, ivs: list[tuple[float, float]]) -> bool:
            return any(a <= t <= b for a, b in ivs)

        # 1. Recompute 40 ms music continuity gate + mean/p05 directly from native 10 ms windows
        active_vals_db: list[float] = []
        active_powers: list[float] = []
        drop_run = 0
        max_drop_ms = 0.0
        dropouts_over_40ms = 0
        for idx in range(len(smax)):
            mid = first_mid + idx * step_ms
            if mid < sync_end or in_ivs(mid, exc_ivs):
                if drop_run * step_ms > 40.0:
                    dropouts_over_40ms += 1
                drop_run = 0
                continue
            if act_ivs and not in_ivs(mid, act_ivs):
                if drop_run * step_ms > 40.0:
                    dropouts_over_40ms += 1
                drop_run = 0
                continue
            st_max_db = float(smax[idx]) / 10.0
            st_mean_db = float(smean[idx]) / 10.0
            active_vals_db.append(st_mean_db)
            active_powers.append(10.0 ** (st_mean_db / 10.0))
            if st_max_db < -55.0:
                drop_run += 1
                if drop_run * step_ms > max_drop_ms:
                    max_drop_ms = drop_run * step_ms
            else:
                if drop_run * step_ms > 40.0:
                    dropouts_over_40ms += 1
                drop_run = 0
        if drop_run * step_ms > 40.0:
            dropouts_over_40ms += 1

        mean_db = (10.0 * math.log10(max(EPS_POWER, sum(active_powers) / len(active_powers)))) if active_powers else -120.0
        sorted_db = sorted(active_vals_db)
        p05_db = sorted_db[int(0.05 * (len(sorted_db) - 1))] if sorted_db else -120.0
        cont_ok = bool(active_vals_db) and dropouts_over_40ms == 0 and mean_db >= -32.0 and p05_db >= -46.0
        if not cont_ok:
            errors.append(
                f"{pname}: recomputed music_continuity FAIL (dropouts={dropouts_over_40ms}, mean={mean_db:.2f}, p05={p05_db:.2f})"
            )

        # 2. Recompute OST crossfade 40 ms continuity from native 10 ms windows (FAIL CLOSED if absent/empty!)
        xf_list = pdata.get("ost_crossfade_windows")
        if not isinstance(xf_list, list) or len(xf_list) == 0:
            xf_ok = False
            errors.append(f"{pname}: missing or empty ost_crossfade_windows (fail-closed)")
        else:
            xf_ok = True
            for xf in xf_list:
                if not isinstance(xf, dict) or not _is_real_num(xf.get("start_wav_ms")) or not _is_real_num(xf.get("end_wav_ms")):
                    xf_ok = False
                    errors.append(f"{pname}: malformed ost_crossfade_windows entry")
                    continue
                x0 = float(xf["start_wav_ms"])
                x1 = float(xf["end_wav_ms"])
                dur = x1 - x0
                x_drop = 0
                x_max_drop = 0.0
                x_powers: list[float] = []
                for idx in range(len(smax)):
                    mid = first_mid + idx * step_ms
                    if x0 <= mid <= x1:
                        st_max_db = float(smax[idx]) / 10.0
                        st_mean_db = float(smean[idx]) / 10.0
                        x_powers.append(10.0 ** (st_mean_db / 10.0))
                        if st_max_db < -55.0:
                            x_drop += 1
                            x_max_drop = max(x_max_drop, x_drop * step_ms)
                        else:
                            x_drop = 0
                x_mean = (10.0 * math.log10(max(EPS_POWER, sum(x_powers) / len(x_powers)))) if x_powers else -120.0
                if not x_powers or dur < 3500.0 or x_max_drop > 40.0 or x_mean < -34.0:
                    xf_ok = False
                    errors.append(
                        f"{pname}: recomputed crossfade FAIL ({xf.get('from_track_id')}->{xf.get('to_track_id')}: dur={dur:.0f}ms, maxDrop={x_max_drop:.1f}ms, mean={x_mean:.2f}dBFS)"
                    )

        # 3. Recompute Catmull-Rom 4x true peak + headroom >= 1.0 dB from L/R extrema + global true-peak crop & reconcile with live claim!
        clip = pdata.get("clipping")
        if not isinstance(clip, dict):
            clip_ok = False
            recomp_margin_db = 0.0
            errors.append(f"{pname}: missing clipping section (fail-closed)")
        else:
            nb_l = clip.get("peak_neighborhood_l")
            nb_r = clip.get("peak_neighborhood_r")
            nb_tp = clip.get("true_peak_neighborhood")
            nb_valid = (
                isinstance(nb_l, list)
                and len(nb_l) >= 9
                and all(isinstance(v, int) and not isinstance(v, bool) for v in nb_l)
                and isinstance(nb_r, list)
                and len(nb_r) >= 9
                and all(isinstance(v, int) and not isinstance(v, bool) for v in nb_r)
                and isinstance(nb_tp, list)
                and len(nb_tp) >= 9
                and all(isinstance(v, int) and not isinstance(v, bool) for v in nb_tp)
            )
            if not nb_valid or nb_l is None or nb_r is None or nb_tp is None:
                clip_ok = False
                recomp_margin_db = 0.0
                errors.append(f"{pname}: missing or truncated peak_neighborhood_l/r or true_peak_neighborhood (fail-closed)")
            else:
                reported_peak_abs = max(abs(int(clip.get("max_sample", 0))), abs(int(clip.get("min_sample", 0))))
                nb_peak_abs = max(max(abs(int(v)) for v in nb_l), max(abs(int(v)) for v in nb_r))
                recomp_peak = _catmull_rom_4x_peak(nb_l, float(reported_peak_abs))
                recomp_peak = _catmull_rom_4x_peak(nb_r, recomp_peak)
                recomp_peak = _catmull_rom_4x_peak(nb_tp, recomp_peak)
                recomp_peak_db = amp_to_dbfs(recomp_peak)
                recomp_margin_db = -recomp_peak_db
                live_margin_raw = clip.get("headroom_margin_db")
                live_margin_match = (
                    _is_real_num(live_margin_raw)
                    and abs(recomp_margin_db - float(live_margin_raw)) <= 0.02
                )
                clip_ok = (
                    clip.get("passed") is True
                    and clip.get("headroom_margin_ok") is True
                    and int(clip.get("clipped_sample_count", 1)) == 0
                    and reported_peak_abs > 0
                    and nb_peak_abs == reported_peak_abs
                    and recomp_peak > 0.0
                    and recomp_peak < FULL_SCALE
                    and recomp_margin_db >= 1.0
                    and live_margin_match
                )
                if not clip_ok:
                    errors.append(
                        f"{pname}: recomputed clipping/headroom FAIL (recomp_margin={recomp_margin_db:.3f} dB, live_margin={live_margin_raw}, passed={clip.get('passed')})"
                    )

        # 4. Recompute isolated SFX baseline + per-cue peaks + 6 category pass counts from preserved RMS arrays (FAIL CLOSED!)
        iso = pdata.get("isolated_sfx_windows")
        iso_ok = False
        if not isinstance(iso, dict) or iso.get("checked") is not True:
            errors.append(f"{pname}: missing or unchecked isolated_sfx_windows (fail-closed)")
        else:
            base_arr = iso.get("baseline_windows_rms_tenth_db")
            cues_iso = iso.get("cues")
            if (
                not isinstance(base_arr, list)
                or len(base_arr) == 0
                or not all(isinstance(v, int) and not isinstance(v, bool) for v in base_arr)
                or not isinstance(cues_iso, list)
                or len(cues_iso) == 0
            ):
                errors.append(f"{pname}: isolated_sfx_windows missing baseline_windows_rms_tenth_db or cues (fail-closed)")
            else:
                base_powers_iso = [10.0 ** (float(v) / 100.0) for v in base_arr]
                recomp_iso_base_db = 10.0 * math.log10(max(EPS_POWER, sum(base_powers_iso) / len(base_powers_iso)))
                iso_counts = {
                    "footstep_pass": 0,
                    "air_swing_pass": 0,
                    "mob_hit_pass": 0,
                    "mining_contact_pass": 0,
                    "mining_stage_pass": 0,
                    "mining_break_pass": 0,
                }
                iso_thresh = {
                    "footstep": -32.0,
                    "air_swing": -30.0,
                    "combat_swing": -30.0,
                    "mob_hit": -28.0,
                    "mob_impact": -28.0,
                    "hurt_impact": -28.0,
                    "mining_contact": max(recomp_iso_base_db + 10.0, -45.0),
                    "mining_stage": -30.0,
                    "mining_break": -30.0,
                }
                iso_series_valid = True
                for c in cues_iso:
                    if not isinstance(c, dict):
                        iso_series_valid = False
                        continue
                    series = c.get("window_rms_tenth_db")
                    if not isinstance(series, list) or len(series) == 0 or not all(isinstance(v, int) and not isinstance(v, bool) for v in series):
                        iso_series_valid = False
                        errors.append(f"{pname}: isolated cue {c.get('cue_id')} missing window_rms_tenth_db (fail-closed)")
                        continue
                    recomp_cue_peak = max(series) / 10.0
                    cat = str(c.get("category", "")).lower()
                    th = iso_thresh.get(cat, -32.0)
                    if recomp_cue_peak > th:
                        if cat == "footstep":
                            iso_counts["footstep_pass"] += 1
                        elif cat in ("air_swing", "combat_swing"):
                            iso_counts["air_swing_pass"] += 1
                        elif cat in ("mob_hit", "mob_impact", "hurt_impact"):
                            iso_counts["mob_hit_pass"] += 1
                        elif cat == "mining_contact":
                            iso_counts["mining_contact_pass"] += 1
                        elif cat == "mining_stage":
                            iso_counts["mining_stage_pass"] += 1
                        elif cat == "mining_break":
                            iso_counts["mining_break_pass"] += 1
                iso_ok = (
                    iso_series_valid
                    and recomp_iso_base_db < -65.0
                    and iso_counts["footstep_pass"] >= 4
                    and iso_counts["air_swing_pass"] >= 1
                    and iso_counts["mob_hit_pass"] >= 1
                    and iso_counts["mining_contact_pass"] >= 1
                    and iso_counts["mining_stage_pass"] >= 2
                    and iso_counts["mining_break_pass"] >= 1
                )
                if not iso_ok:
                    errors.append(
                        f"{pname}: recomputed isolated_sfx FAIL (base={recomp_iso_base_db:.2f}dBFS, counts={iso_counts})"
                    )

        # 5. Recompute mixed SFX 500 ms bandpass baseline + 150 ms peak + crest + ALL 3 required categories (footstep, combat, mining)!
        mix = pdata.get("mixed_sfx_windows")
        mix_ok = False
        if not isinstance(mix, dict) or mix.get("checked") is not True:
            errors.append(f"{pname}: missing or unchecked mixed_sfx_windows (fail-closed)")
        else:
            cues_mix = mix.get("cues")
            if not isinstance(cues_mix, list) or len(cues_mix) == 0:
                errors.append(f"{pname}: mixed_sfx_windows missing cues (fail-closed)")
            else:
                mix_ok = True
                mix_cats_passed = {"footstep": 0, "combat": 0, "mining": 0}
                for c in cues_mix:
                    if not isinstance(c, dict):
                        mix_ok = False
                        errors.append(f"{pname}: malformed mixed cue")
                        continue
                    b_arr = c.get("baseline_10ms_bp_tenth_db")
                    c_arr = c.get("cue_5ms_bp_tenth_db")
                    if (
                        not isinstance(b_arr, list)
                        or len(b_arr) < 10
                        or not all(isinstance(v, int) and not isinstance(v, bool) for v in b_arr)
                        or not isinstance(c_arr, list)
                        or len(c_arr) == 0
                        or not all(isinstance(v, int) and not isinstance(v, bool) for v in c_arr)
                    ):
                        mix_ok = False
                        errors.append(f"{pname}: mixed cue {c.get('cue_id')} missing bandpass window arrays (fail-closed)")
                        continue
                    bp_base_powers = [10.0 ** (float(v) / 100.0) for v in b_arr]
                    recomp_base = 10.0 * math.log10(max(EPS_POWER, sum(bp_base_powers) / len(bp_base_powers)))
                    recomp_peak_c = max(c_arr) / 10.0
                    recomp_crest = recomp_peak_c - recomp_base
                    cat = str(c.get("category", "footstep")).lower()
                    is_combat = cat in ("combat", "combat_swing", "combat_glance", "mob_hit", "mob_impact", "hurt_impact")
                    is_mining = cat in ("mining", "mining_contact", "mining_stage", "mining_break")
                    req_th = 3.5 if is_combat else 3.0
                    if recomp_crest + 0.08 < req_th:
                        mix_ok = False
                        errors.append(
                            f"{pname}: recomputed mixed cue {c.get('cue_id')} crest={recomp_crest:.2f} dB < +{req_th:.1f} dB"
                        )
                    else:
                        if is_combat:
                            mix_cats_passed["combat"] += 1
                        elif is_mining:
                            mix_cats_passed["mining"] += 1
                        elif cat == "footstep":
                            mix_cats_passed["footstep"] += 1
                if mix_cats_passed["footstep"] < 1 or mix_cats_passed["combat"] < 1 or mix_cats_passed["mining"] < 1:
                    mix_ok = False
                    errors.append(
                        f"{pname}: mixed_sfx missing required cue category coverage (got {mix_cats_passed}, require footstep>=1, combat>=1, mining>=1)"
                    )

        # 6. Verify zero-fill runs AND mandatory strict PipeWire bound node-ID join with FULL Chromium counter coverage (`SOL-R1-11`, `SOL-R1-13`)
        zf = pdata.get("zero_fill_runs")
        zf_ok = isinstance(zf, dict) and zf.get("passed") is True and int(zf.get("bounded_zero_runs_count", 1) or 0) == 0
        if not zf_ok:
            errors.append(f"{pname}: zero_fill_runs missing or failed (fail-closed)")

        pw_s = pdata.get("pw_top_summary")
        sb_s = pdata.get("stream_binding")
        bind_ok = False
        if not isinstance(sb_s, dict) or sb_s.get("checked") is not True:
            errors.append(f"{pname}: missing or unchecked stream_binding (fail-closed)")
        elif not isinstance(pw_s, dict):
            errors.append(f"{pname}: missing pw_top_summary (fail-closed)")
        else:
            sb_sid = sb_s.get("sink_pw_node_id")
            sb_cids = sb_s.get("chromium_pw_node_ids_in_launched_tree")
            pw_exp_q = pw_s.get("expected_quantum")
            req_q_eff = req_slot_q if req_slot_q is not None else (
                pass_exp_q if isinstance(pass_exp_q, int) and not isinstance(pass_exp_q, bool) and pass_exp_q > 0 else None
            )
            pw_ok_flag = (
                pw_s.get("passed") is True
                and pw_s.get("bound_node_id_join_enforced") is True
                and pw_s.get("selected_sink_rate_ok") is True
                and pw_s.get("selected_sink_quantum_ok") is True
                and isinstance(pw_s.get("chromium_err_delta"), int)
                and not isinstance(pw_s.get("chromium_err_delta"), bool)
                and int(pw_s.get("chromium_err_delta")) == 0
                and isinstance(pw_s.get("selected_sink_err_delta"), int)
                and not isinstance(pw_s.get("selected_sink_err_delta"), bool)
                and int(pw_s.get("selected_sink_err_delta")) == 0
                and (
                    req_q_eff is None
                    or (isinstance(pw_exp_q, int) and not isinstance(pw_exp_q, bool) and pw_exp_q == req_q_eff)
                )
            )
            s_nodes = pw_s.get("selected_sink_nodes", [])
            c_nodes = pw_s.get("chromium_nodes", [])
            obs_cids = {r.get("id") for r in c_nodes if isinstance(r, dict)} if isinstance(c_nodes, list) else set()
            pw_bsid = pw_s.get("bound_sink_node_id")
            pw_bcids = pw_s.get("bound_chromium_node_ids")
            pw_bound_ids_ok = (
                isinstance(pw_bsid, int)
                and not isinstance(pw_bsid, bool)
                and pw_bsid == sb_sid
                and isinstance(pw_bcids, list)
                and len(pw_bcids) > 0
                and all(isinstance(x, int) and not isinstance(x, bool) for x in pw_bcids)
                and set(pw_bcids) == set(sb_cids)
            ) if isinstance(sb_cids, list) else False

            def _node_counter_row_ok(row: Any, expected_id: int | None, check_sink_rq: bool) -> bool:
                if not isinstance(row, dict):
                    return False
                rid = row.get("id")
                if not isinstance(rid, int) or isinstance(rid, bool):
                    return False
                if expected_id is not None and rid != expected_id:
                    return False
                fe = row.get("first_err")
                le = row.get("last_err")
                ed = row.get("err_delta")
                if not all(isinstance(v, int) and not isinstance(v, bool) for v in (fe, le, ed)):
                    return False
                if int(le) - int(fe) != int(ed) or int(ed) != 0:
                    return False
                if check_sink_rq:
                    rates = row.get("rates")
                    quanta = row.get("quanta")
                    if not (isinstance(rates, list) and len(rates) > 0 and all(isinstance(x, int) and not isinstance(x, bool) and x == 48000 for x in rates)):
                        return False
                    if not (isinstance(quanta, list) and len(quanta) > 0 and all(isinstance(x, int) and not isinstance(x, bool) and (req_q_eff is None or x == req_q_eff) for x in quanta)):
                        return False
                return True

            s_rows_ok = (
                isinstance(s_nodes, list)
                and len(s_nodes) > 0
                and isinstance(sb_sid, int)
                and not isinstance(sb_sid, bool)
                and all(_node_counter_row_ok(r, sb_sid, check_sink_rq=True) for r in s_nodes)
            )
            c_rows_ok = (
                isinstance(c_nodes, list)
                and len(c_nodes) > 0
                and all(_node_counter_row_ok(r, None, check_sink_rq=False) for r in c_nodes)
            )
            bind_ok = (
                pw_ok_flag
                and pw_bound_ids_ok
                and sb_s.get("passed") is True
                and sb_s.get("pid_in_launched_tree") is True
                and isinstance(sb_sid, int)
                and not isinstance(sb_sid, bool)
                and isinstance(sb_cids, list)
                and len(sb_cids) > 0
                and all(isinstance(x, int) and not isinstance(x, bool) for x in sb_cids)
                and s_rows_ok
                and c_rows_ok
                and obs_cids == set(sb_cids)
            )
            if not bind_ok:
                errors.append(
                    f"{pname}: strict PipeWire bound node-ID join, full counter coverage, or recomputed rate/quantum/xrun rows failed (req_q={req_q_eff}, s_rows_ok={s_rows_ok}, c_rows_ok={c_rows_ok}, obs_cids={sorted(x for x in obs_cids if isinstance(x, int))}, bound_cids={sb_cids})"
                )

        pass_reports[pname] = {
            "passed": stored_pass_ok and slot_q_ok and wmeta_ok and sync_ok and cont_ok and xf_ok and clip_ok and iso_ok and mix_ok and zf_ok and bind_ok,
            "sync_pulses_recomputed_ok": sync_ok,
            "recomputed_dropouts_over_40ms": dropouts_over_40ms,
            "recomputed_mean_active_dbfs": round(mean_db, 2),
            "recomputed_p05_active_dbfs": round(p05_db, 2),
            "recomputed_headroom_margin_db": round(recomp_margin_db, 3),
            "isolated_sfx_recomputed_ok": iso_ok,
            "mixed_sfx_recomputed_ok": mix_ok,
            "bound_node_id_join_ok": bind_ok,
            "native_windows_count": len(smax),
        }

    # 7. Fail-closed derivation of frame pacing + DOM + autosave slice budgets from per-frame/per-slice samples (`SOL-R1-13`, `SOL-R6-02`, `Fable R5-2`)
    fb = replay_data.get("frame_budget_trace")
    fb_ok = False
    derived_fb: dict[str, Any] = {}
    if is_bundle and not isinstance(fb, dict):
        errors.append("frame_budget_trace missing from replay bundle (fail-closed)")
    elif isinstance(fb, dict):
        summary_keys = ("p95Ms", "p99Ms", "maxMs", "maxFrameDomMs", "maxCombinedSaveDomMs", "pacingWindowStartPerfMs")
        nonneg_summaries = all(_is_real_num(fb.get(k)) and float(fb[k]) >= 0.0 for k in summary_keys)
        slice_cnt_raw = fb.get("autosaveSliceCount")
        commit_cnt_raw = fb.get("autosaveCommitCount")
        slice_cnt_valid = isinstance(slice_cnt_raw, int) and not isinstance(slice_cnt_raw, bool) and slice_cnt_raw >= 1
        commit_cnt_valid = isinstance(commit_cnt_raw, int) and not isinstance(commit_cnt_raw, bool) and commit_cnt_raw >= 1
        wall_arr = fb.get("frame_wall_ms_tenths")
        dom_arr = fb.get("frame_dom_ms_hundredths")
        sl_arr = fb.get("autosave_slice_trace")
        wall_ok = (
            isinstance(wall_arr, list)
            and len(wall_arr) > 0
            and all(isinstance(v, int) and not isinstance(v, bool) and v > 0 for v in wall_arr)
        )
        dom_ok = (
            isinstance(dom_arr, list)
            and len(dom_arr) > 0
            and all(isinstance(v, int) and not isinstance(v, bool) and v >= 0 for v in dom_arr)
        )
        sl_ok = (
            isinstance(sl_arr, list)
            and len(sl_arr) > 0
            and slice_cnt_valid
            and commit_cnt_valid
            and len(sl_arr) >= int(slice_cnt_raw)
            and int(slice_cnt_raw) >= int(commit_cnt_raw)
            and all(
                isinstance(r, list)
                and len(r) == 5
                and all(_is_real_num(x) and float(x) >= 0.0 for x in r)
                for r in sl_arr
            )
        )
        if not (nonneg_summaries and wall_ok and dom_ok and sl_ok):
            errors.append(
                f"frame_budget_trace incomplete, truncated, or negative (nonneg={nonneg_summaries}, wall={wall_ok}, dom={dom_ok}, slices={sl_ok}, slice_cnt={slice_cnt_raw}, commit_cnt={commit_cnt_raw}, trace_len={len(sl_arr) if isinstance(sl_arr, list) else None})"
            )
        else:
            pacing_start = float(fb["pacingWindowStartPerfMs"])
            window_dur_ms = sum(int(v) for v in wall_arr) / 10.0
            # Verify EVERY slice row's stored combined field matches dom + save, lies inside the
            # measured pacing window (>= pacingWindowStartPerfMs), and is monotonically ordered!
            row_sum_consistent = True
            row_window_valid = True
            derived_row_combineds: list[float] = []
            prev_fseq = -1.0
            prev_pms = -1.0
            for r in sl_arr:
                r_fseq = float(r[0])
                r_dom = float(r[1])
                r_save = float(r[2])
                r_comb = float(r[3])
                r_pms = float(r[4])
                r_recomp = r_dom + r_save
                derived_row_combineds.append(r_recomp)
                if abs(r_recomp - r_comb) > 0.05:
                    row_sum_consistent = False
                    errors.append(
                        f"frame_budget_trace slice row frame={r[0]} contradictory: dom({r_dom}) + save({r_save}) = {r_recomp:.3f} != combined({r_comb})"
                    )
                    break
                if r_pms < pacing_start - 0.5 or r_pms > pacing_start + window_dur_ms + 15000.0:
                    row_window_valid = False
                    errors.append(
                        f"frame_budget_trace slice row frame={r[0]} perf_ms={r_pms} outside pacing window [{pacing_start}, {pacing_start + window_dur_ms + 15000.0:.1f}]"
                    )
                    break
                if r_fseq < prev_fseq or r_pms < prev_pms - 0.5:
                    row_window_valid = False
                    errors.append(
                        f"frame_budget_trace slice row frame={r[0]} non-monotonic (fseq={r_fseq}<{prev_fseq} or pms={r_pms}<{prev_pms})"
                    )
                    break
                prev_fseq = r_fseq
                prev_pms = r_pms

            # For real >= 30s endurance windows, enforce multi-autosave span + DOM sample coverage
            # so truncating the trace to 1 slice AND forging counts down to 1 still fails closed (`SOL-R6-02`).
            window_completeness_ok = True
            if window_dur_ms >= 30000.0:
                slice_span_ms = float(sl_arr[-1][4]) - float(sl_arr[0][4])
                if (
                    int(slice_cnt_raw) < 2
                    or int(commit_cnt_raw) < 2
                    or len(dom_arr) < int(0.8 * len(wall_arr))
                    or slice_span_ms < 15000.0
                ):
                    window_completeness_ok = False
                    errors.append(
                        f"frame_budget_trace endurance window completeness FAIL (dur={window_dur_ms:.1f}ms, slices={slice_cnt_raw}, commits={commit_cnt_raw}, dom_n={len(dom_arr)}/{len(wall_arr)}, slice_span={slice_span_ms:.1f}ms)"
                    )

            sorted_wall = sorted(int(v) for v in wall_arr)
            nw = len(sorted_wall)
            d_p95 = sorted_wall[min(nw - 1, int(0.95 * (nw - 1)))] / 10.0
            d_p99 = sorted_wall[min(nw - 1, int(0.99 * (nw - 1)))] / 10.0
            d_max = sorted_wall[-1] / 10.0
            d_over33_pct = (sum(1 for v in sorted_wall if v > 333) / float(nw)) * 100.0
            d_max_dom = max(int(v) for v in dom_arr) / 100.0
            d_max_slice = max(float(r[2]) for r in sl_arr)
            d_max_comb = max([d_max_dom] + derived_row_combineds)
            derived_fb = {
                "frame_count": nw,
                "dom_sample_count": len(dom_arr),
                "slice_trace_count": len(sl_arr),
                "reported_autosave_slice_count": int(slice_cnt_raw),
                "reported_autosave_commit_count": int(commit_cnt_raw),
                "derived_p95_ms": round(d_p95, 3),
                "derived_p99_ms": round(d_p99, 3),
                "derived_max_ms": round(d_max, 3),
                "derived_over33_3_pct": round(d_over33_pct, 3),
                "derived_max_dom_ms": round(d_max_dom, 3),
                "derived_max_slice_ms": round(d_max_slice, 3),
                "derived_max_combined_ms": round(d_max_comb, 3),
            }
            rep_dom = float(fb["maxFrameDomMs"])
            rep_comb = float(fb["maxCombinedSaveDomMs"])
            rep_p95 = float(fb["p95Ms"])
            rep_p99 = float(fb["p99Ms"])
            rep_max = float(fb["maxMs"])
            thresholds_ok = (
                row_sum_consistent
                and row_window_valid
                and window_completeness_ok
                and 0.0 < d_max_dom <= 8.0
                and 0.0 <= d_max_slice <= 8.0
                and 0.0 < d_max_comb <= 8.0
                and d_p95 <= 20.0
                and d_p99 <= 33.3
                and d_max <= 80.0
                and d_over33_pct < 1.0
                and 0.0 < rep_dom <= 8.0
                and 0.0 < rep_comb <= 8.0
            )
            agreement_ok = (
                abs(d_p95 - rep_p95) <= 0.25
                and abs(d_p99 - rep_p99) <= 0.25
                and abs(d_max - rep_max) <= 0.25
                and abs(d_max_dom - rep_dom) <= 0.15
                and abs(d_max_comb - rep_comb) <= 0.15
            )
            fb_ok = thresholds_ok and agreement_ok
            if not fb_ok:
                errors.append(
                    f"frame_budget_trace derived check FAIL (derived={derived_fb}, reported={{p95:{rep_p95},p99:{rep_p99},max:{rep_max},dom:{rep_dom},comb:{rep_comb}}})"
                )
    else:
        fb_ok = True

    return {
        "passed": len(errors) == 0 and fb_ok,
        "errors": errors,
        "passes": pass_reports,
        "frame_budget_ok": fb_ok,
        "derived_frame_budget": derived_fb,
        "replay_scope_limits": scope_limits,
    }


def analyze_all(
    wav_path: str | Path,
    timeline: dict[str, Any] | None = None,
    pw_top_log: str | Path | None = None,
    sink_name: str | None = None,
    audio_mode: str = "virtual-sink",
    require_sync: bool = False,
    capture_meta: dict[str, Any] | None = None,
    expected_quantum: int = 0,
    replay_out: str | Path | None = None,
) -> dict[str, Any]:
    wav = read_wav_s16(wav_path)
    fs = wav["framerate"]
    format_ok = fs == 48000 and wav["sampwidth"] == 2 and wav["nchannels"] in (1, 2)

    # 1. Sync pulse alignment
    should_check_sync = require_sync or bool(timeline and "sync_pulses_ms" in timeline)
    if should_check_sync:
        sync_res = detect_sync_pulses(wav["left"], wav["right"], fs, timeline)
    else:
        sync_res = {
            "checked": False,
            "passed": True,
            "reason": "sync pulses not requested",
            "offset_ms": 0.0,
        }

    offset_ms = float(sync_res.get("offset_ms", 0.0))
    already_wav = bool((timeline or {}).get("timeline_clock") == "wav")

    # 2. Intervals
    active_ivs = resolve_intervals(
        (timeline or {}).get("active_intervals_ms"), offset_ms, already_wav
    )
    excluded_ivs = resolve_intervals(
        (timeline or {}).get("excluded_intervals_ms"), offset_ms, already_wav
    )
    # Exclude isolated SFX quiet phase from music continuity & zero-fill checks
    iso_cfg = (timeline or {}).get("isolated_sfx")
    zero_excluded_ivs = list(excluded_ivs)
    if isinstance(iso_cfg, dict) and isinstance(iso_cfg.get("window_ms"), list) and len(iso_cfg["window_ms"]) == 2:
        shift = 0.0 if already_wav else offset_ms
        zero_excluded_ivs.append(
            (float(iso_cfg["window_ms"][0]) + shift, float(iso_cfg["window_ms"][1]) + shift)
        )

    sync_end_ms = 0.0
    detected_pulses = sync_res.get("detected_pulses_wav_ms")
    if sync_res.get("checked") and isinstance(detected_pulses, list) and detected_pulses:
        sync_end_ms = max(float(p) for p in detected_pulses) + 200.0

    # 3. 20ms / 10ms RMS & music continuity
    windows = compute_rms_windows(wav["left"], wav["right"], fs)
    continuity_res = analyze_music_continuity(windows, active_ivs, excluded_ivs, sync_end_ms)

    # 3b. Adaptive OST dual-deck crossfade continuity (if present in timeline)
    xfade_cfg = (timeline or {}).get("ost_crossfade_windows_ms")
    if isinstance(xfade_cfg, list) and xfade_cfg:
        xfade_res = analyze_ost_crossfades(windows, xfade_cfg, offset_ms, already_wav)
    else:
        xfade_res = {"checked": False, "passed": True, "reason": "not configured in timeline"}

    # 4. Bounded zero-fill runs >= 64 frames
    zero_res = detect_bounded_zero_runs(
        wav["raw_bytes"],
        wav["left"],
        wav["right"],
        wav["nchannels"],
        fs,
        active_ivs,
        zero_excluded_ivs,
        min_run_frames=64,
    )

    # 5. Clipping
    clip_res = detect_clipping(wav["samples"], wav["left"], wav["right"])

    # 6. Isolated SFX (if present)
    if isinstance(iso_cfg, dict):
        iso_res = analyze_isolated_sfx(wav["left"], wav["right"], fs, iso_cfg, offset_ms, already_wav)
    else:
        iso_res = {"checked": False, "passed": True, "reason": "not configured in timeline"}

    # 7. Mixed SFX 1.5-8 kHz bandpass crest + ducking (if present)
    mixed_cfg = (timeline or {}).get("mixed_sfx")
    if isinstance(mixed_cfg, dict):
        mixed_res = analyze_mixed_sfx(wav["left"], wav["right"], fs, mixed_cfg, offset_ms, already_wav)
    else:
        mixed_res = {"checked": False, "passed": True, "reason": "not configured in timeline"}

    # 8. pw-top xrun log joined strictly to exact capture sink & launched-tree Chromium node IDs (SOL-R1-11)
    has_capture_meta = isinstance(capture_meta, dict)
    bound_chrom_ids: set[int] | None = set() if has_capture_meta else None
    bound_sink_id: int | None = None
    if has_capture_meta and isinstance(capture_meta.get("stream_bindings"), dict):
        sb_pre = capture_meta["stream_bindings"]
        raw_cids = sb_pre.get("chromium_pw_node_ids_in_launched_tree")
        if isinstance(raw_cids, list):
            bound_chrom_ids = {int(x) for x in raw_cids if isinstance(x, int) and not isinstance(x, bool)}
        raw_sid = sb_pre.get("sink_pw_node_id")
        if isinstance(raw_sid, int) and not isinstance(raw_sid, bool):
            bound_sink_id = raw_sid

    if pw_top_log and Path(pw_top_log).is_file():
        pw_res = parse_pw_top_log(
            pw_top_log,
            sink_name,
            audio_mode,
            expected_quantum=expected_quantum,
            bound_chromium_node_ids=bound_chrom_ids,
            bound_sink_node_id=bound_sink_id,
            require_bound_ids=has_capture_meta,
        )
    else:
        pw_res = {"checked": False, "passed": True, "reason": "no pw-top log provided"}

    # 8b. PipeWire stream-to-sink binding verification from capture_meta (SOL-R1-11: launched PID tree + exact node IDs required!)
    if has_capture_meta and isinstance(capture_meta.get("stream_bindings"), dict):
        sb = capture_meta["stream_bindings"]
        pid_in_tree = bool(sb.get("pid_in_launched_tree", False))
        bound_ids_present = (bound_sink_id is not None) and bool(bound_chrom_ids)
        linked = bool(sb.get("chromium_linked_to_sink", False)) and pid_in_tree and bound_ids_present
        raw_inputs = sb.get("matched_sink_inputs", [])
        compact_inputs = raw_inputs[:12] if isinstance(raw_inputs, list) else []
        raw_links = sb.get("matched_pw_links", [])
        compact_links = raw_links[:12] if isinstance(raw_links, list) else []
        stream_bind_res = {
            "checked": True,
            "passed": linked,
            "sink_name": sb.get("sink_name"),
            "sink_id": sb.get("sink_id"),
            "sink_pw_node_id": bound_sink_id,
            "root_cmd_pid": sb.get("root_cmd_pid"),
            "pid_in_launched_tree": pid_in_tree,
            "chromium_pids_observed": sb.get("chromium_pids_observed", []),
            "chromium_pids_in_launched_tree": sb.get("chromium_pids_in_launched_tree", []),
            "chromium_pw_node_ids_in_launched_tree": sorted(bound_chrom_ids) if bound_chrom_ids else [],
            "matched_sink_input_count": len(raw_inputs) if isinstance(raw_inputs, list) else 0,
            "matched_pw_link_count": len(raw_links) if isinstance(raw_links, list) else 0,
            "matched_sink_inputs": compact_inputs,
            "matched_pw_links": compact_links,
            "reason": (
                "launched-tree Chromium audio stream observed linked to captured PipeWire sink with exact bound node IDs"
                if linked
                else (
                    "missing bound sink_pw_node_id or chromium_pw_node_ids_in_launched_tree (fail-closed)"
                    if bool(sb.get("chromium_linked_to_sink", False)) and pid_in_tree and not bound_ids_present
                    else (
                        "Chromium stream PID is NOT inside launched harness process tree (stale host Chromium rejected)"
                        if bool(sb.get("chromium_linked_to_sink", False)) and not pid_in_tree
                        else "Chromium audio stream NOT confirmed linked to captured PipeWire sink"
                    )
                )
            ),
        }
    else:
        stream_bind_res = {"checked": False, "passed": True, "reason": "no capture_meta stream_bindings supplied"}

    # 9. Legacy bed leakage (optional telemetry check from timeline)
    legacy_max = (timeline or {}).get("max_legacy_bed_gain_after_ost_commit")
    if legacy_max is not None:
        legacy_ok = float(legacy_max) <= 0.05
        legacy_res = {
            "checked": True,
            "passed": legacy_ok,
            "max_legacy_bed_gain": float(legacy_max),
            "threshold": 0.05,
        }
    else:
        legacy_res = {"checked": False, "passed": True, "reason": "not supplied"}

    zero_fill_and_xruns_passed = zero_res["passed"] and pw_res["passed"]

    gate_map = {
        "wav_format_48k": format_ok,
        "sync_pulses": sync_res["passed"],
        "music_continuity": continuity_res["passed"],
        "ost_crossfade_continuity": xfade_res["passed"],
        "zero_fill_runs": zero_res["passed"],
        "pw_top_xruns": pw_res["passed"],
        "stream_binding": stream_bind_res["passed"],
        "zero_fill_and_xruns": zero_fill_and_xruns_passed,
        "clipping": clip_res["passed"],
        "isolated_sfx": iso_res["passed"],
        "mixed_sfx": mixed_res["passed"],
        "legacy_bed_leakage": legacy_res["passed"],
    }
    failing = [k for k, ok in gate_map.items() if not ok]
    overall_passed = len(failing) == 0

    report = {
        "schema": "selunecraft.live_harness.pcm_analysis.v1",
        "passed": overall_passed,
        "failing_gates": failing,
        "audio_mode": audio_mode,
        "sink_name": sink_name,
        "expected_quantum": expected_quantum if expected_quantum > 0 else None,
        "wav_metadata": {
            "path": wav["path"],
            "sample_rate_hz": fs,
            "channels": wav["nchannels"],
            "sample_width_bytes": wav["sampwidth"],
            "frames": wav["nframes"],
            "duration_ms": round(wav["duration_ms"], 2),
            "format_48k_ok": format_ok,
        },
        "gates": {
            "sync_pulses": sync_res,
            "music_continuity": continuity_res,
            "ost_crossfade_continuity": xfade_res,
            "zero_fill_runs": zero_res,
            "pw_top_xruns": pw_res,
            "stream_binding": stream_bind_res,
            "zero_fill_and_xruns": {
                "passed": zero_fill_and_xruns_passed,
                "zero_fill_passed": zero_res["passed"],
                "pw_top_passed": pw_res["passed"],
            },
            "clipping": clip_res,
            "isolated_sfx": iso_res,
            "mixed_sfx": mixed_res,
            "legacy_bed_leakage": legacy_res,
        },
    }

    if replay_out is not None:
        replay_payload = build_pcm_replay_artifact(
            wav,
            windows,
            report,
            expected_quantum=expected_quantum,
            active_intervals_wav_ms=active_ivs,
            excluded_intervals_wav_ms=excluded_ivs,
            sync_end_ms=sync_end_ms,
        )
        rp = Path(replay_out)
        rp.parent.mkdir(parents=True, exist_ok=True)
        rp.write_text(json.dumps(replay_payload, separators=(",", ":")) + "\n", encoding="utf-8")

    return report


def main(argv: list[str] | None = None) -> int:
    parser = argparse.ArgumentParser(
        description="Pure-stdlib PipeWire PCM & DSP analyzer for SeluneCraft live harness."
    )
    parser.add_argument("--wav", default=None, help="Path to 48 kHz s16le WAV file")
    parser.add_argument("--verify-replay", default=None, help="Independently recompute thresholds from a tracked replay JSON (SOL-R1-13)")
    parser.add_argument("--timeline", default=None, help="Optional game timeline JSON file")
    parser.add_argument("--pw-top-log", default=None, help="Optional 1 Hz pw-top snapshot log")
    parser.add_argument("--capture-meta", default=None, help="Optional capture_meta JSON from pw_sink_capture.sh")
    parser.add_argument("--sink-name", default=None, help="Selected PipeWire sink name")
    parser.add_argument(
        "--expected-quantum",
        type=int,
        default=0,
        help="Optional expected PipeWire quantum on the selected sink (e.g. 1024 or 2048)",
    )
    parser.add_argument(
        "--audio-mode",
        choices=["virtual-sink", "live-speaker-monitor"],
        default="virtual-sink",
        help="Capture mode for pw-top monitored node selection",
    )
    parser.add_argument(
        "--require-sync",
        action="store_true",
        help="Require sync pulse train even if timeline omits sync_pulses_ms",
    )
    parser.add_argument("--replay-out", default=None, help="Optional compact replayable PCM window JSON output path")
    parser.add_argument("--out", default=None, help="Optional JSON output path")
    parser.add_argument("--quiet", action="store_true", help="Do not print JSON to stdout")
    args = parser.parse_args(argv)

    if args.verify_replay:
        rdata = json.loads(Path(args.verify_replay).read_text(encoding="utf-8"))
        vres = verify_pcm_replay_artifact(rdata)
        encoded = json.dumps(vres, indent=2)
        if not args.quiet:
            sys.stdout.write(encoded + "\n")
        return 0 if vres["passed"] else 1

    if not args.wav:
        parser.error("--wav is required unless --verify-replay is supplied")

    timeline_data: dict[str, Any] | None = None
    if args.timeline and Path(args.timeline).is_file():
        timeline_data = json.loads(Path(args.timeline).read_text(encoding="utf-8"))
    capture_meta_data: dict[str, Any] | None = None
    if args.capture_meta and Path(args.capture_meta).is_file():
        capture_meta_data = json.loads(Path(args.capture_meta).read_text(encoding="utf-8"))

    report = analyze_all(
        wav_path=args.wav,
        timeline=timeline_data,
        pw_top_log=args.pw_top_log,
        sink_name=args.sink_name,
        audio_mode=args.audio_mode,
        require_sync=args.require_sync,
        capture_meta=capture_meta_data,
        expected_quantum=args.expected_quantum,
        replay_out=args.replay_out,
    )

    encoded = json.dumps(report, indent=2)
    if args.out:
        out_path = Path(args.out)
        out_path.parent.mkdir(parents=True, exist_ok=True)
        out_path.write_text(encoded + "\n", encoding="utf-8")
    if not args.quiet:
        sys.stdout.write(encoded + "\n")
    return 0 if report["passed"] else 1


if __name__ == "__main__":
    raise SystemExit(main())
