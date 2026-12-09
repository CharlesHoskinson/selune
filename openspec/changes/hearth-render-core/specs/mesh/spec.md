# Hearth mesh data, primitives, morph targets and skinning

## ADDED Requirements

### Requirement: HRN-205 Mesh attributes

The Hearth mesh library shall store vertex attributes in a map keyed by attribute id, replacing an attribute inserted under an existing id, and define the built-in attributes Position, Normal, Uv0, Uv1, Tangent, Color, JointWeight and JointIndex with ids 0 to 7, reserving ids below 8 for built-in attributes.

Source: Bevy v0.20.1 `crates/bevy_mesh/src/mesh.rs:464`, `crates/bevy_mesh/src/mesh.rs:340`, `crates/bevy_mesh/src/mesh.rs:403`, `crates/bevy_mesh/src/mesh.rs:407`.

Bridge ops: none (host-free).

#### Scenario: Acceptance

- **GIVEN** a mesh with positions inserted twice with 3 and then 4 vertices
- **WHEN** the position attribute is read
- **THEN** it holds 4 vertices and the position id is 0

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that drops or alters this behaviour
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HRN-205 fails

### Requirement: HRN-206 Attribute format checks

If an attribute is inserted with values whose format differs from the attribute declared format, then the Hearth mesh library shall panic with a message that names the attribute and both formats, without inserting the values.

Source: Bevy v0.20.1 `crates/bevy_mesh/src/mesh.rs:464`, `crates/bevy_mesh/src/mesh.rs:3239`.

Bridge ops: none (host-free).

#### Scenario: Acceptance

- **GIVEN** the position attribute and Float32x2 values
- **WHEN** try_insert_attribute runs
- **THEN** it panics with a message naming Vertex_Position, Float32x2 and Float32x3, also from the try_ variant

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that drops or alters this behaviour
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HRN-206 fails

### Requirement: HRN-207 Mesh data after extraction

If vertex, index or morph data of a mesh is read or written through a fallible accessor after take_gpu_data moved it to the render world, then the Hearth mesh library shall return the ExtractedToRenderWorld access error, with NotFound reserved for a required attribute, index buffer or morph target set that is absent.

Source: Bevy v0.20.1 `crates/bevy_mesh/src/mesh.rs:59`, `crates/bevy_mesh/src/mesh.rs:105`, `crates/bevy_mesh/src/mesh.rs:624`, `crates/bevy_mesh/src/mesh.rs:2701`.

Bridge ops: none (host-free).

#### Scenario: Acceptance

- **GIVEN** a mesh with positions after take_gpu_data ran on it
- **WHEN** try_attribute for positions runs
- **THEN** it returns ExtractedToRenderWorld

#### Scenario: Edge case

- **GIVEN** a mesh that never had indices and was not extracted
- **WHEN** try_indices and try_indices_option run
- **THEN** try_indices returns NotFound and try_indices_option returns no value without error

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that drops or alters this behaviour
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HRN-207 fails

### Requirement: HRN-208 Indices

The Hearth mesh library shall hold indices as U16 or U32, report their length and iterate them as usize, and convert U16 indices to U32 on a push or extend of any value of 65535 or more, keeping the earlier indices in order.

Source: Bevy v0.20.1 `crates/bevy_mesh/src/index.rs:93`, `crates/bevy_mesh/src/index.rs:101`, `crates/bevy_mesh/src/index.rs:118`, `crates/bevy_mesh/src/index.rs:128`.

Bridge ops: none (host-free).

#### Scenario: Acceptance

- **GIVEN** U16 indices 0, 1
- **WHEN** 70000 is pushed
- **THEN** the indices are U32 0, 1, 70000

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that drops or alters this behaviour
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HRN-208 fails

### Requirement: HRN-209 Vertex counts and GPU layout

The Hearth mesh library shall count the vertices of a mesh as the smallest attribute length, compute the vertex size as the sum of attribute format sizes, and build an interleaved vertex buffer and its layout ordered by attribute id.

Source: Bevy v0.20.1 `crates/bevy_mesh/src/mesh.rs:897`, `crates/bevy_mesh/src/mesh.rs:948`, `crates/bevy_mesh/src/mesh.rs:985`, `crates/bevy_mesh/src/mesh.rs:1375`.

