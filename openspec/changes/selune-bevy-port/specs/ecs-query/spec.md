# Hearth ECS queries, filters and system parameters

## ADDED Requirements

### Requirement: HRT-007 With filter

When a query with a With filter on a component runs, the Hearth query engine shall yield only entities that hold that component.

Source: Bevy v0.20.1 `crates/bevy_ecs/src/query/filter.rs:142`.

#### Scenario: Acceptance

- **GIVEN** entities with and without component T
- **WHEN** a query filtered With T runs
- **THEN** every yielded entity holds T and every entity holding T is yielded

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that ignores the With filter
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HRT-007 fails

### Requirement: HRT-008 Without filter

When a query with a Without filter on a component runs, the Hearth query engine shall yield only entities that lack that component.

Source: Bevy v0.20.1 `crates/bevy_ecs/src/query/filter.rs:253`.

#### Scenario: Acceptance

- **GIVEN** entities with and without component T
- **WHEN** a query filtered Without T runs
- **THEN** no yielded entity holds T

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that treats Without as With
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HRT-008 fails

### Requirement: HRT-009 Or filter

When a query with an Or filter runs, the Hearth query engine shall yield each entity that matches at least one inner filter exactly once.

Source: Bevy v0.20.1 `crates/bevy_ecs/src/query/filter.rs:370`.

#### Scenario: Acceptance

- **GIVEN** an entity that holds both A and B
- **WHEN** a query filtered Or of With A and With B runs
- **THEN** the entity is yielded once

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that yields an entity once per matching inner filter
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HRT-009 fails

### Requirement: HRT-010 Single query errors

If a single-item query matches zero entities or more than one entity, then the Hearth query engine shall return the matching no-entities or multiple-entities error.

Source: Bevy v0.20.1 `crates/bevy_ecs/src/system/query.rs:2213`, `crates/bevy_ecs/src/system/query.rs:2242`.

#### Scenario: Acceptance

- **GIVEN** a world with zero matching entities and a world with two matching entities
- **WHEN** single is evaluated on each
- **THEN** the first returns the no-entities error and the second the multiple-entities error

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that returns the first match when two entities match
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HRT-010 fails

### Requirement: HRT-011 Get on a non-matching entity

If a query is asked for an entity that does not match it, then the Hearth query engine shall return an entity error instead of an item.

Source: Bevy v0.20.1 `crates/bevy_ecs/src/system/query.rs:1722`.

#### Scenario: Acceptance

- **GIVEN** an entity without component T
- **WHEN** a query over T is asked for that entity
- **THEN** the call returns an entity error

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that returns a default item for a non-matching entity
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HRT-011 fails

### Requirement: HRT-012 Conflicting access is rejected

If a query requests exclusive access to a component together with another access to the same component, then the Hearth system builder shall reject the query.

Source: Bevy v0.20.1 `crates/bevy_ecs/src/query/fetch.rs:1953`.

#### Scenario: Acceptance

- **GIVEN** a query that reads and writes component T
- **WHEN** the system is built
- **THEN** the builder rejects it with an access conflict

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that accepts aliasing shared and exclusive access
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HRT-012 fails

### Requirement: HRT-013 Missing resource parameter

If a system parameter requires a resource that does not exist, then the Hearth scheduler shall report a parameter validation error instead of running the system.

Source: Bevy v0.20.1 `crates/bevy_ecs/src/system/system_param.rs:713`.

#### Scenario: Acceptance

- **GIVEN** a system that takes resource R and a world without R
- **WHEN** the schedule runs
- **THEN** the system body does not run and a parameter validation error is reported

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that runs the system with a default resource
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HRT-013 fails

### Requirement: HRT-014 Local parameter state

The Hearth Local parameter shall keep one value per system across the runs of that system.

Source: Bevy v0.20.1 `crates/bevy_ecs/src/system/system_param.rs:1004`.

#### Scenario: Acceptance

- **GIVEN** two systems that each increment their own Local counter
- **WHEN** the schedule runs three times
- **THEN** each counter reads three

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that shares one Local value between systems
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HRT-014 fails
