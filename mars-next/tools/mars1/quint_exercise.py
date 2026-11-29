"""Run the declared witness and invariant matrix at evidence scope."""

import hashlib
import json
import os
import re
import subprocess
import tempfile
from pathlib import Path

from quint_bind import verify_quint


def _bounds(fields, mode):
    tokens = fields.get("bounds", [[]])[0]
    bounds = {}
    for i in range(1, len(tokens) - 1, 4):
        key, eq, value = tokens[i : i + 3]
        if eq != "=" or key in bounds or not value.isdecimal():
            raise ValueError("invalid or duplicate search bound " + key)
        bounds[key] = int(value)
    expected = {
        "bounded": {"max-steps"},
        "exhaustive": set(),
        "simulation": {"max-steps", "max-samples", "seed"},
    }[mode]
    extras = set(bounds) - expected
    if (
        not expected <= set(bounds)
        or bounds.get("max-samples", 1) == 0
        or any(
            not re.fullmatch(r"[A-Za-z_][A-Za-z_0-9]*", k) or k == "seed"
            for k in extras
        )
    ):
        raise ValueError(f"{mode} expects search parameters {sorted(expected)}")
    return bounds


def _observe(args, witness=None):
    try:
        result = subprocess.run(
            ["quint", *args],
            check=False,
            capture_output=True,
            text=True,
            stdin=subprocess.DEVNULL,
            timeout=240,
        )
    except (OSError, subprocess.TimeoutExpired) as error:
        raise ValueError(f"Quint search incomplete: {error}") from error
    log = result.stdout + result.stderr
    if witness:
        if result.returncode == 0 and re.search(
            r"^\[observed\] Observed " + re.escape(witness) + r"\b", log, re.MULTILINE
        ):
            return "observed"
    elif result.returncode == 0 and re.search(
        r"^\[ok\] No violation found\b", log, re.MULTILINE
    ):
        return "holds"
    elif result.returncode == 1 and re.search(
        r"^\[violation\] Found an issue\b", log, re.MULTILINE
    ):
        return "violated"
    raise ValueError("Quint search incomplete: " + log[-900:].strip())


def _import_spec(directory, path, main, bounds):
    source = json.dumps(os.path.relpath(path.with_suffix(""), directory))
    params = [
        f"{key} = {value}"
        for key, value in bounds.items()
        if key not in {"max-steps", "max-samples", "seed"}
    ]
    instance = "(" + ", ".join(params) + ")" if params else ""
    return f"import {main}{instance}.* from {source}"


def _driver(directory, path, main, checks, witness, constraints, mode, bounds):
    """Explicit depth bound for Veil MC, and prefix filter for constrained simulation."""
    simulation = mode == "simulation"
    args = [
        "run" if simulation else "verify",
        str(path),
        "--main",
        main,
        "--backend",
        "typescript" if simulation else "veil",
    ]
    if simulation:
        for key in ("max-steps", "max-samples", "seed"):
            args += ["--" + key, str(bounds[key])]
    elif constraints:
        args += ["--state-constraints", *constraints]
    lookup = {name: name for name in checks + ([witness] if witness else [])}
    has_params = set(bounds) - {"max-steps", "max-samples", "seed"}
    if mode != "bounded" and not (constraints and simulation) and not has_params:
        return args, lookup
    # Quint 0.35 Veil explicit search ignores --max-steps. Include depth in
    # the product state and guard its transition. Keep the source untouched.
    tag = "mars" + hashlib.sha256(str(path).encode()).hexdigest()[:10]
    module = tag + "Driver"
    lines = [f"module {module} {{", _import_spec(directory, path, main, bounds)]
    if mode == "bounded":
        lines += [
            f"  var {tag}Depth: int",
            f"  action {tag}Init = all {{ init, {tag}Depth' = 0 }}",
            f"  action {tag}Step = all {{ {tag}Depth < {bounds['max-steps']}, step, {tag}Depth' = {tag}Depth + 1 }}",
        ]
    elif constraints and simulation:
        guard = " and ".join(constraints)
        lines += [
            f"  var {tag}Prefix: bool",
            f"  action {tag}Init = all {{ init, {tag}Prefix' = true }}",
            f"  action {tag}Step = all {{ step, {tag}Prefix' = ({tag}Prefix and ({guard})) }}",
        ]
        for i, name in enumerate(checks):
            lookup[name] = f"{tag}Check{i}"
            lines.append(
                f"  val {lookup[name]} = ({tag}Prefix and ({guard})) implies {name}"
            )
        if witness:
            # The same predicate may also occur in checks with a different guard.
            lookup["#observation"] = tag + "Observation"
            lines.append(
                f"  val {tag}Observation = {tag}Prefix and ({guard}) and {witness}"
            )
    wrapper = directory / (module + ".qnt")
    wrapper.write_text("\n".join([*lines, "}"]) + "\n", encoding="utf-8")
    args[1], args[3] = str(wrapper), module
    if mode == "bounded" or (constraints and simulation):
        args += ["--init", tag + "Init", "--step", tag + "Step"]
    return args, lookup