Bridge ops: `gl_vertex_attrib_pointer`.

#### Scenario: Acceptance

- **GIVEN** a mesh with 3 positions and 3 normals
- **WHEN** the vertex buffer is built
- **THEN** the vertex size is 24 bytes and the buffer is 72 bytes with position before normal

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that drops or alters this behaviour
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HRN-209 fails

### Requirement: HRN-210 Vertex attribute compression

When a mesh is compressed with compression arguments, the Hearth mesh library shall compress each flagged position, normal, tangent, UV0 and UV1 attribute, quantise each listed Float32 attribute, convert U32 indices to U16 for meshes of at most 65535 vertices with index compression enabled, skip missing attributes, continue past other failures and return the list of failures.

Source: Bevy v0.20.1 `crates/bevy_mesh/src/mesh.rs:1269`, `crates/bevy_mesh/src/mesh.rs:1203`, `crates/bevy_mesh/src/mesh.rs:1248`, `crates/bevy_mesh/src/mesh.rs:1051`.

Bridge ops: none (host-free).

#### Scenario: Acceptance

- **GIVEN** a mesh with float positions and normals and compression of normals enabled
- **WHEN** compress_mesh runs
- **THEN** the normals become an octahedral-encoded format that decodes within 0.01 of the original

#### Scenario: Edge case

- **GIVEN** a mesh with positions only and regular compression arguments
- **WHEN** compress_mesh runs
- **THEN** it returns success although normals, tangents, UVs, colours and joint weights are missing

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that drops or alters this behaviour
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HRN-210 fails

### Requirement: HRN-211 Octahedral encoding

The Hearth mesh library shall encode unit vectors to signed octahedral coordinates in the range -1 to 1 and tangents to octahedral coordinates whose y component carries the tangent sign, and decode both back to the original direction and sign.

Source: Bevy v0.20.1 `crates/bevy_mesh/src/vertex.rs:1185`, `crates/bevy_mesh/src/vertex.rs:1201`, `crates/bevy_mesh/src/vertex.rs:1216`, `crates/bevy_mesh/src/vertex.rs:1225`.

Bridge ops: none (host-free).

#### Scenario: Acceptance

- **GIVEN** the unit vector 0, 0, 1 and a tangent with sign -1
- **WHEN** they are encoded and decoded
- **THEN** the decoded vector is 0, 0, 1 and the tangent sign is -1

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that drops or alters this behaviour
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HRN-211 fails

### Requirement: HRN-212 Duplicate and merge vertices

The Hearth mesh library shall expand an indexed mesh into one vertex per index with no index buffer, leaving a mesh without indices unchanged, and merge byte-equal vertices of a non-indexed mesh into unique vertices with a U32 index buffer, returning IndicesAlreadySet for a mesh that already has indices.

Source: Bevy v0.20.1 `crates/bevy_mesh/src/mesh.rs:1418`, `crates/bevy_mesh/src/mesh.rs:1522`, `crates/bevy_mesh/src/mesh.rs:3194`.

Bridge ops: none (host-free).

#### Scenario: Acceptance

- **GIVEN** a non-indexed quad of 6 vertices with 2 shared positions
- **WHEN** merge_duplicate_vertices runs
- **THEN** the mesh has 4 vertices and 6 indices

#### Scenario: Edge case

- **GIVEN** a mesh that already has indices
- **WHEN** merge_duplicate_vertices runs
- **THEN** it returns IndicesAlreadySet and the mesh is unchanged

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that drops or alters this behaviour
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HRN-212 fails

### Requirement: HRN-213 Invert winding

The Hearth mesh library shall invert winding by swapping the second and third index of each triangle of a triangle list and reversing the whole index list of a line list or strip topology, do nothing without indices, and return WrongTopology for point lists and AbruptIndicesEnd for a triangle or line list whose length is not a multiple of 3 or 2.

Source: Bevy v0.20.1 `crates/bevy_mesh/src/mesh.rs:1637`, `crates/bevy_mesh/src/index.rs:51`.

Bridge ops: none (host-free).

#### Scenario: Acceptance

- **GIVEN** triangle list indices 0, 3, 1, 1, 3, 2
- **WHEN** with_inverted_winding runs
- **THEN** the indices are 0, 1, 3, 1, 2, 3

