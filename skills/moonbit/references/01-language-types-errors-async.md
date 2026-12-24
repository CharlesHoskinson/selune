# MoonBit 1.0 RC3 Language, Type System, Errors, Stdlib, and Async

Authoritative reference for MoonBit 1.0 RC3 (`moonc v1.0.0-rc3+59b6157b9`) syntax, type modeling, traits, checked errors, stdlib idioms, and async rules.

---

## 1. Pre-1.0 to 1.0 RC3 Syntax and Migration Table

Always emit the canonical 1.0 RC3 form. Entries below distinguish forms that are removed or rejected from forms that are deprecated or still supported.

| Legacy / Alternative Form | MoonBit 1.0 RC3 Preferred Form | Live Compiler Status (`v1.0.0-rc3`) |
|---|---|---|
| `type UserId Int` | `struct UserId(Int32)` (access via `.0`) | Removed (`E3002`); tuple structs replace newtypes |
| `typealias Array[X] as Vec[X]` | `type Vec[X] = Array[X]` or `pub using @p { type T }` | Removed; use `type` aliases or `using` |
| `fnalias @p.f as g` / `traitalias` | `using @p { f, trait T }` (local) / `pub using` (re-export) or `#alias(g)` | Removed; use `using` / `pub using` / `#alias` |
| `Int` / `UInt` | `Int32` / `UInt32` (`Int`/`UInt` remain aliases) | Supported; `.mbti` prints `Int32` / `UInt32` |
| `struct S { ... } derive(Show, Eq)` | `#derive(Debug, Eq)` *above* the declaration | Deprecated (`W0027`; `derive(Show)` deprecated) |
| Implicit `x.trait_method()` | `pub extend T with Trait::{m}` or `Trait::m(x)` | Rejected (`E4015` missing method on receiver) |
| `trait I { f(Self) -> Unit }` | `trait I { fn f(Self) -> Unit }` | Supported; prefer explicit `fn` inside traits and `impl ... with fn` |
| `fn foo[T](x : T)` | `fn[T] foo(x : T)` | Preferred placement puts type parameters after `fn` |
| `struct S { ...; fn new(..) -> S }` | `fn S::new(..) -> S` outside `struct` | Removed inline struct methods |
| `extenum E { A }` | `pub extenum E` + `pub(all) extenum E += { A }` | Split declaration and extension |
| `suberror Err String` | `suberror Err { Err(String) }` | Constructor block required |
| `try? expr` | `Ok(expr) catch { e => Err(e) }` (boundary pattern) | Removed (`E3002`); note `W0078` on public `Result[_, Error]` returns |
| `guard x is Some(v)` (no `else`) | `guard x is Some(v) else { ... }` or `guard! x is Some(v)` | Warning `W0087` (promoted to error under `--deny-warn`) |
| `loop v { ... }` | `for x = v { match x { ... } }` | Functional `for` replaces `loop` |
| `for { ... }` | `for ;; { ... }` or `while true { ... }` | Rejected (`E4118` / `E3002`, even without `--deny-warn`) |
| `for ... { } else { val }` | `for ... { } nobreak { val }` | Loop `nobreak` replaces `else` |
| `0..=10` | `0..<=10` | Both supported; prefer explicit `0..<=10` |
| `[u4(4), ..]` | `[u4be(4), ..]` / `[u32le(n), ..]` | Explicit endianness required |
| Untyped `let _ = {}` / `{ val: 1 }` | `Map([])` / `Ref::{ val: 1 }` | Untyped `{}` triggers `W0082`; typed map `{}` compiles, but prefer `Map([])` |
| `([1, ..xs] : Iter[_])` | `[| 1, ..xs |]` | Explicit iterator literal syntax |
| `f(a, _, b)` / `let g = Some` | `x => f(a, x, b)` / `x => Some(x)` | Arrow lambdas replace placeholder sugar |
| Mutual local `fn f() { g() }; fn g() { f() }` | `letrec f = () => g() and g = () => f()` | Explicit `letrec ... and ...` |
| `fn(x) { might_raise(x) }` | `x => might_raise(x)` or `fn(x) raise { ... }` | Deprecated (`W0027` warning on anonymous `fn` effect inference) |
| `pub struct S { priv f : T }` (all fields `priv`) | `struct S { f : T }` (plain abstract `struct`) | Warning `W0102` (`pub_struct_all_private`, error under `--deny-warn`) |
| `pub extend T with Compare::{op_lt, op_le, op_ge, op_gt}` | `pub extend T with Compare::{lt, le, ge, gt}` | Deprecated comparison method names (error under `--deny-warn`) |