def exercise_quint(base, fields, refuted=()):
    """Return actual outcomes, or fail for a missing witness or mismatched cell."""
    base = Path(base).resolve()
    checked = verify_quint(base, fields)
    main, checks = checked["main"], list(checked["invariants"])
    mode = fields["mode"][0][0]
    bounds = _bounds(fields, mode)
    witness = fields.get("witness", [[None]])[0][0]
    constraints = [row[0] for row in fields.get("state-constraint", [])]
    models = [(None, fields["file"][0][0], set(refuted))]
    labels = set()
    for label, _, path, _, digest, _, _, *parts in fields.get("mutant", []):
        expected = [name for name in parts if name != ","]
        if (
            label in labels
            or len(set(expected)) != len(expected)
            or set(expected) - set(checks)
        ):
            raise ValueError(f"invalid mutant declaration {label}")
        labels.add(label)
        mutant_fields = {
            k: v
            for k, v in fields.items()
            if k in ("main", "version", "checks", "state-constraint")
        }
        mutant_fields["file"] = [[path, "sha256", digest]]
        verify_quint(base, mutant_fields)
        models.append((label, path, set(expected)))
    matrix = []
    with tempfile.TemporaryDirectory(prefix="mars-exploration-") as scratch:
        for label, path, expected in models:
            observation = witness if label is None else None
            args, lookup = _driver(
                Path(scratch),
                (base / path).resolve(),
                main,
                checks,
                observation,
                constraints,
                mode,
                bounds,
            )
            for name in checks:
                result = _observe([*args, "--invariants", lookup[name]])
                if (result == "violated") != (name in expected):
                    raise ValueError(
                        f"{label or 'original'}: {name} {result}; mutant matrix mismatch"
                    )
                matrix.append({"mutant": label, "invariant": name, "outcome": result})
            if observation:
                observed_name = lookup.get("#observation", lookup[observation])
                _observe(
                    [*args, "--no-invariant", "--observation", observed_name],
                    observed_name,
                )
    return {
        "mode": mode,
        "bounds": bounds,
        "witness": witness,
        "constraints": constraints,
        "ir_hash": checked["ir_hash"],
        "matrix": matrix,
    }


def _state_dependent(ir, invariants):
    """Inspect resolved definitions, dropping unused actuals when unfolding calls."""
    table = ir["table"]
    main = next(m for m in ir["modules"] if m["name"] == ir["main"])
    declarations = {d.get("name"): d for d in main["declarations"]}
    selected = {
        n["name"]: table[str(n["id"])] for n in declarations["q::inv"]["expr"]["args"]
    }

    def tree(e, env, active):
        kind = e["kind"]
        decl = table.get(str(e["id"]), {})
        if kind == "let":
            return tree(e["expr"], env, active)
        if kind == "lambda":
            return ("lambda", tree(e["expr"], env, active))
        if kind in {"app", "name"}:
            args = tuple(tree(a, env, active) for a in e.get("args", []))
            target = decl.get("id")
            if decl.get("kind") == "param":
                return env.get(target, ("param", target))
            if decl.get("kind") == "var":
                return ("state", target)
            if decl.get("kind") == "def" and target not in active:
                body = decl["expr"]
                local = env.copy()
                if kind == "app" and body["kind"] == "lambda":
                    local.update(
                        (p["id"], a) for p, a in zip(body["params"], args, strict=True)
                    )
                    body = body["expr"]
                return tree(body, local, active | {target})
            op = e.get("opcode", e.get("name"))
            if op in ("eq", "iff", "implies") and len(args) == 2 and args[0] == args[1]:
                return ("bool", True)
            if op == "ite" and len(args) == 3:
                if args[1] == args[2]:
                    return args[1]
                if args[0][0] == "bool":
                    return args[1] if args[0][1] else args[2]
            return (op, *args)
        return (
            (kind, str(e.get("value", ""))) if kind != "bool" else ("bool", e["value"])
        )

    def has_state(expr):
        return expr[0] == "state" or any(
            has_state(c) for c in expr[1:] if isinstance(c, tuple)
        )

    def meaningful(expr):
        if expr[0] == "and":
            return all(meaningful(c) for c in expr[1:])
        return has_state(expr)

    for invariant in invariants:
        if invariant not in selected or not meaningful(
            tree(selected[invariant]["expr"], {}, set())
        ):
            raise ValueError(
                f"closed-prop: {invariant} has a closed result or conjunct"
            )


def verify_model_witness(base, fields, invariants):
    """Check nonwaived model claims against typed IR and observe a reachable state."""
    if not invariants:
        return
    from quint_bind import _artifact

    base = Path(base).resolve()
    checked = verify_quint(base, fields)
    ir, _ = _artifact(base, fields, "ir")
    _state_dependent(json.loads(ir.read_bytes()), invariants)
    if not fields.get("witness"):
        raise ValueError("missing reachable model witness")
    witness = fields["witness"][0][0]
    mode = fields["mode"][0][0]
    constraints = [row[0] for row in fields.get("state-constraint", [])]
    with tempfile.TemporaryDirectory(prefix="mars-model-witness-") as scratch:
        args, lookup = _driver(
            Path(scratch),
            (base / fields["file"][0][0]).resolve(),
            checked["main"],
            [],
            witness,
            constraints,
            mode,
            _bounds(fields, mode),
        )
        name = lookup.get("#observation", lookup[witness])
        _observe([*args, "--no-invariant", "--observation", name], name)
