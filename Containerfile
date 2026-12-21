# opencode-rootless: OpenCode + taller Rust/React en una imagen amd64.
#
# Versiones fijadas (verificadas el 2026-12-21):
#   OpenCode 2.6.6  - última release 2.x de anomalyco/opencode (2026-12-20).
#                     Ojo: la etiqueta `latest` de la imagen oficial
#                     ghcr.io/anomalyco/opencode sigue en la línea 1.x
#                     (1.19.6); por eso aquí la versión va siempre explícita.
#   Rust 1.100.1    - estable actual (2026-11-27).
#   Node 24.24.0    - último 24.x LTS (2026-12-07).
#   pnpm 12.30.1    - último 12.x (2026-12-17).
#
# El workflow diario (.github/workflows/update-opencode.yml) actualiza
# OPENCODE_VERSION cuando sale una release nueva, prueba la imagen y solo
# entonces publica. Rust/Node/pnpm los vigila Renovate (renovate.json):
# parche/menor con CI verde se fusiona solo, mayor espera revisión manual.

ARG OPENCODE_VERSION=2.6.6
ARG RUST_VERSION=1.100.1
ARG NODE_VERSION=24.24.0
ARG PNPM_VERSION=12.30.1

FROM docker.io/library/node:${NODE_VERSION}-bookworm-slim AS node

FROM docker.io/library/rust:${RUST_VERSION}-slim-bookworm

ARG OPENCODE_VERSION
ARG PNPM_VERSION

LABEL org.opencontainers.image.title="opencode-rootless" \
      org.opencontainers.image.description="OpenCode con taller Rust + Node/pnpm (React + Ant Design), pensado para Podman rootless con red de puertas firmadas" \
      org.opencontainers.image.source="https://github.com/atareao/opencode-rootless" \
      org.opencontainers.image.licenses="MIT" \
      org.opencontainers.image.version="${OPENCODE_VERSION}"

# Node 24 (con npm y corepack) desde la imagen oficial, misma base Debian.
COPY --from=node /usr/local/ /usr/local/

# Herramientas del taller. Sin secretos y sin configuración personal:
# todo lo personal entra por volúmenes en tiempo de ejecución.
RUN apt-get update \
 && apt-get install -y --no-install-recommends \
      ca-certificates \
      curl \
      git \
      jq \
      less \
      openssh-client \
      pkg-config \
      libssl-dev \
      build-essential \
      ripgrep \
      sqlite3 \
      procps \
 && rm -rf /var/lib/apt/lists/*

# OpenCode (línea 2.x, paquete @opencode/cli) y pnpm, versiones exactas.
# La autoactualización de OpenCode se desactiva: la versión la manda la
# imagen, no el binario. Actualizar = imagen nueva.
ENV OPENCODE_DISABLE_AUTOUPDATE=true
RUN npm install -g --no-fund --no-audit \
      "@opencode/cli@${OPENCODE_VERSION}" \
      "pnpm@${PNPM_VERSION}" \
 && npm cache clean --force \
 && opencode --version \
 && pnpm --version

# Usuario sin privilegios. En rootless, con UserNS=keep-id, los ficheros
# del workspace montado quedan con el uid del host.
RUN useradd --create-home --uid 1000 --shell /bin/bash dev \
 && mkdir -p /workspace \
 && chown -R dev:dev /workspace /usr/local/cargo /usr/local/rustup

ENV HOME=/home/dev \
    CARGO_HOME=/usr/local/cargo \
    RUSTUP_HOME=/usr/local/rustup \
    PATH=/usr/local/cargo/bin:/usr/local/bin:/usr/bin:/bin \
    # git y cargo usan el proxy del entorno (puertas de red, ver README).
    CARGO_NET_GIT_FETCH_WITH_CLI=true \
    GIT_TERMINAL_PROMPT=0

USER dev
WORKDIR /workspace

ENTRYPOINT ["opencode"]
CMD []
