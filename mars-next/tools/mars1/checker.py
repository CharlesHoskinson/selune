"""Resolve a module DAG, validate obligations and derive closure from audit results."""

import re
from collections import Counter, defaultdict
from dataclasses import dataclass
from pathlib import Path
from typing import NoReturn

from interop import identity, read_json, row_hash, sha, source_rows
from lexer import Diagnostic
from parser import Module, Parser, Row
from quint_bind import verify_quint

OID = re.compile(r"(?:[a-f0-9]{40}|[a-f0-9]{64})\Z")
LEAN_NAME = re.compile(r"[A-Za-z_][A-Za-z0-9_']*(?:\.[A-Za-z_][A-Za-z0-9_']*)*\Z")
VAR = re.compile(r"[A-Za-z_][A-Za-z0-9_']*\Z")


@dataclass
class Node:
    row: Row
    module: Module
    prefix: str
    module_hash: str

    @property
    def id(self):
        return self.prefix + self.row.id

    def fail(self, code, msg, key=None) -> NoReturn:
        t = (
            self.row.locations[key][0][0]
            if key in self.row.locations
            else self.row.token
        )
        raise Diagnostic(self.module.file, t.line, t.col, code, msg, self.id)


def names(row, key):
    return [x for group in row.fields.get(key, []) for x in group if x != ","]


def subjects(row):
    return [
        *[(a, c) for a, _, c in row.fields.get("subject", [])],
        *[(f[1], f[3]) for f in row.fields.get("FOR", [])],
    ]


def pin(base, name, digest):
    p = (base / name).resolve()
    if sha(p.read_bytes()) != digest:
        raise ValueError(f"Stale file hash for {name}")
    return p


