CC := clang
CFLAGS := -std=c11 -O3 -Wall -Wextra -Werror -Wpedantic
LIBS := -lcrypto -lgcrypt -lhogweed -lnettle -lgmp
OUT_DIR ?= /mnt/ai-scratch/mbt-cells/bench-cell-09

.PHONY: all clean

all: $(OUT_DIR)/c_bench

$(OUT_DIR)/c_bench: c_bench.c wycheproof_corpus.h
	mkdir -p $(OUT_DIR)
	$(CC) $(CFLAGS) c_bench.c -o $(OUT_DIR)/c_bench $(LIBS)

clean:
	rm -f $(OUT_DIR)/c_bench
