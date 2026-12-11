///|
/// Compiled pure-MoonBit Web Worker entry point (`SWB3-048`, `SWB3-059`).
/// Built directly by `moonc` for BOTH `js` and `wasm-gc` targets, retiring all
/// 457 LOC of hand-written `games/selunecraft/web/gen_worker.js`.

///|
pub const WORKER_ENTRY_BUNDLE_DIGEST : String = "selunecraft-v3-worker-entry"

///|
/// ABI v3 version export matching `selune_wasm_gc_bridge_v3.mjs::verifyExports`.
pub fn selune_abi_version() -> Int {
  3
}

///|
/// Big-endian 32-bit words of the canonical ABI v3 manifest SHA-256 digest
/// (`53f9f56ef69046de266225634df7b70c90a01b874f35e39f51c3e94f87f28846`).
pub fn selune_abi_digest_word(index : Int) -> Int {
  match index {
    0 => 0x53f9f56eU.reinterpret_as_int()
    1 => 0xf69046deU.reinterpret_as_int()
    2 => 0x26622563U.reinterpret_as_int()
    3 => 0x4df7b70cU.reinterpret_as_int()
    4 => 0x90a01b87U.reinterpret_as_int()
    5 => 0x4f35e39fU.reinterpret_as_int()
    6 => 0x51c3e94fU.reinterpret_as_int()
    7 => 0x87f28846U.reinterpret_as_int()
    _ => 0
  }
}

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
    Err(_) => {
      // Never remain silent if arena init fails: emit a typed crash frame so the
      // host pool immediately enters Unavailable and routes to bounded fallback.
      let _ = @jworker.worker_self_post_crash(
        1, "worker StagingArena::init failed",
      )
    }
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
