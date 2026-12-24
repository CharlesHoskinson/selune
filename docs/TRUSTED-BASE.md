# Selûne — Trusted Computing Base & Trust Boundary Specification

**Status:** Engineering specification (closes Audit 01b `R22.1`; aligns with Architecture §§15, 22, 23 and [`spec/SELUNE.mars`](../spec/SELUNE.mars))  
**Toolchain pin:** [`toolchain.lock`](../toolchain.lock) (`toolchain.lock` file SHA-256 `tc:sha256:f704dcecdda327cd1f334fa980df0a827aba012725203b1f504b3523781a9a5a`; Q05 lock-set digest `tc:sha256:19e98fe384ec426a88b423c8f0097bddc829177b114d3bf98d62fd933a8d4156`)

---

## 1. Purpose and Separation of Trust

Selûne isolates untrusted, high-concurrency agent edits from an authoritative Git repository and a verifiable evidence ledger. Every safety claim in this repository rests on a bounded **Trusted Computing Base (TCB)**. The TCB is the minimal set of host software, cryptographic assumptions, OS isolation primitives and verification kernels that must behave correctly for Selûne's guarantees to hold.

### Explicitly Untrusted (Outside the TCB)

| Untrusted Component | Why It Is Untrusted | Enforcement Boundary |
|---|---|---|
| Coding agents & LLM prompts | May hallucinate, weaken tests, leak secrets, or follow prompt injections | Isolated inside locked worktree cells (cannot push to `main` or mutate `hub.git`); `held_out_tests/` is protected in layers: client-side defense-in-depth `PreToolUse` pattern guard (`scripts/selune-guard-held-out.sh`, evadable by shell obfuscation) plus authoritative server-side diff/integrity gating before landing (`libs/cli/cmd/edit_validate.mbt::run_integrity_gate` on the production `agentic` CLI path; standalone `libs/policy` / `libs/policy/cmd` for extended M5 checks including spec-only reviewer tokens, `#skip` detection, `.mbt` contract weakening, snapshot broadening, and scoped `bwrap` mutation testing). Note: the active cell `bwrap` mount is writable, so `bwrap` does not enforce per-subdirectory read-only binds on `held_out_tests/` |
| Candidate MoonBit source, tests & macros | Untrusted code executed during `moon check`, `moon test`, and `moon prove` | Executed inside `bwrap --unshare-all --unshare-net` over a read-only worktree with ephemeral `tmpfs` build dir |
| Optional knowledge overlays (`llm-wiki/`, `SIM.md`, Graphify `0.9.121`, OGS/Cypher/SCIP exports) | Heuristic or human/agent-curated summaries that may lag or drift | Strictly **fail-open**, zero commit-path dependency; authoritative compiler facts always override |
| Unaudited proof drafts & external traces | May contain `sorry`, custom axioms, tampered theorem statements, or stale hashes | Re-checked by independent `Quint/ProofAudit.lean` / `MarsAudit.lean` or rejected |

---

## 2. Trusted Computing Base Inventory

Each TCB component below maps to its pinned version in [`toolchain.lock`](../toolchain.lock) and its formal assumption record in [`spec/SELUNE.mars`](../spec/SELUNE.mars).

### 2.1 MoonBit 1.0 RC3 Compiler & Semantic Toolchain (`MOONBIT_TCB`)

- **Pinned components:** `moon 0.1.20261218 (6ec65ea 2026-12-18)`, `moonc v1.0.0-rc3+59b6157b9 (2026-12-22)`, `moonrun 0.1.20261218`, `moonc-prove 1.0.0-rc3+59b6157b9`, `moon info`, `moon ide`, `moonbitlang/core 1.0.0-rc3+59b6157b9` and `moonbitlang/x@0.5.10` (registry SHA-256 `c587149c3724b97f059dbeabd711adf6c829d7a90ad7306d3f41946c0d6550ac`).
- **What is trusted:** Typechecking soundness, deterministic `.mbti` interface generation (`moon info`), code generation across `native`/`wasm`/`js` backends, diagnostic fidelity (`--output-json`, `--test-failure-json`) and `--frozen` offline resolution.
- **Known limits:** MoonBit 1.0 RC3 has no standalone lockfile (`moon.lock`). Dependency integrity relies on exact version pins in `moon.mod`, SHA-256 registry checksums in `toolchain.lock` and `--frozen` builds against pre-populated `.mooncakes/`.

#### Macro Execution Policy

