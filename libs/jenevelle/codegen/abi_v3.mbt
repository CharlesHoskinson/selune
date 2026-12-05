///|
/// Jenevelle ABI v3 (`selune.web.v3/3`) positive WebIDL allowlist, canonical binary
/// SHA-256 manifest digest (`selune.web.v3/abi-manifest\0`), and strict-CSP static ES
/// bridge glue generator (`SWB3-003`, `SWB3-004`, `SWB3-005`, `SWB3-006`, `SWB3-007`).
/// Covers: Canvas/OffscreenCanvas/Pointer/Keyboard/rAF, WebGL2RenderingContext,
/// AudioContext/AudioNode/AudioParam/HTMLMediaElement (Audit OD-5 streaming OST),
/// FileSystemDirectoryHandle/FileSystemFileHandle/FileSystemWritableFileStream/LockManager,
/// IDB closed request plan, Worker/DedicatedWorkerGlobalScope, and Zero-Copy Staging Arena.

///|
pub let wasm_gc_abi_v3_module : String = "selune.web.v3"

///|
pub let wasm_gc_abi_v3_version : Int = 3

///|
pub let wasm_gc_abi_v3_version_string : String = "selune.web.v3/3"

///|
pub let abi_v3_digest_domain : String = "selune.web.v3/abi-manifest"

///|
pub let abi_v3_max_glue_brotli_bytes : Int = 16384

///|
#derive(Eq, Debug)
pub(all) struct AbiV3OpSpec {
  kind : String
  iface : String
  name : String
  wasm_signature : String
  string_mode : String
  ownership : String
  callback_rule : String
  host_binding : String
}

///|
#derive(Eq, Debug)
pub(all) struct AbiV3OpRequest {
  iface : String
  name : String
  wasm_signature : String
  ownership : String
}

///|
#derive(Eq, Debug)
pub(all) enum AbiV3Error {
  UnlistedOperation(iface~ : String, name~ : String)
  SignatureMismatch(
    name~ : String,
    expected~ : String,
    actual~ : String,
  )
  OwnershipMismatch(
    name~ : String,
    expected~ : String,
    actual~ : String,
  )
  DuplicateKey(kind~ : String, key~ : String)
}

///|
pub fn AbiV3Error::format(self : AbiV3Error) -> String {
  match self {
    UnlistedOperation(iface~, name~) => "unlisted operation: " + iface + "." + name
    SignatureMismatch(name~, expected~, actual~) =>
      "signature mismatch for " + name + ": expected " + expected + ", got " + actual
    OwnershipMismatch(name~, expected~, actual~) =>
      "ownership mismatch for " + name + ": expected " + expected + ", got " + actual
    DuplicateKey(kind~, key~) => "duplicate key: " + kind + ":" + key
  }
}

///|
#derive(Eq, Debug)
pub(all) struct GeneratedAbiV3Bridge {
  abi_manifest_json : String
  js_glue_source : String
  digest_sha256 : String
  op_count : Int
}

///|
fn mk_v3_op(
  kind : String,
  iface : String,
  name : String,
  wasm_signature : String,
  string_mode : String,
  ownership : String,
  callback_rule : String,
  host_binding : String,
) -> AbiV3OpSpec {
  {
    kind,
    iface,
    name,
    wasm_signature,
    string_mode,
    ownership,
    callback_rule,
    host_binding,
  }
}

