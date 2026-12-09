# Hearth ECS access model

## ADDED Requirements

### Requirement: HEB-033 Read and write compatibility

When two component accesses are compared, the Hearth access model shall report them as compatible exactly in the case that neither access writes a component that the other access reads or writes.

Source: Bevy v0.20.1 `crates/bevy_ecs/src/query/access.rs:433`, `crates/bevy_ecs/src/query/access.rs:295`.

#### Scenario: Acceptance

- **GIVEN** access X reading A and access Y writing A, and access Z reading A
- **WHEN** X is compared with Y and with Z
- **THEN** X and Y are incompatible and X and Z are compatible

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that breaks HEB-033
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HEB-033 fails

### Requirement: HEB-034 Access conflict report

When two accesses are compared for conflicts, the Hearth access model shall report the components that one access writes and the other access reads or writes, or report all components for an unbounded conflict set.

Source: Bevy v0.20.1 `crates/bevy_ecs/src/query/access.rs:447`, `crates/bevy_ecs/src/query/access.rs:451`.

#### Scenario: Acceptance

- **GIVEN** access X writing A and B and access Y reading B and C
- **WHEN** the conflicts of X and Y are requested
- **THEN** the report names exactly B

#### Scenario: Unbounded conflict

- **GIVEN** access X writing all components, access Y reading all components, and access Z reading only A
- **WHEN** the conflicts of X with Y and of X with Z are requested
- **THEN** X and Y report all components, since both sides are unbounded, and X and Z report exactly A

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that breaks HEB-034
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HEB-034 fails

### Requirement: HEB-035 Filter-disjoint accesses

When two filtered accesses have conflicting component accesses, the Hearth access model shall report them compatible exactly in the case that every filter clause of one access is ruled out by every filter clause of the other through a component that one clause requires and the other clause excludes.

Source: Bevy v0.20.1 `crates/bevy_ecs/src/query/access.rs:804`, `crates/bevy_ecs/src/query/access.rs:953`, `crates/bevy_ecs/src/query/access.rs:793`.

#### Scenario: Acceptance

- **GIVEN** query X writing A with B and query Y writing A without B
- **WHEN** X and Y are compared
- **THEN** they are reported compatible

#### Scenario: Contradiction inside one clause

- **GIVEN** query X writing A with B and without B in one clause, and query Y writing A with no filter
- **WHEN** X and Y are compared
- **THEN** they are reported incompatible, since a clause that contradicts itself is not treated as ruled out

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that breaks HEB-035
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HEB-035 fails

### Requirement: HEB-036 System access set

When an access set is compared with another access set, the Hearth access model shall report a conflict exactly in the case that at least one pair of their filtered accesses conflicts.

Source: Bevy v0.20.1 `crates/bevy_ecs/src/query/access.rs:1019`, `crates/bevy_ecs/src/query/access.rs:1024`, `crates/bevy_ecs/src/query/access.rs:1036`.

#### Scenario: Acceptance

- **GIVEN** an access set holding a read of A and a read of resource R
- **WHEN** it is compared with a set that writes resource R
- **THEN** a conflict on R is reported

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that breaks HEB-036
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HEB-036 fails

### Requirement: HEB-037 Component identifier sets

The Hearth component set shall return for union, intersection, difference, subset and disjointness the same results as the operations on the mathematical sets it represents, including complemented sets.

Source: Bevy v0.20.1 `crates/bevy_ecs/src/query/access.rs:140`, `crates/bevy_ecs/src/query/access.rs:160`, `crates/bevy_ecs/src/query/access.rs:180`, `crates/bevy_ecs/src/query/access.rs:201`, `crates/bevy_ecs/src/query/access.rs:212`.

#### Scenario: Acceptance

- **GIVEN** set S = {1, 3} and set T = the complement of {3}
- **WHEN** union, intersection, difference S minus T, subset S of T and disjointness of S and T are computed
- **THEN** the union is all components, the intersection is {1}, the difference is {3}, S is not a subset of T and S and T are not disjoint

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that breaks HEB-037
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HEB-037 fails

### Requirement: HEB-038 Unbounded access iteration

If the components of an access are listed while its read set covers all components except a finite exclusion list, then the Hearth access model shall return an unbounded access error that records whether its reads and its writes are unbounded.

Source: Bevy v0.20.1 `crates/bevy_ecs/src/query/access.rs:535`, `crates/bevy_ecs/src/query/access.rs:560`.

#### Scenario: Acceptance

- **GIVEN** an access that writes all components
- **WHEN** its component list is requested
- **THEN** an unbounded access error is returned

#### Scenario: Read all with an exception

- **GIVEN** an access that reads all components and then removes its read of A
- **WHEN** its component list is requested
- **THEN** an unbounded access error with reads unbounded and writes bounded is returned

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that breaks HEB-038
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HEB-038 fails

### Requirement: HEB-039 Whole-entity access conflicts

When an access that reads or writes whole entities is compared with a component access, the Hearth access model shall report a conflict for each component that one side writes and the other side can read, excluding components named in an except list.

Source: Bevy v0.20.1 `crates/bevy_ecs/src/query/access.rs:447`, `crates/bevy_ecs/src/query/access.rs:182`, `crates/bevy_ecs/src/query/fetch.rs:1538`, `crates/bevy_ecs/src/query/fetch.rs:1540`, `crates/bevy_ecs/src/query/access.rs:311`.

#### Scenario: Acceptance

- **GIVEN** a query reading whole entities and a query writing A
- **WHEN** the two queries are checked for conflicts
- **THEN** a conflict is reported, and none is reported when the whole-entity query excepts A

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that breaks HEB-039
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HEB-039 fails

### Requirement: HEB-040 System-level access

When two system accesses are compared, the Hearth access model shall report a system with no world access as compatible with every system, an exclusive system as conflicting with every system that has shared or exclusive access, and two shared systems as conflicting exactly in the case that their access sets conflict.

Source: Bevy v0.20.1 `crates/bevy_ecs/src/system/access.rs:54`, `crates/bevy_ecs/src/system/access.rs:58`, `crates/bevy_ecs/src/system/access.rs:55`.

#### Scenario: Acceptance

- **GIVEN** a system access N with no world access, an exclusive access X, and shared accesses S1 and S2 that each read A
- **WHEN** the accesses are compared in pairs
- **THEN** N is compatible with X, X conflicts with S1 and with another exclusive access, and S1 is compatible with S2

#### Scenario: Shared write conflict

- **GIVEN** a shared access reading A and a shared access writing A
- **WHEN** the two are compared
- **THEN** they conflict on A

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that breaks HEB-040
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HEB-040 fails

### Requirement: HEB-041 Required shared or exclusive access

If a system requires shared world access while it holds exclusive access, or exclusive access while it holds any other access, then the Hearth access model shall reject the requirement.

Source: Bevy v0.20.1 `crates/bevy_ecs/src/system/access.rs:184`, `crates/bevy_ecs/src/system/access.rs:206`.

#### Scenario: Acceptance

- **GIVEN** a system access that is already exclusive
- **WHEN** shared access is required
- **THEN** the requirement is rejected

#### Scenario: Exclusive after any access

- **GIVEN** one system access that is already shared and another that is already exclusive
- **WHEN** exclusive access is required on each
- **THEN** both requirements are rejected with a B0002 conflict panic

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that breaks HEB-041
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HEB-041 fails
