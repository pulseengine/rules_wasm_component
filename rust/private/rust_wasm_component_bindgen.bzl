"""Rust WASM component with WIT bindgen integration"""

load("@rules_cc//cc/common:cc_info.bzl", "CcInfo")
load("@rules_rust//rust:defs.bzl", "rust_common", "rust_library")
load("//toolchains:tool_versions.bzl", "get_tool_version")
load("//wit:defs.bzl", "symmetric_wit_bindgen", "wit_bindgen")
load(":rust_wasm_component.bzl", "rust_wasm_component")
load(":transitions.bzl", "wasm_transition")

def _wasm_rust_library_bindgen_impl(ctx):
    """Implementation that forwards a rust_library with WASM transition applied"""
    target_info = ctx.attr.target[0]

    # Collect providers to forward
    providers = []

    # Forward DefaultInfo (always needed)
    if DefaultInfo in target_info:
        providers.append(target_info[DefaultInfo])

    # Forward CcInfo if present (Rust libraries often provide this)
    if CcInfo in target_info:
        providers.append(target_info[CcInfo])

    # Forward Rust-specific providers using the correct rust_common API
    if rust_common.crate_info in target_info:
        providers.append(target_info[rust_common.crate_info])

    if rust_common.dep_info in target_info:
        providers.append(target_info[rust_common.dep_info])

    # Handle test crate case
    if rust_common.test_crate_info in target_info:
        providers.append(target_info[rust_common.test_crate_info])

    # Forward other common providers
    if hasattr(target_info, "instrumented_files"):
        providers.append(target_info.instrumented_files)

    return providers

_wasm_rust_library_bindgen = rule(
    implementation = _wasm_rust_library_bindgen_impl,
    attrs = {
        "target": attr.label(
            cfg = wasm_transition,
            doc = "rust_library target to build for WASM",
        ),
        "_allowlist_function_transition": attr.label(
            default = "@bazel_tools//tools/allowlists/function_transition_allowlist",
        ),
    },
)

# Crate prelude of a no_std guest wrapper (#796). On wasm32-wasip2,
# wit-bindgen leaves `cabi_realloc` to std's wasip2 runtime, so without std
# nothing defines it and wasm-component-ld fails with "module does not export
# a function named `cabi_realloc`". This one mirrors std's, on `alloc` (the
# component's #[global_allocator]). p1 and unknown targets get it from
# wit-bindgen itself, hence the cfg.
_NO_STD_PRELUDE = """#![no_std]
extern crate alloc;

#[cfg(all(target_family = "wasm", not(any(target_env = "p1", target_env = ""))))]
#[no_mangle]
pub unsafe extern "C" fn cabi_realloc(
    old_ptr: *mut u8,
    old_len: usize,
    align: usize,
    new_len: usize,
) -> *mut u8 {
    use alloc::alloc::{alloc, realloc, Layout};
    let ptr = if old_len == 0 {
        if new_len == 0 {
            return align as *mut u8;
        }
        alloc(Layout::from_size_align_unchecked(new_len, align))
    } else {
        realloc(old_ptr, Layout::from_size_align_unchecked(old_len, align), new_len)
    };
    if ptr.is_null() {
        core::arch::wasm32::unreachable();
    }
    ptr
}
"""

