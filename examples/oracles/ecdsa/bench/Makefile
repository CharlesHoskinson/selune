ifeq ($(origin CC),default)
CC := clang
endif
CFLAGS := -std=c11 -O3 -Wall -Wextra -Werror -Wpedantic
LIBS := -lcrypto -lgcrypt -lhogweed -lnettle -lgmp
OUT_DIR ?= /mnt/ai-scratch/mbt-cells/bench-cell-09

SECP_PKG_CONFIG_PATH := $(HOME)/.local/lib/pkgconfig:$(HOME)/.local/lib64/pkgconfig:$(PKG_CONFIG_PATH)
HAVE_LIBSECP256K1 := $(shell PKG_CONFIG_PATH="$(SECP_PKG_CONFIG_PATH)" pkg-config --exists libsecp256k1 && echo 1 || echo 0)
ifeq ($(HAVE_LIBSECP256K1),1)
SECP_VER := $(shell PKG_CONFIG_PATH="$(SECP_PKG_CONFIG_PATH)" pkg-config --modversion libsecp256k1)
SECP_CFLAGS := $(shell PKG_CONFIG_PATH="$(SECP_PKG_CONFIG_PATH)" pkg-config --cflags libsecp256k1)
SECP_LIBS := $(shell PKG_CONFIG_PATH="$(SECP_PKG_CONFIG_PATH)" pkg-config --libs libsecp256k1)
SECP_LIBDIR := $(shell PKG_CONFIG_PATH="$(SECP_PKG_CONFIG_PATH)" pkg-config --variable=libdir libsecp256k1)
CFLAGS += -DHAVE_LIBSECP256K1=1 -DLIBSECP256K1_VERSION=\"$(SECP_VER)\" $(SECP_CFLAGS)
LIBS += $(SECP_LIBS) -Wl,-rpath,$(if $(SECP_LIBDIR),$(SECP_LIBDIR),$(HOME)/.local/lib)
endif

.PHONY: all clean

all: $(OUT_DIR)/c_bench

$(OUT_DIR)/c_bench: c_bench.c wycheproof_corpus.h
	mkdir -p $(OUT_DIR)
	$(CC) $(CFLAGS) c_bench.c -o $(OUT_DIR)/c_bench $(LIBS)

clean:
	rm -f $(OUT_DIR)/c_bench
