# Hearth GPU buffers, bind groups, pipelines and allocators

## ADDED Requirements

### Requirement: HRN-034 Growable typed buffer vectors

When a buffer vector writes to the GPU, the Hearth renderer shall reallocate the GPU buffer only for an element count above its capacity or a buffer marked changed, and copy every element in push order to offset 0.

Source: Bevy v0.20.1 `crates/bevy_render/src/render_resource/buffer_vec.rs:40`, `crates/bevy_render/src/render_resource/buffer_vec.rs:156`, `crates/bevy_render/src/render_resource/buffer_vec.rs:175`.

Bridge ops: `gl_create_buffer`, `gl_buffer_data_arena`, `gl_buffer_sub_data_arena`, `gl_delete_buffer`.

#### Scenario: Acceptance

- **GIVEN** a raw buffer vector of u32 with 3 pushed values and capacity 3
- **WHEN** it writes, then pushes 1 value and writes again
- **THEN** the first write keeps one buffer of 12 bytes and the second allocates a 16-byte buffer holding the 4 values in order

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that drops or alters this behaviour
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HRN-034 fails

### Requirement: HRN-035 Buffer range writes

If a buffer vector range write targets a GPU buffer that does not exist or a range beyond its capacity, then the Hearth renderer shall return a write-range error and leave the GPU buffer unchanged.

Source: Bevy v0.20.1 `crates/bevy_render/src/render_resource/buffer_vec.rs:196`, `crates/bevy_render/src/render_resource/buffer_vec.rs:979`.

Bridge ops: none (host-free).

#### Scenario: Acceptance

- **GIVEN** a buffer vector with capacity 4 and no GPU buffer
- **WHEN** a range write of 0 to 2 runs
- **THEN** the write returns the buffer-not-initialised error

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that drops or alters this behaviour
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HRN-035 fails

### Requirement: HRN-036 Shader-typed buffer vectors

The Hearth renderer shall lay out each element of a shader-typed buffer vector at the shader size of its type, so that an uninitialised buffer vector of N elements allocates N times the shader size.

Source: Bevy v0.20.1 `crates/bevy_render/src/render_resource/buffer_vec.rs:491`, `crates/bevy_render/src/render_resource/buffer_vec.rs:689`, `crates/bevy_render/src/render_resource/buffer_vec.rs:1017`.

Bridge ops: `gl_create_buffer`, `gl_buffer_data_arena`.

#### Scenario: Acceptance

- **GIVEN** an uninitialised buffer vector of a type whose shader size is 16 bytes with 3 added elements
- **WHEN** it writes to the GPU
- **THEN** the GPU buffer is 48 bytes

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that drops or alters this behaviour
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HRN-036 fails

### Requirement: HRN-037 Partial buffer vectors

The Hearth renderer shall let a partial buffer vector hold initialised and uninitialised elements, upload only the initialised ranges and keep each element index stable until the vector is cleared.

Source: Bevy v0.20.1 `crates/bevy_render/src/render_resource/buffer_vec.rs:825`.

Bridge ops: `gl_buffer_sub_data_arena`.

#### Scenario: Acceptance

- **GIVEN** a partial buffer vector with 2 initialised and 3 uninitialised elements
- **WHEN** it writes to the GPU
- **THEN** the buffer length is 5 elements and only the 2 initialised elements are copied

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that drops or alters this behaviour
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HRN-037 fails

### Requirement: HRN-038 Atomic plain-data values

The Hearth renderer shall store atomic plain-data buffer elements as fixed-size blobs that round-trip every value unchanged, so that existing elements update in place without exclusive access to the vector.

Source: Bevy v0.20.1 `crates/bevy_render/src/render_resource/atomic_pod.rs:29`, `crates/bevy_render/src/render_resource/atomic_pod.rs:71`.

Bridge ops: none (host-free).

#### Scenario: Acceptance

- **GIVEN** an atomic raw buffer vector holding 2 values
- **WHEN** element 1 is set through a shared reference
- **THEN** reading element 1 returns the new value and element 0 is unchanged

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that drops or alters this behaviour
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HRN-038 fails

### Requirement: HRN-039 Sparse buffer uploads

When a sparse buffer vector writes to the GPU, the Hearth renderer shall upload only the changed elements and scatter them into the data buffer, except for a grown buffer or a changed element fraction above 0.15, which it uploads in full.

