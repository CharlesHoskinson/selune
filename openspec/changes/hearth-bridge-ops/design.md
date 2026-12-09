# Design: Hearth bridge ops (ABI v4 candidate)

## Decision

Council ruling Q3 (/home/charl/code/selune-cells-bevy/run/council/DECISIONS.md): the Jenevelle bridge ops Hearth needs beyond ABI v3 go into this separate change, WebGL2 slice first, WebGPU deferred. Council ruling Q4: canvas 2D (JWG-008, JWG-009) is dropped and the ABI v3 digest stays unchanged; cursor images and screenshot downloads use a MoonBit PNG encoder with the cursor image op (HBR-026) and the download blob op (HBR-027).

The ops form an ABI v4 candidate: a new allowlist with its own manifest, glue and digest, generated the same way as ABI v3 (`libs/jenevelle/codegen/abi_v3.mbt`, `abi_v3_allowlist`). The v3 module `selune.web.v3`, its 123 operations and its digest `53f9f56ef69046de266225634df7b70c90a01b874f35e39f51c3e94f87f28846` are not edited. Whether v4 is a superset module or a second import module next to v3 is left to the implementation change; either way no canonical name below reuses a v3 name (checked by `checks/gap_map_check.mjs`).

## Conventions

- Every op takes the bridge instance id `inst` first, as in ABI v3; a dead instance returns -1, 0 or no call, as the v3 op of the same kind does.
- `gl`, `canvas`, `program`, `buffer` and similar are handles from the v3 handle table.
- `x arena (off, len)` is a byte range of the registered staging arena (v3 `arena_register`). `utf8 arena` is UTF-8 text in such a range. An op that writes returns the bytes needed, writes at most `len` bytes and never writes outside the range.
- Callbacks are sync-epoch callbacks as in v3 `canvas_add_pointer_listener`; listeners are removed with v3 `canvas_remove_listener`.
- Web API sources are cited by URL (MDN, Khronos WebGL registry, W3C); they are not pinned.

## Op table

### HBR-001 Uniform buffer binding and buffer copy

Needed by: HRN-013, HRN-041..HRN-043, HRN-046, HRN-050, HRN-058, HRN-065, HRN-087, HRN-118..HRN-119, HRN-127, HTD-009, HTD-011, HTD-023, HTD-031..HTD-032, HTD-051..HTD-052, HTD-054, HTD-060, HTD-066, HTD-070..HTD-073, HTD-076, HTD-087, HTD-149, HUI-021, HUI-025, HUI-032, HUI-213, HUI-226, HXT-111, HXT-113, HXT-161..HXT-162, HXT-165, HXT-174, HXT-181.

