"""Recursive-descent parser. Every field production consumes one complete logical line."""

import re
from dataclasses import dataclass, field
from pathlib import Path

from lexer import Diagnostic, Token, lex

ID = re.compile(r"[A-Za-z][A-Za-z0-9_.-]*\Z")
SEMVER = re.compile(
    r"(?:0|[1-9][0-9]*)(?:\.(?:0|[1-9][0-9]*)){2}(?:-[A-Za-z0-9-]+(?:\.[A-Za-z0-9-]+)*)?(?:\+[A-Za-z0-9-]+(?:\.[A-Za-z0-9-]+)*)?\Z",
    re.ASCII,
)
HEX = re.compile("[a-f0-9]{64}\\Z")
DIGEST = re.compile("sha256-ears-utf8-v1:[a-f0-9]{64}\\Z")
EXT = re.compile(r"x-[a-z][a-z0-9-]*\.[A-Za-z][A-Za-z0-9_.-]*")
KINDS = {
    "requirement",
    "statement",
    "assumption",
    "trust",
    "policy",
    "evidence",
    "quint",
    "constants",
}


@dataclass
class Row:
    kind: str
    id: str
    title: str
    token: Token
    start: int
    stop: int = 0
    fields: dict = field(default_factory=dict)
    locations: dict = field(default_factory=dict)

    def one(self, key, default=None):
        values = self.fields.get(key)
        return values[0] if values else default

    def scalar(self, key, default=None):
        values = self.one(key)
        return values[0] if values else default


@dataclass
class Module:
    file: Path
    text: str
    name: str
    version: str
    rows: list = field(default_factory=list)
    directives: list = field(default_factory=list)


class Line:
    def __init__(self, tokens, file, block=None):
        self.tokens, self.file, self.block = tokens, file, block
        self.i = 0

    def error(self, message, code="syntax"):
        tok = self.tokens[min(self.i, len(self.tokens) - 1)]
        raise Diagnostic(self.file, tok.line, tok.col, code, message, self.block)

    def peek(self):
        return self.tokens[self.i].value if self.i < len(self.tokens) else None

    def take(self, *options, kind=None, pattern=None):
        if self.i >= len(self.tokens):
            self.error(
                "Incomplete field. Expected "
                + (" or ".join(options) or kind or "value")
            )
        t = self.tokens[self.i]
        if (
            (options and (t.value not in options or t.kind not in ("word", "punct")))
            or (kind and t.kind != kind)
            or (pattern and not pattern.fullmatch(t.value))
        ):
            self.error(
                f"Expected {' or '.join(options) or kind or 'value'}, found {t.value!r}."
            )
        self.i += 1
        return t.value

    def consume(self, spec):
        for part in spec.split():
            if part == "ID":
                self.take(kind="word", pattern=ID)
            elif part == "S":
                self.take(kind="string")
            elif part == "H":
                self.take(kind="string", pattern=HEX)
            elif part == "T":
                self.take(kind="term", pattern=re.compile(".+", re.DOTALL))
            elif part == "N":
                self.take(kind="word", pattern=re.compile(r"0|[1-9][0-9]*"))
            elif part == "LIST":
                self.ids()
            elif part == "BOUNDS":
                self.bounds()
            else:
                self.take(*part.split("|"))

    def ids(self, item="ID"):
        self.consume(item)
        while self.peek() == ",":
            self.consume(", " + item)

    def bounds(self):
        self.consume("{ ID = N")
        while self.peek() == ",":
            self.consume(", ID = N")
        self.consume("}")

    def done(self):
        if self.i != len(self.tokens):
            self.error(
                "Unexpected trailing token " + repr(self.peek()), "trailing-token"
            )


