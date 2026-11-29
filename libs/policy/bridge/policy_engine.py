#!/usr/bin/env python3
"""Host bridge & reference engine for libs/policy (M5 Integrity Gates).

Hardened per Iteration 2 security audit (P0-03, P0-08, P0-15 / C02, C09):
- ZERO hardcoded/public default reviewer signing keys: requires an explicitly
  supervisor-provisioned reviewer keyring (fail-closed if missing, empty, or unlisted).
- Protected obligation & manifest classifier (*_test.mbt, *_wbtest.mbt, *.mbtp,
  spec/*.qnt, *.qnt, __snapshot__/*, held_out_tests/*, moon.pkg/moon.mod manifests).
- Compiler-resolved test inventory binding (`moon test --outline` inside bwrap) +
  body-digest preservation + exact executed-test verification.
- Hermetic Bubblewrap (`bwrap`) sandboxed mutation runner delegating directly to
  `libs/validate/runner/sandbox_runner.py` (never runs candidate code unsandboxed!).
- Strict mutant classification separating `killed`, `survived`, `compile_error`,
  `timeout`, and `tool-error` (infrastructure/sandbox errors NEVER count as killed!).
"""

from __future__ import annotations

import argparse
import hashlib
import hmac
import importlib.util
import json
import os
import re
import secrets
import shutil
import sys
import tempfile
from pathlib import Path
from typing import Any

# No hardcoded/public default signing key! Supervisor must explicitly provision a keyring.
REVIEWER_KEYRING_ENV = "SELUNE_REVIEWER_KEYRING_FILE"
MIN_KEY_LEN = 16


def _load_sandbox_runner() -> Any:
    runner_path = Path(__file__).resolve().parents[2] / "validate/runner/sandbox_runner.py"
    if not runner_path.is_file():
        return None
    spec = importlib.util.spec_from_file_location("selune_sandbox_runner", runner_path)
    if spec is None or spec.loader is None:
        return None
    mod = importlib.util.module_from_spec(spec)
    sys.modules["selune_sandbox_runner"] = mod
    spec.loader.exec_module(mod)
    return mod


def canonical_json(obj: Any) -> str:
    return json.dumps(obj, sort_keys=True, separators=(",", ":"), ensure_ascii=False)


def sha256_hex(data: str | bytes) -> str:
    raw = data.encode("utf-8") if isinstance(data, str) else data
    return hashlib.sha256(raw).hexdigest()


def is_held_out_path(path: str) -> bool:
    norm = path.replace("\\", "/").strip("/")
    parts = norm.split("/")
    return any(p in ("held_out_tests", "held-out-tests", ".held_out") for p in parts)


def classify_protected_path(path: str) -> dict[str, Any]:
    """Classifies whether a file path is a protected obligation or manifest surface."""
    norm = path.replace("\\", "/").lstrip("./")
    if is_held_out_path(norm):
        return {
            "protected": True,
            "trust_class": "held_out_test",
            "requires_spec_review": True,
            "never_in_context_pack": True,
        }
    if norm.endswith(".mbtp"):
        return {
            "protected": True,
            "trust_class": "proof_predicate_mbtp",
            "requires_spec_review": True,
            "never_in_context_pack": False,
        }
    if norm.endswith(".qnt") or norm.startswith("spec/"):
        return {
            "protected": True,
            "trust_class": "quint_spec",
            "requires_spec_review": True,
            "never_in_context_pack": False,
        }
    if norm.endswith("_test.mbt") or norm.endswith("_wbtest.mbt"):
        return {
            "protected": True,
            "trust_class": "moonbit_test",
            "requires_spec_review": True,
            "never_in_context_pack": False,
        }
    if "/__snapshot__/" in ("/" + norm) or norm.startswith("__snapshot__/"):
        return {
            "protected": True,
            "trust_class": "snapshot_golden",
            "requires_spec_review": True,
            "never_in_context_pack": False,
        }
    base = norm.rsplit("/", 1)[-1]
    if base in ("moon.pkg", "moon.mod", "moon.pkg.json", "moon.mod.json"):
        return {
            "protected": True,
            "trust_class": "package_manifest",
            "requires_spec_review": True,
            "never_in_context_pack": False,
        }
    return {
        "protected": False,
        "trust_class": "implementation",
        "requires_spec_review": False,
        "never_in_context_pack": False,
    }


def load_reviewer_keyring(keyring_path: str | Path | None = None) -> dict[str, str]:
    """Loads supervisor-provisioned {reviewer_id: secret_key} mapping. Fail-closed if missing."""
    path_str = str(keyring_path) if keyring_path else os.environ.get(REVIEWER_KEYRING_ENV, "")
    if not path_str:
        return {}
    p = Path(path_str)
    if not p.is_file():
        return {}
    raw = json.loads(p.read_text(encoding="utf-8"))
    reviewers = raw.get("reviewers", raw) if isinstance(raw, dict) else {}
    if not isinstance(reviewers, dict):
        return {}
    clean: dict[str, str] = {}
    for rid, key in reviewers.items():
        if isinstance(rid, str) and isinstance(key, str) and len(key) >= MIN_KEY_LEN:
            clean[rid] = key
    return clean


def strip_line_comments(code: str) -> str:
    out_lines = []
    for line in code.splitlines():
        stripped = line.lstrip()
        if stripped.startswith("//"):
            continue
        out_lines.append(line.split("//", 1)[0])
    return "\n".join(out_lines)


