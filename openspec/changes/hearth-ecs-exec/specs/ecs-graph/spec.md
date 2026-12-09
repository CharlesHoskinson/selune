# Hearth schedule graph library

## ADDED Requirements

### Requirement: HEB-179 Topological sort

When a directed graph is topologically sorted, the Hearth graph library shall return an order in which the source of every edge precedes its target, or a cycle error that lists the strongly connected components with more than one node.

Source: Bevy v0.20.1 `crates/bevy_ecs/src/schedule/graph/graph_map.rs:368`, `crates/bevy_ecs/src/schedule/graph/graph_map.rs:521`.

#### Scenario: Acceptance

- **GIVEN** a graph with edges a to b and b to c, and a second graph with a cycle a to b to a
- **WHEN** both graphs are sorted
- **THEN** the first yields a, b, c and the second yields a cycle error naming a and b

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that breaks HEB-179
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HEB-179 fails

### Requirement: HEB-180 Graph node order

The Hearth graph library shall list nodes, neighbours and edges in the order they were added.

Source: Bevy v0.20.1 `crates/bevy_ecs/src/schedule/graph/graph_map.rs:72`, `crates/bevy_ecs/src/schedule/graph/graph_map.rs:224`.

#### Scenario: Acceptance

- **GIVEN** nodes c, a, b added in that order
- **WHEN** the nodes are listed
- **THEN** the list is c, a, b

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that breaks HEB-180
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HEB-180 fails

### Requirement: HEB-181 Directed acyclic graph analysis

When a directed acyclic graph is analysed, the Hearth graph library shall report its reachability, its transitive reduction, its transitive closure and its redundant edges.

Source: Bevy v0.20.1 `crates/bevy_ecs/src/schedule/graph/dag.rs:141`, `crates/bevy_ecs/src/schedule/graph/dag.rs:253`.

#### Scenario: Acceptance

- **GIVEN** a graph with edges a to b, b to c and a to c
- **WHEN** it is analysed
- **THEN** a to c is reported redundant and the reduction keeps a to b and b to c

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that breaks HEB-181
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HEB-181 fails

### Requirement: HEB-182 Dirty tracking of sorted graphs

When an edge or node is added to a sorted directed acyclic graph, the Hearth graph library shall mark the graph dirty and sort it again before the next sorted read.

Source: Bevy v0.20.1 `crates/bevy_ecs/src/schedule/graph/dag.rs:62`.

#### Scenario: Acceptance

- **GIVEN** a sorted graph
- **WHEN** an edge is added
- **THEN** is_dirty is true until the next sorted read

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that breaks HEB-182
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HEB-182 fails

### Requirement: HEB-183 Node grouping

When the nodes of a directed acyclic graph are grouped by key, the Hearth graph library shall return each group with its members, and flatten group nodes into edges between their members.

Source: Bevy v0.20.1 `crates/bevy_ecs/src/schedule/graph/dag.rs:175`, `crates/bevy_ecs/src/schedule/graph/dag.rs:506`.

#### Scenario: Acceptance

- **GIVEN** a graph where set S contains a and b, and S is before c
- **WHEN** the groups are flattened
- **THEN** edges a to c and b to c exist

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that breaks HEB-183
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HEB-183 fails

### Requirement: HEB-184 Overlapping ordered groups

If two groups of a directed acyclic graph that are ordered relative to each other share a member, then the Hearth graph library shall report an overlapping group error.

Source: Bevy v0.20.1 `crates/bevy_ecs/src/schedule/graph/dag.rs:725`, `crates/bevy_ecs/src/schedule/graph/dag.rs:456`.

#### Scenario: Acceptance

- **GIVEN** groups G1 and G2 with G1 before G2 that both contain node x
- **WHEN** overlap is checked
- **THEN** an overlapping group error names G1 and G2

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that breaks HEB-184
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HEB-184 fails
