# Design: hearth-reflection

Evidence ceiling for every requirement in this change: L0 (specification only; no Hearth code, no check runner). Planned checks: `bash checks/requirement <capability> <id>`, which reports `unsupported` (exit 69) until libs/hearth implements the requirement. Each manifest `check` is NEEDS-RUN.

## Packages

| Package (libs/hearth) | Capabilities | Requirements |
| --- | --- | --- |
| reflect | reflect-core, reflect-containers, reflect-type-info, reflect-registry, reflect-path, reflect-impls | HRF-001..HRF-025, HRF-026..HRF-041, HRF-220, HRF-042..HRF-053, HRF-054..HRF-070, HRF-221..HRF-223, HRF-084..HRF-088, HRF-121..HRF-129, HRF-231..HRF-237 |
| reflect_gen (pre-build generator) | reflect-generator, BSN half of scene | HRF-071..HRF-083, HRF-224..HRF-226; HRF-152, HRF-153, HRF-156, HRF-157, HRF-245 |
| reflect_serde | reflect-serde | HRF-089..HRF-103, HRF-227..HRF-228 |
| reflect_func | reflect-functions | HRF-104..HRF-120, HRF-229..HRF-230 |
| world_serialization | world-serialization | HRF-130..HRF-151, HRF-238..HRF-244 |
| scene | scene | HRF-152..HRF-176, HRF-245 |
| remote | remote | HRF-177..HRF-203, HRF-246 |
| settings | settings | HRF-204..HRF-219, HRF-247..HRF-248 |

## MoonBit strategy for Rust features without a counterpart

These are design questions, not exceptions (INVENTORY.md section 2). The requirement states the behaviour; this table states how MoonBit reaches it.

| Rust feature (INVENTORY id) | Where Bevy uses it | MoonBit strategy | Requirements |
| --- | --- | --- | --- |
| Derive and attribute macros (F1, F6): derive Reflect, FromReflect, TypePath, reflect_trait, reflect_remote, impl_reflect_opaque, impl_reflect, impl_type_path, load_type_registrations | crates/bevy_reflect/derive/src/lib.rs | A pre-build generator (reflect_gen) reads MoonBit type declarations marked with a doc attribute (`#reflect(...)` comment pragma) and emits `.g.mbt` files with the PartialReflect and Reflect trait impls, the static TypeInfo, the TypePath and a `get_type_registration` function. Container attributes (Hash, PartialEq, PartialOrd, Debug, Clone, Default, where, opaque, type_path, from_reflect, no_auto_register) become pragma keys. The generated files are committed and a check regenerates and compares them. | HRF-071..HRF-083, HRF-070 |
| bsn! and bsn_list! macros, derive SceneComponent | crates/bevy_scene/macros/src/lib.rs:172, :194 | reflect_gen also parses BSN text held in `.bsn.mbt` raw-string blocks and emits a scene builder: one patch closure per entry, a name-scope table for hash names, and diagnostics with file and column for duplicate or missing fields (the generator reports instead of rustc). Host expressions in braces are emitted as MoonBit expressions inside the closure. | HRF-152..HRF-176 |
| derive SettingsGroup (from bevy_ecs_macros) | crates/bevy_settings/src/lib.rs:30 | Same generator; emits the group name (snake case of the type name unless given), key and file. The macro itself belongs to the bevy_ecs cell; this change states its observable output. | HRF-204..HRF-219 |
| TypeId and Any, downcast (F3) | crates/bevy_reflect/src/reflect.rs, type_registry.rs, is.rs | Every reflected type gets a generated `TypeId` value: a 64-bit FNV-1a hash of the full type path, checked for collisions by the generator across the build. Values are held as `&PartialReflect` trait objects; downcast compares the TypeId and then uses a generated per-type unboxing function (an enum case per concrete type is not needed). | HRF-003, HRF-004, HRF-005, HRF-006 |
| Raw and erased pointers (F4): ReflectFromPtr, ptr_as_reflect | crates/bevy_reflect/src/type_registry.rs | No raw pointers on wasm-gc. The type data holds two closures over the typed component column of the bevy_ecs port (get, get_mut by row) and checks the column element TypeId before access. | HRF-063, HRF-064 |
| Lifetimes and higher-ranked bounds (F5) | crates/bevy_reflect/src/lib.rs test should_permit_higher_ranked_lifetimes | No counterpart; the GC owns all values. Function-pointer fields reflect as opaque values. The test maps to the generator acceptance requirement. | HRF-071 |
| Send, Sync, RwLock, Arc (F7) | TypeRegistryArc, FunctionRegistryArc | Both targets run Hearth single-threaded (Wave 1, bevy_tasks single-threaded pool). The shared handle is a `Ref` with a borrow counter that refuses a write while a read is open, which gives the observable reader and writer rule. | HRF-060 |
| Ownership of arguments: owned, ref, mut | crates/bevy_reflect/src/func/args | Each argument carries an ownership tag; a mutable argument is a mutable reference cell. Ownership errors come from comparing the tag with the signature, so the observable errors match Bevy. | HRF-106, HRF-115, HRF-117 |
| erased-serde and serde visitors | crates/bevy_reflect/src/serde | A MoonBit `Serializer` and `Deserializer` trait pair modelled on serde's data model (bool, ints, floats, char, string, bytes, unit, option, seq, tuple, map, struct, newtype, enum variants), with format back ends RON, JSON, TOML, postcard and MessagePack implemented in MoonBit. | HRF-089..HRF-103, HRF-139, HRF-141 |
| inventory (auto registration) and `__wasm_call_ctors` | crates/bevy_reflect/src/lib.rs:786 | The generator writes one `register_derived_types` function per package that lists every marked type; the app calls them in package order. Works the same on native and wasm-gc. | HRF-068, HRF-082 |
| Function name and signature inference (IntoFunction, TypedFunction, variadics_please) | crates/bevy_reflect/src/func/into_function.rs, func/info.rs | Rust infers argument and return types from the fn type. reflect_gen emits, for each MoonBit function or closure marked for function reflection, a FunctionInfo literal with the qualified function name (none for an anonymous closure), argument names, types and ownership, and a wrapper closure that unpacks an ArgList. Arity is not bounded by a tuple limit. | HRF-110, HRF-111, HRF-104 |
| Generic instantiations (monomorphisation) | crates/bevy_reflect/src/lib.rs test should_reflect_generic; generics.rs | MoonBit generics are erased at the trait-object boundary. reflect_gen emits reflection per generic type with the type arguments recorded at registration time: each `register[T]` call builds a TypeInfo whose type path and generics list come from the TypePath of each argument, cached per argument tuple (the GenericTypeCell behaviour). | HRF-075, HRF-049, HRF-053 |
| async-channel and IoTaskPool | bevy_remote BrpSender, bevy_settings save_async | Channels are queues polled in the RemoteLast schedule; async saves run as tasks on the single-threaded pool of Wave 1. | HRF-201, HRF-212 |

