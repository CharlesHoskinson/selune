# Hearth 3D: glTF loading

## ADDED Requirements

### Requirement: HTD-102 Gltf asset contents

When a glTF or GLB file loads, the Hearth glTF loader shall produce a glTF asset that holds handles to its scenes, meshes, nodes in index order, skins used by nodes in no guaranteed order, materials (none with material loading off) and animations (only with the bevy_animation feature and animation loading on), a name-to-handle map for each of these kinds holding the named items, the default scene named by the file or none, and the source document only with include source set.

Source: Bevy v0.20.1 `crates/bevy_gltf/src/assets.rs:18`, `crates/bevy_gltf/src/loader/mod.rs:247`, `crates/bevy_gltf/src/loader/mod.rs:679`, `crates/bevy_gltf/src/loader/mod.rs:1027`, `crates/bevy_gltf/src/loader/mod.rs:1151`.

Known Bevy quirk: the skins list is collected from a hash map keyed by skin index, so its order is hash order rather than index order, `crates/bevy_gltf/src/loader/mod.rs:1160`.

Bridge ops: OP-IO; bridge gaps: BG-13, BG-14 (groups and gaps are defined in design.md).

#### Scenario: Acceptance

- **GIVEN** a glTF file with 2 scenes, 3 meshes and 1 material, scene 1 named Main and the scene field set to 1
- **WHEN** it loads with default settings
- **THEN** the asset holds 2 scenes, 3 meshes and 1 material, the named scenes map holds Main, the default scene is the handle of Scene1 and the source is empty

#### Scenario: No default scene

- **GIVEN** a glTF file with 1 scene and no scene field
- **WHEN** it loads
- **THEN** the default scene of the asset is empty

#### Scenario: Materials off

- **GIVEN** loader settings whose material loading flags are empty
- **WHEN** a glTF file with 1 material loads
- **THEN** the asset materials list and named materials map are empty

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build: a loader that drops named lookups
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HTD-102 fails

### Requirement: HTD-103 Gltf sub-asset types

When a glTF mesh, node or skin is loaded, the Hearth glTF loader shall create a labelled sub-asset that carries its index, its glTF name or else the generated name GltfMeshN, GltfNodeN or GltfSkinN, its primitives, children or joints and its extras, with each mesh primitive carrying its index, parent mesh index, mesh handle, material, primitive and material extras and the label MeshN/PrimitiveM.

Source: Bevy v0.20.1 `crates/bevy_gltf/src/assets.rs:56`, `crates/bevy_gltf/src/assets.rs:69`, `crates/bevy_gltf/src/assets.rs:120`, `crates/bevy_gltf/src/assets.rs:183`, `crates/bevy_gltf/src/assets.rs:238`, `crates/bevy_gltf/src/loader/mod.rs:883`.

Bridge ops: OP-IO; bridge gaps: none (groups and gaps are defined in design.md).

#### Scenario: Acceptance

- **GIVEN** a mesh at index 2 named Hull with two primitives
- **WHEN** it loads
- **THEN** the mesh asset label is Mesh2 and its primitives have labels Mesh2/Primitive0 and Mesh2/Primitive1 and names Hull.0 and Hull.1

#### Scenario: Generated names

- **GIVEN** an unnamed node at index 3 and an unnamed mesh at index 1 with one primitive
- **WHEN** it loads
- **THEN** the node asset is named GltfNode3, the mesh asset is named GltfMesh1 and its primitive is named Mesh

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build: a build that labels primitives Primitive0 without the mesh
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HTD-103 fails

### Requirement: HTD-104 Gltf asset labels

The Hearth glTF loader shall format asset labels as SceneN, NodeN, MeshN, MeshN/PrimitiveM, TextureN, MaterialN with the suffix (inverted) after a space for scale-inverted materials, DefaultMaterial, AnimationN, SkinN and SkinN/InverseBindMatrices.

Source: Bevy v0.20.1 `crates/bevy_gltf/src/label.rs:33`, `crates/bevy_gltf/src/label.rs:69`, `crates/bevy_gltf/src/label.rs:81`, `crates/bevy_gltf/src/label.rs:112`, `crates/bevy_gltf/src/loader/gltf_ext/material.rs:162`.

Bridge ops: none (host-free); bridge gaps: none (groups and gaps are defined in design.md).

#### Scenario: Acceptance

- **GIVEN** the label for material 3 with scale inverted
- **WHEN** it is formatted
- **THEN** it reads Material3 (inverted)

