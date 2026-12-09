# Hearth ECS resources

## ADDED Requirements

### Requirement: HEA-108 Resource scope

When a resource scope runs, the Hearth world shall remove the resource for the duration of the closure and, after the closure returns, reinsert it on the same resource entity, provided that entity still exists, with the changes made by the closure and its added and changed ticks set to the change tick at reinsertion.

Source: Bevy v0.20.1 `bevy_ecs/src/world/mod.rs:2907` (behaviour, take), `bevy_ecs/src/world/mod.rs:2975` (behaviour, reinsert at the current change tick); type or entry point `bevy_ecs/src/world/mod.rs:2876`.

Known Bevy quirk: the doc note says a resource is not reinserted after clear_resources inside the scope, but clear_resources only removes the component and keeps the resource entity, so the guard reinserts it, as test resource_scope_resources_cleared pins, `bevy_ecs/src/world/mod.rs:2872`, `bevy_ecs/src/world/mod.rs:3457`, `bevy_ecs/src/lib.rs:1608`.

Targets: MoonBit native and wasm-gc. Bridge ops: none (host-free).

#### Scenario: Acceptance

- **GIVEN** a world with resource R(0)
- **WHEN** a scope sets R to 1, checks R inside the scope and advances the change tick
- **THEN** R is absent inside the scope, R(1) is present afterwards, and its added and last-changed ticks equal the world change tick after the scope

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that leaves R in the world during the scope
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HEA-108 fails

Bevy tests used as scenario evidence: `resource_scope`, `resource_scope_resources_cleared`, `resource_query_after_resource_scope`, `resource_scope_ticks`, `entity_mut_resource_scope`.

### Requirement: HEA-109 Resource scope on a missing resource

If a resource scope is requested through the fallible call for an absent resource, then the Hearth world shall return no value without running the closure.

Source: Bevy v0.20.1 `bevy_ecs/src/world/mod.rs:2901` (behaviour); type or entry point `bevy_ecs/src/world/mod.rs:2894`.

Targets: MoonBit native and wasm-gc. Bridge ops: none (host-free).

#### Scenario: Acceptance

- **GIVEN** a world without resource R
- **WHEN** a fallible scope over R runs
- **THEN** no value is returned and the closure did not run

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that runs the closure with a default R
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HEA-109 fails

### Requirement: HEA-110 Resource scope on a failing closure

If the closure of a resource scope raises an error, then the Hearth world shall reinsert the resource with the changes made by the closure before the error propagates to the caller.

Source: Bevy v0.20.1 `bevy_ecs/src/world/mod.rs:2920` (behaviour); type or entry point `bevy_ecs/src/world/mod.rs:2894`.

Targets: MoonBit native and wasm-gc. Bridge ops: none (host-free).

#### Scenario: Acceptance

- **GIVEN** a world with resource R(0)
- **WHEN** a scope sets R to 1 and then raises an error
- **THEN** the error reaches the caller and R(1) is present

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that loses R when the closure raises an error
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HEA-110 fails

### Requirement: HEA-111 Init does not overwrite

If a resource is initialised while a value of that resource already exists, then the Hearth world shall keep the existing value without constructing a default.

Source: Bevy v0.20.1 `bevy_ecs/src/world/mod.rs:2015` (behaviour); type or entry point `bevy_ecs/src/world/mod.rs:2045`.

Targets: MoonBit native and wasm-gc. Bridge ops: none (host-free).

#### Scenario: Acceptance

- **GIVEN** a world with resource R(5) whose default is R(0) and whose default constructor counts calls
- **WHEN** R is initialised
- **THEN** R holds 5 and the default constructor was not called

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that replaces R with its default
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HEA-111 fails

Bevy tests used as scenario evidence: `init_resource_does_not_overwrite`, `init_non_send_does_not_overwrite`.

### Requirement: HEA-112 Resource change detection

The Hearth world shall report as added or changed exactly those existing resources whose added or changed tick is newer than the last change tick of the world.

Source: Bevy v0.20.1 `bevy_ecs/src/world/mod.rs:2247` (behaviour); type or entry point `bevy_ecs/src/world/mod.rs:2234`.

Targets: MoonBit native and wasm-gc. Bridge ops: none (host-free).

#### Scenario: Acceptance

- **GIVEN** resource R inserted before the last change tick, resource S mutated after it, and resource type T registered but absent
- **WHEN** added and changed states are read
- **THEN** R reports neither, S reports changed, and T reports neither

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that reports every resource as changed
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HEA-112 fails

### Requirement: HEA-113 Resources live on resource entities

When a resource is inserted, the Hearth world shall store it on the one resource entity that holds the resource marker for that resource, reusing that entity after the resource is removed and reinserted, and return that entity from the resource-entity lookup.

Source: Bevy v0.20.1 `bevy_ecs/src/world/mod.rs:3087` (behaviour); type or entry point `bevy_ecs/src/world/mod.rs:2450`.

