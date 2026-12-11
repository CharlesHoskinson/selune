///|
/// Closed request-plan IndexedDB v3 chunk fallback store (`SC3-A-013`, `SWB3-044`, `SWB3-045`).
/// Provides separate schema/probe transactions, atomic read-compare-put via
/// `IndexedDbPort::run_tx` (`TxStep::ThenStep`), fresh-tx readback verification,
/// and >= 1,024-chunk authority retention without touching existing `idb` code.

///|
pub const CHUNK_V3_DB_NAME : String = "selunecraft-v3-chunks-idb"

///|
pub const CHUNK_V3_SCHEMA_VERSION : Int = 1

///|
pub const CHUNK_V3_STORE_NAME : String = "world_chunks_v3"

///|
pub const CHUNK_V3_PROBE_STORE_NAME : String = "world_probe_v3"

///|
pub const CHUNK_V3_RECORD_MAGIC : UInt = 0x53433349U // "SC3I"

///|
pub const CHUNK_V3_RECORD_VERSION : UInt = 1U

///|
pub const CHUNK_V3_HEADER_BYTES : Int = 28 // magic(4) + ver(4) + cx(4) + cz(4) + rev(8) + len(4)

///|
pub const CHUNK_V3_MIN_RETENTION : Int = 1024

///|
#derive(Eq, Debug)
pub(all) struct ChunkV3Record {
  world_id : String
  cx : Int
  cz : Int
  revision : UInt64
  sha256 : String
  payload : Bytes
}

///|
#derive(Eq, Debug)
pub(all) enum ChunkV3WriteOutcome {
  ChunkV3Durable(revision~ : UInt64, unchanged~ : Bool)
  ChunkV3RejectedStale(durable_revision~ : UInt64)
  ChunkV3RejectedConflict(durable_revision~ : UInt64)
  ChunkV3Failed(IdbError)
}

///|
/// Declarative IndexedDB schema for v3 chunk fallback (`SC3-A-013`).
/// Separates `world_probe_v3` from `world_chunks_v3` so probing never contends with chunk writes.
pub fn chunk_v3_schema(db_name? : String = CHUNK_V3_DB_NAME) -> IdbSchema {
  {
    db_name,
    version: CHUNK_V3_SCHEMA_VERSION,
    stores: [
      { name: CHUNK_V3_STORE_NAME, key_path: None, indexes: [] },
      { name: CHUNK_V3_PROBE_STORE_NAME, key_path: None, indexes: [] },
    ],
    migrations: [
      {
        from_version: 0,
        to_version: CHUNK_V3_SCHEMA_VERSION,
        ops: [
          CreateStore({
            name: CHUNK_V3_STORE_NAME,
            key_path: None,
            indexes: [],
          }),
          CreateStore({
            name: CHUNK_V3_PROBE_STORE_NAME,
            key_path: None,
            indexes: [],
          }),
        ],
      },
    ],
  }
}

///|
/// Canonical IndexedDB key for chunk `(cx, cz)` within `world_id`.
pub fn chunk_v3_record_key(world_id : String, cx : Int, cz : Int) -> IdbKey {
  StringKey(world_id + ":" + cx.to_string() + ":" + cz.to_string())
}

///|
fn chunk_v3_write_u32_le(buf : FixedArray[Byte], off : Int, v : UInt) -> Unit {
  buf[off] = (v & 0xFFU).to_byte()
  buf[off + 1] = ((v >> 8) & 0xFFU).to_byte()
  buf[off + 2] = ((v >> 16) & 0xFFU).to_byte()
  buf[off + 3] = ((v >> 24) & 0xFFU).to_byte()
}

///|
fn chunk_v3_write_i32_le(buf : FixedArray[Byte], off : Int, v : Int) -> Unit {
  chunk_v3_write_u32_le(buf, off, v.reinterpret_as_uint())
}

///|
fn chunk_v3_write_u64_le(buf : FixedArray[Byte], off : Int, v : UInt64) -> Unit {
  let lo = (v & 0xFFFFFFFFUL).to_uint()
  let hi = ((v >> 32) & 0xFFFFFFFFUL).to_uint()
  chunk_v3_write_u32_le(buf, off, lo)
  chunk_v3_write_u32_le(buf, off + 4, hi)
}

