# Cross-Platform Container Testing

This directory contains the infrastructure for building and testing cross-compiled Rust binaries in containers.

## Overview

The setup supports building containers for the following platform/libc combinations:
- **x86_64 with glibc** - Standard Linux x86_64 binaries
- **x86_64 with musl** - Static Linux x86_64 binaries
- **aarch64 with glibc** - Standard Linux ARM64 binaries  
- **aarch64 with musl** - Static Linux ARM64 binaries

All containers use Google's distroless base images:
- `gcr.io/distroless/cc-debian12` for glibc variants
- `gcr.io/distroless/static` for musl variants (static binaries)

## Prerequisites

- Docker installed and running
- For cross-platform testing: Docker Desktop with multi-platform support enabled (uses QEMU for emulation)

## Quick Start

### Build All Containers

```bash
# Build all platform containers
bazel build //rust_example/containers:build_all
```

### Build Specific Platform

```bash
# Build x86_64 with glibc
bazel build //rust_example/containers:tarball_linux_x86_64

# Build aarch64 with musl
bazel build //rust_example/containers:tarball_linux_aarch64_musl
```

### Using the Convenience Script

The `run_container.sh` script provides an easy way to build, load, and run containers:

```bash
# Build and run x86_64 with glibc
./rust_example/containers/run_container.sh -p x86_64 -l glibc

# Build and run aarch64 with musl on port 3000
./rust_example/containers/run_container.sh -p aarch64 -l musl --port 3000

# Just build without running
./rust_example/containers/run_container.sh -p x86_64 -l musl -a build

# Run tests for a specific platform
./rust_example/containers/run_container.sh -p x86_64 -l glibc -a test
```

## Running Tests

Tests verify that each cross-compiled binary works correctly in its target environment:

```bash
# Test individual platform
bazel test //rust_example/tests:test_linux_x86_64 --test_output=all

# Test all platforms (runs sequentially to avoid port conflicts)
bazel test //rust_example/tests:all_tests --test_output=all
```

Each test:
1. Loads the container image into Docker
2. Runs the container with the appropriate platform specification
3. Tests the HTTP endpoints (`/` and `/{name}`)
4. Verifies the JSON response structure
5. Checks the reported architecture matches expectations

## Manual Testing

### Load and Run Containers Manually

```bash
# Build the container
bazel build //rust_example/containers:tarball_linux_x86_64

# Load into Docker
docker load < bazel-bin/rust_example/containers/tarball_linux_x86_64.tar

# Run the container
docker run -d \
  --name demo-server \
  --platform linux/amd64 \
  -p 8080:8080 \
  demo-server:linux-x86_64-glibc

# Test the endpoints
curl http://localhost:8080/
curl http://localhost:8080/testuser

# Stop and remove
docker stop demo-server
docker rm demo-server
```

### Cross-Platform Testing on macOS/Windows

Docker Desktop supports running both x86_64 and ARM64 containers through QEMU emulation:

```bash
# Run ARM64 container on x86_64 host (or vice versa)
docker run -d \
  --platform linux/arm64 \
  -p 8080:8080 \
  demo-server:linux-aarch64-glibc
```

## Build Targets

### Container Images
- `//rust_example/containers:image_linux_x86_64` - x86_64 glibc container image
- `//rust_example/containers:image_linux_x86_64_musl` - x86_64 musl container image
- `//rust_example/containers:image_linux_aarch64` - aarch64 glibc container image
- `//rust_example/containers:image_linux_aarch64_musl` - aarch64 musl container image

### Docker Tarballs
- `//rust_example/containers:tarball_linux_x86_64` - x86_64 glibc tarball
- `//rust_example/containers:tarball_linux_x86_64_musl` - x86_64 musl tarball
- `//rust_example/containers:tarball_linux_aarch64` - aarch64 glibc tarball
- `//rust_example/containers:tarball_linux_aarch64_musl` - aarch64 musl tarball

### Convenience Aliases
- `//rust_example/containers:x86_64` - Alias for x86_64 glibc tarball
- `//rust_example/containers:x86_64_musl` - Alias for x86_64 musl tarball
- `//rust_example/containers:aarch64` - Alias for aarch64 glibc tarball
- `//rust_example/containers:aarch64_musl` - Alias for aarch64 musl tarball

## Architecture

The container build system uses:
1. **Platform Transitions** - Bazel transitions to build binaries for specific platforms
2. **rules_oci** - Creates OCI-compliant container images
3. **Distroless Base Images** - Minimal, secure base images from Google
4. **Multi-arch Support** - Both base images support x86_64 and aarch64

## Troubleshooting

### Container fails to start
- Check Docker logs: `docker logs <container-name>`
- Verify Docker has enough resources allocated
- Ensure the port isn't already in use

### Architecture mismatch warnings
- This is expected when running cross-platform containers
- Docker Desktop uses QEMU for emulation
- Performance will be slower when emulating

### Tests fail with "Server failed to start"
- Increase the timeout in the test script if running on slower systems
- Check if Docker Desktop has virtualization enabled
- Ensure sufficient CPU/memory is allocated to Docker

## CI/CD Integration

These tests can be integrated into CI pipelines that support Docker:

```yaml
# Example GitHub Actions workflow
- name: Test Cross-Compiled Containers
  run: |
    bazel test //rust_example/tests:all_tests \
      --test_output=errors \
      --test_timeout=300
