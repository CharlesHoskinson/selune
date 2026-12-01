CC := clang
CFLAGS := -std=c11 -O2 -Wall -Wextra -Werror -Wpedantic
LIBS := -lcrypto -lgcrypt -lhogweed -lnettle -lgmp

.PHONY: all corpus clean

all: ecdsa_oracle

ecdsa_oracle: ecdsa_oracle.c
	$(CC) $(CFLAGS) ecdsa_oracle.c -o ecdsa_oracle $(LIBS)

corpus: ecdsa_oracle
	./ecdsa_oracle ../frozen-corpus.json
	sha256sum ../frozen-corpus.json

clean:
	rm -f ecdsa_oracle
