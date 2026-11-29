# Shard Report: `cli-mcp-plugins`

Completed: 2026-11-28 (UTC)
Owner: `cli-mcp-plugins`
Target Platform: MoonBit Agentic Programming Platform (`~/moonbit-agentic-platform`)
Pinned Toolchain Digest: `tc:sha256:4c7b95c28c3b9dfe5e652470d93a2200485d2b70b56f278c61e6af34ea66fdeb`

## 1. Deliverables & Artifact Paths

| Component | Module / Deliverable Paths | Size | Status |
|---|---|---|---|
| Optional Keyed Crypto C-ABI v1 + MoonBit Native FFI (Sec 16, M9) | `libs/crypto_ffi/{moon.mod,moon.pkg,crypto_ffi.mbt,crypto_ffi_test.mbt,mbcrypto_stub.c,pkg.generated.mbti,evidence-binding.json}`, `libs/crypto_ffi/csrc/{mbcrypto.h,mbcrypto.c,libmbcrypto.a,libmbcrypto.so,Makefile,test_mbcrypto.c,test_differential.py}` | 4.7M | PASS |
| OpenTelemetry & Fleet Economics Metrics (Sec 18) | `libs/telemetry/{moon.mod,moon.pkg,telemetry.mbt,telemetry_test.mbt,pkg.generated.mbti}` | 12M | PASS |
| `agentic` CLI Library & Executable (Sec 17) | `libs/cli/{moon.mod,moon.work,moon.pkg,cli.mbt,cli_test.mbt,pkg.generated.mbti,test_cli_e2e.py}`, `libs/cli/bin/agentic` | 17M | PASS |
| Thin Stateless MCP `2026-07-28` Library & Server (Sec 17) | `libs/mcp/{moon.mod,moon.work,moon.pkg,mcp.mbt,mcp_test.mbt,pkg.generated.mbti,test_mcp_stateless.py}`, `libs/mcp/bin/agentic-mcp.mjs` | 22M | PASS |
| Language Plugins, Wasm Guest & Agent Skills | `plugins/moonbit-agentic-skill/SKILL.md`, `plugins/mcp-plugin/{mcp-manifest.json,antigravity.mcp.json,claude-code.mcp.json,codex.config.toml,vscode.mcp.json,README.md}`, `plugins/wasm-component-guest/{wit/world.wit,gen/interface/moonbit/agentic/analyzer/stub.mbt,README.md}`, `plugins/editor-ide-plugin/{package.json,lsp-bridge.json,sarif-bridge.py,README.md}` | 64K | PASS |

## 2. Upstream Specifications Verified (`scrapling` + `gh`)

- **MCP `2026-07-28` Stateless Specification** (`https://blog.modelcontextprotocol.io/posts/2026-07-28/`, fetched via `scrapling extract get --ai-targeted`, 19,262 bytes): verified retired `initialize`/`initialized` mandatory handshake and `Mcp-Session-Id`, `server/discover` RPC, SEP-2243 `Mcp-Method`/`Mcp-Name` HTTP routing headers, SEP-2549 cacheable deterministic list results (`ttlMs`, `cacheScope`), and SEP-2663 `io.modelcontextprotocol/tasks` (`tasks/get`, `tasks/update`).
- **`wit-bindgen` MoonBit Guest** (`https://github.com/bytecodealliance/wit-bindgen`, fetched via `scrapling extract get --ai-targeted`, 33,191 bytes + `crates/moonbit/CONTEXT.md`): verified `wit-bindgen moonbit`, `--derive-debug`/`--derive-eq`/`--derive-error`/`--ignore-stub`, `moon build --target wasm`, `wasm-tools component embed/new`, and MoonBit string/bytes ABI compatibility note.
- **`moonbitlang/moonbit-agent-guide`** (`ide.md`, `moonbit-c-binding/SKILL.md`, `references/including-c-sources.md`): verified `moon ide` commands and MoonBit 1.0 RC1 native C-FFI (`#borrow`, `MOONBIT_FFI_EXPORT`, `"native-stub"`).

## 3. Commands Run & Verification Results

