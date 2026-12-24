# Selûne — Dependency Graph & Infrastructure Architecture

This document records the code-checked **module and toolchain dependency graph** (derived from `libs/*/moon.mod`, `moon.pkg`, `moon.work`, native C/Jasmin boundaries, and specs at commit `28fdeb4c`, `2026-12-23`) and the **production infrastructure architecture** for **Selûne**, the agentic programming platform wrapping **MoonBit 1.0 RC3** (`moonc v1.0.0-rc3+59b6157b9`, `moon 0.1.20261218`).

Companion documentation: [`TOOLCHAIN-FACTS.md`](TOOLCHAIN-FACTS.md), [`WIKI-LLM-WORKFLOW.md`](WIKI-LLM-WORKFLOW.md), and the design system in [`../design/README.md`](../design/README.md) / [`../design/DESIGN.md`](../design/DESIGN.md).

**Workspace inventory at `28fdeb4c`:** `52` directories under `libs/` (`51` MoonBit `moon.mod` modules plus native `libs/crypto_jasmin`), `84` tracked `moon.mod` modules and `238` tracked `.mbti` interface files repo-wide, `34` tracked `.mars` ledgers (`21` `mars 1.0`, `13` `mars 1.1`), and `13` first-party tracked skills (`10` core skills under `skills/*/SKILL.md` plus `3` platform/plugin skills). Zero Python files exist in the Selûne platform implementation and runtime (`libs/`, `bin/`, `scripts/`, `skills/`, `spec/`, `games/`, `beta-app/`, `benchmark/`, `mars-site/`, `site/`); `10` optional offline Blender `bpy` authoring scripts live in `tools/jenevelle-v4-blender/`, and Selûne retains a Python language adapter in `plugins/language-adapters/`.

---

## 1. ASCII Dependency Graph

### 1.1 MoonBit Module & Native Boundary Dependency DAG (`28fdeb4c`)

