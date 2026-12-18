"""Tests for //toolchains:wasmtime_advisories.bzl and the AOT version metadata."""

load("@bazel_skylib//lib:unittest.bzl", "analysistest", "asserts", "unittest")
load("//providers:providers.bzl", "WasmPrecompiledInfo")
load("//toolchains:tool_versions.bzl", "get_tool_version")
load(
    "//toolchains:wasmtime_advisories.bzl",
    "WASMTIME_FIXED_VERSION",
    "wasmtime_advisories",
    "wasmtime_advisory_warning",
)

_A = "RUSTSEC-2026-0691"
_B = "RUSTSEC-2026-0692"
_C = "RUSTSEC-2026-0693"

# version -> advisories that apply, including both sides of each boundary.
_EXPECTED = {
    "36.0.24": [_A, _C],
    "36.0.25": [],
    "37.0.0": [_A, _C],
    "39.0.1": [_A, _C],
    "43.0.1": [_A, _C],
    "45.9.9": [_A, _C],
    "46.0.0": [_A, _B, _C],
    "47.0.2": [_A, _B, _C],
    "48.0.11": [_A, _B, _C],
    "48.0.12": [],
    "49.0.0": [_A, _B, _C],
    "50.0.3": [_A, _B, _C],
    "50.0.4": [_A, _B, _C],
    "50.0.5": [],
    "51.0.1": [_A, _B, _C],
    "51.0.2": [],
    "52.0.0": [],
}

def _advisories_test_impl(ctx):
    env = unittest.begin(ctx)
    for version, ids in _EXPECTED.items():
        asserts.equals(env, ids, wasmtime_advisories(version), "wasmtime " + version)
    asserts.equals(env, None, wasmtime_advisories("dev"))
    return unittest.end(env)

_advisories_test = unittest.make(_advisories_test_impl)

def _warning_test_impl(ctx):
    env = unittest.begin(ctx)

    # Names every advisory and the fixed version.
    for version in ["39.0.1", "50.0.3", "51.0.1"]:
        warning = wasmtime_advisory_warning(version) or ""
        for expected in [version, WASMTIME_FIXED_VERSION] + _EXPECTED[version]:
            asserts.true(env, expected in warning, "{} not in warning for {}: '{}'".format(expected, version, warning))
    asserts.false(env, _B in (wasmtime_advisory_warning("39.0.1") or ""), "39.0.1 predates " + _B)

    # Stays quiet for patched versions.
    for version in ["36.0.25", "51.0.2", WASMTIME_FIXED_VERSION, get_tool_version("wasmtime")]:
        asserts.equals(env, None, wasmtime_advisory_warning(version))

    # A version that cannot be checked is reported, not passed over.
    asserts.true(env, "cannot check" in (wasmtime_advisory_warning("dev") or ""))
    return unittest.end(env)

_warning_test = unittest.make(_warning_test_impl)

def advisory_test_suite(name):
    """Creates the advisory unit tests.

    Args:
        name: Name of the test suite.
    """
    unittest.suite(name, _advisories_test, _warning_test)

def _precompiled_version_test_impl(ctx):
    env = analysistest.begin(ctx)
    info = analysistest.target_under_test(env)[WasmPrecompiledInfo]
    asserts.equals(env, get_tool_version("wasmtime"), info.wasmtime_version)
    return analysistest.end(env)

precompiled_version_test = analysistest.make(_precompiled_version_test_impl)
