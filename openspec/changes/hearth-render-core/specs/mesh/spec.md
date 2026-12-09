# Hearth mesh data, primitives, morph targets and skinning

## ADDED Requirements

### Requirement: HRN-205 Mesh attributes

The Hearth mesh library shall store vertex attributes by attribute id, replacing an attribute inserted under an existing id, and define the built-in attributes Position, Normal, Uv0, Uv1, Tangent, Color, JointWeight and JointIndex with ids 0 to 7.

Source: Bevy v0.20.1 `crates/bevy_mesh/src/mesh.rs:230`, `crates/bevy_mesh/src/mesh.rs:339`, `crates/bevy_mesh/src/mesh.rs:403`, `crates/bevy_mesh/src/mesh.rs:445`.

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

If an attribute is inserted with values whose format differs from the attribute declared format, then the Hearth mesh library shall reject the insertion with an error that names the attribute and both formats.

Source: Bevy v0.20.1 `crates/bevy_mesh/src/mesh.rs:464`, `crates/bevy_mesh/src/mesh.rs:3239`.

Bridge ops: none (host-free).

#### Scenario: Acceptance

- **GIVEN** the position attribute and Float32x2 values
- **WHEN** try_insert_attribute runs
- **THEN** it returns an error naming Vertex_Position, Float32x3 and Float32x2

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that drops or alters this behaviour
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HRN-206 fails

### Requirement: HRN-207 Mesh data after extraction

If vertex, index or morph data of a mesh is accessed after the data was extracted to the render world, then the Hearth mesh library shall return the ExtractedToRenderWorld access error, and NotFound for data the mesh never held.

Source: Bevy v0.20.1 `crates/bevy_mesh/src/mesh.rs:37`.

Bridge ops: none (host-free).

#### Scenario: Acceptance

- **GIVEN** a render-world-only mesh after extraction
- **WHEN** try_attribute for positions runs
- **THEN** it returns ExtractedToRenderWorld

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that drops or alters this behaviour
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HRN-207 fails

### Requirement: HRN-208 Indices

The Hearth mesh library shall hold indices as U16 or U32, report their length and iterate them as usize, and convert U16 indices to U32 on a push or extend of a value of 65535 or more.

Source: Bevy v0.20.1 `crates/bevy_mesh/src/index.rs:86`, `crates/bevy_mesh/src/index.rs:118`, `crates/bevy_mesh/src/index.rs:128`, `crates/bevy_mesh/src/index.rs:197`.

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

Source: Bevy v0.20.1 `crates/bevy_mesh/src/mesh.rs:897`, `crates/bevy_mesh/src/mesh.rs:948`, `crates/bevy_mesh/src/mesh.rs:985`, `crates/bevy_mesh/src/mesh.rs:1358`.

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

When a mesh is compressed with compression flags, the Hearth mesh library shall quantise or octahedrally encode each flagged position, UV, normal, tangent, colour, joint weight and index attribute, continue past a failed attribute and return the list of failures.

Source: Bevy v0.20.1 `crates/bevy_mesh/src/mesh.rs:274`, `crates/bevy_mesh/src/mesh.rs:325`, `crates/bevy_mesh/src/mesh.rs:1269`, `crates/bevy_mesh/src/mesh.rs:3176`.

Bridge ops: none (host-free).

#### Scenario: Acceptance

- **GIVEN** a mesh with float positions and normals and compression of normals enabled
- **WHEN** compress_mesh runs
- **THEN** the normals become an octahedral-encoded format that decodes within 0.01 of the original

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that drops or alters this behaviour
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HRN-210 fails

### Requirement: HRN-211 Octahedral encoding

The Hearth mesh library shall encode unit vectors and tangents to signed octahedral form and decode them back to within the precision of the target format.

Source: Bevy v0.20.1 `crates/bevy_mesh/src/vertex.rs:1185`, `crates/bevy_mesh/src/vertex.rs:1201`, `crates/bevy_mesh/src/vertex.rs:1243`.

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

The Hearth mesh library shall expand an indexed mesh into one vertex per index with no index buffer, and merge equal vertices of a non-indexed mesh into unique vertices with an index buffer.

Source: Bevy v0.20.1 `crates/bevy_mesh/src/mesh.rs:1408`, `crates/bevy_mesh/src/mesh.rs:1522`, `crates/bevy_mesh/src/mesh.rs:3634`.

Bridge ops: none (host-free).

#### Scenario: Acceptance