Targets: MoonBit native and wasm-gc. Bridge ops: none (host-free).

#### Scenario: Acceptance

- **GIVEN** an empty world
- **WHEN** resource R is inserted twice, then removed and inserted again, and only registered resource type S is looked up
- **THEN** one entity holds R and the resource marker throughout, the spawned entity count rises by one only, the resource-entity lookup of R returns that entity, and the lookup of S returns no entity

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that spawns a new resource entity on each insert
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HEA-113 fails

Bevy tests used as scenario evidence: `unique_resource_entities`, `is_resource_presence`, `world_resource_entity`.

### Requirement: HEA-114 Fallible access to a missing resource

If a resource is absent, then the Hearth world shall return no value or a resource-fetch error from each fallible resource accessor.

Source: Bevy v0.20.1 `bevy_ecs/src/world/unsafe_world_cell.rs:520` (behaviour); type or entry point `bevy_ecs/src/world/error.rs:66`.

Targets: MoonBit native and wasm-gc. Bridge ops: none (host-free).

#### Scenario: Acceptance

- **GIVEN** a world where resource type R was never registered and resource type S was inserted and then removed
- **WHEN** R and S are fetched through the fallible read and write accessors
- **THEN** all four calls return no value

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that returns a default R
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HEA-114 fails

### Requirement: HEA-115 Resources by component id

When a resource is inserted, read, written or removed by component id, the Hearth world shall act on the same stored resource as the typed call for that id, report true for a removal that removed a value and false otherwise, and return no value for a mutable fetch by id of an immutable resource.

Source: Bevy v0.20.1 `bevy_ecs/src/world/unsafe_world_cell.rs:520` (behaviour, read by id), `bevy_ecs/src/world/unsafe_world_cell.rs:611` (behaviour, mutable fetch by id of an immutable resource gives no value), `bevy_ecs/src/world/mod.rs:3819` (behaviour, removal by id reports a bool); type or entry point `bevy_ecs/src/world/mod.rs:3554`.

Targets: MoonBit native and wasm-gc. Bridge ops: none (host-free).

#### Scenario: Acceptance

- **GIVEN** a resource R inserted by type and an immutable resource I inserted by type
- **WHEN** R is read by its component id, mutated by id and removed by id, R is removed by id a second time, and I is fetched mutably by id
- **THEN** each call on R sees the same value as the typed calls, the first removal reports true and the second reports false, and the mutable fetch of I returns no value

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that reads a different store for by-id calls
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HEA-115 fails

Bevy tests used as scenario evidence: `get_multiple_dynamic_resources`, `get_resource_by_id`, `get_resource_mut_by_id`, `iter_resources`, `iter_resources_mut`.

### Requirement: HEA-116 Filtered resources

The Hearth filtered resources view shall return each resource that exists and that its access set grants the needed access to, and a not-registered, no-access, does-not-exist or, for a mutable fetch of an immutable resource, immutable fetch error for any other request.

Source: Bevy v0.20.1 `bevy_ecs/src/world/filtered_resource.rs:161` (behaviour, read), `bevy_ecs/src/world/filtered_resource.rs:495` (behaviour, mutable fetch with immutable error at 510); type or entry point `bevy_ecs/src/world/filtered_resource.rs:122`.

Targets: MoonBit native and wasm-gc. Bridge ops: none (host-free).

#### Scenario: Acceptance

- **GIVEN** resources R and S, a resource type U never registered, a removed resource type T, and a filtered view that declares read access to R and T
- **WHEN** R, S, T and U are read through the view
- **THEN** R is returned, S gives a no-access error, T gives a does-not-exist error, U gives a not-registered error, and a mutable view with write access to an existing immutable resource I gives an immutable error when I is fetched mutably

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that grants access to S
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HEA-116 fails

### Requirement: HEA-238 Resource inserted inside its own scope

If the closure of a resource scope inserts a value of the scoped resource, then the Hearth world shall stop with a panic in debug builds, and in release builds log a warning and overwrite the inserted value with the scoped value at the end of the scope.

Source: Bevy v0.20.1 `bevy_ecs/src/world/mod.rs:2934` (behaviour: debug panic at `mod.rs:2946`, release warning at `mod.rs:2957`); type or entry point `bevy_ecs/src/world/mod.rs:2894`.
Split from HEA-108 in the second correction pass. Copied from Bevy under ruling Q5-rule: the comment at `world/mod.rs:2930` documents the debug panic and the release overwrite as intended.

Targets: MoonBit native and wasm-gc. Bridge ops: none (host-free).

#### Scenario: Acceptance

- **GIVEN** a world with resource R(0), built once in debug mode and once in release mode
- **WHEN** a resource scope for R inserts R(5) inside the closure, sets the scoped value to 1 and returns
- **THEN** the debug build stops with a panic that names R, and the release build logs one warning that names R and holds R(1) after the scope

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that keeps the value inserted inside the scope in release builds
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HEA-238 fails
