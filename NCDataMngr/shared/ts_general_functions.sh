#!/bin/bash
# Author: Thomas Standaert - VIB Nucleomics Core
# imported from nuc1 /opt/ncdatamanagement for #29, 2026-12-21
# Stephane Plaisance (VIB Nucleomics Core) 2026-12-21; v1.1
# changes: no debug file findoutput.txt in the current folder

function ts_get_nextcloud_folders_string()
{
    local mount_data_point=$1
    # local mount_point="$CONF_mount_data_nextcloudpath"
    local mount_point=$2
    local run_types=$CONF_nextcloud_runtypes
    # cd "${mount_data_point}"
    local find_path="${mount_data_point}/${mount_point}"
    gl_nextcloud_list=''
    for run_type in $run_types
    do
        #  gl_nextcloud_list=$(echo "$gl_nextcloud_list" \
        #     && find "${find_path/$run_type}" -mindepth 2 \
        #     -maxdepth 2 -type d \
        #     && find ${find_path/$run_type}/PreTrash \
        #     -mindepth 2 -maxdepth 2 -type d)
        # gl_nextcloud_list=$(find "${find_path}/${run_type}" -mindepth 2 \
        #     -maxdepth 2 -type d \
        #     && find ${find_path}/${run_type}/PreTrash \
        #     -mindepth 2 -maxdepth 2 -type d)
        # echo "find ${find_path}/${run_type} -mindepth 2 \
        #     -maxdepth 2 -type d \
        #     && find ${find_path}/${run_type}/PreTrash \
        #     -mindepth 2 -maxdepth 2 -type d" >> findoutput.txt
        gl_nextcloud_list=$(echo "${gl_nextcloud_list}" && find "${find_path}/${run_type}" -mindepth 1 \
            -maxdepth 1 -type d ! -name '9*')
        # if [[ $run_type != 'Undetermined' ]]
        # then
        #     gl_nextcloud_list=$(echo "$gl_nextcloud_list" && find "$find_path/$run_type" -mindepth 1 -maxdepth 1 -type d \( -name 001_Runs -o -name 002_RawFastq -o -name 003_PpProjects -o -name PreTrash \) -prune -o -print)
        # else
        #     gl_nextcloud_list=$(echo "$gl_nextcloud_list" && find "$find_path" -mindepth 1 -maxdepth 1 -type d \( -name 001_Runs -o -name 002_RawFastq -o -name 003_PpProjects -o -name PreTrash \) -prune -o -print)
        # fi
    done
}

function ts_get_projetcs_folders_string()
{
    cd $CONF_mount_projects_point
    # local mount_point="${CONF_mount_projects_point}/${CONF_mount_projects_projectspath}"
    local mount_point="${CONF_mount_projects_projectspath}"
    gl_projects_list=$(find $mount_point -mindepth 1 -maxdepth 2 -type d -regextype sed -regex '.*/[0-9]\{4\}-[0-9]\{4\}/.*' | sort -n)
    gl_projects_list=$(echo "$gl_projects_list" && find $mount_point -mindepth 1 -maxdepth 1 -type d -regextype sed -regex '.*/[0-9]\{4\}_.*' | sort -n)
    gl_projects_list=$(echo "$gl_projects_list" | tr ' ' '\n')
}

# Searching data functions
function get_expn_raw_projects()
{ 
    local raw_project="${1}"
    local nextcloudmnt="${2}"
    gl_raw_project_string=$(find $nextcloudmnt/$raw_project -name "*.tar*" -exec basename {} \; | egrep -o '(exp[0-9]{4}-)*(-[0-9]{4})*' | sed 's/exp//g; s/-//g' | sort -u | tr '\n' '-' | sed 's/-$/\n/')
}

function ts_get_nextcloud_folders_data()
{
    local db_file=$1
    shift
    local new_files_array=("$@")
    local run_types=$CONF_nextcloud_runtypes
    # local nuc1ducdatadb=$CONF_duc_nuc1datadb
    declare -ag gl_result_files
    for new_file in "${new_files_array[@]}"
    do
        echo "This is $new_file"
        local full_path="${new_file}"
        local name=$(basename $new_file)
        local mount_path=$(dirname $new_file)
        local supposed_mount=$(echo "${full_path}" | \
            egrep -o "^\/[a-zA-Z]+\/([a-zA-Z]+[-_])*[a-zA-Z]+")
            echo "supposed mount is ${supposed_mount}"
        if [[ $CONF_nextcloud_list ==  *"${supposed_mount}"* ]]
        then
            real_mount="${supposed_mount}"
        else
            real_mount="/mnt"
        fi
        case $real_mount in
        "${CONF_mount_data_point}") 
            nuc1ducdatadb="${CONF_duc_nuc1datadb}";;
        "${CONF_mount_nextcloud_point}")
            nuc1ducdatadb="${CONF_duc_nuc1nextclouddb}";;
        "${CONF_mount_synology_point}")
            nuc1ducdatadb="${CONF_duc_nuc1synologydb}";;
        esac        
        path=$(echo "${mount_path}" | sed "s~${real_mount}\/~~g")
        local run_type=$(echo ${path} | sed -e 's/.\+\/[0-9]\+_//')
        # local run_type=$(basename $path | cut -f2 -d '_')
        # ! echo $run_types | grep -q $run_type && local run_type='Undetermined'
        [[ $run_type == "RawFastq" ]] && get_expn_raw_projects "${name}" "${mount_path}" && local project_number=$gl_raw_project_string || \
            local project_number=$(echo "${name}" | egrep -o '^((exp)*([0-9]{4}-)*)*[0-9]{4}' | sed 's/exp//g')
        [[ -z $project_number ]] && project_number='N/A'
        # To be replaced once on nuc01
        # ts_get_folder_size_nuc1 "${nuc1ducdatadb}" "${full_path}"
        # ---
        ts_get_folder_size_local "${nuc1ducdatadb}" "${full_path}"
        ts_get_date_from_stat "${full_path}"
        local shared_date=$(grep -P "shared\t.*$name[^0-9]" $db_file | tail -1 | cut -f2)
        [ -z $shared_date ] && shared_date='NULL'
        local public_date=$(grep -P "public_links\t.*$name[^0-9]" $db_file | tail -1 | cut -f2)
        [ -z $public_date ] && public_date='NULL'
        gl_result_files+=("$real_mount,$path,$name,$run_type,$DUC_SIZE,$project_number,$MODIFIED_STAT_DATE,$shared_date,$public_date")
    done
}

function ts_get_projetcs_folders_data()
{
    local new_files_array=("$@")
    local nuc1ducdatadb=$CONF_duc_nuc1datadb
    declare -ag gl_result_files
    for new_file in "${new_files_array[@]}"
    do
        # echo "This is $new_file"
        local mount_point="${CONF_mount_projects_point}"
        local full_path="${mount_point}/${new_file}"
        local project_path=$(dirname $new_file)
        local project_name=$(basename $new_file)
        local project_exp_nbr=$(echo $project_name | cut -c1-4)
        local status='added'
        # To be replaced once on nuc01
        ts_get_folder_size_local "${nuc1ducdatadb}" "${full_path}"
        # ---
        # ts_get_folder_size_nuc1 "${nuc1ducdatadb}" "${full_path}"
        ts_get_date_from_stat "${full_path}"
        gl_result_files+=("$mount_point,$project_path,$project_name,$DUC_SIZE,$project_exp_nbr,$status,$MODIFIED_STAT_DATE")
    done
}

function ts_convert_bytes_to_gb()
{
    local bytes=$1
    gl_gb=$((bytes/1024/1024/1024))
}
