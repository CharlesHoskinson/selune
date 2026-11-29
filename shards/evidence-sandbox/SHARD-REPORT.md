# Shard Report: `evidence-sandbox` (M3 Acceptance Gate PASS)

Date: 2026-11-28
Host: `muninn` (Linux aarch64, bubblewrap `0.13.1`, MoonBit `1.0.0-rc1+3c0520448`, `moon 0.1.20261126`, `moonbitlang/x@0.5.9`)
Toolchain Digest: `tc:sha256:4c7b95c28c3b9dfe5e652470d93a2200485d2b70b56f278c61e6af34ea66fdeb`

## 1. Deliverables & Artifact Paths

### `libs/evidence` (`hoskinson/agentic_evidence`)
- `/home/hoskinson/moonbit-agentic-platform/libs/evidence/moon.mod`, `moon.pkg`, `pkg.generated.mbti`
- `crypto_util.mbt`: UTF-8 SHA-256 (`@utf8.encode` + `@crypto.sha256`), RFC 2104 HMAC-SHA256 (verified against RFC 4231 cases 1, 2, 6, 7 including 131-byte keys), constant-time MAC compare, RFC 4648 Base64, deterministic local key derivation, canonical JSON serializer.
- `status.mbt`: Exact 10-variant `EvidenceStatus` (`proved`, `passed`, `failed`, `disproved`, `counterexample`, `timeout`, `unknown`, `unsupported`, `cancelled`, `tool-error`), strict no-upgrade verifier (`verify_no_upgrade`), policy evaluation (`ObligationRequirement::RequireProved | RequirePassedOrProved | RequirePassed`).
- `record.mbt`: Immutable `moonbit-evidence/1` `EvidenceRecord` (`priv` fields, content-addressed `ev:sha256:...`), candidate/closure binding checks (`verify_subject_binding`, `evaluate_policy`), API-level no-upgrade derivation (`derive_with_status`), cache-reuse candidate scoping (`scope_for_cache_reuse`), and append-only `EvidenceLedger` with rollback `supersede(evidence_id)` (never deletes or mutates original records).
- `attestation.mbt`: DSSE (`application/vnd.in-toto+json`) in-toto Statement v1 + SLSA Provenance v1.0 signer and PAE HMAC-SHA256 verifier.
- `sarif.mbt`: OASIS SARIF v2.1.0 diagnostic exporter.
- `evidence_test.mbt`: 10 unit & parity tests.

### `libs/cache` (`hoskinson/agentic_cache`)
- `/home/hoskinson/moonbit-agentic-platform/libs/cache/moon.mod`, `moon.work`, `moon.pkg`, `pkg.generated.mbti`
- `cache.mbt`: Content-addressed `CacheKey` (`sha256:<hex>` over canonical `{schema, obligation, closure_digest, toolchain_digest, flags}`), trusted-writer HMAC authentication (`TrustedWriterRegistry`, `sign_cache_write`), audit-only exclusions (`timeout`, `tool-error`, `cancelled`, `unknown`, `unsupported` never served as verdicts), flaky obligation quarantine list (excludes from caching & evicts prior entries), mandatory `>= 1%` (`sample_rate_bps` in `[100, 10000]`) deterministic seeded sampled rerun verifier failing closed with `CacheDriftError` on any verdict mismatch, and Sec 22 cache-unavailable fallback to fresh execution.
- `cache_test.mbt`: 17 unit & parity tests (including 1,000-hit 1% seeded run, 100% test mode, drift fail-closed, cross-candidate scoping, and Python byte-parity).

