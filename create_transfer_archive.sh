#!/bin/bash

# script: create_transfer_archive.sh
# prepare data transfer tar archive
# from a list of files and folders in the current path
# writes analysis_data.tar.gz and its SHA-256 file analysis_data.tar.gz.sha256
# (check with: sha256sum -c analysis_data.tar.gz.sha256)
#
# SP@NC; version 1.0;  2025-02-20
# Stephane Plaisance (VIB Nucleomics Core) 2026-12-05; v1.1: SHA-256 file, not MD5

# take arg or default list file as input
list=${1:-"transfer_list.txt"}
archive="analysis_data.tar.gz"

# create archive from the prepared list
set -o pipefail
tar cf - -C "$(dirname "$(realpath "$list")")" \
  -T <(sed 's|^./||' "${list}") \
  --transform 's|^|analysis_data/|' \
  | gzip -c > "${archive}" || { echo "Error: tar of ${list} failed" >&2; exit 1; }

# SHA-256 file of the archive that the customer downloads
sha256sum "${archive}" > "${archive}.sha256"
sha256sum -c "${archive}.sha256" || { echo "Error: the SHA-256 check of ${archive} failed" >&2; exit 1; }
