#!/bin/bash
# Convenience script to build, load, and run cross-compiled containers

set -euo pipefail

# Colors for output
RED='\033[0;31m'
GREEN='\033[0;32m'
YELLOW='\033[1;33m'
BLUE='\033[0;34m'
NC='\033[0m' # No Color

# Default values
PLATFORM=""
LIBC=""
ACTION="run"
PORT="8080"

# Usage function
usage() {
    cat << EOF
Usage: $0 [OPTIONS]

Build, load, and run cross-compiled Rust containers.

OPTIONS:
    -p, --platform PLATFORM    Platform to build for (x86_64 or aarch64)
    -l, --libc LIBC           Libc variant (glibc or musl)
    -a, --action ACTION       Action to perform (build, load, run, test) [default: run]
    --port PORT               Port to expose when running [default: 8080]
    -h, --help               Show this help message

EXAMPLES:
    # Build and run x86_64 with glibc
    $0 -p x86_64 -l glibc

    # Build and load aarch64 with musl (without running)
    $0 -p aarch64 -l musl -a load

    # Run tests for x86_64 musl
    $0 -p x86_64 -l musl -a test

    # Build all containers
    $0 -a build

EOF
    exit 0
}

# Parse arguments
while [[ $# -gt 0 ]]; do
    case $1 in
        -p|--platform)
            PLATFORM="$2"
            shift 2
            ;;
        -l|--libc)
            LIBC="$2"
            shift 2
            ;;
        -a|--action)
            ACTION="$2"
            shift 2
            ;;
        --port)
            PORT="$2"
            shift 2
            ;;
        -h|--help)
            usage
            ;;
        *)
            echo -e "${RED}Unknown option: $1${NC}"
            usage
            ;;
    esac
done

# Build all containers if no specific platform is specified
if [[ "$ACTION" == "build" ]] && [[ -z "$PLATFORM" ]]; then
    echo -e "${BLUE}Building all container images...${NC}"
    bazel build //rust_example/containers:build_all
    echo -e "${GREEN}✓ All containers built successfully${NC}"
    exit 0
fi

# Validate inputs for other actions
if [[ -z "$PLATFORM" ]] || [[ -z "$LIBC" ]]; then
    echo -e "${RED}Error: Platform and libc must be specified${NC}"
    usage
fi

# Validate platform
if [[ "$PLATFORM" != "x86_64" ]] && [[ "$PLATFORM" != "aarch64" ]]; then
    echo -e "${RED}Error: Invalid platform. Must be x86_64 or aarch64${NC}"
    exit 1
fi

# Validate libc
if [[ "$LIBC" != "glibc" ]] && [[ "$LIBC" != "musl" ]]; then
    echo -e "${RED}Error: Invalid libc. Must be glibc or musl${NC}"
    exit 1
fi

# Construct target names
BAZEL_TARGET="//rust_example/containers:tarball_linux_${PLATFORM}"
if [[ "$LIBC" == "musl" ]]; then
    BAZEL_TARGET="${BAZEL_TARGET}_musl"
    IMAGE_TAG="demo-server:linux-${PLATFORM}-musl"
else
    IMAGE_TAG="demo-server:linux-${PLATFORM}-glibc"
fi

# Map to Docker platform
if [[ "$PLATFORM" == "x86_64" ]]; then
    DOCKER_PLATFORM="linux/amd64"
else
    DOCKER_PLATFORM="linux/arm64"
fi

# Execute action
case "$ACTION" in
    build)
        echo -e "${BLUE}Building container for ${PLATFORM} with ${LIBC}...${NC}"
        bazel build "$BAZEL_TARGET"
        echo -e "${GREEN}✓ Container built successfully${NC}"
        ;;
    
    load)
        echo -e "${BLUE}Building and loading container for ${PLATFORM} with ${LIBC}...${NC}"
        TARBALL=$(bazel build "$BAZEL_TARGET" --color=yes 2>&1 | grep "Target" | awk '{print $2}' | sed 's/:/\//')
        TARBALL_PATH="bazel-bin/${TARBALL}.tar"
        
        echo -e "${YELLOW}Loading image into Docker...${NC}"
        docker load < "$TARBALL_PATH"
        echo -e "${GREEN}✓ Image loaded: ${IMAGE_TAG}${NC}"
        ;;
    
    run)
        echo -e "${BLUE}Building and running container for ${PLATFORM} with ${LIBC}...${NC}"
        
        # Build and load the container
        echo -e "${YELLOW}Building and loading image into Docker...${NC}"
        bazel run "$BAZEL_TARGET"
        
        # Stop any existing container with the same name
        CONTAINER_NAME="demo-server-${PLATFORM}-${LIBC}"
        docker stop "$CONTAINER_NAME" 2>/dev/null || true
        docker rm "$CONTAINER_NAME" 2>/dev/null || true
        
        # Run the container
        echo -e "${YELLOW}Starting container on port ${PORT}...${NC}"
        docker run -d \
            --name "$CONTAINER_NAME" \
            --platform "$DOCKER_PLATFORM" \
            -p "${PORT}:8080" \
            "$IMAGE_TAG"
        
        echo -e "${GREEN}✓ Container running: ${CONTAINER_NAME}${NC}"
        echo -e "${BLUE}Test with:${NC}"
        echo "  curl http://localhost:${PORT}/"
        echo "  curl http://localhost:${PORT}/yourname"
        echo ""
        echo -e "${YELLOW}Stop with:${NC}"
        echo "  docker stop ${CONTAINER_NAME}"
        ;;
    
    test)
        echo -e "${BLUE}Running tests for ${PLATFORM} with ${LIBC}...${NC}"
        TEST_TARGET="//rust_example/tests:test_linux_${PLATFORM}"
        if [[ "$LIBC" == "musl" ]]; then
            TEST_TARGET="${TEST_TARGET}_musl"
        fi
        bazel test "$TEST_TARGET" --test_output=all
        ;;
    
    *)
        echo -e "${RED}Error: Invalid action. Must be build, load, run, or test${NC}"
        exit 1
        ;;
esac
