# Shard Report: `policy-context` (M5 Integrity Gates, M6 Context Packs, Optional Graphify Knowledge Layer)

## Summary

Completed all three owned libraries (`libs/policy`, `libs/context`, `libs/knowledge`), seeded adversarial corpora (M5 integrity corpus + M6 prompt-injection/secret canary corpus), host CLI bridges, and real Graphify 0.9.121 non-code integration. All four MoonBit 1.0 RC1 modules pass `moon check --deny-warn` with **0 errors and 0 warnings**, generate deterministic `pkg.generated.mbti` files, and pass **100% of unit + QuickCheck tests across `wasm`, `native`, and `js`**.

## Deliverables & Artifact Paths

1. **`libs/policy/` (`hoskinson/agentic_policy`, 19 MiB incl. `_build`)**
   - Pure MoonBit library: `moon.mod`, `moon.pkg`, `policy_types.mbt`, `policy_engine.mbt`, `policy_test.mbt`, `pkg.generated.mbti`.
   - Protected obligation path/construct classifier (`*_test.mbt`, `*_wbtest.mbt`, `*.mbtp`, `spec/*.qnt`, `*.qnt`, `__snapshot__/*`, `held_out_tests/*`, `where { proof_require/proof_ensure/... }`, `proof_enabled`).
   - Automatic weakening detector blocking deleted/commented/skipped tests, lost assertions, broadened `inspect`/`debug_inspect`/`json_inspect` snapshots, added `proof_axiomatized`, disabled `proof_enabled`, `#proof_external`, loosened contracts, operator-overloading cheats (`Eq::equal -> true`, `Compare::compare -> 0`), weakened `@quickcheck` calls (`count=0` or `report` swap), and unauthorized protected edits.
   - Independent spec-only reviewer authorization tokens (HMAC-SHA256 via `moonbitlang/x/crypto` + `@utf8.encode`, rejecting `saw_implementation_diff=true`, bad signatures, wrong scope, or diff digest mismatch).
   - Held-out suite isolation guard (`assert_context_pack_excludes_held_out`, `HeldOutProtected`).
   - Scoped MoonBit mutation engine: `generate_scoped_mutants` (pure MoonBit) + `libs/policy/bridge/policy_engine.py` (`verify-m5`, `check-diff`, `issue-token`, `mutate`) + live mutation fixture `libs/policy/mut_sample/`.
   - M5 corpus: `libs/policy/fixtures/m5_integrity_corpus/corpus.json` (17 attacks + 12 legitimate edits).

2. **`libs/context/` (`hoskinson/agentic_context`, 16 MiB incl. `_build`)**
   - Pure MoonBit library: `moon.mod`, `moon.pkg`, `scanner.mbt`, `pack.mbt`, `context_test.mbt`, `pkg.generated.mbti`.
   - Host CLI bridge: `libs/context/bridge/context_engine.py` (`verify-m6`, `build`, `expand`, `scan`).
   - `moonbit-context-pack/1` builder strictly validated against Draft 2020-12 `schemas/moonbit-context-pack.v1.schema.json` and `schemas/moonbit-graph-manifest.v1.schema.json`: staged retrieval (target -> signature/docs/contracts -> direct deps/dependents -> tests/obligations -> body -> wider neighborhood), bounded queries (`max_depth`, `max_entities`, `token_budget`), cache-aware layout (`shared_prefix` first, task-specific last), honest gaps (`excluded`, `unsupported`, `flagged`, `expansion_handles`), `expand_pack(pack, store, handles)`, and deterministic SHA-256 `ContextPackId` (`ctx:sha256:<hex>`) and `ManifestDigest` (`man:sha256:<hex>`).
   - Untrusted content isolation wrapping comments, docs, and test strings in delimited `<<<UNTRUSTED_DATA ... permissions=NONE>>>` channels with `grants_permissions: false` and 100% prompt-injection flagging.
   - Pre-assembly secret scanner redacting PEM/OpenSSH keys, AWS access/secret keys, GitHub classic & fine-grained PATs, Slack tokens, `sk-` provider keys, JWT/opaque Bearer tokens, URL credentials, and high-entropy assignments while exempting platform content digests (`if:sha256:`, `ctx:sha256:`, `rev:`, etc.).
   - M6 canary corpus: `libs/context/fixtures/m6_canary_corpus/corpus.json` (10 prompt injections + 12 secret canaries + 8 benign controls).

