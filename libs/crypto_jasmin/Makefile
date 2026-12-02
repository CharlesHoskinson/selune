# Silverfire Jasmin Native Field Kernels Makefile (secp256k1 + stock ARMv8-A leaves)
#
# Deterministic cross-architecture generation and verification using Jasmin 2026.09.0.
# Run heavy build/check targets under systemd-run memory limits on constrained hosts.

SHELL := /usr/bin/env bash
.SHELLFLAGS := -euo pipefail -c

JASMINC ?= $(shell command -v jasminc || echo $(HOME)/.local/bin/jasminc)
JASMIN_CT ?= $(shell command -v jasmin-ct || echo $(HOME)/.local/bin/jasmin-ct)
JASMIN_SAFETY ?= $(shell command -v jasmin-checksafety || echo $(HOME)/.local/bin/jasmin-checksafety)
CBMC ?= $(shell command -v cbmc || echo $(HOME)/.local/bin/cbmc)

ifeq ($(origin CC),default)
CC := clang
endif
GCC ?= gcc
CLANG ?= clang
HOST_ARCH := $(shell uname -m)
BUILD_DIR ?= /mnt/ai-scratch/selune-hillclimb/r3/build

CFLAGS_COMMON := -std=c11 -O2 -Wall -Wextra -Werror -fno-lto -Icsrc
CFLAGS_DISPATCH_X86 := $(CFLAGS_COMMON) -mno-adx -mno-bmi2
CFLAGS_DISPATCH_ARM := $(CFLAGS_COMMON)
CFLAGS_ARM_CT := $(CFLAGS_COMMON) -mgeneral-regs-only
CFLAGS_ARM_PUB := $(CFLAGS_COMMON)
ASFLAGS_NOEXEC := -Wa,--noexecstack

K1_FP_JAZZ := jazz/x86_64/secp256k1_fp.jazz
K1_FN_JAZZ := jazz/x86_64/secp256k1_fn.jazz
ARM_LEAVES_JAZZ := jazz/aarch64/sfj_arm_leaves.jazz

K1_FP_ASM := gen/x86_64/secp256k1_fp.s
K1_FN_ASM := gen/x86_64/secp256k1_fn.s
ARM_LEAVES_ASM := gen/aarch64/sfj_arm_leaves.s

K1_FP_CT_SLICES := sfj_k1_fp_mul sfj_k1_fp_sqr sfj_k1_fp_add sfj_k1_fp_sub sfj_k1_fp_neg sfj_k1_fp_cselect sfj_k1_fp_inv_ct
K1_FP_ALL_SLICES := $(K1_FP_CT_SLICES) sfj_k1_fp_sqrt_pub
K1_FN_CT_SLICES := sfj_k1_fn_mul sfj_k1_fn_add sfj_k1_fn_sub sfj_k1_fn_inv_ct
ARM_LEAF_SLICES := sfj_arm_add256_ct sfj_arm_cselect256_ct sfj_arm_table_select_ct

K1_FP_SAFETY_PARAM := sfj_k1_fp_mul>rp,ap,bp;|sfj_k1_fp_sqr>rp,ap;|sfj_k1_fp_add>rp,ap,bp;|sfj_k1_fp_sub>rp,ap,bp;|sfj_k1_fp_neg>rp,ap;|sfj_k1_fp_cselect>rp,ap,bp;|sfj_k1_fp_inv_ct>rp,ap;|sfj_k1_fp_sqrt_pub>rp,ap;
K1_FN_SAFETY_PARAM := sfj_k1_fn_mul>rp,ap,bp;|sfj_k1_fn_add>rp,ap,bp;|sfj_k1_fn_sub>rp,ap,bp;|sfj_k1_fn_inv_ct>rp,ap;

.PHONY: all gen check-jasmin check-jasmin-x86 check-jasmin-arm check-ct-asm-arm64 check-cbmc test-k1 check-elf clean

