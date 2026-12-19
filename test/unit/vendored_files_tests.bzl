"""Vendored files must match the sha256 in //checksums/tools."""

load("@bazel_skylib//lib:unittest.bzl", "asserts", "unittest")
load("@vendored_files_test//:results.bzl", "RESULTS")

def _check_download(env, name, success):
    """Asserts one file:// download with our sha256 and the given outcome."""
    result = RESULTS[name]
    asserts.equals(env, 1, len(result["downloads"]), name + ": number of checked downloads")
    for download in result["downloads"]:
        asserts.true(env, download["url"].startswith("file:///"), name + ": not taken from the directory: " + download["url"])
        asserts.equals(env, result["wanted"], download["sha256"], name + ": sha256")
        asserts.equals(env, success, download["success"], name + ": download succeeded")
    asserts.equals(env, success, result["accepted"], name + ": tool is in place")

def _genuine_test_impl(ctx):
    env = unittest.begin(ctx)
    _check_download(env, "genuine_archive", True)
    return unittest.end(env)

_genuine_test = unittest.make(_genuine_test_impl)

def _fake_test_impl(ctx):
    env = unittest.begin(ctx)
    for name in ["fake_archive", "fake_binary"]:
        _check_download(env, name, False)
        asserts.equals(env, [True], RESULTS[name]["accepted_with_own_sha256"], name + ": control")
    return unittest.end(env)

_fake_test = unittest.make(_fake_test_impl)

def vendored_files_test_suite(name):
    """Creates the vendored-file tests.

    Args:
        name: Name of the test suite.
    """
    unittest.suite(name, _genuine_test, _fake_test)
