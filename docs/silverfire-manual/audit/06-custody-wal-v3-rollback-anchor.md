# Audit 06 — Custody `wal.v3` Binary Journal, External Rollback Anchor & Crash Fencing

- **Release Baseline:** Selûne `v0.3.1` ("Silverfire Crucible"); Final RC benchmark receipts executed on commit `c4ebcfdcd08260b26dbcddd4b959fcc9707af88f` (`c4ebcfd`); publication `HEAD` and `v0.3.1` tag at `14a79220d36aee0f6cde6942e8048d939806a0b5` (`14a7922`)
- **Diátaxis Classification:** `Reference` (Technical Assurance Audit & Architecture Record)
- **Evidence Lattice Ceiling:** `L2` for implementation rows (`libs/crypto_custody/`). Native and non-native test suites and benchmark runs are empirical `L0` evidence; `spec/CustodyWalAnchor.qnt` is `L1` model-scope (bounded/sampled protocol exploration) and promotes no implementation row. `JasminSf016` (`openspec/changes/selune-jasmin-silverfire/obligations.mars:290-304`, `scope implementation`) remains `status open`.
- **Audited Artifacts:**
  - `libs/crypto_custody/` (`journal.mbt`, `file_sink_native.mbt`, `file_sink_nonnative.mbt`, `custody_fs_stub.c`, `provider.mbt`, `types.mbt`, `isolation.mbt`, `sha256_internal.mbt`, `pkg.generated.mbti`, `moon.pkg`, and all 4 test suites)
  - `spec/CustodyWalAnchor.qnt` (adversarial POSIX two-file `wal.v3` + `.anchor` Quint model)
  - Integration & governance boundaries: `libs/crypto_ecdsa/sign.mbt`, `libs/crypto_ffi/ecdsa_vault/vault.mbt`, `libs/warden/checks.mbt` (`WD-ERR-001`), `examples/oracles/ecdsa/bench/mbt/native_runner/main.mbt`, `openspec/changes/selune-ecdsa/receipts/ecdsa-benchmarks{,-huginn}.json`, `openspec/changes/selune-jasmin-silverfire/obligations.mars`
- **Overall Security Verdict:** **PASS WITH FINDINGS (4 Medium, 2 Low)** — Zero Critical (`P0`) or High (`P1`) defects remain in `wal.v3` binary framing, immediate monotonic `ExternalRollbackAnchor` persistence (`R1-H1`), or verified rollback/fencing (`R1-M1`). Four Medium and two Low findings (`C06-F1`–`C06-F6`) are recorded in Section 5.

---

## Executive Verification Summary

Verification checks for `libs/crypto_custody/` and `spec/CustodyWalAnchor.qnt` were executed against commit `c4ebcfd` (with source line references verified at publication `HEAD` `14a7922`):

| Verification Surface | Command / Artifact | Evidence Tier & Provenance | Measured Result | Exact Breakdown |
| :--- | :--- | :--- | :--- | :--- |
| Native custody test suite | `moon test --target native` in `libs/crypto_custody` | `L0` (local run, no committed receipt) | **37/37 PASS** | `34` custody (`9 custody_test.mbt` + `11 custody_wbtest.mbt` + `14 file_sink_native_wbtest.mbt`) + `3 libs/crypto_types` workspace tests |
| Non-native custody test suites | `moon test --target wasm` / `wasm-gc` / `js` in `libs/crypto_custody` | `L0` (local run, no committed receipt) | **24/24 PASS** (all 3 targets) | `21` custody (`9 custody_test.mbt` + `11 custody_wbtest.mbt` + `1 file_sink_nonnative_wbtest.mbt`) + `3 libs/crypto_types` workspace tests |
| Adversarial Quint unit tests | `quint test` (`0.35.0`) on `spec/CustodyWalAnchor.qnt` | `L1` model-scope (local run, no committed receipt) | **5/5 PASS** | `3 CustodyWalAnchorSafe` + `1 CustodyWalAnchorBuggyLag` + `1 CustodyWalAnchorBuggyTruncate` |
| Bounded sampled Quint simulation | `quint run --main=CustodyWalAnchorSafe --invariant=SafetyInv --max-samples=2000 --max-steps=25 --seed=67` | `L1` model-scope (local run, no committed receipt) | **0 violations** | `2,000 × 25` sampled traces up to `MAX_TIP = 6` (`199 ms`); `6/6` named witness predicates reachable in `1–3` samples each |
| Negative-control refutations | `CustodyWalAnchorBuggyLag` & `CustodyWalAnchorBuggyTruncate` | `L1` model-scope (local run, no committed receipt) | **2/2 REFUTED** | Lagging anchor: `1`-step `AnchorDominatesAck`, `4`-step `NoSilentRollback`; Unverified truncate: `1`-step `NoTornAppendAfterFault`, `2`-step torn append |
| Static regression guard | `WD-ERR-001` (`libs/warden/checks.mbt:5538-5619, 5875-6063`; `custody_fs_stub.c` branch `5926-5974`) | Static check (unit-tested in `libs/warden/wbtest.mbt:1591-1755`) | **ENFORCED (HIGH)** | Rejects `(void)_tr`, `(void)ftruncate(`, assigned-then-void-cast `ftruncate`, and bare unchecked `ftruncate(...)` in `custody_fs_stub.c` |
| Final RC durable custody benchmarks | `openspec/changes/selune-ecdsa/receipts/ecdsa-benchmarks-huginn.json` (`c1b61acf...`) & `ecdsa-benchmarks.json` (`6d5dc6ce...`) | `L0` empirical (pinned `c4ebcfd` receipts; storage medium unrecorded, `C06-F4`) | **4/4 curves recorded** | Observed medians in Section 4.1 (`71.99`/`89.40 µs` x86-64; `103.81`/`121.30 µs` ARM64) |

---

## 1. `wal.v3` Binary Journal & Crash Consistency

### 1.1 Four-File POSIX On-Disk Architecture

`FileJournalSink` (`libs/crypto_custody/file_sink_native.mbt:886-973`) coordinates four regular files inside `dir_path` (with `.anchor` optionally placed on an independent directory, mount, or rollback-isolated volume via `FileJournalSink::open_with_anchor_path`, `libs/crypto_custody/file_sink_native.mbt:928-973`):

| File | Default Path | Persistence Primitive | Role |
| :--- | :--- | :--- | :--- |
| `custody.lock` | `<dir>/custody.lock` | `open(O_RDWR\|O_CREAT\|O_NOFOLLOW\|O_CLOEXEC, 0600)` + `flock(LOCK_EX\|LOCK_NB)` (`libs/crypto_custody/custody_fs_stub.c:469-552`) | Single-writer exclusion; pins `(owner_pid, lock_dev, lock_ino, dir_dev, dir_ino)` and open `dir_fd` (`O_DIRECTORY`) in a spin-locked table (`CUSTODY_FS_MAX_LOCKS = 256`, `custody_fs_stub.c:27-44`). |
| `journal.v3` | `<dir>/journal.v3` | `custody_fs_atomic_write`: temp `O_CREAT\|O_EXCL\|O_NOFOLLOW` -> `write` -> `fsync(fd)` -> `close` -> `rename` -> `fsync_parent_dir` (`custody_fs_stub.c:304-390`) | Single crash-consistent base snapshot container (`SELUNE_CUSTODY_FILE_V3\|...` header + authenticated V3 text snapshot `SELUNE_CUSTODY_JOURNAL_V3\|3\|...` + keyed `HMAC-SHA256`, `file_sink_native.mbt:483-497`, `journal.mbt:4283-4463`). |
| `wal.v3` | `<dir>/wal.v3` | Creation: `open(O_CREAT\|O_EXCL\|O_NOFOLLOW)` + `fsync_parent_dir` (`custody_fs_stub.c:884-895`); append: `pwrite(old_size)` + `fdatasync(wal_fd)` (`custody_fs_stub.c:983-1056`) | On-disk `O(1)` append-only hash-chained binary delta records (`B \|\| W_1 \|\| ... \|\| W_k`), carrying `Pending` nonce reservations and `Resolved`/`Rejected`/`Unresolved` outcome updates between checkpoints. |
| `.anchor` | `<dir>/journal.v3.anchor` (or caller path) | `custody_fs_atomic_write`: temp -> `write` -> `fsync(fd)` -> `close` -> `rename` -> `fsync_parent_dir` (`file_sink_native.mbt:1710-1716`, `custody_fs_stub.c:304-390`) | Monotonic `ExternalRollbackAnchor` (`SELUNE_CUSTODY_ANCHOR_V1\|<lineage>\|<seq_no>\|<chain_head_sha256>\|<revocation_count>\|<checksum>\n`, unkeyed domain-separated `SHA-256` checksum, `file_sink_native.mbt:270-294`) binding the latest durable tip against journal-only rollback, deletion, or complete-frame suffix loss (within the storage-isolation boundary in §2.3). |

