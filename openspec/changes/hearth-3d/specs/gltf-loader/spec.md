# Hearth 3D: glTF loading

## ADDED Requirements

### Requirement: HTD-102 Gltf asset contents

When a glTF or GLB file loads, the Hearth glTF loader shall produce a glTF asset with its scenes, default scene, nodes, meshes, primitives, materials, skins, animations and named lookups as labelled sub-assets.

Source: Bevy v0.20.1 `crates/bevy_gltf/src/assets.rs:18`, `crates/bevy_gltf/src/loader/mod.rs:247`.

Bridge ops: OP-IO; bridge gaps: BG-13, BG-14 (groups and gaps are defined in design.md).

#### Scenario: Acceptance

- **GIVEN** a glTF file with 2 scenes, 3 meshes and 1 material
- **WHEN** it loads
- **THEN** the asset holds 2 scenes, 3 meshes and 1 material and names map to handles

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build: a loader that drops named lookups
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HTD-102 fails

### Requirement: HTD-103 Gltf sub-asset types

When a glTF mesh, primitive, node or skin is loaded, the Hearth glTF loader shall create a sub-asset that carries its index, name, children or primitives, extras and the label derived from its index.

Source: Bevy v0.20.1 `crates/bevy_gltf/src/assets.rs:56`, `crates/bevy_gltf/src/assets.rs:98`, `crates/bevy_gltf/src/assets.rs:164`, `crates/bevy_gltf/src/assets.rs:223`.

Bridge ops: OP-IO; bridge gaps: none (groups and gaps are defined in design.md).

#### Scenario: Acceptance

- **GIVEN** a mesh at index 2 with two primitives
- **WHEN** it loads
- **THEN** the mesh asset label is Mesh2 and its primitives are labelled Mesh2/Primitive0 and Mesh2/Primitive1

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build: a build that labels primitives Primitive0 without the mesh
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HTD-103 fails

### Requirement: HTD-104 Gltf asset labels

The Hearth glTF loader shall format asset labels as SceneN, NodeN, MeshN, MeshN/PrimitiveM, TextureN, MaterialN with the suffix (inverted) after a space for scale-inverted materials, DefaultMaterial, AnimationN, SkinN and SkinN/InverseBindMatrices.

Source: Bevy v0.20.1 `crates/bevy_gltf/src/label.rs:33`, `crates/bevy_gltf/src/label.rs:71`, `crates/bevy_gltf/src/label.rs:81`, `crates/bevy_gltf/src/label.rs:112`.

Bridge ops: none (host-free); bridge gaps: none (groups and gaps are defined in design.md).

#### Scenario: Acceptance

- **GIVEN** the label for material 3 with scale inverted
- **WHEN** it is formatted
- **THEN** it reads Material3 (inverted)

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build: a build that formats Material3_inverted
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HTD-104 fails

### Requirement: HTD-105 Gltf extras and names

When a glTF scene, node, mesh, primitive or material carries extras or a name, the Hearth glTF loader shall attach the extras JSON string and the name as components on the spawned entity.

Source: Bevy v0.20.1 `crates/bevy_gltf/src/assets.rs:268`, `crates/bevy_gltf/src/assets.rs:286`, `crates/bevy_gltf/src/assets.rs:321`, `crates/bevy_gltf/src/assets.rs:346`.

Bridge ops: OP-IO; bridge gaps: none (groups and gaps are defined in design.md).

#### Scenario: Acceptance

- **GIVEN** a node with extras {"a":1} and a mesh named Hull
- **WHEN** the scene spawns
- **THEN** the node entity holds extras {"a":1} and the mesh entity holds the mesh name Hull

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build: a build that drops mesh names
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HTD-105 fails

### Requirement: HTD-106 Gltf loader settings defaults

When glTF loader settings are deserialised with fields missing, the Hearth glTF loader shall fill each missing field with its default: meshes and materials in both worlds, cameras, lights and animations loaded, source not included, no default sampler override and validation on.

Source: Bevy v0.20.1 `crates/bevy_gltf/src/loader/mod.rs:188`, `crates/bevy_gltf/src/loader/mod.rs:226`, `crates/bevy_gltf/src/loader/mod.rs:2773`.

Bridge ops: none (host-free); bridge gaps: none (groups and gaps are defined in design.md).

Bevy tests mapped as evidence: partial_loader_settings_use_defaults (`crates/bevy_gltf/src/loader/mod.rs:2773`).

#### Scenario: Acceptance

