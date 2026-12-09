# Hearth ECS queries

## ADDED Requirements

### Requirement: HEB-001 Query iteration visits each match once

When a query is iterated, the Hearth query engine shall yield the item of each entity that matches the query data and filter exactly once.

Source: Bevy v0.20.1 `crates/bevy_ecs/src/query/iter.rs:3158`, `crates/bevy_ecs/src/query/iter.rs:3182`, `crates/bevy_ecs/src/system/query.rs:678`.

#### Scenario: Acceptance

- **GIVEN** a world with five entities of which three hold component A
- **WHEN** a query for A is iterated
- **THEN** the iteration yields exactly the three matching items, each once

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that breaks HEB-001
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HEB-001 fails

### Requirement: HEB-002 Read-only query view

When a mutable query is converted to its read-only form, the Hearth query engine shall yield the same entities with read-only items.

Source: Bevy v0.20.1 `crates/bevy_ecs/src/system/query.rs:550`, `crates/bevy_ecs/src/system/query.rs:578`, `crates/bevy_ecs/src/query/state.rs:127`.

#### Scenario: Acceptance

- **GIVEN** a query with mutable access to A over three entities
- **WHEN** the query is converted to its read-only form and iterated
- **THEN** the same three entities are yielded and the items allow no mutation

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that breaks HEB-002
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HEB-002 fails

### Requirement: HEB-003 Query state tracks new archetypes

When an archetype that matches a query is created after the query state was built, the Hearth query engine shall include the entities of that archetype from the next non-manual use of the query state, which refreshes its archetype cache.

Source: Bevy v0.20.1 `crates/bevy_ecs/src/query/state.rs:355`, `crates/bevy_ecs/src/query/state.rs:602`, `crates/bevy_ecs/src/query/state.rs:647`.

#### Scenario: Acceptance

- **GIVEN** a query state for A built while only archetype (A) exists
- **WHEN** an entity with (A, B) is spawned and the query state is iterated again
- **THEN** the new entity is yielded

#### Scenario: Manual iteration without an archetype update

- **GIVEN** a query state for A built while only archetype (A) exists and a new entity with (A, B)
- **WHEN** the query state is iterated with a manual method before its archetypes are updated
- **THEN** the new entity is not yielded

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that breaks HEB-003
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HEB-003 fails

### Requirement: HEB-004 Query state bound to one world

If a query state is used with a world other than the world that created it, then the Hearth query engine shall panic with a mismatched world message.

Source: Bevy v0.20.1 `crates/bevy_ecs/src/query/state.rs:636`, `crates/bevy_ecs/src/query/state.rs:633`.

#### Scenario: Acceptance

- **GIVEN** a query state created from world W1
- **WHEN** the query state is used to read world W2
- **THEN** the read panics with a mismatched world message

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that breaks HEB-004
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HEB-004 fails

### Requirement: HEB-005 Query get on a matching entity

When a query is asked for an entity that matches it, the Hearth query engine shall return the item of that entity.

Source: Bevy v0.20.1 `crates/bevy_ecs/src/system/query.rs:1877`, `crates/bevy_ecs/src/system/query.rs:1915`, `crates/bevy_ecs/src/system/query.rs:1928`.

#### Scenario: Acceptance

- **GIVEN** an entity E that holds A(7)
- **WHEN** a query for A is asked for E
- **THEN** the result is the item A(7)

#### Scenario: Entity that does not match

- **GIVEN** an entity E2 that lacks A and a despawned entity E3
- **WHEN** a query for A is asked for E2 and then for E3
- **THEN** E2 gives a query-does-not-match error and E3 gives a not-spawned error

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that breaks HEB-005
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HEB-005 fails

### Requirement: HEB-006 Query get many in input order

When a query is asked for several entities that all match it, the Hearth query engine shall return their items in the order of the requested entities.

Source: Bevy v0.20.1 `crates/bevy_ecs/src/system/query.rs:2177`, `crates/bevy_ecs/src/system/query.rs:1776`.

