///| Pure MoonBit 1.0 RC1 Proto3 SCIP wire-format encoder, decoder, and structural
/// linter matching official `scip.proto` field numbers and `scip lint` invariants.

///|
#derive(Eq, Debug)
pub struct ScipLintSummary {
  tool_name : String
  tool_version : String
  project_root : String
  documents : Int
  occurrences : Int
  symbols : Int
  definitions : Int
}

///|
priv enum ScipPbVal {
  Varint(Int64)
  LenBytes(Bytes)
}

///|
priv struct ScipPbField {
  field_num : Int
  value : ScipPbVal
}

///|
fn scip_pb_push_varint_u64(buf : Array[Byte], v : UInt64) -> Unit {
  let mut x = v
  while x >= 0x80UL {
    buf.push(((x & 0x7FUL) | 0x80UL).to_byte())
    x = x >> 7
  }
  buf.push((x & 0x7FUL).to_byte())
}

///|
fn scip_pb_push_varint_i32(buf : Array[Byte], v : Int) -> Unit {
  scip_pb_push_varint_u64(buf, v.to_int64().reinterpret_as_uint64())
}

///|
fn scip_pb_push_tag(buf : Array[Byte], field_num : Int, wire_type : Int) -> Unit {
  scip_pb_push_varint_u64(buf, ((field_num << 3) | wire_type).to_uint64())
}

///|
fn scip_pb_push_int(buf : Array[Byte], field_num : Int, v : Int) -> Unit {
  if v != 0 {
    scip_pb_push_tag(buf, field_num, 0)
    scip_pb_push_varint_i32(buf, v)
  }
}

///|
fn scip_pb_push_bytes_arr(buf : Array[Byte], field_num : Int, payload : Array[Byte]) -> Unit {
  if payload.length() > 0 {
    scip_pb_push_tag(buf, field_num, 2)
    scip_pb_push_varint_u64(buf, payload.length().to_uint64())
    for b in payload {
      buf.push(b)
    }
  }
}

///|
fn scip_pb_push_str(buf : Array[Byte], field_num : Int, s : String) -> Unit {
  if s.length() > 0 {
    let encoded = @utf8.encode(s)
    scip_pb_push_tag(buf, field_num, 2)
    scip_pb_push_varint_u64(buf, encoded.length().to_uint64())
    for i = 0; i < encoded.length(); i = i + 1 {
      buf.push(encoded[i])
    }
  }
}