def _generate_wrapper_impl(ctx):
    """Generate a wrapper that includes both bindings and runtime shim"""
    out_file = ctx.actions.declare_file(ctx.label.name + ".rs")

    # Create wrapper content - embedded runtime compatible with wit-bindgen CLI
    # The wit-bindgen CLI generates code that expects: crate::wit_bindgen::rt
    # The CLI also generates the export! macro with --pub-export-macro flag
    #
    # COMPATIBILITY: This embedded runtime is compatible with wit-bindgen CLI versions:
    # - 0.44.0 through 0.49.0 (tested and verified)
    # - Requires API: Cleanup, CleanupGuard, run_ctors_once(), maybe_link_cabi_realloc()
    # - Uses: --runtime-path crate::wit_bindgen::rt, --pub-export-macro flags
    #
    # IMPORTANT: When updating wit-bindgen CLI version (in wasm_toolchain.bzl),
    # verify this embedded runtime still provides the required API.
    # Check generated bindings for any new runtime requirements.

    # P3 async mode: use wit-bindgen crate runtime instead of our hand-rolled stub
    if ctx.attr.use_crate_runtime:
        # When using the crate runtime, we don't define our own wit_bindgen::rt module.
        # The wit-bindgen crate provides it. We just pass through the generated bindings.
        wrapper_content = """// Generated wrapper for WIT bindings (P3 async mode)
// Runtime provided by wit-bindgen crate dependency — no embedded runtime.
#![allow(clippy::all)]
#![allow(unused_imports)]
#![allow(dead_code)]
"""
        if ctx.attr.no_std:
            # The component crate owns #[panic_handler] and #[global_allocator];
            # a std wrapper would link std and collide with them (#796).
            wrapper_content += _NO_STD_PRELUDE
        wrapper_content += "\n// Generated bindings follow:\n"
        temp_wrapper = ctx.actions.declare_file(ctx.label.name + "_wrapper.rs")
        ctx.actions.write(
            output = temp_wrapper,
            content = wrapper_content + "\n",
        )

        # Use file_ops to concatenate wrapper + bindings
        config_file = ctx.actions.declare_file(ctx.label.name + "_concat_config.json")
        bindings_file = ctx.attr.bindgen.files.to_list()[0]
        ctx.actions.write(
            output = config_file,
            content = json.encode({
                "workspace_dir": ".",
                "operations": [{
                    "type": "concatenate_files",
                    "src_paths": [temp_wrapper.path, bindings_file.path],
                    "dest_path": out_file.path,
                }],
            }),
        )
        file_ops_toolchain = ctx.toolchains["@rules_wasm_component//toolchains:file_ops_toolchain_type"]
        ctx.actions.run(
            executable = file_ops_toolchain.file_ops_component,
            arguments = [config_file.path],
            inputs = [config_file, temp_wrapper, bindings_file],
            outputs = [out_file],
            mnemonic = "ConcatCrateWrapper",
            progress_message = "Generating crate-runtime wrapper for %s" % ctx.label,
        )
        return [DefaultInfo(files = depset([out_file]))]

    # Validate CLI version compatibility for embedded runtime
    COMPATIBLE_CLI_VERSIONS = [
        "0.44.0",
        "0.45.0",
        "0.46.0",
        "0.47.0",
        "0.48.0",
        "0.48.1",
        "0.49.0",
        "0.50.0",
        "0.51.0",
        "0.53.1",
        "0.54.0",
    ]
    cli_version = get_tool_version("wit-bindgen")
    if cli_version not in COMPATIBLE_CLI_VERSIONS:
        # buildifier: disable=print
        print("WARNING: Embedded runtime not validated with wit-bindgen CLI {}".format(cli_version))

    # Different wrapper content based on mode
    if ctx.attr.mode == "native-guest":
        wrapper_content = """// Generated wrapper for WIT bindings (native-guest mode)
//
// COMPATIBILITY: wit-bindgen CLI 0.44.0 - 0.49.0
// This wrapper provides a wit_bindgen::rt module compatible with the CLI-generated code.
// The runtime provides allocation helpers and cleanup guards expected by generated bindings.
//
// For native-guest mode, we also provide a no-op export! macro since native applications
// don't need to export WASM functions.
//
// API provided:
// - Cleanup::new(layout) -> (*mut u8, Option<CleanupGuard>)
// - CleanupGuard (with Drop impl for deallocation)
// - run_ctors_once() - no-op for native applications
// - maybe_link_cabi_realloc() - no-op for native applications
// - export! - no-op macro for native applications (does nothing)

// Suppress clippy warnings for generated code
#![allow(clippy::all)]
#![allow(unused_imports)]
#![allow(dead_code)]

// Minimal wit_bindgen::rt runtime for native-guest mode (host compilation)
pub mod wit_bindgen {
    pub mod rt {
        use core::alloc::Layout;

        #[inline]
        pub fn run_ctors_once() {
            // No-op - native applications don't need constructor calls
        }

        #[inline]
        pub fn maybe_link_cabi_realloc() {
            // No-op - native applications don't need cabi_realloc
        }

        pub struct Cleanup;

        impl Cleanup {
            #[inline]
            #[allow(clippy::new_ret_no_self)]
            pub fn new(layout: Layout) -> (*mut u8, Option<CleanupGuard>) {
                // Use the global allocator to allocate memory
                // SAFETY: We're allocating with a valid layout
                let ptr = unsafe { std::alloc::alloc(layout) };

                // Return the pointer and a cleanup guard
                // If allocation fails, alloc() will panic (as per std::alloc behavior)
                (ptr, Some(CleanupGuard { ptr, layout }))
            }
        }

        pub struct CleanupGuard {
            ptr: *mut u8,
            layout: Layout,
        }

        impl CleanupGuard {
            #[inline]
            pub fn forget(self) {
                // Prevent the Drop from running
                core::mem::forget(self);
            }
        }

        impl Drop for CleanupGuard {
            fn drop(&mut self) {
                // SAFETY: ptr was allocated with layout in Cleanup::new
                unsafe {
                    std::alloc::dealloc(self.ptr, self.layout);
                }
            }
        }

        // Bitflags module for WASI interfaces
        pub mod bitflags {
            // Re-export bitflags macro for public access from other crates
            // Generated code expects: crate::wit_bindgen::rt::bitflags::bitflags!
            pub use bitflags::bitflags;
        }
    }
}

// No-op export macro for native-guest mode
// Native applications don't export WASM functions, so this does nothing
#[allow(unused_macros)]
#[macro_export]
macro_rules! export {
    ($($t:tt)*) => {
        // No-op: native applications don't export WASM functions
    };
}

// Generated bindings follow:
"""
    else:
        wrapper_content = """// Generated wrapper for WIT bindings (guest mode)
//
// COMPATIBILITY: wit-bindgen CLI 0.44.0 - 0.49.0
// This wrapper provides a wit_bindgen::rt module compatible with the CLI-generated code.
// The runtime provides allocation helpers and cleanup guards expected by generated bindings.
//
// The export! macro is generated by wit-bindgen CLI (via --pub-export-macro flag).
//
// API provided:
// - Cleanup::new(layout) -> (*mut u8, Option<CleanupGuard>)
// - CleanupGuard (with Drop impl for deallocation)
// - run_ctors_once() - no-op for WASM components
// - maybe_link_cabi_realloc() - ensures cabi_realloc is linked

// Suppress clippy warnings for generated code
#![allow(clippy::all)]
#![allow(unused_imports)]
#![allow(dead_code)]

// Minimal wit_bindgen::rt runtime compatible with CLI-generated code
pub mod wit_bindgen {
    pub mod rt {
        use core::alloc::Layout;

        #[inline]
        pub fn run_ctors_once() {
            // No-op - WASM components don't need explicit constructor calls
        }

        #[inline]
        pub fn maybe_link_cabi_realloc() {
            // This ensures cabi_realloc is referenced and thus linked
        }

        pub struct Cleanup;

        impl Cleanup {
            #[inline]
            #[allow(clippy::new_ret_no_self)]
            pub fn new(layout: Layout) -> (*mut u8, Option<CleanupGuard>) {
                // Use the global allocator to allocate memory
                // SAFETY: We're allocating with a valid layout
                let ptr = unsafe { std::alloc::alloc(layout) };

                // Return the pointer and a cleanup guard
                // If allocation fails, alloc() will panic (as per std::alloc behavior)
                (ptr, Some(CleanupGuard { ptr, layout }))
            }
        }

        pub struct CleanupGuard {
            ptr: *mut u8,
            layout: Layout,
        }

        impl CleanupGuard {
            #[inline]
            pub fn forget(self) {
                // Prevent the Drop from running
                core::mem::forget(self);
            }
        }

        impl Drop for CleanupGuard {
            fn drop(&mut self) {
                // SAFETY: ptr was allocated with layout in Cleanup::new
                unsafe {
                    std::alloc::dealloc(self.ptr, self.layout);
                }
            }
        }

        // Bitflags module for WASI interfaces
        pub mod bitflags {
            // Re-export bitflags macro for public access from other crates
            // Generated code expects: crate::wit_bindgen::rt::bitflags::bitflags!
            pub use bitflags::bitflags;
        }
    }
}

// Generated bindings follow (including export! macro):
"""

    # Concatenate wrapper content with generated bindings
    # Simple approach: write wrapper first, then append bindgen content
    temp_wrapper = ctx.actions.declare_file(ctx.label.name + "_wrapper.rs")
    ctx.actions.write(
        output = temp_wrapper,
        content = wrapper_content + "\n",
    )

    # For native-guest mode, filter out the conflicting pub(crate) use export line
    # For guest mode, just concatenate directly
    if ctx.attr.mode == "native-guest":
        # Use Python to filter out conflicting export line
        filter_script = ctx.actions.declare_file(ctx.label.name + "_filter.py")
        filter_content = """#!/usr/bin/env python3
import sys

# Read wrapper content
with open(sys.argv[1], 'r') as f:
    wrapper_content = f.read()

# Read bindgen content
with open(sys.argv[2], 'r') as f:
    bindgen_content = f.read()

# Native-guest bindings for a WIT `async func` reference
# crate::wit_bindgen::rt::async_support, which the embedded runtime lacks, so
# they cannot compile (#720). Emit an empty crate and say so instead of
# failing every `bazel build //...`.
if 'async_support' in bindgen_content:
    sys.stderr.write(
        'WARNING: ' + sys.argv[4] + ': the WIT declares async functions; '
        'native-guest host bindings cannot represent them, so this host '
        'bindings crate is generated EMPTY. Set host_bindings = False on '
        'the rust_wasm_component_bindgen target to drop it (#720).\\n')
    with open(sys.argv[3], 'w') as f:
        f.write('//! Empty: the WIT declares async functions, which the native-guest\\n')
        f.write('//! host bindings (embedded runtime, no async_support) cannot\\n')
        f.write('//! represent. Set `host_bindings = False` to drop this target (#720).\\n')
    sys.exit(0)

# Filter out conflicting pub(crate) use export line
# The wrapper provides a public export! macro, so we don't need the crate-private one
filtered_lines = []
for line in bindgen_content.split('\\n'):
    # Skip lines that re-export as 'export' (conflicts with our macro)
    if not (line.strip().startswith('pub(crate) use') and line.strip().endswith(' as export;')):
        filtered_lines.append(line)

# Write combined content
with open(sys.argv[3], 'w') as f:
    f.write(wrapper_content)
    f.write('\\n'.join(filtered_lines))
"""
        ctx.actions.write(
            output = filter_script,
            content = filter_content,
            is_executable = True,
        )

        ctx.actions.run(
            executable = filter_script,
            arguments = [temp_wrapper.path, ctx.file.bindgen.path, out_file.path, str(ctx.label)],
            inputs = [temp_wrapper, ctx.file.bindgen, filter_script],
            outputs = [out_file],
            mnemonic = "FilterWitWrapper",
            progress_message = "Filtering native-guest wrapper for {}".format(ctx.label),
        )
    else:
        # Use file_ops component for cross-platform concatenation
        # Build JSON config for file_ops concatenate-files operation
        config_file = ctx.actions.declare_file(ctx.label.name + "_concat_config.json")
        ctx.actions.write(
            output = config_file,
            content = json.encode({
                "workspace_dir": ".",
                "operations": [{
                    "type": "concatenate_files",
                    "src_paths": [temp_wrapper.path, ctx.file.bindgen.path],
                    "dest_path": out_file.path,
                }],
            }),
        )

        # Get file_ops tool from toolchain
        file_ops_toolchain = ctx.toolchains["@rules_wasm_component//toolchains:file_ops_toolchain_type"]
        file_ops_tool = file_ops_toolchain.file_ops_component

        # Execute cross-platform file concatenation
        ctx.actions.run(
            executable = file_ops_tool,
            arguments = [config_file.path],
            inputs = [temp_wrapper, ctx.file.bindgen, config_file],
            outputs = [out_file],
            mnemonic = "ConcatWitWrapper",
            progress_message = "Concatenating wrapper for {}".format(ctx.label),
        )

    return [DefaultInfo(files = depset([out_file]))]

