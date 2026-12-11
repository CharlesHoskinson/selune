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
#     built on top of `tier1`, adding Lean `4.35.0` (via `elan`), `cvc5 1.4.2`,
#     and the Veil `2.0` workspace (`quint veil install`).
#   - macOS: `scripts/macos/Containerfile` layers a systemd user session on
#     `tier2` for Apple `container` (see `docs/MACOS.md`).
#
# Pinned toolchain versions from `toolchain.lock`:
#   - MoonBit 1.0 RC1 (`1.0.0-rc1+3c0520448`, moon `0.1.20261126`, x `0.5.9`)
#   - Bubblewrap `0.13.1` (built from official `containers/bubblewrap` v0.13.1
#     release tarball with SHA-256 verification; verified via `bwrap --version`)
#   - Node.js `26.13.1` + Quint `0.35.0`
#   - Z3 `5.3.3` (SMT backend for `moon prove` + bundled Why3 `1.7.2`)
#   - Git (with `GIT_NO_LAZY_FETCH=1`), Clang (`clang`), SQLite3 (`sqlite3` +
#     `libsqlite3-dev`; optional `CLANG_APT_VERSION` / `SQLITE3_APT_VERSION`
#     build args for exact Debian package pinning)
#   - Tier 2 (`--target tier2`): Lean `4.35.0`, Veil `2.0` (`57447722...`), CVC5 `1.4.2`
#   - Fixed deterministic locale & timezone (`LC_ALL=C`, `TZ=UTC`)
#
# Build & Digest-Pin Usage:
#   1. Resolve an immutable base image digest before sealed/CI builds:
#        skopeo inspect --format '{{.Digest}}' docker://debian:trixie-slim
#   2. Build the default Tier 1 sealed image (Podman or Docker Buildx):
#        podman build -f Containerfile \
#          --build-arg BASE_IMAGE="debian:trixie-slim@sha256:<DIGEST>" \
#          --build-arg SOURCE_DATE_EPOCH=1764288000 \
#          -t selune-toolchain:tier1-1.0.0-rc1 .
#   3. Build the optional Tier 2 formal verification image:
#        podman build -f Containerfile --target tier2 \
#          --build-arg BASE_IMAGE="debian:trixie-slim@sha256:<DIGEST>" \
#          --build-arg SOURCE_DATE_EPOCH=1764288000 \
#          -t selune-toolchain:tier2-1.0.0-rc1 .
#   4. Optional air-gapped checksum verification: supply MOONBIT_ARCHIVE_SHA256,
#      MOONBIT_CORE_ARCHIVE_SHA256, NODE_ARCHIVE_SHA256, Z3_ARCHIVE_SHA256,
#      BWRAP_ARCHIVE_SHA256, and CVC5_ARCHIVE_SHA256 build args for your arch.
#   5. Running Bubblewrap (`bwrap`) inside a container requires user namespaces
#      (e.g. `--security-opt seccomp=unconfined` or nested userns support);
#      in production, prefer running `bwrap` on the host around sealed rootfs.
# =============================================================================

# Override BASE_IMAGE with an immutable `@sha256:<digest>` pin in CI/release builds.
# Debian 13 (trixie): its backports carry Git >= 2.51, which libs/cells needs (bookworm has 2.39).
ARG BASE_IMAGE=debian:trixie-slim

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
ARG MOONBIT_TOOLCHAIN=1.0.0-rc1+3c0520448
ARG MOONBIT_X_VERSION=0.5.9
ARG MOONBIT_X_SHA256=410bc5f928d84944c11a2f9be22070d1785fb65e5b80917ba92b2e67c910ce86
ARG BWRAP_VERSION=0.13.1
ARG CLANG_LOCK_VERSION=23.1.3
ARG SQLITE3_LOCK_VERSION=3.54.0
ARG Z3_VERSION=5.3.3
ARG NODE_VERSION=26.13.1
ARG QUINT_VERSION=0.35.0
ARG TARGETARCH

# Optional Debian apt package version pins for hermetic CI snapshots
ARG CLANG_APT_VERSION=""
ARG SQLITE3_APT_VERSION=""

# Optional SHA-256 verification pins for downloaded release tarballs
ARG NODE_ARCHIVE_SHA256=""
ARG Z3_ARCHIVE_SHA256=""
ARG MOONBIT_ARCHIVE_SHA256=""
ARG MOONBIT_CORE_ARCHIVE_SHA256=""

