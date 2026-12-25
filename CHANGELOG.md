# Changelog

All notable changes to this project will be documented in this file.

## [Unreleased]

### ⚠️ Warning

- Several rules report success without doing the work, in v1.1.0, v1.1.1 and on main until the fix: `wasm_validate`, `wasm_test`, `wasm_run`, `wasm_component_publish`, `wasm_component_multi_arch_publish`, `wasm_component_secure_publish`, `go_wasm_component_test`, `wit_deps_check` (also in v1.0.0), and the options `verify_signature(s)`, `digest` with `image_ref`, `registry_policies`, `component_policies`, `validate_wit`, `compliance_tags` and `sha256` of `wit_package`. `docs/checking-rules-warning.md` lists every case and says what to do today.

### ⚠️ Vendored tool files that differ from the release are refused

`BAZEL_WASM_OFFLINE` and `BAZEL_WASM_VENDOR_DIR` now check every vendored file against the sha256 in `checksums/tools/`. Single-binary tools such as wkg used to be linked unchecked. If a file differs, the build stops with:

```
Error in download_and_extract: java.io.IOException: Error downloading [file:<your file>] to <path>: Checksum was <actual> but wanted <expected>
```

For single-binary tools the line starts with `Error in download`.

- **If you did not change the file:** replace it with the original release file.
- **If you patched it on purpose:** put the original release file back, and register your patched binary as its own toolchain. `tools/vendor/README.md` has an example. Registering it is not enough while the patched file is still in the vendor directory: Bazel fetches the default tool as well and refuses it.

### ⚠️ Toolchain

