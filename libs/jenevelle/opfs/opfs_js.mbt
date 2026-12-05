///|
/// JS browser target `BrowserOpfsPort` (`SWB3-033`..`SWB3-045`).
/// Every `extern "js"` is a strict single-call thin WebIDL primitive; ALL waiter
/// deadlines, pre-commit abort timers, commit-phase disarm, `writable.close()`,
/// fresh-handle readback verification, whole-region quarantine, and write-close-readback
/// OPFS authority probing run in pure MoonBit. Multi-tab `navigator.locks` is
/// strictly required (no single-tab Promise queue fallback).

///|
extern "js" fn js_opfs_has_storage() -> Bool =
  #| () => Boolean(typeof navigator !== "undefined" && navigator.storage && typeof navigator.storage.getDirectory === "function")

///|
extern "js" fn js_opfs_has_web_locks() -> Bool =
  #| () => Boolean(typeof navigator !== "undefined" && navigator.locks && typeof navigator.locks.request === "function")

///|
extern "js" fn js_set_timeout(ms : Int, cb : () -> Unit) -> Int =
  #| (ms, cb) => setTimeout(cb, ms)

///|
extern "js" fn js_clear_timeout(tid : Int) -> Unit =
  #| (tid) => clearTimeout(tid)

///|
extern "js" fn js_opfs_alloc_handle(
  // Internal thin handle table helper (not called directly from game logic)
  unused : Int,
) -> Int =
  #| (_) => { globalThis.__jv3_opfs = globalThis.__jv3_opfs || { next: 1, map: new Map() }; return 0; }

///|
extern "js" fn js_opfs_release_handle(handle : Int) -> Unit =
  #| (h) => { const r = globalThis.__jv3_opfs; if (r) r.map.delete(h); }

///|
extern "js" fn js_opfs_get_root(
  on_ok : (Int) -> Unit,
  on_err : (String) -> Unit,
) -> Unit =
  #| (onOk, onErr) => {
  #|   const r = (globalThis.__jv3_opfs = globalThis.__jv3_opfs || { next: 1, map: new Map() });
  #|   navigator.storage.getDirectory().then(
  #|     (d) => { const id = r.next++; r.map.set(id, d); onOk(id); },
  #|     (e) => onErr(String(e && e.message ? e.message : e))
  #|   );
  #| }

///|
extern "js" fn js_opfs_get_dir(
  dir_h : Int,
  name : String,
  create : Bool,
  on_ok : (Int) -> Unit,
  on_err : (String) -> Unit,
) -> Unit =
  #| (dh, name, create, onOk, onErr) => {
  #|   const r = globalThis.__jv3_opfs;
  #|   const d = r ? r.map.get(dh) : null;
  #|   if (!d) { onErr("invalid_dir_handle"); return; }
  #|   d.getDirectoryHandle(name, { create }).then(
  #|     (sub) => { const id = r.next++; r.map.set(id, sub); onOk(id); },
  #|     (e) => onErr(String(e && e.message ? e.message : e))
  #|   );
  #| }

///|
extern "js" fn js_opfs_get_file(
  dir_h : Int,
  name : String,
  create : Bool,
  on_ok : (Int) -> Unit,
  on_not_found : () -> Unit,
  on_err : (String) -> Unit,
) -> Unit =
  #| (dh, name, create, onOk, onNotFound, onErr) => {
  #|   const r = globalThis.__jv3_opfs;
  #|   const d = r ? r.map.get(dh) : null;
  #|   if (!d) { onErr("invalid_dir_handle"); return; }
  #|   d.getFileHandle(name, { create }).then(
  #|     (fh) => { const id = r.next++; r.map.set(id, fh); onOk(id); },
  #|     (e) => {
  #|       if (e && (e.name === "NotFoundError" || e.code === 8)) onNotFound();
  #|       else onErr(String(e && e.message ? e.message : e));
  #|     }
  #|   );
  #| }

