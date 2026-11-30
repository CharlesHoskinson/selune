///|
/// Target-private browser IndexedDB host adapter for the `js` target
/// (`SWB2-024`–`SWB2-029`).
///
/// Tier-0 invariants enforced structurally:
/// - ZERO foreign `await`s or JS Promises inside any `IDBTransaction`.
/// - All dependent `ThenStep` continuations run synchronously inside native
///   IndexedDB `onsuccess` handlers while the transaction is active.
/// - `Blob` byte readbacks (`blob.arrayBuffer()` / `FileReader`), SHA-256
///   hashing, storage estimates, and Web Locks execute strictly OUTSIDE
///   transactions.
/// - All declarations are package-private so `pkg.generated.mbti` stays
///   byte-identical across `native`, `js`, and `wasm-gc`.

///|
extern "js" fn js_idb_boot() -> Unit =
  #|() => {
  #|  if (globalThis.__selune_idb_rt) return;
  #|  const rt = {
  #|    nextConn: 1,
  #|    nextTx: 1,
  #|    nextBlobId: 1,
  #|    nextSub: 1,
  #|    nextStash: 1,
  #|    conns: new Map(),
  #|    txs: new Map(),
  #|    subs: new Map(),
  #|    stash: new Map(),
  #|    stashBytes(u8) {
  #|      const id = rt.nextStash++;
  #|      const copy = u8 instanceof Uint8Array
  #|        ? new Uint8Array(u8.buffer, u8.byteOffset, u8.byteLength).slice()
  #|        : new Uint8Array(0);
  #|      rt.stash.set(id, copy);
  #|      return id;
  #|    },
  #|    takeBytes(id) {
  #|      const v = rt.stash.get(id);
  #|      rt.stash.delete(id);
  #|      return v instanceof Uint8Array ? v : new Uint8Array(0);
  #|    },
  #|    dropBytes(id) {
  #|      rt.stash.delete(id);
  #|    },
  #|    releaseSpec(spec) {
  #|      if (!spec || typeof spec !== "object") return;
  #|      if (Array.isArray(spec)) {
  #|        for (let i = 0; i < spec.length; i++) rt.releaseSpec(spec[i]);
  #|        return;
  #|      }
  #|      if (typeof spec.sid === "number") {
  #|        rt.stash.delete(spec.sid | 0);
  #|      }
  #|      for (const k of Object.keys(spec)) {
  #|        const v = spec[k];
  #|        if (v && typeof v === "object") rt.releaseSpec(v);
  #|      }
  #|    },
  #|    defineOwn(obj, k, v) {
  #|      Object.defineProperty(obj, k, {
  #|        value: v,
  #|        enumerable: true,
  #|        writable: true,
  #|        configurable: true,
  #|      });
  #|    },
  #|    isReservedKeyPath(kp) {
  #|      if (kp == null) return false;
  #|      if (Array.isArray(kp)) return kp.some((item) => rt.isReservedKeyPath(item));
  #|      const parts = String(kp).split(".");
  #|      for (let i = 0; i < parts.length; i++) {
  #|        if (parts[i].startsWith("__selune_")) return true;
  #|      }
  #|      return false;
  #|    },
  #|    isPlainObject(v) {
  #|      if (!v || typeof v !== "object" || Array.isArray(v)) return false;
  #|      if (typeof Blob !== "undefined" && v instanceof Blob) return false;
  #|      if (v instanceof ArrayBuffer || ArrayBuffer.isView(v)) return false;
  #|      const proto = Object.getPrototypeOf(v);
  #|      return proto === Object.prototype || proto === null;
  #|    },
  #|    isInternalEnvelope(v) {
  #|      if (!rt.isPlainObject(v)) return false;
  #|      return (
  #|        (Object.prototype.hasOwnProperty.call(v, "__selune_text_val") && v.__selune_text_val === true) ||
  #|        (Object.prototype.hasOwnProperty.call(v, "__selune_v2_envelope") && v.__selune_v2_envelope === "blob")
  #|      );
  #|    },
  #|    isStoredJsonObject(v) {
  #|      return rt.isPlainObject(v) && !rt.isInternalEnvelope(v);
  #|    },
  #|    needsEscapeKey(k) {
  #|      return k === "__selune_text_val" || k === "__selune_v2_envelope" || k.startsWith("__selune_esc_");
  #|    },
  #|    escapeJsonObj(v) {
  #|      if (!rt.isPlainObject(v)) return v;
  #|      const keys = Object.keys(v);
  #|      let any = false;
  #|      for (let i = 0; i < keys.length; i++) {
  #|        if (rt.needsEscapeKey(keys[i])) {
  #|          any = true;
  #|          break;
  #|        }
  #|      }
  #|      if (!any) return v;
  #|      const out = {};
  #|      for (let i = 0; i < keys.length; i++) {
  #|        const k = keys[i];
  #|        rt.defineOwn(out, rt.needsEscapeKey(k) ? ("__selune_esc_" + k) : k, v[k]);
  #|      }
  #|      return out;
  #|    },
  #|    unescapeJsonObj(v) {
  #|      if (!rt.isStoredJsonObject(v)) return v;
  #|      const keys = Object.keys(v);
  #|      let any = false;
  #|      for (let i = 0; i < keys.length; i++) {
  #|        if (keys[i].startsWith("__selune_esc_")) {
  #|          any = true;
  #|          break;
  #|        }
  #|      }
  #|      if (!any) return v;
  #|      const out = {};
  #|      for (let i = 0; i < keys.length; i++) {
  #|        const k = keys[i];
  #|        rt.defineOwn(out, k.startsWith("__selune_esc_") ? k.slice("__selune_esc_".length) : k, v[k]);
  #|      }
  #|      return out;
  #|    },
  #|    isValidIdbKey(k) {
  #|      if (typeof k === "number") return Number.isFinite(k);
  #|      if (typeof k === "string") return true;
  #|      if (k instanceof Date) return !Number.isNaN(k.getTime());
  #|      if (k instanceof ArrayBuffer || ArrayBuffer.isView(k)) return true;
  #|      if (Array.isArray(k)) return k.every((item) => rt.isValidIdbKey(item));
  #|      return false;
  #|    },
  #|    extractInlineKey(val, keyPath) {
  #|      if (keyPath == null) return { ok: false, key: undefined };
  #|      if (rt.isReservedKeyPath(keyPath)) return { ok: false, key: undefined };
  #|      if (Array.isArray(keyPath)) {
  #|        const out = [];
  #|        for (const kp of keyPath) {
  #|          const sub = rt.extractInlineKey(val, kp);
  #|          if (!sub.ok) return { ok: false, key: undefined };
  #|          out.push(sub.key);
  #|        }
  #|        return { ok: true, key: out };
  #|      }
  #|      const kpStr = String(keyPath);
  #|      if (rt.isInternalEnvelope(val)) return { ok: false, key: undefined };
  #|      // Extract directly from `val` (the exact object passed to IndexedDB `put`/`add`),
  #|      // never an unescaped copy, so browser validation and IndexedDB always agree 100%.
  #|      const base = val;
  #|      if (kpStr.length === 0) {
  #|        return rt.isValidIdbKey(base) ? { ok: true, key: base } : { ok: false, key: undefined };
  #|      }
  #|      if (!rt.isPlainObject(base) && typeof base !== "string") return { ok: false, key: undefined };
  #|      const parts = kpStr.split(".");
  #|      let cur = base;
  #|      for (const p of parts) {
  #|        if (typeof cur === "string") {
  #|          if (p !== "length") return { ok: false, key: undefined };
  #|          cur = cur.length;
  #|          continue;
  #|        }
  #|        if (!cur || typeof cur !== "object" || !Object.prototype.hasOwnProperty.call(cur, p)) {
  #|          return { ok: false, key: undefined };
  #|        }
  #|        cur = cur[p];
  #|      }
  #|      return rt.isValidIdbKey(cur) ? { ok: true, key: cur } : { ok: false, key: undefined };
  #|    },
  #|    validateInlineKey(os, k, v) {
  #|      if (os.keyPath == null) return;
  #|      const ext = rt.extractInlineKey(v, os.keyPath);
  #|      if (!ext.ok) {
  #|        throw new Error("DataError: inline key missing or invalid at keyPath '" + String(os.keyPath) + "' in store " + String(os.name || ""));
  #|      }
  #|      if (rt.compareKeys(k, ext.key) !== 0) {
  #|        throw new Error("DataError: inline key mismatch for store " + String(os.name || "") + " at keyPath '" + String(os.keyPath) + "'");
  #|      }
  #|    },
  #|    decodeKey(spec) {
  #|      if (!spec || typeof spec !== "object") return 0;
  #|      if (spec.t === "i") return spec.v | 0;
  #|      if (spec.t === "s") return String(spec.v);
  #|      if (spec.t === "b") return rt.takeBytes(spec.sid);
  #|      if (spec.t === "c" && Array.isArray(spec.v)) {
  #|        return spec.v.map((item) => rt.decodeKey(item));
  #|      }
  #|      return 0;
  #|    },
  #|    encodeKey(k) {
  #|      if (typeof k === "number") return { t: "i", v: k | 0 };
  #|      if (typeof k === "string") return { t: "s", v: k };
  #|      if (k instanceof ArrayBuffer) {
  #|        const id = rt.stashBytes(new Uint8Array(k));
  #|        return { t: "b", sid: id };
  #|      }
  #|      if (ArrayBuffer.isView(k)) {
  #|        const u8 = new Uint8Array(k.buffer, k.byteOffset, k.byteLength);
  #|        const id = rt.stashBytes(u8);
  #|        return { t: "b", sid: id };
  #|      }
  #|      if (Array.isArray(k)) {
  #|        return { t: "c", v: k.map((item) => rt.encodeKey(item)) };
  #|      }
  #|      return { t: "s", v: String(k) };
  #|    },
  #|    decodeValWithFallback(spec, txEntry) {
  #|      if (!spec || typeof spec !== "object") return { val: null, blobFallback: null };
  #|      if (spec.t === "j") {
  #|        return { val: rt.escapeJsonObj(JSON.parse(spec.v)), blobFallback: null };
  #|      }
  #|      if (spec.t === "t") {
  #|        return { val: { __selune_text_val: true, v: String(spec.v) }, blobFallback: null };
  #|      }
  #|      if (spec.t === "b") {
  #|        return { val: rt.takeBytes(spec.sid), blobFallback: null };
  #|      }
  #|      if (spec.t === "blob") {
  #|        const u8 = rt.takeBytes(spec.sid);
  #|        const mime = String(spec.mime || "");
  #|        const fallback = { __selune_v2_envelope: "blob", mime, bytes: u8 };
  #|        if (typeof Blob !== "undefined") {
  #|          return { val: new Blob([u8], { type: mime }), blobFallback: fallback };
  #|        }
  #|        return { val: fallback, blobFallback: null };
  #|      }
  #|      if (spec.t === "pending_blob_ref") {
  #|        const adapterId = typeof spec.adapterId === "string" ? spec.adapterId : "";
  #|        const txToken = spec.txToken | 0;
  #|        const pid = spec.pid | 0;
  #|        const txMatches =
  #|          txEntry != null &&
  #|          !txEntry.done &&
  #|          typeof txEntry.adapterId === "string" &&
  #|          txEntry.adapterId.length > 0 &&
  #|          txEntry.adapterId === adapterId &&
  #|          (txEntry.txToken | 0) > 0 &&
  #|          (txEntry.txToken | 0) === txToken &&
  #|          Array.isArray(txEntry.pendingBlobs);
  #|        const pending = txMatches
  #|          ? txEntry.pendingBlobs.find((item) => item.adapterId === adapterId && (item.txToken | 0) === txToken && (item.pid | 0) === pid)
  #|          : null;
  #|        if (!pending) {
  #|          throw new Error("InvalidPendingBlobRef: pending blob (" + adapterId + ":" + String(txToken) + ":" + String(pid) + ") is not valid in this transaction");
  #|        }
  #|        if (pending.blob !== null && typeof Blob !== "undefined" && pending.blob instanceof Blob) {
  #|          const fb = pending.fallbackBytes instanceof Uint8Array
  #|            ? { __selune_v2_envelope: "blob", mime: pending.mime, bytes: pending.fallbackBytes }
  #|            : null;
  #|          return { val: pending.blob, blobFallback: fb };
  #|        }
  #|        if (pending.fallbackBytes instanceof Uint8Array) {
  #|          const fallback = { __selune_v2_envelope: "blob", mime: pending.mime, bytes: pending.fallbackBytes };
  #|          if (typeof Blob !== "undefined") {
  #|            return { val: new Blob([pending.fallbackBytes], { type: pending.mime }), blobFallback: fallback };
  #|          }
  #|          return { val: fallback, blobFallback: null };
  #|        }
  #|        throw new Error("InvalidPendingBlobRef: pending blob " + String(pid) + " has no backing data");
  #|      }
  #|      return { val: null, blobFallback: null };
  #|    },
  #|    putOrAddWithFallback(os, isAdd, v, k, blobFallback, onOk, onErr) {
  #|      const invoke = (valToWrite) => {
  #|        if (isAdd) {
  #|          return os.keyPath != null ? os.add(valToWrite) : os.add(valToWrite, k);
  #|        }
  #|        return os.keyPath != null ? os.put(valToWrite) : os.put(valToWrite, k);
  #|      };
  #|      const attach = (req, allowFallback) => {
  #|        req.onsuccess = () => onOk();
  #|        req.onerror = (ev) => {
  #|          const err = req.error;
  #|          if (allowFallback && blobFallback !== null && err && err.name === "DataCloneError") {
  #|            if (ev && typeof ev.preventDefault === "function") ev.preventDefault();
  #|            if (ev && typeof ev.stopPropagation === "function") ev.stopPropagation();
  #|            try {
  #|              const retryReq = invoke(blobFallback);
  #|              attach(retryReq, false);
  #|            } catch (retryErr) {
  #|              onErr(retryErr);
  #|            }
  #|            return;
  #|          }
  #|          onErr(err);
  #|        };
  #|      };
  #|      let req;
  #|      let usedFallback = false;
  #|      try {
  #|        req = invoke(v);
  #|      } catch (e) {
  #|        // Safari Private Browsing / WebKit MemoryIDBBackingStore throws DataCloneError on Blob
  #|        if (blobFallback !== null && e && e.name === "DataCloneError") {
  #|          usedFallback = true;
  #|          req = invoke(blobFallback);
  #|        } else {
  #|          throw e;
  #|        }
  #|      }
  #|      attach(req, !usedFallback);
  #|    },
  #|    encodeValSync(val, txEntry) {
  #|      if (val === undefined) return { t: "none" };
  #|      const pendingBlobs = txEntry && Array.isArray(txEntry.pendingBlobs) ? txEntry.pendingBlobs : [];
  #|      const adapterId = txEntry && typeof txEntry.adapterId === "string" ? txEntry.adapterId : "";
  #|      const txToken = txEntry && typeof txEntry.txToken === "number" ? (txEntry.txToken | 0) : 0;
  #|      if (typeof Blob !== "undefined" && val instanceof Blob) {
  #|        const pid = rt.nextBlobId++;
  #|        const mime = String(val.type || "");
  #|        const size = typeof val.size === "number" ? (Math.max(0, Math.min(2147483647, val.size)) | 0) : 0;
  #|        pendingBlobs.push({ adapterId, txToken, pid, blob: val, fallbackBytes: null, mime, size });
  #|        return { t: "pending_blob", adapterId, txToken, pid, mime, size };
  #|      }
  #|      if (val instanceof Uint8Array) {
  #|        const id = rt.stashBytes(val);
  #|        return { t: "b", sid: id };
  #|      }
  #|      if (val instanceof ArrayBuffer) {
  #|        const id = rt.stashBytes(new Uint8Array(val));
  #|        return { t: "b", sid: id };
  #|      }
  #|      if (ArrayBuffer.isView(val)) {
  #|        const id = rt.stashBytes(new Uint8Array(val.buffer, val.byteOffset, val.byteLength));
  #|        return { t: "b", sid: id };
  #|      }
  #|      if (rt.isPlainObject(val) && Object.prototype.hasOwnProperty.call(val, "__selune_text_val") && val.__selune_text_val === true) {
  #|        return { t: "t", v: String(val.v || "") };
  #|      }
  #|      if (rt.isPlainObject(val) && Object.prototype.hasOwnProperty.call(val, "__selune_v2_envelope") && val.__selune_v2_envelope === "blob") {
  #|        const raw = val.bytes;
  #|        const u8 = raw instanceof Uint8Array
  #|          ? new Uint8Array(raw.buffer, raw.byteOffset, raw.byteLength).slice()
  #|          : raw instanceof ArrayBuffer
  #|            ? new Uint8Array(raw).slice()
  #|            : ArrayBuffer.isView(raw)
  #|              ? new Uint8Array(raw.buffer, raw.byteOffset, raw.byteLength).slice()
  #|              : new Uint8Array(0);
  #|        const pid = rt.nextBlobId++;
  #|        const mime = String(val.mime || "");
  #|        const size = Math.max(0, Math.min(2147483647, u8.byteLength)) | 0;
  #|        pendingBlobs.push({ adapterId, txToken, pid, blob: null, fallbackBytes: u8, mime, size });
  #|        return { t: "pending_blob", adapterId, txToken, pid, mime, size };
  #|      }
  #|      const unescaped = rt.isStoredJsonObject(val) ? rt.unescapeJsonObj(val) : val;
  #|      return { t: "j", v: JSON.stringify(unescaped) };
  #|    },
  #|    makeKeyRange(spec) {
  #|      if (!spec || spec.t === "unbounded") return undefined;
  #|      if (typeof IDBKeyRange === "undefined") return undefined;
  #|      if (spec.t === "only") return IDBKeyRange.only(rt.decodeKey(spec.k));
  #|      if (spec.t === "lo") return IDBKeyRange.lowerBound(rt.decodeKey(spec.k), !!spec.open);
  #|      if (spec.t === "hi") return IDBKeyRange.upperBound(rt.decodeKey(spec.k), !!spec.open);
  #|      if (spec.t === "bound") {
  #|        return IDBKeyRange.bound(
  #|          rt.decodeKey(spec.lo),
  #|          rt.decodeKey(spec.hi),
  #|          !!spec.loOpen,
  #|          !!spec.hiOpen
  #|        );
  #|      }
  #|      return undefined;
  #|    },
  #|    keyTypeRank(k) {
  #|      // Exact W3C IndexedDB key ordering: Number < Date < String < Binary < Array
  #|      if (typeof k === "number") return 0;
  #|      if (k instanceof Date) return 1;
  #|      if (typeof k === "string") return 2;
  #|      if (k instanceof ArrayBuffer || ArrayBuffer.isView(k)) return 3;
  #|      if (Array.isArray(k)) return 4;
  #|      return 5;
  #|    },
  #|    compareKeys(a, b) {
  #|      if (typeof indexedDB !== "undefined" && indexedDB && typeof indexedDB.cmp === "function") {
  #|        return indexedDB.cmp(a, b);
  #|      }
  #|      const ra = rt.keyTypeRank(a);
  #|      const rb = rt.keyTypeRank(b);
  #|      if (ra !== rb) return ra < rb ? -1 : 1;
  #|      if (ra === 0) return a < b ? -1 : a > b ? 1 : 0;
  #|      if (ra === 1) {
  #|        const ta = a.getTime();
  #|        const tb = b.getTime();
  #|        return ta < tb ? -1 : ta > tb ? 1 : 0;
  #|      }
  #|      if (ra === 2) {
  #|        const m = Math.min(a.length, b.length);
  #|        for (let i = 0; i < m; i++) {
  #|          const ca = a.charCodeAt(i);
  #|          const cb = b.charCodeAt(i);
  #|          if (ca !== cb) return ca < cb ? -1 : 1;
  #|        }
  #|        return a.length < b.length ? -1 : a.length > b.length ? 1 : 0;
  #|      }
  #|      if (ra === 3) {
  #|        const ua = a instanceof ArrayBuffer ? new Uint8Array(a) : new Uint8Array(a.buffer, a.byteOffset, a.byteLength);
  #|        const ub = b instanceof ArrayBuffer ? new Uint8Array(b) : new Uint8Array(b.buffer, b.byteOffset, b.byteLength);
  #|        const m = Math.min(ua.length, ub.length);
  #|        for (let i = 0; i < m; i++) {
  #|          if (ua[i] !== ub[i]) return ua[i] < ub[i] ? -1 : 1;
  #|        }
  #|        return ua.length < ub.length ? -1 : ua.length > ub.length ? 1 : 0;
  #|      }
  #|      if (ra === 4) {
  #|        const m = Math.min(a.length, b.length);
  #|        for (let i = 0; i < m; i++) {
  #|          const c = rt.compareKeys(a[i], b[i]);
  #|          if (c !== 0) return c;
  #|        }
  #|        return a.length < b.length ? -1 : a.length > b.length ? 1 : 0;
  #|      }
  #|      return 0;
  #|    },
  #|    readBlobBytes(blob) {
  #|      if (typeof blob.arrayBuffer === "function") {
  #|        return blob.arrayBuffer().then((buf) => new Uint8Array(buf));
  #|      }
  #|      return new Promise((resolve, reject) => {
  #|        const fr = new FileReader();
  #|        fr.onload = () => resolve(new Uint8Array(fr.result));
  #|        fr.onerror = () => reject(fr.error || new Error("FileReader failed"));
  #|        fr.readAsArrayBuffer(blob);
  #|      });
  #|    },
  #|    classifyErr(err, fallbackCode) {
  #|      const name = err && err.name ? String(err.name) : "";
  #|      const msg = err && err.message ? String(err.message) : String(err || "idb_error");
  #|      if (name === "QuotaExceededError") return { code: 5, msg };
  #|      if (name === "VersionError") return { code: 2, msg };
  #|      if (name === "AbortError") return { code: fallbackCode, msg };
  #|      return { code: fallbackCode, msg: name ? name + ": " + msg : msg };
  #|    }
  #|  };
  #|  globalThis.__selune_idb_rt = rt;
  #|}

