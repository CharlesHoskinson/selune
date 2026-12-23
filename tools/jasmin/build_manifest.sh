#!/usr/bin/env bash
# Compose the build inventory without rewriting the release evidence manifest.
# The companion may add targets, but cannot replace an existing kernel or policy.
set -euo pipefail
root=${1:?usage: build_manifest.sh CRYPTO_JASMIN_ROOT}
base="$root/gen/JASMIN-MANIFEST.json"
build="$root/gen/JASMIN-BUILD.json"
sha=$(sha256sum "$base" | awk '{print $1}')
jq -es --arg sha "$sha" '
  def digest: type=="string" and test("^[0-9a-f]{64}$");
  def path: test("^[A-Za-z0-9_./+-]+$") and (split("/") | all(. != "" and . != "." and . != ".."));
  def unique_field(k): (map(.[k]) | unique | length) == length;
  if length != 2 then error("expected one release and one build document") else . end |
  .[0] as $base | .[1] as $b |
  if $b.schema != "selune.jasmin.build/1" or $b.release_sha256 != $sha
    then error("release manifest hash or build schema mismatch") else . end |
  if ($b.inputs | type) != "object" or
    ($b.inputs | to_entries | any(
        (.key | path | not) or (.value | digest | not) or
        (.key as $k | ($base.c11_sources | has($k)) and
         $k != "Makefile" and $k != "csrc/verify_manifest.sh" and
         $k != "csrc/check_relational_elf.sh")))
    then error("invalid build input or replacement of a release input") else . end |
  $base | .c11_sources += $b.inputs | .artifacts += $b.artifacts |
  if (.artifacts | unique_field("id") and unique_field("source") and unique_field("generated_asm") and
    all((.source | path) and (.generated_asm | path) and (.source_sha256 | digest))) and
    ($b.artifacts | length > 0 and all(.committed_sha256 | digest))
    then . else error("missing, invalid or duplicate build artifact") end |
  # Derive current counts from host pins. Historical text in the release
  # record cannot attest a later build.
  (.artifacts | length) as $total |
  [.artifacts[] | select((.generated_sha256_muninn | digest) and
                         (.generated_sha256_huginn | digest))] as $both |
  ($both | map(select(.generated_sha256_muninn == .generated_sha256_huginn)) | length) as $equal |
  .assurance_gates.reproducibility |= (
    del(.host_pinned_exception, .receipt) |
    .dual_host_bit_identical_count = ([$equal,$total]|map(tostring)|join("/")) |
    .dual_host_mismatches = (($both|length) - $equal) |
    .awaiting_second_host = ($total - ($both|length)) |
    .verdict = "OPEN. Inventory only. Run make repro for a measured verdict."
  )
' "$base" "$build"
