///|
/// Dedicated native `--release` multicore scaling & parity benchmark driver
/// (`libs/silverfire_mt/cmd/sfmt_bench/`, `Q10-07`).
/// Pure domain-neutral engine benchmark (ZERO crypto or Cardano imports):
/// measures median-of-N warm persistent pool latencies across W in {serial,1,2,4,8,16}
/// for deterministic FIPS 180-4 `Sha256` batches and runs live `nm --defined-only`
/// isolation verification on `selune_mcw`.

///|
#borrow(out)
extern "c" fn ffi_bench_host_info(out : FixedArray[Byte], cap : Int) -> Int = "sfmt_bench_host_info"

///|
#borrow(bin_path, out_stats)
extern "c" fn ffi_bench_nm_scan(
  bin_path : Bytes,
  bin_len : Int,
  out_stats : FixedArray[Int],
) -> Int = "sfmt_bench_nm_scan"

///|
fn json_escape(s : String) -> String {
  let sb = StringBuilder()
  for i = 0; i < s.length(); i = i + 1 {
    let ch = s[i]
    if ch == '"' {
      sb.write_string("\\\"")
    } else if ch == '\\' {
      sb.write_string("\\\\")
    } else if ch == '\n' {
      sb.write_string("\\n")
    } else if ch == '\r' {
      sb.write_string("\\r")
    } else if ch == '\t' {
      sb.write_string("\\t")
    } else {
      sb.write_char(Int::unsafe_to_char(ch.to_int()))
    }
  }
  sb.to_string()
}

///|
fn split_pipe4(s : String) -> (String, String, String, String) {
  let parts : Array[String] = []
  let mut cur = StringBuilder()
  for i = 0; i < s.length(); i = i + 1 {
    let ch = s[i]
    if ch == '|' {
      parts.push(cur.to_string())
      cur = StringBuilder()
    } else {
      cur.write_char(Int::unsafe_to_char(ch.to_int()))
    }
  }
  parts.push(cur.to_string())
  if parts.length() != 4 {
    abort("host info capture failed: unexpected format '\{s}'")
  }
  (parts[0], parts[1], parts[2], parts[3])
}

///|
fn capture_live_host_info() -> (String, String, String, String) {
  let buf : FixedArray[Byte] = FixedArray::make(512, b'\x00')
  let n = ffi_bench_host_info(buf, 512)
  if n <= 0 {
    abort("sfmt_bench_host_info failed (rc=\{n})")
  }
  let raw : FixedArray[Byte] = FixedArray::make(n, b'\x00')
  buf.blit_to(raw, len=n)
  let s = @utf8.decode(raw.unsafe_reinterpret_as_bytes()) catch {
    _ => abort("sfmt_bench_host_info returned invalid UTF-8")
  }
  split_pipe4(s)
}

///|
fn run_live_nm_audit(worker_bin : String) -> (Int, Int, Int, Int, Int) {
  let path_bytes = @utf8.encode(worker_bin)
  let stats : FixedArray[Int] = FixedArray::make(5, 0)
  let rc = ffi_bench_nm_scan(path_bytes, path_bytes.length(), stats)
  let exit_code = stats[0]
  let def_syms = stats[1]
  let verify_syms = stats[2]
  let forbidden = stats[3]
  let lit_sign = stats[4]
  if rc != 0 ||
    exit_code != 0 ||
    def_syms <= 0 ||
    verify_syms <= 0 ||
    forbidden != 0 ||
    lit_sign != 0 {
    abort(
      "FAIL-CLOSED nm isolation audit failed for \{worker_bin}: rc=\{rc} exit=\{exit_code} defined=\{def_syms} verify=\{verify_syms} forbidden=\{forbidden} literal_sign=\{lit_sign}",
    )
  }
  (exit_code, def_syms, verify_syms, forbidden, lit_sign)
}

///|
fn sort_i64(xs : Array[Int64]) -> Unit {
  let n = xs.length()
  for i = 1; i < n; i = i + 1 {
    let key = xs[i]
    let mut j = i - 1
    while j >= 0 && xs[j] > key {
      xs[j + 1] = xs[j]
      j = j - 1
    }
    xs[j + 1] = key
  }
}

