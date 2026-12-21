#!/usr/bin/env bash

# script: no_tracked_sqlite_test.sh
# aim: fail when git tracks a SQLite database file (#31)
# the tools make their database from the dump with CreateEmptyDB
# a tracked database file drifts from the dump (older table design)
# a file counts as a database when its first 16 bytes are 'SQLite format 3' and a null byte
# usage: tests/no_tracked_sqlite_test.sh (from any folder)
# exit: 0 pass, 1 fail (the file names are printed)
#
# Stephane Plaisance (VIB Nucleomics Core) 2026-12-21; v1.0
# visit our Git: https://github.com/Nucleomics-VIB

set -u
cd "$(dirname "$0")/.." || exit 1

magic=$(printf 'SQLite format 3\000' | od -An -tx1 | tr -d ' \n')
found=0
while IFS= read -r -d '' f; do
    [ -f "${f}" ] || continue
    head=$(head -c 16 "${f}" | od -An -tx1 | tr -d ' \n')
    if [ "${head}" = "${magic}" ]; then
        echo "FAIL: git tracks a SQLite database: ${f}"
        found=1
    fi
done < <(git ls-files -z)

if [ "${found}" -eq 1 ]; then
    echo "FAIL: remove it with 'git rm' and make it with CreateEmptyDB"
    exit 1
fi
echo "PASS: git tracks no SQLite database file"
exit 0