all: gen check-jasmin test-k1

gen: $(K1_FP_ASM) $(K1_FN_ASM) $(ARM_LEAVES_ASM)

$(K1_FP_ASM): $(K1_FP_JAZZ)
	@mkdir -p gen/x86_64
	$(JASMINC) -arch x86-64 -stack-zero loopSCT -wall -o $@ $<
	@grep -q '\.note\.GNU-stack' $@ || printf '\t.section\t.note.GNU-stack,"",@progbits\n' >> $@

$(K1_FN_ASM): $(K1_FN_JAZZ)
	@mkdir -p gen/x86_64
	$(JASMINC) -arch x86-64 -stack-zero loopSCT -wall -o $@ $<
	@grep -q '\.note\.GNU-stack' $@ || printf '\t.section\t.note.GNU-stack,"",@progbits\n' >> $@

$(ARM_LEAVES_ASM): $(ARM_LEAVES_JAZZ)
	@mkdir -p gen/aarch64
	$(JASMINC) -arch armv8a -stack-zero loop -wall -o $@ $<
	@grep -q '\.note\.GNU-stack' $@ || printf '\t.section\t.note.GNU-stack,"",%%progbits\n' >> $@

check-jasmin: check-jasmin-x86 check-jasmin-arm

check-jasmin-x86: $(K1_FP_JAZZ) $(K1_FN_JAZZ)
	@for s in $(K1_FP_ALL_SLICES); do \
		echo "[jasmin-ct --doit] secp256k1_fp.jazz :: $$s"; \
		$(JASMIN_CT) --arch=x86-64 --doit --slice="$$s" $(K1_FP_JAZZ); \
		echo "[jasmin-ct --sct ] secp256k1_fp.jazz :: $$s"; \
		$(JASMIN_CT) --arch=x86-64 --sct --slice="$$s" $(K1_FP_JAZZ); \
	done
	@echo "[jasmin-checksafety] secp256k1_fp.jazz"
	$(JASMIN_SAFETY) --arch=x86-64 --param="$(K1_FP_SAFETY_PARAM)" $(K1_FP_JAZZ)
	@for s in $(K1_FN_CT_SLICES); do \
		echo "[jasmin-ct --doit] secp256k1_fn.jazz :: $$s"; \
		$(JASMIN_CT) --arch=x86-64 --doit --slice="$$s" $(K1_FN_JAZZ); \
		echo "[jasmin-ct --sct ] secp256k1_fn.jazz :: $$s"; \
		$(JASMIN_CT) --arch=x86-64 --sct --slice="$$s" $(K1_FN_JAZZ); \
	done
	@echo "[jasmin-checksafety] secp256k1_fn.jazz"
	$(JASMIN_SAFETY) --arch=x86-64 --param="$(K1_FN_SAFETY_PARAM)" $(K1_FN_JAZZ)

check-jasmin-arm: $(ARM_LEAVES_JAZZ)
	@for s in $(ARM_LEAF_SLICES); do \
		echo "[jasmin-ct --arch=armv8a --doit] sfj_arm_leaves.jazz :: $$s"; \
		$(JASMIN_CT) --arch=armv8a --doit --slice="$$s" $(ARM_LEAVES_JAZZ); \
	done

