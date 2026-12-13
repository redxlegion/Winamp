#!/usr/bin/env python3
"""Runs clang-tidy over the sources of the port.

The build of the player is a build of two kinds of mac at once, and the
compiler of clang-tidy takes one kind of them at a time, so the commands
of the build are made into ones of one kind here.  The path of the sdk of
the system is added too, for the compiler of clang-tidy does not know it.

    python3 BuildTools/clang-tidy.py build [path ...]

The paths are the ones of the files that are looked at; without any of
them every file of the build is looked at.
"""

import argparse
import concurrent.futures
import json
import os
import shlex
import shutil
import subprocess
import sys

# the files of the port and the tests of it; the parts of the tree that
# come from the outside are left alone
SOURCES = (
    "Src/Winamp/",
    "Src/macapp/",
    "Src/Plugins/SDK/",
    "Src/Wasabi/bfc/",
    "Src/Wasabi/api/",
    "tests/",
)


def commands(path):
    """The commands of the build, with one kind of mac in them."""
    database = os.path.join(path, "compile_commands.json")
    if not os.path.exists(database):
        sys.exit("the build has no commands in it: %s is missing" % database)

    with open(database) as handle:
        entries = json.load(handle)

    sdk = subprocess.run(
        ["xcrun", "--show-sdk-path"], capture_output=True, text=True, check=True
    ).stdout.strip()

    out = []
    for entry in entries:
        args = shlex.split(entry["command"]) if "command" in entry else entry["arguments"]

        # the second kind of mac is left out, for the compiler takes one
        new = []
        seen = False
        skip = False
        for arg in args:
            if skip:
                skip = False
                continue
            if arg == "-arch":
                if seen:
                    skip = True
                    continue
                seen = True
            new.append(arg)

        new += ["-isysroot", sdk, "-target", "arm64-apple-macosx11.0"]
        out.append((entry["file"], new))

    return out


def tidy(binary, path, arguments):
    """The diagnostics of one file."""
    # the compiler of the build is the first thing of the command, and the
    # flags of it come after the name of the file
    flags = []
    skip = False
    for flag in arguments[1:] if arguments else []:
        if skip:
            skip = False
            continue
        if flag == "-c":
            continue
        if flag == "-o":
            skip = True
            continue
        if flag == path:
            continue
        flags.append(flag)

    try:
        done = subprocess.run(
            [binary, "--quiet", path, "--", *flags],
            stdout=subprocess.PIPE,
            stderr=subprocess.STDOUT,
            text=True,
            timeout=600,
        )
    except subprocess.TimeoutExpired:
        return ["%s: the check of the file took too long" % path]

    # the diagnostics of the check come out of the one that is out
    lines = []
    for line in done.stdout.splitlines():
        if ": warning:" in line or ": error:" in line:
            lines.append(line)

    return lines


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("build", help="the directory of the build")
    parser.add_argument("paths", nargs="*", help="the files that are looked at")
    parser.add_argument("--binary", default="clang-tidy", help="the clang-tidy of the check")
    parser.add_argument("--jobs", type=int, default=os.cpu_count() or 4)
    parser.add_argument("--all", action="store_true", help="every file of the build")
    options = parser.parse_args()

    binary = shutil.which(options.binary)
    if not binary:
        sys.exit("clang-tidy is not in the path: %s" % options.binary)

    entries = commands(options.build)

    wanted = []
    root = os.getcwd()
    for name, arguments in entries:
        if options.paths:
            if not any(path in name for path in options.paths):
                continue
        else:
            relative = os.path.relpath(name, root)
            if not options.all and not relative.startswith(SOURCES):
                continue
        wanted.append((name, arguments))

    if not wanted:
        sys.exit("there are no files to look at")

    print("clang-tidy looks at %d files" % len(wanted))

    found = 0
    with concurrent.futures.ThreadPoolExecutor(max_workers=options.jobs) as pool:
        jobs = [pool.submit(tidy, binary, name, arguments) for name, arguments in wanted]
        for job in concurrent.futures.as_completed(jobs):
            lines = job.result()
            for line in lines:
                print(line)
            found += len(lines)

    print("%d diagnostics" % found)
    return 1 if found else 0


if __name__ == "__main__":
    sys.exit(main())
