#!/usr/bin/env python3
"""
Stateless MCP 2026-07-28 Security & Multi-Replica Integration Test Suite (P0-13, P1-09, C06, C08, C16).

Proves:
1. Stdio JSON-RPC transport works without mandatory handshake (`server/discover`, `tools/list`, `tools/call`).
2. Stateless HTTP transport (`POST /mcp`) with TWO independent authenticated replicas (`replica-A` & `replica-B`):
   - Zero sessions (`Mcp-Session-Id` absent)
   - Origin validation: rejects disallowed Origin (`https://evil.example`) with HTTP 403!
   - Bearer token authorization: rejects missing/wrong token with HTTP 401!
   - Non-loopback bind without auth token refused cleanly at startup (exit 2)!
   - Repo allowlist enforcement: rejects out-of-root repo/path with HTTP 403 + JSON-RPC -32020!
   - Required MCP 2026-07-28 headers (`MCP-Protocol-Version`, `Mcp-Method`, `Mcp-Name`): missing or
     mismatching returns HTTP 400 + exact July error code `-32020`! Incompatible `Accept` -> HTTP 406!
   - Bounded request size: oversized payload returns HTTP 413 without crashing replica!
   - Read-only scratch dir fallback: inline proposal succeeds (or returns structured error) and replica
     survives to serve the next request cleanly!
   - Cross-replica horizontal scalability: publish/find/context_build/propose/validate on A ->
     poll `tasks/get` on B -> cancel via `tasks/update` on A -> commit rejected on B (Invariant 5)!
   - Every emitted context pack & evidence record conforms to Draft 2020-12 v1 JSON Schemas!
"""

from __future__ import annotations

import json
import os
import shutil
import socket
import subprocess
import sys
import time
import urllib.error
import urllib.request
from pathlib import Path

PLATFORM_ROOT = Path(__file__).resolve().parents[2]
MCP_BIN = PLATFORM_ROOT / "libs" / "mcp" / "bin" / "agentic-mcp.mjs"
LEDGERFLOW_SRC = PLATFORM_ROOT / "beta-app" / "ledgerflow"
SCRATCH_REPO = Path("/mnt/ai-scratch/mbt-work/cli-mcp-plugins/mcp_e2e_ledgerflow")
RO_SCRATCH = Path("/mnt/ai-scratch/mbt-work/cli-mcp-plugins/mcp_ro_scratch")

sys.path.insert(0, str(PLATFORM_ROOT / "libs" / "facts" / "tools"))
import schema_codecs as sc  # noqa: E402

TRACEPARENT = "00-99887766554433221100aabbccddeeff-1122334455667788-01"
TEST_TOKEN = "selune-test-bearer-token-2026-07-28"


def free_port() -> int:
    with socket.socket(socket.AF_INET, socket.SOCK_STREAM) as s:
        s.bind(("127.0.0.1", 0))
        return s.getsockname()[1]


def setup_repo() -> Path:
    if SCRATCH_REPO.exists():
        shutil.rmtree(SCRATCH_REPO)
    SCRATCH_REPO.parent.mkdir(parents=True, exist_ok=True)
    shutil.copytree(
        LEDGERFLOW_SRC,
        SCRATCH_REPO,
        ignore=shutil.ignore_patterns(".git", ".agentic", "_build", ".mooncakes"),
    )
    env = os.environ.copy()
    env["GIT_NO_LAZY_FETCH"] = "1"
    subprocess.run(["git", "-C", str(SCRATCH_REPO), "init", "-b", "master"], check=True, capture_output=True, env=env)
    subprocess.run(["git", "-C", str(SCRATCH_REPO), "add", "."], check=True, capture_output=True, env=env)
    subprocess.run(
        [
            "git",
            "-C",
            str(SCRATCH_REPO),
            "-c",
            "user.name=Charles Hoskinson",
            "-c",
            "user.email=charles.hoskinson@gmail.com",
            "commit",
            "-m",
            "mcp test baseline",
        ],
        check=True,
        capture_output=True,
        env=env,
    )
    # Symlink MoonBit dependency cache AFTER commit so `.mooncakes` is never tracked in Git HEAD
    if (LEDGERFLOW_SRC / ".mooncakes").exists():
        os.symlink(LEDGERFLOW_SRC / ".mooncakes", SCRATCH_REPO / ".mooncakes")
    return SCRATCH_REPO