#### Scenario: Edge case

- **GIVEN** line list indices 0, 1, 2
- **WHEN** invert_winding runs
- **THEN** it returns AbruptIndicesEnd

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that drops or alters this behaviour
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HRN-213 fails

### Requirement: HRN-214 Normal computation

The Hearth mesh library shall compute normals only for triangle lists, flat for a non-indexed mesh and smooth for an indexed mesh, weighting face normals by corner angle by default or by area on request, and normalise each summed normal, using zero for a zero-length sum.

Source: Bevy v0.20.1 `crates/bevy_mesh/src/mesh.rs:1707`, `crates/bevy_mesh/src/mesh.rs:1747`, `crates/bevy_mesh/src/mesh.rs:1811`, `crates/bevy_mesh/src/mesh.rs:1892`, `crates/bevy_mesh/src/mesh.rs:2001`.

Bridge ops: none (host-free).

#### Scenario: Acceptance

- **GIVEN** an indexed mesh of two triangles of areas 1 and 3 sharing a vertex
- **WHEN** area-weighted normals are computed
- **THEN** the shared vertex normal is the normalised sum of the face normals weighted 1 and 3

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that drops or alters this behaviour
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HRN-214 fails

### Requirement: HRN-215 Tangent generation

Where the bevy_mikktspace feature is enabled, the Hearth mesh library shall generate MikkTSpace tangents for a triangle-list mesh with Float32x3 positions and normals and Float32x2 UV0, and otherwise return a GenerateTangentsError naming the unsupported topology, the missing attribute or the attribute with the wrong format.

Source: Bevy v0.20.1 `crates/bevy_mesh/src/mesh.rs:2174`, `crates/bevy_mesh/src/mikktspace.rs:79`.

Bridge ops: none (host-free).

#### Scenario: Acceptance

- **GIVEN** a quad mesh with positions, normals and UVs
- **WHEN** generate_tangents runs
- **THEN** a Float32x4 tangent attribute with 4 values exists

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that drops or alters this behaviour
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HRN-215 fails

### Requirement: HRN-216 Mesh merge

When a mesh is merged into another with the same topology, the Hearth mesh library shall append the values of attributes both meshes hold, ignore attributes only the other mesh holds, append the other indices offset by the original vertex count for two indexed meshes, and return a MeshMergeError for differing topologies or attribute formats.

Source: Bevy v0.20.1 `crates/bevy_mesh/src/mesh.rs:2208`, `crates/bevy_mesh/src/mesh.rs:3203`.

Bridge ops: none (host-free).

#### Scenario: Acceptance

- **GIVEN** two triangle meshes of 3 vertices each with indices 0, 1, 2
- **WHEN** one is merged into the other
- **THEN** the result has 6 vertices and indices 0, 1, 2, 3, 4, 5

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that drops or alters this behaviour
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HRN-216 fails

### Requirement: HRN-217 Mesh transforms

The Hearth mesh library shall transform, translate, rotate and scale a mesh by applying the change to Float32x3 positions, the inverse scale and rotation to normals and the scale and rotation to tangents, renormalising them and keeping the tangent sign, and skip normals and tangents for a near-identity rotation with uniform scale.

Source: Bevy v0.20.1 `crates/bevy_mesh/src/mesh.rs:2316`, `crates/bevy_mesh/src/mesh.rs:2403`, `crates/bevy_mesh/src/mesh.rs:2454`, `crates/bevy_mesh/src/mesh.rs:2527`, `crates/bevy_mesh/src/mesh.rs:3022`.

Bridge ops: none (host-free).

#### Scenario: Acceptance

- **GIVEN** a mesh with position 1, 0, 0 and normal 1, 0, 0
- **WHEN** it is scaled by 2, 1, 1
- **THEN** the position is 2, 0, 0 and the normal is still 1, 0, 0

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that drops or alters this behaviour
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HRN-217 fails

### Requirement: HRN-218 Joint weight normalisation

The Hearth mesh library shall normalise Float32x4 joint weights of each vertex by clamping negative weights to 0 and dividing by their sum, and set the weights of a vertex whose sum is 0 to 1, 0, 0, 0.

Source: Bevy v0.20.1 `crates/bevy_mesh/src/mesh.rs:2586`.

