# Silverfire C11 FFI Client & Conformance Build (Zero Python, Zero MoonBit Host Runtime)

CC ?= cc
CXX ?= clang++
AR ?= ar
NM ?= nm

PREFIX ?= /usr/local
LIBDIR ?= $(PREFIX)/lib
INCLUDEDIR ?= $(PREFIX)/include
BUILD_DIR ?= build
ifeq ($(strip $(BUILD_DIR)),)
$(error BUILD_DIR cannot be empty)
endif
# MoonBit package identifiers below are part of the workspace, independent of the OS user.
WORKER_ROOT := ../../libs/silverfire_mt_crypto
export SELUNE_MCW_BIN ?= $(CURDIR)/$(WORKER_ROOT)/_build/native/release/build/hoskinson/silverfire_mt_crypto/cmd/selune_mcw_crypto/selune_mcw_crypto.exe
export SF_VECTORS_JSON ?= $(CURDIR)/../conformance/vectors.json
CPP_DIR := ../../bindings/cpp
CPP_TEST := $(BUILD_DIR)/test_silverfire_cpp
CFLAGS_COMMON := -std=c11 -O2 -Wall -Wextra -Werror -Wpedantic -fvisibility=hidden -Iinclude
LDFLAGS_COMMON := -pthread
SO_NAME := libsilverfire.so.1

LIB_STATIC := $(BUILD_DIR)/libsilverfire.a
LIB_SHARED := $(BUILD_DIR)/$(SO_NAME)
LIB_SO_LINK := $(BUILD_DIR)/libsilverfire.so
OBJ_STATIC := $(BUILD_DIR)/silverfire_client.o
OBJ_PIC := $(BUILD_DIR)/silverfire_client.pic.o
TEST_BIN := $(BUILD_DIR)/test_silverfire_c
TEST_ASAN_BIN := $(BUILD_DIR)/test_silverfire_c_asan
TEST_TSAN_BIN := $(BUILD_DIR)/test_silverfire_c_tsan
TEST_REAP_BIN := $(BUILD_DIR)/test_reap_fault
TEST_REAP_ASAN_BIN := $(BUILD_DIR)/test_reap_fault_asan

.PHONY: all clean check-exports test test-asan test-tsan test-reap

.PHONY: static shared check-worker
all: static shared
static: $(LIB_STATIC)
shared: $(LIB_SHARED) $(LIB_SO_LINK)