| Suite | Command | Result |
|---|---|---|
| C Crypto ABI v1 (`clang`, `-Wall -Wextra -Werror -Wpedantic -fno-exceptions`) | `make -C libs/crypto_ffi/csrc CC=clang test` | **2,145 passed, 0 failed** (RFC 4231 cases 1-7 incl. 131-byte keys, Wycheproof edges, NULL/malformed/oversized, UAF/double-free/slot-reuse generation rejection, panic containment, 8x2000 concurrent stress, deterministic in-flight cancellation drain) |
| C Crypto ASan + UBSan | `clang -fsanitize=address,undefined ... test_mbcrypto.c && ./test_mbcrypto_asan` | **2,145 passed, 0 failed** (0 memory/UB errors) |
| C Crypto (`gcc`) | `gcc -O2 -Wall -Wextra -Werror ... test_mbcrypto.c && ./test_mbcrypto_gcc` | **2,145 passed, 0 failed** |
| Differential Crypto vs Python/OpenSSL + OpenSSL CLI + Evidence Binding | `CC=clang python3 libs/crypto_ffi/csrc/test_differential.py` | **368 passed, 0 failed** + OpenSSL CLI 131B key match; emitted `libs/crypto_ffi/evidence-binding.json` |
| MoonBit Native C-FFI (`hoskinson/agentic_crypto_ffi`) | `cd libs/crypto_ffi && moon check --target native --deny-warn && moon test --target native && moon info` | **0 errors, 0 warnings; 4/4 passed** |
| Telemetry (`hoskinson/agentic_telemetry`) | `cd libs/telemetry && moon check --deny-warn && moon test --target {native,wasm,js} && moon info` | **0 errors, 0 warnings; 4/4 passed on native, wasm, and js** (12/12 runs) |
| CLI Core (`hoskinson/agentic_cli`) | `cd libs/cli && moon check --deny-warn && moon test --target {native,wasm,js} && moon info` | **0 errors, 0 warnings; 6/6 passed on native, wasm, and js** (18/18 runs) |
| MCP Core (`hoskinson/agentic_mcp`) | `cd libs/mcp && moon check --deny-warn && moon test --target {native,wasm,js} && moon info` | **0 errors, 0 warnings; 9/9 passed on native, wasm, and js** (27/27 runs) |
| CLI E2E Integration (isolated copy of `beta-app/ledgerflow`) | `python3 libs/cli/test_cli_e2e.py` | **13/13 passed**: `lock`, `publish` (6 shards, 143 entities, 127 edges), `find` (`--name`/`--type`), `deps`/`dependents`/`impact`, `context build`/`expand`, prompt-injection flagging (`permissions_changed=false`), wrong-candidate evidence rejection, Worked Example B concurrent Rename+ReplaceBody semantic replay (`replay_cache_hits=5`), `timeout` exact recording, deleted-test integrity-gate rejection, `revert` with evidence superseding, `export-ogs` (143 nodes), `export-scip` (7 docs, 16,346 pb bytes), `metrics` (33 OTel spans) |
| Stateless MCP `2026-07-28` Multi-Replica Integration | `python3 libs/mcp/test_mcp_stateless.py` | **7/7 passed**: stdio round-trip; 2 independent HTTP replicas (`replica-A`, `replica-B`), zero sessions (`Mcp-Session-Id` absent), cacheable deterministic `tools/list`, SEP-2243 `Mcp-Method`/`Mcp-Name` mismatch HTTP 400 guard, cross-replica idempotent `publish`/`find`/`context_build`, cross-replica MCP Tasks (`validate` on A -> `tasks/get` on B), cross-replica `tasks/update` cancel blocking commit (Invariant 5) |
| Plugin JSON Manifests & SARIF 2.1.0 Bridge | `python3 plugins/editor-ide-plugin/sarif-bridge.py` + JSON validation | **6/6 JSON manifests valid; SARIF 2.1.0 status mapping verified** (`proved->note`, `timeout->warning`, `failed->error`) |
| Schema Compliance Check | Validated emitted manifests, 21 evidence records, 3 context packs against `schemas/moonbit-*.v1.schema.json` | **100% required fields satisfied** |

## 4. Cleanup & Disk Hygiene

- Cleaned temporary scratch workspace `/mnt/ai-scratch/mbt-work/cli-mcp-plugins` (**34 MiB freed**).
- Verified `beta-app/ledgerflow` untouched (`git status --porcelain` empty).
- Disk governor status: `level=ok free_gib=3344 unalloc_gib=3335 reserve_used=0`.

## 5. Open Risks & Notes

