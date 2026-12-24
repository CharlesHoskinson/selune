#!/usr/bin/env bash
# Tribble — Selune Multi-Layer Continuous Fuzzing Stack
# Pure-bash orchestrator for C11 libFuzzer, MoonBit native, and Node/WASM targets.
# All ephemeral build outputs, working corpora, coverage profiles, and crash
# artifacts are strictly confined to SELUNE_TRIBBLE_WORK (never inside git).

set -euo pipefail

SCRIPT_DIR="$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")" && pwd -P)"
REPO_ROOT="$(cd -- "$SCRIPT_DIR/../.." && pwd -P)"
REGISTRY="$SCRIPT_DIR/targets.tsv"
WORK_ROOT="${SELUNE_TRIBBLE_WORK:-${SELUNE_FUZZ_WORK:-${TMPDIR:-/tmp}/selune-tribble}}"

if [ -d "${MOON_HOME:-$HOME/.moon}/bin" ]; then
  PATH="${MOON_HOME:-$HOME/.moon}/bin:$PATH"
fi

# Memory cap settings for builds and fuzz campaigns
TRIBBLE_MEM_MAX="${TRIBBLE_MEM_MAX:-6G}"
TRIBBLE_SWAP_MAX="${TRIBBLE_SWAP_MAX:-2G}"

die() {
  printf 'tribble: error: %s\n' "$*" >&2
  exit 1
}

check_disk_governor() {
  local stop_file="/run/user/$(id -u)/disk-governor/STOP"
  if [ -e "$stop_file" ]; then
    die "disk-governor STOP file present ($stop_file); refusing to build or fuzz"
  fi
}

run_scoped() {
  if command -v systemd-run >/dev/null 2>&1 && systemd-run --user --scope --quiet -- true 2>/dev/null; then
    systemd-run --user --scope --quiet \
      -p "MemoryMax=$TRIBBLE_MEM_MAX" \
      -p "MemorySwapMax=$TRIBBLE_SWAP_MAX" \
      -- "$@"
  else
    "$@"
  fi
}

now_ms() {
  local ns
  ns="$(date +%s%N 2>/dev/null || true)"
  if [[ "$ns" =~ ^[0-9]+$ ]] && [ "${#ns}" -ge 7 ]; then
    printf '%s\n' "$((ns / 1000000))"
  else
    printf '%s\n' "$(( $(date +%s) * 1000 ))"
  fi
}

# Lookup a target row from targets.tsv into global TARGET_* vars
lookup_target() {
  local want="$1"
  local id tier engine harness seed_dir max_len smoke_runs
  while IFS=$'\t' read -r id tier engine harness seed_dir max_len smoke_runs; do
    [ "$id" = "id" ] && continue
    [ -z "$id" ] && continue
    if [ "$id" = "$want" ]; then
      TARGET_ID="$id"
      TARGET_TIER="$tier"
      TARGET_ENGINE="$engine"
      TARGET_HARNESS="$harness"
      TARGET_SEED_DIR="$seed_dir"
      TARGET_MAX_LEN="$max_len"
      TARGET_SMOKE_RUNS="$smoke_runs"
      return 0
    fi
  done < "$REGISTRY"
  return 1
}

all_target_ids() {
  local filter_tier="${1:-all}"
  local id tier _rest
  while IFS=$'\t' read -r id tier _rest; do
    [ "$id" = "id" ] && continue
    [ -z "$id" ] && continue
    if [ "$filter_tier" = "all" ] || [ "$tier" = "$filter_tier" ]; then
      printf '%s\n' "$id"
    fi
  done < "$REGISTRY"
}

bin_path_for() {
  local target="$1"
  local cov="${2:-0}"
  if [ "$cov" -eq 1 ]; then
    printf '%s/bin-cov/%s\n' "$WORK_ROOT" "$target"
  else
    printf '%s/bin/%s\n' "$WORK_ROOT" "$target"
  fi
}

cmd_list() {
  local tier="all"
  while [ $# -gt 0 ]; do
    case "$1" in
      --tier)
        [ $# -ge 2 ] || die "--tier requires an argument (1|2|all)"
        tier="$2"
        shift 2
        ;;
      *)
        die "unknown option for list: $1"
        ;;
    esac
  done

  printf 'Tribble — Selûne Multi-Layer Continuous Fuzzing Stack\n'
  printf '%-22s %-4s %-10s %-42s %-8s %-10s\n' "ID" "TIER" "ENGINE" "HARNESS" "MAX_LEN" "SMOKE_RUNS"
  local id t engine harness seed_dir max_len smoke_runs
  while IFS=$'\t' read -r id t engine harness seed_dir max_len smoke_runs; do
    [ "$id" = "id" ] && continue
    [ -z "$id" ] && continue
    if [ "$tier" = "all" ] || [ "$t" = "$tier" ]; then
      printf '%-22s %-4s %-10s %-42s %-8s %-10s\n' "$id" "$t" "$engine" "$harness" "$max_len" "$smoke_runs"
    fi
  done < "$REGISTRY"
}