///|
fn scip_pb_decode_fields(buf : Bytes) -> Result[Array[ScipPbField], String] {
  let out : Array[ScipPbField] = []
  let n = buf.length()
  let mut i = 0
  while i < n {
    // Read tag varint
    let mut tag : UInt64 = 0UL
    let mut shift = 0
    let mut done = false
    while i < n {
      let b = buf[i].to_uint64()
      i = i + 1
      tag = tag | ((b & 0x7FUL) << shift)
      if (b & 0x80UL) == 0UL {
        done = true
        break
      }
      shift = shift + 7
      if shift >= 64 {
        return Err("proto3 varint tag overflow")
      }
    }
    if !done {
      return Err("proto3 truncated varint tag")
    }
    let field_num = (tag >> 3).to_int()
    let wire_type = (tag & 7UL).to_int()
    if field_num <= 0 {
      return Err("proto3 invalid field number 0")
    }
    match wire_type {
      0 => {
        let mut val : UInt64 = 0UL
        let mut vshift = 0
        let mut vdone = false
        while i < n {
          let b = buf[i].to_uint64()
          i = i + 1
          val = val | ((b & 0x7FUL) << vshift)
          if (b & 0x80UL) == 0UL {
            vdone = true
            break
          }
          vshift = vshift + 7
          if vshift >= 64 {
            return Err("proto3 varint value overflow at field " + field_num.to_string())
          }
        }
        if !vdone {
          return Err("proto3 truncated varint value at field " + field_num.to_string())
        }
        out.push({
          field_num,
          value: Varint(val.reinterpret_as_int64()),
        })
      }
      2 => {
        let mut len_u : UInt64 = 0UL
        let mut lshift = 0
        let mut ldone = false
        while i < n {
          let b = buf[i].to_uint64()
          i = i + 1
          len_u = len_u | ((b & 0x7FUL) << lshift)
          if (b & 0x80UL) == 0UL {
            ldone = true
            break
          }
          lshift = lshift + 7
          if lshift >= 64 {
            return Err("proto3 length varint overflow at field " + field_num.to_string())
          }
        }
        if !ldone {
          return Err("proto3 truncated length varint at field " + field_num.to_string())
        }
        let blen = len_u.to_int()
        if blen < 0 || i + blen > n {
          return Err("proto3 truncated length-delimited field " + field_num.to_string())
        }
        let slice = Bytes::makei(blen, fn(k) { buf[i + k] })
        i = i + blen
        out.push({ field_num, value: LenBytes(slice) })
      }
      1 => {
        if i + 8 > n {
          return Err("proto3 truncated 64-bit field " + field_num.to_string())
        }
        i = i + 8
      }
      5 => {
        if i + 4 > n {
          return Err("proto3 truncated 32-bit field " + field_num.to_string())
        }
        i = i + 4
      }
      _ =>
        return Err(
          "proto3 unsupported wire type " +
          wire_type.to_string() +
          " at field " +
          field_num.to_string(),
        )
    }
  }
  Ok(out)
}

///|
fn scip_pb_decode_packed_ints(buf : Bytes) -> Result[Array[Int], String] {
  let out : Array[Int] = []
  let n = buf.length()
  let mut i = 0
  while i < n {
    let mut val : UInt64 = 0UL
    let mut shift = 0
    let mut done = false
    while i < n {
      let b = buf[i].to_uint64()
      i = i + 1
      val = val | ((b & 0x7FUL) << shift)
      if (b & 0x80UL) == 0UL {
        done = true
        break
      }
      shift = shift + 7
      if shift >= 64 {
        return Err("packed int32 varint overflow")
      }
    }
    if !done {
      return Err("truncated packed int32 varint")
    }
    out.push(val.reinterpret_as_int64().to_int())
  }
  Ok(out)
}

///|
fn scip_split_spaces(s : String) -> Array[String] {
  let parts : Array[String] = []
  let cur = StringBuilder()
  let chars = s.to_array()
  for ch in chars {
    if ch == ' ' {
      parts.push(cur.to_string())
      cur.reset()
    } else {
      cur.write_char(ch)
    }
  }
  parts.push(cur.to_string())
  parts
}

///|
/// Validate official SCIP symbol grammar (`local <id>` or
/// `<scheme> <manager> <package> <version> <descriptors>`).
pub fn is_valid_scip_symbol(sym : String) -> Bool {
  if sym.length() == 0 {
    return false
  }
  if sym.has_prefix("local ") {
    return sym.length() > 6
  }
  let parts = scip_split_spaces(sym)
  if parts.length() < 5 {
    return false
  }
  let scheme = parts[0]
  let manager = parts[1]
  let pkg_name = parts[2]
  let version = parts[3]
  if scheme.length() == 0 ||
    manager.length() == 0 ||
    pkg_name.length() == 0 ||
    version.length() == 0 {
    return false
  }
  let desc_buf = StringBuilder()
  for i = 4; i < parts.length(); i = i + 1 {
    if i > 4 {
      desc_buf.write_char(' ')
    }
    desc_buf.write_string(parts[i])
  }
  let desc = desc_buf.to_string()
  if desc.length() == 0 {
    return false
  }
  desc.has_suffix("/") ||
  desc.has_suffix("#") ||
  desc.has_suffix(".") ||
  desc.has_suffix("().") ||
  desc.has_suffix(":") ||
  desc.has_suffix("!") ||
  desc.has_suffix(")")
}

