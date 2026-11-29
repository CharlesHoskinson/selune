CC ?= clang
CFLAGS_COMMON = -std=c11 -O2 -fPIC -Wall -Wextra -Werror -Wpedantic -fno-exceptions -pthread
LDFLAGS = -pthread

.PHONY: all test clean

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
	cd .. && moon test --target native --deny-warn

clean:
	rm -f mbcrypto.o libmbcrypto.a libmbcrypto.so test_mbcrypto
