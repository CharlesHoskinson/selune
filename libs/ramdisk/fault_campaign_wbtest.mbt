///|
/// End-to-End Native Fault-Injection Campaign & Formal Kernel Boundary Tests
/// for Dreamscape (`hoskinson/agentic_ramdisk`).
///
/// Covers:
/// 1. SQLite WAL `synchronous=FULL` durability, CAS generation commits, rollback & reopen.
/// 2. Truncated & corrupt SQLite file detection and verified backup recovery.
/// 3. Online Backup interruption preserving prior verified backup via atomic staging swap.
/// 4. Atomic file write crash-temp cleanup (forced EISDIR rename fault + orphan sweep).
/// 5. Symlink & path-traversal rejection using `lstat`-backed `path_kind` and prefix walk.
/// 6. All 10 `@proofs.*` formal kernels at exact boundaries, overflow edges & host callers.

// ============================================================================
// Private Test Helpers (`fc_*` prefix to avoid multi-cell namespace collisions)
// ============================================================================

///|
fn fc_mktemp_dir(label : String) -> String {
  let path = "/tmp/ds_fc_" +
    label +
    "_" +
    getpid().to_string() +
    "_" +
    clock_monotonic_ns().to_string()
  let _ = mkdir_p(path, mode=0o700).unwrap()
  path
}

///|
fn fc_rm_rf(path : String) -> Unit {
  if path.length() > 10 && path_exists(path) {
    ignore(run_argv(["rm", "-rf", "--", path]))
  }
}

///|
fn fc_query_text(db : SqlDb, sql : String) -> Result[String, DreamscapeError] {
  match db.prepare(sql) {
    Err(e) => Err(e)
    Ok(st) => {
      defer st.finalize()
      if st.step() == SQLITE_ROW {
        Ok(st.col_text(0))
      } else {
        Err(StorageError("expected row for query: " + sql))
      }
    }
  }
}

///|
fn fc_query_int64(db : SqlDb, sql : String) -> Result[Int64, DreamscapeError] {
  match db.prepare(sql) {
    Err(e) => Err(e)
    Ok(st) => {
      defer st.finalize()
      if st.step() == SQLITE_ROW {
        Ok(st.col_int64(0))
      } else {
        Err(StorageError("expected int64 row for query: " + sql))
      }
    }
  }
}

///|
fn fc_sqlite_integrity_ok(db_path : String) -> Bool {
  match sql_open(db_path, read_only=true) {
    Err(_) => false
    Ok(db) => {
      defer db.close()
      match fc_query_text(db, "PRAGMA integrity_check;") {
        Ok(res) => res == "ok"
        Err(_) => false
      }
    }
  }
}

///|
fn fc_cleanup_sqlite_sidecars(db_path : String) -> Unit {
  ignore(remove_file(db_path + "-wal"))
  ignore(remove_file(db_path + "-shm"))
}

///|
fn fc_verify_and_promote_backup(
  staging_path : String,
  final_path : String,
) -> Result[Unit, DreamscapeError] {
  if !fc_sqlite_integrity_ok(staging_path) {
    ignore(remove_file(staging_path))
    fc_cleanup_sqlite_sidecars(staging_path)
    return Err(CorruptStorage("backup staging failed integrity_check: " + staging_path))
  }
  // Convert staging snapshot to self-contained DELETE journal mode (portable single-file
  // `.sqlite` backup with zero leftover `-wal`/`-shm` sidecars after atomic rename).
  match sql_open(staging_path, read_only=false) {
    Err(e) => {
      ignore(remove_file(staging_path))
      fc_cleanup_sqlite_sidecars(staging_path)
      return Err(e)
    }
    Ok(sdb) => {
      let mode_res = sdb.exec("PRAGMA journal_mode=DELETE;")
      let chk_res = fc_query_text(sdb, "PRAGMA integrity_check;")
      sdb.close()
      match (mode_res, chk_res) {
        (Ok(_), Ok(v)) if v == "ok" => ()
        _ => {
          ignore(remove_file(staging_path))
          fc_cleanup_sqlite_sidecars(staging_path)
          return Err(CorruptStorage("staging backup failed post-normalize integrity_check"))
        }
      }
    }
  }
  fc_cleanup_sqlite_sidecars(staging_path)
  match fsync_path(staging_path) {
    Err(e) => {
      ignore(remove_file(staging_path))
      return Err(e)
    }
    Ok(_) => ()
  }
  match atomic_rename(staging_path, final_path) {
    Err(e) => {
      ignore(remove_file(staging_path))
      return Err(e)
    }
    Ok(_) => ()
  }
  let dir = parent_dir(final_path)
  if dir.length() > 0 {
    ignore(fsync_path(dir))
  }
  Ok(())
}