Non-native targets (`wasm`, `wasm-gc`, `js`) compile `libs/crypto_custody/file_sink_nonnative.mbt:1-183` instead of `file_sink_native.mbt` (`libs/crypto_custody/moon.pkg:19-20`), failing closed with `ForbiddenCapability("native_filesystem_unavailable")` on `FileJournalSink::open*` and `ForbiddenCapability("missing_journal_auth_seed")` on unseeded OS CSPRNG requests (`file_sink_nonnative.mbt:8-15, 38-63`).

### 1.2 Exact `wal.v3` Binary Record Format

Constants are defined in `libs/crypto_custody/journal.mbt:599-614`:

- `WAL_COMPACT_INTERVAL = 256` records (`128` standard two-transition signing cycles)
- `WAL_MAX_OPS_PER_RECORD = 32` delta operations per frame
- `WAL_HEADER_SIZE = 88` bytes, `WAL_TRAILER_SIZE = 64` bytes, `WAL_MIN_RECORD_SIZE = 152` bytes; enforcing `payload_len >= 1` (`journal.mbt:1405`) yields a **`153`-byte lower bound for the smallest syntactic frame with a nonempty payload** (this is a syntactic lower bound in `parse_and_verify_wal_record_at` and does not establish a semantically valid 1-byte delta operation, as every Tag `0x01`/`0x02` operation requires strictly more bytes)
- `WAL_MAX_PAYLOAD_LEN = 1,048,576` bytes (`1 MiB`); total file ceiling `CUSTODY_FS_MAX_FILE = 16 MiB` (`custody_fs_stub.c:26, 1004`)

Every binary frame emitted by `encode_wal_record_fast` (`libs/crypto_custody/journal.mbt:1211-1357`) and validated by `parse_and_verify_wal_record_at` (`libs/crypto_custody/journal.mbt:1360-1454`) uses big-endian encoding with the following exact **half-open byte offsets `[start, end)`**:

| Offset `[start, end)` | Size (B) | Field | Encoding & Validation Rules |
| :--- | ---: | :--- | :--- |
| `[0, 4)` | 4 | `magic` | ASCII `"SWAL"` (`0x53 0x57 0x41 0x4C`, `is_wal_record_prefix`, `journal.mbt:994-1002`) |
| `[4, 6)` | 2 | `version` | `0x00 0x03` (WAL v3) |
| `[6, 7)` | 1 | `op_count` | `1 <= op_count <= 32` (`journal.mbt:1381-1390`) |
| `[7, 8)` | 1 | `flags` | Strictly `0x00`; any non-zero flag fails closed (`InvalidEncoding`, `journal.mbt:1382-1390`) |
| `[8, 16)` | 8 | `seq_no` | `UInt64` BE; strictly greater than preceding tip (`StaleTicket`, `journal.mbt:1829-1831, 5507-5511`) |
| `[16, 20)` | 4 | `revocation_count` | `Int32` BE (`>= 0`); must equal base checkpoint count (`wal_revocation_requires_checkpoint` on change, `file_sink_native.mbt:1574-1583`) |
| `[20, 52)` | 32 | `lineage_id` | Raw 32-byte lineage digest matching 64-hex `lineage_id` (`ConflictDetected` on mismatch, `journal.mbt:1821-1828`) |
| `[52, 84)` | 32 | `prev_chain_hash` | `SHA-256(B \|\| W_1 \|\| ... \|\| W_{k-1})` verified in constant time (`InvalidProof`, `journal.mbt:1840-1850, 5512-5522`) |
| `[84, 88)` | 4 | `payload_len` | `UInt32` BE (`1 <= payload_len <= 1,048,576`); `88 + payload_len + 64 <= remaining` (`journal.mbt:1404-1422`) |
| `[88, 88+L)` | `L` | `ops` | `op_count` tagged binary delta ops (`0 <= i < op_count`, sub-schema below); trailing bytes rejected (`cur != end`, `journal.mbt:1729-1736`) |
| `[88+L, 120+L)` | 32 | `hmac_tag` | Keyed `HMAC-SHA256(auth_key, "selune:custody:wal-mac:v3:" \|\| frame[0, 88+L))` (`journal.mbt:1192-1208, 1342-1350`); verified in constant time during authenticated replay (`journal.mbt:1464-1480`) |
| `[120+L, 152+L)` | 32 | `record_sha256` | Unkeyed `SHA-256("selune:custody:wal-rec:v3:" \|\| frame[0, 120+L))` covering header, payload, and `hmac_tag` (`journal.mbt:924-926, 1181-1189, 1352-1355, 1425-1441`) |

**Separation of Torn-Frame Checksum, Suffix-Loss Detection, and Keyed MAC:**
1. **Torn-frame & corruption check (`record_sha256`, `journal.mbt:1425-1441`):** The outer unkeyed domain-separated `SHA-256` lets the unkeyed `FileJournalSink` layer detect a torn/partially written frame or bit corruption inside a frame without holding `auth_key`. A per-frame checksum alone cannot detect **complete-frame suffix loss** (clean truncation of `wal.v3` on an earlier intact frame boundary).
2. **Complete-frame suffix loss & prefix rollback check (`.anchor`, `file_sink_native.mbt:783-785, 824-857`):** Detection of dropped trailing complete frames, empty-WAL truncation (`wal_truncated_to_empty`), or journal-only snapshot rollback is performed separately by cross-checking the parsed WAL tip (`high_water_seq`, `lineage_id`, `revocation_count`, `chain_head_sha256` / `all_ancestors`) against `ExternalRollbackAnchor` (subject to `.anchor` isolation in §2.3).
3. **Authentication check (`hmac_tag`, `journal.mbt:1464-1480`):** The inner keyed `HMAC-SHA256` is verified in constant time by `decode_and_apply_wal_ops` during authenticated replay, rejecting forged or altered WAL payloads even when an adversary can recompute `record_sha256`.

