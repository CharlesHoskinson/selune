# syntax=docker/dockerfile:1.7
# =============================================================================
# Selûne — Reproducible OCI Containerfile (Architecture M0-3)
#
# Image Tier Policy:
#   - Default target (`--target tier1` / default): **Tier 1 Sealed Image**
#     (zero Python in the final image; runs all Tier 0 + Tier 1 workflows,
#     native MoonBit builds/tests, SQLite fact store/cells, stateless MCP,
#     Bubblewrap sandbox, MARS `check`/`--fresh`, and `moon prove` via Z3).
#   - Optional target (`--target tier2`): **Tier 2 Formal Verification Image**
#     built on top of `tier1`, adding Lean `4.36.0` (via `elan`), `cvc5 1.5.0`,
#     and the Veil `2.0` workspace (`quint veil install`).
#   - macOS: `scripts/macos/Containerfile` layers a systemd user session on
#     `tier2` for Apple `container` (see `docs/MACOS.md`).
#
# Pinned toolchain versions from `toolchain.lock`:
#   - MoonBit 1.0 RC3 (`1.0.0-rc3+59b6157b9`, moon `0.1.20261218`, x `0.5.10`)
#   - Bubblewrap `0.13.1` (built from official `containers/bubblewrap` v0.13.1
#     release tarball with SHA-256 verification; verified via `bwrap --version`)
#   - Node.js `26.13.1` + Quint `0.35.0`
#   - Z3 `5.5.0` (SMT backend for `moon prove` + bundled Why3 `1.7.2`)
#   - Git (with `GIT_NO_LAZY_FETCH=1`), Clang (`clang`), SQLite3 (`sqlite3` +
#     `libsqlite3-dev`; optional `CLANG_APT_VERSION` / `SQLITE3_APT_VERSION`
#     build args for exact Ubuntu package pinning)
#   - Tier 2 (`--target tier2`): Lean `4.36.0`, Veil `2.0` (`d618dab3...`), CVC5 `1.5.0`
#   - Fixed deterministic locale & timezone (`LC_ALL=C`, `TZ=UTC`)
#
# Build & Digest-Pin Usage:
#   1. Resolve an immutable base image digest before sealed/CI builds:
#        skopeo inspect --format '{{.Digest}}' docker://ubuntu:26.04
#   2. Build the default Tier 1 sealed image (Podman or Docker Buildx):
#        podman build -f Containerfile \
#          --build-arg BASE_IMAGE="ubuntu:26.04@sha256:<DIGEST>" \
#          --build-arg SOURCE_DATE_EPOCH=1764288000 \
#          -t selune-toolchain:tier1-1.0.0-rc3 .
#   3. Build the optional Tier 2 formal verification image:
#        podman build -f Containerfile --target tier2 \
#          --build-arg BASE_IMAGE="ubuntu:26.04@sha256:<DIGEST>" \
#          --build-arg SOURCE_DATE_EPOCH=1764288000 \
#          -t selune-toolchain:tier2-1.0.0-rc3 .
#   4. Optional extra checksum assertions: supply MOONBIT_ARCHIVE_SHA256,
#      MOONBIT_CORE_ARCHIVE_SHA256, NODE_ARCHIVE_SHA256, Z3_ARCHIVE_SHA256,
#      BWRAP_ARCHIVE_SHA256, and CVC5_ARCHIVE_SHA256 build args for your arch.
#   5. Running Bubblewrap (`bwrap`) inside a container requires user namespaces
#      (e.g. `--security-opt seccomp=unconfined` or nested userns support);
#      in production, prefer running `bwrap` on the host around sealed rootfs.
# =============================================================================

# Override BASE_IMAGE with an immutable `@sha256:<digest>` pin in CI/release builds.
# Z3 on x86-64 needs glibc 2.43. Cells requires Git >= 2.51.
ARG BASE_IMAGE=ubuntu:26.04

# =============================================================================
# Stage 0: Build pinned Bubblewrap (${BWRAP_VERSION}) from verified source
# Kept in a throwaway builder stage so Meson/Python never enter the Tier 1 image.
# =============================================================================
FROM ${BASE_IMAGE} AS bwrap-builder

ARG BWRAP_VERSION=0.13.1
ARG BWRAP_ARCHIVE_SHA256=0e85c8702248b8dd64144f594147553650cdd0e4c951690345faace79c217c4d

ENV DEBIAN_FRONTEND=noninteractive \
    LC_ALL=C \
    LANG=C \
    TZ=UTC