///|
extern "js" fn js_opfs_remove_entry(
  dir_h : Int,
  name : String,
  on_done : () -> Unit,
) -> Unit =
  #| (dh, name, onDone) => {
  #|   const r = globalThis.__jv3_opfs;
  #|   const d = r ? r.map.get(dh) : null;
  #|   if (!d) { onDone(); return; }
  #|   d.removeEntry(name).then(onDone, onDone);
  #| }

///|
extern "js" fn js_opfs_file_read(
  file_h : Int,
  on_ok : (Bytes) -> Unit,
  on_err : (String) -> Unit,
) -> Unit =
  #| (fh, onOk, onErr) => {
  #|   const r = globalThis.__jv3_opfs;
  #|   const f = r ? r.map.get(fh) : null;
  #|   if (!f) { onErr("invalid_file_handle"); return; }
  #|   f.getFile().then((fl) => fl.arrayBuffer()).then(
  #|     (ab) => onOk(new Uint8Array(ab)),
  #|     (e) => onErr(String(e && e.message ? e.message : e))
  #|   );
  #| }

///|
extern "js" fn js_opfs_create_writable(
  file_h : Int,
  on_ok : (Int) -> Unit,
  on_err : (String) -> Unit,
) -> Unit =
  #| (fh, onOk, onErr) => {
  #|   const r = globalThis.__jv3_opfs;
  #|   const f = r ? r.map.get(fh) : null;
  #|   if (!f) { onErr("invalid_file_handle"); return; }
  #|   f.createWritable().then(
  #|     (w) => { const id = r.next++; r.map.set(id, w); onOk(id); },
  #|     (e) => onErr(String(e && e.message ? e.message : e))
  #|   );
  #| }

///|
extern "js" fn js_opfs_writable_write(
  w_h : Int,
  data : Bytes,
  on_ok : () -> Unit,
  on_err : (String) -> Unit,
) -> Unit =
  #| (wh, data, onOk, onErr) => {
  #|   const r = globalThis.__jv3_opfs;
  #|   const w = r ? r.map.get(wh) : null;
  #|   if (!w) { onErr("invalid_writable_handle"); return; }
  #|   w.write(data.slice()).then(onOk, (e) => onErr(String(e && e.message ? e.message : e)));
  #| }

///|
extern "js" fn js_opfs_writable_close(
  w_h : Int,
  on_ok : () -> Unit,
  on_err : (String) -> Unit,
) -> Unit =
  #| (wh, onOk, onErr) => {
  #|   const r = globalThis.__jv3_opfs;
  #|   const w = r ? r.map.get(wh) : null;
  #|   if (!w) { onErr("invalid_writable_handle"); return; }
  #|   w.close().then(
  #|     () => { r.map.delete(wh); onOk(); },
  #|     (e) => { r.map.delete(wh); onErr(String(e && e.message ? e.message : e)); }
  #|   );
  #| }

///|
extern "js" fn js_opfs_writable_abort(w_h : Int, on_done : () -> Unit) -> Unit =
  #| (wh, onDone) => {
  #|   const r = globalThis.__jv3_opfs;
  #|   const w = r ? r.map.get(wh) : null;
  #|   if (!w) { onDone(); return; }
  #|   r.map.delete(wh);
  #|   if (typeof w.abort === "function") w.abort().then(onDone, onDone);
  #|   else onDone();
  #| }

///|
extern "js" fn js_web_lock_request(
  key : String,
  on_acquired : (Int) -> Unit,
  on_err : (String) -> Unit,
) -> Int =
  #| (key, onAcquired, onErr) => {
  #|   const r = (globalThis.__jv3_opfs = globalThis.__jv3_opfs || { next: 1, map: new Map() });
  #|   const ac = typeof AbortController === "function" ? new AbortController() : null;
  #|   const aid = r.next++;
  #|   if (ac) r.map.set(aid, ac);
  #|   const opts = ac ? { signal: ac.signal } : {};
  #|   navigator.locks.request(key, opts, () => new Promise((resolve) => {
  #|     r.map.delete(aid);
  #|     const rid = r.next++;
  #|     r.map.set(rid, resolve);
  #|     onAcquired(rid);
  #|   })).catch((e) => {
  #|     r.map.delete(aid);
  #|     onErr(String(e && e.message ? e.message : e));
  #|   });
  #|   return aid;
  #| }