### `libs/validate` (`hoskinson/agentic_validate` + Hermetic Host Runner)
- `/home/hoskinson/moonbit-agentic-platform/libs/validate/moon.mod`, `moon.work`, `moon.pkg`, `pkg.generated.mbti`
- `sandbox.mbt`: Hardened `bwrap --unshare-all --unshare-net --die-with-parent --new-session --hostname moonbit-sandbox --remount-ro / --clearenv` argv builder (`StrictReadOnly` and `EphemeralOverlay` modes, `LC_ALL=C`, `TZ=UTC`, RO `~/.moon`, RO candidate worktree, `--perms 0555 --tmpfs` over `/home`, `/var`, `/run`) + `verify_bwrap_argv_hermetic` security auditor.
- `parser.mbt`: Raw execution receipt digest (`sha256:<hex>`), strict status classifier (`moon check`, `moon test`, `moon prove` missing SMT solver -> `unsupported`, timeout -> `timeout`, cancelled -> `cancelled`), and MoonBit 1.0 RC1 NDJSON diagnostic parser (`--output-json` & `--test-failure-json`).
- `validator.mbt`: `ValidationWorker` integrating sandbox audit, cache lookup/rerun verification, append-only ledger, DSSE in-toto/SLSA signing, and SARIF 2.1.0 export.
- `validate_test.mbt`: 21 unit tests.
- `runner/sandbox_runner.py`: Zero-dependency Python 3 executable host runner (`validate` CLI + `PersistentEvidenceCache` SQLite backend) executing real `bwrap --unshare-net` validation with strict RO candidate bind + `.mooncakes` ephemeral tmpfs overlay + `--target-dir /work/build` + `--frozen`.
- `runner/test_sandbox_escape.py`: 10-test M3 acceptance gate suite (sandbox escape suite, live `beta-app/ledgerflow` validation, broken/infinite-loop fixtures, schema compliance against `schemas/moonbit-evidence.v1.schema.json`, and persistent cache drift/quarantine tests).

### Shard Docs
- `/home/hoskinson/moonbit-agentic-platform/shards/evidence-sandbox/DESIGN.md`
- `/home/hoskinson/moonbit-agentic-platform/shards/evidence-sandbox/SHARD-REPORT.md`
- `/home/hoskinson/moonbit-agentic-platform/shards/evidence-sandbox/DONE`

## 2. Commands Run & Pass/Fail Counts

All builds and test runs executed inside `systemd-run --user --scope -p MemoryMax=12G -p MemorySwapMax=2G` with `LC_ALL=C TZ=UTC`:

| Target / Suite | Command | Result |
|---|---|---|
| `libs/evidence` check + info | `moon check --frozen --deny-warn && moon info --frozen` | PASS (0 errors, 0 warnings) |
| `libs/evidence` tests (`wasm`, `native`, `js`) | `moon test --frozen --target {wasm,native,js}` | PASS (10/10 x 3 targets = 30/30) |
| `libs/cache` check + info | `moon check --frozen --deny-warn && moon info --frozen` | PASS (0 errors, 0 warnings) |
| `libs/cache` tests (`wasm`, `native`, `js`) | `moon test --frozen --target {wasm,native,js}` | PASS (17/17 x 3 targets = 51/51) |
| `libs/validate` check + info | `moon check --frozen --deny-warn && moon info --frozen` | PASS (0 errors, 0 warnings) |
| `libs/validate` tests (`wasm`, `native`, `js`) | `moon test --frozen --target {wasm,native,js}` | PASS (21/21 x 3 targets = 63/63) |
| M3 Sandbox Escape + Live Ledgerflow + Cache Drift Suite | `python3 -m unittest discover -s libs/validate/runner -p "test_*.py" -v` | PASS (10/10 tests in 3.91s) |
| M3 CLI E2E Smoke (`beta-app/ledgerflow`, 100% sampled rerun) | `sandbox_runner.py validate --method moon-test --cache-db ... --sample-rate-bps 10000` (2 runs: `cand:cli-smoke-01`, `cand:cli-smoke-02`) | PASS (`passed`, cache hit verified & scoped, DSSE + SARIF emitted, `ledgerflow` git status clean) |

### M3 Acceptance Gate Verification Details
- **Sandbox Escape Suite (ALL blocked)**:
  - External TCP (`1.1.1.1:80`, `8.8.8.8:53`, `93.184.216.34:443`) -> `ENETUNREACH`
  - External UDP (`8.8.8.8:53`) -> `ENETUNREACH`
  - Host loopback TCPv4 (`127.0.0.1:<port>`) & IPv6 (`::1:<port>`) -> `ECONNREFUSED`, 0 host listener hits
  - Host Unix domain socket -> `ENOENT`
  - Credential & host reads (`~/.ssh`, `~/.ssh/id_ed25519`, `~/.aws`, `~/.config`, `~/.claude.json`, `~/.codex`, `/run/user/1000`, `/etc/shadow`, host secret canary) -> `ENOENT`
  - Writes outside scratch (`/work/src`, `/work`, `/`, `/etc`, `/usr`, `/opt`, `/opt/moon` -> `EROFS`; `/home`, `/var`, `/run` -> `EACCES`)
  - Env var stripping (`CANARY_API_KEY`, `AWS_SECRET_ACCESS_KEY`, `ANTHROPIC_API_KEY`, `GH_TOKEN`) -> 0 leaks; only `PATH`, `MOON_HOME`, `HOME`, `TMPDIR`, `LC_ALL=C`, `TZ=UTC`, `PWD`
  - PID & UTS namespace isolation (`proc_pid_count <= 5`, `hostname = moonbit-sandbox`)
  - Strict wall-clock timeout reaping (`sleep 30` and infinite MoonBit loop killed cleanly on timeout -> `timeout`, never `passed`)
