# Multi-Target Compilation, Perceus Non-Atomic RC, FFI, and Performance

Verified against `moonc v1.0.0-rc3+59b6157b9`, `${MOON_HOME:-$HOME/.moon}/include/moonbit.h`, and Selûne's native/Wasm production libraries.

---

## 1. Backend Comparison Matrix

| Backend (`--target`) | Memory Management | 64-Bit Integer Speed | FFI Surface | Ideal Role |
|---|---|---|---|---|
| **`native`** (C backend) | Non-atomic Perceus RC + cycle collector | Native 64-bit hardware | `extern "c"`, static `.a` via `foreign_library` | CLIs, servers, SQLite/OS services, native crypto |
| **`wasm-gc`** | Host Wasm-GC tracing collector | Native Wasm `i64` | `extern "js"`, `wasm:js-string` builtins | Browser apps, web runtimes, voxel/WebGL2 engines |
| **`wasm`** (linear memory) | Non-atomic RC inside linear heap | Native Wasm `i64` | `extern "wasm"` inline WAT, fixed linear memory | Deterministic sandboxes, zero-GC linear-memory crypto |
| **`js`** | Host JS tracing collector | Emulated 32-bit pairs (much slower on `Int64`/`UInt64`) | `extern "js"`, zero-copy `Float32Array`/`Uint8Array` | Thin browser shims, Node.js tooling |
| **`llvm`** (experimental) | Non-atomic RC | Native LLVM IR | **No FFI support** | Experimental pure-compute benchmarking only |

**Portability rule:** Gate platform-specific files via `#cfg(target="native")` imports and `options(targets: { ... })` in `moon.pkg`. Run `moon test --frozen --deny-warn --target <t>` across every supported target.

---

## 2. Native Non-Atomic RC (`moonbit.h`) and Multicore Safety

Inspecting `~/.moon/include/moonbit.h` establishes the exact native object header (`struct moonbit_object`):
- Field `int32_t rc`: **plain non-atomic 32-bit word** (bits `0..1` block kind: `REGULAR`, `REF_ARRAY`, `VAL_ARRAY`, `REF_VALTYPE_ARRAY`; bits `2..3` cycle status; bit `4` possible-root flag; bits `5..31` signed 27-bit count; `-1` = immortal/static).
- Field `uint32_t meta`: layout class/index/tag for structs, length for arrays, byte size for external objects.

**Non-negotiable native concurrency rules:**
1. **Never spawn C `pthreads` that touch MoonBit-managed heap objects.** Non-atomic `moonbit_incref` / `moonbit_decref` calls race and corrupt memory.
2. **Never use raw `fork()` without `exec`** in processes holding secrets or live arenas (risks duplicating guarded pages into child address spaces).
3. **Use `posix_spawn` + `exec` helper workers over pipes** for multicore native execution (as in `libs/silverfire_mt/`), with verify-only worker binaries checked by `nm` to hold zero secret symbols and pinned by binary SHA-256.
4. **Keep object graphs acyclic:** Use index-backed flat `Array` / `FixedArray` arenas for cyclic graphs so both RC (`native`/`wasm`) and tracing GC (`wasm-gc`/`js`) avoid leaks and pause spikes.

---

## 3. C FFI Best Practices and Ownership Contracts (`native` Backend)

- **ABI surface and representation check:**
  - Supported scalar parameters (`Bool`, `Int32`, constant `enum`, `UInt32`, `Int64`, `UInt64`, `Float`, `Double`) follow the scalar C ABI.
  - Before claiming an exact C layout for managed buffers (`FixedArray[Byte]`, `Bytes`, `FixedArray[T]`, `Ref[T]`), verify the generated C declaration and pinned `~/.moon/include/moonbit.h`.
  - Unmanaged opaque handle (`#external type Handle`) passes a raw pointer outside MoonBit RC; document its explicit allocation, ownership, and destruction function separately.
  - Managed external objects (`moonbit_make_external_object(finalize, payload_size)`) take a finalizer with signature `void finalize(void *self)` (`moonbit.h:231-237`).
  - Function pointer (`FuncRef[T]`) requires a closed, non-capturing function (capturing closures fail `E4151`). When a C callback needs state, thread context through an explicit C callback parameter or adapter with a separately defined lifetime.