- **Wasm-sandboxed macro model:** MoonBit compiles and executes compile-time macros inside a WebAssembly sandbox. It does not load arbitrary host native shared libraries into the compiler process. This removes ambient host filesystem, process and network authority at macro expansion time.
- **Selûne `bwrap --unshare-all` build containment:** Selûne treats all candidate code and macros as untrusted (Section 1). It layers OS-level containment around every validation build (`libs/cli/cmd/git_sandbox.mbt`, `libs/validate/sandbox.mbt`): `bwrap --unshare-all --unshare-net --die-with-parent --new-session --clearenv`, read-only toolchain and source mounts (`--ro-bind`), ephemeral `--tmpfs` build output and cgroup memory/task limits (`systemd-run --user --scope`).
- **Zero-unpinned-dependency-macro rule:** No module in this repository may execute unpinned or dynamically fetched dependency macros. All third-party dependencies must be pinned to exact versions in `moon.mod` and checksum-pinned in [`toolchain.lock`](../toolchain.lock). Today the only such dependency is `moonbitlang/x@0.5.10` (SHA-256 `c587149c3724b97f059dbeabd711adf6c829d7a90ad7306d3f41946c0d6550ac`). Workspaces include `vendor/moonbitlang_x` so that `--frozen` checks can run offline with an empty registry. Introducing any external dependency that defines compile-time macros requires explicit TCB review, `toolchain.lock` checksum pinning and offline vendoring before merge.

### 2.2 Bubblewrap (`bwrap 0.13.1`), Linux Kernel & Cgroups (`OS_GIT_BWRAP_TCB`)

- **Validation sandbox (`libs/cli/cmd/git_sandbox.mbt` on the production `agentic` CLI path; `libs/validate/sandbox.mbt` in the standalone `libs/validate` library):** The sandbox runs `bwrap --unshare-all --unshare-net --die-with-parent --new-session --clearenv`. Its mounts are read-only system trees, read-only `~/.moon`, read-only candidate source (`--ro-bind <candidate> /work/src`) and writable ephemeral `--tmpfs /work/build` (`--target-dir /work/build`).
- **Worktree cell sandbox (`libs/cells/commands.mbt`):** The cell sandbox mounts the authoritative bare hub (`hub.git`, including `objects/`, `refs/`, `packed-refs`, `config`) read-only and masks sibling metadata via `--tmpfs hub.git/worktrees`. It mounts only `<hub>/worktrees/<cell>` and `<cell>` read-write. It sets `GIT_OBJECT_DIRECTORY=<cell>/.cell_objects` over read-only `GIT_ALTERNATE_OBJECT_DIRECTORIES=<hub>/objects`.
  - Because `<cell>` itself is mounted writable for editing, the server-side diff/integrity gate enforces `held_out_tests/` immutability at landing time. On the `agentic` CLI path that gate is `libs/cli/cmd/edit_validate.mbt::run_integrity_gate`. The package `libs/policy` provides the standalone M5 policy library/binary. The script `scripts/selune-guard-held-out.sh` acts as a fast client-side pattern-based guardrail, not a kernel boundary.
- **Resource & process containment:** `systemd-run --user --scope` enforces memory/swap/task cgroup limits and clean process-group teardown. Cell garbage collection requires positive empty-cgroup confirmation (`ObsConfirmedDead`) before reclaiming a sealed worktree.
- **Honest kernel boundary:** Bubblewrap relies on Linux user/mount/PID/network namespaces sharing the host kernel. It defends against accidental writes, sibling-cell tampering, network exfiltration and basic path escapes. It does **not** defend against hostile kernel privilege-escalation exploits. Multi-tenant untrusted workloads require a VM boundary (e.g., Firecracker/KVM or gVisor) outside `bwrap`.

### 2.3 Authoritative Git Hub (`git`)

- **What is trusted:** Atomic compare-and-swap reference updates (`git update-ref <ref> <new> <old>`), object-store speculative merging (`git merge-tree --write-tree`), worktree locking (`git worktree lock`), strict object import (`git pack-objects` -> `git unpack-objects --strict`) and `reference-transaction` hook enforcement requiring `CELL_ROLE=queue` for main-branch advances.
- **Operational requirement:** All agent and supervisor Git operations enforce `GIT_NO_LAZY_FETCH=1` and forbid partial/shallow clones (`--filter`, `blob:none`) to prevent fork-storm denial of service and incomplete object closures.

### 2.4 SQLite (`3.54.0`) WAL, Local Storage & Production CLI vs Standalone Library Boundaries

