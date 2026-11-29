"""Canonical row identities, exact source binding and checked OpenSpec deltas."""

import hashlib
import json
import re

from lexer import Diagnostic
from parser import DIGEST, Parser


def sha(data):
    return hashlib.sha256(data).hexdigest()


def unique_object(pairs):
    obj = {}
    for key, value in pairs:
        if key in obj:
            raise ValueError(f"Duplicate JSON member {key!r}")
        obj[key] = value
    return obj


def read_json(path):
    return json.loads(path.read_text(encoding="utf-8"), object_pairs_hook=unique_object)


def identity(row):
    form = None
    if row.kind == "requirement" and row.one("THE"):
        tokens = row.locations["THE"][0]
        form = "prose" if len(tokens) > 4 and tokens[4].kind == "string" else "term"
    return {
        "kind": row.kind,
        "id": row.id,
        "title": row.title,
        "fields": row.fields,
        "the_form": form,
    }


def row_hash(row):
    data = json.dumps(
        identity(row), sort_keys=True, separators=(",", ":"), ensure_ascii=False
    )
    return sha(data.encode())


def source_rows(path, kind, selectors):
    if kind == "drwatt":
        document = read_json(path)
        if type(document.get("version")) is not int or document["version"] != 1:
            raise ValueError("Unsupported DrWatt manifest version")
        records = document["requirements"]
        if not isinstance(records, list):
            raise ValueError("requirements must be an array")
        overlays = {}
        if selectors:
            _, name, _, digest = selectors
            index_path = path.parent / name if not hasattr(name, "read_bytes") else name
            if sha(index_path.read_bytes()) != digest:
                raise ValueError("Stale identity overlay hash")
            index = read_json(index_path)
            if (
                set(index) != {"version", "requirements"}
                or type(index.get("version")) is not int
                or index["version"] != 1
                or not isinstance(index["requirements"], list)
            ):
                raise ValueError("Unsupported identities version")
            for entry in index["requirements"]:
                if (
                    set(entry) != {"id", "uid", "statement_digest"}
                    or entry["id"] in overlays
                ):
                    raise ValueError("Malformed or duplicate identity overlay record")
                overlays[entry["id"]] = entry
            if {r["id"] for r in records} != overlays.keys():
                raise ValueError(
                    "Identity overlay must name every source label exactly once"
                )
        result = {}
        seen = set()
        for rec in records:
            if overlays:
                binding = overlays[rec["id"]]
                if any(
                    key in rec and rec[key] != binding[key]
                    for key in ("uid", "statement_digest")
                ):
                    raise ValueError("Identity overlay disagrees with native identity")
                rec = rec | binding
            label, uid, statement = rec["id"], rec["uid"], rec["statement"]
            if (
                not isinstance(statement, str)
                or not isinstance(label, str)
                or not re.fullmatch(r"[A-Za-z][A-Za-z0-9_.-]*", label)
            ):
                raise ValueError("DrWatt requires nonempty id and string statement")
            if not re.fullmatch(
                r"[0-9a-f]{8}-[0-9a-f]{4}-4[0-9a-f]{3}-[89ab][0-9a-f]{3}-[0-9a-f]{12}",
                uid,
            ):
                raise ValueError(f"Invalid UUIDv4 for {label}")
            if uid in result or label in seen:
                raise ValueError(f"Duplicate source identity {label}")
            seen.add(label)
            actual = "sha256-ears-utf8-v1:" + sha(
                b"drwatt:requirement-statement:v1\0" + statement.encode()
            )
            if not DIGEST.fullmatch(rec["statement_digest"]):
                raise ValueError(f"Malformed statement_digest for {label}")
            result[uid] = (label, actual, rec["statement_digest"] != actual)
        return result
    content = path.read_text(encoding="utf-8")
    result = {}
    selector = "".join(selectors)
    for m in re.finditer(r"([^,{]+)(?:\{([^}]+)\})?(?:,|$)", selector):
        name, suffixes = m.groups()
        if suffixes:
            ids = [name + suffix for suffix in suffixes.split(",")]
        elif ".." in name:
            start, stop = name.split("..")
            a, b = (re.fullmatch(r"(.*?)([0-9]+)", x) for x in (start, stop))
            if (
                not a
                or not b
                or a[1] != b[1]
                or len(a[2]) != len(b[2])
                or int(a[2]) > int(b[2])
            ):
                raise ValueError(f"Invalid Markdown range {name}")
            if int(b[2]) - int(a[2]) > len(content):
                raise ValueError(f"Markdown range exceeds source length {name}")
            ids = [
                a[1] + str(i).zfill(len(a[2])) for i in range(int(a[2]), int(b[2]) + 1)
            ]
        else:
            ids = [name]
        for id_ in ids:
            if id_ in result or not re.search(
                r"(?<![A-Za-z0-9_.-])" + re.escape(id_) + r"(?![A-Za-z0-9_.-])", content
            ):
                raise ValueError(f"Duplicate or unscanned Markdown id {id_}")
            result[id_] = (id_, None, False)
    return result


