CC := clang
CFLAGS := -std=c11 -O2 -Wall -Wextra -Werror -Wpedantic
LIBS := -lcrypto -lgcrypt -lhogweed -lnettle -lgmp
BUILD_DIR ?= /mnt/ai-scratch/selune-cag31-build
WORK_DIR ?= /mnt/ai-scratch/selune-cag31-work
COUNT ?= 1000
RECEIPT ?= ../../../../openspec/changes/selune-ecdsa/receipts/cag31-multi-oracle-receipt.json
SF_BIN := mbt/_build/native/release/build/hoskinson/cag31_silverfire_oracle/cag31_silverfire_oracle.exe

.PHONY: all build-c build-mbt run clean

all: build-c build-mbt

build-c: $(BUILD_DIR)/cag31_c_oracle

$(BUILD_DIR)/cag31_c_oracle: cag31_c_oracle.c
	mkdir -p $(BUILD_DIR)
	$(CC) $(CFLAGS) cag31_c_oracle.c -o $(BUILD_DIR)/cag31_c_oracle $(LIBS)

build-mbt:
	cd mbt && moon build --release --target native .

run: all
	node cag31_runner.mjs \
		--count $(COUNT) \
		--c-oracle $(BUILD_DIR)/cag31_c_oracle \
		--sf-oracle $(SF_BIN) \
		--work-dir $(WORK_DIR) \
		--out $(RECEIPT)

clean:
	rm -rf /mnt/ai-scratch/selune-cag31-build /mnt/ai-scratch/selune-cag31-work