Bridge ops: none (host-free).

#### Scenario: Acceptance

- **GIVEN** a vertex with joint weights 1, 1, 0, 0
- **WHEN** normalize_joint_weights runs
- **THEN** the weights are 0.5, 0.5, 0, 0

#### Scenario: Edge case

- **GIVEN** a vertex with joint weights -1, 0, 0, 0
- **WHEN** normalize_joint_weights runs
- **THEN** the weights are 1, 0, 0, 0

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that drops or alters this behaviour
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HRN-218 fails

### Requirement: HRN-219 Triangle iteration

The Hearth mesh library shall iterate the triangles of an indexed triangle-list or triangle-strip mesh from its positions, swapping the first two indices of every odd strip triangle and skipping triangles with out-of-range indices, and return a MeshTrianglesError for other topologies, missing positions or indices, or a non-Float32x3 position format.

Source: Bevy v0.20.1 `crates/bevy_mesh/src/mesh.rs:2619`, `crates/bevy_mesh/src/index.rs:67`.

Bridge ops: none (host-free).

#### Scenario: Acceptance

- **GIVEN** a triangle strip mesh of 4 vertices with indices 0, 1, 2, 3
- **WHEN** triangles runs
- **THEN** it yields 2 triangles and the second has the reversed winding of its index order

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that drops or alters this behaviour
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HRN-219 fails

### Requirement: HRN-220 GPU data extraction

When mesh data is taken for GPU upload, the Hearth mesh library shall move the vertex, index and morph data out of the main-world mesh and compute the mesh axis-aligned bounding box from its positions.

Source: Bevy v0.20.1 `crates/bevy_mesh/src/mesh.rs:2701`, `crates/bevy_mesh/src/mesh.rs:105`, `crates/bevy_mesh/src/mesh.rs:1013`.

Bridge ops: none (host-free).

#### Scenario: Acceptance

- **GIVEN** a mesh with positions spanning -1 to 1 on each axis
- **WHEN** take_gpu_data runs
- **THEN** the GPU data carries an Aabb of -1 to 1 and the main-world mesh reports ExtractedToRenderWorld

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that drops or alters this behaviour
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HRN-220 fails

### Requirement: HRN-221 Mesh serialisation

Where the serialize feature is enabled, the Hearth mesh library shall serialise a mesh topology, attributes and indices and deserialise them into a mesh with default asset usage, resolving built-in attributes and custom attributes registered with the deserializer and ignoring unregistered custom attributes with a warning.

Source: Bevy v0.20.1 `crates/bevy_mesh/src/mesh.rs:3070`, `crates/bevy_mesh/src/mesh.rs:3106`, `crates/bevy_mesh/src/mesh.rs:3136`, `crates/bevy_mesh/src/mesh.rs:3148`.

Bridge ops: none (host-free).

#### Scenario: Acceptance

- **GIVEN** a mesh with positions, normals and a custom attribute registered with the deserializer
- **WHEN** it is serialised and deserialised
- **THEN** the result equals the original

#### Scenario: Edge case

- **GIVEN** a serialised mesh with a custom attribute not registered with the deserializer
- **WHEN** it is deserialised
- **THEN** the mesh lacks that attribute and keeps its other attributes

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that drops or alters this behaviour
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HRN-221 fails

### Requirement: HRN-222 Morph targets

Where the morph feature is enabled, the Hearth mesh library shall hold morph targets of a mesh as a list of position, normal and tangent displacements with optional target names, and drive them through a MorphWeights component of up to 256 weights and a MeshMorphWeights component holding weights or a reference to a MorphWeights entity.

Source: Bevy v0.20.1 `crates/bevy_mesh/src/mesh.rs:2874`, `crates/bevy_mesh/src/mesh.rs:2951`, `crates/bevy_mesh/src/morph.rs:88`, `crates/bevy_mesh/src/morph.rs:120`.

Bridge ops: none (host-free).

#### Scenario: Acceptance

- **GIVEN** a mesh with 3 morph targets and an entity with MorphWeights of 0.5, 0, 1
- **WHEN** the weights are read
- **THEN** there are 3 weights and the first is 0.5

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that drops or alters this behaviour
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HRN-222 fails

### Requirement: HRN-223 Morph target limit