- **Live `beta-app/ledgerflow` Sandboxed Validation**:
  - `moon check --frozen --output-json --target-dir /work/build` -> `passed`, conforms to `schemas/moonbit-evidence.v1.schema.json`
  - `moon test --frozen --test-failure-json --target-dir /work/build` -> `passed` (14/14 tests), conforms to schema, verified DSSE in-toto/SLSA envelope & SARIF 2.1.0
  - `moon prove --frozen --output-json --target-dir /work/build` -> `unsupported` (`prover_or_why3_unavailable`), never `passed` or `proved`
  - Host `beta-app/ledgerflow` untouched (`git status --short` empty)
- **Cache Verification & Byte-for-Byte Cross-Language Parity**:
  - MoonBit (`wasm`/`native`/`js`) and Python (`sandbox_runner.py`) verified byte-for-byte identical on `EvidenceId` (`ev:sha256:2b7e4b60...`), `CacheKey` (`sha256:41e8a7e0...`), local keyid (`hmac-sha256:local:b1ad7a64e79c26f4`), DSSE PAE HMAC-SHA256 sig (`ZNT3Ku7tnDBPRyZdH2idBYxY36efA6wETKGClx+cqbY=`), and 1% seeded sample indices (`[7, 265, 286, 363, 403, 417]`).
  - 1% deterministic seeded sampling across 1,000 hits + 100% live `bwrap` sampled reruns confirmed 0 verdict drift; injected drift raises `CacheDriftError`, evicts entry, and fails closed.
  - `timeout`, `tool-error`, `cancelled`, `unknown`, `unsupported`, and flaky-quarantined entries recorded in audit log only and never served.

## 3. Disk Hygiene
- Deliverable sizes: `libs/evidence` 14 MiB, `libs/cache` 20 MiB, `libs/validate` 27 MiB, `shards/evidence-sandbox` 8 KiB.
- Temporary scratch removed: `/mnt/ai-scratch/mbt-work/evidence-sandbox` (68 KiB freed).
- Post-clean root btrfs `Free (estimated)`: `3,591,620,857,856` bytes (~3,345 GiB), `Device unallocated`: ~3,336 GiB, `Global reserve used`: `0`.

## 4. Open Risks & Integration Notes
1. **SMT Solvers for `moon prove`**: `muninn` has bundled Why3 `1.7.2` but no external SMT solver (`alt-ergo`, `cvc5`, `z3`); `libs/validate` honestly emits `unsupported` until a solver is pinned in `toolchain.lock`.
2. **Production Attestation Keys**: Local testing uses deterministic HMAC-SHA256 DSSE signing keys (`hmac-sha256:local:...`); production deployments must route signing through an audited C-ABI FFI (`libs/crypto_ffi`) or HSM Ed25519 key per Architecture Sec 16.
3. **`.mooncakes/.moon-lock` under strict RO candidate**: MoonBit 1.0 RC1 opens `.mooncakes/.moon-lock` for write locking even with `--frozen`. `sandbox_runner.py` mounts `/work/src` strictly read-only (`--ro-bind`) and layers an ephemeral `--tmp-overlay` ONLY over `/work/src/.mooncakes` (when present) while passing `--target-dir /work/build`, keeping all source files strictly `EROFS` and leaving host worktrees completely untouched. For fresh worktree cells without `.mooncakes`, pass `--overlay-candidate` (or pre-seed `.mooncakes` via `@worktree-cells` CoW seeding).

---

## 5. Iteration 2 (Astra Round 1 Audit Wave A — `P0-03`, `P0-04`, `P0-08`, `P1-08`)

All four audit findings in `libs/evidence/`, `libs/cache/`, and `libs/validate/` have been remediated and verified:

1. **`P0-08` / C02 (Supervisor-provisioned trusted issuers)**:
   - Removed public default signing key seeds and caller-derived `trusted_writers` from `libs/validate/runner/sandbox_runner.py`.
   - Added `TrustConfig` + `load_supervisor_trust_config(...)` (`--trust-config` / `SELUNE_TRUST_CONFIG` or supervisor keyfiles/env), requiring >=32-byte raw keys and explicit `builder_id` + `trusted_writers: dict[str, bytes]`; CLI and `PersistentEvidenceCache` fail closed (exit 2 / `TrustConfigurationError` / `UntrustedWriterError`) when missing or unprovisioned.
   - `libs/cache/cache.mbt` enforces non-empty `TrustedWriterRegistry` (`EmptyTrustedWriters`) and >=32-byte writer secrets (`WeakWriterKey`), and re-verifies writer HMAC MACs on both write and read (matching Python `sign_cache_write` byte-for-byte).
