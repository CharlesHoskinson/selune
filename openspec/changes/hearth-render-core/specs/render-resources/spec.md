# Hearth GPU buffers, bind groups, pipelines and allocators

## ADDED Requirements

### Requirement: HRN-034 Growable typed buffer vectors

When a raw buffer vector writes to the GPU, the Hearth renderer shall skip an empty vector and otherwise create a new GPU buffer sized exactly for the current element count only for a count above its capacity or a pending label change, then copy every element in push order to offset 0.

Source: Bevy v0.20.1 `crates/bevy_render/src/render_resource/buffer_vec.rs:156`, `crates/bevy_render/src/render_resource/buffer_vec.rs:175`.

Bridge ops: `gl_create_buffer`, `gl_buffer_data_arena`, `gl_buffer_sub_data_arena`, `gl_delete_buffer`.

#### Scenario: Acceptance

- **GIVEN** a new raw buffer vector of u32 with 3 pushed values
- **WHEN** it writes, writes again, then pushes 1 value and writes a third time
- **THEN** the first write creates a 12-byte buffer, the second keeps that buffer, and the third creates a 16-byte buffer holding the 4 values in push order

#### Scenario: Edge case

- **GIVEN** an empty raw buffer vector of u32
- **WHEN** it writes to the GPU
- **THEN** no GPU buffer is created

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that drops or alters this behaviour
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HRN-034 fails

### Requirement: HRN-035 Buffer range writes

If a buffer vector range write finds no values, a range end above the item size times the capacity, or no GPU buffer, then the Hearth renderer shall return the no-values, range-bigger-than-buffer or buffer-not-initialised error, checked in that order, and write nothing.

Source: Bevy v0.20.1 `crates/bevy_render/src/render_resource/buffer_vec.rs:196`, `crates/bevy_render/src/render_resource/buffer_vec.rs:649`, `crates/bevy_render/src/render_resource/buffer_vec.rs:979`.

Bridge ops: none (host-free).

#### Scenario: Acceptance

- **GIVEN** a raw buffer vector with 2 pushed values that has never written, so its capacity is 0 and it has no GPU buffer
- **WHEN** a range write of 0 to 2 runs
- **THEN** the write returns the range-bigger-than-buffer error

#### Scenario: Edge case

- **GIVEN** an empty raw buffer vector
- **WHEN** a range write of 0 to 1 runs
- **THEN** the write returns the no-values error

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that drops or alters this behaviour
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HRN-035 fails

### Requirement: HRN-036 Shader-typed buffer vectors

The Hearth renderer shall lay out each element of a shader-typed buffer vector at the shader size of its type, so that an uninitialised buffer vector of N elements allocates N times the shader size.

Source: Bevy v0.20.1 `crates/bevy_render/src/render_resource/buffer_vec.rs:554`, `crates/bevy_render/src/render_resource/buffer_vec.rs:608`, `crates/bevy_render/src/render_resource/buffer_vec.rs:713`, `crates/bevy_render/src/render_resource/buffer_vec.rs:792`, `crates/bevy_render/src/render_resource/buffer_vec.rs:811`.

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

When a partial buffer vector writes to the GPU, the Hearth renderer shall skip an empty vector, otherwise create a GPU buffer for the initialised plus trailing uninitialised elements only when that total exceeds its capacity, and copy only the initialised elements to offset 0, with debug builds asserting that no initialised element is pushed after uninitialised ones.

Source: Bevy v0.20.1 `crates/bevy_render/src/render_resource/buffer_vec.rs:882`, `crates/bevy_render/src/render_resource/buffer_vec.rs:902`, `crates/bevy_render/src/render_resource/buffer_vec.rs:938`.

Bridge ops: `gl_create_buffer`, `gl_buffer_data_arena`, `gl_buffer_sub_data_arena`.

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

Source: Bevy v0.20.1 `crates/bevy_render/src/render_resource/atomic_pod.rs:29`, `crates/bevy_render/src/render_resource/buffer_vec.rs:347`, `crates/bevy_render/src/render_resource/buffer_vec.rs:355`, `crates/bevy_render/src/render_resource/buffer_vec.rs:370`.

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

