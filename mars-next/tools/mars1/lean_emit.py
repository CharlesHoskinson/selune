"""Generate typed obligations and check named Lean declarations in a fresh workspace."""

import json
import os
import re
import shutil
import subprocess
import tempfile
from collections import defaultdict
from pathlib import Path

from checker import LEAN_NAME, names, subjects
from interop import identity, sha

AUDITOR = Path(__file__).resolve().parents[2] / "lean" / "MarsAudit.lean"
TOOLCHAIN = "leanprover/lean4:v4.35.0"
STANDARD = {"propext", "Classical.choice", "Quot.sound"}


def symbol(n):
    return "marsRow_" + n.id.encode().hex()


def conjunction(parts):
    return " ∧ ".join("(" + p + ")" for p in parts) if parts else "True"


def binder_name(var, body):
    return (
        var if re.search(r"(?<![\w'])" + re.escape(var) + r"(?![\w'])", body) else "_"
    )


def parameters(pairs, body):
    parts = []
    suffix = body
    for var, typ in reversed(pairs):
        parts.append(f"({binder_name(var, suffix)} : {typ})")
        suffix = typ + " " + suffix
    return " ".join(reversed(parts))


def quantified(row, expression, existential=False, include_subjects=True):
    """Subject binders precede the explicitly ordered quantifier prefix."""
    value = expression
    for f in reversed(row.fields.get("FOR", [])):
        quant, var, _, ty, *tail = f
        if existential or quant == "ALL":
            var = binder_name(var, value)
            value = f"{'∃' if existential else '∀'} ({var} : {ty}), {value}"
        elif quant == "SOME":
            if tail == ["INEFFECTIVE"]:
                value = f"∃ ({var} : {ty}), {value}"
            else:
                value = f"∀ ({var} : {ty}), {var} = ({tail[2]}) → ({value})"
        elif quant in {"EVENTUALLY", "FREQUENTLY"}:
            value = f"{'∀ᶠ' if quant == 'EVENTUALLY' else '∃ᶠ'} ({var} : {ty}) in ({tail[1]}), {value}"
    for var, _, ty in reversed(
        row.fields.get("subject", []) if include_subjects else []
    ):
        var = binder_name(var, value)
        value = f"{'∃' if existential else '∀'} ({var} : {ty}), {value}"
    return value


def budgets(check, n):
    allow = []
    deny = []
    trusted_smt = False

    def add(val):
        if val in allow:
            n.fail("trust", "Duplicate trust allowance " + val)
        allow.append(val)

    for ref in names(n.row, "trust"):
        t = check.nodes[n.prefix + ref].row
        for key, entries in t.fields.items():
            for vals in entries:
                if key == "axiom":
                    add("axiom " + vals[0])
                elif key == "flag":
                    add(" ".join(vals))
                elif key == "compiler":
                    add("compiler Lean.ofReduceBool")
                elif key == "smt" and vals[-1] == "trusted":
                    trusted_smt = True
    if trusted_smt and not any(x.startswith("axiom ") for x in allow):
        n.fail("trust", "A trusted SMT proof requires a named checked axiom budget.")
    if v := n.row.one("USING"):
        permitted = set(v[2:-1]) - {","}
        registered = STANDARD | {
            entry.split(" ", 1)[1] for entry in allow if entry.startswith("axiom ")
        }
        if "compiler Lean.ofReduceBool" in allow:
            registered.update({"native_decide", "Lean.ofReduceBool"})
            if not permitted & {"native_decide", "Lean.ofReduceBool"}:
                n.fail("trust", "USING ONLY excludes compiler trust.")
        if permitted - registered:
            n.fail(
                "trust",
                "Unknown USING ONLY entry: "
                + ", ".join(sorted(permitted - registered)),
            )
        deny.extend("axiom " + name for name in sorted(STANDARD - permitted))
        if any(
            entry.split(" ", 1)[1] not in permitted
            for entry in allow
            if entry.startswith("axiom ")
        ):
            n.fail("trust", "Axiom catalog exceeds the row's USING ONLY budget.")
    if n.row.one("BY") == ["COMPILER"] and "compiler Lean.ofReduceBool" not in allow:
        n.fail("trust", "BY COMPILER requires an explicit compiler trust record.")
    for p in check.nodes.values():
        if p.row.kind != "policy" or p.prefix != n.prefix:
            continue
        v = p.row.one("THE")
        if v[3] == "USE":
            deny.append("dependency " + v[4])
        if v[3] == "DEPEND":
            deny.append("module " + v[5])
        if v[3] == "DECLARE" and any(x.startswith("axiom ") for x in allow):
            n.fail("policy", "This module policy forbids custom axiom budgets.")
    return allow, list(dict.fromkeys(deny))


