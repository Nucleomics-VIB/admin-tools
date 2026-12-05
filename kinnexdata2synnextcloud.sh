#!/bin/bash

# script: kinnexdata2synnextcloud.sh
# transfer data after Kinnex demux copy from SMRTlink to local folder
# the delivery folder gets <expnum>_archive.tar, its SHA-256 file
# <expnum>_archive.tar.sha256 (delivery README v1.3) and README.txt
# DELIVERY_DESTDIR=<folder> replaces the default destination folder
#
# Stephane Plaisance (VIB Nucleomics Core) 2026-12-05; v1.1

# Check if exactly two arguments are provided
if [ "$#" -ne 2 ]; then
    echo "Error: You must provide exactly two arguments."
    echo "Usage: $0 <expnum> <custstring>"
    echo "eg: 4776, EDumas_PacBio_16S"
    exit 1
fi

expnum=${1} # 4776
custstring=${2} # "EDumas_PacBio_16S"
destdir="${DELIVERY_DESTDIR:-/mnt/syn_hdd/SYN_NextCloud/003_PpProjects}"

# no edits below this line
sourcedir=$PWD

targetdir="${destdir}/${expnum}_${custstring}"
mkdir -p "${targetdir}"

filelist="${expnum}_file_list.txt"
#collect files to transfer
ls *.csv > ${filelist}
ls *.pdf >> ${filelist}
ls demultiplexing_files/*.hifi_reads.lima.counts >> ${filelist}
ls demultiplexing_files/*.hifi_reads.lima.summary.txt >> ${filelist}
ls demultiplexing_files/*.html >> ${filelist}
find fastx_files -name "*.fastq.gz" >> ${filelist}

# create tar archive
tar -cvf \
  ${expnum}_archive.tar \
  --files-from=${filelist} \
  --transform 's|^|./|'

# SHA-256 file named as in the delivery README: <archive>.sha256
archive="${expnum}_archive.tar"
sha256sum "${archive}" > "${archive}.sha256"
if ! sha256sum -c "${archive}.sha256"; then
    echo "Error: the SHA-256 check of ${archive} failed; nothing is delivered." >&2
    exit 1
fi
mv "${archive}" "${archive}.sha256" "${targetdir}/" || exit 1

# add readme
"$(dirname "$(readlink -f "$0")")/delivery_readme.sh" "${targetdir}/README.txt"

# create share and add sharing info
create_nextcloud_share.sh \
  -t 003_PpProjects \
  -f ${expnum}_${custstring} \
  -s 30

