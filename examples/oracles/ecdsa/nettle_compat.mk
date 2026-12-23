# Probe the installed headers without running a target executable. Nettle
# versions differ in whether the fixed-size digest API takes a length.
nettle_hash := \#
NETTLE_DIGEST_FLAGS := $(shell printf '%s\n' '$(nettle_hash)include <nettle/sha2.h>' \
  'void probe(struct sha256_ctx *c, uint8_t *out) { sha256_digest(c, SHA256_DIGEST_SIZE, out); }' | \
  $(CC) $(CPPFLAGS) -std=c11 -x c -fsyntax-only - >/dev/null 2>&1 && echo -DSF_NETTLE_LENGTH_ARG)
