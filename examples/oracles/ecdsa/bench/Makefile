ifeq ($(origin CC),default)
CC := clang
endif
include ../nettle_compat.mk
CFLAGS := -std=c11 -O3 -Wall -Wextra -Werror -Wpedantic
LIBS := -lcrypto -lgcrypt -lhogweed -lnettle -lgmp
OUT_DIR ?= _build

PKG_CONFIG ?= pkg-config
HAVE_LIBSECP256K1 := $(shell $(PKG_CONFIG) --exists libsecp256k1 && echo 1 || echo 0)
ifeq ($(HAVE_LIBSECP256K1),1)
SECP_VER := $(shell $(PKG_CONFIG) --modversion libsecp256k1)
SECP_CFLAGS := $(shell $(PKG_CONFIG) --cflags libsecp256k1)
SECP_LIBS := $(shell $(PKG_CONFIG) --libs libsecp256k1)
CFLAGS += -DHAVE_LIBSECP256K1=1 -DLIBSECP256K1_VERSION=\"$(SECP_VER)\" $(SECP_CFLAGS)
LIBS += $(SECP_LIBS)
endif

.PHONY: all clean

all: $(OUT_DIR)/c_bench

$(OUT_DIR)/c_bench: Makefile ../nettle_compat.mk c_bench.c wycheproof_corpus.h
	mkdir -p $(OUT_DIR)
	$(CC) $(CPPFLAGS) $(CFLAGS) $(NETTLE_DIGEST_FLAGS) c_bench.c -o $(OUT_DIR)/c_bench $(LIBS)

clean:
	rm -f -- "$(OUT_DIR)/c_bench"
