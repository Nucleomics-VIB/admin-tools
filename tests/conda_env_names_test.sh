#!/usr/bin/env bash

# script: conda_env_names_test.sh
# check the conda env names of the two manager tools (#10)
# 1. NCDataMngr/environment.yaml has 'name: NCDataMngr_env'
# 2. NCProjectMngr/environment.yaml has 'name: NCProjectMngr_env'
# 3. the two names differ
# 4. no tracked file holds the typo 'NDCDataMngr'
# usage: tests/conda_env_names_test.sh [root]
#   root: folder that holds NCDataMngr/ and NCProjectMngr/ (default: this repo)
#   with a root, check 4 reads only the two yaml files
#
# Stephane Plaisance (VIB Nucleomics Core) 2026-12-20; v1.0
# visit our Git: https://github.com/Nucleomics-VIB

set -u
repo=$(cd "$(dirname "$0")/.." && pwd)
root=${1:-$repo}

fail=0
ok()  { echo "ok   $1"; }
bad() { echo "FAIL $1"; fail=1; }
check() { # check <label> <expected> <got>
    if [ "$2" == "$3" ]; then ok "$1"; else bad "$1: expected '$2', got '$3'"; fi
}
envname() { sed -n 's/^name:[[:space:]]*//p' "$1" | head -n 1 | tr -d '[:space:]'; }

d=$(envname "${root}/NCDataMngr/environment.yaml")
p=$(envname "${root}/NCProjectMngr/environment.yaml")

check "NCDataMngr env name" NCDataMngr_env "${d}"
check "NCProjectMngr env name" NCProjectMngr_env "${p}"
if [ -n "${d}" ] && [ "${d}" != "${p}" ]; then ok "the two env names differ"; else bad "the two env names are the same or empty: '${d}' '${p}'"; fi

if [ "${root}" == "${repo}" ] && git -C "${repo}" rev-parse --git-dir >/dev/null 2>&1; then
    hits=$(git -C "${repo}" grep -l 'NDCDataMngr' -- . ':!tests/conda_env_names_test.sh' | tr '\n' ' ')
else
    hits=$(grep -l 'NDCDataMngr' "${root}"/NCDataMngr/environment.yaml "${root}"/NCProjectMngr/environment.yaml 2>/dev/null | tr '\n' ' ')
fi
check "no file holds the typo NDCDataMngr" "" "${hits}"

if [ "${fail}" -eq 0 ]; then echo "PASS: all checks"; else echo "FAIL: see above"; fi
exit "${fail}"