**Delta-Operation Payload Sub-Schema (`libs/crypto_custody/journal.mbt:963-978, 1014-1042, 1237-1299, 1483-1728`):**
- **Tag `0x01` (`WalOpRecordPending`):** `request_id` (`u16`-prefixed UTF-8) || `intent_digest` (32 B) || `key_id` (`u16` UTF-8) || `key_epoch` (`u64` BE) || `key_op` (1 B: `0x01=Sign`..`0x09=ThresholdSign`) || `has_nonce` (`0x00` or `0x01` + `n.key_id`, `n.key_epoch` `u64` BE, `n.nonce_hex`) || `physical_key_hex` (`u16` UTF-8) || `holder_epoch` (`u64` BE) || `provider_id` (`u16` UTF-8).
- **Tag `0x02` (`WalOpUpdateEntry`):** `request_id` (`u16` UTF-8) || `dispatched` (`0x00`/`0x01`) || `outcome` (`0x00=Pending`, `0x01=Resolved` + 32 B digest, `0x02=Rejected` + `u32` BE `ProtocolErrorCode`, `0x03=Unresolved` + `u16` reason) || `has_reconciliation` (`0x00` or `0x01` + `operator_id`, `fresh_recall_epoch` `u64` BE, `reason`).

### 1.3 On-Disk `O(1)` Append Path & Durability Controls

`CustodyJournal::flush_to_sink` (`libs/crypto_custody/journal.mbt:2783-2853`) routes incremental `Pending` and `UpdateEntry` transitions through `FileJournalSink::persist_wal_record` (`libs/crypto_custody/file_sink_native.mbt:1488-1743`) when all 8 guard conditions hold (`journal.mbt:2789-2796`): persistent sink, `!wal_force_checkpoint`, active `wal_base_snapshot` & `wal_sha_state`, `1 <= pending_wal_ops.length() <= 32`, `wal_records.length() < 256`, and `wal_estimated_bytes < compaction_threshold_bytes` (`4 MiB`).

Four mechanisms keep **on-disk append and incremental cryptographic hashing** `O(1)` per record (per-sign in-memory journal cloning and lookup scans remain `O(N)`; see Finding `C06-F2`):
1. **Incremental `Sha256StreamState` (`journal.mbt:619-921`):** Both `CustodyJournal` and `FileJournalSink` maintain a live SHA-256 compression context over `B || W_1 || ... || W_k`. Appending `W_{k+1}` clones the 104-byte stream state and compresses only the new frame, explicitly zeroizing `w[64]`, `pad`, `h[8]`, and temporary `inner_dig` (`journal.mbt:764-768, 810, 854, 906-909, 1349`).
2. **Pre-hashed HMAC Base States (`journal.mbt:929-960, 1925-1928`):** `wal_hmac_inner_base` (`ipad || "selune:custody:wal-mac:v3:"`) and `wal_hmac_outer_base` (`opad`) are pre-absorbed once at journal init/import, avoiding two SHA-256 block compressions per record.
3. **24-Field Stat Fingerprint Cache (`custody_fs_stub.c:603-860`, `file_sink_native.mbt:1159-1245`):** `custody_fs_verify_cache_stat` checks lock ownership (`getpid() == owner_pid`, `fstat(lock_fd)` == `fstatat(dir_fd, "custody.lock")`, `lstat(dir_path)` == pinned `(dir_dev, dir_ino)`) and compares 24 `int64_t` fields `(present, st_dev, st_ino, st_size, mtim.tv_sec, mtim.tv_nsec, ctim.tv_sec, ctim.tv_nsec)` across `(journal.v3, .anchor, wal.v3)` plus `fstat(wal_fd)` inode/size parity (`custody_fs_stub.c:791-802`). A cache hit (`vrc == 0`) skips re-reading disk files; any mismatch (`vrc == 1`) invalidates the cache, closes `wal_fd`, and forces full fail-closed reload + monotonicity verification (`file_sink_native.mbt:1211-1244`).
4. **POSIX Directory & Data Sync Discipline (`custody_fs_stub.c:233-390, 868-1056`):**
   - `custody_fs_mkdir_p` (`custody_fs_stub.c:233-293`) calls `fsync_parent_dir` for every newly created path component plus `fsync_dir_path` on the leaf directory.
   - `custody_fs_wal_open` (`custody_fs_stub.c:868-914`) creates `wal.v3` with `O_RDWR | O_CREAT | O_EXCL | O_NOFOLLOW | O_CLOEXEC` (`0600`), calls `fsync_parent_dir(wal_path)` before any append, and verifies `fstat(fd) == lstat(wal_path)`.
   - `custody_fs_wal_append` (`custody_fs_stub.c:983-1056`) writes at explicit EOF `old_size` via EINTR-safe `pwrite`, flushes data and file-size metadata with `fdatasync(wal_fd)`, and records the post-sync stat tuple.
   - Immediately thereafter, `persist_wal_record` persists `ExternalRollbackAnchor` via `custody_fs_atomic_write` (`tmp` -> `fsync(fd)` -> `close` -> `rename` -> `fsync_parent_dir`, `file_sink_native.mbt:1704-1729`), refreshes the stat cache (`1739`), and `CustodyJournal::flush_to_sink` verifies read-back continuity via `sink.read_anchor() == Ok(Some(expected_anchor))` (`journal.mbt:2819-2834`).

**Checkpointing & Compaction Triggers:** Any key metadata update (`upsert_key_meta*`), physical key revocation (`revoke_physical_key`, `journal.mbt:2436-2453`), crash promotion (`promote_pending_to_unresolved`, `journal.mbt:3516-3538`), holder transfer, explicit `compact()`, 256-record WAL limit, or `4 MiB` byte cap sets `wal_force_checkpoint = true` or bypasses `can_wal`, writing a fresh `journal.v3` -> atomic `.anchor` -> `ffi_custody_wal_unlink` (`file_sink_native.mbt:2145-2190`).

### 1.4 Crash-Recovery & Replay Lookup

On startup, `FileJournalSink::open_with_anchor_path` (`file_sink_native.mbt:928-1068`) runs `mkdir_p` + dir `fsync`, acquires exclusive `flock(LOCK_EX|LOCK_NB)` on `custody.lock`, cleans stale `*.tmp.*` files + dir `fsync`, and evaluates `load_verified_disk_state` (`file_sink_native.mbt:744-878`) followed by `CustodyJournal::restore_from_sink` (`journal.mbt:2912-2989`):

| Disk / Replay Condition | Verification Step & Source | Outcome |
| :--- | :--- | :--- |
| `.anchor=None, journal.v3=None, wal.v3=None` | `load_verified_disk_state` (`file_sink_native.mbt:754-760`) | Fresh empty sink (`Ok(None)`). |
| Orphan `wal.v3`, missing `journal.v3`, or missing `.anchor` | `load_verified_disk_state` (`file_sink_native.mbt:755-771`) | Fail closed: `StaleTicket` (`orphan_wal_without_journal_or_anchor`, `journal_deleted_with_existing_anchor`, `external_anchor_missing_for_existing_journal`). |
| `.anchor` or `journal.v3` malformed / bad checksum | `parse_external_anchor_v1` / `parse_journal_file_v3_internal` (`file_sink_native.mbt:773-774`) | Fail closed: `InvalidEncoding` / `InvalidProof`. |
| `wal.v3` present with length `0` | `load_verified_disk_state` (`file_sink_native.mbt:783-785`) | Fail closed: `StaleTicket("wal_truncated_to_empty")`. |
| `wal.v3` chains from `journal.v3` digest (`first.prev_chain_hash == jmeta.digest`) | `verify_wal_tail_meta` (`file_sink_native.mbt:786-802`, `journal.mbt:1804-1870`) | Verifies monotonic `seq_no`, `record_sha256`, matching `lineage_id`/`revocation_count`, unbroken `prev_chain_hash`; torn frame or checksum mismatch fails closed (`InvalidEncoding`/`InvalidProof`). |
| `wal.v3` superseded by newer `journal.v3` | `verify_superseded_wal_strict` (`file_sink_native.mbt:681-741, 803-821`) | Unlinks superseded `wal.v3` when verified in `journal.v3` ancestors (up to `31` compacted WAL records; fails closed with `InvalidProof("wal_chain_head_diverges_from_journal")` above `31`, Finding `C06-F1`). |
| `tip.seq < ext.seq` OR lineage / revocation / chain-head / ancestor mismatch | External anchor cross-check (`file_sink_native.mbt:824-857`) | Fail closed: `StaleTicket` (complete-frame suffix loss, rollback, or divergence detected against `.anchor`). |
| Authenticated replay (`import_framed_bytes_authenticated`) | `restore_from_sink` (`journal.mbt:2938-2952, 5490-5535`) | Verifies base snapshot keyed HMAC + per-record `hmac_tag` in constant time (`decode_and_apply_wal_ops`, `journal.mbt:1464-1480`). |
| `promoted > 0` (`Pending` entries present) | `promote_pending_to_unresolved` -> `flush_to_sink` (`journal.mbt:2953-2955, 3516-3538`) | Rewrites every `Pending` record to `Unresolved("crash_recovered_pending")` with `dispatched = true`, increments `journal_seq`, forces full checkpoint + `.anchor` sync, blocks automatic redispatch (`journal.mbt:3608-3614`) until explicit operator reconciliation (`journal.mbt:3832-3945`). |
| `promoted == 0` and `.anchor` lags WAL tip (crash after WAL `fdatasync`, before `.anchor` `rename`) | `restore_from_sink` (`journal.mbt:2957-2986`, `file_sink_native.mbt:849-857, 2002-2036`) | Accepts durable WAL tip once `(ext.seq_no, ext.chain_head_sha256)` is verified in `all_ancestors`, and heals `.anchor` forward atomically with read-back check. |
| `promoted == 0` and `.anchor == tip` | `restore_from_sink` (`journal.mbt:2988`) | Returns recovered live `CustodyJournal`. |

