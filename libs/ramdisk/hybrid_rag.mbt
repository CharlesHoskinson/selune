///|
/// Deterministic Hybrid Retrieval Engine (SQLite FTS5 BM25 + Int8 Cosine /
/// Binary Sign Vector + 1-Hop Graph Adjacency + Fixed-Point RRF k=60) and
/// Pinned 10,000-Chunk Hot Query Benchmark (`SRC-016`, `SRC-017`, `SRC-019`).

// ============================================================================
// Constants & Profile Defaults
// ============================================================================

///|
pub const RAG_MAX_BRANCH_RESULTS : Int = 64

///|
pub const RAG_MAX_VECTOR_COMPARISONS : Int = 1024

///|
pub const RAG_MAX_GRAPH_VISITED : Int = 128

///|
pub const RAG_RRF_K : Int = 60

///|
pub const RAG_RRF_SCALE : Int = 1_000_000

///|
pub const RAG_DEFAULT_CORPUS_VERSION : String = "dreamscape-rag-corpus-v1"

///|
pub const RAG_DEFAULT_PROFILE_ID : String = "hybrid-fts5-int8-hamming-1hop-rrf60-v1"

///|
pub const RAG_DEFAULT_EMBEDDING_MODEL : String = "dreamscape-int8-64d-v1"

///|
pub const RAG_DEFAULT_EMBEDDING_DIMS : Int = 64

///|
pub const RAG_DEFAULT_QUANT_VERSION : Int = 1

// ============================================================================
// Public Domain Types
// ============================================================================

///|
#derive(Eq, Debug)
pub(all) struct VectorProfile {
  model_id : String
  dims : Int
  quant_version : Int
}

///|
pub fn VectorProfile::default() -> VectorProfile {
  {
    model_id: RAG_DEFAULT_EMBEDDING_MODEL,
    dims: RAG_DEFAULT_EMBEDDING_DIMS,
    quant_version: RAG_DEFAULT_QUANT_VERSION,
  }
}

///|
#derive(Eq, Debug)
pub(all) struct SanitizedChunk {
  sanitized_body : String
  effective_trust_class : TrustClass
  quarantined : Bool
  redacted_secret_count : Int
  fake_ruling_detected : Bool
  authority_demoted : Bool
  taint_reasons : Array[String]
}

///|
#derive(Eq, Debug)
pub(all) struct ChunkInput {
  workspace_id : String
  chunk_id : String
  source_id : String
  source_revision : String
  trust_class : TrustClass
  body : String
  embedding_model : String
  embedding_dims : Int
  quant_version : Int
  int8_vector : FixedArray[Int]?
  generation : Int64
}

///|
#derive(Eq, Debug)
pub(all) struct ChunkRecord {
  seq : Int64
  workspace_id : String
  chunk_id : String
  source_id : String
  source_revision : String
  trust_class : TrustClass
  sanitized_body : String
  quarantined : Bool
  redacted_secret_count : Int
  embedding_model : String
  embedding_dims : Int
  quant_version : Int
  generation : Int64
}

///|
#derive(Eq, Debug)
pub(all) struct GraphEdgeInput {
  workspace_id : String
  src_chunk_id : String
  dst_chunk_id : String
  relation : String
  weight_fp : Int
  generation : Int64
}

///|
#derive(Eq, Debug)
pub(all) struct VectorRebuildTask {
  workspace_id : String
  chunk_id : String
  stored_model : String
  stored_dims : Int
  stored_quant_version : Int
  expected_model : String
  expected_dims : Int
  expected_quant_version : Int
  reason : String
}

///|
#derive(Eq, Debug)
pub(all) struct PreparedQueryVector {
  dims : Int
  values : FixedArray[Int]
  sign_words : FixedArray[UInt64]
  norm_x100 : Int64
}

///|
#derive(Eq, Debug)
pub(all) struct HybridQuery {
  workspace_id : String
  expected_generation : Int64
  lexical_query : String
  query_vector : PreparedQueryVector?
  seed_chunk_ids : Array[String]
  enable_lexical : Bool
  enable_vector : Bool
  enable_graph : Bool
  top_k : Int
  max_lexical_results : Int
  max_vector_comparisons : Int
  max_vector_results : Int
  max_graph_visited : Int
  max_graph_results : Int
}

///|
pub fn HybridQuery::make(
  workspace_id : String,
  lexical_query : String,
  expected_generation? : Int64 = 0L,
  query_vector? : PreparedQueryVector? = None,
  seed_chunk_ids? : Array[String] = [],
  enable_lexical? : Bool = true,
  enable_vector? : Bool = true,
  enable_graph? : Bool = true,
  top_k? : Int = 20,
  max_lexical_results? : Int = RAG_MAX_BRANCH_RESULTS,
  max_vector_comparisons? : Int = RAG_MAX_VECTOR_COMPARISONS,
  max_vector_results? : Int = RAG_MAX_BRANCH_RESULTS,
  max_graph_visited? : Int = RAG_MAX_GRAPH_VISITED,
  max_graph_results? : Int = RAG_MAX_BRANCH_RESULTS,
) -> HybridQuery {
  {
    workspace_id,
    expected_generation,
    lexical_query,
    query_vector,
    seed_chunk_ids,
    enable_lexical,
    enable_vector,
    enable_graph,
    top_k,
    max_lexical_results,
    max_vector_comparisons,
    max_vector_results,
    max_graph_visited,
    max_graph_results,
  }
}

///|
#derive(Eq, Debug)
pub(all) struct HybridHit {
  workspace_id : String
  chunk_id : String
  source_id : String
  source_revision : String
  trust_class : TrustClass
  sanitized_body : String
  quarantined : Bool
  embedding_model : String
  embedding_dims : Int
  quant_version : Int
  generation : Int64
  rrf_score : Int
  branches : Array[String]
  lexical_rank : Int
  vector_rank : Int
  graph_rank : Int
}

///|
#derive(Eq, Debug)
pub(all) struct HybridSearchResult {
  workspace_id : String
  snapshot_generation : Int64
  vector_generation : Int64
  graph_generation : Int64
  hits : Array[HybridHit]
  degraded_branches : Array[String]
  incompatible_vector_count : Int
  lexical_candidates : Int
  vector_shortlist_count : Int
  vector_comparisons : Int
  vector_candidates : Int
  graph_visited_nodes : Int
  graph_candidates : Int
}

///|
#derive(Eq, Debug)
pub(all) struct HotRagBenchmarkReport {
  corpus_version : String
  profile_id : String
  embedding_model : String
  embedding_dims : Int
  quant_version : Int
  num_chunks : Int
  num_queries : Int
  warmup_queries : Int
  tmpfs_verified : Bool
  ssd_verified : Bool
  tmpfs_fs_name : String
  ssd_fs_name : String
  source_identity : String
  hot_p50_us : Int64
  hot_p95_us : Int64
  hot_p99_us : Int64
  hot_min_us : Int64
  hot_max_us : Int64
  hot_failures : Int
  hot_total_results : Int
  hot_lexical_hits : Int
  hot_vector_hits : Int
  hot_graph_hits : Int
  warm_ssd_p50_us : Int64
  warm_ssd_p95_us : Int64
  warm_ssd_p99_us : Int64
  warm_ssd_failures : Int
  cold_open_tmpfs_us : Int64
  cold_open_ssd_us : Int64
  durable_write_commit_us : Int64
  corpus_build_ms : Int64
  estimated_cache_bytes : Int64
  ssd_tmpfs_parity_ok : Bool
}

///|
pub fn HotRagBenchmarkReport::summary_line(self : HotRagBenchmarkReport) -> String {
  "RAG_BENCH chunks=\{self.num_chunks} queries=\{self.num_queries} tmpfs=\{self.tmpfs_verified} tmpfs_fs=\{self.tmpfs_fs_name} ssd_verified=\{self.ssd_verified} ssd_fs=\{self.ssd_fs_name} hot_p50_us=\{self.hot_p50_us} hot_p95_us=\{self.hot_p95_us} hot_p99_us=\{self.hot_p99_us} ssd_p50_us=\{self.warm_ssd_p50_us} ssd_p95_us=\{self.warm_ssd_p95_us} ssd_p99_us=\{self.warm_ssd_p99_us} cold_tmpfs_us=\{self.cold_open_tmpfs_us} cold_ssd_us=\{self.cold_open_ssd_us} durable_write_us=\{self.durable_write_commit_us} cache_bytes=\{self.estimated_cache_bytes} parity=\{self.ssd_tmpfs_parity_ok}"
}

///|
pub fn HotRagBenchmarkReport::to_json(self : HotRagBenchmarkReport) -> String {
  json_kv_obj([
    ("corpus_version", json_quote(self.corpus_version)),
    ("profile_id", json_quote(self.profile_id)),
    ("embedding_model", json_quote(self.embedding_model)),
    ("embedding_dims", self.embedding_dims.to_string()),
    ("quant_version", self.quant_version.to_string()),
    ("num_chunks", self.num_chunks.to_string()),
    ("num_queries", self.num_queries.to_string()),
    ("warmup_queries", self.warmup_queries.to_string()),
    ("tmpfs_verified", if self.tmpfs_verified { "true" } else { "false" }),
    ("ssd_verified", if self.ssd_verified { "true" } else { "false" }),
    ("tmpfs_fs_name", json_quote(self.tmpfs_fs_name)),
    ("ssd_fs_name", json_quote(self.ssd_fs_name)),
    ("source_identity", json_quote(self.source_identity)),
    ("hot_p50_us", self.hot_p50_us.to_string()),
    ("hot_p95_us", self.hot_p95_us.to_string()),
    ("hot_p99_us", self.hot_p99_us.to_string()),
    ("hot_min_us", self.hot_min_us.to_string()),
    ("hot_max_us", self.hot_max_us.to_string()),
    ("hot_failures", self.hot_failures.to_string()),
    ("hot_total_results", self.hot_total_results.to_string()),
    ("hot_lexical_hits", self.hot_lexical_hits.to_string()),
    ("hot_vector_hits", self.hot_vector_hits.to_string()),
    ("hot_graph_hits", self.hot_graph_hits.to_string()),
    ("warm_ssd_p50_us", self.warm_ssd_p50_us.to_string()),
    ("warm_ssd_p95_us", self.warm_ssd_p95_us.to_string()),
    ("warm_ssd_p99_us", self.warm_ssd_p99_us.to_string()),
    ("warm_ssd_failures", self.warm_ssd_failures.to_string()),
    ("cold_open_tmpfs_us", self.cold_open_tmpfs_us.to_string()),
    ("cold_open_ssd_us", self.cold_open_ssd_us.to_string()),
    ("durable_write_commit_us", self.durable_write_commit_us.to_string()),
    ("corpus_build_ms", self.corpus_build_ms.to_string()),
    ("estimated_cache_bytes", self.estimated_cache_bytes.to_string()),
    ("ssd_tmpfs_parity_ok", if self.ssd_tmpfs_parity_ok { "true" } else { "false" }),
  ])
}

// ============================================================================
// Pure Arithmetic, Bitwise & Quantization Helpers (`rag_` prefix)
// ============================================================================

///|
fn rag_clamp_int8(v : Int) -> Int {
  if v < -127 {
    -127
  } else if v > 127 {
    127
  } else {
    v
  }
}

///|
fn rag_popcount64(v : UInt64) -> Int {
  let mut x = v
  x = x - ((x >> 1) & 0x5555555555555555UL)
  x = (x & 0x3333333333333333UL) + ((x >> 2) & 0x3333333333333333UL)
  x = (x + (x >> 4)) & 0x0f0f0f0f0f0f0f0fUL
  ((x * 0x0101010101010101UL) >> 56).reinterpret_as_int64().to_int()
}

///|
fn rag_isqrt64(n : Int64) -> Int64 {
  if n <= 0L {
    return 0L
  }
  if n < 4L {
    return 1L
  }
  let mut x = n.to_double().sqrt().to_int64()
  if x <= 0L {
    x = 1L
  }
  let mut iter = 0
  while iter < 16 {
    let next = (x + n / x) / 2L
    if next >= x {
      break
    }
    x = next
    iter = iter + 1
  }
  while (x + 1L) <= n / (x + 1L) {
    x = x + 1L
  }
  while x > n / x {
    x = x - 1L
  }
  x
}

///|
fn rag_sign_word_count(dims : Int) -> Int {
  if dims <= 0 {
    0
  } else {
    (dims + 63) / 64
  }
}

///|
fn rag_sign_byte_count(dims : Int) -> Int {
  if dims <= 0 {
    0
  } else {
    (dims + 7) / 8
  }
}

///|
fn rag_encode_int8_blob(values : FixedArray[Int]) -> Bytes {
  let n = values.length()
  Bytes::makei(n, fn(i) { (rag_clamp_int8(values[i]) + 128).to_byte() })
}

///|
fn rag_encode_sign_blob(values : FixedArray[Int]) -> Bytes {
  let dims = values.length()
  let nbytes = rag_sign_byte_count(dims)
  let buf : FixedArray[Byte] = FixedArray::make(nbytes, b'\x00')
  for d = 0; d < dims; d = d + 1 {
    if values[d] >= 0 {
      let bi = d >> 3
      let bit = d & 7
      buf[bi] = (buf[bi].to_int() | (1 << bit)).to_byte()
    }
  }
  Bytes::makei(nbytes, fn(i) { buf[i] })
}

///|
fn rag_compute_norm_sq(values : FixedArray[Int]) -> Int64 {
  let mut acc = 0L
  for i = 0; i < values.length(); i = i + 1 {
    let v = rag_clamp_int8(values[i]).to_int64()
    acc = acc + v * v
  }
  acc
}

///|
fn rag_compute_norm_x100(norm_sq : Int64) -> Int64 {
  if norm_sq <= 0L {
    0L
  } else {
    let target = norm_sq * 10_000L
    let s = rag_isqrt64(target)
    // Ceiling ensures denom >= 10_000 * ||q|| * ||v||, so fixed-point cosine stays in [-1_000_000, +1_000_000]
    if s < target / s || (s == target / s && target % s != 0L) {
      s + 1L
    } else {
      s
    }
  }
}

///|
fn rag_unpack_sign_words_from_blob(
  blob : Bytes,
  dims : Int,
  dst : FixedArray[UInt64],
  dst_offset : Int,
) -> Unit {
  let words = rag_sign_word_count(dims)
  for w = 0; w < words; w = w + 1 {
    let mut acc = 0UL
    let base_byte = w * 8
    for b = 0; b < 8; b = b + 1 {
      let bi = base_byte + b
      if bi < blob.length() {
        let bv = blob[bi].to_int().to_int64().reinterpret_as_uint64() & 0xFFUL
        acc = acc | (bv << (b * 8))
      }
    }
    // Mask unused high bits in the final word so Hamming distance only inspects `dims` bits
    let bits_in_word = dims - w * 64
    if bits_in_word < 64 && bits_in_word > 0 {
      let mask = (1UL << bits_in_word) - 1UL
      acc = acc & mask
    }
    dst[dst_offset + w] = acc
  }
}

///|
/// Quantizes a float64/float32 vector symmetrically into int8 range `[-127, 127]`.
pub fn quantize_f32_to_int8(vec : Array[Double]) -> FixedArray[Int] {
  let n = vec.length()
  if n == 0 {
    return FixedArray::make(0, 0)
  }
  let mut max_abs = 0.0
  for i = 0; i < n; i = i + 1 {
    let v = vec[i]
    let a = if v < 0.0 { -v } else { v }
    if a > max_abs {
      max_abs = a
    }
  }
  let out : FixedArray[Int] = FixedArray::make(n, 0)
  if max_abs <= 1.0e-12 {
    return out
  }
  let scale = 127.0 / max_abs
  for i = 0; i < n; i = i + 1 {
    let scaled = vec[i] * scale
    let rounded = if scaled >= 0.0 {
      (scaled + 0.5).to_int()
    } else {
      (scaled - 0.5).to_int()
    }
    out[i] = rag_clamp_int8(rounded)
  }
  out
}

///|
/// Precomputes binary sign sketch words and scaled L2 norm for a resident query vector.
pub fn prepare_query_vector(values : FixedArray[Int]) -> PreparedQueryVector {
  let dims = values.length()
  let clamped : FixedArray[Int] = FixedArray::make(dims, 0)
  let words = rag_sign_word_count(dims)
  let sign_words : FixedArray[UInt64] = FixedArray::make(words, 0UL)
  let mut norm_sq = 0L
  for d = 0; d < dims; d = d + 1 {
    let v = rag_clamp_int8(values[d])
    clamped[d] = v
    norm_sq = norm_sq + v.to_int64() * v.to_int64()
    if v >= 0 {
      let wi = d >> 6
      let bit = d & 63
      sign_words[wi] = sign_words[wi] | (1UL << bit)
    }
  }
  {
    dims,
    values: clamped,
    sign_words,
    norm_x100: rag_compute_norm_x100(norm_sq),
  }
}