check-ct-asm-arm64: csrc/aarch64/secp256k1_field_ct.c csrc/aarch64/secp256k1_field.h csrc/sf_jasmin_abi.h
	@mkdir -p $(BUILD_DIR)
	$(GCC) $(CFLAGS_ARM_CT) -S csrc/aarch64/secp256k1_field_ct.c -o $(BUILD_DIR)/k1_ct_gcc.s
	$(CLANG) $(CFLAGS_ARM_CT) -S csrc/aarch64/secp256k1_field_ct.c -o $(BUILD_DIR)/k1_ct_clang.s
	$(CLANG) $(CFLAGS_ARM_CT) -S -emit-llvm csrc/aarch64/secp256k1_field_ct.c -o $(BUILD_DIR)/k1_ct_clang.ll
	@for asm in $(BUILD_DIR)/k1_ct_gcc.s $(BUILD_DIR)/k1_ct_clang.s; do \
		echo "[ct-asm] Auditing $$asm"; \
		grep -qE '\bmul\b' "$$asm" && grep -qE '\bumulh\b' "$$asm" || { echo "FAIL: missing mul/umulh in $$asm"; exit 1; }; \
		if grep -E '^[[:space:]]+(cbz|cbnz|tbz|tbnz|b\.(eq|ne|cs|hs|cc|lo|mi|pl|vs|vc|hi|ls|ge|lt|gt|le)|b(eq|ne|cs|hs|cc|lo|mi|pl|vs|vc|hi|ls|ge|lt|gt|le)|bc\.[a-z]+|udiv|sdiv)[[:space:]]' "$$asm"; then \
			echo "FAIL: forbidden branch/division in $$asm"; exit 1; \
		fi; \
	done
	@echo "[ct-ir] Auditing $(BUILD_DIR)/k1_ct_clang.ll"
	@if grep -E '(^|[[:space:]])(br[[:space:]]+i1|switch[[:space:]]|udiv[[:space:]]|sdiv[[:space:]]|urem[[:space:]]|srem[[:space:]])' $(BUILD_DIR)/k1_ct_clang.ll; then \
		echo "FAIL: forbidden LLVM-IR op in k1_ct_clang.ll"; exit 1; \
	fi
	@echo "PASS: 3-lane AArch64 CT assembly & LLVM-IR gate (0 forbidden ops, mul+umulh verified)"

check-cbmc: csrc/cbmc_harness_k1_field.c csrc/aarch64/secp256k1_field_ct.c csrc/aarch64/secp256k1_field.h csrc/sf_jasmin_abi.h
	PATH="$(HOME)/.local/bin:$(PATH)" $(CBMC) \
		-Icsrc -Icsrc/aarch64 \
		--c11 --drop-unused-functions \
		--bounds-check --pointer-check --pointer-overflow-check \
		--signed-overflow-check --div-by-zero-check --undefined-shift-check \
		--unwinding-assertions \
		--bitwuzla \
		csrc/cbmc_harness_k1_field.c

test-k1: $(BUILD_DIR)/test_secp256k1_field
	$(BUILD_DIR)/test_secp256k1_field

ifeq ($(HOST_ARCH),x86_64)
$(BUILD_DIR)/test_secp256k1_field: $(K1_FP_ASM) $(K1_FN_ASM) csrc/sf_jasmin_dispatch.c csrc/test_secp256k1_field.c csrc/sf_jasmin_abi.h
	@mkdir -p $(BUILD_DIR)
	$(CC) $(CFLAGS_DISPATCH_X86) -c csrc/sf_jasmin_dispatch.c -o $(BUILD_DIR)/sf_jasmin_dispatch.o
	$(CC) $(ASFLAGS_NOEXEC) -c $(K1_FP_ASM) -o $(BUILD_DIR)/secp256k1_fp.o
	$(CC) $(ASFLAGS_NOEXEC) -c $(K1_FN_ASM) -o $(BUILD_DIR)/secp256k1_fn.o
	$(CC) $(CFLAGS_COMMON) -c csrc/test_secp256k1_field.c -o $(BUILD_DIR)/test_secp256k1_field.o
	$(CC) -Wl,-z,noexecstack $(BUILD_DIR)/test_secp256k1_field.o $(BUILD_DIR)/sf_jasmin_dispatch.o $(BUILD_DIR)/secp256k1_fp.o $(BUILD_DIR)/secp256k1_fn.o -o $@ -lcrypto