def differences(a, b):
    old = {r.id: identity(r) for r in a.rows}
    new = {r.id: identity(r) for r in b.rows}
    changes = []
    for id_ in sorted(set(old) | set(new)):
        if id_ not in old or id_ not in new:
            changes.append({"id": id_, "change": "ADDED" if id_ in new else "REMOVED"})
            continue
        before, after = old[id_], new[id_]
        fields = {}
        for left, right in [
            (before["fields"], after["fields"]),
            (
                {k: v for k, v in before.items() if k != "fields"},
                {k: v for k, v in after.items() if k != "fields"},
            ),
        ]:
            for k in sorted(left.keys() | right.keys()):
                if left.get(k) != right.get(k):
                    fields[k] = {"before": left.get(k), "after": right.get(k)}
        if fields:
            changes.append({"id": id_, "change": "MODIFIED", "fields": fields})
    return changes


def apply_delta(module, path):
    p = Parser(path)
    p.header()
    l = p.pop()
    l.consume("delta ID :")
    l.done()
    if l.tokens[1].value != module.name:
        l.error("Delta targets a different module.", "delta-target")
    rows = {r.id: r for r in module.rows}
    edits, added, touched, sections, successors = [], [], set(), set(), []
    rulings = {d[1].value: d for d in module.directives if d[0].value == "ruling"}
    while True:
        l = p.pop()
        if l.peek() == "end":
            l.consume("end")
            l.done()
            if p.i != len(p.lines) or not sections:
                l.error("Expected a nonempty delta ending at EOF.")
            break
        sec = l.take("ADDED", "MODIFIED", "RENAMED", "REMOVED")
        l.done()
        if sec in sections:
            l.error("Duplicate delta section.", "duplicate-key")
        sections.add(sec)
        count = 0
        while p.i < len(p.lines) and p.lines[p.i][0].value not in {
            "end",
            "ADDED",
            "MODIFIED",
            "RENAMED",
            "REMOVED",
        }:
            l = p.pop()
            if sec in {"ADDED", "MODIFIED"}:
                replacement = p.row(l)
                id_ = replacement.id
                content = p.text[replacement.start : replacement.stop]
            else:
                id_ = l.take(kind="word")
            if id_ in touched or ((sec == "ADDED") == (id_ in rows)):
                l.error(f"Invalid {sec} target {id_}.", "delta-target")
            touched.add(id_)
            count += 1
            if sec == "ADDED":
                added.append(content)
                continue
            old = rows[id_]
            if sec == "MODIFIED":
                a, b = identity(old), identity(replacement)
                changed = (
                    a["fields"].get("THE") != b["fields"].get("THE")
                    or a["the_form"] != b["the_form"]
                )
                if p.i < len(p.lines) and p.lines[p.i][0].value == "authorized-by":
                    auth = p.pop()
                    auth.consume("authorized-by ID sha256 H")
                    auth.done()
                    ruling = rulings.get(auth.tokens[1].value)
                    if (
                        not ruling
                        or ruling[5].value != auth.tokens[3].value
                        or sha((module.file.parent / ruling[3].value).read_bytes())
                        != ruling[5].value
                    ):
                        auth.error(
                            "Unknown or stale authorizing ruling.",
                            "delta-authorization",
                        )
                elif changed:
                    l.error(
                        "A THE change requires an authorized-by ruling.",
                        "delta-authorization",
                    )
            elif sec == "RENAMED":
                l.consume("to ID")
                l.done()
                target = l.tokens[2].value
                if target in rows or target in touched:
                    l.error(f"Rename target {target} already exists.", "delta-target")
                touched.add(target)
                first = next(t[1] for t in lex_lines(module) if t[0].start == old.start)
                content = (
                    module.text[old.start : first.start]
                    + target
                    + module.text[first.stop : old.stop]
                )
            else:
                if l.peek() == "reason":
                    l.consume("reason S")
                    if not l.tokens[-1].value.strip():
                        l.error("Removal reason is empty.")
                else:
                    l.consume("successor ID")
                    successors.append(l.tokens[-1].value)
                l.done()
                content = ""
            edits.append((old.start, old.stop, content))
        if not count:
            l.error(f"Empty {sec} section.")
    out = module.text
    for start, stop, text in sorted(edits, reverse=True):
        out = out[:start] + text + out[stop:]
    if added:
        out = out.rstrip() + "\n\n" + "\n\n".join(added) + "\n"
    ids = {r.id for r in Parser(module.file, out).module().rows}
    for successor in successors:
        if successor not in ids:
            raise Diagnostic(
                path, 1, 1, "delta-target", f"Missing successor {successor}."
            )
    return out


