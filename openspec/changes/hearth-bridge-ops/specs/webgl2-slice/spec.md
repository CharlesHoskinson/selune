# WebGL2 slice

WebGL2 rendering ops Hearth needs beyond ABI v3, as the ABI v4 candidate of the Jenevelle bridge (council ruling Q3). The ABI v3 operation manifest and its digest are not changed. Op arguments and returns are in design.md; Web API sources are cited by URL and not pinned.

## ADDED Requirements

### Requirement: HBR-001 Uniform buffer binding and buffer copy

When a Wasm-GC module calls a uniform buffer op of the ABI v4 candidate (getUniformBlockIndex, uniformBlockBinding, bindBufferBase, bindBufferRange, copyBufferSubData), the Jenevelle bridge glue shall make that WebGL2 call with the program, block, binding, buffer, offset and size arguments that the op receives.

Ops: `gl_get_uniform_block_index_arena`, `gl_uniform_block_binding`, `gl_bind_buffer_base`, `gl_bind_buffer_range`, `gl_copy_buffer_sub_data`.

Needed by: HRN-013, HRN-041..HRN-043, HRN-046, HRN-050, HRN-058, HRN-065, HRN-087, HRN-118..HRN-119, HRN-127, HTD-009, HTD-011, HTD-023, HTD-031..HTD-032, HTD-051..HTD-052, HTD-054, HTD-060, HTD-066, HTD-070..HTD-073, HTD-076, HTD-087, HTD-149, HUI-021, HUI-025, HUI-032, HUI-213, HUI-226, HXT-111, HXT-113, HXT-161..HXT-162, HXT-165, HXT-174, HXT-181.

Web API (not pinned): https://developer.mozilla.org/en-US/docs/Web/API/WebGL2RenderingContext/getUniformBlockIndex, https://developer.mozilla.org/en-US/docs/Web/API/WebGL2RenderingContext/uniformBlockBinding, https://developer.mozilla.org/en-US/docs/Web/API/WebGL2RenderingContext/bindBufferBase, https://developer.mozilla.org/en-US/docs/Web/API/WebGL2RenderingContext/bindBufferRange, https://developer.mozilla.org/en-US/docs/Web/API/WebGL2RenderingContext/copyBufferSubData.

#### Scenario: Acceptance

- **GIVEN** a WebGL2 context, a linked program with a uniform block named View, and a buffer of 256 bytes
- **WHEN** the module binds the block to binding 1 and binds bytes 0 to 255 of the buffer with gl_bind_buffer_range
- **THEN** a shader read of the block returns the bytes written to the buffer

#### Scenario: Negative control

- **GIVEN** a glue mutant that passes the offset of gl_bind_buffer_range as the size
- **WHEN** the same block is drawn and read back
- **THEN** the read values differ from the buffer bytes and the case fails

Evidence ceiling L0.

### Requirement: HBR-002 Multiple render targets and attachment clears

When a Wasm-GC module calls a render target op of the ABI v4 candidate (drawBuffers, readBuffer, invalidateFramebuffer, clearBufferfv, clearBufferiv, clearBufferuiv), the Jenevelle bridge glue shall make that WebGL2 call with the attachment list and clear values that the op reads from the staging arena.

Ops: `gl_draw_buffers_arena`, `gl_read_buffer`, `gl_invalidate_framebuffer_arena`, `gl_clear_buffer_fv_arena`, `gl_clear_buffer_iv_arena`, `gl_clear_buffer_uiv_arena`.

Needed by: HRN-086, HRN-186, HRN-190, HRN-193, HTD-080..HTD-082, HTD-092, HTD-127, HTD-143..HTD-144.

Web API (not pinned): https://developer.mozilla.org/en-US/docs/Web/API/WebGL2RenderingContext/drawBuffers, https://developer.mozilla.org/en-US/docs/Web/API/WebGL2RenderingContext/readBuffer, https://developer.mozilla.org/en-US/docs/Web/API/WebGL2RenderingContext/invalidateFramebuffer, https://developer.mozilla.org/en-US/docs/Web/API/WebGL2RenderingContext/clearBuffer.