Source: Bevy v0.20.1 `crates/bevy_render/src/render_resource/sparse_buffer_vec.rs:103`, `crates/bevy_render/src/render_resource/sparse_buffer_vec.rs:425`, `crates/bevy_render/src/render_resource/sparse_buffer_vec.rs:614`.

Bridge ops: `gl_buffer_sub_data_arena`; bridge gaps: `compute-dispatch`.

#### Scenario: Acceptance

- **GIVEN** a sparse buffer of 100 elements with 5 changed elements
- **WHEN** it writes to the GPU
- **THEN** a sparse upload of 5 elements runs and a change of 20 elements triggers a full upload

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that drops or alters this behaviour
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HRN-039 fails

### Requirement: HRN-040 Sparse buffer dirty tracking

The Hearth renderer shall track one dirty bit per sparse buffer element, set the bits of every element added by growth, and report the dirty element count equal to the number of set bits.

Source: Bevy v0.20.1 `crates/bevy_render/src/render_resource/sparse_buffer_vec.rs:1137`, `crates/bevy_render/src/render_resource/sparse_buffer_vec.rs:1255`, `crates/bevy_render/src/render_resource/sparse_buffer_vec.rs:1127`.

Bridge ops: none (host-free).

#### Scenario: Acceptance

- **GIVEN** a sparse buffer of 4 clean elements that grows to 70
- **WHEN** the dirty element count is read
- **THEN** it equals 66

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that drops or alters this behaviour
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HRN-040 fails

### Requirement: HRN-041 Uniform and storage buffer wrappers

The Hearth renderer shall encode the value of a uniform or storage buffer wrapper in the std140 or std430 layout of its shader type and write it to a GPU buffer that it creates on the first write.

Source: Bevy v0.20.1 `crates/bevy_render/src/render_resource/uniform_buffer.rs:39`, `crates/bevy_render/src/render_resource/storage_buffer.rs:37`.

Bridge ops: `gl_create_buffer`, `gl_buffer_data_arena`; bridge gaps: `gl_bind_buffer_base`.

#### Scenario: Acceptance

- **GIVEN** a uniform buffer holding a struct of one vec3 and one f32
- **WHEN** it writes to the GPU
- **THEN** the GPU buffer holds 16 bytes in std140 layout

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that drops or alters this behaviour
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HRN-041 fails

### Requirement: HRN-042 Dynamic uniform and storage buffers

The Hearth renderer shall place each value pushed to a dynamic uniform or storage buffer at an offset aligned to the device minimum offset alignment and return that offset for use as a dynamic binding offset.

Source: Bevy v0.20.1 `crates/bevy_render/src/render_resource/uniform_buffer.rs:176`, `crates/bevy_render/src/render_resource/uniform_buffer.rs:353`, `crates/bevy_render/src/render_resource/storage_buffer.rs:184`.

Bridge ops: `gl_buffer_data_arena`; bridge gaps: `gl_bind_buffer_range`.

#### Scenario: Acceptance

- **GIVEN** a dynamic uniform buffer with alignment 256
- **WHEN** two 16-byte values are pushed
- **THEN** the returned offsets are 0 and 256

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that drops or alters this behaviour
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HRN-042 fails

### Requirement: HRN-043 Batched uniform buffers

Where storage buffers are unsupported, the Hearth renderer shall pack array elements into uniform batches whose size is the device maximum uniform binding size capped at 4096 bytes on WebGL2 and 1048576 bytes elsewhere, and return each element as a batch offset and index.

Source: Bevy v0.20.1 `crates/bevy_render/src/render_resource/batched_uniform_buffer.rs:23`, `crates/bevy_render/src/render_resource/batched_uniform_buffer.rs:31`, `crates/bevy_render/src/render_resource/batched_uniform_buffer.rs:52`.

Bridge ops: none (host-free); bridge gaps: `gl_bind_buffer_range`.

#### Scenario: Acceptance

- **GIVEN** a WebGL2 device and an element type of 64 bytes
- **WHEN** the batch size is computed and 65 elements are pushed
- **THEN** the batch size is 64 elements and element 64 is index 0 of the second batch

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that drops or alters this behaviour
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HRN-043 fails

### Requirement: HRN-044 GPU array buffer backend choice

When a GPU array buffer is created, the Hearth renderer shall choose a batched uniform buffer for a device with 0 storage buffers per shader stage and a storage buffer vector for any other device.