#### Scenario: Primitive without material

- **GIVEN** a primitive with no material index
- **WHEN** its material label is formatted
- **THEN** it reads DefaultMaterial

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build: a build that formats Material3_inverted
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HTD-104 fails

### Requirement: HTD-105 Gltf extras and names

When a glTF scene, node, primitive or punctual light spawns, the Hearth glTF loader shall attach raw extras JSON text and names as components: scene name and extras on the scene root entity, node extras on the node entity, primitive, mesh and material extras and mesh and material names on each primitive entity, light name and extras on the light entity, and a Name of the scene name or SceneN, the node name or GltfNodeN, and the mesh name or Mesh joined by a dot to any material name.

Source: Bevy v0.20.1 `crates/bevy_gltf/src/assets.rs:268`, `crates/bevy_gltf/src/loader/mod.rs:1086`, `crates/bevy_gltf/src/loader/mod.rs:1574`, `crates/bevy_gltf/src/loader/mod.rs:1718`, `crates/bevy_gltf/src/loader/mod.rs:1778`, `crates/bevy_gltf/src/loader/mod.rs:1050`, `crates/bevy_gltf/src/loader/gltf_ext/scene.rs:15`, `crates/bevy_gltf/src/loader/gltf_ext/mesh.rs:10`.

Bridge ops: OP-IO; bridge gaps: none (groups and gaps are defined in design.md).

#### Scenario: Acceptance

- **GIVEN** a node with extras {"a":1} that holds a mesh named Hull with one primitive
- **WHEN** the scene spawns
- **THEN** the node entity holds glTF extras {"a":1} and the primitive entity under it holds the glTF mesh name Hull

#### Scenario: Scene name

- **GIVEN** a scene named Level with extras {"b":2}
- **WHEN** the scene spawns
- **THEN** the scene root entity holds the glTF scene name Level, glTF scene extras {"b":2} and the Name Level

#### Scenario: Generated entity names

- **GIVEN** an unnamed scene at index 0 holding an unnamed node at index 4 whose mesh Hull has one primitive with material Steel
- **WHEN** the scene spawns
- **THEN** the scene root entity is named Scene0, the node entity GltfNode4 and the primitive entity Hull.Steel

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build: a build that drops mesh names
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HTD-105 fails

### Requirement: HTD-106 Gltf loader settings defaults

When glTF loader settings are deserialised with fields missing, the Hearth glTF loader shall fill each missing field with its default: meshes and materials kept in both the main and render worlds, cameras, lights and animations loaded, source not included, no default sampler, sampler override off, validation on, and no coordinate conversion, skinned mesh bounds policy or mesh compression override.

Source: Bevy v0.20.1 `crates/bevy_gltf/src/loader/mod.rs:188`, `crates/bevy_gltf/src/loader/mod.rs:226`, `crates/bevy_gltf/src/loader/mod.rs:2773`.

Bridge ops: none (host-free); bridge gaps: none (groups and gaps are defined in design.md).

Bevy tests mapped as evidence: partial_loader_settings_use_defaults (`crates/bevy_gltf/src/loader/mod.rs:2773`).

#### Scenario: Acceptance

- **GIVEN** settings JSON {"load_cameras": false}
- **WHEN** it is deserialised
- **THEN** load_cameras is false and every other field equals the default

#### Scenario: Empty object

- **GIVEN** settings JSON {}
- **WHEN** it is deserialised
- **THEN** override_sampler is false, validate is true and convert_coordinates, skinned_mesh_bounds_policy and mesh_compression are empty

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build: a build that zeroes missing fields
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HTD-106 fails

### Requirement: HTD-107 Gltf node hierarchy

When a glTF file loads, the Hearth glTF loader shall create one node sub-asset per glTF node that lists its direct child nodes, and for each scene spawn one entity per node reachable from the scene root nodes with the node local transform, each as a child of its parent node entity and the root node entities as children of the scene root entity.

Source: Bevy v0.20.1 `crates/bevy_gltf/src/loader/mod.rs:957`, `crates/bevy_gltf/src/loader/mod.rs:1046`, `crates/bevy_gltf/src/loader/mod.rs:1550`, `crates/bevy_gltf/src/loader/mod.rs:1845`, `crates/bevy_gltf/src/loader/gltf_ext/scene.rs:29`.

Bridge ops: OP-IO; bridge gaps: none (groups and gaps are defined in design.md).