///|
fn fc_atomic_backup_swap(
  src_db : SqlDb,
  final_path : String,
) -> Result[Unit, DreamscapeError] {
  let staging = final_path +
    ".staging." +
    getpid().to_string() +
    "." +
    clock_monotonic_ns().to_string()
  match src_db.backup_to_file(staging) {
    Err(e) => {
      ignore(remove_file(staging))
      return Err(e)
    }
    Ok(_) => ()
  }
  fc_verify_and_promote_backup(staging, final_path)
}

///|
fn fc_str_contains(haystack : String, needle : String) -> Bool {
  let hc = haystack.to_array()
  let nc = needle.to_array()
  if nc.length() == 0 {
    return true
  }
  if nc.length() > hc.length() {
    return false
  }
  for i = 0; i <= hc.length() - nc.length(); i = i + 1 {
    let mut ok = true
    for j = 0; j < nc.length(); j = j + 1 {
      if hc[i + j] != nc[j] {
        ok = false
        break
      }
    }
    if ok {
      return true
    }
  }
  false
}

///|
fn fc_sweep_orphan_temps(dir : String) -> Result[Int, DreamscapeError] {
  match list_dir(dir) {
    Err(e) => Err(e)
    Ok(entries) => {
      let mut removed = 0
      for name in entries {
        if fc_str_contains(name, ".tmp.") {
          let full = path_join(dir, name)
          if is_file(full) {
            match remove_file(full) {
              Ok(_) => removed = removed + 1
              Err(e) => return Err(e)
            }
          }
        }
      }
      Ok(removed)
    }
  }
}

///|
fn fc_verify_safe_rel_in_root(
  root : String,
  rel : String,
) -> Result[String, DreamscapeError] {
  if !is_safe_relative_path(rel) {
    return Err(InvalidInput("unsafe relative path rejected: " + rel))
  }
  if is_symlink(root) {
    return Err(WorkspaceScopeError("workspace root must not be a symlink: " + root))
  }
  let mut cur = root
  for part_view in rel.split("/") {
    let seg = part_view.to_owned()
    cur = path_join(cur, seg)
    if is_symlink(cur) {
      return Err(WorkspaceScopeError("symlink escape component rejected: " + cur))
    }
  }
  Ok(cur)
}

// ============================================================================
// Campaign 1: SQLite WAL synchronous=FULL Durability & Reopen (SRC-013, 015)
// ============================================================================

///|
test "fault_sqlite_wal_synchronous_full_durability_and_reopen" {
  assert_true(sql_libversion_num() >= 3035000)
  assert_true(sql_has_fts5())

  let dir = fc_mktemp_dir("wal_full")
  defer fc_rm_rf(dir)
  let db_path = path_join(dir, "authority.sqlite")

  {
    let db = sql_open(db_path).unwrap()
    defer db.close()
    let _ = db.exec("PRAGMA journal_mode=WAL;").unwrap()
    let _ = db.exec("PRAGMA synchronous=FULL;").unwrap()
    let _ = db.exec("PRAGMA foreign_keys=ON;").unwrap()

    assert_eq(fc_query_text(db, "PRAGMA journal_mode;").unwrap(), "wal")
    // SQLite synchronous=FULL reports integer 2
    assert_eq(fc_query_int64(db, "PRAGMA synchronous;").unwrap(), 2L)

    let _ = db.exec(
      "CREATE TABLE workspace_meta (ws_id TEXT PRIMARY KEY, generation INTEGER NOT NULL);" +
      "CREATE TABLE receipts (op_id TEXT PRIMARY KEY, ws_id TEXT NOT NULL, generation INTEGER NOT NULL);" +
      "CREATE VIRTUAL TABLE chunks_fts USING fts5(chunk_id, body);",
    ).unwrap()
    let _ = db.exec("INSERT INTO workspace_meta(ws_id, generation) VALUES ('ws-1', 0);").unwrap()

    // CAS generation advance 0 -> 1 inside synchronized IMMEDIATE transaction
    let cur0 = fc_query_int64(db, "SELECT generation FROM workspace_meta WHERE ws_id='ws-1';").unwrap()
    let (ok1, gen1) = @proofs.next_generation_if_current(0L, cur0)
    assert_true(ok1)
    assert_eq(gen1, 1L)

    let _ = db.exec("BEGIN IMMEDIATE;").unwrap()
    let _ = db.exec(
      "UPDATE workspace_meta SET generation = 1 WHERE ws_id='ws-1' AND generation = 0;",
    ).unwrap()
    assert_eq(db.changes(), 1)
    let _ = db.exec(
      "INSERT INTO receipts(op_id, ws_id, generation) VALUES ('op-001', 'ws-1', 1);",
    ).unwrap()
    let _ = db.exec(
      "INSERT INTO chunks_fts(chunk_id, body) VALUES ('c1', 'pinned tier0 masterplan durability');",
    ).unwrap()
    let _ = db.exec("COMMIT;").unwrap()

    // Simulated mid-transaction fault -> ROLLBACK leaves generation & receipts clean
    let _ = db.exec("BEGIN IMMEDIATE;").unwrap()
    let _ = db.exec(
      "UPDATE workspace_meta SET generation = 2 WHERE ws_id='ws-1' AND generation = 1;",
    ).unwrap()
    let _ = db.exec(
      "INSERT INTO receipts(op_id, ws_id, generation) VALUES ('op-aborted', 'ws-1', 2);",
    ).unwrap()
    let _ = db.exec("ROLLBACK;").unwrap()
  }

  // Reopen fresh handle (process restart recovery from WAL)
  {
    let db2 = sql_open(db_path).unwrap()
    defer db2.close()
    assert_eq(fc_query_text(db2, "PRAGMA integrity_check;").unwrap(), "ok")
    assert_eq(
      fc_query_int64(db2, "SELECT generation FROM workspace_meta WHERE ws_id='ws-1';").unwrap(),
      1L,
    )
    assert_eq(
      fc_query_int64(db2, "SELECT COUNT(*) FROM receipts WHERE op_id='op-001';").unwrap(),
      1L,
    )
    assert_eq(
      fc_query_int64(db2, "SELECT COUNT(*) FROM receipts WHERE op_id='op-aborted';").unwrap(),
      0L,
    )
    assert_eq(
      fc_query_text(db2, "SELECT chunk_id FROM chunks_fts WHERE chunks_fts MATCH 'masterplan';").unwrap(),
      "c1",
    )

    // Advance generation 1 -> 2, checkpoint WAL, and fsync file + parent directory
    let _ = db2.exec("PRAGMA synchronous=FULL;").unwrap()
    let _ = db2.exec(
      "BEGIN IMMEDIATE; UPDATE workspace_meta SET generation = 2 WHERE ws_id='ws-1' AND generation = 1; COMMIT;",
    ).unwrap()
    let _ = db2.exec("PRAGMA wal_checkpoint(TRUNCATE);").unwrap()
  }

  let _ = fsync_path(db_path).unwrap()
  let _ = fsync_path(dir).unwrap()

  // Read-only handle observes durable gen 2 and rejects mutations
  {
    let ro = sql_open(db_path, read_only=true).unwrap()
    defer ro.close()
    assert_eq(
      fc_query_int64(ro, "SELECT generation FROM workspace_meta WHERE ws_id='ws-1';").unwrap(),
      2L,
    )
    assert_true(
      ro.exec("UPDATE workspace_meta SET generation = 99 WHERE ws_id='ws-1';")
        is Err(StorageError(_)),
    )
  }
}

