# Hearth scenes: BSN scene notation, templates, patching and spawning

## ADDED Requirements

### Requirement: HRF-152 BSN entity entries

When BSN scene text lists components for one entity, the Hearth BSN generator shall produce a scene that inserts each listed component, named by a short or fully qualified type path, into the spawned entity, using the type default for fields the text does not write.

Source: Bevy v0.20.1 `crates/bevy_scene/macros/src/bsn/parse.rs:133`, `crates/bevy_scene/macros/src/bsn/codegen.rs:326`, `crates/bevy_scene/src/resolved_scene.rs:416`, `crates/bevy_scene/src/lib.rs:994`.

Host: none; pure MoonBit on native and wasm-gc.

#### Scenario: Acceptance

- **GIVEN** the BSN text Score(0) Sword with Score and Sword types in scope, and a variant naming Score by its fully qualified path
- **WHEN** each scene is spawned
- **THEN** the entity holds Score(0) and Sword in both cases

#### Scenario: Fully qualified relationship path

- **GIVEN** the BSN text ::bevy_ecs::prelude::Children []
- **WHEN** the scene is spawned immediately
- **THEN** the spawn succeeds

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that breaks the behaviour stated in HRF-152
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HRF-152 fails

### Requirement: HRF-153 BSN scene lists

When BSN scene list text separates scenes with double hyphens, the Hearth BSN generator shall produce a scene list that spawns one entity per separated scene in list order, and every entity of the returned list for a braced expression item.

Source: Bevy v0.20.1 `crates/bevy_scene/macros/src/bsn/parse.rs:232`, `crates/bevy_scene/macros/src/bsn/codegen.rs:872`, `crates/bevy_scene/src/scene_list.rs:97`, `crates/bevy_scene/src/resolved_scene.rs:126`.

Host: none; pure MoonBit on native and wasm-gc.

#### Scenario: Acceptance

- **GIVEN** the BSN list text A B -- C
- **WHEN** the scene list is spawned
- **THEN** two entities exist, the first with A and B and the second with C

#### Scenario: Braced expression item

- **GIVEN** the BSN list text #First -- {list} -- #Last where list is a scene list of two scenes
- **WHEN** the scene list is spawned
- **THEN** four entities exist in the order First, the two scenes of list, Last

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that breaks the behaviour stated in HRF-153
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HRF-153 fails

### Requirement: HRF-154 BSN field patching

When BSN text writes a component with a subset of its fields, the Hearth scene system shall set only the written fields, recursing into nested struct values, and keep every other field from earlier patches or from the type default.

Source: Bevy v0.20.1 `crates/bevy_scene/macros/src/bsn/codegen.rs:326`, `crates/bevy_scene/macros/src/bsn/codegen.rs:762`, `crates/bevy_scene/src/resolved_scene.rs:483`.

Host: none; pure MoonBit on native and wasm-gc.

#### Scenario: Acceptance

- **GIVEN** a Button component with default width 100 and height 300, and the BSN text Button Button { width: 200 }
- **WHEN** the scene is spawned
- **THEN** the entity holds Button with width 200 and height 300

#### Scenario: Nested field patching

- **GIVEN** a scene a with Foo { x: 1, nested: Bar(1, 1) } and a scene b with @a() Foo { y: 2, nested: Bar(2) }
- **WHEN** b is spawned
- **THEN** the entity holds Foo with x 1, y 2, z 0 and nested Bar(2, 1, 0)

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that breaks the behaviour stated in HRF-154
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HRF-154 fails

### Requirement: HRF-155 BSN enum values

When BSN text writes an enum variant as a component or field value, the Hearth scene system shall replace the whole earlier value with that variant, built from its written fields converted into the field types, with struct values in those fields completed from their defaults.

Source: Bevy v0.20.1 `crates/bevy_scene/macros/src/bsn/codegen.rs:309`, `crates/bevy_scene/macros/src/bsn/codegen.rs:547`, `crates/bevy_scene/src/lib.rs:2172`.

Host: none; pure MoonBit on native and wasm-gc.

#### Scenario: Acceptance

- **GIVEN** an enum component Mode with variant Fixed { speed: u32 } and the BSN text Mode::Fixed { speed: 3 }
- **WHEN** the scene is spawned
- **THEN** the entity holds Mode::Fixed with speed 3

#### Scenario: Variant replaces earlier patches