---

## 2. Program Structure, Types, and Visibility

- **Top-level block separators:** Separate every top-level declaration (`fn`, `struct`, `enum`, `trait`, `impl`, `let`, `const`, `test`) with `///|`. Place doc comments (`///`) immediately after `///|`.
- **Keyword and reserved-name status:** Identifier `readonly` is rejected as a keyword parse error (`E3002`). Identifier `sealed` emits reserved-keyword warning `W0035` (which fails `--deny-warn`). Avoid both as identifiers.
- **Visibility tiers (4-level type visibility in RC3):**
  - Modifier `priv`: strictly package-private (invisible outside the package).
  - Omitted modifier on `struct`/`enum`/`trait`: **abstract** externally (other packages can name the type and call `pub fn` methods, while fields and constructors stay hidden; default choice for opaque handles and invariants).
  - Modifier `pub` on `struct`/`enum`: **read-only** externally (use when callers should read at least one field; marking every field `priv` inside `pub struct` emits `W0102` `pub_struct_all_private`).
  - Modifier `pub` on `trait`: **sealed** externally (downstream packages can call methods but cannot write `impl`).
  - Modifier `pub(all)` on `struct`/`enum`: full external read and construction (for pure DTOs and pattern-matched domain enums).
  - Modifier `pub(open)` on `trait`: external packages may implement the trait (respecting orphan coherence rules).
- **Labeled and optional arguments:**
  - Labeled parameter: `label~ : Type`.
  - Optional with default: `limit? : Int32 = 64`.
  - Optional without default: `tag? : String` (bound as `String?` inside the body).
- **Exhaustive pattern matching:** Match all domain enum cases explicitly instead of adding `_ => ...`, so adding a variant produces compiler errors at every unhandled site. Use array (`[a, ..rest, z]`), bytes (`[u32be(hdr), ..body]`), struct (`{ field, .. }`), and `is` patterns.

---

## 3. Traits, Methods, and `#derive`

```moonbit
///|
#derive(Debug, Eq, Compare, Hash)
pub(all) enum Verdict {
  Passed
  Failed(reason~ : String)
}

///|
pub(open) trait Digestable {
  fn digest_bytes(Self) -> Bytes
}

///|
pub impl Digestable for Verdict with fn digest_bytes(self) {
  match self {
    Passed => @utf8.encode("passed")
    Failed(reason~) => @utf8.encode("failed:" + reason)
  }
}

///|
pub extend Verdict with Digestable::{digest_bytes}
```

- Place `#derive(...)` before the type declaration. Avoid `#derive(Debug)` on secret cryptographic scalar/key structs (`WD-API-001`).
- Use `debug_inspect(val, content=...)` and prelude `json_inspect(val, content=...)` (never `@json.inspect`).
- Keep operator traits clean (`Add`, `Sub`, `Mul`, `Eq`, `Compare`, `Hash`) and expose trait methods on concrete types via `pub extend T with Trait::{m}` when dot-call ergonomics are desired.

---

## 4. Checked Errors, `defer`, `errdefer`, and `async`

