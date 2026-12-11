///|
/// Wasm-GC target `BrowserOpfsPort` wired to `selune.web.v3` (`selune_wasm_gc_bridge_v3.mjs`)
/// via a lazy `OpfsWasmTransport` table (`SWB3-033`..`SWB3-045`).
/// Keeps `moon test --target wasm-gc` free of unprovided host imports in headless mode
/// while `attach_v3_bridge(inst_id)` links every real `"selune.web.v3"` import for browser Wasm-GC.

///|
extern "wasm" fn raw_v3_handle_release(inst : Int, h : Int) -> Unit = "selune.web.v3" "handle_release_v3"

///|
extern "wasm" fn raw_v3_opfs_get_root(
  inst : Int,
  ok : (Int) -> Unit,
  err : () -> Unit,
) -> Int = "selune.web.v3" "opfs_get_root"

///|
extern "wasm" fn raw_v3_opfs_get_dir_arena(
  inst : Int,
  dh : Int,
  off : Int,
  len : Int,
  cr : Int,
  ok : (Int) -> Unit,
  err : () -> Unit,
) -> Int = "selune.web.v3" "opfs_get_dir_arena"

///|
extern "wasm" fn raw_v3_opfs_get_file_arena(
  inst : Int,
  dh : Int,
  off : Int,
  len : Int,
  cr : Int,
  ok : (Int) -> Unit,
  err : () -> Unit,
) -> Int = "selune.web.v3" "opfs_get_file_arena"

///|
extern "wasm" fn raw_v3_opfs_remove_entry_arena(
  inst : Int,
  dh : Int,
  off : Int,
  len : Int,
  ok : (Int) -> Unit,
  err : () -> Unit,
) -> Int = "selune.web.v3" "opfs_remove_entry_arena"

///|
extern "wasm" fn raw_v3_opfs_file_read_into_arena(
  inst : Int,
  fh : Int,
  off : Int,
  max_len : Int,
  ok : (Int) -> Unit,
  err : () -> Unit,
) -> Int = "selune.web.v3" "opfs_file_read_into_arena"

///|
extern "wasm" fn raw_v3_opfs_create_writable(
  inst : Int,
  fh : Int,
  ok : (Int) -> Unit,
  err : () -> Unit,
) -> Int = "selune.web.v3" "opfs_create_writable"

///|
extern "wasm" fn raw_v3_opfs_writable_write_arena(
  inst : Int,
  wh : Int,
  off : Int,
  len : Int,
  ok : (Int) -> Unit,
  err : () -> Unit,
) -> Int = "selune.web.v3" "opfs_writable_write_arena"

///|
extern "wasm" fn raw_v3_opfs_writable_close(
  inst : Int,
  wh : Int,
  ok : (Int) -> Unit,
  err : () -> Unit,
) -> Int = "selune.web.v3" "opfs_writable_close"

///|
extern "wasm" fn raw_v3_opfs_writable_abort(
  inst : Int,
  wh : Int,
  ok : (Int) -> Unit,
  err : () -> Unit,
) -> Int = "selune.web.v3" "opfs_writable_abort"

///|
extern "wasm" fn raw_v3_web_lock_request_arena(
  inst : Int,
  off : Int,
  len : Int,
  ms : Int,
  ok : (Int) -> Unit,
  err : () -> Unit,
) -> Int = "selune.web.v3" "web_lock_request_v3_arena"

///|
extern "wasm" fn raw_v3_web_lock_abort(inst : Int, aid : Int) -> Unit = "selune.web.v3" "web_lock_abort_v3"

