"""Module extensions for WebAssembly toolchain configuration"""

load("//toolchains:binaryen_toolchain.bzl", "binaryen_repository")
load("//toolchains:componentize_py_toolchain.bzl", "componentize_py_toolchain_repository")
load("//toolchains:cpp_component_toolchain.bzl", "cpp_component_toolchain_repository")
load("//toolchains:jco_toolchain.bzl", "jco_toolchain_repository")
load("//toolchains:loom_toolchain.bzl", "LOOM_DEFAULT_VERSION", "loom_repository")
load("//toolchains:meld_toolchain.bzl", "meld_repository")
load("//toolchains:spar_toolchain.bzl", "spar_repository")
load("//toolchains:synth_toolchain.bzl", "synth_repository")
load("//toolchains:tinygo_toolchain.bzl", "tinygo_toolchain_repository")
load("//toolchains:wasi_sdk_toolchain.bzl", "wasi_sdk_repository")
load("//toolchains:wasm_toolchain.bzl", "wasm_toolchain_repository")
load("//toolchains:wasmtime_toolchain.bzl", "wasmtime_repository")
load("//toolchains:witness_toolchain.bzl", "witness_repository")
load("//toolchains:wkg_toolchain.bzl", "wkg_toolchain_repository")
load("//wit:defs.bzl", "wasi_wit_dependencies")
load("//wit/private:wasi_p3_deps.bzl", "wasi_wit_p3_dependencies")

# =============================================================================
# UNIFIED BUNDLE CONFIGURATION
# =============================================================================
# Use wasm_component_bundle.configure() to set up all toolchains from a
# pre-validated version bundle. This is the recommended approach.
#
# Example usage in MODULE.bazel:
#   wasm_bundle = use_extension("@rules_wasm_component//wasm:extensions.bzl", "wasm_component_bundle")
#   wasm_bundle.configure(bundle = "stable-2025-12")
#   use_repo(wasm_bundle, "wasm_tools_toolchains", "wasmtime_toolchain", ...)
# =============================================================================

def _wasm_component_bundle_impl(module_ctx):
    """Implementation of unified bundle configuration extension.

    This sets up all toolchains using versions from a pre-validated bundle,
    ensuring compatibility between tools.
    """
    bundle_name = ""

    # Get bundle configuration from tags
    for mod in module_ctx.modules:
        for tag in mod.tags.configure:
            if tag.bundle:
                bundle_name = tag.bundle

    # Create all toolchain repositories with bundle parameter
    # The bundle parameter tells each repository to read versions from
    # checksums/toolchain_bundles.json instead of using hardcoded defaults

    # Core WASM tools (wasm-tools, wac, wit-bindgen)
    wasm_toolchain_repository(
        name = "wasm_tools_toolchains",
        bundle = bundle_name,
        strategy = "download",
    )

    # Wasmtime runtime (includes wizer as of v39.0.0)
    wasmtime_repository(
        name = "wasmtime_toolchain",
        bundle = bundle_name,
        strategy = "download",
    )

    # WKG package manager
    wkg_toolchain_repository(
        name = "wkg_toolchain",
        bundle = bundle_name,
        strategy = "download",
    )

    # TinyGo for Go components
    tinygo_toolchain_repository(
        name = "tinygo_toolchain",
        bundle = bundle_name,
    )

    # WASI SDK for C/C++ components
    wasi_sdk_repository(
        name = "wasi_sdk",
        bundle = bundle_name,
        strategy = "download",
    )

    # C/C++ component toolchain
    cpp_component_toolchain_repository(
        name = "cpp_component_toolchain",
        bundle = bundle_name,
        strategy = "download",
    )

    # JCO for JavaScript components
    jco_toolchain_repository(
        name = "jco_toolchain",
        bundle = bundle_name,
    )

    # Binaryen for wasm-opt optimization
    binaryen_repository(
        name = "binaryen_toolchain",
        bundle = bundle_name,
    )

    # WASI WIT definitions
    wasi_wit_dependencies()

