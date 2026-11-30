#!/usr/bin/env python3
"""Read-only host preflight inspector for SeluneCraft Tier 3 live harness.

Collects compositor/input state (Hyprland DWT, per-device config blocks,
libinput quirks), PipeWire clock/graph/error baseline, Chromium binary vs
running process verification (flagging stale/deleted binaries), disk/memory
safety status, and release artifact digests.

Strictly read-only: NEVER edits any system or user configuration.
"""

from __future__ import annotations

import argparse
import datetime as dt
import glob
import hashlib
import json
import os
import platform
import re
import shutil
import subprocess
import sys
from pathlib import Path
from typing import Any


def run_cmd(
    argv: list[str], timeout: float = 5.0
) -> dict[str, Any]:
    exe = shutil.which(argv[0]) if not os.path.isabs(argv[0]) else argv[0]
    if not exe or not os.path.exists(exe):
        return {
            "ok": False,
            "returncode": None,
            "stdout": "",
            "stderr": f"command not found: {argv[0]}",
        }
    try:
        proc = subprocess.run(
            argv,
            capture_output=True,
            text=True,
            timeout=timeout,
            check=False,
        )
        return {
            "ok": proc.returncode == 0,
            "returncode": proc.returncode,
            "stdout": proc.stdout,
            "stderr": proc.stderr,
        }
    except subprocess.TimeoutExpired:
        return {
            "ok": False,
            "returncode": None,
            "stdout": "",
            "stderr": f"timeout after {timeout}s",
        }
    except OSError as exc:
        return {
            "ok": False,
            "returncode": None,
            "stdout": "",
            "stderr": str(exc),
        }


def sha256_file(path: str | Path) -> str | None:
    try:
        h = hashlib.sha256()
        with open(path, "rb") as fh:
            while True:
                chunk = fh.read(1024 * 1024)
                if not chunk:
                    break
                h.update(chunk)
        return h.hexdigest()
    except OSError:
        return None


def inspect_disk_and_memory() -> dict[str, Any]:
    runtime_dir = os.environ.get("XDG_RUNTIME_DIR", f"/run/user/{os.getuid()}")
    stop_candidates = [
        "/run/user/1000/disk-governor/STOP",
        os.path.join(runtime_dir, "disk-governor", "STOP"),
    ]
    stop_present = False
    stop_path = stop_candidates[0]
    for cand in stop_candidates:
        if os.path.exists(cand):
            stop_present = True
            stop_path = cand
            break

    status_path = os.path.join(runtime_dir, "disk-governor", "status")
    gov_excerpt: list[str] = []
    if os.path.isfile(status_path):
        try:
            with open(status_path, "r", encoding="utf-8", errors="replace") as fh:
                gov_excerpt = [line.rstrip("\n") for _, line in zip(range(10), fh)]
        except OSError:
            pass

    btrfs_info: dict[str, Any] = {"available": False}
    res = run_cmd(["btrfs", "filesystem", "usage", "-b", "/"], timeout=5.0)
    if res["ok"] and res["stdout"].strip():
        out = res["stdout"]
        m_unalloc = re.search(r"Device unallocated:\s+(\d+)", out)
        m_free = re.search(r"Free \(estimated\):\s+(\d+)", out)
        m_gres = re.search(r"Global reserve:\s+(\d+)\s+\(used:\s+(\d+)\)", out)
        unalloc = int(m_unalloc.group(1)) if m_unalloc else None
        free_est = int(m_free.group(1)) if m_free else None
        gres_used = int(m_gres.group(2)) if m_gres else None
        btrfs_ok = (
            (free_est is None or free_est >= 53_687_091_200)
            and (unalloc is None or unalloc >= 10_737_418_240)
            and (gres_used is None or gres_used == 0)
        )
        btrfs_warn = (
            (free_est is not None and free_est < 161_061_273_600)
            or (unalloc is not None and unalloc < 53_687_091_200)
        )
        btrfs_info = {
            "available": True,
            "free_estimated_bytes": free_est,
            "device_unallocated_bytes": unalloc,
            "global_reserve_used_bytes": gres_used,
            "ok": btrfs_ok,
            "below_soft_warn": btrfs_warn,
        }

    mem_avail_kb: int | None = None
    try:
        with open("/proc/meminfo", "r", encoding="utf-8") as fh:
            for line in fh:
                if line.startswith("MemAvailable:"):
                    parts = line.split()
                    if len(parts) >= 2:
                        mem_avail_kb = int(parts[1])
                    break
    except OSError:
        pass

    mem_pressure: str | None = None
    try:
        with open("/proc/pressure/memory", "r", encoding="utf-8") as fh:
            mem_pressure = fh.read().strip()
    except OSError:
        pass

    scratch_info: dict[str, Any] = {
        "ramdisk_path": "/mnt/ai-scratch",
        "ramdisk_available": False,
        "fallback_path": os.path.join(os.path.expanduser("~"), ".cache", "selune-live-harness"),
    }
    if os.path.isdir("/mnt/ai-scratch") and os.access("/mnt/ai-scratch", os.W_OK):
        try:
            st = os.statvfs("/mnt/ai-scratch")
            total = st.f_blocks * st.f_frsize
            avail = st.f_bavail * st.f_frsize
            used_pct = round(((total - avail) / total) * 100.0, 2) if total > 0 else 100.0
            scratch_info.update(
                {
                    "ramdisk_available": used_pct < 80.0 and avail >= 512 * 1024 * 1024,
                    "ramdisk_total_bytes": total,
                    "ramdisk_avail_bytes": avail,
                    "ramdisk_used_pct": used_pct,
                }
            )
        except OSError:
            pass

    return {
        "stop_flag_path": stop_path,
        "stop_flag_present": stop_present,
        "governor_status_excerpt": gov_excerpt,
        "btrfs": btrfs_info,
        "mem_available_kb": mem_avail_kb,
        "memory_pressure": mem_pressure,
        "scratch": scratch_info,
    }


