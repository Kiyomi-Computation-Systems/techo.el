"""Write a directory to a tar, without the builder's user names or ids.

Usage: make-tar.py TARBALL DIRECTORY, run from DIRECTORY's parent.
"""

import sys
import tarfile


def anonymous(entry):
    entry.uid = entry.gid = 0
    entry.uname = entry.gname = ""
    return entry


def main():
    tarball, directory = sys.argv[1:]
    # GNU format: package.el needs no pax headers.
    with tarfile.open(tarball, "w", format=tarfile.GNU_FORMAT) as tar:
        tar.add(directory, filter=anonymous)


if __name__ == "__main__":
    main()
