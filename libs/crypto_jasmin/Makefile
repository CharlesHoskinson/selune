# Silverfire Jasmin Native Cryptography Kernels Makefile (R3 + R4 + R5 + R6 + H3-Wire)
#
# Deterministic cross-architecture generation, constant-time/safety auditing,
# CBMC+Bitwuzla verification, differential testing, and strict public/secret
# link-isolation checks using Jasmin 2026.09.0.
# Run heavy build/check targets under systemd-run memory limits on constrained hosts.

SHELL := /usr/bin/env bash
.SHELLFLAGS := -euo pipefail -c

JASMINC ?= $(shell command -v jasminc || echo $(HOME)/.local/bin/jasminc)
JASMIN_CT ?= $(shell command -v jasmin-ct || echo $(HOME)/.local/bin/jasmin-ct)
JASMIN_SAFETY ?= $(shell command -v jasmin-checksafety || echo $(HOME)/.local/bin/jasmin-checksafety)
CBMC ?= $(shell command -v cbmc || echo $(HOME)/.local/bin/cbmc)

# Explicit Bitwuzla pin (L06-01): solver is never chosen from PATH or ~/.local/bin.
# Version and per-arch sha256 come from toolchain.lock; the binary comes from
# BITWUZLA_BIN / SELUNE_BITWUZLA_BIN or the side-by-side candidate tree.
TOOLCHAIN_LOCK ?= $(abspath $(dir $(lastword $(MAKEFILE_LIST)))../../toolchain.lock)
LOCK_ARCH := $(if $(filter x86_64,$(shell uname -m)),linux_x86_64,$(if $(filter aarch64 arm64,$(shell uname -m)),linux_aarch64,linux_$(shell uname -m)))
bitwuzla_lock_val = $(shell awk -v sec="[bitwuzla]" -v k="$(1)" '$$0==sec{in_sec=1;next} /^\[/{in_sec=0} in_sec && $$1==k {gsub(/"/,"",$$3); print $$3; exit}' "$(TOOLCHAIN_LOCK)" 2>/dev/null)
cbmc_lock_val = $(shell awk -v sec="[cbmc]" -v k="$(1)" '$$0==sec{in_sec=1;next} /^\[/{in_sec=0} in_sec && $$1==k {gsub(/"/,"",$$3); print $$3; exit}' "$(TOOLCHAIN_LOCK)" 2>/dev/null)
BITWUZLA_VERSION := $(call bitwuzla_lock_val,version)
BITWUZLA_SHA256 := $(call bitwuzla_lock_val,binary_sha256_$(LOCK_ARCH))
BITWUZLA_BIN ?= $(if $(SELUNE_BITWUZLA_BIN),$(SELUNE_BITWUZLA_BIN),$(HOME)/.cache/selune-candidates/bitwuzla-$(BITWUZLA_VERSION)/Bitwuzla-Linux-x86_64-static/bin/bitwuzla)
CBMC_VERSION_LOCK := $(call cbmc_lock_val,version)
CBMC_SHA256 := $(call cbmc_lock_val,binary_sha256_$(LOCK_ARCH))

ifeq ($(origin CC),default)
CC := clang
endif
GCC ?= gcc
CLANG ?= clang
HOST_ARCH := $(shell uname -m)
# Never share object files across checkouts. The field and point recipes
# still share objects within one directory, so serialize their writers.
.NOTPARALLEL:
.DELETE_ON_ERROR:
CHECKOUT_ID := $(shell printf '%s' "$(CURDIR)" | sha256sum | cut -c1-16)
BUILD_DIR ?= $(or $(TMPDIR),/tmp)/selune-jasmin-$(CHECKOUT_ID)
ifeq ($(strip $(BUILD_DIR)),)
$(error BUILD_DIR cannot be empty)
endif
RECEIPT_OUT ?=
JASMIN_TOOLS := ../../tools/jasmin

SECP256K1_CFLAGS ?= -I$(HOME)/.local/include
SECP256K1_LIBS ?= -L$(HOME)/.local/lib -Wl,-rpath,$(HOME)/.local/lib -lsecp256k1

CFLAGS_COMMON := -std=c11 -O2 -Wall -Wextra -Werror -fno-lto -Icsrc
CFLAGS_DISPATCH_X86 := $(CFLAGS_COMMON) -mno-adx -mno-bmi2
CFLAGS_DISPATCH_ARM := $(CFLAGS_COMMON)
CFLAGS_ARM_CT := $(CFLAGS_COMMON) -mgeneral-regs-only
CFLAGS_ARM_PUB := $(CFLAGS_COMMON)
ASFLAGS_NOEXEC := -Wa,--noexecstack

# Uniform complete CBMC + Bitwuzla safety flag set applied to ALL 5 harnesses (V032-H-023 / V032-H-033)
CBMC_SAFETY_FLAGS := --c11 --drop-unused-functions --object-bits 12 \
                     --bounds-check --pointer-check --pointer-overflow-check \
                     --signed-overflow-check --div-by-zero-check \
                     --undefined-shift-check --unwinding-assertions --bitwuzla

# R3: secp256k1 field + ARMv8-A stock leaves
K1_FP_JAZZ := jazz/x86_64/secp256k1_fp.jazz
K1_FN_JAZZ := jazz/x86_64/secp256k1_fn.jazz
ARM_LEAVES_JAZZ := jazz/aarch64/sfj_arm_leaves.jazz

K1_FP_ASM := gen/x86_64/secp256k1_fp.s
K1_FN_ASM := gen/x86_64/secp256k1_fn.s
ARM_LEAVES_ASM := gen/aarch64/sfj_arm_leaves.s

# R4: P-256 Montgomery field
P256_FP_JAZZ := jazz/x86_64/p256_fp_mont.jazz
P256_FN_JAZZ := jazz/x86_64/p256_fn_mont.jazz

P256_FP_ASM := gen/x86_64/p256_fp_mont.s
P256_FN_ASM := gen/x86_64/p256_fn_mont.s

# R5: secp256k1 coarse point kernels (strictly separated pub / ct)
K1_PT_PUB_JAZZ := jazz/x86_64/secp256k1_point_pub.jazz
K1_PT_CT_JAZZ := jazz/x86_64/secp256k1_point_ct.jazz

K1_PT_PUB_ASM := gen/x86_64/secp256k1_point_pub.s
K1_PT_CT_ASM := gen/x86_64/secp256k1_point_ct.s

# R6: P-256 coarse point kernels (strictly separated pub / ct)
P256_PT_PUB_JAZZ := jazz/x86_64/p256_point_pub.jazz
P256_PT_CT_JAZZ := jazz/x86_64/p256_point_ct.jazz

P256_PT_PUB_ASM := gen/x86_64/p256_point_pub.s
P256_PT_CT_ASM := gen/x86_64/p256_point_ct.s

# v0.4.0 ARMv8-A Jasmin secret field & point kernels (C01 Wave 1 integration, SFC-001 / SFC-012)
K1_FP_ARM_JAZZ := jazz/aarch64/secp256k1_fp.jazz
K1_FN_ARM_JAZZ := jazz/aarch64/secp256k1_fn.jazz
P256_FP_ARM_JAZZ := jazz/aarch64/p256_fp_mont.jazz
P256_FN_ARM_JAZZ := jazz/aarch64/p256_fn_mont.jazz
K1_PT_CT_ARM_JAZZ := jazz/aarch64/secp256k1_point_ct.jazz
P256_PT_CT_ARM_JAZZ := jazz/aarch64/p256_point_ct.jazz

K1_FP_ARM_ASM := gen/aarch64/secp256k1_fp.s
K1_FN_ARM_ASM := gen/aarch64/secp256k1_fn.s
P256_FP_ARM_ASM := gen/aarch64/p256_fp_mont.s
P256_FN_ARM_ASM := gen/aarch64/p256_fn_mont.s
K1_PT_CT_ARM_ASM := gen/aarch64/secp256k1_point_ct.s
P256_PT_CT_ARM_ASM := gen/aarch64/p256_point_ct.s
ARM64_WS_STACK_ASM := csrc/aarch64/sfj_arm64_ws_stack.S

ARM64_EXTRA_ASM ?= $(K1_FP_ARM_ASM) $(K1_FN_ARM_ASM) $(P256_FP_ARM_ASM) $(P256_FN_ARM_ASM) $(K1_PT_CT_ARM_ASM) $(P256_PT_CT_ARM_ASM)
ARM64_EXTRA_CT_SPECS ?= \
	$(K1_FP_ARM_JAZZ):sfj_arm_k1_fp_mul,sfj_arm_k1_fp_sqr,sfj_arm_k1_fp_add,sfj_arm_k1_fp_sub,sfj_arm_k1_fp_neg,sfj_arm_k1_fp_cselect,sfj_arm_k1_fp_inv_ct \
	$(K1_FN_ARM_JAZZ):sfj_arm_k1_fn_mul,sfj_arm_k1_fn_add,sfj_arm_k1_fn_sub,sfj_arm_k1_fn_inv_ct \
	$(P256_FP_ARM_JAZZ):sfj_arm_p256_fp_to_mont,sfj_arm_p256_fp_from_mont,sfj_arm_p256_fp_mul_mont,sfj_arm_p256_fp_sqr_mont,sfj_arm_p256_fp_add,sfj_arm_p256_fp_sub,sfj_arm_p256_fp_neg,sfj_arm_p256_fp_cselect,sfj_arm_p256_fp_inv_ct \
	$(P256_FN_ARM_JAZZ):sfj_arm_p256_fn_mul,sfj_arm_p256_fn_add,sfj_arm_p256_fn_sub,sfj_arm_p256_fn_inv_ct \
	$(K1_PT_CT_ARM_JAZZ):sfj_arm_k1_scalar_mul_base_ct,sfj_arm_k1_sign_core_ct \
	$(P256_PT_CT_ARM_JAZZ):sfj_arm_p256_scalar_mul_base_ct,sfj_arm_p256_sign_core_ct

# v0.4.0 Strict Reproducibility & Full-Wire P-256 Gate scripts (SFC-012 / SFC-013)
REPRO_V040_SCRIPT := ../../tools/jasmin/verify_raw_repro_v040.sh
HUGINN_P256_SCRIPT := ../../tools/jasmin/run_huginn_full_wire_p256.sh
REPRO_GATE_TEST_SCRIPT := ../../tools/jasmin/test_jasmin_repro_gate.sh
JASMIN_OPAM_EXPORT ?=
P256_FULL_WIRE_MODE ?= ssh

