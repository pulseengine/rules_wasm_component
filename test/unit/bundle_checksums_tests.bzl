"""Every bundle and default version must have a checksum, except jco (REQ-008, #810)."""

load("@bazel_skylib//lib:unittest.bzl", "asserts", "unittest")
load("@bundle_checksums_test//:results.bzl", "BUNDLES", "PLANTED_PROBLEMS", "PROBLEMS")

def _bundles_test_impl(ctx):
    env = unittest.begin(ctx)
    asserts.true(env, len(BUNDLES) > 1, "no bundles were checked")
    asserts.true(env, "language_extensions" in BUNDLES, "the default versions were not checked")
    asserts.equals(env, [], PROBLEMS)
    return unittest.end(env)

_bundles_test = unittest.make(_bundles_test_impl)

def _planted_test_impl(ctx):
    env = unittest.begin(ctx)
    asserts.equals(env, [
        "planted: no-such-tool 1.0.0: no file in checksums/tools",
        "planted: planted-empty 1.0.0: no sha256 for linux_amd64",
        "planted: planted-universal 1.0.0: no sha256 for universal",
        "planted: wasm-tools 0.0.0: version not in checksums/tools",
        "planted: wasmtime 51.0.2: no entry for planted_platform",
    ], PLANTED_PROBLEMS)
    return unittest.end(env)

_planted_test = unittest.make(_planted_test_impl)

def bundle_checksums_test_suite(name):
    """Creates the bundle checksum tests.

    Args:
        name: Name of the test suite.
    """
    unittest.suite(name, _bundles_test, _planted_test)
