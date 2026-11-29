# M3 Design: Evidence, Content-Addressed Cache, and Hermetic Sandboxed Validation

Owner: `evidence-sandbox` (`libs/evidence`, `libs/cache`, `libs/validate`)
Architecture Reference: `MoonBit_Agentic_Platform_Architecture.pdf` Secs 8, 16, 18, 21 (M3), 22; `CONTRACTS.md` Sec 3.

## 1. Host Bubblewrap (`bwrap 0.13.1`) Verification (Phase 1)

Verified unprivileged execution on `muninn` (Arch Linux aarch64, bubblewrap 0.13.1):
- `--unshare-all --unshare-net --die-with-parent --new-session --hostname moonbit-sandbox`
- Network isolation: external TCP (`1.1.1.1:80`, `8.8.8.8:53` -> `ENETUNREACH`), host loopback TCPv4 (`127.0.0.1:<host-port>` -> `ECONNREFUSED`, 0 host listener hits), IPv6 loopback (`::1` -> `ECONNREFUSED`).
- Filesystem isolation: `--ro-bind /usr /usr`, symlinks `/bin`, `/sbin`, `/lib`, minimal `/etc` (`ld.so.cache` + synthetic minimal `passwd`/`group`), `--perms 0555 --tmpfs /home /var /run`, `--ro-bind <moon_home> /opt/moon`, `--ro-bind <candidate> /work/src`, bounded `--tmpfs /tmp` and `--tmpfs /work/build`, `--remount-ro /`.
- Verified blocked paths: `~/.ssh`, `~/.aws`, `~/.config`, `~/.claude.json`, `~/.codex`, `/run/user/1000`, `/etc/shadow`, arbitrary host paths -> `ENOENT`.
- Verified blocked writes: `/`, `/etc`, `/work`, `/work/src`, `/usr` -> `EROFS`; `/home`, `/var`, `/run` -> `EACCES`.
- Verified stripped env: `--clearenv` with only `PATH`, `MOON_HOME`, `HOME=/tmp`, `TMPDIR=/tmp`, `LC_ALL=C`, `TZ=UTC`.
- Verified PID namespace isolation (`proc_pid_count=2`).
- Verified `--overlay-src <cand> --tmp-overlay /work/src` also works without root if any tool must write inside the project tree while keeping host worktree completely untouched.

## 2. `libs/evidence` (`hoskinson/agentic_evidence`)

- Schema version: `"moonbit-evidence/1"` (strict version check + migration entry point).
- Exact 10-state `EvidenceStatus` enum:
  `proved`, `passed`, `failed`, `disproved`, `counterexample`, `timeout`, `unknown`, `unsupported`, `cancelled`, `tool-error`.
- **No-Upgrade Invariant**:
  - `EvidenceRecord` is immutable; `evidence_id` is `"ev:sha256:<hex>"` over canonical record payload.
  - `verify_no_upgrade(from, to)` rejects every status strengthening (`timeout -> passed`, `passed -> proved`, `unknown -> passed`, `failed -> passed`, `unsupported -> passed`, `cancelled -> passed`, `tool-error -> passed`, `disproved -> failed/passed`, `counterexample -> failed/passed`, etc.).
  - `PolicyRequirement::is_satisfied_by(status)`:
    - `RequireProved` accepts ONLY `Proved`.
    - `RequirePassedOrProved` accepts ONLY `Passed | Proved`.
    - `RequirePassed` accepts ONLY `Passed`.
    - Never accepts `Timeout`, `Unknown`, `Unsupported`, `Cancelled`, `ToolError`, `Failed`, `Disproved`, `Counterexample`.
  - `verify_subject_binding(record, candidate, closure_digest)` rejects any evidence whose `subject.candidate` or `subject.closure_digest` mismatches.
- **Rollback (`supersede`)**:
  - `EvidenceLedger::supersede(evidence_id, superseded_by_rev, replacement_id?, reason)` appends an immutable `SupersessionRecord`; original `EvidenceRecord` is preserved forever and never deleted or mutated.