Bevy tests mapped as evidence: single_node (`crates/bevy_gltf/src/loader/mod.rs:2199`), node_hierarchy_no_hierarchy (`crates/bevy_gltf/src/loader/mod.rs:2238`), node_hierarchy_simple_hierarchy (`crates/bevy_gltf/src/loader/mod.rs:2278`), node_hierarchy_hierarchy (`crates/bevy_gltf/src/loader/mod.rs:2319`).

#### Scenario: Acceptance

- **GIVEN** a glTF file with nodes l1 and l2 where l1 has child l2 and the scene roots are [0]
- **WHEN** it loads
- **THEN** the node asset l1 lists one child, l2 lists none, and in the spawned scene the l2 entity is a child of the l1 entity, which is a child of the scene root entity

#### Scenario: Unreachable node

- **GIVEN** a glTF file with nodes l1 and l2, no children and scene roots [0]
- **WHEN** it loads
- **THEN** both node assets exist but the scene holds an entity for l1 only

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build: a build that flattens the hierarchy
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HTD-107 fails

### Requirement: HTD-108 Gltf cyclic or missing nodes

If a glTF node hierarchy reachable from a scene root node contains a cycle, or a node child index names no node and loader validation is on, then the Hearth glTF loader shall fail the load.

Source: Bevy v0.20.1 `crates/bevy_gltf/src/loader/gltf_ext/mod.rs:27`, `crates/bevy_gltf/src/loader/gltf_ext/scene.rs:47`, `crates/bevy_gltf/src/loader/mod.rs:253`, `crates/bevy_gltf/src/loader/mod.rs:954`.

Bridge ops: OP-IO; bridge gaps: none (groups and gaps are defined in design.md).

Bevy tests mapped as evidence: node_hierarchy_cyclic (`crates/bevy_gltf/src/loader/mod.rs:2388`), node_hierarchy_missing_node (`crates/bevy_gltf/src/loader/mod.rs:2431`).

#### Scenario: Acceptance

- **GIVEN** a glTF file where node 0 is a child of node 1, node 1 a child of node 0 and node 0 is a scene root
- **WHEN** it loads
- **THEN** the load state is failed with a circular children error

#### Scenario: Missing child

- **GIVEN** a glTF file where node 0 lists child 2 and only nodes 0 and 1 exist, with default settings
- **WHEN** it loads
- **THEN** the load state is failed

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build: a loader that recurses without a cycle check
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HTD-108 fails

### Requirement: HTD-109 Gltf skins

When a glTF skin loads, the Hearth glTF loader shall create its inverse bind matrices as the sub-asset SkinN/InverseBindMatrices, using identity matrices for a skin without an inverse bind matrix accessor, and give each primitive entity of a node that uses the skin a skinned mesh component that lists the joint node entities in the skin joint order, logging a warning but keeping every joint for more than 256 joints.

Source: Bevy v0.20.1 `crates/bevy_gltf/src/loader/mod.rs:81`, `crates/bevy_gltf/src/loader/mod.rs:917`, `crates/bevy_gltf/src/loader/mod.rs:957`, `crates/bevy_gltf/src/loader/mod.rs:1115`, `crates/bevy_gltf/src/loader/mod.rs:1747`.

Bridge ops: OP-IO; bridge gaps: none (groups and gaps are defined in design.md).

Bevy tests mapped as evidence: skin_node (`crates/bevy_gltf/src/loader/mod.rs:2473`).

#### Scenario: Acceptance

- **GIVEN** a glTF file with a node that has a mesh and a skin of joints [1, 2]
- **WHEN** it loads
- **THEN** each primitive entity under the skinned node holds a skinned mesh whose joints are the entities of nodes 1 and 2 in that order, the skin asset lists the node handles of 1 and 2 in order and Skin0/InverseBindMatrices exists

#### Scenario: Over joint limit

- **GIVEN** a skin with 300 joints
- **WHEN** it loads
- **THEN** a warning is logged and the skin keeps all 300 joints

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build: a loader that reverses joint order
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HTD-109 fails

### Requirement: HTD-110 Gltf errors

If a glTF file fails glTF validation, has an unsupported primitive mode, a missing binary blob, an undecodable base64 data URI, a buffer data URI of a MIME type other than application/octet-stream or application/gltf-buffer, an unresolvable buffer or image URI, a buffer or image URI that percent-decodes to invalid UTF-8, an unreadable buffer file or an embedded image that fails to decode, then the Hearth glTF loader shall fail the load with the matching glTF error.

