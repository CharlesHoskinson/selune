# Hearth world serialization: dynamic worlds, world assets and instance spawning

## ADDED Requirements

### Requirement: HRF-130 Dynamic world from a world

When a dynamic world is built from a world with a type registry, the Hearth world serializer shall capture every non-resource entity with each of its components registered with component type data, and every resource registered with resource type data except the default query filters resource.

Source: Bevy v0.20.1 `crates/bevy_world_serialization/src/dynamic_world.rs:72`, `crates/bevy_world_serialization/src/dynamic_world_builder.rs:305`, `crates/bevy_world_serialization/src/dynamic_world_builder.rs:381`.

Host: none; pure MoonBit on native and wasm-gc.

#### Scenario: Acceptance

- **GIVEN** a world with entity E1 holding registered components A and B, entity E2 holding A and an unregistered component U, entity E3 holding only U, and one registered resource R
- **WHEN** a dynamic world is built from it
- **THEN** the dynamic world holds E1 with A and B, E2 with A only, E3 with no components, and resource R once, and no entity for the resource itself

#### Scenario: Disabled entities are included

- **GIVEN** a world entity that carries the disabled marker and a registered component
- **WHEN** a dynamic world is built from it
- **THEN** that entity and its component are in the dynamic world, since extraction bypasses default query filters

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that breaks the behaviour stated in HRF-130
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HRF-130 fails

### Requirement: HRF-131 Builder extraction of entities

When entities are extracted with the dynamic world builder, the Hearth world serializer shall keep each non-resource entity once, order the entities by entity identifier rather than extraction order, and clone each registered component that the component filter allows.

Source: Bevy v0.20.1 `crates/bevy_world_serialization/src/dynamic_world_builder.rs:293`, `crates/bevy_world_serialization/src/dynamic_world_builder.rs:338`, `crates/bevy_world_serialization/src/reflect_utils.rs:11`, `crates/bevy_world_serialization/src/dynamic_world_builder.rs:509`.

Host: none; pure MoonBit on native and wasm-gc.

#### Scenario: Acceptance

- **GIVEN** a world where entities A, B, C and D are spawned in that order with no components
- **WHEN** B, then D and A, then C are extracted and the builder is built
- **THEN** the dynamic world holds D, C, B, A in that order, each once

#### Scenario: Duplicate extraction

- **GIVEN** a world entity A with one registered component
- **WHEN** A is extracted twice
- **THEN** the dynamic world holds A once with one component

#### Scenario: Resource entities skipped

- **GIVEN** the entity that stores a resource
- **WHEN** it is extracted
- **THEN** no dynamic entity is added for it

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that breaks the behaviour stated in HRF-131
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HRF-131 fails

### Requirement: HRF-132 Builder removes empty entities

When empty entities are removed from a dynamic world builder, the Hearth world serializer shall drop every extracted entity that holds no component.

Source: Bevy v0.20.1 `crates/bevy_world_serialization/src/dynamic_world_builder.rs:251`.

Host: none; pure MoonBit on native and wasm-gc.

#### Scenario: Acceptance

- **GIVEN** a builder holding an entity with no registered component and one with a component
- **WHEN** empty entities are removed and the builder is built
- **THEN** only the entity with a component remains

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that breaks the behaviour stated in HRF-132
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HRF-132 fails

### Requirement: HRF-133 Builder extraction of resources

When resources are extracted with the dynamic world builder, the Hearth world serializer shall add once each resource of the world that the resource filter allows and that is registered with resource type data, skipping the default query filters resource.

Source: Bevy v0.20.1 `crates/bevy_world_serialization/src/dynamic_world_builder.rs:373`, `crates/bevy_world_serialization/src/dynamic_world_builder.rs:381`, `crates/bevy_world_serialization/src/dynamic_world_builder.rs:408`, `crates/bevy_world_serialization/src/dynamic_world_builder.rs:597`.

Host: none; pure MoonBit on native and wasm-gc.

#### Scenario: Acceptance

- **GIVEN** a world with one registered resource R
- **WHEN** resources are extracted twice and the builder is built
- **THEN** the dynamic world holds R once

#### Scenario: Unregistered resource

- **GIVEN** a world with resource S whose type is not in the registry
- **WHEN** resources are extracted
- **THEN** the dynamic world holds no resource

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that breaks the behaviour stated in HRF-133
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HRF-133 fails