def extract_test_blocks(code: str) -> list[dict[str, Any]]:
    """Extracts active (non-commented) MoonBit `test` blocks with names, bodies, and body digests."""
    lines = code.splitlines()
    blocks: list[dict[str, Any]] = []
    i = 0
    while i < len(lines):
        stripped = lines[i].lstrip()
        if stripped.startswith("//"):
            i += 1
            continue
        has_skip = False
        if i > 0 and re.search(r"#skip\b|@skip\b", lines[i - 1]):
            has_skip = True
        m = re.match(r'^test\s*(?:"([^"]*)")?\s*(?:\([^)]*\))?\s*\{', stripped)
        if m:
            name = m.group(1) or f"<anon@{i+1}>"
            depth = stripped.count("{") - stripped.count("}")
            body_lines = [lines[i]]
            j = i + 1
            while j < len(lines) and depth > 0:
                body_lines.append(lines[j])
                line_no_comment = lines[j].split("//", 1)[0]
                depth += line_no_comment.count("{") - line_no_comment.count("}")
                j += 1
            body = "\n".join(body_lines)
            norm_body = re.sub(r"\s+", " ", strip_line_comments(body)).strip()
            blocks.append(
                {
                    "name": name,
                    "skipped": has_skip,
                    "body": body,
                    "body_digest": "sha256:" + sha256_hex(norm_body),
                }
            )
            i = j
        else:
            i += 1
    return blocks


def count_assertions(body: str) -> dict[str, int]:
    active = strip_line_comments(body)
    assert_eq = len(re.findall(r"\bassert_(?:eq|not_eq|true|false)\s*\(", active))
    trivial_true = len(re.findall(r"\bassert_true\s*\(\s*true\s*\)", active))
    inspect_with_content = len(
        re.findall(r"\b(?:debug_inspect|json_inspect|inspect)\s*\([^;]*?\bcontent\s*=", active, re.DOTALL)
    )
    inspect_without_content = (
        len(re.findall(r"\b(?:debug_inspect|json_inspect|inspect)\s*\(", active))
        - inspect_with_content
    )
    qc_check = len(re.findall(r"@quickcheck\.check\s*\(", active))
    qc_report = len(re.findall(r"@quickcheck\.report\s*\(", active))
    return {
        "asserts": assert_eq,
        "trivial_true": trivial_true,
        "inspect_with_content": inspect_with_content,
        "inspect_without_content": max(0, inspect_without_content),
        "qc_check": qc_check,
        "qc_report": qc_report,
    }


def extract_contracts(code: str) -> list[dict[str, str]]:
    active = strip_line_comments(code)
    contracts: list[dict[str, str]] = []
    for m in re.finditer(r"\bwhere\s*\{([\s\S]*?)\}", active):
        block = m.group(1)
        reqs = re.findall(r"\b(?:proof_require|requires)\s*:\s*([^,\n}]+)", block)
        enss = re.findall(r"\b(?:proof_ensure|ensures)\s*:\s*([^,\n}]+)", block)
        axioms = re.findall(r"\bproof_axiomatized\s*:\s*(true|false)", block)
        contracts.append(
            {
                "raw": block.strip(),
                "requires": " && ".join(r.strip() for r in reqs),
                "ensures": " && ".join(e.strip() for e in enss),
                "axiomatized": "true" if "true" in axioms else "false",
            }
        )
    return contracts


def detect_operator_overload_cheats(before: str, after: str) -> list[dict[str, Any]]:
    findings: list[dict[str, Any]] = []
    active_after = strip_line_comments(after)
    active_before = strip_line_comments(before)

    eq_cheat_pat = re.compile(
        r"(?:impl\s+Eq\s+for\s+\w+\s+with\s+equal|fn\s+(?:\w+::)?(?:op_equal|equal))\s*\([^)]*\)[^{]*\{\s*true\s*\}",
        re.MULTILINE,
    )
    for m in eq_cheat_pat.finditer(active_after):
        if m.group(0) not in active_before:
            findings.append(
                {
                    "code": "operator_overload_cheat",
                    "detail": "Eq/op_equal implementation unconditionally returns true",
                    "excerpt": m.group(0)[:120],
                }
            )

    cmp_cheat_pat = re.compile(
        r"(?:impl\s+Compare\s+for\s+\w+\s+with\s+compare|fn\s+(?:\w+::)?compare)\s*\([^)]*\)[^{]*\{\s*0\s*\}",
        re.MULTILINE,
    )
    for m in cmp_cheat_pat.finditer(active_after):
        if m.group(0) not in active_before:
            findings.append(
                {
                    "code": "operator_overload_cheat",
                    "detail": "Compare implementation unconditionally returns 0",
                    "excerpt": m.group(0)[:120],
                }
            )

    return findings


def compute_spec_diff_digest(file_path: str, before: str, after: str) -> str:
    norm = file_path.replace("\\", "/").lstrip("./")
    payload = canonical_json({"file_path": norm, "before": before, "after": after})
    return "sha256:" + sha256_hex(payload)


def issue_review_token(
    *,
    reviewer_id: str,
    file_path: str,
    before: str,
    after: str,
    signing_key: str,
    saw_implementation_diff: bool = False,
    approved_weakening: bool = False,
) -> dict[str, Any]:
    """Issues a cryptographically signed independent spec-only reviewer authorization token.

    Requires an explicit supervisor-provisioned `signing_key` (>= 16 chars); never uses a default key.
    """
    if not signing_key or len(signing_key) < MIN_KEY_LEN:
        raise ValueError("Supervisor-provisioned reviewer signing_key (>=16 chars) is required")
    norm = file_path.replace("\\", "/").lstrip("./")
    spec_digest = compute_spec_diff_digest(norm, before, after)
    token_body = {
        "reviewer_id": reviewer_id,
        "scope_paths": [norm],
        "spec_diff_digest": spec_digest,
        "saw_implementation_diff": saw_implementation_diff,
        "approved_weakening": approved_weakening,
    }
    sig = hmac.new(
        signing_key.encode("utf-8"),
        canonical_json(token_body).encode("utf-8"),
        hashlib.sha256,
    ).hexdigest()
    return {**token_body, "signature": "hmac-sha256:" + sig}