#### Scenario: Acceptance

- **GIVEN** a framebuffer with two RGBA8 colour attachments and a fragment shader that writes a different colour to each output
- **WHEN** the module selects both attachments with gl_draw_buffers_arena and draws a full-screen quad
- **THEN** each attachment holds its own colour

#### Scenario: Negative control

- **GIVEN** a glue mutant that passes only the first attachment to drawBuffers
- **WHEN** the second attachment is read back
- **THEN** it holds the clear colour and the case fails

Evidence ceiling L0.

### Requirement: HBR-003 Instanced indexed draws

When a Wasm-GC module calls gl_draw_elements_instanced or gl_draw_range_elements, the Jenevelle bridge glue shall make the WebGL2 drawElementsInstanced or drawRangeElements call with the mode, index range, count, index type, byte offset and instance count that the op receives.

Ops: `gl_draw_elements_instanced`, `gl_draw_range_elements`.

Needed by: HRN-095, HRN-101, HTD-026, HTD-058, HTD-066, HTD-070, HUI-019, HUI-032.

Web API (not pinned): https://developer.mozilla.org/en-US/docs/Web/API/WebGL2RenderingContext/drawElementsInstanced, https://developer.mozilla.org/en-US/docs/Web/API/WebGL2RenderingContext/drawRangeElements.

#### Scenario: Acceptance

- **GIVEN** an index buffer for one quad of 6 indices and an instance buffer of 4 offsets
- **WHEN** the module draws with gl_draw_elements_instanced and instance count 4
- **THEN** 4 quads appear at the 4 offsets

#### Scenario: Negative control

- **GIVEN** a glue mutant that ignores the instance count
- **WHEN** the frame is read back
- **THEN** only one quad appears and the case fails

Evidence ceiling L0.

### Requirement: HBR-004 Sampler objects

When a Wasm-GC module calls a sampler op of the ABI v4 candidate (createSampler, samplerParameteri, samplerParameterf, bindSampler, deleteSampler), the Jenevelle bridge glue shall make that WebGL2 call with the sampler handle, texture unit, parameter name and value that the op receives.

Ops: `gl_create_sampler`, `gl_sampler_parameter_i`, `gl_sampler_parameter_f`, `gl_bind_sampler`, `gl_delete_sampler`.

Needed by: HRN-014, HRN-057, HTD-018..HTD-020, HTD-025, HTD-072, HTD-115.

Web API (not pinned): https://developer.mozilla.org/en-US/docs/Web/API/WebGL2RenderingContext/createSampler, https://developer.mozilla.org/en-US/docs/Web/API/WebGL2RenderingContext/samplerParameter, https://developer.mozilla.org/en-US/docs/Web/API/WebGL2RenderingContext/bindSampler, https://developer.mozilla.org/en-US/docs/Web/API/WebGL2RenderingContext/deleteSampler.

#### Scenario: Acceptance

- **GIVEN** a depth texture and a sampler with TEXTURE_COMPARE_MODE set to COMPARE_REF_TO_TEXTURE
- **WHEN** the module binds the sampler to the shadow map unit and samples it with a sampler2DShadow
- **THEN** the sampled values are comparison results of 0 or 1

#### Scenario: Negative control

- **GIVEN** a glue mutant that drops the bindSampler call
- **WHEN** the same draw runs
- **THEN** the shader reads raw depth and the case fails

Evidence ceiling L0.

### Requirement: HBR-005 Raster state

When a Wasm-GC module calls a raster state op of the ABI v4 candidate (cullFace, frontFace, polygonOffset, colorMask, blendFuncSeparate, blendEquationSeparate, blendColor, stencilFunc, stencilOp, stencilMask, scissor, clearDepth), the Jenevelle bridge glue shall make that WebGL2 call with the enum and numeric arguments that the op receives.