// ============================================================================
// Campaign 2: Truncated & Corrupt SQLite File Detection & Recovery (SRC-015)
// ============================================================================

///|
test "fault_corrupt_and_truncated_sqlite_detection_and_recovery" {
  let dir = fc_mktemp_dir("corrupt_trunc")
  defer fc_rm_rf(dir)
  let db_path = path_join(dir, "authority.sqlite")
  let backup_path = path_join(dir, "authority.backup.sqlite")

  // Build multi-page authoritative DB (> 64 KiB) + verified online backup
  let payload = "DREAMSCAPE_TIER0_AUTHORITY_RECORD_PAYLOAD_0123456789ABCDEF_" +
    "0123456789ABCDEF_0123456789ABCDEF_0123456789ABCDEF_0123456789ABCDEF_" +
    "0123456789ABCDEF_0123456789ABCDEF_0123456789ABCDEF_0123456789ABCDEF"
  {
    let db = sql_open(db_path).unwrap()
    defer db.close()
    let _ = db.exec("PRAGMA journal_mode=WAL; PRAGMA synchronous=FULL;").unwrap()
    let _ = db.exec(
      "CREATE TABLE meta (k TEXT PRIMARY KEY, v INTEGER NOT NULL);" +
      "CREATE TABLE records (id INTEGER PRIMARY KEY, body TEXT NOT NULL);",
    ).unwrap()
    let _ = db.exec("BEGIN IMMEDIATE;").unwrap()
    let _ = db.exec("INSERT INTO meta(k, v) VALUES ('generation', 7);").unwrap()
    let st = db.prepare("INSERT INTO records(id, body) VALUES (?1, ?2);").unwrap()
    defer st.finalize()
    for i = 1; i <= 200; i = i + 1 {
      st.reset()
      let _ = st.bind_int64(1, i.to_int64()).unwrap()
      let _ = st.bind_text(2, payload + "_" + i.to_string()).unwrap()
      assert_eq(st.step(), SQLITE_DONE)
    }
    let _ = db.exec("COMMIT;").unwrap()
    let _ = db.exec("PRAGMA wal_checkpoint(TRUNCATE);").unwrap()
    let _ = fc_atomic_backup_swap(db, backup_path).unwrap()
  }

  assert_true(fc_sqlite_integrity_ok(db_path))
  assert_true(fc_sqlite_integrity_ok(backup_path))
  assert_true(file_size(db_path) > 16384L)

  // Fault A: Corrupt header / garbage bytes overwrite
  let _ = write_file_atomic(
    db_path,
    "CORRUPTED_NOT_A_SQLITE_DATABASE_HEADER_FAULT_INJECTION_000000000000",
  ).unwrap()
  assert_false(fc_sqlite_integrity_ok(db_path))

  // Restore clean multi-page DB from backup before Fault B
  {
    let bk = sql_open(backup_path, read_only=true).unwrap()
    defer bk.close()
    let _ = fc_atomic_backup_swap(bk, db_path).unwrap()
  }
  assert_true(fc_sqlite_integrity_ok(db_path))
  assert_true(file_size(db_path) > 16384L)

  // Fault B: Truncate multi-page SQLite DB to 512 bytes (valid header prefix, missing pages)
  let tr = run_argv(["truncate", "-s", "512", db_path]).unwrap()
  assert_eq(tr.returncode, 0)
  assert_eq(file_size(db_path), 512L)
  assert_false(fc_sqlite_integrity_ok(db_path))

  // Recovery from verified SSD backup restores complete generation 7 + all 200 records
  {
    let bk = sql_open(backup_path, read_only=true).unwrap()
    defer bk.close()
    assert_eq(fc_query_text(bk, "PRAGMA integrity_check;").unwrap(), "ok")
    assert_eq(fc_query_int64(bk, "SELECT v FROM meta WHERE k='generation';").unwrap(), 7L)
    assert_eq(fc_query_int64(bk, "SELECT COUNT(*) FROM records;").unwrap(), 200L)
    let _ = fc_atomic_backup_swap(bk, db_path).unwrap()
  }

  assert_true(fc_sqlite_integrity_ok(db_path))
  {
    let rec = sql_open(db_path, read_only=true).unwrap()
    defer rec.close()
    assert_eq(fc_query_int64(rec, "SELECT v FROM meta WHERE k='generation';").unwrap(), 7L)
    assert_eq(fc_query_int64(rec, "SELECT COUNT(*) FROM records;").unwrap(), 200L)
  }
}