Source: Bevy v0.20.1 `crates/bevy_gltf/src/loader/mod.rs:85`, `crates/bevy_gltf/src/loader/mod.rs:253`, `crates/bevy_gltf/src/loader/mod.rs:758`, `crates/bevy_gltf/src/loader/mod.rs:1201`, `crates/bevy_gltf/src/loader/mod.rs:1917`, `crates/bevy_gltf/src/loader/mod.rs:1236`, `crates/bevy_gltf/src/loader/mod.rs:1927`.

Deviation from Bevy v0.20.1: Bevy unwraps the UTF-8 decode of a percent-decoded buffer or image URI and panics; the asset server catches that as an asset loader panic on native targets but a panic=abort target such as wasm32 terminates, so Hearth fails the load with an invalid URI error on every target (Q5-rule), citing crates/bevy_gltf/src/loader/mod.rs:1236, crates/bevy_gltf/src/loader/mod.rs:1929 and crates/bevy_asset/src/server/mod.rs:1494.

Bridge ops: OP-IO; bridge gaps: BG-14 (groups and gaps are defined in design.md).

Bevy tests mapped as evidence: image_error_is_an_error (`crates/bevy_gltf/src/loader/mod.rs:2706`).

#### Scenario: Acceptance

- **GIVEN** a glTF file whose texture image is a buffer view of 1 byte with MIME type image/png
- **WHEN** it loads
- **THEN** the load fails with an image error

#### Scenario: Buffer MIME type

- **GIVEN** a buffer data URI with MIME type text/plain
- **WHEN** it loads
- **THEN** the load fails with an unsupported buffer format error

#### Scenario: External image

- **GIVEN** a texture whose image URI names a file that fails to decode
- **WHEN** it loads
- **THEN** the glTF load itself does not fail; only the nested image load fails

#### Scenario: Invalid UTF-8 URI

- **GIVEN** a buffer whose URI is %FF.bin
- **WHEN** it loads
- **THEN** the load fails with an invalid buffer URI error and the process keeps running

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build: a loader that substitutes a placeholder image
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HTD-110 fails

### Requirement: HTD-111 Gltf buffers from custom asset sources

When a glTF file in a custom asset source references relative buffer or image URIs, the Hearth glTF loader shall resolve them against the glTF asset path and read them from the same asset source.

Source: Bevy v0.20.1 `crates/bevy_gltf/src/loader/mod.rs:1255`, `crates/bevy_gltf/src/loader/mod.rs:1938`, `crates/bevy_gltf/src/loader/mod.rs:2030`.

Bridge ops: OP-IO; bridge gaps: BG-13 (groups and gaps are defined in design.md).

Bevy tests mapped as evidence: reads_buffer_in_custom_asset_source (`crates/bevy_gltf/src/loader/mod.rs:2585`), reads_images_in_custom_asset_source (`crates/bevy_gltf/src/loader/mod.rs:2620`).

#### Scenario: Acceptance

- **GIVEN** a glTF file in source custom:// that references abc.bin
- **WHEN** it loads
- **THEN** the buffer bytes come from custom://abc.bin

#### Scenario: Image

- **GIVEN** a glTF file in source custom:// whose texture image URI is abc.png
- **WHEN** it loads with dependencies
- **THEN** the image is loaded from custom://abc.png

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

When a glTF primitive attribute is converted, the Hearth glTF loader shall map POSITION, NORMAL, TANGENT, COLOR_0, TEXCOORD_0, TEXCOORD_1, JOINTS_0, WEIGHTS_0 and registered custom attribute names to mesh attributes, and skip with a warning, without failing the load, any attribute with a wrong format, failed access or unknown name and any JOINTS_0 or WEIGHTS_0 of a mesh used by no skinned node.

Source: Bevy v0.20.1 `crates/bevy_gltf/src/vertex_attributes.rs:264`, `crates/bevy_gltf/src/vertex_attributes.rs:280`, `crates/bevy_gltf/src/loader/mod.rs:763`, `crates/bevy_gltf/src/lib.rs:265`, `crates/bevy_gltf/src/loader/mod.rs:764`.

Bridge ops: OP-IO; bridge gaps: none (groups and gaps are defined in design.md).

#### Scenario: Acceptance

- **GIVEN** a primitive with a custom attribute _BLEND registered through the plugin with the matching format
- **WHEN** it loads
- **THEN** the mesh holds the registered attribute

#### Scenario: Unknown attribute