Ops: `gl_cull_face`, `gl_front_face`, `gl_polygon_offset`, `gl_color_mask`, `gl_blend_func_separate`, `gl_blend_equation_separate`, `gl_blend_color`, `gl_stencil_func`, `gl_stencil_op`, `gl_stencil_mask`, `gl_scissor`, `gl_clear_depth`.

Needed by: HRN-058, HRN-098, HRN-186, HTD-014, HTD-018, HTD-025..HTD-026, HTD-058, HTD-064, HTD-077..HTD-078, HTD-080, HTD-082, HTD-135, HUI-016, HUI-029, HUI-225..HUI-226, HUI-229, HUI-231..HUI-232, HUI-238.

Web API (not pinned): https://developer.mozilla.org/en-US/docs/Web/API/WebGLRenderingContext/cullFace, https://developer.mozilla.org/en-US/docs/Web/API/WebGLRenderingContext/frontFace, https://developer.mozilla.org/en-US/docs/Web/API/WebGLRenderingContext/polygonOffset, https://developer.mozilla.org/en-US/docs/Web/API/WebGLRenderingContext/colorMask, https://developer.mozilla.org/en-US/docs/Web/API/WebGLRenderingContext/blendFuncSeparate, https://developer.mozilla.org/en-US/docs/Web/API/WebGLRenderingContext/blendEquationSeparate, https://developer.mozilla.org/en-US/docs/Web/API/WebGLRenderingContext/blendColor, https://developer.mozilla.org/en-US/docs/Web/API/WebGLRenderingContext/stencilFunc, https://developer.mozilla.org/en-US/docs/Web/API/WebGLRenderingContext/stencilOp, https://developer.mozilla.org/en-US/docs/Web/API/WebGLRenderingContext/stencilMask, https://developer.mozilla.org/en-US/docs/Web/API/WebGLRenderingContext/scissor, https://developer.mozilla.org/en-US/docs/Web/API/WebGLRenderingContext/clearDepth.

#### Scenario: Acceptance

- **GIVEN** a render target with alpha and the Bevy ALPHA_BLENDING factors (colour SRC_ALPHA and ONE_MINUS_SRC_ALPHA, alpha ONE and ONE_MINUS_SRC_ALPHA)
- **WHEN** the module sets them with gl_blend_func_separate and draws a half-transparent quad
- **THEN** the read-back destination alpha equals the value the separate alpha factors give

#### Scenario: Negative control

- **GIVEN** a glue mutant that maps gl_blend_func_separate to blendFunc with the colour factors
- **WHEN** the same quad is drawn
- **THEN** the destination alpha differs and the case fails

Evidence ceiling L0.

### Requirement: HBR-006 3D and array textures

When a Wasm-GC module calls a 3D texture op of the ABI v4 candidate (texImage3D, texSubImage3D, texStorage3D, framebufferTextureLayer), the Jenevelle bridge glue shall make that WebGL2 call with the target, level, format, extent, layer and staging arena bytes that the op receives.

Ops: `gl_tex_image_3d_arena`, `gl_tex_sub_image_3d_arena`, `gl_tex_storage_3d`, `gl_framebuffer_texture_layer`.

Needed by: HRN-081, HRN-083, HRN-194, HTD-025, HTD-037, HTD-039, HTD-041, HTD-045, HTD-053, HTD-065, HTD-072, HTD-074, HTD-089, HUI-036..HUI-037.

Web API (not pinned): https://developer.mozilla.org/en-US/docs/Web/API/WebGL2RenderingContext/texImage3D, https://developer.mozilla.org/en-US/docs/Web/API/WebGL2RenderingContext/texSubImage3D, https://developer.mozilla.org/en-US/docs/Web/API/WebGL2RenderingContext/texStorage3D, https://developer.mozilla.org/en-US/docs/Web/API/WebGL2RenderingContext/framebufferTextureLayer.

#### Scenario: Acceptance