def http_rpc(
    port: int,
    method: str,
    params: dict | None = None,
    *,
    req_id: int = 1,
    proto_hdr: str | None = "2026-07-28",
    mcp_method_hdr: str | None = "__AUTO__",
    mcp_name_hdr: str | None = "__AUTO__",
    origin_hdr: str | None = None,
    auth_token: str | None = TEST_TOKEN,
    accept_hdr: str | None = "application/json",
    raw_bytes: bytes | None = None,
) -> tuple[int, dict[str, str], dict]:
    payload = {"jsonrpc": "2.0", "id": req_id, "method": method}
    if params is not None:
        payload["params"] = params
    body = raw_bytes if raw_bytes is not None else json.dumps(payload).encode("utf-8")

    headers: dict[str, str] = {
        "Content-Type": "application/json",
        "traceparent": TRACEPARENT,
    }
    if proto_hdr is not None:
        headers["MCP-Protocol-Version"] = proto_hdr
    if mcp_method_hdr == "__AUTO__":
        headers["Mcp-Method"] = method
    elif mcp_method_hdr is not None:
        headers["Mcp-Method"] = mcp_method_hdr
    if mcp_name_hdr == "__AUTO__":
        if method == "tools/call" and params and "name" in params:
            headers["Mcp-Name"] = params["name"]
    elif mcp_name_hdr is not None:
        headers["Mcp-Name"] = mcp_name_hdr
    if origin_hdr is not None:
        headers["Origin"] = origin_hdr
    if auth_token is not None:
        headers["Authorization"] = f"Bearer {auth_token}"
    if accept_hdr is not None:
        headers["Accept"] = accept_hdr

    req = urllib.request.Request(
        f"http://127.0.0.1:{port}/mcp",
        data=body,
        headers=headers,
        method="POST",
    )
    try:
        with urllib.request.urlopen(req, timeout=45) as resp:
            return resp.status, dict(resp.headers.items()), json.loads(resp.read().decode("utf-8"))
    except urllib.error.HTTPError as e:
        return e.code, dict(e.headers.items()), json.loads(e.read().decode("utf-8"))


def wait_ready(port: int) -> None:
    for _ in range(50):
        try:
            with urllib.request.urlopen(f"http://127.0.0.1:{port}/healthz", timeout=1) as r:
                if r.status == 200:
                    return
        except Exception:
            time.sleep(0.1)
    raise RuntimeError(f"MCP HTTP replica on port {port} did not become ready")


def test_stdio(repo: Path) -> None:
    reqs = [
        {"jsonrpc": "2.0", "id": 1, "method": "server/discover"},
        {"jsonrpc": "2.0", "id": 2, "method": "tools/list"},
        {
            "jsonrpc": "2.0",
            "id": 3,
            "method": "tools/call",
            "params": {"name": "agentic_lock", "arguments": {"repo": str(repo)}},
        },
    ]
    inp = "\n".join(json.dumps(r) for r in reqs) + "\n"
    proc = subprocess.run(
        ["node", str(MCP_BIN), "--transport", "stdio", "--repo", str(repo), "--allow-repo", str(repo)],
        input=inp,
        capture_output=True,
        text=True,
        timeout=30,
        check=True,
    )
    lines = [json.loads(ln) for ln in proc.stdout.strip().splitlines() if ln.strip()]
    assert len(lines) == 3
    assert lines[0]["result"]["protocolVersion"] == "2026-07-28"
    assert lines[0]["result"]["stateless"] is True
    tool_names = [t["name"] for t in lines[1]["result"]["tools"]]
    assert len(tool_names) == 20, f"Expected 20 tools, got {len(tool_names)}"
    assert tool_names == sorted(tool_names), "SEP-2549 tools/list must be lexicographically sorted"
    for wt in ("agentic_wiki_index", "agentic_wiki_lint", "agentic_wiki_query"):
        assert wt in tool_names, f"Missing wiki tool {wt}"
    assert lines[1]["result"]["cacheScope"] == "global"
    assert lines[2]["result"]["isError"] is False
    assert lines[2]["result"]["structuredContent"]["toolchain_digest"].startswith("tc:sha256:")
    print("[PASS] MCP stdio stateless round-trip (discover + 20 sorted tools + tools/call)")


def test_non_loopback_requires_auth(repo: Path) -> None:
    proc = subprocess.run(
        ["node", str(MCP_BIN), "--transport", "http", "--host", "0.0.0.0", "--port", "0", "--repo", str(repo)],
        capture_output=True,
        text=True,
        timeout=10,
    )
    assert proc.returncode == 2, f"Expected exit 2 for unauthenticated 0.0.0.0 bind, got {proc.returncode}"

    bad_policy = json.dumps({"principals": [{"id": "bad", "token": "t1", "role": "superadmin", "repos": "*"}]})
    proc_bad = subprocess.run(
        [
            "node",
            str(MCP_BIN),
            "--transport",
            "http",
            "--host",
            "127.0.0.1",
            "--port",
            "0",
            "--repo",
            str(repo),
            "--auth-policy",
            bad_policy,
        ],
        capture_output=True,
        text=True,
        timeout=10,
    )
    assert proc_bad.returncode == 2, f"Expected exit 2 for invalid RBAC role in policy, got {proc_bad.returncode}"
    print("[PASS] Non-loopback bind without auth & invalid RBAC policy refused cleanly (exit 2)")