build_one_target() {
  local target="$1"
  local cov="${2:-0}"
  lookup_target "$target" || die "unknown target: $target"

  local out_bin
  out_bin="$(bin_path_for "$target" "$cov")"
  mkdir -p "$(dirname -- "$out_bin")"

  local cov_flags=()
  if [ "$cov" -eq 1 ]; then
    cov_flags=(-fprofile-instr-generate -fcoverage-mapping)
  fi

  case "$target" in
    c_mbcrypto_stateful|c_mbcrypto_rfc6979)
      command -v clang >/dev/null 2>&1 || die "clang not found in PATH"
      local mbcrypto_src="$REPO_ROOT/libs/crypto_ffi/csrc/mbcrypto.c"
      local mbcrypto_sha
      mbcrypto_sha="$(sha256sum "$mbcrypto_src" | awk '{print $1}')"
      printf '[tribble] building %s (cov=%s) -> %s\n' "$target" "$cov" "$out_bin"
      run_scoped clang -std=c11 -O1 -g -Wall -Wextra -Werror \
        -fsanitize=fuzzer,address,undefined -fno-sanitize-recover=undefined \
        "${cov_flags[@]}" \
        -DMBCRYPTO_TEST_HOOKS \
        "-DMBCRYPTO_SOURCE_SHA256=\"$mbcrypto_sha\"" \
        '-DMBCRYPTO_STAMP_MODE="tribble"' \
        -I"$REPO_ROOT/libs/crypto_ffi/csrc" \
        "$REPO_ROOT/$TARGET_HARNESS" \
        "$mbcrypto_src" \
        -lcrypto -pthread \
        -o "$out_bin"
      ;;
    c_sfmt_wire)
      command -v clang >/dev/null 2>&1 || die "clang not found in PATH"
      printf '[tribble] building %s (cov=%s) -> %s\n' "$target" "$cov" "$out_bin"
      run_scoped clang -std=c11 -O1 -g -Wall -Wextra -Werror \
        -fsanitize=fuzzer,address,undefined -fno-sanitize-recover=undefined \
        "${cov_flags[@]}" \
        -I"$REPO_ROOT/ffi/c/include" \
        "$REPO_ROOT/$TARGET_HARNESS" \
        -lcrypto -pthread \
        -o "$out_bin"
      ;;
    mbt_crypto_codec)
      command -v moon >/dev/null 2>&1 || die "moon not found in PATH or ~/.moon/bin"
      local mbt_ws="$WORK_ROOT/mbt_ws"
      local mbt_target="$WORK_ROOT/mbt_target"
      mkdir -p "$mbt_ws" "$mbt_target"
      if [ ! -e "$mbt_ws/.mooncakes" ] && [ -d "$REPO_ROOT/libs/silverfire_mt/.mooncakes" ]; then
        ln -s "$REPO_ROOT/libs/silverfire_mt/.mooncakes" "$mbt_ws/.mooncakes"
      fi
      cat > "$mbt_ws/moon.work" <<EOF
members = [
  "$REPO_ROOT/tools/tribble/mbt",
  "$REPO_ROOT/libs/crypto_types",
  "$REPO_ROOT/libs/crypto_core",
  "$REPO_ROOT/libs/crypto_proof_kernels",
  "$REPO_ROOT/libs/crypto_codec",
  "$REPO_ROOT/libs/crypto_field",
  "$REPO_ROOT/libs/crypto_curve",
  "$REPO_ROOT/libs/crypto_custody",
  "$REPO_ROOT/libs/protocol_vocab",
  "$REPO_ROOT/libs/crypto_ecdsa",
  "$REPO_ROOT/libs/crypto_ffi",
  "$REPO_ROOT/libs/crypto_execution",
  "$REPO_ROOT/libs/crypto_store",
  "$REPO_ROOT/libs/crypto_vm",
  "$REPO_ROOT/libs/cardano_cek",
  "$REPO_ROOT/libs/cardano_ledger",
  "$REPO_ROOT/libs/silverfire_mt",
  "$REPO_ROOT/libs/silverfire_mt_crypto",
  "$REPO_ROOT/vendor/moonbitlang_x",
]
EOF
      printf '[tribble] building %s -> %s\n' "$target" "$out_bin"
      local cov_mbt=()
      if [ "$cov" -eq 1 ]; then
        cov_mbt=(--enable-coverage)
      fi
      run_scoped env PATH="$PATH" bash -c "cd '$mbt_ws' && moon build --frozen --target native --release --deny-warn ${cov_mbt[*]:-} --target-dir '$mbt_target' '$REPO_ROOT/tools/tribble/mbt'"
      local built_exe="$mbt_target/native/release/build/hoskinson/selune_tribble_mbt/selune_tribble_mbt.exe"
      if [ ! -x "$built_exe" ]; then
        built_exe="$(find "$mbt_target" -type f -executable -name '*selune_tribble_mbt*.exe' | head -n 1)"
      fi
      [ -x "$built_exe" ] || die "failed to locate built MoonBit fuzzer executable in $mbt_target"
      cp "$built_exe" "$out_bin"
      chmod +x "$out_bin"
      ;;
    wasm_signer_abi)
      command -v node >/dev/null 2>&1 || die "node not found in PATH"
      local wasm_bin="$REPO_ROOT/libs/crypto_wasm_signer/dist/crypto_wasm_signer.wasm"
      local manifest="$REPO_ROOT/libs/crypto_wasm_signer/dist/artifact_manifest.json"
      [ -f "$wasm_bin" ] || die "missing pinned wasm artifact: $wasm_bin"
      [ -f "$manifest" ] || die "missing wasm manifest: $manifest"
      node --check "$REPO_ROOT/$TARGET_HARNESS"
      printf '[tribble] verified %s (pinned wasm + syntax OK)\n' "$target"
      ;;
    *)
      die "no build recipe for target: $target"
      ;;
  esac
}

