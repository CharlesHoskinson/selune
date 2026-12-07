///|
/// Target-private live browser OPFS host adapter (`js` target, `R2-H01`, `R3-H02`).
///
/// Uses ONLY real browser Origin Private File System (`navigator.storage.getDirectory()`).
/// ZERO in-memory `Map` storage!
///
/// Concurrent same-digest safety (`R3-H02`):
/// 1. Serializes per-digest staging across tabs/workers via W3C Web Locks API
///    (`navigator.locks.request("jenevelle-v4-opfs-stage:" + opfsDir + "/" + filename, ...)`,
///    falling back gracefully if `navigator.locks` is absent).
/// 2. Inside the lock, FIRST checks if `filename` already exists AND its readback SHA-256
///    matches `expectedDigest`; if so, returns those verified bytes immediately with ZERO writes!
/// 3. Otherwise stages to a unique `.tmp-<filename>-<nonce>` file, closes/flushes, promotes
///    to `filename`, verifies readback SHA-256 == `expectedDigest`, and cleans ONLY `.tmp-*`
///    in `finally` (NEVER removing `filename`).
/// 4. Wraps the staging attempt in a bounded retry loop (up to 4 attempts with backoff) for
///    transient OPFS `NotFoundError` / `NoModificationAllowedError` / `InvalidStateError`
///    that re-checks for an already-verified destination before retrying.
/// 5. Releases the Web Lock strictly BEFORE invoking `onOk(bytes)` so contending tabs enter
///    the strict IndexedDB `ThenStep` CAS transaction cleanly (`1` winner + `1` `CAS_CONFLICT`,
///    `0` `OPFS_WRITE_FAILED`).

///|
extern "js" fn browser_opfs_host_is_supported() -> Bool =
  #|() => {
  #|  return typeof navigator !== "undefined" &&
  #|    navigator !== null &&
  #|    typeof navigator.storage !== "undefined" &&
  #|    navigator.storage !== null &&
  #|    typeof navigator.storage.getDirectory === "function";
  #|}

