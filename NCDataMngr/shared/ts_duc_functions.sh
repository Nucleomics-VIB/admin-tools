#!/bin/bash
# Author: Thomas Standaert - VIB Nucleomics Core
# imported from nuc1 /opt/ncdatamanagement for #29, 2026-12-21
# Stephane Plaisance (VIB Nucleomics Core) 2026-12-21; v1.1
# the host name, the ssh user and the duc program come from run_config.yaml
# (duc: nuc1addr, sshusr, sshkey, nuc1exe); the nuc1 copy had them in this file

# Get DUC size via SSH NUC01 via a given path

function ts_get_folder_size_nuc1() # get folder size from DUC from NUC1 (via ssh)
{
    local ducdb="${1}"
    local mountpoint="${2}"
    echo "Searching DUC info for ${mountpoint}"
    DUC_SIZE=$(ssh -i "${CONF_duc_sshkey}" "${CONF_duc_sshusr}@${CONF_duc_nuc1addr}" \
        "${CONF_duc_nuc1exe}" ls -D -b -d "${ducdb}" "${mountpoint}" 2>&1)
    # handle not found in DUC
    [[ ${DUC_SIZE} == *'Requested path not found'* ]] && DUC_SIZE="NULL" || DUC_SIZE=$(echo "${DUC_SIZE}" | cut -d " " -f 1)
}

# GNU stat and GNU date: the folder tools run on nuc1 (Linux)
function ts_get_date_from_stat()
{
    local folder_to_check=$1
    echo "Searching stat info for ${folder_to_check}"
    local modified_stat_result
    modified_stat_result=$(stat "${folder_to_check}" | grep -i modify | cut -f2,3 -d ' ')
    MODIFIED_STAT_DATE=$(date "+%s" -d "${modified_stat_result}")
}

function ts_get_folder_size_local() # Get folder size via a local duc
{
    local ducdb="${1}"
    local mountpoint="${2}"
    echo " | Searching..."
    DUC_SIZE=$("${CONF_duc_nuc1exe}" ls -D -b -d "${ducdb}" "${mountpoint}" 2>&1)
    # handle not found in DUC
    [[ ${DUC_SIZE} == *'Requested path not found'* ]] && DUC_SIZE="NULL" || DUC_SIZE=$(echo "${DUC_SIZE}" | cut -d " " -f 1)
}