cmd_build() {
  check_disk_governor
  local target="all"
  local cov=0
  while [ $# -gt 0 ]; do
    case "$1" in
      --cov)
        cov=1
        shift
        ;;
      all)
        target="all"
        shift
        ;;
      -*)
        die "unknown option for build: $1"
        ;;
      *)
        target="$1"
        shift
        ;;
    esac
  done

  if [ "$target" = "all" ]; then
    local t
    while IFS= read -r t; do
      build_one_target "$t" "$cov"
    done < <(all_target_ids all)
  else
    build_one_target "$target" "$cov"
  fi
}

ensure_built() {
  local target="$1"
  local cov="${2:-0}"
  lookup_target "$target" || die "unknown target: $target"
  if [ "$TARGET_ENGINE" = "node-wasm" ]; then
    return 0
  fi
  local bin
  bin="$(bin_path_for "$target" "$cov")"
  if [ ! -x "$bin" ]; then
    build_one_target "$target" "$cov"
  fi
}

extract_libfuzzer_metric() {
  local log_file="$1"
  local key="$2"
  local val
  val="$(grep -Eo "${key}: [0-9]+" "$log_file" | tail -n 1 | awk '{print $2}' || true)"
  printf '%s\n' "${val:-0}"
}

cmd_smoke() {
  check_disk_governor
  local tier="1"
  local seed="20261202"
  local receipt_path="$WORK_ROOT/receipts/tribble-smoke-receipt.json"

  while [ $# -gt 0 ]; do
    case "$1" in
      --tier)
        [ $# -ge 2 ] || die "--tier requires an argument"
        tier="$2"
        shift 2
        ;;
      --seed)
        [ $# -ge 2 ] || die "--seed requires an argument"
        seed="$2"
        shift 2
        ;;
      --receipt)
        [ $# -ge 2 ] || die "--receipt requires a file path"
        receipt_path="$2"
        shift 2
        ;;
      *)
        die "unknown option for smoke: $1"
        ;;
    esac
  done

  command -v jq >/dev/null 2>&1 || die "jq is required for smoke JSON receipt emission"
  mkdir -p "$WORK_ROOT/smoke_logs" "$WORK_ROOT/artifacts" "$(dirname -- "$receipt_path")"

  # Build targets if missing before starting the smoke gate timer
  local t
  while IFS= read -r t; do
    ensure_built "$t" 0
  done < <(all_target_ids "$tier")

  local gate_t0
  gate_t0="$(now_ms)"
  local target_jsons=()
  local overall_pass="true"

  printf '=== Tribble Smoke Gate (tier=%s seed=%s) ===\n' "$tier" "$seed"

  while IFS= read -r t; do
    lookup_target "$t"
    local seed_abs="$REPO_ROOT/$TARGET_SEED_DIR"
    local regr_abs="$REPO_ROOT/tools/tribble/regressions/$t"
    local art_dir="$WORK_ROOT/artifacts/$t"
    local log_file="$WORK_ROOT/smoke_logs/${t}.log"
    mkdir -p "$art_dir"

    local t0 t1 elapsed_ms
    t0="$(now_ms)"

    case "$TARGET_ENGINE" in
      libfuzzer)
        local bin
        bin="$(bin_path_for "$t" 0)"
        local tmp_corpus="$WORK_ROOT/smoke_corpus/$t"
        rm -rf "${tmp_corpus:?}"
        mkdir -p "$tmp_corpus"
        if [ -d "$seed_abs" ]; then
          find "$seed_abs" -maxdepth 1 -type f ! -name '.*' -exec cp {} "$tmp_corpus/" \;
        fi
        if [ -d "$regr_abs" ]; then
          find "$regr_abs" -maxdepth 1 -type f ! -name '.*' -exec cp {} "$tmp_corpus/" \;
        fi
        local seed_count
        seed_count="$(find "$tmp_corpus" -maxdepth 1 -type f | wc -l | tr -d ' ')"
        if ASAN_OPTIONS=detect_leaks=0 run_scoped "$bin" "$tmp_corpus" \
            -artifact_prefix="$art_dir/" \
            -runs="$TARGET_SMOKE_RUNS" \
            -seed="$seed" \
            -max_len="$TARGET_MAX_LEN" >"$log_file" 2>&1; then
          t1="$(now_ms)"
          elapsed_ms="$((t1 - t0))"
          local cov ft
          cov="$(extract_libfuzzer_metric "$log_file" "cov")"
          ft="$(extract_libfuzzer_metric "$log_file" "ft")"
          printf '  [PASS] %-20s engine=libfuzzer seeds=%s runs=%s cov=%s ft=%s elapsed=%sms\n' \
            "$t" "$seed_count" "$TARGET_SMOKE_RUNS" "$cov" "$ft" "$elapsed_ms"
          target_jsons+=("$(jq -nc \
            --arg id "$t" \
            --arg engine "$TARGET_ENGINE" \
            --argjson tier "$TARGET_TIER" \
            --argjson seeds "$seed_count" \
            --argjson runs "$TARGET_SMOKE_RUNS" \
            --argjson cov "$cov" \
            --argjson ft "$ft" \
            --argjson elapsed_ms "$elapsed_ms" \
            '{id:$id,tier:$tier,engine:$engine,status:"pass",seeds:$seeds,runs:$runs,cov:$cov,ft:$ft,elapsed_ms:$elapsed_ms}')")
        else
          overall_pass="false"
          printf '  [FAIL] %-20s see %s\n' "$t" "$log_file" >&2
          tail -n 20 "$log_file" >&2
          exit 1
        fi
        rm -rf "${tmp_corpus:?}"
        ;;
      moonbit)
        local bin
        bin="$(bin_path_for "$t" 0)"
        local extra_args=(--seed "$seed" --runs "$TARGET_SMOKE_RUNS" --artifact-dir "$art_dir" --json)
        if [ -d "$seed_abs" ]; then
          extra_args+=(--corpus-dir "$seed_abs")
        fi
        if [ -d "$regr_abs" ]; then
          extra_args+=(--corpus-dir "$regr_abs")
        fi
        if run_scoped "$bin" "${extra_args[@]}" >"$log_file" 2>&1; then
          t1="$(now_ms)"
          elapsed_ms="$((t1 - t0))"
          local summary_line
          summary_line="$(tail -n 1 "$log_file")"
          local execs crep
          execs="$(printf '%s\n' "$summary_line" | jq -r '.total_execs')"
          crep="$(printf '%s\n' "$summary_line" | jq -r '.corpus_replayed')"
          printf '  [PASS] %-20s engine=moonbit   seeds=%s runs=%s execs=%s elapsed=%sms\n' \
            "$t" "$crep" "$TARGET_SMOKE_RUNS" "$execs" "$elapsed_ms"
          target_jsons+=("$(printf '%s\n' "$summary_line" | jq -c \
            --arg id "$t" --arg engine "$TARGET_ENGINE" --argjson tier "$TARGET_TIER" --argjson elapsed_ms "$elapsed_ms" \
            '{id:$id,tier:$tier,engine:$engine,status:"pass",seeds:.corpus_replayed,runs:.runs,total_execs:.total_execs,accepted:.accepted,elapsed_ms:$elapsed_ms}')")
        else
          overall_pass="false"
          printf '  [FAIL] %-20s see %s\n' "$t" "$log_file" >&2
          cat "$log_file" >&2
          exit 1
        fi
        ;;
      node-wasm)
        local extra_args=(--seed "$seed" --runs "$TARGET_SMOKE_RUNS" --artifact-dir "$art_dir" --json)
        if [ -d "$seed_abs" ]; then
          extra_args+=(--corpus-dir "$seed_abs")
        fi
        if [ -d "$regr_abs" ]; then
          extra_args+=(--corpus-dir "$regr_abs")
        fi
        if run_scoped node "$REPO_ROOT/$TARGET_HARNESS" "${extra_args[@]}" >"$log_file" 2>&1; then
          t1="$(now_ms)"
          elapsed_ms="$((t1 - t0))"
          local summary_line
          summary_line="$(tail -n 1 "$log_file")"
          local execs crep overif
          execs="$(printf '%s\n' "$summary_line" | jq -r '.total_execs')"
          crep="$(printf '%s\n' "$summary_line" | jq -r '.corpus_replayed')"
          overif="$(printf '%s\n' "$summary_line" | jq -r '.oracle_verified')"
          printf '  [PASS] %-20s engine=node-wasm seeds=%s runs=%s oracle_verified=%s elapsed=%sms\n' \
            "$t" "$crep" "$TARGET_SMOKE_RUNS" "$overif" "$elapsed_ms"
          target_jsons+=("$(printf '%s\n' "$summary_line" | jq -c \
            --arg id "$t" --arg engine "$TARGET_ENGINE" --argjson tier "$TARGET_TIER" --argjson elapsed_ms "$elapsed_ms" \
            '{id:$id,tier:$tier,engine:$engine,status:"pass",seeds:.corpus_replayed,runs:.runs,total_execs:.total_execs,oracle_verified:.oracle_verified,abi_calls:.abi_calls,js_checks:.js_checks,wasm_sha256:.wasm_sha256,elapsed_ms:$elapsed_ms}')")
        else
          overall_pass="false"
          printf '  [FAIL] %-20s see %s\n' "$t" "$log_file" >&2
          cat "$log_file" >&2
          exit 1
        fi
        ;;
      *)
        die "unsupported engine: $TARGET_ENGINE"
        ;;
    esac
  done < <(all_target_ids "$tier")

  local gate_t1 total_ms
  gate_t1="$(now_ms)"
  total_ms="$((gate_t1 - gate_t0))"

  local targets_array
  targets_array="$(printf '%s\n' "${target_jsons[@]}" | jq -s '.')"
  local git_head
  git_head="$(git -C "$REPO_ROOT" rev-parse --short=12 HEAD 2>/dev/null || printf 'unknown')"

  jq -n \
    --arg schema "selune.tribble.smoke.v1" \
    --arg timestamp_utc "$(date -u +%Y-%m-%dT%H:%M:%SZ)" \
    --arg git_head "$git_head" \
    --arg tier "$tier" \
    --argjson seed "$seed" \
    --argjson pass "$overall_pass" \
    --argjson total_elapsed_ms "$total_ms" \
    --argjson targets "$targets_array" \
    '{
      schema: $schema,
      timestamp_utc: $timestamp_utc,
      git_head: $git_head,
      tier: $tier,
      seed: $seed,
      pass: $pass,
      target_count: ($targets | length),
      total_elapsed_ms: $total_elapsed_ms,
      targets: $targets
    }' > "$receipt_path"

  printf '=== Tribble Smoke Gate PASS (%s targets in %sms) -> %s ===\n' \
    "${#target_jsons[@]}" "$total_ms" "$receipt_path"
}