- **GIVEN** a scene b with Foo::Bar { x: 1, y: 2, z: 3 } and a scene c with @b() Foo::Baz(Nested { a: 10 })
- **WHEN** c is spawned
- **THEN** the entity holds Foo::Baz(Nested { a: 10, b: 0 }) and no field of Bar remains

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that breaks the behaviour stated in HRF-155
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HRF-155 fails

### Requirement: HRF-156 BSN expressions

When BSN text uses a braced expression, a variable, a closure, a tuple or a range as a value, the Hearth BSN generator shall evaluate it once at construction of the scene value, converting each braced expression, variable, closure and tuple element into its target type and building a range from its bounds without converting the range.

Source: Bevy v0.20.1 `crates/bevy_scene/macros/src/bsn/codegen.rs:819`, `crates/bevy_scene/macros/src/bsn/codegen.rs:52`, `crates/bevy_scene/macros/src/bsn/codegen.rs:932`, `crates/bevy_scene/src/lib.rs:1695`.

Host: none; pure MoonBit on native and wasm-gc.

#### Scenario: Acceptance

- **GIVEN** a scene function with parameter n = 4 and the BSN text Count({n * 2})
- **WHEN** the scene is spawned
- **THEN** the entity holds Count(8)

#### Scenario: Range with non-literal bounds

- **GIVEN** a component Span(Range of u32), a variable count = 5 and the BSN text Span(0..count)
- **WHEN** the scene is spawned
- **THEN** the entity holds Span(0..5)

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that breaks the behaviour stated in HRF-156
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HRF-156 fails

### Requirement: HRF-157 BSN diagnostics

If BSN text assigns one field twice in one value, leaves a non-shorthand field without a value, uses struct update syntax in an enum variant or sets a prop field on a normal component, then the Hearth BSN generator shall report a diagnostic there and still generate the rest.

Source: Bevy v0.20.1 `crates/bevy_scene/macros/src/bsn/codegen.rs:623`, `crates/bevy_scene/macros/src/bsn/codegen.rs:540`, `crates/bevy_scene/macros/src/bsn/codegen.rs:773`, `crates/bevy_scene/macros/src/bsn/codegen.rs:529`, `crates/bevy_scene/macros/src/bsn/codegen.rs:606`, `crates/bevy_scene/macros/src/bsn/codegen.rs:122`.

Host: none; pure MoonBit on native and wasm-gc.

#### Scenario: Acceptance

- **GIVEN** the BSN text Button { width: 1, width: 2 }
- **WHEN** the generator runs
- **THEN** it reports a duplicate field diagnostic at the second width

#### Scenario: Duplicate enum variant field

- **GIVEN** the BSN text Mode::Fixed { speed: 1, speed: 2 }
- **WHEN** the generator runs
- **THEN** it reports a duplicate field in enum variant diagnostic at the second speed

#### Scenario: Generated code kept on error

- **GIVEN** BSN text with one duplicate field and other valid entries
- **WHEN** the generator runs
- **THEN** the output holds the diagnostic and the generated scene for the valid entries

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that breaks the behaviour stated in HRF-157
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HRF-157 fails

### Requirement: HRF-158 Children and related scenes

When BSN text writes a relationship target component followed by a bracketed scene list, the Hearth scene system shall apply each listed scene in list order to a related entity holding the relationship to the scene entity, spawning a new entity for each listed scene except one whose hash name is already bound in the same scope, which reuses the bound entity.

Source: Bevy v0.20.1 `crates/bevy_scene/macros/src/bsn/parse.rs:140`, `crates/bevy_scene/src/scene.rs:398`, `crates/bevy_scene/src/resolved_scene.rs:370`, `crates/bevy_scene/src/resolved_scene.rs:385`, `crates/bevy_ecs/src/template.rs:100`, `crates/bevy_scene/src/lib.rs:1237`.

Host: none; pure MoonBit on native and wasm-gc.

#### Scenario: Acceptance

- **GIVEN** the BSN text #Parent Children [ A B -- C ]
- **WHEN** the scene is spawned
- **THEN** the parent has two children in order, one with A and B and one with C

#### Scenario: Nested hierarchy

- **GIVEN** the BSN text #A Children [ #B Children [ #X ] -- #C Children [ #Y ] ]
- **WHEN** the scene is spawned
- **THEN** A has children B then C, B has the single child X and C has the single child Y

