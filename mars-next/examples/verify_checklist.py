#!/usr/bin/env python3
"""Exercise the Section 5 acceptance checklist against a declarative project fixture."""
from __future__ import annotations

import argparse
import hashlib
import json
import os
import re
import shlex
import shutil
import subprocess
import sys
import tempfile
import tomllib
import uuid
from datetime import UTC, datetime
from pathlib import Path

HERE = Path(__file__).resolve().parent
CAP = ["systemd-run", "--user", "--scope", "-p", "MemoryMax=12G", "-p", "MemorySwapMax=2G", "--"]
LEAN = ["lean", "+leanprover/lean4:v4.35.0", "-DwarningAsError=true"]


def require(condition, message):
    if not condition:
        raise ValueError(message)


def digest(text):
    return "sha256-ears-utf8-v1:" + hashlib.sha256(
        b"drwatt:requirement-statement:v1\0" + text.encode("utf-8")
    ).hexdigest()


def replace_once(path, old, new):
    data = path.read_text()
    require(data.count(old) == 1, f"{path}: expected one occurrence of {old!r}")
    path.write_text(data.replace(old, new, 1))


class Checklist:
    def __init__(self, config, compiler, drwatt, scratch):
        self.project = config.resolve().parent
        self.cfg = tomllib.loads(config.read_text())
        self.compiler = [sys.executable, "-B", str(compiler.resolve())]
        self.drwatt = str(drwatt)
        self.scratch = scratch
        self.report = []
        self.count = 0
        self.started = datetime.now(UTC).isoformat(timespec="seconds")
        self.graph = {}
        self.reqs = []
        self.module = self.cfg["module"]
        self.manifest = self.cfg["manifest"]

    def run(self, args, *, base=None, succeeds=True, output=None, capped=True):
        cwd = base or self.project
        argv = [*(CAP if capped else []), *map(str, args)]
        cmd = shlex.join(argv)
        if output:
            cmd += " > " + shlex.quote(str(output))
        self.report += [f"\n```console\n$ cd {shlex.quote(str(cwd))}\n$ {cmd}"]
        # A real file avoids truncated JSON from CLI tools with asynchronous stdout.
        with tempfile.TemporaryFile() as tmp:
            dest = output.open("wb") if output else tmp
            try:
                proc = subprocess.run(argv, cwd=cwd, stdout=dest, stderr=subprocess.PIPE,
                                      stdin=subprocess.DEVNULL, timeout=300, check=False)
            finally:
                if output:
                    dest.close()
            tmp.seek(0)
            stdout = tmp.read().decode("utf-8")
        stderr = proc.stderr.decode("utf-8")
        self.report.extend([stdout.rstrip(), stderr.rstrip(), f"[exit {proc.returncode}]\n```"])
        require((proc.returncode == 0) == succeeds,
                f"Expected {'success' if succeeds else 'failure'} for {cmd}. Exit {proc.returncode}. {stdout[-300:]} {stderr[-300:]}")
        return stdout, stderr

    def mars(self, command, *opts, base=None, **kwargs):
        return self.run([*self.compiler, command, self.module, *opts], base=base, **kwargs)

    def copy(self, name):
        return Path(shutil.copytree(self.project, self.scratch / name))

    def mutation(self, key):
        cfg = self.cfg[key]
        temp = self.copy(key)
        file = temp / cfg["file"]
        old_hash = hashlib.sha256(file.read_bytes()).hexdigest()
        replace_once(file, cfg["before"], cfg["after"])
        self.report.append(f"\nIn `{cfg['file']}`, replace the following text once.\n\n```text\n{cfg['before']}\n```\n\nwith\n\n```text\n{cfg['after']}\n```")
        if file != temp / self.module:
            new_hash = hashlib.sha256(file.read_bytes()).hexdigest()
            replace_once(temp / self.module, old_hash, new_hash)
            self.report.append(f"\nUpdate the input pin to `{new_hash}`.")
        return temp

    def diagnostics(self, base, code, row=None):
        out, _ = self.mars("check", "--fresh", "--format", "json", base=base, succeeds=False)
        result = json.loads(out)
        require(result["ok"] is False and any(
            item["code"] == code and item["severity"] == "error" and
            (row is None or item.get("block") in (row, self.graph["module"] + "." + row))
            for item in result["diagnostics"]
        ), f"Missing diagnostic {code!r} for {row!r}")

    def ears(self):
        self.run([self.drwatt, "--root", ".", "validate"], capped=False)
        self.run([self.drwatt, "--root", ".", "ears", "--strict"], capped=False)
        self.reqs = json.loads((self.project / self.manifest).read_text())["requirements"]
        require(len(self.reqs) == len({r["uid"] for r in self.reqs}) == 10,
                "Expected ten distinct requirement UIDs")
        for r in self.reqs:
            uid = uuid.UUID(r["uid"])
            require(uid.version == 4 and str(uid) == r["uid"] and r["statement_digest"] == digest(r["statement"]),
                    f"Incorrect DrWatt identity for {r['id']}")

    def model(self):
        graph_file = self.scratch / "graph.json"
        self.mars("emit-graph", output=graph_file)
        self.graph = json.loads(graph_file.read_text())
        graph_hash = hashlib.sha256(graph_file.read_bytes()).hexdigest()
        self.report.append(f"\nResolved graph SHA-256: `{graph_hash}`.")
        [model] = [row for row in self.graph["rows"] if row["kind"] == "quint"]
        self.fields = model["fields"]
        self.main = self.fields["main"][0][0]
        self.source = self.fields["file"][0][0]
        self.checks = [x for x in self.fields["checks"][0] if x != ","]
        [aggregate, _, *components] = self.fields["conjunction"][0]
        self.components = [x for x in components if x != ","]
        require(len(set(self.components)) == 3 and set(self.components + [aggregate]) == set(self.checks),
                "Expected three component invariants and their named conjunction")
        require(len(self.fields["mutant"]) == 2, "Expected exactly two mutants")
        self.run(["quint", "typecheck", self.source])
        args = ["--backend", "veil", "--main", self.main]
        self.run(["quint", "verify", self.source, *args, "--invariants", *self.checks])
        witness = self.fields["witness"][0][0]
        out, _ = self.run(["quint", "verify", self.source, *args, "--no-invariant", "--observation", witness])
        require("[observed] Observed " + witness in out, f"Missing reachable witness {witness}")
        for mutant in self.fields["mutant"]:
            label, _, path, _, pin, _, _, *expected = mutant
            require(hashlib.sha256((self.project / path).read_bytes()).hexdigest() == pin, f"Stale mutant {label}")
            require(set(expected) - {","} <= set(self.checks), "Unexpected mutant target")
            for name in self.checks:
                holds = name not in expected
                out, err = self.run(["quint", "verify", path, *args, "--invariants", name], succeeds=holds)
                verdict = "[ok] No violation found" if holds else "[violation] Found an issue"
                require(verdict in out + err, f"Missing {verdict} for {label} × {name}")

    def coverage(self):
        self.mars("check", "--fresh")
        self.mars("coverage", "--format", "json")
        covers = {(c["uid"], c["digest"]) for r in self.graph["rows"] for c in r["covers"]}
        require(covers == {(r["uid"], r["statement_digest"]) for r in self.reqs}, "Coverage identity mismatch")
        require(len(self.fields["models"]) == len(self.checks), "Incomplete invariant mapping")
        require({r[0] for r in self.fields["models"]} == set(self.checks), "Unmapped invariant")
        rows = {r["local_id"]:r for r in self.graph["rows"]}
        for inv, row in self.fields["models"]:
            proof = rows[row]["fields"]["proof"][0]
            require(rows[row]["scope"] == "model" and proof[0] == "veil" and proof[-1] == inv,
                    f"Missing scoped proof for {inv}")
        for field in ("file", "ir", "proofs"):
            path, _, pin = self.fields[field][0]
            require(hashlib.sha256((self.project / path).read_bytes()).hexdigest() == pin, f"Stale {field}")

    def proofs(self):
        path = self.fields["proofs"][0][0]
        out, _ = self.run(["quint", "verify", self.source, "--backend", "veil", "--main", self.main,
                           "--proofs", path, "--invariants", *self.checks])
        for name in self.checks:
            require(f"✓ {name} is proved" in out, f"Missing audited proof of {name}")

    def stale(self):
        temp = self.copy("stale-source")
        path = temp / self.manifest
        data = json.loads(path.read_text())
        [req] = [r for r in data["requirements"] if r["id"] == self.cfg["changed_requirement"]]
        new = self.cfg["new_statement"]
        require(new != req["statement"], "Source mutation must change the EARS sentence")
        self.report.append(f"\nReplace {req['id']} with “{new}” and recompute its DrWatt digest.")
        req.update(statement=new, statement_digest=digest(new))
        path.write_text(json.dumps(data, indent=2) + "\n")
        self.run([self.drwatt, "--root", ".", "validate"], base=temp, capped=False)
        owners = {row["id"] for row in self.graph["rows"]
                  if any(cover["uid"] == req["uid"] for cover in row["covers"])}
        require(bool(owners), "Edited statement must have at least one covering row")
        for row in owners:
            self.diagnostics(temp, "stale-source", row)
        output = self.scratch / "stale-graph.json"
        self.mars("emit-graph", base=temp, output=output, succeeds=False)
        graph = json.loads(output.read_text())
        marked = {row["id"] for row in graph["rows"] if row["status"] == "stale-source"}
        require(marked == owners, "The graph must mark exactly the covering rows stale")
        self.report.append("\nRows marked stale: " + ", ".join(sorted(marked)) + ".")

    def drop(self):
        temp = self.mutation("remove_premise")
        cfg = self.cfg["remove_premise"]
        out, err = self.run([*LEAN, cfg["file"]], base=temp, succeeds=False)
        require(cfg["lean_failure"] in out + err, "Removed premise failed for an unrelated reason")
        temp = self.mutation("drop_certificate")
        cfg = self.cfg["drop_certificate"]
        self.run([*LEAN, cfg["file"]], base=temp)
        out, err = self.mars("audit", base=temp, succeeds=False)
        require(cfg["name"] in out + err and re.search(r"mismatch|wrong type|different type", out + err, re.IGNORECASE),
                "Audit must reject the well-typed, insufficient drop certificate")

    def closed(self):
        self.diagnostics(self.mutation("closed_prop"), "closed-prop", self.cfg["closed_prop"]["row"])

    def fidelity(self):
        temp = self.mutation("weaken_where")
        out, err = self.mars("audit", base=temp, succeeds=False)
        require(self.cfg["weaken_where"]["row"] in out + err and re.search(
            r"fidelity|mismatch|wrong type|different type|weakened", out + err, re.IGNORECASE
        ), "Audit must identify weakened fidelity or reject the row's new proof type")

    def partial(self):
        self.mars("emit-lean", "-o", str(self.scratch / "Obligations.lean"))
        out, err = self.mars("audit")
        owed = self.cfg["owed"]
        require(len(set(owed)) == 3, "Expected three distinct owed rows")
        lines = [line for line in (out + err).splitlines() if re.match(r"^\s*OWED\s", line)]
        require(len(lines) == len(owed) and all(any(name in line for line in lines) for name in owed),
                f"Expected three typed OWED entries. Got {lines}")
        require(all(":" in line for line in lines), "OWED entries must print their Lean types")
        out, _ = self.mars("status", "--json", "--audit")
        status = json.loads(out)
        require(status["release_ready"] is False and set(status["blockers"]) == set(owed),
                "Only the three owed MUST rows should block release")
        totals = status["counts"]["MUST"]
        require(totals["model"]["model-proved"] == len(self.checks) and
                totals["implementation"]["owed"] == len(owed) and
                totals["implementation"].get("implementation-proved", 0) >= 1,
                "Audited scope counts disagree with the model and implementation obligations")

    def portability(self):
        copy = self.copy("fresh-project")
        scripts = sorted(str(p.relative_to(copy)) for p in copy.rglob("*.py"))
        require(not scripts, f"Project contains Python glue: {scripts}")
        replace_once(copy / self.module, "module " + self.graph["module"] + " version ",
                     "module IndependentProject version ")
        self.mars("check", "--fresh", base=copy)
        self.mars("coverage", "--format", "json", base=copy)
        self.report.append("\nThe renamed project passed with its original Quint, Lean and DrWatt files.")

    def execute(self):
        steps = [
            ("Validate ten DrWatt identities", self.ears),
            ("Explore the model, witness and two mutants", self.model),
            ("Resolve the graph and cover every source statement", self.coverage),
            ("Audit the inductive model proofs", self.proofs),
            ("Edit one source statement", self.stale),
            ("Remove a premise and weaken its drop certificate", self.drop),
            ("Substitute a closed conclusion", self.closed),
            ("Weaken a WHERE premise", self.fidelity),
            ("Audit a partial module with three typed obligations", self.partial),
            ("Run from a renamed project with no Python glue", self.portability),
        ]
        for i, (title, fn) in enumerate(steps, 1):
            print(f"[{i}/10] {title}", flush=True)
            self.report.append(f"\n## {i}. {title}\n")
            fn()
            self.count += 1


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("case", type=Path, nargs="?", help="Path to a checklist TOML fixture.")
    parser.add_argument("--compiler", type=Path, default=HERE.parent / "tools/mars1/mars1.py")
    parser.add_argument("--drwatt", default=os.environ.get("DRWATT") or shutil.which("drwatt") or
                        str(Path.home() / "software-factory/tools/drwatt/drwatt"))
    parser.add_argument("--report", type=Path, help="Write the Markdown command transcript.")
    args = parser.parse_args()
    case = args.case
    if case is None:
        [case] = sorted(HERE.glob("*/checklist.toml"))
    with tempfile.TemporaryDirectory(prefix="mars-checklist-") as tmp:
        run = Checklist(case, args.compiler, args.drwatt, Path(tmp))
        try:
            run.execute()
        except (ValueError, KeyError, OSError, subprocess.SubprocessError) as ex:
            print(f"FAIL: {ex}", file=sys.stderr)
            run.report.append(f"\nFailed: {ex}")
        summary = f"{run.count}/10 checklist steps passed."
        print(summary)
        if args.report:
            command = shlex.join([sys.executable, "-B", str(Path(__file__).resolve()), str(case.resolve()),
                                  "--report", str(args.report.resolve())])
            metadata = f"Run started at {run.started}."
            if run.count == 10:
                metadata += (f" The graph covers {len(run.reqs)} source identities. "
                             f"Veil verifies {len(run.components)} invariants and their conjunction. "
                             f"The audit leaves {len(run.cfg['owed'])} implementation obligations open."
                             if run.cfg.get("owed") else "")
            args.report.write_text("# MARS project checklist verification\n\n" + summary + " " + metadata +
                                   "\n\nReproduce the fixture, scratch mutations and transcript with the command below.\n\n```bash\n" +
                                   command + "\n```\n\nThe transcript lists stdout followed by stderr. Each scratch copy is removed after the run.\n" +
                                   "\n".join(line for line in run.report if line) + "\n")
        return 0 if run.count == 10 else 1


if __name__ == "__main__":
    raise SystemExit(main())