///|
extern "js" fn js_web_lock_abort(abort_id : Int) -> Unit =
  #| (aid) => {
  #|   const r = globalThis.__jv3_opfs;
  #|   const ac = r ? r.map.get(aid) : null;
  #|   if (ac && typeof ac.abort === "function") { r.map.delete(aid); ac.abort(); }
  #| }

///|
extern "js" fn js_web_lock_release(release_id : Int) -> Unit =
  #| (rid) => {
  #|   const r = globalThis.__jv3_opfs;
  #|   const fn = r ? r.map.get(rid) : null;
  #|   if (typeof fn === "function") { r.map.delete(rid); fn(); }
  #| }

///|
pub struct BrowserOpfsPort {
  priv arena : @arena.StagingArena
  priv app_namespace : String
  priv waiter_deadline_ms : Int64
  priv pre_commit_deadline_ms : Int64
  priv mut inst_id : Int
  priv mut bootstrapped : Bool
  priv mut disposed : Bool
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
  let _ = js_opfs_alloc_handle(0)
  {
    arena,
    app_namespace,
    waiter_deadline_ms,
    pre_commit_deadline_ms,
    inst_id: 0,
    bootstrapped: false,
    disposed: false,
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
pub fn BrowserOpfsPort::attach_v3_bridge(
  self : BrowserOpfsPort,
  inst_id : Int,
) -> Unit {
  self.bootstrap(inst_id)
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
  self.disposed = true
  self.bootstrapped = false
  self.world_dirs.each(fn(_k, h) { js_opfs_release_handle(h) })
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
  // Deduplicate by (cx, cz) and cap per-slot quarantine history to 64 entries (`Audit P2-9`)
  for i = 0; i < list.length(); i = i + 1 {
    let q = list[i]
    let mut replaced = false
    for j = 0; j < arr.length(); j = j + 1 {
      if arr[j].cx == q.cx && arr[j].cz == q.cz {
        arr[j] = q
        replaced = true
        break
      }
    }
    if !replaced {
      if arr.length() >= 64 {
        let _ = arr.remove(0)
      }
      arr.push(q)
    }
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
  // Deduplicate by (rx, rz) and bound in-memory quarantine history to 64 entries (`Audit P2-16`)
  for i = 0; i < arr.length(); i = i + 1 {
    if arr[i].rx == q.rx && arr[i].rz == q.rz {
      arr[i] = q
      return
    }
  }
  if arr.length() >= 64 {
    let _ = arr.remove(0)
  }
  arr.push(q)
}

///|
/// Writes a corrupt whole-region backup once on disk (`<region>.corrupt`) before
/// rewriting a bad-header region (`Audit P2-16`, `Audit P2-9`).
/// Returns `Err(CorruptRegion(_))` if writing the `.corrupt` backup fails so
/// callers refuse to overwrite the original corrupt region file.
fn BrowserOpfsPort::persist_corrupt_backup_once(
  _self : BrowserOpfsPort,
  dh : Int,
  file_name : String,
  raw : Bytes,
  on_done : (Result[Unit, OpfsError]) -> Unit,
) -> Unit {
  let backup_name = file_name + ".corrupt"
  let fail_backup = fn(reason : String) {
    on_done(
      Err(
        CorruptRegion(
          "refused bad-header rewrite: failed to persist " +
          backup_name +
          " (" +
          reason +
          ")",
        ),
      ),
    )
  }
  js_opfs_get_file(
    dh,
    backup_name,
    false,
    fn(existing_fh) {
      // Backup already exists on disk — preserve original corrupt evidence
      js_opfs_release_handle(existing_fh)
      on_done(Ok(()))
    },
    fn() {
      js_opfs_get_file(
        dh,
        backup_name,
        true,
        fn(fh) {
          js_opfs_create_writable(
            fh,
            fn(wh) {
              js_opfs_release_handle(fh)
              js_opfs_writable_write(
                wh,
                raw,
                fn() {
                  js_opfs_writable_close(
                    wh,
                    fn() { on_done(Ok(())) },
                    fn(e) { fail_backup(e) },
                  )
                },
                fn(e) { js_opfs_writable_abort(wh, fn() { fail_backup(e) }) },
              )
            },
            fn(e) {
              js_opfs_release_handle(fh)
              fail_backup(e)
            },
          )
        },
        fn() { fail_backup("unexpected NotFoundError on create=true") },
        fn(e) { fail_backup(e) },
      )
    },
    fn(e) { fail_backup(e) },
  )
}

///|
/// Pure-MoonBit waiter-deadline Web Lock acquisition (`SWB3-035`, `SWB3-038`).
/// Strictly requires real `navigator.locks` (no single-tab Promise fallback).
fn BrowserOpfsPort::acquire_web_lock(
  self : BrowserOpfsPort,
  lock_key : String,
  on_acquired : (() -> Unit) -> Unit,
  on_err : (OpfsError) -> Unit,
) -> @web.AbortHandle {
  if !js_opfs_has_web_locks() {
    on_err(AuthorityUnavailable("Web Locks API required for OPFS authority"))
    return @web.AbortHandle::noop()
  }
  let cancelled : Ref[Bool] = { val: false }
  let settled : Ref[Bool] = { val: false }
  let abort_id_ref : Ref[Int] = { val: 0 }
  let wait_ms = if self.waiter_deadline_ms > 0L {
    self.waiter_deadline_ms.to_int()
  } else {
    DEFAULT_WAITER_DEADLINE_MS.to_int()
  }
  let timer_id = js_set_timeout(wait_ms, fn() {
    if !settled.val && !cancelled.val {
      cancelled.val = true
      settled.val = true
      if abort_id_ref.val > 0 {
        js_web_lock_abort(abort_id_ref.val)
      }
      on_err(WaiterTimeout("waiter deadline exceeded: " + lock_key))
    }
  })
  let aid = js_web_lock_request(
    lock_key,
    fn(release_id) {
      js_clear_timeout(timer_id)
      if cancelled.val || settled.val {
        js_web_lock_release(release_id)
        return
      }
      settled.val = true
      let released : Ref[Bool] = { val: false }
      let release = fn() {
        if !released.val {
          released.val = true
          js_web_lock_release(release_id)
        }
      }
      on_acquired(release)
    },
    fn(msg) {
      js_clear_timeout(timer_id)
      if !settled.val && !cancelled.val {
        settled.val = true
        on_err(WaiterTimeout(msg))
      }
    },
  )
  abort_id_ref.val = aid
  @web.AbortHandle::new(fn() {
    if !settled.val && !cancelled.val {
      cancelled.val = true
      settled.val = true
      js_clear_timeout(timer_id)
      js_web_lock_abort(aid)
    }
  })
}

///|
/// Pure-MoonBit directory walk `<root>/<app_namespace>/<world_id>/regions`.
fn BrowserOpfsPort::ensure_regions_dir(
  self : BrowserOpfsPort,
  world_id : String,
  on_ok : (Int) -> Unit,
  on_err : (OpfsError) -> Unit,
) -> Unit {
  if !self.is_live() {
    on_err(UnsupportedTarget("NotBootstrapped"))
    return
  }
  match self.world_dirs.get(world_id) {
    Some(h) => on_ok(h)
    None =>
      js_opfs_get_root(
        fn(root_h) {
          js_opfs_get_dir(
            root_h,
            self.app_namespace,
            true,
            fn(app_h) {
              js_opfs_release_handle(root_h)
              js_opfs_get_dir(
                app_h,
                world_id,
                true,
                fn(w_h) {
                  js_opfs_release_handle(app_h)
                  js_opfs_get_dir(
                    w_h,
                    "regions",
                    true,
                    fn(r_h) {
                      js_opfs_release_handle(w_h)
                      self.world_dirs.set(world_id, r_h)
                      on_ok(r_h)
                    },
                    fn(msg) {
                      js_opfs_release_handle(w_h)
                      on_err(AuthorityUnavailable(msg))
                    },
                  )
                },
                fn(msg) {
                  js_opfs_release_handle(app_h)
                  on_err(AuthorityUnavailable(msg))
                },
              )
            },
            fn(msg) {
              js_opfs_release_handle(root_h)
              on_err(AuthorityUnavailable(msg))
            },
          )
        },
        fn(msg) { on_err(AuthorityUnavailable(msg)) },
      )
  }
}

///|
/// Pure-MoonBit pre-commit-timed write -> commit-phase disarm -> `close()` ->
/// fresh-handle readback sequencing (`SWB3-036`, `SWB3-037`, `SWB3-039`).
fn BrowserOpfsPort::write_and_readback_mbt(
  self : BrowserOpfsPort,
  dir_h : Int,
  file_name : String,
  encoded : Bytes,
  on_readback : (Bytes) -> Unit,
  on_err : (OpfsError) -> Unit,
) -> Unit {
  let aborted : Ref[Bool] = { val: false }
  let committed : Ref[Bool] = { val: false }
  let writable_ref : Ref[Int] = { val: 0 }
  let pre_ms = if self.pre_commit_deadline_ms > 0L {
    self.pre_commit_deadline_ms.to_int()
  } else {
    DEFAULT_PRE_COMMIT_DEADLINE_MS.to_int()
  }
  let timer_id = js_set_timeout(pre_ms, fn() {
    if committed.val || aborted.val {
      return
    }
    aborted.val = true
    let wh = writable_ref.val
    if wh > 0 {
      writable_ref.val = 0
      js_opfs_writable_abort(wh, fn() { () })
    }
    on_err(LockTimeout("pre-commit deadline exceeded: " + file_name))
  })
  let abort_and_fail = fn(err : OpfsError) {
    js_clear_timeout(timer_id)
    let wh = writable_ref.val
    if !committed.val && wh > 0 {
      writable_ref.val = 0
      js_opfs_writable_abort(wh, fn() {
        if !aborted.val {
          on_err(err)
        }
      })
    } else if !aborted.val {
      on_err(err)
    }
  }
  js_opfs_get_file(
    dir_h,
    file_name,
    true,
    fn(fh) {
      if aborted.val {
        js_opfs_release_handle(fh)
        return
      }
      js_opfs_create_writable(
        fh,
        fn(wh) {
          js_opfs_release_handle(fh)
          if aborted.val {
            js_opfs_writable_abort(wh, fn() { () })
            return
          }
          writable_ref.val = wh
          js_opfs_writable_write(
            wh,
            encoded,
            fn() {
              if aborted.val {
                writable_ref.val = 0
                js_opfs_writable_abort(wh, fn() { () })
                return
              }
              // Enter commit phase: disarm pre-commit timer BEFORE writable.close() (`SWB3-036`, `SWB3-037`)
              committed.val = true
              js_clear_timeout(timer_id)
              writable_ref.val = 0
              js_opfs_writable_close(
                wh,
                fn() {
                  // Fresh-handle durable readback under the still-held Web Lock (`SWB3-037`, `SWB3-039`)
                  js_opfs_get_file(
                    dir_h,
                    file_name,
                    false,
                    fn(fresh_fh) {
                      js_opfs_file_read(
                        fresh_fh,
                        fn(fresh_bytes) {
                          js_opfs_release_handle(fresh_fh)
                          on_readback(fresh_bytes)
                        },
                        fn(msg) {
                          js_opfs_release_handle(fresh_fh)
                          on_err(ReadbackMismatch(msg))
                        },
                      )
                    },
                    fn() {
                      on_err(
                        ReadbackMismatch("file missing on fresh OPFS readback"),
                      )
                    },
                    fn(msg) { on_err(ReadbackMismatch(msg)) },
                  )
                },
                fn(msg) { on_err(IoFailure(msg)) },
              )
            },
            fn(msg) { abort_and_fail(IoFailure(msg)) },
          )
        },
        fn(msg) {
          js_opfs_release_handle(fh)
          abort_and_fail(IoFailure(msg))
        },
      )
    },
    fn() { abort_and_fail(IoFailure("unexpected NotFoundError on create=true")) },
    fn(msg) { abort_and_fail(IoFailure(msg)) },
  )
}

///|
/// Opens OPFS authority ONLY after verifying real `navigator.locks` + write-close-readback probe!
pub impl OpfsPort for BrowserOpfsPort with open_world(self, world_id, on_done) {
  if !self.is_live() {
    on_done(Err(UnsupportedTarget("NotBootstrapped")))
    return @web.AbortHandle::noop()
  }
  if !js_opfs_has_storage() {
    on_done(Err(AuthorityUnavailable("OPFS StorageManager unavailable")))
    return @web.AbortHandle::noop()
  }
  if !js_opfs_has_web_locks() {
    on_done(Err(AuthorityUnavailable("Web Locks API required for OPFS")))
    return @web.AbortHandle::noop()
  }
  let probe_lock = "opfs-probe:" + self.app_namespace + ":" + world_id
  let probe_file = "__opfs_probe.tmp"
  let probe_bytes = b"JV3OPFSPROBE"
  self.acquire_web_lock(
    probe_lock,
    fn(release) {
      self.ensure_regions_dir(
        world_id,
        fn(dh) {
          self.write_and_readback_mbt(
            dh,
            probe_file,
            probe_bytes,
            fn(rb) {
              js_opfs_remove_entry(dh, probe_file, fn() {
                release()
                if bytes_equal(rb, probe_bytes) {
                  on_done(Ok(OpfsAuthority))
                } else {
                  on_done(
                    Err(
                      AuthorityUnavailable("OPFS write-close-readback probe mismatch"),
                    ),
                  )
                }
              })
            },
            fn(e) {
              js_opfs_remove_entry(dh, probe_file, fn() {
                release()
                on_done(Err(AuthorityUnavailable(@debug.to_string(e))))
              })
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
  world_id : String,
  dh : Int,
  rx : Int,
  rz : Int,
  on_ok : (DecodedRegion) -> Unit,
  on_err : (OpfsError) -> Unit,
) -> Unit {
  let file_name = region_file_name(rx, rz)
  js_opfs_get_file(
    dh,
    file_name,
    false,
    fn(fh) {
      js_opfs_file_read(
        fh,
        fn(raw) {
          js_opfs_release_handle(fh)
          let (reg, whole_q) = decode_region_or_quarantine_whole(raw, rx, rz)
          self.record_quarantined(world_id, reg.quarantined)
          match whole_q {
            Some(wq) => {
              self.record_whole_quarantine(world_id, wq)
              self.persist_corrupt_backup_once(dh, file_name, raw, fn(bres) {
                match bres {
                  Ok(_) => on_ok(reg)
                  Err(e) => on_err(e)
                }
              })
            }
            None => on_ok(reg)
          }
        },
        fn(msg) {
          js_opfs_release_handle(fh)
          on_err(IoFailure(msg))
        },
      )
    },
    fn() { on_ok({ rx, rz, chunks: [], quarantined: [] }) },
    fn(msg) { on_err(IoFailure(msg)) },
  )
}

///|
pub impl OpfsPort for BrowserOpfsPort with load_region(
  self,
  world_id,
  rx,
  rz,
  on_done,
) {
  if !self.is_live() {
    on_done(Err(UnsupportedTarget("NotBootstrapped")))
    return @web.AbortHandle::noop()
  }
  let key = canonical_lock_key(world_id, rx, rz)
  self.acquire_web_lock(
    key,
    fn(release) {
      self.ensure_regions_dir(
        world_id,
        fn(dh) {
          self.read_region_locked(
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
  if !self.is_live() {
    on_done(Failed(UnsupportedTarget("NotBootstrapped")))
    return @web.AbortHandle::noop()
  }
  let rc = region_of(cx, cz)
  let key = canonical_lock_key(world_id, rc.rx, rc.rz)
  let file_name = region_file_name(rc.rx, rc.rz)
  self.acquire_web_lock(
    key,
    fn(release) {
      self.ensure_regions_dir(
        world_id,
        fn(dh) {
          self.read_region_locked(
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
                  self.write_and_readback_mbt(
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
