# Wasm-GC wiring gaps for ABI v3 (`selune.web.v3`)

Task W1-04-WIRING-GAP-INVENTORY. Tree: commit `2af2a47`, `HEAD^{tree}` `a0a413991b9371e8df71970f74a47232b5b8e122`. The working tree has 46 type-change entries (`T`), all under `libs/crypto_curve/`, none in the files read here. Evidence tier: L0 empirical. Measured 2026-12-09.

## Summary

- The JS glue imports object has **123** ops. The ABI v3 manifest has **123** operations. They are the same 123 names: no op is in one and not the other.
- MoonBit wasm-gc `extern "wasm"` declarations against module `selune.web.v3` exist for **12** of the 123 ops, all in `libs/jenevelle/opfs/opfs_wasm_gc.mbt` (OPFS, Web Locks and `handle_release_v3`). **111** ops have no MoonBit declaration. These match Seat A's figures (123 and 12).
- A 320x200 frame loop (software framebuffer uploaded to a texture each frame and drawn as one quad) needs **33** ops. Of those, **1** have a MoonBit declaration (`handle_release_v3`). Another 17 ops are optional (input, teardown, diagnostics, or the framebuffer-blit path).
- `src/web_api_wasm_gc.mbt` binds the older module `selune.web.v2` (110 imports), not v3. The v3 generator emits only the manifest and the JS glue. It emits no MoonBit extern file.

## Sources

| File | SHA-256 |
|---|---|
| `games/selunecraft/web/selune_wasm_gc_bridge_v3.mjs` (JS glue; byte-identical to `libs/jenevelle/wasm_bridge/glue/selune_wasm_gc_bridge_v3.mjs` and `site/play/selune_wasm_gc_bridge_v3.mjs`, checked with `cmp`) | `f5ef42d8a685ac8dd073218eb0d8b4753c5a9eae0268625bdac759df26fb3ef2` |
| `libs/jenevelle/wasm_bridge/glue/abi_v3_manifest.json` (ABI manifest, digest input) | `14f82e933307583f4e4a75010ccb8b12ca3fda22b98cd963fc410964b64b7e4c` |
| `libs/jenevelle/codegen/abi_v3.mbt` (v3 generator) | `3f3b95f0c458382114cb2c611c8b2a6bc4d4cb58940b1aebcaf96e923825655b` |
| `libs/jenevelle/src/web_api_wasm_gc.mbt` (v2 wasm-gc API, generated) | `bc4c4b961e9e374ab9b4cc8d8c07220587d54240ff42c126fc26823baec7638d` |

## Op table

Column "MoonBit extern" lists `extern "wasm" ... = "selune.web.v3" "<op>"` declarations found in every `.mbt` file of the cell that contains `extern "wasm"`. Column "Generator" names the allowlist entry (which feeds the manifest and the digest) and the glue body emitted as a raw string inside `emit_abi_v3_js_glue` (`libs/jenevelle/codegen/abi_v3.mbt:525`). Column "320x200 frame loop" is a judgement for the minimal path: one WebGL2 context, one RGBA texture of 320x200 updated each frame with `gl_tex_sub_image_2d_arena`, one full-screen quad, one `requestAnimationFrame` chain.