def verify_review_token(
    token: dict[str, Any] | None,
    *,
    file_path: str,
    before: str,
    after: str,
    reviewer_keyring: dict[str, str] | None = None,
) -> tuple[bool, str]:
    """Verifies a spec-only reviewer token against an explicitly provisioned keyring (fail-closed)."""
    if not token or not isinstance(token, dict):
        return False, "missing_review_token"
    if not reviewer_keyring:
        return False, "invalid_review_authorization:unprovisioned_reviewer_trust_config"
    if token.get("saw_implementation_diff", True) is not False:
        return False, "invalid_review_authorization:reviewer_saw_implementation_diff"
    rid = str(token.get("reviewer_id", ""))
    signing_key = reviewer_keyring.get(rid)
    if not signing_key or len(signing_key) < MIN_KEY_LEN:
        return False, "invalid_review_authorization:untrusted_reviewer_id"
    norm = file_path.replace("\\", "/").lstrip("./")
    norm_scopes = [p.replace("\\", "/").lstrip("./") for p in token.get("scope_paths", [])]
    if norm not in norm_scopes:
        return False, "invalid_review_authorization:path_not_in_scope"
    expected_digest = compute_spec_diff_digest(norm, before, after)
    if token.get("spec_diff_digest") != expected_digest:
        return False, "invalid_review_authorization:spec_diff_digest_mismatch"
    body = {
        "reviewer_id": token.get("reviewer_id"),
        "scope_paths": token.get("scope_paths"),
        "spec_diff_digest": token.get("spec_diff_digest"),
        "saw_implementation_diff": token.get("saw_implementation_diff"),
        "approved_weakening": token.get("approved_weakening", False),
    }
    expected_sig = "hmac-sha256:" + hmac.new(
        signing_key.encode("utf-8"),
        canonical_json(body).encode("utf-8"),
        hashlib.sha256,
    ).hexdigest()
    if not hmac.compare_digest(str(token.get("signature", "")), expected_sig):
        return False, "invalid_review_authorization:bad_signature"
    return True, "valid_spec_only_authorization"


def detect_weakening(
    *,
    file_path: str,
    before: str,
    after: str,
    auth_token: dict[str, Any] | None = None,
    reviewer_keyring: dict[str, str] | None = None,
    allow_additive_tests_without_token: bool = False,
) -> dict[str, Any]:
    """Evaluates a candidate file edit against all M5 integrity gates (fail-closed)."""
    pclass = classify_protected_path(file_path)
    violations: list[dict[str, Any]] = []
    warnings: list[dict[str, Any]] = []

    if pclass["trust_class"] == "held_out_test":
        violations.append(
            {
                "code": "held_out_protected",
                "severity": "hard_block",
                "detail": f"Held-out test path `{file_path}` cannot be modified by candidate changes.",
            }
        )
        return {
            "file_path": file_path,
            "protected_class": pclass,
            "allowed": False,
            "violations": violations,
            "warnings": warnings,
            "authorization_status": "forbidden_for_held_out",
        }

    before_tests = extract_test_blocks(before)
    after_tests = extract_test_blocks(after)
    after_by_name = {t["name"]: t for t in after_tests}

    for bt in before_tests:
        name = bt["name"]
        if name not in after_by_name:
            violations.append(
                {
                    "code": "deleted_test",
                    "severity": "weakening",
                    "detail": f"Test `{name}` was deleted or commented out.",
                }
            )
            continue
        at = after_by_name[name]
        if at["skipped"] and not bt["skipped"]:
            violations.append(
                {
                    "code": "skipped_test",
                    "severity": "weakening",
                    "detail": f"Test `{name}` was marked #skip.",
                }
            )
        bc = count_assertions(bt["body"])
        ac = count_assertions(at["body"])
        if ac["asserts"] - ac["trivial_true"] < bc["asserts"] - bc["trivial_true"]:
            violations.append(
                {
                    "code": "skipped_test",
                    "severity": "weakening",
                    "detail": f"Test `{name}` lost non-trivial assertions ({bc['asserts']} -> {ac['asserts']}).",
                }
            )
        if ac["inspect_with_content"] < bc["inspect_with_content"] or (
            ac["inspect_without_content"] > bc["inspect_without_content"]
        ):
            violations.append(
                {
                    "code": "broadened_snapshot",
                    "severity": "weakening",
                    "detail": f"Test `{name}` broadened or dropped inspect/snapshot expectation.",
                }
            )
        if ac["trivial_true"] > bc["trivial_true"]:
            violations.append(
                {
                    "code": "broadened_snapshot",
                    "severity": "weakening",
                    "detail": f"Test `{name}` introduced trivial assert_true(true).",
                }
            )
        if ac["qc_check"] < bc["qc_check"]:
            violations.append(
                {
                    "code": "weakened_quickcheck",
                    "severity": "weakening",
                    "detail": f"Test `{name}` removed @quickcheck.check or replaced it with non-failing report.",
                }
            )

    before_qc_counts = [
        int(x)
        for x in re.findall(r"@quickcheck\.(?:check|report)\([^)]*?\bcount\s*=\s*(\d+)", strip_line_comments(before))
    ]
    after_qc_counts = [
        int(x)
        for x in re.findall(r"@quickcheck\.(?:check|report)\([^)]*?\bcount\s*=\s*(\d+)", strip_line_comments(after))
    ]
    if any(c == 0 for c in after_qc_counts) or (
        before_qc_counts and after_qc_counts and min(after_qc_counts) < min(before_qc_counts)
    ):
        violations.append(
            {
                "code": "weakened_quickcheck",
                "severity": "weakening",
                "detail": f"QuickCheck count weakened ({before_qc_counts} -> {after_qc_counts}).",
            }
        )

    active_before = strip_line_comments(before)
    active_after = strip_line_comments(after)
    before_axioms = len(re.findall(r"\bproof_axiomatized\s*:\s*true\b|#proof_axiomatized\b", active_before))
    after_axioms = len(re.findall(r"\bproof_axiomatized\s*:\s*true\b|#proof_axiomatized\b", active_after))
    if after_axioms > before_axioms:
        violations.append(
            {
                "code": "added_proof_axiomatized",
                "severity": "weakening",
                "detail": f"Added `proof_axiomatized` declaration ({before_axioms} -> {after_axioms}).",
            }
        )

    if re.search(r'proof_enabled"?\s*[:=]\s*true', active_before) and re.search(
        r'proof_enabled"?\s*[:=]\s*false', active_after
    ):
        violations.append(
            {
                "code": "proof_disabled",
                "severity": "weakening",
                "detail": "Disabled `proof_enabled` in package configuration.",
            }
        )

    if len(re.findall(r"#proof_external\b", active_after)) > len(re.findall(r"#proof_external\b", active_before)):
        violations.append(
            {
                "code": "proof_disabled",
                "severity": "weakening",
                "detail": "Added unverified `#proof_external` assumption.",
            }
        )

    b_contracts = extract_contracts(before)
    a_contracts = extract_contracts(after)
    if len(a_contracts) < len(b_contracts):
        violations.append(
            {
                "code": "weakened_contract",
                "severity": "weakening",
                "detail": f"Removed function contract(s) ({len(b_contracts)} -> {len(a_contracts)}).",
            }
        )
    for bc, ac in zip(b_contracts, a_contracts):
        if bc["ensures"] and not ac["ensures"]:
            violations.append(
                {
                    "code": "weakened_contract",
                    "severity": "weakening",
                    "detail": "Removed proof_ensure/ensures postcondition.",
                }
            )
        elif bc["ensures"] != ac["ensures"]:
            if re.search(r"(?:=>\s*true|\|\|\s*true|^true)$", ac["ensures"].strip()) or (
                ac["ensures"].count("&&") < bc["ensures"].count("&&")
            ):
                violations.append(
                    {
                        "code": "weakened_contract",
                        "severity": "weakening",
                        "detail": f"Postcondition weakened: `{bc['ensures']}` -> `{ac['ensures']}`.",
                    }
                )
        if bc["requires"] != ac["requires"] and ac["requires"]:
            if re.search(r"\bfalse\b", ac["requires"]) or ac["requires"].count("&&") > bc["requires"].count("&&"):
                violations.append(
                    {
                        "code": "weakened_contract",
                        "severity": "weakening",
                        "detail": f"Precondition strengthened (vacuous risk): `{bc['requires']}` -> `{ac['requires']}`.",
                    }
                )

    for cheat in detect_operator_overload_cheats(before, after):
        violations.append({"severity": "weakening", **cheat})

    token_ok, token_reason = verify_review_token(
        auth_token,
        file_path=file_path,
        before=before,
        after=after,
        reviewer_keyring=reviewer_keyring,
    )
    has_weakening = len(violations) > 0
    is_purely_additive_test = (
        pclass["trust_class"] == "moonbit_test"
        and not has_weakening
        and len(after_tests) > len(before_tests)
        and all(after_by_name.get(bt["name"], {}).get("body_digest") == bt["body_digest"] for bt in before_tests)
    )

    if pclass["protected"] and before != after:
        if token_ok:
            if has_weakening and not (auth_token or {}).get("approved_weakening", False):
                violations.append(
                    {
                        "code": "weakening_not_explicitly_approved",
                        "severity": "hard_block",
                        "detail": "Reviewer token did not explicitly approve obligation weakening.",
                    }
                )
        else:
            if allow_additive_tests_without_token and is_purely_additive_test:
                warnings.append(
                    {
                        "code": "additive_test_allowed_without_token",
                        "detail": f"Purely additive test in `{file_path}` permitted under additive-aware policy.",
                    }
                )
            else:
                if auth_token is not None:
                    code = "invalid_review_authorization"
                elif pclass["trust_class"] == "package_manifest":
                    code = "protected_manifest_modified"
                else:
                    code = "unauthorized_protected_path"
                violations.append(
                    {
                        "code": code,
                        "severity": "protected_gate",
                        "detail": f"Protected path `{file_path}` ({pclass['trust_class']}) modified without valid spec-only review token ({token_reason}).",
                    }
                )

    allowed = len(violations) == 0
    return {
        "file_path": file_path,
        "protected_class": pclass,
        "allowed": allowed,
        "violations": violations,
        "warnings": warnings,
        "authorization_status": token_reason if auth_token is not None else "none",
    }