## External crate boundary

Source of each external crate is not pinned in this run; behaviour relied on is the crate's documented behaviour at the version in the Bevy Cargo.toml.

| Crate | Version (Cargo.toml) | Bevy crate | Requirements that depend on it | Port strategy |
| --- | --- | --- | --- | --- |
| serde | 1 (reflect), 1.0 (world_serialization), 1 (remote), 1.0.217 (settings) | all five | HRF-089..HRF-103, HRF-130..HRF-151, HRF-177..HRF-203, HRF-204..HRF-219 | replace: MoonBit serializer traits (see above); source not pinned |
| erased-serde | 0.4 | bevy_reflect | HRF-089..HRF-103 | replace: trait objects over the MoonBit serializer traits |
| ron | 0.12 (world_serialization optional; reflect dev) | bevy_world_serialization, bevy_reflect | HRF-139, HRF-140, HRF-143, HRF-089 | port in MoonBit (RON reader and pretty writer); source not pinned |
| serde_json | 1.0.140 (remote; reflect dev) | bevy_remote, bevy_reflect | HRF-177..HRF-203, HRF-090 | port in MoonBit over the core Json type plus a serde-model adapter |
| toml | 1.1.0 | bevy_settings | HRF-204..HRF-219 | port in MoonBit (TOML 1.0 reader and writer for tables, arrays and scalars) |
| postcard | 1.0 (dev) | bevy_reflect, bevy_world_serialization tests | HRF-094, HRF-141 | port in MoonBit (varint wire format) for the parity tests |
| rmp-serde | 1.1 (dev) | bevy_reflect, bevy_world_serialization tests | HRF-094, HRF-141 | port in MoonBit (MessagePack) for the parity tests |
| glam | 0.33.2 (optional) | bevy_reflect impls | HRF-127 | none needed: Hearth math types come from the bevy_math cell; reflection is generated |
| uuid | 1.21.0 (v4; js on wasm) | bevy_reflect impls, bevy_world_serialization (InstanceId) | HRF-129, HRF-144 | port in MoonBit (parse, format, v4 from 16 random bytes); random bytes from a host extern (bridge gap below) |
| hashbrown, foldhash | 0.16.0 (optional), 0.2.0 | bevy_reflect | HRF-125, HRF-018 | replace: MoonBit Map and a fixed FNV or foldhash port for the reflect hasher |
| indexmap | 2.5.0 (optional) | bevy_reflect | HRF-129 | replace: MoonBit Map keeps insertion order |
| smallvec | 1 (optional in reflect; required in scene) | bevy_reflect, bevy_scene | HRF-129, HRF-152..HRF-176 | replace: Array |
| smol_str | 0.2.0 (optional) | bevy_reflect | HRF-128 | replace: String |
| petgraph | 0.8 (optional) | bevy_reflect | HRF-129 | port the two opaque types (NodeIndex, DiGraph) as plain MoonBit types if the bevy_ecs cell ports schedule graphs |
| wgpu-types | 30 (optional) | bevy_reflect | HRF-129 | replace: Hearth render types from the render cell, reflected as opaque |
| disqualified | 1.0 | bevy_reflect | HRF-048, HRF-020 | port in MoonBit (short type name) |
| downcast-rs, derive_more, thiserror, assert_type_match, variadics_please, static_assertions | 2, 2, 2, 0.1.1, 2.0, 1.1.0 | several | none observable | not needed: Rust boilerplate |
| inventory | 0.3 (optional) | bevy_reflect | HRF-068 | replace: generator-written registration lists |
| syn, quote, proc-macro2 | 2.0, 1.0, 1.0 | derive crates | HRF-071..HRF-083, HRF-152..HRF-176 | replace: the reflect_gen generator parses MoonBit and BSN text itself |
| tracing | 0.1 | bevy_scene | none observable beyond logs | replace: Hearth log package (bevy_log cell) |
| anyhow | 1 | bevy_remote | HRF-181 | replace: MoonBit error types |
| async-channel | 2 | bevy_remote | HRF-201 | replace: queue polled each frame |
| hyper, async-io, smol-hyper, http-body-util | 1, 2, 0.1, 0.1 (native only, optional) | bevy_remote | HRF-202, HRF-203 | host extern on native: a C FFI TCP listener; HTTP/1 request parsing in MoonBit |
| web-sys (Window, Storage) | 0.3 (wasm only) | bevy_settings | HRF-218 | host extern through Jenevelle: bridge gap below |