Source: Bevy v0.20.1 `crates/bevy_render/src/render_resource/gpu_array_buffer.rs:38`, `crates/bevy_render/src/render_resource/gpu_array_buffer.rs:44`.

Bridge ops: none (host-free).

#### Scenario: Acceptance

- **GIVEN** device limits with 0 storage buffers per stage
- **WHEN** a GPU array buffer is created and one value is pushed
- **THEN** the buffer is the uniform variant and the index carries a dynamic offset

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that drops or alters this behaviour
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HRN-044 fails

### Requirement: HRN-045 GPU component array buffers

The Hearth renderer shall keep one GPU array element per entity with a registered component, writing pushes, sets and removals at the start or end so that the GPU array matches the component values in index order.

Source: Bevy v0.20.1 `crates/bevy_render/src/gpu_component_array_buffer.rs:36`, `crates/bevy_render/src/gpu_component_array_buffer.rs:67`, `crates/bevy_render/src/gpu_component_array_buffer.rs:467`.

Bridge ops: `gl_buffer_sub_data_arena`.

#### Scenario: Acceptance

- **GIVEN** a component array holding values 1, 2 and 3
- **WHEN** the first element is removed
- **THEN** the array holds the remaining values in index order and its length is 2

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that drops or alters this behaviour
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HRN-045 fails

### Requirement: HRN-046 Component uniforms

When a component registered with the uniform component plugin is extracted, the Hearth renderer shall write its value into a dynamic uniform buffer and attach a dynamic uniform index to the render entity.

Source: Bevy v0.20.1 `crates/bevy_render/src/uniform.rs:12`, `crates/bevy_render/src/uniform.rs:33`, `crates/bevy_render/src/uniform.rs:56`.

Bridge ops: none (host-free); bridge gaps: `gl_bind_buffer_range`.

#### Scenario: Acceptance

- **GIVEN** two render entities with a uniform component
- **WHEN** the prepare stage runs
- **THEN** each entity holds a distinct dynamic uniform index into the component uniforms buffer

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that drops or alters this behaviour
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HRN-046 fails

### Requirement: HRN-047 Shader storage buffer assets

The Hearth renderer shall upload a shader buffer asset to a GPU buffer of exactly its buffer size, writing only the first buffer-size bytes of its data and leaving an uninitialised asset buffer without data.

Source: Bevy v0.20.1 `crates/bevy_render/src/storage.rs:60`, `crates/bevy_render/src/storage.rs:118`, `crates/bevy_render/src/storage.rs:129`, `crates/bevy_render/src/storage.rs:540`.

Bridge ops: `gl_create_buffer`, `gl_buffer_data_arena`.

#### Scenario: Acceptance

- **GIVEN** a shader buffer of four u32 values resized to 8 bytes and another resized to 64 bytes
- **WHEN** both prepare
- **THEN** the GPU buffers are 8 and 64 bytes and both report that they had data

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that drops or alters this behaviour
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HRN-047 fails

### Requirement: HRN-048 Shader buffer reuse

When a shader buffer asset changes without a change of size, usage or label, the Hearth renderer shall write the new data into the existing GPU buffer and record the asset as changed only if a new GPU buffer was created.

Source: Bevy v0.20.1 `crates/bevy_render/src/storage.rs:290`, `crates/bevy_render/src/storage.rs:643`.

Bridge ops: `gl_buffer_sub_data_arena`.

#### Scenario: Acceptance

- **GIVEN** a prepared shader buffer of 3 values
- **WHEN** 3 values are appended and then the buffer is prepared again
- **THEN** a new GPU buffer is created and the asset id is recorded as changed

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that drops or alters this behaviour
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HRN-048 fails

### Requirement: HRN-049 Shader buffer data loss guard

If a shader buffer asset with no CPU data is extracted while the previous GPU asset held data, then the Hearth renderer shall reject the extraction with the already-extracted error.

Source: Bevy v0.20.1 `crates/bevy_render/src/storage.rs:605`.

Bridge ops: none (host-free).

#### Scenario: Acceptance

- **GIVEN** a shader buffer without data and a previous GPU buffer that had data
- **WHEN** extraction runs
- **THEN** it returns the already-extracted error and keeps the previous GPU buffer

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that drops or alters this behaviour
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HRN-049 fails

### Requirement: HRN-050 Bind groups from resources

The Hearth renderer shall build a bind group from a layout and an ordered list of buffer, texture view and sampler bindings, numbering sequential entries from 0 and indexed entries by their given binding number.