///|
fn init {
  js_idb_boot()
}

///|
extern "js" fn js_idb_is_supported() -> Bool =
  #|() => typeof indexedDB !== "undefined" && indexedDB !== null && typeof indexedDB.open === "function"

///|
extern "js" fn js_idb_random_realm_id() -> String =
  #|() => {
  #|  try {
  #|    if (typeof crypto !== "undefined" && crypto) {
  #|      if (typeof crypto.randomUUID === "function") {
  #|        return crypto.randomUUID();
  #|      }
  #|      if (typeof crypto.getRandomValues === "function") {
  #|        const bytes = new Uint8Array(16);
  #|        crypto.getRandomValues(bytes);
  #|        bytes[6] = (bytes[6] & 0x0f) | 0x40;
  #|        bytes[8] = (bytes[8] & 0x3f) | 0x80;
  #|        let hex = "";
  #|        for (let i = 0; i < 16; i++) {
  #|          hex += bytes[i].toString(16).padStart(2, "0");
  #|        }
  #|        return hex.slice(0, 8) + "-" + hex.slice(8, 12) + "-" + hex.slice(12, 16) + "-" + hex.slice(16, 20) + "-" + hex.slice(20);
  #|      }
  #|    }
  #|  } catch (_) {}
  #|  const r1 = Math.floor(Math.random() * 0xffffffff).toString(16).padStart(8, "0");
  #|  const r2 = Math.floor(Math.random() * 0xffffffff).toString(16).padStart(8, "0");
  #|  const ts = Date.now().toString(16);
  #|  return ts + "-" + r1 + "-" + r2;
  #|}

///|
extern "js" fn js_idb_stash_bytes(b : Bytes) -> Int =
  #|(b) => globalThis.__selune_idb_rt.stashBytes(b)

///|
extern "js" fn js_idb_take_bytes(id : Int) -> Bytes =
  #|(id) => globalThis.__selune_idb_rt.takeBytes(id)

///|
extern "js" fn js_idb_drop_stashed(id : Int) -> Unit =
  #|(id) => globalThis.__selune_idb_rt.dropBytes(id)

///|
extern "js" fn js_idb_close_conn(conn_id : Int) -> Unit =
  #|(connId) => {
  #|  const rt = globalThis.__selune_idb_rt;
  #|  const entry = rt.conns.get(connId);
  #|  if (!entry) return;
  #|  entry.closing = true;
  #|  entry.closed = true;
  #|  rt.conns.delete(connId);
  #|  try { entry.db.close(); } catch (_) {}
  #|}