2. **`P0-04` / C03 (Scope of accepted evidence, cache keys, provenance & Draft 2020-12 schema)**:
   - Upgraded cache keys to `moonbit-cache-key/2` (`sha256:<hex>`) binding `obligation`, `method`, `specification_digest`, `closure_digest`, `toolchain_digest`, `flags`, and `execution_policy` across both `libs/cache/cache.mbt` and `libs/validate/runner/sandbox_runner.py` (byte-for-byte parity verified: `sha256:0799cdc0...`).
   - Cache hits verify stored writer MAC, DSSE attestation signature, record integrity, and exact `(method, specification_digest, obligation, closure_digest, toolchain_digest)` agreement, emitting exact cache-provenance records (`cache_hit:true`, `cache_origin_evidence`, `cache_origin_receipt`, `cache_origin_candidate`, `cache_origin_method`, `cache_key`, `cache_sampled_verified`, `cache_derivation` receipt digest) — never minting fresh whole-program PASS receipts for skipped commands (`verify_whole_program_fresh_execution` rejects cache-derived records).
   - Added `validate_schema_v1()` in MoonBit and `validate_evidence_schema_v1()` in Python; verified ALL emitted records live against `schemas/moonbit-evidence.v1.schema.json` using `jsonschema.Draft202012Validator` (`jsonschema 4.26.0`, 0 errors).
3. **`P1-08` / C15 (Prover goal verification)**:
   - Stopped equating `moon prove` exit code 0 alone with `proved` in both `libs/validate/parser.mbt` and `sandbox_runner.py`.
   - `moon-prove` executes `moon prove --frozen` (omitting `--output-json`, which silences goal counts), parses `<pkg>\n  Succeeded: <N> goals proved` + `Summary:` via `parse_moon_prove_summary`, and requires `total_goals_proved > 0`, nonempty named proved obligations, `packages_proved == packages_total > 0`, and all `required_proved_packages` present.
   - Live verified inside `bwrap --unshare-net` with RO single-file mounted `z3`/`cvc5`: `beta-app/ledgerflow/packages/ledger/kernel` -> `proved` (`proved_goals_total:3`, `proved_obligation:hoskinson/ledgerflow/packages/ledger/kernel:3`), zero-goal exit-0 package -> `unsupported` (`prover_zero_goals_proved`), unprovable proof -> `timeout`, solverless run -> `unsupported`.
4. **`P0-03` / C01 (Reusable `run_sandboxed_job(...)`)**:
   - Exposed `run_sandboxed_job(...)` and CLI `sandbox_runner.py job ...` enforcing `bwrap --unshare-all --unshare-net --remount-ro / --clearenv` (`LC_ALL=C TZ=UTC`), mount/env credential validation (`validate_sandbox_config` + `verify_bwrap_argv_hermetic`), cgroup v2 `systemd-run --user --scope` memory cap (`MemoryMax`/`MemorySwapMax`/`TasksMax`, OOM exit detection for `137`/`143`/`-9`/`-15`), bounded output capture (`max_output_bytes`), and hard process-group timeout.

### Iteration 2 Verification Counts
- `libs/evidence`: `moon check --frozen --deny-warn` (0 err/warn), `moon test --frozen --target {wasm,native,js}` **10/10 x 3 = 30/30 PASS**.
- `libs/cache`: `moon check --frozen --deny-warn` (0 err/warn), `moon test --frozen --target {wasm,native,js}` **17/17 x 3 = 51/51 PASS** (incl. v2 cache key & provenance byte-parity).
- `libs/validate`: `moon check --frozen --deny-warn` (0 err/warn), `moon test --frozen --target {wasm,native,js}` **21/21 x 3 = 63/63 PASS**.
- `libs/validate/runner/test_sandbox_escape.py`: **14/14 PASS** under `uv run --offline --with jsonschema` (`Draft202012Validator` active) AND **14/14 PASS** under plain stdlib Python 3.
- Disk hygiene: `/mnt/ai-scratch/mbt-work/evidence-sandbox-iter2` removed; btrfs Free (estimated) ~3,344 GiB, Global reserve used `0`.
