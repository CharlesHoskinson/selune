#!/usr/bin/env python3
"""
Thin SARIF 2.1.0 bridge for the MoonBit Agentic Platform Editor/IDE Plugin.

Converts agentic evidence records (moonbit-evidence/1) and optional compiler diagnostics
into a valid SARIF 2.1.0 log for VS Code SARIF Viewer, Neovim, and CI Code Scanning.
"""

from __future__ import annotations

import argparse
import json
import sys
from pathlib import Path
from typing import Any

SARIF_SCHEMA = "https://json.schemastore.org/sarif-2.1.0.json"

# Exact Sec 8 10-value vocabulary -> SARIF level mapping (never upgrades non-pass to pass)
STATUS_TO_SARIF_LEVEL = {
    "proved": "note",
    "passed": "note",
    "failed": "error",
    "disproved": "error",
    "counterexample": "error",
    "timeout": "warning",
    "unknown": "warning",
    "unsupported": "warning",
    "cancelled": "warning",
    "tool-error": "error",
}


def evidence_to_sarif(
    records: list[dict[str, Any]],
    diagnostics: list[dict[str, Any]] | None = None,
    tool_version: str = "1.0.0",
) -> dict[str, Any]:
    rules_map: dict[str, dict[str, Any]] = {}
    results: list[dict[str, Any]] = []

    for rec in records:
        result_status = str(rec.get("result", "unknown"))
        level = STATUS_TO_SARIF_LEVEL.get(result_status, "warning")
        claim = rec.get("claim", {}) if isinstance(rec.get("claim"), dict) else {}
        subject = rec.get("subject", {}) if isinstance(rec.get("subject"), dict) else {}
        obligation = str(claim.get("obligation", "agentic.validation"))
        rule_id = f"agentic/{obligation}"

        if rule_id not in rules_map:
            rules_map[rule_id] = {
                "id": rule_id,
                "name": obligation,
                "shortDescription": {"text": f"MoonBit Agentic Platform obligation: {obligation}"},
                "properties": {"precision": "high", "provenance": "formal_evidence"},
            }

        # Emit SARIF result for non-passing records (or include note when --include-passing)
        uri = str(rec.get("file", subject.get("file", "moon.mod.json")))
        line = int(rec.get("line", 1))
        col = int(rec.get("column", 1))

        results.append(
            {
                "ruleId": rule_id,
                "level": level,
                "message": {
                    "text": (
                        f"[{result_status}] obligation={obligation} "
                        f"evidence={rec.get('evidence_id', 'unknown')} "
                        f"closure={subject.get('closure_digest', 'unknown')}"
                    )
                },
                "locations": [
                    {
                        "physicalLocation": {
                            "artifactLocation": {"uri": uri},
                            "region": {"startLine": max(1, line), "startColumn": max(1, col)},
                        }
                    }
                ],
                "properties": {
                    "evidence_id": rec.get("evidence_id"),
                    "result": result_status,
                    "method": rec.get("method"),
                    "toolchain_digest": rec.get("toolchain_digest"),
                    "closure_digest": subject.get("closure_digest"),
                },
            }
        )

    for diag in diagnostics or []:
        rule_id = str(diag.get("code", "moon/diagnostic"))
        if rule_id not in rules_map:
            rules_map[rule_id] = {
                "id": rule_id,
                "shortDescription": {"text": f"MoonBit compiler diagnostic {rule_id}"},
                "properties": {"provenance": "compiler_resolved"},
            }
        sev = str(diag.get("severity", "error")).lower()
        level = "error" if sev == "error" else ("warning" if sev == "warning" else "note")
        results.append(
            {
                "ruleId": rule_id,
                "level": level,
                "message": {"text": str(diag.get("message", ""))},
                "locations": [
                    {
                        "physicalLocation": {
                            "artifactLocation": {"uri": str(diag.get("file", "moon.mod.json"))},
                            "region": {
                                "startLine": max(1, int(diag.get("line", 1))),
                                "startColumn": max(1, int(diag.get("column", 1))),
                            },
                        }
                    }
                ],
            }
        )

    return {
        "$schema": SARIF_SCHEMA,
        "version": "2.1.0",
        "runs": [
            {
                "tool": {
                    "driver": {
                        "name": "moonbit-agentic-platform",
                        "version": tool_version,
                        "informationUri": "https://github.com/moonbitlang/moonbit-agent-guide",
                        "rules": [rules_map[k] for k in sorted(rules_map)],
                    }
                },
                "results": results,
            }
        ],
    }


def main(argv: list[str] | None = None) -> int:
    parser = argparse.ArgumentParser(description="Export MoonBit Agentic evidence to SARIF 2.1.0")
    parser.add_argument("--input", help="Path to evidence JSON (array or {records: [...]}); reads stdin if omitted")
    parser.add_argument("--repo", help="Optional repo path to locate .agentic/evidence.json automatically")
    parser.add_argument("--out", help="Write SARIF JSON to this path (stdout if omitted)")
    args = parser.parse_args(argv)

    raw_data: Any = []
    if args.input:
        raw_data = json.loads(Path(args.input).read_text(encoding="utf-8"))
    elif args.repo:
        ev_file = Path(args.repo) / ".agentic" / "evidence.json"
        if ev_file.exists():
            raw_data = json.loads(ev_file.read_text(encoding="utf-8"))
    elif not sys.stdin.isatty():
        text = sys.stdin.read().strip()
        if text:
            raw_data = json.loads(text)

    if isinstance(raw_data, dict):
        records = raw_data.get("records", raw_data.get("evidence", []))
        diagnostics = raw_data.get("diagnostics", [])
    elif isinstance(raw_data, list):
        records = raw_data
        diagnostics = []
    else:
        records, diagnostics = [], []

    sarif = evidence_to_sarif(records, diagnostics)
    rendered = json.dumps(sarif, indent=2, sort_keys=True) + "\n"
    if args.out:
        out_path = Path(args.out)
        out_path.parent.mkdir(parents=True, exist_ok=True)
        out_path.write_text(rendered, encoding="utf-8")
    else:
        sys.stdout.write(rendered)
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