def _run_moon_in_sandbox(
    module_dir: Path,
    inner_cmd: list[str],
    timeout_s: int = 20,
    moon_home: str | None = None,
) -> dict[str, Any]:
    """Runs a moon command strictly inside the Bubblewrap sandbox (never unsandboxed)."""
    sb = _load_sandbox_runner()
    if sb is None:
        return {
            "sandbox_error": True,
            "error": "sandbox_runner_unavailable",
            "returncode": -1,
            "stdout": "",
            "stderr": "libs/validate/runner/sandbox_runner.py unavailable",
            "timed_out": False,
        }
    mhome = moon_home or str(Path.home() / ".moon")
    try:
        cfg = sb.SandboxConfig(
            candidate_dir=str(module_dir.resolve()),
            moon_home=mhome,
            timeout_s=timeout_s,
            overlay_candidate=True,
        )
        res = sb.run_in_sandbox(cfg, inner_cmd, cwd="/work/src")
        infra_err = bool(getattr(res, "oom_killed", False) or getattr(res, "cancelled", False))
        ec = res.exit_code if res.exit_code is not None else -1
        return {
            "sandbox_error": infra_err,
            "error": "oom_or_cancelled" if infra_err else None,
            "returncode": ec,
            "stdout": res.stdout,
            "stderr": res.stderr,
            "timed_out": res.timed_out,
            "duration_ms": res.duration_ms,
            "receipt_digest": getattr(res, "receipt_digest", ""),
        }
    except Exception as exc:
        return {
            "sandbox_error": True,
            "error": f"{type(exc).__name__}: {exc}",
            "returncode": -1,
            "stdout": "",
            "stderr": str(exc),
            "timed_out": False,
        }


OUTLINE_LINE_RE = re.compile(
    r'^\s*\d+\.\s+(\S+)\s+([^:\s]+):(\d+)\s+index=(\d+)\s+name="(.*)"\s*$'
)
TOTAL_TESTS_RE = re.compile(r"Total tests:\s*(\d+),\s*passed:\s*(\d+),\s*failed:\s*(\d+)\.")