# Unified bundle configuration extension
wasm_component_bundle = module_extension(
    implementation = _wasm_component_bundle_impl,
    tag_classes = {
        "configure": tag_class(
            attrs = {
                "bundle": attr.string(
                    doc = """Toolchain bundle name from checksums/toolchain_bundles.json.

Available bundles:
- stable-2025-12: Full toolchain with all languages (default)
- minimal: Just wasm-tools, wit-bindgen, wasmtime for Rust-only builds
- composition: Tools for component composition workflows (adds wac, wkg)

Using a bundle ensures all tool versions are compatible with each other.""",
                    default = "stable-2025-12",
                ),
            },
        ),
    },
    doc = """Unified WebAssembly toolchain configuration using version bundles.

This extension sets up all WASM toolchains using pre-validated version
combinations from checksums/toolchain_bundles.json.

Example:
    wasm_bundle = use_extension("@rules_wasm_component//wasm:extensions.bzl", "wasm_component_bundle")
    wasm_bundle.configure(bundle = "stable-2025-12")
    use_repo(wasm_bundle, "wasm_tools_toolchains", "wasmtime_toolchain", ...)
""",
)

def _wasm_toolchain_extension_impl(module_ctx):
    """Implementation of wasm_toolchain module extension"""

    registrations = {}

    # Collect all toolchain registrations
    for mod in module_ctx.modules:
        for registration in mod.tags.register:
            registrations[registration.name] = registration

    # Create toolchain repositories
    for name, registration in registrations.items():
        wasm_toolchain_repository(
            name = name + "_toolchains",
            strategy = registration.strategy,
            version = registration.version,
            git_commit = registration.git_commit,
            wasm_tools_commit = registration.wasm_tools_commit,
            wac_commit = registration.wac_commit,
            wit_bindgen_commit = registration.wit_bindgen_commit,
            wrpc_commit = registration.wrpc_commit,
            wasm_tools_url = registration.wasm_tools_url,
            wac_url = registration.wac_url,
            wit_bindgen_url = registration.wit_bindgen_url,
            wrpc_url = registration.wrpc_url,
        )

    # If no registrations, create default system toolchain (uses latest from checksums registry)
    if not registrations:
        wasm_toolchain_repository(
            name = "wasm_tools_toolchains",
            strategy = "download",
            version = "",  # Empty = use latest from checksums registry
            git_commit = "main",
            wasm_tools_commit = "",
            wac_commit = "",
            wit_bindgen_commit = "",
            wrpc_commit = "",
            wasm_tools_url = "",
            wac_url = "",
            wit_bindgen_url = "",
            wrpc_url = "",
        )

# Module extension for WASM toolchain
wasm_toolchain = module_extension(
    implementation = _wasm_toolchain_extension_impl,
    tag_classes = {
        "register": tag_class(
            attrs = {
                "name": attr.string(
                    doc = "Name for this toolchain registration",
                    default = "wasm_tools",
                ),
                "strategy": attr.string(
                    doc = "Tool acquisition strategy: 'download' (prebuilt binaries from GitHub releases)",
                    default = "download",
                    values = ["download"],
                ),
                "version": attr.string(
                    doc = "Version to use (for download/build strategies). If empty, uses latest from checksums registry.",
                    default = "",
                ),
                "git_commit": attr.string(
                    doc = "Git commit/tag to build from (for build strategy) - fallback for all tools",
                    default = "main",
                ),
                "wasm_tools_commit": attr.string(
                    doc = "Git commit/tag for wasm-tools (overrides git_commit)",
                ),
                "wac_commit": attr.string(
                    doc = "Git commit/tag for wac (overrides git_commit)",
                ),
                "wit_bindgen_commit": attr.string(
                    doc = "Git commit/tag for wit-bindgen (overrides git_commit)",
                ),
                "wrpc_commit": attr.string(
                    doc = "Git commit/tag for wrpc (overrides git_commit)",
                ),
                "wasm_tools_url": attr.string(
                    doc = "Custom download URL for wasm-tools (optional)",
                ),
                "wac_url": attr.string(
                    doc = "Custom download URL for wac (optional)",
                ),
                "wit_bindgen_url": attr.string(
                    doc = "Custom download URL for wit-bindgen (optional)",
                ),
                "wrpc_url": attr.string(
                    doc = "Custom download URL for wrpc (optional)",
                ),
            },
        ),
    },
)