///|
extern "js" fn js_idb_is_closed(conn_id : Int) -> Bool =
  #|(connId) => {
  #|  const rt = globalThis.__selune_idb_rt;
  #|  const entry = rt.conns.get(connId);
  #|  return !entry || !!entry.closed || !!entry.closing;
  #|}

///|
extern "js" fn js_idb_open_raw(
  schema_json : String,
  resolve_mig_payload : (Int, Int) -> String,
  advance_upgrade_rev : (Int, Int) -> String,
  on_blocked : (Int, Int) -> Unit,
  on_versionchange : (Int, Int) -> Unit,
  on_ok : (Int, Int, Int, Int, Int) -> Unit,
  on_err : (Int, String) -> Unit,
) -> () -> Unit =
  #|(schemaJson, resolveMigPayload, advanceUpgradeRev, onBlocked, onVersionChange, onOk, onErr) => {
  #|  const rt = globalThis.__selune_idb_rt;
  #|  if (typeof indexedDB === "undefined" || !indexedDB || typeof indexedDB.open !== "function") {
  #|    onErr(13, "indexedDB unavailable in current runtime");
  #|    return () => {};
  #|  }
  #|  let schema;
  #|  try {
  #|    schema = JSON.parse(schemaJson);
  #|  } catch (e) {
  #|    onErr(3, "invalid schema json: " + String(e));
  #|    return () => {};
  #|  }
  #|  let cancelled = false;
  #|  let settled = false;
  #|  let upgradeTx = null;
  #|  let upgradedFrom = -1;
  #|  let migrationErr = null;
  #|  let req;
  #|  try {
  #|    req = indexedDB.open(schema.db_name, schema.version);
  #|  } catch (e) {
  #|    const c = rt.classifyErr(e, 3);
  #|    onErr(c.code, c.msg);
  #|    return () => {};
  #|  }
  #|  req.onblocked = (ev) => {
  #|    if (cancelled || settled) return;
  #|    const oldV = ev && typeof ev.oldVersion === "number" ? (ev.oldVersion | 0) : 0;
  #|    onBlocked(oldV, schema.version | 0);
  #|  };
  #|  req.onupgradeneeded = (ev) => {
  #|    const db = req.result;
  #|    const tx = req.transaction;
  #|    upgradeTx = tx;
  #|    const oldV = ev && typeof ev.oldVersion === "number" ? (ev.oldVersion | 0) : 0;
  #|    upgradedFrom = oldV;
  #|    if (cancelled) {
  #|      try { tx.abort(); } catch (_) {}
  #|      return;
  #|    }
  #|    try {
  #|      if (!db.objectStoreNames.contains("__selune_idb_meta")) {
  #|        db.createObjectStore("__selune_idb_meta");
  #|      }
  #|      const createStoreSpec = (st) => {
  #|        if (st.key_path != null && rt.isReservedKeyPath(st.key_path)) {
  #|          throw new Error("Reserved __selune_ keyPath not allowed on store " + String(st.name || ""));
  #|        }
  #|        let os;
  #|        if (!db.objectStoreNames.contains(st.name)) {
  #|          os = st.key_path != null
  #|            ? db.createObjectStore(st.name, { keyPath: st.key_path })
  #|            : db.createObjectStore(st.name);
  #|        } else {
  #|          os = tx.objectStore(st.name);
  #|        }
  #|        for (const ix of (st.indexes || [])) {
  #|          if (rt.isReservedKeyPath(ix.key_path)) {
  #|            throw new Error("Reserved __selune_ keyPath not allowed on index " + String(ix.name || ""));
  #|          }
  #|          if (!os.indexNames.contains(ix.name)) {
  #|            os.createIndex(ix.name, ix.key_path, { unique: !!ix.unique, multiEntry: !!ix.multi_entry });
  #|          }
  #|        }
  #|      };
  #|      if (oldV === 0) {
  #|        for (const st of (schema.stores || [])) {
  #|          createStoreSpec(st);
  #|        }
  #|      }
  #|      const migOps = [];
  #|      for (const step of (schema.migrations || [])) {
  #|        const shouldRun = oldV === 0
  #|          ? (step.from_version === 0 && step.to_version <= schema.version)
  #|          : (step.from_version >= oldV && step.to_version <= schema.version);
  #|        if (shouldRun) {
  #|          for (const op of (step.ops || [])) migOps.push(op);
  #|        }
  #|      }
  #|      const finishUpgrade = () => {
  #|        const meta = tx.objectStore("__selune_idb_meta");
  #|        if (oldV === 0 && migOps.length === 0) {
  #|          meta.put({ epoch: 1, revision: 0 }, "rev");
  #|          return;
  #|        }
  #|        // Advance durable revision in _meta whenever a schema upgrade or seed migration actually runs
  #|        const greq = meta.get("rev");
  #|        greq.onsuccess = () => {
  #|          try {
  #|            const cur = greq.result;
  #|            const curEpoch = cur && typeof cur.epoch === "number" ? (cur.epoch | 0) : 1;
  #|            const curRev = cur && typeof cur.revision === "number" ? (cur.revision | 0) : 0;
  #|            const next = JSON.parse(advanceUpgradeRev(curEpoch, curRev));
  #|            if (!next || !next.ok) {
  #|              migrationErr = next && next.err ? String(next.err) : "revision exhausted during upgrade";
  #|              try { tx.abort(); } catch (_) {}
  #|              return;
  #|            }
  #|            const preq = meta.put({ epoch: next.epoch | 0, revision: next.revision | 0 }, "rev");
  #|            preq.onerror = () => {
  #|              migrationErr = preq.error && preq.error.message ? String(preq.error.message) : "meta revision update failed";
  #|              try { tx.abort(); } catch (_) {}
  #|            };
  #|          } catch (e) {
  #|            migrationErr = e && e.message ? String(e.message) : String(e);
  #|            try { tx.abort(); } catch (_) {}
  #|          }
  #|        };
  #|        greq.onerror = () => {
  #|          migrationErr = greq.error && greq.error.message ? String(greq.error.message) : "meta revision read failed";
  #|          try { tx.abort(); } catch (_) {}
  #|        };
  #|      };
  #|      const runMigOp = (idx) => {
  #|        try {
  #|          while (idx < migOps.length) {
  #|            const op = migOps[idx++];
  #|            if (op.k === "create_store") {
  #|              createStoreSpec(op.store);
  #|            } else if (op.k === "delete_store") {
  #|              if (db.objectStoreNames.contains(op.name)) db.deleteObjectStore(op.name);
  #|            } else if (op.k === "create_index") {
  #|              if (rt.isReservedKeyPath(op.index && op.index.key_path)) {
  #|                throw new Error("Reserved __selune_ keyPath not allowed on index " + String(op.index && op.index.name || ""));
  #|              }
  #|              const os = tx.objectStore(op.store);
  #|              if (!os.indexNames.contains(op.index.name)) {
  #|                os.createIndex(op.index.name, op.index.key_path, {
  #|                  unique: !!op.index.unique,
  #|                  multiEntry: !!op.index.multi_entry
  #|                });
  #|              }
  #|            } else if (op.k === "delete_index") {
  #|              const os = tx.objectStore(op.store);
  #|              if (os.indexNames.contains(op.index_name)) os.deleteIndex(op.index_name);
  #|            } else if (op.k === "put_record") {
  #|              let payload = null;
  #|              let k;
  #|              let decoded;
  #|              let os;
  #|              try {
  #|                payload = JSON.parse(resolveMigPayload(op.step_idx | 0, op.op_idx | 0));
  #|                os = tx.objectStore(op.store);
  #|                k = rt.decodeKey(payload.key);
  #|                decoded = rt.decodeValWithFallback(payload.val, null);
  #|                rt.validateInlineKey(os, k, decoded.val);
  #|              } finally {
  #|                rt.releaseSpec(payload);
  #|              }
  #|              rt.putOrAddWithFallback(
  #|                os,
  #|                false,
  #|                decoded.val,
  #|                k,
  #|                decoded.blobFallback,
  #|                () => runMigOp(idx),
  #|                (err) => {
  #|                  migrationErr = err && err.message ? String(err.message) : "put_record failed";
  #|                  try { tx.abort(); } catch (_) {}
  #|                }
  #|              );
  #|              return;
  #|            } else if (op.k === "delete_record") {
  #|              let payload = null;
  #|              let k;
  #|              let os;
  #|              try {
  #|                payload = JSON.parse(resolveMigPayload(op.step_idx | 0, op.op_idx | 0));
  #|                os = tx.objectStore(op.store);
  #|                k = rt.decodeKey(payload.key);
  #|              } finally {
  #|                rt.releaseSpec(payload);
  #|              }
  #|              const dreq = os.delete(k);
  #|              dreq.onsuccess = () => runMigOp(idx);
  #|              dreq.onerror = () => {
  #|                migrationErr = dreq.error && dreq.error.message ? String(dreq.error.message) : "delete_record failed";
  #|                try { tx.abort(); } catch (_) {}
  #|              };
  #|              return;
  #|            } else if (op.k === "copy_store") {
  #|              const src = tx.objectStore(op.from_store);
  #|              const dst = tx.objectStore(op.to_store);
  #|              const curReq = src.openCursor();
  #|              curReq.onsuccess = (cev) => {
  #|                const c = cev.target.result;
  #|                if (!c) { runMigOp(idx); return; }
  #|                try {
  #|                  rt.validateInlineKey(dst, c.key, c.value);
  #|                  if (dst.keyPath != null) dst.put(c.value);
  #|                  else dst.put(c.value, c.key);
  #|                } catch (e) {
  #|                  migrationErr = e && e.message ? String(e.message) : String(e);
  #|                  try { tx.abort(); } catch (_) {}
  #|                  return;
  #|                }
  #|                c.continue();
  #|              };
  #|              curReq.onerror = () => {
  #|                migrationErr = curReq.error && curReq.error.message ? String(curReq.error.message) : "copy_store failed";
  #|                try { tx.abort(); } catch (_) {}
  #|              };
  #|              return;
  #|            } else if (op.k === "set_json_field") {
  #|              const os = tx.objectStore(op.store);
  #|              const fieldVal = JSON.parse(op.value_json);
  #|              const storedField = rt.needsEscapeKey(op.field) ? ("__selune_esc_" + op.field) : op.field;
  #|              const curReq = os.openCursor();
  #|              curReq.onsuccess = (cev) => {
  #|                const c = cev.target.result;
  #|                if (!c) { runMigOp(idx); return; }
  #|                // Restrict SetJsonField strictly to stored plain JSON objects;
  #|                // preserve Blob, Uint8Array, ArrayBuffer, Array, primitives, and internal envelopes untouched.
  #|                // Use Object.defineProperty for every key so own "__proto__" JSON fields are preserved identically to MockIndexedDbPort.
  #|                if (rt.isStoredJsonObject(c.value)) {
  #|                  const updated = {};
  #|                  const existingKeys = Object.keys(c.value);
  #|                  for (let i = 0; i < existingKeys.length; i++) {
  #|                    const k = existingKeys[i];
  #|                    rt.defineOwn(updated, k, c.value[k]);
  #|                  }
  #|                  rt.defineOwn(updated, storedField, fieldVal);
  #|                  const ureq = c.update(updated);
  #|                  if (ureq) {
  #|                    ureq.onerror = () => {
  #|                      migrationErr = ureq.error && ureq.error.message ? String(ureq.error.message) : "set_json_field update failed";
  #|                      try { tx.abort(); } catch (_) {}
  #|                    };
  #|                  }
  #|                }
  #|                c.continue();
  #|              };
  #|              curReq.onerror = () => {
  #|                migrationErr = curReq.error && curReq.error.message ? String(curReq.error.message) : "set_json_field failed";
  #|                try { tx.abort(); } catch (_) {}
  #|              };
  #|              return;
  #|            } else if (op.k === "fail") {
  #|              migrationErr = String(op.reason || "migration failed");
  #|              tx.abort();
  #|              return;
  #|            }
  #|          }
  #|          finishUpgrade();
  #|        } catch (e) {
  #|          migrationErr = e && e.message ? String(e.message) : String(e);
  #|          try { tx.abort(); } catch (_) {}
  #|        }
  #|      };
  #|      runMigOp(0);
  #|    } catch (e) {
  #|      migrationErr = e && e.message ? String(e.message) : String(e);
  #|      try { tx.abort(); } catch (_) {}
  #|    }
  #|  };
  #|  req.onerror = () => {
  #|    if (cancelled || settled) return;
  #|    settled = true;
  #|    if (migrationErr !== null) {
  #|      onErr(3, migrationErr);
  #|      return;
  #|    }
  #|    const c = rt.classifyErr(req.error, 4);
  #|    onErr(c.code, c.msg);
  #|  };
  #|  req.onsuccess = () => {
  #|    const db = req.result;
  #|    if (cancelled || settled) {
  #|      try { db.close(); } catch (_) {}
  #|      return;
  #|    }
  #|    const connId = rt.nextConn++;
  #|    const entry = { db, closing: false, closed: false, dbName: schema.db_name, version: db.version | 0 };
  #|    rt.conns.set(connId, entry);
  #|    db.onversionchange = (vcEv) => {
  #|      entry.closing = true;
  #|      entry.closed = true;
  #|      rt.conns.delete(connId);
  #|      try { db.close(); } catch (_) {}
  #|      const oldV = vcEv && typeof vcEv.oldVersion === "number" ? (vcEv.oldVersion | 0) : (db.version | 0);
  #|      const newV = vcEv && typeof vcEv.newVersion === "number" ? (vcEv.newVersion | 0) : -1;
  #|      onVersionChange(oldV, newV);
  #|    };
  #|    db.onclose = () => {
  #|      entry.closed = true;
  #|      rt.conns.delete(connId);
  #|    };
  #|    // Read durable revision from __selune_idb_meta before delivering OpenOutcome
  #|    try {
  #|      const rtx = db.transaction(["__selune_idb_meta"], "readonly");
  #|      let epoch = 1;
  #|      let rev = 0;
  #|      const greq = rtx.objectStore("__selune_idb_meta").get("rev");
  #|      greq.onsuccess = () => {
  #|        const v = greq.result;
  #|        if (v && typeof v.epoch === "number" && typeof v.revision === "number") {
  #|          epoch = v.epoch | 0;
  #|          rev = v.revision | 0;
  #|        }
  #|      };
  #|      rtx.oncomplete = () => {
  #|        if (cancelled || settled) {
  #|          entry.closed = true;
  #|          rt.conns.delete(connId);
  #|          try { db.close(); } catch (_) {}
  #|          return;
  #|        }
  #|        settled = true;
  #|        onOk(connId, db.version | 0, epoch, rev, upgradedFrom);
  #|      };
  #|      rtx.onabort = () => {
  #|        if (cancelled || settled) return;
  #|        settled = true;
  #|        onOk(connId, db.version | 0, 1, 0, upgradedFrom);
  #|      };
  #|    } catch (_) {
  #|      settled = true;
  #|      onOk(connId, db.version | 0, 1, 0, upgradedFrom);
  #|    }
  #|  };
  #|  return () => {
  #|    if (cancelled) return;
  #|    cancelled = true;
  #|    if (upgradeTx) {
  #|      try { upgradeTx.abort(); } catch (_) {}
  #|    }
  #|    if (!settled) {
  #|      settled = true;
  #|      onErr(1, "open cancelled");
  #|    }
  #|  };
  #|}