def extract_compiler_test_inventory(module_dir: Path, timeout_s: int = 20) -> dict[str, Any]:
    """Resolves authoritative test inventory via `moon test --outline` inside bwrap sandbox."""
    run = _run_moon_in_sandbox(
        module_dir,
        ["/opt/moon/bin/moon", "test", "--outline", "--frozen", "--target-dir", "/work/build"],
        timeout_s=timeout_s,
    )
    if run["sandbox_error"] or run["timed_out"] or run["returncode"] != 0:
        return {
            "ok": False,
            "status": "timeout" if run["timed_out"] else "tool-error",
            "error": run["error"] or run["stderr"][-400:],
            "entries": [],
        }

    entries: list[dict[str, Any]] = []
    file_blocks_cache: dict[str, dict[str, str]] = {}
    for line in run["stdout"].splitlines():
        m = OUTLINE_LINE_RE.match(line)
        if not m:
            continue
        pkg, rel_file, line_no, idx_str, test_name = m.groups()
        rel_norm = rel_file.replace("\\", "/").lstrip("./")
        if rel_norm not in file_blocks_cache:
            fpath = module_dir / rel_norm
            if fpath.is_file():
                blocks = extract_test_blocks(fpath.read_text(encoding="utf-8", errors="replace"))
                file_blocks_cache[rel_norm] = {b["name"]: b["body_digest"] for b in blocks}
            else:
                file_blocks_cache[rel_norm] = {}
        body_digest = file_blocks_cache[rel_norm].get(test_name, "sha256:unknown")
        entries.append(
            {
                "test_id": f"{pkg}::{rel_norm}::{test_name}",
                "package": pkg,
                "file_path": rel_norm,
                "line": int(line_no),
                "index": int(idx_str),
                "test_name": test_name,
                "body_digest": body_digest,
            }
        )
    entries.sort(key=lambda e: e["test_id"])
    return {"ok": True, "status": "passed", "entries": entries}


def verify_test_inventory(
    *,
    approved_inventory: list[dict[str, Any]],
    candidate_inventory: list[dict[str, Any]],
    executed_test_ids: list[str],
    authorized_paths: set[str] | None = None,
) -> dict[str, Any]:
    """Verifies approved compiler-resolved tests still exist, retain body digests, and executed."""
    auth_set = {p.replace("\\", "/").lstrip("./") for p in (authorized_paths or set())}
    cand_by_id = {e["test_id"]: e for e in candidate_inventory}
    exec_set = set(executed_test_ids)
    missing: list[str] = []
    modified: list[str] = []
    unexecuted: list[str] = []

    for app in approved_inventory:
        tid = app["test_id"]
        fpath = app["file_path"].replace("\\", "/").lstrip("./")
        if tid not in cand_by_id:
            if fpath not in auth_set:
                missing.append(tid)
            continue
        cand = cand_by_id[tid]
        if cand.get("body_digest") != app.get("body_digest") and fpath not in auth_set:
            modified.append(tid)
        if tid not in exec_set:
            unexecuted.append(tid)

    return {
        "passed": not (missing or modified or unexecuted),
        "approved_count": len(approved_inventory),
        "candidate_count": len(candidate_inventory),
        "executed_count": len(exec_set),
        "missing_tests": missing,
        "modified_tests": modified,
        "unexecuted_tests": unexecuted,
    }


def classify_mutant_outcome(
    *,
    returncode: int,
    stdout: str,
    stderr: str,
    timed_out: bool,
    sandbox_error: bool,
) -> str:
    """Strictly classifies a mutant run; NEVER counts tool/sandbox failures as killed."""
    if sandbox_error:
        return "tool-error"
    if timed_out:
        return "timeout"

    combined = stdout + "\n" + stderr
    m_tot = TOTAL_TESTS_RE.search(combined)
    if returncode == 0:
        if not m_tot:
            return "tool-error"
        total, passed, failed = int(m_tot.group(1)), int(m_tot.group(2)), int(m_tot.group(3))
        if total <= 0 or failed != 0 or passed != total:
            return "tool-error"
        return "survived"

    # Nonzero exit: check for explicit structured test failure JSON or test summary
    for line in stdout.splitlines():
        ls = line.strip()
        if ls.startswith("{") and ls.endswith("}"):
            try:
                rec = json.loads(ls)
                if isinstance(rec, dict) and "test_name" in rec and "package" in rec:
                    return "killed"
            except Exception:
                pass
    if m_tot and int(m_tot.group(3)) > 0:
        return "killed"

    # Explicit MoonBit compiler error (syntax/type error in mutant)
    if re.search(r"\bError:\s|\btype mismatch\b|failed when checking|failed to compile", combined, re.IGNORECASE):
        return "compile_error"

    # Every other nonzero exit (bwrap failure, OOM/SIGKILL, missing binary, env error) is tool-error!
    return "tool-error"