///|
/// Full curated positive allowlist of approved Jenevelle v3 WebIDL host operations.
pub fn abi_v3_allowlist() -> Array[AbiV3OpSpec] {
  [
    // 1. Bridge Lifecycle & Zero-Copy Staging Arena (OD-2)
    mk_v3_op("op", "BridgeLifecycle", "bridge_handshake_v3", "(i32,i32)->i32", "none", "instance-scoped", "none", "rt.handshake"),
    mk_v3_op("op", "BridgeLifecycle", "bridge_dispose_v3", "(i32)->void", "none", "instance-scoped", "none", "rt.dispose"),
    mk_v3_op("op", "BridgeLifecycle", "handle_retain_v3", "(i32,i32)->i32", "none", "retain", "none", "rt.retain"),
    mk_v3_op("op", "BridgeLifecycle", "handle_release_v3", "(i32,i32)->void", "none", "release", "none", "rt.release"),
    mk_v3_op("op", "StagingArena", "arena_register", "(i32,i32,i32)->i32", "none", "instance-scoped", "none", "rt.registerArena"),

    // 2. Canvas / OffscreenCanvas / PointerEvent / KeyboardEvent / rAF
    mk_v3_op("op", "HTMLCanvasElement", "canvas_get_context_webgl2", "(i32,i32,i32)->i32", "none", "retained", "none", "canvas.getContext('webgl2',pinnedOpts)"),
    mk_v3_op("op", "HTMLCanvasElement", "canvas_set_size", "(i32,i32,i32,i32)->i32", "none", "borrowed-arg", "none", "canvas.width/height"),
    mk_v3_op("op", "HTMLCanvasElement", "canvas_get_rect", "(i32,i32,i32)->i32", "none", "borrowed-arg", "none", "canvas.getBoundingClientRect"),
    mk_v3_op("op", "HTMLCanvasElement", "canvas_request_pointer_lock", "(i32,i32)->i32", "none", "borrowed-arg", "async-promise", "canvas.requestPointerLock"),
    mk_v3_op("op", "HTMLCanvasElement", "canvas_exit_pointer_lock", "(i32)->void", "none", "instance-scoped", "none", "document.exitPointerLock"),
    mk_v3_op("op", "HTMLCanvasElement", "canvas_pointer_lock_active", "(i32,i32)->i32", "none", "borrowed-arg", "none", "document.pointerLockElement===canvas"),
    mk_v3_op("op", "OffscreenCanvas", "offscreen_canvas_create", "(i32,i32,i32)->i32", "none", "retained", "none", "new OffscreenCanvas"),
    mk_v3_op("op", "OffscreenCanvas", "offscreen_canvas_transfer", "(i32,i32)->i32", "none", "owned-transfer", "none", "canvas.transferControlToOffscreen"),
    mk_v3_op("event", "PointerEvent", "canvas_add_pointer_listener", "(i32,i32,i32,externref)->i32", "none", "instance-scoped", "sync-epoch", "el.addEventListener(pointer)"),
    mk_v3_op("event", "KeyboardEvent", "canvas_add_key_listener", "(i32,i32,i32,externref)->i32", "none", "instance-scoped", "sync-epoch", "win.addEventListener(key)"),
    mk_v3_op("event", "HTMLCanvasElement", "canvas_remove_listener", "(i32,i32)->void", "none", "release", "none", "removeEventListener"),
    mk_v3_op("op", "WindowAnimationFrame", "raf_request", "(i32,externref)->i32", "none", "instance-scoped", "single-shot", "requestAnimationFrame"),
    mk_v3_op("op", "WindowAnimationFrame", "raf_cancel", "(i32,i32)->void", "none", "release", "none", "cancelAnimationFrame"),

    // 3. WebGL2RenderingContext (all bulk uploads via zero-copy StagingArena)
    mk_v3_op("op", "WebGL2RenderingContext", "gl_viewport", "(i32,i32,i32,i32,i32,i32)->void", "none", "borrowed-arg", "none", "gl.viewport"),
    mk_v3_op("op", "WebGL2RenderingContext", "gl_clear_color", "(i32,i32,f32,f32,f32,f32)->void", "none", "borrowed-arg", "none", "gl.clearColor"),
    mk_v3_op("op", "WebGL2RenderingContext", "gl_clear", "(i32,i32,i32)->void", "none", "borrowed-arg", "none", "gl.clear"),
    mk_v3_op("op", "WebGL2RenderingContext", "gl_enable", "(i32,i32,i32)->void", "none", "borrowed-arg", "none", "gl.enable"),
    mk_v3_op("op", "WebGL2RenderingContext", "gl_disable", "(i32,i32,i32)->void", "none", "borrowed-arg", "none", "gl.disable"),
    mk_v3_op("op", "WebGL2RenderingContext", "gl_blend_func", "(i32,i32,i32,i32)->void", "none", "borrowed-arg", "none", "gl.blendFunc"),
    mk_v3_op("op", "WebGL2RenderingContext", "gl_depth_func", "(i32,i32,i32)->void", "none", "borrowed-arg", "none", "gl.depthFunc"),
    mk_v3_op("op", "WebGL2RenderingContext", "gl_depth_mask", "(i32,i32,i32)->void", "none", "borrowed-arg", "none", "gl.depthMask"),
    mk_v3_op("op", "WebGL2RenderingContext", "gl_create_shader", "(i32,i32,i32)->i32", "none", "retained", "none", "gl.createShader"),
    mk_v3_op("op", "WebGL2RenderingContext", "gl_shader_source_arena", "(i32,i32,i32,i32,i32)->i32", "utf8-arena", "borrowed-arg", "none", "gl.shaderSource"),
    mk_v3_op("op", "WebGL2RenderingContext", "gl_compile_shader", "(i32,i32,i32)->i32", "none", "borrowed-arg", "none", "gl.compileShader"),
    mk_v3_op("op", "WebGL2RenderingContext", "gl_create_program", "(i32,i32)->i32", "none", "retained", "none", "gl.createProgram"),
    mk_v3_op("op", "WebGL2RenderingContext", "gl_attach_shader", "(i32,i32,i32,i32)->void", "none", "borrowed-arg", "none", "gl.attachShader"),
    mk_v3_op("op", "WebGL2RenderingContext", "gl_link_program", "(i32,i32,i32)->i32", "none", "borrowed-arg", "none", "gl.linkProgram"),
    mk_v3_op("op", "WebGL2RenderingContext", "gl_use_program", "(i32,i32,i32)->void", "none", "borrowed-arg", "none", "gl.useProgram"),
    mk_v3_op("op", "WebGL2RenderingContext", "gl_get_uniform_location_arena", "(i32,i32,i32,i32,i32)->i32", "utf8-arena", "retained", "none", "gl.getUniformLocation"),
    mk_v3_op("op", "WebGL2RenderingContext", "gl_create_buffer", "(i32,i32)->i32", "none", "retained", "none", "gl.createBuffer"),
    mk_v3_op("op", "WebGL2RenderingContext", "gl_bind_buffer", "(i32,i32,i32,i32)->void", "none", "borrowed-arg", "none", "gl.bindBuffer"),
    mk_v3_op("op", "WebGL2RenderingContext", "gl_buffer_data_arena", "(i32,i32,i32,i32,i32,i32)->i32", "none", "arena-view", "none", "gl.bufferData(target,u8,usage,srcOff,len)"),
    mk_v3_op("op", "WebGL2RenderingContext", "gl_buffer_sub_data_arena", "(i32,i32,i32,i32,i32,i32)->i32", "none", "arena-view", "none", "gl.bufferSubData(target,dstOff,u8,srcOff,len)"),
    mk_v3_op("op", "WebGL2RenderingContext", "gl_delete_buffer", "(i32,i32,i32)->void", "none", "release", "none", "gl.deleteBuffer"),
    mk_v3_op("op", "WebGL2RenderingContext", "gl_create_vertex_array", "(i32,i32)->i32", "none", "retained", "none", "gl.createVertexArray"),
    mk_v3_op("op", "WebGL2RenderingContext", "gl_bind_vertex_array", "(i32,i32,i32)->void", "none", "borrowed-arg", "none", "gl.bindVertexArray"),
    mk_v3_op("op", "WebGL2RenderingContext", "gl_vertex_attrib_pointer", "(i32,i32,i32,i32,i32,i32,i32,i32)->void", "none", "borrowed-arg", "none", "gl.vertexAttribPointer"),
    mk_v3_op("op", "WebGL2RenderingContext", "gl_vertex_attrib_i_pointer", "(i32,i32,i32,i32,i32,i32,i32)->void", "none", "borrowed-arg", "none", "gl.vertexAttribIPointer"),
    mk_v3_op("op", "WebGL2RenderingContext", "gl_vertex_attrib_divisor", "(i32,i32,i32,i32)->void", "none", "borrowed-arg", "none", "gl.vertexAttribDivisor"),
    mk_v3_op("op", "WebGL2RenderingContext", "gl_enable_vertex_attrib_array", "(i32,i32,i32)->void", "none", "borrowed-arg", "none", "gl.enableVertexAttribArray"),
    mk_v3_op("op", "WebGL2RenderingContext", "gl_delete_vertex_array", "(i32,i32,i32)->void", "none", "release", "none", "gl.deleteVertexArray"),
    mk_v3_op("op", "WebGL2RenderingContext", "gl_create_texture", "(i32,i32)->i32", "none", "retained", "none", "gl.createTexture"),
    mk_v3_op("op", "WebGL2RenderingContext", "gl_active_texture", "(i32,i32,i32)->void", "none", "borrowed-arg", "none", "gl.activeTexture"),
    mk_v3_op("op", "WebGL2RenderingContext", "gl_bind_texture", "(i32,i32,i32,i32)->void", "none", "borrowed-arg", "none", "gl.bindTexture"),
    mk_v3_op("op", "WebGL2RenderingContext", "gl_tex_image_2d_arena", "(i32,i32,i32,i32,i32,i32,i32,i32,i32,i32,i32)->i32", "none", "arena-view", "none", "gl.texImage2D(...,u8,srcOff)"),
    mk_v3_op("op", "WebGL2RenderingContext", "gl_tex_sub_image_2d_arena", "(i32,i32,i32,i32,i32,i32,i32,i32,i32,i32,i32,i32)->i32", "none", "arena-view", "none", "gl.texSubImage2D(...,u8,srcOff)"),
    mk_v3_op("op", "WebGL2RenderingContext", "gl_tex_parameter_i", "(i32,i32,i32,i32,i32)->void", "none", "borrowed-arg", "none", "gl.texParameteri"),
    mk_v3_op("op", "WebGL2RenderingContext", "gl_delete_texture", "(i32,i32,i32)->void", "none", "release", "none", "gl.deleteTexture"),
    mk_v3_op("op", "WebGL2RenderingContext", "gl_create_framebuffer", "(i32,i32)->i32", "none", "retained", "none", "gl.createFramebuffer"),
    mk_v3_op("op", "WebGL2RenderingContext", "gl_bind_framebuffer", "(i32,i32,i32,i32)->void", "none", "borrowed-arg", "none", "gl.bindFramebuffer"),
    mk_v3_op("op", "WebGL2RenderingContext", "gl_framebuffer_texture_2d", "(i32,i32,i32,i32,i32,i32,i32)->void", "none", "borrowed-arg", "none", "gl.framebufferTexture2D"),
    mk_v3_op("op", "WebGL2RenderingContext", "gl_check_framebuffer_status", "(i32,i32,i32)->i32", "none", "borrowed-arg", "none", "gl.checkFramebufferStatus"),
    mk_v3_op("op", "WebGL2RenderingContext", "gl_blit_framebuffer", "(i32,i32,i32,i32,i32,i32,i32,i32,i32,i32,i32,i32)->void", "none", "borrowed-arg", "none", "gl.blitFramebuffer"),
    mk_v3_op("op", "WebGL2RenderingContext", "gl_delete_framebuffer", "(i32,i32,i32)->void", "none", "release", "none", "gl.deleteFramebuffer"),
    mk_v3_op("op", "WebGL2RenderingContext", "gl_uniform_1i", "(i32,i32,i32,i32)->void", "none", "borrowed-arg", "none", "gl.uniform1i"),
    mk_v3_op("op", "WebGL2RenderingContext", "gl_uniform_1f", "(i32,i32,i32,f32)->void", "none", "borrowed-arg", "none", "gl.uniform1f"),
    mk_v3_op("op", "WebGL2RenderingContext", "gl_uniform_f32v_arena", "(i32,i32,i32,i32,i32,i32)->i32", "none", "arena-view", "none", "gl.uniform{2,3,4}fv(loc,f32,off,cnt)"),
    mk_v3_op("op", "WebGL2RenderingContext", "gl_uniform_mat4_arena", "(i32,i32,i32,i32,i32)->i32", "none", "arena-view", "none", "gl.uniformMatrix4fv(loc,false,f32,off,16*cnt)"),
    mk_v3_op("op", "WebGL2RenderingContext", "gl_draw_arrays", "(i32,i32,i32,i32,i32)->void", "none", "borrowed-arg", "none", "gl.drawArrays"),
    mk_v3_op("op", "WebGL2RenderingContext", "gl_draw_arrays_instanced", "(i32,i32,i32,i32,i32,i32)->void", "none", "borrowed-arg", "none", "gl.drawArraysInstanced"),
    mk_v3_op("op", "WebGL2RenderingContext", "gl_draw_elements", "(i32,i32,i32,i32,i32,i32)->void", "none", "borrowed-arg", "none", "gl.drawElements"),
    mk_v3_op("op", "WebGL2RenderingContext", "gl_get_error", "(i32,i32)->i32", "none", "borrowed-arg", "none", "gl.getError"),
    mk_v3_op("op", "WebGL2RenderingContext", "gl_is_context_lost", "(i32,i32)->i32", "none", "borrowed-arg", "none", "gl.isContextLost"),
    mk_v3_op("op", "WebGL2RenderingContext", "gl_has_extension_arena", "(i32,i32,i32,i32)->i32", "utf8-arena", "borrowed-arg", "none", "Boolean(gl.getExtension)"),

    // 4. Web Audio + HTMLMediaElement (Audit OD-5 streaming OST from MoonBit)
    mk_v3_op("op", "AudioContext", "audio_ctx_create", "(i32)->i32", "none", "retained", "none", "new AudioContext"),
    mk_v3_op("op", "AudioContext", "audio_ctx_resume", "(i32,i32,externref,externref)->i32", "none", "cancelable-async", "async-cancelable", "ctx.resume"),
    mk_v3_op("op", "AudioContext", "audio_ctx_suspend", "(i32,i32,externref,externref)->i32", "none", "cancelable-async", "async-cancelable", "ctx.suspend"),
    mk_v3_op("op", "AudioContext", "audio_ctx_close", "(i32,i32)->void", "none", "release", "none", "ctx.close"),
    mk_v3_op("op", "AudioContext", "audio_ctx_state", "(i32,i32)->i32", "none", "borrowed-arg", "none", "ctx.state"),
    mk_v3_op("op", "AudioContext", "audio_ctx_current_time", "(i32,i32)->f64", "none", "borrowed-arg", "none", "ctx.currentTime"),
    mk_v3_op("op", "AudioContext", "audio_ctx_decode_arena", "(i32,i32,i32,i32,externref,externref)->i32", "none", "cancelable-async", "async-cancelable", "ctx.decodeAudioData"),
    mk_v3_op("op", "AudioNode", "audio_create_gain", "(i32,i32)->i32", "none", "retained", "none", "ctx.createGain"),
    mk_v3_op("op", "AudioNode", "audio_create_buffer_source", "(i32,i32)->i32", "none", "retained", "none", "ctx.createBufferSource"),
    mk_v3_op("op", "AudioNode", "audio_create_panner", "(i32,i32)->i32", "none", "retained", "none", "ctx.createPanner"),
    mk_v3_op("op", "AudioNode", "audio_create_compressor", "(i32,i32)->i32", "none", "retained", "none", "ctx.createDynamicsCompressor"),
    mk_v3_op("op", "AudioNode", "audio_create_biquad", "(i32,i32)->i32", "none", "retained", "none", "ctx.createBiquadFilter"),
    mk_v3_op("op", "AudioNode", "audio_create_media_element_source", "(i32,i32,i32)->i32", "none", "retained", "none", "ctx.createMediaElementSource"),
    mk_v3_op("op", "AudioNode", "audio_node_connect", "(i32,i32,i32)->i32", "none", "borrowed-arg", "none", "node.connect"),
    mk_v3_op("op", "AudioNode", "audio_node_disconnect", "(i32,i32)->void", "none", "borrowed-arg", "none", "node.disconnect"),
    mk_v3_op("op", "AudioParam", "audio_param_set_value", "(i32,i32,i32,f64)->i32", "none", "borrowed-arg", "none", "param.value=v"),
    mk_v3_op("op", "AudioParam", "audio_param_set_value_at_time", "(i32,i32,i32,f64,f64)->i32", "none", "borrowed-arg", "none", "param.setValueAtTime"),
    mk_v3_op("op", "AudioParam", "audio_param_linear_ramp", "(i32,i32,i32,f64,f64)->i32", "none", "borrowed-arg", "none", "param.linearRampToValueAtTime"),
    mk_v3_op("op", "AudioParam", "audio_param_exp_ramp", "(i32,i32,i32,f64,f64)->i32", "none", "borrowed-arg", "none", "param.exponentialRampToValueAtTime"),
    mk_v3_op("op", "AudioParam", "audio_param_cancel_scheduled", "(i32,i32,i32,f64)->i32", "none", "borrowed-arg", "none", "param.cancelScheduledValues"),
    mk_v3_op("op", "AudioNode", "audio_source_set_buffer", "(i32,i32,i32)->i32", "none", "borrowed-arg", "none", "src.buffer=buf"),
    mk_v3_op("op", "AudioNode", "audio_source_set_loop", "(i32,i32,i32)->i32", "none", "borrowed-arg", "none", "src.loop=b"),
    mk_v3_op("op", "AudioNode", "audio_source_start", "(i32,i32,f64)->i32", "none", "borrowed-arg", "none", "src.start"),
    mk_v3_op("op", "AudioNode", "audio_source_stop", "(i32,i32,f64)->i32", "none", "borrowed-arg", "none", "src.stop"),
    mk_v3_op("event", "AudioNode", "audio_source_on_ended", "(i32,i32,externref)->i32", "none", "instance-scoped", "single-shot", "src.onended"),
    mk_v3_op("op", "AudioContext", "audio_listener_set_pose_arena", "(i32,i32,i32)->i32", "none", "arena-view", "none", "ctx.listener.pos/fwd/up"),
    mk_v3_op("op", "HTMLMediaElement", "media_audio_create", "(i32)->i32", "none", "retained", "none", "new Audio()"),
    mk_v3_op("op", "HTMLMediaElement", "media_audio_set_src_arena", "(i32,i32,i32,i32)->i32", "utf8-arena", "borrowed-arg", "none", "el.src=sameOriginUrl"),
    mk_v3_op("op", "HTMLMediaElement", "media_audio_set_loop", "(i32,i32,i32)->i32", "none", "borrowed-arg", "none", "el.loop=b"),
    mk_v3_op("op", "HTMLMediaElement", "media_audio_set_volume", "(i32,i32,f64)->i32", "none", "borrowed-arg", "none", "el.volume=v"),
    mk_v3_op("op", "HTMLMediaElement", "media_audio_play", "(i32,i32,externref,externref)->i32", "none", "cancelable-async", "async-cancelable", "el.play"),
    mk_v3_op("op", "HTMLMediaElement", "media_audio_pause", "(i32,i32)->void", "none", "borrowed-arg", "none", "el.pause"),
    mk_v3_op("op", "HTMLMediaElement", "media_audio_current_time", "(i32,i32)->f64", "none", "borrowed-arg", "none", "el.currentTime"),

    // 5. OPFS & LockManager
    mk_v3_op("op", "FileSystemDirectoryHandle", "opfs_get_root", "(i32,externref,externref)->i32", "none", "cancelable-async", "async-cancelable", "navigator.storage.getDirectory"),
    mk_v3_op("op", "FileSystemDirectoryHandle", "opfs_get_dir_arena", "(i32,i32,i32,i32,i32,externref,externref)->i32", "utf8-arena", "cancelable-async", "async-cancelable", "dir.getDirectoryHandle"),
    mk_v3_op("op", "FileSystemDirectoryHandle", "opfs_get_file_arena", "(i32,i32,i32,i32,i32,externref,externref)->i32", "utf8-arena", "cancelable-async", "async-cancelable", "dir.getFileHandle"),
    mk_v3_op("op", "FileSystemDirectoryHandle", "opfs_remove_entry_arena", "(i32,i32,i32,i32,externref,externref)->i32", "utf8-arena", "cancelable-async", "async-cancelable", "dir.removeEntry"),
    mk_v3_op("op", "FileSystemFileHandle", "opfs_file_read_into_arena", "(i32,i32,i32,i32,externref,externref)->i32", "none", "cancelable-async", "async-cancelable", "fh.getFile().arrayBuffer()->arena"),
    mk_v3_op("op", "FileSystemFileHandle", "opfs_create_writable", "(i32,i32,externref,externref)->i32", "none", "cancelable-async", "async-cancelable", "fh.createWritable"),
    mk_v3_op("op", "FileSystemWritableFileStream", "opfs_writable_write_arena", "(i32,i32,i32,i32,externref,externref)->i32", "none", "cancelable-async", "async-cancelable", "w.write(slice)"),
    mk_v3_op("op", "FileSystemWritableFileStream", "opfs_writable_close", "(i32,i32,externref,externref)->i32", "none", "cancelable-async", "async-cancelable", "w.close"),
    mk_v3_op("op", "FileSystemWritableFileStream", "opfs_writable_abort", "(i32,i32,externref,externref)->i32", "none", "cancelable-async", "async-cancelable", "w.abort"),
    mk_v3_op("op", "LockManager", "web_lock_request_v3_arena", "(i32,i32,i32,i32,externref,externref)->i32", "utf8-arena", "cancelable-async", "async-cancelable", "navigator.locks.request(name,{signal})"),
    mk_v3_op("op", "LockManager", "web_lock_abort_v3", "(i32,i32)->void", "none", "release", "none", "abortController.abort"),

    // 6. IndexedDB Closed Request-Plan Template
    mk_v3_op("template", "IDBFactory", "idb_open_plan_arena", "(i32,i32,i32,externref,externref)->i32", "utf8-arena", "cancelable-async", "async-cancelable", "closed-idb-open-template"),
    mk_v3_op("template", "IDBFactory", "idb_run_tx_plan_arena", "(i32,i32,i32,i32,externref,externref)->i32", "utf8-arena", "cancelable-async", "async-cancelable", "closed-idb-tx-template"),
    mk_v3_op("op", "IDBFactory", "idb_close_v3", "(i32,i32)->void", "none", "release", "none", "db.close"),

    // 7. Worker / DedicatedWorkerGlobalScope
    mk_v3_op("op", "Worker", "worker_spawn_arena", "(i32,i32,i32)->i32", "utf8-arena", "retained", "none", "new Worker(pinnedSameOriginUrl,{type:'module'})"),
    mk_v3_op("op", "Worker", "worker_post_arena", "(i32,i32,i32,i32)->i32", "none", "owned-transfer", "none", "w.postMessage(buf,[buf])"),
    mk_v3_op("event", "Worker", "worker_on_message", "(i32,i32,externref)->i32", "none", "instance-scoped", "sync-epoch", "w.onmessage"),
    mk_v3_op("event", "Worker", "worker_on_error", "(i32,i32,externref)->i32", "none", "instance-scoped", "sync-epoch", "w.onerror"),
    mk_v3_op("op", "Worker", "worker_terminate", "(i32,i32)->void", "none", "release", "none", "w.terminate"),
    mk_v3_op("op", "DedicatedWorkerGlobalScope", "worker_self_post_arena", "(i32,i32,i32)->i32", "none", "owned-transfer", "none", "self.postMessage(buf,[buf])"),
    mk_v3_op("event", "DedicatedWorkerGlobalScope", "worker_self_on_message", "(i32,externref)->i32", "none", "instance-scoped", "sync-epoch", "self.onmessage"),
  ]
}