- If you upgrade from a version before v1.1.0: rules_cc 0.2.17 names its extension `cc_configure_extension`. Change `use_extension("@rules_cc//cc:extensions.bzl", "cc_configure")` in your `MODULE.bazel`, or it fails to load.
- loom 1.7.0 is the default version of the loom toolchain (was 1.1.14). The toolchain refuses versions before 1.7.0, and a varve layer that brings an older loom prints a warning. loom 1.7.0 has no build for Intel Macs, so `wasm_optimize` has no fallback toolchain there.
- Fixed: `rust_wasm_component_bindgen` works in modules that have no `@crates` repository. Analysis failed with `No repository visible as '@crates'`, because two labels in the macro resolved in the calling module. `use_repo(crate, "crates")` and `bitflags_dep` are no longer needed for this. If your own crate hub is named `crates`, the bindings now use the bitflags and wit-bindgen of rules_wasm_component instead of yours; `bitflags_dep` still selects your bitflags. `test/external_module` builds a component from a separate module in CI.
- Fixed: every version in the toolchain bundles can be fetched (#806). Four had no checksum in `checksums/tools`, so the fetch failed. A unit test now checks all bundles. jco is the one exception: npm installs it without a hash from this repository (#810). If you use one of these bundles, your tool versions change:
  - `stable-2025-12`: nodejs 20.18.0 to 24.14.1.
  - `experimental-p3`: wasm-tools 1.245.1 to 1.246.2, wit-bindgen 0.54.0 to 0.55.0, wasmtime 43.0.0 to 51.0.2. wasmtime 43.0.0 is affected by RUSTSEC-2026-0691 and -0693.
- Fixed: `rust_wasm` and `all_wasm` can fetch their default wasm-tools. They named 1.243.0, which has no checksum in `checksums/tools`, so the fetch failed. The default is now 1.246.2, and the unit test for the bundles also checks the default versions in `wasm/language_extensions.bzl`.
- Selecting a wasmtime version affected by RUSTSEC-2026-0691, -0692 or -0693 prints a warning that names the advisories and 51.0.2 as the fix. It does not fail the build.
- Removed: `vendor_all_toolchains` and `vendor_export_action` in `//tools/vendor`. `vendor_all_toolchains` fails today with a missing-argument error before it downloads anything.
- Fixed: `BAZEL_WASM_OFFLINE` and `BAZEL_WASM_VENDOR_DIR` work for tools released as archives, such as wasmtime and wasm-tools. They failed with `extract() got unexpected keyword argument 'type'`.
- Removed: the wasmtime 35.0.0 source pin in `tools-builder`. Nothing built it, and Bazel rejects the extension that declares it.
- Fixed: AOT outputs report the version of the registered wasmtime in `WasmPrecompiledInfo.wasmtime_version` and in progress messages. They always reported 35.0.0. A `wasmtime_toolchain` declared without `version` reports `unknown`.
- Security: four toolchain bundles move to wasmtime 51.0.2 (RUSTSEC-2026-0691, -0692, -0693). `stable-2025-12` downloaded an affected wasmtime (39.0.1) by default: `wasm_component_bundle.configure()` uses it when no bundle is named. If you use one of these bundles, your tool versions change.
  - `stable-2025-12`, `minimal`, `composition`: wasmtime 39.0.1 to 51.0.2. Their other tools are unchanged.
  - `stable-2026-03`, the default of the unified `wasm` extension: wasmtime 42.0.1 to 51.0.2, wasm-tools 1.245.1 to 1.246.2, wit-bindgen 0.53.1 to 0.55.0. The old versions have no checksums here, so this bundle failed to fetch them.
- Fixed: `wasm_toolchain_repository` downloads the wasm-tools version its bundle names. It looked up an empty version instead, so fetching wasm-tools failed with every bundle.
- Fixed: wkg 0.16.0, the `latest_version` in `checksums/tools/wkg.json`, can be downloaded. Its five file names were wrong, so a setup that named no wkg version got a 404, including the `minimal` bundle. The checksums were already right.
- Security: the registered and default wasmtime is 51.0.2 (was 51.0.1). It fixes RUSTSEC-2026-0691, -0692 and -0693. `latest_version` in `checksums/tools/wasmtime.json`, `TOOL_VERSIONS`, `P3_TOOL_VERSIONS`, the wasm-tools 1.246.2 compatibility list and the `rust_wasm` extension default (was 39.0.1) all name 51.0.2. 51.0.1 stays in the checksums file until the Direct Integration Test pin moves. The planted control `wasmtime-pre46-rejects-1100` uses 36.0.25 (patched, still below the 46.0.0 floor) instead of 45.0.1, and 45.0.1 is gone from the checksums file.
- Security: the registered wasmtime is 51.0.1 (was 50.0.3). It fixes RUSTSEC-2026-0633, -0634, -0636 to -0643, -0645, -0646 and -0648. 50.0.3 stays in `checksums/tools/wasmtime.json` until the Direct Integration Test pin moves.
- Rust 1.100.0 is the registered toolchain (was 1.97.0), and CI installs exact 1.100.0.
- Rust 1.100 wasip2 components require wasmtime ≥ 46.0.0 (ordeal#309). The wasmtime compatibility list for wasm-tools 1.246.2 now holds only 51.0.1.
- The varve pin moves from covalent 2026.11.17 to 2026.12.7. The newer layer has no Intel macOS builds of loom, meld, spar, synth and witness, and `//varve:varve.bzl` fails on the first missing tool, so Intel macOS hosts can no longer use the varve-backed toolchains.

- Removed the unused crate hub `wasmsign2_crates`, the repository `wasmsign2_src` and `toolchains/BUILD.wasmsign2` (#802). The hub had no committed Cargo.lock, so each regeneration of a consumer's `MODULE.bazel.lock` picked up new crate patch releases. `wasm_sign`, `wasm_verify` and `wasm_keygen` use their own signing component and are unchanged.

- The help text of `wasm_optimize(verify = True)` now says that it relies on loom's exit code, which is 0 even when loom verified nothing.
- The loom toolchain refuses a `.wasm` file as the loom program. Only the native program is supported.
- When `varve install` fails, the error shows varve's exit code and its own text. The old sentence named a refused signature even when only the download had failed.

### CI

- `//test/p3:all` now includes `loom_optimize_build_test`. The suite did not list it, so CI never ran it.
- Every job in our workflows has a `timeout-minutes`, except calls to reusable workflows, where GitHub does not allow it. 19 jobs had none, so a stalled download could hold one for 6 hours. The limits are about twice the slowest successful run of the last 30 days, at least 10 minutes.
- "Rivet validate" uses rivet 0.44.1 (was 0.42.2). 0.42.2 dropped text after a closing quote in a YAML value and still passed (pulseengine/rivet#1246). Planted control `rivet-truncated-value`.
- The hosted macOS jobs run on `macos-latest` (arm64) again instead of `macos-15-intel`, because the covalent layer no longer supports Intel macOS (owner, 2026-12-18). "Test on macos-latest" installs the arm64 bazelisk.
- Hosted macOS jobs are required nowhere and no longer run on pull requests or in the merge queue (owner decision macos-off-gate, 2026-12-10). "Test on macos-latest", the macOS cells of "BCR Multi-Platform Test" (7.x, 8.x, 9.3.3) and "Smoke Tests (macos-latest)" moved to `.github/workflows/hosted-macos.yml`, which runs on push to main, nightly at 03:00 UTC and on dispatch. Its job "Report hosted macOS failures" reads the run's jobs from the API and opens or comments on one `hosted-macos` issue when a macOS job fails or is cancelled before its first step (runner no-show). The report job runs on self-hosted `light` and calls the API with curl and jq, because those runners have no gh (run 49364623389 read a failed `gh api` fetch as an empty jobs list). A failed fetch fails as `FETCH-ERROR`. Planted controls `hosted-report-failure`, `hosted-report-no-show`, `hosted-report-empty` and `hosted-report-fetch-error` (unreachable API) run in the fork-guard job. "Integration Tests" and "Release" no longer wait for macOS. Hosted Windows is unchanged and stays required.
- "BCR Multi-Platform Test" now runs the Bazel each cell names. Its `bazel_version` matrix was never passed to bazelisk, so every cell ran `.bazelversion` (8.2.1); the 6.x cells were all excluded. The matrix is 7.x, 8.x and 9.3.3 on ubuntu-24.04 and macos-latest, and 8.x on windows-latest. A step sets `USE_BAZEL_VERSION` and fails if bazelisk runs a different version; the planted control `matrix-bazel-version` removes that wiring and must fail. The integration test in that job no longer continues on failure.
- Hermiticity Check, Smoke Tests (linux), Direct Integration Test and the examples@main early-warning job build with Bazel, so they run on the self-hosted `rust-cpu` class (12-16 GB) instead of `light`, which includes 4 GB runners. On one of those, Hermiticity Check thrashed for about 5 hours in merge-queue run 46073766492. Their Bazel builds are capped at `--jobs=6 --local_resources=memory=8000`, because Bazel sizes itself from host RAM rather than the runner's cgroup: the two jobs that build this workspace write `user.bazelrc`, which `.bazelrc` now try-imports last, and the examples builds pass the flags inline. Hermiticity Check gets `timeout-minutes: 30`.
- "Direct Integration Test" builds wasm-component-examples at the commit pinned in `.github/examples.ref` against this tree (`--override_module`), on every PR and merge-queue commit, on the self-hosted light pool. A non-required job keeps testing the examples repo's main (or a same-name branch) as early warning.
- `varve install` (the `@varve_tools` fetch) gets up to 3 attempts of 900 s each, retried only on Bazel's own timeout or a varve `source transport error` such as "Peer disconnected" (#751). It was a single 600 s attempt; hosted runners hit that limit and dropped connections. A cold install downloads about 315 MB and took 241-247 s locally; a killed install leaves nothing to resume, so each retry starts from an empty root. Any other failure, such as a refused signature or a missing layer, still fails at once. varve exits 1 for both kinds (varve#431), so the transport case is matched on varve's wording. The planted control `varve-layer-unavailable` pins a layer the registry does not have and must fail with varve's error.
- On a stale `MODULE.bazel.lock`, "Lockfiles and advisories" now runs `.github/actions/lock-check-bazel` (copied from pulseengine/synth): it uploads the regenerated lock as the `module-bazel-lock` artifact and prints the signed-commit fix. It never pushes. Dependabot covers `tools/checksum_updater`, `tools/ssh_keygen` and `tools/wasm_embed_aot` again.

### Added

- `rust_wasm_component_bindgen(no_std = True)` builds the guest bindings crate `#![no_std]` with `extern crate alloc`, against wit-bindgen 0.63.0 with `std` off (features `async` and `realloc`) from a new `crates_no_std` hub (`tools/wit_bindgen_no_std`). The wrapper defines `cabi_realloc` on `alloc`, which std's wasip2 runtime provides otherwise. The component crate owns `#[panic_handler]` and `#[global_allocator]`; such a component imports no `wasi:*` interface unless its WIT does (#796, for wohl#140). The default is unchanged. `//test/no_std:no_imports_test` (in `//test/p3:all`) checks a sync and an async no_std component, with the std build of the same component as its planted control (it imports 15 `wasi:*` interfaces).

### Changed

- The file-ops component is kapsel 0.3.0 (was 0.2.0): a Rust build with the same CLI and JSON contract, importing WASI 0.2.12 (needs wasmtime ≥ 46.0.0; the toolchain is 51.0.1). Its registry metadata names `ghcr.io/pulseengine/kapsel`; the download stays the GitHub release asset. The 0.1.0-rc entries are removed from `checksums/tools/file-ops-component.json`.

- The `@crates` hub's wit-bindgen 0.63.0 now enables `async-spawn`, so P3 components built with `rust_wasm_component_bindgen` can call `wit_bindgen::spawn_local`. The async executor changes with it: exports register a spawn hook, and a cancelled root future is aborted inside a `FuturesUnordered` rather than dropped directly. `//test/p3:p3_spawn_build_test` covers it.

### Fixed

- Host bindings (`<name>_bindings_host`) for a WIT that declares `async func` are sync and usable (#790). The native-guest wit-bindgen run passes `--async=-all`; before, wit-bindgen generated calls into `rt::async_support`, which the embedded host runtime lacks, and the host crate was generated empty (#720). `//test/p3:p3_async_func_host_bindings_test` implements and calls such a binding from host code.
- `tools/ssh_keygen` ignores RUSTSEC-2026-0620 (curve25519-dalek 4.1.3, AVX-512 backend). 4.x selects that backend only when built with nightly Rust on an AVX-512 CPU; this repo builds with stable 1.100.0. The patched 5.1.0 needs ssh-key 0.7 (#747). The ignore expires with the file's other ignores on 2027-02-22.
- `wkg_fetch` and `wkg_lock` called the file_ops toolchain with argv subcommands it does not support; they now pass a JSON config (#775). The file_ops wrapper fails on an unknown operation type instead of skipping it.

### Documentation

- The Astro/Starlight site (`docs-site/`) and its deploy workflow `.github/workflows/docs-deploy.yml` are removed; the README is the project homepage. The `//docs:*_stardoc` targets now emit plain Stardoc Markdown without Astro frontmatter, and `docs/stardoc_with_frontmatter.bzl` is gone. The root `package.json`, the Astro pre-commit hooks and the `/` and `/docs-site` Dependabot npm directories go with it; Node.js stays for jco.

## [2.0.0] - TBD

### 🎉 Major Milestone: Official rules_rust Integration

This release represents a significant achievement - transitioning from custom patches to official upstream support for WebAssembly Component Model development.

### ⚠️ BREAKING CHANGES

- **rules_rust dependency**: Upgrade from git_override to official rules_rust 0.65.0
  - **Migration required**: Remove git_override and update to `bazel_dep(name = "rules_rust", version = "0.65.0")`
  - **Benefit**: No more custom patches, official WASI Preview 2 support included

### ✨ Features

- **Official WASI Preview 2 Support**: Now included in rules_rust 0.65.0 by default
- **BCR Publication Ready**: Unblocked Bazel Central Registry publication
- **Enhanced Stability**: Official upstream support vs custom forks
- **Simplified Installation**: Clean, straightforward dependency management

### 🔧 Improvements

- Update rules_cc to 0.2.4 (eliminates version warnings)
- Comprehensive documentation updates for official rules_rust integration
- BCR publication workflow ready for deployment

### 📦 Migration Guide

**Before (1.x.x)**:

```starlark
bazel_dep(name = "rules_rust", version = "0.62.0")
git_override(
    module_name = "rules_rust",
    commit = "7d7d3ac...",
    remote = "https://github.com/bazelbuild/rules_rust.git",
)
```

**After (2.0.0)**:

```starlark
bazel_dep(name = "rules_rust", version = "0.65.0")
```

### 🎯 Impact

This release marks the success of contributing WASI Preview 2 support upstream to rules_rust, enabling the entire Bazel ecosystem to benefit from enhanced WebAssembly capabilities.

## [0.1.0] - 2025-07-09

### Features

- Add configurable multi-strategy WASM toolchain
- Add support for wasm32-wasip2 target in rules_rust
- Implement Bazel linting with buildifier

### Bug Fixes

- Use valid WASM target triples for rules_rust compatibility
- Resolve rules_rust compatibility issues
- Use rust_shared_library for WASM component builds
- Add missing wasm_toolchain bzl_library target
- Properly handle runfiles paths in rust_wasm_component_test
- Suppress clippy warnings in generated WIT bindings
- Resolve WAC composition issues in CI
- Correct integration test paths and targets
- Update upload-artifact action to v4
- Improve tar command for release archive

### Miscellaneous Tasks

- Initial setup of rules_wasm_component
- Add comprehensive CI workflow
- Configure git-cliff for changelog generation

<!-- generated by git-cliff -->