- **Production `agentic` CLI (`libs/cli/cmd`) vs standalone libraries:** The package `libs/cli/cmd` imports `libs/cli`, `libs/cli/proofs`, `libs/identity`, `libs/edit`, `libs/toolchain`, `libs/telemetry` (for W3C `traceparent` parsing/propagation only), `libs/runtime`, `libs/runtime/host_proc`, `libs/queue` and `libs/policy` (`@pol.evaluate_edit` runs directly on the `agentic validate` path). It links `-lsqlite3` directly via `cli_stub.c` for `.agentic/fact_store/index.sqlite` (D1–D5 schema + SQLite Graph Adapter). It does **not** import `libs/evidence`, `libs/cache`, `libs/context`, `libs/validate`, `libs/facts`, `libs/knowledge` or `libs/crypto_ffi`.
  - **On the production `agentic` CLI path (`libs/cli/cmd`):**
    - Evidence records, 9-field canonical `ev:sha256:...` IDs, and pure-MoonBit HMAC-SHA256 `attestation` MACs live in `libs/cli/cmd/edit_validate.mbt`.
    - File-backed evidence caching and `>= 1%` sampled cache-hit drift re-execution live in `libs/cli/cmd/edit_validate.mbt`.
    - Integrity gating (`run_integrity_gate`) and `bwrap` execution live in `libs/cli/cmd/{edit_validate,git_sandbox}.mbt`.
    - Bounded context packs and JSON fact snapshots live in `libs/cli/cmd/{context,facts}.mbt`.
    - Telemetry emits one custom `moonbit-otel-span/1` JSONL span per command to `.agentic/telemetry/traces.jsonl` using W3C `traceparent` IDs from `libs/telemetry` (not OTLP JSON wire format). The types `TraceRecorder` and `FleetMetricsCollector` in `libs/telemetry` are standalone library types not called by `libs/cli/cmd`.
  - **Standalone libraries & binaries (independently tested/proved, not wired into `libs/cli/cmd`):**
    - The packages `libs/facts` and `libs/facts/cmd` (`facts-cli`) provide a SQLite WAL index (`schemas/fact_store.sql` with `(revision, entity_id, provenance)` entity keys), revision-agnostic structurally shared shards and TTL-expiring candidate overlays.
    - The packages `libs/policy` and `libs/policy/cmd` (`agentic_policy`) provide the M5 policy engine (`evaluate_edit`, spec-only reviewer HMAC tokens with `saw_implementation_diff`, `#skip` detection, `.mbt` contract weakening, snapshot broadening, scoped `bwrap` mutation testing).
    - The package `libs/cache` is a standalone typed evidence cache with `>= 1%` randomized drift audit (`CacheDriftError`).
    - The package `libs/evidence` provides a standalone `moonbit-evidence/1` builder, a DSSE in-toto/SLSA v1.0 attestation signer and a SARIF exporter.
    - The packages `libs/context` and `libs/context/cmd` (`agentic_context`) provide a standalone M6 context-pack builder with universal untrusted-text fencing, optional HMAC-keyed expansion handles and hard `Result::Err` budget enforcement.
    - The package `libs/validate` provides a standalone `ValidationWorker` and `bwrap` command builder (`libs/validate/sandbox.mbt`).
    - The packages `libs/knowledge` and `libs/knowledge/graphify_cmd` provide a standalone fail-open non-code document indexer that emits `parser_extracted` `DESCRIBES` edges and manifest digest staleness checks.
    - The package `libs/crypto_ffi` is an optional C11 keyed-HMAC ABI v1 (`mbcrypto.c`), not imported by `libs/cli/cmd` or other MoonBit libraries.
- **SQLite scope:** Worktree cell registry (`registry.db` in `libs/cells/cmd`) and standalone fact store (`schemas/fact_store.sql` in `libs/facts/cmd`).
- **What is trusted:** ACID transactions under WAL mode, filesystem atomic rename / durability semantics on the host volume and host OS file permissions isolating supervisor-owned databases and `.agentic/` state from sandboxed cells.
- **Tamper mitigation:** Standalone fact manifests (`libs/facts`), DSSE attestations (`libs/evidence`) and CLI evidence records (`libs/cli/cmd/edit_validate.mbt`) carry symmetric HMAC-SHA256 MACs (pure-MoonBit `moonbitlang/x/crypto`). Both `libs/cli/cmd` and standalone `libs/cache` enforce `>= 1%` sampled re-execution drift audits.

### 2.5 Native C FFI & Subprocess Stubs