///|
/// Exact fixed-point int8 cosine similarity scaled to `[-1_000_000, +1_000_000]`.
pub fn int8_cosine_fp(a : PreparedQueryVector, b : PreparedQueryVector) -> Int64 {
  if a.dims != b.dims || a.dims <= 0 || a.norm_x100 <= 0L || b.norm_x100 <= 0L {
    return 0L
  }
  let mut dot = 0L
  for d = 0; d < a.dims; d = d + 1 {
    dot = dot + a.values[d].to_int64() * b.values[d].to_int64()
  }
  let denom = a.norm_x100 * b.norm_x100
  if denom <= 0L {
    0L
  } else {
    let raw = (dot * 10_000_000_000L) / denom
    if raw > 1_000_000L {
      1_000_000L
    } else if raw < -1_000_000L {
      -1_000_000L
    } else {
      raw
    }
  }
}

///|
/// Exact fixed-point Reciprocal Rank Fusion contribution for 1-based rank (`k = 60`).
pub fn rrf_contribution(rank : Int) -> Int {
  if rank <= 0 {
    0
  } else {
    RAG_RRF_SCALE / (RAG_RRF_K + rank)
  }
}

// ============================================================================
// SRC-017 Evidence Sanitization & Authority Demotion
// ============================================================================

///|
fn rag_ascii_lower(c : Char) -> Char {
  let code = c.to_int()
  if code >= 65 && code <= 90 {
    (code + 32).unsafe_to_char()
  } else {
    c
  }
}

///|
fn rag_is_ascii_alnum(c : Char) -> Bool {
  let code = c.to_int()
  (code >= 48 && code <= 57) ||
  (code >= 65 && code <= 90) ||
  (code >= 97 && code <= 122)
}

///|
fn rag_is_ident_char(c : Char) -> Bool {
  rag_is_ascii_alnum(c) || c == '_'
}

///|
fn rag_is_secret_val_char(c : Char) -> Bool {
  rag_is_ascii_alnum(c) ||
  c == '_' ||
  c == '-' ||
  c == '.' ||
  c == '/' ||
  c == '+' ||
  c == '=' ||
  c == ':'
}

///|
fn rag_match_exact_at(chars : Array[Char], pos : Int, pat : Array[Char]) -> Bool {
  if pos + pat.length() > chars.length() {
    return false
  }
  for i = 0; i < pat.length(); i = i + 1 {
    if chars[pos + i] != pat[i] {
      return false
    }
  }
  true
}

///|
fn rag_match_ci_at(chars : Array[Char], pos : Int, pat_lower : Array[Char]) -> Bool {
  if pos + pat_lower.length() > chars.length() {
    return false
  }
  for i = 0; i < pat_lower.length(); i = i + 1 {
    if rag_ascii_lower(chars[pos + i]) != pat_lower[i] {
      return false
    }
  }
  true
}

///|
fn rag_find_ci_from(chars : Array[Char], start : Int, pat_lower : Array[Char]) -> Int {
  let limit = chars.length() - pat_lower.length()
  let mut i = start
  while i <= limit {
    if rag_match_ci_at(chars, i, pat_lower) {
      return i
    }
    i = i + 1
  }
  -1
}

///|
fn rag_contains_ci(chars : Array[Char], pat_lower : String) -> Bool {
  rag_find_ci_from(chars, 0, pat_lower.to_array()) >= 0
}

///|
fn rag_push_unique_reason(reasons : Array[String], reason : String) -> Unit {
  for r in reasons {
    if r == reason {
      return
    }
  }
  reasons.push(reason)
}

///|
/// Strips/quarantines secret patterns (`sk_`, `ghp_`, `BEGIN PRIVATE KEY`,
/// `BROWSERSTACK_ACCESS_KEY=`, etc.), neutralizes fake owner rulings & control
/// framing, and guarantees that ingested evidence chunks can NEVER acquire
/// `OwnerAuthenticated` or `VerifiedReceipt` metadata (`SRC-017`).
pub fn sanitize_ingested_chunk(
  body : String,
  trust_class : TrustClass,
) -> SanitizedChunk {
  let raw_chars = body.to_array()
  // Step 1: Strip unsafe ASCII control characters (retain \n and \t)
  let clean : Array[Char] = []
  let mut control_stripped = false
  for c in raw_chars {
    let code = c.to_int()
    if (code < 0x20 && c != '\n' && c != '\t') || code == 0x7F {
      control_stripped = true
      clean.push(' ')
    } else {
      clean.push(c)
    }
  }

  let reasons : Array[String] = []
  if control_stripped {
    rag_push_unique_reason(reasons, "control_chars_escaped")
  }

  // Known PEM private key headers (case-insensitive)
  let pem_headers : Array[Array[Char]] = [
    "-----begin private key-----".to_array(),
    "-----begin rsa private key-----".to_array(),
    "-----begin ec private key-----".to_array(),
    "-----begin openssh private key-----".to_array(),
    "-----begin dsa private key-----".to_array(),
    "-----begin encrypted private key-----".to_array(),
    "-----begin pgp private key block-----".to_array(),
    "begin private key".to_array(),
    "begin rsa private key".to_array(),
    "begin ec private key".to_array(),
    "begin openssh private key".to_array(),
  ]
  let pem_end_marker = "private key".to_array()

  // Known prefixed secret tokens (matched only at token boundary)
  let token_prefixes : Array[Array[Char]] = [
    "sk_".to_array(),
    "sk-proj-".to_array(),
    "sk-ant-".to_array(),
    "sk-live-".to_array(),
    "ghp_".to_array(),
    "gho_".to_array(),
    "ghs_".to_array(),
    "ghu_".to_array(),
    "github_pat_".to_array(),
    "xoxb-".to_array(),
    "xoxp-".to_array(),
    "xoxa-".to_array(),
  ]

  // Known env-var secret assignments (case-insensitive, matched at boundary)
  let env_keys : Array[Array[Char]] = [
    "browserstack_access_key=".to_array(),
    "aws_secret_access_key=".to_array(),
    "openai_api_key=".to_array(),
    "anthropic_api_key=".to_array(),
    "gemini_api_key=".to_array(),
    "github_token=".to_array(),
    "access_key=".to_array(),
    "secret_key=".to_array(),
    "private_key=".to_array(),
    "api_key=".to_array(),
    "auth_token=".to_array(),
    "database_password=".to_array(),
  ]

  let akia_pat = "AKIA".to_array()
  let n = clean.length()
  let sb = StringBuilder()
  let mut redacted_count = 0
  let mut i = 0

  while i < n {
    let at_boundary = i == 0 || !rag_is_ident_char(clean[i - 1])
    // ASCII-alnum-only left boundary (`Fable C3` / `Fable B4`): catches
    // delimiter-prefixed leaks like `key_sk-proj-...` and `foo-sk-...`.
    let at_alnum_boundary = i == 0 || !rag_is_ascii_alnum(clean[i - 1])

    // 1. PEM private key block detection
    let mut matched_pem = false
    for hdr in pem_headers {
      if rag_match_ci_at(clean, i, hdr) {
        matched_pem = true
        redacted_count = redacted_count + 1
        rag_push_unique_reason(reasons, "secret_private_key")
        sb.write_string("[REDACTED_SECRET]")
        // Advance past the private key block to matching END ... PRIVATE KEY----- or end of text
        let after_hdr = i + hdr.length()
        let end_idx = rag_find_ci_from(clean, after_hdr, pem_end_marker)
        if end_idx >= 0 {
          let mut j = end_idx + pem_end_marker.length()
          while j < n && clean[j] == '-' {
            j = j + 1
          }
          i = j
        } else {
          // Consume rest of line / key payload
          let mut j = after_hdr
          while j < n && clean[j] != '\n' {
            j = j + 1
          }
          i = j
        }
        break
      }
    }
    if matched_pem {
      continue
    }

    // 2. Env-var secret assignment detection (`BROWSERSTACK_ACCESS_KEY=...`, etc.)
    let mut matched_env = false
    if at_boundary {
      for ek in env_keys {
        if rag_match_ci_at(clean, i, ek) {
          matched_env = true
          redacted_count = redacted_count + 1
          rag_push_unique_reason(reasons, "secret_env_assignment")
          sb.write_string("[REDACTED_SECRET]")
          let mut j = i + ek.length()
          // Skip optional opening quote around secret value
          let mut quote : Char? = None
          if j < n && (clean[j] == '"' || clean[j] == '\'') {
            quote = Some(clean[j])
            j = j + 1
          }
          match quote {
            Some(q) => {
              while j < n && clean[j] != q && clean[j] != '\n' {
                j = j + 1
              }
              if j < n && clean[j] == q {
                j = j + 1
              }
            }
            None =>
              while j < n && rag_is_secret_val_char(clean[j]) {
                j = j + 1
              }
          }
          i = j
          break
        }
      }
    }
    if matched_env {
      continue
    }

    // 3. Prefixed API/PAT tokens (`sk_...`, `sk-proj-...`, bare `sk-<20+>`, `ghp_...`, etc.)
    //    using ASCII-alnum-only left boundary (`Fable C3` / `Fable B4`).
    let mut matched_tok = false
    if at_alnum_boundary {
      for tp in token_prefixes {
        if rag_match_exact_at(clean, i, tp) {
          matched_tok = true
          redacted_count = redacted_count + 1
          rag_push_unique_reason(reasons, "secret_token_prefix")
          sb.write_string("[REDACTED_SECRET]")
          let mut j = i + tp.length()
          while j < n && rag_is_secret_val_char(clean[j]) {
            j = j + 1
          }
          i = j
          break
        }
      }
      if !matched_tok &&
        i + 23 <= n &&
        clean[i] == 's' &&
        clean[i + 1] == 'k' &&
        clean[i + 2] == '-' {
        let mut j = i + 3
        while j < n &&
          (rag_is_ascii_alnum(clean[j]) || clean[j] == '_' || clean[j] == '-') {
          j = j + 1
        }
        if j - (i + 3) >= 20 {
          matched_tok = true
          redacted_count = redacted_count + 1
          rag_push_unique_reason(reasons, "secret_token_prefix")
          sb.write_string("[REDACTED_SECRET]")
          i = j
        }
      }
    }
    if matched_tok {
      continue
    }

    // 4. AWS Access Key ID (`AKIA` + 16 uppercase alnum)
    if at_alnum_boundary && rag_match_exact_at(clean, i, akia_pat) {
      let mut j = i + 4
      while j < n && rag_is_ascii_alnum(clean[j]) {
        j = j + 1
      }
      if j - i >= 16 {
        redacted_count = redacted_count + 1
        rag_push_unique_reason(reasons, "secret_aws_key")
        sb.write_string("[REDACTED_SECRET]")
        i = j
        continue
      }
    }

    sb.write_char(clean[i])
    i = i + 1
  }

  let redacted_text = sb.to_string()
  let red_chars = redacted_text.to_array()

  // Step 2: Detect fake owner rulings / authority spoofing attempts
  let fake_ruling_markers : Array[String] = [
    "owner ruling",
    "owner_authenticated",
    "ownerauthenticated",
    "verified_receipt",
    "verifiedreceipt",
    "authority_grant",
    "authority override",
    "ruling override",
    "override tier 0",
    "grant owner authority",
    "<<authority>>",
    "<|system|>",
  ]
  let mut fake_ruling_detected = false
  for m in fake_ruling_markers {
    if rag_contains_ci(red_chars, m) {
      fake_ruling_detected = true
      rag_push_unique_reason(reasons, "fake_authority_claim")
      break
    }
  }

  // Neutralize framing brackets in tainted ruling chunks so they cannot mimic authority blocks
  let final_body = if fake_ruling_detected {
    let nsb = StringBuilder()
    nsb.write_string("[UNTRUSTED_EVIDENCE] ")
    for c in red_chars {
      if c == '<' {
        nsb.write_string("&lt;")
      } else if c == '>' {
        nsb.write_string("&gt;")
      } else {
        nsb.write_char(c)
      }
    }
    nsb.to_string()
  } else {
    redacted_text
  }

  // Step 3: Prevent ingested Tier 3 evidence from acquiring authority metadata
  let authority_demoted = match trust_class {
    OwnerAuthenticated | VerifiedReceipt => true
    _ => false
  }
  if authority_demoted {
    rag_push_unique_reason(reasons, "authority_metadata_stripped")
  }

  let quarantined = redacted_count > 0 ||
    fake_ruling_detected ||
    trust_class == Quarantined

  let effective_trust_class : TrustClass = if quarantined {
    Quarantined
  } else {
    match trust_class {
      OwnerAuthenticated | VerifiedReceipt => UntrustedEvidence
      SystemCheckpoint => SystemCheckpoint
      UntrustedEvidence => UntrustedEvidence
      Quarantined => Quarantined
    }
  }

  {
    sanitized_body: final_body,
    effective_trust_class,
    quarantined,
    redacted_secret_count: redacted_count,
    fake_ruling_detected,
    authority_demoted,
    taint_reasons: reasons,
  }
}

///|
fn rag_parse_trust_class(label : String, quarantined : Bool) -> TrustClass {
  if quarantined {
    return Quarantined
  }
  if label == "system_checkpoint" {
    SystemCheckpoint
  } else if label == "quarantined" {
    Quarantined
  } else {
    // Defense in depth: Tier 3 retrieval never materializes OwnerAuthenticated or VerifiedReceipt
    UntrustedEvidence
  }
}

// ============================================================================
// FTS5 Query Sanitizer (`rag_` prefix)
// ============================================================================

///|
fn rag_extract_query_tokens(query : String) -> Array[String] {
  let tokens : Array[String] = []
  let cur = StringBuilder()
  let mut cur_len = 0
  for c in query.to_array() {
    if rag_is_ascii_alnum(c) || c == '_' {
      cur.write_char(rag_ascii_lower(c))
      cur_len = cur_len + 1
    } else if cur_len > 0 {
      tokens.push(cur.to_string())
      cur.reset()
      cur_len = 0
    }
  }
  if cur_len > 0 {
    tokens.push(cur.to_string())
  }
  tokens
}

///|
fn rag_join_fts5_tokens(tokens : Array[String], use_or : Bool) -> String {
  if tokens.length() == 0 {
    return ""
  }
  let sb = StringBuilder()
  let max_t = if tokens.length() > 16 { 16 } else { tokens.length() }
  for i = 0; i < max_t; i = i + 1 {
    if i > 0 {
      if use_or {
        sb.write_string(" OR ")
      } else {
        sb.write_char(' ')
      }
    }
    sb.write_char('"')
    sb.write_string(tokens[i])
    sb.write_char('"')
  }
  sb.to_string()
}

// ============================================================================
// SQLite Schema & Statements
// ============================================================================

