///|
/// Target-private live browser OPFS host adapter (`js` target, `R2-H01`).
///
/// Uses ONLY real browser Origin Private File System (`navigator.storage.getDirectory()`).
/// ZERO in-memory `Map` storage!
/// Enforces write-once content-addressed immutability:
/// - Writes new bytes to a unique `.tmp-<filename>-<nonce>` file and closes it.
/// - Promotes safely to `<filename>` (checking existence first; if `<filename>`
///   already exists, never overwrites or deletes it).
/// - Always cleans up ONLY the caller's unique `.tmp-*` file, never `<filename>`.
/// - Reads back the actual persisted bytes from `<filename>` in OPFS for SHA-256 verification.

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
  payload : Bytes,
  on_ok : (Bytes) -> Unit,
  on_err : (String) -> Unit,
) -> Unit =
  #|(opfsDir, filename, payload, onOk, onErr) => {
  #|  (async () => {
  #|    const root = await navigator.storage.getDirectory();
  #|    const dir = await root.getDirectoryHandle(opfsDir, { create: true });
  #|    // Check if immutable content-addressed blob already exists in OPFS
  #|    let exists = false;
  #|    try {
  #|      await dir.getFileHandle(filename, { create: false });
  #|      exists = true;
  #|    } catch (_) {
  #|      exists = false;
  #|    }
  #|    if (!exists) {
  #|      const nonce = (typeof crypto !== "undefined" && crypto.randomUUID)
  #|        ? crypto.randomUUID()
  #|        : (String(Date.now()) + "-" + String(Math.random()).slice(2));
  #|      const tmpName = ".tmp-" + filename + "-" + nonce;
  #|      let tmpHandle = null;
  #|      try {
  #|        tmpHandle = await dir.getFileHandle(tmpName, { create: true });
  #|        const w = await tmpHandle.createWritable();
  #|        await w.write(payload);
  #|        await w.close();
  #|        // Re-check before promoting so concurrent same-digest writers never clobber
  #|        let racedExists = false;
  #|        try {
  #|          await dir.getFileHandle(filename, { create: false });
  #|          racedExists = true;
  #|        } catch (_) {
  #|          racedExists = false;
  #|        }
  #|        if (!racedExists) {
  #|          if (typeof tmpHandle.move === "function") {
  #|            try {
  #|              await tmpHandle.move(filename);
  #|              tmpHandle = null;
  #|            } catch (_) {
  #|              // Fallback if concurrent move raced or move unsupported
  #|            }
  #|          }
  #|          if (tmpHandle !== null) {
  #|            const fh = await dir.getFileHandle(filename, { create: true });
  #|            const w2 = await fh.createWritable();
  #|            await w2.write(payload);
  #|            await w2.close();
  #|          }
  #|        }
  #|      } finally {
  #|        if (tmpHandle !== null) {
  #|          try { await dir.removeEntry(tmpName); } catch (_) {}
  #|        }
  #|      }
  #|    }
  #|    // Always read back persisted bytes directly from OPFS (never returning caller buffer!)
  #|    const finalHandle = await dir.getFileHandle(filename, { create: false });
  #|    const file = await finalHandle.getFile();
  #|    const ab = await file.arrayBuffer();
  #|    onOk(new Uint8Array(ab));
  #|  })().catch((e) => {
  #|    onErr(String((e && e.message) ? e.message : e));
  #|  });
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