When a non-empty sparse buffer vector writes to the GPU, the Hearth renderer shall upload the whole buffer on a device that reports fewer than 3 storage buffers per shader stage, which includes every WebGL2 device, after a data buffer reallocation, after an earlier staged sparse update whose compute scatter was never scheduled, for more than 65535 times 256 changed words or for a changed element fraction above 0.15, and otherwise stage only the dirty elements with their indices for a compute scatter on the GPU.

Source: Bevy v0.20.1 `crates/bevy_render/src/render_resource/sparse_buffer_vec.rs:103`, `crates/bevy_render/src/render_resource/sparse_buffer_vec.rs:372`, `crates/bevy_render/src/render_resource/sparse_buffer_vec.rs:614`, `crates/bevy_render/src/render_resource/sparse_buffer_vec.rs:634`, `crates/bevy_render/src/render_resource/sparse_buffer_vec.rs:651`, `crates/bevy_render/src/render_resource/sparse_buffer_vec.rs:685`, `crates/bevy_render/src/render_resource/sparse_buffer_vec.rs:756`, `crates/bevy_render/src/render_resource/sparse_buffer_vec.rs:788`.

Bridge ops: `gl_buffer_sub_data_arena`; bridge gaps: `compute-dispatch`.

#### Scenario: Acceptance

- **GIVEN** a sparse buffer of 100 elements already uploaded at that size on a device with at least 3 storage buffers per shader stage
- **WHEN** 5 elements change and it writes, then 20 elements change and it writes again
- **THEN** the first write stages a sparse upload of 5 elements and the second uploads the whole buffer

#### Scenario: Edge case

- **GIVEN** a sparse buffer of 100 elements already uploaded at that size on a device with 0 storage buffers per shader stage
- **WHEN** 1 element changes and it writes
- **THEN** it uploads the whole buffer and stages no sparse upload

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that drops or alters this behaviour
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HRN-039 fails

### Requirement: HRN-040 Sparse buffer dirty tracking

The Hearth renderer shall track one dirty bit per sparse buffer element, set the bits of every element added by growth, and report the dirty element count equal to the number of set bits.

Source: Bevy v0.20.1 `crates/bevy_render/src/render_resource/sparse_buffer_vec.rs:600`, `crates/bevy_render/src/render_resource/sparse_buffer_vec.rs:865`, `crates/bevy_render/src/render_resource/sparse_buffer_vec.rs:941`, `crates/bevy_render/src/render_resource/sparse_buffer_vec.rs:954`.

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

The Hearth renderer shall encode the value of a uniform or storage buffer wrapper in the std140 or std430 layout of its shader type on every write, creating a GPU buffer with that data for a missing buffer, a changed label or usage set, or storage data larger than the buffer, and otherwise writing the data into the existing buffer at offset 0.

Source: Bevy v0.20.1 `crates/bevy_render/src/render_resource/uniform_buffer.rs:129`, `crates/bevy_render/src/render_resource/storage_buffer.rs:131`.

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

The Hearth renderer shall place each value pushed to a dynamic uniform or storage buffer at the next offset aligned to that buffer's dynamic offset alignment, return that offset, and on write create a new GPU buffer only when the data outgrows the current one or its label or usages changed, otherwise writing the data in place.

Source: Bevy v0.20.1 `crates/bevy_render/src/render_resource/uniform_buffer.rs:199`, `crates/bevy_render/src/render_resource/uniform_buffer.rs:327`, `crates/bevy_render/src/render_resource/uniform_buffer.rs:353`, `crates/bevy_render/src/render_resource/storage_buffer.rs:229`, `crates/bevy_render/src/render_resource/storage_buffer.rs:258`.

Bridge ops: `gl_buffer_data_arena`; bridge gaps: `gl_bind_buffer_range`.

#### Scenario: Acceptance

- **GIVEN** a dynamic uniform buffer created with alignment 256
- **WHEN** two 16-byte values are pushed
- **THEN** the returned offsets are 0 and 256

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that drops or alters this behaviour
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HRN-042 fails

### Requirement: HRN-043 Batched uniform buffers

Where a device reports 0 storage buffers per shader stage, the Hearth renderer shall pack GPU array elements into uniform batches holding as many elements of the shader size as fit in the smaller of the device maximum uniform binding size and a cap of 4096 bytes on the WebGL2 render backend, matching the webgl feature on wasm32 without the webgpu feature, or 1048576 bytes on any other backend, and return each element as its index in its batch and the batch dynamic offset aligned to the device minimum uniform offset alignment.