///|
extern "js" fn browser_opfs_host_stage_immutable(
  opfs_dir : String,
  filename : String,
  expected_digest : String,
  payload : Bytes,
  on_ok : (Bytes) -> Unit,
  on_err : (String) -> Unit,
) -> Unit =
  #|(opfsDir, filename, expectedDigest, payload, onOk, onErr) => {
  #|  const sha256Hex = async (u8) => {
  #|    if (typeof crypto !== "undefined" && crypto.subtle && typeof crypto.subtle.digest === "function") {
  #|      const copy = new Uint8Array(u8.buffer, u8.byteOffset, u8.byteLength);
  #|      const digest = await crypto.subtle.digest("SHA-256", copy);
  #|      const arr = new Uint8Array(digest);
  #|      let hex = "";
  #|      for (let i = 0; i < arr.length; i += 1) {
  #|        hex += arr[i].toString(16).padStart(2, "0");
  #|      }
  #|      return hex;
  #|    }
  #|    return null;
  #|  };
  #|  const sleep = (ms) => new Promise((r) => setTimeout(r, ms));
  #|  const isTransientOpfsErr = (e) => {
  #|    const name = e && e.name ? String(e.name) : "";
  #|    const msg = e && e.message ? String(e.message) : String(e || "");
  #|    return (
  #|      name === "NotFoundError" ||
  #|      name === "NoModificationAllowedError" ||
  #|      name === "InvalidStateError" ||
  #|      name === "AbortError" ||
  #|      msg.includes("could not be found")
  #|    );
  #|  };
  #|  const withStageLock = async (lockName, fn) => {
  #|    if (typeof navigator !== "undefined" && navigator && navigator.locks && typeof navigator.locks.request === "function") {
  #|      return await navigator.locks.request(lockName, async () => await fn());
  #|    }
  #|    return await fn();
  #|  };
  #|  const tryReadVerified = async (dir) => {
  #|    try {
  #|      const fh = await dir.getFileHandle(filename, { create: false });
  #|      const file = await fh.getFile();
  #|      const ab = await file.arrayBuffer();
  #|      const u8 = new Uint8Array(ab);
  #|      if (u8.byteLength !== payload.byteLength) return null;
  #|      const actual = await sha256Hex(u8);
  #|      if (actual !== null) {
  #|        if (actual !== expectedDigest) return null;
  #|      } else {
  #|        for (let i = 0; i < u8.byteLength; i += 1) {
  #|          if (u8[i] !== payload[i]) return null;
  #|        }
  #|      }
  #|      return u8;
  #|    } catch (_) {
  #|      return null;
  #|    }
  #|  };
  #|  const lockName = "jenevelle-v4-opfs-stage:" + opfsDir + "/" + filename;
  #|  withStageLock(lockName, async () => {
  #|    const root = await navigator.storage.getDirectory();
  #|    let lastErr = null;
  #|    for (let attempt = 0; attempt < 4; attempt += 1) {
  #|      let dir = null;
  #|      try {
  #|        dir = await root.getDirectoryHandle(opfsDir, { create: true });
  #|        // 1. Check if already written & verified by another tab/attempt
  #|        const existing = await tryReadVerified(dir);
  #|        if (existing !== null) {
  #|          return existing;
  #|        }
  #|        // 2. Stage to unique per-attempt temp file, flush/close, then promote atomically
  #|        const nonce = (typeof crypto !== "undefined" && crypto.randomUUID)
  #|          ? crypto.randomUUID()
  #|          : (String(Date.now()) + "-" + String(Math.random()).slice(2) + "-" + String(attempt));
  #|        const tmpName = filename + ".tmp-" + nonce;
  #|        let tmpHandle = null;
  #|        try {
  #|          tmpHandle = await dir.getFileHandle(tmpName, { create: true });
  #|          const w = await tmpHandle.createWritable();
  #|          await w.write(payload);
  #|          await w.close();
  #|
  #|          // Re-check right before promotion
  #|          const raced = await tryReadVerified(dir);
  #|          if (raced !== null) {
  #|            return raced;
  #|          }
  #|
  #|          let promoted = false;
  #|          if (typeof tmpHandle.move === "function") {
  #|            try {
  #|              await tmpHandle.move(filename);
  #|              tmpHandle = null;
  #|              promoted = true;
  #|            } catch (_) {
  #|              // Check if a concurrent tab already promoted a valid destination
  #|              const afterMoveRace = await tryReadVerified(dir);
  #|              if (afterMoveRace !== null) {
  #|                return afterMoveRace;
  #|              }
  #|            }
  #|          }
  #|          if (!promoted) {
  #|            const fh = await dir.getFileHandle(filename, { create: true });
  #|            const w2 = await fh.createWritable();
  #|            await w2.write(payload);
  #|            await w2.close();
  #|          }
  #|        } finally {
  #|          if (tmpHandle !== null) {
  #|            try { await dir.removeEntry(tmpName); } catch (_) {}
  #|          }
  #|        }
  #|        // 3. Verify readback from immutable destination strictly before releasing lock
  #|        const verified = await tryReadVerified(dir);
  #|        if (verified !== null) {
  #|          return verified;
  #|        }
  #|        throw new Error("OPFS readback SHA-256 verification failed for " + filename);
  #|      } catch (e) {
  #|        lastErr = e;
  #|        if (dir !== null) {
  #|          const fallbackExisting = await tryReadVerified(dir);
  #|          if (fallbackExisting !== null) {
  #|            return fallbackExisting;
  #|          }
  #|        }
  #|        if (attempt < 3 && isTransientOpfsErr(e)) {
  #|          await sleep(15 * (attempt + 1));
  #|          continue;
  #|        }
  #|        throw e;
  #|      }
  #|    }
  #|    throw lastErr || new Error("OPFS staging exhausted retries for " + filename);
  #|  }).then(
  #|    // Web Lock is now RELEASED before invoking onOk -> IndexedDB ThenStep CAS!
  #|    (verifiedBytes) => onOk(verifiedBytes),
  #|    (e) => onErr(String((e && e.message) ? e.message : e))
  #|  );
  #|}

///|
extern "js" fn browser_opfs_host_read_blob(
  opfs_dir : String,
  filename : String,
  on_found : (Bytes) -> Unit,
  on_missing : () -> Unit,
  on_err : (String) -> Unit,
) -> Unit =
  #|(opfsDir, filename, onFound, onMissing, onErr) => {
  #|  (async () => {
  #|    const root = await navigator.storage.getDirectory();
  #|    let dir;
  #|    try {
  #|      dir = await root.getDirectoryHandle(opfsDir, { create: false });
  #|    } catch (e) {
  #|      if (e && e.name === "NotFoundError") {
  #|        onMissing();
  #|        return;
  #|      }
  #|      throw e;
  #|    }
  #|    let fh;
  #|    try {
  #|      fh = await dir.getFileHandle(filename, { create: false });
  #|    } catch (e) {
  #|      if (e && e.name === "NotFoundError") {
  #|        onMissing();
  #|        return;
  #|      }
  #|      throw e;
  #|    }
  #|    const file = await fh.getFile();
  #|    const ab = await file.arrayBuffer();
  #|    onFound(new Uint8Array(ab));
  #|  })().catch((e) => {
  #|    onErr(String((e && e.message) ? e.message : e));
  #|  });
  #|}