**Process-Lifecycle Boundary (Forked-Child Safety, `custody_fs_stub.c:561-672`, `file_sink_native.mbt:1112-1152`):** Any child process after `fork()` fails lock-owner checks (`getpid() != owner_pid` returns `-2` -> `ForbiddenCapability("file_journal_sink_forked_child_rejected")`). When invoked in a forked child, `custody_fs_release_flock` (`custody_fs_stub.c:580-587`) closes **both** inherited descriptors (`dir_fd` when `>= 0` and `lock_fd`) **without** calling `flock(fd, LOCK_UN)`, preserving the parent's shared open-file-description lock.

---

## 2. Immediate Monotonic External Rollback Anchor, Crash Fencing (`R1-H1` & `R1-M1`) & Threat-Model Boundary

Commit `f7922a5` closed one High (`R1-H1`) and one Medium (`R1-M1`) durability defect in `libs/crypto_custody/`, backed by 9 path-scoped fault-injection hooks (`libs/crypto_custody/custody_fs_stub.c:47-55, 146-189`), native whitebox tests (`libs/crypto_custody/file_sink_native_wbtest.mbt:1645-2317`), and Warden static gate `WD-ERR-001`.

**Release-Object Status of the Nine Fault-Injection Hooks:** All nine `custody_fs_test_set_fail_*` C functions (`custody_fs_stub.c:146-189`) are compiled unconditionally with `MOONBIT_FFI_EXPORT` whenever `libs/crypto_custody` is built for the native target (`libs/crypto_custody/moon.pkg:12`); there is no compile-time `#ifdef` excluding them from release native builds, and no release-object `nm` exclusion receipt exists for `custody_fs_stub.c`. Their MoonBit `extern "c"` bindings appear only in whitebox test files (`libs/crypto_custody/file_sink_native_wbtest.mbt:718-748`, `libs/crypto_ecdsa/sign_native_wbtest.mbt:2398-2401`), every C fault branch is runtime-gated by `is_scoped_test_path(path)` (`custody_fs_stub.c:28, 66-71`, requiring prefix `"/tmp/selune-v030-custody-"` with no `".."`), and `libsilverfire.so.1` restricts dynamic exports strictly to `sf_*` via `ffi/c/silverfire.map:1-23`.

### 2.1 `R1-H1` — Immediate Monotonic `ExternalRollbackAnchor` Persistence

**Pre-fix behavior (before `f7922a5`):** `persist_wal_record` updated `wal.v3` while leaving `.anchor` frozen at the base checkpoint until `FileJournalSink::close()`, allowing an offline rollback of `journal.v3` + `wal.v3` after abrupt `SIGKILL` to pass startup validation against the stale `.anchor`.

**Verified Fix (`libs/crypto_custody/file_sink_native.mbt`):**
1. **Dual-anchor pre-append enforcement (`file_sink_native.mbt:1540-1583`):** `persist_wal_record` rejects any WAL record whose `lineage_id`, `sequence`, or `revocation_count` regresses or diverges against both `state.tip_anchor` and `state.external_anchor`.
2. **Immediate atomic `.anchor` commit before acknowledgment (`file_sink_native.mbt:1696-1742`):** Immediately after `ffi_custody_wal_append` returns `0`, `persist_wal_record` clones `tip_sha_state`, absorbs `wal_bytes`, computes `next_digest`, formats `ExternalRollbackAnchor` (`SELUNE_CUSTODY_ANCHOR_V1|lineage|seq_no|chain_head_sha256|revocation_count|checksum\n`), and commits it atomically via `native_atomic_write(self.anchor_file_path, anchor_bytes)` (`open(O_EXCL)` -> `write` -> `fsync(fd)` -> `close` -> `rename` -> `fsync_parent_dir`). Only after `.anchor` succeeds does `persist_wal_record` refresh the 24-field stat cache (`1739`), advance `self.last_accepted_anchor` (`1740`), and return `Ok(())`.
3. **Fail-closed fencing on post-WAL anchor write failure (`file_sink_native.mbt:1717-1727`):** If `native_atomic_write` returns any error after `wal.v3` `fdatasync` succeeded, `persist_wal_record` sets `self.fenced_reason = Some("anchor_commit_failed_after_wal_append")`, calls `invalidate_cache_and_close_wal()`, leaves `last_accepted_anchor` untouched, and returns `Err(CustodyError::sink_failure("ambiguous_anchor_commit_failed_after_wal_append:..."))`. In `EcdsaCustodySigner` (`libs/crypto_ecdsa/sign.mbt:1100-1160, 3763-3780, 3810-3820`), `handle_flush_failure` treats `ambiguous_*` and `fs.is_fenced()` as permanently fenced: nonce derivation is blocked on Phase 1 failure, signature bytes are withheld on Phase 2 failure, and subsequent operations return `UnresolvedProviderOutcome`.
4. **Hardened `FileJournalSink::close()` (`file_sink_native.mbt:1279-1378`):** Replaced silent error discard on `close()` with `external_anchor_matches_tip` and stat-cache verification, setting `fenced_reason` (`close_anchor_stat_mismatch`, `close_anchor_verification_failed`, `close_anchor_sync_failed`, `close_anchor_mismatch`, `close_anchor_state_missing`) if external tampering occurred while the sink was open.

**Native Test Coverage (`libs/crypto_custody/file_sink_native_wbtest.mbt`, `L0`):**
- `1645-1790`: Verifies immediate `.anchor` persistence prior to `close()`, simulates `SIGKILL` (`wb_simulate_unclean_stop`, `1628-1638`) + journal-only rollback after both `Pending` reservation and `Resolved` commit (both rejected with `StaleTicket("journal_rollback_detected_against_external_anchor")`), and verifies external anchor rollback before `close()` fences with `close_anchor_stat_mismatch`.
- `1797-1962`: Injects `custody_fs_test_set_fail_anchor_write(1)` during both reservation and resolution `persist_wal_record` calls, verifying signature withholding, `anchor_commit_failed_after_wal_append` fencing, blocked follow-up writes, and cold recovery promoting the durable `Pending` WAL entry to `Unresolved("crash_recovered_pending")` while healing `.anchor` forward.

