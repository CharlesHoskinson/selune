CC ?= gcc
CFLAGS ?= -O2 -Wall -Wextra -std=c11 -D_POSIX_C_SOURCE=200809L
ASAN_FLAGS := -O1 -g -fno-omit-frame-pointer -fsanitize=address,undefined -Wall -Wextra -std=c11 -D_POSIX_C_SOURCE=200809L
VENDOR_TS := ../../../tools/vendor/tree-sitter-moonbit
TS_LIBS := $(shell pkg-config --libs tree-sitter 2>/dev/null || echo -ltree-sitter)
TS_CFLAGS := $(shell pkg-config --cflags tree-sitter 2>/dev/null)

BUILD_DIR := build
ASAN_DIR := build-asan
TARGET := mbt-ts-bridge
ASAN_TARGET := mbt-ts-bridge-asan

.PHONY: all asan clean test

all: $(TARGET)

asan: $(ASAN_TARGET)

$(BUILD_DIR):
	mkdir -p $(BUILD_DIR)

$(ASAN_DIR):
	mkdir -p $(ASAN_DIR)

$(BUILD_DIR)/mbt_parser.o: $(VENDOR_TS)/src/parser.c | $(BUILD_DIR)
	$(CC) -O2 -fPIC -I$(VENDOR_TS)/src -c $< -o $@

$(BUILD_DIR)/mbt_scanner.o: $(VENDOR_TS)/src/scanner.c | $(BUILD_DIR)
	$(CC) -O2 -fPIC -I$(VENDOR_TS)/src -c $< -o $@

$(BUILD_DIR)/mbtp_parser.o: $(VENDOR_TS)/grammars/mbtp/src/parser.c | $(BUILD_DIR)
	$(CC) -O2 -fPIC -I$(VENDOR_TS)/grammars/mbtp/src -c $< -o $@

$(BUILD_DIR)/mbtp_scanner.o: $(VENDOR_TS)/grammars/mbtp/src/scanner.c | $(BUILD_DIR)
	$(CC) -O2 -fPIC -I$(VENDOR_TS)/grammars/mbtp/src -I$(VENDOR_TS)/src -c $< -o $@

$(BUILD_DIR)/mbt_ts_bridge.o: mbt_ts_bridge.c | $(BUILD_DIR)
	$(CC) $(CFLAGS) $(TS_CFLAGS) -c $< -o $@

$(TARGET): $(BUILD_DIR)/mbt_ts_bridge.o $(BUILD_DIR)/mbt_parser.o $(BUILD_DIR)/mbt_scanner.o $(BUILD_DIR)/mbtp_parser.o $(BUILD_DIR)/mbtp_scanner.o
	$(CC) -O2 $^ $(TS_LIBS) -o $@

$(ASAN_DIR)/mbt_ts_bridge.o: mbt_ts_bridge.c | $(ASAN_DIR)
	$(CC) $(ASAN_FLAGS) $(TS_CFLAGS) -c $< -o $@

$(ASAN_TARGET): $(ASAN_DIR)/mbt_ts_bridge.o $(BUILD_DIR)/mbt_parser.o $(BUILD_DIR)/mbt_scanner.o $(BUILD_DIR)/mbtp_parser.o $(BUILD_DIR)/mbtp_scanner.o
	$(CC) -fsanitize=address,undefined $^ $(TS_LIBS) -o $@

clean:
	rm -rf build build-asan mbt-ts-bridge mbt-ts-bridge-asan
