#!/bin/bash

# script: delivery_folder_check_test.sh
# test delivery_folder_check.sh on fake delivery folders (#16)
# cases: good folder (README v1.3 and v1.4), *_md5.txt, no .sha256, corrupt archive,
# README v1.1, no README, -n skips the data check, wrong expnum, usage error (exit 2)
# and the script never changes the folder
# usage: tests/delivery_folder_check_test.sh (from any folder; needs sha256sum)
#
# Stephane Plaisance (VIB Nucleomics Core) 2026-12-20; v1.0
# visit our Git: https://github.com/Nucleomics-VIB

set -eu
cd "$(dirname "$0")/.."
check=$PWD/delivery_folder_check.sh

command -v sha256sum >/dev/null || { echo "FAIL: no sha256sum" >&2; exit 1; }

tmp=$(mktemp -d)
trap 'rm -rf "$tmp"' EXIT
fail=0
ok()  { echo "ok   $1"; }
bad() { echo "FAIL $1"; fail=1; }

# make a good folder: $1 = name, $2 = README version
mk() {
    d="$tmp/$1"
    mkdir -p "$d"
    echo "fake archive data" > "$d/4776_archive.tar"
    (cd "$d" && sha256sum 4776_archive.tar > 4776_archive.tar.sha256)
    printf 'hello\nVIB Nucleomics Core - delivery README v%s (2026-12-20)\n' "$2" > "$d/README.txt"
}
listing() { (cd "$1" && find . -type f -exec cksum {} + | sort); }

# expect_rc <label> <rc> <args...>
expect_rc() {
    label=$1; want=$2; shift 2
    rc=0
    "$check" "$@" > "$tmp/out.txt" 2>&1 || rc=$?
    if [ "$rc" -eq "$want" ]; then ok "$label (exit $rc)"; else bad "$label (exit $rc, want $want)"; fi
}

mk good13 1.3
mk good14 1.4
mk good21 2.0
before=$(listing "$tmp/good14")
expect_rc "good folder, README v1.3" 0 "$tmp/good13" 4776
expect_rc "good folder, README v1.4, no expnum" 0 "$tmp/good14"
expect_rc "good folder, README v2.0" 0 "$tmp/good21"
if grep -q '^PASS: delivery folder check' "$tmp/out.txt"; then ok "prints PASS line"; else bad "no PASS line"; fi
after=$(listing "$tmp/good14")
if [ "$before" = "$after" ]; then ok "folder unchanged after check"; else bad "folder changed by check"; fi
if [ "$(find "$tmp/good14" -mindepth 1 | wc -l)" -eq 3 ]; then ok "no new file in folder"; else bad "new file in folder"; fi

mk md5 1.4; echo "abc  x" > "$tmp/md5/4776_md5.txt"
expect_rc "*_md5.txt fails" 1 "$tmp/md5" 4776
mk md5b 1.4; echo "abc  x" > "$tmp/md5b/run_md5sum_list.txt"
expect_rc "*md5sum*.txt fails" 1 "$tmp/md5b" 4776

mk nosha 1.4; rm "$tmp/nosha/4776_archive.tar.sha256"
expect_rc "no .sha256 fails" 1 "$tmp/nosha"

mk corrupt 1.4; echo "changed" >> "$tmp/corrupt/4776_archive.tar"
expect_rc "corrupt archive fails" 1 "$tmp/corrupt" 4776
expect_rc "-n skips the data check" 0 -n "$tmp/corrupt" 4776
expect_rc "--no-verify-data skips the data check" 0 --no-verify-data "$tmp/corrupt"

mk old 1.1
expect_rc "README v1.1 fails" 1 "$tmp/old" 4776
mk old10 1.10
expect_rc "README v1.10 passes (integer compare)" 0 "$tmp/old10" 4776
mk noreadme 1.4; rm "$tmp/noreadme/README.txt"
expect_rc "missing README fails" 1 "$tmp/noreadme" 4776
mk noline 1.4; echo "no version here" > "$tmp/noline/README.txt"
expect_rc "README without version line fails" 1 "$tmp/noline" 4776

expect_rc "wrong expnum fails" 1 "$tmp/good14" 9999
expect_rc "missing folder fails" 1 "$tmp/nothere"
expect_rc "no argument: usage error" 2
expect_rc "three arguments: usage error" 2 a b c
expect_rc "unknown option: usage error" 2 -x "$tmp/good14"

if [ "$fail" -eq 0 ]; then
    echo "PASS: delivery folder check test"
else
    echo "FAIL: delivery folder check test"
    exit 1
fi