### 2.2 `R1-M1` — Verified `ftruncate + fdatasync + fstat` Rollback & Mandatory `-2` Fencing

**Pre-fix behavior (before `f7922a5`):** On partial `pwrite` or pre-sync failure in `custody_fs_wal_append`, the C stub discarded `ftruncate`'s return code with `(void)_tr`, omitted rollback `fdatasync` and `fstat` size verification, and always returned `-1`, permitting subsequent appends directly onto a torn tail.

**Verified Fix (`libs/crypto_custody/custody_fs_stub.c:927-1056`, `file_sink_native.mbt:1659-1694`):**

| C Return Code | Exact Condition in `wal_rollback_or_fence` / `custody_fs_wal_append` | Caller Action in `persist_wal_record` |
| :---: | :--- | :--- |
| `0` | Full `pwrite` loop completed, `fdatasync(wal_fd) == 0`, and `fill_fstat_fp(wal_fd, out_wal_stat) == 0` (`custody_fs_stub.c:1014-1055`). | Proceed immediately to atomic `.anchor` commit (`file_sink_native.mbt:1696-1742`). |
| `-1` | Definite pre-commit failure **only** if: (a) `bytes_written == 0` and `fstat(wal_fd)` confirms `S_ISREG` & `st_size == old_size`, **or** (b) EINTR-safe `ftruncate(wal_fd, old_size) == 0` -> `fdatasync(wal_fd) == 0` -> `fstat(wal_fd)` confirms `S_ISREG` & `st_size == old_size` (`custody_fs_stub.c:932-970`). | If `created_wal_now`, close & `ffi_custody_wal_unlink` (fencing with `wal_rollback_unlink_failed` if unlink fails, `file_sink_native.mbt:1660-1675`); otherwise refresh cache, keep sink unfenced, return definite pre-commit failure (`1676-1685`). |
| `-2` | Any failure of `ftruncate`, rollback `fdatasync`, rollback `fstat` size verification (`custody_fs_stub.c:940-969`), live `fdatasync(wal_fd) != 0` (`1045-1047`), or post-sync `fill_fstat_fp` (`1052-1054`). | **Mandatory permanent fence:** `self.fenced_reason = Some("wal_fdatasync_ambiguous_failure")`, `invalidate_cache_and_close_wal()`, return `ambiguous_wal_sync_failure` (`file_sink_native.mbt:1686-1694`). |

Real `fdatasync(wal_fd) != 0` (`custody_fs_stub.c:1045-1047`) returns `-2` immediately without attempting `ftruncate`, respecting Linux `errseq_t` writeback failure semantics where dirty pages may have partially hit media or been discarded by the page cache. `custody_fs_wal_append` also guards the file-size ceiling against integer overflow (`st.st_size > (off_t)CUSTODY_FS_MAX_FILE - (off_t)data_len`, `custody_fs_stub.c:1004`).

**Native Test Coverage (`libs/crypto_custody/file_sink_native_wbtest.mbt:1970-2317`, `L0`):** Exercises five `R1-M1` scenarios via `custody_fs_test_set_fail_wal_short_write`, `*_rollback_ftruncate`, `*_rollback_fdatasync`, and `*_rollback_verify`:
1. Short write + clean rollback (`-1`): WAL restored to exact `old_size`, sink stays unfenced, subsequent appends and cold replay stay consistent (`1979-2060`).
2. Short write + `ftruncate` failure (`-2`): sink permanently fenced, subsequent writes blocked, partial bytes remain so cold reopen fails closed with `InvalidEncoding` (`2064-2156`).
3. Short write + rollback `fdatasync` failure (`-2`): sink permanently fenced, subsequent writes blocked, cold restart replays exact pre-fault committed state (`2161-2246`).
4. Pre-sync fault after full `pwrite` + rollback `fdatasync` failure (`-2`): fenced + consistent cold replay (`2250-2280`).
5. Short write + rollback `fstat` verification failure (`-2`): fenced + consistent cold replay (`2283-2316`).

**Static Regression Gate (`WD-ERR-001`):** `libs/warden/checks.mbt:5538-5619, 5875-6063` (specifically the `custody_fs_stub.c` check at `5926-5974`) scans `libs/crypto_custody/custody_fs_stub.c` on every Warden tick/gate and raises a `HIGH` defect on any `(void)_tr`, `(void)ftruncate(`, assigned-then-void-cast `ftruncate`, or bare unchecked `ftruncate(...)` call (unit-tested in `libs/warden/wbtest.mbt:1591-1755`).

### 2.3 Threat-Model Boundary (`ExternalRollbackAnchor` Storage Isolation & Unkeyed Checksum)

1. **Rollback isolation requirement:** `ExternalRollbackAnchor` detects rollback, truncation, or complete-frame suffix loss of `journal.v3`/`wal.v3` **only** when `.anchor` is stored where the adversary cannot restore or rewrite it. With the default constructor `FileJournalSink::open(dir_path)` (`file_sink_native.mbt:916-923`), `.anchor` is placed at `<dir_path>/journal.v3.anchor` in the same directory as `journal.v3` and `wal.v3`; a whole-directory or whole-volume snapshot restore rolls `.anchor` back together with the journal and is **not detected**. Cross-snapshot rollback protection requires `FileJournalSink::open_with_anchor_path(dir_path, anchor_file_path)` (`file_sink_native.mbt:928-960`) placing `.anchor` on a separate rollback-isolated volume or authority.
2. **Unkeyed anchor checksum:** `compute_external_anchor_checksum` (`file_sink_native.mbt:270-294`) computes an **unkeyed** domain-separated `SHA-256("selune:custody:external-anchor:v1:" || body)`. It detects accidental corruption or torn `.anchor` files, not an active adversary who holds write access to `.anchor` and can recompute a matching checksum for a rolled-back state.

---

## 3. Adversarial Quint Model (`spec/CustodyWalAnchor.qnt`, `L1` Model Scope)

`spec/CustodyWalAnchor.qnt` (`442` lines) models the two-file (`wal.v3` + `.anchor`) POSIX glue (`libs/crypto_custody/file_sink_native.mbt` + `custody_fs_stub.c`) — commit ordering, short-write truncate verification, post-WAL anchor write failure, `SIGKILL`, and journal-only offline rollback — against both the hardened mode and two buggy negative controls.

### 3.1 State Variables, Actions & Invariants

**Parameterized Core Module:** `CustodyWalAnchorCore(INIT_MODE: WalMode)` (`spec/CustodyWalAnchor.qnt:49-353`) with `MAX_TIP = 6` (`line 54`) and `WalMode = FixedImmediateAnchor | BuggyLaggingAnchor | BuggyUnverifiedTruncate` (`lines 26-29`).

