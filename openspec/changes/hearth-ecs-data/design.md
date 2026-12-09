# Design: hearth-ecs-data

## Package and layering

All requirements land in `libs/hearth` (the Wave 1 package), in sub-packages that mirror the capabilities: `entity`, `component`, `storage`, `bundle`, `world`, `relationship`, `clone`, `template`, `reflect_ecs`, plus `hearth/ptr`, `hearth/platform` and `hearth/utils` for the support crates, and a pre-build generator `hearth/codegen`. Every requirement except those listed under "Bridge gaps" is host-free and runs the same on MoonBit native and wasm-gc.

## MoonBit strategy for Rust features (INVENTORY.md section 2)

These are design answers, not exceptions. The requirement states the behaviour; this table states how MoonBit reaches it.

| Rust feature | Requirements | MoonBit strategy |
| --- | --- | --- |
| F1 derive and proc macros (Component, Bundle, Resource, Event, EntityEvent, Message, QueryData, QueryFilter, SystemParam, ScheduleLabel, SystemSet, AppLabel, FromWorld, FromTemplate, MapEntities, SettingsGroup, Deref, DerefMut, EnumVariantMeta, bevy_main) | HEA-170..HEA-185 | A MoonBit pre-build generator (pattern of `libs/jenevelle/codegen`) reads `///| @component(...)`-style annotations and writes impl files before `moon build`. Attribute grammar mirrors Bevy's attribute names; unknown attributes fail the build (HEA-171). bevy_macro_utils has no runtime counterpart: its helpers (manifest lookup, label derivation, snake-case names) live inside the generator. |
| F3 TypeId and Any | HEA-024, HEA-026, HEA-223, HEA-217, HEA-224 | Each annotated type gets a generated type key (a global `Ref[Int]` counter at first registration) and a generated type name string; `TypeIdMap` keys on that key. Heterogeneous stores hold trait objects (`&ErasedColumn`), downcast through generated accessors. |
| F4 raw pointers, untyped blobs, `unsafe` storage (bevy_ptr, blob_array, thin_array_ptr, Column, UnsafeWorldCell) | HEA-186, HEA-187, HEA-188, HEA-189, HEA-190, HEA-191, HEA-056, HEA-057, HEA-058, HEA-106, HEA-107 | Columns are typed `Array[T]` behind the `&ErasedColumn` trait; an erased reference is a (column, row) pair with generated typed read and write closures; an owning value is a one-shot box that clears itself on read or drop (HEA-188); a moving value tracks moved-out fields in a bit set (HEA-189). Unaligned reads (HEA-191) and aligned vectors (HEA-200) only matter for bytes staged in a Jenevelle arena. `*_unchecked` constructors become checked constructors in debug builds and trusted constructors in release builds; no undefined behaviour exists to port. |
| F5 lifetimes and aliasing | HEA-072, HEA-092, HEA-093, HEA-094, HEA-116, HEA-029 | Aliasing rules become run-time checks on declared access sets (fixed bit sets over component ids) that return the Bevy error kinds; immutable components get no generated mutable accessor. |
| F7 Send, Sync and non-send data | HEA-059, HEA-060, HEA-201, HEA-202, HEA-203, HEA-204, HEA-205, HEA-206, HEA-222 | Non-send values record the id of the inserting thread (a constant on wasm-gc); access from another id is refused. On wasm-gc, sync primitives run on the one MoonBit thread: immediate completions return at once (HEA-232) and other waits suspend the async task and yield to the browser (HEA-233); only cross-thread blocking of the main thread is excepted (EXC-HEA-003, council ruling Q1/EXC-HEA-003). On native, barrier, channel and block_on across OS threads are required (HEA-234..HEA-236) through pthreads in the one C host (council ruling Q2), after the thread and GC probe HEA-237. Locks follow the Bevy no_std fallback and never report poisoned (HEA-227). |
| Drop and RAII | HEA-058, HEA-188, HEA-221, HEA-038 | MoonBit has no destructors: a component may declare an optional drop closure that storage calls exactly once when a value leaves storage without being returned. `OnDrop` becomes a scope function `with_on_drop(cb, body)` that runs `cb` on normal and error exit. |
| Panics and unwinding | HEA-088, HEA-098, HEA-110, HEA-229, HEA-230, HEA-231; EXC-HEA-002 | MoonBit panics end the program (measured, see proposal). Council ruling Q1/EXC-HEA-002 limits the exception to recovery after a fatal panic or trap: scope restoration, cleanup and error propagation are specified for raised MoonBit errors (`raise`). |
| Autoderef specialization (clone behaviour, relationship clone) | HEA-144, HEA-147 | The generator picks the clone behaviour per type (Clone derive present, reflection present, or ignore) at generation time. |
| Tuples of variable arity (variadics_please) | HEA-172, HEA-156, HEA-061 | Generated tuple impls for the arities used, or explicit list bundles. |

