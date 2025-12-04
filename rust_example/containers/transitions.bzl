"""Platform transition rules for cross-compilation."""

load("@aspect_bazel_lib//lib:copy_file.bzl", "copy_file")
load("@aspect_bazel_lib//lib:tar.bzl", "tar")

def _platform_transition_impl(settings, attr):
    """Transition to a specific platform."""
    return {"//command_line_option:platforms": attr.platform}

_platform_transition = transition(
    implementation = _platform_transition_impl,
    inputs = [],
    outputs = ["//command_line_option:platforms"],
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