Source: Bevy v0.20.1 `crates/bevy_render/src/render_resource/batched_uniform_buffer.rs:23`, `crates/bevy_render/src/render_resource/batched_uniform_buffer.rs:31`, `crates/bevy_render/src/render_resource/batched_uniform_buffer.rs:52`, `crates/bevy_render/src/render_resource/batched_uniform_buffer.rs:82`.

Bridge ops: none (host-free); bridge gaps: `gl_bind_buffer_range`.

#### Scenario: Acceptance

- **GIVEN** a WebGL2 render backend, a device with 0 storage buffers per shader stage, a uniform binding limit of at least 4096 bytes, a minimum uniform offset alignment of 256 and an element type of 64 bytes
- **WHEN** the batch size is computed and 65 elements are pushed
- **THEN** the batch size is 64 elements and element 64 is index 0 of the second batch at dynamic offset 4096

#### Scenario: Edge case

- **GIVEN** a native render backend, a device with 0 storage buffers per shader stage, a uniform binding limit of 65536 bytes and an element type of 64 bytes
- **WHEN** the batch size is computed
- **THEN** the batch size is 1024 elements

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that drops or alters this behaviour
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HRN-043 fails

### Requirement: HRN-044 GPU array buffer backend choice

When a GPU array buffer is created, the Hearth renderer shall choose a batched uniform buffer for a device with 0 storage buffers per shader stage and a storage buffer vector for any other device.

Source: Bevy v0.20.1 `crates/bevy_render/src/render_resource/gpu_array_buffer.rs:44`, `crates/bevy_render/src/render_resource/gpu_array_buffer.rs:59`.

Bridge ops: none (host-free).

#### Scenario: Acceptance

- **GIVEN** device limits with 0 storage buffers per stage
- **WHEN** a GPU array buffer is created and one value is pushed
- **THEN** the buffer is the uniform variant and the index is 0 with dynamic offset 0

#### Scenario: Edge case

- **GIVEN** device limits with 8 storage buffers per stage
- **WHEN** a GPU array buffer is created and one value is pushed
- **THEN** the buffer is the storage variant and the index is 0 with no dynamic offset

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that drops or alters this behaviour
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HRN-044 fails

### Requirement: HRN-045 GPU component array buffers

The Hearth renderer shall keep one GPU component array element per entity whose component extracts to a value, appending a new entity at the end with a matching mesh tag, overwriting a tagged entity in place, and, for an entity holding an element that extracts to no value or loses its component, moving the last element into the freed slot and retagging the moved entity, while ignoring such an event for an entity that holds no element.

Source: Bevy v0.20.1 `crates/bevy_render/src/gpu_component_array_buffer.rs:130`, `crates/bevy_render/src/gpu_component_array_buffer.rs:241`, `crates/bevy_render/src/gpu_component_array_buffer.rs:300`.

Deviation from Bevy v0.20.1: Bevy calls remove for every entity that extracts to no value or loses its component, and remove panics when that entity holds no element (empty array index underflow or the expect on the entity map), so an entity whose component extracts to no value on two frames in a row terminates the process; Hearth skips removal for an entity with no element, `crates/bevy_render/src/gpu_component_array_buffer.rs:153`, `crates/bevy_render/src/gpu_component_array_buffer.rs:314`.

Bridge ops: `gl_buffer_sub_data_arena`.

#### Scenario: Acceptance

- **GIVEN** a component array holding values 1, 2 and 3 for entities A, B and C
- **WHEN** the element of A is removed
- **THEN** the array holds 3 then 2, C is retagged to index 0 and the length is 2

#### Scenario: Edge case

- **GIVEN** a component array holding a value for entity A and an entity B whose component extracts to no value
- **WHEN** the update runs on two frames in a row
- **THEN** the array still holds the value of A at index 0 and no error is raised

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that drops or alters this behaviour
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HRN-045 fails

### Requirement: HRN-046 Component uniforms

When the prepare-resources stage runs, the Hearth renderer shall write the component of every render entity holding a type registered with the uniform component plugin into one dynamic uniform buffer aligned to the device minimum uniform offset alignment, and insert on that entity a dynamic uniform index holding its offset.

Source: Bevy v0.20.1 `crates/bevy_render/src/uniform.rs:41`, `crates/bevy_render/src/uniform.rs:89`, `crates/bevy_render/src/render_resource/uniform_buffer.rs:269`.