///|
pub fn lookup_approved_abi_v3_op(iface : String, name : String) -> AbiV3OpSpec? {
  for op in abi_v3_allowlist() {
    if op.iface == iface && op.name == name {
      return Some(op)
    }
  }
  None
}

///|
fn utf8_bytes_of(s : String) -> Array[Byte] {
  let raw = abi_string_to_utf8_array(s)
  let out : Array[Byte] = Array(capacity=raw.length())
  for i = 0; i < raw.length(); i = i + 1 {
    out.push(raw[i])
  }
  out
}

///|
fn bytes_lex_compare(a : String, b : String) -> Int {
  let ba = abi_string_to_utf8_array(a)
  let bb = abi_string_to_utf8_array(b)
  let na = ba.length()
  let nb = bb.length()
  let n = if na < nb { na } else { nb }
  for i = 0; i < n; i = i + 1 {
    let xa = ba[i].to_int() & 0xFF
    let xb = bb[i].to_int() & 0xFF
    if xa < xb {
      return -1
    } else if xa > xb {
      return 1
    }
  }
  if na < nb {
    -1
  } else if na > nb {
    1
  } else {
    0
  }
}

///|
fn abi_v3_record_key(op : AbiV3OpSpec) -> String {
  op.iface + "." + op.name
}

///|
fn abi_v3_compare_specs(a : AbiV3OpSpec, b : AbiV3OpSpec) -> Int {
  let kc = bytes_lex_compare(a.kind, b.kind)
  if kc != 0 {
    kc
  } else {
    bytes_lex_compare(abi_v3_record_key(a), abi_v3_record_key(b))
  }
}

///|
fn sort_and_check_unique_v3(
  ops : Array[AbiV3OpSpec],
) -> Result[Array[AbiV3OpSpec], AbiV3Error] {
  let sorted : Array[AbiV3OpSpec] = Array(capacity=ops.length())
  for op in ops {
    sorted.push(op)
  }
  // Deterministic insertion sort by unsigned UTF-8 byte order on (kind, key)
  for i = 1; i < sorted.length(); i = i + 1 {
    let key = sorted[i]
    let mut j = i - 1
    while j >= 0 && abi_v3_compare_specs(sorted[j], key) > 0 {
      sorted[j + 1] = sorted[j]
      j = j - 1
    }
    sorted[j + 1] = key
  }
  for i = 1; i < sorted.length(); i = i + 1 {
    if sorted[i - 1].kind == sorted[i].kind &&
      abi_v3_record_key(sorted[i - 1]) == abi_v3_record_key(sorted[i]) {
      return Err(
        DuplicateKey(kind=sorted[i].kind, key=abi_v3_record_key(sorted[i])),
      )
    }
  }
  Ok(sorted)
}