// ============================================================================
// Campaign 3: Online Backup Interruption Preserving Prior Backup (SRC-015)
// ============================================================================

///|
test "fault_online_backup_interruption_preserves_prior_backup" {
  let dir = fc_mktemp_dir("backup_interrupt")
  defer fc_rm_rf(dir)
  let live_path = path_join(dir, "live.sqlite")
  let final_backup = path_join(dir, "verified.backup.sqlite")

  let db = sql_open(live_path).unwrap()
  defer db.close()
  let _ = db.exec("PRAGMA journal_mode=WAL; PRAGMA synchronous=FULL;").unwrap()
  let _ = db.exec("CREATE TABLE state (gen INTEGER NOT NULL, label TEXT NOT NULL);").unwrap()
  let _ = db.exec("INSERT INTO state(gen, label) VALUES (1, 'gen-1-committed');").unwrap()

  // Initial verified backup at generation 1
  let _ = fc_atomic_backup_swap(db, final_backup).unwrap()
  assert_true(fc_sqlite_integrity_ok(final_backup))

  // Advance live DB to generation 2
  let _ = db.exec("UPDATE state SET gen = 2, label = 'gen-2-committed';").unwrap()

  // Fault A: Backup into nonexistent parent directory fails without touching prior backup
  let bad_dst = path_join(dir, "nonexistent_parent/staging.sqlite")
  assert_true(db.backup_to_file(bad_dst) is Err(StorageError(_)))
  assert_true(fc_sqlite_integrity_ok(final_backup))
  {
    let prior = sql_open(final_backup, read_only=true).unwrap()
    defer prior.close()
    assert_eq(fc_query_int64(prior, "SELECT gen FROM state;").unwrap(), 1L)
  }

  // Fault B: Interrupted mid-backup leaves a truncated/corrupt staging file;
  // promote verifier rejects it, cleans up staging, and preserves prior gen-1 backup
  let broken_staging = final_backup + ".staging.interrupted"
  let _ = write_file_atomic(broken_staging, "SQLite format 3\u0000PARTIAL_TRUNCATED").unwrap()
  assert_true(path_exists(broken_staging))
  assert_true(
    fc_verify_and_promote_backup(broken_staging, final_backup) is Err(CorruptStorage(_)),
  )
  assert_false(path_exists(broken_staging))
  assert_true(fc_sqlite_integrity_ok(final_backup))
  {
    let prior2 = sql_open(final_backup, read_only=true).unwrap()
    defer prior2.close()
    assert_eq(fc_query_int64(prior2, "SELECT gen FROM state;").unwrap(), 1L)
    assert_eq(fc_query_text(prior2, "SELECT label FROM state;").unwrap(), "gen-1-committed")
  }

  // Positive control: clean atomic backup-and-swap advances backup to generation 2
  let _ = fc_atomic_backup_swap(db, final_backup).unwrap()
  assert_true(fc_sqlite_integrity_ok(final_backup))
  {
    let latest = sql_open(final_backup, read_only=true).unwrap()
    defer latest.close()
    assert_eq(fc_query_int64(latest, "SELECT gen FROM state;").unwrap(), 2L)
    assert_eq(fc_query_text(latest, "SELECT label FROM state;").unwrap(), "gen-2-committed")
  }
  // Verify no staging files leaked
  for name in list_dir(dir).unwrap() {
    assert_false(fc_str_contains(name, ".staging."))
  }
}