def strip_lua_comments(text: str) -> str:
    # Remove Lua long comments --[[ ... ]] then single-line comments -- ...
    text = re.sub(r"--\[\[.*?\]\]", "", text, flags=re.DOTALL)
    out_lines: list[str] = []
    for line in text.splitlines():
        in_str: str | None = None
        escaped = False
        cut = len(line)
        i = 0
        while i < len(line):
            ch = line[i]
            if in_str:
                if escaped:
                    escaped = False
                elif ch == "\\":
                    escaped = True
                elif ch == in_str:
                    in_str = None
            else:
                if ch in ("'", '"'):
                    in_str = ch
                elif ch == "-" and i + 1 < len(line) and line[i + 1] == "-":
                    cut = i
                    break
            i += 1
        out_lines.append(line[:cut])
    return "\n".join(out_lines)


def strip_conf_comments(text: str) -> str:
    out_lines: list[str] = []
    for line in text.splitlines():
        if "#" in line:
            line = line.split("#", 1)[0]
        out_lines.append(line)
    return "\n".join(out_lines)


def inspect_hypr_device_blocks(
    hypr_dir: Path, known_touchpad_names: set[str]
) -> tuple[list[dict[str, Any]], list[str]]:
    blocks: list[dict[str, Any]] = []
    warnings: list[str] = []
    if not hypr_dir.is_dir():
        return blocks, warnings

    # Inspect ONLY active *.lua and *.conf files directly in ~/.config/hypr/
    candidate_files = sorted(
        p
        for p in list(hypr_dir.glob("*.lua")) + list(hypr_dir.glob("*.conf"))
        if p.is_file() and not p.name.startswith(".")
    )

    for cfg_path in candidate_files:
        try:
            raw_text = cfg_path.read_text(encoding="utf-8", errors="replace")
        except OSError:
            continue

        if cfg_path.suffix == ".lua":
            cleaned = strip_lua_comments(raw_text)
            # Find hl.device({ ... }) blocks using balanced braces
            for m in re.finditer(r"hl\.device\s*\(\s*\{", cleaned):
                start_idx = m.end() - 1
                depth = 0
                end_idx = start_idx
                for i in range(start_idx, len(cleaned)):
                    if cleaned[i] == "{":
                        depth += 1
                    elif cleaned[i] == "}":
                        depth -= 1
                        if depth == 0:
                            end_idx = i
                            break
                body = cleaned[start_idx : end_idx + 1]
                line_no = cleaned[: m.start()].count("\n") + 1
                m_name = re.search(r"""name\s*=\s*["']([^"']+)["']""", body)
                dev_name = m_name.group(1) if m_name else "<unnamed>"
                m_dwt = re.search(
                    r"""disable_while_typing\s*=\s*(true|false|0|1)""",
                    body,
                    flags=re.IGNORECASE,
                )
                dwt_val: bool | None = None
                if m_dwt:
                    dwt_val = m_dwt.group(1).lower() in ("true", "1")
                is_touchpad = (
                    "touchpad" in dev_name.lower() or dev_name in known_touchpad_names
                )
                blocks.append(
                    {
                        "file": str(cfg_path),
                        "line": line_no,
                        "syntax": "lua",
                        "device_name": dev_name,
                        "is_touchpad_match": is_touchpad,
                        "explicit_disable_while_typing": dwt_val is not None,
                        "disable_while_typing": dwt_val,
                    }
                )
                if is_touchpad and dwt_val is None:
                    warnings.append(
                        f"WARN_PER_DEVICE_UNSPECIFIED: {cfg_path}:{line_no} per-device block "
                        f"for '{dev_name}' omits disable_while_typing; physical confirmation required"
                    )
        else:
            cleaned = strip_conf_comments(raw_text)
            for m in re.finditer(r"\bdevice\s*\{", cleaned):
                start_idx = m.end() - 1
                depth = 0
                end_idx = start_idx
                for i in range(start_idx, len(cleaned)):
                    if cleaned[i] == "{":
                        depth += 1
                    elif cleaned[i] == "}":
                        depth -= 1
                        if depth == 0:
                            end_idx = i
                            break
                body = cleaned[start_idx : end_idx + 1]
                line_no = cleaned[: m.start()].count("\n") + 1
                m_name = re.search(r"name\s*=\s*([^\n]+)", body)
                dev_name = m_name.group(1).strip() if m_name else "<unnamed>"
                m_dwt = re.search(
                    r"disable_while_typing\s*=\s*(true|false|yes|no|0|1)",
                    body,
                    flags=re.IGNORECASE,
                )
                dwt_val = None
                if m_dwt:
                    dwt_val = m_dwt.group(1).lower() in ("true", "yes", "1")
                is_touchpad = (
                    "touchpad" in dev_name.lower() or dev_name in known_touchpad_names
                )
                blocks.append(
                    {
                        "file": str(cfg_path),
                        "line": line_no,
                        "syntax": "conf",
                        "device_name": dev_name,
                        "is_touchpad_match": is_touchpad,
                        "explicit_disable_while_typing": dwt_val is not None,
                        "disable_while_typing": dwt_val,
                    }
                )
                if is_touchpad and dwt_val is None:
                    warnings.append(
                        f"WARN_PER_DEVICE_UNSPECIFIED: {cfg_path}:{line_no} per-device block "
                        f"for '{dev_name}' omits disable_while_typing; physical confirmation required"
                    )

    return blocks, warnings