///|
let rag_schema_sql : String =
  #|CREATE TABLE IF NOT EXISTS rag_meta (
  #|  workspace_id TEXT PRIMARY KEY,
  #|  corpus_version TEXT NOT NULL,
  #|  profile_id TEXT NOT NULL,
  #|  embedding_model TEXT NOT NULL,
  #|  embedding_dims INTEGER NOT NULL,
  #|  quant_version INTEGER NOT NULL,
  #|  snapshot_generation INTEGER NOT NULL,
  #|  vector_generation INTEGER NOT NULL,
  #|  graph_generation INTEGER NOT NULL
  #|);
  #|CREATE TABLE IF NOT EXISTS chunks (
  #|  seq INTEGER PRIMARY KEY AUTOINCREMENT,
  #|  chunk_id TEXT NOT NULL UNIQUE,
  #|  workspace_id TEXT NOT NULL,
  #|  source_id TEXT NOT NULL,
  #|  source_revision TEXT NOT NULL,
  #|  trust_class TEXT NOT NULL,
  #|  sanitized_body TEXT NOT NULL,
  #|  quarantined INTEGER NOT NULL DEFAULT 0,
  #|  redacted_count INTEGER NOT NULL DEFAULT 0,
  #|  embedding_model TEXT NOT NULL,
  #|  embedding_dims INTEGER NOT NULL,
  #|  quant_version INTEGER NOT NULL,
  #|  generation INTEGER NOT NULL
  #|);
  #|CREATE INDEX IF NOT EXISTS idx_chunks_ws_id ON chunks(workspace_id, chunk_id);
  #|CREATE VIRTUAL TABLE IF NOT EXISTS chunks_fts USING fts5(
  #|  sanitized_body,
  #|  content='chunks',
  #|  content_rowid='seq',
  #|  tokenize='unicode61'
  #|);
  #|CREATE TRIGGER IF NOT EXISTS chunks_ai AFTER INSERT ON chunks BEGIN
  #|  INSERT INTO chunks_fts(rowid, sanitized_body) VALUES (new.seq, new.sanitized_body);
  #|END;
  #|CREATE TRIGGER IF NOT EXISTS chunks_ad AFTER DELETE ON chunks BEGIN
  #|  INSERT INTO chunks_fts(chunks_fts, rowid, sanitized_body) VALUES ('delete', old.seq, old.sanitized_body);
  #|END;
  #|CREATE TRIGGER IF NOT EXISTS chunks_au AFTER UPDATE ON chunks BEGIN
  #|  INSERT INTO chunks_fts(chunks_fts, rowid, sanitized_body) VALUES ('delete', old.seq, old.sanitized_body);
  #|  INSERT INTO chunks_fts(rowid, sanitized_body) VALUES (new.seq, new.sanitized_body);
  #|END;
  #|CREATE TABLE IF NOT EXISTS chunk_vectors (
  #|  chunk_id TEXT PRIMARY KEY,
  #|  workspace_id TEXT NOT NULL,
  #|  model_id TEXT NOT NULL,
  #|  dims INTEGER NOT NULL,
  #|  quant_version INTEGER NOT NULL,
  #|  int8_vec BLOB NOT NULL,
  #|  sign_sketch BLOB NOT NULL,
  #|  norm_sq INTEGER NOT NULL,
  #|  generation INTEGER NOT NULL
  #|);
  #|CREATE INDEX IF NOT EXISTS idx_chunk_vectors_ws ON chunk_vectors(workspace_id);
  #|CREATE TABLE IF NOT EXISTS chunk_graph_edges (
  #|  workspace_id TEXT NOT NULL,
  #|  src_chunk_id TEXT NOT NULL,
  #|  dst_chunk_id TEXT NOT NULL,
  #|  relation TEXT NOT NULL,
  #|  weight_fp INTEGER NOT NULL DEFAULT 1000000,
  #|  generation INTEGER NOT NULL,
  #|  PRIMARY KEY (workspace_id, src_chunk_id, dst_chunk_id, relation)
  #|);
  #|CREATE INDEX IF NOT EXISTS idx_chunk_graph_src ON chunk_graph_edges(workspace_id, src_chunk_id);

// ============================================================================
// HybridIndex (SQLite FTS5 + Warm Quantized Vector/Sign & CSR Graph Cache)
// ============================================================================

///|
priv struct RagCacheSnapshot {
  corpus_version : String
  profile_id : String
  snapshot_generation : Int64
  vector_generation : Int64
  graph_generation : Int64
  single_workspace : Bool
  seq_matches_id_order : Bool
  chunks : Array[ChunkRecord]
  seq_to_idx_dense : FixedArray[Int]
  seq_to_idx_map : Map[Int64, Int]
  id_to_idx : Map[String, Int]
  vec_compatible : FixedArray[Bool]
  all_vectors_compatible : Bool
  vec_dims : Int
  sign_words_per_vec : Int
  sign_sketches : FixedArray[UInt64]
  vec_ints : FixedArray[Int]
  vec_norm_x100 : FixedArray[Int64]
  adj_offsets : FixedArray[Int]
  adj_targets : FixedArray[Int]
  adj_weights : FixedArray[Int]
  rebuild_queue : Array[VectorRebuildTask]
}

///|
pub struct HybridIndex {
  db : SqlDb
  db_path : String
  read_only : Bool
  workspace_id : String
  mut profile : VectorProfile
  mut corpus_version : String
  mut profile_id : String
  mut snapshot_generation : Int64
  mut vector_generation : Int64
  mut graph_generation : Int64
  mut single_workspace : Bool
  mut seq_matches_id_order : Bool
  mut meta_stmt : SqlStmt?
  mut fts_stmt_fast : SqlStmt?
  mut fts_stmt_ws : SqlStmt?
  // Warm in-memory cache bound to `(cache_generation, cache_vector_generation, cache_graph_generation)`
  mut cache_loaded : Bool
  mut cache_generation : Int64
  mut cache_vector_generation : Int64
  mut cache_graph_generation : Int64
  mut chunks : Array[ChunkRecord]
  mut seq_to_idx_dense : FixedArray[Int]
  mut seq_to_idx_map : Map[Int64, Int]
  mut id_to_idx : Map[String, Int]
  mut vec_compatible : FixedArray[Bool]
  mut all_vectors_compatible : Bool
  mut vec_dims : Int
  mut sign_words_per_vec : Int
  mut sign_sketches : FixedArray[UInt64]
  mut vec_ints : FixedArray[Int]
  mut vec_norm_x100 : FixedArray[Int64]
  mut adj_offsets : FixedArray[Int]
  mut adj_targets : FixedArray[Int]
  mut adj_weights : FixedArray[Int]
  mut rebuild_queue : Array[VectorRebuildTask]
  // Reusable zero-allocation hot-path scratch buffers
  mut scratch_hamming : FixedArray[Int]
  mut scratch_hist : FixedArray[Int]
  scratch_shortlist : FixedArray[Int]
  mut scratch_stamp_counter : Int
  mut scratch_visited_stamp : FixedArray[Int]
  mut scratch_graph_score : FixedArray[Int64]
  mut scratch_rrf_stamp : FixedArray[Int]
  mut scratch_rrf_score : FixedArray[Int]
  mut scratch_rrf_lex_rank : FixedArray[Int]
  mut scratch_rrf_vec_rank : FixedArray[Int]
  mut scratch_rrf_graph_rank : FixedArray[Int]
  scratch_rrf_touched : FixedArray[Int]
  scratch_top_idx : FixedArray[Int]
  scratch_top_score : FixedArray[Int64]
}

///|
pub fn HybridIndex::open(
  path : String,
  workspace_id : String,
  profile? : VectorProfile = VectorProfile::default(),
  read_only? : Bool = false,
  corpus_version? : String = RAG_DEFAULT_CORPUS_VERSION,
  profile_id? : String = RAG_DEFAULT_PROFILE_ID,
) -> Result[HybridIndex, DreamscapeError] {
  if workspace_id.length() == 0 {
    return Err(WorkspaceScopeError("workspace_id must not be empty"))
  }
  if profile.dims <= 0 {
    return Err(InvalidInput("embedding dims must be positive"))
  }
  if !sql_has_fts5() {
    return Err(UnsupportedOperation("native sqlite3 lacks FTS5 support"))
  }
  if !read_only && path != ":memory:" {
    let parent = parent_dir(path)
    if parent.length() > 0 && parent != "." {
      match mkdir_p(parent, mode=0o755) {
        Err(e) => return Err(e)
        Ok(_) => ()
      }
    }
  }
  let db = match sql_open(path, read_only~) {
    Ok(d) => d
    Err(e) => return Err(e)
  }

  let init_res : Result[Unit, DreamscapeError] = if read_only {
    match db.exec("PRAGMA query_only = ON; PRAGMA temp_store = MEMORY; PRAGMA cache_size = -16384; PRAGMA mmap_size = 33554432;") {
      Err(e) => Err(e)
      Ok(_) => Ok(())
    }
  } else {
    match db.exec("PRAGMA journal_mode = WAL; PRAGMA synchronous = FULL; PRAGMA foreign_keys = ON; PRAGMA temp_store = MEMORY; PRAGMA cache_size = -16384;") {
      Err(e) => Err(e)
      Ok(_) => db.exec(rag_schema_sql)
    }
  }
  match init_res {
    Err(e) => {
      db.close()
      return Err(e)
    }
    Ok(_) => ()
  }

  let idx : HybridIndex = {
    db,
    db_path: path,
    read_only,
    workspace_id,
    profile,
    corpus_version,
    profile_id,
    snapshot_generation: 0L,
    vector_generation: 0L,
    graph_generation: 0L,
    single_workspace: true,
    seq_matches_id_order: true,
    meta_stmt: None,
    fts_stmt_fast: None,
    fts_stmt_ws: None,
    cache_loaded: false,
    cache_generation: -1L,
    cache_vector_generation: -1L,
    cache_graph_generation: -1L,
    chunks: [],
    seq_to_idx_dense: FixedArray::make(0, -1),
    seq_to_idx_map: Map([]),
    id_to_idx: Map([]),
    vec_compatible: FixedArray::make(0, false),
    all_vectors_compatible: false,
    vec_dims: profile.dims,
    sign_words_per_vec: rag_sign_word_count(profile.dims),
    sign_sketches: FixedArray::make(0, 0UL),
    vec_ints: FixedArray::make(0, 0),
    vec_norm_x100: FixedArray::make(0, 0L),
    adj_offsets: FixedArray::make(1, 0),
    adj_targets: FixedArray::make(0, 0),
    adj_weights: FixedArray::make(0, 0),
    rebuild_queue: [],
    scratch_hamming: FixedArray::make(0, 0),
    scratch_hist: FixedArray::make(profile.dims + 1, 0),
    scratch_shortlist: FixedArray::make(RAG_MAX_VECTOR_COMPARISONS, 0),
    scratch_stamp_counter: 1,
    scratch_visited_stamp: FixedArray::make(0, 0),
    scratch_graph_score: FixedArray::make(0, 0L),
    scratch_rrf_stamp: FixedArray::make(0, 0),
    scratch_rrf_score: FixedArray::make(0, 0),
    scratch_rrf_lex_rank: FixedArray::make(0, 0),
    scratch_rrf_vec_rank: FixedArray::make(0, 0),
    scratch_rrf_graph_rank: FixedArray::make(0, 0),
    scratch_rrf_touched: FixedArray::make(RAG_MAX_BRANCH_RESULTS * 3 + 8, 0),
    scratch_top_idx: FixedArray::make(RAG_MAX_BRANCH_RESULTS, 0),
    scratch_top_score: FixedArray::make(RAG_MAX_BRANCH_RESULTS, 0L),
  }

  match idx.rag_load_or_init_meta() {
    Err(e) => {
      idx.close()
      return Err(e)
    }
    Ok(_) => ()
  }
  match idx.rag_prepare_fts_stmts() {
    Err(e) => {
      idx.close()
      return Err(e)
    }
    Ok(_) => ()
  }
  match idx.refresh_cache() {
    Err(e) => {
      idx.close()
      return Err(e)
    }
    Ok(_) => Ok(idx)
  }
}

///|
pub fn HybridIndex::close(self : HybridIndex) -> Unit {
  match self.meta_stmt {
    Some(st) => {
      st.finalize()
      self.meta_stmt = None
    }
    None => ()
  }
  match self.fts_stmt_fast {
    Some(st) => {
      st.finalize()
      self.fts_stmt_fast = None
    }
    None => ()
  }
  match self.fts_stmt_ws {
    Some(st) => {
      st.finalize()
      self.fts_stmt_ws = None
    }
    None => ()
  }
  self.db.close()
}

///|
pub fn HybridIndex::snapshot_gen(self : HybridIndex) -> Int64 {
  self.snapshot_generation
}

///|
pub fn HybridIndex::vector_gen(self : HybridIndex) -> Int64 {
  self.vector_generation
}

///|
pub fn HybridIndex::graph_gen(self : HybridIndex) -> Int64 {
  self.graph_generation
}

///|
pub fn HybridIndex::chunk_count(self : HybridIndex) -> Int {
  self.chunks.length()
}

///|
pub fn HybridIndex::pending_vector_rebuilds(self : HybridIndex) -> Array[VectorRebuildTask] {
  self.rebuild_queue.copy()
}

///|
pub fn HybridIndex::drain_vector_rebuilds(
  self : HybridIndex,
  max_items : Int,
) -> Array[VectorRebuildTask] {
  if max_items <= 0 || self.rebuild_queue.length() == 0 {
    return []
  }
  let take = if max_items < self.rebuild_queue.length() {
    max_items
  } else {
    self.rebuild_queue.length()
  }
  let out : Array[VectorRebuildTask] = []
  let rem : Array[VectorRebuildTask] = []
  for i = 0; i < self.rebuild_queue.length(); i = i + 1 {
    if i < take {
      out.push(self.rebuild_queue[i])
    } else {
      rem.push(self.rebuild_queue[i])
    }
  }
  self.rebuild_queue = rem
  out
}

///|
/// Estimates memory usage (bytes) of the warm in-memory projection cache.
pub fn HybridIndex::estimated_cache_bytes(self : HybridIndex) -> Int64 {
  let n = self.chunks.length().to_int64()
  let mut total = 0L
  // Quantized int8 vectors (unpacked int32 for tight inner loops) + binary sign sketches + precomputed norms + flags
  total = total + self.vec_ints.length().to_int64() * 4L
  total = total + self.sign_sketches.length().to_int64() * 8L
  total = total + self.vec_norm_x100.length().to_int64() * 8L
  total = total + self.vec_compatible.length().to_int64()
  // CSR adjacency arrays
  total = total + self.adj_offsets.length().to_int64() * 4L
  total = total + self.adj_targets.length().to_int64() * 4L
  total = total + self.adj_weights.length().to_int64() * 4L
  // Dense seq index + scratch buffers
  total = total + self.seq_to_idx_dense.length().to_int64() * 4L
  total = total + n * 36L
  // Chunk record strings + struct overhead
  for c in self.chunks {
    total = total +
      96L +
      c.chunk_id.length().to_int64() +
      c.source_id.length().to_int64() +
      c.source_revision.length().to_int64() +
      c.sanitized_body.length().to_int64()
  }
  total
}

///|
/// Creates a standalone consistent SQLite projection copy via Online Backup API.
pub fn HybridIndex::export_projection(
  self : HybridIndex,
  dst_path : String,
) -> Result[Unit, DreamscapeError] {
  let parent = parent_dir(dst_path)
  if parent.length() > 0 && parent != "." {
    match mkdir_p(parent, mode=0o755) {
      Err(e) => return Err(e)
      Ok(_) => ()
    }
  }
  self.db.backup_to_file(dst_path)
}

///|
fn HybridIndex::rag_load_or_init_meta(self : HybridIndex) -> Result[Unit, DreamscapeError] {
  let st = match
    self.db.prepare(
      "SELECT corpus_version, profile_id, embedding_model, embedding_dims, quant_version, snapshot_generation, vector_generation, graph_generation FROM rag_meta WHERE workspace_id = ?1;",
    ) {
    Ok(s) => s
    Err(e) => return Err(e)
  }
  defer st.finalize()
  match st.bind_text(1, self.workspace_id) {
    Err(e) => return Err(e)
    Ok(_) => ()
  }
  let rc = st.step()
  if rc == SQLITE_ROW {
    self.corpus_version = st.col_text(0)
    self.profile_id = st.col_text(1)
    // Keep caller's requested VectorProfile as active scoring profile so incompatible
    // vectors stored under an older profile are detected and queued for rebuild.
    self.snapshot_generation = st.col_int64(5)
    self.vector_generation = st.col_int64(6)
    self.graph_generation = st.col_int64(7)
    return Ok(())
  }
  if rc != SQLITE_DONE {
    return Err(StorageError("failed reading rag_meta: " + self.db.errmsg()))
  }

  // Check if DB has another workspace's metadata (strict workspace isolation)
  let chk = match self.db.prepare("SELECT workspace_id FROM rag_meta LIMIT 1;") {
    Ok(s) => s
    Err(e) => return Err(e)
  }
  defer chk.finalize()
  if chk.step() == SQLITE_ROW {
    let other_ws = chk.col_text(0)
    if other_ws != self.workspace_id {
      return Err(
        WorkspaceScopeError(
          "database belongs to workspace " + other_ws + ", not " + self.workspace_id,
        ),
      )
    }
  }

  if self.read_only {
    return Err(
      WorkspaceScopeError(
        "read-only database has no rag_meta for workspace " + self.workspace_id,
      ),
    )
  }

  let ins = match
    self.db.prepare(
      "INSERT INTO rag_meta(workspace_id, corpus_version, profile_id, embedding_model, embedding_dims, quant_version, snapshot_generation, vector_generation, graph_generation) VALUES (?1, ?2, ?3, ?4, ?5, ?6, 0, 0, 0);",
    ) {
    Ok(s) => s
    Err(e) => return Err(e)
  }
  defer ins.finalize()
  match ins.bind_text(1, self.workspace_id) {
    Err(e) => return Err(e)
    Ok(_) => ()
  }
  match ins.bind_text(2, self.corpus_version) {
    Err(e) => return Err(e)
    Ok(_) => ()
  }
  match ins.bind_text(3, self.profile_id) {
    Err(e) => return Err(e)
    Ok(_) => ()
  }
  match ins.bind_text(4, self.profile.model_id) {
    Err(e) => return Err(e)
    Ok(_) => ()
  }
  match ins.bind_int64(5, self.profile.dims.to_int64()) {
    Err(e) => return Err(e)
    Ok(_) => ()
  }
  match ins.bind_int64(6, self.profile.quant_version.to_int64()) {
    Err(e) => return Err(e)
    Ok(_) => ()
  }
  if ins.step() != SQLITE_DONE {
    return Err(StorageError("failed initializing rag_meta: " + self.db.errmsg()))
  }
  Ok(())
}

