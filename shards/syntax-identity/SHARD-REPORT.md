# Shard Report: `syntax-identity`

## Deliverables

1. **Design Specification**: `/home/hoskinson/moonbit-agentic-platform/shards/syntax-identity/DESIGN.md`
2. **`libs/syntax` (`hoskinson/agentic_syntax`)**:
   - Manifest & generated API: `libs/syntax/moon.mod`, `libs/syntax/moon.pkg`, `libs/syntax/pkg.generated.mbti`
   - Pure MoonBit sources: `types.mbt`, `json_codec.mbt`, `parser.mbt`, `queries.mbt`, `syntax_test.mbt`
   - Pinned C `tree-sitter` bridge: `libs/syntax/bridge/mbt_ts_bridge.c`, `Makefile`, compiled binary `mbt-ts-bridge` (linked against system `libtree-sitter` 0.26.9 and pinned `tools/vendor/tree-sitter-moonbit` commit `dd8c9ebab659cf5cd039342704e42aca88b2b34a` for both `tree_sitter_moonbit` and `tree_sitter_moonbit_mbtp`), `test_bridge.py`, `verify_m1_e2e.py`
   - Fixtures: `libs/syntax/fixtures/{sample.mbt,sample.mbti,sample.moon.pkg,sample.mbtp}`
   - Capabilities: Structured extraction of declarations, spans, imports (`main`/`test`/`wbtest` + aliases), `#attribute` & `derive(...)` markers, foreign linkages/exports (`extern`, `#external`, `moon.pkg` `link.exports`), `.mbtp` predicates/logic functions/lemmas, edit target anchors (`DeclAnchor`, `NameAnchor`, `SignatureAnchor`, `BodyAnchor`), `apply_anchor_replacement`, `extract_trait_coherence_set`, `extract_protected_obligations`, and lossless `moonbit-syntax-extract/1` JSON codec.
3. **`libs/identity` (`hoskinson/agentic_identity` + executable `cli`)**:
   - Manifest & generated API: `libs/identity/moon.mod`, `libs/identity/moon.pkg`, `libs/identity/pkg.generated.mbti`
   - Pure MoonBit sources (using `moonbitlang/x@0.5.9` `moonbitlang/x/crypto` SHA-256 over `@utf8.encode`): `hash.mbt`, `ids.mbt`, `lexer.mbt`, `canonical_interface.mbt`, `canonical_body.mbt`, `closure.mbt`, `identity_test.mbt`, `m1_corpus_test.mbt`
   - Executable CLI: `libs/identity/cli/{moon.pkg,main.mbt}` (`toolchain-digest`, `pkg-interface-digest`, `body-digest`, `verify-corpus`)
   - M1 Mutation Corpus: `libs/identity/corpus/m1_mutation_corpus.json` (34 mutation cases)
   - Capabilities: All 9 Sec 5 identifiers (`LogicalDefId`, `InterfaceDigest`, `BodyDigest`, `ClosureDigest`, `ToolchainDigest`, `RevisionId`, `EvidenceId`, `ContextPackId`, `ManifestDigest`), `SymbolHandle`, `LogicalIdRegistry` (carries `LogicalDefId` across recorded `Rename`, allocates fresh id on unlinked raw replace), `InterfaceDigest` canonicalizer (with package trait coherence set), scope-aware alpha-normalizing `BodyDigest` canonicalizer (ignoring whitespace/comments/positions/local-var names while preserving nominal types, struct fields, labeled arguments, imported def versions, foreign names, external JSON/protocol keys, build target, feature flags, and post-expansion derives), and Sec 5 invalidation classifier (`classify_change`, `compute_invalidation_plan`).

## Verification Commands & Results

All builds and test runs executed under `systemd-run --user --scope -p MemoryMax=12G -p MemorySwapMax=2G` with `LC_ALL=C TZ=UTC` and `PATH="$HOME/.moon/bin:$PATH"`.