| # | Op | Interface | MoonBit extern (file:line) | Generator (libs/jenevelle/codegen) | 320x200 frame loop |
|---|---|---|---|---|---|
| 1 | `bridge_handshake_v3` | BridgeLifecycle | none | `abi_v3_allowlist` (abi_v3.mbt:113); `emit_abi_v3_js_glue` (abi_v3.mbt:616) | yes |
| 2 | `bridge_dispose_v3` | BridgeLifecycle | none | `abi_v3_allowlist` (abi_v3.mbt:114); `emit_abi_v3_js_glue` (abi_v3.mbt:617) | yes |
| 3 | `handle_retain_v3` | BridgeLifecycle | none | `abi_v3_allowlist` (abi_v3.mbt:115); `emit_abi_v3_js_glue` (abi_v3.mbt:618) | no |
| 4 | `handle_release_v3` | BridgeLifecycle | `libs/jenevelle/opfs/opfs_wasm_gc.mbt:8` | `abi_v3_allowlist` (abi_v3.mbt:116); `emit_abi_v3_js_glue` (abi_v3.mbt:619) | yes |
| 5 | `arena_register` | StagingArena | none | `abi_v3_allowlist` (abi_v3.mbt:117); `emit_abi_v3_js_glue` (abi_v3.mbt:620) | yes |
| 6 | `canvas_get_context_webgl2` | HTMLCanvasElement | none | `abi_v3_allowlist` (abi_v3.mbt:120); `emit_abi_v3_js_glue` (abi_v3.mbt:624) | yes |
| 7 | `canvas_set_size` | HTMLCanvasElement | none | `abi_v3_allowlist` (abi_v3.mbt:121); `emit_abi_v3_js_glue` (abi_v3.mbt:629) | yes |
| 8 | `canvas_get_rect` | HTMLCanvasElement | none | `abi_v3_allowlist` (abi_v3.mbt:122); `emit_abi_v3_js_glue` (abi_v3.mbt:630) | optional (CSS-pixel to 320x200 mapping for pointer input) |
| 9 | `canvas_request_pointer_lock` | HTMLCanvasElement | none | `abi_v3_allowlist` (abi_v3.mbt:123); `emit_abi_v3_js_glue` (abi_v3.mbt:635) | no |
| 10 | `canvas_exit_pointer_lock` | HTMLCanvasElement | none | `abi_v3_allowlist` (abi_v3.mbt:124); `emit_abi_v3_js_glue` (abi_v3.mbt:636) | no |
| 11 | `canvas_pointer_lock_active` | HTMLCanvasElement | none | `abi_v3_allowlist` (abi_v3.mbt:125); `emit_abi_v3_js_glue` (abi_v3.mbt:637) | no |
| 12 | `offscreen_canvas_create` | OffscreenCanvas | none | `abi_v3_allowlist` (abi_v3.mbt:126); `emit_abi_v3_js_glue` (abi_v3.mbt:638) | no |
| 13 | `offscreen_canvas_transfer` | OffscreenCanvas | none | `abi_v3_allowlist` (abi_v3.mbt:127); `emit_abi_v3_js_glue` (abi_v3.mbt:639) | no |
| 14 | `canvas_add_pointer_listener` | PointerEvent | none | `abi_v3_allowlist` (abi_v3.mbt:128); `emit_abi_v3_js_glue` (abi_v3.mbt:640) | optional (mouse input) |
| 15 | `canvas_add_key_listener` | KeyboardEvent | none | `abi_v3_allowlist` (abi_v3.mbt:129); `emit_abi_v3_js_glue` (abi_v3.mbt:646) | optional (keyboard input) |
| 16 | `canvas_remove_listener` | HTMLCanvasElement | none | `abi_v3_allowlist` (abi_v3.mbt:130); `emit_abi_v3_js_glue` (abi_v3.mbt:652) | optional (input teardown) |
| 17 | `raf_request` | WindowAnimationFrame | none | `abi_v3_allowlist` (abi_v3.mbt:131); `emit_abi_v3_js_glue` (abi_v3.mbt:653) | yes |
| 18 | `raf_cancel` | WindowAnimationFrame | none | `abi_v3_allowlist` (abi_v3.mbt:132); `emit_abi_v3_js_glue` (abi_v3.mbt:654) | yes |
| 19 | `gl_viewport` | WebGL2RenderingContext | none | `abi_v3_allowlist` (abi_v3.mbt:135); `emit_abi_v3_js_glue` (abi_v3.mbt:655) | yes |
| 20 | `gl_clear_color` | WebGL2RenderingContext | none | `abi_v3_allowlist` (abi_v3.mbt:136); `emit_abi_v3_js_glue` (abi_v3.mbt:656) | optional (clear colour; default is black) |
| 21 | `gl_clear` | WebGL2RenderingContext | none | `abi_v3_allowlist` (abi_v3.mbt:137); `emit_abi_v3_js_glue` (abi_v3.mbt:657) | yes |
| 22 | `gl_enable` | WebGL2RenderingContext | none | `abi_v3_allowlist` (abi_v3.mbt:138); `emit_abi_v3_js_glue` (abi_v3.mbt:658) | no |
| 23 | `gl_disable` | WebGL2RenderingContext | none | `abi_v3_allowlist` (abi_v3.mbt:139); `emit_abi_v3_js_glue` (abi_v3.mbt:659) | no |
| 24 | `gl_blend_func` | WebGL2RenderingContext | none | `abi_v3_allowlist` (abi_v3.mbt:140); `emit_abi_v3_js_glue` (abi_v3.mbt:660) | no |
| 25 | `gl_depth_func` | WebGL2RenderingContext | none | `abi_v3_allowlist` (abi_v3.mbt:141); `emit_abi_v3_js_glue` (abi_v3.mbt:661) | no |
| 26 | `gl_depth_mask` | WebGL2RenderingContext | none | `abi_v3_allowlist` (abi_v3.mbt:142); `emit_abi_v3_js_glue` (abi_v3.mbt:662) | no |
| 27 | `gl_create_shader` | WebGL2RenderingContext | none | `abi_v3_allowlist` (abi_v3.mbt:143); `emit_abi_v3_js_glue` (abi_v3.mbt:663) | yes |
| 28 | `gl_shader_source_arena` | WebGL2RenderingContext | none | `abi_v3_allowlist` (abi_v3.mbt:144); `emit_abi_v3_js_glue` (abi_v3.mbt:664) | yes |
| 29 | `gl_compile_shader` | WebGL2RenderingContext | none | `abi_v3_allowlist` (abi_v3.mbt:145); `emit_abi_v3_js_glue` (abi_v3.mbt:665) | yes |
| 30 | `gl_create_program` | WebGL2RenderingContext | none | `abi_v3_allowlist` (abi_v3.mbt:146); `emit_abi_v3_js_glue` (abi_v3.mbt:666) | yes |
| 31 | `gl_attach_shader` | WebGL2RenderingContext | none | `abi_v3_allowlist` (abi_v3.mbt:147); `emit_abi_v3_js_glue` (abi_v3.mbt:667) | yes |
| 32 | `gl_link_program` | WebGL2RenderingContext | none | `abi_v3_allowlist` (abi_v3.mbt:148); `emit_abi_v3_js_glue` (abi_v3.mbt:668) | yes |
| 33 | `gl_use_program` | WebGL2RenderingContext | none | `abi_v3_allowlist` (abi_v3.mbt:149); `emit_abi_v3_js_glue` (abi_v3.mbt:669) | yes |
| 34 | `gl_get_uniform_location_arena` | WebGL2RenderingContext | none | `abi_v3_allowlist` (abi_v3.mbt:150); `emit_abi_v3_js_glue` (abi_v3.mbt:670) | yes |
| 35 | `gl_create_buffer` | WebGL2RenderingContext | none | `abi_v3_allowlist` (abi_v3.mbt:151); `emit_abi_v3_js_glue` (abi_v3.mbt:671) | yes |
| 36 | `gl_bind_buffer` | WebGL2RenderingContext | none | `abi_v3_allowlist` (abi_v3.mbt:152); `emit_abi_v3_js_glue` (abi_v3.mbt:672) | yes |
| 37 | `gl_buffer_data_arena` | WebGL2RenderingContext | none | `abi_v3_allowlist` (abi_v3.mbt:153); `emit_abi_v3_js_glue` (abi_v3.mbt:673) | yes |
| 38 | `gl_buffer_sub_data_arena` | WebGL2RenderingContext | none | `abi_v3_allowlist` (abi_v3.mbt:154); `emit_abi_v3_js_glue` (abi_v3.mbt:674) | no |
| 39 | `gl_delete_buffer` | WebGL2RenderingContext | none | `abi_v3_allowlist` (abi_v3.mbt:155); `emit_abi_v3_js_glue` (abi_v3.mbt:675) | optional (teardown) |
| 40 | `gl_create_vertex_array` | WebGL2RenderingContext | none | `abi_v3_allowlist` (abi_v3.mbt:156); `emit_abi_v3_js_glue` (abi_v3.mbt:676) | yes |
| 41 | `gl_bind_vertex_array` | WebGL2RenderingContext | none | `abi_v3_allowlist` (abi_v3.mbt:157); `emit_abi_v3_js_glue` (abi_v3.mbt:677) | yes |
| 42 | `gl_vertex_attrib_pointer` | WebGL2RenderingContext | none | `abi_v3_allowlist` (abi_v3.mbt:158); `emit_abi_v3_js_glue` (abi_v3.mbt:678) | yes |
| 43 | `gl_vertex_attrib_i_pointer` | WebGL2RenderingContext | none | `abi_v3_allowlist` (abi_v3.mbt:159); `emit_abi_v3_js_glue` (abi_v3.mbt:679) | no |
| 44 | `gl_vertex_attrib_divisor` | WebGL2RenderingContext | none | `abi_v3_allowlist` (abi_v3.mbt:160); `emit_abi_v3_js_glue` (abi_v3.mbt:680) | no |
| 45 | `gl_enable_vertex_attrib_array` | WebGL2RenderingContext | none | `abi_v3_allowlist` (abi_v3.mbt:161); `emit_abi_v3_js_glue` (abi_v3.mbt:681) | yes |
| 46 | `gl_delete_vertex_array` | WebGL2RenderingContext | none | `abi_v3_allowlist` (abi_v3.mbt:162); `emit_abi_v3_js_glue` (abi_v3.mbt:682) | optional (teardown) |
| 47 | `gl_create_texture` | WebGL2RenderingContext | none | `abi_v3_allowlist` (abi_v3.mbt:163); `emit_abi_v3_js_glue` (abi_v3.mbt:683) | yes |
| 48 | `gl_active_texture` | WebGL2RenderingContext | none | `abi_v3_allowlist` (abi_v3.mbt:164); `emit_abi_v3_js_glue` (abi_v3.mbt:684) | yes |
| 49 | `gl_bind_texture` | WebGL2RenderingContext | none | `abi_v3_allowlist` (abi_v3.mbt:165); `emit_abi_v3_js_glue` (abi_v3.mbt:685) | yes |
| 50 | `gl_tex_image_2d_arena` | WebGL2RenderingContext | none | `abi_v3_allowlist` (abi_v3.mbt:166); `emit_abi_v3_js_glue` (abi_v3.mbt:686) | yes |
| 51 | `gl_tex_sub_image_2d_arena` | WebGL2RenderingContext | none | `abi_v3_allowlist` (abi_v3.mbt:167); `emit_abi_v3_js_glue` (abi_v3.mbt:687) | yes |
| 52 | `gl_tex_parameter_i` | WebGL2RenderingContext | none | `abi_v3_allowlist` (abi_v3.mbt:168); `emit_abi_v3_js_glue` (abi_v3.mbt:688) | yes |
| 53 | `gl_delete_texture` | WebGL2RenderingContext | none | `abi_v3_allowlist` (abi_v3.mbt:169); `emit_abi_v3_js_glue` (abi_v3.mbt:689) | optional (teardown) |
| 54 | `gl_create_framebuffer` | WebGL2RenderingContext | none | `abi_v3_allowlist` (abi_v3.mbt:170); `emit_abi_v3_js_glue` (abi_v3.mbt:690) | optional (other path: blit an FBO instead of drawing a quad) |
| 55 | `gl_bind_framebuffer` | WebGL2RenderingContext | none | `abi_v3_allowlist` (abi_v3.mbt:171); `emit_abi_v3_js_glue` (abi_v3.mbt:691) | optional (other path: FBO blit) |
| 56 | `gl_framebuffer_texture_2d` | WebGL2RenderingContext | none | `abi_v3_allowlist` (abi_v3.mbt:172); `emit_abi_v3_js_glue` (abi_v3.mbt:692) | optional (other path: FBO blit) |
| 57 | `gl_check_framebuffer_status` | WebGL2RenderingContext | none | `abi_v3_allowlist` (abi_v3.mbt:173); `emit_abi_v3_js_glue` (abi_v3.mbt:693) | optional (other path: FBO blit) |
| 58 | `gl_blit_framebuffer` | WebGL2RenderingContext | none | `abi_v3_allowlist` (abi_v3.mbt:174); `emit_abi_v3_js_glue` (abi_v3.mbt:694) | optional (other path: nearest-filter upscale blit) |
| 59 | `gl_delete_framebuffer` | WebGL2RenderingContext | none | `abi_v3_allowlist` (abi_v3.mbt:175); `emit_abi_v3_js_glue` (abi_v3.mbt:695) | optional (other path: FBO blit) |
| 60 | `gl_uniform_1i` | WebGL2RenderingContext | none | `abi_v3_allowlist` (abi_v3.mbt:176); `emit_abi_v3_js_glue` (abi_v3.mbt:696) | yes |
| 61 | `gl_uniform_1f` | WebGL2RenderingContext | none | `abi_v3_allowlist` (abi_v3.mbt:177); `emit_abi_v3_js_glue` (abi_v3.mbt:697) | optional (time or fade uniform) |
| 62 | `gl_uniform_f32v_arena` | WebGL2RenderingContext | none | `abi_v3_allowlist` (abi_v3.mbt:178); `emit_abi_v3_js_glue` (abi_v3.mbt:698) | no |
| 63 | `gl_uniform_mat4_arena` | WebGL2RenderingContext | none | `abi_v3_allowlist` (abi_v3.mbt:179); `emit_abi_v3_js_glue` (abi_v3.mbt:708) | no |
| 64 | `gl_draw_arrays` | WebGL2RenderingContext | none | `abi_v3_allowlist` (abi_v3.mbt:180); `emit_abi_v3_js_glue` (abi_v3.mbt:709) | yes |
| 65 | `gl_draw_arrays_instanced` | WebGL2RenderingContext | none | `abi_v3_allowlist` (abi_v3.mbt:181); `emit_abi_v3_js_glue` (abi_v3.mbt:710) | no |
| 66 | `gl_draw_elements` | WebGL2RenderingContext | none | `abi_v3_allowlist` (abi_v3.mbt:182); `emit_abi_v3_js_glue` (abi_v3.mbt:711) | no |
| 67 | `gl_get_error` | WebGL2RenderingContext | none | `abi_v3_allowlist` (abi_v3.mbt:183); `emit_abi_v3_js_glue` (abi_v3.mbt:712) | optional (debug checks) |
| 68 | `gl_is_context_lost` | WebGL2RenderingContext | none | `abi_v3_allowlist` (abi_v3.mbt:184); `emit_abi_v3_js_glue` (abi_v3.mbt:713) | optional (context-loss recovery) |
| 69 | `gl_has_extension_arena` | WebGL2RenderingContext | none | `abi_v3_allowlist` (abi_v3.mbt:185); `emit_abi_v3_js_glue` (abi_v3.mbt:714) | no |
| 70 | `audio_ctx_create` | AudioContext | none | `abi_v3_allowlist` (abi_v3.mbt:188); `emit_abi_v3_js_glue` (abi_v3.mbt:715) | no |
| 71 | `audio_ctx_resume` | AudioContext | none | `abi_v3_allowlist` (abi_v3.mbt:189); `emit_abi_v3_js_glue` (abi_v3.mbt:716) | no |
| 72 | `audio_ctx_suspend` | AudioContext | none | `abi_v3_allowlist` (abi_v3.mbt:190); `emit_abi_v3_js_glue` (abi_v3.mbt:717) | no |
| 73 | `audio_ctx_close` | AudioContext | none | `abi_v3_allowlist` (abi_v3.mbt:191); `emit_abi_v3_js_glue` (abi_v3.mbt:718) | no |
| 74 | `audio_ctx_state` | AudioContext | none | `abi_v3_allowlist` (abi_v3.mbt:192); `emit_abi_v3_js_glue` (abi_v3.mbt:719) | no |
| 75 | `audio_ctx_current_time` | AudioContext | none | `abi_v3_allowlist` (abi_v3.mbt:193); `emit_abi_v3_js_glue` (abi_v3.mbt:720) | no |
| 76 | `audio_ctx_decode_arena` | AudioContext | none | `abi_v3_allowlist` (abi_v3.mbt:194); `emit_abi_v3_js_glue` (abi_v3.mbt:721) | no |
| 77 | `audio_create_gain` | AudioNode | none | `abi_v3_allowlist` (abi_v3.mbt:195); `emit_abi_v3_js_glue` (abi_v3.mbt:722) | no |
| 78 | `audio_create_buffer_source` | AudioNode | none | `abi_v3_allowlist` (abi_v3.mbt:196); `emit_abi_v3_js_glue` (abi_v3.mbt:723) | no |
| 79 | `audio_create_panner` | AudioNode | none | `abi_v3_allowlist` (abi_v3.mbt:197); `emit_abi_v3_js_glue` (abi_v3.mbt:724) | no |
| 80 | `audio_create_compressor` | AudioNode | none | `abi_v3_allowlist` (abi_v3.mbt:198); `emit_abi_v3_js_glue` (abi_v3.mbt:725) | no |
| 81 | `audio_create_biquad` | AudioNode | none | `abi_v3_allowlist` (abi_v3.mbt:199); `emit_abi_v3_js_glue` (abi_v3.mbt:726) | no |
| 82 | `audio_create_media_element_source` | AudioNode | none | `abi_v3_allowlist` (abi_v3.mbt:200); `emit_abi_v3_js_glue` (abi_v3.mbt:727) | no |
| 83 | `audio_node_connect` | AudioNode | none | `abi_v3_allowlist` (abi_v3.mbt:201); `emit_abi_v3_js_glue` (abi_v3.mbt:728) | no |
| 84 | `audio_node_disconnect` | AudioNode | none | `abi_v3_allowlist` (abi_v3.mbt:202); `emit_abi_v3_js_glue` (abi_v3.mbt:729) | no |
| 85 | `audio_param_set_value` | AudioParam | none | `abi_v3_allowlist` (abi_v3.mbt:203); `emit_abi_v3_js_glue` (abi_v3.mbt:730) | no |
| 86 | `audio_param_set_value_at_time` | AudioParam | none | `abi_v3_allowlist` (abi_v3.mbt:204); `emit_abi_v3_js_glue` (abi_v3.mbt:731) | no |
| 87 | `audio_param_linear_ramp` | AudioParam | none | `abi_v3_allowlist` (abi_v3.mbt:205); `emit_abi_v3_js_glue` (abi_v3.mbt:732) | no |
| 88 | `audio_param_exp_ramp` | AudioParam | none | `abi_v3_allowlist` (abi_v3.mbt:206); `emit_abi_v3_js_glue` (abi_v3.mbt:733) | no |
| 89 | `audio_param_cancel_scheduled` | AudioParam | none | `abi_v3_allowlist` (abi_v3.mbt:207); `emit_abi_v3_js_glue` (abi_v3.mbt:734) | no |
| 90 | `audio_source_set_buffer` | AudioNode | none | `abi_v3_allowlist` (abi_v3.mbt:208); `emit_abi_v3_js_glue` (abi_v3.mbt:735) | no |
| 91 | `audio_source_set_loop` | AudioNode | none | `abi_v3_allowlist` (abi_v3.mbt:209); `emit_abi_v3_js_glue` (abi_v3.mbt:736) | no |
| 92 | `audio_source_start` | AudioNode | none | `abi_v3_allowlist` (abi_v3.mbt:210); `emit_abi_v3_js_glue` (abi_v3.mbt:737) | no |
| 93 | `audio_source_stop` | AudioNode | none | `abi_v3_allowlist` (abi_v3.mbt:211); `emit_abi_v3_js_glue` (abi_v3.mbt:738) | no |
| 94 | `audio_source_on_ended` | AudioNode | none | `abi_v3_allowlist` (abi_v3.mbt:212); `emit_abi_v3_js_glue` (abi_v3.mbt:739) | no |
| 95 | `audio_listener_set_pose_arena` | AudioContext | none | `abi_v3_allowlist` (abi_v3.mbt:213); `emit_abi_v3_js_glue` (abi_v3.mbt:740) | no |
| 96 | `media_audio_create` | HTMLMediaElement | none | `abi_v3_allowlist` (abi_v3.mbt:214); `emit_abi_v3_js_glue` (abi_v3.mbt:747) | no |
| 97 | `media_audio_set_src_arena` | HTMLMediaElement | none | `abi_v3_allowlist` (abi_v3.mbt:215); `emit_abi_v3_js_glue` (abi_v3.mbt:748) | no |
| 98 | `media_audio_set_loop` | HTMLMediaElement | none | `abi_v3_allowlist` (abi_v3.mbt:216); `emit_abi_v3_js_glue` (abi_v3.mbt:749) | no |
| 99 | `media_audio_set_volume` | HTMLMediaElement | none | `abi_v3_allowlist` (abi_v3.mbt:217); `emit_abi_v3_js_glue` (abi_v3.mbt:750) | no |
| 100 | `media_audio_play` | HTMLMediaElement | none | `abi_v3_allowlist` (abi_v3.mbt:218); `emit_abi_v3_js_glue` (abi_v3.mbt:751) | no |
| 101 | `media_audio_pause` | HTMLMediaElement | none | `abi_v3_allowlist` (abi_v3.mbt:219); `emit_abi_v3_js_glue` (abi_v3.mbt:752) | no |
| 102 | `media_audio_current_time` | HTMLMediaElement | none | `abi_v3_allowlist` (abi_v3.mbt:220); `emit_abi_v3_js_glue` (abi_v3.mbt:753) | no |
| 103 | `opfs_get_root` | FileSystemDirectoryHandle | `libs/jenevelle/opfs/opfs_wasm_gc.mbt:15` | `abi_v3_allowlist` (abi_v3.mbt:223); `emit_abi_v3_js_glue` (abi_v3.mbt:754) | no |
| 104 | `opfs_get_dir_arena` | FileSystemDirectoryHandle | `libs/jenevelle/opfs/opfs_wasm_gc.mbt:26` | `abi_v3_allowlist` (abi_v3.mbt:224); `emit_abi_v3_js_glue` (abi_v3.mbt:755) | no |
| 105 | `opfs_get_file_arena` | FileSystemDirectoryHandle | `libs/jenevelle/opfs/opfs_wasm_gc.mbt:37` | `abi_v3_allowlist` (abi_v3.mbt:225); `emit_abi_v3_js_glue` (abi_v3.mbt:756) | no |
| 106 | `opfs_remove_entry_arena` | FileSystemDirectoryHandle | `libs/jenevelle/opfs/opfs_wasm_gc.mbt:47` | `abi_v3_allowlist` (abi_v3.mbt:226); `emit_abi_v3_js_glue` (abi_v3.mbt:757) | no |
| 107 | `opfs_file_read_into_arena` | FileSystemFileHandle | `libs/jenevelle/opfs/opfs_wasm_gc.mbt:57` | `abi_v3_allowlist` (abi_v3.mbt:227); `emit_abi_v3_js_glue` (abi_v3.mbt:758) | no |
| 108 | `opfs_create_writable` | FileSystemFileHandle | `libs/jenevelle/opfs/opfs_wasm_gc.mbt:65` | `abi_v3_allowlist` (abi_v3.mbt:228); `emit_abi_v3_js_glue` (abi_v3.mbt:765) | no |
| 109 | `opfs_writable_write_arena` | FileSystemWritableFileStream | `libs/jenevelle/opfs/opfs_wasm_gc.mbt:75` | `abi_v3_allowlist` (abi_v3.mbt:229); `emit_abi_v3_js_glue` (abi_v3.mbt:766) | no |
| 110 | `opfs_writable_close` | FileSystemWritableFileStream | `libs/jenevelle/opfs/opfs_wasm_gc.mbt:83` | `abi_v3_allowlist` (abi_v3.mbt:230); `emit_abi_v3_js_glue` (abi_v3.mbt:767) | no |
| 111 | `opfs_writable_abort` | FileSystemWritableFileStream | `libs/jenevelle/opfs/opfs_wasm_gc.mbt:91` | `abi_v3_allowlist` (abi_v3.mbt:231); `emit_abi_v3_js_glue` (abi_v3.mbt:768) | no |
| 112 | `web_lock_request_v3_arena` | LockManager | `libs/jenevelle/opfs/opfs_wasm_gc.mbt:101` | `abi_v3_allowlist` (abi_v3.mbt:232); `emit_abi_v3_js_glue` (abi_v3.mbt:769) | no |
| 113 | `web_lock_abort_v3` | LockManager | `libs/jenevelle/opfs/opfs_wasm_gc.mbt:104` | `abi_v3_allowlist` (abi_v3.mbt:233); `emit_abi_v3_js_glue` (abi_v3.mbt:775) | no |
| 114 | `idb_open_plan_arena` | IDBFactory | none | `abi_v3_allowlist` (abi_v3.mbt:236); `emit_abi_v3_js_glue` (abi_v3.mbt:776) | no |
| 115 | `idb_run_tx_plan_arena` | IDBFactory | none | `abi_v3_allowlist` (abi_v3.mbt:237); `emit_abi_v3_js_glue` (abi_v3.mbt:781) | no |
| 116 | `idb_close_v3` | IDBFactory | none | `abi_v3_allowlist` (abi_v3.mbt:238); `emit_abi_v3_js_glue` (abi_v3.mbt:786) | no |
| 117 | `worker_spawn_arena` | Worker | none | `abi_v3_allowlist` (abi_v3.mbt:241); `emit_abi_v3_js_glue` (abi_v3.mbt:787) | no |
| 118 | `worker_post_arena` | Worker | none | `abi_v3_allowlist` (abi_v3.mbt:242); `emit_abi_v3_js_glue` (abi_v3.mbt:792) | no |
| 119 | `worker_on_message` | Worker | none | `abi_v3_allowlist` (abi_v3.mbt:243); `emit_abi_v3_js_glue` (abi_v3.mbt:793) | no |
| 120 | `worker_on_error` | Worker | none | `abi_v3_allowlist` (abi_v3.mbt:244); `emit_abi_v3_js_glue` (abi_v3.mbt:794) | no |
| 121 | `worker_terminate` | Worker | none | `abi_v3_allowlist` (abi_v3.mbt:245); `emit_abi_v3_js_glue` (abi_v3.mbt:795) | no |
| 122 | `worker_self_post_arena` | DedicatedWorkerGlobalScope | none | `abi_v3_allowlist` (abi_v3.mbt:246); `emit_abi_v3_js_glue` (abi_v3.mbt:796) | no |
| 123 | `worker_self_on_message` | DedicatedWorkerGlobalScope | none | `abi_v3_allowlist` (abi_v3.mbt:247); `emit_abi_v3_js_glue` (abi_v3.mbt:797) | no |