_generate_wrapper = rule(
    implementation = _generate_wrapper_impl,
    attrs = {
        "bindgen": attr.label(
            allow_single_file = [".rs"],
            doc = "Generated WIT bindings file",
        ),
        "mode": attr.string(
            values = ["guest", "native-guest"],
            default = "guest",
            doc = "Generation mode: 'guest' for WASM component, 'native-guest' for native application",
        ),
        "use_crate_runtime": attr.bool(
            default = False,
            doc = "Use wit-bindgen crate runtime instead of embedded stub (required for P3 async)",
        ),
        "no_std": attr.bool(
            default = False,
            doc = "Emit #![no_std] and extern crate alloc (crate runtime only, #796)",
        ),
    },
    toolchains = ["@rules_wasm_component//toolchains:file_ops_toolchain_type"],
)

def _wasm_rust_library_impl(ctx):
    """Implementation of wasm_rust_library rule"""

    # This rule just passes through to the rust_library target
    # The transition is handled by the cfg attribute
    target_info = ctx.attr.target[0]

    # Collect providers to forward
    providers = []

    # Forward DefaultInfo (always needed)
    if DefaultInfo in target_info:
        providers.append(target_info[DefaultInfo])

    # Forward CcInfo if present (Rust libraries often provide this)
    if CcInfo in target_info:
        providers.append(target_info[CcInfo])

    # Forward Rust-specific providers using the correct rust_common API
    if rust_common.crate_info in target_info:
        providers.append(target_info[rust_common.crate_info])

    if rust_common.dep_info in target_info:
        providers.append(target_info[rust_common.dep_info])

    # Handle test crate case
    if rust_common.test_crate_info in target_info:
        providers.append(target_info[rust_common.test_crate_info])

    # Forward other common providers
    if hasattr(target_info, "instrumented_files"):
        providers.append(target_info.instrumented_files)

    return providers