RUN set -eux; \
    apt-get update; \
    apt-get install -y --no-install-recommends \
      ca-certificates \
      curl \
      gcc \
      libc6-dev \
      libcap-dev \
      meson \
      ninja-build \
      pkg-config \
      xz-utils; \
    rm -rf /var/lib/apt/lists/*; \
    url="https://github.com/containers/bubblewrap/releases/download/v${BWRAP_VERSION}/bubblewrap-${BWRAP_VERSION}.tar.xz"; \
    curl -fsSL "${url}" -o /tmp/bubblewrap.tar.xz; \
    if [ -n "${BWRAP_ARCHIVE_SHA256}" ]; then \
      echo "${BWRAP_ARCHIVE_SHA256}  /tmp/bubblewrap.tar.xz" | sha256sum -c -; \
    fi; \
    mkdir -p /tmp/bwrap-src; \
    tar -xJf /tmp/bubblewrap.tar.xz --strip-components=1 -C /tmp/bwrap-src; \
    meson setup /tmp/bwrap-build /tmp/bwrap-src \
      --prefix=/usr/local \
      -Dman=disabled \
      -Dtests=false \
      -Dselinux=disabled \
      -Dbash_completion=disabled \
      -Dzsh_completion=disabled; \
    meson compile -C /tmp/bwrap-build; \
    DESTDIR=/out meson install -C /tmp/bwrap-build; \
    bwrap_ver="$(/out/usr/local/bin/bwrap --version | awk '{print $NF}')"; \
    test "${bwrap_ver}" = "${BWRAP_VERSION}"; \
    rm -rf /tmp/bubblewrap.tar.xz /tmp/bwrap-src /tmp/bwrap-build

# =============================================================================
# Stage 1: Tier 1 Sealed Image (Default Target — Zero Python)
# =============================================================================
FROM ${BASE_IMAGE} AS tier1

# Exact toolchain pins matching `toolchain.lock`
ARG SOURCE_DATE_EPOCH=1764288000
ARG MOONBIT_TOOLCHAIN=1.0.0-rc3+59b6157b9
ARG MOONBIT_X_VERSION=0.5.10
ARG MOONBIT_X_SHA256=c587149c3724b97f059dbeabd711adf6c829d7a90ad7306d3f41946c0d6550ac
ARG BWRAP_VERSION=0.13.1
ARG CLANG_LOCK_VERSION=23.1.3
ARG SQLITE3_LOCK_VERSION=3.54.0
ARG Z3_VERSION=5.5.0
ARG NODE_VERSION=26.13.1
ARG QUINT_VERSION=0.35.0
ARG TARGETARCH

# Optional Ubuntu apt package version pins for hermetic CI snapshots
ARG CLANG_APT_VERSION=""
ARG SQLITE3_APT_VERSION=""

# Optional SHA-256 verification pins for downloaded release tarballs
ARG NODE_ARCHIVE_SHA256=""
ARG Z3_ARCHIVE_SHA256=""
ARG MOONBIT_ARCHIVE_SHA256=""
ARG MOONBIT_CORE_ARCHIVE_SHA256=""

LABEL org.opencontainers.image.title="Selûne Agentic Platform Toolchain (Tier 1 Sealed Image)" \
      org.opencontainers.image.description="Reproducible Tier 1 sealed MoonBit 1.0 RC3, Bubblewrap 0.13.1, Clang, SQLite3, Z3, Git, Node, and Quint image (zero Python; optional Tier 2 Lean/Veil/CVC5 via --target tier2)" \
      org.opencontainers.image.licenses="Apache-2.0" \
      selune.tier="1" \
      selune.tier.scope="tier0,tier1" \
      selune.tier2.optional="lean,veil,cvc5 (build with --target tier2)" \
      selune.moonbit.toolchain="${MOONBIT_TOOLCHAIN}" \
      selune.bubblewrap.version="${BWRAP_VERSION}" \
      selune.clang.lock_pin="${CLANG_LOCK_VERSION}" \
      selune.sqlite3.lock_pin="${SQLITE3_LOCK_VERSION}" \
      selune.z3.version="${Z3_VERSION}" \
      selune.node.version="${NODE_VERSION}" \
      selune.quint.version="${QUINT_VERSION}"

# Deterministic locale, timezone, and safe non-lazy Git behavior
ENV DEBIAN_FRONTEND=noninteractive \
    LC_ALL=C \
    LANG=C \
    TZ=UTC \
    SOURCE_DATE_EPOCH=${SOURCE_DATE_EPOCH} \
    GIT_NO_LAZY_FETCH=1 \
    MOON_HOME=/opt/selune/moon \
    PATH="/opt/selune/moon/bin:/opt/selune/node/bin:/usr/local/bin:/usr/bin:/bin"

# 1. Core Tier 1 OS packages: Git, Clang, SQLite3 + libsqlite3-dev, libcap2 (for pinned bwrap), SSL certs (zero Python)
#    Note: Bubblewrap is NOT installed from Ubuntu apt (Ubuntu ships an older release); pinned v${BWRAP_VERSION} is copied from bwrap-builder below.
#    libs/cells needs Git >= ${GIT_MIN_VERSION} (see scripts/doctor.sh).
ARG GIT_MIN_VERSION=2.51
RUN set -eux; \
    apt-get update; \
    apt-get install -y --no-install-recommends git; \
    git_ver="$(git --version | awk '{print $3}')"; \
    printf '%s\n%s\n' "${GIT_MIN_VERSION}" "${git_ver}" | sort -V -C; \
    apt-get install -y --no-install-recommends \
      bash \
      ca-certificates \
      "clang${CLANG_APT_VERSION:+=${CLANG_APT_VERSION}}" \
      curl \
      jq \
      libcap2 \
      "libsqlite3-dev${SQLITE3_APT_VERSION:+=${SQLITE3_APT_VERSION}}" \
      make \
      "sqlite3${SQLITE3_APT_VERSION:+=${SQLITE3_APT_VERSION}}" \
      tzdata \
      unzip \
      xz-utils; \
    rm -rf /var/lib/apt/lists/*

# Install pinned Bubblewrap (${BWRAP_VERSION}) built from verified upstream tarball
COPY --from=bwrap-builder /out/usr/local/bin/bwrap /usr/local/bin/bwrap

# 2. Pinned Node.js (${NODE_VERSION}) + Quint (${QUINT_VERSION})
RUN set -eux; \
    arch="${TARGETARCH:-$(dpkg --print-architecture)}"; \
    case "${arch}" in \
      arm64|aarch64) node_arch="arm64"; node_sha=89e1853138db51e8b82d3e98ba9c0d3f2956a28e5e55ea1b7e12d25aae92d5dd ;; \
      amd64|x86_64)  node_arch="x64"; node_sha=5c063e46bab0fbc1c17cc445d7ff129cbdcd0471be6ed83b6ab864f8143bc864 ;; \
      *) echo "Unsupported architecture: ${arch}" >&2; exit 1 ;; \
    esac; \
    url="https://nodejs.org/dist/v${NODE_VERSION}/node-v${NODE_VERSION}-linux-${node_arch}.tar.xz"; \
    curl -fsSL "${url}" -o /tmp/node.tar.xz; \
    echo "${node_sha}  /tmp/node.tar.xz" | sha256sum -c -; \
    if [ -n "${NODE_ARCHIVE_SHA256}" ]; then \
      echo "${NODE_ARCHIVE_SHA256}  /tmp/node.tar.xz" | sha256sum -c -; \
    fi; \
    mkdir -p /opt/selune/node; \
    tar -xJf /tmp/node.tar.xz --strip-components=1 -C /opt/selune/node; \
    rm -f /tmp/node.tar.xz; \
    npm install -g --no-audit --no-fund "@informalsystems/quint@${QUINT_VERSION}"; \
    npm cache clean --force; \
    node --version; \
    quint --version

# 3–4. Use the same verified archives and executable checks as CI.
ENV PATH="/opt/selune/bin:$PATH"
COPY toolchain.lock /opt/selune/toolchain.lock
COPY scripts/install-locked-tools.sh /opt/selune/scripts/install-locked-tools.sh
RUN set -eu; \
    grep -Fx "x = \"$MOONBIT_X_VERSION\"" /opt/selune/toolchain.lock; \
    grep -Fx "x_checksum = \"$MOONBIT_X_SHA256\"" /opt/selune/toolchain.lock; \
    versions="$(bash /opt/selune/scripts/install-locked-tools.sh --versions)"; \
    printf '%s\n' "$versions" | grep -Fx "node=$NODE_VERSION"; \
    printf '%s\n' "$versions" | grep -Fx "quint=$QUINT_VERSION"; \
    bash /opt/selune/scripts/install-locked-tools.sh /opt/selune z3 moonbit

# 5. Non-root runtime user and workspace directory
RUN set -eux; \
    /usr/sbin/useradd -m -u 10001 -s /bin/bash selune; \
    mkdir -p /workspace; \
    chown -R selune:selune /workspace /opt/selune/moon

WORKDIR /workspace
COPY --chown=selune:selune toolchain.lock /workspace/toolchain.lock

USER selune

# Sanity-check Tier 1 sealed toolchain pins, zero-Python boundary, and libsqlite3 headers/link
RUN set -eux; \
    test -f /workspace/toolchain.lock; \
    if command -v python3 >/dev/null 2>&1; then echo "Unexpected python3 in Tier 1 sealed image" >&2; exit 1; fi; \
    moon version --all; \
    z3 --version; \
    git --version; \
    bwrap_ver="$(bwrap --version | awk '{print $NF}')"; \
    test "${bwrap_ver}" = "${BWRAP_VERSION}"; \
    clang --version; \
    sqlite3 --version; \
    printf '#include <sqlite3.h>\nint main(void){return sqlite3_libversion_number()<=0;}\n' \
      | clang -x c - -lsqlite3 -o /tmp/sqlite-probe; \
    /tmp/sqlite-probe; \
    rm -f /tmp/sqlite-probe; \
    node --version; \
    quint --version

CMD ["bash"]

# =============================================================================
# Stage 2 (Optional): Tier 2 Formal Verification Image (`--target tier2`)
# Adds pinned CVC5 1.5.0, Lean 4.36.0 (via elan), and Veil 2.0 workspace.
# =============================================================================
FROM tier1 AS tier2

ARG LEAN_VERSION=4.36.0
ARG VEIL_VERSION=2.0
ARG VEIL_REV=d618dab314bf67d96f78e1ef226e9b2eb45f9080
ARG CVC5_VERSION=1.5.0
ARG CVC5_ARCHIVE_SHA256=""
ARG TARGETARCH

LABEL org.opencontainers.image.title="Selûne Agentic Platform Toolchain (Tier 2 Formal Verification Image)" \
      org.opencontainers.image.description="Reproducible Tier 2 formal verification image extending Tier 1 with Lean 4.36.0, Veil 2.0, and CVC5 1.5.0" \
      selune.tier="2" \
      selune.tier.scope="tier0,tier1,tier2" \
      selune.lean.version="${LEAN_VERSION}" \
      selune.veil.version="${VEIL_VERSION}" \
      selune.veil.rev="${VEIL_REV}" \
      selune.cvc5.version="${CVC5_VERSION}"

USER root

# 6. Add CVC5 to the Tier 1 prefix.
RUN bash /opt/selune/scripts/install-locked-tools.sh /opt/selune cvc5

USER selune

ENV ELAN_HOME=/home/selune/.elan \
    PATH="/home/selune/.elan/bin:/opt/selune/moon/bin:/opt/selune/bin:/opt/selune/node/bin:/usr/local/bin:/usr/bin:/bin"

# 7. Pinned Lean 4 (${LEAN_VERSION}) via elan + Veil 2.0 workspace
#    The tier2 build needs lazy fetch for `quint veil install` (commit 2022964), so the
#    guard is lifted for that one command. In exchange, the Veil checkout it installed
#    must sit at the toolchain.lock pin (veil_rev), or the build fails.
RUN set -eux; \
    curl -fsSL https://raw.githubusercontent.com/leanprover/elan/master/elan-init.sh \
      | sh -s -- -y --default-toolchain "leanprover/lean4:v${LEAN_VERSION}"; \
    lean_ver="$(lean --version | sed -n 's/.*version \([0-9][0-9.]*\).*/\1/p' | head -n 1)"; \
    test "${lean_ver}" = "${LEAN_VERSION}"; \
    env -u GIT_NO_LAZY_FETCH quint veil install; \
    quint veil status; \
    lock_rev="$(sed -n 's/^veil_rev = "\([0-9a-f]*\)"$/\1/p' /workspace/toolchain.lock)"; \
    test -n "${lock_rev}"; \
    test "${lock_rev}" = "${VEIL_REV}"; \
    veil_ws="$(quint veil status | awk '$1 == "ready" { print $2; exit }')"; \
    test -d "${veil_ws}"; \
    veil_found=0; \
    if [ -f "${veil_ws}/lake-manifest.json" ]; then \
      veil_rev="$(jq -r '[.packages[] | select((.name | ascii_downcase) == "veil") | .rev][0] // empty' "${veil_ws}/lake-manifest.json")"; \
      [ "${veil_rev}" = "${lock_rev}" ] || { echo "Veil manifest rev ${veil_rev:-<none>} is not the toolchain.lock pin ${lock_rev}" >&2; exit 1; }; \
      veil_found=1; \
    fi; \
    if [ -d "${veil_ws}/.lake/packages/veil" ]; then \
      veil_rev="$(git -C "${veil_ws}/.lake/packages/veil" rev-parse HEAD)"; \
      [ "${veil_rev}" = "${lock_rev}" ] || { echo "Veil checkout HEAD ${veil_rev} is not the toolchain.lock pin ${lock_rev}" >&2; exit 1; }; \
      veil_found=1; \
    fi; \
    if [ "${veil_found}" = 0 ]; then \
      veil_rev="$(git -C "${veil_ws}" rev-parse HEAD)"; \
      [ "${veil_rev}" = "${lock_rev}" ] || { echo "Veil checkout ${veil_rev} in ${veil_ws} is not the toolchain.lock pin ${lock_rev}" >&2; exit 1; }; \
    fi

CMD ["bash"]

# =============================================================================
# Default Target: Tier 1 Sealed Image (zero Python; opt in to Tier 2 via --target tier2)
# =============================================================================
FROM tier1 AS default