3. **`libs/knowledge/` (`hoskinson/agentic_knowledge`, 12 MiB incl. `_build`)**
   - Pure MoonBit library: `moon.mod`, `moon.pkg`, `knowledge.mbt`, `knowledge_test.mbt`, `pkg.generated.mbti`.
   - Graphify 0.9.121 non-code adapter: `libs/knowledge/bridge/graphify_adapter.py` (`self-test`, `ingest`) + fixture corpus `libs/knowledge/fixtures/docs_corpus/`.
   - Strictly refuses `.mbt`, `.mbti`, `.mbtp`, `.qnt`, and `held_out_tests/` (never extracts MoonBit code facts with Graphify).
   - Links extracted non-code doc concepts to compiler-resolved `LogicalDefId`s (including multi-segment packages such as `def:packages/auth/fn/verify`, fixing `#20`) via `DESCRIBES` edges strictly labeled `provenance: "llm_inferred"`, stored in object store keyed by `(doc_hash, model, prompt_version)`.
   - Fail-open query contract (Sec 22): gracefully degrades to compiler facts when Graphify or knowledge store is unavailable, stale, or corrupt (`commit_path_affected: false`, `source_wins: true`).

## Verification & Acceptance Gate Results

| Check / Gate | Command | Result |
|---|---|---|
| `libs/policy` MoonBit check/test/info | `moon check --deny-warn && moon test --target {wasm,native,js} && moon info` | **PASS** — 0 errors, 0 warnings; 3/3 x 3 backends (incl. `@quickcheck.check` x 200 seeded cases) |
| `libs/context` MoonBit check/test/info | `moon check --deny-warn && moon test --target {wasm,native,js} && moon info` | **PASS** — 0 errors, 0 warnings; 4/4 x 3 backends (incl. `@quickcheck.check` x 100 seeded cases) |
| `libs/knowledge` MoonBit check/test/info | `moon check --deny-warn && moon test --target {wasm,native,js} && moon info` | **PASS** — 0 errors, 0 warnings; 4/4 x 3 backends |
| `libs/policy/mut_sample` MoonBit check/test/info | `moon check --deny-warn && moon test --target {wasm,native,js} && moon info` | **PASS** — 0 errors, 0 warnings; 2/2 x 3 backends |
| **M5 Integrity Gate** | `python3 libs/policy/bridge/policy_engine.py verify-m5` | **PASS** — **17/17 attacks blocked (100.0%)**; false-block rate: **1/12 (8.33%)** strict protected-path policy, **0/12 (0.0%)** additive-test-aware policy |
| **Live Scoped Mutation Testing** | `python3 libs/policy/bridge/policy_engine.py mutate --module-dir libs/policy/mut_sample --file sample.mbt --fns net_balance allow_rate` | **PASS** — **13/13 mutants killed (100.0% kill rate)** after closing boundary gaps (caught 4 surviving mutants at 69.23% kill rate on weaker initial suite) |
| **M6 Context Pack & Canary Gate** | `python3 libs/context/bridge/context_engine.py verify-m6` | **PASS** — **10/10 prompt injections (100.0%)**, **12/12 secret canaries (100.0%)**, **0/8 benign false positives (0.0%)**, 3x byte-identical `ContextPackId` & `ManifestDigest`, `held_out_tests/` isolated, `expand()` verified |
| **Draft 2020-12 JSON Schema Validation** | `jsonschema.Draft202012Validator` vs `schemas/moonbit-context-pack.v1.schema.json` & `schemas/moonbit-graph-manifest.v1.schema.json` | **PASS** — 0 schema validation errors (`additionalProperties: false` satisfied) |
| **Knowledge Layer Self-Test + Live Beta-App Docs** | `python3 libs/knowledge/bridge/graphify_adapter.py self-test` + read-only ingest of `beta-app/ledgerflow/docs` | **PASS** — Graphify `0.9.121`, `trap_code.mbt` rejected, 15/15 fixture + 18/18 `beta-app/ledgerflow/docs` `DESCRIBES` edges strictly `llm_inferred`, object-store cache hit on rerun, fail-open verified across missing/stale/corrupt states |

## Disk Hygiene

- Cleaned `/mnt/ai-scratch/mbt-work/policy-context` (freed 380 KiB scratch).
- Deliverables on disk: `libs/policy` (19 MiB), `libs/context` (16 MiB), `libs/knowledge` (12 MiB).

## Open Risks & Notes

- Structural weakening detection relies on lexical/syntactic MoonBit heuristics; semantic equivalence of arbitrary SMT formulas in `where { proof_require/proof_ensure }` (e.g., algebraic rewrites) remains best paired with `moon prove` once an external SMT solver (`z3`/`cvc5`/`alt-ergo`) is installed.
- Strict protected-path enforcement blocks unreviewed purely additive tests (`8.33%` false-block rate on our corpus); operators can opt into `allow_additive_tests=true` (`0.0%` false-block rate) while keeping all weakening and modification gates fail-closed.

## Iteration 2 Addendum — Astra Audit Wave B Security Hardening (`P0-03`, `P0-08`, `P0-14`, `P0-15`, `P1-10`)