///|
priv struct OpfsWasmTransport {
  handle_release : (Int, Int) -> Unit
  opfs_get_root : (Int, (Int) -> Unit, () -> Unit) -> Int
  opfs_get_dir_arena : (Int, Int, Int, Int, Int, (Int) -> Unit, () -> Unit) -> Int
  opfs_get_file_arena : (Int, Int, Int, Int, Int, (Int) -> Unit, () -> Unit) -> Int
  opfs_remove_entry_arena : (Int, Int, Int, Int, (Int) -> Unit, () -> Unit) -> Int
  opfs_file_read_into_arena : (Int, Int, Int, Int, (Int) -> Unit, () -> Unit) -> Int
  opfs_create_writable : (Int, Int, (Int) -> Unit, () -> Unit) -> Int
  opfs_writable_write_arena : (Int, Int, Int, Int, (Int) -> Unit, () -> Unit) -> Int
  opfs_writable_close : (Int, Int, (Int) -> Unit, () -> Unit) -> Int
  opfs_writable_abort : (Int, Int, (Int) -> Unit, () -> Unit) -> Int
  web_lock_request_arena : (Int, Int, Int, Int, (Int) -> Unit, () -> Unit) -> Int
  web_lock_abort : (Int, Int) -> Unit
}

///|
fn build_live_v3_transport() -> OpfsWasmTransport {
  {
    handle_release: fn(i, h) { raw_v3_handle_release(i, h) },
    opfs_get_root: fn(i, ok, err) { raw_v3_opfs_get_root(i, ok, err) },
    opfs_get_dir_arena: fn(i, dh, o, l, c, ok, err) {
      raw_v3_opfs_get_dir_arena(i, dh, o, l, c, ok, err)
    },
    opfs_get_file_arena: fn(i, dh, o, l, c, ok, err) {
      raw_v3_opfs_get_file_arena(i, dh, o, l, c, ok, err)
    },
    opfs_remove_entry_arena: fn(i, dh, o, l, ok, err) {
      raw_v3_opfs_remove_entry_arena(i, dh, o, l, ok, err)
    },
    opfs_file_read_into_arena: fn(i, fh, o, m, ok, err) {
      raw_v3_opfs_file_read_into_arena(i, fh, o, m, ok, err)
    },
    opfs_create_writable: fn(i, fh, ok, err) {
      raw_v3_opfs_create_writable(i, fh, ok, err)
    },
    opfs_writable_write_arena: fn(i, wh, o, l, ok, err) {
      raw_v3_opfs_writable_write_arena(i, wh, o, l, ok, err)
    },
    opfs_writable_close: fn(i, wh, ok, err) {
      raw_v3_opfs_writable_close(i, wh, ok, err)
    },
    opfs_writable_abort: fn(i, wh, ok, err) {
      raw_v3_opfs_writable_abort(i, wh, ok, err)
    },
    web_lock_request_arena: fn(i, o, l, ms, ok, err) {
      raw_v3_web_lock_request_arena(i, o, l, ms, ok, err)
    },
    web_lock_abort: fn(i, a) { raw_v3_web_lock_abort(i, a) },
  }
}

///|
pub struct BrowserOpfsPort {
  priv arena : @arena.StagingArena
  priv app_namespace : String
  priv waiter_deadline_ms : Int64
  priv pre_commit_deadline_ms : Int64
  priv mut inst_id : Int
  priv mut bootstrapped : Bool
  priv mut disposed : Bool
  priv mut transport : OpfsWasmTransport?
  priv world_dirs : Map[String, Int]
  priv world_quarantined : Map[String, Array[QuarantinedSlot]]
  priv world_whole_quarantined : Map[String, Array[WholeRegionQuarantine]]
}

///|
pub fn BrowserOpfsPort::new_headless(
  arena : @arena.StagingArena,
  app_namespace? : String = DEFAULT_APP_NAMESPACE,
  waiter_deadline_ms? : Int64 = DEFAULT_WAITER_DEADLINE_MS,
  pre_commit_deadline_ms? : Int64 = DEFAULT_PRE_COMMIT_DEADLINE_MS,
) -> BrowserOpfsPort {
  {
    arena,
    app_namespace,
    waiter_deadline_ms,
    pre_commit_deadline_ms,
    inst_id: 0,
    bootstrapped: false,
    disposed: false,
    transport: None,
    world_dirs: {},
    world_quarantined: {},
    world_whole_quarantined: {},
  }
}