K1_FP_ALL_SLICES := sfj_k1_fp_mul sfj_k1_fp_sqr sfj_k1_fp_add sfj_k1_fp_sub sfj_k1_fp_neg sfj_k1_fp_cselect sfj_k1_fp_inv_ct sfj_k1_fp_sqrt_pub
K1_FN_CT_SLICES := sfj_k1_fn_mul sfj_k1_fn_add sfj_k1_fn_sub sfj_k1_fn_inv_ct
P256_FP_ALL_SLICES := sfj_p256_fp_to_mont sfj_p256_fp_from_mont sfj_p256_fp_mul_mont sfj_p256_fp_sqr_mont sfj_p256_fp_add sfj_p256_fp_sub sfj_p256_fp_neg sfj_p256_fp_cselect sfj_p256_fp_inv_ct sfj_p256_fp_sqrt_pub
P256_FN_CT_SLICES := sfj_p256_fn_mul sfj_p256_fn_add sfj_p256_fn_sub sfj_p256_fn_inv_ct
K1_PT_CT_SLICES := sfj_k1_scalar_mul_base_ct_x86 sfj_k1_sign_core_ct_x86
P256_PT_CT_SLICES := sfj_p256_scalar_mul_base_ct_x86 sfj_p256_sign_core_ct_x86
ARM_LEAF_SLICES := sfj_arm_add256_ct sfj_arm_cselect256_ct sfj_arm_table_select_ct

K1_FP_SAFETY_PARAM := sfj_k1_fp_mul>rp,ap,bp;|sfj_k1_fp_sqr>rp,ap;|sfj_k1_fp_add>rp,ap,bp;|sfj_k1_fp_sub>rp,ap,bp;|sfj_k1_fp_neg>rp,ap;|sfj_k1_fp_cselect>rp,ap,bp;|sfj_k1_fp_inv_ct>rp,ap;|sfj_k1_fp_sqrt_pub>rp,ap;
K1_FN_SAFETY_PARAM := sfj_k1_fn_mul>rp,ap,bp;|sfj_k1_fn_add>rp,ap,bp;|sfj_k1_fn_sub>rp,ap,bp;|sfj_k1_fn_inv_ct>rp,ap;
P256_FP_SAFETY_PARAM := sfj_p256_fp_to_mont>outp,ap;|sfj_p256_fp_from_mont>outp,ap;|sfj_p256_fp_mul_mont>outp,ap,bp;|sfj_p256_fp_sqr_mont>outp,ap;|sfj_p256_fp_add>outp,ap,bp;|sfj_p256_fp_sub>outp,ap,bp;|sfj_p256_fp_neg>outp,ap;|sfj_p256_fp_cselect>outp,ap,bp;|sfj_p256_fp_inv_ct>outp,ap;|sfj_p256_fp_sqrt_pub>outp,ap;
P256_FN_SAFETY_PARAM := sfj_p256_fn_mul>outp,ap,bp;|sfj_p256_fn_add>outp,ap,bp;|sfj_p256_fn_sub>outp,ap,bp;|sfj_p256_fn_inv_ct>outp,ap;

.PHONY: all gen repro check-repro check-repro-gate \
        check-p256-full-wire check-p256-full-wire-smoke check-p256-full-wire-neg \
        check-jasmin check-jasmin-x86 check-jasmin-arm \
        check-ct-asm-arm64 check-cbmc check-manifest field-check point-check \
        test test-k1 test-p256 test-arm64-jasmin-abi nm-check check-elf clean

all: verify-inputs field-check point-check nm-check

.PHONY: prepare-build check-local test-checksum check-ffi inventory
prepare-build:
	@dir="$(BUILD_DIR)"; \
	if [[ ! -e "$$dir" ]]; then \
	  mkdir -p "$$(dirname "$$dir")"; mkdir -m 700 "$$dir"; \
	  printf '%s\n' "$(CURDIR)" >"$$dir/.selune-jasmin-owner"; \
	fi; \
	test -d "$$dir" && test ! -L "$$dir" && test "$$(realpath "$$dir")" != / || exit 1; \
	if [[ -f "$$dir/.selune-jasmin-owner" ]]; then grep -Fxq "$(CURDIR)" "$$dir/.selune-jasmin-owner"; fi

# Ordinary tests consume the tracked assembly. Never rebuild it implicitly.
test: verify-inputs field-check point-check nm-check check-elf
check-local: check-manifest check-ffi
ifeq ($(HOST_ARCH),x86_64)
test check-local: test-checksum
test-checksum: | prepare-build
	$(CC) $(CFLAGS_COMMON) -Wl,-z,noexecstack test/test_noncrypto_checksum.c gen/x86_64/noncrypto_bounded_checksum.s -o "$(BUILD_DIR)/test_noncrypto_checksum"
	"$(BUILD_DIR)/test_noncrypto_checksum"
	@echo "PASS checksum ABI and arithmetic"
else
test-checksum:
	@echo "unsupported: checksum requires x86-64 SysV" >&2; exit 2
check-local:
	@echo "unsupported: checksum requires x86-64 SysV"
endif

check-ffi:
	@bash test/verify_ffi_contracts.sh

inventory:
	@bash "$(JASMIN_TOOLS)/build_manifest.sh" .

check-repro: repro

gen: | prepare-build
	@bash "$(JASMIN_TOOLS)/generate.sh" "$(BUILD_DIR)" "$(JASMINC)" "$(TOOLCHAIN_LOCK)"