If a MorphWeights component is created with more than 256 weights, then the Hearth mesh library shall return the TooManyTargets morph build error with the weight count.

Source: Bevy v0.20.1 `crates/bevy_mesh/src/morph.rs:88`, `crates/bevy_mesh/src/morph.rs:15`.

Bridge ops: none (host-free).

#### Scenario: Acceptance

- **GIVEN** a list of 300 morph weights
- **WHEN** MorphWeights::new runs
- **THEN** it returns TooManyTargets with count 300

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that drops or alters this behaviour
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HRN-223 fails

### Requirement: HRN-224 Skinned meshes

The Hearth mesh library shall link a skinned mesh entity to its inverse bind poses asset and joint entities, and iterate the vertex joint influences with weight above 0, at most 4 per vertex, from the Uint16x4 joint index and Float32x4 joint weight attributes.

Source: Bevy v0.20.1 `crates/bevy_mesh/src/skinning.rs:16`, `crates/bevy_mesh/src/skinning.rs:33`, `crates/bevy_mesh/src/skinning.rs:356`, `crates/bevy_mesh/src/skinning.rs:378`.

Bridge ops: none (host-free).

#### Scenario: Acceptance

- **GIVEN** a vertex with joint indices 0, 1 and weights 0.25, 0.75
- **WHEN** its influences are iterated
- **THEN** two influences with weights 0.25 and 0.75 are yielded

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that drops or alters this behaviour
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HRN-224 fails

### Requirement: HRN-225 Skinned mesh bounds

The Hearth mesh library shall compute model-space bounding boxes for each joint skinned to a vertex with positive weight, return NoSkinnedJoints for a mesh where no joint gets a box, and derive the entity bounding box by transforming each joint box by its joint global transform and inverse bind pose.

Source: Bevy v0.20.1 `crates/bevy_mesh/src/skinning.rs:118`, `crates/bevy_mesh/src/skinning.rs:189`, `crates/bevy_mesh/src/mesh.rs:2747`.

Bridge ops: none (host-free).

#### Scenario: Acceptance

- **GIVEN** a mesh with two joints each owning a unit cube of vertices
- **WHEN** skinned mesh bounds are generated and joint 1 moves by 2 on x
- **THEN** the entity bounding box spans the moved cube

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that drops or alters this behaviour
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HRN-225 fails

### Requirement: HRN-226 Vertex attribute values and conversion

The Hearth mesh library shall convert typed vertex data to and from VertexAttributeValues of the matching format, report its length and bytes, and return a FromVertexAttributeError naming the source variant and target type for a mismatched conversion.

Source: Bevy v0.20.1 `crates/bevy_mesh/src/conversions.rs:51`, `crates/bevy_mesh/src/conversions.rs:97`, `crates/bevy_mesh/src/vertex.rs:472`, `crates/bevy_mesh/src/vertex.rs:542`.

Bridge ops: none (host-free).

#### Scenario: Acceptance

- **GIVEN** a list of 3 Vec3 values
- **WHEN** it converts to VertexAttributeValues and back
- **THEN** the format is Float32x3, the length is 3 and the values are equal

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that drops or alters this behaviour
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HRN-226 fails

### Requirement: HRN-227 Vertex attribute descriptors and layouts

The Hearth mesh library shall describe each mesh vertex attribute by name, id and format, map requested attributes to shader locations with an error for a missing attribute, and intern equal vertex buffer layouts so that equal layouts share one reference compared by pointer.

Source: Bevy v0.20.1 `crates/bevy_mesh/src/vertex.rs:72`, `crates/bevy_mesh/src/vertex.rs:126`, `crates/bevy_mesh/src/vertex.rs:1135`, `crates/bevy_mesh/src/vertex.rs:1149`.

Bridge ops: none (host-free).

#### Scenario: Acceptance

- **GIVEN** two meshes with the same attributes
- **WHEN** their layouts are interned
- **THEN** both hold the same layout reference

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that drops or alters this behaviour
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HRN-227 fails

### Requirement: HRN-228 Mesh components and pipeline key

The Hearth mesh library shall attach meshes to entities through Mesh2d and Mesh3d components, mark those components changed on a Modified event for their mesh asset, and pack the primitive topology and, for strip topologies only, the strip index format into the base mesh pipeline key bits.