///|
pub fn BrowserOpfsPort::bootstrap(self : BrowserOpfsPort, inst_id : Int) -> Unit {
  if !self.disposed && inst_id > 0 {
    self.inst_id = inst_id
    self.bootstrapped = true
  }
}

///|
/// Attaches the live `selune.web.v3` Wasm-GC bridge transport (`selune_wasm_gc_bridge_v3.mjs`)
/// for browser execution (only called in live Wasm-GC shell boot, never in headless tests).
pub fn BrowserOpfsPort::attach_v3_bridge(
  self : BrowserOpfsPort,
  inst_id : Int,
) -> Unit {
  if !self.disposed && inst_id > 0 {
    self.inst_id = inst_id
    self.bootstrapped = true
    self.transport = Some(build_live_v3_transport())
  }
}

///|
pub fn BrowserOpfsPort::is_live(self : BrowserOpfsPort) -> Bool {
  self.bootstrapped &&
  self.inst_id > 0 &&
  !self.disposed &&
  !self.arena.is_disposed()
}

///|
pub fn BrowserOpfsPort::dispose_port(self : BrowserOpfsPort) -> Unit {
  let inst = self.inst_id
  self.disposed = true
  self.bootstrapped = false
  match self.transport {
    Some(tr) if inst > 0 =>
      self.world_dirs.each(fn(_k, h) { (tr.handle_release)(inst, h) })
    _ => ()
  }
  self.transport = None
  self.world_dirs.clear()
}

///|
pub fn BrowserOpfsPort::app_namespace(self : BrowserOpfsPort) -> String {
  self.app_namespace
}

///|
pub fn BrowserOpfsPort::waiter_deadline_ms(self : BrowserOpfsPort) -> Int64 {
  self.waiter_deadline_ms
}

///|
pub fn BrowserOpfsPort::pre_commit_deadline_ms(
  self : BrowserOpfsPort,
) -> Int64 {
  self.pre_commit_deadline_ms
}

///|
pub fn BrowserOpfsPort::whole_region_quarantined(
  self : BrowserOpfsPort,
  world_id : String,
) -> Array[WholeRegionQuarantine] {
  match self.world_whole_quarantined.get(world_id) {
    Some(list) => list.copy()
    None => []
  }
}

///|
fn ascii_bytes_of_string(s : String) -> Bytes {
  let len = s.length()
  let arr : FixedArray[Byte] = FixedArray::make(len, b'\x00')
  for i = 0; i < len; i = i + 1 {
    arr[i] = (s.code_unit_at(i).to_int() & 0xFF).to_byte()
  }
  Bytes::from_array(arr)
}

///|
fn BrowserOpfsPort::require_transport(
  self : BrowserOpfsPort,
) -> Result[OpfsWasmTransport, OpfsError] {
  if self.disposed || self.arena.is_disposed() {
    return Err(IoFailure("opfs port disposed"))
  }
  if !self.bootstrapped {
    return Err(UnsupportedTarget("NotBootstrapped"))
  }
  match self.transport {
    Some(tr) => Ok(tr)
    None => Err(UnsupportedTarget("wasm-gc ABI v3 OPFS bridge not attached"))
  }
}

///|
fn BrowserOpfsPort::stage_str(
  self : BrowserOpfsPort,
  s : String,
) -> Result[(Int, Int), OpfsError] {
  let bytes = ascii_bytes_of_string(s)
  let rel_off = @arena.ARENA_BULK_OFFSET
  match self.arena.write_bytes(rel_off, bytes) {
    Err(_) => Err(IoFailure("staging arena string write failed"))
    Ok(n) => Ok((self.arena.base_offset() + rel_off, n))
  }
}

