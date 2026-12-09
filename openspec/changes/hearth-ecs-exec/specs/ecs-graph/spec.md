# Hearth schedule graph library

## ADDED Requirements

### Requirement: HEB-179 Topological sort

When a directed graph is topologically sorted, the Hearth graph library shall return an order in which the source of every edge precedes its target, a loop error naming the node of a self-loop, or a cycle error listing the simple cycles of every strongly connected component with more than one node.

Source: Bevy v0.20.1 `crates/bevy_ecs/src/schedule/graph/graph_map.rs:393`, `crates/bevy_ecs/src/schedule/graph/graph_map.rs:398`, `crates/bevy_ecs/src/schedule/graph/graph_map.rs:372`.

Known Bevy quirk: the toposort documentation says the cycle error lists the strongly connected components that contain cycles, while the code and the error variant return the simple cycles of each such component, `crates/bevy_ecs/src/schedule/graph/graph_map.rs:360`.

#### Scenario: Acceptance

- **GIVEN** a graph with edges a to b and b to c, and a second graph with a cycle a to b to a
- **WHEN** both graphs are sorted
- **THEN** the first yields a, b, c and the second yields a cycle error holding the one simple cycle over a and b

#### Scenario: Self-loop

- **GIVEN** a graph with edges a to b and b to b
- **WHEN** the graph is sorted
- **THEN** a loop error naming b is returned

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that breaks HEB-179
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HEB-179 fails

### Requirement: HEB-180 Graph node order

The Hearth graph library shall list nodes in insertion order and the neighbours of a node in edge insertion order, where removing a node or an edge moves the last entry of the affected list into the removed position.

Source: Bevy v0.20.1 `crates/bevy_ecs/src/schedule/graph/graph_map.rs:225`, `crates/bevy_ecs/src/schedule/graph/graph_map.rs:125`, `crates/bevy_ecs/src/schedule/graph/graph_map.rs:159`.

#### Scenario: Acceptance

- **GIVEN** nodes c, a, b added in that order
- **WHEN** the nodes are listed
- **THEN** the list is c, a, b

#### Scenario: Order after removal

- **GIVEN** nodes 1, 2, 3, 4 added in that order
- **WHEN** node 1 is removed and then node 4 is removed
- **THEN** the node list is 4, 2, 3 after the first removal and 3, 2 after the second

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that breaks HEB-180
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HEB-180 fails

### Requirement: HEB-181 Directed acyclic graph analysis

When a directed acyclic graph is analysed, the Hearth graph library shall sort it and report its reachability, its connected and disconnected node pairs, its redundant edges, its transitive reduction and its transitive closure, or return the sort error.

Source: Bevy v0.20.1 `crates/bevy_ecs/src/schedule/graph/dag.rs:146`, `crates/bevy_ecs/src/schedule/graph/dag.rs:346`, `crates/bevy_ecs/src/schedule/graph/dag.rs:328`.

#### Scenario: Acceptance

- **GIVEN** a graph with edges a to b, b to c and a to c
- **WHEN** it is analysed
- **THEN** a to c is reported redundant, the pairs a and b, b and c, a and c are connected, and the reduction keeps a to b and b to c

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that breaks HEB-181
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HEB-181 fails

### Requirement: HEB-182 Dirty tracking of sorted graphs

When the underlying graph of a directed acyclic graph is borrowed mutably, including to add a node or an edge, the Hearth graph library shall mark it dirty so that a cached order read returns none until the next sorting read recomputes the order and clears the flag.

Source: Bevy v0.20.1 `crates/bevy_ecs/src/schedule/graph/dag.rs:55`, `crates/bevy_ecs/src/schedule/graph/dag.rs:80`, `crates/bevy_ecs/src/schedule/graph/dag.rs:92`.

#### Scenario: Acceptance

- **GIVEN** a graph with edge 1 to 2 that has been sorted
- **WHEN** an edge 2 to 3 is added
- **THEN** is_dirty is true and the cached order is none, and after the next sort the order is 1, 2, 3 and is_dirty is false

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that breaks HEB-182
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HEB-182 fails

### Requirement: HEB-183 Node grouping

When the nodes of a directed acyclic graph are grouped by key, the Hearth graph library shall give each key its direct value successors together with the groups of its direct key successors, and flatten each key by redirecting its edges to its values or, for an empty group, by connecting its predecessors to its successors.

Source: Bevy v0.20.1 `crates/bevy_ecs/src/schedule/graph/dag.rs:535`, `crates/bevy_ecs/src/schedule/graph/dag.rs:547`, `crates/bevy_ecs/src/schedule/graph/dag.rs:596`, `crates/bevy_ecs/src/schedule/graph/dag.rs:587`.

#### Scenario: Acceptance

- **GIVEN** groups where key S holds values a and b, and a dependency graph with edge S to c
- **WHEN** the dependency graph is flattened with these groups
- **THEN** edges a to c and b to c exist and node S is gone

#### Scenario: Nested keys

- **GIVEN** key K1 with values 10 and 11, and key K2 with value 20 and child key K1
- **WHEN** the nodes are grouped by key
- **THEN** K1 holds 10 and 11 and K2 holds 10, 11 and 20

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that breaks HEB-183
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HEB-183 fails

### Requirement: HEB-184 Overlapping ordered groups

If two groups of a directed acyclic graph that are ordered relative to each other share a member, then the Hearth graph library shall report an overlapping group error.

Source: Bevy v0.20.1 `crates/bevy_ecs/src/schedule/graph/dag.rs:471`, `crates/bevy_ecs/src/schedule/graph/dag.rs:472`.

#### Scenario: Acceptance

- **GIVEN** groups G1 and G2 with G1 before G2 that both contain node x
- **WHEN** overlap is checked
- **THEN** an overlapping group error names G1 and G2

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that breaks HEB-184
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HEB-184 fails
