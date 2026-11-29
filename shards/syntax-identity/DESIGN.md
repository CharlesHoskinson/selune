# Syntax Adapter (`libs/syntax`) & Content-Addressed Identity (`libs/identity`) Design

## 1. Module Contracts

- **`libs/syntax`** (`hoskinson/agentic_syntax`)
  - Pure MoonBit library + compiled C `tree-sitter` bridge (`libs/syntax/bridge/mbt-ts-bridge`) linked directly against system `libtree-sitter` and the pinned `tools/vendor/tree-sitter-moonbit` C grammars (`tree_sitter_moonbit` for `.mbt`/`.mbti`/`moon.pkg`, and `tree_sitter_moonbit_mbtp` for `.mbtp`).
  - Extracts structured declarations, source spans (`start_byte`, `end_byte`, `start_row`, `start_col`, `end_row`, `end_col`), imports (including `for "test"` / `"wbtest"` and aliases), `derive(...)` / `#derive(...)` / `#attribute` markers, foreign linkages/exports (`extern "..."`, `links` exports in `moon.pkg`, `#external`), `.mbtp` predicates/logic functions/lemmas, and edit target anchors (`decl_anchor`, `name_anchor`, `signature_anchor`, `body_anchor`).
  - Also includes a pure MoonBit structural parser & JSON codec for bridge outputs so downstream MoonBit libraries (`libs/facts`, `libs/edit`, `libs/policy`, `libs/context`) can consume syntax facts both in-process and via the pinned `tree-sitter` bridge.

- **`libs/identity`** (`hoskinson/agentic_identity`)
  - Pure MoonBit library using `moonbitlang/x/crypto` SHA-256 over UTF-8 bytes (verified identical to FIPS 180-4 / `sha256sum` across native, wasm-gc, and js targets).
  - Implements every Sec 5 / `CONTRACTS.md` identifier:
    - `LogicalDefId`: `"def:<pkg>/<kind>/<stable-id>"` (with `LogicalIdRegistry` tracking rename continuity)
    - `InterfaceDigest`: `"if:sha256:<hex>"`
    - `BodyDigest`: `"body:sha256:<hex>"`
    - `ClosureDigest`: `"cl:sha256:<hex>"`
    - `ToolchainDigest`: `"tc:sha256:<hex>"`
    - `RevisionId`: `"rev:<git-sha>"`
    - `EvidenceId`: `"ev:sha256:<hex>"`
    - `ContextPackId`: `"ctx:sha256:<hex>"`
    - `ManifestDigest`: `"man:sha256:<hex>"`
    - `SymbolHandle`: `{ logical: LogicalDefId, interface: InterfaceDigest, body: BodyDigest }`

## 2. `InterfaceDigest` Canonicalization (`mbt-interface/1`)

Domain-separated UTF-8 payload prefixed with `"mbt-interface/1\n"`:

1. **Definition-level `.mbti` entry canonicalization**:
   - Strip all comments (`//`, `///`, `///|`, `/* ... */`).
   - Normalize whitespace: collapse runs of spaces/tabs/newlines into single spaces around tokens; remove insignificant spaces adjacent to punctuation `( ) [ ] { } , ; : . ::` while preserving token separation between adjacent identifiers/keywords and around operators (`->`, `=>`, `=`, `+`, `~`, `?`).
   - Canonicalize attributes (`#...`) and `derive(...)` items in sorted lexicographic order (preserving arguments verbatim).
   - Preserve exact visibility (`priv`, `pub`, `pub(readonly)`, `pub(all)`, `pub(open)`), async/error modifiers (`async`, `raise`, `raise Err`, `noraise`), type parameters and constraints, labeled parameter names (`x~`, `x?`), parameter types, return types, struct fields (including field visibility & `mut`), enum constructors/payloads, trait super-traits and methods.
   - Positional parameter names in `.mbt` signatures (unlabeled `fn f(x : Int)`) are erased in `.mbti` (`fn f(Int)`) and stripped during interface canonicalization so renaming positional parameter `x` -> `y` NEVER alters `InterfaceDigest`. Labeled parameter names (`x~ : Int`, `x? : Int`) ARE part of the public calling convention and are strictly preserved.
