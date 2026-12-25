"""Development-only repository that looks for versions without a checksum.

It compares //checksums:toolchain_bundles.json and the default versions of
//wasm:language_extensions.bzl with //checksums/tools and writes
what is missing to results.bzl for bundle_checksums_tests.bzl. It also checks a
planted bad bundle, so that the tests show the check can fail.
"""

load("//wasm:language_extensions.bzl", "language_default_versions")

# Installed by npm, without a hash from this repository (#810). The only exception.
_NPM_TOOLS = ["jco"]

# Each entry must be reported, in this order.
_PLANTED_BUNDLE = {
    "tested_platforms": ["linux_amd64", "planted_platform"],
    "tools": {
        "no-such-tool": "1.0.0",
        "planted-empty": "1.0.0",
        "planted-universal": "1.0.0",
        "wasm-tools": "0.0.0",
        "wasmtime": "51.0.2",
    },
}

_PLANTED_REGISTRIES = {
    "planted-empty": {"versions": {"1.0.0": {"platforms": {
        "linux_amd64": {"sha256": ""},
        "planted_platform": {"sha256": "0" * 64},
    }}}},
    "planted-universal": {"versions": {"1.0.0": {"platforms": {"universal": {"sha256": ""}}}}},
}

def _problem(registry, version, platform):
    """Returns why this version cannot be fetched for the platform, or None."""
    if not registry:
        return "no file in checksums/tools"
    entry = registry["versions"].get(version)
    if not entry:
        return "version not in checksums/tools"
    platforms = entry["platforms"]
    if "universal" in platforms:
        # One entry for every platform.
        platform = "universal"
    if platform not in platforms:
        return "no entry for " + platform
    if len(platforms[platform].get("sha256", "")) != 64:
        return "no sha256 for " + platform
    return None

def _problems(registries, name, bundle):
    found = []
    for tool, version in sorted(bundle["tools"].items()):
        if tool in _NPM_TOOLS and registries[tool]["versions"].get(version):
            continue
        for platform in bundle["tested_platforms"]:
            problem = _problem(registries.get(tool), version, platform)
            line = "{}: {} {}: {}".format(name, tool, version, problem)
            if problem and line not in found:
                found.append(line)
    return found

def _bundle_checksums_repo_impl(repository_ctx):
    bundles = json.decode(repository_ctx.read(Label("//checksums:toolchain_bundles.json")))["bundles"]
    defaults = language_default_versions()

    # npm fetches the default jco, and checksums/tools has no entry for it (#810).
    defaults.pop("jco")
    bundles["language_extensions"] = {
        "tested_platforms": ["darwin_amd64", "darwin_arm64", "linux_amd64", "linux_arm64", "windows_amd64"],
        "tools": defaults,
    }
    tools = {tool: None for bundle in bundles.values() + [_PLANTED_BUNDLE] for tool in bundle["tools"]}
    checksums = repository_ctx.path(Label("//checksums:toolchain_bundles.json")).dirname
    registries = {}
    for tool in tools:
        path = checksums.get_child("tools", tool + ".json")
        if path.exists:
            registries[tool] = json.decode(repository_ctx.read(path))

    problems = []
    for name, bundle in bundles.items():
        problems += _problems(registries, name, bundle)
    repository_ctx.file("BUILD.bazel", "")
    repository_ctx.file("results.bzl", "BUNDLES = {}\nPROBLEMS = {}\nPLANTED_PROBLEMS = {}\n".format(
        repr(bundles.keys()),
        repr(problems),
        repr(_problems(dict(registries, **_PLANTED_REGISTRIES), "planted", _PLANTED_BUNDLE)),
    ))

bundle_checksums_repo = repository_rule(
    implementation = _bundle_checksums_repo_impl,
    doc = "Lists the toolchain bundle versions that have no checksum.",
)