///|
extern "js" fn js_idb_tx_open(
  conn_id : Int,
  adapter_id : String,
  stores_json : String,
  is_rw : Bool,
  durability_code : Int,
  on_complete : () -> Unit,
  on_abort : (Int, String) -> Unit,
) -> Int =
  #|(connId, adapterId, storesJson, isRw, durabilityCode, onComplete, onAbort) => {
  #|  const rt = globalThis.__selune_idb_rt;
  #|  const entry = rt.conns.get(connId);
  #|  if (!entry || entry.closed || entry.closing) {
  #|    onAbort(12, "database connection closed");
  #|    return 0;
  #|  }
  #|  let scope;
  #|  try {
  #|    scope = JSON.parse(storesJson);
  #|  } catch (e) {
  #|    onAbort(4, "invalid scope json");
  #|    return 0;
  #|  }
  #|  if (!scope.includes("__selune_idb_meta")) scope.push("__selune_idb_meta");
  #|  const mode = isRw ? "readwrite" : "readonly";
  #|  const opts = durabilityCode === 1
  #|    ? { durability: "strict" }
  #|    : durabilityCode === 2
  #|      ? { durability: "relaxed" }
  #|      : { durability: "default" };
  #|  let tx;
  #|  try {
  #|    tx = entry.db.transaction(scope, mode, opts);
  #|  } catch (e) {
  #|    try {
  #|      tx = entry.db.transaction(scope, mode);
  #|    } catch (e2) {
  #|      const c = rt.classifyErr(e2, 4);
  #|      onAbort(c.code, c.msg);
  #|      return 0;
  #|    }
  #|  }
  #|  const txId = rt.nextTx++;
  #|  const txEntry = { tx, adapterId: String(adapterId || ""), txToken: txId, done: false, firstErr: null, pendingBlobs: [] };
  #|  rt.txs.set(txId, txEntry);
  #|  tx.oncomplete = () => {
  #|    if (txEntry.done) return;
  #|    txEntry.done = true;
  #|    onComplete();
  #|  };
  #|  const handleFail = () => {
  #|    if (txEntry.done) return;
  #|    txEntry.done = true;
  #|    rt.txs.delete(txId);
  #|    const c = txEntry.firstErr || rt.classifyErr(tx.error, 4);
  #|    onAbort(c.code, c.msg);
  #|  };
  #|  tx.onabort = handleFail;
  #|  tx.onerror = (ev) => {
  #|    if (!txEntry.firstErr && ev && ev.target && ev.target.error) {
  #|      txEntry.firstErr = rt.classifyErr(ev.target.error, 4);
  #|    }
  #|  };
  #|  return txId;
  #|}

///|
extern "js" fn js_idb_tx_abort(tx_id : Int) -> Unit =
  #|(txId) => {
  #|  const rt = globalThis.__selune_idb_rt;
  #|  const txEntry = rt.txs.get(txId);
  #|  if (!txEntry || txEntry.done) return;
  #|  try { txEntry.tx.abort(); } catch (_) {}
  #|}

///|
extern "js" fn js_idb_tx_cleanup(tx_id : Int) -> Unit =
  #|(txId) => {
  #|  globalThis.__selune_idb_rt.txs.delete(txId);
  #|}

///|
extern "js" fn js_idb_tx_read_meta(
  tx_id : Int,
  on_ok : (Int, Int) -> Unit,
  on_err : (Int, String) -> Unit,
) -> Unit =
  #|(txId, onOk, onErr) => {
  #|  const rt = globalThis.__selune_idb_rt;
  #|  const txEntry = rt.txs.get(txId);
  #|  if (!txEntry || txEntry.done) return;
  #|  try {
  #|    const req = txEntry.tx.objectStore("__selune_idb_meta").get("rev");
  #|    req.onsuccess = () => {
  #|      const v = req.result;
  #|      const epoch = v && typeof v.epoch === "number" ? (v.epoch | 0) : 1;
  #|      const rev = v && typeof v.revision === "number" ? (v.revision | 0) : 0;
  #|      onOk(epoch, rev);
  #|    };
  #|    req.onerror = () => {
  #|      const c = rt.classifyErr(req.error, 4);
  #|      if (!txEntry.firstErr) txEntry.firstErr = c;
  #|      onErr(c.code, c.msg);
  #|    };
  #|  } catch (e) {
  #|    const c = rt.classifyErr(e, 4);
  #|    if (!txEntry.firstErr) txEntry.firstErr = c;
  #|    onErr(c.code, c.msg);
  #|  }
  #|}

///|
extern "js" fn js_idb_tx_write_meta(
  tx_id : Int,
  epoch : Int,
  rev : Int,
  on_err : (Int, String) -> Unit,
) -> Unit =
  #|(txId, epoch, rev, onErr) => {
  #|  const rt = globalThis.__selune_idb_rt;
  #|  const txEntry = rt.txs.get(txId);
  #|  if (!txEntry || txEntry.done) return;
  #|  try {
  #|    const req = txEntry.tx.objectStore("__selune_idb_meta").put({ epoch: epoch | 0, revision: rev | 0 }, "rev");
  #|    req.onerror = () => {
  #|      const c = rt.classifyErr(req.error, 4);
  #|      if (!txEntry.firstErr) txEntry.firstErr = c;
  #|      onErr(c.code, c.msg);
  #|    };
  #|  } catch (e) {
  #|    const c = rt.classifyErr(e, 4);
  #|    if (!txEntry.firstErr) txEntry.firstErr = c;
  #|    onErr(c.code, c.msg);
  #|  }
  #|}

///|
extern "js" fn js_idb_tx_get(
  tx_id : Int,
  store : String,
  key_json : String,
  on_ok : (String) -> Unit,
  on_err : (Int, String) -> Unit,
) -> Unit =
  #|(txId, store, keyJson, onOk, onErr) => {
  #|  const rt = globalThis.__selune_idb_rt;
  #|  let keySpec = null;
  #|  try {
  #|    keySpec = JSON.parse(keyJson);
  #|    const txEntry = rt.txs.get(txId);
  #|    if (!txEntry || txEntry.done) return;
  #|    const k = rt.decodeKey(keySpec);
  #|    const req = txEntry.tx.objectStore(store).get(k);
  #|    req.onsuccess = () => {
  #|      const enc = rt.encodeValSync(req.result, txEntry);
  #|      try {
  #|        onOk(JSON.stringify(enc));
  #|      } finally {
  #|        rt.releaseSpec(enc);
  #|      }
  #|    };
  #|    req.onerror = () => {
  #|      const c = rt.classifyErr(req.error, 4);
  #|      if (!txEntry.firstErr) txEntry.firstErr = c;
  #|      onErr(c.code, c.msg);
  #|    };
  #|  } catch (e) {
  #|    const txEntry = rt.txs.get(txId);
  #|    const c = rt.classifyErr(e, 4);
  #|    if (txEntry && !txEntry.firstErr) txEntry.firstErr = c;
  #|    onErr(c.code, c.msg);
  #|  } finally {
  #|    rt.releaseSpec(keySpec);
  #|  }
  #|}

///|
extern "js" fn js_idb_tx_put_or_add(
  tx_id : Int,
  store : String,
  is_add : Bool,
  key_json : String,
  val_json : String,
  on_ok : () -> Unit,
  on_err : (Int, String) -> Unit,
) -> Unit =
  #|(txId, store, isAdd, keyJson, valJson, onOk, onErr) => {
  #|  const rt = globalThis.__selune_idb_rt;
  #|  let keySpec = null;
  #|  let valSpec = null;
  #|  try {
  #|    keySpec = JSON.parse(keyJson);
  #|    valSpec = JSON.parse(valJson);
  #|    const txEntry = rt.txs.get(txId);
  #|    if (!txEntry || txEntry.done) return;
  #|    const os = txEntry.tx.objectStore(store);
  #|    const k = rt.decodeKey(keySpec);
  #|    const decoded = rt.decodeValWithFallback(valSpec, txEntry);
  #|    rt.validateInlineKey(os, k, decoded.val);
  #|    rt.putOrAddWithFallback(
  #|      os,
  #|      isAdd,
  #|      decoded.val,
  #|      k,
  #|      decoded.blobFallback,
  #|      () => onOk(),
  #|      (err) => {
  #|        const c = rt.classifyErr(err, 4);
  #|        if (!txEntry.firstErr) txEntry.firstErr = c;
  #|        onErr(c.code, c.msg);
  #|      }
  #|    );
  #|  } catch (e) {
  #|    const txEntry = rt.txs.get(txId);
  #|    const c = rt.classifyErr(e, 4);
  #|    if (txEntry && !txEntry.firstErr) txEntry.firstErr = c;
  #|    onErr(c.code, c.msg);
  #|  } finally {
  #|    rt.releaseSpec(keySpec);
  #|    rt.releaseSpec(valSpec);
  #|  }
  #|}