## Jenevelle bridge ops and native host externs

Op names come from docs/jenevelle-wasm-gc/WIRING-GAPS.md (ABI v3, 123 ops). Most requirements here are pure MoonBit and need no host op. The rest:

| Requirement | Target | Needs |
| --- | --- | --- |
| HRF-218, HRF-204, HRF-219, HRF-248 | wasm-gc | local storage get and set: no ABI v3 op (gap G1) |
| HRF-217, HRF-204 | native | preferences directory, file read, write and rename: C FFI host extern, no Jenevelle op |
| HRF-143, HRF-165, HRF-167 | wasm-gc | asset bytes through the bevy_asset reader; `opfs_get_root`, `opfs_get_file_arena`, `opfs_file_read_into_arena` for OPFS-stored assets; HTTP fetch of served assets is a bevy_asset gap owned by that cell |
| HRF-144 (InstanceId is a v4 UUID) | wasm-gc | 16 random bytes: no ABI v3 op (gap G2) |
| HRF-202, HRF-203 | native | TCP listen, accept, read, write: C FFI host extern, no Jenevelle op. Not required on wasm-gc, matching Bevy |
| HRF-201 on wasm-gc (optional) | wasm-gc | a transport from a browser devtool could use `worker_post_arena` and `worker_on_message`; Bevy ships no such transport, so this is not required for parity |

### Bridge gaps

| Gap | Needed by | Proposed op | Notes |
| --- | --- | --- | --- |
| G1 (Q3 op: storage) | HRF-218, HRF-204, HRF-219, HRF-248 | `local_storage_get_arena(key) -> string or null`, `local_storage_set_arena(key, value) -> status` (interface Storage) | Bevy uses window.localStorage (crates/bevy_settings/src/store_wasm.rs). OPFS (`opfs_*`) could stand in, but the observable key format of HRF parity is a localStorage key. |
| G2 (Q3 op: crypto random) | HRF-144, HRF-129 | `crypto_get_random_values_arena(len)` (interface Crypto) | uuid with feature js draws from crypto.getRandomValues. |

Council ruling Q3 (run/council/DECISIONS.md, 2026-12-09): these gaps are not added to the JWG wiring change. They go to the separate Jenevelle bridge change for Hearth, in its second slice under the ruling's op names: G1 is "storage", G2 is "crypto random". The proposed op signatures above are this change's input to that bridge change, not ABI v3 ops.

Canvas 2D: council ruling Q4 dropped JWG-008 and JWG-009. None of these crates draw glyphs or use a 2D canvas, so this change has no dependency on them.

## Quint

No Quint model in this change. Candidates are listed in tasks.md section 3.

## MARS ledger

libs/hearth/obligations_reflection.mars, module HearthReflection, source drwatt pointing at this change's requirements.json. One row per requirement: status open, scope implementation, priority MUST, role gap, owner "Hearth port maintainers", a prose THE ... SHALL PROVE or SHALL REFUSE line with the exact sentence, the Bevy reference in the note, and a covers line with uid and statement digest.

## Coverage check

checks/coverage.sh reads coverage.tsv, the five run/coverage TSVs, requirements.json and the proposal exception table. It reports rows of the source TSVs missing from coverage.tsv, extra rows, mapped_to ids that resolve to nothing, and the count per mapped_to kind. It is shell and awk, so no Python enters the change.