- **Typed errors:** Declare `suberror ParseError { UnexpectedToken(pos~ : Int32, msg~ : String) }`.
- **Error signatures:** Annotate fallible functions with `-> T raise ParseError` (or `raise` for open `Error`, `raise?` for error-polymorphic higher-order functions, `noraise` to prove non-throwing).
- **Propagation and boundary conversion:** Calling a `raise` function inside another `raise` function propagates automatically without `!` or `?`. Handle errors with `try { ... } catch { ... } noraise { ... }`. Convert to `Result` at boundaries with `Ok(work()) catch { e => Err(e) }`, noting that public APIs returning `Result[T, Error]` trigger `W0078` (prefer `-> T raise SpecificError` or a concrete `Result[T, SpecificError]`).
- **Library discipline:** Never use `try!` or `.unwrap()` in library code; reserve panics for unreachable invariants or expected-panic tests (`test "panic expected panic" { panic() }`).
- **Scoped cleanup:** Use `defer` for unconditional cleanup and `errdefer` for failure-only rollback.
- **Async constraints (`moonbitlang/core/async`):**
  - Opt in via `options("allow-experimental-packages": true)` in `moon.pkg`.
  - Every `async fn` implicitly raises errors; restrict with `noraise` or `nocancel`. There is no `await` keyword.
  - Error **`E4188` (`async_with_error_poly`):** Do not combine `async fn` with `raise?`. Keep pure synchronous logic separate from async adapter layers.
  - Warning **`W0098` (`cancellable_defer`):** Promoted to an error under `--deny-warn`. Wrap any cancellable async cleanup inside `defer`/`errdefer` with `@async.protect_from_cancel(() => cleanup())`.
  - Cleanup caveat for **`TaskGroup::add_defer`:** Registered finalizers run LIFO inside `catch { err => tg.state = Fail(err) }`, which overwrites earlier primary errors or `Cancelled` status. Wrap cleanup explicitly and return a composite `FailureWithCleanup(primary, cleanup_errors)` outcome when failure attribution matters.

---

## 5. Standard Library (`core` and `x`) Idioms and Traps

| Area | Canonical 1.0 RC3 Pattern | Trap to Avoid |
|---|---|---|
| **String encoding** | `@utf8.encode(s)` (`moonbitlang/core/encoding/utf8`) before SHA-256 or UTF-8 wire output | Hashing raw UTF-16 `String` bytes disagrees with `sha256sum` / OpenSSL |
| **Canonical ordering** | Compare the protocol's specified encoding: UTF-16 code-unit comparator for canonical JSON schemes (RFC 8785 / JCS), or explicit `@utf8.encode` byte comparator for UTF-8 formats; test with a vector containing `U+E000` (`"\u{E000}"`) and `U+10000` (`"\u{10000}"`) | `String::compare` is **shortlex** (length-first), and UTF-8 vs. UTF-16 diverge on `U+E000` vs. `U+10000` |
| **String slicing** | `StringView`: `.trim()`, `.to_owned()`, pattern matching | `.trim_space()` and `.to_string()` on views are deprecated/wrong |
| **Collections** | `Array[T]` (general), `FixedArray[T]` (fixed-size/hot paths), `ArrayView`/`BytesView` (zero-copy slicing), `StringBuilder` / `@buffer.Buffer` (concatenation) | `s = s + chunk` in loops ($O(N^2)$ copies); `List[T]` in hot loops |
| **Maps** | `Map([])` for empty maps (insertion-order deterministic iteration) | Untyped `{}` triggers `W0082`; assuming sorted key order |
| **JSON** | Direct constructor matching (`String(s)`, `Number(n, ..)`, `Object(o)`, `Array(a)`, `True`, `False`, `Null`); `@json.parse(raw, reject_duplicate_keys=true)`; `@json.ToJson::to_json(42L).stringify()` yields `"42"` | Deprecated `.as_string()`/`.as_object()`; unqualified `(42L).to_json()` fails `E4015`; `Int64` serializes as a JSON string |
| **Functional pipelines** | `x \|> f \|> g` and cascade `arr..push(a)..push(b)` | Nested unreadable temporary variables |
| **Lazy iteration** | `xs.iter().filter(...).map(...).collect()` (`Iter` / `Iter2`) | Materializing intermediate arrays on every transform step |