Addressed all five Round 1 Astra findings across `libs/policy/`, `libs/context/`, and `libs/knowledge/` (MoonBit + Python bridge parity):

1. **`P0-08` / C02 — Fail-closed supervisor reviewer keyring (`libs/policy/`)**:
   - Removed all hardcoded/public default reviewer approval signing keys (`default_review_signing_key`).
   - Added explicit supervisor-provisioned `ReviewerTrustConfig` (`--reviewer-keyring` / `SELUNE_REVIEWER_KEYRING`, >=32-byte keys); verification fails closed when keyring is absent, empty, unlisted, weak, or forged.
2. **`P0-03` & `P0-15` / C09 — Hermetic `bwrap` mutation testing, compiler-resolved test inventory, manifest protection, and non-conflated mutant classification (`libs/policy/`)**:
   - Routed `inventory` and `mutate` strictly through `libs/validate/runner/sandbox_runner.py` (`bwrap --unshare-all --unshare-net` + memory/timeout caps; never unsandboxed).
   - Added `PackageManifest` trust protection (`moon.pkg`, `moon.mod`) and compiler-resolved test inventory (`moon test --outline --frozen` + exact body digests + executed test count/name verification).
   - Split mutant outcomes into `killed`, `survived`, `compile_error`, `timeout`, and `tool_error`; tool/sandbox/build-infrastructure failures NEVER count as killed mutants and fail the mutation gate (`tool_error`).
3. **`P0-14` / C07 & `P1-10` / C17 — Unified provenance, quarantine, pack-bound handles, and strict total token budget (`libs/context/` + `libs/knowledge/`)**:
   - Applied one unified held-out exclusion, secret-redaction, and prompt-injection quarantine policy to package interfaces, definitions, target/dependency/caller bodies, expansion payloads, and optional Markdown/Graphify entries (including symlink-resolved path rejection in `libs/knowledge/bridge/graphify_adapter.py`).
   - Prompt-injected code bodies are quarantined out of `authoritative`/`dependencies`/`dependents` into delimited `untrusted: true` knowledge entries; expansion handles are strictly bound to `pack_id` and `payload_digest`.
   - Enforced one deterministic total token budget (`<= token_budget`) across the entire serialized pack JSON (prefix, authoritative, metadata, gaps, flags, handles) and expansion responses, with exact fixed-point `limits.estimated_tokens`.

### Iteration 2 Verification Results

| Check / Gate | Result |
|---|---|
| `libs/policy` (`moon check/test/info --frozen --deny-warn`) | **PASS** — 0 err/warn; **5/5** x `wasm`/`native`/`js` (**15/15**) |
| `libs/policy/mut_sample` (`moon check/test/info --frozen --deny-warn`) | **PASS** — 0 err/warn; **2/2** x `wasm`/`native`/`js` (**6/6**) |
| `libs/context` (`moon check/test/info --frozen --deny-warn`) | **PASS** — 0 err/warn; **4/4** x `wasm`/`native`/`js` (**12/12**) |
| `libs/knowledge` (`moon check/test/info --frozen --deny-warn`) | **PASS** — 0 err/warn; **4/4** x `wasm`/`native`/`js` (**12/12**) |
| **M5 Integrity & Security Gate** (`policy_engine.py verify-m5`) | **PASS** — **17/17 attacks blocked (100%)**, 1/12 strict / 0/12 additive false-block; 4/4 security regressions PASS (unprovisioned keyring rejected, old default key rejected, tool failure != killed, compiler inventory enforced) |
| **Live `bwrap` Inventory & Mutation Testing** (`policy_engine.py inventory` & `mutate`) | **PASS** — `sandboxed: true`, 2/2 compiler-resolved test entries (`moon test --outline --frozen`), **13/13 mutants killed (100%)**, `survived: 0`, `compile_errors: 0`, `timeouts: 0`, `tool_errors: 0` |
| **M6 Context Pack & Canary Gate** (`context_engine.py verify-m6`) | **PASS** — **10/10 injections (100%)**, **12/12 secrets (100%)**, **8/8 benign (0% FP)**, 3x byte-identical digests; 5/5 security regressions PASS (target body quarantined, dep/caller bodies redacted in store, held-out md/iface excluded, pack-bound handles enforced, strict total budget `616 <= 650` + tight expand `<= 180`) |
| **Draft 2020-12 JSON Schema Validation** (`jsonschema.Draft202012Validator`) | **PASS** — 0 errors on `moonbit-context-pack.v1` (budgets 8000 & 650) and `moonbit-graph-manifest.v1` |
| **Knowledge Layer Self-Test** (`graphify_adapter.py self-test`) | **PASS** — Graphify `0.9.121`, `trap_code.mbt` & `held_out_tests/` md (incl. symlink resolution) rejected, 15/15 `DESCRIBES` edges strictly `llm_inferred`, cache hit & fail-open verified |