///|
fn chunk_v3_read_u32_le(bytes : Bytes, off : Int) -> UInt {
  let b0 = bytes[off].to_uint()
  let b1 = bytes[off + 1].to_uint()
  let b2 = bytes[off + 2].to_uint()
  let b3 = bytes[off + 3].to_uint()
  b0 | (b1 << 8) | (b2 << 16) | (b3 << 24)
}

///|
fn chunk_v3_read_i32_le(bytes : Bytes, off : Int) -> Int {
  chunk_v3_read_u32_le(bytes, off).reinterpret_as_int()
}

///|
fn chunk_v3_read_u64_le(bytes : Bytes, off : Int) -> UInt64 {
  let lo = chunk_v3_read_u32_le(bytes, off).to_uint64()
  let hi = chunk_v3_read_u32_le(bytes, off + 4).to_uint64()
  lo | (hi << 32)
}

///|
fn chunk_v3_bytes_equal(a : Bytes, b : Bytes) -> Bool {
  if a.length() != b.length() {
    return false
  }
  for i = 0; i < a.length(); i = i + 1 {
    if a[i] != b[i] {
      return false
    }
  }
  true
}

///|
/// Encodes a v3 chunk record with binary header + payload + 64-byte ASCII SHA-256 trailer.
pub fn encode_chunk_v3_record(
  cx : Int,
  cz : Int,
  revision : UInt64,
  payload : Bytes,
) -> Bytes {
  let digest = sha256_bytes(payload)
  let digest_bytes = string_to_utf8_bytes(digest)
  let total = CHUNK_V3_HEADER_BYTES + payload.length() + digest_bytes.length()
  let buf : FixedArray[Byte] = FixedArray::make(total, b'\x00')
  chunk_v3_write_u32_le(buf, 0, CHUNK_V3_RECORD_MAGIC)
  chunk_v3_write_u32_le(buf, 4, CHUNK_V3_RECORD_VERSION)
  chunk_v3_write_i32_le(buf, 8, cx)
  chunk_v3_write_i32_le(buf, 12, cz)
  chunk_v3_write_u64_le(buf, 16, revision)
  chunk_v3_write_u32_le(buf, 24, payload.length().reinterpret_as_uint())
  for i = 0; i < payload.length(); i = i + 1 {
    buf[CHUNK_V3_HEADER_BYTES + i] = payload[i]
  }
  let digest_off = CHUNK_V3_HEADER_BYTES + payload.length()
  for i = 0; i < digest_bytes.length(); i = i + 1 {
    buf[digest_off + i] = digest_bytes[i]
  }
  Bytes::from_array(buf)
}

///|
/// Decodes and SHA-256-verifies an encoded v3 chunk record.
pub fn decode_chunk_v3_record(
  world_id : String,
  bytes : Bytes,
  expected_cx? : Int? = None,
  expected_cz? : Int? = None,
) -> Result[ChunkV3Record, IdbError] {
  if bytes.length() < CHUNK_V3_HEADER_BYTES + 64 {
    return Err(TxAborted("chunk_v3 record truncated"))
  }
  if chunk_v3_read_u32_le(bytes, 0) != CHUNK_V3_RECORD_MAGIC {
    return Err(TxAborted("chunk_v3 invalid magic"))
  }
  if chunk_v3_read_u32_le(bytes, 4) != CHUNK_V3_RECORD_VERSION {
    return Err(TxAborted("chunk_v3 unsupported version"))
  }
  let cx = chunk_v3_read_i32_le(bytes, 8)
  let cz = chunk_v3_read_i32_le(bytes, 12)
  let revision = chunk_v3_read_u64_le(bytes, 16)
  let payload_len = chunk_v3_read_u32_le(bytes, 24).reinterpret_as_int()
  if payload_len < 0 || CHUNK_V3_HEADER_BYTES + payload_len + 64 != bytes.length() {
    return Err(TxAborted("chunk_v3 payload length mismatch"))
  }
  match expected_cx {
    Some(ecx) =>
      if ecx != cx {
        return Err(TxAborted("chunk_v3 cx coordinate mismatch"))
      }
    None => ()
  }
  match expected_cz {
    Some(ecz) =>
      if ecz != cz {
        return Err(TxAborted("chunk_v3 cz coordinate mismatch"))
      }
    None => ()
  }
  let payload_arr : FixedArray[Byte] = FixedArray::make(payload_len, b'\x00')
  for i = 0; i < payload_len; i = i + 1 {
    payload_arr[i] = bytes[CHUNK_V3_HEADER_BYTES + i]
  }
  let payload = Bytes::from_array(payload_arr)
  let actual_sha = sha256_bytes(payload)
  let actual_sha_bytes = string_to_utf8_bytes(actual_sha)
  let digest_off = CHUNK_V3_HEADER_BYTES + payload_len
  if actual_sha_bytes.length() != 64 {
    return Err(TxAborted("chunk_v3 sha256 length error"))
  }
  for i = 0; i < 64; i = i + 1 {
    if bytes[digest_off + i] != actual_sha_bytes[i] {
      return Err(TxAborted("chunk_v3 sha256 integrity mismatch"))
    }
  }
  Ok({ world_id, cx, cz, revision, sha256: actual_sha, payload })
}