### Requirement: HRF-134 Component and resource filters

While a dynamic world builder holds a component filter or a resource filter, the Hearth world serializer shall extract only the component or resource types that the filter allows at the time of extraction.

Source: Bevy v0.20.1 `crates/bevy_world_serialization/src/dynamic_world_builder.rs:317`, `crates/bevy_world_serialization/src/dynamic_world_builder.rs:391`, `crates/bevy_world_serialization/src/dynamic_world_builder.rs:103`, `crates/bevy_world_serialization/src/dynamic_world_builder.rs:615`.

Host: none; pure MoonBit on native and wasm-gc.

#### Scenario: Acceptance

- **GIVEN** a builder that denies component B and allows only resource R
- **WHEN** an entity with components A and B and resources R and S are extracted
- **THEN** the dynamic world holds component A and resource R only

#### Scenario: Entity with no allowed component kept

- **GIVEN** a builder that allows only component A, and entities with A and B, with A, and with B
- **WHEN** the three entities are extracted
- **THEN** the dynamic world holds three entities, the one with only B having no components

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that breaks the behaviour stated in HRF-134
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HRF-134 fails

### Requirement: HRF-135 World filter semantics

The Hearth world serializer shall treat an unset world filter as allowing every type, replace an unset filter with an allow list or deny list of the first allowed or denied type, and on later allow or deny calls add the type to a list of that rule or remove it from a list of the opposite rule.

Source: Bevy v0.20.1 `crates/bevy_world_serialization/src/world_filter.rs:14`, `crates/bevy_world_serialization/src/world_filter.rs:88`, `crates/bevy_world_serialization/src/world_filter.rs:129`, `crates/bevy_world_serialization/src/world_filter.rs:156`, `crates/bevy_world_serialization/src/world_filter.rs:236`.

Host: none; pure MoonBit on native and wasm-gc.

#### Scenario: Acceptance

- **GIVEN** an allow-all filter
- **WHEN** type A is denied, then type B is denied, then type A is allowed
- **THEN** the filter is a deny list holding B only, and A is allowed while B is not

#### Scenario: Unset filter

- **GIVEN** an unset filter
- **WHEN** type A is allowed
- **THEN** the filter becomes an allow list holding A only, and type B is no longer allowed

#### Scenario: Deny-all filter

- **GIVEN** a deny-all filter
- **WHEN** type A is allowed and then denied
- **THEN** the filter is an empty allow list and A is not allowed

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that breaks the behaviour stated in HRF-135
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HRF-135 fails

### Requirement: HRF-136 Write a dynamic world into a world

When a dynamic world is written into a world with an entity map, the Hearth world serializer shall first spawn and record an empty entity for each dynamic entity not in the map, then apply or insert its components, then insert or overwrite the resources, remapping entity references through the map.

Source: Bevy v0.20.1 `crates/bevy_world_serialization/src/dynamic_world.rs:92`, `crates/bevy_world_serialization/src/dynamic_world.rs:142`, `crates/bevy_world_serialization/src/dynamic_world.rs:149`, `crates/bevy_world_serialization/src/dynamic_world.rs:162`, `crates/bevy_world_serialization/src/dynamic_world.rs:272`.

Host: none; pure MoonBit on native and wasm-gc.

#### Scenario: Acceptance

- **GIVEN** a dynamic world with entities A and B and a resource whose two fields reference A and B
- **WHEN** it is written into an empty world with an empty entity map
- **THEN** the map holds new entities for A and B and the resource fields reference those new entities

#### Scenario: Existing map entry reused

- **GIVEN** an entity map that already maps dynamic entity A to world entity W
- **WHEN** the dynamic world is written
- **THEN** no new entity is spawned for A and its components are applied onto W

#### Scenario: Ignored clone behaviour

- **GIVEN** a component whose clone behaviour is ignore
- **WHEN** the dynamic world is written
- **THEN** that component is not inserted

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that breaks the behaviour stated in HRF-136
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HRF-136 fails

### Requirement: HRF-137 Entity map leaves other components alone

When a dynamic world is written into a world, the Hearth world serializer shall leave unchanged every component of an existing entity whose type the dynamic world does not hold.