COMMON = {"note": "S"}
TRACE = {"trace": "S", "pin": "ID S", "also-read": "ID S"}
TABLE = {
    "requirement": dict(
        TRACE,
        role="gap",
        intent="S",
        subject="ID : T",
        scope="model|implementation",
        priority="MUST|SHOULD|MAY",
        grade="KNOWN|NEW-ROUTINE|NEW-PLAUSIBLE|OPEN-HARD",
        WHERE="ID : T",
        USES="LIST",
        GIVEN="LIST",
        rebinds="ID to ID S",
        conclusion="T",
        witness="T",
        drop="ID T",
        trivial="S",
        trust="LIST",
        waiver="ID",
        FIELD="T : T",
        LAW="T : T",
    ),
    "statement": dict(
        TRACE,
        status="open|claimed|assumed|proved|refuted",
        subject="ID : T",
        lean="T",
        trust="LIST",
    ),
    "assumption": dict(
        TRACE,
        subject="ID : T",
        cites="S version S theorem S proposition T",
        instantiation="ID",
    ),
    "trust": dict(
        smt="ID S trusted|replayed",
        **{"model-checker": "ID S bounded BOUNDS"},
        compiler="native_decide",
        axiom="T",
        flag="extern|implemented_by|unsafe|partial T",
        admits="LIST",
    ),
    "quint": dict(
        file="S sha256 H",
        main="ID",
        version="S",
        checks="LIST",
        witness="ID",
        **{"state-constraint": "ID"},
        mode="bounded|exhaustive|simulation",
        bounds="BOUNDS",
        ir="S sha256 H",
        proofs="S sha256 H",
        mutant="S file S sha256 H expect violates LIST",
        models="ID ID",
        conjunction="ID = LIST",
    ),
    "constants": {"extract": "ID from S sha256 H"},
    "policy": {},
    "evidence": dict(
        TRACE,
        label="measured|derived|design|historical",
        tool="ID",
        mode="bounded|exhaustive|simulation",
        bounds="BOUNDS",
        checks="LIST",
        witness="ID",
        **{"state-constraint": "ID"},
        refutes="ID",
        itf="S sha256 H",
        conforms="ID trace-dir S runner S",
        backs="LIST",
        receipt="S sha256 H tree S",
    ),
}
REPEATED = {
    "subject",
    "FOR",
    "WHERE",
    "drop",
    "covers",
    "rebinds",
    "also-read",
    "note",
    "FIELD",
    "LAW",
    "extract",
    "mutant",
    "models",
    "axiom",
    "flag",
    "smt",
    "model-checker",
    "conjunction",
}


def parse_field(line, kind):
    key = line.take(kind="word")
    table = COMMON | TABLE[kind]
    if key in table:
        line.consume(table[key])
    elif key == "kind" and kind == "evidence":
        if (line.peek() or "").startswith("x-"):
            line.take(kind="word", pattern=EXT)
        else:
            line.consume(
                "model-check|simulation|test|key-check|lab-run|counterexample|conformance"
            )
    elif key == "status" and kind == "requirement":
        if line.peek() == "blocked":
            line.consume("blocked S")
        else:
            line.consume("open|signature|stubbed")
    elif key == "due" and kind == "requirement":
        line.take(kind="word", pattern=re.compile(r"unset|[0-9]{4}-[0-9]{2}-[0-9]{2}"))
    elif key == "owner" and kind == "requirement":
        if line.i < len(line.tokens) and line.tokens[line.i].kind == "string":
            line.consume("S")
        else:
            line.consume("unset")
    elif key == "FOR" and kind == "requirement":
        q = line.take("ALL", "SOME", "EVENTUALLY", "FREQUENTLY")
        line.consume("ID : T")
        if q == "SOME":
            if line.peek() == "INEFFECTIVE":
                line.consume("INEFFECTIVE")
            else:
                line.consume(": = T EFFECTIVE|EXPLICIT")
        if q in {"EVENTUALLY", "FREQUENTLY"}:
            line.consume("IN T")
    elif key == "USING" and kind == "requirement":
        line.consume("ONLY {")
        if line.peek() != "}":
            line.ids()
        line.consume("}")
    elif key == "fidelity" and kind == "requirement":
        if line.peek() == "exact":
            line.consume("exact")
        else:
            line.consume("equivalent|strengthened|weakened S")
    elif key == "THE" and kind == "requirement":
        line.consume("T SHALL")
        verb = line.take("PROVE", "REFUSE", "ACCEPT", "REFUTE", "CERTIFY", "DEFINE")
        if verb == "DEFINE":
            if line.peek() == "STRUCTURE":
                line.consume("STRUCTURE")
            else:
                if line.peek() == "INSTANCE":
                    line.consume("INSTANCE")
                line.consume(": T")
                if line.peek() == ":":
                    line.consume(": = T")
        else:
            if line.i < len(line.tokens) and line.tokens[line.i].kind == "string":
                line.consume("S")
            else:
                line.consume("T")
            if verb == "REFUSE" and line.peek() == "ONLY":
                line.consume("ONLY")
    elif key == "THE" and kind == "policy":
        line.consume("MODULE SHALL NOT")
        if line.peek() == "DEPEND":
            line.consume("DEPEND ON T")
        elif line.peek() == "DECLARE":
            line.consume("DECLARE axioms")
        else:
            line.consume("USE T")
    elif key == "covers" and kind in {"requirement", "statement", "evidence"}:
        if line.i < len(line.tokens) and line.tokens[line.i].kind == "string":
            line.consume("S digest")
            line.take(kind="string", pattern=DIGEST)
        else:
            line.consume("LIST")
    elif key == "proof" and kind in {"requirement", "statement"}:
        if line.peek() == "veil" and kind == "requirement":
            line.consume("veil T from quint ID invariant ID")
        else:
            line.consume("lean T")
    elif key == "error" and kind in {"requirement", "statement", "assumption"}:
        if line.peek() == "bounded":
            line.consume("bounded T bits|probability")
        else:
            line.consume("exact|negligible")
    elif key == "BY" and kind == "requirement":
        if line.peek() == "CHECKER":
            line.consume("CHECKER T SOUND T ON S SHA256 H")
        else:
            line.consume("KERNEL|COMPILER")
    elif key == "math" and kind == "constants":
        line.ids("N")
    elif EXT.fullmatch(key):
        line.consume("S")
    else:
        line.error(f"Unknown {kind} field {key!r}.", "unknown-field")
    line.done()
    return key