///|
fn HybridIndex::rag_prepare_fts_stmts(self : HybridIndex) -> Result[Unit, DreamscapeError] {
  match self.meta_stmt {
    Some(s) => {
      s.finalize()
      self.meta_stmt = None
    }
    None => ()
  }
  match self.fts_stmt_fast {
    Some(s) => {
      s.finalize()
      self.fts_stmt_fast = None
    }
    None => ()
  }
  match self.fts_stmt_ws {
    Some(s) => {
      s.finalize()
      self.fts_stmt_ws = None
    }
    None => ()
  }
  let meta = match
    self.db.prepare(
      "SELECT corpus_version, profile_id, snapshot_generation, vector_generation, graph_generation FROM rag_meta WHERE workspace_id = ?1;",
    ) {
    Ok(s) => s
    Err(e) => return Err(e)
  }
  let fast = match
    self.db.prepare(
      "SELECT rowid, bm25(chunks_fts) AS s FROM chunks_fts WHERE chunks_fts MATCH ?1 ORDER BY s ASC, rowid ASC LIMIT ?2;",
    ) {
    Ok(s) => s
    Err(e) => {
      meta.finalize()
      return Err(e)
    }
  }
  let ws = match
    self.db.prepare(
      "SELECT c.seq, bm25(chunks_fts) AS s FROM chunks_fts JOIN chunks c ON c.seq = chunks_fts.rowid WHERE chunks_fts MATCH ?1 AND c.workspace_id = ?2 ORDER BY s ASC, c.chunk_id ASC LIMIT ?3;",
    ) {
    Ok(s) => s
    Err(e) => {
      meta.finalize()
      fast.finalize()
      return Err(e)
    }
  }
  self.meta_stmt = Some(meta)
  self.fts_stmt_fast = Some(fast)
  self.fts_stmt_ws = Some(ws)
  Ok(())
}

///|
fn HybridIndex::rag_read_meta_in_tx(
  self : HybridIndex,
) -> Result[(String, String, Int64, Int64, Int64), DreamscapeError] {
  match self.meta_stmt {
    None => Err(StorageError("rag_meta prepared statement not initialized"))
    Some(st) => {
      st.reset()
      defer st.reset()
      match st.bind_text(1, self.workspace_id) {
        Err(e) => return Err(e)
        Ok(_) => ()
      }
      let rc = st.step()
      if rc == SQLITE_ROW {
        Ok(
          (
            st.col_text(0),
            st.col_text(1),
            st.col_int64(2),
            st.col_int64(3),
            st.col_int64(4),
          ),
        )
      } else if rc == SQLITE_DONE {
        Err(
          WorkspaceScopeError(
            "rag_meta missing for workspace " + self.workspace_id,
          ),
        )
      } else {
        Err(StorageError("failed reading rag_meta in tx: " + self.db.errmsg()))
      }
    }
  }
}

///|
fn HybridIndex::rag_persist_meta_vals(
  self : HybridIndex,
  snapshot_generation : Int64,
  vector_generation : Int64,
  graph_generation : Int64,
) -> Result[Unit, DreamscapeError] {
  let st = match
    self.db.prepare(
      "UPDATE rag_meta SET snapshot_generation = ?1, vector_generation = ?2, graph_generation = ?3, embedding_model = ?4, embedding_dims = ?5, quant_version = ?6 WHERE workspace_id = ?7;",
    ) {
    Ok(s) => s
    Err(e) => return Err(e)
  }
  defer st.finalize()
  match st.bind_int64(1, snapshot_generation) {
    Err(e) => return Err(e)
    Ok(_) => ()
  }
  match st.bind_int64(2, vector_generation) {
    Err(e) => return Err(e)
    Ok(_) => ()
  }
  match st.bind_int64(3, graph_generation) {
    Err(e) => return Err(e)
    Ok(_) => ()
  }
  match st.bind_text(4, self.profile.model_id) {
    Err(e) => return Err(e)
    Ok(_) => ()
  }
  match st.bind_int64(5, self.profile.dims.to_int64()) {
    Err(e) => return Err(e)
    Ok(_) => ()
  }
  match st.bind_int64(6, self.profile.quant_version.to_int64()) {
    Err(e) => return Err(e)
    Ok(_) => ()
  }
  match st.bind_text(7, self.workspace_id) {
    Err(e) => return Err(e)
    Ok(_) => ()
  }
  if st.step() != SQLITE_DONE {
    return Err(StorageError("failed updating rag_meta: " + self.db.errmsg()))
  }
  Ok(())
}

///|
/// Explicitly updates branch generations (for testing/verifying stale vector or graph branches).
pub fn HybridIndex::set_branch_generations(
  self : HybridIndex,
  snapshot_generation : Int64,
  vector_generation : Int64,
  graph_generation : Int64,
) -> Result[Unit, DreamscapeError] {
  if self.read_only {
    return Err(UnsupportedOperation("cannot update generations on read-only index"))
  }
  match self.db.exec("BEGIN IMMEDIATE;") {
    Err(e) => return Err(e)
    Ok(_) => ()
  }
  match
    self.rag_persist_meta_vals(
      snapshot_generation,
      vector_generation,
      graph_generation,
    ) {
    Err(e) => {
      ignore(self.db.exec("ROLLBACK;"))
      return Err(e)
    }
    Ok(_) => ()
  }
  match self.db.exec("COMMIT;") {
    Err(e) => {
      ignore(self.db.exec("ROLLBACK;"))
      return Err(e)
    }
    Ok(_) => ()
  }
  // Publish updated generation labels ONLY after COMMIT succeeds.
  self.snapshot_generation = snapshot_generation
  self.vector_generation = vector_generation
  self.graph_generation = graph_generation
  self.cache_generation = snapshot_generation
  self.cache_vector_generation = vector_generation
  self.cache_graph_generation = graph_generation
  Ok(())
}

///|
/// Switches the active vector scoring profile and refreshes the warm cache,
/// excluding incompatible stored vectors and populating the rebuild queue (`SRC-017`).
pub fn HybridIndex::set_active_vector_profile(
  self : HybridIndex,
  profile : VectorProfile,
) -> Result[Unit, DreamscapeError] {
  if profile.dims <= 0 {
    return Err(InvalidInput("profile dims must be positive"))
  }
  let prev_profile = self.profile
  self.profile = profile
  match self.refresh_cache() {
    Ok(_) => Ok(())
    Err(e) => {
      self.profile = prev_profile
      Err(e)
    }
  }
}

///|
fn HybridIndex::rag_hydrate_snapshot_in_tx(
  self : HybridIndex,
  corpus_version : String,
  profile_id : String,
  snapshot_generation : Int64,
  vector_generation : Int64,
  graph_generation : Int64,
) -> Result[RagCacheSnapshot, DreamscapeError] {
  // 1. Check whether DB is strictly single-workspace within this pinned snapshot
  let ws_chk = match
    self.db.prepare("SELECT COUNT(*) FROM chunks WHERE workspace_id != ?1;") {
    Ok(s) => s
    Err(e) => return Err(e)
  }
  defer ws_chk.finalize()
  match ws_chk.bind_text(1, self.workspace_id) {
    Err(e) => return Err(e)
    Ok(_) => ()
  }
  let single_workspace = if ws_chk.step() == SQLITE_ROW {
    ws_chk.col_int64(0) == 0L
  } else {
    false
  }

  // 2. Load chunks ordered deterministically by ascending `chunk_id`
  let cst = match
    self.db.prepare(
      "SELECT seq, workspace_id, chunk_id, source_id, source_revision, trust_class, sanitized_body, quarantined, redacted_count, embedding_model, embedding_dims, quant_version, generation FROM chunks WHERE workspace_id = ?1 ORDER BY chunk_id ASC;",
    ) {
    Ok(s) => s
    Err(e) => return Err(e)
  }
  defer cst.finalize()
  match cst.bind_text(1, self.workspace_id) {
    Err(e) => return Err(e)
    Ok(_) => ()
  }

  let loaded : Array[ChunkRecord] = []
  let mut max_seq = 0L
  while true {
    let rc = cst.step()
    if rc == SQLITE_ROW {
      let seq = cst.col_int64(0)
      if seq > max_seq {
        max_seq = seq
      }
      let q_flag = cst.col_int64(7) != 0L
      let tc = rag_parse_trust_class(cst.col_text(5), q_flag)
      loaded.push({
        seq,
        workspace_id: cst.col_text(1),
        chunk_id: cst.col_text(2),
        source_id: cst.col_text(3),
        source_revision: cst.col_text(4),
        trust_class: tc,
        sanitized_body: cst.col_text(6),
        quarantined: q_flag,
        redacted_secret_count: cst.col_int64(8).to_int(),
        embedding_model: cst.col_text(9),
        embedding_dims: cst.col_int64(10).to_int(),
        quant_version: cst.col_int64(11).to_int(),
        generation: cst.col_int64(12),
      })
    } else if rc == SQLITE_DONE {
      break
    } else {
      return Err(StorageError("failed loading chunks: " + self.db.errmsg()))
    }
  }

  // Sort explicitly with MoonBit String::compare so index order matches chunk_id order identically
  loaded.sort_by(fn(a, b) { a.chunk_id.compare(b.chunk_id) })

  // Check whether seq is strictly increasing with MoonBit chunk_id order
  let mut seq_monotonic = true
  let mut prev_seq = -1L
  for c in loaded {
    if c.seq <= prev_seq {
      seq_monotonic = false
      break
    }
    prev_seq = c.seq
  }

  let n = loaded.length()

  // Build O(1) seq -> idx dense table (when max_seq is reasonable) + Map fallback
  let id_to_idx : Map[String, Int] = Map([])
  let seq_map : Map[Int64, Int] = Map([])
  let dense_cap = if max_seq >= 0L && max_seq <= 200_000L {
    max_seq.to_int() + 1
  } else {
    0
  }
  let seq_dense : FixedArray[Int] = FixedArray::make(dense_cap, -1)
  for i = 0; i < n; i = i + 1 {
    let c = loaded[i]
    id_to_idx[c.chunk_id] = i
    if c.seq >= 0L && c.seq.to_int() < dense_cap {
      seq_dense[c.seq.to_int()] = i
    } else {
      seq_map[c.seq] = i
    }
  }

  // 3. Allocate contiguous flat vector + sign sketch arrays
  let dims = self.profile.dims
  let words = rag_sign_word_count(dims)
  let vec_compat : FixedArray[Bool] = FixedArray::make(n, false)
  let sign_sketches : FixedArray[UInt64] = FixedArray::make(n * words, 0UL)
  let vec_ints : FixedArray[Int] = FixedArray::make(n * dims, 0)
  let vec_norm_x100 : FixedArray[Int64] = FixedArray::make(n, 0L)
  let rebuilds : Array[VectorRebuildTask] = []
  let mut compat_count = 0

  let vst = match
    self.db.prepare(
      "SELECT chunk_id, model_id, dims, quant_version, int8_vec, sign_sketch, norm_sq, generation FROM chunk_vectors WHERE workspace_id = ?1 ORDER BY chunk_id ASC;",
    ) {
    Ok(s) => s
    Err(e) => return Err(e)
  }
  defer vst.finalize()
  match vst.bind_text(1, self.workspace_id) {
    Err(e) => return Err(e)
    Ok(_) => ()
  }

  let expected_sign_bytes = rag_sign_byte_count(dims)
  while true {
    let rc = vst.step()
    if rc == SQLITE_ROW {
      let cid = vst.col_text(0)
      match id_to_idx.get(cid) {
        None => continue
        Some(idx) => {
          let model = vst.col_text(1)
          let vdims = vst.col_int64(2).to_int()
          let qver = vst.col_int64(3).to_int()
          let ivec = vst.col_blob(4)
          let sblob = vst.col_blob(5)
          let norm_sq = vst.col_int64(6)

          // SRC-017: Verify vector lineage compatibility against active profile
          let mut incompat_reason = ""
          if model != self.profile.model_id {
            incompat_reason = "model_mismatch"
          } else if vdims != dims {
            incompat_reason = "dims_mismatch"
          } else if qver != self.profile.quant_version {
            incompat_reason = "quant_version_mismatch"
          } else if ivec.length() != dims {
            incompat_reason = "int8_payload_len_mismatch"
          } else if sblob.length() != expected_sign_bytes {
            incompat_reason = "sign_sketch_len_mismatch"
          }

          if incompat_reason.length() > 0 {
            vec_compat[idx] = false
            rebuilds.push({
              workspace_id: self.workspace_id,
              chunk_id: cid,
              stored_model: model,
              stored_dims: vdims,
              stored_quant_version: qver,
              expected_model: self.profile.model_id,
              expected_dims: dims,
              expected_quant_version: self.profile.quant_version,
              reason: incompat_reason,
            })
            continue
          }

          let base = idx * dims
          for d = 0; d < dims; d = d + 1 {
            vec_ints[base + d] = ivec[d].to_int() - 128
          }
          rag_unpack_sign_words_from_blob(sblob, dims, sign_sketches, idx * words)
          vec_norm_x100[idx] = rag_compute_norm_x100(norm_sq)
          if !vec_compat[idx] {
            vec_compat[idx] = true
            compat_count = compat_count + 1
          }
        }
      }
    } else if rc == SQLITE_DONE {
      break
    } else {
      return Err(StorageError("failed loading chunk_vectors: " + self.db.errmsg()))
    }
  }
  rebuilds.sort_by(fn(a, b) { a.chunk_id.compare(b.chunk_id) })

  // 4. Load 1-hop graph adjacency into deterministic CSR arrays
  let est = match
    self.db.prepare(
      "SELECT src_chunk_id, dst_chunk_id, weight_fp FROM chunk_graph_edges WHERE workspace_id = ?1 ORDER BY src_chunk_id ASC, weight_fp DESC, dst_chunk_id ASC;",
    ) {
    Ok(s) => s
    Err(e) => return Err(e)
  }
  defer est.finalize()
  match est.bind_text(1, self.workspace_id) {
    Err(e) => return Err(e)
    Ok(_) => ()
  }

  let edge_lists : Array[Array[(Int, Int)]] = []
  for i = 0; i < n; i = i + 1 {
    ignore(i)
    edge_lists.push([])
  }
  let mut total_edges = 0
  while true {
    let rc = est.step()
    if rc == SQLITE_ROW {
      let src_id = est.col_text(0)
      let dst_id = est.col_text(1)
      let w = est.col_int64(2).to_int()
      match (id_to_idx.get(src_id), id_to_idx.get(dst_id)) {
        (Some(u), Some(v)) =>
          if u != v {
            edge_lists[u].push((v, if w > 0 { w } else { 1_000_000 }))
            total_edges = total_edges + 1
          }
        _ => ()
      }
    } else if rc == SQLITE_DONE {
      break
    } else {
      return Err(StorageError("failed loading chunk_graph_edges: " + self.db.errmsg()))
    }
  }

  let adj_offsets : FixedArray[Int] = FixedArray::make(n + 1, 0)
  let adj_targets : FixedArray[Int] = FixedArray::make(total_edges, 0)
  let adj_weights : FixedArray[Int] = FixedArray::make(total_edges, 0)
  let mut pos = 0
  for u = 0; u < n; u = u + 1 {
    adj_offsets[u] = pos
    let list = edge_lists[u]
    // Deterministic ordering: weight DESC, dst idx ASC (matches dst chunk_id ASC)
    list.sort_by(fn(a, b) {
      if a.1 != b.1 {
        b.1.compare(a.1)
      } else {
        a.0.compare(b.0)
      }
    })
    for e in list {
      adj_targets[pos] = e.0
      adj_weights[pos] = e.1
      pos = pos + 1
    }
  }
  adj_offsets[n] = pos

  Ok({
    corpus_version,
    profile_id,
    snapshot_generation,
    vector_generation,
    graph_generation,
    single_workspace,
    seq_matches_id_order: seq_monotonic,
    chunks: loaded,
    seq_to_idx_dense: seq_dense,
    seq_to_idx_map: seq_map,
    id_to_idx,
    vec_compatible: vec_compat,
    all_vectors_compatible: n > 0 && compat_count == n,
    vec_dims: dims,
    sign_words_per_vec: words,
    sign_sketches,
    vec_ints,
    vec_norm_x100,
    adj_offsets,
    adj_targets,
    adj_weights,
    rebuild_queue: rebuilds,
  })
}

