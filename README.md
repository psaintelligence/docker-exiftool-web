# Docker ExifTool Web

[![Container Build & Publish](https://github.com/psaintelligence/docker-exiftool-web/actions/workflows/docker-publish.yml/badge.svg)](https://github.com/psaintelligence/docker-exiftool-web/actions/workflows/docker-publish.yml)
[![License: Apache-2.0](https://img.shields.io/badge/License-Apache--2.0-blue.svg)](https://github.com/psaintelligence/docker-exiftool-web/blob/main/LICENSE)

Maintained by **[PSA Intelligence](https://github.com/psaintelligence)**.

A Docker container serving a browser-based **File Metadata Extractor** powered by [`6over3/exiftool`](https://github.com/6over3/exiftool/) — a WebAssembly port of ExifTool that runs entirely client-side with no server-side file processing.

## Features

All metadata extraction happens **in the browser** using WebAssembly — there is no Perl runtime, no file upload endpoint, and no persistence layer in this container.

- **Fully client-side** — files never leave the browser; metadata extraction runs locally via WebAssembly.
- **Unprivileged static hosting** — runs as non-root `nginx/nginx-unprivileged` (uid `101`) listening on port `8080`, trivially deployable behind any reverse proxy.
- **Pinned upstream releases & base digests** — multi-stage build pinned to an explicit `6over3/exiftool` release tag and immutable base image digests.

## Quick Start

**GitHub Container Registry (Primary):** `ghcr.io/psaintelligence/exiftool-web:latest`
**Docker Hub (Secondary Mirror):** `psaintelligence/exiftool-web:latest`

| Registry | Package Page | Pull Command |
| --- | --- | --- |
| **GitHub Container Registry (Primary)** | https://github.com/psaintelligence/docker-exiftool-web/pkgs/container/exiftool-web | `docker pull ghcr.io/psaintelligence/exiftool-web:latest` |
| **Docker Hub (Secondary)** | https://hub.docker.com/r/psaintelligence/exiftool-web | `docker pull psaintelligence/exiftool-web:latest` |

```bash
# Run on http://localhost:8080
docker run -d \
  --name exiftool-web \
  -p 8080:8080 \
  --restart unless-stopped \
  ghcr.io/psaintelligence/exiftool-web:latest
```

Open <http://localhost:8080> in your browser.

### Docker Compose

See [`examples/docker-compose.yml`](examples/docker-compose.yml):

```yaml
services:
  exiftool-web:
    image: ghcr.io/psaintelligence/exiftool-web:latest
    ports:
      - "8080:8080"
    restart: unless-stopped
```

```bash
docker compose -f examples/docker-compose.yml up -d
```

## Configuration

| Setting | Default | Description |
| --- | --- | --- |
| Port | `8080` | HTTP listener served by `nginx/nginx-unprivileged` |
| Runtime User | `101` (`nginx`) | Non-root user; no elevated Linux capabilities required |
| Nginx Config | `/etc/nginx/conf.d/default.conf` | Mount a custom config file to override caching or headers |

## Security & Verification

All `v*` release images are scanned with Trivy, signed with keyless Sigstore Cosign (GitHub Actions OIDC), and published with GitHub Artifact Attestations (SLSA provenance and CycloneDX SBOM) on GHCR.

```bash
# Verify GitHub SLSA build provenance (GHCR)
gh attestation verify oci://ghcr.io/psaintelligence/exiftool-web:latest \
  --owner psaintelligence

# Verify GitHub CycloneDX SBOM attestation (GHCR)
gh attestation verify oci://ghcr.io/psaintelligence/exiftool-web:latest \
  --owner psaintelligence \
  --predicate-type https://cyclonedx.org/bom

# Verify Sigstore Cosign keyless signature (GHCR or Docker Hub)
cosign verify ghcr.io/psaintelligence/exiftool-web:latest \
  --certificate-oidc-issuer https://token.actions.githubusercontent.com \
  --certificate-identity-regexp '^https://github\.com/psaintelligence/github-workflows-public/\.github/workflows/container-publish\.yml@'
```

## Building from Source & Local Testing

| Build `ARG` | Default | Description |
| --- | --- | --- |
| `COMMIT_TAG` | `v1.0.9` | Upstream `6over3/exiftool` tag (optionally `<tag>+<commit>`) |
| `SOURCE_REPO` | `https://github.com/6over3/exiftool.git` | Upstream Git repository URL |
| `COMMIT_REF` | `unknown` | OCI `org.opencontainers.image.version` label |
| `COMMIT_HASH` | `unknown` | OCI `org.opencontainers.image.revision` label |
| `BUILD_DATE` | `unknown` | OCI `org.opencontainers.image.created` label |

```bash
make build  # Build local image with Git/date OCI labels
make lint   # Run Hadolint, ShellCheck, compose, and README checks
make test   # Run container smoke tests (./tests/run.sh)
make scan   # Run Trivy vulnerability scan (HIGH,CRITICAL)
make check  # Run lint, test, and scan
```

Or run directly:

```bash
docker build -t ghcr.io/psaintelligence/exiftool-web:local .

# Build against a different upstream tag
docker build --build-arg COMMIT_TAG=v1.0.6 -t exiftool-web:v1.0.6 .

# Run container smoke tests
./tests/run.sh
```

## Credits & License

- **Upstream project** — [`6over3/exiftool`](https://github.com/6over3/exiftool/)
- **Andrew Sampson** ([`@andrewmd5`](https://github.com/andrewmd5)) — [ZeroPerl: Sandboxed Perl with WebAssembly](https://andrews.substack.com/p/zeroperl-sandboxed-perl-with-webassembly)
- **Phil Harvey** — the original [ExifTool](https://exiftool.org/)
- **License** — Apache License 2.0 — see [LICENSE](LICENSE).