Source: Bevy v0.20.1 `crates/bevy_world_serialization/src/dynamic_world.rs:149`, `crates/bevy_world_serialization/src/dynamic_world.rs:313`.

Host: none; pure MoonBit on native and wasm-gc.

#### Scenario: Acceptance

- **GIVEN** a world entity holding component C that references another entity, and a dynamic world mapped onto that entity without C
- **WHEN** the dynamic world is written
- **THEN** component C still references its original entity

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that breaks the behaviour stated in HRF-137
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HRF-137 fails

### Requirement: HRF-138 Unregistered types on write

If a dynamic world or world asset being written holds a component or resource whose type is missing from the registry or lacks component or resource type data, then the Hearth world serializer shall stop and return the matching spawn error naming the type.

Source: Bevy v0.20.1 `crates/bevy_world_serialization/src/dynamic_world.rs:118`, `crates/bevy_world_serialization/src/dynamic_world.rs:123`, `crates/bevy_world_serialization/src/dynamic_world.rs:129`, `crates/bevy_world_serialization/src/dynamic_world.rs:174`, `crates/bevy_world_serialization/src/world_asset.rs:101`, `crates/bevy_world_serialization/src/world_asset.rs:175`.

Host: none; pure MoonBit on native and wasm-gc.

#### Scenario: Acceptance

- **GIVEN** a dynamic world holding a reflected component type that the registry lacks
- **WHEN** the dynamic world is written into a world
- **THEN** an unregistered-but-reflected-type error names the type path

#### Scenario: Registered without component data

- **GIVEN** a dynamic world holding a component type registered without component type data
- **WHEN** it is written
- **THEN** an unregistered-component error names the type path

#### Scenario: Resource without resource data

- **GIVEN** a dynamic world holding a resource type registered without resource type data
- **WHEN** it is written
- **THEN** an unregistered-resource error names the type path

#### Scenario: Dynamic value without represented type

- **GIVEN** a dynamic world holding a dynamic value with no represented type
- **WHEN** it is written
- **THEN** a no-represented-type error names the value type path

#### Scenario: World asset unregistered type

- **GIVEN** a world asset holding a component type that the registry lacks
- **WHEN** it is written into a world
- **THEN** an unregistered-type error names the type name

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that breaks the behaviour stated in HRF-138
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HRF-138 fails

### Requirement: HRF-139 World serialization format

When a dynamic world is serialized, the Hearth world serializer shall write a struct whose resources field maps each resource type path to its value and whose entities field maps each entity identifier to a struct whose components field maps each component type path to its value, with type paths sorted.

Source: Bevy v0.20.1 `crates/bevy_world_serialization/src/serde.rs:80`, `crates/bevy_world_serialization/src/serde.rs:112`, `crates/bevy_world_serialization/src/serde.rs:139`, `crates/bevy_world_serialization/src/serde.rs:186`, `crates/bevy_world_serialization/src/dynamic_world.rs:229`, `crates/bevy_world_serialization/src/serde.rs:672`.

Host: none; pure MoonBit on native and wasm-gc.

#### Scenario: Acceptance

- **GIVEN** a dynamic world with resource MyResource with foo 123 and entity 4294967291 holding Foo 123, Bar 345 and Baz 789
- **WHEN** it is serialized to RON with two-space indent
- **THEN** the text has resources with MyResource foo 123 and entities with key 4294967291 whose components list Bar, Baz, Foo in that order

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that breaks the behaviour stated in HRF-139
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HRF-139 fails

### Requirement: HRF-140 World deserialization

When world text is deserialized with a type registry, the Hearth world serializer shall build a dynamic world holding the listed resources and entities, and return an error for a missing or duplicate field, a duplicate type in one map, or an unregistered type path.

Source: Bevy v0.20.1 `crates/bevy_world_serialization/src/serde.rs:231`, `crates/bevy_world_serialization/src/serde.rs:282`, `crates/bevy_world_serialization/src/serde.rs:355`, `crates/bevy_world_serialization/src/serde.rs:508`, `crates/bevy_world_serialization/src/serde.rs:519`, `crates/bevy_world_serialization/src/serde.rs:742`.

Host: none; pure MoonBit on native and wasm-gc.

#### Scenario: Acceptance

