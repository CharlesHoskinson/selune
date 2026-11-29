"""Check an ITF trace with an explicit Veil search restricted to its exact states."""

import hashlib
import json
import re
import tempfile
from pathlib import Path

from quint_bind import _artifact, _one, _quint_stdout, verify_quint
from quint_exercise import _bounds, _import_spec, _observe


def _id(value):
    if not isinstance(value, str) or not re.fullmatch(
        r"[a-zA-Z_][a-zA-Z_0-9]*(?:::[a-zA-Z_][a-zA-Z_0-9]*)*", value
    ):
        raise ValueError(f"invalid Quint name in ITF: {value!r}")
    return value


def _value(value):
    def sequence(name, items):
        return name + "(" + ", ".join(_value(x) for x in items) + ")"

    if isinstance(value, (bool, str, int)):
        return json.dumps(value, ensure_ascii=False)
    if isinstance(value, list):
        return sequence("List", value)
    if not isinstance(value, dict):
        raise TypeError("unsupported ITF value")
    if (
        set(value) == {"#bigint"}
        and isinstance(value["#bigint"], str)
        and re.fullmatch("-?(0|[1-9][0-9]*)", value["#bigint"])
    ):
        return value["#bigint"]
    for key, constructor in [("#set", "Set"), ("#tup", "Tup")]:
        if set(value) == {key} and isinstance(value[key], list):
            return sequence(constructor, value[key])
    if set(value) == {"#map"} and isinstance(value["#map"], list):
        if not all(isinstance(pair, list) and len(pair) == 2 for pair in value["#map"]):
            raise ValueError("invalid ITF map entry")
        return "Map(" + ", ".join(sequence("Tup", pair) for pair in value["#map"]) + ")"
    if set(value) == {"tag", "value"}:
        tag = _id(value["tag"])
        return (
            tag
            if value["value"] == {"#tup": []}
            else tag + "(" + _value(value["value"]) + ")"
        )
    return "{ " + ", ".join(_id(k) + ": " + _value(v) for k, v in value.items()) + " }"


def replay_itf(base, fields, trace, invariant=None):
    base = Path(base).resolve()
    checked = verify_quint(base, fields)
    if invariant is not None and invariant not in checked["invariants"]:
        raise ValueError("ITF target is not a selected invariant")
    path, _ = _artifact(base, fields, "file")
    main = _one(fields, "main")
    raw = Path(trace).read_bytes()
    document = json.loads(raw)
    states, variables = document["states"], document["vars"]
    if (
        not isinstance(states, list)
        or not states
        or not isinstance(variables, list)
        or len(set(variables)) != len(variables)
    ):
        raise ValueError("ITF requires nonempty states and a unique variable list")
    metadata = {"mbt::actionTaken", "mbt::nondetPicks"}
    variables = [_id(v) for v in variables if v not in metadata]
    compiled = json.loads(
        _quint_stdout(
            [
                "compile",
                "--target",
                "json",
                "--flatten=true",
                "--main",
                main,
                str(path),
            ],
            base,
        )
    )
    flat = next(m for m in compiled["modules"] if m["name"] == main)
    if {d["name"] for d in flat["declarations"] if d["kind"] == "var"} != set(
        variables
    ):
        raise ValueError("ITF must cover exactly the model's state variables")
    bounds = _bounds(fields, _one(fields, "mode"))
    if "max-steps" in bounds and len(states) - 1 > bounds["max-steps"]:
        raise ValueError("trace exceeds the declared step bound")
    with tempfile.TemporaryDirectory(prefix="mars-itf-") as scratch:
        tmp = Path(scratch)
        tag = "mars" + hashlib.sha256(raw).hexdigest()[:10]
        lines = [
            f"module {tag} {{",
            _import_spec(tmp, path, main, bounds),
            f"var {tag}Index: int",
            f"action {tag}Init = all {{ init, {tag}Index' = 0 }}",
            f"action {tag}Step = all {{ {tag}Index < {len(states) - 1}, step, {tag}Index' = {tag}Index + 1 }}",
        ]
        cells = []
        for i, state in enumerate(states):
            if not isinstance(state, dict) or set(state) - metadata - {"#meta"} != set(
                variables
            ):
                raise ValueError(f"ITF state {i} differs from declared variables")
            clauses = [
                f"{tag}Index == {i}",
                *(f"{v} == {_value(state[v])}" for v in variables),
            ]
            cells.append("(" + " and ".join(clauses) + ")")
        lines += [
            f"val {tag}Match = " + " or ".join(cells),
            f"val {tag}Final = ({tag}Index == {len(states) - 1})"
            + (f" and not({invariant})" if invariant else ""),
            "}",
        ]
        driver = tmp / (tag + ".qnt")
        driver.write_text("\n".join(lines) + "\n", encoding="utf-8")
        _observe(
            [
                "verify",
                str(driver),
                "--backend",
                "veil",
                "--main",
                tag,
                "--init",
                tag + "Init",
                "--step",
                tag + "Step",
                "--state-constraints",
                tag + "Match",
                *(r[0] for r in fields.get("state-constraint", [])),
                "--no-invariant",
                "--observation",
                tag + "Final",
            ],
            tag + "Final",
        )
    return {"states": len(states), "sha256": hashlib.sha256(raw).hexdigest()}
