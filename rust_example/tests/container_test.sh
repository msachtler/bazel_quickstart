#!/usr/bin/env bash
# Test that a container image starts and responds to HTTP requests.
# Usage: container_test.sh <oci_load_script> <image_tag> <platform>
set -euo pipefail
set -x

OCI_LOAD_SCRIPT="$1"
IMAGE_TAG="$2"
PLATFORM="$3"
CONTAINER="test-demo-server-$$"

cleanup() { docker rm -f "$CONTAINER" 2>/dev/null || true; }
trap cleanup EXIT

echo "Loading image using oci_load script: $OCI_LOAD_SCRIPT"
"$OCI_LOAD_SCRIPT"

echo "Starting container ($PLATFORM)..."
docker run -d --name "$CONTAINER" --platform "$PLATFORM" -e RUST_LOG=debug -e ADDRESS=0.0.0.0:8080 -p 0:8080 "$IMAGE_TAG"
#docker run --name "$CONTAINER" --platform "$PLATFORM" -e RUST_LOG=debug -e ADDRESS=0.0.0.0:8080 -p 0:8080 "$IMAGE_TAG"


PORT=$(docker port "$CONTAINER" 8080 | cut -d: -f2)
echo "Container running on port $PORT"

echo "Waiting for server..."
for i in {1..15}; do
    if RESPONSE=$(curl -sf "http://localhost:$PORT/" 2>/dev/null); then
        echo "Response: $RESPONSE"
        if echo "$RESPONSE" | grep -q '"name"'; then
            echo "✓ Test passed!"
            exit 0
        fi
    fi
    sleep 1
done

echo "✗ Test failed - server did not respond"
docker logs "$CONTAINER"
exit 1
