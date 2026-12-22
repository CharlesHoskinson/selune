#!/usr/bin/env bash
# Silverfire v0.4.0 Live Positive & Negative Control Suite for SFC-012 & SFC-013
#
# Proves:
#   - Strict 9/9 raw byte parity admission with pinned OCaml 5.3.0, opam lock digest,
#     jasminc 2026.09.0 ELF SHA-256, and canonical build path
#   - Extensibility to (9+K)/(9+K) with new ARMv8-A Jasmin targets (C01 integration)
#   - Immediate rejection of OCaml version drift (5.2.1 vs 5.3.0) in binary or opam lock
#   - Immediate rejection of a 1-byte flip in ANY .s output (x86-64 field, x86-64 point, ARM64)
#   - Immediate rejection of normalized-diff-only mutations (comment/whitespace),
#     host-pinned exceptions, opam lock drift, jasminc SHA-256 drift, non-deterministic
#     rebuilds, non-canonical build paths, non-ELF shims, and weakened manifest policy
#   - Honest fail-closed rejection on the live repo while muninn remains on OCaml 5.2.1
#   - Full SFC-013 positive (incl. receipt round-trip & v0.3.2 comparator pin) + 20 negative
#     controls (boundary, regressions, BCa UCB, self-comparison, provenance, raw_pairs digest,
#     reported BCa mismatch, and CLI --frozen-ref HEAD rejection) via run_huginn_full_wire_p256.sh
#
# Zero Python: bash + clang + jq + sha256sum + node (via run_huginn_full_wire_p256.sh).
set -euo pipefail

require_cmd() {
    command -v "$1" >/dev/null 2>&1 || {
        echo "FAIL [MISSING_TOOL]: required command '$1' not found" >&2
        exit 1
    }
}

require_cmd jq
require_cmd sha256sum
require_cmd awk
require_cmd tar
require_cmd clang
require_cmd readlink
require_cmd git
require_cmd node

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
REPO_ROOT="$(cd "${SCRIPT_DIR}/../.." && pwd)"
VERIFY_SCRIPT="${SCRIPT_DIR}/verify_raw_repro_v040.sh"
P256_SCRIPT="${SCRIPT_DIR}/run_huginn_full_wire_p256.sh"
LIVE_ROOT="${REPO_ROOT}/libs/crypto_jasmin"

REAL_JASMINC="${JASMINC:-$(PATH="$HOME/.local/bin:$HOME/.local/opt/jasmin-2026.09.0/bin:$PATH" command -v jasminc || true)}"
if [ -z "$REAL_JASMINC" ] || [ ! -x "$REAL_JASMINC" ]; then
    echo "FAIL [JASMINC_MISSING]: real jasminc 2026.09.0 required to run live repro gate controls" >&2
    exit 1
fi
REAL_JASMINC="$(readlink -f "$REAL_JASMINC")"

HOST_ARCH="$(uname -m)"
case "$HOST_ARCH" in
    aarch64) HOST_KEY="muninn_aarch64" ;;
    x86_64)  HOST_KEY="huginn_x86_64" ;;
    *)
        echo "FAIL [UNSUPPORTED_HOST_ARCH]: ${HOST_ARCH}" >&2
        exit 1
        ;;
esac

SCRATCH_BASE="/mnt/ai-scratch"
if [ ! -d "$SCRATCH_BASE" ] || [ ! -w "$SCRATCH_BASE" ]; then
    SCRATCH_BASE="${TMPDIR:-/tmp}"
fi
STAGE="$(mktemp -d "${SCRATCH_BASE}/selune-c06-repro-gate.XXXXXX")"
TEST_CANONICAL_STAGE="/tmp/selune-jasmin-repro-test-$$"
TEST_CANONICAL_LOCK="/tmp/selune-jasmin-repro-test-$$.lock"
TEST_CANONICAL_PATH="${TEST_CANONICAL_STAGE}/libs/crypto_jasmin"

cleanup() {
    rm -rf "${STAGE:?}"
    rm -rf "${TEST_CANONICAL_STAGE:?}" "${TEST_CANONICAL_LOCK:?}"
}
trap cleanup EXIT

file_sha256() {
    sha256sum "$1" | awk '{print $1}'
}