- **Keyed crypto timing side channels (Sec 16)**: `libs/crypto_ffi/csrc/mbcrypto.c` implements constant-time 32-byte tag comparison (`mbcrypto_ct_equal32`), opaque generation-counted handles, explicit volatile zeroization, and in-flight cancellation drain; per Architecture Sec 16, functional tests do not establish timing side-channel resistance, and production secret deployments should bind an independently audited library (e.g., `aws-lc` / `libcrux`) behind the exact `mbcrypto.h` ABI v1 boundary.
- **Worktree cell backend integration**: `libs/cli/bin/agentic` currently isolates candidates in `<repo>/.agentic/worktrees/`; once `@worktree-cells` lands `libs/cells/` (bwrap RO-refs + btrfs reflink + CAS lease registry), `agentic propose`/`validate`/`commit` can swap its worktree allocator cleanly to `libs/cells/`.
- **`moon prove` SMT solver**: As recorded in `docs/TOOLCHAIN-FACTS.md`, no SMT solver is installed on `muninn`, so formal obligations honestly emit `unsupported`/`tool-error` and are never upgraded to `passed`/`proved`.

---

## 6. Iteration 2 Hardening (Astra Round 1 Wave B — CLI, MCP & Plugins)

Completed: 2026-11-28 (UTC)
Live Toolchain Lock Digest: `tc:sha256:87efd65580f2458f820b11e4438c47e16b0360236e11422cca2c0b9b32313a41` (loaded dynamically from `toolchain.lock`)

### 6.1 Astra Round 1 Findings Closed (`15/15`)

