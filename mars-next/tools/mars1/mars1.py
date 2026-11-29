#!/usr/bin/env python3
"""MARS 1.0 reference compiler (Python 3.11+, standard library)."""

import argparse
import json
import os
import re
import subprocess
import sys
import tempfile
from pathlib import Path

from checker import Check
from interop import apply_delta, differences, validate_graph
from lean_emit import emit, lean_check
from lexer import Diagnostic


def put(value, path=None):
    content = (
        value
        if isinstance(value, str)
        else json.dumps(value, ensure_ascii=False, indent=2)
    )
    content = content.rstrip("\n") + "\n"
    if path:
        dest = Path(path)
        with tempfile.NamedTemporaryFile(
            mode="w", encoding="utf-8", dir=dest.parent, delete=False
        ) as out:
            tmp = Path(out.name)
            try:
                out.write(content)
                out.flush()
                os.fsync(out.fileno())
                if dest.exists():
                    os.chmod(tmp, dest.stat().st_mode)
                os.replace(tmp, dest)
            finally:
                tmp.unlink(missing_ok=True)
    else:
        sys.stdout.write(content)


def exercise(check, options):
    from quint_exercise import exercise_quint

    adapters = {}
    for option in options:
        label, eq, path = option.partition("=")
        if not eq or not label or label in adapters or not Path(path).is_file():
            raise ValueError(
                "Adapter requires a unique NAME=PATH to a local executable."
            )
        adapters[label] = str(Path(path).resolve())
    models = [n for n in check.nodes.values() if n.row.kind == "quint"]
    refuted = {}
    report = {}
    replay = {}
    for n in check.nodes.values():
        if n.row.kind != "evidence" or not (
            n.row.one("refutes") or n.row.one("conforms")
        ):
            continue
        from quint_itf import replay_itf

        base = n.module.file.parent
        if v := n.row.one("refutes"):
            target = n.prefix + v[0]
            selected = {n.prefix + c for c in n.row.one("checks", []) if c != ","}
            matches = [
                (q, inv)
                for q in models
                for inv, row in q.row.fields.get("models", [])
                if q.prefix + row == target
                and (not selected or q.id + "." + inv in selected)
            ]
            if len(matches) != 1:
                n.fail(
                    "refutes",
                    "A counterexample must identify one mapped invariant.",
                    "refutes",
                )
            model, invariant = matches[0]
            trace = base / n.row.scalar("itf")
            replay[n.id] = [
                replay_itf(model.module.file.parent, model.row.fields, trace, invariant)
            ]
            refuted.setdefault(model.id, set()).add(invariant)
        if v := n.row.one("conforms"):
            model = check.nodes[n.prefix + v[0]]
            directory = (base / v[2]).resolve()
            traces = sorted(directory.glob("*.json"))
            if not traces or v[4] not in adapters:
                n.fail(
                    "conforms",
                    "Conformance needs ITF files and an authorized --adapter NAME=PATH.",
                    "conforms",
                )
            replay[n.id] = []
            for path in traces:
                measurement = replay_itf(
                    model.module.file.parent, model.row.fields, path
                )
                result = subprocess.run(
                    [adapters[v[4]], str(path)],
                    cwd=base,
                    stdin=subprocess.DEVNULL,
                    capture_output=True,
                    text=True,
                    timeout=240,
                    check=False,
                )
                if result.returncode:
                    n.fail(
                        "conforms",
                        "Conformance adapter rejected " + path.name,
                        "conforms",
                    )
                replay[n.id].append(measurement)
    report["exercise"] = {
        n.id: exercise_quint(n.module.file.parent, n.row.fields, refuted.get(n.id, ()))
        for n in models
    }
    if replay:
        report["replays"] = replay
    return report