#### Scenario: Repeated hash name reuses the entity

- **GIVEN** the BSN text #P Children [ #X A -- #X B ]
- **WHEN** the scene is spawned
- **THEN** both listed scenes are applied to one entity, which holds Name(X), A, B and the relationship to P

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that breaks the behaviour stated in HRF-158
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HRF-158 fails

### Requirement: HRF-159 Named entity references

When BSN text names an entity with a hash name, the Hearth scene system shall insert a name component with that text and resolve every use of that hash name in the same scope, including forward uses and scene function arguments, to that entity.

Source: Bevy v0.20.1 `crates/bevy_scene/macros/src/bsn/codegen.rs:387`, `crates/bevy_scene/src/scene.rs:479`, `crates/bevy_scene/src/resolved_scene.rs:234`, `crates/bevy_scene/macros/src/bsn/codegen.rs:823`, `crates/bevy_scene/macros/src/bsn/codegen.rs:916`, `crates/bevy_scene/src/lib.rs:2778`.

Host: none; pure MoonBit on native and wasm-gc.

#### Scenario: Acceptance

- **GIVEN** the BSN text #Root Children [ Reference(#Root) ]
- **WHEN** the scene is spawned
- **THEN** the root holds Name(Root) and the child Reference holds the root entity

#### Scenario: Forward reference