## Who owns `src/web_api_wasm_gc.mbt`, and how the digest binds it

- The file is generated. Its header reads "GENERATED FILE — DO NOT EDIT BY HAND", source `libs/jenevelle/idl/jenevelle.webidl`, generator `libs/jenevelle/codegen` (`SWB2-001..003`).
- Emitter: `generate_wasm_gc_bridge` (`libs/jenevelle/codegen/wasm_gc_gen.mbt:2312`) calls `emit_wasm_gc_mbt_prelude` (:1056) and `emit_wasm_gc_mbt_op` (:1100) per IDL op. Disk writer `emit_wasm_gc_bridge_to_disk` (:2529), reached from `generator.mbt:1237` and `codegen/cli/main.mbt:66`.
- Drift guard: the test in `libs/jenevelle/codegen/wasm_gc_gen_wbtest.mbt:377-410` regenerates from the IDL and asserts that `src/web_api_wasm_gc.mbt`, `wasm_bridge/glue/abi_manifest.json` and `wasm_bridge/glue/selune_wasm_gc_bridge.mjs` equal the generator output byte for byte, and that `src/wasm_bridge.mbt` contains `wasm_bridge_abi_digest_sha256` equal to `compute_abi_manifest_digest` (`wasm_gc_gen.mbt:1006`, the v2 import-table digest). A hand edit to the file fails that test. New wiring must go into the generator, not the file.
- The file binds module `selune.web.v2`: 110 lines `= "selune.web.v2" "<op>"`, zero `selune.web.v3` imports. Last commit touching it or `wasm_gc_gen.mbt`: `1c8219d` (v0.2.0).
- The v3 digest (`53f9f56ef69046de266225634df7b70c90a01b874f35e39f51c3e94f87f28846`) binds only the manifest and the glue: `generate_abi_v3_artifacts` (`abi_v3.mbt:835`) sorts `abi_v3_allowlist`, encodes the preimage (`encode_abi_v3_preimage`, :448: domain `selune.web.v3/abi-manifest\0`, then per record len-prefixed kind, u32be 7, seven len-prefixed fields) and writes it into both outputs. At load, the glue's `verifyExports` (`abi_v3.mbt:805-810`) reads 8 words from the module export `selune_abi_digest_word` and rejects a mismatch with `AbiMismatch`.
- On the MoonBit side those 8 words are hand-typed constants: `games/selunecraft/src/web_v3/app/wasm_exports.mbt:14-25` and `games/selunecraft/src/web_v3/worker_entry/main.mbt:17-27`, pinned by `app_v3_wbtest.mbt:13` (word 0 only). Nothing regenerates them from the allowlist.
- Gap: `abi_v3_wbtest.mbt` checks determinism and digest sensitivity, but no test compares `abi_v3_manifest.json` or the v3 glue on disk with the generator output (no `read_text_file` in that test), unlike the v2 drift test.

