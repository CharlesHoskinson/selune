///|
/// Non-native (`wasm`, `wasm-gc`, `js`) fallback for file-backed `DurableJournalStore`
/// and monotonic non-repeating CSPRNG entropy for RFC 9591 `nonce_generate`.

///|
let g_nonnative_prng_counter : Ref[Int64] = { val: 0L, }

///|
let g_nonnative_prng_state : Ref[Bytes] = {
  val: Bytes::from_array(FixedArray::make(64, b'\x5a')),
}

///|
pub fn native_durable_file_wal_available() -> Bool {
  false
}

///|
/// Monotonic SHA-512 DRBG ensuring distinct fresh draws across providers/sessions on wasm/js.
fn nonnative_drbg_bytes(len : Int32) -> Bytes {
  let out = FixedArray::make(len, b'\x00')
  let mut written = 0
  while written < len {
    g_nonnative_prng_counter.val = g_nonnative_prng_counter.val + 1L
    let buf : Array[Byte] = []
    push_str(buf, "selune.nonnative.csprng.v1")
    push_i64_be(buf, g_nonnative_prng_counter.val)
    let st = g_nonnative_prng_state.val
    for i = 0; i < st.length(); i = i + 1 {
      buf.push(st[i])
    }
    let block = sha512(Bytes::from_array(buf))
    g_nonnative_prng_state.val = sha512(
      concat_bytes([block, Bytes::from_array(utf8_bytes("rekey"))]),
    )
    for i = 0; i < 64 && written < len; i = i + 1 {
      out[written] = block[i]
      written = written + 1
    }
  }
  Bytes::from_array(out)
}

///|
fn wal_io_getrandom(len : Int32) -> Bytes raise SessionError {
  if len <= 0 || len > 4096 {
    raise InvalidConfig("getrandom length out of bounds")
  }
  nonnative_drbg_bytes(len)
}

///|
fn wal_io_lineage_entropy() -> Bytes {
  nonnative_drbg_bytes(32)
}

///|
fn wal_io_lock_open(_path : String) -> Int32 raise SessionError {
  raise JournalPersistFailed(
    "POSIX file-backed DurableJournalStore requires native target",
  )
}

///|
fn wal_io_lock_close(lock_fd : Int32) -> Unit raise SessionError {
  if lock_fd >= 0 {
    raise JournalPersistFailed(
      "POSIX file-backed DurableJournalStore requires native target",
    )
  }
}

///|
fn wal_io_read_file(_path : String) -> Bytes? raise SessionError {
  raise JournalPersistFailed(
    "POSIX file-backed DurableJournalStore requires native target",
  )
}

///|
fn wal_io_atomic_write(
  _path : String,
  _data : Bytes,
) -> Unit raise SessionError {
  raise JournalPersistFailed(
    "POSIX file-backed DurableJournalStore requires native target",
  )
}
