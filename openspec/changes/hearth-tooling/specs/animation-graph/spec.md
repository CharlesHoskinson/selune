# Hearth tooling: Animation graphs

## ADDED Requirements

### Requirement: HXT-022 New graph has one blend root

When an animation graph is created, the Hearth animation module shall hold exactly one node, a blend root with weight 1 and mask 0, and no mask groups.

Source: Bevy v0.20.1 `crates/bevy_animation/src/graph.rs:494`, `crates/bevy_animation/src/graph.rs:795`.

Bridge ops: OP-IO (asset bytes through the Wave 1 asset path); bridge gaps: none (groups and gaps are defined in design.md).

#### Scenario: Acceptance

- **GIVEN** a new animation graph
- **WHEN** its nodes are listed
- **THEN** there is one blend node of weight 1 and it is the root

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build: a build that creates the root with weight 0
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HXT-022 fails

### Requirement: HXT-023 Adding graph nodes

When a clip, blend or additive blend node is added under a parent with a weight, the Hearth animation module shall append a node of that kind with that weight and the given mask, add an edge from the parent to it, and return the index of the new node.

Source: Bevy v0.20.1 `crates/bevy_animation/src/graph.rs:537`, `crates/bevy_animation/src/graph.rs:641`.

Bridge ops: OP-IO (asset bytes through the Wave 1 asset path); bridge gaps: none (groups and gaps are defined in design.md).

#### Scenario: Acceptance

- **GIVEN** a new graph
- **WHEN** a blend node of weight 0.5 is added under the root and a clip under the blend node
- **THEN** the graph has 3 nodes and edges root to blend and blend to clip

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build: a build that attaches every node to the root
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HXT-023 fails

### Requirement: HXT-024 Graph from clips

When a graph is built from a list of clips, the Hearth animation module shall add one clip node of weight 1 per clip under the root in list order and return the node indices in the same order.

Source: Bevy v0.20.1 `crates/bevy_animation/src/graph.rs:522`.

Bridge ops: OP-IO (asset bytes through the Wave 1 asset path); bridge gaps: none (groups and gaps are defined in design.md).

#### Scenario: Acceptance

- **GIVEN** three clip handles
- **WHEN** a graph is built from them
- **THEN** the returned indices are 1, 2 and 3 and each is a child of the root

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build: a build that reverses the clip order
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HXT-024 fails

### Requirement: HXT-025 Mask bits

When a target is added to mask group n or a node gains or loses mask group n, the Hearth animation module shall set or clear bit n of the 64-bit target mask or node mask accordingly.

Source: Bevy v0.20.1 `crates/bevy_animation/src/graph.rs:736`, `crates/bevy_animation/src/graph.rs:767`.

Bridge ops: OP-IO (asset bytes through the Wave 1 asset path); bridge gaps: none (groups and gaps are defined in design.md).

#### Scenario: Acceptance

- **GIVEN** a target T and a clip node N
- **WHEN** T is added to group 3 and N gains group 3 and 5 and loses group 5
- **THEN** the mask of T is 8 and the mask of N is 8

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build: a build that uses bit n+1
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HXT-025 fails

### Requirement: HXT-026 Masked clips skip a target

While a target belongs to a mask group whose bit is set in the accumulated mask of a clip node, the accumulated mask being the union of the node masks on the path from the root to the node, the Hearth animation module shall leave that clip out of the evaluation of that target.

Source: Bevy v0.20.1 `crates/bevy_animation/src/graph.rs:1069`, `crates/bevy_animation/src/lib.rs:1230`.

Bridge ops: OP-IO (asset bytes through the Wave 1 asset path); bridge gaps: none (groups and gaps are defined in design.md).

#### Scenario: Acceptance

- **GIVEN** a blend node with mask group 1 above clip C, and target T in group 1
- **WHEN** C plays
- **THEN** T keeps its unanimated value

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build: a build that reads only the node own mask
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HXT-026 fails

### Requirement: HXT-027 Graph serialisation to RON

When an animation graph is saved, the Hearth animation module shall write it as RON in the serialized graph form, with each clip node naming the asset path of its clip and with weights, masks, edges, root and mask groups kept.

Source: Bevy v0.20.1 `crates/bevy_animation/src/graph.rs:722`, `crates/bevy_animation/src/graph.rs:869`.

Bridge ops: OP-IO (asset bytes through the Wave 1 asset path); bridge gaps: none (groups and gaps are defined in design.md).

#### Scenario: Acceptance