def inspect_hyprland() -> tuple[dict[str, Any], list[str]]:
    warnings: list[str] = []
    ver_res = run_cmd(["hyprctl", "-j", "version"])
    if not ver_res["ok"]:
        return (
            {
                "available": False,
                "error": ver_res["stderr"].strip() or "hyprctl unavailable",
                "dwt_status": "unknown_non_hyprland",
                "per_device_blocks": [],
            },
            warnings,
        )

    try:
        version_json = json.loads(ver_res["stdout"])
    except json.JSONDecodeError:
        version_json = {"raw": ver_res["stdout"].strip()}

    dev_res = run_cmd(["hyprctl", "-j", "devices"])
    devices_summary: dict[str, Any] = {"mice": [], "keyboards": [], "touchpads": []}
    touchpad_names: set[str] = set()
    if dev_res["ok"]:
        try:
            dev_json = json.loads(dev_res["stdout"])
            mice = dev_json.get("mice", [])
            keyboards = dev_json.get("keyboards", [])
            devices_summary["mice"] = [
                {
                    "name": m.get("name"),
                    "address": m.get("address"),
                    "defaultSpeed": m.get("defaultSpeed"),
                }
                for m in mice
            ]
            devices_summary["keyboards"] = [
                {
                    "name": k.get("name"),
                    "main": k.get("main"),
                    "active_keymap": k.get("active_keymap"),
                }
                for k in keyboards
            ]
            for m in mice:
                name = str(m.get("name", ""))
                if "touchpad" in name.lower():
                    touchpad_names.add(name)
                    devices_summary["touchpads"].append(name)
        except json.JSONDecodeError:
            devices_summary["parse_error"] = True

    dwt_res = run_cmd(
        ["hyprctl", "-j", "getoption", "input:touchpad:disable_while_typing"]
    )
    global_dwt: dict[str, Any] = {"ok": False, "value": None, "set": None}
    if dwt_res["ok"]:
        try:
            dj = json.loads(dwt_res["stdout"])
            val: bool | None = None
            if "bool" in dj:
                val = bool(dj["bool"])
            elif "int" in dj:
                val = bool(dj["int"])
            global_dwt = {
                "ok": True,
                "value": val,
                "set": dj.get("set"),
                "raw": dj,
            }
        except json.JSONDecodeError:
            global_dwt["raw"] = dwt_res["stdout"].strip()

    hypr_dir = Path(os.environ.get("XDG_CONFIG_HOME", os.path.expanduser("~/.config"))) / "hypr"
    per_device_blocks, dev_warnings = inspect_hypr_device_blocks(hypr_dir, touchpad_names)
    omarchy_hypr_dir = Path("/usr/share/omarchy/default/hypr")
    if omarchy_hypr_dir.is_dir():
        om_blocks, om_warnings = inspect_hypr_device_blocks(omarchy_hypr_dir, touchpad_names)
        per_device_blocks.extend(om_blocks)
        dev_warnings.extend(om_warnings)
    warnings.extend(dev_warnings)

    host_limit: str | None = None
    requires_physical_confirmation = False
    if global_dwt.get("value") is True:
        host_limit = "DWT_ENABLED_GLOBALLY"
        requires_physical_confirmation = True
        dwt_status = "enabled_host_limit"
        dwt_verdict = "FAIL_DWT_ENABLED"
        warnings.append(
            "HOST_LIMIT_DWT_ENABLED: input:touchpad:disable_while_typing is enabled globally; "
            "physical fallback witness required"
        )
    elif any(
        b["is_touchpad_match"] and b["disable_while_typing"] is True
        for b in per_device_blocks
    ):
        host_limit = "DWT_ENABLED_PER_DEVICE"
        requires_physical_confirmation = True
        dwt_status = "enabled_host_limit"
        dwt_verdict = "FAIL_DWT_ENABLED"
        warnings.append(
            "HOST_LIMIT_DWT_ENABLED: per-device block enables disable_while_typing"
        )
    elif any("WARN_PER_DEVICE_UNSPECIFIED" in w for w in dev_warnings):
        requires_physical_confirmation = True
        dwt_status = "unspecified_per_device_warn"
        dwt_verdict = "WARN_PER_DEVICE_UNSPECIFIED"
    elif global_dwt.get("value") is False:
        dwt_status = "disabled_confirmed"
        dwt_verdict = "PASS"
    else:
        dwt_status = "unknown"
        dwt_verdict = "UNKNOWN"

    return (
        {
            "available": True,
            "version": version_json,
            "devices": devices_summary,
            "global_disable_while_typing": global_dwt,
            "per_device_blocks": per_device_blocks,
            "dwt_status": dwt_status,
            "dwt_verdict": dwt_verdict,
            "host_limit": host_limit,
            "requires_physical_confirmation": requires_physical_confirmation,
            "warnings": warnings,
        },
        warnings,
    )


