# Hearth scenes: BSN scene notation, templates, patching and spawning

## ADDED Requirements

### Requirement: HRF-152 BSN entity entries

When BSN scene text lists components for one entity, the Hearth BSN generator shall produce a scene that inserts each listed component, named by a short or fully qualified type path, into the spawned entity.

Source: Bevy v0.20.1 `crates/bevy_scene/macros/src/lib.rs:172`.

Host: none; pure MoonBit on native and wasm-gc.

#### Scenario: Acceptance

- **GIVEN** the BSN text Score(0) Sword with Score and Sword types in scope, and a variant naming Score by its fully qualified path
- **WHEN** each scene is spawned
- **THEN** the entity holds Score(0) and Sword in both cases

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that breaks the behaviour stated in HRF-152
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HRF-152 fails

### Requirement: HRF-153 BSN scene lists

When BSN scene list text separates scenes with double hyphens, the Hearth BSN generator shall produce a scene list that spawns one entity per separated scene in list order.

Source: Bevy v0.20.1 `crates/bevy_scene/macros/src/lib.rs:194`.

Host: none; pure MoonBit on native and wasm-gc.

#### Scenario: Acceptance

- **GIVEN** the BSN list text A B -- C
- **WHEN** the scene list is spawned
- **THEN** two entities exist, the first with A and B and the second with C

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that breaks the behaviour stated in HRF-153
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HRF-153 fails

### Requirement: HRF-154 BSN field patching

When BSN text writes a component with a subset of its fields, the Hearth scene system shall set only the written fields and keep every other field from earlier patches or from the type default.

Source: Bevy v0.20.1 `crates/bevy_scene/src/scene.rs:285`, `crates/bevy_scene/src/scene.rs:324`.

Host: none; pure MoonBit on native and wasm-gc.

#### Scenario: Acceptance

- **GIVEN** a Button component with default width 100 and height 300, and the BSN text Button Button { width: 200 }
- **WHEN** the scene is spawned
- **THEN** the entity holds Button with width 200 and height 300

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that breaks the behaviour stated in HRF-154
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HRF-154 fails

### Requirement: HRF-155 BSN enum values

When BSN text writes an enum component or field value, the Hearth scene system shall set the named variant with every field of that variant as written, converting field values through their template conversion.

Source: Bevy v0.20.1 `crates/bevy_scene/src/lib.rs:2103`.

Host: none; pure MoonBit on native and wasm-gc.

#### Scenario: Acceptance

- **GIVEN** an enum component Mode with variant Fixed { speed: u32 } and the BSN text Mode::Fixed { speed: 3 }
- **WHEN** the scene is spawned
- **THEN** the entity holds Mode::Fixed with speed 3

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that breaks the behaviour stated in HRF-155
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HRF-155 fails

### Requirement: HRF-156 BSN expressions

When BSN text embeds a braced host expression, a closure, a range, an array, a dot expression or a template function call as a value, the Hearth BSN generator shall evaluate it once per scene construction and use the result as the field or component value.

Source: Bevy v0.20.1 `crates/bevy_scene/macros/src/lib.rs:172`.

Host: none; pure MoonBit on native and wasm-gc.

#### Scenario: Acceptance

- **GIVEN** a scene function with parameter n = 4 and the BSN text Count({n * 2})
- **WHEN** the scene is spawned
- **THEN** the entity holds Count(8)

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that breaks the behaviour stated in HRF-156
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HRF-156 fails

### Requirement: HRF-157 BSN diagnostics

If BSN text assigns one field twice in one value, names a struct field that does not exist or assigns a variant field twice, then the Hearth BSN generator shall reject the scene with a diagnostic at the offending field and keep type inference for the rest of the scene.

Source: Bevy v0.20.1 `crates/bevy_scene/macros/src/bsn/codegen.rs:1038`.

Host: none; pure MoonBit on native and wasm-gc.

#### Scenario: Acceptance

- **GIVEN** the BSN text Button { width: 1, width: 2 }
- **WHEN** the generator runs
- **THEN** it reports a duplicate field diagnostic at the second width

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that breaks the behaviour stated in HRF-157
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HRF-157 fails

### Requirement: HRF-158 Children and related scenes

When BSN text writes a relationship target component followed by a bracketed scene list, the Hearth scene system shall spawn one related entity per listed scene, linked to the scene entity by that relationship, in list order.