- **GIVEN** settings JSON {"load_cameras": false}
- **WHEN** it is deserialised
- **THEN** load_cameras is false and every other field equals the default

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build: a build that zeroes missing fields
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HTD-106 fails

### Requirement: HTD-107 Gltf node hierarchy

When a glTF scene spawns, the Hearth glTF loader shall create one entity per node with the node's transform and make each node entity a child of its parent node entity.

Source: Bevy v0.20.1 `crates/bevy_gltf/src/loader/mod.rs:2199`, `crates/bevy_gltf/src/loader/mod.rs:2238`, `crates/bevy_gltf/src/loader/mod.rs:2278`, `crates/bevy_gltf/src/loader/mod.rs:2319`.

Bridge ops: OP-IO; bridge gaps: none (groups and gaps are defined in design.md).

Bevy tests mapped as evidence: single_node (`crates/bevy_gltf/src/loader/mod.rs:2199`), node_hierarchy_no_hierarchy (`crates/bevy_gltf/src/loader/mod.rs:2238`), node_hierarchy_simple_hierarchy (`crates/bevy_gltf/src/loader/mod.rs:2278`), node_hierarchy_hierarchy (`crates/bevy_gltf/src/loader/mod.rs:2319`).

#### Scenario: Acceptance

- **GIVEN** a glTF file with nodes l1 to l4 where l1 has child l2
- **WHEN** it loads
- **THEN** node l1 lists l2 as its child and the roots are the nodes without a parent

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build: a build that flattens the hierarchy
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HTD-107 fails

### Requirement: HTD-108 Gltf cyclic or missing nodes

If a glTF node hierarchy contains a cycle or a child index that names no node, then the Hearth glTF loader shall fail the load.

Source: Bevy v0.20.1 `crates/bevy_gltf/src/loader/mod.rs:134`, `crates/bevy_gltf/src/loader/mod.rs:2388`, `crates/bevy_gltf/src/loader/mod.rs:2431`.

Bridge ops: OP-IO; bridge gaps: none (groups and gaps are defined in design.md).

Bevy tests mapped as evidence: node_hierarchy_cyclic (`crates/bevy_gltf/src/loader/mod.rs:2388`), node_hierarchy_missing_node (`crates/bevy_gltf/src/loader/mod.rs:2431`).

#### Scenario: Acceptance

- **GIVEN** a glTF file where node 0 is a child of node 1 and node 1 a child of node 0
- **WHEN** it loads
- **THEN** the load state is failed

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build: a loader that recurses without a cycle check
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HTD-108 fails

### Requirement: HTD-109 Gltf skins

When a glTF skin loads, the Hearth glTF loader shall create inverse bind matrices as a labelled sub-asset and attach a skinned mesh component that lists joint entities in the skin's joint order, with at most 256 joints.

Source: Bevy v0.20.1 `crates/bevy_gltf/src/loader/mod.rs:81`, `crates/bevy_gltf/src/loader/mod.rs:2473`.

Bridge ops: OP-IO; bridge gaps: none (groups and gaps are defined in design.md).

Bevy tests mapped as evidence: skin_node (`crates/bevy_gltf/src/loader/mod.rs:2473`).

#### Scenario: Acceptance

- **GIVEN** a glTF file with a skin of two joints
- **WHEN** it loads
- **THEN** the skinned node holds a skinned mesh with two joints in order and the asset Skin0/InverseBindMatrices exists

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build: a loader that reverses joint order
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HTD-109 fails

### Requirement: HTD-110 Gltf errors

If a glTF file has an unsupported primitive mode, a missing binary blob, an undecodable base64 buffer, an invalid buffer or image URI, an unknown image MIME type or a failing image, then the Hearth glTF loader shall fail the load with the matching glTF error.

Source: Bevy v0.20.1 `crates/bevy_gltf/src/loader/mod.rs:85`, `crates/bevy_gltf/src/loader/mod.rs:2706`, `crates/bevy_gltf/src/loader/gltf_ext/mesh.rs:21`.

Bridge ops: OP-IO; bridge gaps: BG-14 (groups and gaps are defined in design.md).

Bevy tests mapped as evidence: image_error_is_an_error (`crates/bevy_gltf/src/loader/mod.rs:2706`).

#### Scenario: Acceptance

- **GIVEN** a glTF file whose texture image cannot be decoded
- **WHEN** it loads
- **THEN** the load fails with an image error

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build: a loader that substitutes a placeholder image
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HTD-110 fails

### Requirement: HTD-111 Gltf buffers from custom asset sources

When a glTF file in a custom asset source references relative buffer or image URIs, the Hearth glTF loader shall read them from the same asset source.

