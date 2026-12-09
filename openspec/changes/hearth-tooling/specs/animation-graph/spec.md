# Hearth tooling: Animation graphs

## ADDED Requirements

### Requirement: HXT-022 New graph has one blend root

When an animation graph is created, the Hearth animation module shall hold exactly one node, a blend root with weight 1 and mask 0, and no mask groups.

Source: Bevy v0.20.1 `crates/bevy_animation/src/graph.rs:494`; `crates/bevy_animation/src/graph.rs:795`.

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

When a clip, blend or additive blend node is added under a parent with a weight, the Hearth animation module shall append a node of that kind with that weight and mask 0, or the given mask for the forms that take a mask, add an edge from the parent to it, and return the index of the new node, which equals the node count before the call.

Source: Bevy v0.20.1 `crates/bevy_animation/src/graph.rs:543`; `crates/bevy_animation/src/graph.rs:563`; `crates/bevy_animation/src/graph.rs:602`; `crates/bevy_animation/src/graph.rs:625`; `crates/bevy_animation/src/graph.rs:646`; `crates/bevy_animation/src/graph.rs:669`.

Bridge ops: OP-IO (asset bytes through the Wave 1 asset path); bridge gaps: none (groups and gaps are defined in design.md).

#### Scenario: Acceptance

- **GIVEN** a new graph
- **WHEN** a blend node of weight 0.5 with mask 4 is added under the root and a clip of weight 1 under the blend node
- **THEN** the returned indices are 1 and 2, the graph has 3 nodes, the blend node has mask 4, the clip node has mask 0 and the edges are root to blend and blend to clip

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
- **THEN** the returned indices are 1, 2 and 3, each is a child of the root and nodes 1, 2 and 3 hold the first, second and third clip

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build: a build that reverses the clip order
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HXT-024 fails

### Requirement: HXT-025 Mask bits

When a target is added to mask group n, or a node gains or loses mask group n, for n from 0 to 63, the Hearth animation module shall set bit n of the 64-bit target mask, keeping the bits already set, or set or clear bit n of the node mask accordingly.

Source: Bevy v0.20.1 `crates/bevy_animation/src/graph.rs:737`; `crates/bevy_animation/src/graph.rs:748`; `crates/bevy_animation/src/graph.rs:759`; `crates/bevy_animation/src/graph.rs:768`; `crates/bevy_animation/src/graph.rs:777`.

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

While a target belongs to a mask group whose bit is set in the accumulated mask of a clip node, the accumulated mask being the union of the node masks on the path from the root to the node including its own, the Hearth animation module shall leave that clip, its curves and its targeted events, out of the evaluation of that target.

Source: Bevy v0.20.1 `crates/bevy_animation/src/graph.rs:1069`; `crates/bevy_animation/src/lib.rs:1230`.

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

Source: Bevy v0.20.1 `crates/bevy_animation/src/graph.rs:726`; `crates/bevy_animation/src/graph.rs:727`; `crates/bevy_animation/src/graph.rs:881`; `crates/bevy_animation/src/graph.rs:898`.

Bridge ops: OP-IO (asset bytes through the Wave 1 asset path); bridge gaps: none (groups and gaps are defined in design.md).

#### Scenario: Acceptance

- **GIVEN** a graph with a clip node of mask 2 whose handle has the path walk.anim
- **WHEN** it is saved and loaded back
- **THEN** the loaded graph has the same nodes, weights, masks and edges and the clip path walk.anim

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build: a build that drops node masks on save
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HXT-027 fails

### Requirement: HXT-028 Saving rejects clip handles without a path

If a graph to be saved holds a clip handle that has no asset path, then the Hearth animation module shall refuse the save with a non-path handle error.

Source: Bevy v0.20.1 `crates/bevy_animation/src/graph.rs:886`; `crates/bevy_animation/src/graph.rs:888`; `crates/bevy_animation/src/graph.rs:727`.

Bridge ops: OP-IO (asset bytes through the Wave 1 asset path); bridge gaps: none (groups and gaps are defined in design.md).

#### Scenario: Acceptance

- **GIVEN** a graph with a clip added from memory
- **WHEN** it is saved
- **THEN** the save fails with a conversion error that wraps the non-path handle error

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build: a build that writes an empty path
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HXT-028 fails