///|
fn median_i64(xs : Array[Int64]) -> Int64 {
  let copy = xs.copy()
  sort_i64(copy)
  let n = copy.length()
  if n == 0 {
    0L
  } else if (n & 1) == 1 {
    copy[n / 2]
  } else {
    (copy[n / 2 - 1] + copy[n / 2]) / 2L
  }
}

///|
fn parse_pos_int(s : String) -> Int? {
  if s.length() == 0 {
    return None
  }
  let mut acc = 0
  for i = 0; i < s.length(); i = i + 1 {
    let ch = s[i].to_int()
    if ch < 48 || ch > 57 {
      return None
    }
    acc = acc * 10 + (ch - 48)
  }
  if acc > 0 { Some(acc) } else { None }
}

///|
fn build_sha256_blocks(count : Int, block_bytes : Int) -> Array[Bytes] {
  let items : Array[Bytes] = Array(capacity=count)
  for i = 0; i < count; i = i + 1 {
    let buf = FixedArray::make(block_bytes, b'\x00')
    let seed = (i * 131 + 17) & 0xFF
    for j = 0; j < block_bytes; j = j + 1 {
      buf[j] = ((seed + j * 31) & 0xFF).to_byte()
    }
    items.push(buf.unsafe_reinterpret_as_bytes())
  }
  items
}

///|
fn bench_sha256_workload(
  label : String,
  items : Array[Bytes],
  chunk_size : Int,
  worker_bin : String,
  runs : Int,
  ws : Array[Int],
) -> String {
  let ref_rec = @mt.run_batch_serial(@mt.MtOpKind::Sha256, items).unwrap()
  if ref_rec.first_error_slot != -1 {
    abort("benchmark \{label}: serial reference reported error slot \{ref_rec.first_error_slot}")
  }
  let ref_hex = @mt.sfmt_bytes_to_hex(ref_rec.canonical_digest)

  let serial_us : Array[Int64] = Array(capacity=runs)
  for _r = 0; _r < runs; _r = _r + 1 {
    let t0 = @mt.monotonic_us()
    let rec = @mt.run_batch_serial(@mt.MtOpKind::Sha256, items).unwrap()
    let t1 = @mt.monotonic_us()
    if rec.canonical_digest != ref_rec.canonical_digest {
      abort("benchmark \{label}: serial digest drift")
    }
    serial_us.push(t1 - t0)
  }
  let serial_med = median_i64(serial_us)

  let sb = StringBuilder()
  sb.write_string("  \"\{label}\": {\n")
  sb.write_string("    \"items\": \{items.length()},\n")
  sb.write_string("    \"chunk_size\": \{chunk_size},\n")
  sb.write_string("    \"runs\": \{runs},\n")
  sb.write_string("    \"canonical_digest\": \"\{ref_hex}\",\n")
  sb.write_string("    \"serial_median_us\": \{serial_med},\n")
  sb.write_string("    \"workers\": {\n")

  for wi = 0; wi < ws.length(); wi = wi + 1 {
    let w = ws[wi]
    let pool = @mt.MtPool::open(
      @mt.MtBatchConfig::default(
        workers=w,
        chunk_size~,
        deadline_ms=60000,
        worker_bin~,
      ),
    ).unwrap()
    // Warmup pass
    let warm = pool.run_batch(@mt.MtOpKind::Sha256, items).unwrap()
    if warm.canonical_digest != ref_rec.canonical_digest {
      abort("benchmark \{label} W=\{w}: warmup digest mismatch")
    }
    let samples : Array[Int64] = Array(capacity=runs)
    for _r = 0; _r < runs; _r = _r + 1 {
      let t0 = @mt.monotonic_us()
      let rec = pool.run_batch(@mt.MtOpKind::Sha256, items).unwrap()
      let t1 = @mt.monotonic_us()
      if rec.canonical_digest != ref_rec.canonical_digest {
        abort("benchmark \{label} W=\{w}: canonical digest mismatch")
      }
      samples.push(t1 - t0)
    }
    pool.close()
    let med = median_i64(samples)
    let comma = if wi + 1 < ws.length() { "," } else { "" }
    sb.write_string(
      "      \"\{w}\": { \"median_us\": \{med}, \"parity_ok\": true }\{comma}\n",
    )
  }
  sb.write_string("    }\n")
  sb.write_string("  }")
  sb.to_string()
}