| Category | Exact Identifiers (`spec/CustodyWalAnchor.qnt`) | Lines | Semantics |
| :--- | :--- | :---: | :--- |
| **State Variables (13)** | `wal_tip`, `disk_anchor`, `acknowledged_tip`, `wal_torn`, `fenced`, `mode`, `crashed`, `pending_reservation`, `reopened_tip`, `reopen_status`, `silent_rollback_observed`, `accepted_append_after_torn`, `last_action` | `61-80` | Tracks durable WAL tip, external `.anchor` tip, caller-acknowledged tip, torn-tail bit, live sink fence, process crash/reopen status, reservation parity, and monotonic violation latches. |
| **Pure Helpers (4)** | `canLiveWrite`, `anchorAfterCommit`, `fenceAfterTruncateFail`, `canStartupAccept` | `86-96` | Encodes mode differences: `BuggyLaggingAnchor` keeps `curAnchor` instead of `newTip` (`89-90`); `BuggyUnverifiedTruncate` keeps `curFenced` instead of `true` (`92-93`); startup requires `not(isTorn) and tip >= anchor` (`95-96`). |
| **Actions (8)** | `AppendWalReservation`, `AppendWalResolution`, `PartialWriteAndTruncateOk`, `PartialWriteAndTruncateFail`, `AnchorWriteFail`, `CrashSigkill`, `JournalOnlyRollback(target_tip)`, `ReopenStartup` | `125-310` | Models two-phase WAL commit, clean `-1` rollback, ambiguous `-2` truncate failure, post-WAL `.anchor` failure, abrupt `SIGKILL`, nondeterministic offline prefix rollback `0..(wal_tip - 1)`, and fail-closed startup verification. |
| **Safety Invariants (4)** | `NoSilentRollback` (`not(crashed) implies wal_tip >= acknowledged_tip` and `not(silent_rollback_observed)`), `NoTornAppendAfterFault` (`wal_torn implies fenced` and `not(accepted_append_after_torn)`), `AnchorDominatesAck` (`disk_anchor >= acknowledged_tip`), `SafetyInv` (conjunction + bounds) | `318-341` | Formalizes `R1-H1` anti-rollback dominance and `R1-M1` torn-tail fencing across sampled interleavings up to `MAX_TIP = 6` (`L1` bounded model exploration). |
| **Reachability Witnesses (6)** | `WitCommitPair`, `WitTruncateOk`, `WitTruncateFailFenced`, `WitAnchorWriteFailFenced`, `WitRollbackRejected`, `WitCleanReopenAfterCrash` | `347-352` | Six witness predicates confirming that the named normal commit, fault, fence, rollback-rejection, and reopen states are reachable in sampled runs (non-vacuity of those 6 predicates, not exhaustive transition coverage). |

### 3.2 Local Simulation Results & Negative-Control Refutations

Executed locally with Quint `0.35.0` (Rust backend; `L1` model-scope, no committed receipt in repository — see Finding `C06-F6`):

| Module / Mode | Check | Outcome | Exact Step Witness / Metrics |
| :--- | :--- | :--- | :--- |
| `CustodyWalAnchorSafe` (`FixedImmediateAnchor`, `lines 358-402`) | `quint test` (`3` deterministic runs: `rollbackRejectedTest`, `truncateOkThenFailFencedTest`, `anchorWriteFailRecoveryTest`) | **3/3 PASS** (`54 ms`) | Checks rollback rejection (`disk_anchor=2, ack=2 -> ReopenRejected`), truncate-ok usability + truncate-fail fencing/reopen rejection, and `AnchorWriteFail` fencing + clean reopen at `wal_tip=2 >= ack=1`. |
| `CustodyWalAnchorSafe` | `quint run --invariant=SafetyInv --max-samples=2000 --max-steps=25 --seed=67` | **0 violations** | `2,000 × 25` randomly sampled traces up to `MAX_TIP = 6` (`199 ms`). |
| `CustodyWalAnchorSafe` | Reachability (`--invariant="not(Wit*)"` for all 6 witnesses) | **6/6 REACHABLE** | All 6 `not(Wit*)` negated invariants violated in `1–3` samples (`20–26 ms` each), confirming non-vacuity of the 6 named predicates. |
| `CustodyWalAnchorBuggyLag` (`BuggyLaggingAnchor`, `lines 407-425`) | `quint test` (`sf01SilentRollback4StepTest`) + `quint run` | **1/1 PASS** (test) / **REFUTED** (`1` & `4` steps) | **1-step refutation** of `AnchorDominatesAck`: `Init` -> `AppendWalReservation` (`acknowledged_tip = 1`, `disk_anchor = 0`). **4-step refutation** of `NoSilentRollback` (`R1-H1` journal-only prefix rollback): `Init` -> `AppendWalReservation` -> `CrashSigkill` -> `JournalOnlyRollback(0)` -> `ReopenStartup` yields `reopen_status = ReopenAccepted`, `reopened_tip = 0 < acknowledged_tip = 1`, `silent_rollback_observed = true`. |
| `CustodyWalAnchorBuggyTruncate` (`BuggyUnverifiedTruncate`, `lines 430-442`) | `quint test` (`unverifiedTruncate2StepTest`) + `quint run` | **1/1 PASS** (test) / **REFUTED** (`1` & `2` steps) | **1-step refutation** of `NoTornAppendAfterFault`: `Init` -> `PartialWriteAndTruncateFail` leaves `wal_torn = true, fenced = false` (violating `wal_torn implies fenced`). **2-step escalation**: `PartialWriteAndTruncateFail` -> `AppendWalReservation` appends over the torn WAL (`accepted_append_after_torn = true`). |

### 3.3 Scope & Evidence Boundaries of `spec/CustodyWalAnchor.qnt`