Source: Bevy v0.20.1 `crates/bevy_gltf/src/loader/mod.rs:2585`, `crates/bevy_gltf/src/loader/mod.rs:2620`.

Bridge ops: OP-IO; bridge gaps: BG-13 (groups and gaps are defined in design.md).

Bevy tests mapped as evidence: reads_buffer_in_custom_asset_source (`crates/bevy_gltf/src/loader/mod.rs:2585`), reads_images_in_custom_asset_source (`crates/bevy_gltf/src/loader/mod.rs:2620`).

#### Scenario: Acceptance

- **GIVEN** a glTF file in source custom:// that references abc.bin
- **WHEN** it loads
- **THEN** the buffer bytes come from custom://abc.bin

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build: a loader that reads the default source
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HTD-111 fails

### Requirement: HTD-112 Gltf primitive topology

When a glTF primitive mode is converted, the Hearth glTF loader shall map points, lines, line strip, triangles and triangle strip to the matching topology and reject line loop and triangle fan as unsupported.

Source: Bevy v0.20.1 `crates/bevy_gltf/src/loader/gltf_ext/mesh.rs:21`.

Bridge ops: none (host-free); bridge gaps: none (groups and gaps are defined in design.md).

#### Scenario: Acceptance

- **GIVEN** a primitive with mode TriangleFan
- **WHEN** its topology is converted
- **THEN** an UnsupportedPrimitive error is returned

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build: a build that maps fans to strips
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HTD-112 fails

### Requirement: HTD-113 Gltf vertex attributes

When a glTF accessor is converted to a mesh attribute, the Hearth glTF loader shall map the standard semantics and registered custom attribute names to mesh attributes, and return a wrong-format, access-failed or unknown-name error otherwise.

Source: Bevy v0.20.1 `crates/bevy_gltf/src/vertex_attributes.rs:32`, `crates/bevy_gltf/src/vertex_attributes.rs:264`, `crates/bevy_gltf/src/vertex_attributes.rs:280`, `crates/bevy_gltf/src/lib.rs:265`.

Bridge ops: OP-IO; bridge gaps: none (groups and gaps are defined in design.md).

#### Scenario: Acceptance

- **GIVEN** a primitive with a custom attribute _BLEND registered through the plugin
- **WHEN** it loads
- **THEN** the mesh holds the registered attribute

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build: a loader that returns UnknownName for registered attributes
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HTD-113 fails

### Requirement: HTD-114 Gltf coordinate conversion

Where glTF coordinate conversion is enabled, the Hearth glTF loader shall convert positions, normals and tangents from glTF forward axis to Bevy forward axis by negating X and Z.

Source: Bevy v0.20.1 `crates/bevy_gltf/src/convert_coordinates.rs:20`, `crates/bevy_gltf/src/convert_coordinates.rs:64`.

Bridge ops: none (host-free); bridge gaps: none (groups and gaps are defined in design.md).

#### Scenario: Acceptance

- **GIVEN** a position (1, 2, 3) with conversion on
- **WHEN** it is converted
- **THEN** it becomes (-1, 2, -3)

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build: a build that negates Y
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HTD-114 fails

### Requirement: HTD-115 Gltf default image sampler

When the default glTF image sampler is set, the Hearth glTF loader shall use the new sampler descriptor for images loaded afterwards that have no sampler override in the loader settings.

Source: Bevy v0.20.1 `crates/bevy_gltf/src/lib.rs:176`, `crates/bevy_gltf/src/lib.rs:200`.

Bridge ops: OP-FRAME, OP-PROGRAM, OP-GEOM, OP-TEX, OP-FBO, OP-STATE; bridge gaps: BG-09, BG-15 (groups and gaps are defined in design.md).

#### Scenario: Acceptance

- **GIVEN** the default sampler set to nearest filtering
- **WHEN** a glTF texture without its own sampler loads
- **THEN** its image uses nearest filtering

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build: a build that caches the old descriptor
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HTD-115 fails

### Requirement: HTD-116 Gltf skinned mesh bounds policy

When a skinned glTF mesh spawns, the Hearth glTF loader shall set its culling bounds by the skinned mesh bounds policy, Dynamic by default, using the bind pose bounds for BindPose and disabling frustum culling for NoFrustumCulling.

Source: Bevy v0.20.1 `crates/bevy_gltf/src/lib.rs:208`.

Bridge ops: none (host-free); bridge gaps: none (groups and gaps are defined in design.md).

#### Scenario: Acceptance