- **GIVEN** a non-indexed quad of 6 vertices with 2 shared positions
- **WHEN** merge_duplicate_vertices runs
- **THEN** the mesh has 4 vertices and 6 indices

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that drops or alters this behaviour
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HRN-212 fails

### Requirement: HRN-213 Invert winding

The Hearth mesh library shall reverse the index order within each line or triangle of a list topology and reverse the whole index list of a strip topology, returning WrongTopology for point lists and AbruptIndicesEnd for a list whose length is not a multiple of the primitive size.

Source: Bevy v0.20.1 `crates/bevy_mesh/src/mesh.rs:1637`, `crates/bevy_mesh/src/index.rs:51`, `crates/bevy_mesh/src/mesh.rs:3342`, `crates/bevy_mesh/src/mesh.rs:3321`.

Bridge ops: none (host-free).

#### Scenario: Acceptance

- **GIVEN** triangle list indices 0, 3, 1, 1, 3, 2
- **WHEN** with_inverted_winding runs
- **THEN** the indices are 0, 1, 3, 1, 2, 3

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that drops or alters this behaviour
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HRN-213 fails

### Requirement: HRN-214 Normal computation

The Hearth mesh library shall compute flat normals for a non-indexed triangle list and smooth normals for an indexed triangle list, weighting face normals by area or by corner angle as requested.

Source: Bevy v0.20.1 `crates/bevy_mesh/src/mesh.rs:1696`, `crates/bevy_mesh/src/mesh.rs:1732`, `crates/bevy_mesh/src/mesh.rs:1790`, `crates/bevy_mesh/src/mesh.rs:1869`, `crates/bevy_mesh/src/vertex.rs:235`.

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

The Hearth mesh library shall generate MikkTSpace tangents for a triangle-list mesh with positions, normals and UV0, and return a GenerateTangentsError naming the missing attribute or unsupported topology otherwise.

Source: Bevy v0.20.1 `crates/bevy_mesh/src/mesh.rs:2174`, `crates/bevy_mesh/src/mikktspace.rs:64`.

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

When a mesh is merged into another, the Hearth mesh library shall append the vertex attributes and offset the merged indices by the original vertex count, and return a MeshMergeError for incompatible attributes or topologies.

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

The Hearth mesh library shall transform, translate, rotate and scale a mesh by applying the transform to positions and the matching normal and tangent transform to normals and tangents, renormalising them.

Source: Bevy v0.20.1 `crates/bevy_mesh/src/mesh.rs:2288`, `crates/bevy_mesh/src/mesh.rs:2375`, `crates/bevy_mesh/src/mesh.rs:2427`, `crates/bevy_mesh/src/mesh.rs:2500`, `crates/bevy_mesh/src/mesh.rs:3248`.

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

The Hearth mesh library shall normalise the joint weights of each vertex so that they sum to 1.

Source: Bevy v0.20.1 `crates/bevy_mesh/src/mesh.rs:2580`.

Bridge ops: none (host-free).

#### Scenario: Acceptance

- **GIVEN** a vertex with joint weights 1, 1, 0, 0
- **WHEN** normalize_joint_weights runs
- **THEN** the weights are 0.5, 0.5, 0, 0

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that drops or alters this behaviour
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HRN-218 fails

### Requirement: HRN-219 Triangle iteration

The Hearth mesh library shall iterate the triangles of a triangle-list or triangle-strip mesh from its positions and indices, alternating strip winding, and return a MeshTrianglesError for other topologies, missing data or a non-Float32x3 position format.

Source: Bevy v0.20.1 `crates/bevy_mesh/src/mesh.rs:2619`, `crates/bevy_mesh/src/index.rs:67`, `crates/bevy_mesh/src/mesh.rs:3544`.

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

Source: Bevy v0.20.1 `crates/bevy_mesh/src/mesh.rs:2701`, `crates/bevy_mesh/src/mesh.rs:3589`.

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

The Hearth mesh library shall serialise a mesh with its topology, attributes and indices and deserialise it back to an equal mesh, resolving custom attributes registered with the deserializer.

Source: Bevy v0.20.1 `crates/bevy_mesh/src/mesh.rs:3061`, `crates/bevy_mesh/src/mesh.rs:3100`, `crates/bevy_mesh/src/mesh.rs:3136`, `crates/bevy_mesh/src/mesh.rs:3613`.

Bridge ops: none (host-free).

#### Scenario: Acceptance

- **GIVEN** a mesh with positions, normals and a custom attribute registered with the deserializer
- **WHEN** it is serialised and deserialised
- **THEN** the result equals the original

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that drops or alters this behaviour
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HRN-221 fails

