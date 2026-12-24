"""Tests for the loom version check in //toolchains:loom_toolchain.bzl."""

load("@bazel_skylib//lib:unittest.bzl", "analysistest", "asserts", "unittest")
load("@bazel_skylib//rules:write_file.bzl", "write_file")
load("//toolchains:loom_toolchain.bzl", "LOOM_DEFAULT_VERSION", "LOOM_MIN_VERSION", "loom_toolchain", "loom_version_problem")
load("//toolchains:tool_versions.bzl", "get_tool_version")

_ACCEPTED = [LOOM_MIN_VERSION, LOOM_DEFAULT_VERSION, "1.7.1", "1.10.0", "2.0.0"]

# Both sides of the minimum, and versions that cannot be compared.
_REFUSED = ["0.3.0", "1.1.14", "1.5.4", "1.6.0", "1.6.9", "", "1.7", "latest", "1.7.0-rc1"]

def _loom_version_test_impl(ctx):
    env = unittest.begin(ctx)
    for version in _ACCEPTED:
        asserts.equals(env, None, loom_version_problem(version))
    for version in _REFUSED:
        problem = loom_version_problem(version) or ""
        for expected in ["loom before 1.7.0 is not supported", "'" + version + "'", LOOM_DEFAULT_VERSION]:
            asserts.true(env, expected in problem, "'{}' not in message for '{}': '{}'".format(expected, version, problem))
    asserts.equals(env, LOOM_DEFAULT_VERSION, get_tool_version("loom"))
    return unittest.end(env)

_loom_version_test = unittest.make(_loom_version_test_impl)

def _native_loom_test_impl(ctx):
    env = analysistest.begin(ctx)
    asserts.expect_failure(env, "loom.wasm is not supported as loom")
    return analysistest.end(env)

_native_loom_test = analysistest.make(_native_loom_test_impl, expect_failure = True)

def loom_version_test_suite(name):
    """The version check, and the refusal of loom.wasm.

    Args:
        name: Name of the test suite.
    """
    unittest.suite(name + "_versions", _loom_version_test)

    write_file(name = name + "_wasm", out = name + "/loom.wasm", content = [""], is_executable = True, tags = ["manual"])
    loom_toolchain(name = name + "_wasm_toolchain", loom = name + "/loom.wasm", tags = ["manual"])
    _native_loom_test(name = name + "_native", target_under_test = name + "_wasm_toolchain")

    native.test_suite(name = name, tests = [name + "_versions", name + "_native"])