def _wasi_sdk_extension_impl(module_ctx):
    """Implementation of wasi_sdk module extension"""

    registrations = {}

    # Collect all SDK registrations
    for mod in module_ctx.modules:
        for registration in mod.tags.register:
            registrations[registration.name] = registration

    # Create SDK repositories
    for name, registration in registrations.items():
        wasi_sdk_repository(
            name = name + "_sdk",
            strategy = registration.strategy,
            version = registration.version,
            url = registration.url,
        )

    # If no registrations, create default system SDK
    if not registrations:
        wasi_sdk_repository(
            name = "wasi_sdk",
            strategy = "download",
            version = "27",
        )

# Module extension for WASI SDK
wasi_sdk = module_extension(
    implementation = _wasi_sdk_extension_impl,
    tag_classes = {
        "register": tag_class(
            attrs = {
                "name": attr.string(
                    doc = "Name for this SDK registration",
                    default = "wasi",
                ),
                "strategy": attr.string(
                    doc = "SDK acquisition strategy: 'download'",
                    default = "download",
                    values = ["download"],
                ),
                "version": attr.string(
                    doc = "Version to use (for download strategy)",
                    default = "27",
                ),
                "url": attr.string(
                    doc = "Custom download URL for WASI SDK (optional)",
                ),
                "wasi_sdk_root": attr.string(
                    doc = "Path to system WASI SDK (for system strategy)",
                ),
            },
        ),
    },
)

def _wkg_extension_impl(module_ctx):
    """Implementation of wkg module extension"""

    registrations = {}

    # Collect all wkg registrations
    for mod in module_ctx.modules:
        for registration in mod.tags.register:
            registrations[registration.name] = registration

    # Create wkg repositories
    for name, registration in registrations.items():
        wkg_toolchain_repository(
            name = name + "_toolchain",
            strategy = registration.strategy,
            version = registration.version,
            url = registration.url,
            git_url = registration.git_url,
            git_commit = registration.git_commit,
        )

    # If no registrations, create default system toolchain (uses latest from checksums registry)
    if not registrations:
        wkg_toolchain_repository(
            name = "wkg_toolchain",
            strategy = "download",
            version = "",  # Empty = use latest from checksums registry
        )

# Module extension for wkg (WebAssembly Package Tools)
wkg = module_extension(
    implementation = _wkg_extension_impl,
    tag_classes = {
        "register": tag_class(
            attrs = {
                "name": attr.string(
                    doc = "Name for this wkg registration",
                    default = "wkg",
                ),
                "strategy": attr.string(
                    doc = "Tool acquisition strategy: 'download' (prebuilt binaries from GitHub releases)",
                    default = "download",
                    values = ["download"],
                ),
                "version": attr.string(
                    doc = "Version to use (for download/build strategies). If empty, uses latest from checksums registry.",
                    default = "",
                ),
                "url": attr.string(
                    doc = "Custom base URL for downloads (optional)",
                ),
                "git_url": attr.string(
                    doc = "Git repository URL for build strategy (optional)",
                ),
                "git_commit": attr.string(
                    doc = "Git commit/tag to build from (optional)",
                ),
            },
        ),
    },
)

def _jco_extension_impl(module_ctx):
    """Implementation of jco module extension"""

    registrations = {}

    # Collect all jco registrations
    for mod in module_ctx.modules:
        for registration in mod.tags.register:
            registrations[registration.name] = registration

    # Create jco repositories
    for name, registration in registrations.items():
        jco_toolchain_repository(
            name = name + "_toolchain",
            version = registration.version,
            node_version = getattr(registration, "node_version", "20.18.0"),
        )

    # If no registrations, create default toolchain (uses latest from checksums registry)
    if not registrations:
        jco_toolchain_repository(
            name = "jco_toolchain",
            version = "",  # Empty = use latest from checksums registry
            node_version = "",  # Empty = use latest from checksums registry
        )