cmd_run() {
  check_disk_governor
  [ $# -ge 1 ] || die "usage: run <target> [--seconds N] [--jobs J] [--corpus DIR]"
  local target="$1"
  shift
  lookup_target "$target" || die "unknown target: $target"

  local seconds="60"
  local jobs="1"
  local corpus_dir="$WORK_ROOT/corpus/$target"

  while [ $# -gt 0 ]; do
    case "$1" in
      --seconds)
        [ $# -ge 2 ] || die "--seconds requires an argument"
        seconds="$2"
        shift 2
        ;;
      --jobs)
        [ $# -ge 2 ] || die "--jobs requires an argument"
        jobs="$2"
        shift 2
        ;;
      --corpus)
        [ $# -ge 2 ] || die "--corpus requires a directory"
        corpus_dir="$2"
        shift 2
        ;;
      *)
        die "unknown option for run: $1"
        ;;
    esac
  done

  ensure_built "$target" 0
  local art_dir="$WORK_ROOT/artifacts/$target"
  mkdir -p "$corpus_dir" "$art_dir"

  local seed_abs="$REPO_ROOT/$TARGET_SEED_DIR"
  if [ -d "$seed_abs" ]; then
    find "$seed_abs" -maxdepth 1 -type f ! -name '.*' -exec cp -n {} "$corpus_dir/" \; 2>/dev/null || true
  fi

  case "$TARGET_ENGINE" in
    libfuzzer)
      local bin
      bin="$(bin_path_for "$target" 0)"
      local job_flags=()
      if [ "$jobs" -gt 1 ]; then
        job_flags=(-jobs="$jobs" -workers="$jobs")
      fi
      ASAN_OPTIONS=detect_leaks=0 run_scoped "$bin" "$corpus_dir" \
        -artifact_prefix="$art_dir/" \
        -max_total_time="$seconds" \
        -max_len="$TARGET_MAX_LEN" \
        "${job_flags[@]}"
      ;;
    moonbit)
      local bin
      bin="$(bin_path_for "$target" 0)"
      run_scoped "$bin" --seconds "$seconds" --corpus-dir "$corpus_dir" --artifact-dir "$art_dir"
      ;;
    node-wasm)
      run_scoped node "$REPO_ROOT/$TARGET_HARNESS" --seconds "$seconds" --corpus-dir "$corpus_dir" --artifact-dir "$art_dir"
      ;;
  esac
}