# Build genuine ELF test shims wrapping the real jasminc 2026.09.0 binary so we can
# test exact OCaml 5.3.0 vs 5.2.1 detection and rebuild non-determinism without any
# production bypass flags in verify_raw_repro_v040.sh.
build_elf_shim() {
    local out_bin="$1"
    local ocaml_ver="$2"
    local nondet_flag="$3"
    local nondet_state="${4:-/dev/null}"
    local src_c="${STAGE}/shim_${ocaml_ver}_${nondet_flag}.c"
    cat > "$src_c" <<EOF
#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include <unistd.h>
#include <sys/wait.h>

static const volatile char ocaml_sys_marker[] =
    "Stdlib.at_exit\0" "${ocaml_ver}\0" "Stdlib.Sys.Break\0";

int main(int argc, char **argv) {
    if (ocaml_sys_marker[0] == 0) return 99;
    char **nargv = calloc((size_t)argc + 1, sizeof(char *));
    if (!nargv) return 98;
    nargv[0] = "${REAL_JASMINC}";
    const char *out_path = NULL;
    for (int i = 1; i < argc; i++) {
        nargv[i] = argv[i];
        if (strcmp(argv[i], "-o") == 0 && i + 1 < argc) {
            out_path = argv[i + 1];
        }
    }
    nargv[argc] = NULL;
    if (${nondet_flag} == 0 || out_path == NULL) {
        execv("${REAL_JASMINC}", nargv);
        perror("execv");
        return 127;
    }
    pid_t pid = fork();
    if (pid < 0) return 126;
    if (pid == 0) {
        execv("${REAL_JASMINC}", nargv);
        _exit(127);
    }
    int st = 0;
    if (waitpid(pid, &st, 0) < 0) return 125;
    if (!WIFEXITED(st) || WEXITSTATUS(st) != 0) return WIFEXITED(st) ? WEXITSTATUS(st) : 124;

    int count = 0;
    FILE *cf = fopen("${nondet_state}", "r");
    if (cf) {
        if (fscanf(cf, "%d", &count) != 1) count = 0;
        fclose(cf);
    }
    count++;
    cf = fopen("${nondet_state}", "w");
    if (cf) {
        fprintf(cf, "%d\n", count);
        fclose(cf);
    }
    if (count == 2) {
        FILE *of = fopen(out_path, "ab");
        if (of) {
            fputc('\n', of);
            fclose(of);
        }
    }
    return 0;
}
EOF
    clang -O2 -Wall -Wextra -Werror "$src_c" -o "$out_bin"
}

SHIM_530="${STAGE}/jasminc_elf_530"
SHIM_521="${STAGE}/jasminc_elf_521"
NONDET_COUNTER="${STAGE}/nondet_counter.txt"
SHIM_NONDET="${STAGE}/jasminc_elf_nondet"
NON_ELF_SCRIPT="${STAGE}/jasminc_non_elf.sh"

build_elf_shim "$SHIM_530" "5.3.0" 0
build_elf_shim "$SHIM_521" "5.2.1" 0
build_elf_shim "$SHIM_NONDET" "5.3.0" 1 "$NONDET_COUNTER"

cat > "$NON_ELF_SCRIPT" <<EOF
#!/usr/bin/env bash
# Stdlib.at_exit
# 5.3.0
# Stdlib.Sys.Break
exec "${REAL_JASMINC}" "\$@"
EOF
chmod +x "$NON_ELF_SCRIPT"

SHIM_530_SHA="$(file_sha256 "$SHIM_530")"
SHIM_521_SHA="$(file_sha256 "$SHIM_521")"
SHIM_NONDET_SHA="$(file_sha256 "$SHIM_NONDET")"
NON_ELF_SHA="$(file_sha256 "$NON_ELF_SCRIPT")"

# Create pinned opam switch export fixtures (5.3.0 valid, 5.2.1 drift, JSON C03 lock)
OPAM_530="${STAGE}/opam-switch-export-5.3.0.txt"
cat > "$OPAM_530" <<'EOF'
opam-version: "2.0"
compiler: ["ocaml-base-compiler.5.3.0"]
roots: [
  "jasmin.2026.09.0"
  "ocaml-base-compiler.5.3.0"
]
installed: [
  "jasmin.2026.09.0"
  "ocaml-base-compiler.5.3.0"
]
EOF
OPAM_530_SHA="$(file_sha256 "$OPAM_530")"

OPAM_521="${STAGE}/opam-switch-export-5.2.1.txt"
sed 's/5\.3\.0/5.2.1/g' "$OPAM_530" > "$OPAM_521"
OPAM_521_SHA="$(file_sha256 "$OPAM_521")"

OPAM_JSON_530="${STAGE}/jasmin-ocaml-lock.json"
jq -n '{
  schema: "silverfire.toolchain.jasmin-ocaml-lock.v1",
  dual_host_ocaml530_jasmin_aligned: true,
  target_closure: {
    ocaml_version: "5.3.0",
    opam_version: "2.6.1",
    opam_switch_name: "selune-v040-5.3.0",
    opam_base_export_sha256: "cb6a3c3550de4a4add8d3c9aad1475c7b656c3b2ef32e5934fddf1f8ce1f8b86",
    jasmin_version: "2026.09.0"
  },
  hosts: {
    muninn: { active_jasmin_install: { detected_ocaml_runtime_version: "5.3.0", jasmin_version: "2026.09.0" } },
    huginn: { active_jasmin_install: { detected_ocaml_runtime_version: "5.3.0", jasmin_version: "2026.09.0" } }
  }
}' > "$OPAM_JSON_530"
OPAM_JSON_530_SHA="$(file_sha256 "$OPAM_JSON_530")"

OPAM_BASE_ONLY="${STAGE}/opam-base-only-no-jasmin.export"
cat > "$OPAM_BASE_ONLY" <<'EOF'
opam-version: "2.0"
compiler: ["ocaml-base-compiler.5.3.0"]
roots: ["binsec.0.11.3" "ocaml-base-compiler.5.3.0" "unisim_archisec.0.0.14"]
installed: ["binsec.0.11.3" "ocaml-base-compiler.5.3.0" "unisim_archisec.0.0.14"]
EOF
OPAM_BASE_ONLY_SHA="$(file_sha256 "$OPAM_BASE_ONLY")"