#### Scenario: Acceptance

- **GIVEN** entities E1, E2 and E3 holding A(1), A(2) and A(3)
- **WHEN** a query for A is asked for [E3, E1]
- **THEN** the result is [A(3), A(1)]

#### Scenario: Read-only get many with a repeated entity

- **GIVEN** an entity E1 holding A(1)
- **WHEN** a read-only query for A is asked for [E1, E1]
- **THEN** the result is [A(1), A(1)] and no error is returned

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that breaks HEB-006
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HEB-006 fails

### Requirement: HEB-007 Mutable get many rejects duplicates

If a mutable query is asked for a list of entities that contains the same entity twice, then the Hearth query engine shall return an aliased mutability error.

Source: Bevy v0.20.1 `crates/bevy_ecs/src/system/query.rs:2107`, `crates/bevy_ecs/src/system/query.rs:2108`.

#### Scenario: Acceptance

- **GIVEN** an entity E that holds A
- **WHEN** a mutable query for A is asked for [E, E]
- **THEN** the result is an aliased mutability error and no item is returned

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that breaks HEB-007
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HEB-007 fails

### Requirement: HEB-008 Query count emptiness and membership

When a query is asked for its count, its emptiness or whether it contains an entity, the Hearth query engine shall answer from the same entity set that iteration yields.

Source: Bevy v0.20.1 `crates/bevy_ecs/src/system/query.rs:2423`, `crates/bevy_ecs/src/system/query.rs:2356`, `crates/bevy_ecs/src/system/query.rs:2391`.

#### Scenario: Acceptance

- **GIVEN** a query whose iteration yields two entities E1 and E2
- **WHEN** count, is_empty and contains(E3) are evaluated
- **THEN** count is 2, is_empty is false and contains(E3) is false

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that breaks HEB-008
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HEB-008 fails

### Requirement: HEB-009 Query combinations

When the K-combinations of a query are iterated, the Hearth query engine shall yield each set of K distinct matching entities exactly once.

Source: Bevy v0.20.1 `crates/bevy_ecs/src/query/iter.rs:2878`, `crates/bevy_ecs/src/query/iter.rs:2831`.

#### Scenario: Acceptance

- **GIVEN** a query that matches four entities
- **WHEN** the 2-combinations are iterated
- **THEN** exactly six distinct pairs are yielded

#### Scenario: Zero-size combinations

- **GIVEN** a query that matches four entities
- **WHEN** combinations of size 0 are requested
- **THEN** the request panics

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that breaks HEB-009
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HEB-009 fails

### Requirement: HEB-010 Query over an entity list

When a query iterates a list of entities, the Hearth query engine shall yield one result per listed entity in list order, holding the item of each matching entity and a query entity error for each entity that does not match.

Source: Bevy v0.20.1 `crates/bevy_ecs/src/query/iter.rs:1568`, `crates/bevy_ecs/src/query/iter.rs:1523`, `crates/bevy_ecs/src/query/iter.rs:2237`.

#### Scenario: Acceptance

- **GIVEN** entities E1 and E3 that hold A and an entity E2 that lacks A
- **WHEN** a query for A iterates the list [E3, E2, E1]
- **THEN** the results are the item of E3, a query entity error for E2 and the item of E1

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that breaks HEB-010
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HEB-010 fails

### Requirement: HEB-011 Matched entity-list iteration

When a matched entity-list iterator is advanced, the Hearth query engine shall yield the items of the listed entities that match the query in list order and skip the entities that do not match.

Source: Bevy v0.20.1 `crates/bevy_ecs/src/query/iter.rs:2408`, `crates/bevy_ecs/src/query/iter.rs:1620`.

#### Scenario: Acceptance

- **GIVEN** entities E1 and E3 that hold A and an entity E2 that lacks A
- **WHEN** the matched iterator over [E3, E2, E1] is collected
- **THEN** the items of E3 then E1 are yielded

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that breaks HEB-011
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HEB-011 fails

### Requirement: HEB-012 Unwrapped entity list iteration

