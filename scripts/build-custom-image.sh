#!/usr/bin/env bash
#
# Build a Frappe image with the applications declared in apps.json.
#
# Usage:
#   cp apps.json.example apps.json
#   # Edit apps.json, then:
#   bash scripts/build-custom-image.sh
#
set -Eeuo pipefail

ROOT_DIR="$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")/.." && pwd)"
cd "$ROOT_DIR"

IMAGE_NAME="${IMAGE_NAME:-codequity/erpnext}"
IMAGE_TAG="${IMAGE_TAG:-16}"
FRAPPE_BRANCH="${FRAPPE_BRANCH:-version-16}"
DOCKERFILE="${DOCKERFILE:-images/layered/Containerfile}"
APPS_FILE="${APPS_FILE:-apps.json}"
OUTPUT="${OUTPUT:-load}" # load or push
FORCE_REFRESH="${FORCE_REFRESH:-false}"

if [[ ! -f "$APPS_FILE" ]]; then
  echo "Error: apps file '$APPS_FILE' not found." >&2
  echo "Create it from apps.json.example and add your app repositories." >&2
  exit 1
fi

if [[ "$OUTPUT" != "load" && "$OUTPUT" != "push" ]]; then
  echo "Error: OUTPUT must be either 'load' or 'push' (got '$OUTPUT')." >&2
  exit 1
fi

if [[ ! -f "$DOCKERFILE" ]]; then
  echo "Error: Containerfile '$DOCKERFILE' not found." >&2
  exit 1
fi

if ! command -v docker >/dev/null 2>&1; then
  echo "Error: Docker CLI is not installed or not on PATH." >&2
  exit 1
fi

if ! docker buildx version >/dev/null 2>&1; then
  echo "Error: Docker Buildx is required. Install/enable the Buildx plugin." >&2
  exit 1
fi

if [[ "$FORCE_REFRESH" == "true" ]]; then
  CACHE_BUST="$(date +%s)-$$"
elif [[ -n "${CACHE_BUST:-}" ]]; then
  CACHE_BUST="$CACHE_BUST"
elif command -v sha256sum >/dev/null 2>&1; then
  CACHE_BUST="$(sha256sum "$APPS_FILE" | awk '{print $1}')"
elif command -v shasum >/dev/null 2>&1; then
  CACHE_BUST="$(shasum -a 256 "$APPS_FILE" | awk '{print $1}')"
else
  echo "Error: sha256sum or shasum is required to calculate the app-definition cache key." >&2
  exit 1
fi

BUILD_ARGS=(
  buildx build
  --file "$DOCKERFILE"
  --build-arg "FRAPPE_BRANCH=$FRAPPE_BRANCH"
  --build-arg "CACHE_BUST=$CACHE_BUST"
  --secret "id=apps_json,src=$APPS_FILE"
  --tag "$IMAGE_NAME:$IMAGE_TAG"
)

if [[ "$OUTPUT" == "push" ]]; then
  BUILD_ARGS+=(--push)
else
  BUILD_ARGS+=(--load)
fi

if [[ -n "${PLATFORM:-}" ]]; then
  BUILD_ARGS+=(--platform "$PLATFORM")
fi

echo "Building $IMAGE_NAME:$IMAGE_TAG"
echo "Frappe branch: $FRAPPE_BRANCH"
echo "Apps definition: $APPS_FILE"
echo "Containerfile: $DOCKERFILE"
echo "Output: $OUTPUT"

docker "${BUILD_ARGS[@]}" .

echo "Successfully built $IMAGE_NAME:$IMAGE_TAG"