## Boundary table: external crates

Versions from the Cargo.toml files of the owned crates under `inputs/bevy-v0.20.1/crates`. Sources are not downloaded; where a requirement relies on the documented behaviour of a crate it says "source not pinned".

| Crate | Version | Used by (owned crate) | Requirements | Port strategy |
| --- | --- | --- | --- | --- |
| bitflags | 2.3 | bevy_ecs archetype flags | HEA-053 | Port in MoonBit (Int bit masks) |
| fixedbitset | 0.5 | bevy_ecs archetype, access sets | HEA-054, HEA-094, HEA-116 | Port in MoonBit (bit set over Array[UInt64]) |
| nonmax | 0.5.4 | bevy_ecs entity, table and sparse indices | HEA-001, HEA-002, HEA-057 | Replace: Int with a reserved maximum, checked constructors |
| arrayvec | 0.7.4 | bevy_ecs remote allocator | HEA-008 | Replace with fixed-capacity Array |
| smallvec | 1 | bevy_ecs relationship collections | HEA-126 | Replace with Array (same observable order) |
| indexmap | 2.5.0 (bevy_ecs), 2 (bevy_utils) | entity index map and set, type-id index map, relationship collections | HEA-020, HEA-126, HEA-223 | Port in MoonBit (insertion-ordered hash map), source not pinned |
| variadics_please | 2.0 | bundle, spawn and template tuple impls | HEA-172, HEA-156 | Replace by the generator |
| bumpalo | 3 | bundle writer scratch, entity cloner scratch | HEA-064, HEA-138 | Replace with reusable Array buffers |
| concurrent-queue | 2.5.0 | bevy_ecs (no use in owned paths found by rg) | none | Not needed for owned paths |
| slotmap | 1.0.7 | bevy_ecs (no use in owned paths found by rg) | none | Not needed for owned paths |
| rand | 0.10 (optional, dev) | bevy_ecs tests | none | Not needed |
| serde | 1 (optional) | Name, Entity serialization | HEA-034 | Replace with MoonBit ToJson and FromJson derives |
| thiserror, derive_more | 2, 2 | error and newtype derives | error requirements, for example HEA-090, HEA-114 | Replace with derive(Show) and hand-written messages |
| tracing, log | 0.1 (optional), 0.4 | warnings, for example invalid relationships | HEA-119, HEA-121 | Replace with the Hearth log sink (W2-03) |
| subsecond | 0.7.0-rc.0 (optional, feature hotpatching) | HotPatched | EXC-HEA-001, HEA-228 | Not portable (exception accepted, council ruling Q1/EXC-HEA-001); substitute reload driver HEA-228 |
| hashbrown | 0.16.1 | bevy_platform HashMap, HashSet | HEA-192, HEA-193, HEA-194, HEA-195 | Port in MoonBit (open addressing), source not pinned |
| foldhash | 0.2.0 | bevy_platform FixedHasher, entity hash | HEA-196, HEA-017 | Port in MoonBit with the fixed seed of FixedHasher; hash values must match Bevy bit for bit only where a test asserts them, source not pinned |
| spin | 0.12.2 | bevy_platform sync on no_std | HEA-201, HEA-202, HEA-203, HEA-204, HEA-205 | Replace with single-thread or native-thread primitives |
| critical-section, portable-atomic, portable-atomic-util | 1.2.0, 1, 0.2.4 | targets without atomics | none | Not needed: MoonBit targets have no such split |
| rayon | 1 (optional) | parallel iterators on HashMap and HashSet | HEA-192, HEA-193 | Replace with sequential iteration (same results) |
| futures-lite, async-io | 2.0.1, 2.0.0 (optional) | block_on | HEA-210 | Port block_on on MoonBit async; EXC-HEA-003 for waits on another thread |
| bytemuck | 1.5 (optional) | AlignedVec cast_slice | HEA-200 | Replace with explicit byte packing into the arena |
| web-time | 1.1 (wasm32) | Instant on the web | HEA-207, HEA-208 | Host extern through Jenevelle: needs a clock op (bridge gap) |
| wasm-bindgen, wasm-bindgen-futures, js-sys, futures-channel | 0.2, 0.4.46, 0.3, 0.3 (wasm32) | web glue | HEA-207, HEA-210 | Replace with Jenevelle ABI v3 externs |
| windows-sys | 0.59.0 or later (windows) | preferences_dir | HEA-213 | Host extern on native Windows (MoonBit native C stub) |
| disqualified | 1.0 | DebugName short names | HEA-217 | Port in MoonBit (strip module paths), source not pinned |
| thread_local | 1.0 (optional) | Parallel queue | HEA-222 | Replace with a per-thread table keyed by thread id |
| async-channel | 2.3.0 (optional) | BufferedChannel | HEA-216 | Port in MoonBit; EXC-HEA-003 for blocking calls across threads |
| syn, quote, proc-macro2, toml_edit | 2.0, 1.0, 1.0, 0.25.1 | bevy_derive, bevy_macro_utils, bevy_ecs macros | HEA-170..HEA-185 | Replace with the MoonBit generator (parses .mbt annotations, reads moon.mod for package paths) |