///|
fn BrowserOpfsPort::record_quarantined(
  self : BrowserOpfsPort,
  world_id : String,
  list : Array[QuarantinedSlot],
) -> Unit {
  if list.length() == 0 {
    return
  }
  let arr = match self.world_quarantined.get(world_id) {
    Some(existing) => existing
    None => {
      let a : Array[QuarantinedSlot] = []
      self.world_quarantined.set(world_id, a)
      a
    }
  }
  for i = 0; i < list.length(); i = i + 1 {
    arr.push(list[i])
  }
}

///|
fn BrowserOpfsPort::record_whole_quarantine(
  self : BrowserOpfsPort,
  world_id : String,
  q : WholeRegionQuarantine,
) -> Unit {
  let arr = match self.world_whole_quarantined.get(world_id) {
    Some(existing) => existing
    None => {
      let a : Array[WholeRegionQuarantine] = []
      self.world_whole_quarantined.set(world_id, a)
      a
    }
  }
  arr.push(q)
}

///|
fn BrowserOpfsPort::acquire_web_lock(
  self : BrowserOpfsPort,
  tr : OpfsWasmTransport,
  lock_key : String,
  on_acquired : (() -> Unit) -> Unit,
  on_err : (OpfsError) -> Unit,
) -> @web.AbortHandle {
  match self.stage_str(lock_key) {
    Err(e) => {
      on_err(e)
      @web.AbortHandle::noop()
    }
    Ok((abs_off, len)) => {
      let inst = self.inst_id
      let wait_ms = self.waiter_deadline_ms.to_int()
      let aid = (tr.web_lock_request_arena)(
        inst,
        abs_off,
        len,
        wait_ms,
        fn(rel_h) {
          let released : Ref[Bool] = { val: false }
          let release = fn() {
            if !released.val {
              released.val = true
              (tr.handle_release)(inst, rel_h)
            }
          }
          on_acquired(release)
        },
        fn() {
          on_err(AuthorityUnavailable("Web Locks request failed/unavailable"))
        },
      )
      if aid <= 0 {
        on_err(AuthorityUnavailable("Web Locks API unavailable in ABI v3 bridge"))
        return @web.AbortHandle::noop()
      }
      @web.AbortHandle::new(fn() { (tr.web_lock_abort)(inst, aid) })
    }
  }
}

///|
fn BrowserOpfsPort::ensure_regions_dir(
  self : BrowserOpfsPort,
  tr : OpfsWasmTransport,
  world_id : String,
  on_ok : (Int) -> Unit,
  on_err : (OpfsError) -> Unit,
) -> Unit {
  match self.world_dirs.get(world_id) {
    Some(h) => on_ok(h)
    None => {
      let inst = self.inst_id
      let rid = (tr.opfs_get_root)(
        inst,
        fn(root_h) {
          match self.stage_str(self.app_namespace) {
            Err(e) => {
              (tr.handle_release)(inst, root_h)
              on_err(e)
            }
            Ok((off1, len1)) => {
              let _ = (tr.opfs_get_dir_arena)(
                inst,
                root_h,
                off1,
                len1,
                1,
                fn(app_h) {
                  (tr.handle_release)(inst, root_h)
                  match self.stage_str(world_id) {
                    Err(e) => {
                      (tr.handle_release)(inst, app_h)
                      on_err(e)
                    }
                    Ok((off2, len2)) => {
                      let _ = (tr.opfs_get_dir_arena)(
                        inst,
                        app_h,
                        off2,
                        len2,
                        1,
                        fn(w_h) {
                          (tr.handle_release)(inst, app_h)
                          match self.stage_str("regions") {
                            Err(e) => {
                              (tr.handle_release)(inst, w_h)
                              on_err(e)
                            }
                            Ok((off3, len3)) => {
                              let _ = (tr.opfs_get_dir_arena)(
                                inst,
                                w_h,
                                off3,
                                len3,
                                1,
                                fn(r_h) {
                                  (tr.handle_release)(inst, w_h)
                                  self.world_dirs.set(world_id, r_h)
                                  on_ok(r_h)
                                },
                                fn() {
                                  (tr.handle_release)(inst, w_h)
                                  on_err(
                                    AuthorityUnavailable(
                                      "opfs regions dir open failed",
                                    ),
                                  )
                                },
                              )
                            }
                          }
                        },
                        fn() {
                          (tr.handle_release)(inst, app_h)
                          on_err(AuthorityUnavailable("opfs world dir open failed"))
                        },
                      )
                    }
                  }
                },
                fn() {
                  (tr.handle_release)(inst, root_h)
                  on_err(AuthorityUnavailable("opfs namespace dir open failed"))
                },
              )
            }
          }
        },
        fn() { on_err(AuthorityUnavailable("opfs_get_root failed")) },
      )
      if rid <= 0 {
        on_err(AuthorityUnavailable("OPFS root unavailable in ABI v3 bridge"))
      }
    }
  }
}