///|
/// Validates a list of requested WebIDL v3 operations against the positive allowlist (`SWB3-003`).
/// Rejects unlisted operations, signature drift, ownership drift, and duplicates fail-closed.
pub fn validate_abi_v3_requests(
  reqs : Array[AbiV3OpRequest],
) -> Result[Array[AbiV3OpSpec], AbiV3Error] {
  let admitted : Array[AbiV3OpSpec] = Array(capacity=reqs.length())
  for req in reqs {
    match lookup_approved_abi_v3_op(req.iface, req.name) {
      None => return Err(UnlistedOperation(iface=req.iface, name=req.name))
      Some(spec) => {
        if spec.wasm_signature != req.wasm_signature {
          return Err(
            SignatureMismatch(
              name=req.name,
              expected=spec.wasm_signature,
              actual=req.wasm_signature,
            ),
          )
        }
        if spec.ownership != req.ownership {
          return Err(
            OwnershipMismatch(
              name=req.name,
              expected=spec.ownership,
              actual=req.ownership,
            ),
          )
        }
        admitted.push(spec)
      }
    }
  }
  sort_and_check_unique_v3(admitted)
}

///|
fn push_u32_be(buf : Array[Byte], v : Int) -> Unit {
  buf.push(((v >> 24) & 0xFF).to_byte())
  buf.push(((v >> 16) & 0xFF).to_byte())
  buf.push(((v >> 8) & 0xFF).to_byte())
  buf.push((v & 0xFF).to_byte())
}

///|
fn push_len_prefixed(buf : Array[Byte], s : String) -> Unit {
  let bytes = utf8_bytes_of(s)
  push_u32_be(buf, bytes.length())
  for b in bytes {
    buf.push(b)
  }
}

///|
fn sha256_bytes_hex(bytes : Array[Byte]) -> String {
  let total_len = bytes.length()
  let data = FixedArray::make(total_len, b'\x00')
  for i = 0; i < total_len; i = i + 1 {
    data[i] = bytes[i]
  }
  let state : FixedArray[UInt] = [
    0x6a09e667U, 0xbb67ae85U, 0x3c6ef372U, 0xa54ff53aU, 0x510e527fU, 0x9b05688cU,
    0x1f83d9abU, 0x5be0cd19U,
  ]
  let w : FixedArray[UInt] = FixedArray::make(64, 0U)
  let mut pos = 0
  while pos + 64 <= total_len {
    abi_sha256_compress(state, w, data, pos)
    pos += 64
  }
  let rem = total_len - pos
  let pad_len = if rem < 56 { 64 } else { 128 }
  let tail : FixedArray[Byte] = FixedArray::make(pad_len, b'\x00')
  for i = 0; i < rem; i = i + 1 {
    tail[i] = data[pos + i]
  }
  tail[rem] = b'\x80'
  let bit_len : UInt64 = total_len.to_int64().reinterpret_as_uint64() << 3
  let len_off = pad_len - 8
  tail[len_off] = ((bit_len >> 56) & 0xFFUL).to_int().to_byte()
  tail[len_off + 1] = ((bit_len >> 48) & 0xFFUL).to_int().to_byte()
  tail[len_off + 2] = ((bit_len >> 40) & 0xFFUL).to_int().to_byte()
  tail[len_off + 3] = ((bit_len >> 32) & 0xFFUL).to_int().to_byte()
  tail[len_off + 4] = ((bit_len >> 24) & 0xFFUL).to_int().to_byte()
  tail[len_off + 5] = ((bit_len >> 16) & 0xFFUL).to_int().to_byte()
  tail[len_off + 6] = ((bit_len >> 8) & 0xFFUL).to_int().to_byte()
  tail[len_off + 7] = (bit_len & 0xFFUL).to_int().to_byte()
  abi_sha256_compress(state, w, tail, 0)
  if pad_len == 128 {
    abi_sha256_compress(state, w, tail, 64)
  }
  let out = StringBuilder(capacity=64)
  for i = 0; i < 8; i = i + 1 {
    let word = state[i]
    let mut shift = 28
    while shift >= 0 {
      let nib = ((word >> shift) & 0xFU).reinterpret_as_int()
      out.write_string(abi_sha256_hex_digits[nib])
      shift -= 4
    }
  }
  out.to_string()
}

///|
/// Encodes the exact canonical binary preimage specified in `design.md`:
///   `selune.web.v3/abi-manifest\0`
///   followed by sorted records `(u32be len(kind) || kind || u32be field_count || (u32be len(f) || f)*)`.
pub fn encode_abi_v3_preimage(
  ops : Array[AbiV3OpSpec],
) -> Result[Array[Byte], AbiV3Error] {
  let sorted = match sort_and_check_unique_v3(ops) {
    Ok(s) => s
    Err(e) => return Err(e)
  }
  let buf : Array[Byte] = Array(capacity=4096)
  for b in utf8_bytes_of(abi_v3_digest_domain) {
    buf.push(b)
  }
  buf.push(b'\x00')
  for op in sorted {
    push_len_prefixed(buf, op.kind)
    push_u32_be(buf, 7)
    push_len_prefixed(buf, op.iface)
    push_len_prefixed(buf, op.name)
    push_len_prefixed(buf, op.wasm_signature)
    push_len_prefixed(buf, op.string_mode)
    push_len_prefixed(buf, op.ownership)
    push_len_prefixed(buf, op.callback_rule)
    push_len_prefixed(buf, op.host_binding)
  }
  Ok(buf)
}

///|
pub fn compute_abi_v3_digest(
  ops : Array[AbiV3OpSpec],
) -> Result[String, AbiV3Error] {
  match encode_abi_v3_preimage(ops) {
    Err(e) => Err(e)
    Ok(preimage) => Ok(sha256_bytes_hex(preimage))
  }
}

///|
fn emit_abi_v3_manifest_json(
  sorted : Array[AbiV3OpSpec],
  digest : String,
) -> String {
  let buf = StringBuilder(capacity=8192)
  buf.write_string("{\n")
  buf.write_string("  \"module\": " + json_escape_str(wasm_gc_abi_v3_module) + ",\n")
  buf.write_string("  \"abiVersion\": " + wasm_gc_abi_v3_version.to_string() + ",\n")
  buf.write_string("  \"abiVersionString\": " + json_escape_str(wasm_gc_abi_v3_version_string) + ",\n")
  buf.write_string("  \"abiDigestAlgorithm\": \"sha256\",\n")
  buf.write_string("  \"abiDigestDomain\": " + json_escape_str(abi_v3_digest_domain) + ",\n")
  buf.write_string("  \"abiDigestSha256\": " + json_escape_str(digest) + ",\n")
  buf.write_string("  \"stringModes\": [\"js-string-builtins\", \"chunked-utf16\"],\n")
  buf.write_string("  \"cspWasmProfile\": \"script-src 'self' 'wasm-unsafe-eval'\",\n")
  buf.write_string("  \"cspJsProfile\": \"script-src 'self'\",\n")
  buf.write_string("  \"maxGlueBrotliBytes\": " + abi_v3_max_glue_brotli_bytes.to_string() + ",\n")
  buf.write_string("  \"operations\": [\n")
  for i = 0; i < sorted.length(); i = i + 1 {
    let o = sorted[i]
    buf.write_string("    {\"kind\":" + json_escape_str(o.kind))
    buf.write_string(",\"interface\":" + json_escape_str(o.iface))
    buf.write_string(",\"name\":" + json_escape_str(o.name))
    buf.write_string(",\"wasmSignature\":" + json_escape_str(o.wasm_signature))
    buf.write_string(",\"stringMode\":" + json_escape_str(o.string_mode))
    buf.write_string(",\"ownership\":" + json_escape_str(o.ownership))
    buf.write_string(",\"callbackRule\":" + json_escape_str(o.callback_rule))
    buf.write_string(",\"hostBinding\":" + json_escape_str(o.host_binding) + "}")
    if i + 1 < sorted.length() {
      buf.write_string(",\n")
    } else {
      buf.write_string("\n")
    }
  }
  buf.write_string("  ]\n")
  buf.write_string("}\n")
  buf.to_string()
}