| Canonical name | Arguments (arena layout) | Return | Web API | Needed by |
| --- | --- | --- | --- | --- |
| `gl_get_uniform_block_index_arena` | inst, gl, program, name: utf8 arena (off, len) | i32 block index; -1 on a dead instance or handle | getUniformBlockIndex (https://developer.mozilla.org/en-US/docs/Web/API/WebGL2RenderingContext/getUniformBlockIndex) | HBR-001 |
| `gl_uniform_block_binding` | inst, gl, program, block_index, binding | i32 status 0 or -1 | uniformBlockBinding (https://developer.mozilla.org/en-US/docs/Web/API/WebGL2RenderingContext/uniformBlockBinding) | HBR-001 |
| `gl_bind_buffer_base` | inst, gl, target, index, buffer (0 unbinds) | i32 status | bindBufferBase (https://developer.mozilla.org/en-US/docs/Web/API/WebGL2RenderingContext/bindBufferBase) | HBR-001 |
| `gl_bind_buffer_range` | inst, gl, target, index, buffer, offset, size | i32 status | bindBufferRange (https://developer.mozilla.org/en-US/docs/Web/API/WebGL2RenderingContext/bindBufferRange) | HBR-001 |
| `gl_copy_buffer_sub_data` | inst, gl, read_target, write_target, read_offset, write_offset, size | i32 status | copyBufferSubData (https://developer.mozilla.org/en-US/docs/Web/API/WebGL2RenderingContext/copyBufferSubData) | HBR-001 |

### HBR-002 Multiple render targets and attachment clears

Needed by: HRN-086, HRN-186, HRN-190, HRN-193, HTD-080..HTD-082, HTD-092, HTD-127, HTD-143..HTD-144.

| Canonical name | Arguments (arena layout) | Return | Web API | Needed by |
| --- | --- | --- | --- | --- |
| `gl_draw_buffers_arena` | inst, gl, count, attachments: u32 array arena (off, len = 4 * count) | i32 status | drawBuffers (https://developer.mozilla.org/en-US/docs/Web/API/WebGL2RenderingContext/drawBuffers) | HBR-002 |
| `gl_read_buffer` | inst, gl, attachment | i32 status | readBuffer (https://developer.mozilla.org/en-US/docs/Web/API/WebGL2RenderingContext/readBuffer) | HBR-002 |
| `gl_invalidate_framebuffer_arena` | inst, gl, target, count, attachments: u32 array arena | i32 status | invalidateFramebuffer (https://developer.mozilla.org/en-US/docs/Web/API/WebGL2RenderingContext/invalidateFramebuffer) | HBR-002 |
| `gl_clear_buffer_fv_arena` | inst, gl, buffer, draw_buffer, values: f32 array arena (off, len) | i32 status | clearBufferfv (https://developer.mozilla.org/en-US/docs/Web/API/WebGL2RenderingContext/clearBuffer) | HBR-002 |
| `gl_clear_buffer_iv_arena` | inst, gl, buffer, draw_buffer, values: i32 array arena | i32 status | clearBufferiv (https://developer.mozilla.org/en-US/docs/Web/API/WebGL2RenderingContext/clearBuffer) | HBR-002 |
| `gl_clear_buffer_uiv_arena` | inst, gl, buffer, draw_buffer, values: u32 array arena | i32 status | clearBufferuiv (https://developer.mozilla.org/en-US/docs/Web/API/WebGL2RenderingContext/clearBuffer) | HBR-002 |

### HBR-003 Instanced indexed draws

Needed by: HRN-095, HRN-101, HTD-026, HTD-058, HTD-066, HTD-070, HUI-019, HUI-032.

| Canonical name | Arguments (arena layout) | Return | Web API | Needed by |
| --- | --- | --- | --- | --- |
| `gl_draw_elements_instanced` | inst, gl, mode, count, index_type, offset, instance_count | i32 status | drawElementsInstanced (https://developer.mozilla.org/en-US/docs/Web/API/WebGL2RenderingContext/drawElementsInstanced) | HBR-003 |
| `gl_draw_range_elements` | inst, gl, mode, start, end, count, index_type, offset | i32 status | drawRangeElements (https://developer.mozilla.org/en-US/docs/Web/API/WebGL2RenderingContext/drawRangeElements) | HBR-003 |

### HBR-004 Sampler objects

Needed by: HRN-014, HRN-057, HTD-018..HTD-020, HTD-025, HTD-072, HTD-115.

| Canonical name | Arguments (arena layout) | Return | Web API | Needed by |
| --- | --- | --- | --- | --- |
| `gl_create_sampler` | inst, gl | handle; 0 on failure | createSampler (https://developer.mozilla.org/en-US/docs/Web/API/WebGL2RenderingContext/createSampler) | HBR-004 |
| `gl_sampler_parameter_i` | inst, gl, sampler, pname, value | i32 status | samplerParameteri (https://developer.mozilla.org/en-US/docs/Web/API/WebGL2RenderingContext/samplerParameter) | HBR-004 |
| `gl_sampler_parameter_f` | inst, gl, sampler, pname, value: f32 | i32 status | samplerParameterf (https://developer.mozilla.org/en-US/docs/Web/API/WebGL2RenderingContext/samplerParameter) | HBR-004 |
| `gl_bind_sampler` | inst, gl, unit, sampler (0 unbinds) | i32 status | bindSampler (https://developer.mozilla.org/en-US/docs/Web/API/WebGL2RenderingContext/bindSampler) | HBR-004 |
| `gl_delete_sampler` | inst, gl, sampler | i32 status | deleteSampler (https://developer.mozilla.org/en-US/docs/Web/API/WebGL2RenderingContext/deleteSampler) | HBR-004 |

### HBR-005 Raster state

Needed by: HRN-058, HRN-098, HRN-186, HTD-014, HTD-018, HTD-025..HTD-026, HTD-058, HTD-064, HTD-077..HTD-078, HTD-080, HTD-082, HTD-135, HUI-016, HUI-029, HUI-225..HUI-226, HUI-229, HUI-231..HUI-232, HUI-238.

| Canonical name | Arguments (arena layout) | Return | Web API | Needed by |
| --- | --- | --- | --- | --- |
| `gl_cull_face` | inst, gl, mode | i32 status | cullFace (https://developer.mozilla.org/en-US/docs/Web/API/WebGLRenderingContext/cullFace) | HBR-005 |
| `gl_front_face` | inst, gl, mode | i32 status | frontFace (https://developer.mozilla.org/en-US/docs/Web/API/WebGLRenderingContext/frontFace) | HBR-005 |
| `gl_polygon_offset` | inst, gl, factor: f32, units: f32 | i32 status | polygonOffset (https://developer.mozilla.org/en-US/docs/Web/API/WebGLRenderingContext/polygonOffset) | HBR-005 |
| `gl_color_mask` | inst, gl, r, g, b, a (0 or 1) | i32 status | colorMask (https://developer.mozilla.org/en-US/docs/Web/API/WebGLRenderingContext/colorMask) | HBR-005 |
| `gl_blend_func_separate` | inst, gl, src_rgb, dst_rgb, src_alpha, dst_alpha | i32 status | blendFuncSeparate (https://developer.mozilla.org/en-US/docs/Web/API/WebGLRenderingContext/blendFuncSeparate) | HBR-005 |
| `gl_blend_equation_separate` | inst, gl, mode_rgb, mode_alpha | i32 status | blendEquationSeparate (https://developer.mozilla.org/en-US/docs/Web/API/WebGLRenderingContext/blendEquationSeparate) | HBR-005 |
| `gl_blend_color` | inst, gl, r, g, b, a: f32 | i32 status | blendColor (https://developer.mozilla.org/en-US/docs/Web/API/WebGLRenderingContext/blendColor) | HBR-005 |
| `gl_stencil_func` | inst, gl, func, ref, mask | i32 status | stencilFunc (https://developer.mozilla.org/en-US/docs/Web/API/WebGLRenderingContext/stencilFunc) | HBR-005 |
| `gl_stencil_op` | inst, gl, fail, zfail, zpass | i32 status | stencilOp (https://developer.mozilla.org/en-US/docs/Web/API/WebGLRenderingContext/stencilOp) | HBR-005 |
| `gl_stencil_mask` | inst, gl, mask | i32 status | stencilMask (https://developer.mozilla.org/en-US/docs/Web/API/WebGLRenderingContext/stencilMask) | HBR-005 |
| `gl_scissor` | inst, gl, x, y, width, height | i32 status | scissor (https://developer.mozilla.org/en-US/docs/Web/API/WebGLRenderingContext/scissor) | HBR-005 |
| `gl_clear_depth` | inst, gl, depth: f32 | i32 status | clearDepth (https://developer.mozilla.org/en-US/docs/Web/API/WebGLRenderingContext/clearDepth) | HBR-005 |

### HBR-006 3D and array textures

Needed by: HRN-081, HRN-083, HRN-194, HTD-025, HTD-037, HTD-039, HTD-041, HTD-045, HTD-053, HTD-065, HTD-072, HTD-074, HTD-089, HUI-036..HUI-037.

| Canonical name | Arguments (arena layout) | Return | Web API | Needed by |
| --- | --- | --- | --- | --- |
| `gl_tex_image_3d_arena` | inst, gl, target, level, internal_format, width, height, depth, format, type, pixels arena (off, len; len 0 allocates) | i32 status | texImage3D (https://developer.mozilla.org/en-US/docs/Web/API/WebGL2RenderingContext/texImage3D) | HBR-006 |
| `gl_tex_sub_image_3d_arena` | inst, gl, target, level, x, y, z, width, height, depth, format, type, pixels arena (off, len) | i32 status | texSubImage3D (https://developer.mozilla.org/en-US/docs/Web/API/WebGL2RenderingContext/texSubImage3D) | HBR-006 |
| `gl_tex_storage_3d` | inst, gl, target, levels, internal_format, width, height, depth | i32 status | texStorage3D (https://developer.mozilla.org/en-US/docs/Web/API/WebGL2RenderingContext/texStorage3D) | HBR-006 |
| `gl_framebuffer_texture_layer` | inst, gl, target, attachment, texture, level, layer | i32 status | framebufferTextureLayer (https://developer.mozilla.org/en-US/docs/Web/API/WebGL2RenderingContext/framebufferTextureLayer) | HBR-006 |

### HBR-007 Texture storage and mipmaps

Needed by: HRN-188, HRN-200, HRN-203, HTD-034..HTD-037, HTD-040, HTD-046, HTD-093, HTD-135..HTD-136.

| Canonical name | Arguments (arena layout) | Return | Web API | Needed by |
| --- | --- | --- | --- | --- |
| `gl_tex_storage_2d` | inst, gl, target, levels, internal_format, width, height | i32 status | texStorage2D (https://developer.mozilla.org/en-US/docs/Web/API/WebGL2RenderingContext/texStorage2D) | HBR-007 |
| `gl_generate_mipmap` | inst, gl, target | i32 status | generateMipmap (https://developer.mozilla.org/en-US/docs/Web/API/WebGLRenderingContext/generateMipmap) | HBR-007 |
| `gl_tex_parameter_f` | inst, gl, target, pname, value: f32 | i32 status | texParameterf (https://developer.mozilla.org/en-US/docs/Web/API/WebGLRenderingContext/texParameter) | HBR-007 |
| `gl_copy_tex_sub_image_2d` | inst, gl, target, level, x_offset, y_offset, x, y, width, height | i32 status | copyTexSubImage2D (https://developer.mozilla.org/en-US/docs/Web/API/WebGLRenderingContext/copyTexSubImage2D) | HBR-007 |

### HBR-008 Pixel and buffer readback with fences

Needed by: HRN-089, HRN-129, HXT-117..HXT-118, HXT-125.

| Canonical name | Arguments (arena layout) | Return | Web API | Needed by |
| --- | --- | --- | --- | --- |
| `gl_read_pixels_arena` | inst, gl, x, y, width, height, format, type, destination arena (off, len) | i32 status; -1 when len is smaller than the pixel bytes | readPixels (https://developer.mozilla.org/en-US/docs/Web/API/WebGLRenderingContext/readPixels) | HBR-008 |
| `gl_get_buffer_sub_data_arena` | inst, gl, target, src_offset, destination arena (off, len) | i32 status | getBufferSubData (https://developer.mozilla.org/en-US/docs/Web/API/WebGL2RenderingContext/getBufferSubData) | HBR-008 |
| `gl_fence_sync` | inst, gl | sync handle; 0 on failure | fenceSync (https://developer.mozilla.org/en-US/docs/Web/API/WebGL2RenderingContext/fenceSync) | HBR-008 |
| `gl_client_wait_sync` | inst, gl, sync, flags, timeout_ns (0 polls) | i32 WebGL2 wait status (ALREADY_SIGNALED, TIMEOUT_EXPIRED, CONDITION_SATISFIED, WAIT_FAILED) | clientWaitSync (https://developer.mozilla.org/en-US/docs/Web/API/WebGL2RenderingContext/clientWaitSync) | HBR-008 |
| `gl_delete_sync` | inst, gl, sync | i32 status | deleteSync (https://developer.mozilla.org/en-US/docs/Web/API/WebGL2RenderingContext/deleteSync) | HBR-008 |

### HBR-009 Capability probes and polygon mode

Needed by: HRN-006, HRN-019, HTD-079, HUI-034.

| Canonical name | Arguments (arena layout) | Return | Web API | Needed by |
| --- | --- | --- | --- | --- |
| `gl_get_parameter_arena` | inst, gl, pname, destination arena (off, len): i32, f32 or utf8 by pname | i32 bytes written; -1 for an unsupported pname | getParameter (with WEBGL_debug_renderer_info for UNMASKED_VENDOR_WEBGL and UNMASKED_RENDERER_WEBGL) (https://developer.mozilla.org/en-US/docs/Web/API/WebGLRenderingContext/getParameter) | HBR-009 |
| `gl_polygon_mode_webgl` | inst, gl, face, mode | i32 status; -1 when WEBGL_polygon_mode is absent | WEBGL_polygon_mode polygonModeWEBGL (https://registry.khronos.org/webgl/extensions/WEBGL_polygon_mode/) | HBR-009 |

### HBR-010 Compressed textures

Needed by: HTD-009, HTD-034, HTD-052..HTD-053, HTD-126.

| Canonical name | Arguments (arena layout) | Return | Web API | Needed by |
| --- | --- | --- | --- | --- |
| `gl_compressed_tex_image_2d_arena` | inst, gl, target, level, internal_format, width, height, data arena (off, len) | i32 status | compressedTexImage2D (https://developer.mozilla.org/en-US/docs/Web/API/WebGLRenderingContext/compressedTexImage2D) | HBR-010 |
| `gl_compressed_tex_image_3d_arena` | inst, gl, target, level, internal_format, width, height, depth, data arena (off, len) | i32 status | compressedTexImage3D (https://developer.mozilla.org/en-US/docs/Web/API/WebGL2RenderingContext/compressedTexImage3D) | HBR-010 |

### HBR-011 Multisampled renderbuffers

Needed by: HRN-116, HTD-101, HTD-128, HTD-145, HXT-161.

| Canonical name | Arguments (arena layout) | Return | Web API | Needed by |
| --- | --- | --- | --- | --- |
| `gl_create_renderbuffer` | inst, gl | handle; 0 on failure | createRenderbuffer (https://developer.mozilla.org/en-US/docs/Web/API/WebGLRenderingContext/createRenderbuffer) | HBR-011 |
| `gl_bind_renderbuffer` | inst, gl, target, renderbuffer | i32 status | bindRenderbuffer (https://developer.mozilla.org/en-US/docs/Web/API/WebGLRenderingContext/bindRenderbuffer) | HBR-011 |
| `gl_renderbuffer_storage_multisample` | inst, gl, target, samples, internal_format, width, height | i32 status | renderbufferStorageMultisample (https://developer.mozilla.org/en-US/docs/Web/API/WebGL2RenderingContext/renderbufferStorageMultisample) | HBR-011 |
| `gl_framebuffer_renderbuffer` | inst, gl, target, attachment, renderbuffer_target, renderbuffer | i32 status | framebufferRenderbuffer (https://developer.mozilla.org/en-US/docs/Web/API/WebGLRenderingContext/framebufferRenderbuffer) | HBR-011 |
| `gl_delete_renderbuffer` | inst, gl, renderbuffer | i32 status | deleteRenderbuffer (https://developer.mozilla.org/en-US/docs/Web/API/WebGLRenderingContext/deleteRenderbuffer) | HBR-011 |

### HBR-012 GPU timer queries

Needed by: HRN-076.

| Canonical name | Arguments (arena layout) | Return | Web API | Needed by |
| --- | --- | --- | --- | --- |
| `gl_create_query` | inst, gl | handle; 0 on failure | createQuery (https://developer.mozilla.org/en-US/docs/Web/API/WebGL2RenderingContext/createQuery) | HBR-012 |
| `gl_begin_query` | inst, gl, target (TIME_ELAPSED_EXT), query | i32 status | beginQuery (https://developer.mozilla.org/en-US/docs/Web/API/WebGL2RenderingContext/beginQuery) | HBR-012 |
| `gl_end_query` | inst, gl, target | i32 status | endQuery (https://developer.mozilla.org/en-US/docs/Web/API/WebGL2RenderingContext/endQuery) | HBR-012 |
| `gl_query_counter` | inst, gl, query, target (TIMESTAMP_EXT) | i32 status; -1 without the extension | EXT_disjoint_timer_query_webgl2 queryCounterEXT (https://registry.khronos.org/webgl/extensions/EXT_disjoint_timer_query_webgl2/) | HBR-012 |
| `gl_get_query_result_arena` | inst, gl, query, destination arena (off, len 16): u32 available, u32 disjoint, f64 nanoseconds | i32 status | getQueryParameter and getParameter(GPU_DISJOINT_EXT) (https://developer.mozilla.org/en-US/docs/Web/API/WebGL2RenderingContext/getQueryParameter) | HBR-012 |
| `gl_delete_query` | inst, gl, query | i32 status | deleteQuery (https://developer.mozilla.org/en-US/docs/Web/API/WebGL2RenderingContext/deleteQuery) | HBR-012 |

### HBR-013 Shader and program diagnostics

Needed by: HRN-058..HRN-059.

| Canonical name | Arguments (arena layout) | Return | Web API | Needed by |
| --- | --- | --- | --- | --- |
| `gl_get_shader_parameter` | inst, gl, shader, pname | i32 value; -1 on a dead handle | getShaderParameter (https://developer.mozilla.org/en-US/docs/Web/API/WebGLRenderingContext/getShaderParameter) | HBR-013 |
| `gl_get_program_parameter` | inst, gl, program, pname | i32 value | getProgramParameter (https://developer.mozilla.org/en-US/docs/Web/API/WebGLRenderingContext/getProgramParameter) | HBR-013 |
| `gl_get_shader_info_log_arena` | inst, gl, shader, destination arena (off, len) | i32 UTF-8 bytes needed; bytes beyond len are not written | getShaderInfoLog (https://developer.mozilla.org/en-US/docs/Web/API/WebGLRenderingContext/getShaderInfoLog) | HBR-013 |
| `gl_get_program_info_log_arena` | inst, gl, program, destination arena (off, len) | i32 UTF-8 bytes needed | getProgramInfoLog (https://developer.mozilla.org/en-US/docs/Web/API/WebGLRenderingContext/getProgramInfoLog) | HBR-013 |

### HBR-014 Wheel input

Needed by: HFD-142..HFD-143, HUI-411, HUI-428, HXT-135, HXT-144.

| Canonical name | Arguments (arena layout) | Return | Web API | Needed by |
| --- | --- | --- | --- | --- |
| `canvas_add_wheel_listener` | inst, canvas, callback(delta_x: f64, delta_y: f64, delta_mode: i32, trusted: i32) | listener id; 0 on failure; removed by canvas_remove_listener | wheel event, WheelEvent deltaX, deltaY, deltaMode (https://developer.mozilla.org/en-US/docs/Web/API/Element/wheel_event) | HBR-014 |

### HBR-015 Window focus

Needed by: HFD-140, HRN-165, HRN-181.

| Canonical name | Arguments (arena layout) | Return | Web API | Needed by |
| --- | --- | --- | --- | --- |
| `window_add_focus_listener` | inst, callback(focused: i32) | listener id; 0 on failure; removed by canvas_remove_listener | Window focus and blur events (https://developer.mozilla.org/en-US/docs/Web/API/Window/focus_event) | HBR-015 |

### HBR-016 Fullscreen

Needed by: HRN-178.

| Canonical name | Arguments (arena layout) | Return | Web API | Needed by |
| --- | --- | --- | --- | --- |
| `canvas_request_fullscreen` | inst, canvas, callback(status: i32) | i32 0 when the request started; -1 without the Fullscreen API | Element.requestFullscreen (https://developer.mozilla.org/en-US/docs/Web/API/Element/requestFullscreen) | HBR-016 |
| `document_exit_fullscreen` | inst | i32 status | Document.exitFullscreen (https://developer.mozilla.org/en-US/docs/Web/API/Document/exitFullscreen) | HBR-016 |
| `fullscreen_active` | inst, canvas | i32 1 when document.fullscreenElement is the canvas | Document.fullscreenElement (https://developer.mozilla.org/en-US/docs/Web/API/Document/fullscreenElement) | HBR-016 |

### HBR-017 Monotonic and wall clocks

Needed by: HEA-207..HEA-209, HEB-238, HEB-252, HUI-426, HXT-117..HXT-118, HXT-148..HXT-150.

| Canonical name | Arguments (arena layout) | Return | Web API | Needed by |
| --- | --- | --- | --- | --- |
| `perf_now` | inst | f64 milliseconds from performance.now | Performance.now (https://developer.mozilla.org/en-US/docs/Web/API/Performance/now) | HBR-017 |
| `date_now_ms` | inst | f64 milliseconds since the Unix epoch from Date.now | Date.now (https://developer.mozilla.org/en-US/docs/Web/JavaScript/Reference/Global_Objects/Date/now) | HBR-017 |

### HBR-018 Host timer

Needed by: HEB-279, HRN-175.

| Canonical name | Arguments (arena layout) | Return | Web API | Needed by |
| --- | --- | --- | --- | --- |
| `timer_set_timeout` | inst, delay_ms: i32, callback() | timer id; 0 on failure | setTimeout (https://developer.mozilla.org/en-US/docs/Web/API/Window/setTimeout) | HBR-018 |
| `timer_clear_timeout` | inst, timer id | i32 status | clearTimeout (https://developer.mozilla.org/en-US/docs/Web/API/Window/clearTimeout) | HBR-018 |

### HBR-019 Console sink

Needed by: HEB-088, HEB-130, HEB-215, HEB-218, HFD-164..HFD-166.

| Canonical name | Arguments (arena layout) | Return | Web API | Needed by |
| --- | --- | --- | --- | --- |
| `console_log_arena` | inst, level (0 error, 1 warn, 2 info, 3 debug), message: utf8 arena (off, len) | i32 status; -1 for an unknown level | console.error, console.warn, console.info, console.debug (https://developer.mozilla.org/en-US/docs/Web/API/console) | HBR-019 |

### HBR-020 Network fetch

Needed by: HAS-046..HAS-047, HAS-052, HTD-102, HTD-111.

| Canonical name | Arguments (arena layout) | Return | Web API | Needed by |
| --- | --- | --- | --- | --- |
| `fetch_start_arena` | inst, url: utf8 arena, method, callback(request: i32, status: i32, length: i32) | request id; 0 on failure | fetch with an AbortController signal (https://developer.mozilla.org/en-US/docs/Web/API/Window/fetch) | HBR-020 |
| `fetch_read_into_arena` | inst, request, src_offset, destination arena (off, len) | i32 bytes copied; -1 for an unknown request | Response.arrayBuffer (https://developer.mozilla.org/en-US/docs/Web/API/Response/arrayBuffer) | HBR-020 |
| `fetch_abort` | inst, request | i32 status | AbortController.abort (https://developer.mozilla.org/en-US/docs/Web/API/AbortController/abort) | HBR-020 |
| `fetch_release` | inst, request | i32 status | release of the buffered body (https://developer.mozilla.org/en-US/docs/Web/API/Response) | HBR-020 |

### HBR-021 Local storage

Needed by: HRF-204, HRF-218..HRF-219.

| Canonical name | Arguments (arena layout) | Return | Web API | Needed by |
| --- | --- | --- | --- | --- |
| `local_storage_get_arena` | inst, key: utf8 arena, destination arena (off, len) | i32 UTF-8 bytes needed; -1 when the key is absent; -2 when storage is unavailable | Storage.getItem on window.localStorage (https://developer.mozilla.org/en-US/docs/Web/API/Window/localStorage) | HBR-021 |
| `local_storage_set_arena` | inst, key: utf8 arena, value: utf8 arena | i32 status; -2 on QuotaExceededError | Storage.setItem (https://developer.mozilla.org/en-US/docs/Web/API/Storage/setItem) | HBR-021 |
| `local_storage_remove_arena` | inst, key: utf8 arena | i32 status | Storage.removeItem (https://developer.mozilla.org/en-US/docs/Web/API/Storage/removeItem) | HBR-021 |

### HBR-022 Clipboard text

Needed by: HAS-142, HUI-083, HUI-312.

| Canonical name | Arguments (arena layout) | Return | Web API | Needed by |
| --- | --- | --- | --- | --- |
| `clipboard_write_text_arena` | inst, text: utf8 arena, callback(status: i32) | i32 0 when the write started | Clipboard.writeText (https://developer.mozilla.org/en-US/docs/Web/API/Clipboard/writeText) | HBR-022 |
| `clipboard_read_text_start` | inst | read id; 0 without navigator.clipboard | Clipboard.readText (https://developer.mozilla.org/en-US/docs/Web/API/Clipboard/readText) | HBR-022 |
| `clipboard_read_text_poll_arena` | inst, read id, destination arena (off, len) | i32 UTF-8 bytes needed; -1 while pending; -2 on rejection | settled readText promise (https://developer.mozilla.org/en-US/docs/Web/API/Clipboard/readText) | HBR-022 |

### HBR-023 Crypto random bytes

Needed by: HRF-129, HRF-144.

| Canonical name | Arguments (arena layout) | Return | Web API | Needed by |
| --- | --- | --- | --- | --- |
| `crypto_get_random_values_arena` | inst, destination arena (off, len) | i32 status; -1 when len exceeds 65536 | Crypto.getRandomValues (https://developer.mozilla.org/en-US/docs/Web/API/Crypto/getRandomValues) | HBR-023 |

### HBR-024 PCM audio playback

Needed by: HAS-148, HAS-152, HAS-156..HAS-157.

| Canonical name | Arguments (arena layout) | Return | Web API | Needed by |
| --- | --- | --- | --- | --- |
| `audio_buffer_from_pcm_arena` | inst, audio_ctx, channels, frames, sample_rate, samples: planar f32 arena (off, len = 4 * channels * frames) | AudioBuffer handle; 0 on failure; played with the ABI v3 buffer source ops | BaseAudioContext.createBuffer and AudioBuffer.copyToChannel (https://developer.mozilla.org/en-US/docs/Web/API/BaseAudioContext/createBuffer) | HBR-024 |

### HBR-025 Gamepad polling

Needed by: HFD-148, HFD-155.

| Canonical name | Arguments (arena layout) | Return | Web API | Needed by |
| --- | --- | --- | --- | --- |
| `gamepad_poll_arena` | inst, destination arena (off, len) | i32 bytes written: per gamepad u32 index, u32 connected, u32 id length, id UTF-8, u32 button count, f32 values, u32 axis count, f32 values | Navigator.getGamepads (https://developer.mozilla.org/en-US/docs/Web/API/Navigator/getGamepads) | HBR-025 |
| `gamepad_add_connection_listener` | inst, callback(index: i32, connected: i32) | listener id | gamepadconnected and gamepaddisconnected events (https://developer.mozilla.org/en-US/docs/Web/API/Window/gamepadconnected_event) | HBR-025 |

### HBR-026 Cursor image

Needed by: HRN-171, HRN-183, HUI-344, HUI-354, HUI-357..HUI-360, HUI-365, HUI-367, HUI-432.

| Canonical name | Arguments (arena layout) | Return | Web API | Needed by |
| --- | --- | --- | --- | --- |
| `canvas_set_cursor_arena` | inst, canvas, css: utf8 arena (a CSS cursor keyword, or url(data:image/png;base64,...) x y, fallback) | i32 status | CSS cursor property on the canvas style (https://developer.mozilla.org/en-US/docs/Web/CSS/cursor) | HBR-026 |

### HBR-027 Download blob

Needed by: HRN-130, HXT-117, HXT-125.

| Canonical name | Arguments (arena layout) | Return | Web API | Needed by |
| --- | --- | --- | --- | --- |
| `host_download_arena` | inst, file_name: utf8 arena, mime: utf8 arena, bytes arena (off, len) | i32 status | Blob, URL.createObjectURL and an anchor element with a download attribute (https://developer.mozilla.org/en-US/docs/Web/API/URL/createObjectURL_static) | HBR-027 |

### HBR-028 Pointer identity and pressure

Needed by: HFD-144..HFD-145, HUI-412..HUI-413.

| Canonical name | Arguments (arena layout) | Return | Web API | Needed by |
| --- | --- | --- | --- | --- |
| `canvas_add_pointer_detail_listener` | inst, canvas, event code (0 down, 1 up, 2 move, 3 cancel), callback(pointer_id: i32, pointer_type: i32 (0 mouse, 1 pen, 2 touch), button: i32, x: f64, y: f64, pressure: f64, trusted: i32) | listener id; removed by canvas_remove_listener | PointerEvent pointerId, pointerType and pressure (https://developer.mozilla.org/en-US/docs/Web/API/PointerEvent) | HBR-028 |

### HBR-029 IME composition

Needed by: HRN-165, HUI-088, HUI-091, HUI-319..HUI-320, HUI-365, HUI-395.

| Canonical name | Arguments (arena layout) | Return | Web API | Needed by |
| --- | --- | --- | --- | --- |
| `ime_attach_input` | inst, canvas | handle of a hidden focused input element; 0 on failure | HTMLInputElement focus (https://developer.mozilla.org/en-US/docs/Web/API/HTMLElement/focus) | HBR-029 |
| `ime_set_cursor_area` | inst, input, x, y, width, height (CSS pixels) | i32 status | positions the hidden input (https://developer.mozilla.org/en-US/docs/Web/API/CSSStyleDeclaration) | HBR-029 |
| `ime_add_composition_listener` | inst, input, callback(kind: i32 (0 start, 1 update, 2 end), data: utf8 arena (off, len)) | listener id | compositionstart, compositionupdate and compositionend events (https://developer.mozilla.org/en-US/docs/Web/API/CompositionEvent) | HBR-029 |

### HBR-030 Accessibility mirror

Needed by: HRN-184, HUI-157, HUI-159..HUI-160, HUI-206..HUI-208, HUI-282, HUI-359, HUI-367..HUI-368, HUI-443..HUI-444.

| Canonical name | Arguments (arena layout) | Return | Web API | Needed by |
| --- | --- | --- | --- | --- |
| `a11y_tree_update_arena` | inst, canvas, update arena (off, len): per node u64 id, u32 role, label UTF-8, u32 flags (disabled, toggled, selected), f32 bounds, child ids | i32 status | DOM elements with ARIA role and state attributes (https://www.w3.org/TR/wai-aria-1.2/) | HBR-030 |
| `a11y_add_action_listener` | inst, canvas, callback(node id: i64, action: i32) | listener id | click and focus events on the mirror elements (https://developer.mozilla.org/en-US/docs/Web/API/Element/click_event) | HBR-030 |

### HBR-031 Local font access

Needed by: HUI-064..HUI-065.

| Canonical name | Arguments (arena layout) | Return | Web API | Needed by |
| --- | --- | --- | --- | --- |
| `local_fonts_query_start` | inst, callback(status: i32, count: i32) | query id; 0 without window.queryLocalFonts | Window.queryLocalFonts (https://developer.mozilla.org/en-US/docs/Web/API/Window/queryLocalFonts) | HBR-031 |
| `local_font_read_arena` | inst, query, index, destination arena (off, len) | i32 bytes needed; family and style UTF-8 then font bytes from FontData.blob | FontData.blob (https://developer.mozilla.org/en-US/docs/Web/API/FontData/blob) | HBR-031 |

### HBR-032 Navigator information

Needed by: HEB-216, HEB-265, HUI-312..HUI-313.

| Canonical name | Arguments (arena layout) | Return | Web API | Needed by |
| --- | --- | --- | --- | --- |
| `navigator_platform_arena` | inst, destination arena (off, len) | i32 UTF-8 bytes needed | Navigator.platform (userAgentData.platform when present) (https://developer.mozilla.org/en-US/docs/Web/API/Navigator/platform) | HBR-032 |
| `navigator_language_arena` | inst, destination arena (off, len) | i32 UTF-8 bytes needed | Navigator.language (https://developer.mozilla.org/en-US/docs/Web/API/Navigator/language) | HBR-032 |
| `navigator_hardware_concurrency` | inst | i32 logical processors; 1 when unknown | Navigator.hardwareConcurrency (https://developer.mozilla.org/en-US/docs/Web/API/Navigator/hardwareConcurrency) | HBR-032 |

### HBR-033 Error stack capture

Needed by: HEB-272..HEB-273, HEB-275.

| Canonical name | Arguments (arena layout) | Return | Web API | Needed by |
| --- | --- | --- | --- | --- |
| `error_stack_arena` | inst, destination arena (off, len) | i32 UTF-8 bytes needed; 0 when the stack is absent | Error.prototype.stack (https://developer.mozilla.org/en-US/docs/Web/JavaScript/Reference/Global_Objects/Error/stack) | HBR-033 |

### HBR-034 Document title

Needed by: HRN-157, HRN-177..HRN-178.

| Canonical name | Arguments (arena layout) | Return | Web API | Needed by |
| --- | --- | --- | --- | --- |
| `document_set_title_arena` | inst, title: utf8 arena | i32 status | Document.title (https://developer.mozilla.org/en-US/docs/Web/API/Document/title) | HBR-034 |

### HBR-035 Display metrics and resize

Needed by: HRN-160, HRN-165, HRN-179.

| Canonical name | Arguments (arena layout) | Return | Web API | Needed by |
| --- | --- | --- | --- | --- |
| `window_device_pixel_ratio` | inst | f64 window.devicePixelRatio | Window.devicePixelRatio (https://developer.mozilla.org/en-US/docs/Web/API/Window/devicePixelRatio) | HBR-035 |
| `canvas_add_metrics_listener` | inst, canvas, callback(css_width: f64, css_height: f64, device_pixel_ratio: f64) | listener id | ResizeObserver on the canvas and a matchMedia resolution query (https://developer.mozilla.org/en-US/docs/Web/API/ResizeObserver) | HBR-035 |

### HBR-036 Screen details

Needed by: HRN-169, HRN-182.

| Canonical name | Arguments (arena layout) | Return | Web API | Needed by |
| --- | --- | --- | --- | --- |
| `screen_details_arena` | inst, destination arena (off, len) | i32 bytes written: per screen f64 width, height, avail_width, avail_height, device_pixel_ratio, u32 primary | window.screen, and getScreenDetails where the Window Management API is granted (https://developer.mozilla.org/en-US/docs/Web/API/Window_Management_API) | HBR-036 |

### HBR-037 Page visibility

Needed by: HRN-166.

| Canonical name | Arguments (arena layout) | Return | Web API | Needed by |
| --- | --- | --- | --- | --- |
| `document_add_visibility_listener` | inst, callback(visible: i32) | listener id | visibilitychange event and Document.visibilityState (https://developer.mozilla.org/en-US/docs/Web/API/Document/visibilitychange_event) | HBR-037 |

### HBR-038 File drag and drop

Needed by: HRN-165.

| Canonical name | Arguments (arena layout) | Return | Web API | Needed by |
| --- | --- | --- | --- | --- |
| `canvas_add_drop_listener` | inst, canvas, callback(kind: i32 (0 hover, 1 drop, 2 cancel), file count: i32) | listener id; the listener calls preventDefault on dragover | dragover, drop and dragleave events (https://developer.mozilla.org/en-US/docs/Web/API/HTML_Drag_and_Drop_API) | HBR-038 |
| `drop_file_read_arena` | inst, file index, destination arena (off, len) | i32 bytes needed: name UTF-8 then file bytes; -1 after the next drop | DataTransfer.files and Blob.arrayBuffer (https://developer.mozilla.org/en-US/docs/Web/API/DataTransfer/files) | HBR-038 |

## Merged duplicates

One canonical name per op; the names the Hearth design tables proposed are listed here.

| Canonical | Names in hearth-*/design.md |
| --- | --- |
| `perf_now` | `perf_now` (hearth-ecs-data, hearth-ecs-exec), `host_monotonic_now_ns` (hearth-tooling BG-07), "add a performance_now op" (hearth-2d-ui-text) |
| `date_now_ms` | `host_wall_clock_ms` (hearth-tooling BG-07) |
| `console_log_arena` | `console_log` (hearth-ecs-exec), `console_log_arena` (hearth-foundations), tracing-wasm console sink (hearth-foundations) |
| `timer_set_timeout`, `timer_clear_timeout` | `timer_set_timeout`, `timer_clear_timeout` (hearth-ecs-exec), `host-timer` (hearth-render-core) |
| `gl_draw_buffers_arena` | `gl_draw_buffers_arena` (hearth-3d BG-02), `gl_draw_buffers` (hearth-render-core) |
| `gl_invalidate_framebuffer_arena` | `gl_invalidate_framebuffer` (hearth-render-core) |
| `gl_clear_buffer_fv_arena`, `gl_clear_buffer_iv_arena`, `gl_clear_buffer_uiv_arena` | `gl_clear_depth` clearBuffer part and `integer-render-targets` (hearth-render-core) |
| `gl_tex_image_3d_arena`, `gl_tex_sub_image_3d_arena` | `gl_tex_image_3d` (hearth-render-core), texImage3D or texStorage3D (hearth-2d-ui-text) |
| `gl_tex_storage_2d` | `gl_tex_image_2d_depth` and `gl_tex_image_cube` allocation (hearth-render-core); uploads of depth formats and cube faces already pass through v3 `gl_tex_image_2d_arena` unchanged |
| `gl_get_parameter_arena` | `gl_get_parameter` (hearth-render-core) |
| `gl_get_shader_info_log_arena and the parameter ops` | `gl_get_shader_info_log` (hearth-render-core) |
| `gl_query_counter`, `gl_get_query_result_arena` | `gl_query_timestamp` (hearth-render-core), `gl_get_query_parameter` (hearth-3d BG-11) |
| `fetch_start_arena`, `fetch_read_into_arena`, `fetch_abort` | `fetch_into_arena`, `fetch_status`, `fetch_abort` (hearth-assets BG-01, hearth-3d BG-13) |
| `audio_buffer_from_pcm_arena` | `audio_buffer_from_pcm_arena` (hearth-assets BG-06); the alternative `audio_worklet_create` plus `audio_worklet_write_arena` is not chosen for the candidate |
| `canvas_set_cursor_arena` | `canvas-set-cursor` (hearth-render-core), `canvas_set_cursor` (hearth-2d-ui-text), the cursor part of `canvas2d-to-blob` |
| `host_download_arena` | `host_download_arena` (hearth-tooling BG-05), `download-blob` and the download part of `canvas2d-to-blob` (hearth-render-core) |
| `window_add_focus_listener` | `window_add_focus_listener` (hearth-foundations), `window-focus-listener` (hearth-render-core) |
| `canvas_request_fullscreen`, `document_exit_fullscreen`, `fullscreen_active` | `fullscreen-request` (hearth-render-core) |
| `canvas_add_pointer_detail_listener` | pointer identity and phases (hearth-2d-ui-text), pointercancel and pressure check (hearth-foundations) |
| `ime_attach_input`, `ime_set_cursor_area`, `ime_add_composition_listener` | `ime-composition-listener` (hearth-render-core), IME rows of hearth-2d-ui-text |
| `a11y_tree_update_arena`, `a11y_add_action_listener` | `dom-aria-mirror` (hearth-render-core), accessibility rows of hearth-2d-ui-text |
| `navigator_platform_arena`, `navigator_language_arena`, `navigator_hardware_concurrency` | `nav_platform` (hearth-2d-ui-text), host locale (hearth-2d-ui-text), `navigator_hardware_concurrency` (hearth-ecs-exec) |
| `error_stack_arena` | `error_stack` (hearth-ecs-exec) |
| `document_set_title_arena` | `document-set-title` (hearth-render-core) |
| `window_device_pixel_ratio`, `canvas_add_metrics_listener` | `window-device-pixel-ratio`, `window-resize-listener` (hearth-render-core) |
| `screen_details_arena` | `screen-details` (hearth-render-core) |
| `document_add_visibility_listener` | `page-visibility-listener` (hearth-render-core) |
| `canvas_add_drop_listener`, `drop_file_read_arena` | `drag-drop-listener` (hearth-render-core) |
| `local_fonts_query_start`, `local_font_read_arena` | queryLocalFonts op (hearth-2d-ui-text) |

## Gap map

`gap-map.tsv` maps each row of each "Bridge gap" table in `openspec/changes/hearth-*/design.md` (135 rows in 9 changes) to HBR ids or to a disposition with its reason. It also has 3 `mention:<id>` rows for requirement ids that a design.md names as a bridge gap outside those tables and that no table row covers (HUI-158, HUI-282, HFD-146). Map rows by kind (138 rows): hbr 102, v3-covered 1, canvas2d-dropped 3, host-free 4, webgpu-deferred 5, native-host 16, caller-owned 1, by-design-exception 1, no-dependency 2, exceeds-parity 1, bevy-parity-no-op 2.

| Disposition | Meaning |
| --- | --- |
| native-host | A MoonBit native host capability (C FFI); not a Jenevelle browser op |
| webgpu-deferred | Compute, storage buffers or binding arrays; WebGL2 has none and the WebGPU op family is deferred to its own change (ruling Q3) |
| canvas2d-dropped | A canvas 2D path; dropped by ruling Q4 |
| host-free | The chosen strategy runs in MoonBit and needs no op |
| v3-covered | An ABI v3 op already carries the capability |
| no-dependency | The row records that no requirement needs an op |
| bevy-parity-no-op | Bevy on wasm32 has no such capability either |
| by-design-exception | Covered by a parity exception of the owning change |
| exceeds-parity | An op would go beyond Bevy behaviour; needs an owner decision |
| caller-owned | The MoonBit caller controls the value through an existing v3 op |

Check: `node openspec/changes/hearth-bridge-ops/checks/gap_map_check.mjs openspec/changes/hearth-bridge-ops/gap-map.tsv .` parses the design tables itself, requires unique keys, equal cell counts, one map row per design row, every requirement id named in a "bridge gap" line outside the tables to appear in some map row of its change, known HBR and Hearth ids (also for every Needed by entry), each mapped Hearth id in the Needed by line of its HBR requirement, a reason on every disposition, at least one gap row per HBR id, and no op name shared with ABI v3.

## Out of scope

- WebGPU as a second browser backend (ruling Q3): compute dispatch, storage buffers, binding arrays.
- Native hosts: GPU, window, thread, channel, file watching, HTTP, audio device, clipboard, environment, encoders, Android.
- Canvas 2D (ruling Q4).
- Any edit of ABI v3, its manifest, glue or digest, and any edit of the hearth-* changes or jenevelle-wasm-gc-wiring beyond the ruling Q4 removal.

## Evidence ceiling

| Ids | Ceiling | Why |
| --- | --- | --- |
| HBR-001 .. HBR-038 | L0 | browser behaviour; evidence is a headless Chromium run of the candidate glue and its receipt |

Headless Chromium on WSL2 renders with SwiftShader only (docs/jenevelle-wasm-gc/WIRING-GAPS.md, "Headless browser"); WebGL extensions such as WEBGL_polygon_mode, EXT_disjoint_timer_query_webgl2 and compressed texture formats may be absent there, so those negative-control paths can run while the acceptance paths need a GPU browser.

## Findings

- F1: The brief asks that every bridge gap row map to an HBR id. 101 of 135 table rows (102 of 138 map rows) map to HBR ids; the other rows have a typed disposition (table above), because no browser op can serve a native host, a deferred WebGPU feature or a dropped canvas 2D path. Two dispositions pick one side of an "or" the frozen designs left open and need owner confirmation: hearth-assets BG-10 (MoonBit Basis Universal transcoder rather than `basis_transcode_arena`) and hearth-3d BG-14 (MoonBit image decode rather than `image_decode_arena`).
- F2: `gamepad_vibrate` (hearth-foundations) exceeds Bevy web parity; no requirement is written until the owner decides.
- F3: ABI v3 `arena_register` does not state or check an arena base alignment (`libs/jenevelle/codegen/abi_v3.mbt:620`); HEA-191 and HEA-200 rely on the MoonBit caller choosing a 16-byte aligned base.
- F4: The check script `scripts/verify-hearth-bridge-ops.mjs` named in every `check` argv does not exist; every acceptance check is NEEDS-RUN.
- F5: ABI v3 `canvas_add_key_listener` delivers `keyCode` and `repeat` only (`selune_wasm_gc_bridge_v3.mjs`), while hearth-foundations HFD-140 lists KeyboardEvent code, key and text as v3 ops; not a gap row, so not mapped here.
- F6: The frozen hearth-* design and proposal files still say "JWG-008 owner decision pending"; ruling Q4 settles it, and those files are not edited by this change.
- F7: WEBGL_polygon_mode (HBR-009) is not in any bridge gap row; it is added from the Q3 brief and serves HTD-079 and the wireframe exception EXC-HUI-001 (HUI-034).
- F8: The Web API URLs are cited, not fetched or pinned; their status was not checked in this pass.