///|
fn BrowserOpfsPort::write_and_readback_arena(
  self : BrowserOpfsPort,
  tr : OpfsWasmTransport,
  dh : Int,
  file_name : String,
  encoded : Bytes,
  on_readback : (Bytes) -> Unit,
  on_err : (OpfsError) -> Unit,
) -> Unit {
  let inst = self.inst_id
  let rel_off = @arena.ARENA_BULK_OFFSET
  let max_bulk = self.arena.capacity() - rel_off
  match self.stage_str(file_name) {
    Err(e) => on_err(e)
    Ok((name_off, name_len)) => {
      let _ = (tr.opfs_get_file_arena)(
        inst,
        dh,
        name_off,
        name_len,
        1,
        fn(fh) {
          let _ = (tr.opfs_create_writable)(
            inst,
            fh,
            fn(wh) {
              (tr.handle_release)(inst, fh)
              match self.arena.write_bytes(rel_off, encoded) {
                Err(_) => {
                  let _ = (tr.opfs_writable_abort)(inst, wh, fn(_ok) { () }, fn() {
                    ()
                  })
                  on_err(IoFailure("staging arena overflow during OPFS write"))
                }
                Ok(n) => {
                  let abs_data = self.arena.base_offset() + rel_off
                  let _ = (tr.opfs_writable_write_arena)(
                    inst,
                    wh,
                    abs_data,
                    n,
                    fn(_written) {
                      let _ = (tr.opfs_writable_close)(
                        inst,
                        wh,
                        fn(_closed) {
                          match self.stage_str(file_name) {
                            Err(e) =>
                              on_err(ReadbackMismatch(@debug.to_string(e)))
                            Ok((rb_off, rb_len)) => {
                              let _ = (tr.opfs_get_file_arena)(
                                inst,
                                dh,
                                rb_off,
                                rb_len,
                                0,
                                fn(fresh_fh) {
                                  let _ = (tr.opfs_file_read_into_arena)(
                                    inst,
                                    fresh_fh,
                                    self.arena.base_offset() + rel_off,
                                    max_bulk,
                                    fn(rb_n) {
                                      (tr.handle_release)(inst, fresh_fh)
                                      match self.arena.read_bytes(rel_off, rb_n) {
                                        Ok(b) => on_readback(b)
                                        Err(_) =>
                                          on_err(
                                            ReadbackMismatch(
                                              "arena readback slice failed",
                                            ),
                                          )
                                      }
                                    },
                                    fn() {
                                      (tr.handle_release)(inst, fresh_fh)
                                      on_err(
                                        ReadbackMismatch(
                                          "opfs_file_read_into_arena failed",
                                        ),
                                      )
                                    },
                                  )
                                },
                                fn() {
                                  on_err(
                                    ReadbackMismatch(
                                      "fresh file handle open failed",
                                    ),
                                  )
                                },
                              )
                            }
                          }
                        },
                        fn() { on_err(IoFailure("opfs_writable_close failed")) },
                      )
                    },
                    fn() {
                      let _ = (tr.opfs_writable_abort)(inst, wh, fn(_ok) { () }, fn() {
                        ()
                      })
                      on_err(IoFailure("opfs_writable_write_arena failed"))
                    },
                  )
                }
              }
            },
            fn() {
              (tr.handle_release)(inst, fh)
              on_err(IoFailure("opfs_create_writable failed"))
            },
          )
        },
        fn() { on_err(IoFailure("opfs_get_file_arena failed")) },
      )
    }
  }
}