Source: Bevy v0.20.1 `crates/bevy_render/src/render_resource/bind_group.rs:43`, `crates/bevy_render/src/render_resource/bind_group_entries.rs:95`, `crates/bevy_render/src/render_resource/bind_group_entries.rs:243`.

Bridge ops: `gl_get_uniform_location_arena`, `gl_uniform_1i`, `gl_active_texture`, `gl_bind_texture`; bridge gaps: `gl_bind_buffer_base`.

#### Scenario: Acceptance

- **GIVEN** a layout with a uniform buffer at binding 0 and a texture at binding 1
- **WHEN** bind group entries are built sequentially
- **THEN** the entries carry binding numbers 0 and 1 in order

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that drops or alters this behaviour
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HRN-050 fails

### Requirement: HRN-051 AsBindGroup derivation

The Hearth material code generator shall emit, for each type annotated as a bind group, a bind group layout and a function that converts the value into owned uniform, storage, texture and sampler bindings at the annotated binding numbers.

Source: Bevy v0.20.1 `crates/bevy_render/src/render_resource/bind_group.rs:510`, `crates/bevy_render/macros/src/lib.rs:33`, `crates/bevy_render/macros/src/as_bind_group.rs:63`.

Bridge ops: none (host-free).

#### Scenario: Acceptance

- **GIVEN** a material type annotated with a uniform at binding 0 and a texture with sampler at bindings 1 and 2
- **WHEN** the generator runs and the bind group prepares
- **THEN** the prepared bind group holds three bindings at 0, 1 and 2

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that drops or alters this behaviour
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HRN-051 fails

### Requirement: HRN-052 AsBindGroup retry on missing resources

If a resource that a bind group needs is not yet prepared, then the Hearth renderer shall return the retry-next-update error and prepare the bind group again on the next update.

Source: Bevy v0.20.1 `crates/bevy_render/src/render_resource/bind_group.rs:645`.

Bridge ops: none (host-free).

#### Scenario: Acceptance

- **GIVEN** a material whose texture has not finished loading
- **WHEN** bind group preparation runs
- **THEN** it returns the retry error and succeeds after the texture loads

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that drops or alters this behaviour
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HRN-052 fails

### Requirement: HRN-053 Texture visibility in bind groups

The Hearth renderer shall set the shader stage visibility of each texture binding derived for a bind group to the stages named in its annotation, defaulting to vertex and fragment.

Source: Bevy v0.20.1 `crates/bevy_render/src/render_resource/bind_group.rs:910`.

Bridge ops: none (host-free).

#### Scenario: Acceptance

- **GIVEN** a bind group type with one texture annotated for fragment only and one with no annotation
- **WHEN** the layout is derived
- **THEN** the first binding is visible to fragment only and the second to vertex and fragment

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that drops or alters this behaviour
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HRN-053 fails

### Requirement: HRN-054 Bindless resource tables

Where the device supports binding arrays, the Hearth renderer shall lay out bindless material resources as binding arrays with one index table per material slab and resolve the automatic slab resource limit to 64 on macOS and iOS and 2048 on other targets.

Source: Bevy v0.20.1 `crates/bevy_render/src/render_resource/bindless.rs:25`, `crates/bevy_render/src/render_resource/bindless.rs:32`, `crates/bevy_render/src/render_resource/bindless.rs:94`, `crates/bevy_render/src/render_resource/bindless.rs:227`.

Bridge ops: none (host-free); bridge gaps: `binding-arrays`.

#### Scenario: Acceptance

- **GIVEN** a bindless material descriptor with one texture array
- **WHEN** the bindless layout entries are created
- **THEN** the layout holds a binding array per resource type and an index table binding

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that drops or alters this behaviour
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HRN-054 fails

### Requirement: HRN-055 Combined bind groups

The Hearth renderer shall combine several bind group layouts into one layout by concatenating their entries and merging their bindless descriptors, and build the combined bind group from the per-part binding data.

Source: Bevy v0.20.1 `crates/bevy_render/src/combined_bind_group.rs:105`, `crates/bevy_render/src/combined_bind_group.rs:135`, `crates/bevy_render/src/combined_bind_group.rs:179`.

Bridge ops: none (host-free).

#### Scenario: Acceptance

- **GIVEN** two layouts with bindings 0 and 1 and bindings 2 and 3
- **WHEN** they are combined
- **THEN** the combined layout has four entries numbered 0 to 3

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that drops or alters this behaviour
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HRN-055 fails

