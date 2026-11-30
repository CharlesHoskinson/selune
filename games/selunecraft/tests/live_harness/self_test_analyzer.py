#!/usr/bin/env python3
"""Self-test suite for analyze_pcm.py using synthetic 48 kHz stereo WAVs.

Proves analyze_pcm.py PASSES clean audio (including out-of-phase stereo that
cancels on mono downmix!) and FAILS injected defects:
  (a) 60 ms dropout below -55 dBFS
  (b) 80-sample zero-fill burst bounded by active PCM
  (c) clipping (>= 32766 / <= -32767)
  (d) masked mixed SFX below +3.0 dB / +3.5 dB 1.5-8 kHz bandpass crest
  (e) pw-top xrun delta > 0
  (f) sync pulse spacing error > 25 ms
  (g) isolated SFX missing/below threshold
"""

from __future__ import annotations

import array
import json
import math
import os
import random
import shutil
import sys
import tempfile
import wave
from pathlib import Path
from typing import Any

# Import sibling analyze_pcm directly
SCRIPT_DIR = Path(__file__).resolve().parent
if str(SCRIPT_DIR) not in sys.path:
    sys.path.insert(0, str(SCRIPT_DIR))

import analyze_pcm  # noqa: E402
import verdict  # noqa: E402

FS = 48000
FULL_SCALE = 32768.0


def db_to_amp(db: float) -> float:
    return FULL_SCALE * (10.0 ** (db / 20.0))


def write_stereo_wav(path: Path, left: list[float], right: list[float]) -> None:
    n = min(len(left), len(right))
    interleaved = array.array("h", [0] * (n * 2))
    for i in range(n):
        lv = int(round(max(-32768.0, min(32767.0, left[i]))))
        rv = int(round(max(-32768.0, min(32767.0, right[i]))))
        interleaved[2 * i] = lv
        interleaved[2 * i + 1] = rv
    if sys.byteorder != "little":
        interleaved.byteswap()
    with wave.open(str(path), "wb") as wf:
        wf.setnchannels(2)
        wf.setsampwidth(2)
        wf.setframerate(FS)
        wf.writeframes(interleaved.tobytes())