Bridge ops: none (host-free); bridge gaps: `gl_bind_buffer_range`.

#### Scenario: Acceptance

- **GIVEN** two render entities with a uniform component
- **WHEN** the prepare-resources stage runs
- **THEN** each entity holds a distinct dynamic uniform index into the component uniforms buffer

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that drops or alters this behaviour
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HRN-046 fails

### Requirement: HRN-047 Shader storage buffer assets

When a shader buffer asset with CPU data needs a new GPU buffer, the Hearth renderer shall create a GPU buffer of exactly its buffer size, copy the first buffer-size bytes of its data or all of a shorter data block, leave the remaining bytes zero, and mark the GPU asset as having had data.

Source: Bevy v0.20.1 `crates/bevy_render/src/storage.rs:334`, `crates/bevy_render/src/storage.rs:360`, `crates/bevy_render/src/storage.rs:372`.

Bridge ops: `gl_create_buffer`, `gl_buffer_data_arena`.

#### Scenario: Acceptance

- **GIVEN** a shader buffer of four u32 values resized to 8 bytes and another resized to 64 bytes
- **WHEN** both prepare
- **THEN** the GPU buffers are 8 and 64 bytes and both report that they had data

#### Scenario: Edge case

- **GIVEN** a shader buffer of one u32 value resized to 64 bytes
- **WHEN** it prepares
- **THEN** the GPU buffer is 64 bytes and reports that it had data

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that drops or alters this behaviour
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HRN-047 fails

### Requirement: HRN-048 Shader buffer reuse

When a shader buffer asset is prepared again with the same buffer size, usage and label and either no CPU data or copy-destination usage, the Hearth renderer shall write the new data into the existing GPU buffer, and otherwise create a new GPU buffer and record the asset as changed.

Source: Bevy v0.20.1 `crates/bevy_render/src/storage.rs:346`, `crates/bevy_render/src/storage.rs:361`, `crates/bevy_render/src/storage.rs:385`.

Bridge ops: `gl_buffer_sub_data_arena`.

#### Scenario: Acceptance

- **GIVEN** a prepared shader buffer of 3 u32 values with main-world and render-world asset usage
- **WHEN** 3 values are appended and the buffer is prepared again
- **THEN** a new 24-byte GPU buffer is created and the asset id is recorded as changed

#### Scenario: Edge case

- **GIVEN** a prepared shader buffer of 3 u32 values
- **WHEN** its data is replaced by 3 other u32 values and it is prepared again
- **THEN** the existing GPU buffer is reused and the asset id is not recorded as changed

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that drops or alters this behaviour
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HRN-048 fails

### Requirement: HRN-049 Shader buffer data loss guard

If a shader buffer asset with render-world-only usage and no CPU data is extracted while its previous GPU asset held data, then the Hearth renderer shall reject the extraction with the already-extracted error, log it and leave the asset unextracted.

Source: Bevy v0.20.1 `crates/bevy_render/src/storage.rs:316`, `crates/bevy_render/src/render_asset.rs:353`.

Bridge ops: none (host-free).

#### Scenario: Acceptance

- **GIVEN** a render-world-only shader buffer without data and a previous GPU buffer that had data
- **WHEN** extraction runs
- **THEN** it returns the already-extracted error, logs it and keeps the previous GPU buffer

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that drops or alters this behaviour
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HRN-049 fails

### Requirement: HRN-050 Bind groups from resources

The Hearth renderer shall build a bind group from a layout and an ordered list of buffer, texture view and sampler bindings, numbering sequential entries from 0 and indexed entries by their given binding number.

Source: Bevy v0.20.1 `crates/bevy_render/src/render_resource/bind_group_entries.rs:101`, `crates/bevy_render/src/render_resource/bind_group_entries.rs:113`, `crates/bevy_render/src/render_resource/bind_group_entries.rs:254`, `crates/bevy_render/src/renderer/render_device.rs:154`.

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

Source: Bevy v0.20.1 `crates/bevy_render/src/render_resource/bind_group.rs:540`, `crates/bevy_render/macros/src/lib.rs:33`, `crates/bevy_render/macros/src/as_bind_group.rs:63`.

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

If an image that a derived bind group binds as a texture, storage texture or sampler is not yet in the prepared image assets, then the Hearth renderer shall return the retry-next-update error and queue the material asset to be prepared again on the next update.