Source: Bevy v0.20.1 `crates/bevy_mesh/src/components.rs:131`, `crates/bevy_mesh/src/components.rs:160`, `crates/bevy_mesh/src/lib.rs:93`.

Bridge ops: none (host-free).

#### Scenario: Acceptance

- **GIVEN** a Mesh3d entity whose mesh asset is modified
- **WHEN** one update runs
- **THEN** the Mesh3d component reports changed

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that drops or alters this behaviour
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HRN-228 fails

### Requirement: HRN-229 Mesh tags

The Hearth mesh library shall attach a MeshTag holding a user value to a mesh entity, store an optional type id only in debug builds, and report a type match for a stored type id equal to the given type, returning true for every type in release builds.

Source: Bevy v0.20.1 `crates/bevy_mesh/src/components.rs:235`, `crates/bevy_mesh/src/components.rs:280`, `crates/bevy_mesh/src/components.rs:291`.

Bridge ops: none (host-free).

#### Scenario: Acceptance

- **GIVEN** a debug build and a MeshTag created with_type for a type T
- **WHEN** type_is for T and for U runs
- **THEN** it is true for T and false for U

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that drops or alters this behaviour
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HRN-229 fails

### Requirement: HRN-230 Meshable primitives

The Hearth mesh library shall build a mesh from each meshable primitive through its mesh builder, and build a cuboid as a triangle list of 24 vertices with positions, unit normals and UV0 and 36 U32 indices.

Source: Bevy v0.20.1 `crates/bevy_mesh/src/primitives/mod.rs:34`, `crates/bevy_mesh/src/primitives/mod.rs:49`, `crates/bevy_mesh/src/primitives/dim3/cuboid.rs:24`.

Bridge ops: none (host-free).

#### Scenario: Acceptance

- **GIVEN** a unit cuboid
- **WHEN** its mesh is built
- **THEN** the mesh has 24 vertices, 36 indices and normals of unit length

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that drops or alters this behaviour
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HRN-230 fails

### Requirement: HRN-231 2D primitive meshes

The Hearth mesh library shall build 2D primitive meshes with default resolutions of 32 for circles, circular sectors, circular segments, ellipses and annuli and 16 for capsules, using the requested UV mode for circular sectors and segments.

Source: Bevy v0.20.1 `crates/bevy_mesh/src/primitives/dim2.rs:29`, `crates/bevy_mesh/src/primitives/dim2.rs:137`, `crates/bevy_mesh/src/primitives/dim2.rs:592`, `crates/bevy_mesh/src/primitives/dim2.rs:1129`.

Bridge ops: none (host-free).

#### Scenario: Acceptance

- **GIVEN** a default circle mesh builder
- **WHEN** the mesh is built
- **THEN** it has 32 vertices and 30 triangles

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that drops or alters this behaviour
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HRN-231 fails

### Requirement: HRN-232 Polygon meshes

The Hearth mesh library shall triangulate regular and convex polygons as triangle fans over their vertices, with one vertex per side, and annuli as a triangle list of two triangles per step over two rings of resolution plus 1 vertices each.

Source: Bevy v0.20.1 `crates/bevy_mesh/src/primitives/dim2.rs:426`, `crates/bevy_mesh/src/primitives/dim2.rs:528`, `crates/bevy_mesh/src/primitives/dim2.rs:592`, `crates/bevy_mesh/src/primitives/dim2.rs:780`.

Bridge ops: none (host-free).

#### Scenario: Acceptance

- **GIVEN** a regular hexagon
- **WHEN** its mesh is built
- **THEN** it has 6 vertices and 4 triangles

#### Scenario: Edge case

- **GIVEN** an annulus with resolution 16
- **WHEN** its mesh is built
- **THEN** it has 34 vertices, 32 distinct positions and 32 triangles

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that drops or alters this behaviour
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HRN-232 fails

### Requirement: HRN-233 Extrusion meshes

The Hearth mesh library shall extrude a 2D primitive along z into a 3D mesh with front and back caps at plus and minus half the depth and side faces split into the requested number of segments, 1 by default, building only the caps for a depth of 0.

Source: Bevy v0.20.1 `crates/bevy_mesh/src/primitives/extrusion.rs:86`, `crates/bevy_mesh/src/primitives/extrusion.rs:178`.

