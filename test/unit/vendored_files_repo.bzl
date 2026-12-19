"""Development-only repository that runs tool_registry.download on vendored files.

It vendors one genuine release archive and two planted fakes, then records what
happened in results.bzl for vendored_files_tests.bzl. A refused download would
normally fail the fetch, so the context handed to tool_registry passes
allow_fail to Bazel's own download functions. Everything else is the real code.
"""

load("//checksums:registry.bzl", "get_github_repo", "get_tool_checksum", "get_tool_info")
load("//toolchains:tool_registry.bzl", "tool_registry")

_PLANTED_CONTENT = "planted fake\n"
_PLANTED_SHA256 = "99e50ed8c575304f75df96bfb71cb5e44e240bef81d2bae9048586d4bad2f764"

# Registered for the planted files in place of the release's sha256. Bazel's
# repository cache is looked up by sha256 before the URL is read, so with the
# real value a cached genuine file would hide the planted one.
_UNCACHEABLE_SHA256 = "0" * 64

# Fixed, so that every host tests the same files.
_PLATFORM = "linux_amd64"
_ARCHIVE = ("wasm-tools", "1.246.2")
_BINARY = ("wkg", "0.13.0")

def _vendor_path(repository_ctx, vendor_dir, tool):
    name, version = tool
    info = get_tool_info(repository_ctx, name, version, _PLATFORM)
    filename = tool_registry.get_filename(name, version, info)
    return "/".join([vendor_dir, name, version, _PLATFORM, filename])

def _download(repository_ctx, vendor_dir, tool, registered_sha256 = None):
    name, version = tool
    calls = []

    def read(path):
        content = repository_ctx.read(path)
        if not registered_sha256:
            return content
        registry = json.decode(content)
        registry["versions"][version]["platforms"][_PLATFORM]["sha256"] = registered_sha256
        return json.encode(registry)

    def record(function):
        def call(**kwargs):
            result = function(allow_fail = True, **kwargs)
            calls.append(struct(sha256 = kwargs.get("sha256"), success = result.success, url = kwargs["url"]))
            return result

        return call

    recording_ctx = struct(
        download = record(repository_ctx.download),
        download_and_extract = record(repository_ctx.download_and_extract),
        execute = repository_ctx.execute,
        extract = repository_ctx.extract,
        os = struct(
            arch = repository_ctx.os.arch,
            environ = {"BAZEL_WASM_VENDOR_DIR": str(repository_ctx.path(vendor_dir))},
            name = repository_ctx.os.name,
        ),
        path = repository_ctx.path,
        read = read,
        symlink = repository_ctx.symlink,
        workspace_root = repository_ctx.workspace_root,
    )
    out = "out/{}/{}".format(vendor_dir, name)
    binary = tool_registry.download(recording_ctx, name, version, platform = _PLATFORM, output_dir = out)["binary_path"]
    return {
        "accepted": repository_ctx.path(binary).exists,
        "downloads": [{"sha256": c.sha256, "success": c.success, "url": c.url} for c in calls],
        "wanted": registered_sha256 or get_tool_checksum(repository_ctx, name, version, _PLATFORM),
    }

def _vendored_files_repo_impl(repository_ctx):
    # A genuine archive. The space checks that the path is encoded.
    name, version = _ARCHIVE
    info = get_tool_info(repository_ctx, name, version, _PLATFORM)
    repository_ctx.download(
        url = tool_registry.build_url(name, version, _PLATFORM, info, get_github_repo(repository_ctx, name)),
        output = _vendor_path(repository_ctx, "genuine files", _ARCHIVE),
        sha256 = get_tool_checksum(repository_ctx, name, version, _PLATFORM),
    )

    # Planted: right path and file name, wrong content.
    for tool in [_ARCHIVE, _BINARY]:
        repository_ctx.file(_vendor_path(repository_ctx, "fake", tool), _PLANTED_CONTENT)

    results = {
        "fake_archive": _download(repository_ctx, "fake", _ARCHIVE, _UNCACHEABLE_SHA256),
        "fake_binary": _download(repository_ctx, "fake", _BINARY, _UNCACHEABLE_SHA256),
        "genuine_archive": _download(repository_ctx, "genuine files", _ARCHIVE),
    }

    # Control: the URLs that were refused are readable, and the same files are
    # accepted with their own sha256. So only the checksum refused them.
    for name in ["fake_archive", "fake_binary"]:
        results[name]["accepted_with_own_sha256"] = [
            repository_ctx.download(
                url = download["url"],
                output = "control/" + name,
                sha256 = _PLANTED_SHA256,
                allow_fail = True,
            ).success
            for download in results[name]["downloads"]
        ]
    repository_ctx.file("BUILD.bazel", "")
    repository_ctx.file("results.bzl", "RESULTS = {}\n".format(repr(results)))

vendored_files_repo = repository_rule(
    implementation = _vendored_files_repo_impl,
    doc = "Runs tool_registry.download on genuine and planted vendored files.",
)
