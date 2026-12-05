#!/usr/bin/env bash
set -euo pipefail

ref_dir="$(cd "$(dirname "$0")/.." && pwd)"
repo_dir="$(cd "$ref_dir/../.." && pwd)"
out_dir="$(mktemp -d)"
trap 'rm -f "$out_dir/lean" "$out_dir/moon"; rmdir "$out_dir"' EXIT

(
  cd "$ref_dir"
  nix develop "$ref_dir" --command lake build crossing-oracle >&2
  "$ref_dir/.lake/build/bin/crossing-oracle"
) > "$out_dir/lean"

(
  cd "$repo_dir/libs/crypto_field"
  nix develop "$ref_dir" --command moon run cmd/ref_oracle --target native
) > "$out_dir/moon"

test "$(wc -l < "$out_dir/lean")" -eq 79
test "$(wc -l < "$out_dir/moon")" -eq 79
diff -u "$out_dir/lean" "$out_dir/moon"
printf 'Fp79 -> Fn67: 79/79 Lean and MoonBit outputs match\n'
