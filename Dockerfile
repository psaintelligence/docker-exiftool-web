# syntax=docker/dockerfile:1

# https://hub.docker.com/r/alpine/git/tags
FROM docker.io/alpine/git:2.56.1@sha256:af4922c521d27bb75cb34e3c88c763134fec1d454a8e1f857a17558f5ea52fb1 AS clone

# https://github.com/6over3/exiftool/tags
# v1.0.5 = 2025-07-24
# v1.0.6 = 2025-11-15
# v1.0.9 = 2025-12-05
ARG COMMIT_TAG="v1.0.9"
ARG SOURCE_REPO="https://github.com/6over3/exiftool.git"

WORKDIR /clone

RUN set -eux && \
    SOURCE_COMMIT_ID="${COMMIT_TAG#*+}" && \
    SOURCE_TAG_BRANCH="${COMMIT_TAG%%+*}" && \
    if [ "${SOURCE_COMMIT_ID}" != "${COMMIT_TAG}" ] && [ -n "${SOURCE_COMMIT_ID}" ]; then \
        git clone --config advice.detachedHead=false --branch "${SOURCE_TAG_BRANCH}" "${SOURCE_REPO}" /clone && \
        git reset --hard "${SOURCE_COMMIT_ID}"; \
    else \
        git clone --config advice.detachedHead=false --depth 1 --branch "${SOURCE_TAG_BRANCH}" "${SOURCE_REPO}" /clone; \
    fi && \
    git log -n 1

# https://hub.docker.com/_/node/tags
FROM docker.io/library/node:26-alpine@sha256:5f34ae846dc28d3666d2929d94301a3cf79ca946c36f467525ee869dfb171e33 AS build

WORKDIR /app

# bun is only used in this builder stage to compile static assets
RUN npm install -g bun@1.5.0

COPY --from=clone /clone/package*.json ./
RUN npm ci

COPY --from=clone /clone/. ./
RUN npm run build

# https://hub.docker.com/r/nginx/nginx-unprivileged/tags
# nginx-unprivileged runs the master process as non-root (uid 101) and listens on 8080.
FROM docker.io/nginx/nginx-unprivileged:1.31-alpine@sha256:49e1d0154e09907c0042c8ac6c48b760c3f1a36d0859bbe29be7738134d794b8 AS production

# nginx-unprivileged ships its web root owned by root, so filesystem
# mutations (rm, COPY) must happen as root (uid 0) before dropping to uid 101.
USER 0

WORKDIR /usr/share/nginx/html
RUN apk upgrade --no-cache && \
    rm -rf /usr/share/nginx/html/*

COPY --from=build /app/public/ ./
COPY nginx.conf /etc/nginx/conf.d/default.conf

USER 101
EXPOSE 8080

# Build metadata for OCI labels (placed late to preserve layer cache)
ARG COMMIT_REF="unknown"
ARG COMMIT_HASH="unknown"
ARG BUILD_DATE="unknown"

LABEL org.opencontainers.image.title="Docker ExifTool Web" \
      org.opencontainers.image.description="WebAssembly ExifTool browser-based file metadata extractor served via unprivileged nginx" \
      org.opencontainers.image.authors="Nicholas de Jong <ndejong@psaintelligence.com>" \
      org.opencontainers.image.vendor="PSA Intelligence" \
      org.opencontainers.image.source="https://github.com/psaintelligence/docker-exiftool-web" \
      org.opencontainers.image.url="https://github.com/psaintelligence/docker-exiftool-web" \
      org.opencontainers.image.documentation="https://github.com/psaintelligence/docker-exiftool-web#readme" \
      org.opencontainers.image.licenses="Apache-2.0" \
      org.opencontainers.image.version="${COMMIT_REF}" \
      org.opencontainers.image.revision="${COMMIT_HASH}" \
      org.opencontainers.image.created="${BUILD_DATE}"

HEALTHCHECK --interval=30s --timeout=5s --start-period=5s --retries=3 \
  CMD ["wget", "-q", "--spider", "http://127.0.0.1:8080/"]

CMD ["nginx", "-g", "daemon off;"]