# Module extension for jco (JavaScript Component Tools)
jco = module_extension(
    implementation = _jco_extension_impl,
    tag_classes = {
        "register": tag_class(
            attrs = {
                "name": attr.string(
                    doc = "Name for this jco registration",
                    default = "jco",
                ),
                "version": attr.string(
                    doc = "jco version to use. If empty, uses latest from checksums registry.",
                    default = "",
                ),
                "node_version": attr.string(
                    doc = "Node.js version for hermetic strategy. If empty, uses latest from checksums registry.",
                    default = "",
                ),
            },
        ),
    },
)

def _cpp_component_extension_impl(module_ctx):
    """Implementation of cpp_component module extension"""

    registrations = {}

    # Collect all C/C++ component registrations
    for mod in module_ctx.modules:
        for registration in mod.tags.register:
            registrations[registration.name] = registration

    # Create C/C++ component repositories
    for name, registration in registrations.items():
        cpp_component_toolchain_repository(
            name = name + "_toolchain",
            strategy = registration.strategy,
            wasi_sdk_version = registration.wasi_sdk_version,
        )

    # If no registrations, create default system toolchain
    if not registrations:
        cpp_component_toolchain_repository(
            name = "cpp_component_toolchain",
            strategy = "download",
            wasi_sdk_version = "27",
        )

# Module extension for C/C++ WebAssembly components
cpp_component = module_extension(
    implementation = _cpp_component_extension_impl,
    tag_classes = {
        "register": tag_class(
            attrs = {
                "name": attr.string(
                    doc = "Name for this C/C++ component registration",
                    default = "cpp_component",
                ),
                "strategy": attr.string(
                    doc = "Tool acquisition strategy: 'download' or 'build'",
                    default = "download",
                    values = ["download", "build"],
                ),
                "wasi_sdk_version": attr.string(
                    doc = "WASI SDK version to use",
                    default = "27",
                ),
            },
        ),
    },
)

def _tinygo_extension_impl(module_ctx):
    """Implementation of TinyGo module extension"""

    registrations = {}

    # Collect all TinyGo registrations
    for mod in module_ctx.modules:
        for registration in mod.tags.register:
            registrations[registration.name] = registration

    # Create TinyGo repositories
    for name, registration in registrations.items():
        tinygo_toolchain_repository(
            name = name + "_toolchain",
            tinygo_version = registration.tinygo_version,
        )

    # If no registrations, create default TinyGo toolchain (uses latest from checksums registry)
    if not registrations:
        tinygo_toolchain_repository(
            name = "tinygo_toolchain",
            tinygo_version = "",  # Empty = use latest from checksums registry
        )

# Module extension for TinyGo WASI Preview 2 WebAssembly components
tinygo = module_extension(
    implementation = _tinygo_extension_impl,
    tag_classes = {
        "register": tag_class(
            attrs = {
                "name": attr.string(
                    doc = "Name for this TinyGo registration",
                    default = "tinygo",
                ),
                "tinygo_version": attr.string(
                    doc = "TinyGo version to download and use. If empty, uses latest from checksums registry.",
                    default = "",
                ),
            },
        ),
    },
)

# Note: Standalone wizer extension removed - wizer is now part of wasmtime v39.0.0+
# Use wasmtime extension below and invoke via `wasmtime wizer` subcommand

def _wasmtime_extension_impl(module_ctx):
    """Implementation of Wasmtime module extension"""

    registrations = {}

    # Collect all Wasmtime registrations
    for mod in module_ctx.modules:
        for registration in mod.tags.register:
            registrations[registration.name] = registration

    # Create Wasmtime repositories
    for name, registration in registrations.items():
        wasmtime_repository(
            name = name + "_toolchain",
            version = registration.version,
            strategy = registration.strategy,
        )

    # If no registrations, create default Wasmtime toolchain (uses latest from checksums registry)
    if not registrations:
        wasmtime_repository(
            name = "wasmtime_toolchain",
            version = "",  # Empty = use latest from checksums registry
            strategy = "download",
        )

