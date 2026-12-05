#!/usr/bin/env bash
# Selûne Pure-MoonBit Halmos Prose & Diagram-Label Linter Driver (Zero Python)
# Compiles and caches a thin native CLI executable under _build/halmos-lint-cli
# against skills/halmos/lint_mbt (hoskinson/halmos_lint@0.3.0), then executes it.
set -euo pipefail

resolve_script_dir() {
  local src="${BASH_SOURCE[0]}"
  while [ -L "$src" ]; do
    local dir
    dir="$(cd -P "$(dirname "$src")" && pwd)"
    src="$(readlink "$src")"
    [[ "$src" != /* ]] && src="$dir/$src"
  done
  cd -P "$(dirname "$src")" && pwd
}

SCRIPT_DIR="$(resolve_script_dir)"
REPO_ROOT="$(cd -P "$SCRIPT_DIR/.." && pwd)"

for _p in \
  "${MOON_HOME:-$HOME/.moon}/bin" \
  "$HOME/.local/bin"; do
  if [ -d "$_p" ] && [[ ":$PATH:" != *":$_p:"* ]]; then
    PATH="$_p:$PATH"
  fi
done
export PATH
export LC_ALL="${LC_ALL:-C}"
export TZ="${TZ:-UTC}"

die() {
  echo "[halmos-lint] ERROR: $*" >&2
  exit 1
}

info() {
  echo "[halmos-lint] $*" >&2
}

run_scoped() {
  local mem_max="${SELUNE_MEMORY_MAX:-8G}"
  local swap_max="${SELUNE_SWAP_MAX:-2G}"
  if [ "${SELUNE_NO_SCOPE:-0}" != "1" ] \
    && [ "$(uname -s)" = "Linux" ] \
    && command -v systemd-run >/dev/null 2>&1 \
    && [ -n "${DBUS_SESSION_BUS_ADDRESS:-}" ]; then
    systemd-run --user --scope --quiet \
      -p "MemoryMax=${mem_max}" \
      -p "MemorySwapMax=${swap_max}" \
      -- "$@"
  else
    "$@"
  fi
}

usage() {
  cat <<'EOF'
Usage: selune halmos-lint [OPTIONS] <path>...

Runs the pure-MoonBit deterministic Halmos exposition linter
(skills/halmos/lint_mbt, rules HLM-001..HLM-007) with zero Python.
Builds a cached native binary once under _build/halmos-lint-cli/.

Options:
  --json                    Emit deterministic JSON report to stdout
  --strict                  Treat warnings as failures (exit 1 on any warning)
  --html                    Force HTML paragraph extraction mode for all paths
  --markdown                Force Markdown paragraph extraction mode for all paths
  --label <TEXT>            Require verbatim SVG diagram label in prose (HLM-007; repeatable)
  --expected-label <TEXT>   Alias for --label
  -h, --help                Show this help message

Environment:
  SELUNE_REBUILD_HALMOS_LINT=1   Force rebuild of cached native linter binary
EOF
}

if [ $# -eq 0 ]; then
  usage
  exit 2
fi

case "${1:-}" in
  -h|--help|help)
    usage
    exit 0
    ;;
esac

LINT_LIB_DIR="$REPO_ROOT/skills/halmos/lint_mbt"
[ -f "$LINT_LIB_DIR/moon.mod" ] || die "Pure-MoonBit linter module not found at $LINT_LIB_DIR"

WRAPPER_VERSION="halmos-lint-cli-v1"
CACHE_DIR="$REPO_ROOT/_build/halmos-lint-cli"
STAMP_FILE="$CACHE_DIR/.wrapper-stamp"
BIN_PATH="$CACHE_DIR/_build/native/release/build/hoskinson/halmos_lint_cli/halmos_lint_cli.exe"
ALT_BIN_PATH="$CACHE_DIR/_build/native/release/build/halmos_lint_cli.exe"

write_wrapper_sources() {
  mkdir -p "$CACHE_DIR"

  cat >"$CACHE_DIR/moon.work" <<'EOF'
members = [
  ".",
  "../../skills/halmos/lint_mbt",
]
EOF

  cat >"$CACHE_DIR/moon.mod" <<'EOF'
name = "hoskinson/halmos_lint_cli"
version = "0.3.0"
license = "Apache-2.0"
description = "Cached native CLI driver for hoskinson/halmos_lint"

import {
  "hoskinson/halmos_lint@0.3.0",
}
EOF

  cat >"$CACHE_DIR/moon.pkg" <<'EOF'
pkgtype(kind: "executable")

supported_targets = "native"

import {
  "hoskinson/halmos_lint" @halmos,
  "moonbitlang/core/encoding/utf8",
  "moonbitlang/core/env",
}

options(
  "native-stub": [ "halmos_cli_stub.c" ],
)
EOF

  cat >"$CACHE_DIR/halmos_cli_stub.c" <<'EOF'
#define _POSIX_C_SOURCE 200809L
#include <moonbit.h>
#include <errno.h>
#include <fcntl.h>
#include <limits.h>
#include <stdint.h>
#include <stdlib.h>
#include <string.h>
#include <sys/stat.h>
#include <unistd.h>

#ifndef PATH_MAX
#define PATH_MAX 4096
#endif

static void copy_cstr(const uint8_t *src, int32_t len, char *dst, size_t cap) {
  if (len < 0) len = 0;
  size_t n = (size_t)len;
  if (n >= cap) n = cap - 1;
  if (n > 0) memcpy(dst, src, n);
  dst[n] = '\0';
}

MOONBIT_FFI_EXPORT
int32_t halmos_file_size(const uint8_t *path_buf, int32_t path_len) {
  char path[PATH_MAX];
  copy_cstr(path_buf, path_len, path, sizeof(path));
  struct stat st;
  if (stat(path, &st) != 0 || !S_ISREG(st.st_mode)) return -1;
  if (st.st_size < 0 || st.st_size > 16 * 1024 * 1024) return -2;
  return (int32_t)st.st_size;
}

MOONBIT_FFI_EXPORT
int32_t halmos_read_file(
    const uint8_t *path_buf, int32_t path_len,
    uint8_t *out_buf, int32_t out_cap) {
  if (out_cap <= 0) return 0;
  char path[PATH_MAX];
  copy_cstr(path_buf, path_len, path, sizeof(path));
  int fd = open(path, O_RDONLY);
  if (fd < 0) return -1;
  int32_t total = 0;
  while (total < out_cap) {
    ssize_t r = read(fd, out_buf + total, (size_t)(out_cap - total));
    if (r < 0) {
      if (errno == EINTR) continue;
      close(fd);
      return -1;
    }
    if (r == 0) break;
    total += (int32_t)r;
  }
  close(fd);
  return total;
}

MOONBIT_FFI_EXPORT
void halmos_exit(int32_t code) {
  exit((int)code);
}
EOF

  cat >"$CACHE_DIR/main.mbt" <<'EOF'
///|
#borrow(path_buf)
extern "c" fn ffi_file_size(path_buf : Bytes, path_len : Int) -> Int = "halmos_file_size"

///|
#borrow(path_buf, out_buf)
extern "c" fn ffi_read_file(
  path_buf : Bytes,
  path_len : Int,
  out_buf : FixedArray[Byte],
  out_cap : Int,
) -> Int = "halmos_read_file"

///|
extern "c" fn ffi_exit(code : Int) -> Unit = "halmos_exit"

///|
fn read_text_file(path : String) -> String? {
  let pb = @utf8.encode(path)
  let sz = ffi_file_size(pb, pb.length())
  if sz < 0 {
    return None
  }
  if sz == 0 {
    return Some("")
  }
  let buf = FixedArray::make(sz, b'\x00')
  let n = ffi_read_file(pb, pb.length(), buf, sz)
  if n < 0 {
    return None
  }
  if n == sz {
    return Some(@utf8.decode_lossy(Bytes::from_array(buf[:])))
  }
  let exact = FixedArray::make(n, b'\x00')
  for i = 0; i < n; i = i + 1 {
    exact[i] = buf[i]
  }
  Some(@utf8.decode_lossy(Bytes::from_array(exact[:])))
}

///|
fn is_html_path(path : String) -> Bool {
  let lower = path.to_lower()
  lower.has_suffix(".html") || lower.has_suffix(".htm")
}

///|
fn json_escape(s : String) -> String {
  let sb = StringBuilder(capacity=s.length() + 4)
  sb.write_char('"')
  for ch in s {
    let cp = ch.to_int()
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
    } else if cp < 0x20 {
      sb.write_char(' ')
    } else {
      sb.write_char(ch)
    }
  }
  sb.write_char('"')
  sb.to_string()
}

///|
fn main {
  let args = @env.args()
  let mut as_json = false
  let mut strict = false
  let mut mode = 0 // 0 = auto, 1 = html, 2 = markdown
  let labels : Array[String] = []
  let paths : Array[String] = []
  let mut after_dd = false

  let mut i = 1
  while i < args.length() {
    let a = args[i]
    if after_dd {
      paths.push(a)
      i = i + 1
      continue
    }
    if a == "--" {
      after_dd = true
      i = i + 1
    } else if a == "--json" {
      as_json = true
      i = i + 1
    } else if a == "--strict" {
      strict = true
      i = i + 1
    } else if a == "--html" {
      mode = 1
      i = i + 1
    } else if a == "--markdown" {
      mode = 2
      i = i + 1
    } else if (a == "--label" || a == "--expected-label") &&
      i + 1 < args.length() {
      labels.push(args[i + 1])
      i = i + 2
    } else if a.has_prefix("--label=") {
      labels.push(a.unsafe_substring(start=8, end=a.length()))
      i = i + 1
    } else if a.has_prefix("--expected-label=") {
      labels.push(a.unsafe_substring(start=17, end=a.length()))
      i = i + 1
    } else if a.has_prefix("-") {
      println("[halmos-lint] ERROR: unknown option: " + a)
      ffi_exit(2)
    } else {
      paths.push(a)
      i = i + 1
    }
  }

  if paths.is_empty() {
    println("[halmos-lint] ERROR: provide at least one file path to lint.")
    ffi_exit(2)
  }

  let mut total_errors = 0
  let mut total_warnings = 0
  let mut files_passed = 0
  let mut files_failed = 0
  let json_items : Array[String] = []

  for p in paths {
    match read_text_file(p) {
      None => {
        files_failed = files_failed + 1
        total_errors = total_errors + 1
        if as_json {
          json_items.push(
            "{\"file\":" +
            json_escape(p) +
            ",\"error\":\"unreadable or non-regular file\",\"passed\":false}",
          )
        } else {
          println("[FAIL] " + p + " (unreadable or non-regular file)")
        }
      }
      Some(txt) => {
        let html_flag = if mode == 1 {
          true
        } else if mode == 2 {
          false
        } else {
          is_html_path(p)
        }
        let rep = @halmos.lint_prose(
          txt,
          is_html=html_flag,
          expected_labels=labels,
        )
        let ok = if strict {
          rep.passed && rep.warning_count == 0
        } else {
          rep.passed
        }
        total_errors = total_errors + rep.error_count
        total_warnings = total_warnings + rep.warning_count
        if ok {
          files_passed = files_passed + 1
        } else {
          files_failed = files_failed + 1
        }
        if as_json {
          json_items.push(
            "{\"file\":" +
            json_escape(p) +
            ",\"strict\":" +
            strict.to_string() +
            ",\"ok\":" +
            ok.to_string() +
            ",\"report\":" +
            rep.to_json() +
            "}",
          )
        } else {
          let tag = if !ok {
            "FAIL"
          } else if rep.warning_count > 0 {
            "WARN"
          } else {
            "PASS"
          }
          println(
            "[" +
            tag +
            "] " +
            p +
            " (errors=" +
            rep.error_count.to_string() +
            ", warnings=" +
            rep.warning_count.to_string() +
            ", sentences=" +
            rep.sentence_count.to_string() +
            ", words=" +
            rep.word_count.to_string() +
            ")",
          )
          for iss in rep.issues {
            println(
              "  " +
              iss.rule_id +
              " [" +
              iss.severity.as_str() +
              "] line " +
              iss.line.to_string() +
              ": " +
              iss.detail +
              " | \"" +
              iss.excerpt +
              "\"",
            )
          }
        }
      }
    }
  }

  let all_ok = files_failed == 0
  if as_json {
    let sb = StringBuilder(capacity=256 + json_items.length() * 256)
    sb.write_string("{\"ok\":")
    sb.write_string(all_ok.to_string())
    sb.write_string(",\"strict\":")
    sb.write_string(strict.to_string())
    sb.write_string(",\"files_checked\":")
    sb.write_string(paths.length().to_string())
    sb.write_string(",\"files_passed\":")
    sb.write_string(files_passed.to_string())
    sb.write_string(",\"files_failed\":")
    sb.write_string(files_failed.to_string())
    sb.write_string(",\"total_errors\":")
    sb.write_string(total_errors.to_string())
    sb.write_string(",\"total_warnings\":")
    sb.write_string(total_warnings.to_string())
    sb.write_string(",\"results\":[")
    for idx = 0; idx < json_items.length(); idx = idx + 1 {
      if idx > 0 {
        sb.write_char(',')
      }
      sb.write_string(json_items[idx])
    }
    sb.write_string("]}")
    println(sb.to_string())
  } else if paths.length() > 1 {
    println(
      "[halmos-lint] Summary: " +
      files_passed.to_string() +
      "/" +
      paths.length().to_string() +
      " passed, " +
      files_failed.to_string() +
      " failed (errors=" +
      total_errors.to_string() +
      ", warnings=" +
      total_warnings.to_string() +
      ")",
    )
  }

  if !all_ok {
    ffi_exit(1)
  }
}
EOF

  printf '%s\n' "$WRAPPER_VERSION" >"$STAMP_FILE"
}

resolve_cached_bin() {
  if [ -x "$BIN_PATH" ]; then
    printf '%s' "$BIN_PATH"
  elif [ -x "$ALT_BIN_PATH" ]; then
    printf '%s' "$ALT_BIN_PATH"
  else
    printf '%s' ""
  fi
}

toolchain_stamp_key() {
  local lock="$REPO_ROOT/toolchain.lock"
  local lock_hash="missing"
  if [ -f "$lock" ]; then
    if command -v sha256sum >/dev/null 2>&1; then
      lock_hash="$(sha256sum "$lock" | awk '{print $1}')"
    elif command -v shasum >/dev/null 2>&1; then
      lock_hash="$(shasum -a 256 "$lock" | awk '{print $1}')"
    else
      lock_hash="unavailable"
    fi
  fi
  local moon_ver="unknown"
  if command -v moon >/dev/null 2>&1; then
    moon_ver="$(moon version 2>/dev/null | head -n 1 || echo unknown)"
  fi
  printf '%s|%s|%s' "$WRAPPER_VERSION" "$lock_hash" "$moon_ver"
}

EXPECTED_STAMP="$(toolchain_stamp_key)"
CURRENT_BIN="$(resolve_cached_bin)"
NEED_BUILD=0
if [ -z "$CURRENT_BIN" ] || [ "${SELUNE_REBUILD_HALMOS_LINT:-0}" = "1" ] || [ "${SELUNE_REBUILD_ALL:-0}" = "1" ]; then
  NEED_BUILD=1
elif [ ! -f "$STAMP_FILE" ] || [ "$(cat "$STAMP_FILE" 2>/dev/null || true)" != "$EXPECTED_STAMP" ]; then
  NEED_BUILD=1
elif [ -n "$(find "$LINT_LIB_DIR" -maxdepth 2 -not -path '*/_build/*' -type f \( -name '*.mbt' -o -name 'moon.mod' -o -name 'moon.pkg' \) -newer "$CURRENT_BIN" 2>/dev/null)" ]; then
  NEED_BUILD=1
elif [ "$SCRIPT_DIR/selune-halmos-lint.sh" -nt "$CURRENT_BIN" ]; then
  NEED_BUILD=1
fi

if [ "$NEED_BUILD" -eq 1 ]; then
  command -v moon >/dev/null 2>&1 || die "'moon' not found on PATH. Run './bin/selune doctor'."
  info "Building cached native Halmos linter binary (_build/halmos-lint-cli) ..."
  write_wrapper_sources
  (
    cd "$CACHE_DIR"
    run_scoped moon build --target native --release --deny-warn
  ) >&2
  printf '%s\n' "$EXPECTED_STAMP" >"$STAMP_FILE"
  CURRENT_BIN="$(resolve_cached_bin)"
fi

[ -x "$CURRENT_BIN" ] || die "Cached Halmos linter binary not found under $CACHE_DIR/_build/native/release/build/"
exec "$CURRENT_BIN" "$@"