def inspect_libinput_quirks(touchpad_names: list[str]) -> dict[str, Any]:
    # Extract hex vendor/product tokens like 093a / 4f02 from touchpad names
    id_tokens: set[str] = set()
    for name in touchpad_names:
        for tok in re.findall(r"[0-9a-fA-F]{4}", name):
            low = tok.lower()
            if low not in ("3130", "4431", "5043", "5341"):
                id_tokens.add(low)

    local_files = sorted(glob.glob("/etc/libinput/*.quirks"))
    vendor_matches: list[dict[str, Any]] = []
    search_dirs = ["/etc/libinput", "/usr/share/libinput"]
    for d in search_dirs:
        if not os.path.isdir(d):
            continue
        for qfile in sorted(glob.glob(os.path.join(d, "*.quirks"))):
            try:
                content = Path(qfile).read_text(encoding="utf-8", errors="replace")
            except OSError:
                continue
            # Split into [Section] blocks
            sections = re.split(r"(?m)^(?=\[)", content)
            for sec in sections:
                sec_s = sec.strip()
                if not sec_s.startswith("["):
                    continue
                low = sec_s.lower()
                matched_reason: str | None = None
                if d == "/etc/libinput":
                    matched_reason = "local_override"
                elif any(tok in low for tok in id_tokens):
                    matched_reason = "device_id_match"
                elif ("asus" in low or "proart" in low) and (
                    "touchpad" in low or "dwt" in low or "palm" in low or "thumb" in low
                ):
                    matched_reason = "host_model_touchpad_quirk"
                if matched_reason:
                    header = sec_s.splitlines()[0]
                    attrs = [
                        ln.strip()
                        for ln in sec_s.splitlines()[1:]
                        if ln.strip() and not ln.strip().startswith("#")
                    ]
                    vendor_matches.append(
                        {
                            "file": qfile,
                            "section": header,
                            "reason": matched_reason,
                            "attributes": attrs[:12],
                        }
                    )
                    if len(vendor_matches) >= 20:
                        break
        if len(vendor_matches) >= 20:
            break

    return {
        "local_quirk_files": local_files,
        "queried_device_tokens": sorted(id_tokens),
        "matched_sections": vendor_matches,
        "residual_palm_thumb_note": (
            "libinput palm/thumb rejection can still suppress touchpad motion near keyboard edge "
            "even when Hyprland DWT is disabled; verify with --physical-check."
        ),
    }


def parse_pw_top_text(text: str) -> list[dict[str, Any]]:
    rows: list[dict[str, Any]] = []
    fmt_re = re.compile(
        r"^(F32LE|F32P|F32BE|S16LE|S16BE|S24LE|S32LE|S24_32LE|U8|S8|IEC958)\s+\d+\s+\d+\s+(.*)$"
    )
    for line in text.splitlines():
        s = line.strip()
        if not s or s.startswith("S ") or s.startswith("###"):
            continue
        parts = s.split(None, 9)
        if len(parts) < 9:
            continue
        state, id_s, quant_s, rate_s, wait_s, busy_s, wq_s, bq_s, err_s = parts[:9]
        if not id_s.isdigit():
            continue
        tail = parts[9].strip() if len(parts) > 9 else ""
        fmt = ""
        name = tail
        m_fmt = fmt_re.match(tail)
        if m_fmt:
            fmt = tail[: len(tail) - len(m_fmt.group(2))].strip()
            name = m_fmt.group(2).strip()
        try:
            err_val = int(err_s)
        except ValueError:
            err_val = 0
        rows.append(
            {
                "state": state,
                "id": int(id_s),
                "quant": int(quant_s) if quant_s.isdigit() else 0,
                "rate": int(rate_s) if rate_s.isdigit() else 0,
                "wait": wait_s,
                "busy": busy_s,
                "err": err_val,
                "format": fmt,
                "name": name,
            }
        )
    return rows