Source: Bevy v0.20.1 `crates/bevy_render/macros/src/as_bind_group.rs:634`, `crates/bevy_render/macros/src/as_bind_group.rs:742`, `crates/bevy_render/src/material_bind_groups.rs:2818`, `crates/bevy_render/src/erased_render_asset.rs:409`.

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

Source: Bevy v0.20.1 `crates/bevy_render/macros/src/as_bind_group.rs:1419`, `crates/bevy_render/macros/src/as_bind_group.rs:1631`, `crates/bevy_render/macros/src/as_bind_group.rs:1657`.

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

Where a material uses bindless mode on a device that passes the bindless support check, the Hearth renderer shall lay out a read-only storage index table at the material index table binding number, 0 by default, plus one binding array per sampler or texture resource type the material uses at its fixed binding number from 1 to 9, each sized to the slab resource limit, which Auto resolves to 64 on macOS and iOS and 2048 on other targets.

Source: Bevy v0.20.1 `crates/bevy_render/src/render_resource/bindless.rs:25`, `crates/bevy_render/src/render_resource/bindless.rs:32`, `crates/bevy_render/src/render_resource/bindless.rs:42`, `crates/bevy_render/src/render_resource/bindless.rs:227`, `crates/bevy_render/src/render_resource/bindless.rs:254`, `crates/bevy_render/src/render_resource/bindless.rs:307`, `crates/bevy_render/src/material_bind_groups.rs:2198`.

Bridge ops: none (host-free); bridge gaps: `binding-arrays`.

#### Scenario: Acceptance

- **GIVEN** a bindless material that uses only 2D textures with the Auto slab limit on a non-Apple target whose device passes the bindless support check
- **WHEN** the bindless layout entries are created
- **THEN** the layout holds the index table at binding 0 and one 2D texture binding array at binding 5 with count 2048

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that drops or alters this behaviour
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HRN-054 fails

### Requirement: HRN-055 Combined bind groups

The Hearth renderer shall combine a base and an extension bind group into one layout by concatenating their entries while dropping any later entry with an already used binding number, enable bindless only when both parts are bindless with a custom slab limit preferred over Auto and the smaller of two custom limits, merge bindless descriptors preferring the base on conflicts, and build the bindings base first.

Source: Bevy v0.20.1 `crates/bevy_render/src/combined_bind_group.rs:18`, `crates/bevy_render/src/combined_bind_group.rs:60`, `crates/bevy_render/src/combined_bind_group.rs:105`, `crates/bevy_render/src/combined_bind_group.rs:135`.

Bridge ops: none (host-free).

#### Scenario: Acceptance

- **GIVEN** two layouts with bindings 0 and 1 and bindings 2 and 3
- **WHEN** they are combined
- **THEN** the combined layout has four entries numbered 0 to 3

#### Scenario: Edge case

- **GIVEN** a base layout with bindings 0 and 1 and an extension layout with bindings 1 and 2
- **WHEN** they are combined
- **THEN** the combined layout has three entries and binding 1 comes from the base

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that drops or alters this behaviour
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HRN-055 fails

### Requirement: HRN-056 Buffers and texture handles

The Hearth renderer shall give each GPU buffer, texture, texture view, sampler, bind group, render pipeline and compute pipeline wrapper an identifier from a process-wide counter for its kind that starts at 1, is shared by clones of the wrapper and is never reused.

Source: Bevy v0.20.1 `crates/bevy_render/src/render_resource/buffer.rs:40`, `crates/bevy_render/src/render_resource/texture.rs:53`, `crates/bevy_render/src/render_resource/texture.rs:105`, `crates/bevy_render/src/render_resource/texture.rs:166`, `crates/bevy_render/src/render_resource/bind_group.rs:73`, `crates/bevy_render/src/render_resource/pipeline.rs:32`, `crates/bevy_render/src/render_resource/pipeline.rs:75`, `crates/bevy_utils/src/atomic_id.rs:21`.

Deviation from Bevy v0.20.1: Bevy counts with a 32-bit atomic and panics when it wraps to 0 after 4294967295 identifiers of one kind, which terminates the process; Hearth counts with a 64-bit integer so the identifier space cannot run out in a process lifetime, `crates/bevy_utils/src/atomic_id.rs:26`.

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