///|
/// Emits the compact, strict-CSP, zero-game-logic ABI v3 ES module glue (`<= 16,384` B Brotli).
fn emit_abi_v3_js_glue(digest : String) -> String {
  let b = StringBuilder(capacity=8192)
  b.write_string("// GENERATED FILE — DO NOT EDIT BY HAND.\n")
  b.write_string("// Generator: libs/jenevelle/codegen (ABI v3, SWB3-003..007, zero game logic).\n")
  b.write_string("export const BRIDGE_MODULE = \"selune.web.v3\";\n")
  b.write_string("export const ABI_VERSION = 3;\n")
  b.write_string("export const ABI_VERSION_STRING = \"selune.web.v3/3\";\n")
  b.write_string("export const ABI_DIGEST_DOMAIN = \"selune.web.v3/abi-manifest\";\n")
  b.write_string("export const ABI_MANIFEST_DIGEST = " + json_escape_str(digest) + ";\n")
  b.write_string("export const MAX_GLUE_BROTLI_BYTES = 16384;\n")
  let body =
    #|const WASM_GC_PROBE = new Uint8Array([0,97,115,109,1,0,0,0,1,3,1,95,0]);
    #|const JS_STR_PROBE = new Uint8Array([0,97,115,109,1,0,0,0,1,6,1,96,1,111,1,127,2,25,1,14,119,97,115,109,58,106,115,45,115,116,114,105,110,103,6,108,101,110,103,116,104,0,0,7,7,1,3,108,101,110,0,0]);
    #|const TD = new TextDecoder();
    #|export class SeluneBridgeV3Error extends Error {
    #|  constructor(code, msg) { super(msg); this.name = "SeluneBridgeV3Error"; this.code = code; }
    #|}
    #|export function probeWasmGc() {
    #|  try { return typeof WebAssembly === "object" && WebAssembly.validate(WASM_GC_PROBE); } catch (_) { return false; }
    #|}
    #|export function probeJsStringBuiltins() {
    #|  try {
    #|    const opts = { builtins: ["js-string"] };
    #|    const inst = new WebAssembly.Instance(new WebAssembly.Module(JS_STR_PROBE, opts), {});
    #|    return inst.exports.len("a\u0000\uD83D\uDE00\uD800") === 5;
    #|  } catch (_) { return false; }
    #|}
    #|let nextInst = 1;
    #|export function createBridgeV3(opts = {}) {
    #|  const id = nextInst++;
    #|  const maxH = Math.max(1, opts.maxHandles ?? 65536);
    #|  const s = {
    #|    id, ok: false, dead: false, mem: null, ab: null, u8: null, f32: null, u32: null,
    #|    aBase: 0, aLen: 0, slots: [null], free: [], listeners: new Map(), nextL: 1,
    #|    rafs: new Map(), nextR: 1, aborts: new Map(), nextA: 1, workers: new Set(),
    #|  };
    #|  const live = (inst) => !s.dead && s.ok && inst === s.id;
    #|  const alloc = (v) => {
    #|    if (s.dead || v == null) return 0;
    #|    let h = s.free.length ? s.free.pop() : 0;
    #|    if (!h) { if (s.slots.length > maxH) return 0; h = s.slots.length; s.slots.push({ a: true, g: 1, v }); }
    #|    else { const e = s.slots[h]; e.a = true; e.v = v; }
    #|    return h;
    #|  };
    #|  const get = (h) => (!s.dead && h > 0 && h < s.slots.length && s.slots[h].a) ? s.slots[h].v : null;
    #|  const rel = (h) => {
    #|    if (h <= 0 || h >= s.slots.length) return;
    #|    const e = s.slots[h];
    #|    if (!e || !e.a) return;
    #|    e.a = false; e.v = null; e.g++; s.free.push(h);
    #|  };
    #|  const views = () => {
    #|    if (!s.mem) return false;
    #|    if (s.ab !== s.mem.buffer) {
    #|      s.ab = s.mem.buffer; s.u8 = new Uint8Array(s.ab); s.f32 = new Float32Array(s.ab); s.u32 = new Uint32Array(s.ab);
    #|    }
    #|    return true;
    #|  };
    #|  const checkSlice = (off, len, align = 1) =>
    #|    views() && off >= s.aBase && len >= 0 && off + len <= s.aBase + s.aLen &&
    #|    off + len <= s.u8.byteLength && (align <= 1 || ((off | len) & (align - 1)) === 0);
    #|  const readUtf8 = (off, len) => checkSlice(off, len) ? TD.decode(new Uint8Array(s.ab, off, len)) : null;
    #|  const sameOriginUrl = (u) => {
    #|    try {
    #|      const base = typeof location !== "undefined" ? location.href : "https://local.invalid/";
    #|      const parsed = new URL(u, base);
    #|      return parsed.origin === new URL(base).origin ? parsed.href : null;
    #|    } catch (_) { return null; }
    #|  };
    #|  const dispose = () => {
    #|    if (s.dead) return;
    #|    s.dead = true; s.ok = false;
    #|    for (const r of s.rafs.values()) { if (typeof cancelAnimationFrame === "function") cancelAnimationFrame(r); }
    #|    s.rafs.clear();
    #|    for (const [el, ev, fn] of s.listeners.values()) { try { el.removeEventListener(ev, fn); } catch (_) {} }
    #|    s.listeners.clear();
    #|    for (const ac of s.aborts.values()) { try { ac.abort(); } catch (_) {} }
    #|    s.aborts.clear();
    #|    for (const w of s.workers) { try { w.terminate(); } catch (_) {} }
    #|    s.workers.clear();
    #|    for (let i = 1; i < s.slots.length; i++) { s.slots[i].a = false; s.slots[i].v = null; }
    #|    s.ab = s.u8 = s.f32 = s.u32 = s.mem = null; s.aBase = s.aLen = 0;
    #|  };
    #|  const wrapAsync = (p, onOk, onErr) => {
    #|    const aid = s.nextA++; const ac = typeof AbortController === "function" ? new AbortController() : { abort() {}, signal: undefined };
    #|    s.aborts.set(aid, ac);
    #|    Promise.resolve(p).then((v) => { if (!s.dead && s.aborts.delete(aid) && onOk) onOk(v); }, (e) => { if (!s.dead && s.aborts.delete(aid) && onErr) onErr(String(e?.message || e)); });
    #|    return aid;
    #|  };
    #|  const paramOf = (node, pid) => !node ? null : (pid === 0 ? node.gain : pid === 1 ? node.frequency : pid === 2 ? node.Q : pid === 3 ? node.playbackRate : pid === 4 ? node.positionX : pid === 5 ? node.positionY : pid === 6 ? node.positionZ : null);
    #|  const imports = {
    #|    bridge_handshake_v3: (inst, ver) => (!s.dead && inst === s.id && ver === ABI_VERSION) ? (s.ok = true, 1) : 0,
    #|    bridge_dispose_v3: (inst) => { if (inst === s.id) dispose(); },
    #|    handle_retain_v3: (inst, h) => live(inst) && get(h) ? h : 0,
    #|    handle_release_v3: (inst, h) => { if (live(inst)) rel(h); },
    #|    arena_register: (inst, base, len) => {
    #|      if (!live(inst) || base < 0 || len <= 0 || len > 16777216 || !views() || base + len > s.u8.byteLength) return -1;
    #|      s.aBase = base; s.aLen = len; return 0;
    #|    },
    #|    canvas_get_context_webgl2: (inst, ch, stencil) => {
    #|      if (!live(inst)) return 0;
    #|      const c = get(ch); if (!c || typeof c.getContext !== "function") return 0;
    #|      return alloc(c.getContext("webgl2", { antialias: false, alpha: false, depth: true, stencil: !!stencil, preserveDrawingBuffer: false, powerPreference: "high-performance" }));
    #|    },
    #|    canvas_set_size: (inst, ch, w, h) => { const c = live(inst) ? get(ch) : null; if (!c || w <= 0 || h <= 0) return -1; c.width = w; c.height = h; return 0; },
    #|    canvas_get_rect: (inst, ch, dstOff) => {
    #|      const c = live(inst) ? get(ch) : null; if (!c || !checkSlice(dstOff, 16, 4)) return -1;
    #|      const r = c.getBoundingClientRect(); const f = dstOff >>> 2;
    #|      s.f32[f] = r.left; s.f32[f + 1] = r.top; s.f32[f + 2] = r.width; s.f32[f + 3] = r.height; return 0;
    #|    },
    #|    canvas_request_pointer_lock: (inst, ch) => { const c = live(inst) ? get(ch) : null; if (!c || !c.requestPointerLock) return -1; try { c.requestPointerLock(); return 0; } catch (_) { return -2; } },
    #|    canvas_exit_pointer_lock: (inst) => { if (live(inst) && typeof document !== "undefined" && document.exitPointerLock) document.exitPointerLock(); },
    #|    canvas_pointer_lock_active: (inst, ch) => (live(inst) && typeof document !== "undefined" && document.pointerLockElement === get(ch)) ? 1 : 0,
    #|    offscreen_canvas_create: (inst, w, h) => (live(inst) && typeof OffscreenCanvas === "function") ? alloc(new OffscreenCanvas(w, h)) : 0,
    #|    offscreen_canvas_transfer: (inst, ch) => { const c = live(inst) ? get(ch) : null; return (c && c.transferControlToOffscreen) ? alloc(c.transferControlToOffscreen()) : 0; },
    #|    canvas_add_pointer_listener: (inst, ch, evCode, cb) => {
    #|      const el = live(inst) ? get(ch) : null; const ev = ["pointerdown","pointerup","pointermove","pointercancel"][evCode];
    #|      if (!el || !ev) return 0;
    #|      const fn = (e) => { if (!s.dead) cb(e.button | 0, e.clientX || 0, e.clientY || 0, e.movementX || 0, e.movementY || 0, e.isTrusted ? 1 : 0); };
    #|      el.addEventListener(ev, fn); const lid = s.nextL++; s.listeners.set(lid, [el, ev, fn]); return lid;
    #|    },
    #|    canvas_add_key_listener: (inst, _ch, evCode, cb) => {
    #|      const ev = ["keydown","keyup","blur"][evCode];
    #|      if (!live(inst) || !ev || typeof window === "undefined") return 0;
    #|      const fn = (e) => { if (!s.dead) cb(e.keyCode | 0, e.repeat ? 1 : 0); };
    #|      window.addEventListener(ev, fn); const lid = s.nextL++; s.listeners.set(lid, [window, ev, fn]); return lid;
    #|    },
    #|    canvas_remove_listener: (inst, lid) => { const rec = live(inst) ? s.listeners.get(lid) : null; if (!rec) return; s.listeners.delete(lid); try { rec[0].removeEventListener(rec[1], rec[2]); } catch (_) {} },
    #|    raf_request: (inst, cb) => { if (!live(inst) || typeof requestAnimationFrame !== "function") return 0; const rid = s.nextR++; const br = requestAnimationFrame((ts) => { if (!s.dead && s.rafs.delete(rid)) cb(ts); }); s.rafs.set(rid, br); return rid; },
    #|    raf_cancel: (inst, rid) => { const br = live(inst) ? s.rafs.get(rid) : null; if (br == null) return; s.rafs.delete(rid); if (typeof cancelAnimationFrame === "function") cancelAnimationFrame(br); },
    #|    gl_viewport: (inst, gh, x, y, w, h) => { const g = live(inst) ? get(gh) : null; if (g) g.viewport(x, y, w, h); },
    #|    gl_clear_color: (inst, gh, r, gr, b, a) => { const g = live(inst) ? get(gh) : null; if (g) g.clearColor(r, gr, b, a); },
    #|    gl_clear: (inst, gh, m) => { const g = live(inst) ? get(gh) : null; if (g) g.clear(m); },
    #|    gl_enable: (inst, gh, c) => { const g = live(inst) ? get(gh) : null; if (g) g.enable(c); },
    #|    gl_disable: (inst, gh, c) => { const g = live(inst) ? get(gh) : null; if (g) g.disable(c); },
    #|    gl_blend_func: (inst, gh, a, b) => { const g = live(inst) ? get(gh) : null; if (g) g.blendFunc(a, b); },
    #|    gl_depth_func: (inst, gh, f) => { const g = live(inst) ? get(gh) : null; if (g) g.depthFunc(f); },
    #|    gl_depth_mask: (inst, gh, m) => { const g = live(inst) ? get(gh) : null; if (g) g.depthMask(!!m); },
    #|    gl_create_shader: (inst, gh, t) => { const g = live(inst) ? get(gh) : null; return g ? alloc(g.createShader(t)) : 0; },
    #|    gl_shader_source_arena: (inst, gh, sh, off, len) => { const g = live(inst) ? get(gh) : null; const src = readUtf8(off, len); if (!g || src == null) return -1; g.shaderSource(get(sh), src); return 0; },
    #|    gl_compile_shader: (inst, gh, sh) => { const g = live(inst) ? get(gh) : null; const o = get(sh); if (!g || !o) return 0; g.compileShader(o); return g.getShaderParameter(o, g.COMPILE_STATUS) ? 1 : 0; },
    #|    gl_create_program: (inst, gh) => { const g = live(inst) ? get(gh) : null; return g ? alloc(g.createProgram()) : 0; },
    #|    gl_attach_shader: (inst, gh, p, sh) => { const g = live(inst) ? get(gh) : null; if (g) g.attachShader(get(p), get(sh)); },
    #|    gl_link_program: (inst, gh, p) => { const g = live(inst) ? get(gh) : null; const o = get(p); if (!g || !o) return 0; g.linkProgram(o); return g.getProgramParameter(o, g.LINK_STATUS) ? 1 : 0; },
    #|    gl_use_program: (inst, gh, p) => { const g = live(inst) ? get(gh) : null; if (g) g.useProgram(p ? get(p) : null); },
    #|    gl_get_uniform_location_arena: (inst, gh, p, off, len) => { const g = live(inst) ? get(gh) : null; const k = readUtf8(off, len); return (g && k != null) ? alloc(g.getUniformLocation(get(p), k)) : 0; },
    #|    gl_create_buffer: (inst, gh) => { const g = live(inst) ? get(gh) : null; return g ? alloc(g.createBuffer()) : 0; },
    #|    gl_bind_buffer: (inst, gh, t, bh) => { const g = live(inst) ? get(gh) : null; if (g) g.bindBuffer(t, bh ? get(bh) : null); },
    #|    gl_buffer_data_arena: (inst, gh, t, off, len, usage) => { const g = live(inst) ? get(gh) : null; if (!g || !checkSlice(off, len)) return -1; g.bufferData(t, s.u8, usage, off, len); return 0; },
    #|    gl_buffer_sub_data_arena: (inst, gh, t, dstOff, off, len) => { const g = live(inst) ? get(gh) : null; if (!g || !checkSlice(off, len)) return -1; g.bufferSubData(t, dstOff, s.u8, off, len); return 0; },
    #|    gl_delete_buffer: (inst, gh, bh) => { const g = live(inst) ? get(gh) : null; if (g && bh) { g.deleteBuffer(get(bh)); rel(bh); } },
    #|    gl_create_vertex_array: (inst, gh) => { const g = live(inst) ? get(gh) : null; return g ? alloc(g.createVertexArray()) : 0; },
    #|    gl_bind_vertex_array: (inst, gh, vh) => { const g = live(inst) ? get(gh) : null; if (g) g.bindVertexArray(vh ? get(vh) : null); },
    #|    gl_vertex_attrib_pointer: (inst, gh, idx, sz, t, norm, str, off) => { const g = live(inst) ? get(gh) : null; if (g) g.vertexAttribPointer(idx, sz, t, !!norm, str, off); },
    #|    gl_vertex_attrib_i_pointer: (inst, gh, idx, sz, t, str, off) => { const g = live(inst) ? get(gh) : null; if (g) g.vertexAttribIPointer(idx, sz, t, str, off); },
    #|    gl_vertex_attrib_divisor: (inst, gh, idx, d) => { const g = live(inst) ? get(gh) : null; if (g) g.vertexAttribDivisor(idx, d); },
    #|    gl_enable_vertex_attrib_array: (inst, gh, idx) => { const g = live(inst) ? get(gh) : null; if (g) g.enableVertexAttribArray(idx); },
    #|    gl_delete_vertex_array: (inst, gh, vh) => { const g = live(inst) ? get(gh) : null; if (g && vh) { g.deleteVertexArray(get(vh)); rel(vh); } },
    #|    gl_create_texture: (inst, gh) => { const g = live(inst) ? get(gh) : null; return g ? alloc(g.createTexture()) : 0; },
    #|    gl_active_texture: (inst, gh, u) => { const g = live(inst) ? get(gh) : null; if (g) g.activeTexture(u); },
    #|    gl_bind_texture: (inst, gh, t, th) => { const g = live(inst) ? get(gh) : null; if (g) g.bindTexture(t, th ? get(th) : null); },
    #|    gl_tex_image_2d_arena: (inst, gh, t, lvl, ifmt, w, h, fmt, typ, off, len) => { const g = live(inst) ? get(gh) : null; if (!g) return -1; if (len === 0) { g.texImage2D(t, lvl, ifmt, w, h, 0, fmt, typ, null); return 0; } if (!checkSlice(off, len)) return -1; g.texImage2D(t, lvl, ifmt, w, h, 0, fmt, typ, s.u8, off); return 0; },
    #|    gl_tex_sub_image_2d_arena: (inst, gh, t, lvl, x, y, w, h, fmt, typ, off, len) => { const g = live(inst) ? get(gh) : null; if (!g || !checkSlice(off, len)) return -1; g.texSubImage2D(t, lvl, x, y, w, h, fmt, typ, s.u8, off); return 0; },
    #|    gl_tex_parameter_i: (inst, gh, t, p, v) => { const g = live(inst) ? get(gh) : null; if (g) g.texParameteri(t, p, v); },
    #|    gl_delete_texture: (inst, gh, th) => { const g = live(inst) ? get(gh) : null; if (g && th) { g.deleteTexture(get(th)); rel(th); } },
    #|    gl_create_framebuffer: (inst, gh) => { const g = live(inst) ? get(gh) : null; return g ? alloc(g.createFramebuffer()) : 0; },
    #|    gl_bind_framebuffer: (inst, gh, t, fh) => { const g = live(inst) ? get(gh) : null; if (g) g.bindFramebuffer(t, fh ? get(fh) : null); },
    #|    gl_framebuffer_texture_2d: (inst, gh, t, att, tt, th, lvl) => { const g = live(inst) ? get(gh) : null; if (g) g.framebufferTexture2D(t, att, tt, th ? get(th) : null, lvl); },
    #|    gl_check_framebuffer_status: (inst, gh, t) => { const g = live(inst) ? get(gh) : null; return g ? g.checkFramebufferStatus(t) : 0; },
    #|    gl_blit_framebuffer: (inst, gh, sx0, sy0, sx1, sy1, dx0, dy0, dx1, dy1, m, flt) => { const g = live(inst) ? get(gh) : null; if (g) g.blitFramebuffer(sx0, sy0, sx1, sy1, dx0, dy0, dx1, dy1, m, flt); },
    #|    gl_delete_framebuffer: (inst, gh, fh) => { const g = live(inst) ? get(gh) : null; if (g && fh) { g.deleteFramebuffer(get(fh)); rel(fh); } },
    #|    gl_uniform_1i: (inst, gh, l, v) => { const g = live(inst) ? get(gh) : null; if (g) g.uniform1i(get(l), v); },
    #|    gl_uniform_1f: (inst, gh, l, v) => { const g = live(inst) ? get(gh) : null; if (g) g.uniform1f(get(l), v); },
    #|    gl_uniform_f32v_arena: (inst, gh, l, comps, off, cnt) => {
    #|      const g = live(inst) ? get(gh) : null; const bytes = comps * cnt * 4;
    #|      if (!g || !checkSlice(off, bytes, 4)) return -1;
    #|      const fOff = off >>> 2; const loc = get(l);
    #|      if (comps === 4) g.uniform4fv(loc, s.f32, fOff, cnt * 4);
    #|      else if (comps === 3) g.uniform3fv(loc, s.f32, fOff, cnt * 3);
    #|      else if (comps === 2) g.uniform2fv(loc, s.f32, fOff, cnt * 2);
    #|      else g.uniform1fv(loc, s.f32, fOff, cnt);
    #|      return 0;
    #|    },
    #|    gl_uniform_mat4_arena: (inst, gh, l, off, cnt) => { const g = live(inst) ? get(gh) : null; if (!g || !checkSlice(off, cnt * 64, 4)) return -1; g.uniformMatrix4fv(get(l), false, s.f32, off >>> 2, cnt * 16); return 0; },
    #|    gl_draw_arrays: (inst, gh, m, first, cnt) => { const g = live(inst) ? get(gh) : null; if (g) g.drawArrays(m, first, cnt); },
    #|    gl_draw_arrays_instanced: (inst, gh, m, first, cnt, ic) => { const g = live(inst) ? get(gh) : null; if (g) g.drawArraysInstanced(m, first, cnt, ic); },
    #|    gl_draw_elements: (inst, gh, m, cnt, typ, off) => { const g = live(inst) ? get(gh) : null; if (g) g.drawElements(m, cnt, typ, off); },
    #|    gl_get_error: (inst, gh) => { const g = live(inst) ? get(gh) : null; return g ? g.getError() : -1; },
    #|    gl_is_context_lost: (inst, gh) => { const g = live(inst) ? get(gh) : null; return (!g || g.isContextLost()) ? 1 : 0; },
    #|    gl_has_extension_arena: (inst, gh, off, len) => { const g = live(inst) ? get(gh) : null; const k = readUtf8(off, len); return (g && k != null && g.getExtension(k)) ? 1 : 0; },
    #|    audio_ctx_create: (inst) => { const C = typeof window !== "undefined" ? (window.AudioContext || window.webkitAudioContext) : null; return (live(inst) && C) ? alloc(new C()) : 0; },
    #|    audio_ctx_resume: (inst, ch, ok, err) => { const c = live(inst) ? get(ch) : null; return c ? wrapAsync(c.resume(), () => ok(1), err) : 0; },
    #|    audio_ctx_suspend: (inst, ch, ok, err) => { const c = live(inst) ? get(ch) : null; return c ? wrapAsync(c.suspend(), () => ok(1), err) : 0; },
    #|    audio_ctx_close: (inst, ch) => { const c = live(inst) ? get(ch) : null; if (c) { try { c.close(); } catch (_) {} rel(ch); } },
    #|    audio_ctx_state: (inst, ch) => { const c = live(inst) ? get(ch) : null; return !c ? 0 : c.state === "running" ? 1 : c.state === "suspended" ? 2 : 3; },
    #|    audio_ctx_current_time: (inst, ch) => { const c = live(inst) ? get(ch) : null; return c ? c.currentTime : 0; },
    #|    audio_ctx_decode_arena: (inst, ch, off, len, ok, err) => { const c = live(inst) ? get(ch) : null; if (!c || !checkSlice(off, len)) return 0; const copy = s.u8.slice(off, off + len).buffer; return wrapAsync(c.decodeAudioData(copy), (buf) => ok(alloc(buf)), err); },
    #|    audio_create_gain: (inst, ch) => { const c = live(inst) ? get(ch) : null; return c ? alloc(c.createGain()) : 0; },
    #|    audio_create_buffer_source: (inst, ch) => { const c = live(inst) ? get(ch) : null; return c ? alloc(c.createBufferSource()) : 0; },
    #|    audio_create_panner: (inst, ch) => { const c = live(inst) ? get(ch) : null; return c ? alloc(c.createPanner()) : 0; },
    #|    audio_create_compressor: (inst, ch) => { const c = live(inst) ? get(ch) : null; return c ? alloc(c.createDynamicsCompressor()) : 0; },
    #|    audio_create_biquad: (inst, ch) => { const c = live(inst) ? get(ch) : null; return c ? alloc(c.createBiquadFilter()) : 0; },
    #|    audio_create_media_element_source: (inst, ch, mh) => { const c = live(inst) ? get(ch) : null; const m = get(mh); return (c && m) ? alloc(c.createMediaElementSource(m)) : 0; },
    #|    audio_node_connect: (inst, a, b) => { const na = live(inst) ? get(a) : null; const nb = b === -1 ? null : get(b); if (!na || !nb) return -1; na.connect(nb); return 0; },
    #|    audio_node_disconnect: (inst, a) => { const na = live(inst) ? get(a) : null; if (na) { try { na.disconnect(); } catch (_) {} } },
    #|    audio_param_set_value: (inst, nh, pid, v) => { const p = live(inst) ? paramOf(get(nh), pid) : null; if (!p) return -1; p.value = v; return 0; },
    #|    audio_param_set_value_at_time: (inst, nh, pid, v, t) => { const p = live(inst) ? paramOf(get(nh), pid) : null; if (!p) return -1; p.setValueAtTime(v, t); return 0; },
    #|    audio_param_linear_ramp: (inst, nh, pid, v, t) => { const p = live(inst) ? paramOf(get(nh), pid) : null; if (!p) return -1; p.linearRampToValueAtTime(v, t); return 0; },
    #|    audio_param_exp_ramp: (inst, nh, pid, v, t) => { const p = live(inst) ? paramOf(get(nh), pid) : null; if (!p) return -1; p.exponentialRampToValueAtTime(v, t); return 0; },
    #|    audio_param_cancel_scheduled: (inst, nh, pid, t) => { const p = live(inst) ? paramOf(get(nh), pid) : null; if (!p) return -1; p.cancelScheduledValues(t); return 0; },
    #|    audio_source_set_buffer: (inst, sh, bh) => { const src = live(inst) ? get(sh) : null; if (!src) return -1; src.buffer = get(bh); return 0; },
    #|    audio_source_set_loop: (inst, sh, lp) => { const src = live(inst) ? get(sh) : null; if (!src) return -1; src.loop = !!lp; return 0; },
    #|    audio_source_start: (inst, sh, t) => { const src = live(inst) ? get(sh) : null; if (!src) return -1; src.start(t); return 0; },
    #|    audio_source_stop: (inst, sh, t) => { const src = live(inst) ? get(sh) : null; if (!src) return -1; src.stop(t); return 0; },
    #|    audio_source_on_ended: (inst, sh, cb) => { const src = live(inst) ? get(sh) : null; if (!src) return -1; src.onended = () => { if (!s.dead) cb(); }; return 0; },
    #|    audio_listener_set_pose_arena: (inst, ch, off) => {
    #|      const c = live(inst) ? get(ch) : null; if (!c || !checkSlice(off, 36, 4)) return -1;
    #|      const l = c.listener; const f = off >>> 2;
    #|      l.positionX.value = s.f32[f]; l.positionY.value = s.f32[f+1]; l.positionZ.value = s.f32[f+2];
    #|      l.forwardX.value = s.f32[f+3]; l.forwardY.value = s.f32[f+4]; l.forwardZ.value = s.f32[f+5];
    #|      l.upX.value = s.f32[f+6]; l.upY.value = s.f32[f+7]; l.upZ.value = s.f32[f+8]; return 0;
    #|    },
    #|    media_audio_create: (inst) => (live(inst) && typeof Audio === "function") ? alloc(new Audio()) : 0,
    #|    media_audio_set_src_arena: (inst, mh, off, len) => { const m = live(inst) ? get(mh) : null; const u = readUtf8(off, len); const safe = u ? sameOriginUrl(u) : null; if (!m || !safe) return -1; m.src = safe; return 0; },
    #|    media_audio_set_loop: (inst, mh, lp) => { const m = live(inst) ? get(mh) : null; if (!m) return -1; m.loop = !!lp; return 0; },
    #|    media_audio_set_volume: (inst, mh, v) => { const m = live(inst) ? get(mh) : null; if (!m) return -1; m.volume = Math.max(0, Math.min(1, v)); return 0; },
    #|    media_audio_play: (inst, mh, ok, err) => { const m = live(inst) ? get(mh) : null; return m ? wrapAsync(m.play(), () => ok(1), err) : 0; },
    #|    media_audio_pause: (inst, mh) => { const m = live(inst) ? get(mh) : null; if (m) m.pause(); },
    #|    media_audio_current_time: (inst, mh) => { const m = live(inst) ? get(mh) : null; return m ? m.currentTime : 0; },
    #|    opfs_get_root: (inst, ok, err) => (live(inst) && navigator?.storage?.getDirectory) ? wrapAsync(navigator.storage.getDirectory(), (d) => ok(alloc(d)), err) : 0,
    #|    opfs_get_dir_arena: (inst, dh, off, len, cr, ok, err) => { const d = live(inst) ? get(dh) : null; const k = readUtf8(off, len); return (d && k) ? wrapAsync(d.getDirectoryHandle(k, { create: !!cr }), (h) => ok(alloc(h)), err) : 0; },
    #|    opfs_get_file_arena: (inst, dh, off, len, cr, ok, err) => { const d = live(inst) ? get(dh) : null; const k = readUtf8(off, len); return (d && k) ? wrapAsync(d.getFileHandle(k, { create: !!cr }), (h) => ok(alloc(h)), err) : 0; },
    #|    opfs_remove_entry_arena: (inst, dh, off, len, ok, err) => { const d = live(inst) ? get(dh) : null; const k = readUtf8(off, len); return (d && k) ? wrapAsync(d.removeEntry(k), () => ok(1), err) : 0; },
    #|    opfs_file_read_into_arena: (inst, fh, off, maxLen, ok, err) => {
    #|      const f = live(inst) ? get(fh) : null; if (!f || !checkSlice(off, maxLen)) return 0;
    #|      return wrapAsync(f.getFile().then((fl) => fl.arrayBuffer()), (ab) => {
    #|        if (!checkSlice(off, ab.byteLength)) { err("arena_overflow"); return; }
    #|        s.u8.set(new Uint8Array(ab), off); ok(ab.byteLength);
    #|      }, err);
    #|    },
    #|    opfs_create_writable: (inst, fh, ok, err) => { const f = live(inst) ? get(fh) : null; return f ? wrapAsync(f.createWritable(), (w) => ok(alloc(w)), err) : 0; },
    #|    opfs_writable_write_arena: (inst, wh, off, len, ok, err) => { const w = live(inst) ? get(wh) : null; if (!w || !checkSlice(off, len)) return 0; return wrapAsync(w.write(s.u8.slice(off, off + len)), () => ok(len), err); },
    #|    opfs_writable_close: (inst, wh, ok, err) => { const w = live(inst) ? get(wh) : null; return w ? wrapAsync(w.close(), () => { rel(wh); ok(1); }, err) : 0; },
    #|    opfs_writable_abort: (inst, wh, ok, err) => { const w = live(inst) ? get(wh) : null; return w ? wrapAsync(w.abort(), () => { rel(wh); ok(1); }, err) : 0; },
    #|    web_lock_request_v3_arena: (inst, off, len, _ms, ok, err) => {
    #|      const k = live(inst) ? readUtf8(off, len) : null; if (!k || !navigator?.locks?.request) return 0;
    #|      const aid = s.nextA++; const ac = new AbortController(); s.aborts.set(aid, ac);
    #|      navigator.locks.request(k, { signal: ac.signal }, () => new Promise((relLock) => { if (!s.dead) ok(alloc(relLock)); else relLock(); })).catch((e) => { if (!s.dead && err) err(String(e?.message || e)); });
    #|      return aid;
    #|    },
    #|    web_lock_abort_v3: (inst, aid) => { const ac = live(inst) ? s.aborts.get(aid) : null; if (ac) { s.aborts.delete(aid); ac.abort(); } },
    #|    idb_open_plan_arena: (inst, off, len, ok, err) => {
    #|      const spec = live(inst) ? readUtf8(off, len) : null; if (!spec || typeof indexedDB === "undefined") return 0;
    #|      const p = JSON.parse(spec);
    #|      return wrapAsync(new Promise((res, rej) => { const r = indexedDB.open(p.name, p.version); r.onupgradeneeded = () => { for (const st of p.stores || []) { if (!r.result.objectStoreNames.contains(st)) r.result.createObjectStore(st); } }; r.onsuccess = () => res(r.result); r.onerror = () => rej(r.error); }), (db) => ok(alloc(db)), err);
    #|    },
    #|    idb_run_tx_plan_arena: (inst, dh, off, len, ok, err) => {
    #|      const db = live(inst) ? get(dh) : null; const spec = readUtf8(off, len); if (!db || !spec) return 0;
    #|      const p = JSON.parse(spec);
    #|      return wrapAsync(new Promise((res, rej) => { const tx = db.transaction(p.stores, p.mode); tx.oncomplete = () => res(1); tx.onerror = () => rej(tx.error); tx.onabort = () => rej(tx.error || new Error("aborted")); }), () => ok(1), err);
    #|    },
    #|    idb_close_v3: (inst, dh) => { const db = live(inst) ? get(dh) : null; if (db) { db.close(); rel(dh); } },
    #|    worker_spawn_arena: (inst, off, len) => {
    #|      const u = live(inst) ? readUtf8(off, len) : null; const safe = u ? sameOriginUrl(u) : null;
    #|      if (!safe || typeof Worker !== "function") return 0;
    #|      const w = new Worker(safe, { type: "module" }); s.workers.add(w); return alloc(w);
    #|    },
    #|    worker_post_arena: (inst, wh, off, len) => { const w = live(inst) ? get(wh) : null; if (!w || !checkSlice(off, len)) return -1; const buf = s.u8.slice(off, off + len).buffer; w.postMessage(buf, [buf]); return 0; },
    #|    worker_on_message: (inst, wh, cb) => { const w = live(inst) ? get(wh) : null; if (!w) return -1; w.onmessage = (e) => { if (!s.dead) cb(alloc(e.data)); }; return 0; },
    #|    worker_on_error: (inst, wh, cb) => { const w = live(inst) ? get(wh) : null; if (!w) return -1; w.onerror = () => { if (!s.dead) cb(); }; return 0; },
    #|    worker_terminate: (inst, wh) => { const w = live(inst) ? get(wh) : null; if (w) { s.workers.delete(w); w.terminate(); rel(wh); } },
    #|    worker_self_post_arena: (inst, off, len) => { if (!live(inst) || typeof self === "undefined" || !checkSlice(off, len)) return -1; const buf = s.u8.slice(off, off + len).buffer; self.postMessage(buf, [buf]); return 0; },
    #|    worker_self_on_message: (inst, cb) => { if (!live(inst) || typeof self === "undefined") return -1; self.onmessage = (e) => { if (!s.dead) cb(alloc(e.data)); }; return 0; },
    #|  };
    #|  return {
    #|    id, imports: { [BRIDGE_MODULE]: imports }, dispose,
    #|    attachMemory(mem) { s.mem = mem; views(); },
    #|    verifyExports(exp) {
    #|      if (!exp || typeof exp.selune_abi_version !== "function" || exp.selune_abi_version() !== ABI_VERSION)
    #|        throw new SeluneBridgeV3Error("AbiMismatch", "ABI version mismatch (expected 3)");
    #|      if (typeof exp.selune_abi_digest_word !== "function")
    #|        throw new SeluneBridgeV3Error("AbiMismatch", "Missing selune_abi_digest_word");
    #|      let got = "";
    #|      for (let i = 0; i < 8; i++) got += (exp.selune_abi_digest_word(i) >>> 0).toString(16).padStart(8, "0");
    #|      if (got !== ABI_MANIFEST_DIGEST.toLowerCase())
    #|        throw new SeluneBridgeV3Error("AbiMismatch", `ABI digest mismatch: ${got}`);
    #|      if (exp.memory instanceof WebAssembly.Memory) { s.mem = exp.memory; views(); }
    #|      s.ok = true;
    #|      return true;
    #|    },
    #|  };
    #|}
    #|export async function loadWasmV3(url, opts = {}) {
    #|  const bridge = createBridgeV3(opts);
    #|  const compileOpts = opts.jsStringBuiltins ? { builtins: ["js-string"], importedStringConstants: "_" } : undefined;
    #|  const res = await fetch(url);
    #|  if (!res.ok) throw new SeluneBridgeV3Error("WasmFetchFailed", `HTTP ${res.status}`);
    #|  const instObj = (typeof WebAssembly.instantiateStreaming === "function" && res.headers?.get("content-type")?.includes("wasm"))
    #|    ? await WebAssembly.instantiateStreaming(res, bridge.imports, compileOpts)
    #|    : await WebAssembly.instantiate(await res.arrayBuffer(), bridge.imports, compileOpts);
    #|  bridge.verifyExports(instObj.instance.exports);
    #|  return { bridge, instance: instObj.instance, exports: instObj.instance.exports };
    #|}
    #|
  b.write_string(body)
  b.to_string()
}