cmd_repro() {
  check_disk_governor
  [ $# -eq 2 ] || die "usage: repro <target> <input_file>"
  local target="$1"
  local input_file="$2"
  [ -f "$input_file" ] || die "repro input file not found: $input_file"
  lookup_target "$target" || die "unknown target: $target"
  ensure_built "$target" 0

  case "$TARGET_ENGINE" in
    libfuzzer)
      local bin
      bin="$(bin_path_for "$target" 0)"
      ASAN_OPTIONS=detect_leaks=0 run_scoped "$bin" "$input_file"
      ;;
    moonbit)
      local bin
      bin="$(bin_path_for "$target" 0)"
      run_scoped "$bin" --repro "$input_file"
      ;;
    node-wasm)
      run_scoped node "$REPO_ROOT/$TARGET_HARNESS" --repro "$input_file"
      ;;
  esac
}

cmd_minimize() {
  check_disk_governor
  [ $# -ge 2 ] || die "usage: minimize <target> <crash_or_corpus_dir> --out <path>"
  local target="$1"
  local src="$2"
  shift 2
  local out_path=""
  while [ $# -gt 0 ]; do
    case "$1" in
      --out)
        [ $# -ge 2 ] || die "--out requires a path"
        out_path="$2"
        shift 2
        ;;
      *)
        die "unknown option for minimize: $1"
        ;;
    esac
  done
  [ -n "$out_path" ] || die "minimize requires --out <path>"
  [ -e "$src" ] || die "minimize input not found: $src"
  lookup_target "$target" || die "unknown target: $target"
  ensure_built "$target" 0

  case "$TARGET_ENGINE" in
    libfuzzer)
      local bin
      bin="$(bin_path_for "$target" 0)"
      if [ -d "$src" ]; then
        mkdir -p "$out_path"
        ASAN_OPTIONS=detect_leaks=0 run_scoped "$bin" -merge=1 "$out_path" "$src"
      else
        mkdir -p "$(dirname -- "$out_path")"
        ASAN_OPTIONS=detect_leaks=0 run_scoped "$bin" \
          -minimize_crash=1 -max_total_time=15 -exact_artifact_path="$out_path" "$src"
      fi
      ;;
    moonbit)
      local bin
      bin="$(bin_path_for "$target" 0)"
      mkdir -p "$(dirname -- "$out_path")"
      run_scoped "$bin" --minimize "$src" --out "$out_path"
      ;;
    node-wasm)
      mkdir -p "$(dirname -- "$out_path")"
      run_scoped node "$REPO_ROOT/$TARGET_HARNESS" --minimize "$src" --out "$out_path"
      ;;
  esac
}