///|
extern "js" fn js_idb_tx_delete(
  tx_id : Int,
  store : String,
  key_json : String,
  on_ok : () -> Unit,
  on_err : (Int, String) -> Unit,
) -> Unit =
  #|(txId, store, keyJson, onOk, onErr) => {
  #|  const rt = globalThis.__selune_idb_rt;
  #|  let keySpec = null;
  #|  try {
  #|    keySpec = JSON.parse(keyJson);
  #|    const txEntry = rt.txs.get(txId);
  #|    if (!txEntry || txEntry.done) return;
  #|    const k = rt.decodeKey(keySpec);
  #|    const req = txEntry.tx.objectStore(store).delete(k);
  #|    req.onsuccess = () => onOk();
  #|    req.onerror = () => {
  #|      const c = rt.classifyErr(req.error, 4);
  #|      if (!txEntry.firstErr) txEntry.firstErr = c;
  #|      onErr(c.code, c.msg);
  #|    };
  #|  } catch (e) {
  #|    const txEntry = rt.txs.get(txId);
  #|    const c = rt.classifyErr(e, 4);
  #|    if (txEntry && !txEntry.firstErr) txEntry.firstErr = c;
  #|    onErr(c.code, c.msg);
  #|  } finally {
  #|    rt.releaseSpec(keySpec);
  #|  }
  #|}

///|
extern "js" fn js_idb_tx_clear(
  tx_id : Int,
  store : String,
  on_ok : () -> Unit,
  on_err : (Int, String) -> Unit,
) -> Unit =
  #|(txId, store, onOk, onErr) => {
  #|  const rt = globalThis.__selune_idb_rt;
  #|  const txEntry = rt.txs.get(txId);
  #|  if (!txEntry || txEntry.done) return;
  #|  try {
  #|    const req = txEntry.tx.objectStore(store).clear();
  #|    req.onsuccess = () => onOk();
  #|    req.onerror = () => {
  #|      const c = rt.classifyErr(req.error, 4);
  #|      if (!txEntry.firstErr) txEntry.firstErr = c;
  #|      onErr(c.code, c.msg);
  #|    };
  #|  } catch (e) {
  #|    const c = rt.classifyErr(e, 4);
  #|    if (!txEntry.firstErr) txEntry.firstErr = c;
  #|    onErr(c.code, c.msg);
  #|  }
  #|}

///|
extern "js" fn js_idb_tx_count(
  tx_id : Int,
  store : String,
  index_name : String,
  range_json : String,
  on_ok : (Int) -> Unit,
  on_err : (Int, String) -> Unit,
) -> Unit =
  #|(txId, store, indexName, rangeJson, onOk, onErr) => {
  #|  const rt = globalThis.__selune_idb_rt;
  #|  let rangeSpec = null;
  #|  try {
  #|    rangeSpec = JSON.parse(rangeJson);
  #|    const txEntry = rt.txs.get(txId);
  #|    if (!txEntry || txEntry.done) return;
  #|    const os = txEntry.tx.objectStore(store);
  #|    const src = indexName.length > 0 ? os.index(indexName) : os;
  #|    const rng = rt.makeKeyRange(rangeSpec);
  #|    const req = rng !== undefined ? src.count(rng) : src.count();
  #|    req.onsuccess = () => onOk(req.result | 0);
  #|    req.onerror = () => {
  #|      const c = rt.classifyErr(req.error, 4);
  #|      if (!txEntry.firstErr) txEntry.firstErr = c;
  #|      onErr(c.code, c.msg);
  #|    };
  #|  } catch (e) {
  #|    const txEntry = rt.txs.get(txId);
  #|    const c = rt.classifyErr(e, 4);
  #|    if (txEntry && !txEntry.firstErr) txEntry.firstErr = c;
  #|    onErr(c.code, c.msg);
  #|  } finally {
  #|    rt.releaseSpec(rangeSpec);
  #|  }
  #|}

///|
extern "js" fn js_idb_tx_read_range(
  tx_id : Int,
  query_json : String,
  on_ok : (String) -> Unit,
  on_err : (Int, String) -> Unit,
) -> Unit =
  #|(txId, queryJson, onOk, onErr) => {
  #|  const rt = globalThis.__selune_idb_rt;
  #|  let q = null;
  #|  try {
  #|    q = JSON.parse(queryJson);
  #|    const txEntry = rt.txs.get(txId);
  #|    if (!txEntry || txEntry.done) return;
  #|    const os = txEntry.tx.objectStore(q.store);
  #|    const hasIdx = typeof q.index === "string" && q.index.length > 0;
  #|    const src = hasIdx ? os.index(q.index) : os;
  #|    const rng = rt.makeKeyRange(q.range);
  #|    const isPrev = q.dir === "prev" || q.dir === "prevunique";
  #|    const cont = q.cont ? { ik: rt.decodeKey(q.cont.ik), pk: rt.decodeKey(q.cont.pk) } : null;
  #|    const rows = [];
  #|    let hasMore = false;
  #|    const deliver = (more) => {
  #|      const payload = { rows, has_more: more };
  #|      try {
  #|        onOk(JSON.stringify(payload));
  #|      } finally {
  #|        rt.releaseSpec(payload);
  #|      }
  #|    };
  #|    const req = src.openCursor(rng, q.dir);
  #|    req.onsuccess = (ev) => {
  #|      const cursor = ev.target.result;
  #|      if (!cursor) {
  #|        deliver(hasMore);
  #|        return;
  #|      }
  #|      const ik = cursor.key;
  #|      const pk = cursor.primaryKey;
  #|      if (cont !== null) {
  #|        const ci = rt.compareKeys(ik, cont.ik);
  #|        const cp = ci === 0 ? rt.compareKeys(pk, cont.pk) : ci;
  #|        const shouldSkip = isPrev ? cp >= 0 : cp <= 0;
  #|        if (shouldSkip) {
  #|          cursor.continue();
  #|          return;
  #|        }
  #|      }
  #|      if (rows.length >= q.limit) {
  #|        hasMore = true;
  #|        deliver(true);
  #|        return;
  #|      }
  #|      rows.push({
  #|        pk: rt.encodeKey(pk),
  #|        ik: hasIdx ? rt.encodeKey(ik) : null,
  #|        val: rt.encodeValSync(cursor.value, txEntry)
  #|      });
  #|      cursor.continue();
  #|    };
  #|    req.onerror = () => {
  #|      rt.releaseSpec(rows);
  #|      const c = rt.classifyErr(req.error, 4);
  #|      if (!txEntry.firstErr) txEntry.firstErr = c;
  #|      onErr(c.code, c.msg);
  #|    };
  #|  } catch (e) {
  #|    const txEntry = rt.txs.get(txId);
  #|    const c = rt.classifyErr(e, 4);
  #|    if (txEntry && !txEntry.firstErr) txEntry.firstErr = c;
  #|    onErr(c.code, c.msg);
  #|  } finally {
  #|    rt.releaseSpec(q);
  #|  }
  #|}

///|
extern "js" fn js_idb_tx_resolve_pending_blobs(
  tx_id : Int,
  on_each : (Int, String, Bytes) -> Unit,
  on_done : () -> Unit,
  on_err : (String) -> Unit,
) -> Unit =
  #|(txId, onEach, onDone, onErr) => {
  #|  const rt = globalThis.__selune_idb_rt;
  #|  const txEntry = rt.txs.get(txId);
  #|  rt.txs.delete(txId);
  #|  if (!txEntry || !txEntry.pendingBlobs || txEntry.pendingBlobs.length === 0) {
  #|    onDone();
  #|    return;
  #|  }
  #|  // Runs strictly AFTER tx.oncomplete (OUTSIDE the IndexedDB transaction!)
  #|  const pending = txEntry.pendingBlobs;
  #|  Promise.all(
  #|    pending.map((item) =>
  #|      item.fallbackBytes instanceof Uint8Array
  #|        ? Promise.resolve({ pid: item.pid, mime: item.mime, u8: item.fallbackBytes })
  #|        : rt.readBlobBytes(item.blob).then((u8) => ({ pid: item.pid, mime: item.mime, u8 }))
  #|    )
  #|  ).then(
  #|    (resolved) => {
  #|      for (const r of resolved) {
  #|        onEach(r.pid, r.mime, r.u8);
  #|      }
  #|      onDone();
  #|    },
  #|    (err) => {
  #|      onErr(err && err.message ? String(err.message) : String(err || "blob_read_error"));
  #|    }
  #|  );
  #|}

///|
extern "js" fn js_idb_broadcast_revision(
  db_name : String,
  sender_id : String,
  epoch : Int,
  revision : Int,
  stores_json : String,
) -> Unit =
  #|(dbName, senderId, epoch, revision, storesJson) => {
  #|  if (typeof BroadcastChannel !== "function") return;
  #|  try {
  #|    const ch = new BroadcastChannel("selune:idb:" + dbName);
  #|    ch.postMessage({
  #|      v: 1,
  #|      db_name: dbName,
  #|      sender_id: senderId,
  #|      epoch: epoch | 0,
  #|      revision: revision | 0,
  #|      stores: JSON.parse(storesJson)
  #|    });
  #|    ch.close();
  #|  } catch (_) {}
  #|}

///|
extern "js" fn js_idb_subscribe_revisions(
  db_name : String,
  on_msg : (String, String, Int, Int, String) -> Unit,
) -> () -> Unit =
  #|(dbName, onMsg) => {
  #|  if (typeof BroadcastChannel !== "function") return () => {};
  #|  let ch;
  #|  try {
  #|    ch = new BroadcastChannel("selune:idb:" + dbName);
  #|  } catch (_) {
  #|    return () => {};
  #|  }
  #|  let closed = false;
  #|  ch.onmessage = (ev) => {
  #|    if (closed) return;
  #|    const d = ev && ev.data;
  #|    if (!d || typeof d !== "object" || d.v !== 1) return;
  #|    if (typeof d.db_name !== "string" || typeof d.sender_id !== "string") return;
  #|    if (!Number.isInteger(d.epoch) || !Number.isInteger(d.revision)) return;
  #|    if (!Array.isArray(d.stores)) return;
  #|    const stores = d.stores.filter((x) => typeof x === "string");
  #|    onMsg(d.db_name, d.sender_id, d.epoch | 0, d.revision | 0, JSON.stringify(stores));
  #|  };
  #|  return () => {
  #|    if (closed) return;
  #|    closed = true;
  #|    try { ch.close(); } catch (_) {}
  #|  };
  #|}

///|
extern "js" fn js_idb_storage_estimate(
  on_ok : (Double, Double) -> Unit,
  on_unavail : (String) -> Unit,
  on_fail : (String) -> Unit,
) -> () -> Unit =
  #|(onOk, onUnavail, onFail) => {
  #|  if (typeof indexedDB === "undefined" || typeof navigator === "undefined" || !navigator.storage || typeof navigator.storage.estimate !== "function") {
  #|    onUnavail("navigator.storage.estimate unavailable");
  #|    return () => {};
  #|  }
  #|  let cancelled = false;
  #|  try {
  #|    Promise.resolve(navigator.storage.estimate()).then(
  #|      (est) => {
  #|        if (cancelled) return;
  #|        const usage = est && typeof est.usage === "number" ? est.usage : 0;
  #|        const quota = est && typeof est.quota === "number" ? est.quota : 0;
  #|        onOk(usage, quota);
  #|      },
  #|      (err) => {
  #|        if (!cancelled) onFail(err && err.message ? String(err.message) : String(err || "estimate_failed"));
  #|      }
  #|    );
  #|  } catch (err) {
  #|    onFail(err && err.message ? String(err.message) : String(err || "estimate_failed"));
  #|  }
  #|  return () => { cancelled = true; };
  #|}