///|
pub impl OpfsPort for BrowserOpfsPort with open_world(self, world_id, on_done) {
  let tr = match self.require_transport() {
    Ok(t) => t
    Err(e) => {
      on_done(Err(e))
      return @web.AbortHandle::noop()
    }
  }
  let probe_lock = "opfs-probe:" + self.app_namespace + ":" + world_id
  let probe_file = "__opfs_probe.tmp"
  let probe_bytes = b"JV3OPFSPROBE"
  let inst = self.inst_id
  self.acquire_web_lock(
    tr,
    probe_lock,
    fn(release) {
      self.ensure_regions_dir(
        tr,
        world_id,
        fn(dh) {
          self.write_and_readback_arena(
            tr,
            dh,
            probe_file,
            probe_bytes,
            fn(rb) {
              match self.stage_str(probe_file) {
                Ok((poff, plen)) => {
                  let _ = (tr.opfs_remove_entry_arena)(
                    inst,
                    dh,
                    poff,
                    plen,
                    fn(_r) {
                      release()
                      if bytes_equal(rb, probe_bytes) {
                        on_done(Ok(OpfsAuthority))
                      } else {
                        on_done(
                          Err(
                            AuthorityUnavailable("OPFS probe readback mismatch"),
                          ),
                        )
                      }
                    },
                    fn() {
                      release()
                      if bytes_equal(rb, probe_bytes) {
                        on_done(Ok(OpfsAuthority))
                      } else {
                        on_done(
                          Err(
                            AuthorityUnavailable("OPFS probe readback mismatch"),
                          ),
                        )
                      }
                    },
                  )
                }
                Err(_) => {
                  release()
                  on_done(Err(AuthorityUnavailable("OPFS probe cleanup failed")))
                }
              }
            },
            fn(e) {
              release()
              on_done(Err(AuthorityUnavailable(@debug.to_string(e))))
            },
          )
        },
        fn(e) {
          release()
          on_done(Err(e))
        },
      )
    },
    fn(e) { on_done(Err(e)) },
  )
}

///|
fn BrowserOpfsPort::read_region_locked(
  self : BrowserOpfsPort,
  tr : OpfsWasmTransport,
  world_id : String,
  dh : Int,
  rx : Int,
  rz : Int,
  on_ok : (DecodedRegion) -> Unit,
  on_err : (OpfsError) -> Unit,
) -> Unit {
  let inst = self.inst_id
  let rel_off = @arena.ARENA_BULK_OFFSET
  let max_bulk = self.arena.capacity() - rel_off
  let file_name = region_file_name(rx, rz)
  match self.stage_str(file_name) {
    Err(e) => on_err(e)
    Ok((off, len)) => {
      let _ = (tr.opfs_get_file_arena)(
        inst,
        dh,
        off,
        len,
        0,
        fn(fh) {
          let _ = (tr.opfs_file_read_into_arena)(
            inst,
            fh,
            self.arena.base_offset() + rel_off,
            max_bulk,
            fn(n) {
              (tr.handle_release)(inst, fh)
              match self.arena.read_bytes(rel_off, n) {
                Err(_) => on_err(IoFailure("arena read slice failed"))
                Ok(raw) => {
                  let (reg, whole_q) = decode_region_or_quarantine_whole(
                    raw, rx, rz,
                  )
                  match whole_q {
                    Some(wq) => self.record_whole_quarantine(world_id, wq)
                    None => ()
                  }
                  self.record_quarantined(world_id, reg.quarantined)
                  on_ok(reg)
                }
              }
            },
            fn() {
              (tr.handle_release)(inst, fh)
              on_err(IoFailure("opfs_file_read_into_arena failed"))
            },
          )
        },
        fn() { on_ok({ rx, rz, chunks: [], quarantined: [] }) },
      )
    }
  }
}

