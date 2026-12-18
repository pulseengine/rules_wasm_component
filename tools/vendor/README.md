# Building with mirrored or vendored tools

`toolchains/tool_registry.bzl` can take tool downloads from a directory or a mirror instead of the public internet. There is no command that fills the directory or the mirror: you copy the release files there yourself.

`vendor_all_toolchains` and its `export_to_third_party` target, which this page used to describe, are removed. They failed before downloading anything.

## Where tools come from

The first match wins:

| Setting | Source |
|---|---|
| `BAZEL_WASM_OFFLINE=1` | `third_party/toolchains/{tool}/{version}/{platform}/{filename}`, with `third_party` **next to** the workspace directory, not inside it |
| `BAZEL_WASM_VENDOR_DIR=<dir>` | `<dir>/{tool}/{version}/{platform}/{filename}` |
| `BAZEL_WASM_MIRROR=<url>` | `<url>/{tool}/{version}/{platform}/{filename}` |
| none | The tool's public release page |

- If a file is missing from a directory, the next setting is tried. With `BAZEL_WASM_OFFLINE=1` and no mirror, a missing file is an error.
- Every file is checked against the sha256 in `checksums/tools/<tool>.json`, including files taken from a directory. A file that differs from the release is refused, and Bazel's error names both values: `Checksum was <actual> but wanted <expected>`.
- If Bazel's repository cache already holds the release file, Bazel uses that copy and does not read the one in the directory.
- These settings cover tools that are fetched through `tool_registry.bzl`.
- Changing a setting may not refetch a tool that Bazel already has. To force it, run `bazel fetch --force --repo=@<repository>`, for example `@wasmtime_toolchain`.

Example path:

```
wasm-tools/1.246.2/darwin_arm64/wasm-tools-1.246.2-aarch64-macos.tar.gz
```

`{platform}` is one of `darwin_amd64`, `darwin_arm64`, `linux_amd64`, `linux_arm64` and `windows_amd64`. Versions and checksums are in `checksums/tools/<tool>.json`.

## Using a patched tool

A patched or rebuilt file in the directory is refused. To use one on purpose, keep the original release file in the directory and register your binary as its own toolchain. For wasmtime, in your `BUILD.bazel`:

```starlark
load("@rules_wasm_component//toolchains:wasmtime_toolchain.bzl", "wasmtime_toolchain")

wasmtime_toolchain(
    name = "patched_wasmtime",
    version = "51.0.2",
    wasmtime = "//tools:wasmtime",
)

toolchain(
    name = "patched_wasmtime_toolchain",
    toolchain = ":patched_wasmtime",
    toolchain_type = "@rules_wasm_component//toolchains:wasmtime_toolchain_type",
)
```

In your `MODULE.bazel`:

```starlark
register_toolchains("//:patched_wasmtime_toolchain")
```

Toolchains that your own module registers come before the ones from these rules. Bazel still fetches the default wasmtime, so the original file has to be there. These rules do not check your binary.

## Setting it in .bazelrc

```
# A shared directory
common --repo_env=BAZEL_WASM_VENDOR_DIR=/mnt/shared/wasm-tools

# Or a mirror
common --repo_env=BAZEL_WASM_MIRROR=https://mirror.example.com
```
