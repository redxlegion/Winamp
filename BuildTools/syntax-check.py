#!/usr/bin/env python3
"""Check the syntax of files of the tree with the flags of the build.

The build writes down the command of the compiler for every file of it in
the file compile_commands.json.  This script takes those commands, leaves
out the part of them that makes the object file, and asks the compiler to
look at the source alone.  It is the quick way to see whether one file
stands up, without building all of the tree.

The tree has to be configured before, so that the file of the commands
exists:

    cmake --preset release

The script is then given the names of the files, and the ones that end
with them are looked at:

    python3 BuildTools/syntax-check.py skin_window.mm main.mm

The whole tree is looked at when no name is given.  The exit code is
zero when every file was free of errors.
"""

import json
import os
import re
import subprocess
import sys

# the tree of the build and the file of the commands of the compiler
ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
BUILD = os.path.join(ROOT, "build")
COMMANDS = os.path.join(BUILD, "compile_commands.json")


def main(argv):
    if not os.path.exists(COMMANDS):
        print(f"the commands of the compiler are not there: {COMMANDS}")
        print("configure the tree first: cmake --preset release")
        return 2

    with open(COMMANDS) as handle:
        database = json.load(handle)

    wanted = argv[1:]
    checked = 0
    failed = 0
    warned = 0

    for entry in database:
        path = entry["file"]
        if wanted and not any(path.endswith(name) for name in wanted):
            continue

        # the object file is not made, the source is only looked at
        command = re.sub(r" -o \S+", "", entry["command"])
        command = command.replace(" -c ", " ")
        command += " -fsyntax-only"

        process = subprocess.run(
            command, shell=True, cwd=entry["directory"],
            capture_output=True, text=True,
        )

        name = os.path.relpath(path, ROOT)
        checked += 1

        if process.returncode:
            failed += 1
            print(f"FAIL {name}")
            print(process.stderr.strip()[:4000])
            continue

        warnings = [line for line in process.stderr.splitlines() if "warning:" in line]
        if warnings:
            warned += len(warnings)
            print(f"warn {name} ({len(warnings)} warnings)")
            for line in warnings[:20]:
                print("   ", line.strip())
        else:
            print(f"ok   {name}")

    print(f"{checked} files looked at, {failed} of them failed, {warned} warnings")
    return 1 if failed else 0


if __name__ == "__main__":
    sys.exit(main(sys.argv))