Source: Bevy v0.20.1 `crates/bevy_scene/src/scene.rs:373`, `crates/bevy_scene/src/resolved_scene.rs:662`.

Host: none; pure MoonBit on native and wasm-gc.

#### Scenario: Acceptance

- **GIVEN** the BSN text #Parent Children [ A B -- C ]
- **WHEN** the scene is spawned
- **THEN** the parent has two children in order, one with A and B and one with C

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that breaks the behaviour stated in HRF-158
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HRF-158 fails

### Requirement: HRF-159 Named entity references

When BSN text names an entity with a hash name, the Hearth scene system shall insert a name component with that text and resolve every use of that hash name in the same scope, including in ancestors, descendants and composed scene arguments, to that entity.

Source: Bevy v0.20.1 `crates/bevy_scene/src/scene.rs:469`, `crates/bevy_scene/src/scene.rs:499`.

Host: none; pure MoonBit on native and wasm-gc.

#### Scenario: Acceptance

- **GIVEN** the BSN text #Root Children [ Reference(#Root) ]
- **WHEN** the scene is spawned
- **THEN** the root holds Name(Root) and the child Reference holds the root entity

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that breaks the behaviour stated in HRF-159
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HRF-159 fails

### Requirement: HRF-160 Name scopes

The Hearth scene system shall give each scene construction and each composed scene its own name scope, so that one hash name used in a parent and in a composed scene resolves to a different entity in each.

Source: Bevy v0.20.1 `crates/bevy_scene/src/scene.rs:518`.

Host: none; pure MoonBit on native and wasm-gc.

#### Scenario: Acceptance

- **GIVEN** a scene with #X that composes another scene that also uses #X
- **WHEN** the scene is spawned
- **THEN** the two X references resolve to two different entities

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that breaks the behaviour stated in HRF-160
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HRF-160 fails

### Requirement: HRF-161 Scene list shared scope

The Hearth scene system shall share one name scope among all root scenes of one scene list.

Source: Bevy v0.20.1 `crates/bevy_scene/src/scene.rs:518`.

Host: none; pure MoonBit on native and wasm-gc.

#### Scenario: Acceptance

- **GIVEN** the scene list text #Left Link(#Right) -- #Right Link(#Left)
- **WHEN** the list is spawned
- **THEN** Left links to the Right entity and Right links to the Left entity

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that breaks the behaviour stated in HRF-161
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HRF-161 fails

### Requirement: HRF-162 Scene composition

When a scene includes another scene, the Hearth scene system shall apply the patches of the included scene at the position of the inclusion, so that later patches override the fields they set.

Source: Bevy v0.20.1 `crates/bevy_scene/src/scene.rs:49`, `crates/bevy_scene/src/scene.rs:638`.

Host: none; pure MoonBit on native and wasm-gc.

#### Scenario: Acceptance

- **GIVEN** a scene enemy with Health { current: 100, max: 100 } and the BSN text @enemy() Health { max: 200 }
- **WHEN** the outer scene is spawned
- **THEN** the entity holds Health with current 100 and max 200

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that breaks the behaviour stated in HRF-162
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HRF-162 fails

### Requirement: HRF-163 Cached scene inclusion

When a scene includes a scene asset with the cached prefix as its first entry, the Hearth scene system shall resolve the included scene once, reuse the stored resolution on later spawns and apply the outer patches after it.

Source: Bevy v0.20.1 `crates/bevy_scene/src/scene.rs:416`, `crates/bevy_scene/src/resolved_scene.rs:561`.

Host: none; pure MoonBit on native and wasm-gc.

#### Scenario: Acceptance

- **GIVEN** a scene asset enemy and an outer scene that includes it with the cached prefix and patches Health { max: 200 }
- **WHEN** the outer scene is spawned twice
- **THEN** both entities hold the patched Health and the asset is resolved once

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that breaks the behaviour stated in HRF-163
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HRF-163 fails

### Requirement: HRF-164 Cached scene errors

If a scene includes a second cached scene, or includes a cached scene after it already holds templates or related scenes, then the Hearth scene system shall return a cached scene error that names the cached scene asset.

Source: Bevy v0.20.1 `crates/bevy_scene/src/resolved_scene.rs:595`.

Host: none; pure MoonBit on native and wasm-gc.

#### Scenario: Acceptance