All native C code linked into Selûne binaries (across `libs/`, `benchmark/`, `llm-wiki/`, `games/selunecraft/tools/mbt/`, `plugins/` and `schemas/`) is part of the memory-safety TCB. The table below lists every non-generated, non-vendor `.c` file in the repository. It excludes generated MoonBit `_build/` and Lean `spec/.lake/` C IR output. It also excludes the upstream vendored Tree-sitter grammar sources under `tools/vendor/tree-sitter-moonbit/{src,grammars/{mbtp,quotation}/src}/{parser,scanner}.c`, which `mbt_ts_bridge.c` links:

| File | Linked Target / Flags | Role | Boundary & Risk Posture |
|---|---|---|---|
| `libs/runtime/host_proc/proc_stub.c` | `libs/runtime/host_proc` (`native-stub`) | Synchronous POSIX `fork`/`execvp`/`poll` subprocess runner (`mbt_host_exec`) | Zero shell invocation (prevents command injection), bounded stdout/stderr buffers, explicit `#borrow` MoonBit FFI annotations, process-group `SIGTERM` -> `SIGKILL` cleanup. Bugs here risk FD leaks, zombie processes, or memory corruption. |
| `libs/cli/cmd/cli_stub.c` | `libs/cli/cmd` (`-lsqlite3`) | Production `agentic` CLI POSIX subprocess, filesystem, `bwrap` execution, and SQLite3 FFI stub | Production agentic CLI host boundary; direct `fork`/`execvp` (no shell) and SQLite3 C API calls; memory or FD bugs affect the supervisor CLI process. |
| `libs/cells/cmd/cells_stub.c` | `libs/cells/cmd` (`-lsqlite3 -pthread`) | Worktree cells controller SQLite3 WAL/CAS registry, async/sync `fork`/`execvp`, errno-preserving cgroup reads, `/dev/urandom`, and POSIX FS primitives | Authoritative cell supervisor boundary (`registry.db`, cgroup empty-check `ObsConfirmedDead`, worktree lock/GC); bugs risk state corruption or stale-cell reclamation. |
| `libs/facts/cmd/facts_stub.c` | `libs/facts/cmd` (`-lsqlite3`) | Fact-store SQLite3 C API (integer handle tables), atomic `mkstemps`+`fsync`+`rename` writes, and `fork`/`execvp` subprocess runner | Standalone fact-store CLI (`facts-cli`); integer handles avoid exposing raw C pointers to MoonBit; SQLite/FS bugs impact fact index integrity. |
| `libs/export/cmd/export_stub.c` | `libs/export/cmd` (`-lsqlite3`) | Native SQLite3 reader and POSIX file I/O stub for SCIP/OGS/Cypher exporters | Standalone exporter CLI; reads SQLite fact stores and writes export artifacts; bugs risk memory errors or malformed output. |
| `libs/validate/cmd/sandbox_stub.c` | `libs/validate/cmd` (`-lsqlite3 -pthread`) | Native POSIX sandbox, `fork`/`execvp` with process-group timeout, fail-closed `rlimit` setup, socket/FS probes for live escape tests | Standalone validation worker CLI; enforces process-group teardown and resource limits around candidate runs; bugs risk leak or false-pass on escape probes. |
| `libs/validate/cmd/sqlite_stub.c` | `libs/validate/cmd` (`-lsqlite3 -pthread`) | Parameterized SQLite3 prepared-statement stub with opaque row handles for `PersistentEvidenceCache` | Standalone evidence cache persistence; parameterized queries prevent SQL injection and opaque handles prevent JSON truncation. |
| `libs/knowledge/graphify_cmd/proc_stub.c` | `libs/knowledge/graphify_cmd` (`-lsqlite3`) | POSIX filesystem, symlink-resolving `realpath`, directory walk, and temp-dir helper | Standalone fail-open knowledge indexer; off commit path; path/FS bugs stay isolated to knowledge indexing. |
| `libs/knowledge/graphify_cmd/sqlite_stub.c` | `libs/knowledge/graphify_cmd` (`-lsqlite3`) | Parameterized SQLite3 graph adapter stub (`knowledge_graph_snapshots/nodes/edges`) with integer handle tables | Standalone fail-open knowledge graph store; off commit path; zero external Neo4j dependency. |
| `libs/mcp/cmd/server/mcp_server_stub.c` | `libs/mcp/cmd/server` (`native-stub`) | Pure-MoonBit stateless MCP 2026-07-28 POSIX TCP socket (`bind`/`listen`/`accept`/`poll`), stdio I/O, and bounded subprocess runner | Production MCP server network & process boundary; handles untrusted HTTP/JSON-RPC input and enforces request/timeout caps; memory bugs in socket/buffer handling directly affect the server process. |
| `libs/mcp/cmd/test_stateless/mcp_test_stub.c` | `libs/mcp/cmd/test_stateless` (`native-stub`, test-only) | Integration test harness TCP client, process spawning, and temp-workspace helper | Test executable only (`./bin/selune mcp test`); not linked into production server binaries. |
| `libs/mars/cmd/proc_stub.c` | `libs/mars/cmd` (`native-stub`) | POSIX `fork`/`execvp` (zero shell), full-pipe stdout/stderr capture, temp dirs, and path helpers for the MARS 1.0/1.1 compiler (`mars1 1.1.0`, Linux x86-64 binary SHA-256 `0e202c21cc7b599a37164cdf2b6cd47ae13674bb690dfa7ae351bd88987d3502`) | Verification CLI boundary invoking `moon prove`, `quint`, `lean`, and `lake`; prevents shell injection and pipe truncation on large JSON/IR payloads. |
| `libs/adapter/cmd/proc_stub.c` | `libs/adapter/cmd` (`native-stub`) | POSIX `fork`/`execvp`, directory walk, and path helpers for the Language & Library adapter CLI | Adapter validation/resolution CLI (`./bin/selune adapter`); direct `execvp` avoids shell injection. |
| `libs/context/cmd/proc_stub.c` | `libs/context/cmd` (`native-stub`) | Minimal POSIX filesystem and `realpath` helper for standalone `agentic_context` CLI | Standalone context-pack CLI; narrow read-only FS surface. |
| `libs/edit/cmd/proc_stub.c` | `libs/edit/cmd` (`native-stub`) | POSIX `fork`/`execvp`, directory walk, recursive copy, and temp-dir stub for `agentic_edit` CLI | Standalone edit-plan CLI; direct `execvp` (no shell) with bounded temp cleanup. |
| `libs/policy/cmd/proc_stub.c` | `libs/policy/cmd` (`native-stub`) | POSIX `fork`/`execvp` with process-group timeout, `bwrap` execution, `/dev/urandom` ephemeral keygen, recursive copy, and temp-dir helper | Standalone M5 policy gate CLI (`agentic_policy`); spawns scoped `bwrap` mutation tests and generates ephemeral HMAC keys from `/dev/urandom`. |
| `libs/syntax/bridge/mbt_ts_bridge.c` | Standalone C binary (`mbt-ts-bridge`, links `libtree-sitter` + vendored grammars) | Tree-sitter `0.26.9` + `tree-sitter-moonbit` (`.mbt`/`.mbti`/`moon.pkg`/`.mbtp`) C parser bridge | Parses untrusted MoonBit source in C with explicit input ceiling (`64 MiB` default, `< UINT32_MAX`); memory-safety bugs in grammar/bridge code affect the calling process. Run on untrusted inputs inside sandboxed workers whenever possible. |
| `libs/syntax/cmd/proc_stub.c` | `libs/syntax/cmd` (`native-stub`) | POSIX process, filesystem, and sparse-file helper for `agentic_syntax/cmd` (`test-bridge`, `verify-m1`) | Test/verification CLI for the syntax bridge; not part of the commit hot path. |
| `libs/toolchain/cmd/proc_stub.c` | `libs/toolchain/cmd` (`native-stub`) | POSIX `fork`/`execvp` (zero shell) and path helpers for `agentic_toolchain/cmd` | Host toolchain probe and M0 determinism verifier CLI. |
| `libs/crypto_ffi/mbcrypto_stub.c` | `libs/crypto_ffi` (`native-stub`, `-pthread`, optional) | MoonBit C-FFI wrapper (`MOONBIT_FFI_EXPORT`) forwarding calls into `csrc/mbcrypto.c` | Optional standalone crypto FFI package; no production caller today. |
| `libs/crypto_ffi/csrc/mbcrypto.c` | Included by `libs/crypto_ffi/mbcrypto_stub.c` (optional) | Optional keyed crypto C ABI v1 (`mbcrypto.h`, FIPS 180-4 SHA-256 + RFC 2104 HMAC-SHA256) | Opaque generation-counted `uint64_t` slot handles with permanent retirement (`SLOT_EXHAUSTED`) at `UINT32_MAX`, `RETIRING` in-flight drain before free, no unwinding across FFI (`mbcrypto_status_t`), best-effort overwrite-on-free via volatile loop + compiler barrier. |
| `libs/crypto_ffi/csrc/test_mbcrypto.c` | Standalone C test binary (`test_mbcrypto`, test-only) | C11 unit/concurrency/cancellation test suite for `mbcrypto.c` (RFC 4231, Wycheproof, slot retirement) | Test binary only; never linked into MoonBit binaries. |
| `benchmark/mbt/cmd/bench_stub.c` | `benchmark/mbt/cmd` (`-lsqlite3`) | POSIX `fork`/`execvp` with process-group timeout, monotonic timing, safe `rm_rf`, and parameterized SQLite3 stub for benchmarks and 5-stage E2E verifier | Benchmark & E2E harness (`./bin/selune bench`, `./bin/selune e2e`); off production commit path. |
| `llm-wiki/tools/mbt/cmd/host_stub.c` | `llm-wiki/tools/mbt/cmd` (`native-stub`) | POSIX `fork`/`execvp` (zero shell), `realpath`, `stat`/`access`, `localtime_r`, and stderr helper for `wiki-tool` | Fail-open compiled wiki & SIM CLI (`./bin/selune wiki`); zero external libraries; off commit path. |
| `games/selunecraft/tools/mbt/tool_stub.c` | `games/selunecraft/tools/mbt` (`native-stub`) | POSIX `fork`/`execvp` (zero shell) and file I/O stub for SelûneCraft asset/build tooling | Demo tooling only; off platform commit path. |
| `plugins/editor-ide-plugin/sarif_mbt/cmd/io_stub.c` | `plugins/editor-ide-plugin/sarif_mbt/cmd` (`native-stub`) | Minimal POSIX `stdin` reader and `mkdir -p` helper for SARIF editor-plugin CLI | Editor diagnostics export helper; minimal I/O surface, off commit path. |
| `schemas/mbt/cmd/sqlite_stub.c` | `schemas/mbt/cmd` (`-lsqlite3`) | Minimal in-memory SQLite3 C-FFI stub for live DDL & trigger verification (`schemas/fact_store.sql`) | Schema verification CLI only; tests DDL/triggers in memory, off commit path. |