### Requirement: HRN-222 Morph targets

The Hearth mesh library shall hold morph targets of a mesh as an image with up to 256 weights and optional target names, and drive them through MorphWeights and MeshMorphWeights components.

Source: Bevy v0.20.1 `crates/bevy_mesh/src/morph.rs:15`, `crates/bevy_mesh/src/morph.rs:25`, `crates/bevy_mesh/src/morph.rs:81`, `crates/bevy_mesh/src/mesh.rs:2865`.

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

If morph targets are built with more than 256 targets, then the Hearth mesh library shall return the TooManyTargets morph build error with the target count.

Source: Bevy v0.20.1 `crates/bevy_mesh/src/morph.rs:15`, `crates/bevy_mesh/src/morph.rs:25`, `crates/bevy_mesh/src/morph.rs:88`.

Bridge ops: none (host-free).

#### Scenario: Acceptance

- **GIVEN** a morph target set of 300 targets
- **WHEN** the morph image is built
- **THEN** it returns TooManyTargets with count 300

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that drops or alters this behaviour
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HRN-223 fails

### Requirement: HRN-224 Skinned meshes

The Hearth mesh library shall link a skinned mesh entity to its inverse bind poses and joint entities and skin vertices by up to 4 joint influences.

Source: Bevy v0.20.1 `crates/bevy_mesh/src/skinning.rs:16`, `crates/bevy_mesh/src/skinning.rs:33`, `crates/bevy_mesh/src/skinning.rs:339`, `crates/bevy_mesh/src/skinning.rs:530`.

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

The Hearth mesh library shall compute per-joint bounding boxes of a skinned mesh and derive the entity bounding box from the current joint transforms.

Source: Bevy v0.20.1 `crates/bevy_mesh/src/skinning.rs:52`, `crates/bevy_mesh/src/skinning.rs:88`, `crates/bevy_mesh/src/skinning.rs:189`, `crates/bevy_mesh/src/skinning.rs:458`, `crates/bevy_mesh/src/mesh.rs:2747`.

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

The Hearth mesh library shall convert typed vertex data to and from VertexAttributeValues of the matching format, report its length and bytes, and return a FromVertexAttributeError naming both formats for a mismatched conversion.

Source: Bevy v0.20.1 `crates/bevy_mesh/src/vertex.rs:321`, `crates/bevy_mesh/src/conversions.rs:33`, `crates/bevy_mesh/src/conversions.rs:444`, `crates/bevy_mesh/src/vertex.rs:542`.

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

The Hearth mesh library shall describe each mesh vertex attribute by name, id and format, place it at a shader location, and intern equal vertex buffer layouts so that equal layouts share one reference.

Source: Bevy v0.20.1 `crates/bevy_mesh/src/vertex.rs:19`, `crates/bevy_mesh/src/vertex.rs:88`, `crates/bevy_mesh/src/vertex.rs:1069`, `crates/bevy_mesh/src/vertex.rs:1129`.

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

The Hearth mesh library shall attach meshes to entities through Mesh2d and Mesh3d components, mark those components changed after their mesh asset changes, and pack the primitive topology and strip index format into the base mesh pipeline key bits.

Source: Bevy v0.20.1 `crates/bevy_mesh/src/components.rs:46`, `crates/bevy_mesh/src/components.rs:103`, `crates/bevy_mesh/src/components.rs:131`, `crates/bevy_mesh/src/lib.rs:93`.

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

The Hearth mesh library shall attach a MeshTag holding a user value and an optional type id to a mesh entity and report whether its type matches a given type.

Source: Bevy v0.20.1 `crates/bevy_mesh/src/components.rs:205`, `crates/bevy_mesh/src/components.rs:223`, `crates/bevy_mesh/src/components.rs:266`.

Bridge ops: none (host-free).

#### Scenario: Acceptance

- **GIVEN** a MeshTag created with_type for a type T
- **WHEN** type_is for T and for U runs
- **THEN** it is true for T and false for U

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that drops or alters this behaviour
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HRN-229 fails

### Requirement: HRN-230 Meshable primitives

The Hearth mesh library shall build a mesh from each supported math primitive through its mesh builder, producing positions, normals, UV0 and indices for a triangle-list topology.

Source: Bevy v0.20.1 `crates/bevy_mesh/src/primitives/mod.rs:34`, `crates/bevy_mesh/src/primitives/mod.rs:43`, `crates/bevy_mesh/src/primitives/dim3/cuboid.rs:10`.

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