class Parser:
    def __init__(self, file, text=None):
        self.file = Path(file)
        self.text = (
            (self.file.read_text(encoding="utf-8") if text is None else text)
            .replace("\r\n", "\n")
            .replace("\r", "\n")
        )
        self.lines = list(lex(self.text, self.file))
        self.i = 0

    def pop(self, block=None):
        if self.i >= len(self.lines):
            raise Diagnostic(
                self.file,
                self.text.count("\n") + 1,
                1,
                "unexpected-eof",
                "Expected another line.",
                block,
            )
        t = self.lines[self.i]
        self.i += 1
        return Line(t, self.file, block)

    def header(self):
        line = self.pop()
        line.consume("mars 1.0")
        line.done()

    def row(self, line):
        kind = line.take(*sorted(KINDS))
        id_ = line.take(kind="word", pattern=ID)
        line.block = id_
        title = line.take(kind="string") if line.peek() != ":" else ""
        line.consume(":")
        line.done()
        row = Row(kind, id_, title, line.tokens[0], line.tokens[0].start)
        while True:
            l = self.pop(id_)
            if l.peek() == "end":
                l.consume("end")
                l.done()
                row.stop = l.tokens[-1].stop
                return row
            key = parse_field(l, kind)
            if key in row.fields and key not in REPEATED:
                l.error(f"Duplicate singleton field {key!r}.", "duplicate-key")
            row.fields.setdefault(key, []).append([t.value for t in l.tokens[1:]])
            row.locations.setdefault(key, []).append(l.tokens)

    def module(self):
        self.header()
        line = self.pop()
        line.consume("module ID version")
        version = line.take(kind="word", pattern=SEMVER)
        if "-" in version.split("+")[0] and any(
            re.fullmatch(r"0[0-9]+", part)
            for part in version.split("+")[0].split("-", 1)[1].split(".")
        ):
            line.error("Leading zero in numeric prerelease identifier.")
        line.done()
        m = Module(self.file, self.text, line.tokens[1].value, version)
        while self.i < len(self.lines):
            line = self.pop()
            key = line.peek()
            if key in KINDS:
                m.rows.append(self.row(line))
            else:
                if m.rows:
                    line.error("Place directives before the first block.")
                if key == "source":
                    line.consume("source drwatt|markdown S")
                    if line.tokens[1].value == "drwatt" and line.peek() == "identities":
                        line.consume("identities S sha256 H")
                    if line.tokens[1].value == "markdown":
                        line.consume("ids")
                        # A comma within a brace belongs to the range, not the outer list.
                        while True:
                            line.consume("ID")
                            if line.peek() == "{":
                                line.consume("{ LIST }")
                            if line.peek() != ",":
                                break
                            line.consume(",")
                elif key in {"import", "lean-import", "ruling"}:
                    line.consume(f"{key} ID from S sha256 H")
                else:
                    line.error(f"Unknown directive {key!r}.")
                line.done()
                m.directives.append(line.tokens)
        return m
