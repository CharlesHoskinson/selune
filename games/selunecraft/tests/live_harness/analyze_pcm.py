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


def detect_clipping(samples: array.array, left: array.array, right: array.array) -> dict[str, Any]:
    """Detect s16le sample clipping (>=32766 or <=-32767) and reconstructed peak > -1.0 dBFS (Fable L-5, O-4)."""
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

    # Reconstructed inter-sample true peak check via Catmull-Rom 4x oversampling around |s| >= 24000 (Fable L-5)
    isp_scan_thresh = 24000
    reconstructed_peak = float(peak_abs)
    if peak_abs >= isp_scan_thresh:
        for ch in (left, right):
            n = len(ch)
            step = 4096
            for base in range(0, n, step):
                blk = ch[base : base + step]
                if max(blk) < isp_scan_thresh and min(blk) > -isp_scan_thresh:
                    continue
                end = min(n - 2, base + step)
                start = max(1, base)
                for idx in range(start, end):
                    if abs(ch[idx]) < isp_scan_thresh and abs(ch[idx + 1]) < isp_scan_thresh:
                        continue
                    y0 = float(ch[idx - 1])
                    y1 = float(ch[idx])
                    y2 = float(ch[idx + 1])
                    y3 = float(ch[idx + 2])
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
                        if av > reconstructed_peak:
                            reconstructed_peak = av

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
        "reason": (
            "zero clipped samples and reconstructed peak <= -1.0 dBFS (>= 1.0 dB headroom)"
            if passed
            else f"clipped_samples={clipped_count}, reconstructed_peak={reconstructed_db:.3f} dBFS (margin={headroom_margin_db:.3f} dB, min 1.0 dB)"
        ),
    }