If an unwrapped entity-list iterator reaches an entity that does not match the query, then the Hearth query engine shall panic with the query entity error for that entity.

Source: Bevy v0.20.1 `crates/bevy_ecs/src/query/iter.rs:2308`, `crates/bevy_ecs/src/query/iter.rs:1614`.

#### Scenario: Acceptance

- **GIVEN** a list [E1, E2] where E2 does not match a query for A
- **WHEN** the unwrapped entity-list iterator is advanced past E1
- **THEN** the second step panics with a query entity error naming E2

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that breaks HEB-012
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HEB-012 fails

### Requirement: HEB-013 Sorted query iteration

When a query iterator that has not been advanced is sorted with a key lens, the Hearth query engine shall yield every item in the order its key or comparator gives and, for the stable variants, keep the iteration order of items with equal keys.

Source: Bevy v0.20.1 `crates/bevy_ecs/src/query/iter.rs:1026`, `crates/bevy_ecs/src/query/iter.rs:588`, `crates/bevy_ecs/src/query/iter.rs:730`.

Known Bevy quirk: sorted iteration uses the world change ticks, not the iterator's last_run and this_run, `crates/bevy_ecs/src/query/iter.rs:1040`.

#### Scenario: Acceptance

- **GIVEN** entities holding A(2.0), A(0.5) and A(1.0)
- **WHEN** a query for A is iterated through sort_by on the value
- **THEN** the items are yielded as 0.5, 1.0, 2.0

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that breaks HEB-013
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HEB-013 fails

### Requirement: HEB-014 Sort after advancing

If a query iterator over a non-empty query is sorted after it has been advanced, then the Hearth query engine shall panic.

Source: Bevy v0.20.1 `crates/bevy_ecs/src/query/iter.rs:1010`, `crates/bevy_ecs/src/query/iter.rs:1011`.

#### Scenario: Acceptance

- **GIVEN** a query over three entities whose iterator has yielded one item
- **WHEN** sort is called on the iterator
- **THEN** the sort is rejected with a panic

#### Scenario: Sort after advancing an empty query

- **GIVEN** a query that matches no entity whose iterator next was called once
- **WHEN** sort is called on the iterator
- **THEN** no panic occurs and the sorted iterator yields nothing

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that breaks HEB-014
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HEB-014 fails

### Requirement: HEB-015 Parallel query iteration

When a query is iterated with par_iter, the Hearth query engine shall call the given function exactly once for each matching item.

Source: Bevy v0.20.1 `crates/bevy_ecs/src/query/par_iter.rs:120`, `crates/bevy_ecs/src/query/par_iter.rs:100`, `crates/bevy_ecs/src/query/state.rs:1427`.

#### Scenario: Acceptance

- **GIVEN** a query that matches 1000 entities and a counter
- **WHEN** par_iter calls a function that increments the counter
- **THEN** the counter equals 1000 and each entity was visited once

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that breaks HEB-015
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HEB-015 fails

### Requirement: HEB-016 Contiguous query iteration

When a dense query is iterated contiguously, the Hearth query engine shall yield one column slice per non-empty matched table so that the slices together cover every matching entity once.

Source: Bevy v0.20.1 `crates/bevy_ecs/src/query/iter.rs:1177`, `crates/bevy_ecs/src/query/iter.rs:1181`, `crates/bevy_ecs/src/query/iter.rs:1203`.

#### Scenario: Acceptance

- **GIVEN** two tables with 3 and 4 entities that hold A
- **WHEN** a contiguous iteration over A runs
- **THEN** two slices of lengths 3 and 4 are yielded

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that breaks HEB-016
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HEB-016 fails

### Requirement: HEB-017 Contiguous iteration of a sparse query

If contiguous iteration is requested for a query that is not dense, then the Hearth query engine shall return a query-not-dense error.

Source: Bevy v0.20.1 `crates/bevy_ecs/src/system/query.rs:1577`, `crates/bevy_ecs/src/query/iter.rs:1157`.

