"""Audit a selected declaration against the independent Veil obligation for a pinned IR."""

from __future__ import annotations

import hashlib
import json
import os
import re
import shutil
import subprocess
import tempfile
from pathlib import Path

from quint_bind import _artifact, _one, verify_quint

# Use the installed Quint backend's own module and import resolver. In particular,
# the proof is reopened over our compiled IR, even if its original quint_module
# directive named a different file. No theorem is selected by a filename search.
_GENERATE = """
const fs = require("node:fs");
const path = require("node:path");
const [lib, requestFile] = process.argv.slice(1);
const crypto = require("node:crypto");
const {proofSources} = require(path.join(lib, "veilProofs.js"));
const {moduleSource} = require(path.join(lib, "veil.js"));
const r = JSON.parse(fs.readFileSync(requestFile, "utf8"));
const text = file => fs.readFileSync(file, "utf8");
const sources = proofSources({text:text(r.proofs), path:r.proofs}, name => {
  const file = path.join(path.dirname(r.proofs), ...name.split(".")) + ".lean";
  if (!fs.existsSync(file)) return undefined;
  const bytes = fs.readFileSync(file);
  const actual = crypto.createHash("sha256").update(bytes).digest("hex");
  if (r.imports[fs.realpathSync(file)] !== actual)
    throw new Error("unbound or stale local proof import: " + name);
  return {text:bytes.toString("utf8"),path:file};
}, r.main, r.checks, []);
if (sources.isLeft()) throw new Error(sources.value);
const {entry, options, modules} = sources.value;
const helper = name => modules.has(name) ? "MarsHelpers." + name : undefined;
const files = {};
function generate(name, checked) {
  const deps = [];
  const source = checked.source("MarsQuintSpec", i => {
    const h = helper(i);
    if (h) deps.push(h);
    return h;
  });
  files[name] = {source, deps};
}
for (const [name, file] of modules) generate(helper(name),file.checked);
generate("MarsQuintProof", entry);
files.MarsQuintSpec = {source:moduleSource("model.json",r.main,options,[]), deps:[]};
process.stdout.write(JSON.stringify(files));
"""


def _run(cmd, cwd, env=None):
    try:
        result = subprocess.run(
            cmd,
            check=False,
            cwd=cwd,
            env=env,
            stdin=subprocess.DEVNULL,
            capture_output=True,
            text=True,
            timeout=420,
        )
    except (OSError, subprocess.TimeoutExpired) as exc:
        raise ValueError(f"{cmd[0]} unavailable: {exc}") from exc
    if result.returncode:
        detail = (result.stderr + "\n" + result.stdout).strip()
        raise ValueError(f"{cmd[0]} exited {result.returncode}: {detail[-80000:]}")
    return result.stdout