def inspect_pipewire() -> dict[str, Any]:
    settings: dict[str, Any] = {}
    meta_res = run_cmd(["pw-metadata", "-n", "settings"])
    if meta_res["ok"]:
        for line in meta_res["stdout"].splitlines():
            m = re.search(r"key:'([^']+)'\s+value:'([^']*)'", line)
            if m:
                settings[m.group(1)] = m.group(2)

    pactl_info: dict[str, str] = {}
    pi_res = run_cmd(["pactl", "info"])
    if pi_res["ok"]:
        for line in pi_res["stdout"].splitlines():
            if ":" in line:
                k, v = line.split(":", 1)
                pactl_info[k.strip()] = v.strip()

    sinks: list[dict[str, str]] = []
    sinks_res = run_cmd(["pactl", "list", "short", "sinks"])
    if sinks_res["ok"]:
        for line in sinks_res["stdout"].splitlines():
            cols = line.split("\t")
            if len(cols) >= 2:
                sinks.append(
                    {
                        "id": cols[0],
                        "name": cols[1],
                        "driver": cols[2] if len(cols) > 2 else "",
                        "spec": cols[3] if len(cols) > 3 else "",
                        "state": cols[4] if len(cols) > 4 else "",
                    }
                )

    pw_top_res = run_cmd(["pw-top", "-b", "-n", "1"])
    pw_nodes = parse_pw_top_text(pw_top_res["stdout"]) if pw_top_res["ok"] else []
    tracked_patterns = (
        "omarchy_speaker_tuning",
        "p14_xover",
        "p14_all_speakers",
        "mtk_sdw",
        "chromium",
        "chrome",
    )
    tracked_baseline = [
        n
        for n in pw_nodes
        if any(pat in n["name"].lower() for pat in tracked_patterns)
    ]

    sink_names = {s["name"] for s in sinks}
    node_names = {n["name"] for n in pw_nodes}
    speaker_graph_present = {
        "omarchy_speaker_tuning": "omarchy_speaker_tuning" in sink_names
        or "omarchy_speaker_tuning" in node_names,
        "p14_xover": any("p14_xover" in n for n in node_names),
        "p14_all_speakers": any("p14_all_speakers" in n for n in node_names),
        "soundwire_speaker_sink": any(
            "mtk_sdw" in n and "speaker" in n.lower() for n in (sink_names | node_names)
        ),
    }

    tools = {
        cmd: shutil.which(cmd)
        for cmd in ("pactl", "parec", "pw-record", "pw-top", "pw-metadata")
    }

    clock_rate_ok = settings.get("clock.rate") == "48000" or (
        "48000Hz" in pactl_info.get("Default Sample Specification", "")
    )

    return {
        "available": pi_res["ok"] or meta_res["ok"],
        "clock_rate_48khz_ok": clock_rate_ok,
        "settings": settings,
        "pactl_info": pactl_info,
        "sinks": sinks,
        "speaker_graph_present": speaker_graph_present,
        "pw_top_baseline_tracked": tracked_baseline,
        "pw_top_node_count": len(pw_nodes),
        "tools": tools,
    }


def resolve_chromium_binary(launcher_path: str) -> tuple[str | None, str | None]:
    real_launcher = os.path.realpath(launcher_path) if os.path.exists(launcher_path) else None
    if not real_launcher or not os.path.isfile(real_launcher):
        return None, None
    try:
        with open(real_launcher, "rb") as fh:
            head = fh.read(4096)
    except OSError:
        return real_launcher, real_launcher

    if head.startswith(b"\x7fELF"):
        return real_launcher, real_launcher

    # Wrapper shell script: inspect exec target (e.g. exec /usr/lib/chromium/chromium ...)
    text = head.decode("utf-8", errors="replace")
    m = re.search(r"(?m)^\s*exec\s+([^\s\"']+|\"[^\"]+\"|'[^']+')", text)
    if m:
        target = m.group(1).strip("\"'")
        if os.path.exists(target):
            return real_launcher, os.path.realpath(target)
    if os.path.exists("/usr/lib/chromium/chromium"):
        return real_launcher, os.path.realpath("/usr/lib/chromium/chromium")
    return real_launcher, real_launcher


