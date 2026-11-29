"""MARS 1.0 stateful lexer. Source offsets refer to normalized UTF-8 text."""

import json
from dataclasses import dataclass


class Diagnostic(Exception):
    def __init__(
        self,
        file,
        line,
        col,
        code,
        message,
        block=None,
        hint="Correct the indicated field and rerun the checker.",
    ):
        self.data = {
            "file": str(file),
            "line": line,
            "col": col,
            "code": code,
            "severity": "error",
            "block": block,
            "message": message,
            "hint": hint,
        }
        super().__init__(message)


@dataclass(frozen=True)
class Token:
    kind: str
    value: str
    line: int
    col: int
    start: int
    stop: int


def lex(text, file):
    line = col = 1
    i = 0
    group = []
    while i < len(text):
        c = text[i]
        if c == "\n":
            if group:
                yield group
            group = []
            i += 1
            line += 1
            col = 1
            continue
        if c in " \t":
            i += 1
            col += 1
            continue
        if text.startswith("--", i):
            end = text.find("\n", i)
            i = len(text) if end == -1 else end
            continue
        start, row, column = i, line, col
        if c in ('"', "`"):
            kind = "string" if c == '"' else "term"
            i += 1
            col += 1
            buf = []
            while i < len(text) and text[i] != c:
                ch = text[i]
                if ch == "\n" and kind == "string":
                    break
                if ch == "\\" and i + 1 < len(text):
                    nxt = text[i + 1]
                    if nxt == "\n":
                        raise Diagnostic(
                            file, line, col, "escape", "A line break cannot be escaped."
                        )
                    if kind == "string" or nxt in ("`", "\\"):
                        buf.append(ch + nxt if kind == "string" else nxt)
                        i += 2
                        col += 2
                        continue
                buf.append(ch)
                i += 1
                if ch == "\n":
                    line += 1
                    col = 1
                else:
                    col += 1
            if i == len(text) or text[i] != c:
                raise Diagnostic(
                    file, row, column, "unterminated", f"Unterminated {kind}."
                )
            i += 1
            col += 1
            try:
                value = (
                    json.loads(text[start:i])
                    if kind == "string"
                    else "".join(buf).strip()
                )
                value.encode("utf-8")
            except (ValueError, UnicodeError) as exc:
                raise Diagnostic(
                    file, row, column, "escape", "Invalid UTF-8 string or escape."
                ) from exc
        elif c in ":,{}=":
            value, kind = c, "punct"
            i += 1
            col += 1
        else:
            kind = "word"
            while i < len(text) and not text[i].isspace() and text[i] not in '":,`{}=':
                i += 1
            if start == i:
                raise Diagnostic(
                    file, row, column, "character", f"Unexpected character {c!r}."
                )
            value = text[start:i]
            col += i - start
        group.append(Token(kind, value, row, column, start, i))
    if group:
        yield group
