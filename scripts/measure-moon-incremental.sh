#!/usr/bin/env bash
# Reproducible incremental `moon check` and `moon test` timing harness (pure POSIX bash, zero Python).
# Measures warm no-change and fresh 1-function AST-modifying edits on scratch copies of:
#   - examples/hello-selune (wasm-gc default)
#   - libs/identity (wasm-gc default)
#   - games/selunecraft (--target js, 184 tests)
# Writes JSON receipt to `reports/moon-incremental-receipt.json` only when `--write` is passed
# (otherwise writes to `${TMPDIR:-/tmp}/selune-moon-incremental-receipt.json`).
set -euo pipefail

export PATH="${MOON_HOME:-$HOME/.moon}/bin:${PATH}"
REPO_ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
TRIALS=5
WRITE_REPORT=0
OUT_PATH=""

while [ $# -gt 0 ]; do
  case "$1" in
    --trials) TRIALS="$2"; shift 2 ;;
    --write) WRITE_REPORT=1; shift ;;
    --out) OUT_PATH="$2"; shift 2 ;;
    -h|--help)
      echo "Usage: $0 [--trials N] [--write] [--out FILE]"
      exit 0
      ;;
    *) echo "Unknown arg: $1" >&2; exit 2 ;;
  esac
done

if [ -z "$OUT_PATH" ]; then
  if [ "$WRITE_REPORT" -eq 1 ]; then
    OUT_PATH="${REPO_ROOT}/reports/moon-incremental-receipt.json"
  else
    OUT_PATH="${TMPDIR:-/tmp}/selune-moon-incremental-receipt.json"
  fi
fi

SCRATCH="$(mktemp -d "${TMPDIR:-/tmp}/selune-inc-timing.XXXXXX")"
trap 'rm -rf "${SCRATCH:?}"' EXIT

median_and_mean_json() {
  # args: list of integer ms values
  local vals=("$@")
  local n="${#vals[@]}"
  local sorted
  mapfile -t sorted < <(printf '%s\n' "${vals[@]}" | sort -n)
  local med="${sorted[$((n / 2))]}"
  local sum=0
  local v
  for v in "${vals[@]}"; do
    sum=$((sum + v))
  done
  local mean_x100=$(( (sum * 100 + n / 2) / n ))
  local mean_int=$(( mean_x100 / 100 ))
  local mean_frac=$(( mean_x100 % 100 ))
  local arr="["
  local i=0
  for v in "${vals[@]}"; do
    [ "$i" -gt 0 ] && arr+=","
    arr+="$v"
    i=$((i + 1))
  done
  arr+="]"
  printf '{"median_ms":%d,"mean_ms":%d.%02d,"trials_ms":%s}' "$med" "$mean_int" "$mean_frac" "$arr"
}