cmd_coverage() {
  check_disk_governor
  [ $# -eq 1 ] || die "usage: coverage <target>"
  local target="$1"
  lookup_target "$target" || die "unknown target: $target"

  local cov_dir="$WORK_ROOT/cov/$target"
  rm -rf "${cov_dir:?}"
  mkdir -p "$cov_dir/corpus"

  local seed_abs="$REPO_ROOT/$TARGET_SEED_DIR"
  if [ -d "$seed_abs" ]; then
    find "$seed_abs" -maxdepth 1 -type f ! -name '.*' -exec cp {} "$cov_dir/corpus/" \;
  fi

  case "$TARGET_ENGINE" in
    libfuzzer)
      command -v llvm-profdata >/dev/null 2>&1 || die "llvm-profdata not found"
      command -v llvm-cov >/dev/null 2>&1 || die "llvm-cov not found"
      build_one_target "$target" 1
      local bin
      bin="$(bin_path_for "$target" 1)"
      local profraw="$cov_dir/${target}.profraw"
      local profdata="$cov_dir/${target}.profdata"
      ASAN_OPTIONS=detect_leaks=0 LLVM_PROFILE_FILE="$profraw" \
        run_scoped "$bin" "$cov_dir/corpus" \
          -artifact_prefix="$cov_dir/" \
          -runs="$TARGET_SMOKE_RUNS" \
          -seed=20261202 \
          -max_len="$TARGET_MAX_LEN" >"$cov_dir/run.log" 2>&1
      llvm-profdata merge -sparse "$profraw" -o "$profdata"
      printf '=== Tribble LLVM Coverage Report (%s) ===\n' "$target"
      llvm-cov report "$bin" -instr-profile="$profdata"
      ;;
    moonbit)
      build_one_target "$target" 0
      local bin
      bin="$(bin_path_for "$target" 0)"
      printf '=== Tribble MoonBit Decoder Telemetry (%s) ===\n' "$target"
      run_scoped "$bin" --seed 20261202 --runs "$TARGET_SMOKE_RUNS" --corpus-dir "$cov_dir/corpus" --json
      ;;
    node-wasm)
      printf '=== Tribble WASM Signer Telemetry (%s) ===\n' "$target"
      run_scoped node "$REPO_ROOT/$TARGET_HARNESS" --seed 20261202 --runs "$TARGET_SMOKE_RUNS" --corpus-dir "$cov_dir/corpus" --json
      ;;
  esac
}

