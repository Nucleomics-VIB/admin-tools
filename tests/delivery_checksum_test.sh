#!/bin/bash

# script: delivery_checksum_test.sh
# check that the delivery scripts write a SHA-256 file and no MD5 file (#15)
# 1. kinnexdata2synnextcloud.sh and gDNAdata2synnextcloud.sh on fake run data:
#    the delivery folder holds <expnum>_archive.tar, <expnum>_archive.tar.sha256
#    and README.txt, no MD5 file, and 'sha256sum -c' prints OK
# 2. a corrupt archive: the script stops and delivers nothing
# 3. create_transfer_archive.sh: analysis_data.tar.gz.sha256 passes 'sha256sum -c'
# the fake create_nextcloud_share.sh and delivery_readme.sh make no share and use no network
# usage: tests/delivery_checksum_test.sh (from any folder; needs GNU tar and sha256sum)
#
# Stephane Plaisance (VIB Nucleomics Core) 2026-12-05; v1.0
# visit our Git: https://github.com/Nucleomics-VIB

set -eu
cd "$(dirname "$0")/.."
repo=$PWD

if ! tar --version 2>/dev/null | grep -q 'GNU tar'; then
    echo "SKIP: the delivery scripts need GNU tar (--transform); run this test on Linux" >&2
    exit 2
fi
command -v sha256sum >/dev/null || { echo "FAIL: no sha256sum" >&2; exit 1; }

tmp=$(mktemp -d)
trap 'rm -rf "$tmp"' EXIT
fail=0
ok()  { echo "ok   $1"; }
bad() { echo "FAIL $1"; fail=1; }

# copies of the scripts next to fake helpers
bin="$tmp/bin"
mkdir -p "$bin"
cp "$repo/kinnexdata2synnextcloud.sh" "$repo/gDNAdata2synnextcloud.sh" \
   "$repo/create_transfer_archive.sh" "$bin/"
printf '#!/bin/bash\necho "fake README" > "$1"\n' > "$bin/delivery_readme.sh"
printf '#!/bin/bash\necho "fake share $*" >> "%s/share.log"\n' "$tmp" > "$bin/create_nextcloud_share.sh"
chmod 755 "$bin"/*.sh
export PATH="$bin:$PATH"

# fake run folder with the files that both scripts collect
make_run() {
    local d="$1"
    mkdir -p "$d/demultiplexing_files" "$d/fastx_files/bc01" "$d/hifi_reads"
    echo "a,b" > "$d/samples.csv"
    echo "pdf" > "$d/report.pdf"
    echo "counts" > "$d/demultiplexing_files/x.hifi_reads.lima.counts"
    echo "summary" > "$d/demultiplexing_files/x.hifi_reads.lima.summary.txt"
    echo "<html/>" > "$d/demultiplexing_files/x.html"
    echo "@r1" | gzip -c > "$d/fastx_files/bc01/s1.fastq.gz"
    echo "bam" > "$d/hifi_reads/s1.bam"
    echo "bai" > "$d/hifi_reads/s1.bam.pbi"
}

for script in kinnexdata2synnextcloud.sh gDNAdata2synnextcloud.sh; do
    run="$tmp/run_${script%%.*}"
    dest="$tmp/dest_${script%%.*}"
    make_run "$run"
    ( cd "$run" && DELIVERY_DESTDIR="$dest" "$script" 9999 Test_Customer ) > "$tmp/out.log" 2>&1 \
        || bad "$script exits with an error: $(tail -3 "$tmp/out.log")"
    deliv="$dest/9999_Test_Customer"
    [ -f "$deliv/9999_archive.tar" ] && ok "$script: archive in delivery folder" \
        || bad "$script: no 9999_archive.tar in delivery folder"
    [ -f "$deliv/9999_archive.tar.sha256" ] && ok "$script: 9999_archive.tar.sha256 in delivery folder" \
        || bad "$script: no 9999_archive.tar.sha256 in delivery folder"
    [ -f "$deliv/README.txt" ] && ok "$script: README.txt in delivery folder" \
        || bad "$script: no README.txt in delivery folder"
    md5=$(find "$deliv" "$run" -maxdepth 1 -iname '*md5*' | head -1)
    [ -z "$md5" ] && ok "$script: no MD5 file" || bad "$script: MD5 file found: $md5"
    check=$(cd "$deliv" && sha256sum -c 9999_archive.tar.sha256 2>&1) || true
    [ "$check" = "9999_archive.tar: OK" ] && ok "$script: sha256sum -c prints '$check'" \
        || bad "$script: sha256sum -c prints '$check'"

    # a failed check (fake sha256sum: '-c' always fails) must stop the script before the delivery
    run2="$tmp/run2_${script%%.*}"
    dest2="$tmp/dest2_${script%%.*}"
    make_run "$run2"
    printf '#!/bin/bash\nif [ "$1" = "-c" ]; then echo "%s: FAILED"; exit 1; fi\nexec "%s" "$@"\n' \
        "9999_archive.tar" "$(command -v sha256sum)" > "$bin/sha256sum"
    chmod 755 "$bin/sha256sum"
    if ( cd "$run2" && DELIVERY_DESTDIR="$dest2" "$script" 9999 Test_Customer ) > "$tmp/out2.log" 2>&1; then
        bad "$script: exit 0 after a failed SHA-256 check"
    else
        ok "$script: stops after a failed SHA-256 check"
    fi
    [ ! -e "$dest2/9999_Test_Customer/9999_archive.tar" ] && [ ! -e "$dest2/9999_Test_Customer/README.txt" ] \
        && ok "$script: nothing delivered after a failed SHA-256 check" \
        || bad "$script: files delivered after a failed SHA-256 check"
    rm -f "$bin/sha256sum"
done

# create_transfer_archive.sh
tr="$tmp/transfer"
make_run "$tr"
( cd "$tr" && printf './samples.csv\n./fastx_files\n' > transfer_list.txt && create_transfer_archive.sh ) \
    > "$tmp/out3.log" 2>&1 || bad "create_transfer_archive.sh exits with an error: $(tail -3 "$tmp/out3.log")"
check=$(cd "$tr" && sha256sum -c analysis_data.tar.gz.sha256 2>&1) || true
[ "$check" = "analysis_data.tar.gz: OK" ] && ok "create_transfer_archive.sh: sha256sum -c prints '$check'" \
    || bad "create_transfer_archive.sh: sha256sum -c prints '$check'"
[ -z "$(find "$tr" -maxdepth 1 -iname '*md5*')" ] && ok "create_transfer_archive.sh: no MD5 file" \
    || bad "create_transfer_archive.sh: MD5 file found"
tar -tzf "$tr/analysis_data.tar.gz" | grep -q '^analysis_data/samples.csv$' \
    && ok "create_transfer_archive.sh: archive holds analysis_data/samples.csv" \
    || bad "create_transfer_archive.sh: archive content is wrong"

if [ "$fail" -eq 0 ]; then echo "PASS: delivery checksum test"; else echo "FAIL: delivery checksum test"; fi
exit "$fail"