### Requirement: HXT-029 Graph asset loading

When an asset with the extension animgraph or animgraph.ron is loaded, the Hearth animation module shall parse it as a RON serialized graph, load each referenced clip path as a dependency and build a graph with the same nodes in the same index order, weights, masks, edges, root and mask groups.

Source: Bevy v0.20.1 `crates/bevy_animation/src/graph.rs:829`; `crates/bevy_animation/src/graph.rs:845`; `crates/bevy_animation/src/graph.rs:855`; `crates/bevy_animation/src/graph.rs:857`; `crates/bevy_animation/src/graph.rs:865`.

Bridge ops: OP-IO (asset bytes through the Wave 1 asset path); bridge gaps: none (groups and gaps are defined in design.md).

#### Scenario: Acceptance

- **GIVEN** a file walk.animgraph with a root and two clip nodes
- **WHEN** it is loaded
- **THEN** the graph has 3 nodes and both clip paths are requested

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build: a build that registers only the animgraph.ron extension
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HXT-029 fails

### Requirement: HXT-030 Graph loading errors

If a graph asset cannot be read or parsed, then the Hearth animation module shall fail the load with an I/O error for a read failure and a spanned RON error, carrying the position, for a RON syntax or shape error.

Source: Bevy v0.20.1 `crates/bevy_animation/src/graph.rs:825`; `crates/bevy_animation/src/graph.rs:829`; `crates/bevy_animation/src/graph.rs:831`.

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

When an animation graph is added, modified or loaded with its dependencies, the Hearth animation module shall rebuild its evaluation order as a postorder traversal from the root that visits the children of each node in descending node index order and records the children of each node in ascending node index order.

Source: Bevy v0.20.1 `crates/bevy_animation/src/graph.rs:937`; `crates/bevy_animation/src/graph.rs:965`; `crates/bevy_animation/src/graph.rs:1076`; `crates/bevy_animation/src/graph.rs:1084`; `crates/bevy_animation/src/graph.rs:1089`.

Bridge ops: OP-IO (asset bytes through the Wave 1 asset path); bridge gaps: none (groups and gaps are defined in design.md).

#### Scenario: Acceptance

- **GIVEN** a graph with root 0, children 1, 2 and 3 of the root and children 4 and 5 of node 1, added in the order 1, 2, 3, 4, 5
- **WHEN** the graph is threaded
- **THEN** the evaluation order is 3, 2, 5, 4, 1, 0 and the recorded children are 1, 2, 3 for the root and 4, 5 for node 1

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build: a build that visits children in ascending node index order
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

When a graph evaluation order is rebuilt, or a clip that the graph uses is added, modified or loaded with its dependencies, the Hearth animation module shall build, for each target id with curves or targeted events in a loaded clip of the graph, a subgraph in evaluation order that keeps the clip nodes whose loaded clip has curves or events for that target and the blend and add nodes with a kept child, and only edges to kept nodes.

Source: Bevy v0.20.1 `crates/bevy_animation/src/graph.rs:1004`; `crates/bevy_animation/src/graph.rs:1125`; `crates/bevy_animation/src/graph.rs:1171`; `crates/bevy_animation/src/graph.rs:1188`; `crates/bevy_animation/src/graph.rs:1270`.

Deviation from Bevy v0.20.1 (council ruling Q5-rule, fix): Bevy creates subgraphs only for the target ids in the curve maps of the loaded clips (`crates/bevy_animation/src/graph.rs:1125`), although its subgraph filter keeps clips with curves or events for the target (`crates/bevy_animation/src/graph.rs:1169`) and add_event_to_target promises the event on the target (`crates/bevy_animation/src/lib.rs:337`), so an event on a target without curves never fires; Hearth also builds a subgraph for every target id with targeted events (HXT-171).

Bridge ops: OP-IO (asset bytes through the Wave 1 asset path); bridge gaps: none (groups and gaps are defined in design.md).

#### Scenario: Acceptance

- **GIVEN** a graph with clip A for the arm, clip B for the leg and a blend node over each
- **WHEN** the subgraph for the arm is built
- **THEN** it holds clip A and its blend ancestors only

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build: a build that keeps every blend node
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HXT-033 fails