def inspect_chromium(chromium_bin: str) -> tuple[dict[str, Any], list[str]]:
    warnings: list[str] = []
    resolved_cmd = shutil.which(chromium_bin) if not os.path.isabs(chromium_bin) else chromium_bin
    launcher_path, binary_path = (
        resolve_chromium_binary(resolved_cmd) if resolved_cmd else (None, None)
    )
    launcher_sha = sha256_file(launcher_path) if launcher_path else None
    binary_sha = sha256_file(binary_path) if binary_path else None

    ver_str: str | None = None
    if resolved_cmd and os.path.exists(resolved_cmd):
        vres = run_cmd([resolved_cmd, "--version"], timeout=5.0)
        if vres["ok"]:
            ver_str = vres["stdout"].strip()

    # Scan running Chromium main/renderer processes via /proc/<pid>/exe
    running_instances: list[dict[str, Any]] = []
    stale_pids: list[int] = []
    seen_groups: dict[tuple[str, str | None], dict[str, Any]] = {}

    for entry in os.listdir("/proc"):
        if not entry.isdigit():
            continue
        pid = int(entry)
        try:
            comm = Path(f"/proc/{pid}/comm").read_text(encoding="utf-8", errors="replace").strip()
        except OSError:
            continue
        if "chrom" not in comm.lower():
            continue
        try:
            cmdline_raw = Path(f"/proc/{pid}/cmdline").read_bytes()
            args = [a.decode("utf-8", errors="replace") for a in cmdline_raw.split(b"\x00") if a]
        except OSError:
            args = []
        # Skip crashpad handlers and child zygotes/renderers when summarizing,
        # but always inspect browser main process (no --type= flag) and record exe state.
        is_browser_main = bool(args) and not any(a.startswith("--type=") for a in args)
        if "crashpad" in comm.lower() or (args and "crashpad" in args[0]):
            continue
        if not is_browser_main:
            continue

        exe_link = f"/proc/{pid}/exe"
        try:
            exe_target = os.readlink(exe_link)
        except OSError:
            exe_target = "<unreadable>"

        is_deleted = exe_target.endswith(" (deleted)")
        running_sha = sha256_file(exe_link)
        matches_disk_binary = (
            binary_sha is not None
            and running_sha is not None
            and running_sha == binary_sha
            and not is_deleted
        )
        matches_launcher = (
            launcher_sha is not None
            and running_sha is not None
            and running_sha == launcher_sha
            and not is_deleted
        )
        stale = is_deleted or (
            binary_sha is not None
            and running_sha is not None
            and not matches_disk_binary
            and not matches_launcher
        )

        rec = {
            "pid": pid,
            "comm": comm,
            "exe_target": exe_target,
            "exe_deleted": is_deleted,
            "exe_sha256": running_sha,
            "matches_installed_binary": matches_disk_binary,
            "stale_or_deleted": stale,
        }
        running_instances.append(rec)
        if stale:
            stale_pids.append(pid)
            warnings.append(
                f"WARN_STALE_RUNNING_CHROMIUM: PID {pid} executing '{exe_target}' "
                f"(sha256={running_sha or 'unreadable'} vs installed {binary_path} sha256={binary_sha})"
            )

        key = (exe_target, running_sha)
        if key not in seen_groups:
            seen_groups[key] = rec

    return (
        {
            "requested_bin": chromium_bin,
            "launcher_path": launcher_path,
            "launcher_sha256": launcher_sha,
            "resolved_binary_path": binary_path,
            "resolved_binary_sha256": binary_sha,
            "version": ver_str,
            "running_browser_processes": running_instances,
            "stale_running_pids": stale_pids,
            "stale_running_detected": len(stale_pids) > 0,
            "isolated_launch_note": (
                "Harness launches a fresh isolated temp profile from resolved_binary_path "
                "so stale already-running browser processes are never reused."
            ),
        },
        warnings,
    )