def verify_veil(
    base,
    fields,
    bindings,
    *,
    allowances=None,
    denials=None,
    audit_source=None,
    pinned_imports=None,
):
    """Return checked row IDs. Optional allowances use the MarsAudit manifest vocabulary."""
    if not bindings:
        return []
    base = Path(base).resolve()
    checked = verify_quint(base, fields, fresh=True)
    ir, digest = _artifact(base, fields, "ir")
    proofs, _ = _artifact(base, fields, "proofs")
    if digest != checked["ir_hash"]:
        raise ValueError("stale model IR")
    main = _one(fields, "main")
    checks = list(checked["invariants"])
    for row, decl, invariant in bindings:
        if invariant not in checks or not re.fullmatch(r"[\w'.]+", decl):
            raise ValueError(f"{row}: invalid invariant or declaration binding")
    audit = (
        Path(audit_source)
        if audit_source
        else Path(__file__).resolve().parents[2] / "lean" / "MarsAudit.lean"
    )
    if not audit.is_file():
        raise ValueError("MarsAudit.lean is missing")
    executable = shutil.which("quint")
    if not executable:
        raise ValueError("Quint is missing")
    lib = Path(executable).resolve().parent
    if not (lib / "veilProofs.js").is_file():
        # Standard npm shims can point at a launcher instead of the installed CLI.
        npm = Path(_run(["npm", "root", "-g"], base).strip())
        lib = npm / "@informalsystems" / "quint" / "dist" / "src"
    status = _run(["quint", "veil", "status"], base).strip().splitlines()
    ready = [line[6:].strip() for line in status if line.startswith("ready ")]
    if len(ready) != 1:
        raise ValueError("Quint Veil workspace is unavailable; run quint veil install")
    workspace = Path(ready[0]).resolve()
    with tempfile.TemporaryDirectory(prefix="mars-veil-") as temporary:
        work = Path(temporary)
        request = {
            "proofs": str(proofs),
            "main": main,
            "checks": checks,
            "imports": {
                str(Path(p).resolve()): h for p, h in (pinned_imports or {}).items()
            },
        }
        (work / "request.json").write_text(json.dumps(request), encoding="utf-8")
        files = json.loads(
            _run(["node", "-e", _GENERATE, str(lib), "request.json"], work)
        )
        raw = ir.read_bytes()
        if hashlib.sha256(raw).hexdigest() != digest:
            raise ValueError("model IR changed during audit")
        (work / "model.json").write_bytes(raw)
        # The expected types see only the clean spec. The native auditor imports
        # the two compiled environments and looks up each explicitly named term.
        expectations = ["module", "public import MarsQuintSpec", f"veil module {main}"]
        entries = []
        for index, (row, decl, inv) in enumerate(bindings):
            expected = f"mars_expected_{index}"
            expectations.append(f"public def {expected} : Prop := holds% {inv}")
            entries.append(
                {
                    "row": row,
                    "status": "bound",
                    "actual": decl,
                    "expected": f"{main}.{expected}",
                    "allow": (allowances or {}).get(row, []),
                    "deny": (denials or {}).get(row, []),
                }
            )
        expectations.append(f"end {main}")
        files["MarsQuintExpected"] = {
            "source": "\n".join(expectations) + "\n",
            "deps": [],
        }
        (work / "audit.json").write_text(json.dumps(entries), encoding="utf-8")
        env = os.environ.copy()
        env["LEAN_PATH"] = os.pathsep.join(
            filter(None, (str(work), env.get("LEAN_PATH")))
        )
        lean = ["lake", "env", "lean", "-DwarningAsError=true", "--root", str(work)]
        done, visiting = set(), set()

        def build(name):
            if name in done:
                return
            if name in visiting:
                raise ValueError(f"cyclic Lean import at {name}")
            visiting.add(name)
            record = files[name]
            for dep in record["deps"]:
                build(dep)
            file = work.joinpath(*name.split(".")).with_suffix(".lean")
            file.parent.mkdir(parents=True, exist_ok=True)
            file.write_text(record["source"], encoding="utf-8")
            _run(
                [*lean, "-o", str(file.with_suffix(".olean")), str(file)],
                workspace,
                env,
            )
            visiting.remove(name)
            done.add(name)

        for name in ("MarsQuintSpec", "MarsQuintProof", "MarsQuintExpected"):
            build(name)
        _run(
            [
                "lake",
                "env",
                "lean",
                "-DwarningAsError=true",
                "--run",
                str(audit),
                "MarsQuintProof",
                "MarsQuintExpected",
                str(work / "audit.json"),
            ],
            workspace,
            env,
        )
    return [row for row, _, _ in bindings]


def prepare_models(base, fields, work, module_name, bindings=None):
    """Export clean model types for typed USES in a separate refinement file.

    The caller owns work and places it on LEAN_PATH for every Lean invocation.
    """
    base, work = Path(base).resolve(), Path(work).resolve()
    if not re.fullmatch(r"[A-Za-z][A-Za-z0-9_]*", module_name):
        raise ValueError("invalid generated Lean module name")
    checked = verify_quint(base, fields, fresh=True)
    main = checked["main"]
    checks = list(checked["invariants"])
    ir, digest = _artifact(base, fields, "ir")
    if checked["ir_hash"] != digest:
        raise ValueError("stale model IR")
    status = _run(["quint", "veil", "status"], base).strip().splitlines()
    paths = [line[6:].strip() for line in status if line.startswith("ready ")]
    if len(paths) != 1:
        raise ValueError("Quint Veil workspace is unavailable")
    workspace = Path(paths[0]).resolve()
    work.mkdir(parents=True, exist_ok=True)
    # Give the embedded specification the same invariant selection and module
    # name as the proof obligation. Both may later be imported by a refinement.
    model_json = work / (module_name + ".json")
    raw = ir.read_bytes()
    if hashlib.sha256(raw).hexdigest() != digest:
        raise ValueError("model IR changed during elaboration")
    model_json.write_bytes(raw)
    lines = [
        "module",
        "public import Quint",
        f'quint_module "{model_json.name}" (main := {main}) (invariants := [{", ".join(checks)}])',
    ]
    for invariant in checks:
        lines.append(f"public def mars_model_{invariant} : Prop := holds% {invariant}")
    lines.append(f"end {main}")
    src = work / (module_name + ".lean")
    src.write_text("\n".join(lines) + "\n", encoding="utf-8")
    env = os.environ.copy()
    env["LEAN_PATH"] = os.pathsep.join(filter(None, [str(work), env.get("LEAN_PATH")]))
    _run(
        [
            "lake",
            "env",
            "lean",
            "-DwarningAsError=true",
            "--root",
            str(work),
            "-o",
            str(src.with_suffix(".olean")),
            str(src),
        ],
        workspace,
        env,
    )
    return workspace
