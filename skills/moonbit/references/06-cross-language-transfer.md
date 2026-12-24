# Transferable Best Practices from Similar Languages

MoonBit occupies a distinct intersection: **OCaml's algebraic data types and `.mli`/`.mbti` module discipline**, **Rust's trait-driven safety and strict compiler hygiene**, **Gleam's multi-target simplicity**, **Zig's explicit FFI and low-allocation hot-path pragmatism**, and **Elm/Roc's pure-core, effectful-shell architecture**. This reference distills what to adopt in MoonBit and what not to copy blindly.

---

## 1. Cross-Language Transfer Matrix

| Donor Language | Proven Principle | Direct MoonBit 1.0 RC3 Realization |
|---|---|---|
| **Rust** | Make illegal states unrepresentable; parse, do not validate | Abstract `struct` (omitted `pub` and `priv`, avoiding `W0102`) + smart constructors; tuple newtypes `struct UserId(Int32)`; typed `suberror` taxonomies; `--deny-warn` |
| **OCaml** | Interface-first design and exhaustive algebraic modeling | Inspect `pkg.generated.mbti` (hand-author `pkg.mbti` only for virtual packages); plain abstract `struct`/`enum` types; exhaustive `match` on domain `enum`s without `_` catch-alls |
| **Gleam** | Multi-target purity and flat pipe-first data flow | Target-agnostic pure core compiled across `wasm-gc`/`js`/`native`/`wasm`; `\|>` pipelines; zero `null`, `Option[T]` for absence; small focused packages |
| **Zig** | Explicit allocation/FFI boundaries and deterministic builds | Preallocated `FixedArray` / `@buffer.Buffer` scratch workspaces in hot paths; `#borrow`/`#owned` C-FFI contracts; `--frozen` offline builds; zero hidden global state |
| **Elm / Roc** | Pure reducer core + injected effect ports (platform/app split) | Pure state-machine modules tested deterministically with injected service closures (like `ValidationServices` and `Jenevelle` ports); coarse-grained FFI commands |

---

## 2. Ten Architecture Patterns to Adopt in MoonBit

1. **Design from the `.mbti` outward (OCaml):** Inspect `pkg.generated.mbti` first, edit declarations in `.mbt` source files, regenerate with `moon info --frozen`, and review the diff (reserve hand-authored `pkg.mbti` for virtual packages). Expose minimal abstract types (plain `struct`, omitting `pub` and field `priv` to satisfy `W0102`) and smart constructors (`pub fn Foo::new(...) -> Foo raise FooError`, or `Result[Foo, FooError]` only when success and failure must travel as value data).
2. **Separate domains with newtypes (Rust):** Wrap distinct integer/string domains (`BlockId`, `ChunkCoord`, `LogicalDefId`, `FpSecp256k1` vs. `FnSecp256k1`) in tuple structs or opaque structs so the compiler rejects cross-domain mix-ups at compile time.
3. **Never silence exhaustiveness with wildcards on domain enums (OCaml/Rust):** Match every enum case explicitly so future protocol or state additions surface every call site that must handle them.
4. **Use sealed traits by default (Rust -> native in MoonBit):** Trait visibility `pub trait` is sealed automatically. Reach for `pub(open) trait` only when external packages genuinely must implement the trait.
5. **Keep core logic pure, synchronous, and target-portable (Gleam/Elm/Roc):** Isolate filesystem, network, SQLite, DOM, and `core/async` behind small adapter packages or injected service records so core packages run identically under `--target wasm-gc`, `js`, `wasm`, and `native` and stay provable with `moon prove`.
6. **Use `guard ... else` for flat validation (Swift/Gleam/MoonBit):** Validate preconditions at function entry with `guard` early returns rather than deeply nested `if`/`match` pyramids.
7. **Distinguish zero-copy views from allocating conversions (Rust):** Name zero-copy slices `as_view` / `ArrayView` / `BytesView` / `StringView`, and allocating copies `to_bytes` / `to_owned`.
8. **Use virtual packages for module-level injection (OCaml/Roc):** When swapping an entire backend (for example host OS vs. deterministic simulator), declare a `virtual` package with a hand-authored `pkg.mbti` contract and override it per target or consumer instead of passing 20 closures everywhere.
9. **Reuse flat scratch buffers in hot loops (Zig):** Reuse `FixedArray` and `@buffer.Buffer` across iterations in parsers, meshers, and cryptographic kernels; keep object graphs index-backed and acyclic for predictable RC and GC latency, and verify allocation counts with benchmarks.
10. **Enforce strict warnings as errors from day one (Rust `clippy -D warnings`):** Run `moon check --frozen --deny-warn` and `moon test --frozen --deny-warn` on every change.

---

## 3. What NOT to Blindly Copy from Neighbor Languages

| Source Language | Pattern to Avoid in MoonBit | Why It Hurts | Idiomatic MoonBit Alternative |
|---|---|---|---|
| **Rust** | Defensive `.clone()`, `Rc`/`RefCell` gymnastics, or arena indexing solely for borrow-checker appeasement | MoonBit manages sharing via GC/RC; immutable structs, `Bytes`, and `String` share cheaply | Share immutable values directly; use index arenas only to prevent reference cycles or improve cache locality |
| **Rust** | `private::Sealed` supertraits and 4-way `Into`/`AsRef`/`Borrow` conversion traits | `pub trait` is already sealed; no move/borrow split demands multiple conversion traits | Use `pub trait` vs. `pub(open) trait`; keep `as_*` (view) vs. `to_*` (owned) minimal |
| **Rust** | Returning `Result[T, E]` + manual plumbing on every internal helper | Duplicates checked `raise` with extra wrapper noise on deep stacks | Use `-> T raise E` (and `raise?` for sync HOFs); convert to `Result` at boundaries via `Ok(x) catch { e => Err(e) }` |
| **Rust** | Heavy macro / codegen frameworks | MoonBit intentionally omits complex macros to preserve fast incremental builds and legible `.mbti` files | Use plain functions, generics, `#derive(...)`, and explicit data types |
| **OCaml** | Deep functor towers and first-class module encodings | MoonBit has no functors; simulating them produces rigid boilerplate | Use traits (`[T : Trait]` / `&Trait`) or virtual packages (`pkg.mbti` + `overrides`) |
| **OCaml** | Singly-linked `List[T]` in hot data paths | Pointer chasing hurts `native` cache locality and inflates `wasm-gc` allocation counts | Use `Array[T]`, `FixedArray[T]`, `Bytes`, and zero-copy views |
| **OCaml** | Unchecked exceptions for routine misses (`Not_found`) | Obscures control flow and breaks callers silently | Return `Option[T]` for misses and checked `raise SubError` for failure paths |
| **JavaScript / TypeScript** | Stringly-typed tags, sentinel `""`/`-1`, shotgun runtime checks, and 1:1 chatty FFI wrappers | Throws away exhaustiveness and destroys Wasm-GC throughput via call overhead | Parse once at the boundary into ADTs; batch FFI calls through typed arrays |
| **Go** | `(val, err)` tuples, zero-value half-initialized structs, and `Any` dynamic typing | Violates type-driven invariants and bypasses static exhaustiveness | Use smart constructors on abstract `struct` types, checked `raise`, and explicit generics |