### Requirement: HRN-056 Buffers and texture handles

The Hearth renderer shall give each GPU buffer, texture, texture view, sampler, render pipeline and compute pipeline a unique identifier that stays the same for the lifetime of the resource.

Source: Bevy v0.20.1 `crates/bevy_render/src/render_resource/buffer.rs:13`, `crates/bevy_render/src/render_resource/texture.rs:32`, `crates/bevy_render/src/render_resource/pipeline.rs:17`.

Bridge ops: `gl_create_buffer`, `gl_create_texture`, `gl_delete_buffer`, `gl_delete_texture`.

#### Scenario: Acceptance

- **GIVEN** two buffers created from one descriptor
- **WHEN** their identifiers are read
- **THEN** the identifiers differ and each stays the same across frames

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that drops or alters this behaviour
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HRN-056 fails

### Requirement: HRN-057 Default image sampler

The Hearth renderer shall create the default image sampler from the image plugin default sampler descriptor and use it for every image without a sampler of its own.

Source: Bevy v0.20.1 `crates/bevy_render/src/render_resource/texture.rs:185`, `crates/bevy_render/src/render_resource/texture.rs:193`.

Bridge ops: `gl_tex_parameter_i`; bridge gaps: `gl_create_sampler`.

#### Scenario: Acceptance

- **GIVEN** an image plugin configured with nearest filtering and an image with no sampler
- **WHEN** the image is prepared
- **THEN** its GPU sampler uses nearest filtering

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that drops or alters this behaviour
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HRN-057 fails

### Requirement: HRN-058 Pipeline cache states

When a render or compute pipeline descriptor is queued, the Hearth pipeline cache shall return a stable cached pipeline id and move the pipeline from Queued to Creating to either Ok or Err as its shaders compile and link.

Source: Bevy v0.20.1 `crates/bevy_render/src/render_resource/pipeline_cache.rs:48`, `crates/bevy_render/src/render_resource/pipeline_cache.rs:219`, `crates/bevy_render/src/render_resource/pipeline_cache.rs:432`, `crates/bevy_render/src/render_resource/pipeline_cache.rs:863`.

Bridge ops: `gl_create_shader`, `gl_shader_source_arena`, `gl_compile_shader`, `gl_create_program`, `gl_attach_shader`, `gl_link_program`; bridge gaps: `gl_get_shader_info_log`, `gl_cull_face`, `gl_front_face`, `gl_color_mask`, `gl_polygon_offset`, `gl_blend_func_separate`, `gl_uniform_block_binding`.

#### Scenario: Acceptance

- **GIVEN** a valid render pipeline descriptor
- **WHEN** it is queued and the cache processes its queue
- **THEN** the state passes Queued and ends Ok, and queueing the same descriptor twice returns two ids

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that drops or alters this behaviour
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HRN-058 fails

### Requirement: HRN-059 Pipeline cache shader errors

If a queued pipeline shader fails to compile or link, then the Hearth pipeline cache shall set its state to Err with the shader error and queue the pipeline again after its shader source changes.

Source: Bevy v0.20.1 `crates/bevy_render/src/render_resource/pipeline_cache.rs:56`, `crates/bevy_render/src/render_resource/pipeline_cache.rs:517`.

Bridge ops: `gl_compile_shader`; bridge gaps: `gl_get_shader_info_log`.

#### Scenario: Acceptance

- **GIVEN** a pipeline whose fragment shader has a syntax error
- **WHEN** the cache processes its queue and the shader is then fixed
- **THEN** the state is Err and becomes Ok after the fix

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that drops or alters this behaviour
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HRN-059 fails

### Requirement: HRN-060 Blocking pipeline fetch

When a caller blocks on a queued render pipeline, the Hearth pipeline cache shall process its queue until the pipeline leaves the Queued and Creating states and return the pipeline, or none for a failed pipeline.

Source: Bevy v0.20.1 `crates/bevy_render/src/render_resource/pipeline_cache.rs:387`.

Bridge ops: none (host-free).

#### Scenario: Acceptance

- **GIVEN** a queued valid pipeline
- **WHEN** block_on_render_pipeline runs
- **THEN** the pipeline is returned without another frame

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that drops or alters this behaviour
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HRN-060 fails

### Requirement: HRN-061 Specialized pipelines