def inspect_artifacts(site_root: Path | None) -> dict[str, Any]:
    if not site_root or not site_root.is_dir():
        return {
            "site_root": str(site_root) if site_root else "",
            "exists": False,
            "bundle_digests": {},
            "audio_manifest_sha256": None,
            "ost_manifest_sha256": None,
            "asset_digests": {},
        }

    bundle_root = (
        site_root / "play"
        if (site_root / "play" / "audio" / "manifest.json").is_file()
        else site_root
    )
    bundle_files = [
        "index.html",
        "main.js",
        "audio.js",
        "webgl.js",
        "ui.js",
        "styles.css",
        "atlas.js",
        "selunecraft_mbt.mjs",
        "selunecraft_wasm_gc.wasm",
    ]
    bundle_digests: dict[str, str | None] = {}
    for rel in bundle_files:
        p = bundle_root / rel
        if p.is_file():
            bundle_digests[rel] = sha256_file(p)
    launcher_html = site_root / "selunecraft-launcher.html"
    if launcher_html.is_file():
        bundle_digests["selunecraft-launcher.html"] = sha256_file(launcher_html)

    audio_manifest_path = bundle_root / "audio" / "manifest.json"
    ost_manifest_path = bundle_root / "audio" / "ost" / "manifest.json"
    audio_manifest_sha = sha256_file(audio_manifest_path) if audio_manifest_path.is_file() else None
    ost_manifest_sha = sha256_file(ost_manifest_path) if ost_manifest_path.is_file() else None

    asset_digests: dict[str, dict[str, Any]] = {}
    manifest_checks: list[tuple[Path, Path]] = [
        (audio_manifest_path, bundle_root / "audio"),
        (ost_manifest_path, bundle_root / "audio" / "ost"),
    ]
    for mpath, base_dir in manifest_checks:
        if not mpath.is_file():
            continue
        try:
            mdata = json.loads(mpath.read_text(encoding="utf-8"))
        except (OSError, json.JSONDecodeError):
            continue
        cues = mdata.get("cues", {})
        if isinstance(cues, dict):
            for cue_id, info in cues.items():
                if not isinstance(info, dict):
                    continue
                fname = info.get("filename")
                if not fname:
                    continue
                fpath = base_dir / fname
                actual_sha = sha256_file(fpath) if fpath.is_file() else None
                actual_bytes = fpath.stat().st_size if fpath.is_file() else None
                expected_sha = info.get("sha256")
                asset_digests[cue_id] = {
                    "filename": str(fpath.relative_to(site_root)),
                    "sha256": actual_sha,
                    "bytes": actual_bytes,
                    "sample_rate_hz": info.get("sample_rate_hz"),
                    "matches_manifest": (
                        actual_sha == expected_sha if (actual_sha and expected_sha) else None
                    ),
                }

    # Verify strict static <meta http-equiv="Content-Security-Policy"> on play + launcher HTML (Fable L-4)
    static_meta_csp: dict[str, dict[str, Any]] = {}
    for label, html_path in (
        ("play_index_html", bundle_root / "index.html"),
        ("launcher_html", site_root / "selunecraft-launcher.html"),
    ):
        if not html_path.is_file():
            continue
        html_text = html_path.read_text(encoding="utf-8", errors="replace")
        m_csp = re.search(
            r'<meta\s+http-equiv="Content-Security-Policy"\s+content="([^"]+)"',
            html_text,
            flags=re.IGNORECASE,
        )
        policy = m_csp.group(1) if m_csp else None
        forbidden = ("'unsafe-inline'", "'unsafe-eval'", "'wasm-unsafe-eval'")
        has_forbidden = bool(policy and any(tok in policy for tok in forbidden))
        static_meta_csp[label] = {
            "present": policy is not None,
            "strict_no_unsafe_tokens": (policy is not None) and (not has_forbidden),
            "policy": policy,
        }

    # Hash production MoonBit sources, formal specs, and live harness files for receipt provenance
    game_dir = Path(__file__).resolve().parent.parent.parent
    provenance_paths = [
        "obligations.mars",
        "spec/SOL-NAV-AUDIO-MODELING-SPEC.md",
        "src/formal_kernels/audio_prove.mbt",
        "src/formal_kernels/camera_prove.mbt",
        "src/formal_kernels/nav_prove.mbt",
        "src/formal_kernels/ost_sfx_prove.mbt",
        "src/audio_kernel/mixer.mbt",
        "src/audio_kernel/ost_state.mbt",
        "src/browser/types.mbt",
        "src/render_math/camera.mbt",
        "src/physics/physics.mbt",
        "src/world/biomes.mbt",
        "src/world/world.mbt",
        "src/world/worldgen.mbt",
        "src/web/bridge.mbt",
        "src/web/browser_host.mbt",
        "src/web/save.mbt",
        "src/web/world_store_idb.mbt",
        "tests/live_harness/playtest_bot.mjs",
        "tests/live_harness/fault_suite.mjs",
        "tests/live_harness/test_kernel_bypass.mjs",
        "tests/live_harness/analyze_pcm.py",
        "tests/live_harness/verdict.py",
        "tests/live_harness/preflight_host.py",
        "tests/live_harness/pw_sink_capture.sh",
        "tests/live_harness/run_live_playtest.sh",
        "tests/live_harness/lib/cdp_driver.mjs",
        "tests/live_harness/lib/harness_hooks.mjs",
        "tests/live_harness/lib/sync_markers.mjs",
        "tests/live_harness/lib/fixtures_server.mjs",
    ]
    source_and_harness_digests: dict[str, str | None] = {}
    for rel in provenance_paths:
        fp = game_dir / rel
        if fp.is_file():
            source_and_harness_digests[f"games/selunecraft/{rel}"] = sha256_file(fp)
    spec_dir = game_dir / "spec"
    if spec_dir.is_dir():
        for qf in sorted(spec_dir.glob("*.qnt")):
            source_and_harness_digests[f"games/selunecraft/spec/{qf.name}"] = sha256_file(qf)

    return {
        "site_root": str(site_root),
        "exists": True,
        "bundle_digests": bundle_digests,
        "static_meta_csp": static_meta_csp,
        "audio_manifest_sha256": audio_manifest_sha,
        "ost_manifest_sha256": ost_manifest_sha,
        "asset_digests": asset_digests,
        "source_and_harness_digests": source_and_harness_digests,
    }


