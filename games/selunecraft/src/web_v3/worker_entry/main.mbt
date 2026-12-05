///|
/// Compiled pure-MoonBit Web Worker entry point (`SWB3-048`, `SWB3-059`).
/// Built directly by `moonc` for BOTH `js` and `wasm-gc` targets, retiring all
/// 457 LOC of hand-written `games/selunecraft/web/gen_worker.js`.

///|
pub const WORKER_ENTRY_BUNDLE_DIGEST : String = "selunecraft-v3-worker-entry"

///|
/// Pure entrypoint helper usable directly by tests and Wasm-GC host shims.
pub fn worker_handle_request(req_bytes : Bytes) -> Bytes {
  @scworker.handle_wire_request_bytes(req_bytes)
}

///|
/// Emits the versioned `selune.web.v3/3` startup handshake frame.
pub fn worker_handshake_frame(digest : String) -> Bytes {
  @scworker.build_handshake_bytes(digest)
}

///|
fn main {
  if !@jworker.worker_self_is_host_available() {
    return
  }
  match @arena.StagingArena::init(capacity_bytes=65536) {
    Err(_) => ()
    Ok(arena) => {
      let _ = @jworker.worker_self_install_handler(1, fn(req_bytes : Bytes) {
        Some(@scworker.handle_wire_request_bytes(req_bytes))
      })
      let _ = @jworker.worker_self_post_bytes(
        arena,
        1,
        @scworker.build_handshake_bytes(WORKER_ENTRY_BUNDLE_DIGEST),
      )
    }
  }
}