///|
pub impl OpfsPort for BrowserOpfsPort with load_region(
  self,
  world_id,
  rx,
  rz,
  on_done,
) {
  let tr = match self.require_transport() {
    Ok(t) => t
    Err(e) => {
      on_done(Err(e))
      return @web.AbortHandle::noop()
    }
  }
  let key = canonical_lock_key(world_id, rx, rz)
  self.acquire_web_lock(
    tr,
    key,
    fn(release) {
      self.ensure_regions_dir(
        tr,
        world_id,
        fn(dh) {
          self.read_region_locked(
            tr,
            world_id,
            dh,
            rx,
            rz,
            fn(reg) {
              release()
              on_done(Ok(reg))
            },
            fn(e) {
              release()
              on_done(Err(e))
            },
          )
        },
        fn(e) {
          release()
          on_done(Err(e))
        },
      )
    },
    fn(e) { on_done(Err(e)) },
  )
}

///|
pub impl OpfsPort for BrowserOpfsPort with read_chunk(
  self,
  world_id,
  cx,
  cz,
  on_done,
) {
  let rc = region_of(cx, cz)
  OpfsPort::load_region(self, world_id, rc.rx, rc.rz, fn(res) {
    match res {
      Err(e) => on_done(Err(e))
      Ok(reg) => {
        for i = 0; i < reg.chunks.length(); i = i + 1 {
          if reg.chunks[i].cx == cx && reg.chunks[i].cz == cz {
            on_done(Ok(Found(reg.chunks[i])))
            return
          }
        }
        for i = 0; i < reg.quarantined.length(); i = i + 1 {
          if reg.quarantined[i].cx == cx && reg.quarantined[i].cz == cz {
            on_done(Ok(Quarantined(reg.quarantined[i])))
            return
          }
        }
        on_done(Ok(Missing))
      }
    }
  })
}

