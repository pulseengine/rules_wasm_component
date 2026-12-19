"""Security advisories that affect the wasmtime versions a user can select.

Ranges are copied from the RustSec entries of 2026-12-17:
https://rustsec.org/advisories/RUSTSEC-2026-0691.html (and -0692, -0693).
"""

# The version the warning recommends. Keep it patched for every entry below.
WASMTIME_FIXED_VERSION = "51.0.2"

# introduced: first affected version; None means every older version is affected.
# patched_lines: release line (major, minor) -> first patched patch release.
# patched_from: every version from here on is patched.
_ADVISORIES = [
    struct(
        id = "RUSTSEC-2026-0691",
        introduced = None,
        patched_lines = {(36, 0): 25, (48, 0): 12, (50, 0): 5},
        patched_from = (51, 0, 2),
    ),
    struct(
        id = "RUSTSEC-2026-0692",
        introduced = (46, 0, 0),
        patched_lines = {(48, 0): 12, (50, 0): 5},
        patched_from = (51, 0, 2),
    ),
    struct(
        id = "RUSTSEC-2026-0693",
        introduced = None,
        patched_lines = {(36, 0): 25, (48, 0): 12, (50, 0): 5},
        patched_from = (51, 0, 2),
    ),
]

def _parse_version(version):
    """Parses "X.Y.Z" into a tuple of ints, or returns None."""
    parts = version.split(".")
    if len(parts) != 3 or not all([p.isdigit() for p in parts]):
        return None
    return tuple([int(p) for p in parts])

def wasmtime_advisories(version):
    """Returns the ids of the known advisories that affect a wasmtime version.

    Args:
        version: A wasmtime release version, "X.Y.Z".

    Returns:
        A list of advisory ids; empty if none applies. None if the version is
        not "X.Y.Z" and so cannot be checked.
    """
    parsed = _parse_version(version)
    if parsed == None:
        return None

    affected = []
    for advisory in _ADVISORIES:
        if advisory.introduced and parsed < advisory.introduced:
            continue
        if parsed >= advisory.patched_from:
            continue
        first_patched = advisory.patched_lines.get(parsed[:2])
        if first_patched != None and parsed[2] >= first_patched:
            continue
        affected.append(advisory.id)
    return affected

def wasmtime_advisory_warning(version):
    """Returns the warning to print for a selected wasmtime version, or None.

    Args:
        version: The selected wasmtime version.

    Returns:
        The warning text, or None if the version needs no warning.
    """
    ids = wasmtime_advisories(version)
    if ids == None:
        return "WARNING: cannot check wasmtime version '{}' against known security advisories".format(version)
    if not ids:
        return None
    return "WARNING: wasmtime {} is affected by {}. Use {} or later.".format(
        version,
        ", ".join(ids),
        WASMTIME_FIXED_VERSION,
    )