def test_rbac_and_schema_validation(repo: Path) -> None:
    """Prove P0-13 (per-principal RBAC on same repo) and P1-09 (strict JSON Schema type checks before dispatch)."""
    reader_tok = "selune-reader-token-r2d"
    publisher_tok = "selune-publisher-token-r2d"
    other_tok = "selune-other-repo-token-r2d"
    other_repo = repo.parent / "mcp_other_allowed_repo"
    other_repo.mkdir(parents=True, exist_ok=True)
    policy_path = repo.parent / "mcp_rbac_policy.json"
    policy_doc = {
        "principals": [
            {
                "id": "ci-reader",
                "token": reader_tok,
                "repos": {str(repo): "read_only"},
            },
            {
                "id": "release-publisher",
                "token": publisher_tok,
                "repos": {str(repo): "publisher", str(other_repo): "read_only"},
            },
            {
                "id": "other-repo-publisher",
                "token": other_tok,
                "repos": {str(other_repo): "publisher"},
            },
        ]
    }
    policy_path.write_text(json.dumps(policy_doc, indent=2), encoding="utf-8")

    port = free_port()
    proc = subprocess.Popen(
        [
            "node",
            str(MCP_BIN),
            "--transport",
            "http",
            "--host",
            "127.0.0.1",
            "--port",
            str(port),
            "--repo",
            str(repo),
            "--allow-repo",
            str(repo),
            "--allow-repo",
            str(other_repo),
            "--auth-policy",
            str(policy_path),
            "--instance-id",
            "replica-RBAC",
        ],
        stdout=subprocess.PIPE,
        stderr=subprocess.PIPE,
    )
    try:
        wait_ready(port)

        # Verify /healthz reports RBAC active without leaking tokens
        with urllib.request.urlopen(f"http://127.0.0.1:{port}/healthz", timeout=5) as r:
            hz = json.loads(r.read().decode("utf-8"))
            assert hz["authRequired"] is True and hz["rbacEnabled"] is True and hz["principalCount"] == 3
            assert reader_tok not in json.dumps(hz) and publisher_tok not in json.dumps(hz)

        # 1. Missing/unknown bearer token -> HTTP 401
        st_no, _, _ = http_rpc(port, "tools/list", auth_token=None)
        assert st_no == 401
        st_bad, _, _ = http_rpc(port, "tools/list", auth_token="not-a-valid-principal-token")
        assert st_bad == 401

        # 2. Publisher publishes & prepares a candidate/task on `repo`
        st_pub, _, pub = http_rpc(
            port,
            "tools/call",
            {"name": "agentic_publish", "arguments": {"repo": str(repo)}},
            auth_token=publisher_tok,
        )
        assert st_pub == 200 and not pub["result"]["isError"], pub
        assert pub["result"]["_meta"]["principal"] == "release-publisher"
        assert pub["result"]["_meta"]["role"] == "publisher"
        base_rev = pub["result"]["structuredContent"]["revision"]

        plan = {
            "base": base_rev,
            "operations": [
                {
                    "op": "Rename",
                    "symbol": "def:packages/auth/fn/normalize_subject",
                    "new_name": "canonicalize_subject_rbac",
                }
            ],
            "read_set": [],
        }
        st_pr, _, pr = http_rpc(
            port,
            "tools/call",
            {"name": "agentic_propose", "arguments": {"repo": str(repo), "base": base_rev, "plan": plan}},
            auth_token=publisher_tok,
        )
        assert st_pr == 200 and not pr["result"]["isError"], pr
        cand_id = pr["result"]["structuredContent"]["candidate_id"]

        st_val, _, val = http_rpc(
            port,
            "tools/call",
            {"name": "agentic_validate", "arguments": {"repo": str(repo), "candidate": cand_id}},
            auth_token=publisher_tok,
        )
        assert st_val == 200 and not val["result"]["isError"], val
        task_id = val["result"]["task"]["taskId"]

        # 3. SAME REPO: `ci-reader` (read_only) SUCCEEDS on read-only tools & tasks/get
        for read_call in [
            {"name": "agentic_lock", "arguments": {"repo": str(repo)}},
            {"name": "agentic_find", "arguments": {"repo": str(repo), "name": "auth.verify"}},
            {
                "name": "agentic_context_build",
                "arguments": {"repo": str(repo), "task": "Inspect auth", "revision": base_rev, "token_budget": 4096},
            },
            {"name": "agentic_wiki_index", "arguments": {"repo": str(repo)}},
            {"name": "agentic_evidence", "arguments": {"repo": str(repo), "subject": "all"}},
            {"name": "agentic_export_scip", "arguments": {"repo": str(repo), "revision": base_rev}},
        ]:
            st_r, _, res_r = http_rpc(port, "tools/call", read_call, auth_token=reader_tok)
            assert st_r == 200 and not res_r["result"]["isError"], (read_call["name"], st_r, res_r)
            assert res_r["result"]["_meta"]["principal"] == "ci-reader"
            assert res_r["result"]["_meta"]["role"] == "read_only"

        # Read-only stdout export-ogs is ALSO authorized by RBAC (HTTP 200, never 403/-32020; file-writing out= IS denied below)
        st_ogs_ro, _, res_ogs_ro = http_rpc(
            port,
            "tools/call",
            {"name": "agentic_export_ogs", "arguments": {"repo": str(repo), "revision": base_rev}},
            auth_token=reader_tok,
        )
        assert st_ogs_ro == 200 and "result" in res_ogs_ro and res_ogs_ro["result"]["_meta"]["role"] == "read_only"

        st_tg, _, tg = http_rpc(
            port, "tasks/get", {"taskId": task_id, "repo": str(repo)}, auth_token=reader_tok
        )
        assert st_tg == 200 and tg["result"]["taskId"] == task_id
        assert tg["result"]["_meta"]["principal"] == "ci-reader"

        # 4. SAME REPO: `ci-reader` (read_only) DENIED (HTTP 403 + JSON-RPC -32020) on EVERY mutating operation
        for mut_call in [
            {"name": "agentic_commit", "arguments": {"repo": str(repo), "candidate": cand_id}},
            {"name": "agentic_propose", "arguments": {"repo": str(repo), "base": base_rev, "plan": plan}},
            {"name": "agentic_publish", "arguments": {"repo": str(repo)}},
            {"name": "agentic_revert", "arguments": {"repo": str(repo), "revision": base_rev}},
            {"name": "agentic_validate", "arguments": {"repo": str(repo), "candidate": cand_id}},
            {
                "name": "agentic_export_ogs",
                "arguments": {"repo": str(repo), "revision": base_rev, "out": str(repo / "out.ogs.json")},
            },
            {
                "name": "agentic_export_scip",
                "arguments": {"repo": str(repo), "revision": base_rev, "out_pb": str(repo / "out.scip")},
            },
        ]:
            st_d, _, err_d = http_rpc(port, "tools/call", mut_call, auth_token=reader_tok)
            assert st_d == 403 and err_d["error"]["code"] == -32020, (mut_call["name"], st_d, err_d)

        st_tu_deny, _, err_tu_deny = http_rpc(
            port, "tasks/update", {"taskId": task_id, "action": "cancel", "repo": str(repo)}, auth_token=reader_tok
        )
        assert st_tu_deny == 403 and err_tu_deny["error"]["code"] == -32020

        # 5. Cross-repo principal isolation: `other-repo-publisher` is forbidden even from reading `repo`
        st_cross, _, err_cross = http_rpc(
            port,
            "tools/call",
            {"name": "agentic_find", "arguments": {"repo": str(repo), "name": "auth.verify"}},
            auth_token=other_tok,
        )
        assert st_cross == 403 and err_cross["error"]["code"] == -32020

        # Cross-repo principal isolation for `release-publisher`: read_only on `other_repo` -> cannot publish `other_repo`
        st_other_mut, _, err_other_mut = http_rpc(
            port,
            "tools/call",
            {"name": "agentic_publish", "arguments": {"repo": str(other_repo)}},
            auth_token=publisher_tok,
        )
        assert st_other_mut == 403 and err_other_mut["error"]["code"] == -32020

        # 6. SAME REPO: `release-publisher` SUCCEEDS on tasks/update cancel (proving publisher != reader on same repo)
        st_tu_ok, _, tu_ok = http_rpc(
            port, "tasks/update", {"taskId": task_id, "action": "cancel", "repo": str(repo)}, auth_token=publisher_tok
        )
        assert st_tu_ok == 200 and tu_ok["result"]["status"] == "cancelled"
        assert tu_ok["result"]["_meta"]["principal"] == "release-publisher"
        print("[PASS] P0-13 per-principal RBAC enforced (read_only vs publisher on same repo + cross-repo isolation)")

        # 7. P1-09 Full JSON Schema argument type & bounds validation BEFORE dispatch (all -> HTTP 400 + JSON-RPC -32602)
        bad_tool_calls = [
            # Non-object arguments container
            {"name": "agentic_lock", "arguments": "not-an-object"},
            {"name": "agentic_lock", "arguments": ["not", "an", "object"]},
            # Bad repo type
            {"name": "agentic_lock", "arguments": {"repo": 12345}},
            {"name": "agentic_lock", "arguments": {"repo": ""}},
            # Integer type & bounds checks (string, float, boolean, negative)
            {
                "name": "agentic_context_build",
                "arguments": {"repo": str(repo), "task": "Inspect", "token_budget": "12000"},
            },
            {
                "name": "agentic_context_build",
                "arguments": {"repo": str(repo), "task": "Inspect", "token_budget": 12.5},
            },
            {
                "name": "agentic_context_build",
                "arguments": {"repo": str(repo), "task": "Inspect", "token_budget": True},
            },
            {
                "name": "agentic_context_build",
                "arguments": {"repo": str(repo), "task": "Inspect", "token_budget": 0},
            },
            {"name": "agentic_deps", "arguments": {"repo": str(repo), "def": "def:x", "depth": -1}},
            # String type checks
            {"name": "agentic_find", "arguments": {"repo": str(repo), "name": 999}},
            {"name": "agentic_context_build", "arguments": {"repo": str(repo), "task": ["not", "str"]}},
            {"name": "agentic_validate", "arguments": {"repo": str(repo), "candidate": ""}},
            # Boolean type checks
            {"name": "agentic_validate", "arguments": {"repo": str(repo), "candidate": cand_id, "no_cache": "true"}},
            {
                "name": "agentic_context_build",
                "arguments": {"repo": str(repo), "task": "Inspect", "include_knowledge": 1},
            },
            # Array & array-item type checks
            {"name": "agentic_context_expand", "arguments": {"repo": str(repo), "pack": "p1", "handles": "not-array"}},
            {"name": "agentic_context_expand", "arguments": {"repo": str(repo), "pack": "p1", "handles": []}},
            {"name": "agentic_context_expand", "arguments": {"repo": str(repo), "pack": "p1", "handles": [123]}},
            {"name": "agentic_commit", "arguments": {"repo": str(repo), "candidate": cand_id, "evidence": ["ok", 42]}},
            # Object type checks
            {"name": "agentic_propose", "arguments": {"repo": str(repo), "plan": "not-an-object"}},
            {"name": "agentic_propose", "arguments": {"repo": str(repo), "plan": ["not-an-object"]}},
            {"name": "agentic_propose", "arguments": {"repo": str(repo), "plan": None}},
            # Unexpected additional property rejected
            {"name": "agentic_lock", "arguments": {"repo": str(repo), "unexpected_extra_arg": True}},
        ]
        for bad_call in bad_tool_calls:
            st_b, _, err_b = http_rpc(port, "tools/call", bad_call, auth_token=publisher_tok)
            assert st_b == 400 and err_b["error"]["code"] == -32602, (bad_call, st_b, err_b)

        # Bad param types on tasks/get & tasks/update
        st_btg, _, err_btg = http_rpc(
            port, "tasks/get", {"taskId": 12345, "repo": str(repo)}, auth_token=publisher_tok
        )
        assert st_btg == 400 and err_btg["error"]["code"] == -32602
        st_btu, _, err_btu = http_rpc(
            port, "tasks/update", {"taskId": task_id, "action": "invalid_action", "repo": str(repo)}, auth_token=publisher_tok
        )
        assert st_btu == 400 and err_btu["error"]["code"] == -32602
        print(f"[PASS] P1-09 strict JSON Schema argument validation rejected all {len(bad_tool_calls) + 2} malformed requests (400/-32602)")
    finally:
        proc.terminate()
        proc.wait(timeout=5)
        if policy_path.exists():
            policy_path.unlink()
        if other_repo.exists():
            shutil.rmtree(other_repo)