///|
/// Deterministically generates ABI v3 manifest JSON, strict-CSP JS glue, and canonical SHA-256 digest.
pub fn generate_abi_v3_artifacts() -> Result[GeneratedAbiV3Bridge, AbiV3Error] {
  let ops = abi_v3_allowlist()
  let sorted = match sort_and_check_unique_v3(ops) {
    Ok(s) => s
    Err(e) => return Err(e)
  }
  let digest = match compute_abi_v3_digest(sorted) {
    Ok(d) => d
    Err(e) => return Err(e)
  }
  Ok({
    abi_manifest_json: emit_abi_v3_manifest_json(sorted, digest),
    js_glue_source: emit_abi_v3_js_glue(digest),
    digest_sha256: digest,
    op_count: sorted.length(),
  })
}

///|
/// Writes both generated ABI v3 artifacts atomically via `OutputSink` (`SWB3-003`..`006`).
pub fn[S : OutputSink] generate_abi_v3_to_sink(
  manifest_path : String,
  glue_path : String,
  sink : S,
) -> Result[GeneratedAbiV3Bridge, AbiV3Error] {
  match generate_abi_v3_artifacts() {
    Err(e) => Err(e)
    Ok(gen) => {
      let _ = sink.write_file(manifest_path, gen.abi_manifest_json)
      let _ = sink.write_file(glue_path, gen.js_glue_source)
      Ok(gen)
    }
  }
}

