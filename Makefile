# Makefile for ex_bitcoinkernel NIF
#
# Variables set by elixir_make:
#   ERTS_INCLUDE_DIR - path to erl_nif.h
#   MIX_ENV          - current mix environment

# Paths
PRIV_DIR = priv
NIF_SO = $(PRIV_DIR)/ex_bitcoinkernel_nif.so
C_SRC_DIR = c_src

# Bitcoin Core kernel library
# The source is either a git submodule (for development) or downloaded
# from GitHub at build time (for hex package installs).
BITCOIN_DIR = $(C_SRC_DIR)/bitcoin
BITCOIN_BUILD_DIR = $(C_SRC_DIR)/_build/bitcoin
BITCOIN_INSTALL_DIR = $(C_SRC_DIR)/_build/install
KERNEL_LIB = $(BITCOIN_INSTALL_DIR)/lib/libbitcoinkernel.a

# Pinned Bitcoin Core commit (must match .gitmodules for submodule users)
BITCOIN_VERSION ?= f1344e6c7fd0e32e825f11859bc6dcf4286dc4c5
BITCOIN_REPO ?= https://github.com/bitcoin/bitcoin.git

# Compiler settings
CC ?= cc
CFLAGS = -O2 -Wall -Wextra -Wno-unused-parameter -fPIC -shared
CFLAGS += -I$(ERTS_INCLUDE_DIR)
CFLAGS += -I$(BITCOIN_INSTALL_DIR)/include

# Linker settings - link against the static libbitcoinkernel
LDFLAGS = -L$(BITCOIN_INSTALL_DIR)/lib
LDFLAGS += -lbitcoinkernel
LDFLAGS += -lstdc++ -lm -lpthread

# Detect OS for platform-specific flags
UNAME_S := $(shell uname -s)
ifeq ($(UNAME_S),Darwin)
	CFLAGS += -undefined dynamic_lookup
	LDFLAGS += -lc++
else
	LDFLAGS += -lstdc++
endif

# Source files
C_SRCS = $(wildcard $(C_SRC_DIR)/*.c)
C_OBJS = $(C_SRCS:.c=.o)

# Build targets
.PHONY: all clean kernel fetch-bitcoin

all: $(PRIV_DIR) $(KERNEL_LIB) $(NIF_SO)

# Ensure Bitcoin Core source is available.
# Priority: git submodule > shallow clone at pinned commit
$(BITCOIN_DIR)/CMakeLists.txt:
	@if [ -f "$(BITCOIN_DIR)/.git" ] || [ -d "$(BITCOIN_DIR)/.git" ]; then \
		echo "==> Bitcoin Core submodule found"; \
	else \
		echo "==> Bitcoin Core source not found, fetching $(BITCOIN_VERSION)..."; \
		rm -rf $(BITCOIN_DIR); \
		git clone --depth 1 $(BITCOIN_REPO) $(BITCOIN_DIR) && \
		cd $(BITCOIN_DIR) && git fetch --depth 1 origin $(BITCOIN_VERSION) && git checkout $(BITCOIN_VERSION); \
	fi

fetch-bitcoin: $(BITCOIN_DIR)/CMakeLists.txt

$(PRIV_DIR):
	@mkdir -p $(PRIV_DIR)

# Build libbitcoinkernel from Bitcoin Core source
$(KERNEL_LIB): $(BITCOIN_DIR)/CMakeLists.txt
	@echo "==> Building libbitcoinkernel (this may take a while)..."
	@mkdir -p $(BITCOIN_BUILD_DIR)
	cmake -B $(BITCOIN_BUILD_DIR) -S $(BITCOIN_DIR) \
		-DCMAKE_BUILD_TYPE=Release \
		-DBUILD_KERNEL_LIB=ON \
		-DBUILD_TESTS=OFF \
		-DBUILD_BENCH=OFF \
		-DBUILD_KERNEL_TEST=OFF \
		-DBUILD_TX=OFF \
		-DBUILD_WALLET_TOOL=OFF \
		-DENABLE_WALLET=OFF \
		-DENABLE_EXTERNAL_SIGNER=OFF \
		-DBUILD_UTIL=OFF \
		-DBUILD_BITCOIN_BIN=OFF \
		-DBUILD_DAEMON=OFF \
		-DBUILD_UTIL_CHAINSTATE=OFF \
		-DBUILD_CLI=OFF \
		-DBUILD_FUZZ_BINARY=OFF \
		-DBUILD_SHARED_LIBS=OFF \
		-DCMAKE_INSTALL_LIBDIR=lib \
		-DENABLE_IPC=OFF \
		-DCMAKE_INSTALL_PREFIX=$(abspath $(BITCOIN_INSTALL_DIR))
	cmake --build $(BITCOIN_BUILD_DIR) --parallel=$(shell nproc 2>/dev/null || echo 4)
	cmake --install $(BITCOIN_BUILD_DIR)
	@echo "==> libbitcoinkernel built successfully"

# Compile and link the NIF shared library
$(NIF_SO): $(C_SRCS) $(KERNEL_LIB)
	$(CC) $(CFLAGS) -o $@ $(C_SRCS) $(LDFLAGS)

# Compile individual .c to .o (alternative incremental build)
$(C_SRC_DIR)/%.o: $(C_SRC_DIR)/%.c
	$(CC) $(CFLAGS) -c -o $@ $<

clean:
	rm -f $(NIF_SO)
	rm -f $(C_SRC_DIR)/*.o
	rm -rf $(C_SRC_DIR)/_build