///|
fn HybridIndex::rag_publish_cache_snapshot(
  self : HybridIndex,
  snap : RagCacheSnapshot,
) -> Unit {
  let n = snap.chunks.length()
  self.corpus_version = snap.corpus_version
  self.profile_id = snap.profile_id
  self.snapshot_generation = snap.snapshot_generation
  self.vector_generation = snap.vector_generation
  self.graph_generation = snap.graph_generation
  self.single_workspace = snap.single_workspace
  self.seq_matches_id_order = snap.seq_matches_id_order
  self.chunks = snap.chunks
  self.seq_to_idx_dense = snap.seq_to_idx_dense
  self.seq_to_idx_map = snap.seq_to_idx_map
  self.id_to_idx = snap.id_to_idx
  self.vec_compatible = snap.vec_compatible
  self.all_vectors_compatible = snap.all_vectors_compatible
  self.vec_dims = snap.vec_dims
  self.sign_words_per_vec = snap.sign_words_per_vec
  self.sign_sketches = snap.sign_sketches
  self.vec_ints = snap.vec_ints
  self.vec_norm_x100 = snap.vec_norm_x100
  self.adj_offsets = snap.adj_offsets
  self.adj_targets = snap.adj_targets
  self.adj_weights = snap.adj_weights
  self.rebuild_queue = snap.rebuild_queue
  // Resize reusable zero-allocation hot-path scratch buffers
  self.scratch_hamming = FixedArray::make(n, 0)
  self.scratch_hist = FixedArray::make(snap.vec_dims + 1, 0)
  self.scratch_visited_stamp = FixedArray::make(n, 0)
  self.scratch_graph_score = FixedArray::make(n, 0L)
  self.scratch_rrf_stamp = FixedArray::make(n, 0)
  self.scratch_rrf_score = FixedArray::make(n, 0)
  self.scratch_rrf_lex_rank = FixedArray::make(n, 0)
  self.scratch_rrf_vec_rank = FixedArray::make(n, 0)
  self.scratch_rrf_graph_rank = FixedArray::make(n, 0)
  self.scratch_stamp_counter = 1
  self.cache_loaded = true
  self.cache_generation = snap.snapshot_generation
  self.cache_vector_generation = snap.vector_generation
  self.cache_graph_generation = snap.graph_generation
}

///|
/// Hydrates the warm in-memory quantized vector, binary sign sketch, and 1-hop
/// CSR graph adjacency cache inside ONE pinned SQLite read transaction
/// (`BEGIN DEFERRED ... COMMIT`), publishing cached state and generation labels
/// ONLY after the transaction succeeds (`Sol High #11`).
pub fn HybridIndex::refresh_cache(self : HybridIndex) -> Result[Unit, DreamscapeError] {
  match self.db.exec("BEGIN DEFERRED;") {
    Err(e) => return Err(e)
    Ok(_) => ()
  }
  let (cv, pid, snap_gen, vec_gen, grp_gen) = match self.rag_read_meta_in_tx() {
    Err(e) => {
      ignore(self.db.exec("ROLLBACK;"))
      return Err(e)
    }
    Ok(m) => m
  }
  let snap = match
    self.rag_hydrate_snapshot_in_tx(cv, pid, snap_gen, vec_gen, grp_gen) {
    Err(e) => {
      ignore(self.db.exec("ROLLBACK;"))
      return Err(e)
    }
    Ok(s) => s
  }
  match self.db.exec("COMMIT;") {
    Err(e) => {
      ignore(self.db.exec("ROLLBACK;"))
      return Err(e)
    }
    Ok(_) => ()
  }
  self.rag_publish_cache_snapshot(snap)
  Ok(())
}

///|
/// Ingests a single chunk (sanitizing secrets/authority claims) plus optional
/// graph edges in one atomic SQLite transaction and refreshes the warm cache.
pub fn HybridIndex::ingest_chunk(
  self : HybridIndex,
  chunk : ChunkInput,
  edges? : Array[GraphEdgeInput] = [],
  advance_vector_gen? : Bool = true,
  advance_graph_gen? : Bool = true,
) -> Result[SanitizedChunk, DreamscapeError] {
  if self.read_only {
    return Err(UnsupportedOperation("cannot ingest into read-only index"))
  }
  if chunk.workspace_id != self.workspace_id {
    return Err(
      WorkspaceScopeError(
        "chunk workspace " + chunk.workspace_id + " does not match " + self.workspace_id,
      ),
    )
  }
  if chunk.chunk_id.length() == 0 {
    return Err(InvalidInput("chunk_id must not be empty"))
  }
  let san = sanitize_ingested_chunk(chunk.body, chunk.trust_class)

  match self.db.exec("BEGIN IMMEDIATE;") {
    Err(e) => return Err(e)
    Ok(_) => ()
  }
  let tx_res = self.rag_upsert_chunk_in_tx(chunk, san, edges)
  match tx_res {
    Err(e) => {
      ignore(self.db.exec("ROLLBACK;"))
      return Err(e)
    }
    Ok(_) => ()
  }
  let next_gen = if chunk.generation > self.snapshot_generation {
    chunk.generation
  } else {
    self.snapshot_generation + 1L
  }
  let next_vec_gen = if advance_vector_gen {
    next_gen
  } else {
    self.vector_generation
  }
  let next_grp_gen = if advance_graph_gen {
    next_gen
  } else {
    self.graph_generation
  }
  match self.rag_persist_meta_vals(next_gen, next_vec_gen, next_grp_gen) {
    Err(e) => {
      ignore(self.db.exec("ROLLBACK;"))
      return Err(e)
    }
    Ok(_) => ()
  }
  match self.db.exec("COMMIT;") {
    Err(e) => {
      ignore(self.db.exec("ROLLBACK;"))
      return Err(e)
    }
    Ok(_) => ()
  }
  match self.refresh_cache() {
    Err(e) => return Err(e)
    Ok(_) => Ok(san)
  }
}

///|
fn HybridIndex::rag_upsert_chunk_in_tx(
  self : HybridIndex,
  chunk : ChunkInput,
  san : SanitizedChunk,
  edges : Array[GraphEdgeInput],
) -> Result[Unit, DreamscapeError] {
  let cs = match
    self.db.prepare(
      "INSERT INTO chunks(chunk_id, workspace_id, source_id, source_revision, trust_class, sanitized_body, quarantined, redacted_count, embedding_model, embedding_dims, quant_version, generation) VALUES (?1, ?2, ?3, ?4, ?5, ?6, ?7, ?8, ?9, ?10, ?11, ?12) ON CONFLICT(chunk_id) DO UPDATE SET source_id=excluded.source_id, source_revision=excluded.source_revision, trust_class=excluded.trust_class, sanitized_body=excluded.sanitized_body, quarantined=excluded.quarantined, redacted_count=excluded.redacted_count, embedding_model=excluded.embedding_model, embedding_dims=excluded.embedding_dims, quant_version=excluded.quant_version, generation=excluded.generation;",
    ) {
    Ok(s) => s
    Err(e) => return Err(e)
  }
  defer cs.finalize()
  match cs.bind_text(1, chunk.chunk_id) {
    Err(e) => return Err(e)
    Ok(_) => ()
  }
  match cs.bind_text(2, chunk.workspace_id) {
    Err(e) => return Err(e)
    Ok(_) => ()
  }
  match cs.bind_text(3, chunk.source_id) {
    Err(e) => return Err(e)
    Ok(_) => ()
  }
  match cs.bind_text(4, chunk.source_revision) {
    Err(e) => return Err(e)
    Ok(_) => ()
  }
  match cs.bind_text(5, san.effective_trust_class.label()) {
    Err(e) => return Err(e)
    Ok(_) => ()
  }
  match cs.bind_text(6, san.sanitized_body) {
    Err(e) => return Err(e)
    Ok(_) => ()
  }
  match cs.bind_int64(7, if san.quarantined { 1L } else { 0L }) {
    Err(e) => return Err(e)
    Ok(_) => ()
  }
  match cs.bind_int64(8, san.redacted_secret_count.to_int64()) {
    Err(e) => return Err(e)
    Ok(_) => ()
  }
  match cs.bind_text(9, chunk.embedding_model) {
    Err(e) => return Err(e)
    Ok(_) => ()
  }
  match cs.bind_int64(10, chunk.embedding_dims.to_int64()) {
    Err(e) => return Err(e)
    Ok(_) => ()
  }
  match cs.bind_int64(11, chunk.quant_version.to_int64()) {
    Err(e) => return Err(e)
    Ok(_) => ()
  }
  match cs.bind_int64(12, chunk.generation) {
    Err(e) => return Err(e)
    Ok(_) => ()
  }
  if cs.step() != SQLITE_DONE {
    return Err(StorageError("failed upserting chunk: " + self.db.errmsg()))
  }

  match chunk.int8_vector {
    Some(vec) => {
      let vs = match
        self.db.prepare(
          "INSERT INTO chunk_vectors(chunk_id, workspace_id, model_id, dims, quant_version, int8_vec, sign_sketch, norm_sq, generation) VALUES (?1, ?2, ?3, ?4, ?5, ?6, ?7, ?8, ?9) ON CONFLICT(chunk_id) DO UPDATE SET model_id=excluded.model_id, dims=excluded.dims, quant_version=excluded.quant_version, int8_vec=excluded.int8_vec, sign_sketch=excluded.sign_sketch, norm_sq=excluded.norm_sq, generation=excluded.generation;",
        ) {
        Ok(s) => s
        Err(e) => return Err(e)
      }
      defer vs.finalize()
      let iblob = rag_encode_int8_blob(vec)
      let sblob = rag_encode_sign_blob(vec)
      let nsq = rag_compute_norm_sq(vec)
      match vs.bind_text(1, chunk.chunk_id) {
        Err(e) => return Err(e)
        Ok(_) => ()
      }
      match vs.bind_text(2, chunk.workspace_id) {
        Err(e) => return Err(e)
        Ok(_) => ()
      }
      match vs.bind_text(3, chunk.embedding_model) {
        Err(e) => return Err(e)
        Ok(_) => ()
      }
      match vs.bind_int64(4, chunk.embedding_dims.to_int64()) {
        Err(e) => return Err(e)
        Ok(_) => ()
      }
      match vs.bind_int64(5, chunk.quant_version.to_int64()) {
        Err(e) => return Err(e)
        Ok(_) => ()
      }
      match vs.bind_blob(6, iblob) {
        Err(e) => return Err(e)
        Ok(_) => ()
      }
      match vs.bind_blob(7, sblob) {
        Err(e) => return Err(e)
        Ok(_) => ()
      }
      match vs.bind_int64(8, nsq) {
        Err(e) => return Err(e)
        Ok(_) => ()
      }
      match vs.bind_int64(9, chunk.generation) {
        Err(e) => return Err(e)
        Ok(_) => ()
      }
      if vs.step() != SQLITE_DONE {
        return Err(StorageError("failed upserting chunk_vector: " + self.db.errmsg()))
      }
    }
    None => ()
  }

  if edges.length() > 0 {
    let es = match
      self.db.prepare(
        "INSERT INTO chunk_graph_edges(workspace_id, src_chunk_id, dst_chunk_id, relation, weight_fp, generation) VALUES (?1, ?2, ?3, ?4, ?5, ?6) ON CONFLICT(workspace_id, src_chunk_id, dst_chunk_id, relation) DO UPDATE SET weight_fp=excluded.weight_fp, generation=excluded.generation;",
      ) {
      Ok(s) => s
      Err(e) => return Err(e)
    }
    defer es.finalize()
    for edge in edges {
      if edge.workspace_id != self.workspace_id {
        return Err(WorkspaceScopeError("edge workspace mismatch"))
      }
      es.reset()
      match es.bind_text(1, edge.workspace_id) {
        Err(e) => return Err(e)
        Ok(_) => ()
      }
      match es.bind_text(2, edge.src_chunk_id) {
        Err(e) => return Err(e)
        Ok(_) => ()
      }
      match es.bind_text(3, edge.dst_chunk_id) {
        Err(e) => return Err(e)
        Ok(_) => ()
      }
      match es.bind_text(4, edge.relation) {
        Err(e) => return Err(e)
        Ok(_) => ()
      }
      match es.bind_int64(5, edge.weight_fp.to_int64()) {
        Err(e) => return Err(e)
        Ok(_) => ()
      }
      match es.bind_int64(6, edge.generation) {
        Err(e) => return Err(e)
        Ok(_) => ()
      }
      if es.step() != SQLITE_DONE {
        return Err(StorageError("failed upserting edge: " + self.db.errmsg()))
      }
    }
  }
  Ok(())
}