def quote(s):
    return json.dumps(s, ensure_ascii=False)


def emit(check, declarations=True):
    out = [
        "import MarsAudit",
        *["import " + k for k in check.lean],
        "",
        "set_option autoImplicit false",
        "",
    ]
    for policy in check.nodes.values():
        if policy.row.kind == "policy" and policy.row.one("THE") == [
            "MODULE",
            "SHALL",
            "NOT",
            "DECLARE",
            "axioms",
        ]:
            modules = [
                d[1].value
                for d in policy.module.directives
                if d[0].value == "lean-import"
            ]
            out.append("#mars_no_axioms_in [" + ", ".join(modules) + "]")
    emitted = set()
    bindings = []

    def visit(n):
        if n.id in emitted:
            return
        r = n.row
        f = r.fields
        emitted.add(n.id)
        if r.kind not in {"requirement", "statement", "assumption"}:
            return
        proof = r.one("proof")
        if proof and proof[0] == "veil":
            # These declarations are compiled and audited in their independent Veil module.
            out.append(f"-- {n.id} binds {proof[1]} in the pinned Quint model.")
            return
        if r.kind == "requirement" and (
            not r.one("THE") or identity(r)["the_form"] == "prose"
        ):
            out.append("-- OPEN " + n.id)
            if not (subjects(r) or r.one("WHERE")):
                return
        prior = []
        for index, (x, _, ty) in enumerate(f.get("subject", [])):
            out.append(
                f"def {symbol(n)}Subject{index} {parameters(prior, ty)} := ({ty})"
            )
            prior.append((x, ty))
        outer = []
        for key in ("GIVEN", "USES"):
            for ref in names(r, key):
                dep = check.nodes[n.prefix + ref]
                visit(dep)
                if dep.row.kind == "requirement" and (
                    not dep.row.one("THE") or identity(dep.row)["the_form"] == "prose"
                ):
                    n.fail(
                        "untyped-premise",
                        "Cannot instantiate a prose-only dependency " + ref,
                        key,
                    )
                mapping = {
                    a[len(ref) + 1 :]: b
                    for a, _, b, _ in f.get("rebinds", [])
                    if a.startswith(ref + ".")
                }
                shared = []
                local_types = {x: ty for x, _, ty in f.get("subject", [])}
                for index, (x, _, _) in enumerate(dep.row.fields.get("subject", [])):
                    child = mapping.get(x, x)
                    parent_ty = f"{symbol(dep)}Subject{index} {' '.join(shared)}"
                    out.append(
                        f"example {parameters(prior, parent_ty + ' ' + local_types[child])} : ({parent_ty}) = ({local_types[child]}) := rfl"
                    )
                    shared.append(child)
                arg = " ".join(shared)
                value = symbol(dep) + "At"
                binding = dep.row.one("proof")
                if binding and binding[0] == "veil":
                    value = f"{check.nodes[dep.prefix + binding[4]].row.scalar('main')}.mars_model_{binding[6]}"
                    module = model_module(check.nodes[dep.prefix + binding[4]])
                    if "import " + module not in out:
                        out.insert(1, "import " + module)
                outer.append(value + (" " + arg if arg else ""))
        conditions = [v[2] for v in f.get("WHERE", [])]
        name = symbol(n)
        allow, deny = budgets(check, n)
        options = (" allow " + quote(allow) if allow else "") + (
            " deny " + quote(deny) if deny else ""
        )

        def record(id_, suffix, ty, actual=None, sort="Prop"):
            decl = name + suffix
            out.append(f"-- MARS-ROW {id_}")
            type_annotation = " : " + sort if sort else ""
            out.append(f"def {decl}{type_annotation} := {ty}")
            constants = sorted(check.constants[n.prefix])
            out.append(f"#mars_literals {quote(id_)} {decl} " + json.dumps(constants))
            if declarations:
                if actual:
                    out.append(
                        f"#mars_origin {quote(id_)} {actual} ["
                        + ", ".join(check.lean)
                        + "]"
                    )
                cmd = (
                    f"#mars_audit {quote(id_)} {actual} against {decl}"
                    if actual
                    else f"#mars_owed {quote(id_)} {decl}"
                )
                out.append(cmd + options)
            item = {
                "row": id_,
                "expected": decl,
                "status": "bound" if actual else "owed",
                "allow": allow,
                "deny": deny,
            }
            if actual:
                item["actual"] = actual
            bindings.append(item)

        if r.kind == "statement":
            goal = r.scalar("lean")
            if r.scalar("status") == "refuted":
                goal = "¬ (" + goal + ")"
        elif r.kind == "assumption":
            goal = r.one("cites")[-1]
        elif not r.one("THE") or identity(r)["the_form"] == "prose":
            # Elaborate open-row binders and conditions even when intent is prose.
            out.append(
                f"def {name}Antecedents : Prop := "
                + quantified(r, conjunction(outer + conditions))
            )
            return
        else:
            t = r.one("THE")
            verb = t[2]
            goal = t[3]
            if verb == "DEFINE":
                actual = proof[1] if proof else None
                params = " ".join(f"({x} : {ty})" for x, ty in subjects(r))
                args = " ".join(x for x, _ in subjects(r))
                if outer or conditions:
                    n.fail(
                        "definition",
                        "A data definition cannot discard logical premises.",
                        "THE",
                    )
                if t[3] == "STRUCTURE":
                    typ = actual or name + "Shape"
                    if not actual:
                        out.append(f"structure {typ} {params} where")
                        for fld, _, fty in f.get("FIELD", []):
                            out.append(f"  {fld} : {fty}")
                    value = f"({typ} {args})"
                    for fld, _, fty in f.get("FIELD", []):
                        projection = typ + "." + fld
                        if not LEAN_NAME.fullmatch(projection):
                            n.fail(
                                "field", "Invalid structure projection name.", "FIELD"
                            )
                        record(
                            n.id + "/field/" + fld,
                            "Field" + fld.encode().hex(),
                            quantified(r, value + " → " + fty),
                            projection if actual else None,
                            None,
                        )
                    goal = "Type"
                else:
                    goal = t[t.index(":") + 1]
                    if "=" in t and actual:
                        value = t[-1]
                        out.append(
                            f"example {params} : ({actual} {args}) = ({value}) := rfl"
                        )
                record(n.id, "", quantified(r, goal), actual, None)
                out.append(f"def {name}At {parameters(subjects(r), goal)} := {goal}")
                for law, _, prop in f.get("LAW", []):
                    record(
                        n.id + "/law/" + law,
                        "Law" + law.encode().hex(),
                        quantified(r, prop),
                        law if actual else None,
                    )
                return
            if verb == "REFUSE":
                goal = "¬ (" + goal + ")"
        v = r.one("THE") or []
        exact_refusal = v[-1:] == ["ONLY"]
        body = (
            (conjunction(conditions) + " ↔ (" + goal + ")") if exact_refusal else goal
        )
        premises = outer if exact_refusal else outer + conditions
        inner = " → ".join("(" + p + ")" for p in [*premises, body])
        family = quantified(r, inner, include_subjects=False)
        subject_params = " ".join(f"({x} : {t})" for x, _, t in f.get("subject", []))
        if v[2:3] == ["REFUTE"]:
            neg = (
                "¬ ("
                + quantified(
                    r,
                    " → ".join("(" + p + ")" for p in conditions + [goal]),
                    include_subjects=False,
                )
                + ")"
            )
            family = " → ".join("(" + p + ")" for p in outer + [neg])
        subject_params = parameters(prior, family)
        out.append(f"def {name}At {subject_params} : Prop := {family}")
        statement = family
        for x, _, t in reversed(f.get("subject", [])):
            statement = f"∀ ({binder_name(x, statement)} : {t}), {statement}"
        if r.scalar("status") == "signature" and r.one("conclusion"):
            args = parameters(subjects(r), goal + " " + r.scalar("conclusion"))
            out.append(f"example {args} : ({goal}) = ({r.scalar('conclusion')}) := rfl")
        record(n.id, "", statement, proof[1] if proof else None)
        if r.scalar("status") == "signature" and not r.one("trivial"):
            out.append(f"#mars_signature {quote(n.id)} {name}")
        if (by := r.one("BY")) and by[0] == "CHECKER":
            blob = (n.module.file.parent / by[5]).read_bytes()
            if sha(blob) != by[7]:
                n.fail("stale-pin", "Checker input changed during audit.", "BY")
            octets = ", ".join(str(b) for b in blob)
            out.append(f"def {name}Input : ByteArray := ByteArray.mk #[{octets}]")
            record(n.id + "/checker", "Checker", "ByteArray → Bool", by[1], None)
            pre = f"({by[1]} {name}Input = true)"
            sound = f"{pre} → {name}"
            record(n.id + "/sound", "CheckerSound", sound, by[3])
            out.append(f"example : {pre} := rfl")
        if (
            v
            and r.scalar("status") == "stubbed"
            and not r.one("trivial")
            and subjects(r)
        ):
            lam = parameters(subjects(r), v[3])
            out.append(f"def {name}Predicate := fun {lam} => ({v[3]} : Prop)")
            controls = []
            for i, predicate in enumerate(outer + conditions):
                ref = f"{name}Premise{i}"
                controls.append(ref)
                lam = parameters(subjects(r), predicate)
                out.append(f"def {ref} := fun {lam} => ({predicate} : Prop)")
            compare = " premises [" + ", ".join(controls) + "]" if controls else ""
            out.append(f"#mars_depends {quote(n.id)} {name}Predicate" + compare)
        if witness := r.one("witness"):
            record(
                n.id + "/witness",
                "Witness",
                quantified(r, conjunction(outer + conditions), True),
                witness[0],
            )
        for premise, actual in f.get("drop", []):
            keep = [v[2] for v in f.get("WHERE", []) if v[0] != premise]
            omitted = next(v[2] for v in f["WHERE"] if v[0] == premise)
            example = conjunction(
                [*outer, *keep, "¬ (" + omitted + ")", "¬ (" + goal + ")"]
            )
            record(
                n.id + "/drop/" + premise,
                "Drop" + premise.encode().hex(),
                quantified(r, example, True),
                actual,
            )
        if (err := r.one("error")) and err[0] == "bounded":
            out.append(f"def {name}Bound := " + quantified_value(r, err[1]))
        out.append("")

    for n in check.nodes.values():
        visit(n)
    return "\n".join(out) + "\n", bindings