### 2.6 Pure-MoonBit Crypto vs Optional Hand-Written C FFI (Honest Assessment, Sec 16 & 22)

- **Current production hashing & HMAC:** All hashing and symmetric HMAC-SHA256 used across MoonBit packages (`libs/cli/cmd`, `libs/identity`, `libs/evidence`, `libs/facts`, `libs/policy`, `libs/context`) is **pure MoonBit** via `moonbitlang/x/crypto` over explicit `@utf8.encode` bytes. The package `libs/crypto_ffi` has no production caller today.
- **Optional `libs/crypto_ffi` state:** The file `libs/crypto_ffi/csrc/mbcrypto.c` implements FIPS 180-4 SHA-256 and RFC 2104 HMAC-SHA256 in **hand-written C11**. C unit tests verify it (`test_mbcrypto`: RFC 4231 cases 1-7, Wycheproof edge cases, cancellation race, panic containment and permanent slot retirement at `UINT32_MAX`). MoonBit differential tests also verify it (`libs/crypto_ffi/differential_test.mbt`). They compare 368 seeded PRNG + RFC 4231 + NIST FIPS 180-4 cases against `moonbitlang/x/crypto` and an independent RFC 2104 SHA-256 construction. They also cover the constant-time 32-byte tag comparison `mbcrypto_ct_equal32`.
- **Honest limitations:** Hand-written C cryptographic code has **not** undergone independent cryptographic audit, formal side-channel verification or FIPS 140-3 validation. The key wiping in `mbcrypto.c` (`volatile` byte loop + `__asm__ __volatile__("" ::: "memory")`) is strictly **best-effort overwrite-on-free**. CPU registers, compiler stack spills, OS swap pages and core dumps remain outside software overwrite guarantees.
- **Production migration boundary (proposal):** The ABI v1 in `mbcrypto.h` isolates callers behind opaque handles. A future deployment can therefore swap the backing implementation to an audited, constant-time cryptographic library without changing MoonBit callers. Candidate libraries are BoringSSL, AWS-LC, libcrux, OpenSSL FIPS provider or libsodium / Rust `ring` + `zeroize` on hosts permitting Rust builds. None of those external libraries is linked today.