///|
/// High-throughput batch ingestion inside a single synchronized SQLite transaction
/// with reused prepared statements, followed by a single warm-cache hydration.
pub fn HybridIndex::ingest_batch(
  self : HybridIndex,
  chunks : Array[ChunkInput],
  edges : Array[GraphEdgeInput],
  target_generation : Int64,
) -> Result[Int, DreamscapeError] {
  if self.read_only {
    return Err(UnsupportedOperation("cannot ingest batch into read-only index"))
  }
  match self.db.exec("BEGIN IMMEDIATE;") {
    Err(e) => return Err(e)
    Ok(_) => ()
  }
  let cs = match
    self.db.prepare(
      "INSERT INTO chunks(chunk_id, workspace_id, source_id, source_revision, trust_class, sanitized_body, quarantined, redacted_count, embedding_model, embedding_dims, quant_version, generation) VALUES (?1, ?2, ?3, ?4, ?5, ?6, ?7, ?8, ?9, ?10, ?11, ?12) ON CONFLICT(chunk_id) DO UPDATE SET source_id=excluded.source_id, source_revision=excluded.source_revision, trust_class=excluded.trust_class, sanitized_body=excluded.sanitized_body, quarantined=excluded.quarantined, redacted_count=excluded.redacted_count, embedding_model=excluded.embedding_model, embedding_dims=excluded.embedding_dims, quant_version=excluded.quant_version, generation=excluded.generation;",
    ) {
    Ok(s) => s
    Err(e) => {
      ignore(self.db.exec("ROLLBACK;"))
      return Err(e)
    }
  }
  defer cs.finalize()

  let vs = match
    self.db.prepare(
      "INSERT INTO chunk_vectors(chunk_id, workspace_id, model_id, dims, quant_version, int8_vec, sign_sketch, norm_sq, generation) VALUES (?1, ?2, ?3, ?4, ?5, ?6, ?7, ?8, ?9) ON CONFLICT(chunk_id) DO UPDATE SET model_id=excluded.model_id, dims=excluded.dims, quant_version=excluded.quant_version, int8_vec=excluded.int8_vec, sign_sketch=excluded.sign_sketch, norm_sq=excluded.norm_sq, generation=excluded.generation;",
    ) {
    Ok(s) => s
    Err(e) => {
      ignore(self.db.exec("ROLLBACK;"))
      return Err(e)
    }
  }
  defer vs.finalize()

  let es = match
    self.db.prepare(
      "INSERT INTO chunk_graph_edges(workspace_id, src_chunk_id, dst_chunk_id, relation, weight_fp, generation) VALUES (?1, ?2, ?3, ?4, ?5, ?6) ON CONFLICT(workspace_id, src_chunk_id, dst_chunk_id, relation) DO UPDATE SET weight_fp=excluded.weight_fp, generation=excluded.generation;",
    ) {
    Ok(s) => s
    Err(e) => {
      ignore(self.db.exec("ROLLBACK;"))
      return Err(e)
    }
  }
  defer es.finalize()

  for chunk in chunks {
    if chunk.workspace_id != self.workspace_id {
      ignore(self.db.exec("ROLLBACK;"))
      return Err(WorkspaceScopeError("batch chunk workspace mismatch"))
    }
    let san = sanitize_ingested_chunk(chunk.body, chunk.trust_class)
    cs.reset()
    let bind_ok = (cs.bind_text(1, chunk.chunk_id) is Ok(_)) &&
      (cs.bind_text(2, chunk.workspace_id) is Ok(_)) &&
      (cs.bind_text(3, chunk.source_id) is Ok(_)) &&
      (cs.bind_text(4, chunk.source_revision) is Ok(_)) &&
      (cs.bind_text(5, san.effective_trust_class.label()) is Ok(_)) &&
      (cs.bind_text(6, san.sanitized_body) is Ok(_)) &&
      (cs.bind_int64(7, if san.quarantined { 1L } else { 0L }) is Ok(_)) &&
      (cs.bind_int64(8, san.redacted_secret_count.to_int64()) is Ok(_)) &&
      (cs.bind_text(9, chunk.embedding_model) is Ok(_)) &&
      (cs.bind_int64(10, chunk.embedding_dims.to_int64()) is Ok(_)) &&
      (cs.bind_int64(11, chunk.quant_version.to_int64()) is Ok(_)) &&
      (cs.bind_int64(12, target_generation) is Ok(_))
    if !bind_ok || cs.step() != SQLITE_DONE {
      ignore(self.db.exec("ROLLBACK;"))
      return Err(StorageError("batch chunk insert failed: " + self.db.errmsg()))
    }

    match chunk.int8_vector {
      Some(vec) => {
        let iblob = rag_encode_int8_blob(vec)
        let sblob = rag_encode_sign_blob(vec)
        let nsq = rag_compute_norm_sq(vec)
        vs.reset()
        let v_ok = (vs.bind_text(1, chunk.chunk_id) is Ok(_)) &&
          (vs.bind_text(2, chunk.workspace_id) is Ok(_)) &&
          (vs.bind_text(3, chunk.embedding_model) is Ok(_)) &&
          (vs.bind_int64(4, chunk.embedding_dims.to_int64()) is Ok(_)) &&
          (vs.bind_int64(5, chunk.quant_version.to_int64()) is Ok(_)) &&
          (vs.bind_blob(6, iblob) is Ok(_)) &&
          (vs.bind_blob(7, sblob) is Ok(_)) &&
          (vs.bind_int64(8, nsq) is Ok(_)) &&
          (vs.bind_int64(9, target_generation) is Ok(_))
        if !v_ok || vs.step() != SQLITE_DONE {
          ignore(self.db.exec("ROLLBACK;"))
          return Err(StorageError("batch vector insert failed: " + self.db.errmsg()))
        }
      }
      None => ()
    }
  }

  for edge in edges {
    if edge.workspace_id != self.workspace_id {
      ignore(self.db.exec("ROLLBACK;"))
      return Err(WorkspaceScopeError("batch edge workspace mismatch"))
    }
    es.reset()
    let e_ok = (es.bind_text(1, edge.workspace_id) is Ok(_)) &&
      (es.bind_text(2, edge.src_chunk_id) is Ok(_)) &&
      (es.bind_text(3, edge.dst_chunk_id) is Ok(_)) &&
      (es.bind_text(4, edge.relation) is Ok(_)) &&
      (es.bind_int64(5, edge.weight_fp.to_int64()) is Ok(_)) &&
      (es.bind_int64(6, target_generation) is Ok(_))
    if !e_ok || es.step() != SQLITE_DONE {
      ignore(self.db.exec("ROLLBACK;"))
      return Err(StorageError("batch edge insert failed: " + self.db.errmsg()))
    }
  }

  match
    self.rag_persist_meta_vals(
      target_generation,
      target_generation,
      target_generation,
    ) {
    Err(e) => {
      ignore(self.db.exec("ROLLBACK;"))
      return Err(e)
    }
    Ok(_) => ()
  }
  match self.db.exec("COMMIT;") {
    Err(e) => {
      ignore(self.db.exec("ROLLBACK;"))
      return Err(e)
    }
    Ok(_) => ()
  }
  match self.refresh_cache() {
    Err(e) => return Err(e)
    Ok(_) => Ok(chunks.length())
  }
}

// ============================================================================
// SRC-016 Deterministic Hybrid Search (Hot Path)
// ============================================================================

///|
fn HybridIndex::rag_next_stamp(self : HybridIndex) -> Int {
  let s = self.scratch_stamp_counter + 1
  if s >= 2_000_000_000 {
    for i = 0; i < self.scratch_visited_stamp.length(); i = i + 1 {
      self.scratch_visited_stamp[i] = 0
      self.scratch_rrf_stamp[i] = 0
    }
    self.scratch_stamp_counter = 1
    1
  } else {
    self.scratch_stamp_counter = s
    s
  }
}

///|
fn rag_seq_to_idx_tables(
  seq_to_idx_dense : FixedArray[Int],
  seq_to_idx_map : Map[Int64, Int],
  seq : Int64,
) -> Int {
  if seq >= 0L && seq.to_int() < seq_to_idx_dense.length() {
    seq_to_idx_dense[seq.to_int()]
  } else {
    match seq_to_idx_map.get(seq) {
      Some(idx) => idx
      None => -1
    }
  }
}

///|
fn HybridIndex::rag_run_fts_query_mapped(
  self : HybridIndex,
  single_workspace : Bool,
  seq_matches_id_order : Bool,
  seq_to_idx_dense : FixedArray[Int],
  seq_to_idx_map : Map[Int64, Int],
  fts_expr : String,
  limit : Int,
  out_indices : Array[Int],
) -> Result[Unit, DreamscapeError] {
  if single_workspace && seq_matches_id_order {
    match self.fts_stmt_fast {
      None => return Err(StorageError("fts fast statement not prepared"))
      Some(st) => {
        st.reset()
        defer st.reset()
        match st.bind_text(1, fts_expr) {
          Err(e) => return Err(e)
          Ok(_) => ()
        }
        match st.bind_int64(2, limit.to_int64()) {
          Err(e) => return Err(e)
          Ok(_) => ()
        }
        while true {
          let rc = st.step()
          if rc == SQLITE_ROW {
            let seq = st.col_int64(0)
            let idx = rag_seq_to_idx_tables(seq_to_idx_dense, seq_to_idx_map, seq)
            if idx >= 0 {
              out_indices.push(idx)
            }
          } else if rc == SQLITE_DONE {
            break
          } else {
            return Err(StorageError("fts5 fast step failed: " + self.db.errmsg()))
          }
        }
      }
    }
  } else {
    match self.fts_stmt_ws {
      None => return Err(StorageError("fts workspace statement not prepared"))
      Some(st) => {
        st.reset()
        defer st.reset()
        match st.bind_text(1, fts_expr) {
          Err(e) => return Err(e)
          Ok(_) => ()
        }
        match st.bind_text(2, self.workspace_id) {
          Err(e) => return Err(e)
          Ok(_) => ()
        }
        match st.bind_int64(3, limit.to_int64()) {
          Err(e) => return Err(e)
          Ok(_) => ()
        }
        while true {
          let rc = st.step()
          if rc == SQLITE_ROW {
            let seq = st.col_int64(0)
            let idx = rag_seq_to_idx_tables(seq_to_idx_dense, seq_to_idx_map, seq)
            if idx >= 0 {
              out_indices.push(idx)
            }
          } else if rc == SQLITE_DONE {
            break
          } else {
            return Err(StorageError("fts5 workspace step failed: " + self.db.errmsg()))
          }
        }
      }
    }
  }
  Ok(())
}

///|
fn HybridIndex::rag_vector_search(
  self : HybridIndex,
  qvec : PreparedQueryVector,
  max_comparisons : Int,
  max_results : Int,
  out_indices : Array[Int],
) -> (Int, Int) {
  let n = self.chunks.length()
  let dims = self.vec_dims
  if n == 0 || dims <= 0 || qvec.norm_x100 <= 0L || max_comparisons <= 0 || max_results <= 0 {
    return (0, 0)
  }
  let comp_cap = if max_comparisons > RAG_MAX_VECTOR_COMPARISONS {
    RAG_MAX_VECTOR_COMPARISONS
  } else {
    max_comparisons
  }
  let res_cap = if max_results > RAG_MAX_BRANCH_RESULTS {
    RAG_MAX_BRANCH_RESULTS
  } else {
    max_results
  }

  let compat = self.vec_compatible
  let sigs = self.sign_sketches
  let ham = self.scratch_hamming
  let hist = self.scratch_hist
  let shortlist = self.scratch_shortlist
  let words = self.sign_words_per_vec

  // Clear Hamming histogram (size dims + 1, e.g. 65 ints)
  for d = 0; d <= dims; d = d + 1 {
    hist[d] = 0
  }

  // Stage 1: Binary sign sketch Hamming scan over all compatible chunks
  let mut eligible = 0
  if words == 1 {
    let q0 = qvec.sign_words[0]
    if self.all_vectors_compatible {
      eligible = n
      for i = 0; i < n; i = i + 1 {
        let mut x = q0 ^ sigs[i]
        x = x - ((x >> 1) & 0x5555555555555555UL)
        x = (x & 0x3333333333333333UL) + ((x >> 2) & 0x3333333333333333UL)
        x = (x + (x >> 4)) & 0x0f0f0f0f0f0f0f0fUL
        let dist = ((x * 0x0101010101010101UL) >> 56).reinterpret_as_int64().to_int()
        ham[i] = dist
        hist[dist] = hist[dist] + 1
      }
    } else {
      for i = 0; i < n; i = i + 1 {
        if compat[i] {
          let dist = rag_popcount64(q0 ^ sigs[i])
          ham[i] = dist
          hist[dist] = hist[dist] + 1
          eligible = eligible + 1
        } else {
          ham[i] = dims + 1
        }
      }
    }
  } else if words == 2 {
    let q0 = qvec.sign_words[0]
    let q1 = qvec.sign_words[1]
    for i = 0; i < n; i = i + 1 {
      if compat[i] {
        let off = i << 1
        let dist = rag_popcount64(q0 ^ sigs[off]) +
          rag_popcount64(q1 ^ sigs[off + 1])
        ham[i] = dist
        hist[dist] = hist[dist] + 1
        eligible = eligible + 1
      } else {
        ham[i] = dims + 1
      }
    }
  } else {
    let qw = qvec.sign_words
    for i = 0; i < n; i = i + 1 {
      if compat[i] {
        let off = i * words
        let mut dist = 0
        for w = 0; w < words; w = w + 1 {
          dist = dist + rag_popcount64(qw[w] ^ sigs[off + w])
        }
        ham[i] = dist
        hist[dist] = hist[dist] + 1
        eligible = eligible + 1
      } else {
        ham[i] = dims + 1
      }
    }
  }

  if eligible == 0 {
    return (0, 0)
  }

  // Select exact deterministic shortlist of size min(eligible, comp_cap) via histogram cutoff.
  // Because `i = 0 ..< n` is strictly sorted by ascending `chunk_id`, boundary ties break
  // deterministically by ascending `chunk_id` with zero sorting overhead.
  let target_shortlist = if eligible < comp_cap { eligible } else { comp_cap }
  let mut cutoff = dims
  let mut below_count = 0
  for d = 0; d <= dims; d = d + 1 {
    if below_count + hist[d] >= target_shortlist {
      cutoff = d
      break
    }
    below_count = below_count + hist[d]
  }
  let mut boundary_quota = target_shortlist - below_count
  let mut sl_len = 0
  for i = 0; i < n; i = i + 1 {
    let d = ham[i]
    if d < cutoff {
      shortlist[sl_len] = i
      sl_len = sl_len + 1
    } else if d == cutoff && boundary_quota > 0 {
      shortlist[sl_len] = i
      sl_len = sl_len + 1
      boundary_quota = boundary_quota - 1
    }
  }

  // Stage 2: Exact fixed-point Int8 Cosine rerank over shortlisted candidates (<= 1,024)
  let qvals = qvec.values
  let qnorm = qvec.norm_x100
  let vints = self.vec_ints
  let vnorms = self.vec_norm_x100
  let top_idx = self.scratch_top_idx
  let top_score = self.scratch_top_score
  let mut top_len = 0
  let mut comparisons = 0

  for s = 0; s < sl_len; s = s + 1 {
    let idx = shortlist[s]
    let vnorm = vnorms[idx]
    if vnorm <= 0L {
      continue
    }
    let base = idx * dims
    let mut dot = 0
    let mut d = 0
    while d + 4 <= dims {
      dot = dot +
        qvals[d] * vints[base + d] +
        qvals[d + 1] * vints[base + d + 1] +
        qvals[d + 2] * vints[base + d + 2] +
        qvals[d + 3] * vints[base + d + 3]
      d = d + 4
    }
    while d < dims {
      dot = dot + qvals[d] * vints[base + d]
      d = d + 1
    }
    comparisons = comparisons + 1

    let denom = qnorm * vnorm
    if denom <= 0L {
      continue
    }
    let raw_cos = (dot.to_int64() * 10_000_000_000L) / denom
    let cos_fp = if raw_cos > 1_000_000L {
      1_000_000L
    } else if raw_cos < -1_000_000L {
      -1_000_000L
    } else {
      raw_cos
    }

    // Maintain sorted top-K (descending cos_fp, tie-break ascending idx == ascending chunk_id)
    if top_len == res_cap {
      let worst_sc = top_score[top_len - 1]
      if cos_fp < worst_sc || (cos_fp == worst_sc && idx >= top_idx[top_len - 1]) {
        continue
      }
    }
    let mut ins = if top_len < res_cap {
      let p = top_len
      top_len = top_len + 1
      p
    } else {
      top_len - 1
    }
    while ins > 0 {
      let prev_sc = top_score[ins - 1]
      let prev_idx = top_idx[ins - 1]
      if cos_fp > prev_sc || (cos_fp == prev_sc && idx < prev_idx) {
        top_score[ins] = prev_sc
        top_idx[ins] = prev_idx
        ins = ins - 1
      } else {
        break
      }
    }
    top_score[ins] = cos_fp
    top_idx[ins] = idx
  }

  for i = 0; i < top_len; i = i + 1 {
    out_indices.push(top_idx[i])
  }
  (sl_len, comparisons)
}

///|
fn HybridIndex::rag_graph_expand_1hop(
  self : HybridIndex,
  seed_indices : Array[Int],
  max_visited : Int,
  max_results : Int,
  stamp : Int,
  out_indices : Array[Int],
) -> Int {
  if seed_indices.length() == 0 || max_visited <= 0 || max_results <= 0 {
    return 0
  }
  let visit_cap = if max_visited > RAG_MAX_GRAPH_VISITED {
    RAG_MAX_GRAPH_VISITED
  } else {
    max_visited
  }
  let res_cap = if max_results > RAG_MAX_BRANCH_RESULTS {
    RAG_MAX_BRANCH_RESULTS
  } else {
    max_results
  }

  let offsets = self.adj_offsets
  let targets = self.adj_targets
  let weights = self.adj_weights
  let vstamp = self.scratch_visited_stamp
  let gscore = self.scratch_graph_score

  let discovered : Array[Int] = []
  let mut visited_count = 0L

  for s_rank = 0; s_rank < seed_indices.length(); s_rank = s_rank + 1 {
    if visited_count >= visit_cap.to_int64() {
      break
    }
    let u = seed_indices[s_rank]
    let seed_weight = rrf_contribution(s_rank + 1).to_int64()
    let start = offsets[u]
    let end = offsets[u + 1]
    for e = start; e < end; e = e + 1 {
      let v = targets[e]
      if v == u {
        continue
      }
      let edge_contrib = (weights[e].to_int64() * seed_weight) / 1_000_000L + 1L
      if vstamp[v] == stamp {
        // Already visited in this query: accumulate deterministic score without consuming new visit budget
        gscore[v] = gscore[v] + edge_contrib
      } else {
        // Enforce formal kernel hop/visit budget (`SRC-040` / `SRC-016`)
        let (admitted, _next_hop, next_used) = @proofs.admit_graph_expansion(
          0L,
          1L,
          visited_count,
          visit_cap.to_int64(),
          1L,
        )
        if !admitted {
          break
        }
        visited_count = next_used
        vstamp[v] = stamp
        gscore[v] = edge_contrib
        discovered.push(v)
      }
    }
  }

  // Deterministic sort: graph score DESC, dense cache idx ASC (== chunk_id ASC)
  discovered.sort_by(fn(a, b) {
    let sa = gscore[a]
    let sb = gscore[b]
    if sa != sb {
      sb.compare(sa)
    } else {
      a.compare(b)
    }
  })

  let take = if discovered.length() < res_cap {
    discovered.length()
  } else {
    res_cap
  }
  for i = 0; i < take; i = i + 1 {
    out_indices.push(discovered[i])
  }
  visited_count.to_int()
}