```text
+=========================================================================================+
|                         SELÛNE — MODULE & BOUNDARY DEPENDENCY GRAPH                     |
|   (52 libs/ dirs: 51 MoonBit modules + native libs/crypto_jasmin; 84 moon.mod total;    |
|         Zero Python in platform/runtime; imports checked from libs/*/moon.mod)          |
+=========================================================================================+

  [EXTERNAL TOOLCHAIN & SYSTEM LAYER — pinned in toolchain.lock; some arch pins NEEDS-RUN]
  +----------------------------+ +----------------------+ +------------------+ +----------+
  | MoonBit 1.0 RC3            | | Git (Authoritative)  | | Bubblewrap 0.13.1| | SQLite   |
  | moonc v1.0.0-rc3+59b6157b9 | | worktree/merge-tree  | | --unshare-all    | | 3.54.0   |
  | moon/moonrun 0.1.20261218  | | CAS update-ref/hooks | | --unshare-net    | | WAL+Graph|
  | moonc-prove 1.0.0-rc3      | +----------+-----------+ +--------+---------+ +----+-----+
  +-------------+--------------+            |                      |                |
                |                           |                      |                |
  +-------------+--------------+ +----------+-----------+ +--------+---------+ +----+-----+
  | Z3 5.5.0 / CVC5 1.5.0      | | Quint 0.35.0+Veil 2.0| | Clang 23.1.3 +   | | Node     |
  | Bitwuzla 0.11.1 /          | | Lean 4.36.0 Kernel   | | Tree-sitter 0.26 | | 26.13.1  |
  | CBMC 6.11.0                | | DrWatt 0.3 / OpenSpec| | Jasmin 2026.09.0 | | Graphify |
  +----------------------------+ +----------------------+ | EasyCrypt/BINSEC | | 0.9.121  |
                                           |              +------------------+ +----------+
                                           v
  [FOUNDATION LAYER — MoonBit 1.0 RC3 Standard Packages]
          moonbitlang/core (1.0.0-rc3+59b6157b9)    moonbitlang/x@0.5.10 (vendored)
                                    \                /
  -----------------------------------\--------------/--------------------------------------
  [TIER 1: ZERO-INTERNAL-DEP PLATFORM & STANDALONE MODULES (17 MoonBit libs/ modules)]
  -----------------------------------------------------------------------------------------
  Core Agentic & Execution Primitives (11):
  +-------------------+  +-------------------+  +-------------------+  +------------------+
  | libs/toolchain    |  | libs/syntax       |  | libs/identity     |  | libs/facts       |
  | agentic_toolchain |  | agentic_syntax    |  | agentic_identity  |  | agentic_facts    |
  | (lock-digest/ide) |  | + mbt_ts_bridge.c |  | + cli/ (SHA-256)  |  | + -lsqlite3      |
  +---------+---------+  +-------------------+  +---------+---------+  |   Graph Adapter  |
            |                                             |            +--------+---------+
  +---------+---------+  +-------------------+  +---------+---------+           |
  | libs/edit         |  | libs/evidence     |  | libs/runtime      |           |
  | agentic_edit      |  | agentic_evidence  |  | agentic_runtime   |           |
  | (7 semantic ops)  |  | (DSSE/SLSA/10-st) |  | (Outcome/Scope/   |           |
  +-------------------+  +---------+---------+  |  STM/host_proc C) |           |
                                   |            +---------+---------+           |
  +-------------------+  +---------+---------+  +---------+---------+  +--------+---------+
  | libs/cells        |  | libs/policy       |  | libs/context      |  | libs/telemetry   |
  | agentic_cells     |  | agentic_policy    |  | agentic_context   |  | agentic_telemetry|
  | (-lsqlite3, 6-ph  |  | (anti-cheat/mut)  |  | (ranked packs &   |  | (W3C traceparent |
  |  lunar GC/locks)  |  +-------------------+  |  canaries)        |  |  & span metrics) |
  +-------------------+                         +-------------------+  +--------+---------+

  Standalone Platform, Overlay, Web & Formal Modules (6):
  +-------------------+  +-------------------+  +-------------------+  +------------------+
  | libs/knowledge    |  | libs/adapter      |  | libs/dbos         |  | libs/jenevelle   |
  | agentic_knowledge |  | agentic_adapter   |  | selune_dbos       |  | jenevelle        |
  | (llm-wiki/ +      |  | (bwrap language   |  | (offline DBOS     |  | (MoonBit web RT: |
  |  graphify_cmd;    |  |  checks)          |  |  workflow plans)  |  |  native/js/      |
  |  FAIL-OPEN ONLY)  |  +-------------------+  +-------------------+  |  wasm-gc)        |
  +-------------------+                                                +------------------+
  +------------------------------------------+  +-----------------------------------------+
  | libs/formal_bridge (formal_bridge)       |  | libs/coordinator_neg_control            |
  | Lean 4 bv_decide + LLVM-IR CT (Z3/cvc5)  |  | (negative-control harness for           |
  | + CBMC bridge CLI & release manifest     |  |  coordinator verification)              |
  +------------------------------------------+  +-----------------------------------------+

  -----------------------------------------------------------------------------------------
  [TIER 2: COMPOSED CORE, CONTROL & STORAGE LIBRARIES (9 MoonBit libs/ modules)]
  -----------------------------------------------------------------------------------------
  +-------------------+  +-------------------+  +-------------------+  +------------------+
  | libs/export       |  | libs/cache        |  | libs/validate     |  | libs/queue       |
  | agentic_export    |  | agentic_cache     |  | agentic_validate  |  | agentic_queue    |
  | deps: facts       |  | deps: evidence    |  | deps: evidence,   |  | deps: runtime    |
  | (OGS/Cypher/SCIP) |  | (drift-failing)   |  |       cache       |  | (speculative CAS |
  +-------------------+  +---------+---------+  | (bwrap sandbox)   |  |  merge-tree)     |
                                   +----------->+-------------------+  +--------+---------+
                                                                                |
  +-------------------+  +-------------------+  +-------------------+           v
  | libs/coordinator  |  | libs/warden       |  | libs/mars         |  +------------------+
  | selune_coordinator|->| selune_warden     |  | agentic_mars      |  | libs/sim         |
  | deps: evidence,   |  | deps: coordinator,|  | (mars1 1.1.0 CLI) |  | agentic_sim      |
  |       toolchain   |  |       evidence    |  | deps: identity,   |  | deps: runtime,   |
  | (gameplans/waves) |  | (RO auditor/gate) |  |  evidence, tool-  |  |  queue, crypto_  |
  +---------+---------+  +-------------------+  |  chain, coord.    |  |  {types,store,   |
            |                                   +---------+---------+  |  execution}      |
            |                                             |            | (1M DST + fleet) |
            |   +-----------------------------------------+            +------------------+
            |   |  +----------------------------------------------------------------------+
            |   |  | libs/ramdisk (agentic_ramdisk — Dreamscape)                          |
            |   |  | deps: crypto_types, crypto_custody, crypto_sessions (+ C stub)       |
            |   |  | (tmpfs scratch planner, SSD workspace authority, tiered recall, KG)  |
            |   |  +----------------------------------------------------------------------+
            v   v
  -----------------------------------------------------------------------------------------
  [TIER 3: GATEWAY CLI, STATELESS MCP SERVER & MULTI-CELL BOOTSTRAP (2 libs/ modules)]
  -----------------------------------------------------------------------------------------
  +-----------------------------------------------+   +-----------------------------------+
  | libs/cli (agentic_cli + bin/agentic)          |<--| libs/mcp (agentic_mcp)            |
  | deps: identity, edit, toolchain, telemetry,   |   | deps: telemetry, cli              |
  |  runtime, queue, policy, mars, evidence,      |   | +- cmd/server/ (native MoonBit    |
  |  coordinator (+ cli_stub.c, -lsqlite3)        |   |    MCP 2026-07-28 HTTP + stdio)   |
  | + bin/selune (POSIX sh unified dispatcher)    |   | +- bin/agentic-mcp.mjs (Node shim)|
  +-----------------------+-----------------------+   +-----------------------------------+
  | skills/bootstrap/SKILL.md: fixed skill preload (tokenoptimizer, moonbit, coordinator, |
  | warden), doctor --strict-tier 1, Dreamscape 16 GiB & 3 SQLite DB RO checks, Tick 0,   |
  | up to 10 worktree cells, and journaled teardown.                                      |
  +-----------------------+---------------------------------------------------------------+

  -----------------------------------------------------------------------------------------
  [DOMAIN STACKS BUILT ON SELÛNE (24 libs/ dirs: 23 MoonBit modules + libs/crypto_jasmin)]
  -----------------------------------------------------------------------------------------
  +---------------------------------------------------------------------------------------+
  | SILVERFIRE CRYPTOGRAPHY, CUSTODY & MULTICORE (22 dirs: 21 MoonBit + 1 native Jasmin)  |
  | - Foundation (2):  libs/crypto_types, libs/crypto_proof_kernels                       |
  | - Primitives (8):  libs/crypto_core, crypto_codec, crypto_field, crypto_curve,        |
  |                    crypto_custody, protocol_vocab, crypto_ecdsa, crypto_ffi (C11)     |
  | - Runtime/VM (6):  libs/crypto_execution, crypto_jobs, crypto_sessions, crypto_store, |
  |                    crypto_vm, crypto_wasm_signer (linear-memory browser signer)       |
  | - Native CT  (1):  libs/crypto_jasmin (non-moon.mod: Jasmin v2026.09.0 x86-64 ADX/    |
  |                    BMI2 asm + ARMv8-A hybrid C11/Jasmin 4x64 kernels, CBMC, gate)     |
  | - Assurance  (5):  libs/silverfire_cat, silverfire_ct, silverfire_mt,                 |
  |                    silverfire_mt_crypto, silverfire_mt_web                            |
  | - Bindings & QA:   ffi/c/, bindings/{c,cpp,rust,ts,haskell}, tools/{cbmc,tribble}/    |
  +-------------------------------------------+-------------------------------------------+
                                              |
                                              v
  +---------------------------------------------------------------------------------------+
  | CARDANO CONWAY LEDGER & PLUTUS CEK (2 MoonBit libs/ modules)                          |
  | - libs/cardano_cek    (deps: crypto_types, crypto_codec, crypto_ecdsa,                |
  |                        crypto_execution) — UPLC CEK machine                           |
  | - libs/cardano_ledger (deps: cardano_cek + crypto_{types,core,codec,ecdsa,execution,  |
  |                        store,vm}) — Conway ledger & multicore execution               |
  +---------------------------------------------------------------------------------------+

  -----------------------------------------------------------------------------------------
  [WORKSPACE VERIFIERS, SHOWCASES, SPECS & ADAPTERS (33 non-libs/ moon.mod -> 84 total)]
  -----------------------------------------------------------------------------------------
  +---------------------------------------------------------------------------------------+
  | schemas/mbt         (Draft 2020-12 v1 / OGS 1.1.0 / SQLite / SCIP MoonBit checks)     |
  | benchmark/mbt       (Paired A-G harness, SQLite Graph Adapter benchmarks, proofs/)    |
  | llm-wiki/tools/mbt  (selune_wiki_tool + host_stub.c: KB + SIM lint; fail-open)        |
  | graphify-out/       (GRAPH_REPORT.md @ d742cbd9: 38,343 nodes / 71,790 edges; RO)     |
  | site/verify_mbt     & mars-site/verify_mbt (MoonBit --target js Chromium verifiers)   |
  | games/selunecraft/  (MoonBit 1.0 RC3 Wasm-GC/WebGL2 voxel game + survival kernels +   |
  |                      tools/mbt audio CLI + web/verify_mbt Chromium verifier)          |
  | beta-app/ledgerflow/(Double-entry demo + isolated held-out module)                    |
  | spec/ & mars-next/  (34 tracked .mars files repo-wide: 21 mars 1.0, 13 mars 1.1;      |
  |                      Quint 0.35.0, Veil 2.0, Lean 4.36.0 proofs; proofs/cardano/)     |
  | plugins/ & adapters/(claude-code, codex, grok, muse, agy, language/library adapters,  |
  |                      editor-ide-plugin/sarif_mbt, wasm-component-guest)               |
  | Offline authoring:  tools/jenevelle-v4-blender/ (10 optional Blender bpy scripts)     |
  +---------------------------------------------------------------------------------------+
```