# Build a synthetic positive fixture from every active target.
PASS_BASE="${STAGE}/pass_base"
mkdir -p "$PASS_BASE"
(cd "$LIVE_ROOT" && tar -cf - jazz gen Makefile) | (cd "$PASS_BASE" && tar -xf -)

bash "$SCRIPT_DIR/build_manifest.sh" "$LIVE_ROOT" > "$PASS_BASE/gen/JASMIN-MANIFEST.json"
rm -f "${PASS_BASE:?}/gen/JASMIN-BUILD.json"
# The synthetic two-host pins below exist only in this temporary fixture.
mkdir -p "${PASS_BASE}/gen/x86_64" "${PASS_BASE}/gen/aarch64"
while IFS=$'\t' read -r art_id src asm flags; do
    # shellcheck disable=SC2086
    (cd "$PASS_BASE" && env -i PATH="$(dirname "$REAL_JASMINC"):/usr/bin:/bin" HOME="$STAGE" LC_ALL=C LANG=C TZ=UTC "$REAL_JASMINC" $flags -o "$asm" "$src" >/dev/null 2>&1)
    new_sha="$(file_sha256 "${PASS_BASE}/${asm}")"
    tmp_m="$(mktemp)"
    jq --arg id "$art_id" --arg sha "$new_sha" '
        .artifacts |= map(
            if .id == $id then
                .generated_sha256_muninn = $sha
                | .generated_sha256_huginn = $sha
                | .dual_host_bit_identical = true
            else . end
        )
    ' "${PASS_BASE}/gen/JASMIN-MANIFEST.json" > "$tmp_m"
    mv "$tmp_m" "${PASS_BASE}/gen/JASMIN-MANIFEST.json"
done < <(jq -r '.artifacts[] | [.id, .source, .generated_asm, .flags] | @tsv' "${PASS_BASE}/gen/JASMIN-MANIFEST.json")

tmp_m="$(mktemp)"
jq --arg hk "$HOST_KEY" \
   --arg jsha "$SHIM_530_SHA" \
   --arg osha "$OPAM_530_SHA" \
   --arg cpath "$TEST_CANONICAL_PATH" '
    .repro_closure_v040.canonical_build_env.canonical_build_path = $cpath
    | .repro_closure_v040.required_toolchain.hosts[$hk].pinned_ocaml530_jasminc_sha256 = $jsha
    | .repro_closure_v040.required_toolchain.hosts[$hk].pinned_opam_switch_export_sha256 = $osha
    | .repro_closure_v040.required_toolchain.hosts[$hk].observed_ocaml_version = "5.3.0"
' "${PASS_BASE}/gen/JASMIN-MANIFEST.json" > "$tmp_m"
mv "$tmp_m" "${PASS_BASE}/gen/JASMIN-MANIFEST.json"

clone_pass_base() {
    local dst="$1"
    rm -rf "${dst:?}"
    mkdir -p "$dst"
    (cd "$PASS_BASE" && tar -cf - .) | (cd "$dst" && tar -xf -)
}

assert_pass() {
    local label="$1"
    local root="$2"
    local jbin="$3"
    local opam_f="$4"
    local want_n="$5"
    local rcp="${STAGE}/${label}_receipt.json"
    if ! bash "$VERIFY_SCRIPT" \
        --root "$root" \
        --jasminc "$jbin" \
        --opam-export "$opam_f" \
        --host-key "$HOST_KEY" \
        --receipt-out "$rcp" >/dev/null 2>&1; then
        echo "FAIL [positive control ${label}]: expected PASS but verify_raw_repro_v040.sh failed!" >&2
        cat "$rcp" >&2 || true
        exit 1
    fi
    jq -e --argjson n "$want_n" '
        .verdict == "PASS" and
        .summary.inventory_exact_match == true and
        .summary.expected_targets == $n and
        .summary.total_targets == $n and
        .summary.strict_raw_matched == $n and
        .summary.failure_count == 0
    ' "$rcp" >/dev/null || {
        echo "FAIL [positive control ${label}]: unexpected receipt content" >&2
        cat "$rcp" >&2
        exit 1
    }
    echo "PASS [SFC-012 positive control] ${label} (${want_n}/${want_n} strict raw byte parity)"
}

BASE_TARGET_COUNT="$(jq -r '.artifacts | length' "${PASS_BASE}/gen/JASMIN-MANIFEST.json")"
if [ "$BASE_TARGET_COUNT" -lt 15 ]; then
    echo "FAIL [setup]: expected >= 15 baseline+ARM64 targets in live manifest, got ${BASE_TARGET_COUNT}" >&2
    exit 1
fi