///|
/// Runs an isolated probe transaction against `world_probe_v3` to confirm IndexedDB
/// writability and readback before committing `IndexedDbAuthority` (`SWB3-044`).
pub fn[P : IndexedDbPort] chunk_v3_probe_writable(
  port : P,
  probe_id : String,
  on_done : (Result[Unit, IdbError]) -> Unit,
) -> @web.AbortHandle {
  let key = StringKey("probe:" + probe_id)
  let value = TextVal("ok:" + probe_id)
  let write_plan = TxPlan::new(
    [CHUNK_V3_PROBE_STORE_NAME],
    ReadWrite,
    [Put(store=CHUNK_V3_PROBE_STORE_NAME, key~, value~)],
    durability=StrictDurability,
  )
  port.run_tx(write_plan, fn(wres) {
    match wres {
      Err(e) => on_done(Err(e))
      Ok(_) => {
        let read_plan = TxPlan::new(
          [CHUNK_V3_PROBE_STORE_NAME],
          ReadOnly,
          [Get(store=CHUNK_V3_PROBE_STORE_NAME, key~)],
        )
        let _ = port.run_tx(read_plan, fn(rres) {
          match rres {
            Err(e) => on_done(Err(e))
            Ok(outcome) =>
              if outcome.results.length() > 0 {
                match outcome.results[0] {
                  ValueResult(Some(v)) if v == value => on_done(Ok(()))
                  _ =>
                    on_done(
                      Err(
                        CommitReadbackFailed(
                          committed_revision=outcome.revision,
                          reason="idb probe readback mismatch",
                        ),
                      ),
                    )
                }
              } else {
                on_done(Err(TxAborted("idb probe readback empty")))
              }
          }
        })
      }
    }
  })
}

///|
/// Reads and SHA-256-verifies chunk `(cx, cz)` from `world_chunks_v3`.
pub fn[P : IndexedDbPort] chunk_v3_read(
  port : P,
  world_id : String,
  cx : Int,
  cz : Int,
  on_done : (Result[ChunkV3Record?, IdbError]) -> Unit,
) -> @web.AbortHandle {
  let key = chunk_v3_record_key(world_id, cx, cz)
  let plan = TxPlan::new(
    [CHUNK_V3_STORE_NAME],
    ReadOnly,
    [Get(store=CHUNK_V3_STORE_NAME, key~)],
  )
  port.run_tx(plan, fn(res) {
    match res {
      Err(e) => on_done(Err(e))
      Ok(outcome) =>
        if outcome.results.length() == 0 {
          on_done(Ok(None))
        } else {
          match outcome.results[0] {
            ValueResult(None) => on_done(Ok(None))
            ValueResult(Some(BytesVal(raw))) =>
              match
                decode_chunk_v3_record(
                  world_id,
                  raw,
                  expected_cx=Some(cx),
                  expected_cz=Some(cz),
                ) {
                Ok(rec) => on_done(Ok(Some(rec)))
                Err(e) => on_done(Err(e))
              }
            _ => on_done(Err(TxAborted("chunk_v3 unexpected value type")))
          }
        }
    }
  })
}