#### Scenario: Acceptance

- **GIVEN** a query over a sparse-set component
- **WHEN** contiguous iteration is requested
- **THEN** the request returns a query-not-dense error

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that breaks HEB-017
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HEB-017 fails

### Requirement: HEB-018 Query transmute to a subset

When a query is transmuted to query data whose access is covered by the original access, the Hearth query engine shall yield the entities of the archetypes the original query matched with items of the new shape, without applying the original non-archetypal filters.

Source: Bevy v0.20.1 `crates/bevy_ecs/src/query/state.rs:758`, `crates/bevy_ecs/src/query/state.rs:729`, `crates/bevy_ecs/src/system/query.rs:2704`.

#### Scenario: Acceptance

- **GIVEN** a query for (Entity, A, B) over three entities
- **WHEN** the query is transmuted to a lens over A and iterated
- **THEN** three A items are yielded

#### Scenario: Transmute drops a change filter

- **GIVEN** a query for A with a Changed A filter, where only E1 of E1 and E2 changed since the last run
- **WHEN** the query is transmuted to a lens over A without a filter and iterated
- **THEN** both E1 and E2 are yielded

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that breaks HEB-018
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HEB-018 fails

### Requirement: HEB-019 Query transmute beyond the original access

If a transmute requests data or mutability that the original query does not have, then the Hearth query engine shall panic.

Source: Bevy v0.20.1 `crates/bevy_ecs/src/query/state.rs:729`, `crates/bevy_ecs/src/query/state.rs:715`.

#### Scenario: Acceptance

- **GIVEN** a read-only query for A
- **WHEN** it is transmuted to mutable A, or to B
- **THEN** the transmute panics

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that breaks HEB-019
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HEB-019 fails

### Requirement: HEB-020 Query join

When two queries are joined, the Hearth query engine shall yield the entities of the archetypes that both queries match, applying only the filter of the joined query and not the non-archetypal filters of the originals.

Source: Bevy v0.20.1 `crates/bevy_ecs/src/query/state.rs:884`, `crates/bevy_ecs/src/query/state.rs:885`, `crates/bevy_ecs/src/system/query.rs:2864`.

#### Scenario: Acceptance

- **GIVEN** query Q1 matching E1 and E2 and query Q2 matching E2 and E3
- **WHEN** Q1 and Q2 are joined and iterated
- **THEN** only E2 is yielded

#### Scenario: Join drops a change filter

- **GIVEN** query Q1 for A with a Changed A filter where only E1 changed, and query Q2 for B, with E1 and E2 holding A and B
- **WHEN** Q1 and Q2 are joined without a filter and iterated
- **THEN** both E1 and E2 are yielded

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that breaks HEB-020
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HEB-020 fails

### Requirement: HEB-021 Query join beyond the combined access

If a join requests data or a filter that neither joined query accesses, mutable data after a read-only query, or queries built on different worlds, then the Hearth query engine shall panic.

Source: Bevy v0.20.1 `crates/bevy_ecs/src/query/state.rs:868`, `crates/bevy_ecs/src/query/state.rs:843`, `crates/bevy_ecs/src/query/state.rs:818`.

#### Scenario: Acceptance

- **GIVEN** two read-only queries for A and B
- **WHEN** they are joined into a query that requests C or mutable A
- **THEN** the join panics

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that breaks HEB-021
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HEB-021 fails

### Requirement: HEB-022 Dynamic query builder

When a query is built from component identifiers with the query builder, the Hearth query builder shall produce a query that matches the same entities as the static query with the same terms.

Source: Bevy v0.20.1 `crates/bevy_ecs/src/query/builder.rs:151`, `crates/bevy_ecs/src/query/builder.rs:163`, `crates/bevy_ecs/src/query/state.rs:318`.

#### Scenario: Acceptance

- **GIVEN** a query builder with terms with A, without B and optional C given by component identifiers
- **WHEN** the built query and the equivalent static query are iterated
- **THEN** both yield the same entities

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that breaks HEB-022
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HEB-022 fails