///|
extern "js" fn js_idb_request_persistence(
  on_res : (Bool) -> Unit,
  on_unavail : (String) -> Unit,
  on_fail : (String) -> Unit,
) -> () -> Unit =
  #|(onRes, onUnavail, onFail) => {
  #|  if (typeof indexedDB === "undefined" || typeof navigator === "undefined" || !navigator.storage || typeof navigator.storage.persist !== "function") {
  #|    onUnavail("navigator.storage.persist unavailable");
  #|    return () => {};
  #|  }
  #|  let settled = false;
  #|  let timerId = null;
  #|  const clearTimer = () => {
  #|    if (timerId !== null && typeof clearTimeout === "function") {
  #|      clearTimeout(timerId);
  #|      timerId = null;
  #|    }
  #|  };
  #|  const finishRes = (granted) => {
  #|    if (settled) return;
  #|    settled = true;
  #|    clearTimer();
  #|    onRes(!!granted);
  #|  };
  #|  const finishFail = (msg) => {
  #|    if (settled) return;
  #|    settled = true;
  #|    clearTimer();
  #|    onFail(msg);
  #|  };
  #|  // Headed Firefox shows a doorhanger prompt and leaves persist() permanently pending;
  #|  // bound the wait so request_persistence never hangs.
  #|  const timeoutMs = typeof globalThis.__selune_idb_persist_timeout_ms === "number" && globalThis.__selune_idb_persist_timeout_ms > 0
  #|    ? globalThis.__selune_idb_persist_timeout_ms
  #|    : 2500;
  #|  if (typeof setTimeout === "function") {
  #|    timerId = setTimeout(() => {
  #|      finishRes(false);
  #|    }, timeoutMs);
  #|  }
  #|  try {
  #|    Promise.resolve(navigator.storage.persist()).then(
  #|      (granted) => finishRes(!!granted),
  #|      (err) => finishFail(err && err.message ? String(err.message) : String(err || "persist_failed"))
  #|    );
  #|  } catch (err) {
  #|    finishFail(err && err.message ? String(err.message) : String(err || "persist_failed"));
  #|  }
  #|  return () => {
  #|    settled = true;
  #|    clearTimer();
  #|  };
  #|}

///|
extern "js" fn js_idb_with_exclusive_lock(
  name : String,
  work : (() -> Unit) -> Unit,
  on_ok : () -> Unit,
  on_err : (Int, String) -> Unit,
) -> () -> Unit =
  #|(name, work, onOk, onErr) => {
  #|  if (typeof indexedDB === "undefined" || typeof navigator === "undefined" || !navigator.locks || typeof navigator.locks.request !== "function") {
  #|    onErr(11, "navigator.locks unavailable");
  #|    return () => {};
  #|  }
  #|  const ac = typeof AbortController === "function" ? new AbortController() : null;
  #|  const opts = ac ? { mode: "exclusive", signal: ac.signal } : { mode: "exclusive" };
  #|  let settled = false;
  #|  try {
  #|    navigator.locks.request(name, opts, () => {
  #|      return new Promise((resolve) => {
  #|        let released = false;
  #|        const release = () => {
  #|          if (released) return;
  #|          released = true;
  #|          resolve();
  #|        };
  #|        try {
  #|          work(release);
  #|        } catch (err) {
  #|          release();
  #|          throw err;
  #|        }
  #|      });
  #|    }).then(
  #|      () => {
  #|        if (!settled) { settled = true; onOk(); }
  #|      },
  #|      (err) => {
  #|        if (!settled) {
  #|          settled = true;
  #|          const isAbort = err && err.name === "AbortError";
  #|          onErr(isAbort ? 1 : 11, err && err.message ? String(err.message) : String(err || "lock_failed"));
  #|        }
  #|      }
  #|    );
  #|  } catch (err) {
  #|    if (!settled) {
  #|      settled = true;
  #|      onErr(11, err && err.message ? String(err.message) : String(err || "lock_failed"));
  #|    }
  #|  }
  #|  return () => {
  #|    if (!settled && ac) ac.abort();
  #|  };
  #|}

// ============================================================================
// MoonBit <-> JS JSON/Stash Marshalling Helpers (Package-Private)
// ============================================================================

///|
fn js_error_from_code(code : Int, msg : String) -> IdbError {
  if code == 0 {
    Blocked
  } else if code == 1 {
    Cancelled
  } else if code == 2 {
    VersionDowngrade
  } else if code == 3 {
    MigrationFailed(msg)
  } else if code == 5 {
    QuotaExceeded(msg)
  } else if code == 8 {
    InvalidContinuation(msg)
  } else if code == 11 {
    LockUnavailable(msg)
  } else if code == 12 {
    StorageLost(msg)
  } else if code == 13 {
    UnsupportedTarget(msg)
  } else {
    TxAborted(msg)
  }
}

///|
fn release_stashed(stashed : Array[Int]) -> Unit {
  for sid in stashed {
    js_idb_drop_stashed(sid)
  }
}

///|
fn encode_key_for_js(key : IdbKey, stashed : Array[Int]) -> Json {
  match key {
    IntKey(n) => Json::object(Map([("t", Json::string("i")), ("v", Json::number(n.to_double()))]))
    StringKey(s) => Json::object(Map([("t", Json::string("s")), ("v", Json::string(s))]))
    BytesKey(b) => {
      let sid = js_idb_stash_bytes(b)
      stashed.push(sid)
      Json::object(Map([("t", Json::string("b")), ("sid", Json::number(sid.to_double()))]))
    }
    CompositeKey(xs) => {
      let arr : Array[Json] = []
      for item in xs {
        arr.push(encode_key_for_js(item, stashed))
      }
      Json::object(Map([("t", Json::string("c")), ("v", Json::array(arr))]))
    }
  }
}

///|
fn decode_key_from_js(j : Json) -> IdbKey {
  match j {
    Object(map) =>
      match map.get("t") {
        Some(String("i")) =>
          match map.get("v") {
            Some(Number(n, ..)) => IntKey(n.to_int())
            _ => IntKey(0)
          }
        Some(String("s")) =>
          match map.get("v") {
            Some(String(s)) => StringKey(s)
            _ => StringKey("")
          }
        Some(String("b")) =>
          match map.get("sid") {
            Some(Number(n, ..)) => BytesKey(js_idb_take_bytes(n.to_int()))
            _ => BytesKey(Bytes::from_array([]))
          }
        Some(String("c")) =>
          match map.get("v") {
            Some(Array(xs)) => {
              let out : Array[IdbKey] = []
              for item in xs {
                out.push(decode_key_from_js(item))
              }
              CompositeKey(out)
            }
            _ => CompositeKey([])
          }
        _ => StringKey("")
      }
    _ => StringKey("")
  }
}

///|
fn encode_val_for_js(val : IdbValue, stashed : Array[Int]) -> Json {
  match val {
    JsonVal(j) =>
      Json::object(Map([("t", Json::string("j")), ("v", Json::string(j.stringify()))]))
    TextVal(s) =>
      Json::object(Map([("t", Json::string("t")), ("v", Json::string(s))]))
    BytesVal(b) => {
      let sid = js_idb_stash_bytes(b)
      stashed.push(sid)
      Json::object(Map([("t", Json::string("b")), ("sid", Json::number(sid.to_double()))]))
    }
    BlobVal(mime~, data~) => {
      let sid = js_idb_stash_bytes(data)
      stashed.push(sid)
      Json::object(
        Map([
          ("t", Json::string("blob")),
          ("mime", Json::string(mime)),
          ("sid", Json::number(sid.to_double())),
        ]),
      )
    }
    PendingBlobRef(handle~, mime~, size~) =>
      Json::object(
        Map([
          ("t", Json::string("pending_blob_ref")),
          ("adapterId", Json::string(handle.adapter_id().to_string())),
          ("txToken", Json::number(handle.tx_token().to_double())),
          ("pid", Json::number(handle.id().to_double())),
          ("mime", Json::string(mime)),
          ("size", Json::number(size.to_double())),
        ]),
      )
  }
}

///|
/// Decodes a value encoded synchronously during `onsuccess`. If the value is a
/// native `Blob` (or WebKit fallback Blob envelope), returns an opaque
/// `PendingBlobRef` and records `(pid, mime)` in `blob_placeholders` so bytes
/// are materialized strictly AFTER `tx.oncomplete` (ZERO marker smuggling!).
fn decode_val_from_js_json(
  j : Json,
  expected_adapter_id : Int64,
  blob_placeholders : Array[(Int, String)],
) -> IdbValue? {
  match j {
    Object(map) =>
      match map.get("t") {
        Some(String("none")) => None
        Some(String("j")) =>
          match map.get("v") {
            Some(String(raw)) => {
              let parsed : Json? = try Some(@json.parse(raw)) catch {
                _ => None
              }
              match parsed {
                Some(pj) => Some(JsonVal(pj))
                None => Some(JsonVal(Json::null()))
              }
            }
            _ => Some(JsonVal(Json::null()))
          }
        Some(String("t")) =>
          match map.get("v") {
            Some(String(s)) => Some(TextVal(s))
            _ => Some(TextVal(""))
          }
        Some(String("b")) =>
          match map.get("sid") {
            Some(Number(n, ..)) => Some(BytesVal(js_idb_take_bytes(n.to_int())))
            _ => Some(BytesVal(Bytes::from_array([])))
          }
        Some(String("pending_blob")) => {
          let adapter_id = match map.get("adapterId") {
            Some(String(aid)) =>
              if aid == expected_adapter_id.to_string() {
                expected_adapter_id
              } else {
                0L
              }
            _ => 0L
          }
          let tx_token = match map.get("txToken") {
            Some(Number(n, ..)) => n.to_int()
            _ => 0
          }
          let pid = match map.get("pid") {
            Some(Number(n, ..)) => n.to_int()
            _ => 0
          }
          let mime = match map.get("mime") {
            Some(String(m)) => m
            _ => ""
          }
          let size = match map.get("size") {
            Some(Number(n, ..)) => n.to_int()
            _ => 0
          }
          blob_placeholders.push((pid, mime))
          Some(
            PendingBlobRef(
              handle=PendingBlobHandle::new(adapter_id, tx_token, pid),
              mime~,
              size~,
            ),
          )
        }
        _ => None
      }
    _ => None
  }
}

///|
fn encode_range_for_js(range : KeyRange, stashed : Array[Int]) -> Json {
  match range {
    Unbounded => Json::object(Map([("t", Json::string("unbounded"))]))
    Only(k) =>
      Json::object(
        Map([("t", Json::string("only")), ("k", encode_key_for_js(k, stashed))]),
      )
    LowerBound(k, open~) =>
      Json::object(
        Map([
          ("t", Json::string("lo")),
          ("k", encode_key_for_js(k, stashed)),
          ("open", Json::boolean(open)),
        ]),
      )
    UpperBound(k, open~) =>
      Json::object(
        Map([
          ("t", Json::string("hi")),
          ("k", encode_key_for_js(k, stashed)),
          ("open", Json::boolean(open)),
        ]),
      )
    Bound(lo, hi, lower_open~, upper_open~) =>
      Json::object(
        Map([
          ("t", Json::string("bound")),
          ("lo", encode_key_for_js(lo, stashed)),
          ("hi", encode_key_for_js(hi, stashed)),
          ("loOpen", Json::boolean(lower_open)),
          ("hiOpen", Json::boolean(upper_open)),
        ]),
      )
  }
}

///|
fn encode_store_spec_for_js(st : StoreSpec) -> Json {
  let idxs : Array[Json] = []
  for ix in st.indexes {
    idxs.push(
      Json::object(
        Map([
          ("name", Json::string(ix.name)),
          ("key_path", Json::string(ix.key_path)),
          ("unique", Json::boolean(ix.unique)),
          ("multi_entry", Json::boolean(ix.multi_entry)),
        ]),
      ),
    )
  }
  let kp : Json = match st.key_path {
    Some(p) => Json::string(p)
    None => Json::null()
  }
  Json::object(
    Map([
      ("name", Json::string(st.name)),
      ("key_path", kp),
      ("indexes", Json::array(idxs)),
    ]),
  )
}

