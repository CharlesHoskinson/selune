# Selûne Web v3 design

## Ownership and build

MoonBit owns game policy, state transitions, codecs, and resource lifetimes. Browser adapters execute admitted host calls and return typed outcomes. For example, a failed graphics allocation returns an error to the renderer. The renderer decides whether to continue without bloom.

| Package root | Responsibility |
| --- | --- |
| `libs/jenevelle/canvas` | Canvas sizing, input capture, pointer-lock commands and outcomes, and animation frame callbacks |
| `libs/jenevelle/webgl2` | Context capabilities, checked uniform lookups, pure-MoonBit glTF 2.0 binary parsing, typed graphics resources, and bounded submission |
| `libs/jenevelle/webaudio` | Activation, audio graph resources, decode, streaming soundtrack media bindings, and timed gain and source operations |
| `libs/jenevelle/opfs` | Origin private file system (OPFS) file transactions, lock admission, and async commit barrier |
| `libs/jenevelle/worker` | Worker startup, transfer ownership, request admission, deadlines, and disposal |
| `libs/jenevelle/codegen` | Positive WebIDL operation allowlist and deterministic target output |
| `libs/jenevelle/wasm_bridge` | ABI handshake, linear staging arena, generated module loading, and instance-local host handles |
| `libs/jenevelle/idb` | IndexedDB transaction plans and typed fallback storage |
| `libs/jenevelle/kit` | Headless focus, dialogs, HUD, and container views paired with MoonBit `src/menu_widgets` |
| `libs/jenevelle/src` | Shared public types, typed events, and browser sink validation |
| `libs/jenevelle/net` | Existing typed transport for assets and related errors |
| `games/selunecraft/src` | Game policies, world codecs, worker entry, frame submission, views, persistence, and statically linked boot |

Use DSL manifests and the release pins in `toolchain.lock` and `spec/lean-toolchain`. Build with `moonc` `1.0.0-rc1+3c0520448` and `moon` `0.1.20261126`. Use Node `26.13.1`, Quint `0.35.0`, and Lean `4.35.0`. Record the execution architecture separately from the lock's architecture field.

Preserve v1 and v2 public contracts. Compare generated public interfaces across `native`, `js`, and `wasm-gc`. Fault scripts supply clocks and host responses on native. Use the same application transitions in the generated JS and Wasm-GC builds.

Native executes typed mock operations with fault injection. The JS target emits direct calls to approved host bindings. Wasm-GC calls generated imports through instance-scoped handles. Retain frame buffers in the owning instance across warmed frames. Release them on resource disposal or context loss.

Reuse callback-based ports and cancellation handles. Keep JS promises, browser objects, and exceptions inside target-private adapters. Bind resources to one host instance and generation. Release host slots once and reject stale or foreign handles. Dispose a session before accepting callbacks for its successor.

## Canvas, ABI, and shell

Each input event enters the same game reducer under one ownership epoch. The local owner is the game canvas, its unlocked drag gesture, or a focused menu. Loss of ownership clears held inputs and cancels pending gestures. An async pointer-lock result needs the current gesture authorization. A frame subscription keeps at most one pending callback and releases it on disposal.

If a generated binding changes its ownership rule, then the loader must detect the mismatch before game code runs. Use ABI version 3 and one operation and import manifest for JS and both Wasm-GC flavors. Record the exact operation signature and defaults, host binding, string mode, callback rule, and ownership rule. Bind each permitted script body by its exact bytes. Sort records by kind and canonical key in byte order. Reject duplicate keys before generation.

Approve each method call and property getter or setter by interface and signature. Bind each event to its exact name, payload, and listener lifetime. Permit templates only by approved identifier and exact body. Emit fixed host member names and typed dispatch.

| Capability | Representative allowed bindings |
| --- | --- |
| Canvas | `requestAnimationFrame`, `cancelAnimationFrame`, pointer lock request and exit, pointer lock events, and canvas size properties |
| WebGL2 | `getContext("webgl2", options)` with pinned options, checked uniform lookups, `blitFramebuffer`, and staging-arena overloads (`arena_register`, `gl_buffer_data_arena`, `gl_buffer_sub_data_arena`, `gl_uniform_mat4_arena`, `gl_uniform_f32v_arena`, `gl_tex_sub_image_2d_arena`) |
| Web Audio | Gain automation such as `linearRampToValueAtTime`, source `stop`, `HTMLMediaElement` and `createMediaElementSource` for streaming music, and registered completion events |
| OPFS and locks | `createWritable`, `close`, `abort`, and `locks.request` on a canonical name with a bounded waiter |
| IndexedDB | A closed request-plan template with typed transaction and completion events |
| Worker | `postMessage` with an owned transfer list, `terminate`, and registered message and error events |