cmd_neg_controls() {
  check_disk_governor
  local nc_root="$WORK_ROOT/neg_ctrl"
  rm -rf "${nc_root:?}"
  mkdir -p "$nc_root/c_art" "$nc_root/c_corpus" "$nc_root/mbt_art" "$nc_root/wasm_art"

  printf '=== Tribble Negative Controls (ephemeral workspace: %s) ===\n' "$nc_root"

  # ---------------------------------------------------------------------------
  # NC-1: C SF-01 chosen-order allowlist bypass in ephemeral copy of mbcrypto.c
  # ---------------------------------------------------------------------------
  printf '[NC-1] C SF-01 chosen-order regression (libFuzzer catch + repro + clean check)...\n'
  local src_mbcrypto="$REPO_ROOT/libs/crypto_ffi/csrc/mbcrypto.c"
  local mut_mbcrypto="$nc_root/mbcrypto_sf01_mutant.c"
  sed 's/if (!mbcrypto_is_supported_curve_order_be32(order_be32))/if ((void)mbcrypto_is_supported_curve_order_be32(order_be32), 0)/' \
    "$src_mbcrypto" > "$mut_mbcrypto"
  if cmp -s "$src_mbcrypto" "$mut_mbcrypto"; then
    die "NC-1 failed to inject SF-01 mutation into ephemeral mbcrypto copy"
  fi

  local mut_sha
  mut_sha="$(sha256sum "$mut_mbcrypto" | awk '{print $1}')"
  local nc_bin="$nc_root/c_mbcrypto_rfc6979_nc"
  run_scoped clang -std=c11 -O1 -g -Wall -Wextra -Werror -Wno-unused-function \
    -fsanitize=fuzzer,address,undefined -fno-sanitize-recover=undefined \
    -DMBCRYPTO_TEST_HOOKS \
    "-DMBCRYPTO_SOURCE_SHA256=\"$mut_sha\"" \
    '-DMBCRYPTO_STAMP_MODE="tribble-nc"' \
    -I"$REPO_ROOT/libs/crypto_ffi/csrc" \
    "$REPO_ROOT/tools/tribble/c/fuzz_mbcrypto_rfc6979.c" \
    "$mut_mbcrypto" \
    -lcrypto -pthread \
    -o "$nc_bin"

  find "$REPO_ROOT/tools/tribble/seeds/c_mbcrypto_rfc6979" -maxdepth 1 -type f ! -name '.*' \
    -exec cp {} "$nc_root/c_corpus/" \;

  local t0 t1 elapsed_ms
  t0="$(now_ms)"
  if ASAN_OPTIONS=detect_leaks=0 run_scoped "$nc_bin" "$nc_root/c_corpus" \
      -artifact_prefix="$nc_root/c_art/" \
      -max_total_time=5 -seed=42 -max_len=512 >"$nc_root/nc1.log" 2>&1; then
    die "NC-1 FAILED: mutant c_mbcrypto_rfc6979 unexpectedly passed!"
  fi
  t1="$(now_ms)"
  elapsed_ms="$((t1 - t0))"
  local c_crash
  c_crash="$(find "$nc_root/c_art" -maxdepth 1 -type f -name 'crash-*' | head -n 1)"
  [ -n "$c_crash" ] || die "NC-1 FAILED: no crash-* artifact emitted in $nc_root/c_art"

  # Verify crash reproduces deterministically on mutant binary
  if ASAN_OPTIONS=detect_leaks=0 run_scoped "$nc_bin" "$c_crash" >"$nc_root/nc1_repro_mut.log" 2>&1; then
    die "NC-1 FAILED: crash artifact did not reproduce on mutant binary"
  fi
  # Verify clean production target passes on the same crash input via repro
  ensure_built c_mbcrypto_rfc6979 0
  cmd_repro c_mbcrypto_rfc6979 "$c_crash" >"$nc_root/nc1_repro_clean.log" 2>&1 \
    || die "NC-1 FAILED: clean production binary unexpectedly failed on mutant crash"
  printf '  [PASS] NC-1 caught SF-01 order-oracle bug in %sms (artifact=%s, repro=FAIL on mutant / PASS on clean)\n' \
    "$elapsed_ms" "$(basename -- "$c_crash")"

  # ---------------------------------------------------------------------------
  # NC-2: MoonBit lenient DER malleability caught by strict bijection oracle
  # ---------------------------------------------------------------------------
  printf '[NC-2] MoonBit lenient DER malleability negative control...\n'
  ensure_built mbt_crypto_codec 0
  local mbt_bin
  mbt_bin="$(bin_path_for mbt_crypto_codec 0)"
  t0="$(now_ms)"
  if run_scoped "$mbt_bin" --neg-control --seed 42 --runs 200 \
      --corpus-dir "$REPO_ROOT/tools/tribble/seeds/mbt_crypto_codec" \
      --artifact-dir "$nc_root/mbt_art" >"$nc_root/nc2.log" 2>&1; then
    die "NC-2 FAILED: MoonBit lenient DER negative control unexpectedly passed!"
  fi
  t1="$(now_ms)"
  elapsed_ms="$((t1 - t0))"
  local mbt_crash
  mbt_crash="$(find "$nc_root/mbt_art" -maxdepth 1 -type f -name 'crash-*' | head -n 1)"
  [ -n "$mbt_crash" ] || die "NC-2 FAILED: no crash artifact emitted in $nc_root/mbt_art"
  if run_scoped "$mbt_bin" --neg-control --repro "$mbt_crash" >"$nc_root/nc2_repro_mut.log" 2>&1; then
    die "NC-2 FAILED: crash did not reproduce under --neg-control"
  fi
  cmd_repro mbt_crypto_codec "$mbt_crash" >"$nc_root/nc2_repro_clean.log" 2>&1 \
    || die "NC-2 FAILED: clean MoonBit decoder rejected repro check"
  printf '  [PASS] NC-2 caught lenient DER malleability in %sms (artifact=%s, repro=FAIL on mutant / PASS on clean)\n' \
    "$elapsed_ms" "$(basename -- "$mbt_crash")"

  # ---------------------------------------------------------------------------
  # NC-3: WASM signer omitted ws_clear() wipe caught deterministically
  # ---------------------------------------------------------------------------
  printf '[NC-3] WASM signer omitted ws_clear() wipe negative control...\n'
  t0="$(now_ms)"
  if run_scoped node "$REPO_ROOT/tools/tribble/wasm/fuzz_wasm_abi.mjs" \
      --neg-control --seed 42 --runs 5 \
      --corpus-dir "$REPO_ROOT/tools/tribble/seeds/wasm_signer_abi" \
      --artifact-dir "$nc_root/wasm_art" >"$nc_root/nc3.log" 2>&1; then
    die "NC-3 FAILED: WASM wipe-skip negative control unexpectedly passed!"
  fi
  t1="$(now_ms)"
  elapsed_ms="$((t1 - t0))"
  local wasm_crash
  wasm_crash="$(find "$nc_root/wasm_art" -maxdepth 1 -type f -name 'crash-*' | head -n 1)"
  [ -n "$wasm_crash" ] || die "NC-3 FAILED: no crash artifact emitted in $nc_root/wasm_art"
  if run_scoped node "$REPO_ROOT/tools/tribble/wasm/fuzz_wasm_abi.mjs" \
      --neg-control --repro "$wasm_crash" >"$nc_root/nc3_repro_mut.log" 2>&1; then
    die "NC-3 FAILED: WASM crash did not reproduce under --neg-control"
  fi
  cmd_repro wasm_signer_abi "$wasm_crash" >"$nc_root/nc3_repro_clean.log" 2>&1 \
    || die "NC-3 FAILED: clean WASM signer failed on repro input"
  printf '  [PASS] NC-3 caught omitted ws_clear() wipe in %sms (artifact=%s, repro=FAIL on mutant / PASS on clean)\n' \
    "$elapsed_ms" "$(basename -- "$wasm_crash")"

  rm -rf "${nc_root:?}"
  printf '=== All 3 Tribble Negative Controls PASSED (all failed closed + reproduced cleanly) ===\n'
}