// ============================================================================
// Campaign 4: Atomic File Write & Crash-Temp Cleanup (SRC-006, 007, 015)
// ============================================================================

///|
test "fault_atomic_file_write_and_crash_temp_cleanup" {
  let dir = fc_mktemp_dir("atomic_write")
  defer fc_rm_rf(dir)
  let target = path_join(dir, "manifest.json")

  // Normal atomic write & atomic overwrite leave zero *.tmp.* files
  let _ = write_file_atomic(target, "{\"gen\":1}").unwrap()
  assert_eq(read_file_text(target).unwrap(), "{\"gen\":1}")
  assert_eq(list_dir(dir).unwrap(), ["manifest.json"])

  let _ = write_file_atomic(target, "{\"gen\":2}").unwrap()
  assert_eq(read_file_text(target).unwrap(), "{\"gen\":2}")
  assert_eq(list_dir(dir).unwrap(), ["manifest.json"])

  // Fault A: Force atomic_rename failure (EISDIR) by targeting an existing non-empty directory
  let dir_target = path_join(dir, "locked_dir")
  let _ = mkdir_p(dir_target, mode=0o700).unwrap()
  let keep_file = path_join(dir_target, "keep.txt")
  let _ = write_file_atomic(keep_file, "preserve-me").unwrap()

  assert_true(write_file_atomic(dir_target, "should-fail") is Err(StorageError(_)))
  // Verify write_file_atomic cleaned up its own temp file after rename failure
  for name in list_dir(dir).unwrap() {
    assert_false(fc_str_contains(name, ".tmp."))
  }
  assert_eq(read_file_text(keep_file).unwrap(), "preserve-me")

  // Fault B: Orphan crash-temp sweep removes leftover *.tmp.* files without touching committed files
  let orphan1 = path_join(dir, "manifest.json.tmp.99999.111111")
  let orphan2 = path_join(dir, "checkpoint.sqlite.tmp.88888.222222")
  let _ = write_file_atomic(orphan1, "partial-1").unwrap()
  let _ = write_file_atomic(orphan2, "partial-2").unwrap()
  assert_true(path_exists(orphan1))
  assert_true(path_exists(orphan2))

  let swept = fc_sweep_orphan_temps(dir).unwrap()
  assert_eq(swept, 2)
  assert_false(path_exists(orphan1))
  assert_false(path_exists(orphan2))
  assert_eq(read_file_text(target).unwrap(), "{\"gen\":2}")
}

// ============================================================================
// Campaign 5: Symlink & Path-Traversal Rejection (SRC-006, 009, 011)
// ============================================================================

///|
test "fault_symlink_and_path_traversal_rejection" {
  // Pure relative path traversal rejection matrix
  assert_false(is_safe_relative_path(""))
  assert_false(is_safe_relative_path("/"))
  assert_false(is_safe_relative_path("/etc/passwd"))
  assert_false(is_safe_relative_path("."))
  assert_false(is_safe_relative_path(".."))
  assert_false(is_safe_relative_path("../secret"))
  assert_false(is_safe_relative_path("a/../b"))
  assert_false(is_safe_relative_path("a/./b"))
  assert_false(is_safe_relative_path("a/.."))
  assert_false(is_safe_relative_path("./foo"))
  assert_false(is_safe_relative_path("foo\u0000bar"))
  assert_true(is_safe_relative_path("a"))
  assert_true(is_safe_relative_path("sub/dir/file.sqlite"))

  // Real filesystem symlink escape detection via lstat-backed path_kind
  let dir = fc_mktemp_dir("symlink_escape")
  defer fc_rm_rf(dir)
  let ws_root = path_join(dir, "ws")
  let safe_dir = path_join(ws_root, "safe")
  let outside_dir = path_join(dir, "outside_dir")
  let _ = mkdir_p(safe_dir, mode=0o700).unwrap()
  let _ = mkdir_p(outside_dir, mode=0o700).unwrap()

  let safe_file = path_join(safe_dir, "ok.txt")
  let outside_file = path_join(dir, "outside_secret.txt")
  let outside_nested = path_join(outside_dir, "secret.txt")
  let _ = write_file_atomic(safe_file, "safe-data").unwrap()
  let _ = write_file_atomic(outside_file, "top-secret").unwrap()
  let _ = write_file_atomic(outside_nested, "nested-secret").unwrap()

  let file_link = path_join(ws_root, "escape_file")
  let dir_link = path_join(ws_root, "escape_dir")
  assert_eq(run_argv(["ln", "-s", outside_file, file_link]).unwrap().returncode, 0)
  assert_eq(run_argv(["ln", "-s", outside_dir, dir_link]).unwrap().returncode, 0)

  // lstat distinguishes regular file (1), dir (2), symlink (3)
  assert_eq(path_kind(safe_file), 1)
  assert_eq(path_kind(safe_dir), 2)
  assert_eq(path_kind(file_link), 3)
  assert_eq(path_kind(dir_link), 3)
  assert_true(is_symlink(file_link))
  assert_true(is_symlink(dir_link))
  assert_false(is_file(file_link))
  assert_false(is_dir(dir_link))

  // Host path-guard rejects traversal, direct file symlink, and intermediate dir symlink
  assert_true(
    fc_verify_safe_rel_in_root(ws_root, "../outside_secret.txt") is Err(InvalidInput(_)),
  )
  assert_true(
    fc_verify_safe_rel_in_root(ws_root, "safe/../../outside_secret.txt") is Err(InvalidInput(_)),
  )
  assert_true(
    fc_verify_safe_rel_in_root(ws_root, "/etc/passwd") is Err(InvalidInput(_)),
  )
  assert_true(
    fc_verify_safe_rel_in_root(ws_root, "escape_file") is Err(WorkspaceScopeError(_)),
  )
  assert_true(
    fc_verify_safe_rel_in_root(ws_root, "escape_dir/secret.txt") is Err(WorkspaceScopeError(_)),
  )
  // Symlinked workspace root itself is rejected
  assert_true(
    fc_verify_safe_rel_in_root(dir_link, "secret.txt") is Err(WorkspaceScopeError(_)),
  )
  // Genuine regular path inside workspace succeeds
  assert_eq(fc_verify_safe_rel_in_root(ws_root, "safe/ok.txt"), Ok(safe_file))
}