### 1.2 Beta Application (`beta-app/ledgerflow`) Internal Package DAG

```text
                +-----------------------+      +-----------------------------+
                | packages/clock        |      | packages/ledger/kernel      |
                | (0 internal deps)     |      | (proof_enabled=true,        |
                +--+----+----+----+-----+      |  kernel_spec.mbtp, 6/6 Z3)  |
                   |    |    |    |            +--------------+--------------+
      +------------+    |    |    |                           |
      v                 |    |    |                           v
  +---+------------+    |    |    |            +--------------+--------------+
  | packages/auth  |    |    |    |            | packages/ledger             |
  | (x@0.5.10,     |    |    |    |            | (Double-entry + QuickCheck) |
  |  clock)        |    |    |    |            +--------------+--------------+
  +---+----+----+--+    |    |    |                           |
      |    |    |       |    |    |                           |
      |    |    v       v    |    |                           |
      |    |  +--------------+--+ |                           |
      |    |  | packages/       | |                           |
      |    |  | ratelimit       | |                           |
      |    |  +--------+--------+ |                           |
      |    |           |          |                           |
      |    v           v          v                           v
      |  +----------------------------------------------------+------------+
      |  |                         packages/api                            |
      |  +-----------------------------+-----------------------------------+
      |                                |
      |     +--------------------------+--------------------------+
      v     v                                                     v
  +---+-----+---------------+                     +---------------+-------------------+
  | packages/cli (exec)     |                     | held_out_tests/ (SEPARATE MODULE) |
  | End-to-end demo binary  |                     | hoskinson/ledgerflow_held_out     |
  +-------------------------+                     | Isolated outside Context Packs!   |
                                                  +-----------------------------------+
```