- **GIVEN** a primitive with an unregistered attribute _FOO and a COLOR_1 attribute
- **WHEN** it loads
- **THEN** the load succeeds, a warning is logged for each and the mesh holds neither attribute

#### Scenario: Joints without skin

- **GIVEN** a mesh with JOINTS_0 and WEIGHTS_0 used only by a node without a skin
- **WHEN** it loads
- **THEN** a warning is logged for each and the mesh holds neither joint attribute

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build: a loader that returns UnknownName for registered attributes
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HTD-113 fails

### Requirement: HTD-114 Gltf coordinate conversion

Where glTF mesh coordinate conversion is enabled by the loader settings or else the plugin default, which is off, the Hearth glTF loader shall negate X and Z of mesh positions, normals, tangent directions, morph target displacements and primitive bounds, multiply inverse bind matrices by a scale of -1, 1, -1 and give each primitive entity a 180 degree rotation around Y.

Source: Bevy v0.20.1 `crates/bevy_gltf/src/convert_coordinates.rs:14`, `crates/bevy_gltf/src/convert_coordinates.rs:64`, `crates/bevy_gltf/src/convert_coordinates.rs:101`, `crates/bevy_gltf/src/vertex_attributes.rs:140`, `crates/bevy_gltf/src/loader/mod.rs:296`.

Bridge ops: none (host-free); bridge gaps: none (groups and gaps are defined in design.md).

#### Scenario: Acceptance

- **GIVEN** a position (1, 2, 3) and a tangent (1, 0, 0, -1) with mesh conversion on
- **WHEN** they are converted
- **THEN** they become (-1, 2, -3) and (-1, 0, 0, -1)

#### Scenario: Default off

- **GIVEN** default plugin and loader settings
- **WHEN** a position (1, 2, 3) loads
- **THEN** it stays (1, 2, 3)

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build: a build that negates Y
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HTD-114 fails

### Requirement: HTD-166 Gltf scene entity rotation

Where scene entity rotation is enabled by the loader settings or else the plugin default, which is off, the Hearth glTF loader shall give the scene root entity it spawns for each glTF scene a 180 degree rotation around Y and leave the transforms of the node entities under it unchanged.

Source: Bevy v0.20.1 `crates/bevy_gltf/src/convert_coordinates.rs:76`, `crates/bevy_gltf/src/convert_coordinates.rs:93`, `crates/bevy_gltf/src/loader/mod.rs:296`, `crates/bevy_gltf/src/loader/mod.rs:1044`.

Bridge ops: none (host-free); bridge gaps: none (groups and gaps are defined in design.md).

#### Scenario: Acceptance

- **GIVEN** a glTF scene with one root node at translation (1, 0, 0) and loader settings with scene entity rotation on
- **WHEN** the scene loads
- **THEN** the scene root entity has the rotation quaternion (0, 1, 0, 0) and the node entity keeps translation (1, 0, 0)

#### Scenario: Default off

- **GIVEN** default plugin and loader settings
- **WHEN** the same scene loads
- **THEN** the scene root entity has the identity transform

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build: a build that rotates each node entity instead of the scene root
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HTD-166 fails

### Requirement: HTD-115 Gltf default image sampler

When the default glTF image sampler is replaced, the Hearth glTF loader shall use the new descriptor as the base sampler for textures of glTF files loaded afterwards whose loader settings give no default sampler, overlay on it the glTF wrap modes and, with anisotropy clamp 1, the glTF filters for loads without sampler override, and leave already loaded images unchanged.

Source: Bevy v0.20.1 `crates/bevy_gltf/src/lib.rs:176`, `crates/bevy_gltf/src/lib.rs:200`, `crates/bevy_gltf/src/loader/mod.rs:612`, `crates/bevy_gltf/src/loader/mod.rs:1211`, `crates/bevy_gltf/src/loader/gltf_ext/texture.rs:7`.

Bridge ops: OP-FRAME, OP-PROGRAM, OP-GEOM, OP-TEX, OP-FBO, OP-STATE; bridge gaps: BG-09, BG-15 (groups and gaps are defined in design.md).

#### Scenario: Acceptance

- **GIVEN** the default sampler set to nearest filtering
- **WHEN** a glTF texture without its own sampler loads
- **THEN** its image uses nearest filtering and repeat addressing in U and V

#### Scenario: glTF filter overlay

- **GIVEN** the default sampler set to nearest filtering and a glTF sampler with mag filter linear
- **WHEN** the texture loads
- **THEN** its image mag filter is linear