LABEL org.opencontainers.image.title="Selûne Agentic Platform Toolchain (Tier 1 Sealed Image)" \
      org.opencontainers.image.description="Reproducible Tier 1 sealed MoonBit 1.0 RC1, Bubblewrap 0.13.1, Clang, SQLite3, Z3, Git, Node, and Quint image (zero Python; optional Tier 2 Lean/Veil/CVC5 via --target tier2)" \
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
#    Note: Bubblewrap is NOT installed from Debian apt (Debian ships an older release); pinned v${BWRAP_VERSION} is copied from bwrap-builder below.
#    Git comes from the release's backports: libs/cells needs Git >= ${GIT_MIN_VERSION} (see scripts/doctor.sh).
ARG GIT_MIN_VERSION=2.51
RUN set -eux; \
    . /etc/os-release; \
    echo "deb http://deb.debian.org/debian ${VERSION_CODENAME}-backports main" \
      > /etc/apt/sources.list.d/backports.list; \
    apt-get update; \
    apt-get install -y --no-install-recommends -t "${VERSION_CODENAME}-backports" git; \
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
      unzip \
      xz-utils; \
    rm -rf /var/lib/apt/lists/*

# Install pinned Bubblewrap (${BWRAP_VERSION}) built from verified upstream tarball
COPY --from=bwrap-builder /out/usr/local/bin/bwrap /usr/local/bin/bwrap

# 2. Pinned Node.js (${NODE_VERSION}) + Quint (${QUINT_VERSION})
RUN set -eux; \
    arch="${TARGETARCH:-$(dpkg --print-architecture)}"; \
    case "${arch}" in \
      arm64|aarch64) node_arch="arm64" ;; \
      amd64|x86_64)  node_arch="x64" ;; \
      *) echo "Unsupported architecture: ${arch}" >&2; exit 1 ;; \
    esac; \
    url="https://nodejs.org/dist/v${NODE_VERSION}/node-v${NODE_VERSION}-linux-${node_arch}.tar.xz"; \
    curl -fsSL "${url}" -o /tmp/node.tar.xz; \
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

# 3. Pinned Z3 (${Z3_VERSION}) SMT solver for `moon prove`
RUN set -eux; \
    arch="${TARGETARCH:-$(dpkg --print-architecture)}"; \
    case "${arch}" in \
      arm64|aarch64) z3_arch="arm64-glibc-2.38" ;; \
      amd64|x86_64)  z3_arch="x64-glibc-2.39" ;; \
      *) echo "Unsupported architecture: ${arch}" >&2; exit 1 ;; \
    esac; \
    z3_name="z3-${Z3_VERSION}-${z3_arch}"; \
    url="https://github.com/Z3Prover/z3/releases/download/z3-${Z3_VERSION}/${z3_name}.zip"; \
    curl -fsSL "${url}" -o /tmp/z3.zip; \
    if [ -n "${Z3_ARCHIVE_SHA256}" ]; then \
      echo "${Z3_ARCHIVE_SHA256}  /tmp/z3.zip" | sha256sum -c -; \
    fi; \
    unzip -q /tmp/z3.zip -d /tmp/z3-unpack; \
    install -m 0755 "/tmp/z3-unpack/${z3_name}/bin/z3" /usr/local/bin/z3; \
    rm -rf /tmp/z3.zip /tmp/z3-unpack; \
    z3 --version

# 4. Pinned MoonBit 1.0 RC1 (${MOONBIT_TOOLCHAIN})
RUN set -eux; \
    arch="${TARGETARCH:-$(dpkg --print-architecture)}"; \
    case "${arch}" in \
      arm64|aarch64) mb_arch="linux-aarch64" ;; \
      amd64|x86_64)  mb_arch="linux-x86_64" ;; \
      *) echo "Unsupported architecture: ${arch}" >&2; exit 1 ;; \
    esac; \
    mb_ver_url="$(printf '%s' "${MOONBIT_TOOLCHAIN}" | sed 's/+/%2B/g')"; \
    mkdir -p "${MOON_HOME}/lib"; \
    url="https://cli.moonbitlang.com/binaries/${mb_ver_url}/moonbit-${mb_arch}.tar.gz"; \
    core_url="https://cli.moonbitlang.com/cores/core-${mb_ver_url}.tar.gz"; \
    curl -fsSL "${url}" -o /tmp/moonbit.tar.gz; \
    if [ -n "${MOONBIT_ARCHIVE_SHA256}" ]; then \
      echo "${MOONBIT_ARCHIVE_SHA256}  /tmp/moonbit.tar.gz" | sha256sum -c -; \
    fi; \
    tar -xzf /tmp/moonbit.tar.gz -C "${MOON_HOME}"; \
    rm -f /tmp/moonbit.tar.gz; \
    ln -sfn moon "${MOON_HOME}/bin/moonx"; \
    find "${MOON_HOME}/bin" -type f -exec chmod 0755 {} +; \
    curl -fsSL "${core_url}" -o /tmp/moonbit-core.tar.gz; \
    if [ -n "${MOONBIT_CORE_ARCHIVE_SHA256}" ]; then \
      echo "${MOONBIT_CORE_ARCHIVE_SHA256}  /tmp/moonbit-core.tar.gz" | sha256sum -c -; \
    fi; \
    rm -rf "${MOON_HOME:?}/lib/core"; \
    tar -xzf /tmp/moonbit-core.tar.gz -C "${MOON_HOME}/lib"; \
    rm -f /tmp/moonbit-core.tar.gz; \
    PATH="${MOON_HOME}/bin:${PATH}" "${MOON_HOME}/bin/moon" -C "${MOON_HOME}/lib/core" bundle --warn-list -a --all; \
    PATH="${MOON_HOME}/bin:${PATH}" "${MOON_HOME}/bin/moon" -C "${MOON_HOME}/lib/core" bundle --warn-list -a --target wasm-gc --quiet; \
    chmod -R a+rX "${MOON_HOME}"; \
    "${MOON_HOME}/bin/moon" version --all; \
    "${MOON_HOME}/bin/moonc" -v

# 5. Non-root runtime user and workspace directory
RUN set -eux; \
    /usr/sbin/useradd -m -u 10001 -s /bin/bash selune; \
    mkdir -p /workspace; \
    chown -R selune:selune /workspace /opt/selune

WORKDIR /workspace
COPY --chown=selune:selune toolchain.lock /workspace/toolchain.lock

USER selune

# Sanity-check Tier 1 sealed toolchain pins, zero-Python boundary, and libsqlite3 headers/link
RUN set -eux; \
    test -f /workspace/toolchain.lock; \
    if command -v python3 >/dev/null 2>&1; then echo "Unexpected python3 in Tier 1 sealed image" >&2; exit 1; fi; \
    moon version; \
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
# Adds pinned CVC5 1.4.2, Lean 4.35.0 (via elan), and Veil 2.0 workspace.
# =============================================================================
FROM tier1 AS tier2

ARG LEAN_VERSION=4.35.0
ARG VEIL_VERSION=2.0
ARG VEIL_REV=57447722e7f25f06c75cff8735d10d41697afc14
ARG CVC5_VERSION=1.4.2
ARG CVC5_ARCHIVE_SHA256=""
ARG TARGETARCH

LABEL org.opencontainers.image.title="Selûne Agentic Platform Toolchain (Tier 2 Formal Verification Image)" \
      org.opencontainers.image.description="Reproducible Tier 2 formal verification image extending Tier 1 with Lean 4.35.0, Veil 2.0, and CVC5 1.4.2" \
      selune.tier="2" \
      selune.tier.scope="tier0,tier1,tier2" \
      selune.lean.version="${LEAN_VERSION}" \
      selune.veil.version="${VEIL_VERSION}" \
      selune.veil.rev="${VEIL_REV}" \
      selune.cvc5.version="${CVC5_VERSION}"

USER root

# 6. Pinned CVC5 (${CVC5_VERSION}) SMT solver
RUN set -eux; \
    arch="${TARGETARCH:-$(dpkg --print-architecture)}"; \
    case "${arch}" in \
      arm64|aarch64) cvc5_arch="arm64" ;; \
      amd64|x86_64)  cvc5_arch="x86_64" ;; \
      *) echo "Unsupported architecture: ${arch}" >&2; exit 1 ;; \
    esac; \
    cvc5_name="cvc5-Linux-${cvc5_arch}-static"; \
    url="https://github.com/cvc5/cvc5/releases/download/cvc5-${CVC5_VERSION}/${cvc5_name}.zip"; \
    curl -fsSL "${url}" -o /tmp/cvc5.zip; \
    if [ -n "${CVC5_ARCHIVE_SHA256}" ]; then \
      echo "${CVC5_ARCHIVE_SHA256}  /tmp/cvc5.zip" | sha256sum -c -; \
    fi; \
    unzip -q /tmp/cvc5.zip -d /tmp/cvc5-unpack; \
    install -m 0755 "/tmp/cvc5-unpack/${cvc5_name}/bin/cvc5" /usr/local/bin/cvc5; \
    rm -rf /tmp/cvc5.zip /tmp/cvc5-unpack; \
    cvc5 --version

USER selune

ENV ELAN_HOME=/home/selune/.elan \
    PATH="/home/selune/.elan/bin:/opt/selune/moon/bin:/opt/selune/node/bin:/usr/local/bin:/usr/bin:/bin"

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