def lex_lines(module):
    from lexer import lex

    return lex(module.text, module.file)


def validate_graph(document, schema_path):
    """Evaluate the keywords used by the bundled Draft 2020-12 graph schema."""
    schema = read_json(schema_path)

    def check(obj, rule, path):
        def reject(message):
            raise ValueError(f"Invalid graph at {path}: {message}")

        if "$ref" in rule:
            ref = rule["$ref"].split("/")
            if ref[:2] != ["#", "$defs"] or len(ref) != 3:
                reject("unsupported schema reference")
            check(obj, schema["$defs"][ref[2]], path)
        for variant in ("oneOf", "anyOf"):
            if variant not in rule:
                continue
            successes = 0
            for branch in rule[variant]:
                try:
                    check(obj, branch, path)
                    successes += 1
                except ValueError:
                    continue
            if successes == 0 or (variant == "oneOf" and successes != 1):
                reject("incorrect number of matching schema branches")
        types = {
            "object": dict,
            "array": list,
            "string": str,
            "null": type(None),
            "integer": int,
            "boolean": bool,
        }
        if "type" in rule and type(obj) is not types[rule["type"]]:
            reject("wrong JSON type")
        if "const" in rule and (
            obj != rule["const"] or type(obj) is not type(rule["const"])
        ):
            reject("unexpected constant")
        if "enum" in rule and obj not in rule["enum"]:
            reject("unexpected value")
        if isinstance(obj, str) and (
            "pattern" in rule
            and not re.search(rule["pattern"], obj)
            or len(obj) < rule.get("minLength", 0)
            or len(obj) > rule.get("maxLength", len(obj))
        ):
            reject("malformed string")
        if isinstance(obj, list):
            if len(obj) < rule.get("minItems", 0):
                reject("missing items")
            for i, value in enumerate(obj):
                check(value, rule.get("items", {}), f"{path}[{i}]")
        if isinstance(obj, dict):
            if set(rule.get("required", [])) - obj.keys():
                reject("missing property")
            for key, value in obj.items():
                sub = rule.get("properties", {}).get(
                    key, rule.get("additionalProperties", {})
                )
                if sub is False:
                    reject("unexpected property " + key)
                if isinstance(sub, dict):
                    check(value, sub, path + "." + key)

    check(document, schema, "$")