# Stale headers can affect several independent link recipes.
NATIVE_TESTS := $(addprefix $(BUILD_DIR)/test_,secp256k1_field p256_field secp256k1_point p256_point arm64_jasmin_abi)
$(NATIVE_TESTS): Makefile $(wildcard csrc/*.h csrc/aarch64/*.h) | prepare-build
check-jasmin-x86 check-jasmin-arm check-ct-asm-arm64 nm-check check-manifest repro: | prepare-build

# SFC-012 strict raw byte parity gate: pins OCaml 5.3.0, opam lock digest,
# jasminc 2026.09.0 binary SHA-256, identical canonical build path, and strict
# N/N byte parity across all discovered and registered targets with ZERO
# host-pinned exceptions and ZERO normalized-diff fallbacks.
repro: gen/JASMIN-MANIFEST.json $(REPRO_V040_SCRIPT)
	@set -euo pipefail; \
	receipt="$(RECEIPT_OUT)"; \
	if [[ -z "$$receipt" ]]; then receipt="$$(mktemp -d "$(BUILD_DIR)/repro.XXXXXXXX")/repro.json"; fi; \
	echo "Strict reproducibility receipt: $$receipt"; \
	args=(--root . --manifest gen/JASMIN-MANIFEST.json --jasminc "$(JASMINC)" --receipt-out "$$receipt"); \
	if [ -n "$(JASMIN_OPAM_EXPORT)" ]; then \
		args+=(--opam-export "$(JASMIN_OPAM_EXPORT)"); \
	fi; \
	bash "$(REPRO_V040_SCRIPT)" "$${args[@]}"

check-repro-gate: gen/JASMIN-MANIFEST.json $(REPRO_V040_SCRIPT) $(HUGINN_P256_SCRIPT) $(REPRO_GATE_TEST_SCRIPT)
	@set -euo pipefail; \
	JASMINC="$(JASMINC)" bash "$(REPRO_GATE_TEST_SCRIPT)"

check-p256-full-wire: $(HUGINN_P256_SCRIPT)
	@set -euo pipefail; \
	bash "$(HUGINN_P256_SCRIPT)" --mode "$(P256_FULL_WIRE_MODE)"

check-p256-full-wire-smoke: $(HUGINN_P256_SCRIPT)
	@set -euo pipefail; \
	bash "$(HUGINN_P256_SCRIPT)" --mode smoke

check-p256-full-wire-neg: $(HUGINN_P256_SCRIPT)
	@set -euo pipefail; \
	bash "$(HUGINN_P256_SCRIPT)" --mode neg-control

check-jasmin: check-jasmin-x86 check-jasmin-arm

check-jasmin-x86: $(K1_FP_JAZZ) $(K1_FN_JAZZ) $(P256_FP_JAZZ) $(P256_FN_JAZZ) $(K1_PT_CT_JAZZ) $(P256_PT_CT_JAZZ)
	@set -euo pipefail; \
	test -n "$(BUILD_DIR)" && test "$(BUILD_DIR)" != "/" || exit 1; \
	for s in $(K1_FP_ALL_SLICES); do \
		$(JASMIN_CT) --arch=x86-64 --doit --slice="$$s" $(K1_FP_JAZZ); \
		$(JASMIN_CT) --arch=x86-64 --sct --slice="$$s" $(K1_FP_JAZZ); \
	done; \
	out="$$($(JASMIN_SAFETY) --arch=x86-64 --param="$(K1_FP_SAFETY_PARAM)" $(K1_FP_JAZZ) 2>&1)"; \
	printf '%s\n' "$$out"; \
	grep -Fq 'No Safety Violation' <<< "$$out" || { echo "FAIL: k1_fp safety missing No Safety Violation" >&2; exit 1; }
	@set -euo pipefail; \
	for s in $(K1_FN_CT_SLICES); do \
		$(JASMIN_CT) --arch=x86-64 --doit --slice="$$s" $(K1_FN_JAZZ); \
		$(JASMIN_CT) --arch=x86-64 --sct --slice="$$s" $(K1_FN_JAZZ); \
	done; \
	out="$$($(JASMIN_SAFETY) --arch=x86-64 --param="$(K1_FN_SAFETY_PARAM)" $(K1_FN_JAZZ) 2>&1)"; \
	printf '%s\n' "$$out"; \
	grep -Fq 'No Safety Violation' <<< "$$out" || { echo "FAIL: k1_fn safety missing No Safety Violation" >&2; exit 1; }
	@set -euo pipefail; \
	for s in $(P256_FP_ALL_SLICES); do \
		$(JASMIN_CT) --arch=x86-64 --doit --slice="$$s" $(P256_FP_JAZZ); \
		$(JASMIN_CT) --arch=x86-64 --sct --slice="$$s" $(P256_FP_JAZZ); \
	done; \
	out="$$($(JASMIN_SAFETY) --arch=x86-64 --param="$(P256_FP_SAFETY_PARAM)" $(P256_FP_JAZZ) 2>&1)"; \
	printf '%s\n' "$$out"; \
	grep -Fq 'No Safety Violation' <<< "$$out" || { echo "FAIL: p256_fp safety missing No Safety Violation" >&2; exit 1; }
	@set -euo pipefail; \
	for s in $(P256_FN_CT_SLICES); do \
		$(JASMIN_CT) --arch=x86-64 --doit --slice="$$s" $(P256_FN_JAZZ); \
		$(JASMIN_CT) --arch=x86-64 --sct --slice="$$s" $(P256_FN_JAZZ); \
	done; \
	out="$$($(JASMIN_SAFETY) --arch=x86-64 --param="$(P256_FN_SAFETY_PARAM)" $(P256_FN_JAZZ) 2>&1)"; \
	printf '%s\n' "$$out"; \
	grep -Fq 'No Safety Violation' <<< "$$out" || { echo "FAIL: p256_fn safety missing No Safety Violation" >&2; exit 1; }
	@set -euo pipefail; \
	for s in $(K1_PT_CT_SLICES); do \
		$(JASMIN_CT) --arch=x86-64 --doit --slice="$$s" $(K1_PT_CT_JAZZ); \
		$(JASMIN_CT) --arch=x86-64 --sct --slice="$$s" $(K1_PT_CT_JAZZ); \
	done
	@set -euo pipefail; \
	for s in $(P256_PT_CT_SLICES); do \
		$(JASMIN_CT) --arch=x86-64 --doit --slice="$$s" $(P256_PT_CT_JAZZ); \
		$(JASMIN_CT) --arch=x86-64 --sct --slice="$$s" $(P256_PT_CT_JAZZ); \
	done; \
	rcb_dir="$$(mktemp -d "$(BUILD_DIR)/rcb-safety.XXXXXXXX")"; \
	trap 'rm -rf "$${rcb_dir:?}"' EXIT; \
	rcb_jazz="$${rcb_dir}/p256_rcb_safety_wrapper.jazz"; \
	printf '%s\n' \
		'from P256 require "p256_point_ct.jazz"' \
		'export fn sfj_p256_rcb_dbl_ct_safety(reg u64 p_ptr) {' \
		'  stack u64[12] p;' \
		'  inline int i;' \
		'  for i = 0 to 12 { p[i] = [p_ptr + 8 * i]; }' \
		'  p = rcb_dbl_ct(p);' \
		'  for i = 0 to 12 { [p_ptr + 8 * i] = p[i]; }' \
		'}' \
		'export fn sfj_p256_rcb_madd_ct_safety(reg u64 out_ptr in_ptr q_ptr) {' \
		'  stack u64[12] out_p in_p;' \
		'  stack u64[8] q_xy;' \
		'  inline int i;' \
		'  for i = 0 to 12 { in_p[i] = [in_ptr + 8 * i]; }' \
		'  for i = 0 to 8 { q_xy[i] = [q_ptr + 8 * i]; }' \
		'  out_p = rcb_madd_ct(out_p, in_p, q_xy);' \
		'  for i = 0 to 12 { [out_ptr + 8 * i] = out_p[i]; }' \
		'}' > "$$rcb_jazz"; \
	out_dbl="$$($(JASMIN_SAFETY) -I P256=jazz/x86_64 --arch=x86-64 --slice=sfj_p256_rcb_dbl_ct_safety --param="sfj_p256_rcb_dbl_ct_safety>p_ptr;" "$$rcb_jazz" 2>&1)"; \
	printf '%s\n' "$$out_dbl"; \
	grep -Fq 'No Safety Violation' <<< "$$out_dbl" || { echo "FAIL: rcb_dbl_ct safety missing No Safety Violation" >&2; exit 1; }; \
	out_madd="$$($(JASMIN_SAFETY) -I P256=jazz/x86_64 --arch=x86-64 --slice=sfj_p256_rcb_madd_ct_safety --param="sfj_p256_rcb_madd_ct_safety>out_ptr,in_ptr,q_ptr;" "$$rcb_jazz" 2>&1)"; \
	printf '%s\n' "$$out_madd"; \
	grep -Fq 'No Safety Violation' <<< "$$out_madd" || { echo "FAIL: rcb_madd_ct safety missing No Safety Violation" >&2; exit 1; }
	@echo "PASS: check-jasmin-x86 (R3+R4+R5+R6 CT/SCT + R3+R4 safety + P-256 RCB rcb_dbl_ct/rcb_madd_ct safety)"

check-jasmin-arm: $(ARM_LEAVES_JAZZ)
	@set -euo pipefail; \
	checked=0; \
	for s in $(ARM_LEAF_SLICES); do \
		$(JASMIN_CT) --arch=armv8a --doit --slice="$$s" $(ARM_LEAVES_JAZZ); \
		checked=$$((checked + 1)); \
	done; \
	for spec in $(ARM64_EXTRA_CT_SPECS); do \
		src=$${spec%%:*}; slices=$${spec#*:}; \
		IFS=',' read -r -a slice_arr <<< "$$slices"; \
		for s in "$${slice_arr[@]}"; do \
			[ -n "$$s" ] || continue; \
			$(JASMIN_CT) --arch=armv8a --doit --slice="$$s" "$$src"; \
			checked=$$((checked + 1)); \
		done; \
	done; \
	echo "PASS: check-jasmin-arm ($$checked ARMv8-A slices checked with --arch=armv8a --doit)"

check-ct-asm-arm64: csrc/aarch64/secp256k1_field_ct.c csrc/aarch64/p256_field_ct.c csrc/aarch64/secp256k1_point_ct.c csrc/aarch64/p256_point_ct.c csrc/sf_jasmin_ct_bridge.c csrc/sf_jasmin_dispatch.c csrc/verify_arm64_ct_asm.sh
	@set -euo pipefail; \
	test -n "$(BUILD_DIR)" || exit 1; \
	test "$(BUILD_DIR)" != "/" || exit 1; \
	ct_dir="$$(mktemp -d "$(BUILD_DIR)/ct-arm64.XXXXXXXX")"; \
	trap 'rm -rf "$${ct_dir:?}"' EXIT; \
	for tu in secp256k1_field_ct p256_field_ct; do \
		c_src="csrc/aarch64/$${tu}.c"; \
		gcc_s="$${ct_dir}/$${tu}_gcc.s"; \
		clang_s="$${ct_dir}/$${tu}_clang.s"; \
		clang_ll="$${ct_dir}/$${tu}_clang.ll"; \
		rm -f "$${gcc_s:?}" "$${clang_s:?}" "$${clang_ll:?}"; \
		$(GCC) $(CFLAGS_ARM_CT) -S "$$c_src" -o "$$gcc_s"; \
		$(CLANG) $(CFLAGS_ARM_CT) -S "$$c_src" -o "$$clang_s"; \
		$(CLANG) $(CFLAGS_ARM_CT) -S -emit-llvm "$$c_src" -o "$$clang_ll"; \
		test -s "$$gcc_s" && test -s "$$clang_s" && test -s "$$clang_ll" || { echo "FAIL: missing CT compiler output for $$tu" >&2; exit 1; }; \
		bash csrc/verify_arm64_ct_asm.sh --field "$$c_src" "$$gcc_s" "$$clang_s" "$$clang_ll"; \
	done; \
	for tu in secp256k1_point_ct p256_point_ct; do \
		c_src="csrc/aarch64/$${tu}.c"; \
		gcc_s="$${ct_dir}/$${tu}_gcc.s"; \
		clang_s="$${ct_dir}/$${tu}_clang.s"; \
		clang_ll="$${ct_dir}/$${tu}_clang.ll"; \
		rm -f "$${gcc_s:?}" "$${clang_s:?}" "$${clang_ll:?}"; \
		$(GCC) $(CFLAGS_ARM_CT) -S "$$c_src" -o "$$gcc_s"; \
		$(CLANG) $(CFLAGS_ARM_CT) -S "$$c_src" -o "$$clang_s"; \
		$(CLANG) $(CFLAGS_ARM_CT) -S -emit-llvm "$$c_src" -o "$$clang_ll"; \
		test -s "$$gcc_s" && test -s "$$clang_s" && test -s "$$clang_ll" || { echo "FAIL: missing CT compiler output for $$tu" >&2; exit 1; }; \
		bash csrc/verify_arm64_ct_asm.sh --point "$$c_src" "$$gcc_s" "$$clang_s" "$$clang_ll"; \
	done; \
	$(GCC) $(CFLAGS_COMMON) -S csrc/sf_jasmin_ct_bridge.c -o "$${ct_dir}/sf_jasmin_ct_bridge_gcc.s"; \
	$(CLANG) $(CFLAGS_COMMON) -S csrc/sf_jasmin_ct_bridge.c -o "$${ct_dir}/sf_jasmin_ct_bridge_clang.s"; \
	$(GCC) $(CFLAGS_DISPATCH_ARM) -S csrc/sf_jasmin_dispatch.c -o "$${ct_dir}/sf_jasmin_dispatch_gcc.s"; \
	$(CLANG) $(CFLAGS_DISPATCH_ARM) -S csrc/sf_jasmin_dispatch.c -o "$${ct_dir}/sf_jasmin_dispatch_clang.s"; \
	bash csrc/verify_arm64_ct_asm.sh --dit-ownership \
		"$${ct_dir}/sf_jasmin_ct_bridge_gcc.s" \
		"$${ct_dir}/sf_jasmin_dispatch_gcc.s" \
		"$${ct_dir}/secp256k1_point_ct_gcc.s" \
		"$${ct_dir}/p256_point_ct_gcc.s"; \
	bash csrc/verify_arm64_ct_asm.sh --dit-ownership \
		"$${ct_dir}/sf_jasmin_ct_bridge_clang.s" \
		"$${ct_dir}/sf_jasmin_dispatch_clang.s" \
		"$${ct_dir}/secp256k1_point_ct_clang.s" \
		"$${ct_dir}/p256_point_ct_clang.s"; \
	bash csrc/verify_arm64_ct_asm.sh --neg-control "$$ct_dir" "$(GCC)" "$(CLANG)" "$(CFLAGS_ARM_CT)"; \
	bash csrc/verify_arm64_ct_asm.sh --dit-neg-control "$$ct_dir" "$(GCC)" "$(CLANG)" "$(CFLAGS_COMMON)" "$(CFLAGS_ARM_CT)"

.PHONY: check-bitwuzla-pin check-cbmc-pin
check-bitwuzla-pin:
	@set -euo pipefail; \
	test -n "$(BITWUZLA_VERSION)" || { echo "FAIL: no [bitwuzla] version in $(TOOLCHAIN_LOCK)" >&2; exit 1; }; \
	path_bw="$$(command -v bitwuzla 2>/dev/null || true)"; \
	if [ -n "$$path_bw" ]; then \
		path_ver="$$("$$path_bw" --version 2>/dev/null | grep -Eo '[0-9]+\.[0-9]+\.[0-9]+' | head -n 1)"; \
		echo "path bitwuzla: path=$$path_bw version=$$path_ver lock_version=$(BITWUZLA_VERSION)"; \
		[ "$$path_ver" = "$(BITWUZLA_VERSION)" ] || { echo "FAIL: wrong-version bitwuzla on PATH: $$path_bw reports $$path_ver != lock $(BITWUZLA_VERSION); the recipe refuses to run (R1 step 1 negative control)" >&2; exit 1; }; \
	fi; \
	test -n "$(BITWUZLA_SHA256)" && [ "$(BITWUZLA_SHA256)" != "NEEDS-RUN" ] || { echo "FAIL: no bitwuzla binary_sha256_$(LOCK_ARCH) pin in $(TOOLCHAIN_LOCK)" >&2; exit 1; }; \
	test -x "$(BITWUZLA_BIN)" || { echo "FAIL: bitwuzla binary not executable: $(BITWUZLA_BIN) (set BITWUZLA_BIN or SELUNE_BITWUZLA_BIN)" >&2; exit 1; }; \
	actual_ver="$$("$(BITWUZLA_BIN)" --version 2>/dev/null | grep -Eo '[0-9]+\.[0-9]+\.[0-9]+' | head -n 1)"; \
	actual_sha="$$(sha256sum "$(BITWUZLA_BIN)" | awk '{print $$1}')"; \
	echo "bitwuzla: path=$(BITWUZLA_BIN) version=$$actual_ver sha256=$$actual_sha lock_version=$(BITWUZLA_VERSION) lock_sha256=$(BITWUZLA_SHA256)"; \
	[ "$$actual_ver" = "$(BITWUZLA_VERSION)" ] || { echo "FAIL: bitwuzla version $$actual_ver != lock $(BITWUZLA_VERSION)" >&2; exit 1; }; \
	[ "$$actual_sha" = "$(BITWUZLA_SHA256)" ] || { echo "FAIL: bitwuzla sha256 $$actual_sha != lock $(BITWUZLA_SHA256)" >&2; exit 1; }; \
	cbmc_ver="$$("$(CBMC)" --version 2>/dev/null | grep -Eo '[0-9]+\.[0-9]+\.[0-9]+' | head -n 1)"; \
	cbmc_sha="$$(sha256sum "$(CBMC)" | awk '{print $$1}')"; \
	echo "cbmc: path=$(CBMC) version=$$cbmc_ver sha256=$$cbmc_sha lock_version=$(CBMC_VERSION_LOCK) lock_sha256=$(CBMC_SHA256)"; \
	[ -z "$(CBMC_VERSION_LOCK)" ] || [ "$$cbmc_ver" = "$(CBMC_VERSION_LOCK)" ] || { echo "FAIL: cbmc version $$cbmc_ver != lock $(CBMC_VERSION_LOCK)" >&2; exit 1; }; \
	[ -z "$(CBMC_SHA256)" ] || [ "$(CBMC_SHA256)" = "NEEDS-RUN" ] || [ "$$cbmc_sha" = "$(CBMC_SHA256)" ] || { echo "FAIL: cbmc sha256 mismatch" >&2; exit 1; }
check-cbmc-pin: check-bitwuzla-pin

check-cbmc: check-bitwuzla-pin csrc/cbmc_harness_k1_field.c csrc/cbmc_harness_p256_field.c csrc/cbmc_harness_k1_point.c csrc/cbmc_harness_p256_point.c cbmc/cbmc_harness_schnorr_batch.c
	PATH="$(dir $(BITWUZLA_BIN)):$(PATH)" $(CBMC) -Icsrc -Icsrc/aarch64 $(CBMC_SAFETY_FLAGS) csrc/cbmc_harness_k1_field.c
	PATH="$(dir $(BITWUZLA_BIN)):$(PATH)" $(CBMC) -Icsrc -Icsrc/aarch64 $(CBMC_SAFETY_FLAGS) csrc/cbmc_harness_p256_field.c
	PATH="$(dir $(BITWUZLA_BIN)):$(PATH)" $(CBMC) -Icsrc -Icsrc/aarch64 $(CBMC_SAFETY_FLAGS) csrc/cbmc_harness_k1_point.c
	PATH="$(dir $(BITWUZLA_BIN)):$(PATH)" $(CBMC) -Icsrc -Icsrc/aarch64 $(CBMC_SAFETY_FLAGS) csrc/cbmc_harness_p256_point.c
	PATH="$(dir $(BITWUZLA_BIN)):$(PATH)" $(CBMC) -Icsrc -DSFJ_PUB_ONLY=1 -DSFJ_SECP_PUB_ONLY=1 -DSFJ_P256_PUB_ONLY=1 $(CBMC_SAFETY_FLAGS) cbmc/cbmc_harness_schnorr_batch.c

.PHONY: verify-inputs
verify-inputs: gen/JASMIN-MANIFEST.json gen/JASMIN-BUILD.json csrc/verify_manifest.sh Makefile
	@bash csrc/verify_manifest.sh --verify .

check-manifest: verify-inputs
	@set -euo pipefail; \
	test -n "$(BUILD_DIR)" && test "$(BUILD_DIR)" != "/" || exit 1; \
	bash csrc/verify_manifest.sh --neg-control "$(BUILD_DIR)" .

field-check: test-k1 test-p256

test-k1: $(BUILD_DIR)/test_secp256k1_field
	$(BUILD_DIR)/test_secp256k1_field

test-p256: $(BUILD_DIR)/test_p256_field
	$(BUILD_DIR)/test_p256_field

point-check: $(BUILD_DIR)/test_secp256k1_point $(BUILD_DIR)/test_p256_point
	$(BUILD_DIR)/test_secp256k1_point
	$(BUILD_DIR)/test_p256_point

ifeq ($(HOST_ARCH),x86_64)
$(BUILD_DIR)/test_secp256k1_field: $(K1_FP_ASM) $(K1_FN_ASM) csrc/sf_jasmin_dispatch.c csrc/test_secp256k1_field.c csrc/sf_jasmin_abi.h
	@mkdir -p $(BUILD_DIR)
	$(CC) $(CFLAGS_DISPATCH_X86) -c csrc/sf_jasmin_dispatch.c -o $(BUILD_DIR)/sf_jasmin_dispatch.o
	$(CC) $(ASFLAGS_NOEXEC) -c $(K1_FP_ASM) -o $(BUILD_DIR)/secp256k1_fp.o
	$(CC) $(ASFLAGS_NOEXEC) -c $(K1_FN_ASM) -o $(BUILD_DIR)/secp256k1_fn.o
	$(CC) $(CFLAGS_COMMON) -c csrc/test_secp256k1_field.c -o $(BUILD_DIR)/test_secp256k1_field.o
	$(CC) -Wl,-z,noexecstack $(BUILD_DIR)/test_secp256k1_field.o $(BUILD_DIR)/sf_jasmin_dispatch.o $(BUILD_DIR)/secp256k1_fp.o $(BUILD_DIR)/secp256k1_fn.o -o $@ -lcrypto

$(BUILD_DIR)/test_p256_field: $(P256_FP_ASM) $(P256_FN_ASM) csrc/sf_jasmin_dispatch.c csrc/test_p256_field.c csrc/sf_jasmin_abi.h
	@mkdir -p $(BUILD_DIR)
	$(CC) $(CFLAGS_DISPATCH_X86) -c csrc/sf_jasmin_dispatch.c -o $(BUILD_DIR)/sf_jasmin_dispatch.o
	$(CC) $(ASFLAGS_NOEXEC) -c $(P256_FP_ASM) -o $(BUILD_DIR)/p256_fp_mont.o
	$(CC) $(ASFLAGS_NOEXEC) -c $(P256_FN_ASM) -o $(BUILD_DIR)/p256_fn_mont.o
	$(CC) $(CFLAGS_COMMON) -c csrc/test_p256_field.c -o $(BUILD_DIR)/test_p256_field.o
	$(CC) -Wl,-z,noexecstack $(BUILD_DIR)/test_p256_field.o $(BUILD_DIR)/sf_jasmin_dispatch.o $(BUILD_DIR)/p256_fp_mont.o $(BUILD_DIR)/p256_fn_mont.o -o $@ -lcrypto

$(BUILD_DIR)/test_secp256k1_point: $(K1_PT_PUB_ASM) $(K1_PT_CT_ASM) $(P256_PT_PUB_ASM) $(P256_PT_CT_ASM) csrc/sf_jasmin_dispatch.c csrc/sf_jasmin_ct_bridge.c csrc/sf_jasmin_pub_bridge.c csrc/sf_schnorr_batch_pub.c csrc/sf_precomp_secp_pub.c csrc/sf_precomp_secp_ct.c csrc/sf_precomp_p256_pub.c csrc/sf_precomp_p256_ct.c csrc/test_secp256k1_point.c
	@mkdir -p $(BUILD_DIR)
	$(CC) $(CFLAGS_DISPATCH_X86) -DSFJ_TEST_HOOKS=1 -c csrc/sf_jasmin_dispatch.c -o $(BUILD_DIR)/sf_jasmin_dispatch_test.o
	$(CC) $(CFLAGS_COMMON) -c csrc/sf_jasmin_ct_bridge.c -o $(BUILD_DIR)/sf_jasmin_ct_bridge.o
	$(CC) $(CFLAGS_COMMON) -DSFJ_PUB_ONLY=1 -DSFJ_SECP_PUB_ONLY=1 -DSFJ_P256_PUB_ONLY=1 -c csrc/sf_jasmin_pub_bridge.c -o $(BUILD_DIR)/sf_jasmin_pub_bridge.o
	$(CC) $(CFLAGS_COMMON) -DSFJ_TEST_HOOKS=1 -c csrc/sf_schnorr_batch_pub.c -o $(BUILD_DIR)/sf_schnorr_batch_pub_test.o
	$(CC) $(CFLAGS_COMMON) -c csrc/sf_precomp_secp_pub.c -o $(BUILD_DIR)/sf_precomp_secp_pub.o
	$(CC) $(CFLAGS_COMMON) -c csrc/sf_precomp_secp_ct.c -o $(BUILD_DIR)/sf_precomp_secp_ct.o
	$(CC) $(CFLAGS_COMMON) -c csrc/sf_precomp_p256_pub.c -o $(BUILD_DIR)/sf_precomp_p256_pub.o
	$(CC) $(CFLAGS_COMMON) -c csrc/sf_precomp_p256_ct.c -o $(BUILD_DIR)/sf_precomp_p256_ct.o
	$(CC) $(ASFLAGS_NOEXEC) -c $(K1_PT_PUB_ASM) -o $(BUILD_DIR)/secp256k1_point_pub.o
	$(CC) $(ASFLAGS_NOEXEC) -c $(K1_PT_CT_ASM) -o $(BUILD_DIR)/secp256k1_point_ct.o
	$(CC) $(ASFLAGS_NOEXEC) -c $(P256_PT_PUB_ASM) -o $(BUILD_DIR)/p256_point_pub.o
	$(CC) $(ASFLAGS_NOEXEC) -c $(P256_PT_CT_ASM) -o $(BUILD_DIR)/p256_point_ct.o
	$(CC) $(CFLAGS_COMMON) -DSFJ_TEST_HOOKS=1 $(SECP256K1_CFLAGS) -c csrc/test_secp256k1_point.c -o $(BUILD_DIR)/test_secp256k1_point.o
	$(CC) -Wl,-z,noexecstack $(BUILD_DIR)/test_secp256k1_point.o $(BUILD_DIR)/sf_jasmin_dispatch_test.o $(BUILD_DIR)/sf_jasmin_ct_bridge.o $(BUILD_DIR)/sf_jasmin_pub_bridge.o $(BUILD_DIR)/sf_schnorr_batch_pub_test.o $(BUILD_DIR)/sf_precomp_secp_pub.o $(BUILD_DIR)/sf_precomp_secp_ct.o $(BUILD_DIR)/sf_precomp_p256_pub.o $(BUILD_DIR)/sf_precomp_p256_ct.o $(BUILD_DIR)/secp256k1_point_pub.o $(BUILD_DIR)/secp256k1_point_ct.o $(BUILD_DIR)/p256_point_pub.o $(BUILD_DIR)/p256_point_ct.o -o $@ $(SECP256K1_LIBS) -lcrypto

$(BUILD_DIR)/test_p256_point: $(P256_PT_PUB_ASM) $(P256_PT_CT_ASM) $(K1_PT_CT_ASM) csrc/sf_jasmin_dispatch.c csrc/sf_jasmin_ct_bridge.c csrc/sf_precomp_p256_pub.c csrc/sf_precomp_p256_ct.c csrc/sf_precomp_secp_ct.c csrc/test_p256_point.c
	@mkdir -p $(BUILD_DIR)
	$(CC) $(CFLAGS_DISPATCH_X86) -DSFJ_TEST_HOOKS=1 -c csrc/sf_jasmin_dispatch.c -o $(BUILD_DIR)/sf_jasmin_dispatch_test.o
	$(CC) $(CFLAGS_COMMON) -c csrc/sf_jasmin_ct_bridge.c -o $(BUILD_DIR)/sf_jasmin_ct_bridge.o
	$(CC) $(CFLAGS_COMMON) -c csrc/sf_precomp_p256_pub.c -o $(BUILD_DIR)/sf_precomp_p256_pub.o
	$(CC) $(CFLAGS_COMMON) -c csrc/sf_precomp_p256_ct.c -o $(BUILD_DIR)/sf_precomp_p256_ct.o
	$(CC) $(CFLAGS_COMMON) -c csrc/sf_precomp_secp_ct.c -o $(BUILD_DIR)/sf_precomp_secp_ct.o
	$(CC) $(ASFLAGS_NOEXEC) -c $(P256_PT_PUB_ASM) -o $(BUILD_DIR)/p256_point_pub.o
	$(CC) $(ASFLAGS_NOEXEC) -c $(P256_PT_CT_ASM) -o $(BUILD_DIR)/p256_point_ct.o
	$(CC) $(ASFLAGS_NOEXEC) -c $(K1_PT_CT_ASM) -o $(BUILD_DIR)/secp256k1_point_ct.o
	$(CC) $(CFLAGS_COMMON) -DSFJ_TEST_HOOKS=1 -c csrc/test_p256_point.c -o $(BUILD_DIR)/test_p256_point.o
	$(CC) -Wl,-z,noexecstack $(BUILD_DIR)/test_p256_point.o $(BUILD_DIR)/sf_jasmin_dispatch_test.o $(BUILD_DIR)/sf_jasmin_ct_bridge.o $(BUILD_DIR)/sf_precomp_p256_pub.o $(BUILD_DIR)/sf_precomp_p256_ct.o $(BUILD_DIR)/sf_precomp_secp_ct.o $(BUILD_DIR)/p256_point_pub.o $(BUILD_DIR)/p256_point_ct.o $(BUILD_DIR)/secp256k1_point_ct.o -o $@ -lcrypto

nm-check: $(K1_PT_PUB_ASM) $(P256_PT_PUB_ASM) csrc/sf_jasmin_dispatch.c csrc/sf_jasmin_pub_bridge.c csrc/sf_schnorr_batch_pub.c csrc/sf_precomp_secp_pub.c csrc/sf_precomp_p256_pub.c
	@set -euo pipefail; \
	test -n "$(BUILD_DIR)" || exit 1; \
	test "$(BUILD_DIR)" != "/" || exit 1; \
	nm_dir="$$(mktemp -d "$(BUILD_DIR)/nm.XXXXXXXX")"; \
	trap 'rm -rf "$${nm_dir:?}"' EXIT; \
	$(CC) $(CFLAGS_DISPATCH_X86) -DSFJ_PUB_ONLY=1 -c csrc/sf_jasmin_dispatch.c -o "$$nm_dir/sf_jasmin_dispatch_pub.o"; \
	$(CC) $(CFLAGS_COMMON) -DSFJ_PUB_ONLY=1 -DSFJ_SECP_PUB_ONLY=1 -DSFJ_P256_PUB_ONLY=1 -c csrc/sf_jasmin_pub_bridge.c -o "$$nm_dir/sf_jasmin_pub_bridge.o"; \
	$(CC) $(CFLAGS_COMMON) -DSFJ_PUB_ONLY=1 -DSFJ_SECP_PUB_ONLY=1 -DSFJ_P256_PUB_ONLY=1 -c csrc/sf_schnorr_batch_pub.c -o "$$nm_dir/sf_schnorr_batch_pub.o"; \
	$(CC) $(CFLAGS_COMMON) -c csrc/sf_precomp_secp_pub.c -o "$$nm_dir/sf_precomp_secp_pub.o"; \
	$(CC) $(CFLAGS_COMMON) -c csrc/sf_precomp_p256_pub.c -o "$$nm_dir/sf_precomp_p256_pub.o"; \
	$(CC) $(ASFLAGS_NOEXEC) -c $(K1_PT_PUB_ASM) -o "$$nm_dir/secp256k1_point_pub.o"; \
	$(CC) $(ASFLAGS_NOEXEC) -c $(P256_PT_PUB_ASM) -o "$$nm_dir/p256_point_pub.o"; \
	for obj in "$$nm_dir"/*.o; do \
		test -s "$$obj" || { echo "FAIL: missing nm object $$obj" >&2; exit 1; }; \
	done; \
	nm_out="$$(nm -a "$$nm_dir"/*.o)"; \
	test -n "$$nm_out" || { echo "FAIL: empty nm output" >&2; exit 1; }; \
	rc=0; \
	printf '%s\n' "$$nm_out" | grep -iE '(sfj_.*_ct|sfj_.*_sign|sfj_vault|sfj_dit|sfj_arm_dit|sfj_k1_comb|sfj_p256_precomp_ct|booth|rcb_add|mbcrypto|rfc6979|sfj_test_)' || rc=$$?; \
	if [ "$$rc" -eq 0 ]; then \
		echo "FAIL: forbidden secret/CT/sign/comb/vault/DIT/test-hook symbol in public verify objects" >&2; exit 1; \
	elif [ "$$rc" -ne 1 ]; then \
		echo "FAIL: grep error (rc=$$rc) during nm-check" >&2; exit 1; \
	fi; \
	$(CC) $(CFLAGS_DISPATCH_X86) -DSELUNE_RELEASE_BUILD=1 -c csrc/sf_jasmin_dispatch.c -o "$$nm_dir/sf_jasmin_dispatch_rel.o"; \
	$(CC) $(CFLAGS_COMMON) -DSELUNE_RELEASE_BUILD=1 -c csrc/sf_jasmin_ct_bridge.c -o "$$nm_dir/sf_jasmin_ct_bridge_rel.o"; \
	rel_nm="$$(nm -a "$$nm_dir/sf_schnorr_batch_pub.o" "$$nm_dir/sf_jasmin_dispatch_rel.o" "$$nm_dir/sf_jasmin_ct_bridge_rel.o")"; \
	rc=0; \
	printf '%s\n' "$$rel_nm" | grep -E 'sfj_test_' || rc=$$?; \
	if [ "$$rc" -eq 0 ]; then \
		echo "FAIL: sfj_test_ hook symbol leaked into x86_64 release objects" >&2; exit 1; \
	elif [ "$$rc" -ne 1 ]; then \
		echo "FAIL: grep error (rc=$$rc) during release sfj_test_ nm-check" >&2; exit 1; \
	fi; \
	bridge_u="$$(nm -u "$$nm_dir/sf_jasmin_ct_bridge_rel.o")"; \
	rc=0; \
	printf '%s\n' "$$bridge_u" | grep -E '(__stack_chk_fail|__stack_chk_guard|sigfillset|sigdelset|pthread_sigmask)' || rc=$$?; \
	if [ "$$rc" -eq 0 ]; then \
		echo "FAIL: forbidden __stack_chk or sigfillset/pthread_sigmask symbol in x86_64 sf_jasmin_ct_bridge_rel.o" >&2; exit 1; \
	elif [ "$$rc" -ne 1 ]; then \
		echo "FAIL: grep error (rc=$$rc) during bridge undef nm-check" >&2; exit 1; \
	fi; \
	echo "PASS: nm-check x86_64 public verify-only objects have ZERO secret/CT/sign/comb/vault/DIT/sfj_test_ symbols and release objects have ZERO sfj_test_/__stack_chk/sigfillset symbols"

else ifeq ($(HOST_ARCH),aarch64)
$(BUILD_DIR)/test_secp256k1_field: $(ARM_LEAVES_ASM) $(K1_FP_ARM_ASM) $(K1_FN_ARM_ASM) csrc/sf_jasmin_dispatch.c csrc/aarch64/secp256k1_field_ct.c csrc/aarch64/secp256k1_field_pub.c csrc/aarch64/secp256k1_field.h csrc/test_secp256k1_field.c csrc/sf_jasmin_abi.h
	@mkdir -p $(BUILD_DIR)
	$(CC) $(CFLAGS_DISPATCH_ARM) -c csrc/sf_jasmin_dispatch.c -o $(BUILD_DIR)/sf_jasmin_dispatch.o
	$(CC) $(CFLAGS_ARM_CT) -DSFJ_ARM64_JASMIN_KERNELS=1 -c csrc/aarch64/secp256k1_field_ct.c -o $(BUILD_DIR)/secp256k1_field_ct.o
	$(CC) $(CFLAGS_ARM_PUB) -c csrc/aarch64/secp256k1_field_pub.c -o $(BUILD_DIR)/secp256k1_field_pub.o
	$(CC) $(ASFLAGS_NOEXEC) -c $(ARM_LEAVES_ASM) -o $(BUILD_DIR)/sfj_arm_leaves.o
	$(CC) $(ASFLAGS_NOEXEC) -c $(K1_FP_ARM_ASM) -o $(BUILD_DIR)/secp256k1_fp_arm.o
	$(CC) $(ASFLAGS_NOEXEC) -c $(K1_FN_ARM_ASM) -o $(BUILD_DIR)/secp256k1_fn_arm.o
	$(CC) $(CFLAGS_COMMON) -c csrc/test_secp256k1_field.c -o $(BUILD_DIR)/test_secp256k1_field.o
	$(CC) -Wl,-z,noexecstack $(BUILD_DIR)/test_secp256k1_field.o $(BUILD_DIR)/sf_jasmin_dispatch.o $(BUILD_DIR)/secp256k1_field_ct.o $(BUILD_DIR)/secp256k1_field_pub.o $(BUILD_DIR)/sfj_arm_leaves.o $(BUILD_DIR)/secp256k1_fp_arm.o $(BUILD_DIR)/secp256k1_fn_arm.o -o $@ -lcrypto

$(BUILD_DIR)/test_p256_field: $(P256_FP_ARM_ASM) $(P256_FN_ARM_ASM) csrc/sf_jasmin_dispatch.c csrc/aarch64/p256_field_ct.c csrc/aarch64/p256_field_pub.c csrc/aarch64/p256_field.h csrc/test_p256_field.c csrc/sf_jasmin_abi.h
	@mkdir -p $(BUILD_DIR)
	$(CC) $(CFLAGS_DISPATCH_ARM) -c csrc/sf_jasmin_dispatch.c -o $(BUILD_DIR)/sf_jasmin_dispatch.o
	$(CC) $(CFLAGS_ARM_CT) -DSFJ_ARM64_JASMIN_KERNELS=1 -c csrc/aarch64/p256_field_ct.c -o $(BUILD_DIR)/p256_field_ct.o
	$(CC) $(CFLAGS_ARM_PUB) -c csrc/aarch64/p256_field_pub.c -o $(BUILD_DIR)/p256_field_pub.o
	$(CC) $(ASFLAGS_NOEXEC) -c $(P256_FP_ARM_ASM) -o $(BUILD_DIR)/p256_fp_mont_arm.o
	$(CC) $(ASFLAGS_NOEXEC) -c $(P256_FN_ARM_ASM) -o $(BUILD_DIR)/p256_fn_mont_arm.o
	$(CC) $(CFLAGS_COMMON) -c csrc/test_p256_field.c -o $(BUILD_DIR)/test_p256_field.o
	$(CC) -Wl,-z,noexecstack $(BUILD_DIR)/test_p256_field.o $(BUILD_DIR)/sf_jasmin_dispatch.o $(BUILD_DIR)/p256_field_ct.o $(BUILD_DIR)/p256_field_pub.o $(BUILD_DIR)/p256_fp_mont_arm.o $(BUILD_DIR)/p256_fn_mont_arm.o -o $@ -lcrypto

$(BUILD_DIR)/test_secp256k1_point: $(K1_PT_CT_ARM_ASM) $(P256_PT_CT_ARM_ASM) $(ARM64_WS_STACK_ASM) csrc/sf_jasmin_dispatch.c csrc/sf_jasmin_ct_bridge.c csrc/sf_jasmin_pub_bridge.c csrc/sf_schnorr_batch_pub.c csrc/sf_precomp_secp_pub.c csrc/sf_precomp_secp_ct.c csrc/sf_precomp_p256_pub.c csrc/sf_precomp_p256_ct.c csrc/aarch64/secp256k1_point_pub.c csrc/aarch64/secp256k1_point_ct.c csrc/aarch64/p256_point_pub.c csrc/aarch64/p256_point_ct.c csrc/test_secp256k1_point.c
	@mkdir -p $(BUILD_DIR)
	$(CC) $(CFLAGS_DISPATCH_ARM) -DSFJ_TEST_HOOKS=1 -c csrc/sf_jasmin_dispatch.c -o $(BUILD_DIR)/sf_jasmin_dispatch_test.o
	$(CC) $(CFLAGS_COMMON) -c csrc/sf_jasmin_ct_bridge.c -o $(BUILD_DIR)/sf_jasmin_ct_bridge.o
	$(CC) $(CFLAGS_COMMON) -DSFJ_PUB_ONLY=1 -DSFJ_SECP_PUB_ONLY=1 -DSFJ_P256_PUB_ONLY=1 -c csrc/sf_jasmin_pub_bridge.c -o $(BUILD_DIR)/sf_jasmin_pub_bridge.o
	$(CC) $(CFLAGS_COMMON) -DSFJ_TEST_HOOKS=1 -c csrc/sf_schnorr_batch_pub.c -o $(BUILD_DIR)/sf_schnorr_batch_pub_test.o
	$(CC) $(CFLAGS_COMMON) -c csrc/sf_precomp_secp_pub.c -o $(BUILD_DIR)/sf_precomp_secp_pub.o
	$(CC) $(CFLAGS_COMMON) -c csrc/sf_precomp_secp_ct.c -o $(BUILD_DIR)/sf_precomp_secp_ct.o
	$(CC) $(CFLAGS_COMMON) -c csrc/sf_precomp_p256_pub.c -o $(BUILD_DIR)/sf_precomp_p256_pub.o
	$(CC) $(CFLAGS_COMMON) -c csrc/sf_precomp_p256_ct.c -o $(BUILD_DIR)/sf_precomp_p256_ct.o
	$(CC) $(CFLAGS_ARM_PUB) -c csrc/aarch64/secp256k1_point_pub.c -o $(BUILD_DIR)/secp256k1_point_pub.o
	$(CC) $(CFLAGS_ARM_CT) -DSFJ_ARM64_JASMIN_KERNELS=1 -c csrc/aarch64/secp256k1_point_ct.c -o $(BUILD_DIR)/secp256k1_point_ct.o
	$(CC) $(CFLAGS_ARM_PUB) -c csrc/aarch64/p256_point_pub.c -o $(BUILD_DIR)/p256_point_pub.o
	$(CC) $(CFLAGS_ARM_CT) -DSFJ_ARM64_JASMIN_KERNELS=1 -c csrc/aarch64/p256_point_ct.c -o $(BUILD_DIR)/p256_point_ct.o
	$(CC) $(ASFLAGS_NOEXEC) -c $(K1_PT_CT_ARM_ASM) -o $(BUILD_DIR)/secp256k1_point_ct_arm.o
	$(CC) $(ASFLAGS_NOEXEC) -c $(P256_PT_CT_ARM_ASM) -o $(BUILD_DIR)/p256_point_ct_arm.o
	$(CC) $(ASFLAGS_NOEXEC) -c $(ARM64_WS_STACK_ASM) -o $(BUILD_DIR)/sfj_arm64_ws_stack.o
	$(CC) $(CFLAGS_COMMON) -DSFJ_TEST_HOOKS=1 $(SECP256K1_CFLAGS) -c csrc/test_secp256k1_point.c -o $(BUILD_DIR)/test_secp256k1_point.o
	$(CC) -Wl,-z,noexecstack $(BUILD_DIR)/test_secp256k1_point.o $(BUILD_DIR)/sf_jasmin_dispatch_test.o $(BUILD_DIR)/sf_jasmin_ct_bridge.o $(BUILD_DIR)/sf_jasmin_pub_bridge.o $(BUILD_DIR)/sf_schnorr_batch_pub_test.o $(BUILD_DIR)/sf_precomp_secp_pub.o $(BUILD_DIR)/sf_precomp_secp_ct.o $(BUILD_DIR)/sf_precomp_p256_pub.o $(BUILD_DIR)/sf_precomp_p256_ct.o $(BUILD_DIR)/secp256k1_point_pub.o $(BUILD_DIR)/secp256k1_point_ct.o $(BUILD_DIR)/p256_point_pub.o $(BUILD_DIR)/p256_point_ct.o $(BUILD_DIR)/secp256k1_point_ct_arm.o $(BUILD_DIR)/p256_point_ct_arm.o $(BUILD_DIR)/sfj_arm64_ws_stack.o -o $@ $(SECP256K1_LIBS) -lcrypto

$(BUILD_DIR)/test_p256_point: $(P256_PT_CT_ARM_ASM) $(K1_PT_CT_ARM_ASM) $(ARM64_WS_STACK_ASM) csrc/sf_jasmin_dispatch.c csrc/sf_jasmin_ct_bridge.c csrc/sf_precomp_p256_pub.c csrc/sf_precomp_p256_ct.c csrc/sf_precomp_secp_ct.c csrc/aarch64/p256_point_pub.c csrc/aarch64/p256_point_ct.c csrc/aarch64/secp256k1_point_ct.c csrc/test_p256_point.c
	@mkdir -p $(BUILD_DIR)
	$(CC) $(CFLAGS_DISPATCH_ARM) -DSFJ_TEST_HOOKS=1 -c csrc/sf_jasmin_dispatch.c -o $(BUILD_DIR)/sf_jasmin_dispatch_test.o
	$(CC) $(CFLAGS_COMMON) -c csrc/sf_jasmin_ct_bridge.c -o $(BUILD_DIR)/sf_jasmin_ct_bridge.o
	$(CC) $(CFLAGS_COMMON) -c csrc/sf_precomp_p256_pub.c -o $(BUILD_DIR)/sf_precomp_p256_pub.o
	$(CC) $(CFLAGS_COMMON) -c csrc/sf_precomp_p256_ct.c -o $(BUILD_DIR)/sf_precomp_p256_ct.o
	$(CC) $(CFLAGS_COMMON) -c csrc/sf_precomp_secp_ct.c -o $(BUILD_DIR)/sf_precomp_secp_ct.o
	$(CC) $(CFLAGS_ARM_PUB) -c csrc/aarch64/p256_point_pub.c -o $(BUILD_DIR)/p256_point_pub.o
	$(CC) $(CFLAGS_ARM_CT) -DSFJ_ARM64_JASMIN_KERNELS=1 -c csrc/aarch64/p256_point_ct.c -o $(BUILD_DIR)/p256_point_ct.o
	$(CC) $(CFLAGS_ARM_CT) -DSFJ_ARM64_JASMIN_KERNELS=1 -c csrc/aarch64/secp256k1_point_ct.c -o $(BUILD_DIR)/secp256k1_point_ct.o
	$(CC) $(ASFLAGS_NOEXEC) -c $(P256_PT_CT_ARM_ASM) -o $(BUILD_DIR)/p256_point_ct_arm.o
	$(CC) $(ASFLAGS_NOEXEC) -c $(K1_PT_CT_ARM_ASM) -o $(BUILD_DIR)/secp256k1_point_ct_arm.o
	$(CC) $(ASFLAGS_NOEXEC) -c $(ARM64_WS_STACK_ASM) -o $(BUILD_DIR)/sfj_arm64_ws_stack.o
	$(CC) $(CFLAGS_COMMON) -DSFJ_TEST_HOOKS=1 -c csrc/test_p256_point.c -o $(BUILD_DIR)/test_p256_point.o
	$(CC) -Wl,-z,noexecstack $(BUILD_DIR)/test_p256_point.o $(BUILD_DIR)/sf_jasmin_dispatch_test.o $(BUILD_DIR)/sf_jasmin_ct_bridge.o $(BUILD_DIR)/sf_precomp_p256_pub.o $(BUILD_DIR)/sf_precomp_p256_ct.o $(BUILD_DIR)/sf_precomp_secp_ct.o $(BUILD_DIR)/p256_point_pub.o $(BUILD_DIR)/p256_point_ct.o $(BUILD_DIR)/secp256k1_point_ct.o $(BUILD_DIR)/p256_point_ct_arm.o $(BUILD_DIR)/secp256k1_point_ct_arm.o $(BUILD_DIR)/sfj_arm64_ws_stack.o -o $@ -lcrypto

$(BUILD_DIR)/test_arm64_jasmin_abi: $(ARM_LEAVES_ASM) $(ARM64_EXTRA_ASM) $(ARM64_WS_STACK_ASM) test/test_arm64_jasmin_abi.c csrc/sf_jasmin_dispatch.c csrc/sf_jasmin_ct_bridge.c csrc/sf_precomp_secp_ct.c csrc/sf_precomp_p256_ct.c csrc/aarch64/secp256k1_field_ct.c csrc/aarch64/p256_field_ct.c csrc/aarch64/secp256k1_point_ct.c csrc/aarch64/p256_point_ct.c
	@mkdir -p $(BUILD_DIR)
	$(CC) $(CFLAGS_DISPATCH_ARM) -c csrc/sf_jasmin_dispatch.c -o $(BUILD_DIR)/sf_jasmin_dispatch.o
	$(CC) $(CFLAGS_COMMON) -c csrc/sf_jasmin_ct_bridge.c -o $(BUILD_DIR)/sf_jasmin_ct_bridge.o
	$(CC) $(CFLAGS_COMMON) -c csrc/sf_precomp_secp_ct.c -o $(BUILD_DIR)/sf_precomp_secp_ct.o
	$(CC) $(CFLAGS_COMMON) -c csrc/sf_precomp_p256_ct.c -o $(BUILD_DIR)/sf_precomp_p256_ct.o
	$(CC) $(CFLAGS_ARM_CT) -c csrc/aarch64/secp256k1_field_ct.c -o $(BUILD_DIR)/c11_ref_k1_field_ct.o
	$(CC) $(CFLAGS_ARM_CT) -c csrc/aarch64/p256_field_ct.c -o $(BUILD_DIR)/c11_ref_p256_field_ct.o
	$(CC) $(CFLAGS_ARM_CT) -c csrc/aarch64/secp256k1_point_ct.c -o $(BUILD_DIR)/c11_ref_k1_point_ct.o
	$(CC) $(CFLAGS_ARM_CT) -c csrc/aarch64/p256_point_ct.c -o $(BUILD_DIR)/c11_ref_p256_point_ct.o
	$(CC) $(ASFLAGS_NOEXEC) -c $(ARM_LEAVES_ASM) -o $(BUILD_DIR)/sfj_arm_leaves.o
	$(CC) $(ASFLAGS_NOEXEC) -c $(K1_FP_ARM_ASM) -o $(BUILD_DIR)/secp256k1_fp_arm.o
	$(CC) $(ASFLAGS_NOEXEC) -c $(K1_FN_ARM_ASM) -o $(BUILD_DIR)/secp256k1_fn_arm.o
	$(CC) $(ASFLAGS_NOEXEC) -c $(P256_FP_ARM_ASM) -o $(BUILD_DIR)/p256_fp_mont_arm.o
	$(CC) $(ASFLAGS_NOEXEC) -c $(P256_FN_ARM_ASM) -o $(BUILD_DIR)/p256_fn_mont_arm.o
	$(CC) $(ASFLAGS_NOEXEC) -c $(K1_PT_CT_ARM_ASM) -o $(BUILD_DIR)/secp256k1_point_ct_arm.o
	$(CC) $(ASFLAGS_NOEXEC) -c $(P256_PT_CT_ARM_ASM) -o $(BUILD_DIR)/p256_point_ct_arm.o
	$(CC) $(ASFLAGS_NOEXEC) -c $(ARM64_WS_STACK_ASM) -o $(BUILD_DIR)/sfj_arm64_ws_stack.o
	$(CC) $(CFLAGS_COMMON) $(SECP256K1_CFLAGS) -c test/test_arm64_jasmin_abi.c -o $(BUILD_DIR)/test_arm64_jasmin_abi.o
	$(CC) -Wl,-z,noexecstack $(BUILD_DIR)/test_arm64_jasmin_abi.o $(BUILD_DIR)/sf_jasmin_dispatch.o $(BUILD_DIR)/sf_jasmin_ct_bridge.o $(BUILD_DIR)/sf_precomp_secp_ct.o $(BUILD_DIR)/sf_precomp_p256_ct.o $(BUILD_DIR)/c11_ref_k1_field_ct.o $(BUILD_DIR)/c11_ref_p256_field_ct.o $(BUILD_DIR)/c11_ref_k1_point_ct.o $(BUILD_DIR)/c11_ref_p256_point_ct.o $(BUILD_DIR)/sfj_arm_leaves.o $(BUILD_DIR)/secp256k1_fp_arm.o $(BUILD_DIR)/secp256k1_fn_arm.o $(BUILD_DIR)/p256_fp_mont_arm.o $(BUILD_DIR)/p256_fn_mont_arm.o $(BUILD_DIR)/secp256k1_point_ct_arm.o $(BUILD_DIR)/p256_point_ct_arm.o $(BUILD_DIR)/sfj_arm64_ws_stack.o -o $@ $(SECP256K1_LIBS) -lcrypto

test-arm64-jasmin-abi: $(BUILD_DIR)/test_arm64_jasmin_abi
	$(BUILD_DIR)/test_arm64_jasmin_abi --asm-dir gen/aarch64

nm-check: csrc/sf_jasmin_dispatch.c csrc/sf_jasmin_pub_bridge.c csrc/sf_schnorr_batch_pub.c csrc/sf_precomp_secp_pub.c csrc/sf_precomp_p256_pub.c csrc/aarch64/secp256k1_point_pub.c csrc/aarch64/p256_point_pub.c
	@set -euo pipefail; \
	test -n "$(BUILD_DIR)" || exit 1; \
	test "$(BUILD_DIR)" != "/" || exit 1; \
	nm_dir="$$(mktemp -d "$(BUILD_DIR)/nm.XXXXXXXX")"; \
	trap 'rm -rf "$${nm_dir:?}"' EXIT; \
	$(CC) $(CFLAGS_DISPATCH_ARM) -DSFJ_PUB_ONLY=1 -c csrc/sf_jasmin_dispatch.c -o "$$nm_dir/sf_jasmin_dispatch_pub.o"; \
	$(CC) $(CFLAGS_COMMON) -DSFJ_PUB_ONLY=1 -DSFJ_SECP_PUB_ONLY=1 -DSFJ_P256_PUB_ONLY=1 -c csrc/sf_jasmin_pub_bridge.c -o "$$nm_dir/sf_jasmin_pub_bridge.o"; \
	$(CC) $(CFLAGS_COMMON) -DSFJ_PUB_ONLY=1 -DSFJ_SECP_PUB_ONLY=1 -DSFJ_P256_PUB_ONLY=1 -c csrc/sf_schnorr_batch_pub.c -o "$$nm_dir/sf_schnorr_batch_pub.o"; \
	$(CC) $(CFLAGS_COMMON) -c csrc/sf_precomp_secp_pub.c -o "$$nm_dir/sf_precomp_secp_pub.o"; \
	$(CC) $(CFLAGS_COMMON) -c csrc/sf_precomp_p256_pub.c -o "$$nm_dir/sf_precomp_p256_pub.o"; \
	$(CC) $(CFLAGS_ARM_PUB) -c csrc/aarch64/secp256k1_point_pub.c -o "$$nm_dir/secp256k1_point_pub.o"; \
	$(CC) $(CFLAGS_ARM_PUB) -c csrc/aarch64/p256_point_pub.c -o "$$nm_dir/p256_point_pub.o"; \
	for obj in "$$nm_dir"/*.o; do \
		test -s "$$obj" || { echo "FAIL: missing nm object $$obj" >&2; exit 1; }; \
	done; \
	nm_out="$$(nm -a "$$nm_dir"/*.o)"; \
	test -n "$$nm_out" || { echo "FAIL: empty nm output" >&2; exit 1; }; \
	rc=0; \
	printf '%s\n' "$$nm_out" | grep -iE '(sfj_.*_ct|sfj_.*_sign|sfj_vault|sfj_dit|sfj_arm_dit|sfj_k1_comb|sfj_p256_precomp_ct|booth|rcb_add|mbcrypto|rfc6979|sfj_test_)' || rc=$$?; \
	if [ "$$rc" -eq 0 ]; then \
		echo "FAIL: forbidden secret/CT/sign/comb/vault/DIT/test-hook symbol in public verify objects" >&2; exit 1; \
	elif [ "$$rc" -ne 1 ]; then \
		echo "FAIL: grep error (rc=$$rc) during nm-check" >&2; exit 1; \
	fi; \
	$(CC) $(CFLAGS_DISPATCH_ARM) -DSELUNE_RELEASE_BUILD=1 -c csrc/sf_jasmin_dispatch.c -o "$$nm_dir/sf_jasmin_dispatch_rel.o"; \
	$(CC) $(CFLAGS_COMMON) -DSELUNE_RELEASE_BUILD=1 -c csrc/sf_jasmin_ct_bridge.c -o "$$nm_dir/sf_jasmin_ct_bridge_rel.o"; \
	rel_nm="$$(nm -a "$$nm_dir/sf_schnorr_batch_pub.o" "$$nm_dir/sf_jasmin_dispatch_rel.o" "$$nm_dir/sf_jasmin_ct_bridge_rel.o")"; \
	rc=0; \
	printf '%s\n' "$$rel_nm" | grep -E 'sfj_test_' || rc=$$?; \
	if [ "$$rc" -eq 0 ]; then \
		echo "FAIL: sfj_test_ hook symbol leaked into aarch64 release objects" >&2; exit 1; \
	elif [ "$$rc" -ne 1 ]; then \
		echo "FAIL: grep error (rc=$$rc) during release sfj_test_ nm-check" >&2; exit 1; \
	fi; \
	bridge_u="$$(nm -u "$$nm_dir/sf_jasmin_ct_bridge_rel.o")"; \
	rc=0; \
	printf '%s\n' "$$bridge_u" | grep -E '(__stack_chk_fail|__stack_chk_guard|sigfillset|sigdelset|pthread_sigmask)' || rc=$$?; \
	if [ "$$rc" -eq 0 ]; then \
		echo "FAIL: forbidden __stack_chk or sigfillset/pthread_sigmask symbol in aarch64 sf_jasmin_ct_bridge_rel.o" >&2; exit 1; \
	elif [ "$$rc" -ne 1 ]; then \
		echo "FAIL: grep error (rc=$$rc) during bridge undef nm-check" >&2; exit 1; \
	fi; \
	echo "PASS: nm-check aarch64 public verify-only objects have ZERO secret/CT/sign/comb/vault/DIT/sfj_test_ symbols and release objects have ZERO sfj_test_/__stack_chk/sigfillset symbols"
endif

check-elf: $(BUILD_DIR)/test_secp256k1_field $(BUILD_DIR)/test_p256_field $(BUILD_DIR)/test_secp256k1_point $(BUILD_DIR)/test_p256_point
	@set -euo pipefail; \
	for bin in $(BUILD_DIR)/test_secp256k1_field $(BUILD_DIR)/test_p256_field $(BUILD_DIR)/test_secp256k1_point $(BUILD_DIR)/test_p256_point; do \
		test -s "$$bin" || { echo "FAIL: missing binary $$bin" >&2; exit 1; }; \
		readelf -W -l "$$bin" | grep -q 'GNU_STACK.*RW ' || { echo "FAIL: executable stack on $$bin" >&2; exit 1; }; \
	done
ifeq ($(HOST_ARCH),x86_64)
	@set -euo pipefail; \
	for obj in secp256k1_fp secp256k1_fn p256_fp_mont p256_fn_mont secp256k1_point_pub secp256k1_point_ct p256_point_pub p256_point_ct; do \
		test -s "$(BUILD_DIR)/$$obj.o" || { echo "FAIL: missing object $(BUILD_DIR)/$$obj.o" >&2; exit 1; }; \
		readelf -W -S "$(BUILD_DIR)/$$obj.o" | grep -q '\.note\.GNU-stack' || { echo "FAIL: missing .note.GNU-stack in $$obj.o" >&2; exit 1; }; \
		objdump -drw "$(BUILD_DIR)/$$obj.o" | grep -cE '\bmulxq?\b' | grep -v '^0$$' >/dev/null || { echo "FAIL: missing mulx in $$obj.o" >&2; exit 1; }; \
		objdump -drw "$(BUILD_DIR)/$$obj.o" | grep -cE '\badcxq?\b' | grep -v '^0$$' >/dev/null || { echo "FAIL: missing adcx in $$obj.o" >&2; exit 1; }; \
		objdump -drw "$(BUILD_DIR)/$$obj.o" | grep -cE '\badoxq?\b' | grep -v '^0$$' >/dev/null || { echo "FAIL: missing adox in $$obj.o" >&2; exit 1; }; \
	done
	@echo "PASS: x86-64 ELF GNU-stack & MULX/ADCX/ADOX disassembly check (8/8 objects)"
	@bash csrc/check_relational_elf.sh --neg-control "$(BUILD_DIR)/rel-neg" "$(BUILD_DIR)/test_secp256k1_point"
else ifeq ($(HOST_ARCH),aarch64)
	@set -euo pipefail; \
	for obj in sfj_arm_leaves secp256k1_fp_arm secp256k1_fn_arm p256_fp_mont_arm p256_fn_mont_arm secp256k1_point_ct_arm p256_point_ct_arm sfj_arm64_ws_stack; do \
		test -s "$(BUILD_DIR)/$$obj.o" || { echo "FAIL: missing $(BUILD_DIR)/$$obj.o" >&2; exit 1; }; \
		readelf -W -S "$(BUILD_DIR)/$$obj.o" | grep -q '\.note\.GNU-stack' || { echo "FAIL: missing .note.GNU-stack in $$obj.o" >&2; exit 1; }; \
	done
	@set -euo pipefail; \
	if objdump -drw "$(BUILD_DIR)/sfj_arm64_ws_stack.o" | grep -Eq '\b(udiv|sdiv|mrs|msr|cbz|cbnz|tbz|tbnz|br|blr|b\.[a-z]+)\b'; then \
		echo "FAIL: forbidden opcode/branch in sfj_arm64_ws_stack.o" >&2; exit 1; \
	fi; \
	for sym in sfj_k1_scalar_mul_base_ct_arm_in_dit sfj_k1_sign_core_ct_arm_in_dit; do \
		nm "$(BUILD_DIR)/secp256k1_point_ct.o" | grep -Eq "^[0-9a-fA-F]+ T $$sym$$" || { echo "FAIL: $$sym must be strong T in secp256k1_point_ct.o" >&2; exit 1; }; \
	done; \
	for sym in sfj_p256_scalar_mul_base_ct_arm_in_dit sfj_p256_sign_core_ct_arm_in_dit; do \
		nm "$(BUILD_DIR)/p256_point_ct.o" | grep -Eq "^[0-9a-fA-F]+ T $$sym$$" || { echo "FAIL: $$sym must be strong T in p256_point_ct.o" >&2; exit 1; }; \
	done; \
	if nm -u "$(BUILD_DIR)/sf_jasmin_ct_bridge.o" | grep -Eq '(__stack_chk_fail|__stack_chk_guard|sigfillset|sigdelset|pthread_sigmask)'; then \
		echo "FAIL: forbidden __stack_chk/sigfillset/pthread_sigmask in sf_jasmin_ct_bridge.o" >&2; exit 1; \
	fi
	@set -euo pipefail; \
	for obj in secp256k1_fp_arm secp256k1_fn_arm p256_fp_mont_arm p256_fn_mont_arm secp256k1_point_ct_arm p256_point_ct_arm; do \
		objdump -drw "$(BUILD_DIR)/$$obj.o" | grep -cE '\b(mul|madd)\b' | grep -v '^0$$' >/dev/null || { echo "FAIL: missing mul/madd in $$obj.o" >&2; exit 1; }; \
		if objdump -drw "$(BUILD_DIR)/$$obj.o" | grep -Eq '\b(udiv|sdiv|mrs|msr|cbz|cbnz|tbz|tbnz)\b'; then \
			echo "FAIL: forbidden div/sysreg/branch opcode in $$obj.o" >&2; exit 1; \
		fi; \
	done
	@bash csrc/verify_arm64_ct_asm.sh --dit-linked "$(BUILD_DIR)/test_secp256k1_point"
	@bash csrc/verify_arm64_ct_asm.sh --dit-linked "$(BUILD_DIR)/test_p256_point"
	@echo "PASS: aarch64 ELF GNU-stack RW, strong *_in_dit, zero __stack_chk/sigfillset, ARMv8-A Jasmin CT opcodes + ws_stack trampoline (8/8 objects), and linked single-outer DIT verified"
endif

clean:
	@dir="$(BUILD_DIR)"; test -e "$$dir" || exit 0; \
	if [[ -L "$$dir" || ! -f "$$dir/.selune-jasmin-owner" ]] || \
	   ! grep -Fxq "$(CURDIR)" "$$dir/.selune-jasmin-owner"; then \
	  echo "Refusing to clean an unowned directory: $$dir" >&2; exit 1; \
	fi; \
	rm -rf -- "$${dir:?}"