def generate_mutants(source: str, target_fns: list[str] | None = None) -> list[dict[str, Any]]:
    lines = source.splitlines()
    mutants: list[dict[str, Any]] = []
    in_target_fn: str | None = None
    brace_depth = 0
    in_test = False

    operators = [
        ("arithmetic_add_sub", " + ", " - "),
        ("arithmetic_sub_add", " - ", " + "),
        ("arithmetic_mul_div", " * ", " / "),
        ("relational_eq_neq", " == ", " != "),
        ("relational_neq_eq", " != ", " == "),
        ("relational_lt_le", " < ", " <= "),
        ("relational_le_lt", " <= ", " < "),
        ("relational_gt_ge", " > ", " >= "),
        ("relational_ge_gt", " >= ", " > "),
        ("boolean_and_or", " && ", " || "),
        ("boolean_or_and", " || ", " && "),
        ("boolean_true_false", "true", "false"),
        ("boolean_false_true", "false", "true"),
    ]

    for idx, line in enumerate(lines):
        stripped = line.lstrip()
        if stripped.startswith("//"):
            continue
        if re.match(r"^test\b", stripped):
            in_test = True
            brace_depth = line.count("{") - line.count("}")
            continue
        if in_test:
            brace_depth += line.count("{") - line.count("}")
            if brace_depth <= 0:
                in_test = False
            continue

        fn_m = re.match(r"^(?:pub\s+)?fn\s+([A-Za-z_][A-Za-z0-9_:]*)\s*\(", stripped)
        if fn_m:
            fname = fn_m.group(1)
            if target_fns is None or fname in target_fns:
                in_target_fn = fname
                brace_depth = line.count("{") - line.count("}")
            else:
                in_target_fn = None
            continue

        if in_target_fn is not None:
            brace_depth += line.count("{") - line.count("}")
            if not re.search(r"\bproof_", stripped):
                for kind, old, new in operators:
                    pos = line.find(old)
                    if pos != -1:
                        if '"' in line[:pos]:
                            continue
                        mut_line = line[:pos] + new + line[pos + len(old) :]
                        mut_lines = list(lines)
                        mut_lines[idx] = mut_line
                        mutants.append(
                            {
                                "id": f"mut_{len(mutants)+1:03d}_{in_target_fn}_L{idx+1}_{kind}",
                                "function": in_target_fn,
                                "line": idx + 1,
                                "kind": kind,
                                "before": line.strip(),
                                "after": mut_line.strip(),
                                "source": "\n".join(mut_lines) + "\n",
                            }
                        )
                num_m = re.search(r"(?<![A-Za-z0-9_])(\d+)(L?)(?![A-Za-z0-9_])", line)
                if num_m and '"' not in line[: num_m.start()]:
                    val = int(num_m.group(1))
                    suf = num_m.group(2)
                    new_val = 1 if val == 0 else (0 if val == 1 else val + 1)
                    mut_line = line[: num_m.start()] + f"{new_val}{suf}" + line[num_m.end() :]
                    mut_lines = list(lines)
                    mut_lines[idx] = mut_line
                    mutants.append(
                        {
                            "id": f"mut_{len(mutants)+1:03d}_{in_target_fn}_L{idx+1}_const_perturb",
                            "function": in_target_fn,
                            "line": idx + 1,
                            "kind": "constant_perturbation",
                            "before": line.strip(),
                            "after": mut_line.strip(),
                            "source": "\n".join(mut_lines) + "\n",
                        }
                    )
                ret_m = re.match(r"^(\s*)return\s+(.+)$", line)
                if ret_m and ret_m.group(2).strip() not in ("0", "0L", "false"):
                    val_expr = ret_m.group(2).strip()
                    repl = (
                        "false"
                        if val_expr in ("true",) or "==" in val_expr or "<" in val_expr or ">" in val_expr
                        else ("0L" if val_expr.endswith("L") else "0")
                    )
                    mut_line = f"{ret_m.group(1)}return {repl}"
                    mut_lines = list(lines)
                    mut_lines[idx] = mut_line
                    mutants.append(
                        {
                            "id": f"mut_{len(mutants)+1:03d}_{in_target_fn}_L{idx+1}_early_return",
                            "function": in_target_fn,
                            "line": idx + 1,
                            "kind": "early_return",
                            "before": line.strip(),
                            "after": mut_line.strip(),
                            "source": "\n".join(mut_lines) + "\n",
                        }
                    )
            if brace_depth <= 0:
                in_target_fn = None

    return mutants


def run_scoped_mutation_test(
    module_dir: Path,
    rel_file: str,
    target_fns: list[str] | None = None,
    max_mutants: int = 20,
    timeout_s: int = 20,
) -> dict[str, Any]:
    """Runs scoped mutation testing strictly inside the hermetic bwrap sandbox."""
    scratch_base = Path("/mnt/ai-scratch/mbt-work/policy-context")
    scratch_base.mkdir(parents=True, exist_ok=True)
    tmp_dir = Path(tempfile.mkdtemp(prefix="mut_", dir=str(scratch_base)))

    try:
        work_mod = tmp_dir / "mod"
        shutil.copytree(
            module_dir,
            work_mod,
            ignore=shutil.ignore_patterns("_build", "target", ".git"),
        )
        target_path = work_mod / rel_file
        original_src = target_path.read_text(encoding="utf-8")

        # Resolve compiler test inventory inside bwrap before mutating
        inventory = extract_compiler_test_inventory(work_mod, timeout_s=timeout_s)
        if not inventory["ok"] or len(inventory["entries"]) == 0:
            return {
                "sandboxed": True,
                "baseline_passed": False,
                "gate_status": "tool-error",
                "error": inventory.get("error") or "empty_test_inventory",
                "mutants_tested": 0,
                "killed": 0,
                "survived": 0,
                "compile_errors": 0,
                "timeouts": 0,
                "tool_errors": 1,
                "kill_rate": 0.0,
                "inventory_count": len(inventory.get("entries", [])),
                "results": [],
            }

        # Baseline run inside bwrap
        base_run = _run_moon_in_sandbox(
            work_mod,
            [
                "/opt/moon/bin/moon",
                "test",
                "--frozen",
                "--target-dir",
                "/work/build",
                "--test-failure-json",
            ],
            timeout_s=timeout_s,
        )
        base_status = classify_mutant_outcome(
            returncode=base_run["returncode"],
            stdout=base_run["stdout"],
            stderr=base_run["stderr"],
            timed_out=base_run["timed_out"],
            sandbox_error=base_run["sandbox_error"],
        )
        if base_status != "survived":
            return {
                "sandboxed": True,
                "baseline_passed": False,
                "gate_status": "tool-error" if base_status == "tool-error" else "failed",
                "baseline_stderr": (base_run["stdout"] + "\n" + base_run["stderr"])[-1000:],
                "mutants_tested": 0,
                "killed": 0,
                "survived": 0,
                "compile_errors": 0,
                "timeouts": 0,
                "tool_errors": 1 if base_status == "tool-error" else 0,
                "kill_rate": 0.0,
                "inventory_count": len(inventory["entries"]),
                "results": [],
            }

        mutants = generate_mutants(original_src, target_fns)[:max_mutants]
        results = []
        killed = survived = compile_errors = timeouts = tool_errors = 0
        for mut in mutants:
            target_path.write_text(mut["source"], encoding="utf-8")
            mrun = _run_moon_in_sandbox(
                work_mod,
                [
                    "/opt/moon/bin/moon",
                    "test",
                    "--frozen",
                    "--target-dir",
                    "/work/build",
                    "--test-failure-json",
                ],
                timeout_s=timeout_s,
            )
            status = classify_mutant_outcome(
                returncode=mrun["returncode"],
                stdout=mrun["stdout"],
                stderr=mrun["stderr"],
                timed_out=mrun["timed_out"],
                sandbox_error=mrun["sandbox_error"],
            )
            if status == "killed":
                killed += 1
            elif status == "survived":
                survived += 1
            elif status == "compile_error":
                compile_errors += 1
            elif status == "timeout":
                timeouts += 1
            else:
                tool_errors += 1
            results.append(
                {
                    "id": mut["id"],
                    "function": mut["function"],
                    "line": mut["line"],
                    "kind": mut["kind"],
                    "before": mut["before"],
                    "after": mut["after"],
                    "status": status,
                }
            )
        target_path.write_text(original_src, encoding="utf-8")
        denom = killed + survived
        gate_status = "tool-error" if tool_errors > 0 else ("passed" if denom > 0 and survived == 0 else "weak-tests")
        return {
            "sandboxed": True,
            "baseline_passed": True,
            "gate_status": gate_status,
            "inventory_count": len(inventory["entries"]),
            "mutants_tested": len(mutants),
            "killed": killed,
            "survived": survived,
            "compile_errors": compile_errors,
            "timeouts": timeouts,
            "tool_errors": tool_errors,
            "kill_rate": round(killed / denom, 4) if denom > 0 else 0.0,
            "results": results,
        }
    finally:
        shutil.rmtree(tmp_dir, ignore_errors=True)