### 2.7 Symmetric HMAC-SHA256 vs Production Asymmetric Signing Keys (`SHA256_CR`)

- **Current state:** CLI evidence record `attestation` MACs (`libs/cli/cmd/edit_validate.mbt`) authenticate with **symmetric HMAC-SHA256** (pure-MoonBit `moonbitlang/x/crypto`) over canonical UTF-8 JSON / DSSE PAE. So do standalone DSSE in-toto/SLSA Provenance v1.0 envelopes (`libs/evidence/attestation.mbt`), standalone fact-store manifests (`libs/facts`), standalone spec-only reviewer override tokens (`libs/policy`) and optional keyed expansion handles (`libs/context`).
- **Honest limitation:** Under symmetric HMAC, **every verifier holds the same secret key as the signer** and can therefore forge valid attestations or override tokens. This is acceptable only for single-trust-domain local development and CI runners where the supervisor controls both signing and verification.
- **Production requirement:** Before multi-tenant or external-auditor deployment, DSSE/SLSA attestations and spec-only reviewer approvals must move to **asymmetric digital signatures** (Ed25519 or ECDSA P-256). These need hardware/KMS-backed private keys (or short-lived OIDC/Sigstore certificates), distinct `keyid` rotation, revocation checks and verifier-only public key bundles.