measure_module() {
  local out_file="$1"
  local mod_rel="$2"
  local target_flag="$3"
  local edit_rel="$4"
  local anchor="$5"
  local dst="${SCRATCH}/$(echo "$mod_rel" | tr '/' '_')"

  mkdir -p "$dst"
  cp -a "${REPO_ROOT}/${mod_rel}/." "$dst/"
  rm -rf "${dst:?}/_build"

  local targs=()
  if [ -n "$target_flag" ]; then
    targs=(--target "$target_flag")
  fi

  # Warm up build cache once (fail loudly on any non-zero exit)
  (cd "$dst" && moon check --no-mbti "${targs[@]}" --deny-warn >/dev/null && moon test "${targs[@]}" --deny-warn >/dev/null) || return 1

  local warm_chk=() warm_tst=() edit_chk=() edit_tst=()
  local i t0 t1
  for ((i = 1; i <= TRIALS; i++)); do
    t0="$(date +%s%3N)"
    (cd "$dst" && moon check --no-mbti "${targs[@]}" --deny-warn >/dev/null) || return 1
    t1="$(date +%s%3N)"
    warm_chk+=("$((t1 - t0))")

    t0="$(date +%s%3N)"
    (cd "$dst" && moon test "${targs[@]}" --deny-warn >/dev/null) || return 1
    t1="$(date +%s%3N)"
    warm_tst+=("$((t1 - t0))")
  done

  local orig="${dst}/${edit_rel}.orig"
  cp -- "${dst}/${edit_rel}" "$orig"

  for ((i = 1; i <= TRIALS; i++)); do
    # Mutate 1 function body in an AST-meaningful, semantics-preserving way
    awk -v a="$anchor" -v n="$i" '{
      print
      if (!done && index($0, a) > 0) {
        printf "  let _inc_probe = %d + 0\n  ignore(_inc_probe)\n", n
        done = 1
      }
    } END { if (!done) exit 3 }' "$orig" > "${dst}/${edit_rel}" || return 1

    t0="$(date +%s%3N)"
    (cd "$dst" && moon check --no-mbti "${targs[@]}" --deny-warn >/dev/null) || return 1
    t1="$(date +%s%3N)"
    edit_chk+=("$((t1 - t0))")

    # Mutate again so `moon test` must recompile + rerun from a fresh 1-fn edit
    awk -v a="$anchor" -v n="$((i + 100))" '{
      print
      if (!done && index($0, a) > 0) {
        printf "  let _inc_probe = %d + 0\n  ignore(_inc_probe)\n", n
        done = 1
      }
    } END { if (!done) exit 3 }' "$orig" > "${dst}/${edit_rel}" || return 1

    t0="$(date +%s%3N)"
    (cd "$dst" && moon test "${targs[@]}" --deny-warn >/dev/null) || return 1
    t1="$(date +%s%3N)"
    edit_tst+=("$((t1 - t0))")
  done

  printf '{"module":"%s","target":"%s","edited_file":"%s","trials":%d,"warm_check":%s,"warm_test":%s,"one_fn_edit_check":%s,"one_fn_edit_test":%s}' \
    "$mod_rel" \
    "${target_flag:-default}" \
    "$edit_rel" \
    "$TRIALS" \
    "$(median_and_mean_json "${warm_chk[@]}")" \
    "$(median_and_mean_json "${warm_tst[@]}")" \
    "$(median_and_mean_json "${edit_chk[@]}")" \
    "$(median_and_mean_json "${edit_tst[@]}")" > "$out_file"
}

ALL_OK=1
measure_module "${SCRATCH}/m1.json" "examples/hello-selune" "" "counter.mbt" "if amount <= 0L || amount > cap - balance {" || ALL_OK=0
measure_module "${SCRATCH}/m2.json" "libs/identity" "" "hash.mbt" "pub fn is_valid_sha256_hex(" || ALL_OK=0
measure_module "${SCRATCH}/m3.json" "games/selunecraft" "js" "src/survival/vitals.mbt" "let cur = @kernel.clamp_vital(self.health)" || ALL_OK=0

if [ "$ALL_OK" -ne 1 ]; then
  echo "ERROR: incremental timing trial failed; refusing to write passing receipt" >&2
  exit 1
fi

M1="$(cat "${SCRATCH}/m1.json")"
M2="$(cat "${SCRATCH}/m2.json")"
M3="$(cat "${SCRATCH}/m3.json")"
VERDICT="passed"

MOOTC="$(moonc -v 2>&1 | head -n 1)"
MOONV="$(moon version 2>&1 | head -n 1)"
NOW_UTC="$(date -u +%Y-%m-%dT%H:%M:%SZ)"

mkdir -p "$(dirname "$OUT_PATH")"
cat > "$OUT_PATH" <<EOF
{
  "schema": "selune-moon-incremental-receipt/1",
  "recorded_at_utc": "${NOW_UTC}",
  "host": "$(hostname) ($(uname -s | tr '[:upper:]' '[:lower:]')-$(uname -m))",
  "moon_version": "${MOONV}",
  "moonc_version": "${MOOTC}",
  "script": "scripts/measure-moon-incremental.sh",
  "trials_per_metric": ${TRIALS},
  "verdict": "${VERDICT}",
  "modules": [
    ${M1},
    ${M2},
    ${M3}
  ]
}
EOF
node -e 'const d = JSON.parse(require("fs").readFileSync(process.argv[1],"utf8")); console.log("INCREMENTAL_RECEIPT_OK modules=" + d.modules.map(m => `${m.module}(warm_chk=${m.warm_check.median_ms}ms,warm_tst=${m.warm_test.median_ms}ms,edit_chk=${m.one_fn_edit_check.median_ms}ms,edit_tst=${m.one_fn_edit_test.median_ms}ms)`).join(", "));' "$OUT_PATH"