1. **Sampled bounded exploration (`L1`):** `quint run --max-samples=2000 --max-steps=25 --seed=67` performs randomized bounded trace exploration up to `MAX_TIP = 6`, not an exhaustive state-space proof and not a code-level proof over MoonBit or C11. Passing all 6 reachability witnesses confirms non-vacuity of those 6 predicates, not complete coverage of all reachable paths or implementation branches.
2. **Model abstractions (`spec/CustodyWalAnchor.qnt:16-23, 274-293`):** The model abstracts away byte-level `HMAC-SHA256`/`SHA-256` framing, `flock`/PID fork inheritance, WAL compaction/superseded-WAL unlink (`C06-F1`), and `restore_from_sink`'s post-recovery anchor heal (`disk_anchor' = wal_tip` after `AnchorWriteFail`).
3. **Threat-model boundary (mirrors §2.3):** `JournalOnlyRollback` models rollback of `wal.v3` while `.anchor` remains intact. Whole-directory/whole-volume restores (rolling `.anchor` back alongside `journal.v3` and `wal.v3`, which is possible under the default path `<dir>/journal.v3.anchor`) and adversaries with write access to the unkeyed `.anchor` file are outside the model.
4. **MARS non-promotion rule (`JasminSf016` remains open):** Model-scope Quint evidence (`L1`) cannot close or promote an implementation-scope MARS obligation. `JasminSf016` (`openspec/changes/selune-jasmin-silverfire/obligations.mars:290-304`, `scope implementation`) remains `status open`.

---

## 4. Durable Custody Observed Latencies & Protocol Sequence (`v0.3.1` Final RC)

### 4.1 Observed Final RC Workload Medians (`c4ebcfd`)

All latency figures below are taken verbatim from the two pinned Final RC receipts executed on commit `c4ebcfd` (`25` timed batches, nearest-rank `p95_us`, cross-engine self-check checksum `1305428567` verified across `9/9` engines):
- **x86-64 (`huginn`, receipt `hardware.host = "hoskinson"`):** Intel Core Ultra 9 290HX Plus (`24 cores, x64`), `openspec/changes/selune-ecdsa/receipts/ecdsa-benchmarks-huginn.json` (SHA-256 `c1b61acf3453c1b3026904ab0eed553cf511f3a31f0ba971966f56465322a442`, `2026-12-02T15:30:32.556Z`, lines `122-170`)
- **ARM64 (`muninn`, receipt `hardware.host = "muninn"`):** 20-core ARM64 (receipt `hardware.cpu_model = "unknown (20 cores, arm64)"`), `openspec/changes/selune-ecdsa/receipts/ecdsa-benchmarks.json` (SHA-256 `6d5dc6ce21f252b4b6ed86509d59584f07902ebc85304ca4926d07a91a8f522c`, `2026-12-02T15:28:28.200Z`, lines `126-174`)

> **Storage-Directory Provenance Notice:** `bench_journal_base_dir()` (`examples/oracles/ecdsa/bench/mbt/native_runner/main.mbt:182-188`) selects the host's configured scratch mount when present and otherwise falls back to the temporary directory. The committed benchmark JSON receipts do **not** record the backing filesystem type or storage device, and do **not** instrument individual internal stages. Where that directory resides on RAM-backed `tmpfs`, POSIX `fsync`/`fdatasync` calls do not reach a physical block device; physical NVMe/SSD media flush latency is unmeasured in `v0.3.1` (`Finding C06-F4`).

| Host & Curve | Guarded CT Sign (`sign_ct`) | Durable Custody Sign (`sign_ct_custody_durable`) | Aggregate Workload Difference (`durable - sign_ct`) | Durable `p95` | Observed Workload Rate (`ops_per_sec`) |
| :--- | ---: | ---: | ---: | ---: | ---: |
| x86-64 `secp256k1` (`huginn`) | `12.99 µs` (`12.993`) | `71.99 µs` (`71.990`) | `+59.00 µs` (`58.997`) | `72.28 µs` | `13,891 ops/s` |
| x86-64 `P-256` (`huginn`) | `15.73 µs` (`15.729`) | `89.40 µs` (`89.403`) | `+73.67 µs` (`73.674`) | `89.82 µs` | `11,185 ops/s` |
| ARM64 `secp256k1` (`muninn`) | `19.24 µs` (`19.239`) | `103.81 µs` (`103.811`) | `+84.57 µs` (`84.572`) | `105.21 µs` | `9,633 ops/s` |
| ARM64 `P-256` (`muninn`) | `21.54 µs` (`21.536`) | `121.30 µs` (`121.301`) | `+99.76 µs` (`99.765`) | `122.11 µs` | `8,244 ops/s` |

`sign_ct` and `sign_ct_custody_durable` are measured as independent workloads. Their differences (`+59.00`, `+73.67`, `+84.57`, and `+99.76 µs`) are **aggregate workload differences** covering Phase 1 reservation + WAL/anchor persistence, `CRYPTO-Q4` stored-`Q` self-verification, Phase 2 resolution + WAL/anchor persistence, and in-memory journal cloning and lookup. No per-stage breakdown (Q4 self-verify vs. WAL framing vs. POSIX sync barriers vs. in-memory clones) is isolated by the `v0.3.1` receipts. For paired head-to-head comparisons against external libraries (including bolded reference signing wins), see [Performance Pipeline](../pipelines/12-performance-pipeline.md).

### 4.2 Reserve, Verify, Terminal Commit & Response Sequence

```mermaid
sequenceDiagram
    participant Caller
    participant Signer as EcdsaCustodySigner
    participant Sink as FileJournalSink
    participant Vault as Guarded C11 Vault

    Caller->>Signer: sign_prehashed(handle, profile, digest, cap)
    Note over Signer: Phase 1: nonce dedup + record_pending
    Signer->>Sink: persist_wal_record(Pending)
    Sink->>Sink: pwrite + fdatasync(wal_fd)
    Sink->>Sink: atomic .anchor (tmp -> fsync -> rename -> dir fsync)
    alt Phase 1 WAL (-2) or .anchor failure
        Sink-->>Signer: Err(ambiguous_*) [sink fenced]
        Signer-->>Caller: Err(UnresolvedProviderOutcome) [no k derived]
    else Phase 1 durable & read_anchor verified
        Sink-->>Signer: Ok(())
        Signer->>Vault: sign_guarded_*_attempt (RFC 6979 + CT [k]G + SafeGCD)
        Vault-->>Signer: candidate (r, s)
        Note over Signer: CRYPTO-Q4: verify_core_*(stored_q, cloned verify_digest, r, s)
        alt Stored-Q self_verify mismatch
            Signer->>Sink: fence_self_verify_failure (best-effort Unresolved)
            Signer-->>Caller: Err(InvalidProof) [signature withheld, signer fenced]
        else Stored-Q self_verify valid
            Note over Signer: Phase 2: DER/P1363 encode + mark_resolved
            Signer->>Sink: persist_wal_record(Resolved)
            Sink->>Sink: pwrite + fdatasync(wal_fd)
            Sink->>Sink: atomic .anchor (tmp -> fsync -> rename -> dir fsync)
            alt Phase 2 WAL (-2) or .anchor failure
                Sink-->>Signer: Err(ambiguous_*) [sink fenced]
                Signer-->>Caller: Err(UnresolvedProviderOutcome) [signature withheld]
            else Phase 2 durable & read_anchor verified
                Sink-->>Signer: Ok(())
                Signer-->>Caller: Ok(EcdsaSignedOutput)
            end
        end
    end