The Hearth mesh library shall build 2D primitive meshes with default resolutions of 32 for circles, sectors, segments, ellipses and annuli and 16 for capsules, using the requested UV mode for circular shapes.

Source: Bevy v0.20.1 `crates/bevy_mesh/src/primitives/dim2.rs:29`, `crates/bevy_mesh/src/primitives/dim2.rs:105`, `crates/bevy_mesh/src/primitives/dim2.rs:1129`, `crates/bevy_mesh/src/primitives/dim2.rs:1557`.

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

The Hearth mesh library shall triangulate regular and convex polygons as fans and annuli as quad strips, with vertex counts that match the polygon side count or resolution.

Source: Bevy v0.20.1 `crates/bevy_mesh/src/primitives/dim2.rs:411`, `crates/bevy_mesh/src/primitives/dim2.rs:480`, `crates/bevy_mesh/src/primitives/dim2.rs:1585`, `crates/bevy_mesh/src/primitives/dim2.rs:1624`.

Bridge ops: none (host-free).

#### Scenario: Acceptance

- **GIVEN** a regular hexagon
- **WHEN** its mesh is built
- **THEN** it has 6 vertices and 4 triangles

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that drops or alters this behaviour
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HRN-232 fails

### Requirement: HRN-233 Extrusion meshes

The Hearth mesh library shall extrude a 2D primitive along z into a 3D mesh with front and back caps and side faces of the requested segment count.

Source: Bevy v0.20.1 `crates/bevy_mesh/src/primitives/extrusion.rs:8`, `crates/bevy_mesh/src/primitives/extrusion.rs:81`, `crates/bevy_mesh/src/primitives/extrusion.rs:103`.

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

Source: Bevy v0.20.1 `crates/bevy_mesh/src/primitives/dim3/sphere.rs:12`, `crates/bevy_mesh/src/primitives/dim3/sphere.rs:26`, `crates/bevy_mesh/src/primitives/dim3/sphere.rs:45`, `crates/bevy_mesh/src/primitives/dim3/sphere.rs:85`.

Bridge ops: none (host-free).

#### Scenario: Acceptance

- **GIVEN** an icosphere with 80 subdivisions and one with 0
- **WHEN** both meshes are built
- **THEN** the first returns TooManyVertices and the second has 12 vertices

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that drops or alters this behaviour
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HRN-234 fails

### Requirement: HRN-235 3D round primitive meshes

The Hearth mesh library shall build cylinders and conical frusta with default resolution 32 and 1 segment, cones with resolution 32, tori with minor resolution 24 and major 32, and 3D capsules with 0 rings, 32 longitudes and 16 latitudes, honouring the anchor and UV profile options.

Source: Bevy v0.20.1 `crates/bevy_mesh/src/primitives/dim3/cylinder.rs:43`, `crates/bevy_mesh/src/primitives/dim3/cone.rs:35`, `crates/bevy_mesh/src/primitives/dim3/torus.rs:30`, `crates/bevy_mesh/src/primitives/dim3/capsule.rs:41`, `crates/bevy_mesh/src/primitives/dim3/cone.rs:211`.

Bridge ops: none (host-free).

#### Scenario: Acceptance

- **GIVEN** a default cone builder
- **WHEN** the mesh is built
- **THEN** the base ring has 32 vertices and the anchor is MidPoint

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that drops or alters this behaviour
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HRN-235 fails

### Requirement: HRN-236 Plane and line primitive meshes

The Hearth mesh library shall build planes with the given normal, size and subdivisions, segment and polyline meshes as line topologies, and triangle meshes with UVs mapped from the triangle bounding rectangle.

Source: Bevy v0.20.1 `crates/bevy_mesh/src/primitives/dim3/plane.rs:10`, `crates/bevy_mesh/src/primitives/dim3/segment3d.rs:9`, `crates/bevy_mesh/src/primitives/dim3/triangle3d.rs:110`, `crates/bevy_mesh/src/primitives/dim2.rs:657`.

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

When the mesh plugin is added to an app, the Hearth mesh library shall register the mesh asset type, the vertex buffer layout registry and the mesh change systems.

Source: Bevy v0.20.1 `crates/bevy_mesh/src/lib.rs:61`.

Bridge ops: none (host-free).

#### Scenario: Acceptance

- **GIVEN** an app with the mesh plugin
- **WHEN** it builds
- **THEN** the mesh asset type is registered

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that drops or alters this behaviour
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HRN-237 fails
