#!/usr/bin/env python3
"""Run the planted controls in ci-controls.toml (pulseengine/plant format).

For each control, in a scratch copy of the repository (the working tree is
never touched):
  1. run the check unplanted: it must pass, otherwise a red baseline would
     make the planted run prove nothing;
  2. overlay the `plant` directory onto the copy and run the check again: it
     must fail (`expect = "fail"`), and its output must match
     `stderr_or_stdout_matches` when given.
Exits non-zero when any control's check stays green on its planted input, or
when the manifest lists no control at all. After each control its copy's Bazel
output folder is deleted, unless the repository uses the same one, and the free
disk space is printed; with less than 5 GB free no control is started.
`--only ID` runs one control (for a CI job that has that control's tools); an
unknown ID fails.
"""
import pathlib
import re
import shlex
import shutil
import subprocess
import sys
import tempfile

try:
    import tomllib
except ImportError:  # Python < 3.11
    sys.exit("run_ci_controls.py needs Python 3.11+ (tomllib)")

ROOT = pathlib.Path(__file__).resolve().parents[2]
MIN_FREE_GB = 5
SKIP = shutil.ignore_patterns(".git", "bazel-*", "node_modules", "target")


def run(cmd, cwd):
    p = subprocess.run(shlex.split(cmd), cwd=cwd, capture_output=True, text=True)
    return p.returncode, p.stdout + p.stderr


def free_gb():
    """The smaller free space of the home folder (Bazel's output) and the temporary folder (the copy)."""
    return min(shutil.disk_usage(p).free for p in (pathlib.Path.home(), tempfile.gettempdir())) / 1e9


def output_base(cwd):
    _, out = run("bazel --max_idle_secs=5 info output_base", cwd)
    return (out.splitlines() or [""])[0]


def delete_output(base, copy):
    """Delete Bazel's output folder of the scratch copy, and nothing else. Returns an error or None."""
    base = pathlib.Path(base)
    # Bazel names the folder after the workspace (32 hex digits) and writes the workspace's path into it.
    if not base.is_absolute() or base.is_symlink() or not re.fullmatch(r"[0-9a-f]{32}", base.name):
        return f"not a Bazel output folder: '{base}'"
    try:
        owner = (base / "DO_NOT_BUILD_HERE").read_text().strip()
    except OSError as e:
        return f"not a Bazel output folder: {e}"
    if not owner or pathlib.Path(owner).resolve() != copy.resolve():
        return f"{base} belongs to '{owner}', not to {copy}"
    # Bazel's own command, because the folder contains write-protected files.
    code, out = run("bazel --max_idle_secs=5 clean --expunge", copy)
    if code != 0 or base.exists():
        return f"{base} is still there (exit {code}):\n{out}"
    return None


def main():
    controls = tomllib.loads((ROOT / "ci-controls.toml").read_text()).get("control", [])
    if "--only" in sys.argv:
        only = sys.argv[sys.argv.index("--only") + 1]
        if only not in {c["id"] for c in controls}:
            sys.exit(f"FAIL  --only {only}: no such control in ci-controls.toml")
        controls = [c for c in controls if c["id"] == only]
    if not controls:
        sys.exit("FAIL  ci-controls.toml lists no control: nothing was compared")
    failures = 0
    print(f"free disk space: {free_gb():.1f} GB")
    for c in controls:
        if free_gb() < MIN_FREE_GB:
            sys.exit(f"STOP  {c['id']} was not run: {free_gb():.1f} GB disk space free, {MIN_FREE_GB} GB needed")
        if c.get("expect", "fail") != "fail":
            sys.exit(f"FAIL  {c['id']}: only expect = \"fail\" is supported")
        with tempfile.TemporaryDirectory() as d:
            copy = pathlib.Path(d) / "repo"
            shutil.copytree(ROOT, copy, ignore=SKIP, symlinks=True)
            try:
                code, out = run(c["run"], copy)
                if code != 0:
                    print(f"FAIL  {c['id']}: baseline is already red (exit {code}):\n{out}")
                    failures += 1
                    continue
                shutil.copytree(ROOT / c["plant"], copy, dirs_exist_ok=True)
                code, out = run(c["run"], copy)
                pattern = c.get("stderr_or_stdout_matches")
                if code == 0:
                    print(f"FAIL  {c['id']}: '{c['check']}' stayed green on the planted input")
                    failures += 1
                elif pattern and not re.search(pattern, out):
                    print(f"FAIL  {c['id']}: planted run failed, but not with /{pattern}/:\n{out}")
                    failures += 1
                else:
                    print(f"ok    {c['id']}: '{c['check']}' passes the baseline and rejects the plant (exit {code})")
            finally:
                sys.stdout.flush()
                if c["run"].startswith("bazel "):
                    base, shared = output_base(copy), output_base(ROOT)
                    if base == shared and pathlib.Path(base).is_absolute():
                        # setup-bazel gives all workspaces one fixed folder: nothing here belongs to the copy.
                        print("the output folder is shared with the repository: not deleted")
                    elif error := delete_output(base, copy):
                        print(f"FAIL  {c['id']}: the output folder of the copy was not deleted: {error}")
                        failures += 1
                print(f"free disk space after {c['id']}: {free_gb():.1f} GB", flush=True)
    sys.exit(1 if failures else 0)


if __name__ == "__main__":
    main()
