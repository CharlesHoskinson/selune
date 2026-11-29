# syntax=docker/dockerfile:1.7
# =============================================================================
# Selûne — Reproducible OCI Containerfile (Architecture M0-3)
#
# Pins all Tier-0 / Tier-1 toolchain versions from `toolchain.lock`:
#   - MoonBit 1.0 RC1 (`1.0.0-rc1+3c0520448`, moon `0.1.20261126`, x `0.5.9`)
#   - Z3 `5.3.3` (SMT backend for `moon prove` + bundled Why3 `1.7.2`)
#   - Git (with `GIT_NO_LAZY_FETCH=1`), Bubblewrap (`bwrap`), SQLite3, Clang
#   - Node.js `26.13.1` + Quint `0.35.0`
#   - Fixed deterministic locale & timezone (`LC_ALL=C`, `TZ=UTC`)
#
# Build & Digest-Pin Usage:
#   1. Resolve an immutable base image digest before sealed/CI builds:
#        skopeo inspect --format '{{.Digest}}' docker://debian:bookworm-slim
#   2. Build reproducibly with pinned digest (Podman or Docker Buildx):
#        podman build -f Containerfile \
#          --build-arg BASE_IMAGE="debian:bookworm-slim@sha256:<DIGEST>" \
#          --build-arg SOURCE_DATE_EPOCH=1764288000 \
#          -t selune-toolchain:1.0.0-rc1 .
#   3. Optional air-gapped checksum verification: supply MOONBIT_ARCHIVE_SHA256,
#      NODE_ARCHIVE_SHA256, and Z3_ARCHIVE_SHA256 build args for your target arch.
#   4. Running Bubblewrap (`bwrap`) inside a container requires user namespaces
#      (e.g. `--security-opt seccomp=unconfined` or nested userns support);
#      in production, prefer running `bwrap` on the host around sealed rootfs.
# =============================================================================

# Override BASE_IMAGE with an immutable `@sha256:<digest>` pin in CI/release builds.
ARG BASE_IMAGE=debian:bookworm-slim

FROM ${BASE_IMAGE}

# Exact toolchain pins matching `toolchain.lock`
ARG SOURCE_DATE_EPOCH=1764288000
ARG MOONBIT_TOOLCHAIN=1.0.0-rc1+3c0520448
ARG MOONBIT_X_VERSION=0.5.9
ARG MOONBIT_X_SHA256=410bc5f928d84944c11a2f9be22070d1785fb65e5b80917ba92b2e67c910ce86
ARG Z3_VERSION=5.3.3
ARG NODE_VERSION=26.13.1
ARG QUINT_VERSION=0.35.0
ARG TARGETARCH

# Optional SHA-256 verification pins for downloaded release tarballs
ARG NODE_ARCHIVE_SHA256=""
ARG Z3_ARCHIVE_SHA256=""
ARG MOONBIT_ARCHIVE_SHA256=""

LABEL org.opencontainers.image.title="Selûne Agentic Platform Toolchain" \
      org.opencontainers.image.description="Reproducible MoonBit 1.0 RC1, Z3, Git, Node, Bubblewrap, and SQLite3 build/verification environment" \
      org.opencontainers.image.licenses="Apache-2.0" \
      selune.moonbit.toolchain="${MOONBIT_TOOLCHAIN}" \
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

# 1. Core OS packages: Git, Bubblewrap, SQLite3, Clang, Python 3, SSL certs
RUN set -eux; \
    apt-get update; \
    apt-get install -y --no-install-recommends \
      bash \
      bubblewrap \
      ca-certificates \
      clang \
      curl \
      git \
      libsqlite3-dev \
      make \
      python3 \
      sqlite3 \
      unzip \
      xz-utils; \
    rm -rf /var/lib/apt/lists/*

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
      arm64|aarch64) z3_arch="arm64-glibc-2.35" ;; \
      amd64|x86_64)  z3_arch="x64-glibc-2.35" ;; \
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
    mkdir -p "${MOON_HOME}"; \
    url="https://cli.moonbitlang.com/binaries/${MOONBIT_TOOLCHAIN}/moonbit-${mb_arch}.tar.gz"; \
    curl -fsSL "${url}" -o /tmp/moonbit.tar.gz; \
    if [ -n "${MOONBIT_ARCHIVE_SHA256}" ]; then \
      echo "${MOONBIT_ARCHIVE_SHA256}  /tmp/moonbit.tar.gz" | sha256sum -c -; \
    fi; \
    tar -xzf /tmp/moonbit.tar.gz -C "${MOON_HOME}"; \
    rm -f /tmp/moonbit.tar.gz; \
    chmod -R a+rX "${MOON_HOME}"; \
    moon version --all

# 5. Non-root runtime user and workspace directory
RUN set -eux; \
    useradd -m -u 10001 -s /bin/bash selune; \
    mkdir -p /workspace; \
    chown -R selune:selune /workspace /opt/selune

WORKDIR /workspace
COPY --chown=selune:selune toolchain.lock /workspace/toolchain.lock

USER selune

# Sanity-check pinned toolchain presence at image build time
RUN set -eux; \
    test -f /workspace/toolchain.lock; \
    moon version; \
    z3 --version; \
    git --version; \
    bwrap --version; \
    sqlite3 --version; \
    node --version; \
    quint --version

CMD ["bash"]