#### Scenario: Sampler override

- **GIVEN** loader settings with override_sampler on and a glTF sampler with mag filter linear
- **WHEN** the texture loads with the default sampler set to nearest filtering
- **THEN** its image uses the default sampler unchanged with nearest mag filter

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build: a build that caches the old descriptor
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HTD-115 fails

### Requirement: HTD-116 Gltf skinned mesh bounds policy

When a primitive entity of a glTF node with a skin spawns, the Hearth glTF loader shall apply the skinned mesh bounds policy from the loader settings or else the plugin default Dynamic, where Dynamic adds the dynamic skinned mesh bounds marker and generates skinned mesh bounds on the mesh asset, BindPose keeps only the Aabb from the glTF accessor bounds, and NoFrustumCulling adds the no-frustum-culling marker to that Aabb.

Source: Bevy v0.20.1 `crates/bevy_gltf/src/lib.rs:208`, `crates/bevy_gltf/src/loader/mod.rs:301`, `crates/bevy_gltf/src/loader/mod.rs:863`, `crates/bevy_gltf/src/loader/mod.rs:1687`, `crates/bevy_gltf/src/loader/mod.rs:1716`.

Bridge ops: none (host-free); bridge gaps: none (groups and gaps are defined in design.md).

#### Scenario: Acceptance

- **GIVEN** a skinned mesh with policy NoFrustumCulling
- **WHEN** the scene spawns
- **THEN** the primitive entity holds the no-frustum-culling marker and an Aabb

#### Scenario: Default

- **GIVEN** a skinned mesh with no policy set
- **WHEN** the scene spawns
- **THEN** the primitive entity holds the dynamic skinned mesh bounds marker

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build: a build that applies bind pose bounds
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HTD-116 fails

### Requirement: HTD-117 Gltf extension handlers

When glTF extension handlers are registered, the Hearth glTF loader shall give each load a fresh clone of every handler, call its hooks once per root, animation, texture, material asset, primitive, mesh, spawned primitive, node, light and completed scene and once for collected animations, even without extension data, call the material hook again for each scale-inverted or default material first created at scene spawn, and use a mesh a primitive hook supplies instead of decoding the primitive.

Source: Bevy v0.20.1 `crates/bevy_gltf/src/loader/extensions/mod.rs:34`, `crates/bevy_gltf/src/loader/extensions/mod.rs:62`, `crates/bevy_gltf/src/loader/mod.rs:260`, `crates/bevy_gltf/src/loader/mod.rs:739`, `crates/bevy_gltf/src/loader/mod.rs:1905`, `crates/bevy_gltf/src/loader/mod.rs:598`, `crates/bevy_gltf/src/loader/mod.rs:1643`, `crates/bevy_gltf/src/loader/mod.rs:1658`, `crates/bevy_gltf/src/loader/mod.rs:1752`.

Bridge ops: OP-IO; bridge gaps: none (groups and gaps are defined in design.md).

#### Scenario: Acceptance

- **GIVEN** a handler registered for a custom node extension and a scene with two nodes, one carrying that extension
- **WHEN** the glTF file loads
- **THEN** the node hook is called once for each node entity and sees the extension data on that one node

#### Scenario: Fresh state

- **GIVEN** a handler that counts calls in its own state
- **WHEN** two glTF files load
- **THEN** each load starts from a fresh clone of the registered handler

#### Scenario: Inverted material variant

- **GIVEN** material 0 used by one node with scale (1, 1, 1) and one node with scale (-1, 1, 1)
- **WHEN** the glTF file loads
- **THEN** the material hook is called once with label Material0 and once more with label Material0 (inverted)

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build: a loader that never calls handlers
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HTD-117 fails

### Requirement: HTD-118 Gltf morph targets

When a glTF primitive has morph targets, the Hearth glTF loader shall store each target position, normal and tangent displacement on the mesh with missing components as zero, take target names from any targetNames list in the mesh extras, and, with mesh loading on, give the node entity morph weights from the mesh default weights padded with zeros to the largest primitive target count.

Source: Bevy v0.20.1 `crates/bevy_gltf/src/loader/mod.rs:800`, `crates/bevy_gltf/src/loader/mod.rs:1699`, `crates/bevy_gltf/src/loader/mod.rs:1883`, `crates/bevy_gltf/src/loader/mod.rs:2058`, `crates/bevy_gltf/src/loader/mod.rs:2109`.