///|
fn validate_scip_range(r : Array[Int], ctx : String, errs : Array[String]) -> Unit {
  if r.length() == 3 {
    let line = r[0]
    let start_col = r[1]
    let end_col = r[2]
    if line < 0 || start_col < 0 || end_col < start_col {
      errs.push(ctx + ": invalid 3-element single-line range")
    }
  } else if r.length() == 4 {
    let sl = r[0]
    let sc = r[1]
    let el = r[2]
    let ec = r[3]
    if sl < 0 ||
      sc < 0 ||
      el < sl ||
      ec < 0 ||
      (el == sl && ec < sc) {
      errs.push(ctx + ": invalid 4-element multi-line range")
    }
  } else {
    errs.push(
      ctx +
      ": occurrence range must have 3 or 4 integers, got " +
      r.length().to_string(),
    )
  }
}

///|
/// Decode and structurally lint a binary Proto3 `.scip` payload against official
/// `scip.proto` wire framing and `scip lint` invariants.
pub fn lint_scip_protobuf(buf : Bytes) -> Result[ScipLintSummary, Array[String]] {
  let errs : Array[String] = []
  if buf.length() == 0 {
    return Err(["empty SCIP protobuf payload"])
  }
  let top_fields = match scip_pb_decode_fields(buf) {
    Ok(fs) => fs
    Err(e) => return Err([e])
  }
  let mut meta_count = 0
  let mut saw_doc = false
  let mut tool_name = ""
  let mut tool_version = ""
  let mut project_root = ""
  let mut text_enc = 0
  let mut doc_count = 0
  let mut occ_count = 0
  let mut sym_count = 0
  let mut def_count = 0

  for f in top_fields {
    match (f.field_num, f.value) {
      (1, LenBytes(meta_bytes)) => {
        meta_count = meta_count + 1
        if saw_doc {
          errs.push("SCIP Metadata (field 1) must appear before Document entries")
        }
        match scip_pb_decode_fields(meta_bytes) {
          Err(e) => errs.push("Metadata: " + e)
          Ok(mfs) =>
            for mf in mfs {
              match (mf.field_num, mf.value) {
                (1, Varint(v)) =>
                  if v != 0L {
                    errs.push("Metadata.version must be 0 (UnspecifiedProtocolVersion)")
                  }
                (2, LenBytes(ti_bytes)) =>
                  match scip_pb_decode_fields(ti_bytes) {
                    Err(e) => errs.push("Metadata.tool_info: " + e)
                    Ok(tfs) =>
                      for tf in tfs {
                        match (tf.field_num, tf.value) {
                          (1, LenBytes(b)) => tool_name = @utf8.decode_lossy(b)
                          (2, LenBytes(b)) => tool_version = @utf8.decode_lossy(b)
                          _ => ()
                        }
                      }
                  }
                (3, LenBytes(b)) => project_root = @utf8.decode_lossy(b)
                (4, Varint(v)) => text_enc = v.to_int()
                _ => ()
              }
            }
        }
      }
      (2, LenBytes(doc_bytes)) => {
        saw_doc = true
        let doc_idx = doc_count
        doc_count = doc_count + 1
        let doc_ctx = "Document[" + doc_idx.to_string() + "]"
        let mut rel_path = ""
        let mut language = ""
        let mut pos_enc = 0
        let defined_syms : Array[String] = []
        let sym_infos : Map[String, Bool] = Map([])
        match scip_pb_decode_fields(doc_bytes) {
          Err(e) => errs.push(doc_ctx + ": " + e)
          Ok(dfs) =>
            for df in dfs {
              match (df.field_num, df.value) {
                (1, LenBytes(b)) => rel_path = @utf8.decode_lossy(b)
                (4, LenBytes(b)) => language = @utf8.decode_lossy(b)
                (6, Varint(v)) => pos_enc = v.to_int()
                (2, LenBytes(occ_bytes)) => {
                  let occ_ctx = doc_ctx + ".Occurrence[" + occ_count.to_string() + "]"
                  occ_count = occ_count + 1
                  let mut range_vals : Array[Int] = []
                  let mut occ_sym = ""
                  let mut roles = 0
                  match scip_pb_decode_fields(occ_bytes) {
                    Err(e) => errs.push(occ_ctx + ": " + e)
                    Ok(ofs) =>
                      for of in ofs {
                        match (of.field_num, of.value) {
                          (1, LenBytes(rb)) =>
                            match scip_pb_decode_packed_ints(rb) {
                              Ok(arr) => range_vals = arr
                              Err(e) => errs.push(occ_ctx + ".range: " + e)
                            }
                          (1, Varint(v)) => range_vals.push(v.to_int())
                          (2, LenBytes(sb)) => occ_sym = @utf8.decode_lossy(sb)
                          (3, Varint(v)) => roles = v.to_int()
                          _ => ()
                        }
                      }
                  }
                  validate_scip_range(range_vals, occ_ctx, errs)
                  if occ_sym.length() > 0 && !is_valid_scip_symbol(occ_sym) {
                    errs.push(occ_ctx + ": invalid SCIP symbol '" + occ_sym + "'")
                  }
                  if (roles & 1) != 0 {
                    def_count = def_count + 1
                    if occ_sym.length() == 0 {
                      errs.push(occ_ctx + ": definition occurrence has empty symbol")
                    } else if !occ_sym.has_prefix("local ") {
                      defined_syms.push(occ_sym)
                    }
                  }
                }
                (3, LenBytes(sym_bytes)) => {
                  let sym_ctx = doc_ctx + ".SymbolInformation[" + sym_count.to_string() + "]"
                  sym_count = sym_count + 1
                  let mut sym_id = ""
                  match scip_pb_decode_fields(sym_bytes) {
                    Err(e) => errs.push(sym_ctx + ": " + e)
                    Ok(sfs) =>
                      for sf in sfs {
                        match (sf.field_num, sf.value) {
                          (1, LenBytes(sb)) => sym_id = @utf8.decode_lossy(sb)
                          _ => ()
                        }
                      }
                  }
                  if !is_valid_scip_symbol(sym_id) {
                    errs.push(sym_ctx + ": invalid SCIP symbol '" + sym_id + "'")
                  } else if sym_infos.contains(sym_id) {
                    errs.push(sym_ctx + ": duplicate SymbolInformation for '" + sym_id + "'")
                  } else {
                    sym_infos[sym_id] = true
                  }
                }
                _ => ()
              }
            }
        }
        if rel_path.length() == 0 {
          errs.push(doc_ctx + ": missing relative_path")
        } else if rel_path.has_prefix("/") || rel_path.contains("..") {
          errs.push(doc_ctx + ": relative_path must be relative without '..': " + rel_path)
        }
        if language.length() == 0 {
          errs.push(doc_ctx + ": missing language")
        }
        if pos_enc < 0 || pos_enc > 3 {
          errs.push(doc_ctx + ": invalid position_encoding " + pos_enc.to_string())
        }
        for dsym in defined_syms {
          if !sym_infos.contains(dsym) {
            errs.push(
              doc_ctx +
              ": definition occurrence missing SymbolInformation for '" +
              dsym +
              "'",
            )
          }
        }
      }
      _ => ()
    }
  }

  if meta_count != 1 {
    errs.push("SCIP Index must contain exactly 1 Metadata message, found " + meta_count.to_string())
  }
  if tool_name.length() == 0 {
    errs.push("Metadata.tool_info.name must be non-empty")
  }
  if tool_version.length() == 0 {
    errs.push("Metadata.tool_info.version must be non-empty")
  }
  if !project_root.has_prefix("file://") {
    errs.push("Metadata.project_root must be a file:// URI, got '" + project_root + "'")
  }
  if text_enc != 1 && text_enc != 2 {
    errs.push("Metadata.text_document_encoding must be UTF8(1) or UTF16(2)")
  }
  if errs.length() > 0 {
    Err(errs)
  } else {
    Ok({
      tool_name,
      tool_version,
      project_root,
      documents: doc_count,
      occurrences: occ_count,
      symbols: sym_count,
      definitions: def_count,
    })
  }
}

