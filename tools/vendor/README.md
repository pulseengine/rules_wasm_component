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
- **Files taken from a directory work only for tools released as a single binary, such as wkg.** Tools released as an archive, such as wasmtime and wasm-tools, fail with `extract() got unexpected keyword argument 'type'`.
- **Files taken from a directory are not checked against a sha256.** Check them yourself when you copy them, using the values in `checksums/tools/<tool>.json`. Files from a mirror or a release page are checked.
- These settings cover tools that are fetched through `tool_registry.bzl`.
- Changing a setting may not refetch a tool that Bazel already has. To force it, run `bazel fetch --force --repo=@<repository>`, for example `@wasmtime_toolchain`.

Example path:

```
wasm-tools/1.246.2/darwin_arm64/wasm-tools-1.246.2-aarch64-macos.tar.gz
```

`{platform}` is one of `darwin_amd64`, `darwin_arm64`, `linux_amd64`, `linux_arm64` and `windows_amd64`. Versions and checksums are in `checksums/tools/<tool>.json`.

## Setting it in .bazelrc

```
# A shared directory
common --repo_env=BAZEL_WASM_VENDOR_DIR=/mnt/shared/wasm-tools

# Or a mirror
common --repo_env=BAZEL_WASM_MIRROR=https://mirror.example.com
```