- **in-toto / SLSA Provenance Envelope**:
  - DSSE envelope (`payloadType: "application/vnd.in-toto+json"`) wrapping an in-toto Statement v1 (`https://in-toto.io/Statement/v1`) with SLSA Provenance v1.0 predicate (`https://slsa.dev/provenance/v1`) embedding the full `moonbit-evidence/1` record.
  - Signed using DSSE Pre-Authentication Encoding (PAE) + RFC 2104 HMAC-SHA256 (verified against RFC 4231 including keys > 64 bytes) with local deterministic key derivation for local testing (`keyid: "hmac-sha256:local:<fingerprint>"`), plus optional Ed25519 signing/verification in host bridge.
- **SARIF v2.1.0 Exporter**:
  - Emits OASIS SARIF v2.1.0 JSON (`version: "2.1.0"`, `$schema`, `runs[0].tool.driver`, `invocations`, `results` with `ruleId`, `level`, `message`, `locations`, `properties`).

## 3. `libs/cache` (`hoskinson/agentic_cache`)

- **Cache Key**: `"ck:sha256:" + sha256(canonical_json({ schema: "moonbit-cache-key/1", obligation, closure_digest, toolchain_digest, flags }))`.
- **Audit-Only Exclusions**: `Timeout`, `ToolError`, `Cancelled`, `Unknown`, `Unsupported`, and any obligation on the **flaky quarantine list** are recorded in the append-only audit log (`RecordedAuditOnly`) and NEVER served as cache verdicts (enforced on both write and read).
- **Trusted-Writer Enforcement**: Only writers registered in `TrustedWriterRegistry` (with verified writer auth token/MAC) may insert servable entries; untrusted writes return `Err(UntrustedWriter)` and are audit-logged.
- **Mandatory Sampled Rerun Verifier**:
  - Configurable `sample_rate_bps` in `[100, 10000]` (hard floor: `>= 100` bps = `1%`; `10000` = `100%` test mode).
  - Deterministic seeded decision: `sha256(seed || hit_index || cache_key) % 10000 < sample_rate_bps`.
  - On sampled hit: reruns fresh validator and compares `cached.result == fresh.result`. Any mismatch fails closed, invalidates the cache key, records a `DriftEvent`, and returns `Err(CacheDriftError)`.
- **Cache Unavailable Behavior (Sec 22)**: `lookup_or_validate` falls back cleanly to running the check fresh without blocking or fabricating verdicts.

## 4. `libs/validate` (`hoskinson/agentic_validate`)

- Pure MoonBit validation model, bwrap command builder, diagnostic parser, and cache-integrated orchestration (`hoskinson/agentic_validate`).
- Executable host bridge (`libs/validate/runner/sandbox_runner.py`, zero third-party deps) executing real `bwrap --unshare-net` runs for `moon check`, `moon test`, `moon prove` with:
  - Read-only `~/.moon` and read-only candidate worktree (with tmpfs build/scratch dir; automatic `--tmp-overlay` fallback if `moon` requires writing inside repo dir while keeping host candidate untouched).
  - Stripped env, fixed `LC_ALL=C TZ=UTC`, strict wall-clock timeouts with full process-group kill (`Timeout` status).
  - Graceful `Unsupported` status when `moon prove` / Why3 / SMT solvers are unavailable.
  - Emits signed `moonbit-evidence/1` JSON, DSSE in-toto/SLSA attestation JSON, and SARIF v2.1.0 JSON.
- Comprehensive M3 acceptance test suites:
  - Sandbox escape test suite (external TCP, DNS/UDP, host localhost TCPv4 & IPv6, Unix sockets, credential reads `~/.ssh`, `~/.aws`, `~/.config`, `~/.claude.json`, `~/.codex`, `/run/user/1000`, host secret file, writes to `/`, `/etc`, `/usr`, `/work`, `/work/src`, `/home`, `/var`, `/run`, env var secret canaries, fork/timeout kill).
  - Cache verification suite (1% seeded sampling across >= 500 hits + 100% test mode, zero drift on valid runs, fail-closed `CacheDriftError` on injected drift, untrusted writer rejection, flaky quarantine exclusion, timeout/tool-error/cancelled never served as passes).
