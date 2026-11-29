"""Regression tests run with python3 -B test_mars1.py, including live Lean fixtures."""

import json
import tempfile
import unittest
from pathlib import Path

from checker import Check
from interop import apply_delta, differences, identity, row_hash, sha
from lean_emit import emit, lean_check
from lexer import Diagnostic
from parser import Parser

HEAD = "mars 1.0\nmodule Test version 1.0.0\n"
OPEN = 'requirement R:\n status open\n intent "Draft"\nend\n'
ROW = "requirement R:\n status stubbed\n subject n : `Nat`\n WHERE p : `n > 0`\n THE `r` SHALL PROVE `n - 1 < n`\n witness `W`\n drop p `D`\nend\n"


class Compiler(unittest.TestCase):
    def setUp(self):
        self.temp = tempfile.TemporaryDirectory()
        self.addCleanup(self.temp.cleanup)
        self.base = Path(self.temp.name)
        self.path = self.base / "main.mars"

    def check(self, s):
        self.path.write_text(HEAD + s)
        return Check(self.path)

    def expect(self, s, code):
        with self.assertRaises(Diagnostic) as e:
            self.check(s)
        self.assertEqual(e.exception.data["code"], code)

    def test_lexer(self):
        m = self.check(
            'requirement A--B "A -- B":\n status open -- comment\n THE `f` SHALL PROVE `∀ n : Nat,\n n = n`\n note "An escaped \\"quote\\""\nend\n'
        )
        self.assertIn("A--B", m.nodes)
        self.assertIn("\n", m.nodes["A--B"].row.one("THE")[3])
        self.assertEqual(m.nodes["A--B"].row.scalar("note"), 'An escaped "quote"')

    def test_duplicate(self):
        self.expect(
            OPEN.replace("status open", "status open\n status open"), "duplicate-key"
        )

    def test_trailing(self):
        self.expect(
            OPEN.replace("status open", "status open trailing"), "trailing-token"
        )
        self.expect(OPEN.replace("end\n", "end trailing\n"), "trailing-token")

    def test_controls(self):
        for old, new, code in [
            ("n - 1 < n", "True", "closed-prop"),
            (" witness `W`\n", "", "missing-witness"),
            (" drop p `D`\n", "", "missing-drop"),
        ]:
            with self.subTest(code=code):
                self.expect(ROW.replace(old, new), code)

    def test_signature(self):
        self.expect(ROW.replace("stubbed", "signature"), "typed-conclusion")

    def test_wrong_subject(self):
        other = (
            ROW.replace("requirement R:", "requirement S:")
            .replace("subject n", "subject x")
            .replace(" status stubbed", " USES R\n status stubbed")
        )
        self.expect(ROW + other, "subject-mismatch")

    def test_measured(self):
        self.expect(
            "evidence E:\n kind test\n label measured\nend\n", "missing-receipt"
        )

    def test_references(self):
        self.expect(
            OPEN.replace('intent "Draft"', 'intent "See @row(Missing)"'), "unknown-ref"
        )
        self.expect(
            OPEN.replace('intent "Draft"', 'intent "See @ruling(Missing)"'),
            "unknown-ref",
        )

    def test_import(self):
        file = self.base / "sub.mars"
        file.write_text(HEAD + OPEN)
        decl = f'import a from "sub.mars" sha256 "{sha(file.read_bytes())}"\n'
        c = self.check(decl + OPEN)
        self.assertEqual(set(c.nodes), {"R", "a.R"})
        file.write_text(file.read_text() + "--changed")
        self.expect(decl + OPEN, "stale-import")

    def test_markdown(self):
        (self.base / "spec.md").write_text("REQ-01 REQ-02 REQ-03A REQ-03B")
        source = 'source markdown "spec.md" ids REQ-01..REQ-02, REQ-03{A,B}\n'
        c = self.check(
            source
            + OPEN.replace("end", " covers REQ-01, REQ-02, REQ-03A, REQ-03B\nend")
        )
        self.assertTrue(all(r["rows"] for r in c.coverage()))
        self.expect(source.replace("REQ-02,", "REQ-04,") + OPEN, "source")

    def test_ears_edit(self):
        uid = "00000000-0000-4000-8000-000000000001"
        digest = "sha256-ears-utf8-v1:" + sha(
            b"drwatt:requirement-statement:v1\0It shall act."
        )
        data = {
            "version": 1,
            "requirements": [
                {
                    "id": "R01",
                    "uid": uid,
                    "statement": "It shall act.",
                    "statement_digest": digest,
                }
            ],
        }
        p = self.base / "requirements.json"
        p.write_text(json.dumps(data))
        mod = 'source drwatt "requirements.json"\n' + OPEN.replace(
            "end", f' covers "{uid}" digest "{digest}"\nend'
        )
        self.assertFalse(self.check(mod).stale)
        data["requirements"][0]["statement"] = "It shall wait."
        p.write_text(json.dumps(data))
        bad = self.check(mod)
        self.assertEqual(bad.stale[0]["code"], "stale-source")
        self.assertEqual(bad.graph()["rows"][0]["status"], "stale-source")

    def test_deltas(self):
        ruling = self.base / "decision"
        ruling.write_text("Authorized")
        h = sha(ruling.read_bytes())
        old = self.check(
            f'ruling Decision from "decision" sha256 "{h}"\n'
            + OPEN.replace('intent "Draft"', 'THE `r` SHALL PROVE "Draft"')
        )
        delta = self.base / "delta.mars"
        text = "mars 1.0\ndelta Test:\nMODIFIED\n" + OPEN.replace(
            'intent "Draft"', "THE `r` SHALL PROVE `Draft`"
        )
        delta.write_text(text + "end\n")
        with self.assertRaises(Diagnostic) as e:
            apply_delta(old.root, delta)
        self.assertEqual(e.exception.data["code"], "delta-authorization")
        delta.write_text(text + f'authorized-by Decision sha256 "{h}"\nend\n')
        updated = Parser(self.path, apply_delta(old.root, delta)).module()
        self.assertEqual(
            differences(old.root, updated)[0]["fields"]["the_form"]["after"], "term"
        )
        self.assertNotEqual(row_hash(old.root.rows[0]), row_hash(updated.rows[0]))

    def test_structured_delta_sections(self):
        base = self.check(OPEN)
        path = self.base / "d"
        path.write_text(
            "mars 1.0\ndelta Test:\nRENAMED\nR to Old\nADDED\n"
            + OPEN.replace("requirement R:", "requirement New:")
            + "end\n"
        )
        updated = Parser(self.path, apply_delta(base.root, path)).module()
        self.assertEqual([r.id for r in updated.rows], ["Old", "New"])
        path.write_text("mars 1.0\ndelta Test:\nREMOVED\nOld successor New\nend\n")
        self.assertEqual(
            [r.id for r in Parser(self.path, apply_delta(updated, path)).module().rows],
            ["New"],
        )

    def test_row_hash(self):
        a = self.check(OPEN).nodes["R"].row
        b = (
            self.check("-- documentation\n" + OPEN.replace(" status", "  status"))
            .nodes["R"]
            .row
        )
        self.assertEqual(row_hash(a), row_hash(b))
        self.assertIsNone(identity(b)["the_form"])

    def test_priority(self):
        c = self.check(
            OPEN
            + OPEN.replace("requirement R:", "requirement S:").replace(
                " status", " priority MAY\n status"
            )
        )
        self.assertEqual(c.status()["blockers"], ["R"])

    def test_trust(self):
        self.expect(
            'assumption A:\n cites "p" version "1" theorem "a" proposition `True`\n instantiation R\nend\n'
            + OPEN,
            "trust-catalog",
        )

    def test_receipt(self):
        oid = "a" * 40
        receipt = self.base / "receipt"
        receipt.write_text("TREE " + oid + "\n")
        evidence = f'evidence E:\n kind test\n label measured\n receipt "receipt" sha256 "{sha(receipt.read_bytes())}" tree "{oid}"\nend\n'
        self.assertEqual(self.check(evidence).states["E"], "evidence")
        self.expect(evidence.replace(oid + '"', "0" * 40 + '"'), "evidence")
        receipt.write_text("changed")
        self.expect(evidence, "evidence")

    def test_lean_audit(self):
        src = self.base / "Local.lean"
        src.write_text(
            "theorem a (n : Nat) : n = n := rfl\ntheorem b : ∃ _x : Nat, True := ⟨0, trivial⟩\n"
        )
        pins = f'lean-import Local from "Local.lean" sha256 "{sha(src.read_bytes())}"\n'
        row = 'requirement P:\n status stubbed\n subject n : `Nat`\n trivial "Identity of a parameter"\n THE `p` SHALL PROVE `n = n`\n proof lean `a`\nend\n'
        sig = "requirement S:\n status signature\n subject n : `Nat`\n THE `s` SHALL PROVE `n = n`\n conclusion `n = n`\nend\n"
        c = self.check(pins + row + sig)
        self.assertEqual(c.states["P"], "owed")
        log = lean_check(c, True)
        self.assertIn("OWED S", log)
        self.assertEqual(c.states["P"], "implementation-proved")
        self.assertNotIn("sorry", emit(c)[0])
        bad = self.check(pins + row.replace("proof lean `a`", "proof lean `b`"))
        with self.assertRaisesRegex(ValueError, "type mismatch"):
            lean_check(bad, True)

    def test_closed_prop_reduction(self):
        row = ROW.replace("n - 1 < n", "n = n")
        with self.assertRaisesRegex(ValueError, "closed-prop"):
            lean_check(self.check(row), False)

    def test_typed_uses_and_rebinding(self):
        lib = self.base / "Logic.lean"
        lib.write_text(
            "theorem parent (n : Nat) : n ≤ n := Nat.le_refl n\n"
            "theorem child (m : Nat) (_h : m ≤ m) : m = m := rfl\n"
        )
        parent = 'requirement P:\n status stubbed\n subject n : `Nat`\n trivial "Reflexive lower bound"\n THE `p` SHALL PROVE `n ≤ n`\n proof lean `parent`\nend\n'
        child = 'requirement C:\n status stubbed\n subject m : `Nat`\n USES P\n rebinds P.n to m "Use local parameter"\n trivial "Definition of identity"\n THE `c` SHALL PROVE `m = m`\n proof lean `child`\nend\n'
        c = self.check(
            f'lean-import Logic from "Logic.lean" sha256 "{sha(lib.read_bytes())}"\n'
            + child
            + parent
        )
        lean_check(c, True)
        self.assertEqual(c.states["C"], "implementation-proved")
        c.stale.append({"block": "P"})
        c.states.update(P="owed", C="owed")
        from lean_emit import promote

        promote(c)
        self.assertEqual(c.states["C"], "owed")

    def test_gate_binding(self):
        side = self.base / "gates"
        side.mkdir()
        c = self.check(OPEN)
        node = c.nodes["R"]
        gate = {
            "schema_version": 1,
            "module": "Test",
            "row": "R",
            "row_hash": row_hash(node.row),
            "module_sha256": node.module_hash,
            "seat": "First",
            "family": "Family",
            "verdict": "PASS",
        }
        p = side / "first.json"
        p.write_text(json.dumps(gate))
        self.assertEqual(self.check(OPEN).gates[0]["freshness"], "CURRENT")
        self.assertEqual(
            self.check(OPEN.replace("Draft", "Revised")).gates[0]["freshness"], "STALE"
        )
        gate["schema_version"] = True
        p.write_text(json.dumps(gate))
        self.expect(OPEN, "gate")

    def test_modeled_source_overlay(self):
        uid = "10000000-0000-4000-a000-000000000001"
        stmt = "A service shall record the operation."
        digest = "sha256-ears-utf8-v1:" + sha(
            b"drwatt:requirement-statement:v1\0" + stmt.encode()
        )
        (self.base / "legacy.json").write_text(
            json.dumps(
                {"version": 1, "requirements": [{"id": "X1", "statement": stmt}]}
            )
        )
        overlay = self.base / "ids.json"
        overlay.write_text(
            json.dumps(
                {
                    "version": 1,
                    "requirements": [
                        {"id": "X1", "uid": uid, "statement_digest": digest}
                    ],
                }
            )
        )
        intro = f'source drwatt "legacy.json" identities "ids.json" sha256 "{sha(overlay.read_bytes())}"\n'
        covers = OPEN.replace("end", f' covers "{uid}" digest "{digest}"\nend')
        self.assertEqual(self.check(intro + covers).coverage()[0]["rows"], ["R"])
        overlay.write_text(overlay.read_text() + " ")
        self.expect(intro + covers, "source")

    def test_audit_wrong_origin(self):
        c = self.check(
            'requirement P:\n status stubbed\n trivial "Truth constant"\n THE `p` SHALL PROVE `True`\n proof lean `True.intro`\nend\n'
        )
        with self.assertRaisesRegex(ValueError, "pinned|origin|module"):
            lean_check(c, True)

    def test_weakened_rows_gate_release(self):
        c = self.check(
            ROW.replace(
                " status stubbed",
                ' fidelity weakened "Missing direction"\n status stubbed',
            )
        )
        c.audited.add("R")
        from lean_emit import promote

        promote(c)
        self.assertFalse(c.status()["release_ready"])

    def test_external_source_premise_cannot_leak(self):
        statement = "statement A:\n status open\n lean `True`\nend\n"
        parent = ROW.replace(" status stubbed", " GIVEN A\n status stubbed")
        child = ROW.replace("requirement R:", "requirement C:").replace(
            " status stubbed", " USES R\n status stubbed"
        )
        self.expect(statement + parent + child, "given-leak")

    def test_semver_rejections(self):
        for version in ("01.0.0", "1.0.0-01", "1.0.0+_", "1.0.0-alpha..x"):
            with self.subTest(version=version), self.assertRaises(Diagnostic):
                Parser(self.path, HEAD.replace("1.0.0", version)).module()

    def test_schema_guard(self):
        from interop import validate_graph

        schema = (
            Path(__file__).resolve().parents[2]
            / "schemas"
            / "mars-graph.v1.schema.json"
        )
        graph = self.check(OPEN).graph()
        validate_graph(graph, schema)
        graph["rows"][0]["hash"] = "forged"
        with self.assertRaisesRegex(ValueError, "Invalid graph"):
            validate_graph(graph, schema)

    def test_exported_literal_budget(self):
        row = "requirement P:\n status signature\n subject n : `Nat`\n THE `p` SHALL PROVE `n = 42`\n conclusion `n = 42`\nend\n"
        with self.assertRaisesRegex(ValueError, "unregistered constant 42"):
            lean_check(self.check(row), False)
        constants = "constants C:\n math 42\nend\n"
        lean_check(self.check(constants + row), False)

    def test_signature_reduces_alias(self):
        lib = self.base / "Aliases.lean"
        lib.write_text("def EmptyConclusion : Prop := True\n")
        pin = f'lean-import Aliases from "Aliases.lean" sha256 "{sha(lib.read_bytes())}"\n'
        row = "requirement R:\n status signature\n subject n : `Nat`\n THE `r` SHALL PROVE `n = n → EmptyConclusion`\n conclusion `n = n → EmptyConclusion`\nend\n"
        with self.assertRaisesRegex(ValueError, "signature|placeholder"):
            lean_check(self.check(pin + row), False)


if __name__ == "__main__":
    unittest.main()