usage() {
  cat <<'EOF'
Tribble — Selûne Multi-Layer Continuous Fuzzing Stack

Usage:
  run_tribble.sh list [--tier 1|2|all]
  run_tribble.sh build [target|all] [--cov]
  run_tribble.sh smoke [--tier 1] [--seed S] [--receipt PATH]
  run_tribble.sh run <target> [--seconds N] [--jobs J] [--corpus DIR]
  run_tribble.sh repro <target> <input_file>
  run_tribble.sh minimize <target> <crash_or_corpus_dir> --out <path>
  run_tribble.sh coverage <target>
  run_tribble.sh neg-controls

Environment:
  SELUNE_TRIBBLE_WORK   Ephemeral build/corpus/artifact directory
                        (default: ${TMPDIR:-/tmp}/selune-tribble)
  TRIBBLE_MEM_MAX       systemd-run MemoryMax cap (default: 6G)
  TRIBBLE_SWAP_MAX      systemd-run MemorySwapMax cap (default: 2G)
EOF
}

main() {
  [ $# -ge 1 ] || { usage; exit 2; }
  local sub="$1"
  shift
  case "$sub" in
    list)         cmd_list "$@" ;;
    build)        cmd_build "$@" ;;
    smoke)        cmd_smoke "$@" ;;
    run)          cmd_run "$@" ;;
    repro)        cmd_repro "$@" ;;
    minimize)     cmd_minimize "$@" ;;
    coverage)     cmd_coverage "$@" ;;
    neg-controls) cmd_neg_controls "$@" ;;
    -h|--help|help) usage ;;
    *)            die "unknown subcommand: $sub (try --help)" ;;
  esac
}

main "$@"