## Bridge ops and bridge gaps

Op names from docs/jenevelle-wasm-gc/WIRING-GAPS.md (ABI v3, `selune.web.v3`). All other requirements need no bridge op.

| Requirement | Needs | ABI v3 op | Status |
| --- | --- | --- | --- |
| HEA-207, HEA-208, HEA-209 (wasm-gc) | A monotonic high-resolution clock (performance.now) callable at any time | none. `raf_request` delivers a frame timestamp only inside an animation frame | Gap: propose op `perf_now` (returns a Double of milliseconds). Without it, wasm-gc instants can advance only once per frame |
| HEA-191, HEA-200 (wasm-gc) | Byte staging at a known alignment | `arena_register` | Partial: ABI v3 does not state the alignment of an arena base; the requirement needs a stated alignment of at least 16 bytes or an op that reports it |
| HEA-222, HEA-205, HEA-216 (wasm-gc, more than one thread) | Worker threads with shared GC data | `worker_spawn_arena`, `worker_post_arena`, `worker_on_message` | Gap by design: workers exchange arena bytes only; see EXC-HEA-003 (wasm-gc main-thread half accepted, council ruling Q1/EXC-HEA-003) |
| HEA-228 (wasm-gc) | Reinstantiate the rebuilt module after a reload and hand it the scene snapshot | none: ABI v3 has no module reload op | Gap: the host page reload driver does this outside the ABI; propose an op only if the wiring track wants the module to request its own reload (council ruling Q1/EXC-HEA-001) |
| HEA-233 (wasm-gc) | Resume a suspended async task outside an animation frame, so a wait yields to the browser event loop | none for timers; `raf_request` resumes once per frame, `worker_on_message` on a worker message | Gap: propose a host resume op (setTimeout or queueMicrotask backed). Without it, a yielded wait resumes at the next frame (council ruling Q1/EXC-HEA-003) |
| HEA-234, HEA-235, HEA-236, HEA-237 (native) | OS threads that run MoonBit code and its GC | pthreads through the one native C host (council ruling Q2: SDL3, wgpu-native on Vulkan, pthreads) | Gap until the probe HEA-237 records its verdict; a failed probe returns the native half of EXC-HEA-003 to the owner |
| Canvas 2D (JWG-008) | none | none | No dependency: no requirement of this change rasterises glyphs or draws to a 2D canvas |

## Evidence ceiling

Every requirement starts at L0: lint, DrWatt shape and MARS ledger shape only. L1 needs the native and wasm-gc tests that `checks/requirement` will call; nothing here has run them. No requirement claims L2 or L3.

## Checks

`check` in requirements.json is `bash checks/requirement <capability> <id>`, which exits 69 (unsupported) until the implementation lands. `checks/coverage_check.sh` compares coverage.tsv with the run coverage denominator.

## Quint candidates

Listed as follow-up rows in tasks.md; no model is part of this change.