Bridge ops: none (host-free).

#### Scenario: Acceptance

- **GIVEN** an extruded rectangle of depth 2 with 1 segment
- **WHEN** the mesh is built
- **THEN** it spans z from -1 to 1 and has two caps and four sides

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that drops or alters this behaviour
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HRN-233 fails

### Requirement: HRN-234 3D sphere meshes

The Hearth mesh library shall build an icosphere with a default of 5 subdivisions or a UV sphere with given sectors and stacks, returning an IcosphereError for more than 79 subdivisions, which would exceed 65535 vertices.

Source: Bevy v0.20.1 `crates/bevy_mesh/src/primitives/dim3/sphere.rs:45`, `crates/bevy_mesh/src/primitives/dim3/sphere.rs:85`, `crates/bevy_mesh/src/primitives/dim3/sphere.rs:173`, `crates/bevy_mesh/src/primitives/dim3/sphere.rs:246`.

Bridge ops: none (host-free).

#### Scenario: Acceptance

- **GIVEN** an icosphere builder
- **WHEN** ico is called with 80 and with 0 subdivisions
- **THEN** the first returns TooManyVertices and the second mesh has 12 vertices

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that drops or alters this behaviour
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HRN-234 fails

### Requirement: HRN-235 3D round primitive meshes

The Hearth mesh library shall build cylinders and conical frusta with default resolution 32 and 1 segment, cones with resolution 32, tori with minor resolution 24 and major 32, and 3D capsules with 0 rings, 32 longitudes and 16 latitudes, honouring the cylinder and cone anchors, default MidPoint, and the capsule UV profile, default Aspect.

Source: Bevy v0.20.1 `crates/bevy_mesh/src/primitives/dim3/cylinder.rs:43`, `crates/bevy_mesh/src/primitives/dim3/conical_frustum.rs:23`, `crates/bevy_mesh/src/primitives/dim3/cone.rs:35`, `crates/bevy_mesh/src/primitives/dim3/cone.rs:143`, `crates/bevy_mesh/src/primitives/dim3/torus.rs:30`, `crates/bevy_mesh/src/primitives/dim3/capsule.rs:41`, `crates/bevy_mesh/src/primitives/dim3/capsule.rs:145`.

Bridge ops: none (host-free).

#### Scenario: Acceptance

- **GIVEN** a default cone builder
- **WHEN** the mesh is built
- **THEN** it has 65 vertices, a base cap of 32 vertices separate from the 32-vertex side ring, and the MidPoint anchor

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that drops or alters this behaviour
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HRN-235 fails

### Requirement: HRN-236 Plane and line primitive meshes

The Hearth mesh library shall build planes with the given normal, size and subdivisions as a triangle list of (subdivisions x plus 2) by (subdivisions z plus 2) vertices, segment and polyline meshes as line lists with positions only, and triangle meshes with unskewed UVs over a rectangle containing the triangle.

Source: Bevy v0.20.1 `crates/bevy_mesh/src/primitives/dim3/plane.rs:143`, `crates/bevy_mesh/src/primitives/dim3/segment3d.rs:14`, `crates/bevy_mesh/src/primitives/dim3/triangle3d.rs:52`, `crates/bevy_mesh/src/primitives/dim2.rs:671`.

Bridge ops: none (host-free).

#### Scenario: Acceptance

- **GIVEN** a plane of size 2 with 1 subdivision on each axis
- **WHEN** the mesh is built
- **THEN** it has 9 vertices

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that drops or alters this behaviour
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HRN-236 fails

### Requirement: HRN-237 Mesh plugin

When the mesh plugin is added to an app, the Hearth mesh library shall register the mesh and skinned mesh inverse bind pose asset types, register mesh asset reflection and add the Mesh2d and Mesh3d change-marking systems to PostUpdate after asset events.

Source: Bevy v0.20.1 `crates/bevy_mesh/src/lib.rs:63`.

Bridge ops: none (host-free).

#### Scenario: Acceptance

- **GIVEN** an app with the mesh plugin
- **WHEN** it builds
- **THEN** the mesh and inverse bind pose asset types are registered and both change-marking systems run in PostUpdate

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that drops or alters this behaviour
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HRN-237 fails