///|
pub impl OpfsPort for BrowserOpfsPort with write_chunk(
  self,
  world_id,
  cx,
  cz,
  revision,
  payload,
  on_done,
) {
  let tr = match self.require_transport() {
    Ok(t) => t
    Err(e) => {
      on_done(Failed(e))
      return @web.AbortHandle::noop()
    }
  }
  let rc = region_of(cx, cz)
  let key = canonical_lock_key(world_id, rc.rx, rc.rz)
  let file_name = region_file_name(rc.rx, rc.rz)
  self.acquire_web_lock(
    tr,
    key,
    fn(release) {
      self.ensure_regions_dir(
        tr,
        world_id,
        fn(dh) {
          self.read_region_locked(
            tr,
            world_id,
            dh,
            rc.rx,
            rc.rz,
            fn(reg) {
              let mut existing_idx = -1
              for i = 0; i < reg.chunks.length(); i = i + 1 {
                if reg.chunks[i].cx == cx && reg.chunks[i].cz == cz {
                  existing_idx = i
                  break
                }
              }
              if existing_idx >= 0 {
                let existing = reg.chunks[existing_idx]
                if revision < existing.revision {
                  release()
                  on_done(RejectedStale(durable_revision=existing.revision))
                  return
                }
                if revision == existing.revision {
                  release()
                  if bytes_equal(existing.payload, payload) {
                    on_done(Durable(revision=existing.revision, unchanged=true))
                  } else {
                    on_done(
                      RejectedConflict(durable_revision=existing.revision),
                    )
                  }
                  return
                }
                reg.chunks[existing_idx] = { cx, cz, revision, payload }
              } else {
                reg.chunks.push({ cx, cz, revision, payload })
              }
              let kept_q : Array[QuarantinedSlot] = []
              for i = 0; i < reg.quarantined.length(); i = i + 1 {
                let q = reg.quarantined[i]
                if !(q.cx == cx && q.cz == cz) {
                  kept_q.push(q)
                }
              }
              match
                encode_region(rc.rx, rc.rz, reg.chunks, quarantined=kept_q) {
                Err(e) => {
                  release()
                  on_done(Failed(e))
                }
                Ok(encoded) =>
                  self.write_and_readback_arena(
                    tr,
                    dh,
                    file_name,
                    encoded,
                    fn(fresh_raw) {
                      let outcome = match
                        decode_region(
                          fresh_raw,
                          expected_rx=Some(rc.rx),
                          expected_rz=Some(rc.rz),
                        ) {
                        Err(e) => Failed(ReadbackMismatch(@debug.to_string(e)))
                        Ok(fresh_reg) => {
                          let mut verified = false
                          for i = 0; i < fresh_reg.chunks.length(); i = i + 1 {
                            let rec = fresh_reg.chunks[i]
                            if rec.cx == cx &&
                              rec.cz == cz &&
                              rec.revision == revision &&
                              bytes_equal(rec.payload, payload) {
                              verified = true
                              break
                            }
                          }
                          if verified {
                            Durable(revision~, unchanged=false)
                          } else {
                            Failed(
                              ReadbackMismatch("fresh OPFS readback mismatch"),
                            )
                          }
                        }
                      }
                      release()
                      on_done(outcome)
                    },
                    fn(e) {
                      release()
                      on_done(Failed(e))
                    },
                  )
              }
            },
            fn(e) {
              release()
              on_done(Failed(e))
            },
          )
        },
        fn(e) {
          release()
          on_done(Failed(e))
        },
      )
    },
    fn(e) { on_done(Failed(e)) },
  )
}

///|
pub impl OpfsPort for BrowserOpfsPort with quarantined(self, world_id) {
  match self.world_quarantined.get(world_id) {
    Some(list) => list.copy()
    None => []
  }
}

///|
pub impl OpfsPort for BrowserOpfsPort with close(self) {
  self.dispose_port()
}

///|
pub fn BrowserOpfsPort::open_world(
  self : BrowserOpfsPort,
  world_id : String,
  on_done : (Result[StorageAuthority, OpfsError]) -> Unit,
) -> @web.AbortHandle {
  OpfsPort::open_world(self, world_id, on_done)
}

///|
pub fn BrowserOpfsPort::read_chunk(
  self : BrowserOpfsPort,
  world_id : String,
  cx : Int,
  cz : Int,
  on_done : (Result[ChunkReadOutcome, OpfsError]) -> Unit,
) -> @web.AbortHandle {
  OpfsPort::read_chunk(self, world_id, cx, cz, on_done)
}

///|
pub fn BrowserOpfsPort::write_chunk(
  self : BrowserOpfsPort,
  world_id : String,
  cx : Int,
  cz : Int,
  revision : UInt64,
  payload : Bytes,
  on_done : (ChunkWriteOutcome) -> Unit,
) -> @web.AbortHandle {
  OpfsPort::write_chunk(self, world_id, cx, cz, revision, payload, on_done)
}

///|
pub fn BrowserOpfsPort::load_region(
  self : BrowserOpfsPort,
  world_id : String,
  rx : Int,
  rz : Int,
  on_done : (Result[DecodedRegion, OpfsError]) -> Unit,
) -> @web.AbortHandle {
  OpfsPort::load_region(self, world_id, rx, rz, on_done)
}

///|
pub fn BrowserOpfsPort::quarantined(
  self : BrowserOpfsPort,
  world_id : String,
) -> Array[QuarantinedSlot] {
  OpfsPort::quarantined(self, world_id)
}

///|
pub fn BrowserOpfsPort::close(self : BrowserOpfsPort) -> Unit {
  OpfsPort::close(self)
}