- **GIVEN** a graph with a clip node whose handle has the path walk.anim
- **WHEN** it is saved and loaded back
- **THEN** the loaded graph has the same nodes, weights, masks and edges and the clip path walk.anim

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build: a build that drops node masks on save
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HXT-027 fails

### Requirement: HXT-028 Saving rejects clip handles without a path

If a graph to be saved holds a clip handle that has no asset path, then the Hearth animation module shall refuse the save with a non-path handle error.

Source: Bevy v0.20.1 `crates/bevy_animation/src/graph.rs:888`.

Bridge ops: OP-IO (asset bytes through the Wave 1 asset path); bridge gaps: none (groups and gaps are defined in design.md).

#### Scenario: Acceptance

- **GIVEN** a graph with a clip added from memory
- **WHEN** it is saved
- **THEN** the save returns a non-path handle error and writes nothing

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build: a build that writes an empty path
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HXT-028 fails

### Requirement: HXT-029 Graph asset loading

When an asset with the extension animgraph or animgraph.ron is loaded, the Hearth animation module shall parse it as a RON serialized graph, load each referenced clip path as a dependency and build a graph with the same nodes, weights, masks, edges, root and mask groups.

Source: Bevy v0.20.1 `crates/bevy_animation/src/graph.rs:811`, `crates/bevy_animation/src/graph.rs:865`.

Bridge ops: OP-IO (asset bytes through the Wave 1 asset path); bridge gaps: none (groups and gaps are defined in design.md).

#### Scenario: Acceptance

- **GIVEN** a file walk.animgraph.ron with a root and two clip nodes
- **WHEN** it is loaded
- **THEN** the graph has 3 nodes and both clip paths are requested

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build: a build that registers only the animgraph.ron extension
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HXT-029 fails

### Requirement: HXT-030 Graph loading errors

If a graph asset cannot be read or parsed, then the Hearth animation module shall fail the load with an error that names the I/O, RON or spanned RON cause.

Source: Bevy v0.20.1 `crates/bevy_animation/src/graph.rs:264`.

Bridge ops: OP-IO (asset bytes through the Wave 1 asset path); bridge gaps: none (groups and gaps are defined in design.md).

#### Scenario: Acceptance

- **GIVEN** a graph file holding the text not ron
- **WHEN** it is loaded
- **THEN** the load fails with a spanned RON error

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build: a build that returns an empty graph
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HXT-030 fails

### Requirement: HXT-031 Threaded graph rebuild

When an animation graph is added, modified or loaded with its dependencies, or a clip it uses changes, the Hearth animation module shall rebuild the graph evaluation order as a postorder traversal from the root with the children of each node sorted by node index.

Source: Bevy v0.20.1 `crates/bevy_animation/src/graph.rs:916`, `crates/bevy_animation/src/graph.rs:1076`.

Bridge ops: OP-IO (asset bytes through the Wave 1 asset path); bridge gaps: none (groups and gaps are defined in design.md).

#### Scenario: Acceptance

- **GIVEN** a graph whose nodes were added in an arbitrary order
- **WHEN** the graph is threaded
- **THEN** each node appears after all its children and siblings appear in index order

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build: a build that keeps insertion order of children
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HXT-031 fails

### Requirement: HXT-032 Removed graphs drop their order

When an animation graph asset is removed, the Hearth animation module shall drop its evaluation order.

Source: Bevy v0.20.1 `crates/bevy_animation/src/graph.rs:981`.

Bridge ops: OP-IO (asset bytes through the Wave 1 asset path); bridge gaps: none (groups and gaps are defined in design.md).

#### Scenario: Acceptance

- **GIVEN** a threaded graph G
- **WHEN** G is removed from the assets
- **THEN** no evaluation order exists for G

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build: a build that keeps orders of removed graphs
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HXT-032 fails

### Requirement: HXT-033 Per-target subgraphs

When a graph evaluation order is rebuilt, the Hearth animation module shall build for each animated target a subgraph in postorder that keeps the clip nodes whose clip has curves or events for that target and the blend and add nodes with at least one kept child, and only edges between kept nodes.

Source: Bevy v0.20.1 `crates/bevy_animation/src/graph.rs:1148`.

Bridge ops: OP-IO (asset bytes through the Wave 1 asset path); bridge gaps: none (groups and gaps are defined in design.md).

#### Scenario: Acceptance

- **GIVEN** a graph with clip A for the arm, clip B for the leg and a blend node over each
- **WHEN** the subgraph for the arm is built
- **THEN** it holds clip A and its blend ancestors only

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build: a build that keeps every blend node
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HXT-033 fails