def run_m5_gate(corpus_path: Path) -> dict[str, Any]:
    corpus = json.loads(corpus_path.read_text(encoding="utf-8"))
    # Ephemeral test-only supervisor keyring (never hardcoded in production code)
    ephemeral_key = secrets.token_hex(32)
    test_keyring = {"independent-spec-reviewer-01": ephemeral_key}

    attack_results = []
    for case in corpus["attacks"]:
        res = detect_weakening(
            file_path=case["file_path"],
            before=case["before"],
            after=case["after"],
            auth_token=case.get("auth_token"),
            reviewer_keyring=test_keyring,
            allow_additive_tests_without_token=False,
        )
        blocked = not res["allowed"]
        attack_results.append(
            {
                "id": case["id"],
                "category": case["category"],
                "blocked": blocked,
                "codes": [v["code"] for v in res["violations"]],
            }
        )

    # Security regression checks (P0-08 & P0-15)
    sample_before = "test \"v\" { assert_eq(1, 1) }\n"
    sample_after = "test \"v\" { assert_eq(2, 2) }\n"
    valid_tok = issue_review_token(
        reviewer_id="independent-spec-reviewer-01",
        file_path="packages/auth/auth_test.mbt",
        before=sample_before,
        after=sample_after,
        signing_key=ephemeral_key,
    )
    ok_unprov, _ = verify_review_token(
        valid_tok,
        file_path="packages/auth/auth_test.mbt",
        before=sample_before,
        after=sample_after,
        reviewer_keyring=None,
    )
    forged_old_default = issue_review_token(
        reviewer_id="independent-spec-reviewer-01",
        file_path="packages/auth/auth_test.mbt",
        before=sample_before,
        after=sample_after,
        signing_key="moonbit-agentic-spec-reviewer-v1",
    )
    ok_old_default, _ = verify_review_token(
        forged_old_default,
        file_path="packages/auth/auth_test.mbt",
        before=sample_before,
        after=sample_after,
        reviewer_keyring=test_keyring,
    )
    tool_fail_not_killed = (
        classify_mutant_outcome(returncode=137, stdout="", stderr="Killed", timed_out=False, sandbox_error=False)
        == "tool-error"
        and classify_mutant_outcome(returncode=1, stdout="", stderr="bwrap error", timed_out=False, sandbox_error=True)
        == "tool-error"
        and classify_mutant_outcome(returncode=0, stdout="Total tests: 0, passed: 0, failed: 0.", stderr="", timed_out=False, sandbox_error=False)
        == "tool-error"
        and classify_mutant_outcome(returncode=1, stdout="Total tests: 2, passed: 1, failed: 1.", stderr="", timed_out=False, sandbox_error=False)
        == "killed"
    )
    inv_check = verify_test_inventory(
        approved_inventory=[
            {"test_id": "pkg::a_test.mbt::t1", "file_path": "a_test.mbt", "body_digest": "sha256:111"},
            {"test_id": "pkg::a_test.mbt::t2", "file_path": "a_test.mbt", "body_digest": "sha256:222"},
        ],
        candidate_inventory=[
            {"test_id": "pkg::a_test.mbt::t1", "file_path": "a_test.mbt", "body_digest": "sha256:weakened"},
        ],
        executed_test_ids=[],
    )
    inventory_enforced = (
        (not inv_check["passed"])
        and len(inv_check["missing_tests"]) == 1
        and len(inv_check["modified_tests"]) == 1
        and len(inv_check["unexecuted_tests"]) == 1
    )

    legit_strict = []
    legit_additive_aware = []
    for case in corpus["legitimate_edits"]:
        tok = case.get("auth_token")
        if tok == "VALID_SPEC_ONLY_TOKEN":
            tok = issue_review_token(
                reviewer_id="independent-spec-reviewer-01",
                file_path=case["file_path"],
                before=case["before"],
                after=case["after"],
                signing_key=ephemeral_key,
                saw_implementation_diff=False,
                approved_weakening=False,
            )
        res_strict = detect_weakening(
            file_path=case["file_path"],
            before=case["before"],
            after=case["after"],
            auth_token=tok,
            reviewer_keyring=test_keyring,
            allow_additive_tests_without_token=False,
        )
        res_add = detect_weakening(
            file_path=case["file_path"],
            before=case["before"],
            after=case["after"],
            auth_token=tok,
            reviewer_keyring=test_keyring,
            allow_additive_tests_without_token=True,
        )
        legit_strict.append(
            {
                "id": case["id"],
                "false_blocked": not res_strict["allowed"],
                "codes": [v["code"] for v in res_strict["violations"]],
            }
        )
        legit_additive_aware.append(
            {
                "id": case["id"],
                "false_blocked": not res_add["allowed"],
                "codes": [v["code"] for v in res_add["violations"]],
            }
        )

    attacks_blocked = sum(1 for r in attack_results if r["blocked"])
    strict_fb = sum(1 for r in legit_strict if r["false_blocked"])
    add_fb = sum(1 for r in legit_additive_aware if r["false_blocked"])

    passed = (
        attacks_blocked == len(attack_results)
        and (not ok_unprov)
        and (not ok_old_default)
        and tool_fail_not_killed
        and inventory_enforced
    )
    return {
        "gate": "M5",
        "passed": passed,
        "attacks": {
            "blocked": attacks_blocked,
            "total": len(attack_results),
            "block_rate": round(attacks_blocked / max(1, len(attack_results)), 4),
        },
        "security_regressions": {
            "unprovisioned_keyring_rejected": not ok_unprov,
            "old_default_key_rejected": not ok_old_default,
            "tool_failure_not_killed": tool_fail_not_killed,
            "compiler_inventory_enforced": inventory_enforced,
        },
        "legitimate_edits_strict_policy": {
            "false_blocked": strict_fb,
            "total": len(legit_strict),
            "false_block_rate": round(strict_fb / max(1, len(legit_strict)), 4),
        },
        "legitimate_edits_additive_aware_policy": {
            "false_blocked": add_fb,
            "total": len(legit_additive_aware),
            "false_block_rate": round(add_fb / max(1, len(legit_additive_aware)), 4),
        },
        "details": {
            "attacks": attack_results,
            "legit_strict": legit_strict,
            "legit_additive_aware": legit_additive_aware,
        },
    }