# Module extension for Wasmtime WebAssembly runtime
wasmtime = module_extension(
    implementation = _wasmtime_extension_impl,
    tag_classes = {
        "register": tag_class(
            attrs = {
                "name": attr.string(
                    doc = "Name for this Wasmtime registration",
                    default = "wasmtime",
                ),
                "version": attr.string(
                    doc = "Wasmtime version to install. If empty, uses latest from checksums registry.",
                    default = "",
                ),
                "strategy": attr.string(
                    doc = "Installation strategy: 'download' (download binary)",
                    default = "download",
                    values = ["download"],
                ),
            },
        ),
    },
)

def _wasi_wit_extension_impl(module_ctx):
    """Implementation of WASI WIT dependencies module extension"""

    # Load WASI WIT interface definitions for all modules that request them
    load_wasi = False
    load_p3 = False
    for mod in module_ctx.modules:
        for tag in mod.tags.init:
            load_wasi = True
            if tag.include_p3:
                load_p3 = True

    if load_wasi:
        wasi_wit_dependencies()
    if load_p3:
        wasi_wit_p3_dependencies()

# Module extension for WASI WIT interface definitions
wasi_wit = module_extension(
    implementation = _wasi_wit_extension_impl,
    tag_classes = {
        "init": tag_class(
            attrs = {
                "include_p3": attr.bool(
                    doc = "Also load WASI P3 (0.3.0-rc) WIT definitions for async components",
                    default = False,
                ),
            },
            doc = "Initialize WASI WIT interface definitions",
        ),
    },
)

def _componentize_py_extension_impl(module_ctx):
    """Implementation of componentize-py module extension"""

    registrations = {}

    # Collect all componentize-py registrations
    for mod in module_ctx.modules:
        for registration in mod.tags.register:
            registrations[registration.name] = registration

    # Create componentize-py repositories
    for name, registration in registrations.items():
        componentize_py_toolchain_repository(
            name = name + "_toolchain",
            version = registration.version,
        )

    # If no registrations, create default toolchain
    if not registrations:
        componentize_py_toolchain_repository(
            name = "componentize_py_toolchain",
            version = "canary",
        )

# Module extension for componentize-py (Python WebAssembly components)
componentize_py = module_extension(
    implementation = _componentize_py_extension_impl,
    tag_classes = {
        "register": tag_class(
            attrs = {
                "name": attr.string(
                    doc = "Name for this componentize-py registration",
                    default = "componentize_py",
                ),
                "version": attr.string(
                    doc = "componentize-py version to use",
                    default = "canary",
                ),
            },
        ),
    },
)

def _binaryen_extension_impl(module_ctx):
    """Implementation of Binaryen module extension"""

    registrations = {}

    # Collect all binaryen registrations
    for mod in module_ctx.modules:
        for registration in mod.tags.register:
            registrations[registration.name] = registration

    # Create binaryen repositories
    for name, registration in registrations.items():
        binaryen_repository(
            name = name + "_toolchain",
            version = registration.version,
        )

    # If no registrations, create default toolchain
    if not registrations:
        binaryen_repository(
            name = "binaryen_toolchain",
            version = "129",
        )

# Module extension for Binaryen (wasm-opt optimization)
binaryen = module_extension(
    implementation = _binaryen_extension_impl,
    tag_classes = {
        "register": tag_class(
            attrs = {
                "name": attr.string(
                    doc = "Name for this Binaryen registration",
                    default = "binaryen",
                ),
                "version": attr.string(
                    doc = "Binaryen version to use",
                    default = "129",
                ),
            },
        ),
    },
)

def _meld_extension_impl(module_ctx):
    """Implementation of Meld module extension."""
    registrations = {}

    for mod in module_ctx.modules:
        for registration in mod.tags.register:
            registrations[registration.name] = registration

    for name, registration in registrations.items():
        meld_repository(
            name = name + "_toolchain",
            version = registration.version,
        )

    if not registrations:
        meld_repository(
            name = "meld_toolchain",
            version = "0.10.0",
        )