## What v0.6.0 notes and receipts list as missing for wasm-gc

- `docs/SELUNECRAFT-V3-RELEASE-NOTES.md:29`: the Wasm-GC shell (`index_wasm_gc.html`) does not play the game through Wasm. The generated loader `selunecraft_loader_v3.mjs` instantiates `selunecraft_app_wasm_gc.wasm`, runs the handshake and `selune_app_wasm_gc_boot`, then imports the JS build `selunecraft_app_mbt.mjs` unconditionally. The frame loop is JavaScript in both shells.
- Same file, line 78, listed as not delivered: "An interactive frame loop that runs in Wasm-GC (`wasmGcFrameLoopAttested: false`)". Line 80: GA sign-off held pending, among others, the "Wasm-GC scope decision".
- Same file, line 19: the default JS application never loads the bridge, so the digest check does not guard it.
- Receipt `games/selunecraft/spec/receipts/children/verify-web-v3.json:92`: `"wasmGcFrameLoopAttested": false` (profile `wasm_gc_abi_preview`, entry page `index_wasm_gc.html`). This is a historical receipt; it was not re-run on this tree.
- `docs/SELUNE-V060-RELEASE-NOTES.md` lists no wasm-gc gap for `libs/jenevelle`. It reports compile and test success on `wasm-gc` (lines 5, 54) and leaves hardware GPU and a second browser engine `unknown` (line 56). No `CHANGELOG` file exists in the cell.