assert_reject() {
    local label="$1"
    local root="$2"
    local jbin="$3"
    local opam_f="$4"
    local want_code="$5"
    shift 5
    local stage_log="$STAGE/${label}.log"
    local rcp="${STAGE}/${label}_receipt.json"
    if bash "$VERIFY_SCRIPT" \
        --root "$root" \
        --jasminc "$jbin" \
        --opam-export "$opam_f" \
        --host-key "$HOST_KEY" \
        --receipt-out "$rcp" "$@" >"$stage_log" 2>&1; then
        echo "FAIL [neg-control ${label}]: expected rejection (${want_code}) but gate passed!" >&2
        cat "$rcp" >&2 || true
        exit 1
    fi
    if [[ ! -s "$rcp" ]]; then
        echo "FAIL [neg-control ${label}]: verifier did not produce a receipt" >&2
        tail -10 "$stage_log" >&2
        exit 1
    fi
    if ! jq -e --arg code "$want_code" '
        .verdict == "FAIL" and
        (.failures | any(startswith($code + ":")))
    ' "$rcp" >/dev/null; then
        echo "FAIL [neg-control ${label}]: expected failure code '${want_code}', got:" >&2
        jq '{verdict, failures}' "$rcp" >&2 || true
        exit 1
    fi
    echo "PASS [SFC-012 neg-control rejected] ${label} (${want_code})"
}

# --- POSITIVE CONTROLS ---
# PC-1: N/N strict raw byte parity baseline (9 baseline + all registered ARMv8-A targets)
clone_pass_base "${STAGE}/pc1"
assert_pass "pc1_baseline_${BASE_TARGET_COUNT}_of_${BASE_TARGET_COUNT}" "${STAGE}/pc1" "$SHIM_530" "$OPAM_530" "$BASE_TARGET_COUNT"

# PC-2: (N+1)/(N+1) ARMv8-A extensibility control (C01+ integration)
clone_pass_base "${STAGE}/pc2"
cat > "${STAGE}/pc2/jazz/aarch64/c01_ext_probe.jazz" <<'EOF'
export fn sfj_arm_c01_ext_probe(reg u64 a b) -> reg u64 {
  reg u64 r;
  r = a;
  r += b;
  return r;
}
EOF
(cd "${STAGE}/pc2" && "$REAL_JASMINC" -arch armv8a -stack-zero loop -wall -o gen/aarch64/c01_ext_probe.s jazz/aarch64/c01_ext_probe.jazz)
c01_src_sha="$(file_sha256 "${STAGE}/pc2/jazz/aarch64/c01_ext_probe.jazz")"
c01_asm_sha="$(file_sha256 "${STAGE}/pc2/gen/aarch64/c01_ext_probe.s")"
tmp_m="$(mktemp)"
jq --arg ssha "$c01_src_sha" --arg asha "$c01_asm_sha" '
    .artifacts += [{
        id: "c01_ext_probe_armv8a",
        round: "v0.4.0-C01",
        target_arch: "armv8a",
        isolation_class: "arm_ct_kernel",
        source: "jazz/aarch64/c01_ext_probe.jazz",
        source_sha256: $ssha,
        generated_asm: "gen/aarch64/c01_ext_probe.s",
        generated_sha256_muninn: $asha,
        generated_sha256_huginn: $asha,
        dual_host_bit_identical: true,
        strict_raw_parity_required: true,
        flags: "-arch armv8a -stack-zero loop -wall",
        compile_cmd: "jasminc -arch armv8a -stack-zero loop -wall -o gen/aarch64/c01_ext_probe.s jazz/aarch64/c01_ext_probe.jazz",
        exports: ["sfj_arm_c01_ext_probe"]
    }]
' "${STAGE}/pc2/gen/JASMIN-MANIFEST.json" > "$tmp_m"
mv "$tmp_m" "${STAGE}/pc2/gen/JASMIN-MANIFEST.json"
EXT_TARGET_COUNT=$((BASE_TARGET_COUNT + 1))
assert_pass "pc2_arm64_extensible_${EXT_TARGET_COUNT}_of_${EXT_TARGET_COUNT}" "${STAGE}/pc2" "$SHIM_530" "$OPAM_530" "$EXT_TARGET_COUNT"

# PC-3: C03 JSON lock manifest format compatibility
clone_pass_base "${STAGE}/pc3"
tmp_m="$(mktemp)"
jq --arg hk "$HOST_KEY" --arg osha "$OPAM_JSON_530_SHA" '
    .repro_closure_v040.required_toolchain.hosts[$hk].pinned_opam_switch_export_sha256 = $osha
' "${STAGE}/pc3/gen/JASMIN-MANIFEST.json" > "$tmp_m"
mv "$tmp_m" "${STAGE}/pc3/gen/JASMIN-MANIFEST.json"
assert_pass "pc3_c03_json_lock_${BASE_TARGET_COUNT}_of_${BASE_TARGET_COUNT}" "${STAGE}/pc3" "$SHIM_530" "$OPAM_JSON_530" "$BASE_TARGET_COUNT"

# --- NEGATIVE CONTROLS (SFC-012) ---
# NC-1: OCaml version drift 5.2.1 vs 5.3.0 in jasminc binary (even when binary SHA is re-pinned!)
clone_pass_base "${STAGE}/nc1"
tmp_m="$(mktemp)"
jq --arg hk "$HOST_KEY" --arg jsha "$SHIM_521_SHA" '
    .repro_closure_v040.required_toolchain.hosts[$hk].pinned_ocaml530_jasminc_sha256 = $jsha