def quantified_value(row, value):
    args = " ".join(f"({x} : {t})" for x, t in subjects(row))
    return f"fun {args} => ({value})" if args else value


def model_module(n):
    return "MarsModel" + n.id.encode().hex()


def run(cmd, cwd, env):
    result = subprocess.run(
        cmd,
        cwd=cwd,
        env=env,
        stdout=subprocess.PIPE,
        stderr=subprocess.STDOUT,
        text=True,
        timeout=360,
        check=False,
    )
    if result.returncode:
        raise ValueError(
            result.stdout.strip()[-5000:] or f"{cmd[0]} exited {result.returncode}"
        )
    return result.stdout


def lean_check(check, audit, ordinary_audit=False):
    generated, bindings = emit(check, declarations=audit or ordinary_audit)
    ordinary = any(
        n.row.kind in {"statement", "assumption", "policy"}
        or (
            n.row.kind == "requirement"
            and n.row.scalar("proof") != "veil"
            and (n.row.one("THE") or subjects(n.row) or n.row.one("WHERE"))
        )
        for n in check.nodes.values()
    )
    logs = []
    if ordinary:
        with tempfile.TemporaryDirectory(prefix="mars-lean-") as dir_:
            work = Path(dir_)
            env = dict(os.environ, LEAN_PATH=str(work))
            lean = [
                "lean",
                "+" + TOOLCHAIN,
                "-DwarningAsError=true",
                "--root",
                str(work),
            ]
            cwd = work
            from veil_bind import prepare_models

            for n in check.nodes.values():
                if (
                    n.row.kind == "quint"
                    and "import " + model_module(n) + "\n" in generated
                ):
                    cwd = prepare_models(
                        n.module.file.parent, n.row.fields, work, model_module(n)
                    )
                    lean = [
                        "lake",
                        "env",
                        "lean",
                        "-DwarningAsError=true",
                        "--root",
                        str(work),
                    ]
            # A user module may import a sibling declared later in the MARS file.
            files = dict(check.lean, MarsAudit=AUDITOR)
            built = set()
            visiting = set()

            def compile_(name):
                if name in built:
                    return
                if name in visiting:
                    raise ValueError("Cyclic pinned Lean imports at " + name)
                visiting.add(name)
                src = files[name]
                dst = work.joinpath(*name.split(".")).with_suffix(".lean")
                dst.parent.mkdir(parents=True, exist_ok=True)
                shutil.copyfile(src, dst)
                if (
                    src in check.lean_pins
                    and sha(dst.read_bytes()) != check.lean_pins[src]
                ):
                    raise ValueError(
                        "Pinned Lean source changed during compilation: " + str(src)
                    )
                for dep in re.findall(
                    r"(?m)^\s*(?:public\s+)?import\s+(?:all\s+)?([\w.]+)",
                    dst.read_text(),
                ):
                    if dep in files:
                        compile_(dep)
                run([*lean, "-o", str(dst.with_suffix(".olean")), str(dst)], cwd, env)
                visiting.remove(name)
                built.add(name)

            for module in files:
                compile_(module)
            dest = work / "MarsGenerated.lean"
            dest.write_text(generated)
            text = run(
                [*lean, "-o", str(dest.with_suffix(".olean")), str(dest)], cwd, env
            )
            if (audit or ordinary_audit) and bindings:
                manifest = work / "mars-manifest.json"
                manifest.write_text(json.dumps(bindings))
                text = run(
                    [
                        *lean,
                        "--run",
                        str(AUDITOR),
                        "--ordinary",
                        "MarsGenerated",
                        str(manifest),
                        *check.lean,
                    ],
                    cwd,
                    env,
                )
            logs.append(text)
    if audit:
        from veil_bind import verify_veil

        groups = defaultdict(list)
        for n in check.nodes.values():
            p = n.row.one("proof")
            if p and p[0] == "veil":
                groups[n.prefix + p[4]].append((n.id, p[1], p[6]))
        for ref, entries in groups.items():
            n = check.nodes[ref]
            allowances = {r: budgets(check, check.nodes[r])[0] for r, _, _ in entries}
            denies = {r: budgets(check, check.nodes[r])[1] for r, _, _ in entries}
            pins = {str(path): digest for path, digest in check.lean_pins.items()}
            nonwaived = [
                inv
                for row, _, inv in entries
                if not check.nodes[row].row.one("trivial")
            ]
            if nonwaived:
                from quint_exercise import verify_model_witness

                verify_model_witness(n.module.file.parent, n.row.fields, nonwaived)
            confirmed = verify_veil(
                n.module.file.parent,
                n.row.fields,
                entries,
                allowances=allowances,
                denials=denies,
                pinned_imports=pins,
            )
            if set(confirmed) != {r for r, _, _ in entries}:
                raise ValueError("Incomplete model audit")
            logs.extend("CHECKED " + r + " " + p for r, p, _ in entries)
            check.audited.update(confirmed)
        check.audited.update(
            e["row"] for e in bindings if e.get("actual") and e["row"] in check.nodes
        )
        promote(check)
    return "\n".join(logs)


def promote(check):
    done = set()

    def visit(n):
        if n.id in done:
            return
        done.add(n.id)
        for ref in names(n.row, "USES") + names(n.row, "GIVEN"):
            visit(check.nodes[n.prefix + ref])
        if (
            n.id not in check.audited
            or n.row.scalar("fidelity") == "weakened"
            or any(d["block"] == n.id for d in check.stale)
        ):
            return
        deps = [
            check.nodes[n.prefix + ref]
            for ref in names(n.row, "USES") + names(n.row, "GIVEN")
        ]
        if any(
            check.states[d.id] not in {"implementation-proved", "model-proved"}
            for d in deps
        ):
            return
        check.states[n.id] = (
            "refuted"
            if n.row.kind == "statement" and n.row.scalar("status") == "refuted"
            else check.scope(n) + "-proved"
        )

    for n in check.nodes.values():
        visit(n)