def add_burst(
    left: list[float],
    right: list[float],
    start_ms: float,
    dur_ms: float,
    freqs_hz: list[float],
    rms_dbfs: float,
    pan: float = 0.0,
    noise_mix: float = 0.0,
    rng: random.Random | None = None,
) -> None:
    """Add a windowed tone/noise burst calibrated approximately to rms_dbfs."""
    a = int(round(start_ms * FS / 1000.0))
    n = int(round(dur_ms * FS / 1000.0))
    b = min(len(left), a + n)
    if b <= a:
        return
    target_rms = db_to_amp(rms_dbfs)
    # Build raw unit-RMS waveform
    raw = [0.0] * (b - a)
    inv_f = 1.0 / max(1, len(freqs_hz))
    for i in range(b - a):
        t = i / float(FS)
        # Fast raised-cosine 3 ms fade-in/out to prevent clicks
        fade = 1.0
        fade_n = min(int(FS * 0.003), (b - a) // 4)
        if fade_n > 0:
            if i < fade_n:
                fade = 0.5 * (1.0 - math.cos(math.pi * i / fade_n))
            elif i >= (b - a) - fade_n:
                fade = 0.5 * (1.0 - math.cos(math.pi * ((b - a) - 1 - i) / fade_n))
        s = 0.0
        for f in freqs_hz:
            s += math.sin(2.0 * math.pi * f * t) * inv_f
        if noise_mix > 0.0 and rng is not None:
            s = s * (1.0 - noise_mix) + (rng.uniform(-1.0, 1.0) * noise_mix)
        raw[i] = s * fade
    rms = math.sqrt(sum(x * x for x in raw) / float(len(raw))) or 1.0
    scale = target_rms / rms
    gl = math.sqrt(0.5 * (1.0 - pan)) * math.sqrt(2.0)
    gr = math.sqrt(0.5 * (1.0 + pan)) * math.sqrt(2.0)
    for i in range(b - a):
        left[a + i] += raw[i] * scale * gl
        right[a + i] += raw[i] * scale * gr


def build_clean_fixture(
    sync_spacing_ms: float = 500.0,
    mask_mixed_sfx: bool = False,
    weak_isolated_sfx: bool = False,
) -> tuple[list[float], list[float], dict[str, Any]]:
    """Build a 12.0 s 48 kHz stereo fixture exercising every analyze_pcm gate."""
    total_ms = 12000.0
    nframes = int(total_ms * FS / 1000.0)
    left = [0.0] * nframes
    right = [0.0] * nframes
    rng = random.Random(42)

    # Game clock offset = +250 ms relative to WAV (game t=250ms -> WAV t=500ms)
    game_to_wav_offset = 250.0
    p0_wav = 500.0
    p1_wav = p0_wav + sync_spacing_ms

    # 1. Two UI sync pulses (30 ms bursts at 2200 Hz, -14 dBFS)
    add_burst(left, right, p0_wav, 30.0, [2200.0], -14.0)
    add_burst(left, right, p1_wav, 30.0, [2200.0], -14.0)

    # 2. Isolated SFX phase: WAV 1500 ms .. 5800 ms (baseline silent < -80 dBFS)
    iso_cues_wav = [
        ("footstep", "step_grass", 2000.0, -24.0, [1800.0, 3200.0]),
        ("footstep", "step_grass", 2350.0, -23.0, [1900.0, 3400.0]),
        ("footstep", "step_stone", 2700.0, -22.0, [2100.0, 3800.0]),
        ("footstep", "step_sand", 3050.0, -24.0, [1700.0, 3000.0]),
        ("air_swing", "combat_swing", 3450.0, -22.0, [2400.0, 4200.0]),
        ("mob_hit", "hurt_impact", 3850.0, -19.0, [1600.0, 3500.0, 5200.0]),
        ("mining_contact", "mine_stone", 4250.0, -25.0, [2000.0, 4100.0]),
        ("mining_stage", "mine_stone", 4600.0, -22.0, [2200.0, 4400.0]),
        ("mining_stage", "mine_stone", 4950.0, -21.0, [2300.0, 4600.0]),
        ("mining_break", "mine_crystal", 5300.0, -19.0, [2600.0, 5100.0]),
    ]
    for cat, _cid, t_wav, level_db, freqs in iso_cues_wav:
        lvl = level_db - 22.0 if (weak_isolated_sfx and cat == "mob_hit") else level_db
        add_burst(left, right, t_wav + 15.0, 65.0, freqs, lvl, noise_mix=0.25, rng=rng)

    # 3. Active OST music bed: WAV 6000 ms .. 11800 ms (~ -18 dBFS stereo)
    ost_start = int(6000.0 * FS / 1000.0)
    ost_end = int(11800.0 * FS / 1000.0)
    ost_amp = db_to_amp(-18.0)
    # Include mild 2-5 kHz harmonic in OST; raise it if testing masked mixed SFX
    hi_bed_gain = 0.45 if mask_mixed_sfx else 0.08
    for i in range(ost_start, ost_end):
        t = i / float(FS)
        # Warm stereo chord (220/277.2/329.6/440 Hz) + mild 3 kHz shimmer
        base_l = (
            0.40 * math.sin(2.0 * math.pi * 220.0 * t)
            + 0.30 * math.sin(2.0 * math.pi * 329.6 * t)
            + 0.22 * math.sin(2.0 * math.pi * 440.0 * t)
            + hi_bed_gain * math.sin(2.0 * math.pi * 3100.0 * t)
        )
        base_r = (
            0.40 * math.sin(2.0 * math.pi * 220.0 * t + 0.4)
            + 0.30 * math.sin(2.0 * math.pi * 277.2 * t)
            + 0.22 * math.sin(2.0 * math.pi * 440.0 * t + 0.7)
            + hi_bed_gain * math.sin(2.0 * math.pi * 3600.0 * t)
        )
        # Out-of-phase stereo test in WAV 6600..6720 ms (120 ms): R = -L so mono cancels to 0,
        # while both L and R remain at full -18 dBFS! Must NOT trigger false dropout.
        ms = (i / float(FS)) * 1000.0
        if 6600.0 <= ms <= 6720.0:
            base_r = -base_l
        left[i] += base_l * ost_amp
        right[i] += base_r * ost_amp

    # 4. Mixed SFX over active OST (WAV 7500 ms, 8800 ms, 10200 ms)
    mixed_cues_wav = [
        ("footstep", "step_stone", 7500.0, [2600.0, 4800.0], -16.0 if not mask_mixed_sfx else -34.0),
        ("mining", "mine_stone", 8800.0, [2900.0, 5400.0], -15.0 if not mask_mixed_sfx else -34.0),
        ("combat", "hurt_impact", 10200.0, [2400.0, 4500.0, 6200.0], -14.0 if not mask_mixed_sfx else -34.0),
    ]
    for _cat, _cid, t_wav, freqs, lvl in mixed_cues_wav:
        add_burst(left, right, t_wav + 15.0, 60.0, freqs, lvl, noise_mix=0.35, rng=rng)

    timeline = {
        "timeline_clock": "game",
        "sync_pulses_ms": [p0_wav - game_to_wav_offset, p0_wav + 500.0 - game_to_wav_offset],
        "active_intervals_ms": [
            {
                "start_ms": 6050.0 - game_to_wav_offset,
                "end_ms": 11750.0 - game_to_wav_offset,
                "label": "ost_and_mixed_sfx",
            }
        ],
        "ost_crossfade_windows_ms": [
            {
                "from_track_id": "ost_01_moonmeadow",
                "to_track_id": "ost_08_astral_midnight",
                "start_ms": 6200.0 - game_to_wav_offset,
                "end_ms": 10300.0 - game_to_wav_offset,
            }
        ],
        "excluded_intervals_ms": [],
        "isolated_sfx": {
            "window_ms": [1500.0 - game_to_wav_offset, 5800.0 - game_to_wav_offset],
            "baseline_windows_ms": [[1550.0 - game_to_wav_offset, 1900.0 - game_to_wav_offset]],
            "cues": [
                {
                    "category": cat,
                    "cue_id": cid,
                    "time_ms": t_wav - game_to_wav_offset,
                }
                for cat, cid, t_wav, _, _ in iso_cues_wav
            ],
        },
        "mixed_sfx": {
            "cues": [
                {
                    "category": cat,
                    "cue_id": cid,
                    "engine_event": f"event_{cat}",
                    "duck_db": -2.5,
                    "time_ms": t_wav - game_to_wav_offset,
                }
                for cat, cid, t_wav, _, _ in mixed_cues_wav
            ]
        },
        "max_legacy_bed_gain_after_ost_commit": 0.0,
    }
    return left, right, timeline


def write_pw_top_log(path: Path, chromium_err_end: int = 0, sink_err_end: int = 0) -> None:
    text = f"""### SNAPSHOT 1700000000000 2026-11-30T00:00:00Z
S   ID  QUANT   RATE    WAIT    BUSY   W/Q   B/Q  ERR FORMAT           NAME
R   91   1024  48000   41.2us  12.1us  0.00  0.00    0    F32LE 2 48000 Chromium
R   92   1024  48000   18.0us   4.3us  0.00  0.00    0    S16LE 2 48000 selune_live_sink_test
### SNAPSHOT 1700000001000 2026-11-30T00:00:01Z
S   ID  QUANT   RATE    WAIT    BUSY   W/Q   B/Q  ERR FORMAT           NAME
R   91   1024  48000   43.0us  14.2us  0.00  0.00    {chromium_err_end}    F32LE 2 48000 Chromium
R   92   1024  48000   19.1us   5.1us  0.00  0.00    {sink_err_end}    S16LE 2 48000 selune_live_sink_test
"""
    path.write_text(text, encoding="utf-8")


def pick_scratch_parent() -> Path:
    ramdisk = Path("/mnt/ai-scratch")
    if ramdisk.is_dir() and os.access(ramdisk, os.W_OK):
        try:
            st = os.statvfs(ramdisk)
            total = st.f_blocks * st.f_frsize
            avail = st.f_bavail * st.f_frsize
            if total > 0 and (avail / total) > 0.25 and avail > 256 * 1024 * 1024:
                return ramdisk
        except OSError:
            pass
    return Path(tempfile.gettempdir())


def run_self_tests() -> int:
    scratch_parent = pick_scratch_parent()
    tmp_dir = Path(tempfile.mkdtemp(prefix="selune-pcm-selftest-", dir=str(scratch_parent)))
    results: list[tuple[str, bool, str]] = []

    try:
        clean_pw = tmp_dir / "pw_clean.log"
        write_pw_top_log(clean_pw, chromium_err_end=0, sink_err_end=0)
        clean_capture_meta = {
            "stream_bindings": {
                "sink_name": "selune_live_sink_test",
                "sink_id": 92,
                "sink_pw_node_id": 92,
                "root_cmd_pid": 50000,
                "pid_in_launched_tree": True,
                "chromium_linked_to_sink": True,
                "chromium_pids_observed": [50042],
                "chromium_pids_in_launched_tree": [50042],
                "chromium_pw_node_ids_in_launched_tree": [91],
                "matched_sink_inputs": [{"sink_input_id": 1, "pw_node_id": 91, "app_pid": 50042, "pid_in_launched_tree": True}],
                "matched_pw_links": ["Chromium -> selune_live_sink_test"],
            }
        }

        # 0. Clean baseline (with out-of-phase stereo downmix-cancellation check + replay artifact!) -> MUST PASS
        l_clean, r_clean, tl_clean = build_clean_fixture()
        wav_clean = tmp_dir / "clean.wav"
        replay_clean = tmp_dir / "clean_replay.json"
        write_stereo_wav(wav_clean, l_clean, r_clean)
        rep_clean = analyze_pcm.analyze_all(
            wav_clean,
            timeline=tl_clean,
            pw_top_log=clean_pw,
            sink_name="selune_live_sink_test",
            require_sync=True,
            capture_meta=clean_capture_meta,
            expected_quantum=1024,
            replay_out=replay_clean,
        )
        ok_clean = (
            rep_clean["passed"]
            and rep_clean["gates"]["music_continuity"]["downmix_cancellation_windows"] > 0
            and rep_clean["gates"]["music_continuity"]["dropout_count_over_40ms"] == 0
            and rep_clean["gates"]["stream_binding"]["pid_in_launched_tree"] is True
            and rep_clean["gates"]["pw_top_xruns"]["selected_sink_rate_ok"] is True
            and rep_clean["gates"]["pw_top_xruns"]["selected_sink_quantum_ok"] is True
            and rep_clean["gates"]["clipping"]["headroom_margin_ok"] is True
            and replay_clean.is_file()
            and replay_clean.stat().st_size > 200
            and verdict._pcm_subgate("clean-1024", rep_clean, expected_quantum=1024)["status"] == "PASS"
        )
        results.append(
            (
                "clean_baseline_plus_stereo_phase_check",
                ok_clean,
                f"passed={rep_clean['passed']}, failing={rep_clean['failing_gates']}, "
                f"downmix_cancel_wins={rep_clean['gates']['music_continuity']['downmix_cancellation_windows']}, "
                f"replay_bytes={replay_clean.stat().st_size if replay_clean.is_file() else 0}",
            )
        )

        # (a) Injected 60 ms dropout below -55 dBFS (use low -75 dBFS dither so it tests RMS dropout!)
        l_drop = list(l_clean)
        r_drop = list(r_clean)
        rng_d = random.Random(7)
        d0 = int(8000.0 * FS / 1000.0)
        d1 = int(8060.0 * FS / 1000.0)
        for i in range(d0, d1):
            l_drop[i] = rng_d.choice([-3.0, 3.0])  # ~ -81 dBFS non-zero floor
            r_drop[i] = rng_d.choice([-3.0, 3.0])
        wav_drop = tmp_dir / "fault_dropout_60ms.wav"
        write_stereo_wav(wav_drop, l_drop, r_drop)
        rep_drop = analyze_pcm.analyze_all(
            wav_drop, timeline=tl_clean, pw_top_log=clean_pw, sink_name="selune_live_sink_test"
        )
        ok_a = (
            not rep_drop["passed"]
            and not rep_drop["gates"]["music_continuity"]["passed"]
            and rep_drop["gates"]["music_continuity"]["dropout_count_over_40ms"] >= 1
        )
        results.append(
            (
                "fault_a_60ms_dropout",
                ok_a,
                f"detected_fail={not rep_drop['passed']}, dropouts={rep_drop['gates']['music_continuity']['dropout_count_over_40ms']}",
            )
        )

        # (b) Injected 80-sample zero-fill burst (1.67 ms -> must trip zero_fill_runs without tripping 40 ms dropout!)
        l_zero = list(l_clean)
        r_zero = list(r_clean)
        z0 = int(9300.0 * FS / 1000.0)
        for i in range(z0, z0 + 80):
            l_zero[i] = 0.0
            r_zero[i] = 0.0
        wav_zero = tmp_dir / "fault_zero_80samples.wav"
        write_stereo_wav(wav_zero, l_zero, r_zero)
        rep_zero = analyze_pcm.analyze_all(
            wav_zero, timeline=tl_clean, pw_top_log=clean_pw, sink_name="selune_live_sink_test"
        )
        ok_b = (
            not rep_zero["passed"]
            and not rep_zero["gates"]["zero_fill_runs"]["passed"]
            and rep_zero["gates"]["zero_fill_runs"]["bounded_zero_runs_count"] >= 1
            and rep_zero["gates"]["music_continuity"]["passed"]
        )
        results.append(
            (
                "fault_b_80sample_zero_fill_burst",
                ok_b,
                f"detected_fail={not rep_zero['passed']}, zero_runs={rep_zero['gates']['zero_fill_runs']['bounded_zero_runs_count']}, continuity_ok={rep_zero['gates']['music_continuity']['passed']}",
            )
        )

        # (c) Injected clipping (>= 32766 / <= -32767)
        l_clip = list(l_clean)
        r_clip = list(r_clean)
        c0 = int(9500.0 * FS / 1000.0)
        for i in range(c0, c0 + 12):
            l_clip[i] = 32767.0 if (i % 2 == 0) else -32768.0
        wav_clip = tmp_dir / "fault_clipping.wav"
        write_stereo_wav(wav_clip, l_clip, r_clip)
        rep_clip = analyze_pcm.analyze_all(
            wav_clip, timeline=tl_clean, pw_top_log=clean_pw, sink_name="selune_live_sink_test"
        )
        ok_c = (
            not rep_clip["passed"]
            and not rep_clip["gates"]["clipping"]["passed"]
            and rep_clip["gates"]["clipping"]["clipped_sample_count"] >= 12
        )
        results.append(
            (
                "fault_c_clipping",
                ok_c,
                f"detected_fail={not rep_clip['passed']}, clipped_samples={rep_clip['gates']['clipping']['clipped_sample_count']}",
            )
        )

        # (d) Injected masked SFX below +3 dB crest
        l_mask, r_mask, tl_mask = build_clean_fixture(mask_mixed_sfx=True)
        wav_mask = tmp_dir / "fault_masked_sfx.wav"
        write_stereo_wav(wav_mask, l_mask, r_mask)
        rep_mask = analyze_pcm.analyze_all(
            wav_mask, timeline=tl_mask, pw_top_log=clean_pw, sink_name="selune_live_sink_test"
        )
        ok_d = (
            not rep_mask["passed"]
            and not rep_mask["gates"]["mixed_sfx"]["passed"]
        )
        crests = [c.get("crest_db") for c in rep_mask["gates"]["mixed_sfx"]["cues"]]
        results.append(
            (
                "fault_d_masked_sfx_below_3db_crest",
                ok_d,
                f"detected_fail={not rep_mask['passed']}, crests_db={crests}",
            )
        )

        # (e) Injected pw-top xrun delta > 0
        bad_pw = tmp_dir / "pw_xrun.log"
        write_pw_top_log(bad_pw, chromium_err_end=2, sink_err_end=1)
        rep_xrun = analyze_pcm.analyze_all(
            wav_clean, timeline=tl_clean, pw_top_log=bad_pw, sink_name="selune_live_sink_test"
        )
        ok_e = (
            not rep_xrun["passed"]
            and not rep_xrun["gates"]["pw_top_xruns"]["passed"]
            and rep_xrun["gates"]["pw_top_xruns"]["chromium_err_delta"] == 2
            and rep_xrun["gates"]["pw_top_xruns"]["selected_sink_err_delta"] == 1
        )
        results.append(
            (
                "fault_e_pw_top_xrun_delta",
                ok_e,
                f"detected_fail={not rep_xrun['passed']}, chrom_delta={rep_xrun['gates']['pw_top_xruns']['chromium_err_delta']}, sink_delta={rep_xrun['gates']['pw_top_xruns']['selected_sink_err_delta']}",
            )
        )

        # (f) Bonus: sync pulse spacing error > 25 ms (545 ms vs 500 ms)
        l_sync, r_sync, tl_sync = build_clean_fixture(sync_spacing_ms=545.0)
        wav_sync = tmp_dir / "fault_sync_spacing.wav"
        write_stereo_wav(wav_sync, l_sync, r_sync)
        rep_sync = analyze_pcm.analyze_all(
            wav_sync, timeline=tl_sync, pw_top_log=clean_pw, sink_name="selune_live_sink_test"
        )
        ok_f = not rep_sync["passed"] and not rep_sync["gates"]["sync_pulses"]["passed"]
        results.append(
            (
                "fault_f_sync_pulse_spacing_error",
                ok_f,
                f"detected_fail={not rep_sync['passed']}, spacing_err={rep_sync['gates']['sync_pulses'].get('spacing_error_ms')}ms",
            )
        )

        # (g) Bonus: isolated SFX mob_hit below -28 dBFS
        l_iso, r_iso, tl_iso = build_clean_fixture(weak_isolated_sfx=True)
        wav_iso = tmp_dir / "fault_weak_isolated_sfx.wav"
        write_stereo_wav(wav_iso, l_iso, r_iso)
        rep_iso = analyze_pcm.analyze_all(
            wav_iso, timeline=tl_iso, pw_top_log=clean_pw, sink_name="selune_live_sink_test"
        )
        ok_g = not rep_iso["passed"] and not rep_iso["gates"]["isolated_sfx"]["passed"]
        results.append(
            (
                "fault_g_isolated_sfx_below_threshold",
                ok_g,
                f"detected_fail={not rep_iso['passed']}, reason={rep_iso['gates']['isolated_sfx'].get('reason')}",
            )
        )

        # (h) 3-pulse asymmetric sync train (500 ms + 750 ms) clean pass + drifted 3rd pulse fail (Fable L-6)
        l_tri, r_tri, tl_tri = build_clean_fixture()
        add_burst(l_tri, r_tri, 500.0 + 500.0 + 750.0, 30.0, [2200.0], -14.0)
        tl_tri["sync_pulses_ms"] = [250.0, 750.0, 1500.0]
        tl_tri["isolated_sfx"]["window_ms"] = [1900.0 - 250.0, 5800.0 - 250.0]
        tl_tri["isolated_sfx"]["baseline_windows_ms"] = [[1820.0 - 250.0, 1950.0 - 250.0]]
        wav_tri = tmp_dir / "clean_3pulse_sync.wav"
        write_stereo_wav(wav_tri, l_tri, r_tri)
        rep_tri = analyze_pcm.analyze_all(
            wav_tri, timeline=tl_tri, pw_top_log=clean_pw, sink_name="selune_live_sink_test", require_sync=True
        )
        l_tri_bad, r_tri_bad, tl_tri_bad = build_clean_fixture()
        add_burst(l_tri_bad, r_tri_bad, 500.0 + 500.0 + 810.0, 30.0, [2200.0], -14.0)
        tl_tri_bad["sync_pulses_ms"] = [250.0, 750.0, 1500.0]
        wav_tri_bad = tmp_dir / "fault_3pulse_sync_drift.wav"
        write_stereo_wav(wav_tri_bad, l_tri_bad, r_tri_bad)
        rep_tri_bad = analyze_pcm.analyze_all(
            wav_tri_bad, timeline=tl_tri_bad, pw_top_log=clean_pw, sink_name="selune_live_sink_test", require_sync=True
        )
        ok_h = (
            rep_tri["passed"]
            and rep_tri["gates"]["sync_pulses"].get("pulse_count") == 3
            and not rep_tri_bad["passed"]
            and not rep_tri_bad["gates"]["sync_pulses"]["passed"]
        )
        results.append(
            (
                "fault_h_3pulse_asymmetric_sync",
                ok_h,
                f"clean3_passed={rep_tri['passed']}, drift3_failed={not rep_tri_bad['passed']}",
            )
        )

        # (i) Fail-closed pw-top when Chromium or sink node is absent (SOL-R1-11)
        empty_pw = tmp_dir / "pw_empty.log"
        empty_pw.write_text("### SNAPSHOT 1700000000000 2026-11-30T00:00:00Z\nS ID QUANT RATE WAIT BUSY W/Q B/Q ERR FORMAT NAME\n", encoding="utf-8")
        rep_empty_pw = analyze_pcm.analyze_all(
            wav_clean, timeline=tl_clean, pw_top_log=empty_pw, sink_name="selune_live_sink_test"
        )
        ok_i = not rep_empty_pw["passed"] and not rep_empty_pw["gates"]["pw_top_xruns"]["passed"]
        results.append(
            (
                "fault_i_pw_top_missing_nodes_fail_closed",
                ok_i,
                f"detected_fail={not rep_empty_pw['passed']}, reason={rep_empty_pw['gates']['pw_top_xruns'].get('reason')}",
            )
        )

        # (j) Fable R-5: JS duck_db is NOT misclassified as a PCM gate; verdict gates it under in_page_audio_meter
        tl_bad_duck = dict(tl_clean)
        tl_bad_duck["mixed_sfx"] = {
            "cues": [
                {**c, "duck_db": 0.0} for c in tl_clean["mixed_sfx"]["cues"]
            ]
        }
        rep_bad_duck = analyze_pcm.analyze_all(
            wav_clean, timeline=tl_bad_duck, pw_top_log=clean_pw, sink_name="selune_live_sink_test",
            capture_meta=clean_capture_meta, expected_quantum=1024,
        )
        fake_faults_ok = {
            "passed": True,
            "scenarios": {f"F{i}": {"passed": True} for i in range(1, 10)},
        }
        fake_endurance_ok = {
            "durationSec": 60,
            "audio": {
                "strictNegativeControlPassed": True,
                "contextState": "running",
                "failedDecodeCount": 0,
                "missingCueCount": 0,
                "ostFullTrackDecodes": 0,
                "ostRoutedNodes": 0,
                "ostSwitchCount": 1,
            },
            "audioSummary": {"ostActiveIdsSeen": ["ost_01", "ost_08"], "ostSwitchCount": 1},
            "phases": {"phase5_toggles_mixed": {"duckGainDbObserved": -3.0}},
        }
        ev_duck_fail = verdict.eval_in_page_audio_meter(
            "host_virtual_sink", False, fake_endurance_ok, fake_faults_ok, rep_bad_duck, rep_clean
        )
        ev_duck_pass = verdict.eval_in_page_audio_meter(
            "host_virtual_sink", False, fake_endurance_ok, fake_faults_ok, rep_clean, rep_clean
        )
        c0_mix = rep_bad_duck["gates"]["mixed_sfx"]["cues"][0]
        ok_j = (
            rep_bad_duck["gates"]["mixed_sfx"]["passed"] is True
            and rep_bad_duck["gates"]["mixed_sfx"]["in_page_duck_passed"] is False
            and "pcm_ost_band_delta_db" in c0_mix
            and ev_duck_fail["status"] == "FAIL"
            and ev_duck_fail["subgates"]["duck_envelope"]["status"] == "FAIL"
            and ev_duck_pass["status"] == "PASS"
            and ev_duck_pass["subgates"]["duck_envelope"]["status"] == "PASS"
        )
        results.append(
            (
                "fault_j_in_page_duck_separated_from_pcm",
                ok_j,
                f"pcm_ok={rep_bad_duck['gates']['mixed_sfx']['passed']}, in_page_duck_ok={rep_bad_duck['gates']['mixed_sfx']['in_page_duck_passed']}, "
                f"verdict_fail={ev_duck_fail['subgates']['duck_envelope']['status']}, verdict_pass={ev_duck_pass['subgates']['duck_envelope']['status']}",
            )
        )

        # (k) verdict.py fail-closed on ALL 10 PCM gates, stale PID tree, wrong quantum, headroom < 1 dB, empty assets, and maxFrameDomMs > 8 ms
        sg_unchecked = verdict._pcm_subgate("unchecked-test", {
            "passed": True,
            "failing_gates": [],
            "gates": {
                "music_continuity": {"passed": True, "active_window_count": 10},
                "sync_pulses": {"checked": False, "passed": True},
                "ost_crossfade_continuity": {"checked": False, "passed": True},
                "zero_fill_runs": {"passed": True},
                "clipping": {"passed": True, "clipped_sample_count": 0, "headroom_margin_ok": True},
                "isolated_sfx": {"checked": False, "passed": True},
                "mixed_sfx": {"checked": False, "passed": True},
                "pw_top_xruns": {"checked": True, "passed": True, "chromium_nodes": [], "selected_sink_nodes": []},
                "stream_binding": {"checked": False, "passed": True},
                "legacy_bed_leakage": {"checked": False, "passed": True},
            },
        }, expected_quantum=1024)
        # Missing stream_binding / ost_crossfade_continuity / wrong quantum / stale PID outside tree
        sg_wrong_quantum = verdict._pcm_subgate("wrong-quantum", rep_clean, expected_quantum=2048)
        stale_meta = {
            "stream_bindings": {
                **clean_capture_meta["stream_bindings"],
                "pid_in_launched_tree": False,
                "chromium_linked_to_sink": True,
            }
        }
        rep_stale_pid = analyze_pcm.analyze_all(
            wav_clean, timeline=tl_clean, pw_top_log=clean_pw, sink_name="selune_live_sink_test",
            capture_meta=stale_meta, expected_quantum=1024,
        )
        # Headroom margin < 1.0 dB (-0.5 dBFS peak -> ~30934 sample, below 32766 sample clip threshold!)
        l_hot = list(l_clean)
        r_hot = list(r_clean)
        h0 = int(9600.0 * FS / 1000.0)
        for i in range(h0, h0 + 24):
            l_hot[i] = 30950.0 * math.sin(2.0 * math.pi * 1000.0 * (i - h0) / FS)
        wav_hot = tmp_dir / "fault_headroom_lt_1db.wav"
        write_stereo_wav(wav_hot, l_hot, r_hot)
        rep_hot = analyze_pcm.analyze_all(
            wav_hot, timeline=tl_clean, pw_top_log=clean_pw, sink_name="selune_live_sink_test",
            capture_meta=clean_capture_meta, expected_quantum=1024,
        )
        # maxFrameDomMs > 8.0 ms fails gpu_60hz_pacing
        bad_dom_end = {
            "durationSec": 60,
            "webglRenderer": "ANGLE (NVIDIA RTX Spark)",
            "frames": {
                "p95Ms": 16.7, "p99Ms": 17.5, "maxMs": 22.0, "over33_3MsPct": 0.0,
                "autosaveSliceCount": 3, "maxAutosaveSliceMs": 2.1,
                "maxFrameDomMs": 9.4, "maxCombinedSaveDomMs": 9.4, "maxSaveDomMs": 9.4,
            },
            "decode": {"fullOstDecodes": 0, "decodeCorrelatedFramesOver50Ms": 0, "maxShortCueDecodeStallMs": 1.0},
            "cameraAndInput": {
                "lockedSweep": {"domLockedSeen": True, "effectiveLockedSeen": True, "yawDeltaRad": 6.4},
                "unlockedDragSweep": {"yawDeltaRad": 6.4},
                "keyboardSweep": {"yawDeltaRad": 6.4},
                "maxYawTargetErrorRad": 0.0, "maxAbsPitchRad": 1.2,
            },
            "phases": {
                "phase3_biomes_seam": {"rawBiomesSeen": ["A", "B", "C"], "seamOscillationSwitches": 0},
                "phase4_cave_water": {"sawActualCave": True, "waterEntered": True, "waterExited": True},
                "phase5_toggles_mixed": {"skyFlippedOnce": True},
            },
        }
        ev_bad_dom = verdict.eval_trusted_chromium_input("host_virtual_sink", False, bad_dom_end, fake_faults_ok)
        ev_empty_assets = verdict.eval_host_pipewire_pcm(
            "host_virtual_sink",
            "virtual-sink",
            False,
            {"pipewire": {"available": True, "clock_rate_48khz_ok": True}, "artifacts": {"asset_digests": {}}},
            rep_clean,
            rep_clean,
            None,
        )
        ok_k = (
            sg_unchecked["status"] == "FAIL"
            and sg_wrong_quantum["status"] == "FAIL"
            and not rep_stale_pid["passed"]
            and not rep_stale_pid["gates"]["stream_binding"]["passed"]
            and not rep_hot["passed"]
            and not rep_hot["gates"]["clipping"]["passed"]
            and rep_hot["gates"]["clipping"]["clipped_sample_count"] == 0
            and rep_hot["gates"]["clipping"]["headroom_margin_ok"] is False
            and ev_bad_dom["subgates"]["gpu_60hz_pacing"]["status"] == "FAIL"
            and ev_empty_assets["status"] == "FAIL"
            and ev_empty_assets["subgates"]["asset_manifest_digests"]["status"] == "FAIL"
        )
        results.append(
            (
                "fault_k_verdict_fail_closed_all_10_gates_pid_tree_quantum_headroom_dom",
                ok_k,
                f"unchecked={sg_unchecked['status']}, wrong_q={sg_wrong_quantum['status']}, "
                f"stale_pid_ok={rep_stale_pid['gates']['stream_binding']['passed']}, "
                f"hot_margin_db={rep_hot['gates']['clipping']['headroom_margin_db']}, "
                f"bad_dom={ev_bad_dom['subgates']['gpu_60hz_pacing']['status']}, "
                f"empty_assets={ev_empty_assets['subgates']['asset_manifest_digests']['status']}",
            )
        )

        # (l) SOL-R1-11 & Fable O-4: strict exact sink join (rejects different selune_live_sink_other),
        #     strict bound Chromium PipeWire node ID join (rejects stale Chromium ID 132), and empty-WAV fail-closed clipping!
        other_sink_pw = tmp_dir / "pw_other_sink.log"
        other_sink_pw.write_text(
            "### SNAPSHOT 1700000000000 2026-11-30T00:00:00Z\n"
            "S ID QUANT RATE WAIT BUSY W/Q B/Q ERR FORMAT NAME\n"
            "R 148 1024 48000 10us 20us 0.00 0.00 0 F32LE 2 48000 selune_live_sink_other\n"
            "R 132 512 48000 10us 20us 0.00 0.00 0 F32LE 2 48000 + Chromium\n",
            encoding="utf-8",
        )
        rep_wrong_sink = analyze_pcm.parse_pw_top_log(
            other_sink_pw, "selune_live_sink_expected", "virtual-sink", expected_quantum=1024
        )
        rep_stale_chrom_id = analyze_pcm.parse_pw_top_log(
            other_sink_pw,
            "selune_live_sink_other",
            "virtual-sink",
            expected_quantum=1024,
            bound_chromium_node_ids={159},
        )
        rep_empty_clip = analyze_pcm.detect_clipping(array.array("h"), array.array("h"), array.array("h"))
        ok_l = (
            rep_wrong_sink["passed"] is False
            and len(rep_wrong_sink["selected_sink_nodes"]) == 0
            and rep_stale_chrom_id["passed"] is False
            and len(rep_stale_chrom_id["chromium_nodes"]) == 0
            and rep_empty_clip["passed"] is False
            and rep_empty_clip["headroom_margin_ok"] is False
        )
        results.append(
            (
                "fault_l_pw_top_exact_sink_and_bound_pid_join_plus_empty_clip",
                ok_l,
                f"wrong_sink_passed={rep_wrong_sink['passed']}, stale_chrom_id_passed={rep_stale_chrom_id['passed']}, "
                f"empty_clip_passed={rep_empty_clip['passed']}",
            )
        )

        # (m) SOL-R1-13 & Fable F-5: Native 10 ms replay bundle with per-frame/per-slice samples
        #     supports independent recomputation, matches live Catmull-Rom margin exactly, and detects 60 ms dropout
        replay_data = json.loads(replay_clean.read_text(encoding="utf-8"))
        sp_det = list(replay_data["sync_pulses"].get("detected_pulses_wav_ms") or [200.0, 700.0])
        if len(sp_det) == 2:
            sp_det.append(float(sp_det[1]) + 750.0)
            replay_data["sync_pulses"]["detected_pulses_wav_ms"] = sp_det
            replay_data["sync_pulses"]["pulse_count"] = 3
            replay_data["sync_pulses"]["expected_spacing2_ms"] = 750.0
            replay_data["sync_pulses"]["spacing2_ms"] = 750.0
            replay_data["sync_pulses"]["spacing2_error_ms"] = 0.0
        replay_data_2048 = json.loads(json.dumps(replay_data))
        replay_data_2048["expected_quantum"] = 2048
        replay_data_2048["wav_metadata"]["wav_sha256"] = ("b" if replay_data["wav_metadata"]["wav_sha256"][0] != "b" else "a") + replay_data["wav_metadata"]["wav_sha256"][1:]
        replay_data_2048["pw_top_summary"]["expected_quantum"] = 2048
        for srow in replay_data_2048["pw_top_summary"]["selected_sink_nodes"]:
            srow["quanta"] = [2048]
        # Construct deterministic per-frame wall times (200 samples: p95=10.4, p99=11.0, max=50.3, over33=0.5%) & DOM/slice samples
        wall_tenths_200 = [100] * 188 + [104] * 9 + [110] * 2 + [503]
        dom_hundredths = [120] * 199 + [460]
        slice_trace = [[10, 1.2, 0.8, 2.0, 1100.0], [50, 4.6, 2.9, 7.5, 2500.0]]
        replay_bundle_ok = {
            "schema_version": "selunecraft.live_harness.pcm_replay_bundle.v3",
            "profile": "host_virtual_sink",
            "git_dirty": False,
            "replay_scope_limits": {
                "raw_wav_archived": False,
                "continuity_and_crossfade_source": "native_10ms_hop_20ms_rms_quantized_0p1_db",
                "true_peak_source": "cropped_17_sample_int16_neighborhoods_around_L_R_extrema_plus_global_true_peak",
                "cue_windows_source": "pre_filtered_10ms_baseline_and_5ms_20ms_rms_series_quantized_0p1_db",
                "frame_budget_source": "per_frame_raf_wall_tenths_ms_and_mbt_per_frame_dom_hundredths_ms_and_per_slice_trace",
                "wav_provenance": "pinned_by_wav_sha256_in_each_pass_wav_metadata",
            },
            "frame_budget_trace": {
                "p95Ms": 10.4,
                "p99Ms": 11.0,
                "maxMs": 50.3,
                "over33_3MsPct": 0.5,
                "maxFrameDomMs": 4.6,
                "maxAutosaveSliceMs": 2.9,
                "maxCombinedSaveDomMs": 7.5,
                "pacingWindowStartPerfMs": 1000.0,
                "autosaveSliceCount": 2,
                "autosaveCommitCount": 1,
                "frame_wall_ms_tenths": wall_tenths_200,
                "frame_dom_ms_hundredths": dom_hundredths,
                "autosave_slice_trace": slice_trace,
            },
            "passes": {
                "quantum_1024": replay_data,
                "quantum_2048": replay_data_2048,
            },
        }
        vrecomp_ok = analyze_pcm.verify_pcm_replay_artifact(replay_bundle_ok)
        # Tamper 6 consecutive 10 ms native windows (60 ms dropout > 40 ms) inside active interval -> MUST FAIL!
        replay_tampered = json.loads(json.dumps(replay_bundle_ok))
        smax_arr = replay_tampered["passes"]["quantum_1024"]["native_10ms_windows"]["stereo_max_tenth_db"]
        for i in range(max(0, len(smax_arr) - 40), max(0, len(smax_arr) - 34)):
            smax_arr[i] = -900
        vrecomp_bad = analyze_pcm.verify_pcm_replay_artifact(replay_tampered)
        live_margin = rep_clean["gates"]["clipping"]["headroom_margin_db"]
        replay_margin = vrecomp_ok["passes"]["quantum_1024"]["recomputed_headroom_margin_db"]
        ok_m = (
            vrecomp_ok["passed"] is True
            and vrecomp_ok["frame_budget_ok"] is True
            and vrecomp_ok["passes"]["quantum_1024"]["recomputed_dropouts_over_40ms"] == 0
            and abs(live_margin - replay_margin) <= 0.001
            and vrecomp_bad["passed"] is False
            and vrecomp_bad["passes"]["quantum_1024"]["recomputed_dropouts_over_40ms"] >= 1
        )
        results.append(
            (
                "fault_m_native_replay_independent_recompute",
                ok_m,
                f"clean_recompute={vrecomp_ok['passed']}, live_margin={live_margin}, replay_margin={replay_margin}, "
                f"tampered_60ms_drop_detected={not vrecomp_bad['passed']}",
            )
        )

        # (n) SOL-R1-11 & Fable F-1: missing bound Chromium node IDs, missing sink node ID, wrong explicit sink node ID,
        #     and mismatched pw-top/stream_binding IDs MUST ALL FAIL through both analyze_all AND verdict._pcm_subgate!
        meta_missing_chrom_ids = {
            "stream_bindings": {
                **clean_capture_meta["stream_bindings"],
                "chromium_pw_node_ids_in_launched_tree": [],
            }
        }
        rep_missing_cids = analyze_pcm.analyze_all(
            wav_clean, timeline=tl_clean, pw_top_log=clean_pw, sink_name="selune_live_sink_test",
            capture_meta=meta_missing_chrom_ids, expected_quantum=1024,
        )
        sg_missing_cids = verdict._pcm_subgate("missing-chrom-ids", rep_missing_cids, expected_quantum=1024)

        meta_missing_sink_id = {
            "stream_bindings": {
                **clean_capture_meta["stream_bindings"],
                "sink_pw_node_id": None,
            }
        }
        rep_missing_sid = analyze_pcm.analyze_all(
            wav_clean, timeline=tl_clean, pw_top_log=clean_pw, sink_name="selune_live_sink_test",
            capture_meta=meta_missing_sink_id, expected_quantum=1024,
        )
        sg_missing_sid = verdict._pcm_subgate("missing-sink-id", rep_missing_sid, expected_quantum=1024)

        meta_wrong_sink_id = {
            "stream_bindings": {
                **clean_capture_meta["stream_bindings"],
                "sink_pw_node_id": 9999,
            }
        }
        rep_wrong_sid = analyze_pcm.analyze_all(
            wav_clean, timeline=tl_clean, pw_top_log=clean_pw, sink_name="selune_live_sink_test",
            capture_meta=meta_wrong_sink_id, expected_quantum=1024,
        )
        sg_wrong_sid = verdict._pcm_subgate("wrong-sink-id", rep_wrong_sid, expected_quantum=1024)

        # Also verify verdict._pcm_subgate independently rejects mismatched IDs AND omitted bound Chromium counter rows!
        forged_mismatch = json.loads(json.dumps(rep_clean))
        forged_mismatch["gates"]["pw_top_xruns"]["chromium_nodes"][0]["id"] = 132
        sg_forged_mismatch = verdict._pcm_subgate("forged-chrom-id-mismatch", forged_mismatch, expected_quantum=1024)

        meta_omitted_bound_row = {
            "stream_bindings": {
                **clean_capture_meta["stream_bindings"],
                "chromium_pw_node_ids_in_launched_tree": [91, 93],
            }
        }
        rep_omitted_row = analyze_pcm.analyze_all(
            wav_clean, timeline=tl_clean, pw_top_log=clean_pw, sink_name="selune_live_sink_test",
            capture_meta=meta_omitted_bound_row, expected_quantum=1024,
        )
        sg_omitted_row = verdict._pcm_subgate("omitted-bound-row", rep_omitted_row, expected_quantum=1024)

        forged_omitted = json.loads(json.dumps(rep_clean))
        forged_omitted["gates"]["stream_binding"]["chromium_pw_node_ids_in_launched_tree"] = [91, 93]
        sg_forged_omitted = verdict._pcm_subgate("forged-omitted-row", forged_omitted, expected_quantum=1024)

        ok_n = (
            rep_clean["gates"]["stream_binding"]["sink_pw_node_id"] == 92
            and rep_clean["gates"]["stream_binding"]["chromium_pw_node_ids_in_launched_tree"] == [91]
            and rep_missing_cids["passed"] is False
            and rep_missing_cids["gates"]["pw_top_xruns"]["passed"] is False
            and rep_missing_cids["gates"]["stream_binding"]["passed"] is False
            and sg_missing_cids["status"] == "FAIL"
            and rep_missing_sid["passed"] is False
            and rep_missing_sid["gates"]["pw_top_xruns"]["passed"] is False
            and sg_missing_sid["status"] == "FAIL"
            and rep_wrong_sid["passed"] is False
            and rep_wrong_sid["gates"]["pw_top_xruns"]["passed"] is False
            and sg_wrong_sid["status"] == "FAIL"
            and sg_forged_mismatch["status"] == "FAIL"
            and rep_omitted_row["passed"] is False
            and rep_omitted_row["gates"]["pw_top_xruns"]["passed"] is False
            and rep_omitted_row["gates"]["pw_top_xruns"]["missing_bound_chromium_node_ids"] == [93]
            and sg_omitted_row["status"] == "FAIL"
            and sg_forged_omitted["status"] == "FAIL"
        )
        results.append(
            (
                "fault_n_sol_r1_11_strict_bound_node_id_join_through_host_gate",
                ok_n,
                f"missing_cids={sg_missing_cids['status']}, missing_sid={sg_missing_sid['status']}, "
                f"wrong_sid={sg_wrong_sid['status']}, forged_mismatch={sg_forged_mismatch['status']}, "
                f"omitted_row={sg_omitted_row['status']}, forged_omitted={sg_forged_omitted['status']}",
            )
        )

        # (o) SOL-R1-13 & Fable F-4/R5-2: Fail-closed replay verifier rejects EVERY missing-data, downgrade,
        #     contradictory-slice, missing-category, sync/binding omission, and remote off-crop ISP attack!
        def clone_ok() -> dict[str, Any]:
            return json.loads(json.dumps(replay_bundle_ok))

        b_no_fb = clone_ok()
        del b_no_fb["frame_budget_trace"]
        r_no_fb = analyze_pcm.verify_pcm_replay_artifact(b_no_fb)

        b_neg_comb = clone_ok()
        b_neg_comb["frame_budget_trace"]["maxCombinedSaveDomMs"] = -1.0
        r_neg_comb = analyze_pcm.verify_pcm_replay_artifact(b_neg_comb)

        b_tamper_dom = clone_ok()
        b_tamper_dom["frame_budget_trace"]["frame_dom_ms_hundredths"][0] = 950  # 9.5 ms > 8.0 ms!
        r_tamper_dom = analyze_pcm.verify_pcm_replay_artifact(b_tamper_dom)

        b_no_xf = clone_ok()
        b_no_xf["passes"]["quantum_1024"]["ost_crossfade_windows"] = []
        r_no_xf = analyze_pcm.verify_pcm_replay_artifact(b_no_xf)

        b_no_iso = clone_ok()
        del b_no_iso["passes"]["quantum_1024"]["isolated_sfx_windows"]
        r_no_iso = analyze_pcm.verify_pcm_replay_artifact(b_no_iso)

        b_no_mix = clone_ok()
        b_no_mix["passes"]["quantum_1024"]["mixed_sfx_windows"]["cues"][0].pop("cue_5ms_bp_tenth_db", None)
        r_no_mix = analyze_pcm.verify_pcm_replay_artifact(b_no_mix)

        b_no_peak = clone_ok()
        b_no_peak["passes"]["quantum_1024"]["clipping"]["peak_neighborhood_l"] = []
        r_no_peak = analyze_pcm.verify_pcm_replay_artifact(b_no_peak)

        b_no_2048 = clone_ok()
        del b_no_2048["passes"]["quantum_2048"]
        r_no_2048 = analyze_pcm.verify_pcm_replay_artifact(b_no_2048)

        # Sol Round 5 & Fable R5-2 additional controls:
        b_ci_downgrade = clone_ok()
        del b_ci_downgrade["passes"]["quantum_2048"]
        b_ci_downgrade["profile"] = "ci"
        r_ci_downgrade = analyze_pcm.verify_pcm_replay_artifact(b_ci_downgrade)

        b_no_bind = clone_ok()
        b_no_bind["passes"]["quantum_1024"]["stream_binding"]["checked"] = False
        r_no_bind = analyze_pcm.verify_pcm_replay_artifact(b_no_bind)

        b_no_sync = clone_ok()
        del b_no_sync["passes"]["quantum_1024"]["sync_pulses"]
        r_no_sync = analyze_pcm.verify_pcm_replay_artifact(b_no_sync)

        b_contra_slice = clone_ok()
        b_contra_slice["frame_budget_trace"]["autosave_slice_trace"][0][1] = 3.5  # 3.5 + 0.8 = 4.3 != 2.0!
        r_contra_slice = analyze_pcm.verify_pcm_replay_artifact(b_contra_slice)

        b_trunc_slice = clone_ok()
        b_trunc_slice["frame_budget_trace"]["autosave_slice_trace"] = b_trunc_slice["frame_budget_trace"]["autosave_slice_trace"][:1]
        r_trunc_slice = analyze_pcm.verify_pcm_replay_artifact(b_trunc_slice)

        b_no_combat = clone_ok()
        b_no_combat["passes"]["quantum_1024"]["mixed_sfx_windows"]["cues"] = [
            c for c in b_no_combat["passes"]["quantum_1024"]["mixed_sfx_windows"]["cues"]
            if c.get("category") != "combat"
        ]
        r_no_combat = analyze_pcm.verify_pcm_replay_artifact(b_no_combat)

        b_no_scope = clone_ok()
        del b_no_scope["replay_scope_limits"]
        r_no_scope = analyze_pcm.verify_pcm_replay_artifact(b_no_scope)

        b_dirty = clone_ok()
        b_dirty["git_dirty"] = True
        r_dirty = analyze_pcm.verify_pcm_replay_artifact(b_dirty)

        # Remote off-crop inter-sample true peak control: isolated 28,000 sample peak at t=100,
        # remote alternating +26500/+26500/-26500/-26500 inter-sample overshoot at t=5000 -> BOTH live AND replay MUST FAIL!
        isp_l = array.array("h", [0] * 10000)
        isp_r = array.array("h", [0] * 10000)
        isp_l[100] = 28000
        # [-26000, +26500, +26500, -26000] yields Catmull-Rom midpoint = 0.5*(2*26500 + 52500*0.5 + (-26000*2-26500*5+26500*4+26000)*0.25...) > 33000!
        isp_l[5000] = -26500
        isp_l[5001] = 26500
        isp_l[5002] = 26500
        isp_l[5003] = -26500
        isp_interleaved = array.array("h", [0] * 20000)
        for i in range(10000):
            isp_interleaved[2 * i] = isp_l[i]
            isp_interleaved[2 * i + 1] = isp_r[i]
        live_isp_clip = analyze_pcm.detect_clipping(isp_interleaved, isp_l, isp_r)
        b_remote_isp = clone_ok()
        b_remote_isp["passes"]["quantum_1024"]["clipping"] = live_isp_clip
        r_remote_isp = analyze_pcm.verify_pcm_replay_artifact(b_remote_isp)

        # Round 6 Sol (SOL-R6-01/02/03 + schema) & Fable (R6-3/R6-5) negative controls:
        # 1. SOL-R6-01: Clone 1024 pass into 2048 slot -> MUST FAIL!
        b_clone_q = clone_ok()
        b_clone_q["passes"]["quantum_2048"] = json.loads(json.dumps(b_clone_q["passes"]["quantum_1024"]))
        r_clone_q = analyze_pcm.verify_pcm_replay_artifact(b_clone_q)
        # 2. SOL-R6-01: Tamper sink counter row to 44.1 kHz / quantum 512 while keeping summary flags true -> MUST FAIL!
        b_bad_sink_rq = clone_ok()
        b_bad_sink_rq["passes"]["quantum_1024"]["pw_top_summary"]["selected_sink_nodes"][0]["rates"] = [44100]
        b_bad_sink_rq["passes"]["quantum_1024"]["pw_top_summary"]["selected_sink_nodes"][0]["quanta"] = [512]
        r_bad_sink_rq = analyze_pcm.verify_pcm_replay_artifact(b_bad_sink_rq)
        # 3. SOL-R6-01: Positive err_delta in bound Chromium row while keeping summary chromium_err_delta=0 -> MUST FAIL!
        b_bad_chrom_err = clone_ok()
        b_bad_chrom_err["passes"]["quantum_1024"]["pw_top_summary"]["chromium_nodes"][0]["last_err"] = 2
        b_bad_chrom_err["passes"]["quantum_1024"]["pw_top_summary"]["chromium_nodes"][0]["err_delta"] = 2
        r_bad_chrom_err = analyze_pcm.verify_pcm_replay_artifact(b_bad_chrom_err)
        # 4. SOL-R6-02: Move slice timestamps BEFORE pacingWindowStartPerfMs (100 ms < 1000 ms) -> MUST FAIL!
        b_pre_win = clone_ok()
        b_pre_win["frame_budget_trace"]["autosave_slice_trace"][0][4] = 100.0
        b_pre_win["frame_budget_trace"]["autosave_slice_trace"][1][4] = 130.0
        r_pre_win = analyze_pcm.verify_pcm_replay_artifact(b_pre_win)
        # 5. SOL-R6-02: Truncate 60s endurance trace to 1 slice AND forge both counts down to 1 -> MUST FAIL!
        b_endur_trunc = clone_ok()
        b_endur_trunc["frame_budget_trace"]["frame_wall_ms_tenths"] = [100] * 3500  # 35 s endurance window
        b_endur_trunc["frame_budget_trace"]["frame_dom_ms_hundredths"] = [120] * 3499 + [460]
        b_endur_trunc["frame_budget_trace"]["p95Ms"] = 10.0
        b_endur_trunc["frame_budget_trace"]["p99Ms"] = 10.0
        b_endur_trunc["frame_budget_trace"]["maxMs"] = 10.0
        b_endur_trunc["frame_budget_trace"]["autosave_slice_trace"] = [[10, 4.6, 2.9, 7.5, 1500.0]]
        b_endur_trunc["frame_budget_trace"]["autosaveSliceCount"] = 1
        b_endur_trunc["frame_budget_trace"]["autosaveCommitCount"] = 1
        r_endur_trunc = analyze_pcm.verify_pcm_replay_artifact(b_endur_trunc)
        # 6. SOL-R6-03: Isolated 23,999 sample peak + remote [-23900, 23900, 23900, -23900] -> exact 29,875 (0.803 dB < 1.0 dB) FAIL in BOTH live and replay!
        c63_l = array.array("h", [0] * 1000)
        c63_r = array.array("h", [0] * 1000)
        c63_l[16] = 23999
        c63_r[16] = 23999
        for arr_c in (c63_l, c63_r):
            arr_c[62] = -23900
            arr_c[63] = 23900
            arr_c[64] = 23900
            arr_c[65] = -23900
        c63_inter = array.array("h", [0] * 2000)
        for i in range(1000):
            c63_inter[2 * i] = c63_l[i]
            c63_inter[2 * i + 1] = c63_r[i]
        live_c63 = analyze_pcm.detect_clipping(c63_inter, c63_l, c63_r)
        b_c63 = clone_ok()
        b_c63["passes"]["quantum_1024"]["clipping"] = live_c63
        r_c63 = analyze_pcm.verify_pcm_replay_artifact(b_c63)
        # 7. Additional schema checks + Fable R6-3 & R6-5:
        b_pulse_cnt = clone_ok()
        b_pulse_cnt["passes"]["quantum_1024"]["sync_pulses"]["detected_pulses_wav_ms"] = b_pulse_cnt["passes"]["quantum_1024"]["sync_pulses"]["detected_pulses_wav_ms"][:2]
        r_pulse_cnt = analyze_pcm.verify_pcm_replay_artifact(b_pulse_cnt)
        b_nonhex_sha = clone_ok()
        b_nonhex_sha["passes"]["quantum_1024"]["wav_metadata"]["wav_sha256"] = "z" * 64
        r_nonhex_sha = analyze_pcm.verify_pcm_replay_artifact(b_nonhex_sha)
        b_raw_true = clone_ok()
        b_raw_true["replay_scope_limits"]["raw_wav_archived"] = True
        r_raw_true = analyze_pcm.verify_pcm_replay_artifact(b_raw_true)
        r_single_pass = analyze_pcm.verify_pcm_replay_artifact(json.loads(json.dumps(replay_data)))  # Fable R6-3!
        b_short_tp = clone_ok()
        b_short_tp["passes"]["quantum_1024"]["clipping"]["true_peak_neighborhood"] = b_short_tp["passes"]["quantum_1024"]["clipping"]["true_peak_neighborhood"][:4]
        r_short_tp = analyze_pcm.verify_pcm_replay_artifact(b_short_tp)  # Fable R6-5!
        # 8. SOL-R7-01: Inter-sample clipping straddling 4096-sample scan block boundary (8190..8193) AND within-block (8290..8293)
        def _run_r7_01_case(offset: int) -> tuple[dict[str, Any], dict[str, Any]]:
            arr_l = array.array("h", [0] * 12288)
            arr_r = array.array("h", [0] * 12288)
            arr_l[16] = 29100
            arr_r[16] = 29100
            for arr_c in (arr_l, arr_r):
                arr_c[offset] = -22500
                arr_c[offset + 1] = 22500
                arr_c[offset + 2] = 29000
                arr_c[offset + 3] = -29000
            inter_c = array.array("h", [0] * (12288 * 2))
            for i in range(12288):
                inter_c[2 * i] = arr_l[i]
                inter_c[2 * i + 1] = arr_r[i]
            live_c = analyze_pcm.detect_clipping(inter_c, arr_l, arr_r)
            b_c = clone_ok()
            b_c["passes"]["quantum_1024"]["clipping"] = live_c
            rep_c = analyze_pcm.verify_pcm_replay_artifact(b_c)
            return live_c, rep_c

        live_r7_bnd, r_r7_bnd = _run_r7_01_case(8190)
        live_r7_in, r_r7_in = _run_r7_01_case(8290)
        # 9. Fable R7-3: Dropping an ID from pw_top_summary.bound_chromium_node_ids while keeping its row MUST reject!
        b_drop_bcid = clone_ok()
        b_drop_bcid["passes"]["quantum_1024"]["pw_top_summary"]["bound_chromium_node_ids"] = []
        r_drop_bcid = analyze_pcm.verify_pcm_replay_artifact(b_drop_bcid)

        ok_o = (
            r_no_fb["passed"] is False
            and r_neg_comb["passed"] is False
            and r_tamper_dom["passed"] is False
            and r_no_xf["passed"] is False
            and r_no_iso["passed"] is False
            and r_no_mix["passed"] is False
            and r_no_peak["passed"] is False
            and r_no_2048["passed"] is False
            and r_ci_downgrade["passed"] is False
            and r_no_bind["passed"] is False
            and r_no_sync["passed"] is False
            and r_contra_slice["passed"] is False
            and r_trunc_slice["passed"] is False
            and r_no_combat["passed"] is False
            and r_no_scope["passed"] is False
            and r_dirty["passed"] is False
            and live_isp_clip["clipped_sample_count"] == 0
            and live_isp_clip["passed"] is False
            and r_remote_isp["passed"] is False
            and r_remote_isp["passes"]["quantum_1024"]["recomputed_headroom_margin_db"] < 0.0
            and r_clone_q["passed"] is False
            and r_bad_sink_rq["passed"] is False
            and r_bad_chrom_err["passed"] is False
            and r_pre_win["passed"] is False
            and r_endur_trunc["passed"] is False
            and live_c63["passed"] is False
            and abs(live_c63["headroom_margin_db"] - 0.803) <= 0.01
            and r_c63["passed"] is False
            and abs(r_c63["passes"]["quantum_1024"]["recomputed_headroom_margin_db"] - 0.803) <= 0.01
            and r_pulse_cnt["passed"] is False
            and r_nonhex_sha["passed"] is False
            and r_raw_true["passed"] is False
            and r_single_pass["passed"] is False
            and r_short_tp["passed"] is False
            and live_r7_bnd["passed"] is False
            and abs(live_r7_bnd["headroom_margin_db"] - (-0.012)) <= 0.005
            and r_r7_bnd["passed"] is False
            and abs(r_r7_bnd["passes"]["quantum_1024"]["recomputed_headroom_margin_db"] - (-0.012)) <= 0.005
            and live_r7_in["passed"] is False
            and abs(live_r7_in["headroom_margin_db"] - (-0.012)) <= 0.005
            and r_r7_in["passed"] is False
            and abs(r_r7_in["passes"]["quantum_1024"]["recomputed_headroom_margin_db"] - (-0.012)) <= 0.005
            and r_drop_bcid["passed"] is False
        )
        results.append(
            (
                "fault_o_sol_r1_13_fail_closed_incomplete_negative_and_tampered_replay",
                ok_o,
                f"base16_reject=True, clone_q={not r_clone_q['passed']}, sink_rq={not r_bad_sink_rq['passed']}, "
                f"chrom_err={not r_bad_chrom_err['passed']}, pre_win={not r_pre_win['passed']}, endur_trunc={not r_endur_trunc['passed']}, "
                f"c63_live={live_c63['headroom_margin_db']}, c63_replay={r_c63['passes']['quantum_1024']['recomputed_headroom_margin_db']}, "
                f"single_pass={not r_single_pass['passed']}, short_tp={not r_short_tp['passed']}, pulse_cnt={not r_pulse_cnt['passed']}, "
                f"nonhex={not r_nonhex_sha['passed']}, raw_true={not r_raw_true['passed']}",
            )
        )
    finally:
        shutil.rmtree(tmp_dir, ignore_errors=True)

    passed_n = sum(1 for _, ok, _ in results if ok)
    total_n = len(results)
    for name, ok, detail in results:
        tag = "PASS" if ok else "FAIL"
        print(f"[{tag}] {name}: {detail}")
    print(f"SUMMARY: {passed_n}/{total_n} self-tests passed")
    return 0 if passed_n == total_n else 1


if __name__ == "__main__":
    raise SystemExit(run_self_tests())