- **GIVEN** a TEXTURE_2D_ARRAY of 4 layers of 16 by 16 RGBA8 texels with a distinct colour per layer in the staging arena
- **WHEN** the module uploads it with gl_tex_image_3d_arena and samples each layer
- **THEN** each layer returns its own colour

#### Scenario: Negative control

- **GIVEN** a glue mutant that uploads every layer from the first layer bytes
- **WHEN** layer 3 is sampled
- **THEN** it returns the layer 0 colour and the case fails

Evidence ceiling L0.

### Requirement: HBR-007 Texture storage and mipmaps

When a Wasm-GC module calls a texture storage op of the ABI v4 candidate (texStorage2D, generateMipmap, texParameterf, copyTexSubImage2D), the Jenevelle bridge glue shall make that WebGL2 call with the target, level count, format, extent and parameter that the op receives.

Ops: `gl_tex_storage_2d`, `gl_generate_mipmap`, `gl_tex_parameter_f`, `gl_copy_tex_sub_image_2d`.

Needed by: HRN-188, HRN-200, HRN-203, HTD-034..HTD-037, HTD-040, HTD-046, HTD-093, HTD-135..HTD-136.

Web API (not pinned): https://developer.mozilla.org/en-US/docs/Web/API/WebGL2RenderingContext/texStorage2D, https://developer.mozilla.org/en-US/docs/Web/API/WebGLRenderingContext/generateMipmap, https://developer.mozilla.org/en-US/docs/Web/API/WebGLRenderingContext/texParameter, https://developer.mozilla.org/en-US/docs/Web/API/WebGLRenderingContext/copyTexSubImage2D.

#### Scenario: Acceptance

- **GIVEN** a 64 by 64 RGBA8 texture allocated with gl_tex_storage_2d and 7 levels, level 0 filled with a checkerboard
- **WHEN** the module calls gl_generate_mipmap and samples level 6
- **THEN** level 6 holds the average colour of the checkerboard

#### Scenario: Negative control

- **GIVEN** a glue mutant that makes gl_generate_mipmap a no-op
- **WHEN** level 6 is sampled
- **THEN** it holds no averaged colour and the case fails

Evidence ceiling L0.

### Requirement: HBR-008 Pixel and buffer readback with fences

When a Wasm-GC module calls a readback op of the ABI v4 candidate (readPixels, getBufferSubData, fenceSync, clientWaitSync, deleteSync), the Jenevelle bridge glue shall make that WebGL2 call and copy any pixels or buffer bytes it returns into the staging arena range that the op names.

Ops: `gl_read_pixels_arena`, `gl_get_buffer_sub_data_arena`, `gl_fence_sync`, `gl_client_wait_sync`, `gl_delete_sync`.

Needed by: HRN-089, HRN-129, HXT-117..HXT-118, HXT-125.

Web API (not pinned): https://developer.mozilla.org/en-US/docs/Web/API/WebGLRenderingContext/readPixels, https://developer.mozilla.org/en-US/docs/Web/API/WebGL2RenderingContext/getBufferSubData, https://developer.mozilla.org/en-US/docs/Web/API/WebGL2RenderingContext/fenceSync, https://developer.mozilla.org/en-US/docs/Web/API/WebGL2RenderingContext/clientWaitSync, https://developer.mozilla.org/en-US/docs/Web/API/WebGL2RenderingContext/deleteSync.

#### Scenario: Acceptance

- **GIVEN** a framebuffer cleared to a known colour and a fence from gl_fence_sync that gl_client_wait_sync reports signalled
- **WHEN** the module reads a 4 by 4 rectangle with gl_read_pixels_arena
- **THEN** the 64 arena bytes equal the clear colour

#### Scenario: Negative control

- **GIVEN** a call whose arena range is 63 bytes for a 64-byte rectangle
- **WHEN** gl_read_pixels_arena runs
- **THEN** it returns -1 and the arena bytes are unchanged

Evidence ceiling L0.