| Suite / Command | Result | Details |
|---|---|---|
| `make -C libs/syntax/bridge -j4` | PASS | 0 warnings (`-Wall -Wextra`), links `tree_sitter_moonbit` + `tree_sitter_moonbit_mbtp` |
| `python3 libs/syntax/bridge/test_bridge.py` | PASS | 11/11 checks (`.mbt`, `.mbti`, `moon.pkg`, `.mbtp`, stdin/errors, 5 real `tools/vendor/parser` files, byte-identical determinism) |
| `mbt-ts-bridge` stress test on `tools/vendor/parser` | PASS | 280 real MoonBit files scanned: 276 clean, 11,389 declarations extracted, 4 known upstream grammar-lag files cleanly diagnosed with error spans |
| `libs/syntax`: `moon check --frozen --deny-warn` | PASS | 0 errors, 0 warnings |
| `libs/syntax`: `moon test --frozen --target wasm\|js\|native` | PASS | 6/6 on `wasm`, 6/6 on `js`, 6/6 on `native` |
| `libs/syntax`: `moon info --frozen` | PASS | Generated `libs/syntax/pkg.generated.mbti` |
| `libs/identity`: `moon check --frozen --deny-warn` | PASS | 0 errors, 0 warnings |
| `libs/identity`: `moon test --frozen --target wasm\|js\|native` | PASS | 11/11 on `wasm`, 11/11 on `js`, 11/11 on `native` |
| `libs/identity`: `moon info --frozen` | PASS | Generated `libs/identity/pkg.generated.mbti` |
| `python3 libs/syntax/bridge/verify_m1_e2e.py` | PASS | Full M1 Acceptance Gate + real `beta-app/ledgerflow` E2E: |
| ↳ `toolchain.lock` cross-check (MoonBit vs Python `hashlib`) | PASS | Exact match: `tc:sha256:4c7b95c28c3b9dfe5e652470d93a2200485d2b70b56f278c61e6af34ea66fdeb` |
| ↳ `libs/identity/cli` on `corpus/m1_mutation_corpus.json` | PASS | **34/34 `M1_GATE_PASS`**: 18/18 body edits keep `InterfaceDigest` identical (6/6 cosmetic+alpha keep `BodyDigest` identical; 12/12 logic/nominal/env edits change `BodyDigest`); 16/16 signature/visibility/type/derive/trait-impl edits change `InterfaceDigest` |
| ↳ `mbt-ts-bridge` on `beta-app/ledgerflow` | PASS | 26/26 files (`.mbt`, `.mbti`, `moon.pkg`), 144 declarations, 0 parse errors |
| ↳ Live `beta-app/ledgerflow` mutations (`moon info --frozen` + bridge + `identity/cli`) | PASS | 4/4 live mutations verified (cosmetic/comment: `.mbti`/`InterfaceDigest`/`BodyDigest` identical; body logic: `.mbti`/`InterfaceDigest` identical, `BodyDigest` changed; trait impl added & public API added: `.mbti` & `InterfaceDigest` changed) |

## Disk Hygiene

- Cleaned `/mnt/ai-scratch/mbt-work/syntax-identity` (168 KiB) and intermediate C object files `libs/syntax/bridge/build/` (~2.0 MiB); total freed: ~2.2 MiB.
- Final footprint: `libs/syntax` 12 MiB, `libs/identity` 25 MiB, `shards/syntax-identity` 12 KiB.

## Open Risks & Notes

- **Tree-sitter grammar lag (Architecture Sec 4)**: Pinning `tools/vendor/tree-sitter-moonbit` (`dd8c9eb`, 2026-11-18) cleanly parses 276/280 files in `tools/vendor/parser` and 26/26 files in `beta-app/ledgerflow`; 4 internal files in `moonbitlang/parser/fmt/internal/comment/` trigger grammar errors, which `mbt-ts-bridge` reports explicitly via `has_error: true` + `errors[]` rather than silently succeeding.
- **Alpha-normalizer scope**: The pure MoonBit body canonicalizer handles positional params, `let`/`let mut` patterns (with deferred binding so `let x = x + 1` stays sound), `for` loops, `match`/`catch` arms, closures/arrows, nested blocks, struct field keys, struct punning, and labeled argument punning (`f(x~)` vs `f(x=y)`). Derived/macro expansions are passed via `BodyContext.expanded_derives` (post-expansion hashing per Sec 5).
- **Pure MoonBit `apply_anchor_replacement`**: Operates on UTF-16 code unit indices in MoonBit `String` matching UTF-8 byte offsets for ASCII source files; for multi-byte UTF-8 files edited via C `tree-sitter` byte offsets, callers should splice on UTF-8 `Bytes` (as demonstrated in `verify_m1_e2e.py`).