else ifeq ($(HOST_ARCH),aarch64)
$(BUILD_DIR)/test_secp256k1_field: $(ARM_LEAVES_ASM) csrc/sf_jasmin_dispatch.c csrc/aarch64/secp256k1_field_ct.c csrc/aarch64/secp256k1_field_pub.c csrc/aarch64/secp256k1_field.h csrc/test_secp256k1_field.c csrc/sf_jasmin_abi.h
	@mkdir -p $(BUILD_DIR)
	$(CC) $(CFLAGS_DISPATCH_ARM) -c csrc/sf_jasmin_dispatch.c -o $(BUILD_DIR)/sf_jasmin_dispatch.o
	$(CC) $(CFLAGS_ARM_CT) -c csrc/aarch64/secp256k1_field_ct.c -o $(BUILD_DIR)/secp256k1_field_ct.o
	$(CC) $(CFLAGS_ARM_PUB) -c csrc/aarch64/secp256k1_field_pub.c -o $(BUILD_DIR)/secp256k1_field_pub.o
	$(CC) $(ASFLAGS_NOEXEC) -c $(ARM_LEAVES_ASM) -o $(BUILD_DIR)/sfj_arm_leaves.o
	$(CC) $(CFLAGS_COMMON) -c csrc/test_secp256k1_field.c -o $(BUILD_DIR)/test_secp256k1_field.o
	$(CC) -Wl,-z,noexecstack $(BUILD_DIR)/test_secp256k1_field.o $(BUILD_DIR)/sf_jasmin_dispatch.o $(BUILD_DIR)/secp256k1_field_ct.o $(BUILD_DIR)/secp256k1_field_pub.o $(BUILD_DIR)/sfj_arm_leaves.o -o $@ -lcrypto
endif

check-elf: $(BUILD_DIR)/test_secp256k1_field
	readelf -n $(BUILD_DIR)/test_secp256k1_field
	readelf -W -l $(BUILD_DIR)/test_secp256k1_field | grep GNU_STACK
ifeq ($(HOST_ARCH),x86_64)
	readelf -W -S $(BUILD_DIR)/secp256k1_fp.o | grep '\.note\.GNU-stack'
	readelf -W -S $(BUILD_DIR)/secp256k1_fn.o | grep '\.note\.GNU-stack'
	objdump -drw $(BUILD_DIR)/secp256k1_fp.o | grep -cE '\bmulxq?\b' | grep -v '^0$$' >/dev/null
	objdump -drw $(BUILD_DIR)/secp256k1_fp.o | grep -cE '\badcxq?\b' | grep -v '^0$$' >/dev/null
	objdump -drw $(BUILD_DIR)/secp256k1_fp.o | grep -cE '\badoxq?\b' | grep -v '^0$$' >/dev/null
	objdump -drw $(BUILD_DIR)/secp256k1_fn.o | grep -cE '\bmulxq?\b' | grep -v '^0$$' >/dev/null
	objdump -drw $(BUILD_DIR)/secp256k1_fn.o | grep -cE '\badcxq?\b' | grep -v '^0$$' >/dev/null
	objdump -drw $(BUILD_DIR)/secp256k1_fn.o | grep -cE '\badoxq?\b' | grep -v '^0$$' >/dev/null
	@echo "PASS: x86-64 ELF GNU-stack & MULX/ADCX/ADOX disassembly check"
else ifeq ($(HOST_ARCH),aarch64)
	readelf -W -S $(BUILD_DIR)/sfj_arm_leaves.o | grep '\.note\.GNU-stack'
	objdump -drw $(BUILD_DIR)/secp256k1_field_ct.o | grep -cE '\bmul\b' | grep -v '^0$$' >/dev/null
	objdump -drw $(BUILD_DIR)/secp256k1_field_ct.o | grep -cE '\bumulh\b' | grep -v '^0$$' >/dev/null
	@echo "PASS: aarch64 ELF GNU-stack & MUL/UMULH disassembly check"
endif

clean:
	rm -rf /mnt/ai-scratch/selune-hillclimb/r3/build