| Astra ID | Fix Landed | Verification |
|---|---|---|
| `P0-01` | Atomic object-store Git publication (`materialize_git_tree` via private `GIT_INDEX_FILE` + `git write-tree`, `publish_git_tree_cas` via `git commit-tree` + `git update-ref` CAS); syncs shared checkout only when clean (ignoring internal untracked `.agentic`/`.mooncakes`/`_build`); never copies into or stages shared checkout | Astra Repro 2 PASS (pre-staged `staged_noise.txt` completely excluded from landed commit tree; dirty checkout preserved) |
| `P0-02` | `revert --revision <rev>` computes real inverse tree via `git merge-tree --write-tree --merge-base=<rev> <HEAD> <rev>^` BEFORE validation; supersession recorded in `.agentic/evidence_events.jsonl` ONLY AFTER revert commit lands | Astra Repro 4 PASS (`cmp` validated worktree == landed `auth.mbt` == baseline; evidence un-superseded before landing, superseded only after) |
| `P0-03` | All candidate `moon check`, `moon test`, `moon test --outline`, and `moon info` run inside hermetic `bwrap --unshare-all --unshare-net --clearenv` with timeout + `systemd-run` memory cap and ephemeral `.mooncakes` `--tmp-overlay` | Astra Repro 1 & Worked Example B PASS (`bwrap` isolation enforced across all candidate and replay runs) |
| `P0-04` | Commit gate enforces all 3 mandatory obligations (`integrity_gate`, `whole_program_check`, `unit_tests`), live `toolchain.lock` digest match, un-superseded evidence, and exact `validated_tree` match; full cache key (`pkg`, `pkg_closure`, `obligation`, `method`, `spec_digest`, `toolchain_digest`, `sandbox_policy`); never mints PASS from skipped runs; replayed trees re-validated in `bwrap` | Worked Example B + Fault Injection PASS (partial obligations rejected with `missing_mandatory_obligations`; wrong candidate rejected with `evidence_subject_mismatch`) |
| `P0-05` | `.agentic/evidence/*.json` written atomically and strictly immutable (`evidence_id == "ev:sha256:" + sha256(canonical_json(body_without_id))`); landing/supersession lineage stored in append-only `.agentic/evidence_events.jsonl` | Astra Repro 2 & 4 PASS (all evidence files maintain exact original SHA-256 `evidence_id` before & after commit/revert) |
| `P0-06` | `publish --revision <rev>` materializes exact immutable Git commit tree via `git archive`, fails closed if `moon info` fails, and tags provenance honestly (`moon_info_mbti` -> `compiler_resolved`; `regex_source_scanner` -> `parser_extracted`) | Astra Repro 3 PASS (cold parent `publish` + `find` leaks 0 child symbols; 14 shards + 2 manifests verified) |
| `P0-07` | Integrated `libs/facts/tools/schema_codecs.py` across CLI & MCP; pure schema stdout on `publish`, `context build`, and `context expand`; hyphenated `method` (`moon-check`, `moon-test`, `policy-gate`, `replay-check`), strict `subject.definitions` (`def:...`), `exp:` handles | Real `jsonschema.Draft202012Validator` (v4.26.0) PASS with 0 errors across all emitted evidence records, source fact shards, graph manifests, and context packs |
| `P0-13` & `P1-09` | Hardened `libs/mcp/bin/agentic-mcp.mjs` & `libs/mcp/mcp.mbt`: strict `Origin` check (HTTP 403), Bearer auth (`--auth-token`/`MCP_AUTH_TOKEN`, HTTP 401; non-loopback without auth exits 2), canonicalized `--allow-repo` allowlist (HTTP 403 / `-32020`), required `MCP-Protocol-Version`/`Mcp-Method`/`Mcp-Name` headers (HTTP 400 + exact `-32020`), `Accept` check (HTTP 406), bounded body size (`--max-body-bytes` -> HTTP 413), writable private scratch dir fallback (`allocateWritableTempFile`), top-level async error boundary | Hardened Stateless MCP 2026-07-28 E2E **7/7 PASS** + MoonBit `libs/mcp` **27/27 PASS** (`9x3` on `native`/`wasm`/`js`) |
| `P0-14` & `P1-10` | Unified `sanitize_untrusted_text` secret redaction & prompt-injection quarantine across target, dependencies, dependents, expansions, and Markdown (`held_out_tests/` Markdown excluded); pack-bound `exp:` handles; single deterministic `token_budget` enforced over full serialized pack JSON & expansions | CLI E2E Part 3 PASS (injected `ghp_` canary inside `normalize_subject` redacted + flagged on initial & expanded packs; held-out Markdown excluded; strict `<=2600` token cap verified) |
| `P0-15` | Integrity gate compares compiler-resolved `moon test --outline` inventories inside `bwrap` (in addition to assertion/spec/held-out tamper checks) | CLI E2E Part 4 PASS (dummy same-count replacement of `auth_test.mbt` blocked with `protected_test_removed_from_inventory`) |
| `P1-01` | `Rename` preserves full package qualifiers and delegates directly to `libs/edit/tools/edit_engine.py rename --repo <wt> --symbol <canon> --new-name <new>` | CLI E2E Part 2 PASS (Astra two-package repro: `left.measure -> gauge`; `right.measure` & `"measure"` byte-identical) |
| `P1-20` & `P2-01` | Removed all hardcoded `/home/hoskinson/...` paths from `plugins/` (portable `${SELUNE_ROOT}`); added `"main": "./extension.js"` + `plugins/editor-ide-plugin/{extension.js,test_extension.mjs}`; fixed RFC 8259 JSON escaping in `plugins/wasm-component-guest/gen/interface/moonbit/agentic/analyzer/stub.mbt` + `@json.parse` round-trip test | `rg '/home/hoskinson' plugins/ libs/cli/ libs/mcp/` -> 0 matches; `node plugins/editor-ide-plugin/test_extension.mjs` PASS (6 commands + SARIF 2.1.0); `wasm-component-guest` **6/6 PASS** (`wasm`/`native`/`js`) |

### 6.2 Iteration 2 Verification Scoreboard

| Suite | Command | Result |
|---|---|---|
| CLI E2E + ALL Astra Repros (real `jsonschema.Draft202012Validator` v4.26.0) | `uv run --offline --with jsonschema python3 libs/cli/test_cli_e2e.py` | **10/10 PASS** (0 schema errors) |
| Hardened Stateless MCP 2026-07-28 + Multi-Replica Security (real `jsonschema`) | `uv run --offline --with jsonschema python3 libs/mcp/test_mcp_stateless.py` | **7/7 PASS** (0 schema errors) |
| MoonBit Modules (`--frozen --deny-warn`, 0 errors/warnings) | `libs/cli` (6x3), `libs/mcp` (9x3), `libs/telemetry` (4x3), `libs/crypto_ffi` (4x1 native), `plugins/wasm-component-guest` (2x3) | **67/67 PASS** across `native`/`wasm`/`js` |
| Editor Extension Activation + Live SARIF 2.1.0 | `node plugins/editor-ide-plugin/test_extension.mjs` | **PASS** (6 commands + SARIF 2.1.0) |
| Scratch & Hygiene | `rm -rf /mnt/ai-scratch/mbt-work/cli-mcp-plugins` | **28 MiB freed**; 0 hardcoded `/home/hoskinson` paths |