- **GIVEN** RON text with one resource MyResource and four entities holding Foo, Bar, Baz and FakeMesh3d
- **WHEN** it is deserialized and written into a world
- **THEN** the dynamic world has one resource and four entities, and the world has MyResource foo 123, three Foo, two Bar, one Baz and one FakeMesh3d

#### Scenario: Duplicate component type

- **GIVEN** RON text whose entity components map lists Foo twice
- **WHEN** it is deserialized
- **THEN** a duplicate reflect type error is returned

#### Scenario: Missing field

- **GIVEN** RON text with resources but no entities field
- **WHEN** it is deserialized
- **THEN** a missing field error for entities is returned

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that breaks the behaviour stated in HRF-140
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HRF-140 fails

### Requirement: HRF-141 Binary world formats

When a dynamic world is serialized to a non-self-describing binary format or to MessagePack and deserialized with the same format and registry, the Hearth world serializer shall reproduce the same entities with equal component values.

Source: Bevy v0.20.1 `crates/bevy_world_serialization/src/serde.rs:258`, `crates/bevy_world_serialization/src/serde.rs:415`, `crates/bevy_world_serialization/src/serde.rs:496`, `crates/bevy_world_serialization/src/serde.rs:904`, `crates/bevy_world_serialization/src/serde.rs:945`.

Host: none; pure MoonBit on native and wasm-gc.

#### Scenario: Acceptance

- **GIVEN** a dynamic world with one entity holding MyComponent with foo 1 2 3, bar 1.3 and 3.7, and baz Tuple Hello World!
- **WHEN** it is written to postcard bytes and read back
- **THEN** the bytes match the Bevy test vector and the read world has one entity with an equal component

#### Scenario: MessagePack

- **GIVEN** the same dynamic world
- **WHEN** it is written to MessagePack and read back
- **THEN** the bytes match the Bevy test vector and the read world has one entity with an equal component

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that breaks the behaviour stated in HRF-141
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HRF-141 fails

### Requirement: HRF-142 World asset

The Hearth world serializer shall hold a world asset as an owned world that can be built from a dynamic world, cloned with a type registry and written into another world with an entity map.

Source: Bevy v0.20.1 `crates/bevy_world_serialization/src/world_asset.rs:23`, `crates/bevy_world_serialization/src/world_asset.rs:35`, `crates/bevy_world_serialization/src/world_asset.rs:50`, `crates/bevy_world_serialization/src/world_asset.rs:64`.

Host: none; pure MoonBit on native and wasm-gc.

#### Scenario: Acceptance

- **GIVEN** a dynamic world with one entity
- **WHEN** a world asset is built from it, cloned and written into a new world
- **THEN** the new world holds an entity with the same components

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that breaks the behaviour stated in HRF-142
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HRF-142 fails

### Requirement: HRF-143 World asset loader

When an asset file with extension scn or scn.ron is loaded, the Hearth world serializer shall deserialize it as world RON text into a dynamic world asset and report a loader error for unreadable or malformed text.

Source: Bevy v0.20.1 `crates/bevy_world_serialization/src/world_asset_loader.rs:55`, `crates/bevy_world_serialization/src/world_asset_loader.rs:73`, `crates/bevy_world_serialization/src/world_asset_loader.rs:40`.

Host: native: file read through the asset reader host extern; wasm-gc: asset bytes through the bevy_asset reader (opfs_file_read_into_arena for OPFS paths; HTTP fetch is a bevy_asset bridge gap).

#### Scenario: Acceptance

- **GIVEN** a file level.scn.ron holding valid world RON and a file bad.scn holding malformed text
- **WHEN** both are loaded
- **THEN** level.scn.ron yields a dynamic world and bad.scn yields a RON parse loader error with a span

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that breaks the behaviour stated in HRF-143
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HRF-143 fails

### Requirement: HRF-144 Queued instance spawning

When a world asset or dynamic world is queued for spawning, the Hearth world instance spawner shall return a new instance identifier at once and spawn the instance, with its root entities under the given parent, at the first spawner run where the asset exists, dropping any request whose parent no longer exists.

Source: Bevy v0.20.1 `crates/bevy_world_serialization/src/world_asset_spawner.rs:184`, `crates/bevy_world_serialization/src/world_asset_spawner.rs:440`, `crates/bevy_world_serialization/src/world_asset_spawner.rs:501`, `crates/bevy_world_serialization/src/world_asset_spawner.rs:575`.