class Check:
    def __init__(self, path, fresh=False, text=None, gates=None):
        self.path = Path(path).resolve()
        self.fresh = fresh
        self.nodes = {}
        self.modules = {}
        self.imports = []
        self.lean = {}
        self.lean_pins = {}
        self.rulings = {}
        self.sources = {}
        self.source_paths = {}
        self.ruling_paths = {}
        self.constants = defaultdict(set)
        self.covers = defaultdict(list)
        self.covered = defaultdict(list)
        self.stale = []
        self.edges = []
        self.quint = {}
        self.states = {}
        self.gates = []
        self.audited = set()
        self.root = self.load(self.path, "", [], text)
        for node in self.nodes.values():
            self.validate(node)
        self.check_cycles()
        self.check_leaks()
        self.check_catalogs()
        self.read_gates(Path(gates) if gates else self.path.parent / "gates")

    def load(self, path, prefix, chain, text=None):
        if path in chain:
            raise Diagnostic(path, 1, 1, "import-cycle", "Cyclic MARS import.")
        m = Parser(path, text).module()
        digest = sha(path.read_bytes() if text is None else text.encode())
        self.modules[prefix] = m
        labels = set()
        for row in m.rows:
            if row.id in labels or prefix + row.id in self.nodes:
                raise Diagnostic(
                    path,
                    row.token.line,
                    row.token.col,
                    "duplicate-id",
                    "Ambiguous row " + row.id,
                    row.id,
                )
            self.nodes[prefix + row.id] = Node(row, m, prefix, digest)
            labels.add(row.id)
        used = set()
        for tokens in m.directives:
            f = [t.value for t in tokens]
            key = f[0]
            try:
                if key == "source":
                    source = (path.parent / f[2]).resolve()
                    selector = f[4:] if f[1] == "markdown" else f[3:]
                    if f[1] == "drwatt" and selector:
                        selector[1] = (path.parent / selector[1]).resolve()
                    for uid, info in source_rows(source, f[1], selector).items():
                        idx = (prefix, uid)
                        if idx in self.sources:
                            raise ValueError("Duplicate source id " + uid)
                        self.sources[idx] = info
                        self.source_paths[idx] = f[2]
                    continue
                if (key, f[1]) in used:
                    raise ValueError("Duplicate directive " + f[1])
                used.add((key, f[1]))
                artifact = pin(path.parent, f[3], f[5])
                if key == "import":
                    if f[1] in labels:
                        raise ValueError("Import alias collides with a row")
                    sub = self.load(artifact, prefix + f[1] + ".", [*chain, path])
                    self.imports.append(
                        {
                            "alias": prefix + f[1],
                            "module": sub.name,
                            "path": f[3],
                            "sha256": f[5],
                        }
                    )
                if key == "lean-import":
                    if not LEAN_NAME.fullmatch(f[1]) or f[1] in {
                        "MarsAudit",
                        "MarsGenerated",
                    }:
                        raise ValueError("Invalid or reserved Lean module name " + f[1])
                    if f[1] in self.lean and self.lean[f[1]] != artifact:
                        raise ValueError("Ambiguous Lean module " + f[1])
                    self.lean[f[1]] = artifact
                    self.lean_pins[artifact] = f[5]
                if key == "ruling":
                    self.rulings[prefix + f[1]] = f[5]
                    self.ruling_paths[prefix + f[1]] = f[3]
            except (KeyError, TypeError, AttributeError, ValueError, OSError) as exc:
                rule = (
                    "source"
                    if key == "source"
                    else "stale-import"
                    if key == "import"
                    else "stale-pin"
                )
                raise Diagnostic(
                    path, tokens[0].line, tokens[0].col, rule, str(exc)
                ) from exc
        return m

    def resolve(self, n: Node, value, kind, key) -> Node:
        target = self.nodes.get(n.prefix + value)
        if target is None or (kind and target.row.kind not in kind):
            n.fail("unknown-ref", f"Unknown or wrong-kind reference {value}.", key)
        assert target is not None  # fail() above raises a source diagnostic.
        edge = {"from_": n.id, "kind": key.lower(), "to": target.id}
        edge["from"] = edge.pop("from_")
        if edge not in self.edges:
            self.edges.append(edge)
        return target

    def validate(self, n):
        r = n.row
        f = r.fields

        def require(*keys):
            for key in keys:
                if key not in f:
                    n.fail("required-field", "Missing " + key + ".")

        for field in [
            "subject",
            "WHERE",
            "FOR",
            "drop",
            "FIELD",
            "LAW",
            "models",
            "conjunction",
            "mutant",
            "extract",
            "rebinds",
        ]:
            keys = [v[1 if field == "FOR" else 0] for v in f.get(field, [])]
            if len(keys) != len(set(keys)):
                n.fail("duplicate-key", "Duplicate named " + field + " entry.", field)
        if len(dict(subjects(r))) != len(subjects(r)) or any(
            not VAR.fullmatch(x) for x, _ in subjects(r)
        ):
            n.fail("subject-mismatch", "Repeated or invalid Lean binder.")
        for field in ("pin", "also-read"):
            for _, oid in f.get(field, []):
                if not OID.fullmatch(oid):
                    n.fail(
                        "revision", "A revision requires a full Git object id.", field
                    )
        prose = [r.title]
        for key in (
            "intent",
            "note",
            "THE",
            "fidelity",
            "trivial",
            "status",
            "rebinds",
            "trace",
        ):
            prose.extend(
                t.value
                for line in r.locations.get(key, [])
                for t in line
                if t.kind == "string"
            )
        for text in prose:
            for kind, ref in re.findall(r"@(row|ruling)\(([^)]*)\)", text):
                if kind == "row":
                    self.resolve(n, ref, None, "row")
                elif n.prefix + ref not in self.rulings:
                    n.fail("unknown-ref", "Unknown ruling " + ref)
                else:
                    self.edges.append(
                        {"from": n.id, "kind": "ruling", "to": n.prefix + ref}
                    )
        for index, vals in enumerate(f.get("covers", [])):
            for uid in (
                [vals[0]]
                if len(vals) == 3 and vals[1] == "digest"
                else [x for x in vals if x != ","]
            ):
                idx = (n.prefix, uid)
                if idx not in self.sources:
                    n.fail(
                        "unknown-source", "Unknown covered identity " + uid, "covers"
                    )
                label, actual, obsolete = self.sources[idx]
                digest = vals[2] if len(vals) == 3 and vals[1] == "digest" else None
                if actual != digest or obsolete:
                    self.stale.append(
                        {
                            "file": str(n.module.file),
                            "line": r.locations["covers"][index][0].line,
                            "col": r.locations["covers"][index][0].col,
                            "code": "stale-source",
                            "block": n.id,
                            "severity": "error",
                            "message": f"Changed requirement {label}.",
                            "hint": "Review the revised statement and bind its current statement_digest.",
                        }
                    )
                if n.id in self.covered[idx]:
                    n.fail(
                        "duplicate-cover", "Repeated covers identity " + uid, "covers"
                    )
                self.covers[n.id].append({"uid": uid, "digest": digest})
                self.covered[idx].append(n.id)
        for key, kinds in {
            "USES": {"requirement"},
            "GIVEN": {"statement", "assumption"},
            "trust": {"trust"},
            "backs": {"requirement", "statement"},
            "instantiation": {"requirement"},
            "refutes": {"requirement", "statement"},
            "admits": {"statement", "assumption"},
        }.items():
            refs = names(r, key)
            if len(refs) != len(set(refs)):
                n.fail("duplicate-ref", "Duplicate reference in " + key, key)
            for ref in refs:
                dep = self.resolve(n, ref, kinds, key)
                if key in {"USES", "GIVEN"}:
                    self.check_subjects(n, dep, ref)
                    if dep.row.scalar("status") == "refuted":
                        n.fail("refuted-premise", ref + " is refuted.", key)
        for field in ("proof", "witness", "drop", "LAW", "FIELD"):
            if r.kind not in {"requirement", "statement"}:
                continue
            for v in f.get(field, []):
                decl = v[1] if field in {"drop", "proof"} else v[0]
                if not LEAN_NAME.fullmatch(decl):
                    n.fail(
                        "lean-name",
                        "Expected a named Lean declaration, got " + repr(decl),
                        field,
                    )
        for field in ("trivial", "owner", "note", "intent"):
            if any(not line[0].strip() for line in f.get(field, [])):
                n.fail("empty-field", "Blank " + field, field)
        self.states[n.id] = "recorded"
        if r.kind == "requirement":
            require("status")
            if r.one("THE"):
                self.requirement(n)
            elif (
                r.scalar("status") == "open" and r.one("intent") and not r.one("proof")
            ):
                self.states[n.id] = "open"
            else:
                n.fail("required-field", "Missing THE or open intent.")
        elif r.kind == "statement":
            require("status", "lean")
            st = r.scalar("status")
            if st in {"proved", "refuted"} and not r.one("proof"):
                n.fail("proof", "A proved statement requires an audited binding.")
            if r.one("proof") and st not in {"proved", "refuted"}:
                n.fail(
                    "proof-status", "Only proved/refuted statements may bind a proof."
                )
            self.states[n.id] = {
                "assumed": "assumed",
                "refuted": "owed",
                "claimed": "open",
                "proved": "owed",
                "open": "open",
            }[st]
        elif r.kind == "assumption":
            require("cites", "instantiation")
            if not all(x.strip() for x in r.one("cites")):
                n.fail("assumption", "Incomplete citation.", "cites")
            self.states[n.id] = "assumed"
        elif r.kind == "quint":
            require("file", "version", "checks", "main", "mode")
            self.model(n)
        elif r.kind == "evidence":
            require("kind", "label")
            self.evidence(n)
        elif r.kind == "policy":
            require("THE")
        elif r.kind == "constants":
            self.constants[n.prefix].update(map(int, names(r, "math")))
            for _, _, src, _, digest in f.get("extract", []):
                try:
                    path, line = src.rsplit(":", 1)
                    lines = (
                        pin(n.module.file.parent, path, digest).read_text().splitlines()
                    )
                    if (
                        int(line) < 1
                        or len(re.findall(r"(?<!\w)[0-9]+(?!\w)", lines[int(line) - 1]))
                        != 1
                    ):
                        raise ValueError(
                            "Expected one unambiguous natural literal at extraction line"
                        )
                    self.constants[n.prefix].add(
                        int(re.findall(r"(?<!\w)[0-9]+(?!\w)", lines[int(line) - 1])[0])
                    )
                except (ValueError, IndexError, OSError) as exc:
                    n.fail("constants", str(exc), "extract")
        if (
            "note" in f
            and not r.one("proof")
            and any(
                re.search(r"\b(proves|closed|kernel-proves)\b", v[0], re.IGNORECASE)
                for v in f["note"]
            )
        ):
            n.fail(
                "note-overclaim", "Proof claim in note lacks a proof binding.", "note"
            )

    def check_subjects(self, n, dep, ref):
        child = {name: typ for name, _, typ in n.row.fields.get("subject", [])}
        rename = {}
        for a, _, b, why in n.row.fields.get("rebinds", []):
            if a.startswith(ref + "."):
                if not why.strip() or a[len(ref) + 1 :] not in dict(subjects(dep.row)):
                    n.fail("subject-mismatch", "Invalid rebind " + a, "rebinds")
                rename[a[len(ref) + 1 :]] = b
        for x, _, t in dep.row.fields.get("subject", []):
            if rename.get(x, x) not in child:
                n.fail(
                    "subject-mismatch",
                    f"{ref}.{x} requires a shared subject of type {t}.",
                )

    def requirement(self, n):
        r = n.row
        status = r.scalar("status")
        the = r.one("THE")
        verb = the[2]
        proof = r.one("proof")
        veil = proof and proof[0] == "veil"
        if not LEAN_NAME.fullmatch(the[0]):
            n.fail("lean-name", "THE requires a Lean declaration name.", "THE")
        if identity(r)["the_form"] == "prose" and re.match(
            r"(?:implement|ensure|calculate|compute|bound|verify|check|construct)\b",
            the[3],
            re.IGNORECASE,
        ):
            n.fail("imperative-the", "Use a truth-valued proposition or intent.", "THE")
        if identity(r)["the_form"] == "prose" and status != "open":
            n.fail("prose-the", "Only open rows allow a prose THE.", "THE")
        if r.scalar("role") == "gap" and not r.scalar("owner"):
            n.fail("gap-owner", "A gap row requires an owner.")
        if r.one("BY") and r.scalar("BY") == "CHECKER":
            v = r.one("BY")
            if not all(LEAN_NAME.fullmatch(v[i]) for i in (1, 3)):
                n.fail(
                    "checker-binding", "Invalid checker or soundness declaration.", "BY"
                )
            try:
                pin(n.module.file.parent, v[5], v[7])
            except (OSError, ValueError) as exc:
                n.fail("stale-pin", str(exc), "BY")
        if status == "blocked" and (not r.one("owner") or not r.one("due")):
            n.fail("blocked-owner", "A blocked row requires owner and due.")
        if (
            status == "signature"
            and not r.one("trivial")
            and r.scalar("conclusion") in {"True", "(True)"}
        ):
            n.fail(
                "closed-prop",
                "A signature cannot use a True placeholder.",
                "conclusion",
            )
        if status == "signature" and not r.one("conclusion"):
            n.fail("typed-conclusion", "A signature requires a typed conclusion.")

        if proof and status != "stubbed":
            n.fail(
                "proof-status", "Only a stubbed requirement may bind a proof.", "proof"
            )
        if verb == "REFUSE" and the[-1] == "ONLY" and not r.one("WHERE"):
            n.fail("refusal", "An exact refusal requires a named trigger.", "THE")
        if the[2:] == ["DEFINE", "STRUCTURE"] and not r.one("FIELD"):
            n.fail("field", "DEFINE STRUCTURE requires its ordered FIELD entries.")
        if r.one("FIELD") and the[2:] != ["DEFINE", "STRUCTURE"]:
            n.fail("field", "FIELD requires DEFINE STRUCTURE.", "FIELD")
        if r.one("LAW") and verb != "DEFINE":
            n.fail("law", "LAW requires DEFINE.", "LAW")
        if (verb == "CERTIFY") != bool(r.one("BY")):
            n.fail("certify", "CERTIFY requires BY and BY requires CERTIFY.")
        if r.one("waiver") and n.prefix + r.scalar("waiver") not in self.rulings:
            n.fail("waiver", "A waiver requires a pinned ruling.", "waiver")
        if status == "stubbed" and verb != "DEFINE" and not r.one("trivial"):
            obj = the[3]
            if not veil and not any(
                re.search(r"(?<![\w'])" + re.escape(x) + r"(?![\w'])", obj)
                for x, _ in subjects(r)
            ):
                n.fail(
                    "closed-prop", "The conclusion has no subject dependency.", "THE"
                )
            if not veil and not r.one("witness"):
                n.fail(
                    "missing-witness", "A stubbed row requires an antecedent witness."
                )
            need = {p[0] for p in r.fields.get("WHERE", [])}
            drops = {d[0] for d in r.fields.get("drop", [])}
            if need != drops:
                n.fail(
                    "missing-drop",
                    "Drop controls must name exactly the WHERE premises.",
                )
        if veil:
            model = self.resolve(n, proof[4], {"quint"}, "proof")
            if (
                not model.row.one("ir")
                or not model.row.one("proofs")
                or proof[6] not in names(model.row, "checks")
                or r.scalar("scope", "model") != "model"
                or the[2:] != ["PROVE", "holds% " + proof[6]]
                or any(
                    k in r.fields for k in ("WHERE", "FOR", "subject", "USES", "GIVEN")
                )
                or [proof[6], r.id] not in model.row.fields.get("models", [])
            ):
                n.fail(
                    "veil-binding",
                    "The proof must bind the exact mapped Quint invariant and pinned IR and proofs.",
                    "proof",
                )
        if any(
            a.rsplit(".", 1)[0] not in [*names(r, "USES"), *names(r, "GIVEN")]
            for a, _, _, _ in r.fields.get("rebinds", [])
        ):
            n.fail(
                "subject-mismatch",
                "Rebinding must reference a declared dependency.",
                "rebinds",
            )
        self.states[n.id] = {
            "open": "open",
            "blocked": "blocked",
            "signature": "owed",
            "stubbed": "owed",
        }[status]

    def model(self, n):
        r = n.row
        try:
            from quint_exercise import _bounds

            _bounds(r.fields, r.scalar("mode"))
            self.quint[n.id] = verify_quint(n.module.file.parent, r.fields, self.fresh)
            for group in r.fields.get("mutant", []):
                pin(n.module.file.parent, group[2], group[4])
                if not set(group[7:]) - {","} <= set(names(r, "checks")):
                    raise ValueError("Unknown mutant invariant")
        except (ValueError, OSError) as exc:
            n.fail("quint", str(exc))
        checks = set(names(r, "checks"))
        for inv, ref in r.fields.get("models", []):
            self.resolve(n, ref, {"requirement"}, "models")
            if inv not in checks:
                n.fail("quint", "Unknown invariant " + inv, "models")
        for name, _, *parts in r.fields.get("conjunction", []):
            if (
                name not in dict(r.fields.get("models", []))
                or not set(parts) - {","} <= checks
            ):
                n.fail(
                    "conjunction",
                    "Conjunction requires a named model row and checked components.",
                )
        if "inv_all" in checks and not any(
            v[0] == "inv_all" for v in r.fields.get("conjunction", [])
        ):
            n.fail("conjunction", "A combined invariant requires a named conjunction.")

    def evidence(self, n):
        r = n.row
        self.states[n.id] = "evidence"
        kind = r.scalar("kind")
        if kind == "conformance" and not r.one("conforms"):
            n.fail(
                "conforms",
                "Conformance evidence needs a model, trace directory and named adapter.",
            )
        if kind == "counterexample" and not r.one("refutes"):
            n.fail("refutes", "Counterexample evidence must identify its refuted row.")
        if kind in {"model-check", "simulation"}:
            mode = r.scalar("mode")
            if not r.one("checks") or not mode or not r.one("tool"):
                n.fail(
                    "evidence",
                    "Model observations require checks, tool and search mode.",
                )
            if kind == "model-check" and r.scalar("tool") not in {
                "veil.mc",
                "apalache",
                "tlc",
            }:
                n.fail("evidence", "Unknown model-check backend.", "tool")
            from quint_exercise import _bounds

            try:
                _bounds(r.fields, mode)
            except ValueError as exc:
                n.fail("evidence", str(exc), "bounds")
        if r.scalar("label") == "measured" and not r.one("receipt"):
            n.fail("missing-receipt", "Measured evidence needs receipt and tree.")
        try:
            if v := r.one("receipt"):
                receipt = pin(n.module.file.parent, v[0], v[2])
                if not OID.fullmatch(v[4]) or [
                    s for s in receipt.read_text().splitlines() if s.startswith("TREE ")
                ] != ["TREE " + v[4]]:
                    raise ValueError("Receipt TREE disagrees with the evidence")
            if v := r.one("itf"):
                trace = read_json(pin(n.module.file.parent, v[0], v[2]))
                if not isinstance(trace.get("states"), list) or not trace["states"]:
                    raise ValueError("ITF trace requires a nonempty states array")
            if (r.one("refutes") or r.scalar("kind") == "counterexample") and not r.one(
                "itf"
            ):
                raise ValueError("Counterexample requires a pinned ITF file")
            if v := r.one("conforms"):
                self.resolve(n, v[0], {"quint"}, "conforms")
                if not (n.module.file.parent / v[2]).is_dir() or not re.fullmatch(
                    r"[A-Za-z][A-Za-z0-9_.-]*", v[4]
                ):
                    raise ValueError(
                        "Conformance requires a trace directory and runner"
                    )
            for key in ("checks", "witness", "state-constraint"):
                for v in names(r, key):
                    model, _, decl = v.rpartition(".")
                    q = self.resolve(n, model, {"quint"}, key)
                    if decl not in names(q.row, key):
                        raise ValueError("Unknown model predicate " + v)
        except (OSError, ValueError, TypeError, AttributeError) as exc:
            n.fail("evidence", str(exc))

    def check_cycles(self):
        active, done = set(), set()

        def visit(n):
            if n.id in active:
                n.fail("cycle", "Cyclic typed premise graph.")
            if n.id not in done:
                active.add(n.id)
                for ref in names(n.row, "USES") + names(n.row, "GIVEN"):
                    visit(self.nodes[n.prefix + ref])
                done.add(n.id)
                active.remove(n.id)

        for n in self.nodes.values():
            visit(n)

    def check_leaks(self):
        for n in self.nodes.values():
            given = {n.prefix + ref for ref in names(n.row, "GIVEN")}
            for ref in names(n.row, "USES"):
                parent = self.nodes[n.prefix + ref]
                missing = {
                    parent.prefix + g for g in names(parent.row, "GIVEN")
                } - given
                if missing:
                    n.fail(
                        "given-leak",
                        f"USES {ref} omits GIVEN {', '.join(sorted(missing))}.",
                        "USES",
                    )

    def check_catalogs(self):
        allowed = set()
        for n in self.nodes.values():
            if n.row.kind == "trust":
                for id_ in names(n.row, "admits"):
                    if n.prefix + id_ in allowed:
                        n.fail(
                            "trust-catalog",
                            "Statement admitted more than once.",
                            "admits",
                        )
                    allowed.add(n.prefix + id_)
        for n in self.nodes.values():
            admitted = {
                self.nodes[n.prefix + t].prefix + a
                for t in names(n.row, "trust")
                for a in names(self.nodes[n.prefix + t].row, "admits")
            }
            for ref in names(n.row, "GIVEN"):
                dep = self.nodes[n.prefix + ref]
                if self.states[dep.id] == "assumed" and dep.id not in admitted:
                    n.fail(
                        "trust-catalog",
                        "GIVEN assumption is outside this row's named trust set.",
                        "GIVEN",
                    )
            if self.states[n.id] == "assumed" and n.id not in allowed:
                n.fail(
                    "trust-catalog", "An assumption requires an explicit catalog entry."
                )

    def read_gates(self, dir_):
        for path in sorted(dir_.glob("*.json")):
            try:
                record = read_json(path)
                n = self.nodes.get(record["row"])
                if (
                    set(record)
                    != {
                        "schema_version",
                        "module",
                        "row",
                        "row_hash",
                        "module_sha256",
                        "seat",
                        "family",
                        "verdict",
                    }
                    or type(record["schema_version"]) is not int
                    or record["schema_version"] != 1
                    or record["verdict"] not in {"PASS", "FAIL", "ABSTAIN"}
                    or not all(
                        isinstance(record[k], str) and record[k].strip()
                        for k in ("module", "row", "family", "seat")
                    )
                    or not all(
                        re.fullmatch(r"[A-Za-z][A-Za-z0-9_.-]*", record[k])
                        for k in ("row", "module")
                    )
                    or not all(
                        re.fullmatch("[0-9a-f]{64}", record[k])
                        for k in ("row_hash", "module_sha256")
                    )
                ):
                    raise ValueError("Malformed review record")
                current = bool(
                    n
                    and record["module"] == self.root.name
                    and record["row_hash"] == row_hash(n.row)
                    and record["module_sha256"] == n.module_hash
                    and not self.stale
                )
                self.gates.append(
                    dict(record, freshness="CURRENT" if current else "STALE")
                )
            except (KeyError, TypeError, OSError, ValueError) as exc:
                raise Diagnostic(path, 1, 1, "gate", str(exc)) from exc

    def scope(self, n):
        proof = n.row.one("proof")
        return n.row.scalar(
            "scope", "model" if proof and proof[0] == "veil" else "implementation"
        )

    def graph(self):
        rows = []
        for key, n in self.nodes.items():
            row = n.row
            status = (
                "stale-source"
                if any(d["block"] == key for d in self.stale)
                else self.states[key]
            )
            rows.append(
                dict(
                    identity(row),
                    id=key,
                    local_id=row.id,
                    module_sha256=n.module_hash,
                    hash=row_hash(row),
                    priority=row.scalar("priority", "MUST"),
                    scope=self.scope(n),
                    status=status,
                    uses=[n.prefix + u for u in names(row, "USES")],
                    covers=self.covers[key],
                )
            )
        return {
            "schema_version": 1,
            "module": self.root.name,
            "version": self.root.version,
            "imports": self.imports,
            "rows": rows,
            "edges": self.edges,
            "rulings": [
                {"id": k, "path": self.ruling_paths[k], "sha256": v}
                for k, v in self.rulings.items()
            ],
            "sources": [
                {
                    "uid": k[1],
                    "label": v[0],
                    "digest": v[1],
                    "module": k[0].rstrip("."),
                    "path": self.source_paths[k],
                }
                for k, v in self.sources.items()
            ],
        }

    def coverage(self):
        def observations(rows):
            out = []
            for n in self.nodes.values():
                if n.row.kind != "evidence" or not (
                    n.id in rows
                    or {n.prefix + r for r in names(n.row, "backs")} & set(rows)
                ):
                    continue
                r = n.row
                out.append(
                    {
                        "evidence": n.id,
                        "kind": r.scalar("kind"),
                        "label": r.scalar("label"),
                        "tool": r.scalar("tool"),
                        "mode": r.scalar("mode"),
                        "bounds": r.one("bounds", []),
                        "witness": r.scalar("witness"),
                        "state_constraint": r.scalar("state-constraint"),
                    }
                )
            return out

        return [
            {
                "id": v[0],
                "uid": k[1],
                "module": self.modules[k[0]].name,
                "digest": v[1],
                "rows": self.covered[k],
                "observations": observations(self.covered[k]),
                "priorities": sorted(
                    {
                        self.nodes[r].row.scalar("priority", "MUST")
                        for r in self.covered[k]
                    }
                ),
            }
            for k, v in self.sources.items()
        ]

    def status(self):
        counts = defaultdict(lambda: defaultdict(Counter))
        blockers = []
        for r in self.graph()["rows"]:
            if r["kind"] != "requirement":
                continue
            counts[r["priority"]][r["scope"]][r["status"]] += 1
            if r["status"] not in {"model-proved", "implementation-proved"} and (
                r["priority"] == "MUST"
                or r["priority"] == "SHOULD"
                and not self.nodes[r["id"]].row.one("waiver")
            ):
                blockers.append(r["id"])
        unconditional = {
            k
            for k, v in self.states.items()
            if v in {"model-proved", "implementation-proved"}
        }
        conditional = sorted(
            n
            for n in self.audited - unconditional
            if self.nodes[n].row.kind == "requirement"
        )
        return {
            "counts": counts,
            "release_ready": not blockers and not self.stale,
            "blockers": blockers,
            "gates": self.gates,
            "closure": {
                "unconditional": sorted(unconditional),
                "under_premises": conditional,
            },
        }