- **Unstable types (never pass across `extern "c"`):** payload `struct`, payload `enum`, and resizable `Array[T]`.
- **Managed object ownership contract (`W0055`):** Document and annotate ownership explicitly on every pointer-type parameter crossing `extern "c"` (omitting `#borrow` or `#owned` emits `W0055` `unannotated_ffi` under `--deny-warn`):
  - Attribute `#borrow(p1, p2)` permits read/use only during the C call; retaining a borrowed managed pointer beyond the call requires an explicit retain, release, and thread-safety design (never retain across threads).
  - Attribute `#owned(p1)` transfers ownership to the C callee, which must perform a matching `moonbit_decref` or onward transfer on every normal and error exit path.
- **Static foreign libraries:** Setting `pkgtype(kind: "foreign_library")` with `#export_name("my_sym")` builds a static archive `.a` on `native`. The C host must invoke `moonbit_init()` before calling any exported symbol.
- **Secret memory hygiene (C stubs):** Allocate secret arenas via page-aligned `mmap` with `PROT_NONE` guard pages, `mlock`, `MADV_DONTFORK`, `MADV_DONTDUMP`, and zeroize with `explicit_bzero` plus volatile readback. Verify page locking and its failure handling in the allocator directly, and keep guarded secret scratch in the workspace struct rather than on the C stack (`WD-ARENA-001` checks specific guarded C functions).

---

## 4. JS and Wasm-GC FFI Best Practices

- Keep the JS/Wasm-GC boundary **coarse-grained**: batch mesh vertices, instance transforms, and pixel atlases into `Float32Array` / `Uint8Array` buffers instead of per-entity FFI calls or `JSON.parse`.
- Wrap foreign JS handles in opaque `#external type` wrappers with explicit generation/lifetime guards (do not leak raw DOM objects into pure application logic).
- Use `wasm:js-string` builtins on `wasm-gc` where available and validate ABI version constants at startup.

---

## 5. Hot Loops, Constant-Time Codegen, and Linear-Memory Wasm

1. **Workspace reuse in hot loops:** Reusing preallocated `FixedArray[UInt64]` / `FixedArray[Float]` buffers encapsulated inside an abstract `struct` (omitting `pub` and field `priv`, such as `struct Fe9Secp256k1`, avoiding `W0102`) can reduce heap allocation churn while keeping raw fixed-array layouts private. An opaque wrapper constrains caller visibility, not the allocation behavior of the entire call; measure allocations under the target build before claiming zero allocations.
2. **Constant-time C codegen:** Unrolling fixed-round loops that switch on round index (`match i { ... }`) can eliminate a specific jump-table lowering (`jmp *%rdx`) on x86-64 GCC. Never claim constant-time execution from source structure alone; inspect the linked assembly/LLVM IR, run timing/negative-control checks across supported compiler and target combinations, and keep Warden's static checks (`WD-CAG-006`) green.
3. **Linear-memory Wasm layout (`supported_targets = "wasm"`):**
   - Linear-memory Wasm is a layout and lifetime choice (either module-defined fixed pages via `"memory-limits": { "min": 64, "max": 64 }` or host-supplied imported memory as in `libs/crypto_wasm_signer/wasm_export/moon.pkg`).
   - Enforce a host-side memory access policy, verify actual linked memory limits and secret region boundaries, and verify deterministic wipe coverage (`memory.fill` + readback) on both success and failure paths.
   - Excluding a file via `options(targets: { "secret.mbt": ["wasm", "native"] })` omits it from excluded targets at compile time. When the public API promises a typed denial (such as `Err(ForbiddenCapability)`) on excluded targets (`wasm-gc`, `js`), supply a separate target-gated stub file for those targets and test it.