Source: Bevy v0.20.1 `crates/bevy_render/src/render_resource/texture.rs:195`, `crates/bevy_render/src/texture/mod.rs:66`, `crates/bevy_render/src/texture/gpu_image.rs:165`.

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

When a render, compute or mesh pipeline descriptor is queued, the Hearth pipeline cache shall return a new cached pipeline id without deduplication and, on processing, move the pipeline from Queued to Ok or Err, passing through Creating only on native non-macOS multi-threaded builds without synchronous pipeline compilation.

Source: Bevy v0.20.1 `crates/bevy_render/src/render_resource/pipeline_cache.rs:432`, `crates/bevy_render/src/render_resource/pipeline_cache.rs:863`, `crates/bevy_render/src/render_resource/pipeline_cache.rs:886`, `crates/bevy_render/src/render_resource/pipeline_cache.rs:490`, `crates/bevy_render/src/render_resource/pipeline_cache.rs:1063`, `crates/bevy_render/src/render_resource/pipeline_cache.rs:1082`.

Bridge ops: `gl_create_shader`, `gl_shader_source_arena`, `gl_compile_shader`, `gl_create_program`, `gl_attach_shader`, `gl_link_program`; bridge gaps: `gl_get_shader_info_log`, `gl_cull_face`, `gl_front_face`, `gl_color_mask`, `gl_polygon_offset`, `gl_blend_func_separate`, `gl_uniform_block_binding`.

#### Scenario: Acceptance

- **GIVEN** a valid render pipeline descriptor in a cache with synchronous pipeline compilation
- **WHEN** it is queued and the cache processes its queue
- **THEN** the state passes Queued and ends Ok, and queueing the same descriptor twice returns two ids

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that drops or alters this behaviour
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HRN-058 fails

### Requirement: HRN-059 Pipeline cache shader errors

If a queued pipeline fails because its shader could not be processed or its shader module could not be created, then the Hearth pipeline cache shall keep the pipeline in Err with that error, log it and requeue it only on a later set or removal of one of its shaders, whereas it retries a missing shader or import error on every queue pass.

Source: Bevy v0.20.1 `crates/bevy_render/src/render_resource/pipeline_cache.rs:911`, `crates/bevy_render/src/render_resource/pipeline_cache.rs:517`, `crates/bevy_render/src/render_resource/pipeline_cache.rs:527`.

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

When a caller blocks on a render pipeline, the Hearth pipeline cache shall process its queue once for an id not yet in the cache, then wait for the task of a Creating pipeline and set its state to Ok or Err, without returning the pipeline.

Source: Bevy v0.20.1 `crates/bevy_render/src/render_resource/pipeline_cache.rs:387`.

Bridge ops: none (host-free).

#### Scenario: Acceptance

- **GIVEN** a newly queued valid render pipeline
- **WHEN** block_on_render_pipeline runs
- **THEN** get_render_pipeline returns the pipeline without another frame

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that drops or alters this behaviour
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HRN-060 fails

### Requirement: HRN-061 Specialized pipelines

The Hearth renderer shall cache specialized render and compute pipelines by specialization key and mesh pipelines by key and mesh vertex layout, queueing a pipeline only on a cache miss and sharing one pipeline between mesh layouts that yield the same vertex buffer layout for the same key.

Source: Bevy v0.20.1 `crates/bevy_render/src/render_resource/pipeline_specializer.rs:63`, `crates/bevy_render/src/render_resource/pipeline_specializer.rs:118`, `crates/bevy_render/src/render_resource/pipeline_specializer.rs:195`, `crates/bevy_render/src/render_resource/pipeline_specializer.rs:215`.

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

If a specialized mesh pipeline needs a vertex attribute that the mesh layout lacks, then the Hearth renderer shall return a missing vertex attribute error naming the attribute and the specializer pipeline type, cache nothing for that key and layout, and queue no pipeline.

Source: Bevy v0.20.1 `crates/bevy_render/src/render_resource/pipeline_specializer.rs:232`, `crates/bevy_mesh/src/vertex.rs:144`, `crates/bevy_mesh/src/vertex.rs:161`.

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

The Hearth renderer shall specialize a clone of the base descriptor with the specializer of a variants cache, whose derived form applies its field specializers in field order, and cache the result by key and, for a non-canonical key, by canonical key so that equal canonical keys share one pipeline.