- **GIVEN** a scene whose second entry includes a scene asset with the cached prefix
- **WHEN** the scene is resolved
- **THEN** a late-cached error names that scene asset

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that breaks the behaviour stated in HRF-164
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HRF-164 fails

### Requirement: HRF-165 Asset paths as handles

When BSN text gives an asset path string for a handle field of a template-built component, the Hearth scene system shall load the asset through the asset server and store its handle, reusing the existing handle for an already loaded path.

Source: Bevy v0.20.1 `crates/bevy_scene/src/lib.rs:2324`.

Host: asset loading through the bevy_asset reader: native file I/O host extern; wasm-gc opfs_file_read_into_arena or a bevy_asset HTTP fetch bridge gap.

#### Scenario: Acceptance

- **GIVEN** a component Sprite deriving from-template with an image handle field and the BSN text Sprite { image: "player.png" } spawned twice
- **WHEN** both scenes are spawned
- **THEN** both entities hold the same handle for player.png

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that breaks the behaviour stated in HRF-165
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HRF-165 fails

### Requirement: HRF-166 Templates and from-template types

When a scene is resolved, the Hearth scene system shall build each component through its template with the spawn context of target entity, world and scope, using clone of the default value for types without a custom template.

Source: Bevy v0.20.1 `crates/bevy_scene/src/resolved_scene.rs:708`, `crates/bevy_scene/src/resolved_scene.rs:167`.

Host: none; pure MoonBit on native and wasm-gc.

#### Scenario: Acceptance

- **GIVEN** a component with a custom template that reads the target entity, and a plain default-and-clone component
- **WHEN** a scene with both is spawned
- **THEN** the custom component holds the spawned entity and the plain component equals its default

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that breaks the behaviour stated in HRF-166
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HRF-166 fails

### Requirement: HRF-167 Scene dependencies

When a scene is loaded as a scene patch asset, the Hearth scene system shall register every asset the scene names as a dependency and mark the scene ready for resolution only after all dependencies have loaded.

Source: Bevy v0.20.1 `crates/bevy_scene/src/scene.rs:127`, `crates/bevy_scene/src/scene_patch.rs:20`.

Host: none; pure MoonBit on native and wasm-gc.

#### Scenario: Acceptance

- **GIVEN** a scene that names two image assets
- **WHEN** it is loaded as a scene patch and the images finish loading one frame apart
- **THEN** the scene patch resolves only in the frame after the second image loads

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that breaks the behaviour stated in HRF-167
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HRF-167 fails

### Requirement: HRF-168 Immediate scene spawning

When a scene is spawned immediately into a world or through commands, the Hearth scene system shall resolve the scene and spawn its entity with all components and related entities before the call returns.

Source: Bevy v0.20.1 `crates/bevy_scene/src/spawn.rs:14`, `crates/bevy_scene/src/spawn.rs:223`.

Host: none; pure MoonBit on native and wasm-gc.

#### Scenario: Acceptance

- **GIVEN** a scene without asset dependencies
- **WHEN** it is spawned with the immediate world call
- **THEN** the returned entity holds every component of the scene and its children exist

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that breaks the behaviour stated in HRF-168
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HRF-168 fails

### Requirement: HRF-169 Immediate spawn with unloaded dependencies

If a scene is spawned immediately while one of its asset dependencies is not loaded, then the Hearth scene system shall return a spawn error and leave no entity of that scene in the world.

Source: Bevy v0.20.1 `crates/bevy_scene/src/scene_patch.rs:94`, `crates/bevy_scene/src/scene.rs:158`.

Host: none; pure MoonBit on native and wasm-gc.

#### Scenario: Acceptance

- **GIVEN** a scene that includes a scene asset still loading
- **WHEN** it is spawned with the immediate world call
- **THEN** a spawn error is returned and the entity count is unchanged

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that breaks the behaviour stated in HRF-169
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HRF-169 fails

### Requirement: HRF-170 Queued scene spawning

When a scene is queued for spawning, the Hearth scene system shall spawn it during the spawn-scene schedule, between Update and PostUpdate, of the first frame in which all its dependencies have loaded.

Source: Bevy v0.20.1 `crates/bevy_scene/src/spawn.rs:690`, `crates/bevy_scene/src/spawn.rs:657`.

Host: none; pure MoonBit on native and wasm-gc.

#### Scenario: Acceptance

