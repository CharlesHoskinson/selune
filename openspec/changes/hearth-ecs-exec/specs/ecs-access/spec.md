# Hearth ECS access model

## ADDED Requirements

### Requirement: HEB-033 Read and write compatibility

When two component accesses are compared, the Hearth access model shall report them as compatible exactly in the case that neither access writes a component that the other access reads or writes.

Source: Bevy v0.20.1 `crates/bevy_ecs/src/query/access.rs:227`, `crates/bevy_ecs/src/query/access.rs:430`.

#### Scenario: Acceptance

- **GIVEN** access X reading A and access Y writing A, and access Z reading A
- **WHEN** X is compared with Y and with Z
- **THEN** X and Y are incompatible and X and Z are compatible

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that breaks HEB-033
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HEB-033 fails

### Requirement: HEB-034 Access conflict report

When two accesses conflict, the Hearth access model shall report the set of conflicting component identifiers, or report all components for an access that covers every component.

Source: Bevy v0.20.1 `crates/bevy_ecs/src/query/access.rs:444`, `crates/bevy_ecs/src/query/access.rs:650`.

#### Scenario: Acceptance

- **GIVEN** access X writing A and B and access Y reading B and C
- **WHEN** the conflicts of X and Y are requested
- **THEN** the report names exactly B

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that breaks HEB-034
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HEB-034 fails

### Requirement: HEB-035 Filter-disjoint accesses

When two filtered accesses have filters that no single entity can satisfy together, the Hearth access model shall report them compatible even when their component accesses conflict.

Source: Bevy v0.20.1 `crates/bevy_ecs/src/query/access.rs:609`, `crates/bevy_ecs/src/query/access.rs:916`.

#### Scenario: Acceptance

- **GIVEN** query X writing A with B and query Y writing A without B
- **WHEN** X and Y are compared
- **THEN** they are reported compatible

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that breaks HEB-035
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HEB-035 fails

### Requirement: HEB-036 System access set

When an access set is compared with another access set, the Hearth access model shall report a conflict exactly in the case that some pair of their filtered accesses conflicts.

Source: Bevy v0.20.1 `crates/bevy_ecs/src/query/access.rs:965`, `crates/bevy_ecs/src/query/access.rs:996`.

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

Source: Bevy v0.20.1 `crates/bevy_ecs/src/query/access.rs:1140`, `crates/bevy_ecs/src/query/access.rs:13`.

#### Scenario: Acceptance

- **GIVEN** set S = {1, 3} and the complement of {3}
- **WHEN** union, intersection, difference, subset and disjointness are computed
- **THEN** each result equals the result over the represented sets

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that breaks HEB-037
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HEB-037 fails

### Requirement: HEB-038 Unbounded access iteration

If the components of an access that reads or writes all components are listed, then the Hearth access model shall return an unbounded access error.

Source: Bevy v0.20.1 `crates/bevy_ecs/src/query/access.rs:532`, `crates/bevy_ecs/src/query/access.rs:560`.

#### Scenario: Acceptance

- **GIVEN** an access that writes all components
- **WHEN** its component list is requested
- **THEN** an unbounded access error is returned

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that breaks HEB-038
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HEB-038 fails

### Requirement: HEB-039 Whole-entity access conflicts

When an access that reads or writes whole entities is compared with a component access, the Hearth access model shall report a conflict for each component that one side writes and the other side can read, excluding components named in an except list.

Source: Bevy v0.20.1 `crates/bevy_ecs/src/query/access_iter.rs:20`, `crates/bevy_ecs/src/query/access_iter.rs:114`.

#### Scenario: Acceptance

- **GIVEN** a query reading whole entities and a query writing A
- **WHEN** the two queries are checked for conflicts
- **THEN** a conflict is reported, and none is reported when the whole-entity query excepts A

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that breaks HEB-039
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HEB-039 fails

### Requirement: HEB-040 System-level access

When a system access is compared with another, the Hearth access model shall report exclusive world access as conflicting with every other access and shared world access as conflicting with every write.

Source: Bevy v0.20.1 `crates/bevy_ecs/src/system/access.rs:14`, `crates/bevy_ecs/src/system/access.rs:52`.

#### Scenario: Acceptance

- **GIVEN** one exclusive system access, one shared world access and one access writing A
- **WHEN** the accesses are compared in pairs
- **THEN** exclusive conflicts with both and shared conflicts with the write of A

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that breaks HEB-040
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HEB-040 fails

### Requirement: HEB-041 Required shared or exclusive access

If a system requires shared world access while it holds exclusive access, or exclusive access while it holds any other access, then the Hearth access model shall reject the requirement.

Source: Bevy v0.20.1 `crates/bevy_ecs/src/system/access.rs:173`, `crates/bevy_ecs/src/system/access.rs:205`.

#### Scenario: Acceptance

- **GIVEN** a system access that is already exclusive
- **WHEN** shared access is required
- **THEN** the requirement is rejected

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that breaks HEB-041
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HEB-041 fails
