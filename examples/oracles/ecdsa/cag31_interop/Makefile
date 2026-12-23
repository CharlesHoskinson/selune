ifeq ($(origin CC),default)
CC := clang
endif
include ../nettle_compat.mk
CFLAGS := -std=c11 -O2 -Wall -Wextra -Werror -Wpedantic
LIBS := -lcrypto -lgcrypt -lhogweed -lnettle -lgmp
BUILD_DIR ?= _build
WORK_DIR ?= $(or $(TMPDIR),/tmp)
COUNT ?= 1000
RECEIPT ?= $(BUILD_DIR)/cag31-multi-oracle-receipt.json
SF_BIN := mbt/_build/native/release/build/hoskinson/cag31_silverfire_oracle/cag31_silverfire_oracle.exe

.PHONY: all build-c build-mbt run clean

all: build-c build-mbt

build-c: $(BUILD_DIR)/cag31_c_oracle

$(BUILD_DIR)/cag31_c_oracle: Makefile ../nettle_compat.mk cag31_c_oracle.c
	mkdir -p $(BUILD_DIR)
	$(CC) $(CPPFLAGS) $(CFLAGS) $(NETTLE_DIGEST_FLAGS) cag31_c_oracle.c -o $(BUILD_DIR)/cag31_c_oracle $(LIBS)

build-mbt:
	cd mbt && moon build --release --target native .

run: all
	node cag31_runner.mjs \
		--count $(COUNT) \
		--c-oracle "$(BUILD_DIR)/cag31_c_oracle" \
		--sf-oracle $(SF_BIN) \
		--work-dir "$(WORK_DIR)" \
		--out "$(RECEIPT)"

clean:
	rm -f -- "$(BUILD_DIR)/cag31_c_oracle"