def inspect_git_and_tools(repo_hint: Path) -> dict[str, Any]:
    git_head: str | None = None
    git_dirty: bool | None = None
    gres = run_cmd(["git", "-C", str(repo_hint), "rev-parse", "HEAD"])
    if gres["ok"]:
        git_head = gres["stdout"].strip()
        sres = run_cmd(["git", "-C", str(repo_hint), "status", "--porcelain"])
        if sres["ok"]:
            git_dirty = bool(sres["stdout"].strip())

    def tool_ver(cmd: list[str]) -> str | None:
        r = run_cmd(cmd, timeout=3.0)
        if r["ok"]:
            first = (r["stdout"] or r["stderr"]).strip().splitlines()
            return first[0] if first else ""
        return None

    return {
        "git_head": git_head,
        "git_dirty": git_dirty,
        "tool_versions": {
            "python3": platform.python_version(),
            "node": tool_ver(["node", "--version"]),
            "bash": tool_ver(["bash", "--version"]),
            "pactl": tool_ver(["pactl", "--version"]),
            "pw_top": tool_ver(["pw-top", "--version"]),
            "chromium": tool_ver(["chromium", "--version"]),
        },
    }


def main(argv: list[str] | None = None) -> int:
    parser = argparse.ArgumentParser(
        description="Read-only host preflight inspector for SeluneCraft live harness."
    )
    parser.add_argument(
        "--chromium-bin",
        default=os.environ.get("CHROMIUM_BIN", "/usr/bin/chromium"),
        help="Path to Chromium launcher or binary (default: /usr/bin/chromium)",
    )
    parser.add_argument(
        "--site-root",
        default=None,
        help="Path to built SeluneCraft web bundle root (default: auto-detect games/selunecraft/web)",
    )
    parser.add_argument("--out", default=None, help="Optional output JSON file path")
    parser.add_argument(
        "--compact", action="store_true", help="Emit compact single-line JSON"
    )
    args = parser.parse_args(argv)

    script_dir = Path(__file__).resolve().parent
    default_site_root = script_dir.parent.parent / "web"
    site_root = Path(args.site_root).resolve() if args.site_root else default_site_root

    disk_mem = inspect_disk_and_memory()
    hypr, hypr_warnings = inspect_hyprland()
    touchpad_names = hypr.get("devices", {}).get("touchpads", []) if hypr.get("available") else []
    libinput = inspect_libinput_quirks(touchpad_names)
    pipewire = inspect_pipewire()
    chromium, chrom_warnings = inspect_chromium(args.chromium_bin)
    artifacts = inspect_artifacts(site_root)
    git_tools = inspect_git_and_tools(script_dir)

    all_warnings: list[str] = []
    if disk_mem["stop_flag_present"]:
        all_warnings.append(
            f"BLOCKER_DISK_STOP_FLAG: {disk_mem['stop_flag_path']} exists"
        )
    if disk_mem["btrfs"].get("available") and not disk_mem["btrfs"].get("ok", True):
        all_warnings.append("BLOCKER_BTRFS_LOW_SPACE: btrfs thresholds breached")
    all_warnings.extend(hypr_warnings)
    all_warnings.extend(chrom_warnings)

    session_type = os.environ.get("XDG_SESSION_TYPE") or (
        "wayland" if os.environ.get("WAYLAND_DISPLAY") else "unknown"
    )
    compositor = (
        f"hyprland-{hypr['version'].get('version', 'unknown')}"
        if hypr.get("available") and isinstance(hypr.get("version"), dict)
        else (os.environ.get("XDG_CURRENT_DESKTOP") or "unknown")
    )

    preflight_ok = not disk_mem["stop_flag_present"] and disk_mem["btrfs"].get("ok", True)

    report = {
        "schema": "selunecraft.live_harness.preflight.v1",
        "timestamp_utc": dt.datetime.now(dt.timezone.utc).strftime("%Y-%m-%dT%H:%M:%SZ"),
        "read_only": True,
        "preflight_ok": preflight_ok,
        "host": {
            "hostname": platform.node(),
            "kernel": platform.release(),
            "arch": platform.machine(),
            "xdg_session_type": session_type,
            "wayland_display": os.environ.get("WAYLAND_DISPLAY"),
            "display": os.environ.get("DISPLAY"),
            "xdg_current_desktop": os.environ.get("XDG_CURRENT_DESKTOP"),
            "hyprland_instance_signature_present": bool(
                os.environ.get("HYPRLAND_INSTANCE_SIGNATURE")
            ),
            "compositor": compositor,
        },
        "disk_safety": disk_mem,
        "hyprland": hypr,
        "libinput_quirks": libinput,
        "pipewire": pipewire,
        "chromium": chromium,
        "artifacts": artifacts,
        "git_head": git_tools["git_head"],
        "git_dirty": git_tools["git_dirty"],
        "tool_versions": git_tools["tool_versions"],
        "warnings": all_warnings,
    }

    encoded = json.dumps(report, indent=None if args.compact else 2, sort_keys=False)
    if args.out:
        out_path = Path(args.out)
        out_path.parent.mkdir(parents=True, exist_ok=True)
        out_path.write_text(encoded + "\n", encoding="utf-8")
    sys.stdout.write(encoded + "\n")
    return 0 if preflight_ok else 1


if __name__ == "__main__":
    raise SystemExit(main())
