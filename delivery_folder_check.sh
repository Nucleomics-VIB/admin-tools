#!/bin/bash

# script: delivery_folder_check.sh
# check a Nextcloud delivery folder after a delivery (step 4 of #16)
# 1. the folder exists
# 2. it holds <expnum>_archive.tar.sha256 (any *_archive.tar.sha256 without expnum)
#    and 'sha256sum -c' passes inside the folder (skip with -n)
# 3. it holds no *_md5.txt and no *md5sum*.txt file
# 4. README.txt exists and says 'delivery README vX.Y' with X.Y >= 1.3
# prints one ok/FAIL line per check; read-only: it never changes the folder
# exit: 0 all checks pass, 1 a check fails, 2 usage error
# usage: delivery_folder_check.sh [-n|--no-verify-data] <delivery folder> [<expnum>]
#
# Stephane Plaisance (VIB Nucleomics Core) 2026-12-20; v1.0
# visit our Git: https://github.com/Nucleomics-VIB

set -eu

usage() {
    echo "Usage: $0 [-n|--no-verify-data] <delivery folder> [<expnum>]" >&2
    exit 2
}

verify=1
while [ "$#" -gt 0 ]; do
    case "$1" in
        -n|--no-verify-data) verify=0; shift ;;
        -h|--help) usage ;;
        --) shift; break ;;
        -*) echo "Error: unknown option $1" >&2; usage ;;
        *) break ;;
    esac
done
if [ "$#" -lt 1 ] || [ "$#" -gt 2 ]; then usage; fi

folder=$1
expnum=${2:-}

if [ "$verify" -eq 1 ] && ! command -v sha256sum >/dev/null 2>&1; then
    echo "Error: sha256sum is not installed; install GNU coreutils or use -n" >&2
    exit 1
fi

fail=0
ok()  { echo "ok   $1"; }
bad() { echo "FAIL $1"; fail=1; }

# 1. folder
if [ -d "$folder" ]; then
    ok "folder exists: $folder"
else
    bad "folder missing: $folder"
    echo "FAIL: delivery folder check"
    exit 1
fi

# 2. sha256 files
if [ -n "$expnum" ]; then
    pattern="${expnum}_archive.tar.sha256"
else
    pattern="*_archive.tar.sha256"
fi
found=0
while IFS= read -r f; do
    [ -n "$f" ] || continue
    found=$((found + 1))
    name=$(basename "$f")
    ok "found $name"
    if [ "$verify" -eq 1 ]; then
        if (cd "$folder" && sha256sum -c "$name" >/dev/null 2>&1); then
            ok "sha256sum -c passes for $name"
        else
            bad "sha256sum -c fails for $name"
        fi
    else
        ok "data check skipped for $name (-n)"
    fi
done <<EOT
$(find "$folder" -maxdepth 1 -type f -name "$pattern" | sort)
EOT
if [ "$found" -eq 0 ]; then
    bad "no $pattern in the folder"
fi

# 3. no MD5 file
md5=$(find "$folder" -maxdepth 1 \( -name '*_md5.txt' -o -name '*md5sum*.txt' \) | sort)
if [ -z "$md5" ]; then
    ok "no MD5 file"
else
    bad "MD5 file present: $(echo "$md5" | tr '\n' ' ')"
fi

# 4. README version
readme="$folder/README.txt"
if [ ! -f "$readme" ]; then
    bad "README.txt missing"
else
    ver=$(grep -Eo 'delivery README v[0-9]+\.[0-9]+' "$readme" | head -n 1 | sed 's/.* v//' || true)
    if [ -z "$ver" ]; then
        bad "README.txt has no 'delivery README vX.Y' line"
    else
        major=${ver%%.*}
        minor=${ver##*.}
        if [ "$major" -gt 1 ] || { [ "$major" -eq 1 ] && [ "$minor" -ge 3 ]; }; then
            ok "README.txt is v$ver (>= 1.3)"
        else
            bad "README.txt is v$ver (need >= 1.3)"
        fi
    fi
fi

if [ "$fail" -eq 0 ]; then
    echo "PASS: delivery folder check"
else
    echo "FAIL: delivery folder check"
    exit 1
fi