Source: Bevy v0.20.1 `crates/bevy_render/src/render_resource/specializer.rs:290`, `crates/bevy_render/src/render_resource/specializer.rs:310`, `crates/bevy_render/macros/src/specializer.rs:324`.

Bridge ops: none (host-free).

#### Scenario: Acceptance

- **GIVEN** a variants cache whose derived specializer composes two specializers and whose key is not canonical
- **WHEN** it specializes two different keys that share one canonical key
- **THEN** one pipeline is queued and both calls return its id

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that drops or alters this behaviour
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HRN-063 fails

### Requirement: HRN-064 Render labels

The Hearth render code generator shall implement the render label, shader label or draw function label trait for each struct or enum annotated with the matching derive and reject unions, so that equal label values intern to equal labels.

Source: Bevy v0.20.1 `crates/bevy_render/macros/src/lib.rs:43`, `crates/bevy_material/macros/src/lib.rs:14`, `crates/bevy_material/macros/src/lib.rs:25`, `crates/bevy_macro_utils/src/label.rs:58`.

Bridge ops: none (host-free).

#### Scenario: Acceptance

- **GIVEN** two label values of the same annotated type and variant
- **WHEN** they are interned
- **THEN** the interned labels are equal

#### Scenario: Edge case

- **GIVEN** a union annotated with the render label derive
- **WHEN** the generator runs
- **THEN** it reports the compile error "Cannot derive RenderLabel for unions."

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that drops or alters this behaviour
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HRN-064 fails

### Requirement: HRN-065 Slab allocator

The Hearth slab allocator shall place each item in a slab of its element layout, growing a slab by the factor 1.5 from 1 MiB up to 512 MiB, and give items of 256 MiB or more a slab of their own.

Source: Bevy v0.20.1 `crates/bevy_render/src/slab_allocator.rs:184`, `crates/bevy_render/src/slab_allocator.rs:666`, `crates/bevy_render/src/slab_allocator.rs:1090`, `crates/bevy_render/src/slab_allocator.rs:1133`.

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

When a live allocation key is allocated again, the Hearth slab allocator shall free the old allocation of that key first and free, at the commit of the allocation stage, each slab that allocation left empty and that no later allocation refilled.

Source: Bevy v0.20.1 `crates/bevy_render/src/slab_allocator.rs:439`, `crates/bevy_render/src/slab_allocator.rs:461`, `crates/bevy_render/src/slab_allocator.rs:804`, `crates/bevy_render/src/slab_allocator.rs:958`.

Bridge ops: none (host-free).

#### Scenario: Acceptance

- **GIVEN** a key allocated in a general slab
- **WHEN** it is allocated again with allocate_large
- **THEN** the general allocation is freed and the slab count shows no leaked slab

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that drops or alters this behaviour
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HRN-066 fails

### Requirement: HRN-252 Shader buffer copy on resize

When a shader buffer asset without CPU data needs a new GPU buffer, the Hearth renderer shall create a zero-filled GPU buffer of its buffer size, record the asset as changed, and copy into it the first bytes of the previous GPU buffer up to the smaller of the two sizes for an asset with copy-on-resize set whose previous buffer has copy-source usage and whose own usage includes copy-destination.

Source: Bevy v0.20.1 `crates/bevy_render/src/storage.rs:384`, `crates/bevy_render/src/storage.rs:392`, `crates/bevy_render/src/storage.rs:221`.

Bridge ops: `gl_create_buffer`, `gl_buffer_data_arena`; bridge gaps: `gl_copy_buffer_sub_data`.

#### Scenario: Acceptance

- **GIVEN** a shader buffer created with size 16 and no data, copy-on-resize set and the default storage, copy-source and copy-destination usages, prepared once and its GPU buffer filled by the GPU
- **WHEN** it is resized to 32 bytes and prepared again
- **THEN** a new 32-byte GPU buffer holds the previous 16 bytes followed by 16 zero bytes and the asset id is recorded as changed

#### Scenario: Edge case

- **GIVEN** the same shader buffer with copy-on-resize not set
- **WHEN** it is resized to 32 bytes and prepared again
- **THEN** a new 32-byte GPU buffer holds only zero bytes

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that drops or alters this behaviour
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HRN-252 fails

### Requirement: HRN-253 Bindless support decision