---

## 2. Infrastructure Architecture

### 2.1 System Topology & Trust Boundaries (ASCII Blueprint)

```text
+=========================================================================================+
|                  SELÛNE — INFRASTRUCTURE & TRUST-BOUNDARY ARCHITECTURE                  |
+=========================================================================================+

  [AGENT FLEET: 10 .. 1,000+ CONCURRENT WAYFARER AGENTS (Claude / Codex / Gemini / IDE)]
      |                     |                      |                       |
      v                     v                      v                       v
  +-------------------------------------------------------------------------------------+
  |  LAYER 0: STATELESS ACCESS & WEB PLANE ("Gates of the Moon")                        |
  |  +-----------------------------------+   +---------------------------------------+  |
  |  | Stateless MCP Replicas (N >= 2)   |   | Unified CLI, Skills & Web Runtime     |  |
  |  | libs/mcp/cmd/server (native MBT)  |   | bin/selune (`wiki`, `mars`, `warden`, |  |
  |  | libs/mcp/bin/agentic-mcp.mjs shim |   |   `coordinator`, `dreamscape`, `dbos`,|  |
  |  | HTTP Streamable + Stdio (2026-07) |   |   `update`, `formal`, `ct-gate`)      |  |
  |  | SEP-2549 `agentic_wiki_*` (RO)    |   | bin/agentic | skills/bootstrap        |  |
  |  |                                   |   | libs/jenevelle | site/ | mars-site/   |  |
  |  +-----------------+-----------------+   +-------------------+-------------------+  |
  +--------------------|-----------------------------------------|----------------------+
                       +--------------------+--------------------+
                                            |
                                            v
  +=====================================================================================+
  |  LAYER 1: DETERMINISTIC READ, CONTEXT & DREAMSCAPE PLANE ("Eye of Selûne")          |
  |  +------------------------+  +--------------------------+  +---------------------+  |
  |  | Compiler Semantic Core |  | Content-Addressed Store  |  | Context & Dreamscape|  |
  |  | moon info (.mbti)      |->| SQLite WAL (facts DB)    |->| Ranked Minimal Pack |  |
  |  | moon ide (refs/def)    |  | Immutable Fact Shards    |  | libs/ramdisk (SSD   |  |
  |  | Tree-sitter C Bridge   |  | HMAC-SHA256 Manifests    |  |  authority, tmpfs   |  |
  |  | Unison Def/Iface Hash  |  | (schemas/fact_store.sql) |  |  planner, leases)   |  |
  |  +------------------------+  +------------+-------------+  +----------+----------+  |
  |                                           .                           .             |
  | - - - - - - - - - - - - - - - - - - - - - . - - - - - - - - - - - - - . - - - - - - |
  |  OPTIONAL NON-AUTHORITATIVE OVERLAYS (Dotted = Fail-Open, ZERO Commit-Path Dep)     |
  |  [llm-wiki/ + SIM (llm-wiki/tools/mbt, llm-wiki/tools/wiki-tool, SIM.md)]           |
  |  [graphify-out/ (38,343 nodes / 71,790 edges @ d742cbd9) | libs/knowledge (SQLite)] |
  |  [libs/export (OGS 1.1.0 / Cypher / SCIP)]                                          |
  +=====================================================================================+
                                            |
                                            v
  +=====================================================================================+
  |  LAYER 2: ISOLATED EXECUTION & OPERATIONS PLANE ("Tears of Selûne")                 |
  |                                                                                     |
  |   +-------------------------+  +-------------------------+  +--------------------+  |
  |   | CELL #1 (refs/cells/c1) |  | CELL #N (refs/cells/cN) |  | Coordinator,       |  |
  |   | git worktree (locked)   |  | git worktree (locked)   |  | Warden & DBOS      |  |
  |   | bwrap --unshare-all     |  | bwrap --unshare-all     |<-| libs/coordinator   |  |
  |   | bwrap --unshare-net     |  | bwrap --unshare-net     |  | libs/warden (RO)   |  |
  |   | Semantic Edit OpLog     |  | Semantic Edit OpLog     |  | libs/dbos plan     |  |
  |   | [X] Direct main VETO    |  | [X] Direct main VETO    |  | 6-Phase GC FSM     |  |
  |   +------------+------------+  +------------+------------+  +--------------------+  |
  +----------------|----------------------------|---------------------------------------+
                    +---------------+--------------+
                                    | Submit(CandidateTree + OpLog + ReadSet)
                                    v
  +=====================================================================================+
  |  LAYER 3: CONVERGENCE, VERIFICATION & COMMIT PLANE ("The Silver Path")              |
  |                                                                                     |
  |  +-------------------------------------------------------------------------------+  |
  |  | Effect-Inspired Runtime & Speculative Commit Queue (libs/runtime, libs/queue) |  |
  |  | Flat Cause[E] · Exit-Aware Scope · TxRef STM · TestClock · Lease/Fence Tokens |  |
  |  | Speculative Batches -> git merge-tree --write-tree (Zero working-tree locks!) |  |
  |  | On read-set / textual conflict -> Semantic Replay Engine (libs/edit)          |  |
  |  +---------------------------------------+---------------------------------------+  |
  |                                          |                                          |
  |           +------------------------------+------------------------------+           |
  |           v                              v                              v           |
  |  +------------------+         +---------------------+        +-------------------+  |
  |  | Hermetic Sandbox |         | Anti-Cheat Policy & |        | Persistent Cache  |  |
  |  | (libs/validate)  |         | Warden Gate         |        | (libs/cache)      |  |
  |  | moon check/test  |         | (libs/policy,       |        | Key = (Toolchain, |  |
  |  | moon prove (Z3 / |         |  libs/warden)       |        |  IfaceDigest,     |  |
  |  |  CVC5 via Why3)  |         | Zero test-weakening |        |  PolicyDigest)    |  |
  |  | DSSE/SLSA+SARIF  |         | Held-out isolation  |        | >=1% Drift Audit  |  |
  |  +--------+---------+         +----------+----------+        +---------+---------+  |
  |           +------------------------------+------------------------------+           |
  |                                          | ALL GATES PASSED (Signed Evidence)       |
  |                                          v                                          |
  |  +-------------------------------------------------------------------------------+  |
  |  | AUTHORITATIVE GIT HUB (Single Writer / Queue-Authorized Role)                 |  |
  |  | reference-transaction Hook enforces CELL_ROLE=queue -> Atomic CAS update-ref  |  |
  |  | refs/heads/master advances monotonically; failed batches bisect/quarantine    |  |
  |  +-------------------------------------------------------------------------------+  |
  +=====================================================================================+
                                            ^
                                            | Offline / CI Formal Verification & Domain Loop
  +=====================================================================================+
  |  LAYER 4: FORMAL ASSURANCE, MARS & DOMAIN STACKS ("Silver Fire")                    |
  |  +------------------------+  +------------------------+  +-----------------------+  |
  |  | DST, MARS & Proofs     |  | Formal Bridge & CT     |  | Silverfire & Cardano  |  |
  |  | libs/sim (1M DST)      |  | libs/formal_bridge     |  | libs/crypto_* (15)    |  |
  |  | libs/mars (mars1 1.1.0)|  | Lean 4 bv_decide       |  | libs/crypto_jasmin    |  |
  |  | Quint 0.35 + Veil 2.0  |  | LLVM-IR CT (Z3/CVC5)   |  | libs/silverfire_* (5) |  |
  |  | Lean 4.36 + moon prove |  | CBMC 6.11 / Bitwuzla   |  | libs/cardano_{cek,    |  |
  |  | 34 .mars ledgers       |  | BINSEC / EasyCrypt     |  |   ledger} (Conway)    |  |
  |  +------------------------+  +------------------------+  +-----------------------+  |
  +=====================================================================================+
```