### Requirement: HEB-023 Optional query data

When a query requests an optional component, the Hearth query engine shall yield none for each matching entity that lacks the component.

Source: Bevy v0.20.1 `crates/bevy_ecs/src/query/fetch.rs:3343`, `crates/bevy_ecs/src/query/fetch.rs:3249`, `crates/bevy_ecs/src/query/fetch.rs:3309`.

#### Scenario: Acceptance

- **GIVEN** entities E1 holding A and B and E2 holding only A
- **WHEN** a query for (A, optional B) is iterated
- **THEN** E1 yields some B and E2 yields none

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that breaks HEB-023
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HEB-023 fails

### Requirement: HEB-024 Has query data

When a query requests Has of a component, the Hearth query engine shall yield true for entities that hold the component and false for the others without filtering any entity.

Source: Bevy v0.20.1 `crates/bevy_ecs/src/query/fetch.rs:3557`, `crates/bevy_ecs/src/query/fetch.rs:3494`, `crates/bevy_ecs/src/query/fetch.rs:3531`.

#### Scenario: Acceptance

- **GIVEN** entities E1 holding A and B and E2 holding only A
- **WHEN** a query for (A, Has B) is iterated
- **THEN** E1 yields true, E2 yields false and both are yielded

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that breaks HEB-024
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HEB-024 fails

### Requirement: HEB-025 AnyOf query data

When a query requests AnyOf over a component tuple, the Hearth query engine shall yield every entity that holds at least one component of the tuple, with none for each absent member.

Source: Bevy v0.20.1 `crates/bevy_ecs/src/query/fetch.rs:3851`, `crates/bevy_ecs/src/query/fetch.rs:3909`, `crates/bevy_ecs/src/query/fetch.rs:3901`.

#### Scenario: Acceptance

- **GIVEN** entities holding A, B, both or neither
- **WHEN** a query for AnyOf (A, B) is iterated
- **THEN** the three entities holding A or B are yielded and the fourth is not

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that breaks HEB-025
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HEB-025 fails

### Requirement: HEB-026 Spawn details query data

When a query requests spawn details, the Hearth query engine shall yield the tick at which each entity was spawned and, with the track_location feature enabled, the source location that spawned it.

Source: Bevy v0.20.1 `crates/bevy_ecs/src/query/fetch.rs:905`, `crates/bevy_ecs/src/query/fetch.rs:792`.

#### Scenario: Acceptance

- **GIVEN** an entity spawned at tick T from source location L
- **WHEN** a query for spawn details is iterated
- **THEN** the item reports tick T, is_spawned_after(T-1) true, and location L when the track_location feature is enabled (no location otherwise)

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that breaks HEB-026
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HEB-026 fails

### Requirement: HEB-027 Spawned filter

When a system runs a query with the Spawned filter, the Hearth query engine shall yield only entities spawned after the previous run of that system.

Source: Bevy v0.20.1 `crates/bevy_ecs/src/query/filter.rs:1311`, `crates/bevy_ecs/src/query/filter.rs:1308`.

#### Scenario: Acceptance

- **GIVEN** a system with a Spawned query that ran once, then one new entity
- **WHEN** the system runs again
- **THEN** only the new entity is yielded

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that breaks HEB-027
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HEB-027 fails

### Requirement: HEB-028 Allow filter bypasses default filters

When a query includes Allow of a component that a default query filter excludes, the Hearth query engine shall drop that default exclusion and yield matching entities whether or not they hold that component.

Source: Bevy v0.20.1 `crates/bevy_ecs/src/entity_disabling.rs:228`, `crates/bevy_ecs/src/query/filter.rs:651`.

#### Scenario: Acceptance

- **GIVEN** a disabled entity E, an enabled entity E2 and a default query filter that excludes disabled entities
- **WHEN** a query for Entity with Allow of the disabled marker is iterated
- **THEN** both E and E2 are yielded

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that breaks HEB-028
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HEB-028 fails