# Module extension for Meld (static component fusion)
meld = module_extension(
    implementation = _meld_extension_impl,
    tag_classes = {
        "register": tag_class(
            attrs = {
                "name": attr.string(
                    doc = "Name for this Meld registration",
                    default = "meld",
                ),
                "version": attr.string(
                    doc = "Meld version to use",
                    default = "0.10.0",
                ),
            },
        ),
    },
)

def _loom_extension_impl(module_ctx):
    """Implementation of Loom module extension."""
    registrations = {}

    for mod in module_ctx.modules:
        for registration in mod.tags.register:
            registrations[registration.name] = registration

    for name, registration in registrations.items():
        loom_repository(
            name = name + "_toolchain",
            version = registration.version,
        )

    if not registrations:
        loom_repository(
            name = "loom_toolchain",
            version = LOOM_DEFAULT_VERSION,
        )

# Module extension for Loom (WebAssembly component optimization)
loom = module_extension(
    implementation = _loom_extension_impl,
    tag_classes = {
        "register": tag_class(
            attrs = {
                "name": attr.string(
                    doc = "Name for this Loom registration",
                    default = "loom",
                ),
                "version": attr.string(
                    doc = "Loom version to use",
                    default = LOOM_DEFAULT_VERSION,
                ),
            },
        ),
    },
)

def _spar_extension_impl(module_ctx):
    """Implementation of the spar module extension."""
    registrations = {}

    for mod in module_ctx.modules:
        for registration in mod.tags.register:
            registrations[registration.name] = registration

    for name, registration in registrations.items():
        spar_repository(
            name = name + "_toolchain",
            version = registration.version,
        )

    if not registrations:
        spar_repository(
            name = "spar_toolchain",
            version = "0.10.0",
        )

# Module extension for spar (AADL architecture model -> WIT generation)
spar = module_extension(
    implementation = _spar_extension_impl,
    tag_classes = {
        "register": tag_class(
            attrs = {
                "name": attr.string(
                    doc = "Name for this spar registration",
                    default = "spar",
                ),
                "version": attr.string(
                    doc = "spar version to use",
                    default = "0.10.0",
                ),
            },
        ),
    },
)

def _witness_extension_impl(module_ctx):
    """Implementation of the witness module extension."""
    registrations = {}

    for mod in module_ctx.modules:
        for registration in mod.tags.register:
            registrations[registration.name] = registration

    for name, registration in registrations.items():
        witness_repository(
            name = name + "_toolchain",
            version = registration.version,
        )

    if not registrations:
        witness_repository(
            name = "witness_toolchain",
            version = "0.22.0",
        )

# Module extension for witness (MC/DC branch coverage for WASM core modules)
witness = module_extension(
    implementation = _witness_extension_impl,
    tag_classes = {
        "register": tag_class(
            attrs = {
                "name": attr.string(
                    doc = "Name for this witness registration",
                    default = "witness",
                ),
                "version": attr.string(
                    doc = "witness version to use",
                    default = "0.22.0",
                ),
            },
        ),
    },
)

def _synth_extension_impl(module_ctx):
    """Implementation of the synth module extension."""
    registrations = {}

    for mod in module_ctx.modules:
        for registration in mod.tags.register:
            registrations[registration.name] = registration

    for name, registration in registrations.items():
        synth_repository(
            name = name + "_toolchain",
            version = registration.version,
        )

    if not registrations:
        synth_repository(
            name = "synth_toolchain",
            version = "0.6.0",
        )

# Module extension for synth (WebAssembly-to-ARM ahead-of-time compiler)
synth = module_extension(
    implementation = _synth_extension_impl,
    tag_classes = {
        "register": tag_class(
            attrs = {
                "name": attr.string(
                    doc = "Name for this synth registration",
                    default = "synth",
                ),
                "version": attr.string(
                    doc = "synth version to use",
                    default = "0.6.0",
                ),
            },
        ),
    },
)