---

## 3. Infrastructure Planes & Operational Properties

| Plane | Components | Statefulness & Scaling | Failure & Security Posture |
|---|---|---|---|
| **Access & Web Plane** | `libs/mcp` (native MoonBit `cmd/server` + `bin/agentic-mcp.mjs` shim; read-only `agentic_wiki_*`), `libs/cli/bin/agentic`, `bin/selune` (`wiki`, `mars`, `coordinator`, `warden`, `dreamscape`, `dbos`, `update`, `formal`, `ct-gate`, `play`), `libs/adapter`, `adapters/*`, `plugins/*`, `libs/jenevelle` | **Strictly stateless** MCP (`N >= 2` HTTP replicas behind any L7 LB + stdio for local IDEs); SEP-2549 sorted tool catalog. `libs/jenevelle` builds across `native`, `js`, and `wasm-gc` with zero external `.mooncakes` dependencies | No sticky sessions; Origin validation, auth & per-repo allowlists; read-only wiki tools reject path traversal; `libs/jenevelle` enforces positive WebIDL allowlist codegen and strict ABI manifest digest checks |
| **Read, Context & Dreamscape Plane** | `libs/toolchain`, `libs/syntax`, `libs/identity`, `libs/facts`, `libs/context`, `libs/ramdisk` (Dreamscape) | Read-heavy SQLite WAL + immutable content-addressed shard blobs (sharded by package & `InterfaceDigest`); `libs/ramdisk` plans tmpfs scratch mounts (`setup`/`resize`/`teardown` are plan-only without privileged `mount(2)`) while keeping workspace authority and checkpoints on local SSD | HMAC-signed manifests; held-out test packages excluded by module boundary; prompt-injection & secret canaries quarantined (`grants_permissions=false`); Dreamscape enforces signed freshness leases and registered-worktree checks on `worktree commit` |
| **Optional Knowledge & Graph Overlay** | `llm-wiki/` + `SIM` ([`llm-wiki/wiki/index.md`](../llm-wiki/wiki/index.md), [`llm-wiki/SIM.md`](../llm-wiki/SIM.md), `llm-wiki/tools/mbt`, `llm-wiki/tools/wiki-tool`, [`docs/WIKI-LLM-WORKFLOW.md`](WIKI-LLM-WORKFLOW.md)), [`graphify-out/GRAPH_REPORT.md`](../graphify-out/GRAPH_REPORT.md) (`38,343` nodes, `71,790` edges, `1,276` communities across `2,434` tracked paths at `d742cbd9`, `2026-12-23`), `libs/knowledge` (`graphify_cmd` SQLite Graph Adapter + optional Graphify `0.9.121`), `libs/export` (OGS 1.1.0, Cypher, SCIP) | Compiled index-first Markdown knowledge base (zero vector DB) + SIM root-cause ledger; `graphify-out/` combines code, MoonBit, and formal extractors offline; OGS/Cypher stored in SQLite Graph Adapter without external Neo4j on the hot path ([`reports/BENCHMARK-REPORT.md`](../reports/BENCHMARK-REPORT.md)) | **Fail-open, zero commit-path dependency (Core Principle #5)** — missing, stale, or corrupt wiki or graph overlay degrades cleanly to authoritative compiler facts; primary source always wins |
| **Isolated Execution & Operations Plane** | `libs/cells`, `libs/edit`, `bwrap`, `libs/coordinator` (+ `libs/coordinator_neg_control`), `libs/warden`, `libs/dbos`, [`skills/bootstrap/SKILL.md`](../skills/bootstrap/SKILL.md) | Ephemeral locked `git worktree` + private `GIT_OBJECT_DIRECTORY` per agent cell (`refs/cells/<id>`), bounded by collector-fenced 6-phase lunar GC. `skills/bootstrap` preloads `tokenoptimizer`, `moonbit`, `coordinator`, and `warden` in fixed order, checks `doctor --strict-tier 1`, inspects the 16 GiB Dreamscape ramdisk and three SQLite DB families read-only, runs Warden Tick 0, provisions up to `10` cells, and runs journaled teardown. `libs/dbos` prints offline deterministic workflow plans via `./bin/selune dbos plan` without starting background workers | `bwrap --unshare-all --unshare-net`; supervisor-owned object import & CAS landing; live-lease cells cannot be reclaimed; positive empty-cgroup confirmation required; Warden ticks stay read-only and emit structured findings to `docs/warden/WARDEN-LOG.md` |
| **Convergence & Verification Plane** | `libs/runtime`, `libs/queue`, `libs/validate`, `libs/evidence`, `libs/cache`, `libs/policy`, `libs/warden`, `libs/telemetry` | Speculative batching via object-store `git merge-tree --write-tree` + exclusive validation slots; horizontal sandbox workers; exact 10-value Sec 8 evidence vocabulary (`proved`, `passed`, `failed`, `disproved`, `counterexample`, `timeout`, `unknown`, `unsupported`, `cancelled`, `tool-error`) | **Fail-closed** on policy weakening, drift (`CacheDriftError`), sandbox escape (`libs/validate/cmd/test_escape.mbt`), `timeout`/`unknown`/`unsupported`/`cancelled`/`tool-error` (never upgraded to `passed` or `proved`), or mismatched candidate digest |
| **Formal Assurance, MARS & Bridge Plane** | `libs/mars` (`mars1 1.1.0`), `libs/formal_bridge`, `libs/sim`, `mars-next/`, `spec/*.qnt`, `spec/*_proofs.lean`, `spec/SELUNE.mars`, `spec/SILVERFIRE.mars`, `moon prove` (`moonc-prove 1.0.0-rc3+59b6157b9`) | `34` tracked `.mars` ledgers repo-wide (`21` `mars 1.0`, `13` `mars 1.1`); `mars1 1.1.0` reproducible on Linux x86-64 (`21/21` EARS conformance vectors). Offline/CI verification includes prior recorded runs of 1M seeded DST schedules (`libs/sim/dst-report.json`), Quint `0.35.0` + Veil `2.0` bounded MC (`15.94M` cell states under `mcStateBound` + `4,149,597` queue states), Lean `4.36.0` proofs ([`spec/commit_queue_proofs.lean`](../spec/commit_queue_proofs.lean), [`spec/cell_lifecycle_proofs.lean`](../spec/cell_lifecycle_proofs.lean)), and `libs/formal_bridge` (Lean 4 `bv_decide`, LLVM-IR CT via Z3 `5.5.0`/CVC5 `1.5.0`, CBMC `6.11.0`, Bitwuzla `0.11.1`) | Standard axioms only (`propext`, `Classical.choice`, `Quot.sound`); zero `sorry` in audited proofs; `mars1` computes `proved`/`refuted` verdicts strictly from audit rather than source text; negative controls refute intentionally weakened properties |
| **Silverfire Cryptography & Cardano Conway Plane** | `libs/crypto_*` (15 MoonBit modules), `libs/protocol_vocab`, `libs/crypto_jasmin` (native Jasmin `v2026.09.0` x86-64 ADX/BMI2 asm + ARMv8-A hybrid C11/Jasmin `4×64` kernels), `libs/silverfire_*` (5 modules: `cat`, `ct`, `mt`, `mt_crypto`, `mt_web`), `libs/cardano_cek`, `libs/cardano_ledger`, `ffi/c/`, `bindings/`, `tools/cbmc/`, `tools/tribble/` | Portable MoonBit algebraic skeleton (`SafeGCD30`, Global-Z/Co-Z) across `native`, `js`, `wasm`, and `wasm-gc`, paired on native builds with runtime-detected hardware SHA-2 and architecture-specific `4×64` kernels; deterministic multicore execution (`silverfire_mt*`); pure-MoonBit UPLC CEK machine (`cardano_cek`) and Conway ledger (`cardano_ledger`) | Guarded secret custody (`crypto_custody`, `crypto_ffi` C11 `mbcrypto.c`), `libs/silverfire_ct` 4-stage CT gate (`./bin/selune ct-gate`), `WD-CAG-006` constant-time checks, CBMC bounded model checking, and Tribble fuzzing. **Constant-time boundary:** Native constant-time requalification of the RC3-touched crypto sources is separate work; earlier receipts do not cover it. |
| **Interactive Showcases & Sites** | [`mars-site/index.html`](../mars-site/index.html) (Three.js Celestial Proof Orrery), [`games/selunecraft/index.html`](../games/selunecraft/index.html) + [`games/selunecraft/play.sh`](../games/selunecraft/play.sh) (`assets/selunecraft-{logo,icon}.png`), `site/` | Zero-install Tier 0 static HTML/Wasm-GC/WebGL2/Three.js applications with zero external CDN dependencies | Checked offline in headless Chromium via MoonBit `--target js` verifiers (`./bin/selune verify-site`, `./bin/selune verify-mars-site`, `games/selunecraft/web/verify_mbt`); graceful WebGL2 fallback |

> **Constant-Time Boundary:** Native constant-time requalification of the RC3-touched crypto sources is separate work; earlier receipts do not cover it.

---

## 4. Resource Envelope & Deployment Profiles

1. **Single-Workstation Developer / Swarm Host Profiles**:
   - **ARM64 workstation (`muninn`, 20 cores, 120 GiB unified RAM)** and **WSL2 workstation (`odin`, `skills/bootstrap/hosts/odin.conf`, 16 GiB Dreamscape target, up to 10 cells)**:
     - Shared `TMPDIR` and ephemeral scratch on RAM disk (`tmpfs`) with disk-governor guardrails; persistent SQLite fact store, Git hub, and deliverables on SSD.
     - Heavy build, proof, and sandbox runs executed inside cgroup memory caps (`systemd-run --user --scope -p MemoryMax=8G..24G -p MemorySwapMax=2G`).
   - **Prior recorded host measurements vs. simulated models** (historical pre-RC3 receipts; not rerun on `28fdeb4c` unless recorded in a fresh receipt):
     - **Recorded live on host (prior releases):** 1,000 concurrent worktree cells provisioned cleanly (`./bin/selune cells verify-gates`, `2.09 s` / `478.5 cells/s` in the v0.3.1 baseline; `16/16` gates in v0.6.0); SelûneCraft browser voxel engine (`49/49` chunks / `60,576` quads in `354 ms` in v1; `49/49` chunks / `75,775` quads, 9 render passes, `23/23` ElevenLabs audio cues in v2 Chromium WebGL2). Note that on the `v0.7.0` tag ([`SELUNE-V070-RELEASE-NOTES.md`](SELUNE-V070-RELEASE-NOTES.md)), SelûneCraft browser QA and strict Warden gate were explicitly recorded as not rerun on the release host.
     - **Simulated / sensitivity-modeled:** `libs/sim/fleet-load-report.json` discrete-event virtual-clock fleet simulation (`39,448` / `26,720` commits/hr at 1,000 simulated agents, 0 invariant violations) and [`reports/BENCHMARK-REPORT.md`](../reports/BENCHMARK-REPORT.md) paired retrieval & cost sensitivity model (see per-metric provenance table in that report).
2. **Distributed Multi-Node Fleet (100–1,000+ Agents)**:
   - **Stateless MCP Pool**: Horizontally scaled native MoonBit `libs/mcp/cmd/server` replicas (or `agentic-mcp.mjs` launchers) behind an HTTP load balancer.
   - **Authoritative Git Hub + Single-Writer Commit Queue**: Dedicated NVMe host running `libs/queue` + `libs/cells` hub + `libs/coordinator` + read-only `libs/warden` + single-collector GC + `reference-transaction` hook.
   - **Ephemeral Sandbox Worker Pool**: Linux `bwrap`/microVM workers mounting the read-only MoonBit 1.0 RC3 toolchain (`toolchain.lock`) and returning signed DSSE/SLSA evidence envelopes to shared SQLite/object cache.
   - **Verification CI Workers**: Dedicated Lean 4.36.0 / Veil 2.0 / Quint 0.35.0 / `moonc-prove` + Z3 5.5.0 / CVC5 1.5.0 / Bitwuzla 0.11.1 / CBMC 6.11.0 runners verifying spec, formal-bridge, and kernel-proof invariants before release cuts.
