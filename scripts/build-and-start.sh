#!/usr/bin/env bash
# Build the official layered Frappe image and start the PWD Compose stack.
set -Eeuo pipefail

SCRIPT_DIR="$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")" && pwd)"
ROOT_DIR="$(cd -- "$SCRIPT_DIR/.." && pwd)"
cd "$ROOT_DIR"

IMAGE_NAME="${IMAGE_NAME:-codequity/erpnext}"
IMAGE_TAG="${IMAGE_TAG:-16}"
FRAPPE_BRANCH="${FRAPPE_BRANCH:-version-16}"
APPS_FILE="${APPS_FILE:-apps.json}"
COMPOSE_FILE="${COMPOSE_FILE:-pwd.yml}"
IMAGE="$IMAGE_NAME:$IMAGE_TAG"

for command in docker; do
  command -v "$command" >/dev/null 2>&1 || { echo "Docker CLI is required." >&2; exit 1; }
done
[[ -s "$APPS_FILE" ]] || {
  echo "Missing $APPS_FILE. Run: cp apps.json.example apps.json" >&2
  exit 1
}
[[ -f "$COMPOSE_FILE" ]] || { echo "Compose file not found: $COMPOSE_FILE" >&2; exit 1; }

# Start Docker Desktop or the Linux Docker service when possible.
if ! docker info >/dev/null 2>&1; then
  if [[ "$(uname -s)" == "Darwin" ]] && command -v open >/dev/null 2>&1; then
    echo "Starting Docker Desktop..."
    open -a Docker || true
  elif command -v systemctl >/dev/null 2>&1; then
    echo "Starting Docker service..."
    if [[ "$EUID" -eq 0 ]]; then
      systemctl start docker || true
    elif command -v sudo >/dev/null 2>&1; then
      sudo systemctl start docker || true
    fi
  fi
fi

echo "Waiting for Docker daemon..."
for _ in $(seq 1 60); do
  if docker info >/dev/null 2>&1; then
    break
  fi
  sleep 2
done
docker info >/dev/null 2>&1 || {
  echo "Docker daemon is not running. Start Docker Desktop or the Docker service, then retry." >&2
  exit 1
}

docker buildx version >/dev/null 2>&1 || {
  echo "Docker Buildx is required." >&2
  exit 1
}

if command -v sha256sum >/dev/null 2>&1; then
  CACHE_BUST="$(sha256sum "$APPS_FILE" | awk '{print $1}')"
else
  CACHE_BUST="$(shasum -a 256 "$APPS_FILE" | awk '{print $1}')"
fi

echo "Building $IMAGE with the official layered Containerfile..."
docker buildx build \
  --build-arg="FRAPPE_PATH=https://github.com/frappe/frappe" \
  --build-arg="FRAPPE_BRANCH=$FRAPPE_BRANCH" \
  --build-arg="CACHE_BUST=$CACHE_BUST" \
  --build-arg="UV_HTTP_TIMEOUT=${UV_HTTP_TIMEOUT:-300}" \
  --build-arg="UV_HTTP_RETRIES=${UV_HTTP_RETRIES:-10}" \
  --build-arg="UV_CONCURRENT_DOWNLOADS=${UV_CONCURRENT_DOWNLOADS:-4}" \
  --secret="id=apps_json,src=$APPS_FILE" \
  --tag="$IMAGE" \
  --file=images/layered/Containerfile \
  --load .

echo "Starting Frappe services..."
export CUSTOM_IMAGE="$IMAGE"
docker compose -f "$COMPOSE_FILE" up -d

echo "ERPNext is starting. Open http://localhost:8080"