```

Each `EcdsaCustodySigner::sign_prehashed` call (`libs/crypto_ecdsa/sign.mbt:4593-4896`, exercised in `examples/oracles/ecdsa/bench/mbt/native_runner/main.mbt:667-919`) executes four sequential stages:

1. **Phase 1 — Pre-Derivation Reservation & WAL + `.anchor` Commit (`sign.mbt:3690-3786, 4672-4696`):** Durable nonce dedup scan (`journal.is_nonce_reserved`, `O(N)` at `journal.mbt:3483-3501`), full journal snapshot copy (`journal.clone_snapshot()` -> `clone_state()`, `O(N)` at `journal.mbt:2118-2161, 2469`), `record_pending`, `encode_wal_record_fast`, `custody_fs_verify_cache_stat`, `pwrite` + `fdatasync(wal_fd)`, atomic `.anchor` (`open(O_EXCL)` + `write` + `fsync(tmp_fd)` + `close` + `rename` + `fsync_parent_dir`), `refresh_cache_stats`, and `sink.read_anchor()` read-back verification.
2. **Guarded C11 Vault CT Sign Kernel (`sign.mbt:4700-4757 / 4795-4852`):** Single mlocked vault signing attempt (`768 B` `sf_sign_workspace_t`: RFC 6979 DRBG + CT `[k]G` + fixed-step SafeGCD scalar inversion — `10×59` divsteps for x86-64 Jasmin `secp256k1`, `10×62` divsteps for x86-64 Jasmin `P-256`, and `12×62` divsteps on the C11 path `mbcrypto.c:3752` — + low-S normalization).
3. **Mandatory `CRYPTO-Q4` Stored-`Q` Post-Sign `self_verify` (`sign.mbt:4663, 4759-4777 / 4854-4872`):** Verifies `(r, s)` against the stored authenticated `AffinePoint*` `Q` (bound at key import, never recomputed from `d`) and an independent cloned digest (`verify_digest = clone_digest32(digest)`), withholding all signature bytes and fencing (`fence_self_verify_failure`, `sign.mbt:3894-3917`) on mismatch.
4. **Phase 2 — Post-Verify `Resolved` WAL + `.anchor` Commit & Release (`sign.mbt:3790-3825, 3954-4065`):** P1363 + BIP-66 DER encoding, `SHA-256(p1363_bytes)`, second `journal.clone_snapshot()`, `mark_resolved` (reverse linear scan `journal.mbt:3690-3711`), second `wal.v3` `pwrite` + `fdatasync(wal_fd)`, second atomic `.anchor` (`write` + `fsync` + `rename` + `fsync_parent_dir`), second `refresh_cache_stats`, and second `sink.read_anchor()` read-back check before releasing signature bytes.

**Scoped POSIX Sync-Barrier Count (Successful Steady-State Two-Transition WAL Path Only):** On the specified successful steady-state two-transition WAL path (one Phase-1 `Pending` WAL append + `.anchor` commit and one Phase-2 `Resolved` WAL append + `.anchor` commit, with `wal.v3` already created, zero RFC 6979 retries, and no checkpoint/compaction trigger), `FileJournalSink` issues **6 POSIX sync calls** (`2 × fdatasync(wal_fd)` at `custody_fs_stub.c:1045`, `2 × fsync(anchor_tmp_fd)` at `custody_fs_stub.c:369`, and `2 × fsync(anchor_parent_dir)` at `custody_fs_stub.c:386`) and `2` temp-file create/rename cycles. Total syscall counts are not claimed (uninstrumented). Paths outside steady-state WAL append differ: initial `wal.v3` creation adds `fsync_parent_dir(wal_path)` (`custody_fs_stub.c:891`); RFC 6979 retries add extra transitions; checkpoint/compaction, key metadata updates, revocations, or recovery promotion issue full `journal.v3` + `.anchor` atomic writes (and WAL unlink); and failure/rollback paths may execute rollback `fdatasync` (`custody_fs_stub.c:956`) or stop before Phase 2.

---

## 5. Audit Findings Register & Future-Work Pointers

### 5.1 Findings Register (4 Medium, 2 Low)

| ID | Severity | Location | Finding & Impact |
| :--- | :---: | :--- | :--- |
| **`C06-F1`** | **Medium** | `libs/crypto_custody/journal.mbt:2676-2717` vs. `libs/crypto_custody/file_sink_native.mbt:707-733, 815-820` | **Compaction vs. `verify_superseded_wal_strict` Recovery Edge Case (found by static code inspection; not yet reproduced by fault injection):** Auto-compaction (`>= 4 MiB`) or manual `compact()` bounds `chain_history` to `JOURNAL_MAX_CHAIN_HISTORY = 32` (preserving `pinned_checkpoint_anchor` + last 31 entries). If `SIGKILL` occurs after `journal.v3` + `.anchor` rename (`file_sink_native.mbt:2147-2180`) and before `ffi_custody_wal_unlink` (`2186`) when `> 31` WAL records were compacted (the default compaction interval is `256`, while existing test `file_sink_native_wbtest.mbt:1294-1310` exercises fewer than `31` records), `verify_superseded_wal_strict` (`718-728`) requires every intermediate record's `prev_chain_hash` to appear in `journal_ancestors`, returning `false` and wedging cold open fail-closed with `InvalidProof("wal_chain_head_diverges_from_journal")` (`815-820`). Fail-closed (no rollback violation), but an availability risk on crash-during-compaction. |
| **`C06-F2`** | **Medium** | `libs/crypto_custody/journal.mbt:2118-2161, 2219-2229, 2469, 3483-3501`; `libs/crypto_ecdsa/sign.mbt:3745, 3797` | **`O(N)` Memory Clones, Unzeroized `auth_key` Copies & Linear Scans on Hot Path:** `EcdsaCustodySigner` invokes `journal.clone_snapshot()` (calling `clone_state`) twice per sign (`sign.mbt:3745, 3797`), copying all dynamic arrays linearly in `N` and allocating a fresh GC `FixedArray[Byte]` copy of `auth_key` (`journal.mbt:2119-2125`) discarded without zeroization on success. `lookup_request` (`2219-2229`) and `is_nonce_reserved` (`3483-3501`) also perform `O(N)` linear scans on every reservation and resolution. |
| **`C06-F3`** | **Medium** | `libs/crypto_custody/provider.mbt:481-521, 1644-1652` | **`KeyProvider` Bypasses `wal.v3` `O(1)` Path & Auto-Compaction:** `KeyProvider::flush_journal_fail_closed` serializes full V3 text snapshots directly instead of calling `self.journal.flush_to_sink(...)`, forfeiting `O(1)` `wal.v3` appends and automatic `4 MiB` compaction (risking `CUSTODY_FS_MAX_FILE = 16 MiB` exhaustion). In addition, `provider.mbt:1651` unconditionally restores `saved_pre_pending` on pre-dispatch error without checking `is_ambiguous_journal_sink_error(err)` (disk safety remains protected by `FileJournalSink` fencing, but in-memory state diverges from disk). |
| **`C06-F4`** | **Medium** | `examples/oracles/ecdsa/bench/mbt/native_runner/main.mbt:182-188`; `openspec/changes/selune-ecdsa/receipts/ecdsa-benchmarks{,-huginn}.json` | **Unrecorded Storage Medium & Missing Physical-Media Benchmark Track:** `bench_journal_base_dir()` selects the host scratch mount or temporary directory without recording the backing filesystem type or device in the committed benchmark JSON receipts. Where that directory resides on RAM-backed `tmpfs`, `fdatasync`/`fsync` do not exercise physical NVMe/SSD media, leaving real persistent-storage flush latency unmeasured in `v0.3.1`. |
| **`C06-F5`** | **Low** | `libs/crypto_custody/custody_fs_stub.c:345, 378, 884` | **Path-Based Open/Rename/Unlink Instead of `dir_fd`-Anchored `*at` Syscalls:** `custody_fs_atomic_write` and `custody_fs_wal_open` pass full paths to `open`/`rename`/`unlink` rather than using `openat`/`renameat`/`unlinkat` anchored on the lock-pinned `dir_fd` held in `custody_lock_entry_t`. |
| **`C06-F6`** | **Low** | `openspec/changes/selune-jasmin-silverfire/obligations.mars:290-304`; `spec/CustodyWalAnchor.qnt` | **Unpinned Quint Simulation Receipt & Open `JasminSf016` Implementation Row:** `spec/CustodyWalAnchor.qnt` passes locally (`L1` model-scope), but no simulation receipt is pinned in the repository. `JasminSf016` (`scope implementation`) remains `status open` pending implementation-level fault-fixture replay receipts under the `L2` ceiling; pinning a model-scope Quint receipt alone does not close `JasminSf016`. |

### 5.2 Prospective `v0.3.2` Follow-Up Pointers (Unmeasured Proposals; Out of Reference Scope)

Design rationale and release-level roadmap work live outside this Reference chapter; see [Formalism Pipeline & Recommendations](../manual/formalism-pipeline-recommendations.md) and [Performance Pipeline](../pipelines/12-performance-pipeline.md). Candidate `v0.3.2` items tied to the findings above are recorded strictly as prospective pointers with no measured claims:

- **Findings remediation (`C06-F1`–`C06-F5` & test-hook gating):** Retain superseded-WAL ancestor linkage across compaction (`C06-F1`), replace `clone_snapshot` and linear scans with an `O(1)` undo mark and map indices (`C06-F2`), route `KeyProvider` through `flush_to_sink` with ambiguous-error guarding (`C06-F3`), add an opt-in physical-media benchmark directory and record mount/filesystem provenance in receipts (`C06-F4`), convert path-based POSIX operations to `dir_fd`-anchored `*at` syscalls (`C06-F5`), and gate `custody_fs_test_set_fail_*` hooks behind a test-only compile flag in native release builds.
- **Evidence pinning (`C06-F6` / `JasminSf016`):** Pin the `spec/CustodyWalAnchor.qnt` simulation receipt as `L1` model-scope evidence under `JasminSf016`; keep `JasminSf016` (`scope implementation`) `open` until implementation-level fault-fixture replay receipts are pinned under the `L2` ceiling.
- **Unmeasured durability-path proposals (dual-slot anchor, `io_uring`, multi-request group commit):** Any alternating dual-slot `.anchor` design, `io_uring` linked-SQE submission, or multi-request group commit (`WAL_MAX_OPS_PER_RECORD = 32`) is an **unmeasured future proposal** with **no throughput, latency, or syscall-reduction claims** until instrumented on target media. In particular, multi-request group commit has an **explicitly unresolved durability, batch-fencing, and crash-recovery model** that must be specified in `spec/CustodyWalAnchor.qnt` and verified against fault fixtures before any invariant-preservation claim can be made.