' "${STAGE}/nc1/gen/JASMIN-MANIFEST.json" > "$tmp_m"
mv "$tmp_m" "${STAGE}/nc1/gen/JASMIN-MANIFEST.json"
assert_reject "nc1_ocaml_521_binary_drift" "${STAGE}/nc1" "$SHIM_521" "$OPAM_530" "OCAML_VERSION_MISMATCH"

# NC-2: OCaml version drift 5.2.1 vs 5.3.0 in opam switch export (even when opam SHA is re-pinned!)
clone_pass_base "${STAGE}/nc2"
tmp_m="$(mktemp)"
jq --arg hk "$HOST_KEY" --arg osha "$OPAM_521_SHA" '
    .repro_closure_v040.required_toolchain.hosts[$hk].pinned_opam_switch_export_sha256 = $osha
' "${STAGE}/nc2/gen/JASMIN-MANIFEST.json" > "$tmp_m"
mv "$tmp_m" "${STAGE}/nc2/gen/JASMIN-MANIFEST.json"
assert_reject "nc2_ocaml_521_opam_lock_drift" "${STAGE}/nc2" "$SHIM_530" "$OPAM_521" "OCAML_VERSION_MISMATCH"

# NC-3: Flip 1 byte in gen/x86_64/secp256k1_fp.s
clone_pass_base "${STAGE}/nc3"
node -e 'const fs=require("fs"),p=process.argv[1],b=fs.readFileSync(p);b[0]^=1;fs.writeFileSync(p,b);' "${STAGE}/nc3/gen/x86_64/secp256k1_fp.s"
assert_reject "nc3_1byte_flip_secp256k1_fp_s" "${STAGE}/nc3" "$SHIM_530" "$OPAM_530" "RAW_BYTE_MISMATCH"

# NC-4: Flip 1 byte in gen/x86_64/p256_point_pub.s
clone_pass_base "${STAGE}/nc4"
node -e 'const fs=require("fs"),p=process.argv[1],b=fs.readFileSync(p);b[16]^=1;fs.writeFileSync(p,b);' "${STAGE}/nc4/gen/x86_64/p256_point_pub.s"
assert_reject "nc4_1byte_flip_p256_point_pub_s" "${STAGE}/nc4" "$SHIM_530" "$OPAM_530" "RAW_BYTE_MISMATCH"

# NC-5: Flip 1 byte in gen/aarch64/sfj_arm_leaves.s
clone_pass_base "${STAGE}/nc5"
node -e 'const fs=require("fs"),p=process.argv[1],b=fs.readFileSync(p);b[8]^=1;fs.writeFileSync(p,b);' "${STAGE}/nc5/gen/aarch64/sfj_arm_leaves.s"
assert_reject "nc5_1byte_flip_arm_leaves_s" "${STAGE}/nc5" "$SHIM_530" "$OPAM_530" "RAW_BYTE_MISMATCH"

# NC-6: Normalized-diff-only comment added to p256_point_pub.s (even with re-pinned manifest hashes!)
clone_pass_base "${STAGE}/nc6"
printf '# harmless comment\n' >> "${STAGE}/nc6/gen/x86_64/p256_point_pub.s"
nc6_sha="$(file_sha256 "${STAGE}/nc6/gen/x86_64/p256_point_pub.s")"
tmp_m="$(mktemp)"
jq --arg sha "$nc6_sha" '
    .artifacts |= map(
        if .id == "p256_point_pub_x86_64" then
            .generated_sha256_muninn = $sha | .generated_sha256_huginn = $sha
        else . end
    )
' "${STAGE}/nc6/gen/JASMIN-MANIFEST.json" > "$tmp_m"
mv "$tmp_m" "${STAGE}/nc6/gen/JASMIN-MANIFEST.json"
assert_reject "nc6_normalized_diff_only_rejected" "${STAGE}/nc6" "$SHIM_530" "$OPAM_530" "RAW_BYTE_MISMATCH"

# NC-7: Host-pinned exception (dual_host_bit_identical: false + divergent huginn hash)
clone_pass_base "${STAGE}/nc7"
tmp_m="$(mktemp)"
jq '
    .artifacts |= map(
        if .id == "p256_point_pub_x86_64" then
            .dual_host_bit_identical = false
            | .generated_sha256_huginn = "356e5a0fbaca830dc2afe23ed365b90e49f86d287a4956b8002aca2f69819908"
        else . end
    )
' "${STAGE}/nc7/gen/JASMIN-MANIFEST.json" > "$tmp_m"
mv "$tmp_m" "${STAGE}/nc7/gen/JASMIN-MANIFEST.json"
assert_reject "nc7_host_pinned_exception_rejected" "${STAGE}/nc7" "$SHIM_530" "$OPAM_530" "HOST_EXCEPTION_FORBIDDEN"