def main(argv=None):
    parser = argparse.ArgumentParser(description=__doc__)
    cmds = parser.add_subparsers(dest="command", required=True)
    for cmd in (
        "check",
        "coverage",
        "status",
        "audit",
        "emit-graph",
        "emit-lean",
        "diff",
        "apply",
    ):
        p = cmds.add_parser(cmd)
        p.add_argument("file", type=Path)
        p.add_argument(
            "--fresh",
            action="store_true",
            help="Recompute artifact pins and verify named ordinary Lean bindings.",
        )
        p.add_argument("--format", choices=("json", "text"), default="text")
        p.add_argument("--json", action="store_true")
        p.add_argument("--gates", type=Path)
        if cmd == "check":
            p.add_argument(
                "--adapter",
                action="append",
                default=[],
                metavar="NAME=PATH",
                help="Authorize an executable for an opted-in conformance run.",
            )
            p.add_argument(
                "--exercise",
                action="store_true",
                help="Run Quint reachability and mutant checks.",
            )
        if cmd in ("status", "emit-graph", "coverage"):
            p.add_argument(
                "--audit",
                action="store_true",
                help="Execute the full Lean and Veil proof audit.",
            )
        if cmd in ("diff", "apply"):
            p.add_argument("other", type=Path)
        if cmd in ("emit-graph", "emit-lean", "apply", "diff"):
            p.add_argument("-o", "--output", type=Path)
    args = parser.parse_args(argv)
    json_mode = args.json or args.format == "json"
    cmd = args.command
    try:
        check = Check(args.file, args.fresh, gates=args.gates)
        if check.stale and cmd not in {"diff", "apply", "emit-graph", "status"}:
            raise DiagnosticList(check.stale)
        if cmd == "diff":
            new = Check(args.other, args.fresh)
            if new.stale:
                raise DiagnosticList(new.stale)
            put(differences(check.root, new.root), args.output)
        elif cmd == "apply":
            out = apply_delta(check.root, args.other)
            folded = Check(args.file, args.fresh, text=out)
            if folded.stale:
                raise DiagnosticList(folded.stale)
            lean_check(folded, False)
            put(out, args.output)
        elif cmd == "emit-lean":
            put(emit(check)[0], args.output)
        else:
            full = cmd == "audit" or getattr(args, "audit", False)
            log = lean_check(check, full, ordinary_audit=args.fresh)
            if cmd == "check":
                result = {"ok": True, "diagnostics": []}
                if args.exercise:
                    result.update(exercise(check, args.adapter))
                put(result if json_mode or args.exercise else f"OK {check.root.name}")
            elif cmd == "coverage":
                coverage = check.coverage()
                put(
                    coverage
                    if json_mode
                    else "\n".join(
                        f"{r['id']} {' '.join(r['rows']) or 'UNCOVERED'}"
                        for r in coverage
                    )
                )
                return int(any(not r["rows"] for r in coverage))
            elif cmd == "audit":
                put(log)
            elif cmd == "emit-graph":
                graph = check.graph()
                validate_graph(
                    graph,
                    Path(__file__).resolve().parents[2]
                    / "schemas"
                    / "mars-graph.v1.schema.json",
                )
                put(graph, args.output)
            else:
                put(check.status())
        return int(bool(check.stale) and cmd in {"emit-graph", "status"})
    except (
        Diagnostic,
        DiagnosticList,
        ValueError,
        OSError,
        KeyError,
        TypeError,
        IndexError,
        AttributeError,
        subprocess.TimeoutExpired,
    ) as exc:
        if isinstance(exc, DiagnosticList):
            records = exc.records
        elif isinstance(exc, Diagnostic):
            records = [exc.data]
        else:
            problem = Diagnostic(
                args.file,
                1,
                1,
                "verification",
                str(exc),
                hint="Inspect the failing artifact or generated Lean declaration.",
            )
            if isinstance(exc, ValueError) and "check" in locals():
                match = re.search(
                    r"MARS ([A-Za-z][A-Za-z0-9_.-]*)(?:[/ :]|$)", str(exc)
                )
                row = check.nodes.get(match[1]) if match else None
                if not row and (
                    where := re.search(r"MarsGenerated\.lean:(\d+):", str(exc))
                ):
                    generated = emit(check)[0].splitlines()[: int(where[1])]
                    labels = [
                        line.split()[-1].split("/")[0]
                        for line in generated
                        if line.startswith("-- MARS-ROW ")
                    ]
                    row = check.nodes.get(labels[-1]) if labels else None
                if row:
                    t = row.row.locations.get(
                        "proof", row.row.locations.get("THE", [[row.row.token]])
                    )[0][0]
                    problem = Diagnostic(
                        row.module.file, t.line, t.col, "fidelity", str(exc), row.id
                    )
            records = [problem.data]
        if json_mode:
            put({"ok": False, "diagnostics": records})
        else:
            for d in records:
                print(
                    f"{d['file']}:{d['line']}:{d['col']} {d['code']} [{d['block'] or '-'}] {d['message']} {d['hint']}",
                    file=sys.stderr,
                )
        return 1


class DiagnosticList(Exception):
    def __init__(self, records):
        self.records = records


if __name__ == "__main__":
    sys.exit(main())