Where a material type declares bindless resources, the Hearth renderer shall use bindless mode only on a device whose features include texture binding arrays, plus buffer binding arrays for a material that uses buffer binding arrays, that reports more than 0 storage buffers per shader stage and at least the material sampler binding count times its slab resource limit as binding array sampler elements per shader stage, and only for a resolved slab resource limit above 1, and otherwise build the non-bindless layout with uniform buffers in place of read-only storage buffers.

Source: Bevy v0.20.1 `crates/bevy_render/macros/src/as_bind_group.rs:978`, `crates/bevy_render/macros/src/as_bind_group.rs:989`, `crates/bevy_render/macros/src/as_bind_group.rs:809`, `crates/bevy_render/macros/src/as_bind_group.rs:1002`, `crates/bevy_render/src/material_bind_groups.rs:2198`.

Bridge ops: none (host-free); bridge gaps: `binding-arrays`.

#### Scenario: Acceptance

- **GIVEN** a non-Apple device with the texture binding array feature, 8 storage buffers per shader stage and 4096 binding array sampler elements per shader stage, and a bindless material with one sampler, no buffer binding arrays and the Auto slab limit
- **WHEN** the renderer decides whether the material uses bindless resources
- **THEN** it uses bindless mode with a slab limit of 2048

#### Scenario: Edge case

- **GIVEN** a WebGL2 device without the texture binding array feature and with 0 storage buffers per shader stage, and the same material
- **WHEN** the renderer decides whether the material uses bindless resources and builds its layout
- **THEN** it does not use bindless mode and binds the material uniform data as a uniform buffer

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that drops or alters this behaviour
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HRN-253 fails

### Requirement: HRN-254 Storage buffer count shader defs

When the pipeline cache loads or reloads a shader, the Hearth pipeline cache shall prepend to the shader's own defs the global shader def AVAILABLE_STORAGE_BUFFER_BINDINGS set to the device storage buffers per shader stage and the booleans AVAILABLE_STORAGE_BUFFER_BINDINGS__GE_3 and AVAILABLE_STORAGE_BUFFER_BINDINGS__GE_6 for that count.

Source: Bevy v0.20.1 `crates/bevy_render/src/render_resource/pipeline_cache.rs:260`, `crates/bevy_render/src/render_resource/pipeline_cache.rs:956`, `crates/bevy_render/src/render_resource/pipeline_cache.rs:976`.

Bridge ops: none (host-free).

#### Scenario: Acceptance

- **GIVEN** a device with 4 storage buffers per shader stage and a loaded shader
- **WHEN** the pipeline cache extracts the shader
- **THEN** its defs start with AVAILABLE_STORAGE_BUFFER_BINDINGS 4, AVAILABLE_STORAGE_BUFFER_BINDINGS__GE_3 true and AVAILABLE_STORAGE_BUFFER_BINDINGS__GE_6 false

#### Scenario: Edge case

- **GIVEN** a device with 0 storage buffers per shader stage and a loaded shader
- **WHEN** the pipeline cache extracts the shader
- **THEN** its defs carry AVAILABLE_STORAGE_BUFFER_BINDINGS 0 and both booleans false

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that drops or alters this behaviour
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HRN-254 fails

### Requirement: HRN-255 WebGL2 global shader defs

Where the render backend is WebGL2, matching the webgl feature on wasm32 without the webgpu feature, the Hearth pipeline cache shall prepend the shader defs NO_ARRAY_TEXTURES_SUPPORT, NO_CUBE_ARRAY_TEXTURES_SUPPORT and SIXTEEN_BYTE_ALIGNMENT to the defs of every shader it loads or reloads.

Source: Bevy v0.20.1 `crates/bevy_render/src/render_resource/pipeline_cache.rs:249`, `crates/bevy_render/src/render_resource/pipeline_cache.rs:956`, `crates/bevy_render/src/render_resource/pipeline_cache.rs:976`.

Bridge ops: none (host-free).

#### Scenario: Acceptance

- **GIVEN** a WebGL2 render backend and a loaded shader
- **WHEN** the pipeline cache extracts the shader
- **THEN** its defs start with NO_ARRAY_TEXTURES_SUPPORT, NO_CUBE_ARRAY_TEXTURES_SUPPORT and SIXTEEN_BYTE_ALIGNMENT

#### Scenario: Edge case

- **GIVEN** a native render backend and a loaded shader
- **WHEN** the pipeline cache extracts the shader
- **THEN** its defs hold none of those three defs

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that drops or alters this behaviour
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HRN-255 fails