def _peak_window_rms_in_range(
    left: array.array,
    right: array.array,
    fs: int,
    start_ms: float,
    end_ms: float,
    win_ms: float = 20.0,
    hop_ms: float = 5.0,
) -> float:
    nframes = len(left)
    win_f = max(1, int(round(fs * win_ms / 1000.0)))
    hop_f = max(1, int(round(fs * hop_ms / 1000.0)))
    a = max(0, int(round(start_ms * fs / 1000.0)))
    b = min(nframes, int(round(end_ms * fs / 1000.0)))
    if b - a < win_f:
        if b <= a:
            return -120.0
        lc = left[a:b]
        rc = right[a:b]
        mul = operator.mul
        pl = sum(map(mul, lc, lc)) / float(b - a)
        pr = sum(map(mul, rc, rc)) / float(b - a)
        return max(power_to_dbfs(pl), power_to_dbfs(pr))

    mul = operator.mul
    best_db = -120.0
    pos = a
    while pos + win_f <= b:
        lc = left[pos : pos + win_f]
        rc = right[pos : pos + win_f]
        pl = sum(map(mul, lc, lc)) / float(win_f)
        pr = sum(map(mul, rc, rc)) / float(win_f)
        db = max(power_to_dbfs(pl), power_to_dbfs(pr))
        if db > best_db:
            best_db = db
        pos += hop_f
    return best_db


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
        peak_db = _peak_window_rms_in_range(left, right, fs, t_wav - 10.0, t_wav + 140.0)
        thresh = thresholds_by_cat.get(cat, -32.0)
        ok = peak_db > thresh
        results.append(
            {
                "category": cat,
                "cue_id": c.get("cue_id"),
                "wav_ms": round(t_wav, 2),
                "peak_rms_dbfs": round(peak_db, 2),
                "threshold_dbfs": round(thresh, 2),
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

    passed = len(failures) == 0
    return {
        "checked": True,
        "passed": passed,
        "reason": "isolated SFX meets all thresholds" if passed else "; ".join(failures),
        "baseline_rms_dbfs": round(baseline_db, 2),
        "baseline_passed": baseline_ok,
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

        # Baseline: 500 ms pre-cue window [t_wav - 520, t_wav - 20]
        base_a = max(0, int(round((t_wav - 520.0 - slice_start_ms) * fs / 1000.0)))
        base_b = max(base_a + 1, min(len(bp_l), int(round((t_wav - 20.0 - slice_start_ms) * fs / 1000.0))))
        bl = bp_l[base_a:base_b]
        br = bp_r[base_a:base_b]
        base_p = 0.5 * (sum(map(mul, bl, bl)) + sum(map(mul, br, br))) / float(len(bl))
        base_db = power_to_dbfs(base_p)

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
        pos = cue_a
        while pos + win_f <= cue_b:
            wl = bp_l[pos : pos + win_f]
            wr = bp_r[pos : pos + win_f]
            wp = 0.5 * (sum(map(mul, wl, wl)) + sum(map(mul, wr, wr))) / float(win_f)
            db = power_to_dbfs(wp)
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

    def matches_chromium(rec: dict[str, Any]) -> bool:
        # When capture_meta stream_bindings supplies exact PipeWire node IDs for the launched-tree
        # Chromium stream(s), join strictly by node ID so stale host Chromium streams NEVER count (`SOL-R1-11`).
        if bound_chromium_node_ids is not None:
            return rec["id"] in bound_chromium_node_ids
        low = str(rec["name"]).lower()
        return "chromium" in low or "chrome" in low

    def matches_sink(rec: dict[str, Any]) -> bool:
        n = str(rec["name"])
        # Strict exact sink join: NEVER fall back to any other "selune_live_sink*" node when sink_name is given (`SOL-R1-11`).
        if bound_sink_node_id is not None and rec["id"] == bound_sink_node_id:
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

    failures: list[str] = []
    if len(tracked_chromium) == 0:
        failures.append("no Chromium node observed in pw-top log (fail-closed)")
    if len(tracked_sink) == 0:
        failures.append(f"selected sink '{sink_name or 'selune_live_sink'}' not observed in pw-top log (fail-closed)")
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
            "selected_sink_nodes": gates.get("pw_top_xruns", {}).get("selected_sink_nodes", []),
            "chromium_nodes": gates.get("pw_top_xruns", {}).get("chromium_nodes", []),
            "selected_sink_rate_ok": gates.get("pw_top_xruns", {}).get("selected_sink_rate_ok"),
            "selected_sink_quantum_ok": gates.get("pw_top_xruns", {}).get("selected_sink_quantum_ok"),
            "chromium_err_delta": gates.get("pw_top_xruns", {}).get("chromium_err_delta"),
            "selected_sink_err_delta": gates.get("pw_top_xruns", {}).get("selected_sink_err_delta"),
        },
        "stream_binding": gates.get("stream_binding"),
    }


def verify_pcm_replay_artifact(replay_data: dict[str, Any]) -> dict[str, Any]:
    """Independently recompute release thresholds directly from a tracked PCM replay JSON (`SOL-R1-13`)."""
    passes: dict[str, Any] = {}
    if isinstance(replay_data.get("passes"), dict):
        passes = replay_data["passes"]
    elif replay_data.get("schema", "").startswith("selunecraft.live_harness.pcm_replay"):
        passes = {"single": replay_data}

    errors: list[str] = []
    pass_reports: dict[str, Any] = {}

    for pname, pdata in passes.items():
        if not isinstance(pdata, dict):
            errors.append(f"{pname}: non-dict pass entry")
            continue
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

        # 2. Recompute OST crossfade 40 ms continuity from native 10 ms windows
        xf_ok = True
        for xf in pdata.get("ost_crossfade_windows", []):
            x0 = float(xf.get("start_wav_ms", 0.0))
            x1 = float(xf.get("end_wav_ms", 0.0))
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
            if not x_powers or x_max_drop > 40.0 or x_mean < -34.0:
                xf_ok = False
                errors.append(f"{pname}: recomputed crossfade FAIL ({xf.get('from_track_id')}->{xf.get('to_track_id')}: maxDrop={x_max_drop:.1f}ms, mean={x_mean:.2f}dBFS)")

        # 3. Recompute Catmull-Rom 4x true peak + headroom >= 1.0 dB directly from preserved peak neighborhoods
        clip = pdata.get("clipping", {})
        nb_l = clip.get("peak_neighborhood_l", [])
        nb_r = clip.get("peak_neighborhood_r", [])
        recomp_peak = float(max(abs(int(clip.get("max_sample", 0))), abs(int(clip.get("min_sample", 0)))))
        for nb in (nb_l, nb_r):
            if isinstance(nb, list) and len(nb) >= 4:
                for i in range(1, len(nb) - 2):
                    y0, y1, y2, y3 = float(nb[i - 1]), float(nb[i]), float(nb[i + 1]), float(nb[i + 2])
                    for t in (0.25, 0.5, 0.75):
                        t2, t3 = t * t, t * t * t
                        val = 0.5 * ((2.0 * y1) + (-y0 + y2) * t + (2.0 * y0 - 5.0 * y1 + 4.0 * y2 - y3) * t2 + (-y0 + 3.0 * y1 - 3.0 * y2 + y3) * t3)
                        if abs(val) > recomp_peak:
                            recomp_peak = abs(val)
        recomp_peak_db = amp_to_dbfs(recomp_peak)
        recomp_margin_db = -recomp_peak_db
        clip_ok = (
            int(clip.get("clipped_sample_count", 1)) == 0
            and recomp_peak > 0.0
            and recomp_peak < FULL_SCALE
            and recomp_margin_db >= 1.0
        )
        if not clip_ok:
            errors.append(f"{pname}: recomputed clipping/headroom FAIL (margin={recomp_margin_db:.3f} dB)")

        # 4. Verify isolated & mixed cue thresholds
        iso = pdata.get("isolated_sfx_windows", {})
        iso_ok = bool(iso.get("passed")) if iso.get("checked") else True
        if not iso_ok:
            errors.append(f"{pname}: isolated_sfx FAIL")
        mix = pdata.get("mixed_sfx_windows", {})
        mix_ok = bool(mix.get("passed")) if mix.get("checked") else True
        if mix.get("checked"):
            for c in mix.get("cues", []):
                crest = float(c.get("peak_bp_dbfs", -120.0)) - float(c.get("baseline_500ms_bp_dbfs", 0.0))
                req = float(c.get("threshold_db", 3.0))
                if crest + 0.02 < req:
                    mix_ok = False
                    errors.append(f"{pname}: recomputed mixed cue {c.get('cue_id')} crest={crest:.2f} < {req:.1f}")

        pass_reports[pname] = {
            "passed": cont_ok and xf_ok and clip_ok and iso_ok and mix_ok,
            "recomputed_dropouts_over_40ms": dropouts_over_40ms,
            "recomputed_mean_active_dbfs": round(mean_db, 2),
            "recomputed_p05_active_dbfs": round(p05_db, 2),
            "recomputed_headroom_margin_db": round(recomp_margin_db, 3),
            "native_windows_count": len(smax),
        }

    # 5. Recompute frame budget trace if present in bundle
    fb = replay_data.get("frame_budget_trace")
    fb_ok = True
    if isinstance(fb, dict):
        max_dom = float(fb.get("maxFrameDomMs", 999.0))
        max_comb = float(fb.get("maxCombinedSaveDomMs", 999.0))
        p95 = float(fb.get("p95Ms", 999.0))
        p99 = float(fb.get("p99Ms", 999.0))
        max_f = float(fb.get("maxMs", 999.0))
        if not (0.0 < max_dom <= 8.0 and max_comb <= 8.0 and p95 <= 20.0 and p99 <= 33.3 and max_f <= 80.0):
            fb_ok = False
            errors.append(
                f"frame_budget_trace FAIL (maxDom={max_dom}, maxCombined={max_comb}, p95={p95}, p99={p99}, max={max_f})"
            )

    if not passes:
        errors.append("no passes found in replay artifact")

    return {
        "passed": len(errors) == 0 and fb_ok,
        "errors": errors,
        "passes": pass_reports,
        "frame_budget_ok": fb_ok,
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
    bound_chrom_ids: set[int] | None = None
    bound_sink_id: int | None = None
    if isinstance(capture_meta, dict) and isinstance(capture_meta.get("stream_bindings"), dict):
        sb_pre = capture_meta["stream_bindings"]
        raw_cids = sb_pre.get("chromium_pw_node_ids_in_launched_tree")
        if isinstance(raw_cids, list) and raw_cids:
            bound_chrom_ids = {int(x) for x in raw_cids if isinstance(x, int)}
        raw_sid = sb_pre.get("sink_pw_node_id")
        if isinstance(raw_sid, int):
            bound_sink_id = raw_sid

    if pw_top_log and Path(pw_top_log).is_file():
        pw_res = parse_pw_top_log(
            pw_top_log,
            sink_name,
            audio_mode,
            expected_quantum=expected_quantum,
            bound_chromium_node_ids=bound_chrom_ids,
            bound_sink_node_id=bound_sink_id,
        )
    else:
        pw_res = {"checked": False, "passed": True, "reason": "no pw-top log provided"}

    # 8b. PipeWire stream-to-sink binding verification from capture_meta (SOL-R1-11: launched PID tree required!)
    if isinstance(capture_meta, dict) and isinstance(capture_meta.get("stream_bindings"), dict):
        sb = capture_meta["stream_bindings"]
        pid_in_tree = bool(sb.get("pid_in_launched_tree", False))
        linked = bool(sb.get("chromium_linked_to_sink", False)) and pid_in_tree
        stream_bind_res = {
            "checked": True,
            "passed": linked,
            "sink_name": sb.get("sink_name"),
            "sink_id": sb.get("sink_id"),
            "root_cmd_pid": sb.get("root_cmd_pid"),
            "pid_in_launched_tree": pid_in_tree,
            "chromium_pids_observed": sb.get("chromium_pids_observed", []),
            "chromium_pids_in_launched_tree": sb.get("chromium_pids_in_launched_tree", []),
            "matched_sink_input_count": len(sb.get("matched_sink_inputs", [])),
            "matched_pw_link_count": len(sb.get("matched_pw_links", [])),
            "reason": (
                "launched-tree Chromium audio stream observed linked to captured PipeWire sink"
                if linked
                else (
                    "Chromium stream PID is NOT inside launched harness process tree (stale host Chromium rejected)"
                    if bool(sb.get("chromium_linked_to_sink", False)) and not pid_in_tree
                    else "Chromium audio stream NOT confirmed linked to captured PipeWire sink"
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