# NC-8: Opam switch export file tampered by 1 byte
clone_pass_base "${STAGE}/nc8"
OPAM_TAMPERED="${STAGE}/opam-tampered.txt"
cp "$OPAM_530" "$OPAM_TAMPERED"
printf '\n' >> "$OPAM_TAMPERED"
assert_reject "nc8_opam_lock_digest_tampered" "${STAGE}/nc8" "$SHIM_530" "$OPAM_TAMPERED" "OPAM_LOCK_MISMATCH"

# NC-9: Opam switch export digest unpinned (null)
clone_pass_base "${STAGE}/nc9"
tmp_m="$(mktemp)"
jq --arg hk "$HOST_KEY" '
    .repro_closure_v040.required_toolchain.hosts[$hk].pinned_opam_switch_export_sha256 = null
' "${STAGE}/nc9/gen/JASMIN-MANIFEST.json" > "$tmp_m"
mv "$tmp_m" "${STAGE}/nc9/gen/JASMIN-MANIFEST.json"
assert_reject "nc9_opam_lock_unpinned_null" "${STAGE}/nc9" "$SHIM_530" "$OPAM_530" "OPAM_LOCK_MISMATCH"

# NC-10: jasminc executable SHA-256 mismatch
clone_pass_base "${STAGE}/nc10"
tmp_m="$(mktemp)"
jq --arg hk "$HOST_KEY" '
    .repro_closure_v040.required_toolchain.hosts[$hk].pinned_ocaml530_jasminc_sha256 = "0000000000000000000000000000000000000000000000000000000000000000"
' "${STAGE}/nc10/gen/JASMIN-MANIFEST.json" > "$tmp_m"
mv "$tmp_m" "${STAGE}/nc10/gen/JASMIN-MANIFEST.json"
assert_reject "nc10_jasminc_sha256_mismatch" "${STAGE}/nc10" "$SHIM_530" "$OPAM_530" "JASMINC_SHA256_MISMATCH"

# NC-11: Non-deterministic second rebuild
clone_pass_base "${STAGE}/nc11"
rm -f "${NONDET_COUNTER:?}"
tmp_m="$(mktemp)"
jq --arg hk "$HOST_KEY" --arg jsha "$SHIM_NONDET_SHA" '
    .repro_closure_v040.required_toolchain.hosts[$hk].pinned_ocaml530_jasminc_sha256 = $jsha
' "${STAGE}/nc11/gen/JASMIN-MANIFEST.json" > "$tmp_m"
mv "$tmp_m" "${STAGE}/nc11/gen/JASMIN-MANIFEST.json"
assert_reject "nc11_nondeterministic_rebuild" "${STAGE}/nc11" "$SHIM_NONDET" "$OPAM_530" "REBUILD_NONDETERMINISTIC"

# NC-12: Canonical build path mismatch
clone_pass_base "${STAGE}/nc12"
assert_reject "nc12_canonical_path_mismatch" "${STAGE}/nc12" "$SHIM_530" "$OPAM_530" "CANONICAL_PATH_MISMATCH" \
    --canonical-path "/tmp/selune-jasmin-repro-wrong/libs/crypto_jasmin"

# NC-13: Non-ELF shell wrapper masquerading as jasminc
clone_pass_base "${STAGE}/nc13"
tmp_m="$(mktemp)"
jq --arg hk "$HOST_KEY" --arg jsha "$NON_ELF_SHA" '
    .repro_closure_v040.required_toolchain.hosts[$hk].pinned_ocaml530_jasminc_sha256 = $jsha
' "${STAGE}/nc13/gen/JASMIN-MANIFEST.json" > "$tmp_m"
mv "$tmp_m" "${STAGE}/nc13/gen/JASMIN-MANIFEST.json"
assert_reject "nc13_non_elf_jasminc_rejected" "${STAGE}/nc13" "$NON_ELF_SCRIPT" "$OPAM_530" "JASMINC_NOT_ELF"

# NC-14: Weakened manifest policy (allow_host_pinned_exceptions: true)
clone_pass_base "${STAGE}/nc14"
tmp_m="$(mktemp)"
jq '.repro_closure_v040.allow_host_pinned_exceptions = true' "${STAGE}/nc14/gen/JASMIN-MANIFEST.json" > "$tmp_m"
mv "$tmp_m" "${STAGE}/nc14/gen/JASMIN-MANIFEST.json"
assert_reject "nc14_weakened_manifest_policy" "${STAGE}/nc14" "$SHIM_530" "$OPAM_530" "MANIFEST_POLICY_INVALID"

# NC-14b: Base-only OCaml 5.3.0 opam export (like C03 pre-ppl export without jasmin.2026.09.0) MUST be rejected
clone_pass_base "${STAGE}/nc14b"
tmp_m="$(mktemp)"
jq --arg hk "$HOST_KEY" --arg osha "$OPAM_BASE_ONLY_SHA" '
    .repro_closure_v040.required_toolchain.hosts[$hk].pinned_opam_switch_export_sha256 = $osha
' "${STAGE}/nc14b/gen/JASMIN-MANIFEST.json" > "$tmp_m"
mv "$tmp_m" "${STAGE}/nc14b/gen/JASMIN-MANIFEST.json"
assert_reject "nc14b_base_opam_export_missing_jasmin" "${STAGE}/nc14b" "$SHIM_530" "$OPAM_BASE_ONLY" "JASMINC_VERSION_MISMATCH"

