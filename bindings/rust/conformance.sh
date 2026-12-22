#!/usr/bin/env bash
set -euo pipefail
worker=$(realpath -e -- "${1:?usage: conformance.sh /path/to/selune-mcw-crypto}")
cd "$(dirname "$0")"
jq -r '(.sha256[] | ["sha256", .id, .message_hex, .digest_hex]),
       (.ecdsa[] | ["ecdsa", .id, .profile, .pubkey_hex, .digest_hex, .signature_hex, .expected_outcome]) | @tsv' \
       ../../ffi/conformance/vectors.json |
  cargo run --offline --locked --release --example verify -- "$worker"