Bridge ops: OP-IO; bridge gaps: none (groups and gaps are defined in design.md).

#### Scenario: Acceptance

- **GIVEN** a primitive with two morph targets and mesh extras {"targetNames":["Smile","Frown"]}
- **WHEN** it loads
- **THEN** the mesh has two morph targets named Smile and Frown

#### Scenario: Weights padding

- **GIVEN** a mesh with weights [0.5] whose primitive has two morph targets
- **WHEN** the scene spawns
- **THEN** the node entity holds morph weights [0.5, 0.0] and the primitive entity references the node entity weights

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build: a loader that drops target names
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HTD-118 fails

### Requirement: HTD-119 Gltf punctual lights

Where light loading is on, when a glTF node holds a KHR punctual light, the Hearth glTF loader shall spawn a child entity of the node entity with a matching directional, point or spot light whose colour is the glTF sRGB colour, directional illuminance equals the glTF intensity, point and spot intensity is 4 pi times the glTF intensity, range is the glTF range or else 20, point and spot radius is 0, and spot cone angles are the glTF inner and outer cone angles.

Source: Bevy v0.20.1 `crates/bevy_gltf/src/loader/mod.rs:200`, `crates/bevy_gltf/src/loader/mod.rs:1766`, `crates/bevy_gltf/src/loader/mod.rs:1790`, `crates/bevy_gltf/src/loader/mod.rs:1813`, `crates/bevy_gltf/src/loader/mod.rs:1798`.

Deviation from Bevy v0.20.1: Bevy sets the spot light radius, which its own field documentation defines as the emitter size that widens specular highlights, to the glTF range (or 0), while point lights get radius 0; Hearth gives spot lights radius 0 like point lights (Q5-rule), citing crates/bevy_gltf/src/loader/mod.rs:1824 and crates/bevy_light/src/spot_light.rs:50.

Bridge ops: OP-IO; bridge gaps: none (groups and gaps are defined in design.md).

#### Scenario: Acceptance

- **GIVEN** a node with a KHR spot light of outer cone 0.5 and intensity 1
- **WHEN** the scene spawns
- **THEN** a child entity of the node entity holds a spot light with outer angle 0.5, intensity 4 pi and range 20

#### Scenario: Lights off

- **GIVEN** loader settings with load_lights false
- **WHEN** the same file loads
- **THEN** no light entity is spawned

#### Scenario: Spot range is not radius

- **GIVEN** a node with a KHR spot light of range 15
- **WHEN** the scene spawns
- **THEN** the spot light has range 15 and radius 0

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build: a loader that ignores the cone angles
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HTD-119 fails

### Requirement: HTD-120 Gltf cameras

Where camera loading is on, when a glTF node holds a camera, the Hearth glTF loader shall add to the node entity a 3D camera, active only for the first camera spawned across the scenes of the file in scene and depth-first node order, with a perspective projection from yfov, znear and the optional zfar and aspect ratio, or an orthographic projection from znear, zfar and a fixed horizontal viewport width of xmag.

Source: Bevy v0.20.1 `crates/bevy_gltf/src/loader/mod.rs:198`, `crates/bevy_gltf/src/loader/mod.rs:1581`, `crates/bevy_gltf/src/loader/mod.rs:1597`, `crates/bevy_gltf/src/loader/mod.rs:1613`, `crates/bevy_gltf/src/loader/mod.rs:1036`.

Bridge ops: OP-IO; bridge gaps: none (groups and gaps are defined in design.md).

#### Scenario: Acceptance

- **GIVEN** a node with a perspective camera of yfov 0.8
- **WHEN** the scene spawns
- **THEN** the node entity holds a perspective projection with field of view 0.8 and an active camera

#### Scenario: Second camera

- **GIVEN** a file with two camera nodes
- **WHEN** the scene spawns
- **THEN** only the first camera spawned is active

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build: a loader that spawns orthographic cameras only
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HTD-120 fails

### Requirement: HTD-121 Gltf animations

Where the bevy_animation feature and animation loading are on, when a glTF file holds animations, the Hearth glTF loader shall create one animation clip per glTF animation, labelled AnimationN and listed in the named map under its name, with linear, step or cubic spline translation, rotation, scale and morph weight curves keyed by the node name path from the scene root, skipping with a warning any channel with sparse input, no keyframes, invalid data or an unreachable node.