_wasm_rust_library = rule(
    implementation = _wasm_rust_library_impl,
    attrs = {
        "target": attr.label(
            cfg = wasm_transition,
            doc = "rust_library target to build for WASM",
        ),
        "_allowlist_function_transition": attr.label(
            default = "@bazel_tools//tools/allowlists/function_transition_allowlist",
        ),
    },
)

def rust_wasm_component_bindgen(
        name,
        srcs,
        wit,
        deps = [],
        crate_features = [],
        rustc_flags = [],
        profiles = ["release"],
        validate_wit = False,
        visibility = None,
        symmetric = False,
        invert_direction = False,
        bitflags_dep = "@crates//:bitflags",
        async_interfaces = None,
        host_bindings = True,
        no_std = False,
        **kwargs):
    """Builds a Rust WebAssembly component with automatic WIT binding generation.

    Generates WIT bindings as a separate library and builds a WASM component that depends on
    them, providing clean separation between generated bindings and user implementation code.

    Args:
        name: Target name
        srcs: Rust source files
        wit: WIT library target for binding generation
        deps: Additional Rust dependencies
        crate_features: Rust crate features to enable
        rustc_flags: Additional rustc flags
        profiles: List of build profiles (e.g. ["debug", "release"])
        visibility: Target visibility
        symmetric: Enable symmetric mode for same source code to run natively and as WASM (requires cpetig's fork)
        invert_direction: Invert direction for symmetric interfaces (only used with symmetric=True)
        bitflags_dep: Label for the bitflags crate dependency (required for WASI filesystem interfaces).
            Defaults to "@crates//:bitflags" which works within rules_wasm_component.

            **For external consumers**: You must provide this from your own crate_universe setup.
            If you see an error like "no such package '@crates'", set this attribute:

                bitflags_dep = "@your_crates//:bitflags"

            To set up bitflags, add to your Cargo.toml:
                [dependencies]
                bitflags = "2"

            And configure crate_universe in MODULE.bazel.
        async_interfaces: Optional wit-bindgen `--async` filters for the guest
            (WASM) bindings, overriding the default. By default p3 lifts every
            export async (`["all"]`) and p2 is fully sync (`[]`). Under the p3
            default a plain-sync WIT function still becomes an async-lift export,
            which a call-return consumer cannot invoke (#526). Override to mix
            sync and async exports. Each entry is a wit-bindgen `--async` value;
            **filter names must include the package version**, e.g.
            `pkg:iface/i@0.1.0#fn`:

                []                                        # no --async: each export
                                                          #   follows its WIT signature
                                                          #   (async-typed -> async,
                                                          #   sync -> sync). Solves #526
                                                          #   when the WIT already
                                                          #   distinguishes them.
                ["-all"]                                  # force every export sync
                ["-export:pkg:iface/i@0.1.0#fn"]          # `fn` sync, others WIT-default
                ["pkg:iface/i@0.1.0#stream-fn"]           # `stream-fn` async, others default

            Note: wit-bindgen (0.54) rejects combining the `all` blanket with a
            per-export `-export:` exclude ("unused async option") — use the
            WIT-default (`[]`) or allowlist forms above instead. Only affects the
            guest bindings; native-guest bindings are always sync (the host
            runtime has no async_support).
        host_bindings: Whether to create `<name>_bindings_host`, a native
            (non-WASM) bindings library built from native-guest bindings with
            the embedded runtime. Set `False` when nothing consumes it.

            The embedded runtime has no async_support, so the native-guest
            run passes `--async=-all`: a WIT `async func` gets a sync host
            binding (#790). The host crate keeps a fallback from #720: if the
            generated code still references async_support, it is generated
            EMPTY with a warning instead of failing the build.
        no_std: Build the guest bindings crate `#![no_std]` with
            `extern crate alloc`, against wit-bindgen with its `std` feature
            off (features `async` and `realloc`, from the `crates_no_std`
            hub). The component crate must then be `#![no_std]` itself and
            provide `#[panic_handler]` and `#[global_allocator]`; with std
            linked nowhere, the component imports no `wasi:*` interface
            unless its WIT does (#796). Gate the panic handler and allocator
            on `target_arch = "wasm32"` when `host_bindings` stays True: the
            host bindings crate is unaffected and uses std.
        **kwargs: Additional arguments passed to rust_wasm_component
    """

    # Determine P3 async settings from wasi_version, unless the caller supplied
    # an explicit override. Default: p3 lifts all exports async, p2 is sync.
    wasi_version = kwargs.get("wasi_version", "p2")
    if async_interfaces == None:
        async_interfaces = ["all"] if wasi_version == "p3" else []

    # Generate WIT bindings based on symmetric flag
    if symmetric:
        # Symmetric mode: Generate symmetric bindings for both native and WASM from same source
        bindgen_symmetric_target = name + "_wit_bindgen_symmetric"

        symmetric_wit_bindgen(
            name = bindgen_symmetric_target,
            wit = wit,
            language = "rust",
            invert_direction = invert_direction,
            visibility = ["//visibility:private"],
        )

        # For symmetric mode, we'll create feature-based compilation
        bindgen_guest_target = bindgen_symmetric_target
        bindgen_native_guest_target = bindgen_symmetric_target
    else:
        # Traditional mode: Generate separate guest and native-guest bindings
        bindgen_guest_target = name + "_wit_bindgen_guest"
        bindgen_native_guest_target = name + "_wit_bindgen_native_guest"

        # Guest mode bindings for WASM component implementation
        wit_bindgen(
            name = bindgen_guest_target,
            wit = wit,
            language = "rust",
            generation_mode = "guest",
            async_interfaces = async_interfaces,
            visibility = ["//visibility:private"],
        )

        # Native-guest mode bindings for native applications
        # No async for native-guest — host runtime doesn't have async_support
        if host_bindings:
            wit_bindgen(
                name = bindgen_native_guest_target,
                wit = wit,
                language = "rust",
                generation_mode = "native-guest",
                visibility = ["//visibility:private"],
            )

    # Create separate wrappers for guest and native-guest bindings
    # Guest (WASM): use wit-bindgen crate runtime for full async support
    # Native-guest (host): keep embedded runtime to avoid linker issues on non-WASM targets
    wrapper_guest_target = name + "_wrapper_guest"
    wrapper_native_guest_target = name + "_wrapper_native_guest"

    _generate_wrapper(
        name = wrapper_guest_target,
        bindgen = ":" + bindgen_guest_target,
        mode = "guest",
        use_crate_runtime = True,
        no_std = no_std,
        visibility = ["//visibility:private"],
    )

    if host_bindings:
        _generate_wrapper(
            name = wrapper_native_guest_target,
            bindgen = ":" + bindgen_native_guest_target,
            mode = "native-guest",
            use_crate_runtime = False,  # Host build uses embedded runtime
            visibility = ["//visibility:private"],
        )

    # Create a rust_library from the generated bindings
    bindings_lib = name + "_bindings"
    bindings_lib_host = bindings_lib + "_host"

    # WASM bindings: wit-bindgen crate for runtime + async_support
    # no_std: wit-bindgen from its own hub with `std` off (#796). Label() so
    # it resolves in this module for callers in other repositories.
    if no_std:
        wasm_bindings_deps = [bitflags_dep, Label("@crates_no_std//:wit-bindgen")]
    else:
        wasm_bindings_deps = [bitflags_dep, "@crates//:wit-bindgen"]

    # Host bindings: embedded runtime only (no WASM-specific crate deps)
    host_bindings_deps = [bitflags_dep]

    # Create the bindings library for native platform (host) using native-guest wrapper
    if host_bindings:
        rust_library(
            name = bindings_lib_host,
            srcs = [":" + wrapper_native_guest_target],
            crate_name = name.replace("-", "_") + "_bindings",
            edition = "2021",
            deps = host_bindings_deps,
            visibility = visibility,
        )

    # Create a separate WASM bindings library using guest wrapper
    bindings_lib_wasm_base = bindings_lib + "_wasm_base"
    rust_library(
        name = bindings_lib_wasm_base,
        srcs = [":" + wrapper_guest_target],
        crate_name = name.replace("-", "_") + "_bindings",
        edition = "2021",
        deps = wasm_bindings_deps,
        visibility = ["//visibility:private"],
    )

    # Create a WASM-transitioned version of the WASM bindings library
    _wasm_rust_library_bindgen(
        name = bindings_lib,
        target = ":" + bindings_lib_wasm_base,
        visibility = ["//visibility:private"],
    )

    # Build the WASM component with user sources depending on bindings
    rust_wasm_component(
        name = name,
        srcs = srcs,
        deps = deps + [":" + bindings_lib],
        wit = wit,  # Pass the WIT library for component detection
        crate_features = crate_features,
        rustc_flags = rustc_flags,
        profiles = profiles,
        validate_wit = validate_wit,  # Pass validation flag to component
        visibility = visibility,
        host_library = host_bindings,  # No host bindings -> no native compile check
        **kwargs
    )
