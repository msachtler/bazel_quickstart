"""Platform transition rules for cross-compilation."""

load("@aspect_bazel_lib//lib:copy_file.bzl", "copy_file")
load("@aspect_bazel_lib//lib:tar.bzl", "tar")

# Map of Linux glibc platforms to their dynamic linker paths.
# This is needed because when cross-compiling from macOS, the LLVM linker
# doesn't automatically include the PT_INTERP segment, causing binaries to
# segfault on Linux.
_DYNAMIC_LINKERS = {
    "//:linux-x86_64": "/lib64/ld-linux-x86-64.so.2",
    "//:linux-aarch64": "/lib/ld-linux-aarch64.so.1",
}

def _platform_transition_impl(settings, attr):
    """Transition to a specific platform with appropriate linker flags."""
    # Preserve existing linkopts
    existing_linkopts = settings.get("//command_line_option:linkopt", [])

    # Check if this is a musl platform (static linking)
    # The musl toolchain handles static linking automatically, no extra flags needed
    if "musl" in attr.platform:
        new_linkopts = existing_linkopts
    # Add dynamic linker flag for Linux glibc platforms
    elif attr.platform in _DYNAMIC_LINKERS:
        linker_path = _DYNAMIC_LINKERS[attr.platform]
        new_linkopts = existing_linkopts + [
            "-Wl,--dynamic-linker=" + linker_path,
        ]
    else:
        # For other platforms (darwin, etc.), keep existing linkopts
        new_linkopts = existing_linkopts

    return {
        "//command_line_option:platforms": attr.platform,
        "//command_line_option:linkopt": new_linkopts,
    }

_platform_transition = transition(
    implementation = _platform_transition_impl,
    inputs = ["//command_line_option:linkopt"],
    outputs = [
        "//command_line_option:platforms",
        "//command_line_option:linkopt",
    ],
)

def _platform_binary_impl(ctx):
    """Implementation for platform-specific binary rule."""
    binary = ctx.attr.binary[0]
    output = ctx.actions.declare_file(ctx.label.name)
    ctx.actions.symlink(
        output = output,
        target_file = binary[DefaultInfo].files_to_run.executable,
    )
    return [
        DefaultInfo(
            files = depset([output]),
            executable = output,
        ),
    ]

platform_binary = rule(
    implementation = _platform_binary_impl,
    attrs = {
        "binary": attr.label(
            cfg = _platform_transition,
            mandatory = True,
        ),
        "platform": attr.string(mandatory = True),
        "_allowlist_function_transition": attr.label(
            default = "@bazel_tools//tools/allowlists/function_transition_allowlist",
        ),
    },
    executable = True,
)

def platform_binary_tar(name, binary, platform):
    """Create a tar file containing a platform-specific binary.

    Args:
        name: Name of the tar target
        binary: Label of the binary to build
        platform: Platform to build for
    """
    # First create the platform-specific binary
    platform_binary(
        name = name + "_binary",
        binary = binary,
        platform = platform,
    )

    # Copy the binary and rename it to demo_server
    copy_file(
        name = name + "_copy",
        src = name + "_binary",
        out = "demo_server_" + name,
    )

    # Then package it into a tar file at the root
    tar(
        name = name,
        srcs = [name + "_copy"],
        mtree = [
            "demo_server uid=0 gid=0 mode=0755 type=file content=$(location :" + name + "_copy)",
        ],
    )
