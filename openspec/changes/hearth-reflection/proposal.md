# Proposal: hearth-reflection

## Why

Wave 1 (change selune-bevy-port, HRT-001..068) specified the host-free core of Hearth, the MoonBit port of Bevy v0.20.1, and left reflection, world serialization, scenes, the remote protocol and settings to a later phase. Its inventory (docs/bevy-port/INVENTORY.md, F6 and the bevy_reflect, bevy_remote and bevy_world_serialization rows) proposed a reduced Reflect, no remote protocol and JSON worlds. This change replaces those reductions with full behavioural parity for five crates on both MoonBit targets, native and wasm-gc. The Wave 1 reductions do not carry over: every reduced behaviour is either a requirement below or an exception with evidence (there are none).

Parity here means observable behaviour, not Rust source or API names. Names follow MoonBit idiom.

## Scope

| Capability | Bevy crate | Requirements | Count | Delivery |
| --- | --- | --- | --- | --- |
| reflect-core | bevy_reflect | HRF-001..HRF-025 | 25 | specs/reflect-core/spec.md |
| reflect-containers | bevy_reflect | HRF-026..HRF-041, HRF-220 | 17 | specs/reflect-containers/spec.md |
| reflect-type-info | bevy_reflect | HRF-042..HRF-053 | 12 | specs/reflect-type-info/spec.md |
| reflect-registry | bevy_reflect | HRF-054..HRF-070, HRF-221..HRF-223 | 20 | specs/reflect-registry/spec.md |
| reflect-generator | bevy_reflect (derive) | HRF-071..HRF-083, HRF-224..HRF-226 | 16 | specs/reflect-generator/spec.md |
| reflect-path | bevy_reflect | HRF-084..HRF-088 | 5 | specs/reflect-path/spec.md |
| reflect-serde | bevy_reflect | HRF-089..HRF-103, HRF-227..HRF-228 | 17 | specs/reflect-serde/spec.md |
| reflect-functions | bevy_reflect | HRF-104..HRF-120, HRF-229..HRF-230 | 19 | specs/reflect-functions/spec.md |
| reflect-impls | bevy_reflect | HRF-121..HRF-129, HRF-231..HRF-237 | 16 | specs/reflect-impls/spec.md |
| world-serialization | bevy_world_serialization | HRF-130..HRF-151, HRF-238..HRF-244 | 29 | specs/world-serialization/spec.md |
| scene | bevy_scene (and macros) | HRF-152..HRF-176, HRF-245 | 26 | specs/scene/spec.md |
| remote | bevy_remote | HRF-177..HRF-203, HRF-246 | 28 | specs/remote/spec.md |
| settings | bevy_settings | HRF-204..HRF-219, HRF-247..HRF-248 | 18 | specs/settings/spec.md |
| total | | HRF-001..HRF-248 | 248 | requirements.json |

Coverage: openspec/changes/hearth-reflection/coverage.tsv maps each of the 1686 rows of run/coverage/{bevy_reflect,bevy_world_serialization,bevy_scene,bevy_remote,bevy_settings}.tsv (public items and #[test] functions) to an HRF requirement or a NOT-API reason. No row maps to an HRT requirement: Wave 1 has no reflection, scene, remote or settings requirement.

Obligations: libs/hearth/obligations_reflection.mars, module HearthReflection, one open row per requirement.

## Parity exceptions

Every exception waits for owner sign-off.

| Id | Bevy file:line | Behaviour lost | Reason (measured host limit, source) | Proposed substitute | Sign-off |
| --- | --- | --- | --- | --- | --- |
| none | | | | | |

No exception is proposed. Each candidate was checked against the source and found portable:

- HTTP transport of the remote protocol: Bevy compiles it only off wasm (crates/bevy_remote/src/http.rs:11 is #![cfg(not(target_family = "wasm"))]; crates/bevy_remote/Cargo.toml:54 puts hyper, async-io and smol-hyper under cfg(not(target_family = "wasm"))). Hearth matches that: HRF-202 and HRF-203 apply to MoonBit native, and the protocol core (HRF-177..201) runs on both targets over the channel transport (HRF-201).
- Browser local storage for settings (crates/bevy_settings/src/store_wasm.rs): portable, but the ABI v3 bridge has no op for it. Recorded as a bridge gap in design.md, not an exception.
- Raw pointers (ReflectFromPtr), TypeId and Any, derive macros, Send and Sync: Rust features without a MoonBit counterpart (INVENTORY.md F1, F3, F4, F6, F7). They are design questions, answered in design.md.

## Superseded Wave 1 choices

- INVENTORY.md row bevy_reflect, "reduced ... full dynamic Reflect not ported", and F6 "no dynamic patching": superseded by reflect-core, reflect-containers and reflect-serde (dynamic values, apply, patching, from reflect).
- INVENTORY.md row bevy_remote, "not ported": superseded by remote (HRF-177..203).
- INVENTORY.md row bevy_world_serialization, "JSON via ToJson/FromJson": superseded by HRF-139; the observable format is RON (.scn, .scn.ron), as in Bevy.
- selune-bevy-port proposal.md phase 6, "its own change decides scope ... candidate out-of-scope reasons": this change decides it for the five crates above, with no out-of-scope item.

## Non-goals

- Implementation code. This change is specification only.
- bevy_ecs reflection glue (crates/bevy_ecs/src/reflect: ReflectComponent, ReflectResource, AppTypeRegistry). The world serializer, scene system, remote server and settings plugin depend on it; it belongs to the cell that owns bevy_ecs.
- The asset server and loaders of bevy_asset beyond the world asset loader (HRF-143).
- The .bsn asset file format: Bevy v0.20.1 ships none (crates/bevy_scene/src/lib.rs module docs, section Scene Caching).

## Milestones

1. This change: requirements, coverage map and open MARS rows (L0).
2. Implementation in libs/hearth with a native and a wasm-gc test per requirement, wired to checks/requirement.
3. Quint models for the candidates listed in tasks.md section 3.