- **GIVEN** the BSN text Reference(#Last) Children [ #First -- #Second -- #Last ]
- **WHEN** the scene is spawned
- **THEN** the root Reference holds the third child, whose name is Last

#### Scenario: Hash name as a scene function argument

- **GIVEN** a scene function widget(entity) that returns Reference(entity), and the BSN text #Name Children [ @widget(#Name) ]
- **WHEN** the scene is spawned
- **THEN** the child Reference holds the root entity

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that breaks the behaviour stated in HRF-159
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HRF-159 fails

### Requirement: HRF-160 Name scopes

The Hearth scene system shall give each evaluation of each BSN text its own name scope, so that a hash name in an included scene function or in a second evaluation of the same text never resolves through the same name in another scope.

Source: Bevy v0.20.1 `crates/bevy_scene/macros/src/bsn/mod.rs:29`, `crates/bevy_scene/macros/src/bsn/codegen.rs:128`, `crates/bevy_scene/macros/src/bsn/codegen.rs:23`, `crates/bevy_scene/src/lib.rs:1319`.

Host: none; pure MoonBit on native and wasm-gc.

#### Scenario: Acceptance

- **GIVEN** a scene a with #X Children [ @b() Reference(#X) ] and a scene b with #X Children [ Reference(#X) ]
- **WHEN** a is spawned
- **THEN** the child Reference holds the root of a and the grandchild Reference holds the child, which b named X

#### Scenario: Repeated evaluation

- **GIVEN** six scenes each built by evaluating the BSN text #Name once
- **WHEN** they are spawned as one list
- **THEN** six named entities exist

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that breaks the behaviour stated in HRF-160
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HRF-160 fails

### Requirement: HRF-161 Scene list shared scope

The Hearth scene system shall share one name scope among all root scenes, and their descendants, of one BSN list text.

Source: Bevy v0.20.1 `crates/bevy_scene/macros/src/bsn/codegen.rs:164`, `crates/bevy_scene/src/resolved_scene.rs:124`, `crates/bevy_scene/src/resolved_scene.rs:128`, `crates/bevy_scene/src/lib.rs:1406`.

Host: none; pure MoonBit on native and wasm-gc.

#### Scenario: Acceptance

- **GIVEN** the scene list text #Left Link(#Right) -- #Right Link(#Left)
- **WHEN** the list is spawned
- **THEN** Left links to the Right entity and Right links to the Left entity

#### Scenario: Descendant reference to a sibling root

- **GIVEN** the scene list text #X Reference(#Y) -- #Y Children [ Reference(#Y) ]
- **WHEN** the list is spawned
- **THEN** X references the Y root and the child of Y references the Y root

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that breaks the behaviour stated in HRF-161
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HRF-161 fails

### Requirement: HRF-162 Scene composition

When a scene includes another scene with the at prefix, the Hearth scene system shall apply the patches of the included scene at the position of the inclusion, so that later patches override the fields they set and its related scenes come before later ones.

Source: Bevy v0.20.1 `crates/bevy_scene/macros/src/bsn/parse.rs:118`, `crates/bevy_scene/macros/src/bsn/codegen.rs:888`, `crates/bevy_scene/src/scene.rs:193`, `crates/bevy_scene/src/lib.rs:1076`, `crates/bevy_scene/src/lib.rs:1190`.

Host: none; pure MoonBit on native and wasm-gc.

#### Scenario: Acceptance

- **GIVEN** a scene enemy with Health { current: 100, max: 100 } and the BSN text @enemy() Health { max: 200 }
- **WHEN** the outer scene is spawned
- **THEN** the entity holds Health with current 100 and max 200

#### Scenario: Inclusion after patches overrides them

- **GIVEN** a scene a with Position { x: 2 } and the BSN text Position { x: 1, y: 1, z: 1 } @a()
- **WHEN** the outer scene is spawned
- **THEN** Position has x 2, y 1 and z 1

#### Scenario: Related scenes keep inclusion order

- **GIVEN** a scene a with Children [ #X ] and the BSN text @a() Children [ #Y ]
- **WHEN** the outer scene is spawned
- **THEN** the root has children X then Y

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that breaks the behaviour stated in HRF-162
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HRF-162 fails

### Requirement: HRF-163 Cached scene inclusion

When a scene includes a loaded scene asset with the cached prefix, the Hearth scene system shall reuse the stored resolution of that asset and apply its components and related entities first, with the including scene patching copies of the cached templates.

Source: Bevy v0.20.1 `crates/bevy_scene/src/scene.rs:436`, `crates/bevy_scene/src/resolved_scene.rs:491`, `crates/bevy_scene/src/resolved_scene.rs:254`, `crates/bevy_scene/src/lib.rs:1148`.

Host: none; pure MoonBit on native and wasm-gc.

#### Scenario: Acceptance

- **GIVEN** a scene asset enemy and an outer scene that includes it with the cached prefix and patches Health { max: 200 }
- **WHEN** the outer scene is spawned twice
- **THEN** both entities hold the patched Health and the asset is resolved once

#### Scenario: Cached templates and children first

- **GIVEN** a loaded asset a.bsn with Position { y: 2 } Children [ #X ] and the BSN text :a.bsn Position { x: 1 } Children [ #Y ]
- **WHEN** the outer scene is spawned
- **THEN** Position is x 1, y 2, z 0 and the root has children X then Y

#### Scenario: Cached asset not loaded

- **GIVEN** a scene that includes a cached scene asset that is not loaded
- **WHEN** the scene is resolved
- **THEN** a missing scene dependency error names the asset path

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that breaks the behaviour stated in HRF-163
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HRF-163 fails

### Requirement: HRF-164 Cached scene errors

If a scene includes a cached scene after another cached scene, or after it already holds component templates or related scenes, then the Hearth scene system shall return a cached scene error naming the earlier cached asset in the first case and the newly included asset in the second.

Source: Bevy v0.20.1 `crates/bevy_scene/src/resolved_scene.rs:563`, `crates/bevy_scene/src/resolved_scene.rs:569`, `crates/bevy_scene/src/scene.rs:436`.

Host: none; pure MoonBit on native and wasm-gc.

#### Scenario: Acceptance

- **GIVEN** a scene whose first entry is the component Foo and whose second entry includes scene asset b.bsn with the cached prefix
- **WHEN** the scene is resolved
- **THEN** a late-cached error names b.bsn

#### Scenario: Second cached scene

- **GIVEN** a scene that includes a.bsn and then b.bsn, both with the cached prefix
- **WHEN** the scene is resolved
- **THEN** a multiple-cached error names a.bsn

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that breaks the behaviour stated in HRF-164
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HRF-164 fails

### Requirement: HRF-165 Asset paths as handles

When BSN text gives an asset path string for a handle field and the template is built, the Hearth scene system shall load the asset through the asset server and store the returned handle, which is the existing handle for a tracked path and asset type.

Source: Bevy v0.20.1 `crates/bevy_asset/src/handle.rs:324`, `crates/bevy_asset/src/server/info.rs:265`, `crates/bevy_scene/src/lib.rs:2347`.

Host: asset loading through the bevy_asset reader: native file I/O host extern; wasm-gc opfs_file_read_into_arena or a bevy_asset HTTP fetch bridge gap.

#### Scenario: Acceptance

- **GIVEN** a component Sprite deriving from-template with an image handle field and the BSN text Sprite { image: "player.png" } spawned twice
- **WHEN** both scenes are spawned
- **THEN** both entities hold the same handle for player.png

#### Scenario: Handle from an earlier load

- **GIVEN** a handle h from loading image.png and the BSN text Sprite("image.png")
- **WHEN** the scene is spawned
- **THEN** the Sprite handle equals h

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that breaks the behaviour stated in HRF-165
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HRF-165 fails

### Requirement: HRF-166 Templates and from-template types

When a resolved scene is applied to an entity, the Hearth scene system shall build each component template in order with a context of target entity, world access and scene entity references, a cloneable default type being its own template.

Source: Bevy v0.20.1 `crates/bevy_scene/src/resolved_scene.rs:339`, `crates/bevy_scene/src/resolved_scene.rs:732`, `crates/bevy_ecs/src/template.rs:394`, `crates/bevy_ecs/src/template.rs:405`.

Host: none; pure MoonBit on native and wasm-gc.

#### Scenario: Acceptance

- **GIVEN** a component with a custom template that reads the target entity, and a plain default-and-clone component
- **WHEN** a scene with both is spawned
- **THEN** the custom component holds the spawned entity and the plain component equals its default

#### Scenario: Template build failure

- **GIVEN** a scene with a template whose build returns an error
- **WHEN** the scene is spawned immediately
- **THEN** a template build error is returned

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that breaks the behaviour stated in HRF-166
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HRF-166 fails

### Requirement: HRF-167 Scene dependencies

When a scene is loaded as a scene patch, the Hearth scene system shall start loading every cached scene asset the scene or its related scene lists include, hold the handles as asset dependencies and resolve the scene only when the patch and its dependencies have loaded.

Source: Bevy v0.20.1 `crates/bevy_scene/src/scene_patch.rs:46`, `crates/bevy_scene/src/scene.rs:445`, `crates/bevy_scene/src/spawn.rs:601`.

Host: none; pure MoonBit on native and wasm-gc.

#### Scenario: Acceptance

- **GIVEN** a scene with Children [ :a.bsn -- :b.bsn ] queued for spawning
- **WHEN** a.bsn loads and b.bsn loads later
- **THEN** the scene patch resolves only after b.bsn has loaded

#### Scenario: Handle fields are not dependencies

- **GIVEN** a scene whose only asset reference is the handle field value image.png
- **WHEN** it is loaded as a scene patch
- **THEN** the patch has no dependencies and resolves without waiting for image.png

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that breaks the behaviour stated in HRF-167
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HRF-167 fails

### Requirement: HRF-168 Immediate scene spawning

When a scene is spawned immediately, the Hearth scene system shall resolve it and spawn its entity with all components and related entities before the world call returns, or inside the queued command for the commands form, which logs errors.

Source: Bevy v0.20.1 `crates/bevy_scene/src/spawn.rs:185`, `crates/bevy_scene/src/spawn.rs:366`, `crates/bevy_scene/src/resolved_scene.rs:50`.

Host: none; pure MoonBit on native and wasm-gc.

#### Scenario: Acceptance

- **GIVEN** a scene without asset dependencies
- **WHEN** it is spawned with the immediate world call
- **THEN** the returned entity holds every component of the scene and its children exist

#### Scenario: Commands form

- **GIVEN** a scene spawned with the immediate commands call
- **WHEN** the commands are applied
- **THEN** the entity returned by the call holds the scene components only after that point

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that breaks the behaviour stated in HRF-168
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HRF-168 fails

### Requirement: HRF-169 Immediate spawn with unloaded dependencies

If an immediate world spawn cannot resolve the scene because an included cached scene asset is not loaded, or a template of the root scene fails to build, then the Hearth scene system shall return a spawn error and despawn the root entity it spawned.

Source: Bevy v0.20.1 `crates/bevy_scene/src/scene.rs:440`, `crates/bevy_scene/src/spawn.rs:185`, `crates/bevy_scene/src/resolved_scene.rs:55`, `crates/bevy_scene/src/lib.rs:2957`.

Known Bevy quirk: only the root entity is despawned, as the doc comment at `crates/bevy_scene/src/resolved_scene.rs:48` states, so an empty entity that an earlier template spawned for a forward hash name reference at `crates/bevy_ecs/src/template.rs:109` stays in the world.

Host: none; pure MoonBit on native and wasm-gc.

#### Scenario: Acceptance

- **GIVEN** a scene that includes a scene asset still loading
- **WHEN** it is spawned with the immediate world call
- **THEN** a spawn error is returned and the entity count is unchanged

#### Scenario: Template build failure

- **GIVEN** a scene with a template that fails to build
- **WHEN** it is spawned with the immediate world call
- **THEN** a spawn error is returned, the entity count is unchanged and already built component values are dropped

#### Scenario: Forward reference placeholder survives

- **GIVEN** the BSN text Reference(#Later) Fail Children [ #Later ], where Fail is a template that fails to build
- **WHEN** it is spawned with the immediate world call
- **THEN** a spawn error is returned and the entity count has grown by one, the empty entity spawned for Later

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that breaks the behaviour stated in HRF-169
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HRF-169 fails

### Requirement: HRF-170 Queued scene spawning

When a scene is queued for spawning, the Hearth scene system shall spawn an empty entity at once and apply the scene to it during the SpawnScene schedule, between Update and PostUpdate, once the scene patch and all its dependencies have loaded.

Source: Bevy v0.20.1 `crates/bevy_scene/src/spawn.rs:193`, `crates/bevy_scene/src/spawn.rs:703`, `crates/bevy_scene/src/lib.rs:940`, `crates/bevy_app/src/main_schedule.rs:228`.

Host: none; pure MoonBit on native and wasm-gc.

#### Scenario: Acceptance

- **GIVEN** a scene with one cached scene asset dependency that is still loading
- **WHEN** the scene is queued and the app updates
- **THEN** the queued entity exists without the scene components until the dependency has loaded, and holds them after the SpawnScene schedule that follows the load

#### Scenario: No dependencies

- **GIVEN** a scene without dependencies
- **WHEN** it is queued and the app updates once
- **THEN** the entity holds the scene components after that update

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that breaks the behaviour stated in HRF-170
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HRF-170 fails

### Requirement: HRF-171 Scene ready event

When a resolved scene is applied to an entity, the Hearth scene system shall trigger one ready event on that entity after its components and all related entities, including their own ready events, are in place, so descendants are ready before ancestors.

Source: Bevy v0.20.1 `crates/bevy_scene/src/resolved_scene.rs:315`, `crates/bevy_scene/src/resolved_scene.rs:309`, `crates/bevy_scene/src/lib.rs:3476`.

Host: none; pure MoonBit on native and wasm-gc.

#### Scenario: Acceptance

- **GIVEN** an observer of the ready event and a queued scene with one child
- **WHEN** the scene spawns
- **THEN** the observer sees one event for the child and one for the root, each after the child exists

#### Scenario: Post order over a cached child

- **GIVEN** a root scene with Children [ :child.bsn ] where child.bsn has two children
- **WHEN** the root is spawned immediately
- **THEN** ready events arrive for the two grandchildren, then the child, then the root

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that breaks the behaviour stated in HRF-171
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HRF-171 fails

### Requirement: HRF-172 Apply a scene to an entity

When a scene is applied to an existing entity, the Hearth scene system shall write the scene components over that entity and replace its related entities of each relationship the scene writes, leaving the old ones in the world without the relationship.

Source: Bevy v0.20.1 `crates/bevy_scene/src/spawn.rs:492`, `crates/bevy_scene/src/resolved_scene.rs:300`, `crates/bevy_ecs/src/relationship/mod.rs:325`, `crates/bevy_scene/src/spawn.rs:878`.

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

When BSN text includes a scene component with the at prefix, the Hearth scene system shall apply the scene its scene function returns for the at-prefixed prop values, then insert the component with its plain fields patched and a spawned-from-scene marker.

Source: Bevy v0.20.1 `crates/bevy_scene/macros/src/scene_component.rs:60`, `crates/bevy_scene/macros/src/bsn/codegen.rs:446`, `crates/bevy_scene/src/lib.rs:2670`.

Host: none; pure MoonBit on native and wasm-gc.

#### Scenario: Acceptance

- **GIVEN** a scene component Widget with field value whose scene adds one child per children prop, and the BSN text @Widget { @children: 2, value: 10 }
- **WHEN** the scene is spawned
- **THEN** the entity holds Widget with value 10 and has two children

#### Scenario: Scene without the component

- **GIVEN** a scene component Widget whose scene function returns an empty scene, and the BSN text @Widget
- **WHEN** the scene is spawned
- **THEN** the entity holds Widget

#### Scenario: Direct insert outside a scene

- **GIVEN** debug assertions enabled and a scene component inserted directly as a component
- **WHEN** the component is added
- **THEN** an error is logged that the scene component was spawned without its scene

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that breaks the behaviour stated in HRF-173
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HRF-173 fails

### Requirement: HRF-174 Observers in scenes

When a scene with an observer attached through on is spawned, the Hearth scene system shall add an entity observer for the event type of the observer callback to the spawned entity.

Source: Bevy v0.20.1 `crates/bevy_scene/src/scene.rs:549`, `crates/bevy_scene/src/scene.rs:569`, `crates/bevy_scene/src/lib.rs:1489`.

Host: none; pure MoonBit on native and wasm-gc.

#### Scenario: Acceptance

- **GIVEN** the BSN text Button on(|_: On<Click>| count += 1)
- **WHEN** the entity is spawned and a Click event is triggered on it
- **THEN** the counter is 1

#### Scenario: Event carries the target

- **GIVEN** the BSN text on(|explode: On<Explode>, exploded: ResMut<Exploded>| record explode target)
- **WHEN** the entity is spawned and Explode is triggered on it
- **THEN** the resource holds the entity id

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that breaks the behaviour stated in HRF-174
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HRF-174 fails

### Requirement: HRF-175 Spawn a scene on each system run

When a spawn system built from a scene function or a scene list function runs, the Hearth scene system shall call the function and spawn the returned scene or scene list immediately into the world on each run, returning any spawn error as the system result.

Source: Bevy v0.20.1 `crates/bevy_scene/src/spawn_system.rs:15`, `crates/bevy_scene/src/spawn_system.rs:31`.

Host: none; pure MoonBit on native and wasm-gc.

#### Scenario: Acceptance

- **GIVEN** a spawn system built from a scene function that returns a scene with Marker
- **WHEN** the system runs once in Startup
- **THEN** one entity holds Marker

#### Scenario: Error result

- **GIVEN** a spawn system whose scene includes a cached scene asset that is not loaded
- **WHEN** the system runs
- **THEN** the system returns the spawn error and no entity is spawned

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that breaks the behaviour stated in HRF-175
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HRF-175 fails

### Requirement: HRF-176 Scene plugin

When the scene plugin is added, the Hearth scene system shall register the scene patch and scene list patch assets and the queued and waiting scene resources, add the chained resolve then spawn systems to SpawnScene after world instance spawning, and add the scene patch instance observer.

Source: Bevy v0.20.1 `crates/bevy_scene/src/lib.rs:935`, `crates/bevy_scene/src/lib.rs:941`, `crates/bevy_scene/src/lib.rs:946`.

Host: none; pure MoonBit on native and wasm-gc.

#### Scenario: Acceptance

- **GIVEN** an app with the asset plugin
- **WHEN** the scene plugin is added and the app updates
- **THEN** the scene asset types and queued-scene resources exist and the resolve and spawn systems run in the spawn-scene schedule after world instance spawning

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that breaks the behaviour stated in HRF-176
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HRF-176 fails

### Requirement: HRF-245 Cached prefix diagnostics

If BSN text puts the cached prefix on an entry that is not the first entry of an entity, or on a scene that is not an asset path, then the Hearth BSN generator shall reject the text with a diagnostic at that entry.

Source: Bevy v0.20.1 `crates/bevy_scene/macros/src/bsn/parse.rs:81`, `crates/bevy_scene/macros/src/bsn/parse.rs:70`, `crates/bevy_scene/macros/src/bsn/parse.rs:108`.

Host: none; pure MoonBit on native and wasm-gc.

#### Scenario: Acceptance

- **GIVEN** the BSN text Foo :"b.bsn"
- **WHEN** the generator runs
- **THEN** it reports that caching entries after the first is not supported

#### Scenario: Cached prefix on a scene function

- **GIVEN** the BSN text :a()
- **WHEN** the generator runs
- **THEN** it reports that caching is only supported for asset scenes

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that breaks the behaviour stated in HRF-245
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HRF-245 fails