- **GIVEN** a skinned mesh with policy NoFrustumCulling
- **WHEN** the scene spawns
- **THEN** the mesh entity holds the no-frustum-culling marker

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build: a build that applies bind pose bounds
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HTD-116 fails

### Requirement: HTD-117 Gltf extension handlers

When glTF extension handlers are registered, the Hearth glTF loader shall call each handler for the extensions it claims on the glTF document, nodes, meshes, materials and other objects during the load.

Source: Bevy v0.20.1 `crates/bevy_gltf/src/loader/extensions/mod.rs:34`, `crates/bevy_gltf/src/loader/extensions/mod.rs:62`.

Bridge ops: OP-IO; bridge gaps: none (groups and gaps are defined in design.md).

#### Scenario: Acceptance

- **GIVEN** a handler registered for a custom node extension
- **WHEN** a glTF file with that extension on one node loads
- **THEN** the handler is called once for that node

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build: a loader that never calls handlers
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HTD-117 fails

### Requirement: HTD-118 Gltf morph targets

When a glTF primitive has morph targets, the Hearth glTF loader shall load the target position, normal and tangent displacements into a morph target image, set the default weights and attach the target names.

Source: Bevy v0.20.1 `crates/bevy_gltf/src/loader/mod.rs:2047`, `crates/bevy_gltf/src/loader/mod.rs:2109`.

Bridge ops: OP-IO; bridge gaps: none (groups and gaps are defined in design.md).

#### Scenario: Acceptance

- **GIVEN** a primitive with two named morph targets
- **WHEN** it loads
- **THEN** the mesh has two morph targets with their names

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build: a loader that drops target names
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HTD-118 fails

### Requirement: HTD-119 Gltf punctual lights

Where light loading is on, when a glTF node holds a KHR punctual light, the Hearth glTF loader shall spawn a matching point, spot or directional light with the glTF colour, range, cone angles and an intensity converted to Bevy units.

Source: Bevy v0.20.1 `crates/bevy_gltf/src/loader/mod.rs:200`, `crates/bevy_gltf/src/loader/mod.rs:247`.

Bridge ops: OP-IO; bridge gaps: none (groups and gaps are defined in design.md).

#### Scenario: Acceptance

- **GIVEN** a node with a KHR spot light of outer cone 0.5
- **WHEN** the scene spawns
- **THEN** the node entity holds a spot light with outer angle 0.5

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build: a loader that ignores the cone angles
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HTD-119 fails

### Requirement: HTD-120 Gltf cameras

Where camera loading is on, when a glTF node holds a camera, the Hearth glTF loader shall spawn a camera with a perspective or orthographic projection built from the glTF camera parameters.

Source: Bevy v0.20.1 `crates/bevy_gltf/src/loader/mod.rs:198`.

Bridge ops: OP-IO; bridge gaps: none (groups and gaps are defined in design.md).

#### Scenario: Acceptance

- **GIVEN** a node with a perspective camera of yfov 0.8
- **WHEN** the scene spawns
- **THEN** the node holds a perspective projection with field of view 0.8

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build: a loader that spawns orthographic cameras only
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HTD-120 fails

### Requirement: HTD-121 Gltf animations

Where animation loading is on, when a glTF file holds animations, the Hearth glTF loader shall create one animation clip per glTF animation, labelled AnimationN and named, with translation, rotation, scale and morph weight curves targeting the animated nodes.

Source: Bevy v0.20.1 `crates/bevy_gltf/src/loader/mod.rs:204`, `crates/bevy_gltf/src/loader/mod.rs:124`, `crates/bevy_gltf/src/label.rs:90`.

Bridge ops: OP-IO; bridge gaps: none (groups and gaps are defined in design.md).

#### Scenario: Acceptance

- **GIVEN** a glTF file with one animation that rotates node 1
- **WHEN** it loads
- **THEN** Animation0 is a clip with a rotation curve for node 1

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build: a loader that drops rotation curves
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HTD-121 fails

### Requirement: HTD-122 Gltf animation sampler errors

If a glTF animation channel references a sampler that does not exist, then the Hearth glTF loader shall fail the load with a missing animation sampler error naming the animation.

Source: Bevy v0.20.1 `crates/bevy_gltf/src/loader/mod.rs:124`.

Bridge ops: OP-IO; bridge gaps: none (groups and gaps are defined in design.md).

#### Scenario: Acceptance

- **GIVEN** an animation channel whose sampler index is out of range
- **WHEN** the file loads
- **THEN** the load fails with MissingAnimationSampler

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build: a loader that skips the channel
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HTD-122 fails