///|
/// Atomic read-compare-put followed by a fresh `ReadOnly` durable readback transaction
/// (`SC3-A-013`, `SWB3-039`, `SWB3-040`, `SWB3-041`).
pub fn[P : IndexedDbPort] chunk_v3_write_atomic(
  port : P,
  world_id : String,
  cx : Int,
  cz : Int,
  revision : UInt64,
  payload : Bytes,
  on_done : (ChunkV3WriteOutcome) -> Unit,
) -> @web.AbortHandle {
  let key = chunk_v3_record_key(world_id, cx, cz)
  let decision : Ref[ChunkV3WriteOutcome?] = { val: None }
  let encoded = encode_chunk_v3_record(cx, cz, revision, payload)
  let step = ThenStep(
    first=Get(store=CHUNK_V3_STORE_NAME, key~),
    next=fn(first_res) {
      match first_res {
        ValueResult(None) =>
          Ok([Put(store=CHUNK_V3_STORE_NAME, key~, value=BytesVal(encoded))])
        ValueResult(Some(BytesVal(existing_raw))) =>
          match
            decode_chunk_v3_record(
              world_id,
              existing_raw,
              expected_cx=Some(cx),
              expected_cz=Some(cz),
            ) {
            Err(e) => Err(e)
            Ok(existing) =>
              if revision < existing.revision {
                decision.val = Some(
                  ChunkV3RejectedStale(durable_revision=existing.revision),
                )
                Ok([])
              } else if revision == existing.revision {
                if chunk_v3_bytes_equal(existing.payload, payload) {
                  decision.val = Some(
                    ChunkV3Durable(revision=existing.revision, unchanged=true),
                  )
                } else {
                  decision.val = Some(
                    ChunkV3RejectedConflict(durable_revision=existing.revision),
                  )
                }
                Ok([])
              } else {
                Ok([
                  Put(store=CHUNK_V3_STORE_NAME, key~, value=BytesVal(encoded)),
                ])
              }
          }
        _ => Err(TxAborted("chunk_v3 unexpected stored value"))
      }
    },
  )
  let plan = TxPlan::new(
    [CHUNK_V3_STORE_NAME],
    ReadWrite,
    [step],
    durability=StrictDurability,
  )
  port.run_tx(plan, fn(res) {
    match res {
      Err(e) => on_done(ChunkV3Failed(e))
      Ok(outcome) =>
        match decision.val {
          Some(early) => on_done(early)
          None => {
            // Fresh ReadOnly transaction to verify durable readback (`SWB3-039`)
            let _ = chunk_v3_read(port, world_id, cx, cz, fn(rres) {
              match rres {
                Err(e) => on_done(ChunkV3Failed(e))
                Ok(Some(rec)) =>
                  if rec.revision > revision {
                    // Another writer committed a strictly higher revision before fresh readback (`Audit P2-21`)
                    on_done(ChunkV3RejectedStale(durable_revision=rec.revision))
                  } else if rec.revision == revision &&
                    chunk_v3_bytes_equal(rec.payload, payload) {
                    on_done(ChunkV3Durable(revision~, unchanged=false))
                  } else {
                    on_done(
                      ChunkV3Failed(
                        CommitReadbackFailed(
                          committed_revision=outcome.revision,
                          reason="chunk_v3 fresh readback mismatch",
                        ),
                      ),
                    )
                  }
                Ok(None) =>
                  on_done(
                    ChunkV3Failed(
                      CommitReadbackFailed(
                        committed_revision=outcome.revision,
                        reason="chunk_v3 missing on fresh readback",
                      ),
                    ),
                  )
              }
            })
          }
        }
    }
  })
}

///|
/// Counts all stored v3 chunks across `world_chunks_v3` (`SC3-A-013`).
pub fn[P : IndexedDbPort] chunk_v3_count_all(
  port : P,
  on_done : (Result[Int, IdbError]) -> Unit,
) -> @web.AbortHandle {
  let plan = TxPlan::new(
    [CHUNK_V3_STORE_NAME],
    ReadOnly,
    [Count(store=CHUNK_V3_STORE_NAME, index=None, range=Unbounded)],
  )
  port.run_tx(plan, fn(res) {
    match res {
      Err(e) => on_done(Err(e))
      Ok(outcome) =>
        if outcome.results.length() > 0 {
          match outcome.results[0] {
            CountResult(n) => on_done(Ok(n))
            _ => on_done(Err(TxAborted("chunk_v3 count unexpected result")))
          }
        } else {
          on_done(Ok(0))
        }
    }
  })
}