///|
/// Encodes schema metadata and migration plan WITHOUT stashing any binary
/// `PutRecord`/`DeleteRecord` payloads upfront — payloads are resolved lazily
/// ONLY if `onupgradeneeded` actually executes that op (`L3`: zero leaks on normal `open`).
fn encode_schema_for_js(schema : IdbSchema) -> String {
  let stores_j : Array[Json] = []
  for st in schema.stores {
    stores_j.push(encode_store_spec_for_js(st))
  }
  let migs_j : Array[Json] = []
  for si = 0; si < schema.migrations.length(); si = si + 1 {
    let step = schema.migrations[si]
    let ops_j : Array[Json] = []
    for oi = 0; oi < step.ops.length(); oi = oi + 1 {
      let op = step.ops[oi]
      let oj = match op {
        CreateStore(st) =>
          Json::object(
            Map([
              ("k", Json::string("create_store")),
              ("store", encode_store_spec_for_js(st)),
            ]),
          )
        DeleteStore(name) =>
          Json::object(
            Map([
              ("k", Json::string("delete_store")),
              ("name", Json::string(name)),
            ]),
          )
        CreateIndex(store~, index~) =>
          Json::object(
            Map([
              ("k", Json::string("create_index")),
              ("store", Json::string(store)),
              (
                "index",
                Json::object(
                  Map([
                    ("name", Json::string(index.name)),
                    ("key_path", Json::string(index.key_path)),
                    ("unique", Json::boolean(index.unique)),
                    ("multi_entry", Json::boolean(index.multi_entry)),
                  ]),
                ),
              ),
            ]),
          )
        DeleteIndex(store~, index_name~) =>
          Json::object(
            Map([
              ("k", Json::string("delete_index")),
              ("store", Json::string(store)),
              ("index_name", Json::string(index_name)),
            ]),
          )
        PutRecord(store~, ..) =>
          Json::object(
            Map([
              ("k", Json::string("put_record")),
              ("store", Json::string(store)),
              ("step_idx", Json::number(si.to_double())),
              ("op_idx", Json::number(oi.to_double())),
            ]),
          )
        DeleteRecord(store~, ..) =>
          Json::object(
            Map([
              ("k", Json::string("delete_record")),
              ("store", Json::string(store)),
              ("step_idx", Json::number(si.to_double())),
              ("op_idx", Json::number(oi.to_double())),
            ]),
          )
        CopyStore(from_store~, to_store~) =>
          Json::object(
            Map([
              ("k", Json::string("copy_store")),
              ("from_store", Json::string(from_store)),
              ("to_store", Json::string(to_store)),
            ]),
          )
        SetJsonField(store~, field~, value~) =>
          Json::object(
            Map([
              ("k", Json::string("set_json_field")),
              ("store", Json::string(store)),
              ("field", Json::string(field)),
              ("value_json", Json::string(value.stringify())),
            ]),
          )
        FailMigration(reason) =>
          Json::object(
            Map([("k", Json::string("fail")), ("reason", Json::string(reason))]),
          )
      }
      ops_j.push(oj)
    }
    migs_j.push(
      Json::object(
        Map([
          ("from_version", Json::number(step.from_version.to_double())),
          ("to_version", Json::number(step.to_version.to_double())),
          ("ops", Json::array(ops_j)),
        ]),
      ),
    )
  }
  Json::object(
    Map([
      ("db_name", Json::string(schema.db_name)),
      ("version", Json::number(schema.version.to_double())),
      ("stores", Json::array(stores_j)),
      ("migrations", Json::array(migs_j)),
    ]),
  ).stringify()
}

///|
fn encode_mig_op_payload_for_js(
  schema : IdbSchema,
  step_idx : Int,
  op_idx : Int,
) -> String {
  if step_idx < 0 || step_idx >= schema.migrations.length() {
    return "{}"
  }
  let step = schema.migrations[step_idx]
  if op_idx < 0 || op_idx >= step.ops.length() {
    return "{}"
  }
  let stashed : Array[Int] = []
  match step.ops[op_idx] {
    PutRecord(key~, value~, ..) =>
      Json::object(
        Map([
          ("key", encode_key_for_js(key, stashed)),
          ("val", encode_val_for_js(value, stashed)),
        ]),
      ).stringify()
    DeleteRecord(key~, ..) =>
      Json::object(Map([("key", encode_key_for_js(key, stashed))])).stringify()
    _ => "{}"
  }
}

///|
fn patch_blob_value(
  val : IdbValue,
  expected_adapter_id : Int64,
  expected_tx_token : Int,
  resolved : Map[Int, (String, Bytes)],
) -> IdbValue {
  match val {
    PendingBlobRef(handle~, mime~, ..) =>
      if handle.adapter_id() == expected_adapter_id &&
        handle.tx_token() == expected_tx_token {
        match resolved.get(handle.id()) {
          Some((rmime, rbytes)) =>
            BlobVal(
              mime=if rmime.length() > 0 { rmime } else { mime },
              data=rbytes,
            )
          None => val
        }
      } else {
        val
      }
    _ => val
  }
}

///|
fn patch_step_result(
  res : TxStepResult,
  expected_adapter_id : Int64,
  expected_tx_token : Int,
  resolved : Map[Int, (String, Bytes)],
) -> TxStepResult {
  match res {
    ValueResult(Some(v)) =>
      ValueResult(
        Some(
          patch_blob_value(v, expected_adapter_id, expected_tx_token, resolved),
        ),
      )
    RangeResult(page) => {
      let recs : Array[IndexedRecord] = []
      for r in page.records {
        recs.push({
          primary_key: r.primary_key,
          index_key: r.index_key,
          value: patch_blob_value(
            r.value,
            expected_adapter_id,
            expected_tx_token,
            resolved,
          ),
        })
      }
      RangeResult({
        records: recs,
        next_continuation: page.next_continuation,
        revision: page.revision,
      })
    }
    SeqResult(xs) => {
      let out : Array[TxStepResult] = []
      for x in xs {
        out.push(
          patch_step_result(x, expected_adapter_id, expected_tx_token, resolved),
        )
      }
      SeqResult(out)
    }
    other => other
  }
}

// ============================================================================
// Package-Private Host Hooks (Exact Signature Match with `idb_other.mbt`)
// ============================================================================

///|
fn idb_host_is_supported() -> Bool {
  js_idb_is_supported()
}

///|
fn idb_host_random_realm_id() -> String {
  js_idb_random_realm_id()
}

///|
fn idb_host_open(
  schema : IdbSchema,
  revision_limit : Int,
  on_state : (OpenState) -> Unit,
  on_ok : (Int, Int, RevisionToken, Int?) -> Unit,
  on_err : (IdbError) -> Unit,
) -> @web.AbortHandle {
  let schema_json = encode_schema_for_js(schema)
  let resolve_mig_payload = fn(step_idx : Int, op_idx : Int) -> String {
    encode_mig_op_payload_for_js(schema, step_idx, op_idx)
  }
  let advance_upgrade_rev = fn(epoch : Int, rev : Int) -> String {
    match compute_next_revision({ epoch, revision: rev }, revision_limit, true) {
      Ok(nr) =>
        Json::object(
          Map([
            ("ok", Json::boolean(true)),
            ("epoch", Json::number(nr.epoch.to_double())),
            ("revision", Json::number(nr.revision.to_double())),
          ]),
        ).stringify()
      Err(_) =>
        Json::object(
          Map([
            ("ok", Json::boolean(false)),
            ("err", Json::string("revision exhausted during upgrade")),
          ]),
        ).stringify()
    }
  }
  let cancel_fn = js_idb_open_raw(
    schema_json,
    resolve_mig_payload,
    advance_upgrade_rev,
    fn(cur_v, req_v) {
      on_state(OpenBlocked(current_version=cur_v, requested_version=req_v))
    },
    fn(old_v, new_v) {
      let nv : Int? = if new_v >= 0 { Some(new_v) } else { None }
      on_state(OpenVersionChange(old_version=old_v, new_version=nv))
    },
    fn(cid, ver, epoch, rev, upg) {
      let upgraded : Int? = if upg >= 0 { Some(upg) } else { None }
      on_ok(cid, ver, { epoch, revision: rev }, upgraded)
    },
    fn(code, msg) { on_err(js_error_from_code(code, msg)) },
  )
  @web.AbortHandle::new(cancel_fn)
}

///|
fn idb_host_close(conn_id : Int) -> Unit {
  js_idb_close_conn(conn_id)
}

///|
fn idb_host_is_closed(conn_id : Int) -> Bool {
  js_idb_is_closed(conn_id)
}