Hash raw UTF-8 canonical records with SHA-256. The preimage starts with the ASCII domain `selune.web.v3/abi-manifest` and a zero byte. Encode each record as its length-prefixed kind, field count, and length-prefixed fields. Use unsigned 32-bit big-endian values for the lengths and field count. Pin generated fixtures for `SWB3-003` and `SWB3-004` to this encoding.

Compare the complete digest and strict integer version before start, capability access, or application callback registration. Probe features without application imports. Try the baseline Wasm-GC flavor when JS string builtins are unavailable.

The production shell loads one same-origin external ES module. Accept static imports and resolved dynamic imports only from the generated release manifest. Use separate same-origin worker module URLs. Disallow inline scripts, inline import maps, inline event handlers, `eval`, and `new Function`. The Wasm profile adds `wasm-unsafe-eval` only where Wasm instantiates. An instantiation blocked by CSP returns a typed outcome. The JS profile omits that source expression.

Walk the generated loader, bridge, and worker-bootstrap graph from the production route. Include manifest-resolved dynamic imports and the worker entry graph. Count each distinct final module URL once per flavor. Count the full file when it mixes bootstrap and compiled application code. Sum the Brotli sizes with Node zlib quality 11 and window 22 on each raw UTF-8 file. Require at most 16,384 bytes per flavor. An exception needs a written numeric limit and exact SHA-256 bundle digest.

The generated glue closure (`selune_wasm_gc_bridge_v3.mjs` and `selunecraft_loader_v3.mjs`) stays within the 16,384-byte per-flavor Brotli limit. The standalone compiled MoonBit worker module (`selunecraft_worker_mbt.mjs`) carries a written exception capped at 24,576 bytes under Node zlib Brotli quality 11 and window 22, pinned to SHA-256 `b0340d70fd48c617854741c13fae0e66f43a3677acc02fe3f0d8d5c7c8abf36f`. It spawns directly as a module worker with zero separate bootstrap wrapper (`24,507` Brotli bytes, `191,491` raw bytes).

Keep the inherited `SWB2-006` startup fixture and its 16 KiB incremental bridge glue limit. Fix browser, CPU, and network. Record 30 cold starts per path on the same artifact. Require streaming median and p95 time to first DOM commit within 110 percent of the buffered values. The v3 aggregate byte gate measures the release graph.

Record generator, input digest, and output digest for each generated include. Verify the closure against clean generated or compiled output. An include with unknown origin fails the production build.

## WebGL2

Request a WebGL2 context with stencil enabled. Own shaders, buffers, textures, vertex arrays, and framebuffer attachments in the context generation. Validate every declared shader uniform at link time under `SWB3-076`. Return `UnknownUniform` before any draw call if a uniform location is absent or double-prefixed. Validate byte ranges and alignment before an upload. A packed terrain vertex is eight bytes, passed to the shader as an integer `uvec2`. Batch instances by mesh, material, and pass.

Parse all 59 Blender `.glb` model assets (`758,064` bytes total, largest `astrolabe_custodian.glb` at `50,188` bytes) in pure MoonBit under `SWB3-077`. Keep the parser in `libs/jenevelle/webgl2/gltf.mbt`, the GPU uploader in `libs/jenevelle/webgl2/gltf_gpu.mbt`, and rig composition in `games/selunecraft/src/web_v3/render/rig_loader.mbt`. Validate glTF 2.0 binary framing, `TRIANGLES` mode, `POSITION`, `NORMAL`, and `COLOR_0` `VEC3:f32` attributes, `SCALAR:u16` indices, finite bounds, `[0,1]` RGB values, empty `extensionsRequired`, and zero external buffers. Forbid any JavaScript glTF loader by name and by `SWB3-071` provenance.

Allocate bloom only when float color targets work. Check framebuffer completeness with compatible `DEPTH24_STENCIL8` attachments. Use `blitFramebuffer` with `DEPTH_BUFFER_BIT` and `NEAREST` for depth transfer. Select the `SWB3-017` additive fallback when float targets or bloom buffers are unavailable. Keep shrine beacons and the Moonglow orb glow visible on that path.

Invalidate outstanding handles on context loss. Rebuild resources from retained data after restore.

Allocate fixed-capacity frame scratch and the linear staging arena at setup or controlled resize. Export linear memory via `"export-memory-name": "memory"` with six inline WAT store/load primitives and cached `{ ab, u8, f32, u32 }` host views. Submit vertex, uniform, and texture uploads through five-argument WebGL2 arena overloads (`arena_register`, `gl_*_arena`), adding under 250 Brotli bytes of generated glue. Submit draws with zero per-frame JSON, zero per-frame typed-array copies, and zero new scratch. Reject ranges above capacity before host use. Keep the game scene limits of 16 dynamic point lights and 512 active particles.