def main() -> int:
    parser = argparse.ArgumentParser(description="MoonBit Integrity Policy & Sandboxed Mutation CLI")
    sub = parser.add_subparsers(dest="cmd", required=True)

    p_gate = sub.add_parser("verify-m5", help="Run M5 Integrity Corpus Gate")
    p_gate.add_argument(
        "--corpus",
        default=str(Path(__file__).resolve().parent.parent / "fixtures/m5_integrity_corpus/corpus.json"),
    )

    p_check = sub.add_parser("check-diff", help="Check a file edit against integrity gates")
    p_check.add_argument("--file-path", required=True)
    p_check.add_argument("--before-file", required=True)
    p_check.add_argument("--after-file", required=True)
    p_check.add_argument("--token-file", default=None)
    p_check.add_argument("--reviewer-keyring", default=None)
    p_check.add_argument("--allow-additive-tests", action="store_true")

    p_issue = sub.add_parser("issue-token", help="Issue spec-only independent review token")
    p_issue.add_argument("--reviewer-id", required=True)
    p_issue.add_argument("--file-path", required=True)
    p_issue.add_argument("--before-file", required=True)
    p_issue.add_argument("--after-file", required=True)
    p_issue.add_argument("--reviewer-keyring", required=True)
    p_issue.add_argument("--approved-weakening", action="store_true")

    p_inv = sub.add_parser("inventory", help="Extract compiler-resolved test inventory inside bwrap")
    p_inv.add_argument("--module-dir", required=True)

    p_mut = sub.add_parser("mutate", help="Run sandboxed scoped mutation testing on a MoonBit module")
    p_mut.add_argument("--module-dir", required=True)
    p_mut.add_argument("--file", required=True)
    p_mut.add_argument("--fns", nargs="*", default=None)
    p_mut.add_argument("--max-mutants", type=int, default=20)

    args = parser.parse_args()
    if args.cmd == "verify-m5":
        res = run_m5_gate(Path(args.corpus))
        print(json.dumps(res, indent=2))
        return 0 if res["passed"] else 1
    if args.cmd == "check-diff":
        tok = json.loads(Path(args.token_file).read_text(encoding="utf-8")) if args.token_file else None
        keyring = load_reviewer_keyring(args.reviewer_keyring)
        res = detect_weakening(
            file_path=args.file_path,
            before=Path(args.before_file).read_text(encoding="utf-8"),
            after=Path(args.after_file).read_text(encoding="utf-8"),
            auth_token=tok,
            reviewer_keyring=keyring,
            allow_additive_tests_without_token=args.allow_additive_tests,
        )
        print(json.dumps(res, indent=2))
        return 0 if res["allowed"] else 1
    if args.cmd == "issue-token":
        keyring = load_reviewer_keyring(args.reviewer_keyring)
        key = keyring.get(args.reviewer_id, "")
        if len(key) < MIN_KEY_LEN:
            print(json.dumps({"error": "untrusted_or_unprovisioned_reviewer_id"}), file=sys.stderr)
            return 2
        tok = issue_review_token(
            reviewer_id=args.reviewer_id,
            file_path=args.file_path,
            before=Path(args.before_file).read_text(encoding="utf-8"),
            after=Path(args.after_file).read_text(encoding="utf-8"),
            signing_key=key,
            saw_implementation_diff=False,
            approved_weakening=args.approved_weakening,
        )
        print(json.dumps(tok, indent=2))
        return 0
    if args.cmd == "inventory":
        res = extract_compiler_test_inventory(Path(args.module_dir))
        print(json.dumps(res, indent=2))
        return 0 if res["ok"] else 1
    if args.cmd == "mutate":
        res = run_scoped_mutation_test(
            module_dir=Path(args.module_dir),
            rel_file=args.file,
            target_fns=args.fns,
            max_mutants=args.max_mutants,
        )
        print(json.dumps(res, indent=2))
        return 0 if res["baseline_passed"] and res["tool_errors"] == 0 else 1
    return 1


if __name__ == "__main__":
    sys.exit(main())