def test_http_multi_replica(repo: Path) -> None:
    port_a = free_port()
    port_b = free_port()
    # Create an intentionally read-only scratch dir to verify P1-09 replica resilience!
    if RO_SCRATCH.exists():
        os.chmod(RO_SCRATCH, 0o700)
        shutil.rmtree(RO_SCRATCH)
    RO_SCRATCH.mkdir(parents=True, exist_ok=True)
    os.chmod(RO_SCRATCH, 0o500)

    proc_a = subprocess.Popen(
        [
            "node",
            str(MCP_BIN),
            "--transport",
            "http",
            "--host",
            "127.0.0.1",
            "--port",
            str(port_a),
            "--repo",
            str(repo),
            "--allow-repo",
            str(repo),
            "--auth-token",
            TEST_TOKEN,
            "--scratch-dir",
            str(RO_SCRATCH),
            "--max-body-bytes",
            "65536",
            "--instance-id",
            "replica-A",
        ],
        stdout=subprocess.PIPE,
        stderr=subprocess.PIPE,
    )
    proc_b = subprocess.Popen(
        [
            "node",
            str(MCP_BIN),
            "--transport",
            "http",
            "--host",
            "127.0.0.1",
            "--port",
            str(port_b),
            "--repo",
            str(repo),
            "--allow-repo",
            str(repo),
            "--auth-token",
            TEST_TOKEN,
            "--max-body-bytes",
            "65536",
            "--instance-id",
            "replica-B",
        ],
        stdout=subprocess.PIPE,
        stderr=subprocess.PIPE,
    )
    try:
        wait_ready(port_a)
        wait_ready(port_b)

        # 1. Security checks: Origin 403, missing/wrong Bearer 401, Accept 406, missing headers 400/-32020, oversized 413, unauthorized repo 403
        st_org, _, err_org = http_rpc(port_a, "server/discover", origin_hdr="https://evil.example")
        assert st_org == 403 and err_org["error"]["code"] == -32020
        st_org_ok, _, _ = http_rpc(port_a, "server/discover", origin_hdr="http://127.0.0.1:3000")
        assert st_org_ok == 200

        st_unauth, _, _ = http_rpc(port_a, "server/discover", auth_token=None)
        assert st_unauth == 401
        st_badtok, _, _ = http_rpc(port_a, "server/discover", auth_token="wrong-token")
        assert st_badtok == 401

        st_acc, _, _ = http_rpc(port_a, "server/discover", accept_hdr="text/html")
        assert st_acc == 406

        st_nover, _, err_nover = http_rpc(port_a, "server/discover", proto_hdr=None)
        assert st_nover == 400 and err_nover["error"]["code"] == -32020

        st_nometh, _, err_nometh = http_rpc(port_a, "tools/list", mcp_method_hdr=None)
        assert st_nometh == 400 and err_nometh["error"]["code"] == -32020

        st_badmeth, _, err_badmeth = http_rpc(port_a, "tools/list", mcp_method_hdr="tools/call")
        assert st_badmeth == 400 and err_badmeth["error"]["code"] == -32020

        st_noname, _, err_noname = http_rpc(
            port_a, "tools/call", {"name": "agentic_find", "arguments": {"name": "verify"}}, mcp_name_hdr=None
        )
        assert st_noname == 400 and err_noname["error"]["code"] == -32020

        st_badname, _, err_badname = http_rpc(
            port_a, "tools/call", {"name": "agentic_find", "arguments": {"name": "verify"}}, mcp_name_hdr="agentic_commit"
        )
        assert st_badname == 400 and err_badname["error"]["code"] == -32020

        st_big, _, _ = http_rpc(port_a, "server/discover", raw_bytes=b"{" + b" " * 70000 + b"}")
        assert st_big == 413

        st_repo_deny, _, err_repo_deny = http_rpc(
            port_a, "tools/call", {"name": "agentic_lock", "arguments": {"repo": "/etc"}}
        )
        assert st_repo_deny == 403 and err_repo_deny["error"]["code"] == -32020
        print("[PASS] MCP HTTP security boundary enforced (Origin 403, Auth 401, Accept 406, Headers 400/-32020, Body 413, Repo 403)")

        # 2. Zero-handshake discover + cacheable deterministic tools/list across replicas
        st, hdrs, disc = http_rpc(port_b, "server/discover")
        assert st == 200 and disc["result"]["stateless"] is True
        assert hdrs.get("X-Stateless-Instance") == "replica-B"
        assert "Mcp-Session-Id" not in hdrs

        st_a, hdrs_a, list_a = http_rpc(port_a, "tools/list")
        st_b, _, list_b = http_rpc(port_b, "tools/list")
        assert st_a == 200 and st_b == 200
        assert list_a["result"]["tools"] == list_b["result"]["tools"]
        assert [t["name"] for t in list_a["result"]["tools"]] == sorted(t["name"] for t in list_a["result"]["tools"])
        assert "max-age=" in hdrs_a.get("Cache-Control", "")
        print("[PASS] MCP HTTP zero-handshake discover & cacheable deterministic tools/list identical across replicas")

        # 3. Publish on A -> Find on B -> Context Build retried across A & B (Draft 2020-12 validated!)
        st, _, pub = http_rpc(port_a, "tools/call", {"name": "agentic_publish", "arguments": {"repo": str(repo)}})
        assert st == 200 and not pub["result"]["isError"], pub
        manifest = pub["result"]["structuredContent"]
        sc.validate_graph_manifest_schema(manifest)
        base_rev = manifest["revision"]

        st, _, fnd = http_rpc(
            port_b, "tools/call", {"name": "agentic_find", "arguments": {"repo": str(repo), "name": "auth.verify"}}
        )
        assert st == 200 and fnd["result"]["structuredContent"]["count"] >= 1
        assert fnd["result"]["_meta"]["instanceId"] == "replica-B"
        assert "99887766554433221100aabbccddeeff" in (fnd["result"]["_meta"]["traceparent"] or "")

        _, _, pack_a = http_rpc(
            port_a,
            "tools/call",
            {
                "name": "agentic_context_build",
                "arguments": {"repo": str(repo), "task": "Inspect auth.verify", "revision": base_rev, "token_budget": 12000},
            },
        )
        _, _, pack_b = http_rpc(
            port_b,
            "tools/call",
            {
                "name": "agentic_context_build",
                "arguments": {"repo": str(repo), "task": "Inspect auth.verify", "revision": base_rev, "token_budget": 12000},
            },
        )
        pack_obj = pack_a["result"]["structuredContent"]
        assert pack_obj["pack_id"] == pack_b["result"]["structuredContent"]["pack_id"]
        sc.validate_context_pack_schema(pack_obj)
        assert pack_obj["limits"]["estimated_tokens"] <= pack_obj["limits"]["token_budget"]
        print("[PASS] Cross-replica publish/find/context_build idempotent + Draft 2020-12 schema-valid + budget bounded")

        # 4. Inline proposal on replica-A (which has read-only --scratch-dir -> falls back cleanly!) + Validate on A -> Poll tasks/get on B!
        plan = {
            "base": base_rev,
            "operations": [
                {
                    "op": "Rename",
                    "symbol": "def:packages/auth/fn/normalize_subject",
                    "new_name": "canonicalize_subject",
                }
            ],
            "read_set": [],
        }
        st_pa, _, prop_a = http_rpc(
            port_a,
            "tools/call",
            {"name": "agentic_propose", "arguments": {"repo": str(repo), "base": base_rev, "plan": plan}},
        )
        assert st_pa == 200 and not prop_a["result"]["isError"], prop_a
        st_pb, _, prop_b = http_rpc(
            port_b,
            "tools/call",
            {"name": "agentic_propose", "arguments": {"repo": str(repo), "base": base_rev, "plan": plan}},
        )
        assert st_pb == 200 and not prop_b["result"]["isError"], prop_b
        cand_id = prop_a["result"]["structuredContent"]["candidate_id"]
        assert cand_id == prop_b["result"]["structuredContent"]["candidate_id"]

        st_va, _, val_a = http_rpc(
            port_a, "tools/call", {"name": "agentic_validate", "arguments": {"repo": str(repo), "candidate": cand_id}}
        )
        assert st_va == 200 and not val_a["result"]["isError"], val_a
        task_id = val_a["result"]["task"]["taskId"]
        assert task_id.startswith("hnd:val:")

        # Poll `tasks/get` on DIFFERENT replica (replica-B) and validate every returned evidence record!
        st_tg, _, tg_b = http_rpc(port_b, "tasks/get", {"taskId": task_id, "repo": str(repo)})
        assert st_tg == 200
        assert tg_b["result"]["taskId"] == task_id
        assert tg_b["result"]["status"] == "completed"
        assert tg_b["result"]["_meta"]["instanceId"] == "replica-B"
        assert len(tg_b["result"]["evidence"]) >= 3
        for ev in tg_b["result"]["evidence"]:
            sc.validate_evidence_schema(ev)
        print("[PASS] Read-only scratch fallback + cross-replica MCP Tasks (validate on A -> tasks/get on B) + Draft 2020-12 evidence valid")

        # 5. Cancel via `tasks/update` on replica-A -> commit on replica-B MUST be rejected (Invariant 5)!
        st_cu, _, cu = http_rpc(port_a, "tasks/update", {"taskId": task_id, "action": "cancel", "repo": str(repo)})
        assert st_cu == 200 and cu["result"]["status"] == "cancelled"

        _, _, com_b = http_rpc(
            port_b, "tools/call", {"name": "agentic_commit", "arguments": {"repo": str(repo), "candidate": cand_id}}
        )
        assert com_b["result"]["structuredContent"]["status"] == "rejected"
        assert com_b["result"]["structuredContent"]["reason"] == "candidate_cancelled"
        print("[PASS] Cross-replica tasks/update cancel blocks commit on replica-B (Invariant 5)")

        # 6. Read-only llm-wiki MCP tools: fail-open on missing wiki, path-traversal rejected (403/-32020),
        #    and live index/query/lint verified on a confined wiki fixture!
        st_wmiss, _, wmiss = http_rpc(
            port_a, "tools/call", {"name": "agentic_wiki_index", "arguments": {"repo": str(repo)}}
        )
        assert st_wmiss == 200 and not wmiss["result"]["isError"]
        assert wmiss["result"]["structuredContent"]["status"] == "unavailable"
        assert wmiss["result"]["structuredContent"]["commit_path_affected"] is False

        st_wtrav, _, wtrav = http_rpc(
            port_a,
            "tools/call",
            {"name": "agentic_wiki_query", "arguments": {"repo": str(repo), "query": "MARS", "wiki_dir": "../../etc"}},
        )
        assert st_wtrav == 403 and wtrav["error"]["code"] == -32020

        # Populate a minimal confined llm-wiki/ inside scratch repo to test live index + query + read-only lint
        wdir = repo / "llm-wiki"
        (wdir / "wiki" / "entities").mkdir(parents=True, exist_ok=True)
        (wdir / "tools").mkdir(parents=True, exist_ok=True)
        (wdir / "wiki" / "index.md").write_text(
            "# Wiki Index\n\n## Entities (1)\n\n"
            "- [MARS Obligation Compiler](entities/MarsObligationCompiler.md): Deterministic obligation compiler for Lean and Quint.\n",
            encoding="utf-8",
        )
        (wdir / "wiki" / "entities" / "MarsObligationCompiler.md").write_text(
            "---\ntitle: MARS Obligation Compiler\ntype: entity\ntags: [mars, lean]\nsources: [README.md]\nlast_updated: 2026-11-28\n---\n\n"
            "MARS compiles formal obligations and links to [[SelunePlatform]].\n",
            encoding="utf-8",
        )
        (wdir / "SIM.md").write_text(
            "# Self-Improvement Memory\n\n| id | status | summary |\n|---|---|---|\n| stale-metric-drift | open | Verify counts across docs |\n",
            encoding="utf-8",
        )
        (wdir / "tools" / "lint.py").write_text(
            "import json, sys\nprint(json.dumps({'broken_links': [], 'orphans': []}))\n",
            encoding="utf-8",
        )

        st_wi, _, wi = http_rpc(
            port_a, "tools/call", {"name": "agentic_wiki_index", "arguments": {"repo": str(repo)}}
        )
        assert st_wi == 200 and wi["result"]["structuredContent"]["status"] == "ok"
        assert wi["result"]["structuredContent"]["page_count"] == 1
        assert wi["result"]["structuredContent"]["sim"]["present"] is True

        st_wq, _, wq = http_rpc(
            port_b,
            "tools/call",
            {"name": "agentic_wiki_query", "arguments": {"repo": str(repo), "query": "MARS obligation", "max_tokens": 1000}},
        )
        assert st_wq == 200
        wqd = wq["result"]["structuredContent"]
        assert wqd["status"] == "ok" and wqd["returned_hits"] == 1
        assert wqd["hits"][0]["wikilinks"] == ["SelunePlatform"]
        assert wqd["estimated_tokens"] <= wqd["token_budget"]
        assert wqd["commit_path_affected"] is False

        st_wl, _, wl = http_rpc(
            port_a, "tools/call", {"name": "agentic_wiki_lint", "arguments": {"repo": str(repo)}}
        )
        assert st_wl == 200
        wld = wl["result"]["structuredContent"]
        assert wld["ok"] is True and wld["read_only"] is True and wld["failure_count"] == 0
        print("[PASS] Stateless MCP agentic_wiki_{index,lint,query} (fail-open, path-traversal 403/-32020, bounded query, read-only lint)")
    finally:
        proc_a.terminate()
        proc_b.terminate()
        proc_a.wait(timeout=5)
        proc_b.wait(timeout=5)
        if RO_SCRATCH.exists():
            os.chmod(RO_SCRATCH, 0o700)
            shutil.rmtree(RO_SCRATCH)


def main() -> int:
    repo = setup_repo()
    test_stdio(repo)
    test_non_loopback_requires_auth(repo)
    test_http_multi_replica(repo)
    test_rbac_and_schema_validation(repo)
    print("\nALL HARDENED STATELESS MCP 2026-07-28 INTEGRATION TESTS PASSED!")
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