The Hearth renderer shall cache specialized render, compute and mesh pipelines by specialization key, returning the same cached pipeline id for an equal key and a new id for a different key.

Source: Bevy v0.20.1 `crates/bevy_render/src/render_resource/pipeline_specializer.rs:51`, `crates/bevy_render/src/render_resource/pipeline_specializer.rs:63`, `crates/bevy_render/src/render_resource/pipeline_specializer.rs:153`.

Bridge ops: none (host-free).

#### Scenario: Acceptance

- **GIVEN** a specialized pipeline set
- **WHEN** it specializes for key A twice and key B once
- **THEN** the two A ids are equal and the B id differs

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that drops or alters this behaviour
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HRN-061 fails

### Requirement: HRN-062 Mesh pipeline layout errors

If a specialized mesh pipeline needs a vertex attribute that the mesh layout lacks, then the Hearth renderer shall return a missing vertex attribute error naming the attribute and queue no pipeline.

Source: Bevy v0.20.1 `crates/bevy_render/src/render_resource/pipeline_specializer.rs:195`, `crates/bevy_material/src/specialize.rs:50`.

Bridge ops: none (host-free).

#### Scenario: Acceptance

- **GIVEN** a mesh without normals and a pipeline that needs normals
- **WHEN** specialization runs
- **THEN** it returns the missing-attribute error for normals

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that drops or alters this behaviour
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HRN-062 fails

### Requirement: HRN-063 Composable specializers

The Hearth renderer shall apply a chain of specializers to a base descriptor in order and cache each resulting variant by its canonical key so that equal canonical keys share one pipeline.

Source: Bevy v0.20.1 `crates/bevy_render/src/render_resource/specializer.rs:176`, `crates/bevy_render/src/render_resource/specializer.rs:269`, `crates/bevy_render/src/render_resource/specializer.rs:290`.

Bridge ops: none (host-free).

#### Scenario: Acceptance

- **GIVEN** a variants cache with two specializers
- **WHEN** it specializes for two keys with one canonical key
- **THEN** one pipeline is created and both calls return its id

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that drops or alters this behaviour
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HRN-063 fails

### Requirement: HRN-064 Render labels

The Hearth render code generator shall emit an interned label type for each type annotated as a render label, shader label or draw function label so that equal values compare equal after interning.

Source: Bevy v0.20.1 `crates/bevy_render/macros/src/lib.rs:43`, `crates/bevy_material/macros/src/lib.rs:14`, `crates/bevy_material/macros/src/lib.rs:25`, `crates/bevy_material/src/labels.rs:14`.

Bridge ops: none (host-free).

#### Scenario: Acceptance

- **GIVEN** two label values of the same annotated type and variant
- **WHEN** they are interned
- **THEN** the interned labels are equal

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that drops or alters this behaviour
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HRN-064 fails

### Requirement: HRN-065 Slab allocator

The Hearth slab allocator shall place each item in a slab of its element layout, growing a slab by the factor 1.5 from 1 MiB up to 512 MiB, and give items of 256 MiB or more a slab of their own.

Source: Bevy v0.20.1 `crates/bevy_render/src/slab_allocator.rs:56`, `crates/bevy_render/src/slab_allocator.rs:150`, `crates/bevy_render/src/slab_allocator.rs:183`.

Bridge ops: `gl_create_buffer`, `gl_buffer_sub_data_arena`; bridge gaps: `gl_copy_buffer_sub_data`.

#### Scenario: Acceptance

- **GIVEN** default slab allocator settings and an item of 300 MiB
- **WHEN** it is allocated and committed
- **THEN** it occupies a large-object slab and small items share general slabs

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that drops or alters this behaviour
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HRN-065 fails

### Requirement: HRN-066 Slab reallocation of live keys

When a live allocation key is allocated again, the Hearth slab allocator shall free the old allocation of that key and free any slab left empty at the end of the allocation stage.

Source: Bevy v0.20.1 `crates/bevy_render/src/slab_allocator.rs:1254`, `crates/bevy_render/src/slab_allocator.rs:1287`, `crates/bevy_render/src/slab_allocator.rs:1344`.

Bridge ops: none (host-free).

#### Scenario: Acceptance

- **GIVEN** a key allocated in a general slab
- **WHEN** it is allocated again with allocate_large
- **THEN** the general allocation is freed and the slab count shows no leaked slab

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that drops or alters this behaviour
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HRN-066 fails