// ============================================================================
// Campaign 6: All 10 `@proofs.*` Formal Kernel Boundary Checks (Task 6.2)
// ============================================================================

///|
test "fault_all_ten_proof_kernels_host_boundary_checks" {
  let i64_max = 9223372036854775807L
  let i32_max = 2147483647

  // 1. KernelMemoryAdmission (`admit_memory_growth`)
  assert_eq(
    @proofs.admit_memory_growth(
      DEFAULT_CONTEXT_RAM_CAP_BYTES,
      64L * MIB,
      DEFAULT_WORKSPACE_RAM_CAP_BYTES,
      32L * MIB,
      32L * MIB,
    ),
    (true, 64L * MIB),
  )
  assert_eq(
    @proofs.admit_memory_growth(100L, 40L, 100L, 0L, 60L),
    (true, 60L),
  )
  assert_eq(
    @proofs.admit_memory_growth(100L, 40L, 100L, 0L, 61L),
    (false, 0L),
  )
  assert_eq(
    @proofs.admit_memory_growth(100L, 0L, 50L, 40L, 11L),
    (false, 40L),
  )
  // reserve > available, negative inputs, used > quota, and INT64_MAX overflow edge
  assert_eq(@proofs.admit_memory_growth(30L, 40L, 100L, 0L, 0L), (false, 0L))
  assert_eq(@proofs.admit_memory_growth(-1L, 0L, 10L, 0L, 1L), (false, 0L))
  assert_eq(@proofs.admit_memory_growth(100L, 0L, 10L, 11L, 0L), (false, 11L))
  assert_eq(@proofs.admit_memory_growth(i64_max, 0L, i64_max, i64_max - 1L, 1L), (true, i64_max))
  assert_eq(@proofs.admit_memory_growth(i64_max, 0L, i64_max, i64_max - 1L, 2L), (false, i64_max - 1L))

  // 2. KernelResizeBounds (`admit_resize_usage`)
  assert_true(@proofs.admit_resize_usage(4L * GIB, 16L * GIB, DEFAULT_MOUNT_MAX_BYTES, 0))
  assert_true(@proofs.admit_resize_usage(4L * GIB, DEFAULT_MOUNT_MAX_BYTES, DEFAULT_MOUNT_MAX_BYTES, 0))
  assert_false(@proofs.admit_resize_usage(4L * GIB, DEFAULT_MOUNT_MAX_BYTES + 1L, DEFAULT_MOUNT_MAX_BYTES, 0))
  assert_true(@proofs.admit_resize_usage(4L * GIB, DEFAULT_MOUNT_MAX_BYTES + 1L, DEFAULT_MOUNT_MAX_BYTES, 1))
  // Override NEVER permits requested <= used
  assert_false(@proofs.admit_resize_usage(16L * GIB, 16L * GIB, DEFAULT_MOUNT_MAX_BYTES, 1))
  assert_false(@proofs.admit_resize_usage(16L * GIB, 8L * GIB, DEFAULT_MOUNT_MAX_BYTES, 1))
  // Invalid inputs
  assert_false(@proofs.admit_resize_usage(-1L, 10L, 20L, 0))
  assert_false(@proofs.admit_resize_usage(0L, 0L, 20L, 0))
  assert_false(@proofs.admit_resize_usage(0L, 10L, 0L, 1))

  // 3. KernelScratchOccupancy (`scratch_cutover` + host wrapper + live stat_mount)
  assert_false(@proofs.scratch_cutover(100L, 79L))
  assert_true(@proofs.scratch_cutover(100L, 80L))
  assert_eq(is_mount_over_cutover(100L, 79L), false)
  assert_eq(is_mount_over_cutover(100L, 80L), true)
  // Non-divisible floor(size/5) equivalence to 5*used >= 4*size
  assert_false(@proofs.scratch_cutover(9L, 7L)) // 35 < 36
  assert_true(@proofs.scratch_cutover(9L, 8L)) // 40 >= 36
  assert_false(@proofs.scratch_cutover(6L, 4L)) // 20 < 24
  assert_true(@proofs.scratch_cutover(6L, 5L)) // 25 >= 24
  assert_false(@proofs.scratch_cutover(1L, 0L))
  assert_true(@proofs.scratch_cutover(1L, 1L))
  // Large values without multiplication overflow
  assert_false(@proofs.scratch_cutover(9_000_000_000_000_000_000L, 7_199_999_999_999_999_999L))
  assert_true(@proofs.scratch_cutover(9_000_000_000_000_000_000L, 7_200_000_000_000_000_000L))
  // Fail-closed invalid inputs
  assert_true(@proofs.scratch_cutover(0L, 0L))
  assert_true(@proofs.scratch_cutover(-10L, 0L))
  assert_true(@proofs.scratch_cutover(100L, -1L))
  // Live host stat_mount caller check
  let tmp_stat = stat_mount("/tmp").unwrap()
  assert_true(tmp_stat.total_bytes > 0L)
  assert_eq(
    is_mount_over_cutover(tmp_stat.total_bytes, tmp_stat.used_bytes),
    @proofs.scratch_cutover(tmp_stat.total_bytes, tmp_stat.used_bytes),
  )

  // 4. KernelPinnedRetention (`automatic_eviction_eligible`)
  // Tier 0 is ALWAYS ineligible across all protected/retention states
  assert_false(@proofs.automatic_eviction_eligible(Tier0Authority.to_int(), 0, 0))
  assert_false(@proofs.automatic_eviction_eligible(Tier0Authority.to_int(), 0, 1))
  assert_false(@proofs.automatic_eviction_eligible(Tier0Authority.to_int(), 1, 0))
  assert_false(@proofs.automatic_eviction_eligible(Tier0Authority.to_int(), 1, 1))
  // Tiers 1..3 eligible iff unprotected (0) AND outside retention (1)
  assert_true(@proofs.automatic_eviction_eligible(Tier1Workflow.to_int(), 0, 1))
  assert_true(@proofs.automatic_eviction_eligible(Tier2Compaction.to_int(), 0, 1))
  assert_true(@proofs.automatic_eviction_eligible(Tier3Evidence.to_int(), 0, 1))
  assert_false(@proofs.automatic_eviction_eligible(Tier3Evidence.to_int(), 1, 1))
  assert_false(@proofs.automatic_eviction_eligible(Tier3Evidence.to_int(), 0, 0))
  // Out-of-range tiers
  assert_false(@proofs.automatic_eviction_eligible(-1, 0, 1))
  assert_false(@proofs.automatic_eviction_eligible(4, 0, 1))

  // 5. KernelTokenAccounting (`admit_packet_item`)
  assert_eq(
    @proofs.admit_packet_item(DEFAULT_TIER0_TOKEN_LIMIT, DEFAULT_PACKET_TOKEN_LIMIT, 4096),
    (true, DEFAULT_PACKET_TOKEN_LIMIT),
  )
  assert_eq(
    @proofs.admit_packet_item(DEFAULT_TIER0_TOKEN_LIMIT, DEFAULT_PACKET_TOKEN_LIMIT, 4097),
    (false, DEFAULT_TIER0_TOKEN_LIMIT),
  )
  assert_eq(@proofs.admit_packet_item(i32_max - 7, i32_max, 7), (true, i32_max))
  assert_eq(@proofs.admit_packet_item(i32_max - 7, i32_max, 8), (false, i32_max - 7))
  assert_eq(@proofs.admit_packet_item(-1, 100, 1), (false, -1))
  assert_eq(@proofs.admit_packet_item(101, 100, 0), (false, 101))
  assert_eq(@proofs.admit_packet_item(10, 100, -1), (false, 10))

  // 6. KernelLeaseAge (`freshness_window` + live clock_boottime_ms)
  let now_bt = clock_boottime_ms()
  assert_true(now_bt > 0L)
  assert_true(@proofs.freshness_window(now_bt, now_bt, DEFAULT_LEASE_MAX_AGE_MS))
  assert_true(
    @proofs.freshness_window(now_bt, now_bt + DEFAULT_LEASE_MAX_AGE_MS - 1L, DEFAULT_LEASE_MAX_AGE_MS),
  )
  // Exact equality == expired!
  assert_false(
    @proofs.freshness_window(now_bt, now_bt + DEFAULT_LEASE_MAX_AGE_MS, DEFAULT_LEASE_MAX_AGE_MS),
  )
  // Backwards clock / negative issued / non-positive limit
  assert_false(@proofs.freshness_window(1000L, 999L, 500L))
  assert_false(@proofs.freshness_window(-1L, 10L, 500L))
  assert_false(@proofs.freshness_window(10L, 10L, 0L))

  // 7. KernelCompactionEpoch (`advance_compaction_epoch`)
  assert_eq(@proofs.advance_compaction_epoch(0L, 10L), (1L, false))
  assert_eq(@proofs.advance_compaction_epoch(9L, 10L), (10L, false))
  assert_eq(@proofs.advance_compaction_epoch(10L, 10L), (10L, true))
  assert_eq(@proofs.advance_compaction_epoch(i64_max - 1L, i64_max), (i64_max, false))
  assert_eq(@proofs.advance_compaction_epoch(i64_max, i64_max), (i64_max, true))
  assert_eq(@proofs.advance_compaction_epoch(-1L, 10L), (-1L, true))
  assert_eq(@proofs.advance_compaction_epoch(0L, 0L), (0L, true))
  assert_eq(@proofs.advance_compaction_epoch(11L, 10L), (11L, true))

  // 8. KernelGenerationCas (`next_generation_if_current`)
  assert_eq(@proofs.next_generation_if_current(0L, 0L), (true, 1L))
  assert_eq(@proofs.next_generation_if_current(41L, 41L), (true, 42L))
  assert_eq(@proofs.next_generation_if_current(40L, 41L), (false, 41L))
  assert_eq(@proofs.next_generation_if_current(42L, 41L), (false, 41L))
  assert_eq(@proofs.next_generation_if_current(i64_max, i64_max), (false, i64_max))
  assert_eq(@proofs.next_generation_if_current(-1L, 0L), (false, 0L))
  assert_eq(@proofs.next_generation_if_current(0L, -1L), (false, -1L))

  // 9. KernelOntologyDagCycleGuard (`admit_taxonomy_rank_step`)
  assert_true(@proofs.admit_taxonomy_rank_step(0L, 1L, 100L))
  assert_true(@proofs.admit_taxonomy_rank_step(1L, 50L, 100L))
  assert_true(@proofs.admit_taxonomy_rank_step(50L, 100L, 100L))
  // Self-loop and back-edge (cycle closure 100 -> 0) MUST be rejected
  assert_false(@proofs.admit_taxonomy_rank_step(50L, 50L, 100L))
  assert_false(@proofs.admit_taxonomy_rank_step(100L, 0L, 100L))
  assert_false(@proofs.admit_taxonomy_rank_step(10L, 9L, 100L))
  // Invalid bounds
  assert_false(@proofs.admit_taxonomy_rank_step(0L, 1L, 0L))
  assert_false(@proofs.admit_taxonomy_rank_step(-1L, 1L, 10L))
  assert_false(@proofs.admit_taxonomy_rank_step(0L, 11L, 10L))

  // 10. KernelGraphHopBudgetBound (`admit_graph_expansion`)
  // Independent visited-node and examined-edge budget checks under hot graph profile
  assert_eq(
    @proofs.admit_graph_expansion(0L, DEFAULT_HOT_GRAPH_MAX_HOPS, 0L, DEFAULT_HOT_GRAPH_MAX_VISITED, 32L),
    (true, 1L, 32L),
  )
  assert_eq(
    @proofs.admit_graph_expansion(3L, DEFAULT_HOT_GRAPH_MAX_HOPS, 120L, DEFAULT_HOT_GRAPH_MAX_VISITED, 8L),
    (true, 4L, 128L),
  )
  // At max_hops == 4, further expansion refused
  assert_eq(
    @proofs.admit_graph_expansion(4L, DEFAULT_HOT_GRAPH_MAX_HOPS, 10L, DEFAULT_HOT_GRAPH_MAX_VISITED, 1L),
    (false, 4L, 10L),
  )
  // Exceeding edge budget refused
  assert_eq(
    @proofs.admit_graph_expansion(1L, DEFAULT_HOT_GRAPH_MAX_HOPS, 500L, DEFAULT_HOT_GRAPH_MAX_EDGES, 13L),
    (false, 1L, 500L),
  )
  // Invalid inputs refused preserving state
  assert_eq(@proofs.admit_graph_expansion(-1L, 4L, 0L, 10L, 1L), (false, -1L, 0L))
  assert_eq(@proofs.admit_graph_expansion(5L, 4L, 0L, 10L, 1L), (false, 5L, 0L))
  assert_eq(@proofs.admit_graph_expansion(0L, 4L, 11L, 10L, 0L), (false, 0L, 11L))
  assert_eq(@proofs.admit_graph_expansion(0L, 4L, 0L, 10L, -1L), (false, 0L, 0L))
}