# NC-14c (R1-#12): Manifest with a dropped ARM64 target (while jazz/aarch64/*.jazz exists) MUST fail closed
clone_pass_base "${STAGE}/nc14c"
tmp_m="$(mktemp)"
jq '.artifacts |= map(select(.id != "p256_point_ct_armv8a"))' "${STAGE}/nc14c/gen/JASMIN-MANIFEST.json" > "$tmp_m"
mv "$tmp_m" "${STAGE}/nc14c/gen/JASMIN-MANIFEST.json"
assert_reject "nc14c_dropped_arm64_target_rejected" "${STAGE}/nc14c" "$SHIM_530" "$OPAM_530" "TARGET_INVENTORY_MISMATCH"

# NC-14d (R1-#12): Manifest dropping a pinned baseline 9 target MUST fail closed
clone_pass_base "${STAGE}/nc14d"
tmp_m="$(mktemp)"
jq '.artifacts |= map(select(.id != "p256_point_pub_x86_64"))' "${STAGE}/nc14d/gen/JASMIN-MANIFEST.json" > "$tmp_m"
mv "$tmp_m" "${STAGE}/nc14d/gen/JASMIN-MANIFEST.json"
assert_reject "nc14d_dropped_baseline_target_rejected" "${STAGE}/nc14d" "$SHIM_530" "$OPAM_530" "TARGET_INVENTORY_MISMATCH"

# NC-14e (R1-#12): Manifest duplicating an ID to mask a dropped ARM64 target MUST fail closed
clone_pass_base "${STAGE}/nc14e"
tmp_m="$(mktemp)"
jq '
    (.artifacts | map(select(.id == "sfj_arm_leaves_armv8a")) | .[0]) as $dup |
    .artifacts |= (map(select(.id != "p256_point_ct_armv8a")) + [$dup])
' "${STAGE}/nc14e/gen/JASMIN-MANIFEST.json" > "$tmp_m"
mv "$tmp_m" "${STAGE}/nc14e/gen/JASMIN-MANIFEST.json"
assert_reject "nc14e_duplicate_target_id_masking_drop_rejected" "${STAGE}/nc14e" "$SHIM_530" "$OPAM_530" "TARGET_INVENTORY_MISMATCH"

clone_pass_base "$STAGE/x86flags"
jq '(.artifacts[] | select(.id=="secp256k1_fp_x86_64").flags) = "-arch x86-64 -wall"' \
    "$PASS_BASE/gen/JASMIN-MANIFEST.json" > "$STAGE/x86flags/gen/JASMIN-MANIFEST.json"
assert_reject "x86_flags" "$STAGE/x86flags" "$SHIM_530" "$OPAM_530" "TARGET_INVENTORY_MISMATCH"
clone_pass_base "$STAGE/x86orphan"
touch "$STAGE/x86orphan/gen/x86_64/orphan.s"
assert_reject "x86_orphan_assembly" "$STAGE/x86orphan" "$SHIM_530" "$OPAM_530" "TARGET_INVENTORY_MISMATCH"

# NC-14f (R1-#12): Unregistered ARMv8-A .jazz source in jazz/aarch64/ missing from manifest MUST fail closed
clone_pass_base "${STAGE}/nc14f"
cat > "${STAGE}/nc14f/jazz/aarch64/unregistered_arm64_target.jazz" <<'EOF'
export fn sfj_arm_unregistered_probe(reg u64 a) -> reg u64 {
  return a;
}
EOF
assert_reject "nc14f_unregistered_arm64_jazz_source_rejected" "${STAGE}/nc14f" "$SHIM_530" "$OPAM_530" "TARGET_INVENTORY_MISMATCH"

# NC-15: Live repo honest fail-closed verification on current host
LIVE_RCP="${STAGE}/live_repo_receipt.json"
if bash "$VERIFY_SCRIPT" \
    --root "$LIVE_ROOT" \
    --jasminc "$REAL_JASMINC" \
    --host-key "$HOST_KEY" \
    --allow-per-host-only \
    --receipt-out "$LIVE_RCP" >/dev/null 2>&1; then
    echo "PASS [SFC-012 live repo] full strict ${BASE_TARGET_COUNT}/${BASE_TARGET_COUNT} parity achieved on ${HOST_KEY}!"