### Requirement: HBR-009 Capability probes and polygon mode

When a Wasm-GC module calls gl_get_parameter_arena or gl_polygon_mode_webgl, the Jenevelle bridge glue shall return the WebGL2 getParameter value of the named parameter or call polygonModeWEBGL on the WEBGL_polygon_mode extension object.

Ops: `gl_get_parameter_arena`, `gl_polygon_mode_webgl`.

Needed by: HRN-006, HRN-019, HTD-079, HUI-034.

Web API (not pinned): https://developer.mozilla.org/en-US/docs/Web/API/WebGLRenderingContext/getParameter, https://registry.khronos.org/webgl/extensions/WEBGL_polygon_mode/.

#### Scenario: Acceptance

- **GIVEN** a context where gl_has_extension_arena reports WEBGL_polygon_mode
- **WHEN** the module calls gl_polygon_mode_webgl with FRONT_AND_BACK and LINE_WEBGL and draws a triangle
- **THEN** only the triangle edges are rasterised

#### Scenario: Negative control

- **GIVEN** a context without WEBGL_polygon_mode
- **WHEN** the module calls gl_polygon_mode_webgl
- **THEN** the op returns -1 and the triangle is drawn filled

Evidence ceiling L0.

### Requirement: HBR-010 Compressed textures

When a Wasm-GC module calls gl_compressed_tex_image_2d_arena or gl_compressed_tex_image_3d_arena, the Jenevelle bridge glue shall make the WebGL2 compressedTexImage2D or compressedTexImage3D call with the target, level, compressed format, extent and staging arena bytes that the op receives.

Ops: `gl_compressed_tex_image_2d_arena`, `gl_compressed_tex_image_3d_arena`.

Needed by: HTD-009, HTD-034, HTD-052..HTD-053, HTD-126.

Web API (not pinned): https://developer.mozilla.org/en-US/docs/Web/API/WebGLRenderingContext/compressedTexImage2D, https://developer.mozilla.org/en-US/docs/Web/API/WebGL2RenderingContext/compressedTexImage3D.

#### Scenario: Acceptance

- **GIVEN** a context with WEBGL_compressed_texture_etc and one 4 by 4 ETC2 RGBA8 block of a known colour in the staging arena
- **WHEN** the module uploads it with gl_compressed_tex_image_2d_arena and samples it
- **THEN** the sampled colour matches the block colour within the ETC2 decode tolerance

#### Scenario: Negative control

- **GIVEN** a glue mutant that passes the byte length as the width
- **WHEN** the upload runs
- **THEN** WebGL reports INVALID_VALUE and the case fails

Evidence ceiling L0.

### Requirement: HBR-011 Multisampled renderbuffers

When a Wasm-GC module calls a renderbuffer op of the ABI v4 candidate (createRenderbuffer, bindRenderbuffer, renderbufferStorageMultisample, framebufferRenderbuffer, deleteRenderbuffer), the Jenevelle bridge glue shall make that WebGL2 call with the renderbuffer handle, sample count, format and extent that the op receives.

Ops: `gl_create_renderbuffer`, `gl_bind_renderbuffer`, `gl_renderbuffer_storage_multisample`, `gl_framebuffer_renderbuffer`, `gl_delete_renderbuffer`.

Needed by: HRN-116, HTD-101, HTD-128, HTD-145, HXT-161.

Web API (not pinned): https://developer.mozilla.org/en-US/docs/Web/API/WebGLRenderingContext/createRenderbuffer, https://developer.mozilla.org/en-US/docs/Web/API/WebGLRenderingContext/bindRenderbuffer, https://developer.mozilla.org/en-US/docs/Web/API/WebGL2RenderingContext/renderbufferStorageMultisample, https://developer.mozilla.org/en-US/docs/Web/API/WebGLRenderingContext/framebufferRenderbuffer, https://developer.mozilla.org/en-US/docs/Web/API/WebGLRenderingContext/deleteRenderbuffer.