Source: Bevy v0.20.1 `crates/bevy_gltf/src/loader/mod.rs:204`, `crates/bevy_gltf/src/loader/mod.rs:306`, `crates/bevy_gltf/src/loader/mod.rs:564`, `crates/bevy_gltf/src/loader/mod.rs:1102`, `crates/bevy_gltf/src/loader/gltf_ext/scene.rs:71`, `crates/bevy_gltf/src/label.rs:90`.

Bridge ops: OP-IO; bridge gaps: none (groups and gaps are defined in design.md).

#### Scenario: Acceptance

- **GIVEN** a glTF file with one animation that rotates node 1, a child of scene root node 0
- **WHEN** it loads
- **THEN** Animation0 is a clip with a rotation curve for the target id of the name path from node 0 to node 1, and the node 0 entity holds an animation player

#### Scenario: Unreachable node

- **GIVEN** an animation channel that targets a node outside every scene tree
- **WHEN** it loads
- **THEN** the channel is skipped with a warning and the load succeeds

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build: a loader that drops rotation curves
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HTD-121 fails

### Requirement: HTD-122 Gltf animation sampler errors

If animation loading is on and the reader of a glTF animation channel yields no sampler input or output data, then the Hearth glTF loader shall fail the load with a missing animation sampler error carrying the animation index.

Source: Bevy v0.20.1 `crates/bevy_gltf/src/loader/mod.rs:124`, `crates/bevy_gltf/src/loader/mod.rs:322`, `crates/bevy_gltf/src/loader/mod.rs:551`.

Bridge ops: OP-IO; bridge gaps: none (groups and gaps are defined in design.md).

#### Scenario: Acceptance

- **GIVEN** animation 0 with a channel whose sampler output cannot be read
- **WHEN** the file loads
- **THEN** the load fails with MissingAnimationSampler(0)

#### Scenario: Sparse input

- **GIVEN** a channel whose sampler input accessor is sparse
- **WHEN** the file loads
- **THEN** the channel is skipped with a warning and no error is raised

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build: a loader that skips the channel
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HTD-122 fails

### Requirement: HTD-176 Gltf skin joint outside scene

If a primitive entity of a skinned node spawns in a glTF scene and a joint node of its skin has no entity in that scene, then the Hearth glTF loader shall fail the load with an error instead of panicking.

Source: Bevy v0.20.1 `crates/bevy_gltf/src/loader/mod.rs:1115`, `crates/bevy_gltf/src/loader/mod.rs:1120`, `crates/bevy_asset/src/server/mod.rs:1494`.

Deviation from Bevy v0.20.1: Bevy indexes the scene node-to-entity map with the joint node index and panics when the joint is not spawned in that scene; the asset server catches the panic as an asset loader panic on native targets but a panic=abort target such as wasm32 terminates, so Hearth fails the load with a skin joint error on every target (Q5-rule), citing crates/bevy_gltf/src/loader/mod.rs:1120.

Bridge ops: OP-IO; bridge gaps: none (groups and gaps are defined in design.md).

#### Scenario: Acceptance

- **GIVEN** a glTF file whose scene roots are [0], node 0 has a mesh and a skin of joints [1], and node 1 is in no scene
- **WHEN** it loads
- **THEN** the load fails with a skin joint error and the process keeps running

#### Scenario: Joint in scene

- **GIVEN** the same file with node 1 a child of node 0
- **WHEN** it loads
- **THEN** the load succeeds and the primitive entity holds a skinned mesh with the node 1 entity as its joint

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build: a loader that skips missing joints silently
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HTD-176 fails

### Requirement: HTD-177 Gltf morph weight limit

If mesh loading is on and the padded morph weights of a spawned glTF node exceed 256 entries, then the Hearth glTF loader shall fail the load with a morph target error.

Source: Bevy v0.20.1 `crates/bevy_gltf/src/loader/mod.rs:1883`, `crates/bevy_gltf/src/loader/mod.rs:1896`, `crates/bevy_mesh/src/morph.rs:15`, `crates/bevy_mesh/src/morph.rs:92`.

Bridge ops: OP-IO; bridge gaps: none (groups and gaps are defined in design.md).

#### Scenario: Acceptance

- **GIVEN** a mesh whose default weights list has 257 entries and whose primitive has one morph target
- **WHEN** the scene spawns
- **THEN** the load fails with a morph target error

#### Scenario: At the limit

- **GIVEN** a mesh whose default weights list has 256 entries
- **WHEN** the scene spawns
- **THEN** the load succeeds and the node entity holds 256 morph weights

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build: a loader that truncates the weights to 256
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HTD-177 fails