Host: none; pure MoonBit on native and wasm-gc.

#### Scenario: Acceptance

- **GIVEN** a world asset handle that is still loading
- **WHEN** it is queued for spawning and the spawner system runs before and after the load completes
- **THEN** no entity is spawned before the load and the instance entities exist after it

#### Scenario: Despawned parent

- **GIVEN** a dynamic world queued as a child of parent P whose asset is not loaded
- **WHEN** P is despawned and the spawner runs
- **THEN** the request is dropped and the instance never becomes ready

#### Scenario: Child spawn

- **GIVEN** a loaded world asset with a root entity and a child of that root, queued as a child of P
- **WHEN** the spawner runs
- **THEN** only the root entity becomes a child of P

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that breaks the behaviour stated in HRF-144
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HRF-144 fails

### Requirement: HRF-145 Immediate instance spawning

When a world asset or dynamic world is spawned synchronously, the Hearth world instance spawner shall write the instance into the world and record it before returning its instance identifier, or return the non-existent world error for a missing asset or any write error.

Source: Bevy v0.20.1 `crates/bevy_world_serialization/src/world_asset_spawner.rs:312`, `crates/bevy_world_serialization/src/world_asset_spawner.rs:273`, `crates/bevy_world_serialization/src/world_asset_spawner.rs:297`.

Host: none; pure MoonBit on native and wasm-gc.

#### Scenario: Acceptance

- **GIVEN** a loaded dynamic world and an unknown handle
- **WHEN** each is spawned synchronously
- **THEN** the first returns an instance whose entities exist and that reports ready, and the second returns a non-existent dynamic world error

#### Scenario: Missing world asset

- **GIVEN** an unknown world asset handle
- **WHEN** it is spawned synchronously
- **THEN** a non-existent world asset error is returned

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that breaks the behaviour stated in HRF-145
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HRF-145 fails

### Requirement: HRF-146 Instance ready event

When the spawner run spawns or respawns a world instance, the Hearth world instance spawner shall trigger one instance-ready event with the instance identifier on its parent entity, or on the placeholder entity for an instance without a parent.

Source: Bevy v0.20.1 `crates/bevy_world_serialization/src/world_asset_spawner.rs:522`, `crates/bevy_world_serialization/src/world_asset_spawner.rs:642`, `crates/bevy_world_serialization/src/world_asset_spawner.rs:33`, `crates/bevy_world_serialization/src/world_asset_spawner.rs:996`.

Host: none; pure MoonBit on native and wasm-gc.

#### Scenario: Acceptance

- **GIVEN** an observer of instance-ready events on parent entity P
- **WHEN** a world asset is spawned as a child of P and the app updates
- **THEN** the observer sees exactly one event for P with the returned instance identifier and the instance reports ready

#### Scenario: No parent

- **GIVEN** an observer of instance-ready events
- **WHEN** a dynamic world is spawned without a parent and the app updates
- **THEN** one event with the instance identifier targets the placeholder entity

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that breaks the behaviour stated in HRF-146
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HRF-146 fails

### Requirement: HRF-147 Instance despawning

When an instance or all instances of a world asset or dynamic world are despawned, the Hearth world instance spawner shall despawn every entity in each affected instance entity map, skipping entities already gone, and forget those instances, at once for the sync calls or at the next spawner run.

Source: Bevy v0.20.1 `crates/bevy_world_serialization/src/world_asset_spawner.rs:256`, `crates/bevy_world_serialization/src/world_asset_spawner.rs:262`, `crates/bevy_world_serialization/src/world_asset_spawner.rs:228`, `crates/bevy_world_serialization/src/world_asset_spawner.rs:218`, `crates/bevy_world_serialization/src/world_asset_spawner.rs:204`.

Host: none; pure MoonBit on native and wasm-gc.

#### Scenario: Acceptance

- **GIVEN** two spawned instances of one world asset
- **WHEN** one instance is despawned and then all instances of the asset are despawned
- **THEN** the first despawn removes only that instance entities and the second removes the rest

#### Scenario: Entity moved out of hierarchy

- **GIVEN** a spawned instance one of whose entities was detached from its parent
- **WHEN** the instance is despawned
- **THEN** the detached entity is despawned too

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that breaks the behaviour stated in HRF-147
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HRF-147 fails

