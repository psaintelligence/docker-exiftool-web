#!/usr/bin/env bash

set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
REPO_ROOT="$(cd "${SCRIPT_DIR}/.." && pwd)"

if [[ -n "${TEST_IMAGE:-}" ]]; then
  IMAGE="${TEST_IMAGE}"
  BUILD=false
else
  IMAGE="${IMAGE:-exiftool-web:test}"
  BUILD=true
fi

for arg in "$@"; do
  case "${arg}" in
    --no-build)
      BUILD=false
      ;;
    -h|--help)
      printf 'Usage: %s [--no-build]\n' "$0"
      printf '  TEST_IMAGE=<tag>  Pre-built Docker image tag to test (implies --no-build)\n'
      printf '  IMAGE=<tag>       Docker image tag to build/test (default: exiftool-web:test)\n'
      exit 0
      ;;
    *)
      printf 'Unknown argument: %s\n' "${arg}" >&2
      exit 2
      ;;
  esac
done

PASSED=0
FAILED=0
CID=""

cleanup() {
  if [[ -n "${CID}" ]]; then
    docker rm -f "${CID}" >/dev/null 2>&1 || true
  fi
}
trap cleanup EXIT

pass() {
  PASSED=$((PASSED + 1))
  printf '  PASS: %s\n' "$1"
}

fail() {
  FAILED=$((FAILED + 1))
  printf '  FAIL: %s\n' "$1" >&2
  if [[ -n "${2:-}" ]]; then
    printf '        %s\n' "$2" >&2
  fi
}

assert_eq() {
  local name="$1" actual="$2" expected="$3"
  if [[ "${actual}" == "${expected}" ]]; then
    pass "${name}"
  else
    fail "${name}" "expected=$(printf '%q' "${expected}") actual=$(printf '%q' "${actual}")"
  fi
}

assert_contains() {
  local name="$1" haystack="$2" needle="$3"
  if [[ "${haystack}" == *"${needle}"* ]]; then
    pass "${name}"
  else
    fail "${name}" "expected output to contain $(printf '%q' "${needle}")"
  fi
}

if [[ "${BUILD}" == "true" ]]; then
  printf 'Building test image %s...\n' "${IMAGE}"
  commit_hash="$(git -C "${REPO_ROOT}" rev-parse --short HEAD 2>/dev/null || echo 'unknown')"
  build_date="$(date -u +%Y-%m-%dT%H:%M:%SZ)"
  docker build \
    --build-arg COMMIT_REF=test \
    --build-arg COMMIT_HASH="${commit_hash}" \
    --build-arg BUILD_DATE="${build_date}" \
    -t "${IMAGE}" \
    "${REPO_ROOT}"
fi

printf 'Running container tests against %s...\n' "${IMAGE}"

# 1. OCI labels
assert_eq "OCI label title" \
  "$(docker inspect --format '{{index .Config.Labels "org.opencontainers.image.title"}}' "${IMAGE}")" \
  "Docker ExifTool Web"
assert_eq "OCI label vendor" \
  "$(docker inspect --format '{{index .Config.Labels "org.opencontainers.image.vendor"}}' "${IMAGE}")" \
  "PSA Intelligence"
assert_eq "OCI label licenses" \
  "$(docker inspect --format '{{index .Config.Labels "org.opencontainers.image.licenses"}}' "${IMAGE}")" \
  "Apache-2.0"
assert_eq "OCI label source" \
  "$(docker inspect --format '{{index .Config.Labels "org.opencontainers.image.source"}}' "${IMAGE}")" \
  "https://github.com/psaintelligence/docker-exiftool-web"

# 2. Non-root runtime user
uid="$(docker run --rm --entrypoint id "${IMAGE}" -u)"
assert_eq "container runs as non-root uid 101" "${uid}" "101"

# 3. HTTP 200 on port 8080
CID="$(docker run -d -p 127.0.0.1:0:8080 "${IMAGE}")"
host_port="$(docker port "${CID}" 8080/tcp | head -n1 | awk -F: '{print $NF}')"

status=""
body=""
for _ in $(seq 1 20); do
  if body="$(curl -fsS --max-time 2 "http://127.0.0.1:${host_port}/" 2>/dev/null)"; then
    status="$(curl -s -o /dev/null -w '%{http_code}' --max-time 2 "http://127.0.0.1:${host_port}/")"
    break
  fi
  sleep 0.25
done

assert_eq "HTTP GET / returns 200" "${status}" "200"
assert_contains "HTTP response serves HTML" "${body,,}" "<html"

# 4. HEALTHCHECK metadata is present
hc="$(docker inspect --format '{{if .Config.Healthcheck}}{{.Config.Healthcheck.Test}}{{else}}none{{end}}' "${IMAGE}")"
if [[ "${hc}" != "none" ]]; then
  pass "HEALTHCHECK is configured"
else
  fail "HEALTHCHECK is configured" "expected Healthcheck to be set"
fi

# 5. WASM asset served with application/wasm content-type and gzip encoding
wasm_path="$(docker exec "${CID}" sh -c 'cd /usr/share/nginx/html && find . -type f -name "*.wasm" | head -n1' | sed 's|^\./||')"
if [[ -n "${wasm_path}" ]]; then
  wasm_hdrs="$(curl -fsSI -H 'Accept-Encoding: gzip' --max-time 2 "http://127.0.0.1:${host_port}/${wasm_path}" | tr -d '\r')"
  wasm_status="$(printf '%s\n' "${wasm_hdrs}" | awk 'NR==1 {print $2}')"
  wasm_ctype="$(printf '%s\n' "${wasm_hdrs}" | awk 'tolower($1)=="content-type:" {print tolower($2)}' | tr -d ';')"
  wasm_enc="$(printf '%s\n' "${wasm_hdrs}" | awk 'tolower($1)=="content-encoding:" {print tolower($2)}')"
  assert_eq "WASM asset /${wasm_path} returns 200" "${wasm_status}" "200"
  assert_eq "WASM asset has content-type application/wasm" "${wasm_ctype}" "application/wasm"
  assert_eq "WASM asset served with gzip encoding" "${wasm_enc}" "gzip"
else
  fail "locate .wasm asset in /usr/share/nginx/html" "no .wasm files found"
fi

printf '\nContainer tests: %d passed, %d failed\n' "${PASSED}" "${FAILED}"
[[ "${FAILED}" -eq 0 ]]