///|
fn idb_host_run_tx(
  conn_id : Int,
  adapter_id : Int64,
  schema : IdbSchema,
  sender_id : String,
  revision_limit : Int,
  plan : TxPlan,
  on_committed : (RevisionToken) -> Unit,
  on_done : (Result[TxOutcome, IdbError]) -> Unit,
) -> @web.AbortHandle {
  let scope_j : Array[Json] = []
  for s in plan.stores {
    scope_j.push(Json::string(s))
  }
  let stores_json = Json::array(scope_j).stringify()
  let is_rw = plan.mode == ReadWrite
  let dur_code = match plan.durability {
    DefaultDurability => 0
    StrictDurability => 1
    RelaxedDurability => 2
  }
  let settled : Ref[Bool] = { val: false }
  let committed : Ref[Bool] = { val: false }
  let explicit_err : Ref[IdbError?] = { val: None }
  let final_rev : Ref[RevisionToken] = { val: RevisionToken::initial() }
  let results : Array[TxStepResult] = []
  let blob_placeholders : Array[(Int, String)] = []
  let tx_id_ref : Ref[Int] = { val: 0 }

  let finish_err = fn(err : IdbError) {
    if !settled.val {
      settled.val = true
      on_done(Err(err))
    }
  }
  let abort_with = fn(err : IdbError) {
    if explicit_err.val is None {
      explicit_err.val = Some(err)
    }
    if tx_id_ref.val > 0 {
      js_idb_tx_abort(tx_id_ref.val)
    }
  }

  let on_complete = fn() {
    if settled.val {
      return
    }
    committed.val = true
    // Advance local revision and publish cross-tab broadcast IMMEDIATELY at tx.oncomplete,
    // strictly BEFORE post-commit Blob readback begins (`SWB2-025`, `SWB2-028`)!
    on_committed(final_rev.val)
    if is_rw {
      js_idb_broadcast_revision(
        schema.db_name,
        sender_id,
        final_rev.val.epoch,
        final_rev.val.revision,
        stores_json,
      )
    }
    let tid = tx_id_ref.val
    if blob_placeholders.length() == 0 {
      js_idb_tx_cleanup(tid)
      settled.val = true
      on_done(Ok({ results, revision: final_rev.val, committed: true }))
    } else {
      // Resolve native Blob bytes strictly AFTER tx.oncomplete (OUTSIDE tx!)
      let resolved : Map[Int, (String, Bytes)] = Map([])
      js_idb_tx_resolve_pending_blobs(
        tid,
        fn(pid, mime, bytes) { resolved.set(pid, (mime, bytes)) },
        fn() {
          if settled.val {
            return
          }
          settled.val = true
          let patched : Array[TxStepResult] = []
          for r in results {
            patched.push(patch_step_result(r, adapter_id, tid, resolved))
          }
          on_done(
            Ok({ results: patched, revision: final_rev.val, committed: true }),
          )
        },
        fn(err_msg) {
          finish_err(
            CommitReadbackFailed(
              committed_revision=final_rev.val,
              reason="blob readback failed after commit: " + err_msg,
            ),
          )
        },
      )
    }
  }

  let on_abort = fn(code : Int, msg : String) {
    match explicit_err.val {
      Some(e) => finish_err(e)
      None => finish_err(js_error_from_code(code, msg))
    }
  }

  let tx_id = js_idb_tx_open(
    conn_id,
    adapter_id.to_string(),
    stores_json,
    is_rw,
    dur_code,
    on_complete,
    on_abort,
  )
  tx_id_ref.val = tx_id
  if tx_id <= 0 {
    return @web.AbortHandle::noop()
  }

  // Synchronous recursive step runner driven strictly inside IDB `onsuccess` callbacks!
  let run_list_ref : Ref[
    (
      Array[TxStep],
      Int,
      RevisionToken,
      Array[TxStepResult],
      (Array[TxStepResult]) -> Unit,
    ) -> Unit,
  ] = { val: fn(_, _, _, _, _) { () } }
  fn run_step(
    step : TxStep,
    current_rev : RevisionToken,
    on_step_ok : (TxStepResult) -> Unit,
  ) -> Unit {
    if explicit_err.val is Some(_) || settled.val {
      return
    }
    match step {
      Get(store~, key~) => {
        let stashed : Array[Int] = []
        let kj = encode_key_for_js(key, stashed).stringify()
        js_idb_tx_get(
          tx_id,
          store,
          kj,
          fn(raw_json) {
            let parsed : Json? = try Some(@json.parse(raw_json)) catch {
              _ => None
            }
            let decoded = match parsed {
              Some(j) => decode_val_from_js_json(j, adapter_id, blob_placeholders)
              None => None
            }
            on_step_ok(ValueResult(decoded))
          },
          fn(code, msg) { abort_with(js_error_from_code(code, msg)) },
        )
        release_stashed(stashed)
      }
      Put(store~, key~, value~) => {
        let stashed : Array[Int] = []
        let kj = encode_key_for_js(key, stashed).stringify()
        let vj = encode_val_for_js(value, stashed).stringify()
        js_idb_tx_put_or_add(
          tx_id,
          store,
          false,
          kj,
          vj,
          fn() { on_step_ok(UnitResult) },
          fn(code, msg) { abort_with(js_error_from_code(code, msg)) },
        )
        release_stashed(stashed)
      }
      Add(store~, key~, value~) => {
        let stashed : Array[Int] = []
        let kj = encode_key_for_js(key, stashed).stringify()
        let vj = encode_val_for_js(value, stashed).stringify()
        js_idb_tx_put_or_add(
          tx_id,
          store,
          true,
          kj,
          vj,
          fn() { on_step_ok(UnitResult) },
          fn(code, msg) { abort_with(js_error_from_code(code, msg)) },
        )
        release_stashed(stashed)
      }
      Delete(store~, key~) => {
        let stashed : Array[Int] = []
        let kj = encode_key_for_js(key, stashed).stringify()
        js_idb_tx_delete(
          tx_id,
          store,
          kj,
          fn() { on_step_ok(UnitResult) },
          fn(code, msg) { abort_with(js_error_from_code(code, msg)) },
        )
        release_stashed(stashed)
      }
      Clear(store~) =>
        js_idb_tx_clear(
          tx_id,
          store,
          fn() { on_step_ok(UnitResult) },
          fn(code, msg) { abort_with(js_error_from_code(code, msg)) },
        )
      Count(store~, index~, range~) => {
        let ix = match index {
          Some(s) => s
          None => ""
        }
        let stashed : Array[Int] = []
        let rj = encode_range_for_js(range, stashed).stringify()
        js_idb_tx_count(
          tx_id,
          store,
          ix,
          rj,
          fn(n) { on_step_ok(CountResult(n)) },
          fn(code, msg) { abort_with(js_error_from_code(code, msg)) },
        )
        release_stashed(stashed)
      }
      ReadRange(query) => {
        match query.continuation {
          Some(cont) =>
            match validate_continuation(schema.db_name, query, current_rev, cont) {
              Err(e) => {
                abort_with(e)
                return
              }
              Ok(_) => ()
            }
          None => ()
        }
        let stashed : Array[Int] = []
        let cont_j : Json = match query.continuation {
          None => Json::null()
          Some(c) =>
            Json::object(
              Map([
                ("ik", encode_key_for_js(c.last_index_key, stashed)),
                ("pk", encode_key_for_js(c.last_primary_key, stashed)),
              ]),
            )
        }
        let idx_j : Json = match query.index {
          Some(s) => Json::string(s)
          None => Json::null()
        }
        let qj = Json::object(
          Map([
            ("store", Json::string(query.store)),
            ("index", idx_j),
            ("range", encode_range_for_js(query.range, stashed)),
            ("dir", Json::string(direction_tag(query.direction))),
            ("limit", Json::number(query.limit.to_double())),
            ("cont", cont_j),
          ]),
        ).stringify()
        let digest = range_query_digest(
          schema.db_name,
          query.store,
          query.index,
          query.range,
          query.direction,
        )
        js_idb_tx_read_range(
          tx_id,
          qj,
          fn(raw_json) {
            let parsed : Json? = try Some(@json.parse(raw_json)) catch {
              _ => None
            }
            let recs : Array[IndexedRecord] = []
            let mut has_more = false
            match parsed {
              Some(Object(map)) => {
                match map.get("has_more") {
                  Some(True) => has_more = true
                  _ => ()
                }
                match map.get("rows") {
                  Some(Array(rows)) =>
                    for row in rows {
                      match row {
                        Object(rmap) => {
                          let pk = match rmap.get("pk") {
                            Some(kj) => decode_key_from_js(kj)
                            None => IntKey(0)
                          }
                          let ik : IdbKey? = match rmap.get("ik") {
                            Some(Null) | None => None
                            Some(ikj) => Some(decode_key_from_js(ikj))
                          }
                          let v = match rmap.get("val") {
                            Some(vj) =>
                              match
                                decode_val_from_js_json(
                                  vj,
                                  adapter_id,
                                  blob_placeholders,
                                ) {
                                Some(dv) => dv
                                None => JsonVal(Json::null())
                              }
                            None => JsonVal(Json::null())
                          }
                          recs.push({ primary_key: pk, index_key: ik, value: v })
                        }
                        _ => ()
                      }
                    }
                  _ => ()
                }
              }
              _ => ()
            }
            let next_cont : CursorContinuation? = if has_more &&
              recs.length() > 0 {
              let last = recs[recs.length() - 1]
              let last_ik = match last.index_key {
                Some(k) => k
                None => last.primary_key
              }
              Some({
                db_name: schema.db_name,
                store_name: query.store,
                index_name: query.index,
                range_digest: digest,
                direction: query.direction,
                revision: current_rev,
                last_index_key: last_ik,
                last_primary_key: last.primary_key,
              })
            } else {
              None
            }
            on_step_ok(
              RangeResult({
                records: recs,
                next_continuation: next_cont,
                revision: current_rev,
              }),
            )
          },
          fn(code, msg) { abort_with(js_error_from_code(code, msg)) },
        )
        release_stashed(stashed)
      }
      Sequence(sub_steps) =>
        (run_list_ref.val)(sub_steps, 0, current_rev, [], fn(sub_res) {
          on_step_ok(SeqResult(sub_res))
        })
      ThenStep(first~, next~) =>
        run_step(first, current_rev, fn(first_res) {
          match next(first_res) {
            Err(e) => abort_with(e)
            Ok(follow_steps) => {
              for fs in follow_steps {
                match validate_tx_step(schema, plan.stores, plan.mode, fs) {
                  Err(ve) => {
                    abort_with(ve)
                    return
                  }
                  Ok(_) => ()
                }
              }
              (run_list_ref.val)(follow_steps, 0, current_rev, [], fn(follow_res) {
                let combined : Array[TxStepResult] = [first_res]
                for fr in follow_res {
                  combined.push(fr)
                }
                on_step_ok(SeqResult(combined))
              })
            }
          }
        })
    }
  }

  fn run_step_list(
    steps : Array[TxStep],
    idx : Int,
    current_rev : RevisionToken,
    acc : Array[TxStepResult],
    on_all_ok : (Array[TxStepResult]) -> Unit,
  ) -> Unit {
    if explicit_err.val is Some(_) || settled.val {
      return
    }
    if idx >= steps.length() {
      on_all_ok(acc)
      return
    }
    run_step(steps[idx], current_rev, fn(r) {
      acc.push(r)
      run_step_list(steps, idx + 1, current_rev, acc, on_all_ok)
    })
  }
  run_list_ref.val = run_step_list

  // Step 0 inside the transaction: read durable `__selune_idb_meta` revision
  js_idb_tx_read_meta(
    tx_id,
    fn(epoch, rev) {
      let cur_rev : RevisionToken = { epoch, revision: rev }
      match plan.expected_revision {
        Some(exp) =>
          if exp != cur_rev {
            abort_with(RevisionConflict(expected=exp, actual=cur_rev))
            return
          }
        None => ()
      }
      let committed_rev = if is_rw {
        match compute_next_revision(
          cur_rev,
          revision_limit,
          plan.allow_epoch_rollover,
        ) {
          Err(e) => {
            abort_with(e)
            return
          }
          Ok(nr) => nr
        }
      } else {
        cur_rev
      }
      final_rev.val = committed_rev
      run_step_list(plan.steps, 0, cur_rev, results, fn(_done_results) {
        if is_rw {
          js_idb_tx_write_meta(
            tx_id,
            committed_rev.epoch,
            committed_rev.revision,
            fn(code, msg) { abort_with(js_error_from_code(code, msg)) },
          )
        }
      })
    },
    fn(code, msg) { abort_with(js_error_from_code(code, msg)) },
  )

  @web.AbortHandle::new(fn() {
    if !settled.val {
      if committed.val {
        finish_err(
          CommitReadbackFailed(
            committed_revision=final_rev.val,
            reason="blob readback cancelled after commit",
          ),
        )
      } else {
        abort_with(Cancelled)
      }
    }
  })
}

///|
fn idb_host_reconcile_revision(
  conn_id : Int,
  on_done : (Result[RevisionToken, IdbError]) -> Unit,
) -> @web.AbortHandle {
  let settled : Ref[Bool] = { val: false }
  let seen_rev : Ref[RevisionToken] = { val: RevisionToken::initial() }
  let tx_id_ref : Ref[Int] = { val: 0 }
  let tx_id = js_idb_tx_open(
    conn_id,
    "",
    "[]",
    false,
    0,
    fn() {
      if tx_id_ref.val > 0 {
        js_idb_tx_cleanup(tx_id_ref.val)
      }
      if !settled.val {
        settled.val = true
        on_done(Ok(seen_rev.val))
      }
    },
    fn(code, msg) {
      if !settled.val {
        settled.val = true
        on_done(Err(js_error_from_code(code, msg)))
      }
    },
  )
  tx_id_ref.val = tx_id
  if tx_id <= 0 {
    return @web.AbortHandle::noop()
  }
  js_idb_tx_read_meta(
    tx_id,
    fn(epoch, rev) { seen_rev.val = { epoch, revision: rev } },
    fn(code, msg) {
      if !settled.val {
        settled.val = true
        on_done(Err(js_error_from_code(code, msg)))
      }
    },
  )
  @web.AbortHandle::new(fn() {
    if !settled.val {
      settled.val = true
      js_idb_tx_abort(tx_id)
      on_done(Err(Cancelled))
    }
  })
}

///|
fn idb_host_storage_estimate(
  on_done : (StorageEstimateOutcome) -> Unit,
) -> @web.AbortHandle {
  let cancel = js_idb_storage_estimate(
    fn(u, q) {
      on_done(
        EstimateAvailable(usage_bytes=u.to_int64(), quota_bytes=q.to_int64()),
      )
    },
    fn(msg) { on_done(EstimateUnavailable(msg)) },
    fn(msg) { on_done(EstimateFailed(msg)) },
  )
  @web.AbortHandle::new(cancel)
}

///|
fn idb_host_request_persistence(
  on_done : (PersistenceOutcome) -> Unit,
) -> @web.AbortHandle {
  let cancel = js_idb_request_persistence(
    fn(granted) {
      if granted {
        on_done(PersistenceGranted)
      } else {
        on_done(PersistenceDenied)
      }
    },
    fn(msg) { on_done(PersistenceUnavailable(msg)) },
    fn(msg) { on_done(PersistenceFailed(msg)) },
  )
  @web.AbortHandle::new(cancel)
}

///|
fn idb_host_with_exclusive_lock(
  name : String,
  work : (() -> Unit) -> Unit,
  on_done : (Result[Unit, IdbError]) -> Unit,
) -> @web.AbortHandle {
  let cancel = js_idb_with_exclusive_lock(
    name,
    work,
    fn() { on_done(Ok(())) },
    fn(code, msg) { on_done(Err(js_error_from_code(code, msg))) },
  )
  @web.AbortHandle::new(cancel)
}

///|
fn idb_host_subscribe_revisions(
  db_name : String,
  _sender_id : String,
  on_notice : (RevisionNotice) -> Unit,
) -> @web.AbortHandle {
  let unsub = js_idb_subscribe_revisions(db_name, fn(
    msg_db,
    msg_sender,
    epoch,
    revision,
    stores_json,
  ) {
    let stores : Array[String] = []
    let parsed : Json? = try Some(@json.parse(stores_json)) catch {
      _ => None
    }
    match parsed {
      Some(Array(xs)) =>
        for x in xs {
          match x {
            String(s) => stores.push(s)
            _ => ()
          }
        }
      _ => ()
    }
    on_notice({
      db_name: msg_db,
      sender_id: msg_sender,
      revision: { epoch, revision },
      affected_stores: stores,
    })
  })
  @web.AbortHandle::new(unsub)
}