#### Scenario: Acceptance

- **GIVEN** a 4-sample RGBA8 renderbuffer attached to a framebuffer
- **WHEN** the module draws a diagonal edge and resolves it with gl_blit_framebuffer
- **THEN** the resolved edge pixels hold intermediate coverage values

#### Scenario: Negative control

- **GIVEN** a glue mutant that passes 0 samples
- **WHEN** the same edge is drawn and resolved
- **THEN** the edge pixels hold only the two pure colours and the case fails

Evidence ceiling L0.

### Requirement: HBR-012 GPU timer queries

Where the EXT_disjoint_timer_query_webgl2 extension is available, when a Wasm-GC module calls a timer query op of the ABI v4 candidate (createQuery, beginQuery, endQuery, queryCounterEXT, getQueryParameter, deleteQuery), the Jenevelle bridge glue shall make that call and write the availability flag, the GPU_DISJOINT_EXT flag and the elapsed nanoseconds of a read result into the staging arena.

Ops: `gl_create_query`, `gl_begin_query`, `gl_end_query`, `gl_query_counter`, `gl_get_query_result_arena`, `gl_delete_query`.

Needed by: HRN-076.

Web API (not pinned): https://developer.mozilla.org/en-US/docs/Web/API/WebGL2RenderingContext/createQuery, https://developer.mozilla.org/en-US/docs/Web/API/WebGL2RenderingContext/beginQuery, https://developer.mozilla.org/en-US/docs/Web/API/WebGL2RenderingContext/endQuery, https://registry.khronos.org/webgl/extensions/EXT_disjoint_timer_query_webgl2/, https://developer.mozilla.org/en-US/docs/Web/API/WebGL2RenderingContext/getQueryParameter, https://developer.mozilla.org/en-US/docs/Web/API/WebGL2RenderingContext/deleteQuery.

#### Scenario: Acceptance

- **GIVEN** a context with EXT_disjoint_timer_query_webgl2 and a TIME_ELAPSED_EXT query around one draw
- **WHEN** the module polls gl_get_query_result_arena until the availability flag is 1
- **THEN** the arena holds a disjoint flag and a non-negative elapsed time

#### Scenario: Negative control

- **GIVEN** a glue mutant that never reads GPU_DISJOINT_EXT
- **WHEN** a run in which the test harness forces the disjoint flag
- **THEN** the arena shows disjoint 0 and the case fails

Evidence ceiling L0.

### Requirement: HBR-013 Shader and program diagnostics

When a Wasm-GC module calls a shader diagnostics op of the ABI v4 candidate (getShaderParameter, getProgramParameter, getShaderInfoLog, getProgramInfoLog), the Jenevelle bridge glue shall return the parameter value or write the UTF-8 info log into the staging arena range that the op names.

Ops: `gl_get_shader_parameter`, `gl_get_program_parameter`, `gl_get_shader_info_log_arena`, `gl_get_program_info_log_arena`.

Needed by: HRN-058..HRN-059.

Web API (not pinned): https://developer.mozilla.org/en-US/docs/Web/API/WebGLRenderingContext/getShaderParameter, https://developer.mozilla.org/en-US/docs/Web/API/WebGLRenderingContext/getProgramParameter, https://developer.mozilla.org/en-US/docs/Web/API/WebGLRenderingContext/getShaderInfoLog, https://developer.mozilla.org/en-US/docs/Web/API/WebGLRenderingContext/getProgramInfoLog.

#### Scenario: Acceptance

- **GIVEN** a fragment shader source with a syntax error
- **WHEN** the module compiles it and calls gl_get_shader_parameter with COMPILE_STATUS and gl_get_shader_info_log_arena
- **THEN** the status is 0 and the arena holds the non-empty compiler log

#### Scenario: Negative control

- **GIVEN** a glue mutant that returns an empty log
- **WHEN** the same shader is compiled
- **THEN** the arena log is empty and the case fails

Evidence ceiling L0.
