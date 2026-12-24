# MoonBit 1.0 RC3 Manifests, Workspaces, `.mbti` Interfaces, and `moon` CLI

Exact manifest DSL grammar, workspace isolation rules, and build commands verified against `moon 0.1.20261218` and `moonc v1.0.0-rc3+59b6157b9`.

---

## 1. Module Manifest (`moon.mod`)

Use DSL syntax (`moon.mod`), never `moon.mod.json`.

```moonbit
name = "owner/my_module"
version = "0.1.0"
license = "Apache-2.0"
preferred_target = "native"
source = "src"

import {
  "moonbitlang/x@0.5.10",
  "owner/shared_types@0.1.0",
}
```

- Use underscore spelling `preferred_target = "native"`.
- MoonBit 1.0 RC3 has no `moon.lock` file (`.mooncakes/.moon-lock` is an empty advisory download lock). Exact dependency versions pin directly in `moon.mod`; registry checksums live in `~/.moon/registry/index/` and Selûne's `toolchain.lock`.

---

## 2. Per-Consumer Workspaces (`moon.work`)

Inline `path = "..."` dependencies in `moon.mod` are rejected in 1.0 RC3. Resolve local sibling modules via a **per-consumer `moon.work`** inside the consuming module directory:

```moonbit
// libs/my_consumer/moon.work
members = [
  ".",
  "../shared_types",
  "../identity",
]
```

**Why per-consumer, never a shared repo-root `moon.work`:**
- Resolves local sibling `import { "owner/shared_types@0.1.0" }` declarations offline with zero registry lookup.
- Confines build output to `libs/my_consumer/_build/`, preventing parallel worktree cells from colliding on a single root `_build/` lock.

---

## 3. Package Manifest (`moon.pkg`)

```moonbit
supported_targets = "native"
pkgtype(kind: "executable")

import {
  "moonbitlang/core/encoding/utf8",
  "moonbitlang/x/crypto",
  "owner/shared_types/core" @types,
}

#cfg(target="native")
import {
  "owner/my_module/native_ffi",
}

options(
  targets: {
    "proc_native.mbt": [ "native" ],
    "proc_nonnative.mbt": [ "wasm", "wasm-gc", "js" ],
  },
  "native-stub": [ "my_stub.c" ],
  link: {
    "native": {
      "cc-flags": "-O2",
      "cc-link-flags": "-lsqlite3",
    },
  },
)
```

Key rules:
- **Import alias syntax:** Write `"owner/shared_types/core" @types,` and reference symbols as `@types.sym` (do not write an `as` keyword; `moonc` rejects `as` with `E3002`).
- **Target declaration:** The `supported_targets` directive is a top-level statement (`"native"`, `"wasm"`, `"wasm-gc"`, `"js"`, or `"+native+wasm"` combinations), never nested inside `options(...)`.
- **Package kind:** The `pkgtype(kind: ...)` directive replaces `is-main` (rejected under `--deny-warn` in RC3): `"library"`, `"executable"`, or `"foreign_library"` (emits static `.a` on `native` or exported module on `wasm`).
- **Experimental packages:** Enable `moonbitlang/core/async` with `options("allow-experimental-packages": true)`.
- **Virtual packages:** Declare an abstract interface package with `virtual(has_default: false)` and a hand-authored `pkg.mbti`, then bind concrete implementations via `overrides` in consuming manifests.
- **Test-only files:** Inside `pkgtype(kind: "executable")`, `*_test.mbt` and `*_wbtest.mbt` files compile only during `moon test`, not into `moon build` executables.

---

## 4. `.mbti` Interface Files and `moon info`

Running `moon info --frozen` emits `pkg.generated.mbti` with the header `Generated using moon info, DON'T EDIT IT`, listing every exported type, trait, impl, and function signature.

- Inspect `pkg.generated.mbti` first, edit declarations in `.mbt` source files, regenerate with `moon info --frozen`, and review `git diff -- '*.mbti'` for accidental API or ABI changes. Reserve hand-authored `pkg.mbti` files for virtual packages.
- **Selûne staleness scope:** Warden's default `WD-MBTI-001` check scans existing `libs/**/pkg.generated.mbti` files against non-test `.mbt` mtimes (`> 2s` grace); it does not catch a package whose `pkg.generated.mbti` was never generated. The `./bin/selune mbti-refresh` helper scans wider than `libs/` by default (pass `--libs-only` to match `libs/`), refreshes stale tracked interfaces, and only passes `--frozen` when legacy `moon.lock` is present.
- **Missing interface or guaranteed frozen refresh:** Run `moon info --frozen` directly inside the owning module (or pass the package path), then inspect the generated file and signature diff:
  ```bash
  moon info --frozen
  ./bin/selune mbti-refresh --dry-run --libs-only
  ```

---

## 5. Standalone Scripts (`.mbtx`) and Native Executables

Standalone `.mbtx` scripts run via `moonx script.mbtx [args...]` on the **linear-memory Wasm** target with policy-dependent host capabilities. Include `import { ... }` headers only when the script exercises those dependencies (unused external imports trigger dependency sync):

```moonbit
fn main {
  println("Hello from MoonBit")
}
```

When a command needs native OS access, SQLite, or native binaries, build a regular module with `pkgtype(kind: "executable")` and run `moon run --frozen --target native <pkg> -- <args>`.

---

## 6. Essential `moon` CLI Commands and Hygiene

| Task | Command | Notes |
|---|---|---|
| Update registry index | `moon update` | Run once after fresh toolchain install; avoid in offline CI |
| Fast typecheck | `moon check --frozen --deny-warn --diagnostic-limit 1` | Zero codegen; bounds display without hiding exit status |
| Build release native | `moon build --frozen --target native --release --deny-warn [pkg]` | Also supports `--target wasm-gc`, `wasm`, `js` |
| Run executable | `moon run --frozen --target native <pkg> -- <args>` | Passes arguments after `--` |
| Format & migrate syntax | `moon fmt` | Formats `///\|` blocks and migrates deprecated syntax |
| Refresh `.mbti` | `moon info --frozen` | Generates or refreshes `pkg.generated.mbti` hermetic-clean |
| Run targeted test | `moon test --frozen --deny-warn path/to/file_test.mbt [-i <idx> \| -f '<glob>']` | `-f` matches test names, not files; verify `Total tests > 0` |
| Run multi-target tests | `moon test --frozen --deny-warn --target all` | Verifies cross-target parity across enabled backends |
| Update snapshots | `moon test --frozen --deny-warn --update path/to/file_test.mbt` | Always inspect `git diff` afterward |
| Microbenchmarks | `moon bench --frozen --release [-p <pkg>]` | Uses `@bench.T::keep` |
| Coverage | `moon test --frozen --enable-coverage && moon coverage report -f summary` | Compact summary without dumping HTML |
| Clean build dir | `moon clean` | Removes `_build/` inside current module only |

**Target-dir hygiene:** Keep `_build/` inside the module being built. Never duplicate full repository `_build/` trees across worktrees unless seeded via btrfs CoW reflinks (`--golden-build`).