Vary active gear, particles, entities, and HUD updates while submission resources stay warm. Use a pinned world and camera with zero uploads, resizes, or asset changes. Count every heap allocation across application, generated glue, HUD, and Wasm-GC instrumentation together. Never exclude generated glue or HUD code from the allocation counter.

Run `SWB3-018` across the target matrix. Record 600 warmed frames for each active Wasm-GC flavor under `SWB3-070`. Attest the active artifact. Reject any allocation in application, generated glue, or HUD code, any per-frame buffer copy, and any run that silently uses the JS fallback. The 600 frames define the allocation fixture.

## Web Audio

Resume audio under a current user gesture. Route sources through owned gain, panner, and listener resources. Bound decode jobs, queued requests, and cached assets before admission. Deduplicate in-flight decode by asset identity. Fence late results with context and request generations.

Keep the 206-cue and 554-take manifest, legacy aliases, and looping ambient beds. Select among decoded takes in round-robin order. Enforce per-emitter cooldown and category and cue limits. Keep the strict one-voice limit for `act.player.hurt`. Preserve the telegraph reservation for eligible priorities of 10 and higher within the four-voice pool. At capacity, an eligible telegraph can preempt an ordinary voice under the priority rule.

Cap admitted one-shot voices at four. A lower-priority request cannot take a higher-priority slot. Choose the oldest voice on a tie for lowest priority. Reserve a retiring slot before revoking a voice for replacement. Admit at most four retiring sources separately from the four admitted voices. Reject preemption when all four retiring slots are occupied. Every revoked source fades for 30 ms, then stops and releases its graph once. Compute spatial panner offsets relative to a floating listener origin past 1,000 blocks so wide-world cues remain spatial (`SWB3-029`). At the outer spatial range, taper gain to zero. Route outgoing melee hits through `combat_swing` and `fx.combat.contact` (`SWB3-031`).

Drive streaming OST soundtrack playback exclusively from MoonBit via allowlisted `HTMLMediaElement` and `MediaElementAudioSourceNode` bindings (`SWB3-078`). Crossfade outgoing and incoming tracks with equal-power gain curves over 4.0 seconds (`4,000` ms). Ship zero hand-written JavaScript music deck code.

## OPFS and IndexedDB

Choose one immutable storage authority at world creation. Probe OPFS root, lock support, write, close, and readback before recording OPFS. If OPFS is unavailable, then verify the IndexedDB schema, commit, and fresh readback before recording IndexedDB. If both fail, then mark the world unsaved and show that state in the save menu. Record no authority in that case. Later authority loss reports an unavailable save.

Copy v2 terrain, edits, inventory, and position to a staged v3 save. Validate every committed revision and confirm the migrated player state before publishing the destination world record. Keep the source world record bound to its original authority. An interrupted copy leaves that source readable for retry.

Map signed 32-bit chunk coordinates to 32 by 32 regions with floor division. Encode each lock name from the canonical world and region identity. Validate byte lengths, offsets, format, generator version, revision, and checksum before publication. Quarantine corrupted records. Preserve full signed 64-bit block coordinates through aiming, edits, HUD, and save round trips.

Keep the `SCR3` region file layout at a 16-byte header followed by 1,024 slots of 24 bytes each, with chunk records starting at byte 24,592. Keep the canonical chunk payload at 24,588 bytes for the established `SC3C` format. It contains a 12-byte header and 12,288 block id and metadata pairs. Store canonical bytes only. Keep the 24,604-byte worker envelope in its separate, versioned transport format.

A region owns a bounded local waiter queue and one origin-wide Web Lock. Keep one waiter deadline from local enqueue through actual browser lock acquisition. On expiry, remove the local waiter and abort its pending Web Lock request. Recheck the deadline on acquisition before admitting the write. Start a separate pre-commit deadline under the lock. Preserve the 15,000 ms default for both deadlines.

Before commit, cancel the write on timeout and suppress close. At commit entry, disarm the pre-commit deadline before issuing async main-thread `createWritable` close under `locks.request`. Leave `FileSystemSyncAccessHandle` out of scope for v3.0. Require that `close()` and fresh-handle readback never execute synchronously inside the `requestAnimationFrame` callback; the frame owner yields and awaits a typed completion callback (`SWB3-037`). The v3 port extends the reference OPFS path by holding serialization through verified fresh-handle readback after close settles. Report an uncertain close outcome as unavailable. Revalidate from a fresh handle under serialization before allowing a subsequent write.