else
    if [ "$HOST_KEY" = "muninn_aarch64" ]; then
        jq -e --argjson n "$BASE_TARGET_COUNT" '
            .verdict == "FAIL" and
            .summary.inventory_exact_match == true and
            .summary.expected_targets == $n and
            .toolchain.observed_ocaml_version == "5.2.1" and
            .summary.per_host_deterministic_count == $n and
            (.failures | any(startswith("OCAML_VERSION_MISMATCH:"))) and
            (.failures | any(startswith("OPAM_LOCK_MISMATCH:"))) and
            (.failures | any(startswith("HOST_EXCEPTION_FORBIDDEN:")))
        ' "$LIVE_RCP" >/dev/null || {
            echo "FAIL [nc15_live_repo_muninn]: unexpected live receipt on muninn:" >&2
            jq '{verdict, toolchain, summary, failures}' "$LIVE_RCP" >&2
            exit 1
        }
        echo "PASS [SFC-012 live host fail-closed] ARM64 profile OCaml 5.2.1 + unpinned opam lock + host divergence honestly rejected (${BASE_TARGET_COUNT}/${BASE_TARGET_COUNT} per-host deterministic, inventory exact match)"
    else
        jq -e --argjson n "$BASE_TARGET_COUNT" '
            .verdict == "FAIL" and
            .summary.inventory_exact_match == true and
            .summary.expected_targets == $n and
            .summary.per_host_deterministic_count == $n and
            (.failures | any(startswith("OPAM_LOCK_MISMATCH:"))) and
            (.failures | any(startswith("HOST_EXCEPTION_FORBIDDEN:")))
        ' "$LIVE_RCP" >/dev/null || {
            echo "FAIL [nc15_live_repo_huginn]: unexpected live receipt on huginn:" >&2
            jq '{verdict, toolchain, summary, failures}' "$LIVE_RCP" >&2
            exit 1
        }
        echo "PASS [SFC-012 live host fail-closed] x86-64 profile unpinned opam lock + host divergence honestly rejected (${BASE_TARGET_COUNT}/${BASE_TARGET_COUNT} per-host deterministic, inventory exact match)"
    fi
fi

# --- SFC-013 POSITIVE + NEGATIVE CONTROLS ---
bash "$P256_SCRIPT" --mode neg-control

# SFC-013 PC-3: Pinned independent baseline tag v0.3.2 differs from HEAD and contains native_runner
SFC013_HEAD_COMMIT="$(git -C "$REPO_ROOT" rev-parse --verify "HEAD^{commit}")"
SFC013_BASE_COMMIT="$(git -C "$REPO_ROOT" rev-parse --verify "v0.3.2^{commit}")"
if [ "$SFC013_BASE_COMMIT" = "$SFC013_HEAD_COMMIT" ]; then
    echo "FAIL [SFC-013 pc3_pinned_v032]: v0.3.2 commit unexpectedly equals HEAD (${SFC013_HEAD_COMMIT})" >&2
    exit 1
fi
git -C "$REPO_ROOT" cat-file -e "${SFC013_BASE_COMMIT}:examples/oracles/ecdsa/bench/mbt/native_runner/main.mbt" || {
    echo "FAIL [SFC-013 pc3_pinned_v032]: v0.3.2 missing examples/oracles/ecdsa/bench/mbt/native_runner/main.mbt" >&2
    exit 1
}
echo "PASS [SFC-013 positive control 3/3] pinned v0.3.2 (${SFC013_BASE_COMMIT:0:12}) distinct from HEAD (${SFC013_HEAD_COMMIT:0:12}) with native_runner present"

# SFC-013 NC-19: CLI --mode ssh --frozen-ref HEAD MUST fail closed locally before SSH
NC19_ERR="${STAGE}/sfc013_nc19_ssh_head.err"
if bash "$P256_SCRIPT" --mode ssh --host invalid-never-contacted --frozen-ref HEAD >/dev/null 2>"$NC19_ERR"; then
    echo "FAIL [SFC-013 nc19_cli_ssh_self_head]: expected rejection for --frozen-ref HEAD" >&2
    exit 1
fi
if ! grep -q "SELF_COMPARISON_FORBIDDEN" "$NC19_ERR"; then
    echo "FAIL [SFC-013 nc19_cli_ssh_self_head]: expected SELF_COMPARISON_FORBIDDEN, got:" >&2
    cat "$NC19_ERR" >&2
    exit 1
fi
echo "PASS [SFC-013 neg-control rejected] nc19_cli_ssh_frozen_ref_head (SELF_COMPARISON_FORBIDDEN before SSH)"

# SFC-013 NC-20: CLI --mode ssh --frozen-ref <HEAD_SHA> MUST fail closed locally before SSH
NC20_ERR="${STAGE}/sfc013_nc20_ssh_head_sha.err"
if bash "$P256_SCRIPT" --mode ssh --host invalid-never-contacted --frozen-ref "$SFC013_HEAD_COMMIT" >/dev/null 2>"$NC20_ERR"; then
    echo "FAIL [SFC-013 nc20_cli_ssh_self_sha]: expected rejection for --frozen-ref <HEAD_SHA>" >&2
    exit 1
fi
if ! grep -q "SELF_COMPARISON_FORBIDDEN" "$NC20_ERR"; then
    echo "FAIL [SFC-013 nc20_cli_ssh_self_sha]: expected SELF_COMPARISON_FORBIDDEN, got:" >&2
    cat "$NC20_ERR" >&2
    exit 1
fi
echo "PASS [SFC-013 neg-control rejected] nc20_cli_ssh_frozen_ref_head_sha (SELF_COMPARISON_FORBIDDEN before SSH)"

echo "PASS [C06 ALL REPRO & FULL-WIRE CONTROLS] SFC-012 (3/3 positive + 22/22 negative/live) + SFC-013 (3/3 positive + 20/20 negative) verified"