### 2.8 Quint -> Veil -> Lean 4 Formal Verification Boundary (`LEAN_VEIL_TCB`, Sec 15)

- **Pinned stack:** Quint `0.35.0` (`quint-co/quint @ 8f5ca049111972f3cb64e7b4e5c18e71275b4dd3`), Veil `2.0` (`verse-lab/veil @ d618dab314bf67d96f78e1ef226e9b2eb45f9080`) and Lean `4.36.0` (`611c117bfaf7b7ae1cfcf246ce6fba31e8f509e9`). The stack builds reproducibly via [`spec/lean-toolchain`](../spec/lean-toolchain) and [`spec/lakefile.toml`](../spec/lakefile.toml).
- **What is trusted for model proofs (`spec/commit_queue_proofs.lean`, `spec/cell_lifecycle_proofs.lean`):**
  1. Quint parser, typechecker and `--target json --flatten=false` IR compiler;
  2. The `quint-lean` embedding (`Quint/IR.lean`, `Quint/Resolve.lean`, `Quint/Builtins.lean`, `Quint/Embed.lean`) and Veil `2.0` transition semantics;
  3. The auditors `Quint/ProofAudit.lean` (41-line independent type & axiom auditor) / `mars-next/lean/MarsAudit.lean`;
  4. The Lean `4.36.0` kernel (checking all 18 proved safety invariants under standard axioms `[propext, Classical.choice, Quot.sound]` only, with zero `sorry`, zero `native_decide` and zero SMT trust).
- **Model-to-code refinement gap (explicitly NOT in the proof claim):** Machine-checked Lean proofs establish properties of the *embedded Quint models* (`commit_queue_param` and `cell_lifecycle_param`). They do **not** establish automatic correctness of the MoonBit implementations (`libs/queue`, `libs/cells`). The module [`spec/SELUNE.mars`](../spec/SELUNE.mars) tracks that refinement gap openly as owed. Today 1,000,000-schedule deterministic simulation (`libs/sim`) and Quint ITF trace conformance (`quint-connect-moonbit`) mitigate it empirically.
- **Elaboration isolation:** Lean files can execute arbitrary metaprograms during elaboration. Untrusted proof files must therefore be elaborated in an isolated environment with controlled `LEAN_PATH`. They must be audited in a separate process (`loadExts := false`) that never imports untrusted project plugins.

### 2.9 `moon prove` / Why3 / SMT Advisory & Verification Boundary (`WHY3_SMT_TCB`, Sec 15 & 22)

- **Pinned stack:** Bundled `moonc-prove 1.0.0-rc3+59b6157b9` + Why3 `1.7.2` (inside `~/.moon`) + host SMT solvers `z3 5.5.0`, `cvc5 1.5.0`, and `bitwuzla 0.11.1`.
- **Covered pure kernels:** `libs/queue/proofs/kernel.mbt` (4 goals), `beta-app/ledgerflow/packages/ledger/kernel/` (6 goals, verified under both default and `prelude_proof_machine_int` finite 64-bit preludes), and `site/verify_mbt/proofs/gate_kernel.mbt` (6 goals).
- **Trust difference vs Lean:** The command `moon prove` trusts the VC translation of `moonc-prove`, the Why3 prelude and the SMT solver (`z3`/`cvc5`) directly. The default prelude models `Int` as unbounded mathematical integers unless `prelude_proof_machine_int` is selected. There is **no** independent kernel proof-certificate replay.
- **Advisory boundary & no-upgrade invariant:**
  - The command `moon prove` is decoupled by design from interactive edit loops when solvers are absent. In that case `libs/toolchain` and `libs/validate` emit `unsupported` / `tool-error`. They **never** upgrade missing-solver, timeout or empty-goal exits to `proved` or `passed`.
  - A `moon prove` gate passes only with `total_goals_proved > 0`, zero `proof_axiomatized` assumptions (unless explicitly budgeted) and all required proved packages present. Exit code 0 alone is insufficient.

