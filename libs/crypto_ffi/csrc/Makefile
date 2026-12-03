CC := clang
MBCRYPTO_C_SHA256 := $(shell sha256sum mbcrypto.c | awk '{print $$1}')
STAMP_FLAGS = -DMBCRYPTO_SOURCE_SHA256=\"$(MBCRYPTO_C_SHA256)\" -DMBCRYPTO_STAMP_MODE=\"makefile\"
CFLAGS_COMMON = -std=c11 -O2 -fPIC -Wall -Wextra -Werror -Wpedantic -fno-exceptions -pthread $(STAMP_FLAGS)
CFLAGS_RELEASE = $(CFLAGS_COMMON) -DSELUNE_RELEASE_BUILD=1
CFLAGS_ASAN = -std=c11 -O1 -g -Wall -Wextra -Werror -Wpedantic -fno-exceptions -pthread -fsanitize=address,undefined $(STAMP_FLAGS)
LDFLAGS = -pthread
MOON_TARGET_DIR ?= _build

.PHONY: all test asan ct-asm-check stamp clean

stamp:
	@printf '/* Auto-stamped SHA-256 of libs/crypto_ffi/csrc/mbcrypto.c (B6.6).\n' > mbcrypto_build_stamp.h
	@printf ' * Overridden automatically by -DMBCRYPTO_SOURCE_SHA256 when built via Makefile. */\n' >> mbcrypto_build_stamp.h
	@printf '#ifndef MBCRYPTO_BUILD_STAMP_H\n#define MBCRYPTO_BUILD_STAMP_H\n\n' >> mbcrypto_build_stamp.h
	@printf '#ifndef MBCRYPTO_SOURCE_SHA256\n#define MBCRYPTO_SOURCE_SHA256 "%s"\n#endif\n\n' "$(MBCRYPTO_C_SHA256)" >> mbcrypto_build_stamp.h
	@printf '#ifndef MBCRYPTO_STAMP_MODE\n#define MBCRYPTO_STAMP_MODE "header"\n#endif\n\n' >> mbcrypto_build_stamp.h
	@printf '#endif /* MBCRYPTO_BUILD_STAMP_H */\n' >> mbcrypto_build_stamp.h
	@echo "Stamped mbcrypto_build_stamp.h: $(MBCRYPTO_C_SHA256)"

all: libmbcrypto.a libmbcrypto.so

mbcrypto.o: mbcrypto.c mbcrypto.h
	$(CC) $(CFLAGS_RELEASE) -c mbcrypto.c -o mbcrypto.o

libmbcrypto.a: mbcrypto.o
	ar rcs libmbcrypto.a mbcrypto.o

libmbcrypto.so: mbcrypto.o
	$(CC) -shared -o libmbcrypto.so mbcrypto.o $(LDFLAGS)

test_mbcrypto: mbcrypto.c mbcrypto.h test_mbcrypto.c
	$(CC) $(CFLAGS_COMMON) -DMBCRYPTO_TEST_HOOKS mbcrypto.c test_mbcrypto.c -o test_mbcrypto $(LDFLAGS)

ct-asm-check: mbcrypto.c mbcrypto.h check_ct_asm.sh
	./check_ct_asm.sh

test: all test_mbcrypto ct-asm-check
	./test_mbcrypto
	rm -f test_mbcrypto
	cd .. && moon test --frozen --target native --deny-warn --target-dir "$(MOON_TARGET_DIR)"

asan: mbcrypto.c mbcrypto.h test_mbcrypto.c
	$(CC) $(CFLAGS_ASAN) -DMBCRYPTO_TEST_HOOKS mbcrypto.c test_mbcrypto.c -o test_mbcrypto_asan $(LDFLAGS)
	./test_mbcrypto_asan
	rm -f test_mbcrypto_asan

clean:
	rm -f mbcrypto.o libmbcrypto.a libmbcrypto.so test_mbcrypto test_mbcrypto_asan