2. **Package trait coherence set**:
   - Per Architecture Sec 5 (*"Trait coherence. Adding an implementation can change the meaning of untouched code, so the set of implementations belongs in the package's interface digest."*):
   - Every `impl` declaration in the package is canonicalized, deduplicated, and sorted lexicographically into `trait_coherence_set`.
   - `compute_interface_digest(def_sig, trait_coherence_set)` binds both the canonical definition surface and the sorted package `trait_coherence_set`, so adding or removing any trait implementation in a package changes `InterfaceDigest` and forces dependent rechecks.
   - `compute_package_interface_digest(mbti_text)` canonicalizes the entire `.mbti` package surface (package name, sorted imports, sorted declarations, sorted `impl` coherence set).

## 3. `BodyDigest` Canonicalization (`mbt-body/1`)

Domain-separated UTF-8 payload prefixed with `"mbt-body/1\n"`:

1. **Structured Metadata Envelope (explicitly preserved, sorted)**:
   - `kind`: definition kind (`fn`, `method`, `impl`, `const`, `val`, `struct`, `enum`, `test`, `predicate`, etc.)
   - `nominal_types`: sorted list of nominal type names / owner receiver types referenced
   - `imported_versions`: sorted `(qualified_name=digest)` entries binding exact imported definition versions
   - `foreign_names`: sorted external linkage / export symbol names (`extern "c" ... = "sym"`, `#external`, `links` exports)
   - `external_keys`: sorted explicit JSON/protocol keys (and string literals inside body are also preserved verbatim)
   - `build_target`: target identifier (e.g., `"native"`, `"wasm-gc"`, `"wasm"`, `"js"`)
   - `feature_flags`: sorted active feature flags
   - `expanded_derives`: canonical post-expansion representation of derived/macro code (Sec 5: hash derives & macros after expansion)
2. **Alpha-Normalizing Body Token Canonicalizer**:
   - Lexes MoonBit body source, completely discarding whitespace, comments (`//`, `///`, `/* ... */`), and source positions (line/col/byte offsets).
   - Preserves ALL literals (strings, bytes, chars, numbers, multiline strings), operators, keywords, uppercase nominal type/constructor names, qualified names (`@pkg.sym`, `Type::method`), member accesses (`.field`, `.method`), struct field keys (`field : expr`), and labeled call arguments (`label=expr`, `label~`).
   - Maintains a lexical scope stack (`Array[Map[String, String]]`) assigning deterministic canonical names `$v0`, `$v1`, `$v2`, ... in first-binding order:
     - Positional function parameters (binding names normalized; labeled param `label~` emits external label token `label~` bound to `$vN`, and `label~ as local` emits `label~` bound to `$vN`).
     - `let [mut] <pat> = ...` (supports tuple, array, constructor, and struct patterns; struct pun `{ x }` expands to `{ x : $vN }` so nominal field key `x` is preserved while local variable is alpha-normalized!).
     - `for <var> = ...`, `for <var> in ...`, `for <k>, <v> in ...`.
     - `match` arm patterns (constructor payload binders, variable patterns, `as` binders; respects arm-local scope).
     - `catch { err => ... }` error binders.
     - Closure / arrow function parameters (`fn(a, b) { ... }`, `x => ...`, `(a, b) => ...`).
     - Nested blocks `{ ... }` push/pop lexical scopes cleanly, handling variable shadowing without leaking inner bindings.
     - Unbound lowercase identifiers (package-level functions, globals, recursive calls) are NOT renamed, preserving call targets!

## 4. `ClosureDigest` & Invalidation Classifier

- `ClosureDigest` (`"cl:sha256:<hex>"`): SHA-256 of `"mbt-closure/1\n"` + subject `(logical, interface, body)` + sorted unique transitive dependencies `(dep_logical, dep_interface, dep_body)`.
- **Invalidation Rule (Sec 5)**:
  - `InterfaceDigest` unchanged & `BodyDigest` unchanged -> `Unchanged` (recheck nothing, rerun nothing).
  - `InterfaceDigest` unchanged & `BodyDigest` changed -> `BodyOnly` (do NOT recheck dependents; DO rerun tests/proofs whose closure contains the definition).
  - `InterfaceDigest` changed (or package trait coherence set changed) -> `InterfaceChanged` (recheck all direct and transitive dependents AND rerun tests/proofs in closure).
