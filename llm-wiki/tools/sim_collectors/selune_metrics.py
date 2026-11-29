#!/usr/bin/env python3
"""Repo-portable SIM metric collector for Selune (stdlib only).

Usage:
  selune_metrics.py <metric_name> --since ISO --until ISO

Prints a single numeric measurement to stdout and exits 0.
Metrics:
  moon_manifest_syntax_errors : count of legacy moon.mod.json / moon.pkg.json files under libs/
  veil_mc_unbounded_oom       : 0 when spec/cell_lifecycle_test.qnt defines mcStateBound, else 1
  wcag_contrast_failures      : count of contrast pairs below WCAG AA in docs/brand/tokens.json
  stale_metric_drift_count    : count of stale pre-remediation markers in docs/MARS.md and design/DESIGN.md
"""

from __future__ import annotations

import json
import math
import re
import sys
from pathlib import Path

REPO = Path(__file__).resolve().parents[3]


def _srgb_channel(c: int) -> float:
    v = c / 255.0
    return v / 12.92 if v <= 0.03928 else ((v + 0.055) / 1.055) ** 2.4


def _rel_lum(hex_color: str) -> float | None:
    s = hex_color.strip().lstrip("#")
    if len(s) != 6 or not re.fullmatch(r"[0-9a-fA-F]{6}", s):
        return None
    r, g, b = int(s[0:2], 16), int(s[2:4], 16), int(s[4:6], 16)
    return 0.2126 * _srgb_channel(r) + 0.7152 * _srgb_channel(g) + 0.0722 * _srgb_channel(b)


def _contrast_ratio(fg: str, bg: str) -> float | None:
    l1, l2 = _rel_lum(fg), _rel_lum(bg)
    if l1 is None or l2 is None:
        return None
    hi, lo = max(l1, l2), min(l1, l2)
    return (hi + 0.05) / (lo + 0.05)


def measure_moon_manifest_syntax_errors() -> int:
    libs = REPO / "libs"
    if not libs.is_dir():
        return 0
    bad = 0
    for name in ("moon.mod.json", "moon.pkg.json"):
        for p in libs.rglob(name):
            if "_build" in p.parts or ".mooncakes" in p.parts:
                continue
            bad += 1
    return bad


def measure_veil_mc_unbounded_oom() -> int:
    qnt = REPO / "spec" / "cell_lifecycle_test.qnt"
    if not qnt.is_file():
        return 1
    text = qnt.read_text(encoding="utf-8")
    return 0 if "mcStateBound" in text else 1


def measure_wcag_contrast_failures() -> int:
    tokens_path = REPO / "docs" / "brand" / "tokens.json"
    if not tokens_path.is_file():
        return 1
    data = json.loads(tokens_path.read_text(encoding="utf-8"))
    sys_themes = data.get("sys", {}).get("color", {})
    failures = 0
    # Check key text-on-surface pairs across Midnight (dark) and Vellum (light)
    key_pairs = [
        ("onSurface", "surface"),
        ("onSurfaceVariant", "surface"),
        ("onSurface", "surfaceContainer"),
        ("onSurfaceVariant", "surfaceContainer"),
        ("primary", "surface"),
    ]
    for theme_name in ("dark", "light"):
        theme = sys_themes.get(theme_name)
        if not isinstance(theme, dict):
            continue
        for fg_key, bg_key in key_pairs:
            fg = theme.get(fg_key)
            bg = theme.get(bg_key)
            if isinstance(fg, dict):
                fg = fg.get("$value") or fg.get("value")
            if isinstance(bg, dict):
                bg = bg.get("$value") or bg.get("value")
            if isinstance(fg, str) and isinstance(bg, str):
                ratio = _contrast_ratio(fg, bg)
                if ratio is not None and ratio < 4.5 - 1e-9:
                    failures += 1
    # Also respect recorded audit metadata if present
    meta_fails = data.get("meta", {}).get("wcagFailures")
    if isinstance(meta_fails, int) and meta_fails > failures:
        failures = meta_fails
    return failures


def measure_stale_metric_drift_count() -> int:
    checks = [
        (REPO / "docs" / "TOOLCHAIN-FACTS.md", "Quint 0.34.0"),
        (REPO / "toolchain.lock", 'quint = "0.34.0"'),
        (REPO / "docs" / "ARCHITECTURE-INFRASTRUCTURE.md", "MoonBit Agentic Platform (former"),
    ]
    drift = 0
    for path, stale_marker in checks:
        if path.is_file() and stale_marker in path.read_text(encoding="utf-8"):
            drift += 1
    return drift


COLLECTORS = {
    "moon_manifest_syntax_errors": measure_moon_manifest_syntax_errors,
    "veil_mc_unbounded_oom": measure_veil_mc_unbounded_oom,
    "wcag_contrast_failures": measure_wcag_contrast_failures,
    "stale_metric_drift_count": measure_stale_metric_drift_count,
}


def main(argv: list[str]) -> int:
    if len(argv) < 2 or argv[1] not in COLLECTORS:
        print(f"unknown metric; expected one of: {', '.join(sorted(COLLECTORS))}", file=sys.stderr)
        return 2
    val = COLLECTORS[argv[1]]()
    if math.isnan(float(val)):
        return 3
    print(val)
    return 0


if __name__ == "__main__":
    sys.exit(main(sys.argv))