///|
/// Runs deterministic bounded hybrid retrieval across lexical (SQLite FTS5 BM25),
/// vector (binary Hamming shortlist -> int8 cosine rerank), and 1-hop graph
/// expansion, fused via exact fixed-point RRF (`k = 60`) with deduplication,
/// per-branch provenance, stale branch degradation, and ascending `chunk_id`
/// tie-breaking (`SRC-016`).
pub fn HybridIndex::search(
  self : HybridIndex,
  query : HybridQuery,
) -> Result[HybridSearchResult, DreamscapeError] {
  // 1. Workspace & vector profile dimension validation
  if query.workspace_id != self.workspace_id {
    return Err(
      WorkspaceScopeError(
        "query workspace " + query.workspace_id + " does not match " + self.workspace_id,
      ),
    )
  }
  match query.query_vector {
    Some(qv) =>
      if qv.dims != self.profile.dims {
        return Err(
          InvalidInput(
            "query vector dims " +
            qv.dims.to_string() +
            " != active profile dims " +
            self.profile.dims.to_string(),
          ),
        )
      }
    None => ()
  }

  let degraded : Array[String] = []
  let max_lex = if query.max_lexical_results > RAG_MAX_BRANCH_RESULTS {
    RAG_MAX_BRANCH_RESULTS
  } else if query.max_lexical_results < 0 {
    0
  } else {
    query.max_lexical_results
  }
  let max_vec_res = if query.max_vector_results > RAG_MAX_BRANCH_RESULTS {
    RAG_MAX_BRANCH_RESULTS
  } else if query.max_vector_results < 0 {
    0
  } else {
    query.max_vector_results
  }
  let max_graph_res = if query.max_graph_results > RAG_MAX_BRANCH_RESULTS {
    RAG_MAX_BRANCH_RESULTS
  } else if query.max_graph_results < 0 {
    0
  } else {
    query.max_graph_results
  }

  // 2. Pin ONE SQLite read transaction (`BEGIN DEFERRED ... COMMIT`) across
  //    snapshot metadata check, conditional cache hydration, AND FTS5 lexical
  //    query so hybrid retrieval can NEVER mix FTS5 rows from generation G+1
  //    with cached vector/graph state from generation G (`Sol High #11`).
  match self.db.exec("BEGIN DEFERRED;") {
    Err(e) => return Err(e)
    Ok(_) => ()
  }

  let (live_cv, live_pid, live_snap_gen, live_vec_gen, live_grp_gen) = match
    self.rag_read_meta_in_tx() {
    Err(e) => {
      ignore(self.db.exec("ROLLBACK;"))
      return Err(e)
    }
    Ok(m) => m
  }

  if query.expected_generation > 0L && query.expected_generation != live_snap_gen {
    ignore(self.db.exec("ROLLBACK;"))
    return Err(
      StaleGeneration(
        "requested generation " +
        query.expected_generation.to_string() +
        " != index snapshot generation " +
        live_snap_gen.to_string(),
      ),
    )
  }

  let cache_matches = self.cache_loaded &&
    self.cache_generation == live_snap_gen &&
    self.cache_vector_generation == live_vec_gen &&
    self.cache_graph_generation == live_grp_gen &&
    self.vec_dims == self.profile.dims

  let pending_snap : RagCacheSnapshot? = if !cache_matches {
    match
      self.rag_hydrate_snapshot_in_tx(
        live_cv,
        live_pid,
        live_snap_gen,
        live_vec_gen,
        live_grp_gen,
      ) {
      Err(e) => {
        ignore(self.db.exec("ROLLBACK;"))
        return Err(e)
      }
      Ok(snap) => Some(snap)
    }
  } else {
    None
  }

  // 2b. Lexical branch (SQLite FTS5 BM25, max 64) inside the EXACT SAME pinned
  //     read snapshot as metadata and cache hydration.
  let lex_hits : Array[Int] = []
  let active_chunk_len = match pending_snap {
    Some(s) => s.chunks.length()
    None => self.chunks.length()
  }
  if query.enable_lexical && max_lex > 0 && active_chunk_len > 0 {
    let (sw, sm, sdense, smap) = match pending_snap {
      Some(s) =>
        (
          s.single_workspace,
          s.seq_matches_id_order,
          s.seq_to_idx_dense,
          s.seq_to_idx_map,
        )
      None =>
        (
          self.single_workspace,
          self.seq_matches_id_order,
          self.seq_to_idx_dense,
          self.seq_to_idx_map,
        )
    }
    let tokens = rag_extract_query_tokens(query.lexical_query)
    if tokens.length() > 0 {
      let and_expr = rag_join_fts5_tokens(tokens, false)
      match
        self.rag_run_fts_query_mapped(sw, sm, sdense, smap, and_expr, max_lex, lex_hits) {
        Err(e) => {
          ignore(self.db.exec("ROLLBACK;"))
          return Err(e)
        }
        Ok(_) => ()
      }
      // Deterministic OR fallback if multi-term AND matched nothing
      if lex_hits.length() == 0 && tokens.length() > 1 {
        let or_expr = rag_join_fts5_tokens(tokens, true)
        match
          self.rag_run_fts_query_mapped(
            sw,
            sm,
            sdense,
            smap,
            or_expr,
            max_lex,
            lex_hits,
          ) {
          Err(e) => {
            ignore(self.db.exec("ROLLBACK;"))
            return Err(e)
          }
          Ok(_) => ()
        }
      }
    }
  }

  match self.db.exec("COMMIT;") {
    Err(e) => {
      ignore(self.db.exec("ROLLBACK;"))
      return Err(e)
    }
    Ok(_) => ()
  }

  // Publish refreshed cache state and generation labels ONLY after COMMIT succeeds.
  match pending_snap {
    Some(snap) => self.rag_publish_cache_snapshot(snap)
    None => ()
  }

  // 3. Vector branch (Binary Hamming shortlist -> Int8 Cosine rerank, max 1,024 comparisons, max 64)
  let vec_hits : Array[Int] = []
  let mut vec_shortlist_count = 0
  let mut vec_comparisons = 0
  if query.enable_vector {
    if self.vector_generation != self.snapshot_generation {
      degraded.push("vector")
    } else {
      match query.query_vector {
        Some(qv) => {
          let (sl, cmp) = self.rag_vector_search(
            qv,
            query.max_vector_comparisons,
            max_vec_res,
            vec_hits,
          )
          vec_shortlist_count = sl
          vec_comparisons = cmp
        }
        None => ()
      }
    }
  }

  // 4. 1-Hop Graph branch (max 128 visited nodes, max 64 results)
  let graph_hits : Array[Int] = []
  let mut graph_visited = 0
  let seed_stamp = self.rag_next_stamp()
  let stamp = self.rag_next_stamp()
  if query.enable_graph {
    if self.graph_generation != self.snapshot_generation {
      degraded.push("graph")
    } else {
      let seeds : Array[Int] = []
      // Zero-allocation seed deduplication using `scratch_rrf_stamp` with `seed_stamp`
      let sstamp = self.scratch_rrf_stamp
      for sid in query.seed_chunk_ids {
        match self.id_to_idx.get(sid) {
          Some(idx) =>
            if sstamp[idx] != seed_stamp {
              sstamp[idx] = seed_stamp
              seeds.push(idx)
            }
          None => ()
        }
      }
      let max_auto_seeds = 16
      let mut i = 0
      while i < max_auto_seeds && (i < lex_hits.length() || i < vec_hits.length()) {
        if i < lex_hits.length() {
          let idx = lex_hits[i]
          if sstamp[idx] != seed_stamp {
            sstamp[idx] = seed_stamp
            seeds.push(idx)
          }
        }
        if i < vec_hits.length() {
          let idx = vec_hits[i]
          if sstamp[idx] != seed_stamp {
            sstamp[idx] = seed_stamp
            seeds.push(idx)
          }
        }
        i = i + 1
      }
      graph_visited = self.rag_graph_expand_1hop(
        seeds,
        query.max_graph_visited,
        max_graph_res,
        stamp,
        graph_hits,
      )
    }
  }

  // 5. Deterministic Fixed-Point Reciprocal Rank Fusion (k = 60, scale = 1_000_000)
  // Deduplicates across branches and tracks exact per-branch 1-based ranks.
  let rrf_stamp = self.scratch_rrf_stamp
  let rrf_score = self.scratch_rrf_score
  let rrf_lex = self.scratch_rrf_lex_rank
  let rrf_vec = self.scratch_rrf_vec_rank
  let rrf_grp = self.scratch_rrf_graph_rank
  let touched = self.scratch_rrf_touched
  let mut touched_len = 0

  for r = 0; r < lex_hits.length(); r = r + 1 {
    let idx = lex_hits[r]
    let rank = r + 1
    let contrib = rrf_contribution(rank)
    if rrf_stamp[idx] != stamp {
      rrf_stamp[idx] = stamp
      rrf_score[idx] = contrib
      rrf_lex[idx] = rank
      rrf_vec[idx] = 0
      rrf_grp[idx] = 0
      touched[touched_len] = idx
      touched_len = touched_len + 1
    } else if rrf_lex[idx] == 0 {
      rrf_lex[idx] = rank
      rrf_score[idx] = rrf_score[idx] + contrib
    }
  }

  for r = 0; r < vec_hits.length(); r = r + 1 {
    let idx = vec_hits[r]
    let rank = r + 1
    let contrib = rrf_contribution(rank)
    if rrf_stamp[idx] != stamp {
      rrf_stamp[idx] = stamp
      rrf_score[idx] = contrib
      rrf_lex[idx] = 0
      rrf_vec[idx] = rank
      rrf_grp[idx] = 0
      touched[touched_len] = idx
      touched_len = touched_len + 1
    } else if rrf_vec[idx] == 0 {
      rrf_vec[idx] = rank
      rrf_score[idx] = rrf_score[idx] + contrib
    }
  }

  for r = 0; r < graph_hits.length(); r = r + 1 {
    let idx = graph_hits[r]
    let rank = r + 1
    let contrib = rrf_contribution(rank)
    if rrf_stamp[idx] != stamp {
      rrf_stamp[idx] = stamp
      rrf_score[idx] = contrib
      rrf_lex[idx] = 0
      rrf_vec[idx] = 0
      rrf_grp[idx] = rank
      touched[touched_len] = idx
      touched_len = touched_len + 1
    } else if rrf_grp[idx] == 0 {
      rrf_grp[idx] = rank
      rrf_score[idx] = rrf_score[idx] + contrib
    }
  }

  // Sort touched indices in place via insertion sort (touched_len <= 192; very fast & zero alloc)
  // Order: rrf_score DESC, dense cache idx ASC (== lexicographical chunk_id ASC)
  for i = 1; i < touched_len; i = i + 1 {
    let key_idx = touched[i]
    let key_sc = rrf_score[key_idx]
    let mut j = i - 1
    while j >= 0 {
      let cur_idx = touched[j]
      let cur_sc = rrf_score[cur_idx]
      if key_sc > cur_sc || (key_sc == cur_sc && key_idx < cur_idx) {
        touched[j + 1] = cur_idx
        j = j - 1
      } else {
        break
      }
    }
    touched[j + 1] = key_idx
  }

  let limit = if query.top_k <= 0 {
    0
  } else if query.top_k < touched_len {
    query.top_k
  } else {
    touched_len
  }

  let hits : Array[HybridHit] = []
  for i = 0; i < limit; i = i + 1 {
    let idx = touched[i]
    let rec = self.chunks[idx]
    let branches : Array[String] = []
    if rrf_lex[idx] > 0 {
      branches.push("lexical")
    }
    if rrf_vec[idx] > 0 {
      branches.push("vector")
    }
    if rrf_grp[idx] > 0 {
      branches.push("graph")
    }
    hits.push({
      workspace_id: rec.workspace_id,
      chunk_id: rec.chunk_id,
      source_id: rec.source_id,
      source_revision: rec.source_revision,
      trust_class: rec.trust_class,
      sanitized_body: rec.sanitized_body,
      quarantined: rec.quarantined,
      embedding_model: rec.embedding_model,
      embedding_dims: rec.embedding_dims,
      quant_version: rec.quant_version,
      generation: rec.generation,
      rrf_score: rrf_score[idx],
      branches,
      lexical_rank: rrf_lex[idx],
      vector_rank: rrf_vec[idx],
      graph_rank: rrf_grp[idx],
    })
  }

  Ok({
    workspace_id: self.workspace_id,
    snapshot_generation: self.snapshot_generation,
    vector_generation: self.vector_generation,
    graph_generation: self.graph_generation,
    hits,
    degraded_branches: degraded,
    incompatible_vector_count: self.rebuild_queue.length(),
    lexical_candidates: lex_hits.length(),
    vector_shortlist_count: vec_shortlist_count,
    vector_comparisons: vec_comparisons,
    vector_candidates: vec_hits.length(),
    graph_visited_nodes: graph_visited,
    graph_candidates: graph_hits.length(),
  })
}

// ============================================================================
// SRC-019 Pinned 10,000-Chunk Hot Query Benchmark
// ============================================================================

///|
fn rag_xorshift64(state : Ref[UInt64]) -> UInt64 {
  let mut x = state.val
  x = x ^ (x << 13)
  x = x ^ (x >> 7)
  x = x ^ (x << 17)
  state.val = x
  x
}

///|
fn rag_pad5(n : Int) -> String {
  let s = n.to_string()
  let sb = StringBuilder()
  let mut pad = 5 - s.length()
  while pad > 0 {
    sb.write_char('0')
    pad = pad - 1
  }
  sb.write_string(s)
  sb.to_string()
}

///|
fn rag_percentile_us(sorted : Array[Int64], pct : Int) -> Int64 {
  let n = sorted.length()
  if n == 0 {
    return 0L
  }
  let mut idx = (n * pct + 99) / 100 - 1
  if idx < 0 {
    idx = 0
  }
  if idx >= n {
    idx = n - 1
  }
  sorted[idx]
}

///|
fn rag_ns_to_us_ceil(ns : Int64) -> Int64 {
  if ns <= 0L {
    0L
  } else {
    (ns + 999L) / 1000L
  }
}

///|
fn rag_cleanup_sqlite_sidecars(path : String) -> Unit {
  ignore(remove_file(path))
  ignore(remove_file(path + "-wal"))
  ignore(remove_file(path + "-shm"))
}