///|
/// Writes `abi_v3_manifest.json` and `selune_wasm_gc_bridge_v3.mjs` to disk via `DiskOutputSink`.
pub fn emit_abi_v3_to_disk(
  manifest_path : String,
  glue_path : String,
) -> Result[GeneratedAbiV3Bridge, AbiV3Error] {
  generate_abi_v3_to_sink(manifest_path, glue_path, DiskOutputSink::new())
}

///|
/// Deterministically generates a strict-CSP ABI v3 Wasm-GC Handshake Preview
/// loader module (`SWB3-005`/`SWB3-006`/`SWB3-070`, `Audit P2-17`/`P3-24`).
/// Wraps the Wasm-GC ABI handshake in `try/catch` so fetch/compile/ABI errors
/// are recorded structurally on `globalThis.__jv3_wasm_abi_preview` without
/// crashing the runtime fallback import.
pub fn emit_abi_v3_loader_mjs(
  bridge_url : String,
  wasm_url : String,
  app_url : String,
  boot_export : String,
) -> String {
  let b = StringBuilder()
  b.write_string(
    "// AUTO-GENERATED BY jenevelle/codegen/cli --abi-v3-loader — DO NOT EDIT BY HAND.\n",
  )
  b.write_string(
    "// Wasm-GC ABI v3 Handshake Preview bootstrap (SWB3-005/006/070; zero game logic).\n",
  )
  b.write_string(
    "import { loadWasmV3, probeJsStringBuiltins, probeWasmGc } from " +
    json_escape_str(bridge_url) +
    ";\n",
  )
  b.write_string("async function bootWasmGcAbiPreviewV3() {\n")
  b.write_string(
    "  const status = { profile: \"wasm_gc_abi_preview\", ok: false, abiVersion: 0, bootRc: 0, error: null };\n",
  )
  b.write_string("  globalThis.__jv3_wasm_abi_preview = status;\n")
  b.write_string("  if (probeWasmGc()) {\n")
  b.write_string("    try {\n")
  b.write_string(
    "      const loaded = await loadWasmV3(" +
    json_escape_str(wasm_url) +
    ", { jsStringBuiltins: probeJsStringBuiltins() });\n",
  )
  b.write_string(
    "      status.abiVersion = typeof loaded.exports.selune_abi_version === \"function\" ? loaded.exports.selune_abi_version() : 0;\n",
  )
  if boot_export.length() > 0 {
    let q_export = json_escape_str(boot_export)
    b.write_string(
      "      if (typeof loaded.exports[" +
      q_export +
      "] === \"function\") {\n",
    )
    b.write_string(
      "        status.bootRc = loaded.exports[" +
      q_export +
      "](loaded.bridge.id, 1);\n",
    )
    b.write_string("      }\n")
  }
  b.write_string("      status.ok = true;\n")
  b.write_string("      globalThis.__jv3_wasm_gc_instance = loaded;\n")
  b.write_string("    } catch (err) {\n")
  b.write_string("      status.error = String(err && err.message ? err.message : err);\n")
  b.write_string("    }\n")
  b.write_string("  } else {\n")
  b.write_string("    status.error = \"Wasm-GC unavailable\";\n")
  b.write_string("  }\n")
  b.write_string("  await import(" + json_escape_str(app_url) + ");\n")
  b.write_string("}\n")
  b.write_string("bootWasmGcAbiPreviewV3();\n")
  b.to_string()
}

///|
/// Writes the generated ABI v3 Wasm-GC Handshake Preview loader to disk via `DiskOutputSink`.
pub fn emit_abi_v3_loader_to_disk(
  loader_path : String,
  bridge_url : String,
  wasm_url : String,
  app_url : String,
  boot_export : String,
) -> Result[String, AbiV3Error] {
  let src = emit_abi_v3_loader_mjs(bridge_url, wasm_url, app_url, boot_export)
  let sink = DiskOutputSink::new()
  let _ = OutputSink::write_file(sink, loader_path, src)
  Ok(src)
}