### Requirement: HEB-029 Nested query data

When a query data item contains a nested read-only query, the Hearth query engine shall give each outer item that query over the whole world, register its access with the system access, and never exclude an outer entity because of it.

Source: Bevy v0.20.1 `crates/bevy_ecs/src/query/fetch.rs:3167`, `crates/bevy_ecs/src/query/fetch.rs:3102`, `crates/bevy_ecs/src/query/fetch.rs:3125`.

#### Scenario: Acceptance

- **GIVEN** a query whose item holds a nested query for B, over E1 holding A and B and E2 holding only A
- **WHEN** the outer query for A is iterated and each item runs the nested query
- **THEN** both E1 and E2 are yielded and each nested query yields every entity holding B

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that breaks HEB-029
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HEB-029 fails

### Requirement: HEB-030 Query data records

The Hearth query engine shall accept a record type whose fields are query data terms as query data and yield one record per matching entity.

Source: Bevy v0.20.1 `crates/bevy_ecs/macros/src/query_data.rs:549`, `crates/bevy_ecs/macros/src/query_data.rs:542`.

#### Scenario: Acceptance

- **GIVEN** a record with fields entity, A and optional B
- **WHEN** a query for the record is iterated
- **THEN** each item fills the fields from one entity

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that breaks HEB-030
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HEB-030 fails

### Requirement: HEB-031 Single parameter

If a Single parameter matches zero entities or more than one entity, then the Hearth scheduler shall skip the system without reporting an error.

Source: Bevy v0.20.1 `crates/bevy_ecs/src/system/system_param.rs:382`, `crates/bevy_ecs/src/system/system_param.rs:385`, `crates/bevy_ecs/src/system/system.rs:400`.

#### Scenario: Acceptance

- **GIVEN** a system with a Single parameter for A and two entities holding A
- **WHEN** the schedule runs
- **THEN** the system body does not run and no error reaches the error handler

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that breaks HEB-031
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HEB-031 fails

### Requirement: HEB-032 Populated parameter

If a Populated parameter matches no entity, then the Hearth scheduler shall skip the system without reporting an error.

Source: Bevy v0.20.1 `crates/bevy_ecs/src/system/system_param.rs:428`, `crates/bevy_ecs/src/system/system_param.rs:427`, `crates/bevy_ecs/src/system/system.rs:400`.

#### Scenario: Acceptance

- **GIVEN** a system with a Populated parameter for A and no entity holding A
- **WHEN** the schedule runs
- **THEN** the system body does not run and no error reaches the error handler

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that breaks HEB-032
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HEB-032 fails

### Requirement: HEB-268 Native parallel query batches

Where the target is native and the multi_threaded feature is enabled, when a parallel query iteration runs, the Hearth query engine shall run the matched items in batches of the computed batch size (at least 1) as compute task pool tasks with one init call per batch, and with a single-thread pool run every item on the calling thread with one init call.

Source: Bevy v0.20.1 `crates/bevy_ecs/src/query/par_iter.rs:103`, `crates/bevy_ecs/src/query/par_iter.rs:117`, `crates/bevy_ecs/src/query/par_iter.rs:134`, `crates/bevy_ecs/src/query/state.rs:1620`.

Ruling: council Q1/EXC-HEB-001 (modify) and Q2; the native half is required, pending the C FFI thread and GC probe; a measured probe failure narrows it through EXC-HEB-001.

#### Scenario: Acceptance

- **GIVEN** a native build with the multi_threaded feature, a compute task pool of 4 threads, a fixed batching strategy of size 10 and 100 entities in one table matching the query
- **WHEN** par_iter runs for_each_init with an init function that counts its calls
- **THEN** the init function is called 10 times and every entity is visited once

#### Scenario: Single thread

- **GIVEN** the same build with a compute task pool of 1 thread
- **WHEN** par_iter runs for_each_init over the 100 entities
- **THEN** the init function is called once and every item is visited on the calling thread

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that breaks HEB-268
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HEB-268 fails