## Headless browser for a frame-loop receipt

Checked without launching any browser and without installing anything.

- `~/.cache/ms-playwright`: `chromium-1248`, `chromium_headless_shell-1248`, `firefox-1555`, `webkit-2370`, `ffmpeg-1013`. `chrome-headless-shell --version` reports "Google Chrome for Testing 156.0.8078.4".
- `~/.cache/scrapling-browsers`: `chromium-1248`, `chromium_headless_shell-1248`, `ffmpeg-1013`.
- Node `v26.13.1`. No Node `playwright` package is installed in the cell, globally, or for `npx --no-install` (npx asked for `playwright@1.65.2` and was refused). System `python3` has no `playwright` module. The `scrapling` uv tool (`~/.local/bin/scrapling`) bundles its own Playwright.
- So a frame-loop receipt can drive `chrome-headless-shell` directly (CDP or `--headless --screenshot`), or through scrapling's Playwright. A Node Playwright script needs a package install, which is out of scope for this task.
- The v0.6.0 notes (line 56) record that headless Chromium on WSL2 gives software ANGLE SwiftShader only, so any frame-loop receipt here is a software-rendering receipt.

## Positive control

- Count 1 (JS glue): 123 keys in the `imports` object of `selune_wasm_gc_bridge_v3.mjs` (lines 88-271), 123 unique.
- Count 2 (manifest): 123 entries in `operations` of `abi_v3_manifest.json`. Also 123 `mk_v3_op` entries in `abi_v3_allowlist` and 123 glue bodies in `emit_abi_v3_js_glue`. Set difference both ways: empty.
- Digest: the SHA-256 recomputed in Node from the 123 manifest records with the `encode_abi_v3_preimage` recipe equals the declared `53f9f56e...f28846`.
- Negative: the misspelled name `gl_draw_arays` is reported not found in the glue, the manifest and the MoonBit externs.