Hold tab one's close for revision 7. Submit revision 8 from tab two late enough that its waiter deadline extends past tab one's pre-commit deadline. Let the pre-commit deadline pass. Then release tab one's close and hold its fresh-handle readback. Tab two cannot enter before that readback ends. Complete the readback within tab two's waiter deadline. Confirm revision 8 from a fresh handle after tab two commits.

For the premature-release mutant, unlock at tab one's pre-commit deadline. Hold its publication until tab two commits revision 8. Release tab one's publication and reject the stale final revision 7 read from a fresh handle. Use a second control that unlocks after close settles while readback is still held. Reject tab two entering during that readback.

Use the closed IndexedDB request plan for fallback, replacing the earlier MoonBit IndexedDB fallback in `src/web/browser_host.mbt` while `opfs_regions.js` retires its OPFS and in-memory fallback code. Compare revision and commit the record in one read-write transaction. Acknowledge durability after transaction completion and validated readback. Keep schema version changes and fallback probes separate from a world commit.

### Write sequencing

Queue pre-open edits by world, world generation, and chunk. Keep the newest edit intent in each queue slot. Compare the proposed revision with the highest durable revision inside the serialized step. Return stale for an older revision under `SWB3-040`. Under `SWB3-041`, identical bytes at the same revision return the existing durable result. Different bytes at that revision return a conflict with zero writes, even after reload.

Retry a stale or transient failure only while its edit intent is still current. Rebase a stale intent against the highest validated durable revision. For same-revision conflicts under `SWB3-042`, retain the conflicting edit and require explicit reconciliation before reissuing it. A failed or unverified write keeps the current edit dirty. Only a durable result for the matching intent and generation clears its slot. Keep dirty chunks resident until their current edits are durable.

On a world switch, fence old completions before dispatch in the new world. Isolate pending writes by world generation. An old pending edit cannot publish through the new world's adapter. Restore from the selected authority before scheduling generation. Use a fresh page in the Save, Reload, and Resume regression case (already fixed at RC10b commit `e92bc962` and retained as a permanent gate). Read back the edited bytes and highest durable revision through the browser path.

## Web Worker

Each worker starts from a pinned module URL and a versioned startup handshake. Validate the expected module, ABI, and message schema before dispatch. Keep a maximum of four in-flight requests for chunk generation, replacing the legacy `MAX_IN_FLIGHT = 4` queue previously in `main.js`. Set a 4,000 ms default per-request deadline on a monotonic clock. Fail a worker after three consecutive timeouts. Reset the streak only on a valid current reply.

Test deadline transitions with a monotonic fake clock. In the browser, callbacks need an available scheduler and timer delivery can occur after the logical deadline. Check the request deadline again before accepting a reply. Use foreground timing measurements on the pinned host and browser profile. Use the RC7 4.2-second observation only with its original fixture.

Tag each request with worker generation, request identity, world epoch, signed chunk coordinates, and residency. Bind the seed and generator version to that request. Validate those fields and exact payload length before applying a reply. Transfer an owned buffer once. Release its sender reference after transfer. Extract canonical chunk bytes only after verification.

Fence replies from the old world immediately on switch. A reply for an evicted or replaced residency cannot publish a chunk. Report startup failure, crash, malformed messages, and timeout as typed failures. Mark a failed generation unavailable. Settle its requests once, detach callbacks, and terminate it before considering a bounded reopen of the same pinned artifact. Settle and dispose the old worker before activating its replacement on a world switch.

Send only the exhausted live key to synchronous fallback while the worker remains healthy. Keep unrelated generation off-thread. When the worker is unavailable, admit synchronous recovery through the bounded per-frame budget. Apply the same world and residency check before publication.

## Bounds and production path

Use explicit admission limits for queue counts, callback slots, buffer bytes, GPU resources, decoder jobs, and cache occupancy. Check arithmetic before allocation or host calls. Keep world height at 48 blocks, full-detail streaming radius at 8 chunks, and eviction distance at 10 chunks. Record the capacities in the browser receipt. Exercise each limit and the first rejected input.

Reuse the game codecs and domain code for `games/selunecraft/src` entry points. Move the atlas, chunk generation, HUD and container screens (keeping `index.html` and MoonBit `src/menu_widgets` menus aligned), persistence, rendering, input and boot, and audio onto the Jenevelle ports. Route the same generated artifacts through the game shell and `site/play`. Validate asset hashes, provenance, geometry, and finite bounds before use. Run the [mapped SC3 checks](specs/selunecraft-moonbit-web-migration/spec.md#sc3-traceability) against both shell roots.

Before cutover, preserve the prior hashed shell and readable data. Roll back routing to the pinned prior release only after validating the save format and authority. If the prior release cannot read the upgraded data, then recover from the validated pre-migration snapshot. Retain post-cutover edits on their existing authority for recovery. Keep independent rollback and durability receipts.