- **GIVEN** a scene with one asset dependency that loads in frame 3
- **WHEN** the scene is queued in frame 1
- **THEN** the scene entity has its components in frame 3 and not before

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that breaks the behaviour stated in HRF-170
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HRF-170 fails

### Requirement: HRF-171 Scene ready event

When a scene and its dependencies are fully spawned, the Hearth scene system shall trigger one ready event on each spawned entity after the entity and all its descendants exist.

Source: Bevy v0.20.1 `crates/bevy_scene/src/lib.rs:953`.

Host: none; pure MoonBit on native and wasm-gc.

#### Scenario: Acceptance

- **GIVEN** an observer of the ready event and a queued scene with one child
- **WHEN** the scene spawns
- **THEN** the observer sees one event for the child and one for the root, each after the child exists

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that breaks the behaviour stated in HRF-171
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HRF-171 fails

### Requirement: HRF-172 Apply a scene to an entity

When a scene is applied to an existing entity, the Hearth scene system shall insert the scene components into that entity, replace its related entities of each relationship the scene writes and leave the previous related entities in the world without the relationship.

Source: Bevy v0.20.1 `crates/bevy_scene/src/spawn.rs:401`, `crates/bevy_scene/src/resolved_scene.rs:618`.

Host: none; pure MoonBit on native and wasm-gc.

#### Scenario: Acceptance

- **GIVEN** an entity with two children and a scene with Children [ C ]
- **WHEN** the scene is applied to the entity
- **THEN** the entity has one child holding C and the two old children still exist without a parent

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that breaks the behaviour stated in HRF-172
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HRF-172 fails

### Requirement: HRF-173 Scene components

When a scene component is spawned in a scene, the Hearth scene system shall insert the component and spawn the scene that its scene function returns for it, using the component field values as the scene properties.

Source: Bevy v0.20.1 `crates/bevy_scene/src/scene_component.rs:13`, `crates/bevy_scene/macros/src/lib.rs:202`.

Host: none; pure MoonBit on native and wasm-gc.

#### Scenario: Acceptance

- **GIVEN** a scene component Player with field score whose scene adds Sword and Shield children, and the BSN text Player { score: 3 }
- **WHEN** the scene is spawned
- **THEN** the entity holds Player with score 3 and has the Sword and Shield children

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that breaks the behaviour stated in HRF-173
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HRF-173 fails

### Requirement: HRF-174 Observers in scenes

When BSN text attaches an observer with on, the Hearth scene system shall add an entity observer for the event type of the observer callback to the spawned entity.

Source: Bevy v0.20.1 `crates/bevy_scene/src/scene.rs:538`, `crates/bevy_scene/src/scene.rs:577`.

Host: none; pure MoonBit on native and wasm-gc.

#### Scenario: Acceptance

- **GIVEN** the BSN text Button on(|_: On<Click>| count += 1)
- **WHEN** the entity is spawned and a Click event is triggered on it
- **THEN** the counter is 1

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that breaks the behaviour stated in HRF-174
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HRF-174 fails

### Requirement: HRF-175 One-shot systems in scenes

When a scene holds a spawn system, the Hearth scene system shall run that system once with the spawned entity during spawning.

Source: Bevy v0.20.1 `crates/bevy_scene/src/spawn_system.rs:6`.

Host: none; pure MoonBit on native and wasm-gc.

#### Scenario: Acceptance

- **GIVEN** a scene with a spawn system that inserts Marker on its entity
- **WHEN** the scene is spawned
- **THEN** the entity holds Marker

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that breaks the behaviour stated in HRF-175
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HRF-175 fails

### Requirement: HRF-176 Scene plugin

When the scene plugin is added, the Hearth scene system shall register the scene patch asset types and queued-scene resources, add the systems that resolve and spawn queued scenes to the spawn-scene schedule after world instance spawning, and add the observer that queues new scene patch instances.

Source: Bevy v0.20.1 `crates/bevy_scene/src/lib.rs:931`.

Host: none; pure MoonBit on native and wasm-gc.

#### Scenario: Acceptance

- **GIVEN** an app with the asset plugin
- **WHEN** the scene plugin is added and the app updates
- **THEN** the scene asset types and queued-scene resources exist and the resolve and spawn systems run in the spawn-scene schedule after world instance spawning

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that breaks the behaviour stated in HRF-176
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HRF-176 fails