---

## 3. Failure-Behavior Matrix (Fail-Closed vs Fail-Open)

| Subsystem / Condition | Mode | Required Runtime Behavior | Evidence Status Emitted |
|---|---|---|---|
| `bwrap` sandbox failure, escape attempt, or network/mount policy violation | **Fail-closed** | Reject candidate immediately; terminate scope; block commit | `failed` or `tool-error` |
| Anti-cheat policy weakening (test/assertion/contract removal) without valid spec-only token | **Fail-closed** | Veto candidate with exact violation codes (`libs/cli/cmd/edit_validate.mbt::run_integrity_gate` on CLI path; standalone `libs/policy` M5 gate) | `failed` |
| Access to `held_out_tests/` by agent edit or context query | **Fail-closed** | Block edit; strip completely from context packs (`libs/cli/cmd` and standalone `libs/context`) | `failed` |
| Evidence cache HMAC mismatch or `>= 1%` drift audit discrepancy | **Fail-closed** | Invalidate entry and force clean sandbox rerun (`libs/cli/cmd/edit_validate.mbt`; standalone `libs/cache` raises `CacheDriftError`) | `tool-error` -> re-evaluated |
| Git hub `reference-transaction` hook without `CELL_ROLE=queue` or CAS mismatch | **Fail-closed** | Abort ref update; preserve authoritative `main`; trigger replay/bisect | `failed` / conflict |
| Validation timeout or resource OOM (cgroup exit 137 / 143) | **Fail-closed** | Mark candidate non-servable; do not commit; never upgrade to `passed` | `timeout` / `cancelled` |
| `moon prove` SMT solver missing or solver `unknown`/timeout | **Fail-honest** | Never upgrade to `proved`/`passed`; fail closed if package is a required formal gate, advisory if optional | `unsupported` / `timeout` |
| Lean 4 / Veil offline or proof fails `ProofAudit` (`sorry`, extra axiom, type mismatch) | **Off commit hot path; fail-closed on release gate** | Never blocks interactive cell edits; blocks MARS formal release gate until fixed | `failed` / `OWED` |
| Context-pack prompt-injection or secret canary match | **Fail-safe quarantine** | Redact secret / quarantine snippet with `grants_permissions = false`; emit alert | Recorded in manifest |
| Optional `llm-wiki/`, `SIM.md`, Graphify `0.9.121`, or OGS export missing/stale/corrupt | **Fail-open** | Log diagnostic and degrade cleanly to authoritative compiler facts (`moon info`/`moon ide`); zero impact on commit correctness | Non-authoritative warning |

---

## 4. Open Questions & Hardening Roadmap (Architecture §23)

1. **Asymmetric attestation keys:** Standardize key management (Ed25519 / KMS / OIDC) for DSSE SLSA v1.0 envelopes and spec-only reviewer override tokens. This removes the shared-secret HMAC verifier forgery risk.
2. **Audited crypto backend:** Replace the hand-written C11 SHA-256/HMAC implementation inside `libs/crypto_ffi/csrc/mbcrypto.c` with an audited constant-time backend (BoringSSL, AWS-LC or libsodium) behind the existing `mbcrypto.h` ABI v1.
3. **Stronger sandbox boundary for hostile multi-tenant workloads:** Add seccomp-bpf syscall filtering to `bwrap` profiles. Evaluate microVM isolation (Firecracker/KVM) for running untrusted native C-FFI builds.
4. **Machine-integer prelude policy for `moon prove`:** Determine which pure kernels must enforce `prelude_proof_machine_int` (as done in `beta-app/ledgerflow/packages/ledger/kernel`) versus mathematical-integer bounds with explicit `proof_require` range guards.
5. **Model-to-code refinement proofs (MARS Level 3):** Discharge the open implementation refinement obligations (`QueueImplementation`, `CellControllerImplementation`) in [`spec/SELUNE.mars`](../spec/SELUNE.mars) connecting the Lean-proved Quint transition systems to `libs/queue` and `libs/cells`.
6. **Hermetic container & registry mirrors:** Pin OCI base image digests (`@sha256:...`) and mirror MoonBit/Lean/npm release tarballs with SHA-256 verification inside CI (see [`Containerfile`](../Containerfile)).
7. **Async finalizer error-preservation audit:** Continuously audit all `moonbitlang/core/async` `TaskGroup::add_defer` call sites against compiler error-overwrite semantics (`task_group.mbt:269-273`, documented in [`docs/TOOLCHAIN-FACTS.md`](TOOLCHAIN-FACTS.md)) so cleanup errors never mask primary failures.