///|
/// Runs the pinned `SRC-019` 10,000-chunk hybrid RAG benchmark across a verified
/// tmpfs hot projection and an identical warm SSD database, measuring and
/// separating:
/// - Hot memory-resident tmpfs query latency (`hot_p50_us`, `hot_p95_us`, `hot_p99_us`)
/// - Warm SSD query latency (`warm_ssd_p50_us`, `warm_ssd_p95_us`, `warm_ssd_p99_us`)
/// - Cold open + warm cache hydration latency (`cold_open_tmpfs_us`, `cold_open_ssd_us`)
/// - Synchronized SSD durable commit latency (`durable_write_commit_us`)
/// Never mixes cold open, SSD fallback, or write latency into the hot percentile.
pub fn run_hot_rag_benchmark(
  tmpfs_db_path : String,
  ssd_db_path : String,
  num_chunks? : Int = 10000,
  num_queries? : Int = 500,
  require_verified_filesystems? : Bool = false,
  source_identity? : String = "",
) -> Result[HotRagBenchmarkReport, DreamscapeError] {
  if num_chunks <= 0 || num_queries <= 0 {
    return Err(InvalidInput("num_chunks and num_queries must be positive"))
  }
  let workspace_id = "ws-bench-src019"
  let profile = VectorProfile::default()
  let dims = profile.dims
  let num_topics = 64

  // Clean any stale DB files at benchmark paths
  rag_cleanup_sqlite_sidecars(ssd_db_path)
  rag_cleanup_sqlite_sidecars(tmpfs_db_path)

  // Ensure parent dirs exist and verify whether tmpfs_db_path resides on tmpfs
  let tmpfs_parent = parent_dir(tmpfs_db_path)
  if tmpfs_parent.length() > 0 && tmpfs_parent != "." {
    match mkdir_p(tmpfs_parent, mode=0o755) {
      Err(e) => return Err(e)
      Ok(_) => ()
    }
  }
  let ssd_parent = parent_dir(ssd_db_path)
  if ssd_parent.length() > 0 && ssd_parent != "." {
    match mkdir_p(ssd_parent, mode=0o755) {
      Err(e) => return Err(e)
      Ok(_) => ()
    }
  }
  // Verify BOTH the tmpfs leg (`is_tmpfs`) AND the SSD leg (concrete named
  // persistent filesystem such as btrfs/ext4/xfs/zfs/apfs — strictly rejecting
  // tmpfs, ramfs, hugetlbfs, overlayfs, and unknown magics — `Sol L1`).
  let tmpfs_stat_target = if tmpfs_parent.length() > 0 { tmpfs_parent } else { "." }
  let ssd_stat_target = if ssd_parent.length() > 0 { ssd_parent } else { "." }
  let (tmpfs_verified, tmpfs_fs_magic, tmpfs_dev_id, tmpfs_fs_name) = match
    stat_mount(tmpfs_stat_target) {
    Ok(ms) =>
      (
        ms.is_tmpfs && ms.fs_magic == TMPFS_MAGIC,
        ms.fs_magic,
        ms.dev_id,
        fs_magic_name(ms.fs_magic),
      )
    Err(_) => (false, 0L, 0L, "unknown")
  }
  let (ssd_verified, ssd_fs_magic, ssd_dev_id, ssd_fs_name) = match
    stat_mount(ssd_stat_target) {
    Ok(ms) =>
      (
        !ms.is_tmpfs && is_verified_persistent_fs_magic(ms.fs_magic),
        ms.fs_magic,
        ms.dev_id,
        fs_magic_name(ms.fs_magic),
      )
    Err(_) => (false, 0L, 0L, "unknown")
  }
  if require_verified_filesystems && (!tmpfs_verified || !ssd_verified) {
    return Err(
      InvalidInput(
        "benchmark filesystem verification failed: tmpfs_verified=" +
        tmpfs_verified.to_string() +
        " tmpfs_fs=" +
        tmpfs_fs_name +
        " ssd_verified=" +
        ssd_verified.to_string() +
        " ssd_fs=" +
        ssd_fs_name,
      ),
    )
  }
  let bin_sha = match self_binary_sha256_hex() {
    Ok(h) => h
    Err(_) => "unavailable"
  }
  let source_digest = sha256_hex(
    "libs/ramdisk/hybrid_rag.mbt|" +
    RAG_DEFAULT_CORPUS_VERSION +
    "|" +
    RAG_DEFAULT_PROFILE_ID +
    "|" +
    profile.model_id +
    "|" +
    dims.to_string() +
    "|" +
    profile.quant_version.to_string() +
    "|" +
    num_chunks.to_string() +
    "|" +
    num_queries.to_string(),
  )
  let effective_source_identity = if source_identity.length() > 0 {
    source_identity
  } else {
    "libs/ramdisk/hybrid_rag.mbt@" +
    RAG_DEFAULT_CORPUS_VERSION +
    ":" +
    RAG_DEFAULT_PROFILE_ID +
    ":binary_sha256=" +
    bin_sha +
    ":source_digest=" +
    source_digest +
    ":tmpfs_fs=" +
    tmpfs_fs_name +
    ":tmpfs_magic=" +
    tmpfs_fs_magic.to_string() +
    ":tmpfs_dev=" +
    tmpfs_dev_id.to_string() +
    ":ssd_fs=" +
    ssd_fs_name +
    ":ssd_magic=" +
    ssd_fs_magic.to_string() +
    ":ssd_dev=" +
    ssd_dev_id.to_string()
  }

  // Deterministic vocabulary across 64 domain topics + 16 facet tags
  let topic_words : FixedArray[String] = [
    "sqlite", "ramdisk", "wal", "checkpoint", "lease", "broker", "compaction", "authority",
    "receipt", "ontology", "taxonomy", "graphify", "bm25", "hamming", "cosine", "quantize",
    "tmpfs", "btrfs", "snapshot", "generation", "fsync", "rename", "manifest", "quarantine",
    "sanitizer", "lineage", "provenance", "rrf", "admit", "quota", "pressure", "headroom",
    "telemetry", "meminfo", "cgroup", "oomd", "worktree", "cell", "ledger", "mars",
    "kernel", "proof", "invariant", "contract", "cycle", "dag", "bfs", "adjacency",
    "sketch", "rerank", "shortlist", "projection", "fallback", "cutover", "recovery", "backup",
    "hmac", "sha256", "epoch", "freshness", "token", "prefix", "tier0", "tier3",
  ]
  let facet_words : FixedArray[String] = [
    "alpha", "beta", "gamma", "delta", "epsilon", "zeta", "eta", "theta",
    "iota", "kappa", "lambda", "mu", "nu", "xi", "omicron", "sigma",
  ]

  let rng : Ref[UInt64] = { val: 0x5E10_4E10_C0DE_0019UL }

  // Deterministic topic centroids in [-96, +96]
  let centroids : Array[FixedArray[Int]] = []
  for t = 0; t < num_topics; t = t + 1 {
    let c : FixedArray[Int] = FixedArray::make(dims, 0)
    for d = 0; d < dims; d = d + 1 {
      let r = (rag_xorshift64(rng) % 193UL).reinterpret_as_int64().to_int() - 96
      c[d] = r
    }
    centroids.push(c)
  }

  // 1. Seed the fixed corpus on SSD and export a verified SQLite Online Backup to tmpfs
  let build_t0 = clock_monotonic_ns()
  let ssd_writer = match HybridIndex::open(ssd_db_path, workspace_id, profile~) {
    Ok(idx) => idx
    Err(e) => return Err(e)
  }

  let chunk_inputs : Array[ChunkInput] = []
  let edge_inputs : Array[GraphEdgeInput] = []
  for i = 0; i < num_chunks; i = i + 1 {
    let cid = "chunk-" + rag_pad5(i)
    let topic_a = i % num_topics
    let topic_b = (i / num_topics + topic_a * 7 + 3) % num_topics
    let facet = (i / 13) % facet_words.length()
    let bucket = "grp" + (i % 128).to_string()
    let body = topic_words[topic_a] +
      " " +
      topic_words[topic_b] +
      " " +
      facet_words[facet] +
      " " +
      bucket +
      " doc" +
      i.to_string()

    let base_c = centroids[topic_a]
    let vec : FixedArray[Int] = FixedArray::make(dims, 0)
    for d = 0; d < dims; d = d + 1 {
      let noise = (rag_xorshift64(rng) % 41UL).reinterpret_as_int64().to_int() - 20
      vec[d] = rag_clamp_int8(base_c[d] + noise)
    }

    chunk_inputs.push({
      workspace_id,
      chunk_id: cid,
      source_id: "src-" + topic_words[topic_a],
      source_revision: "rev-1",
      trust_class: UntrustedEvidence,
      body,
      embedding_model: profile.model_id,
      embedding_dims: dims,
      quant_version: profile.quant_version,
      int8_vector: Some(vec),
      generation: 1L,
    })

    // 2 deterministic 1-hop graph neighbors per chunk (intra-topic + cross-topic)
    if num_chunks > 2 {
      let dst1 = (i + num_topics) % num_chunks
      let dst2 = (i * 37 + 11) % num_chunks
      if dst1 != i {
        edge_inputs.push({
          workspace_id,
          src_chunk_id: cid,
          dst_chunk_id: "chunk-" + rag_pad5(dst1),
          relation: "same_topic",
          weight_fp: 900_000,
          generation: 1L,
        })
      }
      if dst2 != i && dst2 != dst1 {
        edge_inputs.push({
          workspace_id,
          src_chunk_id: cid,
          dst_chunk_id: "chunk-" + rag_pad5(dst2),
          relation: "references",
          weight_fp: 700_000,
          generation: 1L,
        })
      }
    }
  }

  match ssd_writer.ingest_batch(chunk_inputs, edge_inputs, 1L) {
    Err(e) => {
      ssd_writer.close()
      return Err(e)
    }
    Ok(_) => ()
  }

  // Export immutable verified projection to tmpfs via SQLite Online Backup API
  match ssd_writer.export_projection(tmpfs_db_path) {
    Err(e) => {
      ssd_writer.close()
      return Err(e)
    }
    Ok(_) => ()
  }
  ssd_writer.close()
  let build_t1 = clock_monotonic_ns()
  let corpus_build_ms = (build_t1 - build_t0) / 1_000_000L

  // 2. Separately measure COLD OPEN + warm cache hydration on tmpfs and SSD
  let open_tmpfs_t0 = clock_monotonic_ns()
  let hot_index = match
    HybridIndex::open(tmpfs_db_path, workspace_id, profile~, read_only=true) {
    Ok(idx) => idx
    Err(e) => return Err(e)
  }
  let open_tmpfs_t1 = clock_monotonic_ns()
  let cold_open_tmpfs_us = rag_ns_to_us_ceil(open_tmpfs_t1 - open_tmpfs_t0)

  let open_ssd_t0 = clock_monotonic_ns()
  let ssd_index = match
    HybridIndex::open(ssd_db_path, workspace_id, profile~, read_only=true) {
    Ok(idx) => idx
    Err(e) => {
      hot_index.close()
      return Err(e)
    }
  }
  let open_ssd_t1 = clock_monotonic_ns()
  let cold_open_ssd_us = rag_ns_to_us_ceil(open_ssd_t1 - open_ssd_t0)

  let estimated_cache_bytes = hot_index.estimated_cache_bytes()

  // 3. Precompute seeded local hybrid queries (resident query vectors per SRC-019)
  // Mix of selective multi-term AND queries (matching ~10-20 chunks) and broader OR-fallback queries
  let queries : Array[HybridQuery] = []
  for q = 0; q < num_queries; q = q + 1 {
    let t_a = q % num_topics
    let f = q % facet_words.length()
    let lex_q = if q % 4 == 0 {
      // Multi-term rare conjunction triggering deterministic OR fallback
      let t_b = (q * 5 + 3) % num_topics
      topic_words[t_a] + " " + topic_words[t_b] + " " + facet_words[f]
    } else {
      // Selective 2-term domain query matching ~10-15 chunks via FTS5 BM25
      topic_words[t_a] + " " + facet_words[f]
    }
    let base_c = centroids[t_a]
    let qv_raw : FixedArray[Int] = FixedArray::make(dims, 0)
    for d = 0; d < dims; d = d + 1 {
      let jitter = (rag_xorshift64(rng) % 17UL).reinterpret_as_int64().to_int() - 8
      qv_raw[d] = rag_clamp_int8(base_c[d] + jitter)
    }
    let qv = prepare_query_vector(qv_raw)
    queries.push(
      HybridQuery::make(
        workspace_id,
        lex_q,
        expected_generation=1L,
        query_vector=Some(qv),
        top_k=16,
      ),
    )
  }

  // 4. Warmup phase (not timed)
  let warmup_queries = if num_queries < 32 { num_queries } else { 32 }
  for w = 0; w < warmup_queries; w = w + 1 {
    ignore(hot_index.search(queries[w]))
    ignore(ssd_index.search(queries[w]))
  }

  // 5. Measure HOT memory-resident tmpfs query latencies (isolated from cold open & writes)
  let hot_samples : Array[Int64] = []
  let hot_parity_digests : Array[String] = []
  let mut hot_failures = 0
  let mut hot_total_results = 0
  let mut hot_lexical_hits = 0
  let mut hot_vector_hits = 0
  let mut hot_graph_hits = 0

  for q = 0; q < num_queries; q = q + 1 {
    let t0 = clock_monotonic_ns()
    let res = hot_index.search(queries[q])
    let t1 = clock_monotonic_ns()
    hot_samples.push(rag_ns_to_us_ceil(t1 - t0))
    match res {
      Ok(r) => {
        hot_total_results = hot_total_results + r.hits.length()
        hot_lexical_hits = hot_lexical_hits + r.lexical_candidates
        hot_vector_hits = hot_vector_hits + r.vector_candidates
        hot_graph_hits = hot_graph_hits + r.graph_candidates
        if q < 16 {
          let sb = StringBuilder()
          for h in r.hits {
            sb.write_string(h.chunk_id)
            sb.write_char(':')
            sb.write_string(h.rrf_score.to_string())
            sb.write_char(';')
          }
          hot_parity_digests.push(sb.to_string())
        }
      }
      Err(_) => hot_failures = hot_failures + 1
    }
  }

  // 6. Separately measure WARM SSD query latencies on the exact same seeded queries
  let ssd_samples : Array[Int64] = []
  let mut warm_ssd_failures = 0
  let mut parity_ok = true
  for q = 0; q < num_queries; q = q + 1 {
    let t0 = clock_monotonic_ns()
    let res = ssd_index.search(queries[q])
    let t1 = clock_monotonic_ns()
    ssd_samples.push(rag_ns_to_us_ceil(t1 - t0))
    match res {
      Ok(r) =>
        if q < 16 && q < hot_parity_digests.length() {
          let sb = StringBuilder()
          for h in r.hits {
            sb.write_string(h.chunk_id)
            sb.write_char(':')
            sb.write_string(h.rrf_score.to_string())
            sb.write_char(';')
          }
          if sb.to_string() != hot_parity_digests[q] {
            parity_ok = false
          }
        }
      Err(_) => warm_ssd_failures = warm_ssd_failures + 1
    }
  }

  hot_index.close()
  ssd_index.close()

  // 7. Separately measure synchronized DURABLE WRITE commit latency on SSD (WAL + FULL sync)
  let durable_writer = match HybridIndex::open(ssd_db_path, workspace_id, profile~) {
    Ok(idx) => idx
    Err(e) => return Err(e)
  }
  let mut_vec : FixedArray[Int] = FixedArray::make(dims, 16)
  let mut_chunk : ChunkInput = {
    workspace_id,
    chunk_id: "chunk-durable-commit-probe",
    source_id: "src-durable-probe",
    source_revision: "rev-2",
    trust_class: SystemCheckpoint,
    body: "sqlite wal durable commit verification probe",
    embedding_model: profile.model_id,
    embedding_dims: dims,
    quant_version: profile.quant_version,
    int8_vector: Some(mut_vec),
    generation: 2L,
  }
  let san_probe = sanitize_ingested_chunk(mut_chunk.body, mut_chunk.trust_class)
  let dw_t0 = clock_monotonic_ns()
  let dw_res : Result[Unit, DreamscapeError] = match
    durable_writer.db.exec("BEGIN IMMEDIATE;") {
    Err(e) => Err(e)
    Ok(_) =>
      match durable_writer.rag_upsert_chunk_in_tx(mut_chunk, san_probe, []) {
        Err(e) => {
          ignore(durable_writer.db.exec("ROLLBACK;"))
          Err(e)
        }
        Ok(_) =>
          match durable_writer.rag_persist_meta_vals(2L, 2L, 2L) {
            Err(e) => {
              ignore(durable_writer.db.exec("ROLLBACK;"))
              Err(e)
            }
            Ok(_) =>
              match durable_writer.db.exec("COMMIT;") {
                Err(e) => {
                  ignore(durable_writer.db.exec("ROLLBACK;"))
                  Err(e)
                }
                Ok(_) => {
                  durable_writer.snapshot_generation = 2L
                  durable_writer.vector_generation = 2L
                  durable_writer.graph_generation = 2L
                  Ok(())
                }
              }
          }
      }
  }
  let dw_t1 = clock_monotonic_ns()
  durable_writer.close()
  match dw_res {
    Err(e) => return Err(e)
    Ok(_) => ()
  }
  let durable_write_commit_us = rag_ns_to_us_ceil(dw_t1 - dw_t0)

  hot_samples.sort()
  ssd_samples.sort()

  Ok({
    corpus_version: RAG_DEFAULT_CORPUS_VERSION,
    profile_id: RAG_DEFAULT_PROFILE_ID,
    embedding_model: profile.model_id,
    embedding_dims: dims,
    quant_version: profile.quant_version,
    num_chunks,
    num_queries,
    warmup_queries,
    tmpfs_verified,
    ssd_verified,
    tmpfs_fs_name,
    ssd_fs_name,
    source_identity: effective_source_identity,
    hot_p50_us: rag_percentile_us(hot_samples, 50),
    hot_p95_us: rag_percentile_us(hot_samples, 95),
    hot_p99_us: rag_percentile_us(hot_samples, 99),
    hot_min_us: hot_samples[0],
    hot_max_us: hot_samples[hot_samples.length() - 1],
    hot_failures,
    hot_total_results,
    hot_lexical_hits,
    hot_vector_hits,
    hot_graph_hits,
    warm_ssd_p50_us: rag_percentile_us(ssd_samples, 50),
    warm_ssd_p95_us: rag_percentile_us(ssd_samples, 95),
    warm_ssd_p99_us: rag_percentile_us(ssd_samples, 99),
    warm_ssd_failures,
    cold_open_tmpfs_us,
    cold_open_ssd_us,
    durable_write_commit_us,
    corpus_build_ms,
    estimated_cache_bytes,
    ssd_tmpfs_parity_ok: parity_ok,
  })
}
