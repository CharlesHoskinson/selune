CC := clang
CFLAGS_COMMON = -std=c11 -O2 -fPIC -Wall -Wextra -Werror -Wpedantic -fno-exceptions -pthread
CFLAGS_ASAN = -std=c11 -O1 -g -Wall -Wextra -Werror -Wpedantic -fno-exceptions -pthread -fsanitize=address,undefined
LDFLAGS = -pthread
MOON_TARGET_DIR ?= _build

.PHONY: all test asan clean

all: libmbcrypto.a libmbcrypto.so

mbcrypto.o: mbcrypto.c mbcrypto.h
	$(CC) $(CFLAGS_COMMON) -c mbcrypto.c -o mbcrypto.o

libmbcrypto.a: mbcrypto.o
	ar rcs libmbcrypto.a mbcrypto.o

libmbcrypto.so: mbcrypto.o
	$(CC) -shared -o libmbcrypto.so mbcrypto.o $(LDFLAGS)

test_mbcrypto: mbcrypto.c mbcrypto.h test_mbcrypto.c
	$(CC) $(CFLAGS_COMMON) -DMBCRYPTO_TEST_HOOKS mbcrypto.c test_mbcrypto.c -o test_mbcrypto $(LDFLAGS)

test: all test_mbcrypto
	./test_mbcrypto
	rm -f test_mbcrypto
	cd .. && moon test --frozen --target native --deny-warn --target-dir "$(MOON_TARGET_DIR)"

asan: mbcrypto.c mbcrypto.h test_mbcrypto.c
	$(CC) $(CFLAGS_ASAN) -DMBCRYPTO_TEST_HOOKS mbcrypto.c test_mbcrypto.c -o test_mbcrypto_asan $(LDFLAGS)
	./test_mbcrypto_asan
	rm -f test_mbcrypto_asan

clean:
	rm -f mbcrypto.o libmbcrypto.a libmbcrypto.so test_mbcrypto test_mbcrypto_asan