check-worker:
	@case "$$SELUNE_MCW_BIN" in /*) test -f "$$SELUNE_MCW_BIN" && test -x "$$SELUNE_MCW_BIN" ;; *) false ;; esac || { \
	  echo "Run make worker or set SELUNE_MCW_BIN to an absolute executable crypto worker path." >&2; exit 2; }

test test-cpp test-reap test-asan test-tsan: check-worker

$(BUILD_DIR):
	mkdir -p $(BUILD_DIR)

$(OBJ_STATIC): src/silverfire_client.c include/silverfire.h | $(BUILD_DIR)
	$(CC) $(CFLAGS_COMMON) -c src/silverfire_client.c -o $@

$(OBJ_PIC): src/silverfire_client.c include/silverfire.h | $(BUILD_DIR)
	$(CC) $(CFLAGS_COMMON) -fPIC -c src/silverfire_client.c -o $@

$(LIB_STATIC): $(OBJ_STATIC)
	$(AR) rcs $@ $<

$(LIB_SHARED): $(OBJ_PIC) silverfire.map
	$(CC) -shared -Wl,-soname,$(SO_NAME) -Wl,--no-undefined -Wl,--version-script=silverfire.map -o $@ $(OBJ_PIC) $(LDFLAGS_COMMON)

$(LIB_SO_LINK): $(LIB_SHARED)
	ln -sf $(SO_NAME) $@

check-exports: $(LIB_SHARED)
	@echo "=== Checking exported dynamic symbols (ONLY sf_* allowed) ==="
	@EXPORTS=$$($(NM) -D --defined-only $(LIB_SHARED) | awk '$$2 == "T" || $$2 == "D" || $$2 == "R" || $$2 == "B" { print $$3 }'); \
	echo "$$EXPORTS"; \
	BAD=$$(printf '%s\n' "$$EXPORTS" | grep -v '^sf_' || true); \
	if [ -n "$$BAD" ]; then \
	  echo "FORBIDDEN EXPORTS DETECTED: $$BAD"; \
	  exit 1; \
	fi; \
	echo "EXPORT_ALLOWLIST_OK"

$(TEST_BIN): tests/test_silverfire_c.c $(LIB_SHARED) $(LIB_SO_LINK) include/silverfire.h
	$(CC) $(CFLAGS_COMMON) tests/test_silverfire_c.c -L$(BUILD_DIR) -Wl,-rpath,'$$ORIGIN' -lsilverfire $(LDFLAGS_COMMON) -o $@

$(TEST_ASAN_BIN): tests/test_silverfire_c.c src/silverfire_client.c include/silverfire.h | $(BUILD_DIR)
	$(CC) -std=c11 -O1 -g -Wall -Wextra -Werror -Wpedantic -fsanitize=address,undefined -fno-omit-frame-pointer -Iinclude src/silverfire_client.c tests/test_silverfire_c.c $(LDFLAGS_COMMON) -o $@

$(TEST_TSAN_BIN): tests/test_silverfire_c.c src/silverfire_client.c include/silverfire.h | $(BUILD_DIR)
	$(CC) -std=c11 -O1 -g -Wall -Wextra -Werror -Wpedantic -fsanitize=thread -fno-omit-frame-pointer -Iinclude src/silverfire_client.c tests/test_silverfire_c.c $(LDFLAGS_COMMON) -o $@

$(TEST_REAP_BIN): tests/test_reap_fault.c src/silverfire_client.c include/silverfire.h | $(BUILD_DIR)
	$(CC) $(CFLAGS_COMMON) tests/test_reap_fault.c $(LDFLAGS_COMMON) -o $@

$(TEST_REAP_ASAN_BIN): tests/test_reap_fault.c src/silverfire_client.c include/silverfire.h | $(BUILD_DIR)
	$(CC) -std=c11 -O1 -g -Wall -Wextra -Werror -Wpedantic -fsanitize=address,undefined -fno-omit-frame-pointer -Iinclude tests/test_reap_fault.c $(LDFLAGS_COMMON) -o $@

.PHONY: worker test-cpp
worker:
	cd $(WORKER_ROOT) && moon build --target native --release --frozen --deny-warn cmd/selune_mcw_crypto

$(CPP_TEST): $(CPP_DIR)/test_silverfire_cpp.cpp $(CPP_DIR)/silverfire.hpp $(LIB_SHARED) $(LIB_SO_LINK) include/silverfire.h
	$(CXX) -std=c++20 -O2 -Wall -Wextra -Werror -Iinclude -I$(CPP_DIR) $< -L$(BUILD_DIR) -Wl,-rpath,'$$ORIGIN' -lsilverfire $(LDFLAGS_COMMON) -o $@

test-cpp: $(CPP_TEST)
	$(CPP_TEST)

test-reap: $(TEST_REAP_BIN)
	$(TEST_REAP_BIN)

test: $(TEST_BIN) $(TEST_REAP_BIN) check-exports
	$(TEST_BIN)
	$(TEST_REAP_BIN)

test-asan: $(TEST_ASAN_BIN) $(TEST_REAP_ASAN_BIN)
	ASAN_OPTIONS=detect_leaks=1:abort_on_error=1 UBSAN_OPTIONS=print_stacktrace=1:halt_on_error=1 $(TEST_ASAN_BIN)
	ASAN_OPTIONS=detect_leaks=1:abort_on_error=1 UBSAN_OPTIONS=print_stacktrace=1:halt_on_error=1 $(TEST_REAP_ASAN_BIN)

test-tsan: $(TEST_TSAN_BIN)
	TSAN_OPTIONS=halt_on_error=1 $(TEST_TSAN_BIN)

.PHONY: install
install: all
	install -d "$(DESTDIR)$(LIBDIR)/pkgconfig" "$(DESTDIR)$(INCLUDEDIR)"
	install -m 644 include/silverfire.h "$(DESTDIR)$(INCLUDEDIR)/"
	install -m 644 "$(LIB_STATIC)" "$(DESTDIR)$(LIBDIR)/"
	install -m 755 "$(LIB_SHARED)" "$(DESTDIR)$(LIBDIR)/"
	ln -sf "$(SO_NAME)" "$(DESTDIR)$(LIBDIR)/libsilverfire.so"
	printf '%s\n' 'libdir=$(LIBDIR)' 'includedir=$(INCLUDEDIR)' '' \
	  'Name: Silverfire' 'Description: Silverfire C verification client' \
	  'Version: 1.0.0' 'Libs: -L$${libdir} -lsilverfire' 'Libs.private: -pthread' \
	  'Cflags: -I$${includedir}' > "$(DESTDIR)$(LIBDIR)/pkgconfig/silverfire.pc"

clean:
	rm -f -- "$(LIB_STATIC)" "$(LIB_SHARED)" "$(LIB_SO_LINK)" "$(OBJ_STATIC)" "$(OBJ_PIC)" \
	  "$(TEST_BIN)" "$(TEST_ASAN_BIN)" "$(TEST_TSAN_BIN)" "$(TEST_REAP_BIN)" "$(TEST_REAP_ASAN_BIN)" "$(CPP_TEST)"
	@rmdir -- "$(BUILD_DIR)" 2>/dev/null || true