///|
/// Build a deterministic valid Proto3 `.scip` binary matching `libs/export/scip.mbt`
/// and official `scip.proto` for round-trip verification and optional `scip lint` execution.
pub fn build_sample_scip_protobuf() -> Bytes {
  let out : Array[Byte] = []

  // Field 1: Metadata
  let ti_buf : Array[Byte] = []
  scip_pb_push_str(ti_buf, 1, "selune-moonbit")
  scip_pb_push_str(ti_buf, 2, "1.0.0-rc1")
  scip_pb_push_str(ti_buf, 3, "export-scip")
  let meta_buf : Array[Byte] = []
  scip_pb_push_int(meta_buf, 1, 0)
  scip_pb_push_bytes_arr(meta_buf, 2, ti_buf)
  scip_pb_push_str(meta_buf, 3, "file:///workspace/selune")
  scip_pb_push_int(meta_buf, 4, 1) // UTF8
  scip_pb_push_bytes_arr(out, 1, meta_buf)

  // Field 2: Document
  let sym_str = "scip-moonbit moonbit hoskinson/selune 0.1.0 packages/auth/verify()."
  let doc_buf : Array[Byte] = []
  scip_pb_push_str(doc_buf, 1, "packages/auth/verify.mbt")

  // Definition occurrence
  let occ1 : Array[Byte] = []
  let r1 : Array[Byte] = []
  scip_pb_push_varint_i32(r1, 4)
  scip_pb_push_varint_i32(r1, 7)
  scip_pb_push_varint_i32(r1, 13)
  scip_pb_push_bytes_arr(occ1, 1, r1)
  scip_pb_push_str(occ1, 2, sym_str)
  scip_pb_push_int(occ1, 3, 1) // Definition role
  scip_pb_push_bytes_arr(doc_buf, 2, occ1)

  // Reference occurrence
  let occ2 : Array[Byte] = []
  let r2 : Array[Byte] = []
  scip_pb_push_varint_i32(r2, 12)
  scip_pb_push_varint_i32(r2, 10)
  scip_pb_push_varint_i32(r2, 16)
  scip_pb_push_bytes_arr(occ2, 1, r2)
  scip_pb_push_str(occ2, 2, sym_str)
  scip_pb_push_int(occ2, 3, 8) // ReadAccess role
  scip_pb_push_bytes_arr(doc_buf, 2, occ2)

  // SymbolInformation
  let sym_buf : Array[Byte] = []
  scip_pb_push_str(sym_buf, 1, sym_str)
  scip_pb_push_str(sym_buf, 3, "Verify caller credentials.")
  scip_pb_push_int(sym_buf, 5, 17) // Function
  scip_pb_push_str(sym_buf, 6, "verify")
  let sig_buf : Array[Byte] = []
  scip_pb_push_str(sig_buf, 4, "moonbit")
  scip_pb_push_str(sig_buf, 5, "pub fn verify(tok : String) -> Bool")
  scip_pb_push_bytes_arr(sym_buf, 7, sig_buf)
  scip_pb_push_bytes_arr(doc_buf, 3, sym_buf)

  scip_pb_push_str(doc_buf, 4, "moonbit")
  scip_pb_push_int(doc_buf, 6, 1) // UTF8CodeUnitOffsetFromLineStart
  scip_pb_push_bytes_arr(out, 2, doc_buf)

  Bytes::from_array(out[:])
}