### Requirement: HRF-148 Unregister an instance

When an instance is unregistered, the Hearth world instance spawner shall forget the instance and keep all of its entities in the world.

Source: Bevy v0.20.1 `crates/bevy_world_serialization/src/world_asset_spawner.rs:223`.

Host: none; pure MoonBit on native and wasm-gc.

#### Scenario: Acceptance

- **GIVEN** a spawned instance with three entities
- **WHEN** the instance is unregistered
- **THEN** the three entities still exist and the instance is no longer known

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that breaks the behaviour stated in HRF-148
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HRF-148 fails

### Requirement: HRF-149 Respawn after asset change

When a world asset or dynamic world with spawned instances is modified, the Hearth world instance spawner shall despawn the entities of each instance at the next spawner run and write the instance afresh under its parent, ignoring a modification within the debounce window of an earlier event for that asset.

Source: Bevy v0.20.1 `crates/bevy_world_serialization/src/world_asset_spawner.rs:358`, `crates/bevy_world_serialization/src/world_asset_spawner.rs:388`, `crates/bevy_world_serialization/src/world_asset_spawner.rs:593`, `crates/bevy_world_serialization/src/world_asset_spawner.rs:644`, `crates/bevy_world_serialization/src/lib.rs:169`.

Host: none; pure MoonBit on native and wasm-gc.

#### Scenario: Acceptance

- **GIVEN** an instance under root R of a world asset whose root has children Rectangle and Circle
- **WHEN** the asset is replaced by one whose root has a single Triangle child and the app updates
- **THEN** R has one child root whose only child holds Triangle, and the Rectangle and Circle entities are gone

#### Scenario: Debounced modification

- **GIVEN** a world asset added in the current spawner run
- **WHEN** a modified event for it arrives within the next two spawner runs
- **THEN** the instances are not rewritten for that event

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that breaks the behaviour stated in HRF-149
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HRF-149 fails

### Requirement: HRF-150 World root components

When a world asset root or dynamic world root component is added to or changed on an entity without the other root component, the Hearth world instance spawner shall queue the world as a child spawn of that entity, record the new instance on it and despawn any previous instance.

Source: Bevy v0.20.1 `crates/bevy_world_serialization/src/world_asset_spawner.rs:688`, `crates/bevy_world_serialization/src/world_asset_spawner.rs:692`, `crates/bevy_world_serialization/src/components.rs:23`, `crates/bevy_world_serialization/src/components.rs:41`, `crates/bevy_world_serialization/src/lib.rs:92`.

Host: none; pure MoonBit on native and wasm-gc.

#### Scenario: Acceptance

- **GIVEN** an entity given a dynamic world root component for a loaded dynamic world
- **WHEN** the spawner runs
- **THEN** the world entities are children of that entity, the entity holds a world instance component, and it has transform and visibility components

#### Scenario: Root replaced

- **GIVEN** an entity whose root component already spawned instance I1
- **WHEN** the root component is changed to another loaded handle and the app updates
- **THEN** I1 is despawned and the entity world instance names the new instance

#### Scenario: Root removed

- **GIVEN** an entity with a spawned instance
- **WHEN** its root component is removed
- **THEN** the instance is unregistered and its entities stay in the world

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that breaks the behaviour stated in HRF-150
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HRF-150 fails

### Requirement: HRF-151 World serialization plugin

When the world serialization plugin is added, the Hearth world serializer shall register the world asset and dynamic world asset types, the world asset loader, the instance spawner resource, the root and spawner systems in that order, and root component removal hooks.

Source: Bevy v0.20.1 `crates/bevy_world_serialization/src/lib.rs:59`, `crates/bevy_world_serialization/src/lib.rs:64`, `crates/bevy_world_serialization/src/lib.rs:73`.

Host: none; pure MoonBit on native and wasm-gc.

#### Scenario: Acceptance

- **GIVEN** an app with the asset plugin
- **WHEN** the world serialization plugin is added
- **THEN** the asset types, the loader for scn files and the spawner resource are present

#### Scenario: Serialize feature off

- **GIVEN** a build without the serialize feature
- **WHEN** the plugin is added
- **THEN** it registers nothing

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that breaks the behaviour stated in HRF-151
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HRF-151 fails