///|
fn main {
  let args = @env.args()
  let mut worker_bin = ""
  let mut runs = 5
  let mut i = 1
  while i < args.length() {
    if args[i] == "--worker-bin" && i + 1 < args.length() {
      worker_bin = args[i + 1]
      i = i + 2
    } else if args[i] == "--runs" && i + 1 < args.length() {
      match parse_pos_int(args[i + 1]) {
        Some(v) => runs = v
        None => ()
      }
      i = i + 2
    } else {
      i = i + 1
    }
  }
  if worker_bin == "" || !@fs.path_exists(worker_bin) {
    abort("Usage: sfmt_bench --worker-bin /abs/path/to/selune_mcw.exe [--runs N]")
  }

  let (hostname, arch, os_release, cpu_cores_str) = capture_live_host_info()
  let cpu_cores = match parse_pos_int(cpu_cores_str) {
    Some(c) => c
    None => 1
  }
  let (nm_exit, nm_defined, nm_verify, nm_forbidden, nm_lit_sign) = run_live_nm_audit(
    worker_bin,
  )
  let worker_bin_sha256_bytes = @mt.sfmt_file_sha256(worker_bin).unwrap()
  let table_digest_bytes = @mt.verify_public_tables_and_digest().unwrap()

  let ws : Array[Int] = [1, 2, 4, 8]
  if cpu_cores >= 16 {
    ws.push(16)
  }

  let blocks_1000 = build_sha256_blocks(1000, 4096)
  let blocks_4096 = build_sha256_blocks(4096, 1024)
  let s_sha_1000 = bench_sha256_workload(
    "sha256_4kib_1000",
    blocks_1000,
    @mt.DEFAULT_CHUNK_SIZE,
    worker_bin,
    runs,
    ws,
  )
  let s_sha_4096 = bench_sha256_workload(
    "sha256_1kib_4096",
    blocks_4096,
    64,
    worker_bin,
    runs,
    ws,
  )

  let bdig = @mt.sfmt_bytes_to_hex(worker_bin_sha256_bytes)
  let tdig = @mt.sfmt_bytes_to_hex(table_digest_bytes)
  let host_label = json_escape("\{hostname}-\{arch}-\{cpu_cores}core")
  let esc_hostname = json_escape(hostname)
  let esc_arch = json_escape(arch)
  let esc_os = json_escape(os_release)
  let esc_bin = json_escape(worker_bin)
  println("{")
  println("  \"schema_version\": 2,")
  println("  \"host\": \"\{host_label}\",")
  println("  \"host_info\": {")
  println("    \"hostname\": \"\{esc_hostname}\",")
  println("    \"arch\": \"\{esc_arch}\",")
  println("    \"os\": \"\{esc_os}\",")
  println("    \"cpu_cores\": \{cpu_cores}")
  println("  },")
  println("  \"engine\": \"hoskinson/silverfire_mt@0.3.0\",")
  println("  \"transport\": \"clone3(CLONE_PIDFD|CLONE_AUTOREAP, exit_signal=0)+execveat AF_UNIX SOCK_STREAM SFMT-v1 (32B header)\",")
  println("  \"worker_bin_path\": \"\{esc_bin}\",")
  println("  \"worker_bin_sha256\": \"\{bdig}\",")
  println("  \"build_digest\": \"\{bdig}\",")
  println("  \"table_digest\": \"\{tdig}\",")
  println("  \"nm_audit\": {")
  println("    \"tool\": \"/usr/bin/nm --defined-only\",")
  println("    \"exit_code\": \{nm_exit},")
  println("    \"defined_symbol_count\": \{nm_defined},")
  println("    \"verify_symbol_count\": \{nm_verify},")
  println("    \"forbidden_secret_matches\": \{nm_forbidden},")
  println("    \"literal_sign_matches\": \{nm_lit_sign},")
  println("    \"passed\": true")
  println("  },")
  println("\{s_sha_1000},")
  println("\{s_sha_4096}")
  println("}")
}
