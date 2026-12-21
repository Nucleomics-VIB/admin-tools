#!/bin/bash
# Author: Thomas Standaert - VIB Nucleomics Core
# imported from nuc1 /opt/ncdatamanagement for #29, 2026-12-21
# Stephane Plaisance (VIB Nucleomics Core) 2026-12-21; v1.1
# every SQL value goes through sqlstr (see sp_sqlite_functions.sh, #21)

# append an UPDATE of one field to a sql script file
# the table and the field names come from the tool, the two values are quoted
function ts_sql_update_field()
{
    local sql_table=$1
    local sql_field=$2
    local sql_new_value=$3
    local sql_where_field=$4
    local sql_where_value=$5
    local sql_file=$6
    local sql_query
    sql_query="UPDATE ${sql_table} SET ${sql_field}=$(sqlstr "${sql_new_value}") WHERE ${sql_where_field} = $(sqlstr "${sql_where_value}");"
    echo "${sql_query}" >> "${sql_file}"
}

# print one field of the rows where <where_field> equals <where_value>
function ts_sql_select_field()
{
    local sql_table=$1
    local sql_field="${2}"
    local sql_where_field=$3
    local sql_where_value=$4
    local db="${CONF_database_path}/${CONF_database_name}"
    local sql_query
    sql_query="SELECT ${sql_field} FROM ${sql_table} WHERE ${sql_where_field} = $(sqlstr "${sql_where_value}");"
    sqlite3 "${db}" "${sql_query}"
}

# print an INSERT of one Actions row for the folder with this name
# $1 folder name, $2 table of the folder, $3 name of a hash with the action data
function ts_insert_actions()
{
    local foldername=$1
    local db_table=$2
    local -n value_hash=$3

    printf "%s \n" "INSERT OR IGNORE INTO Actions
        (
        FolderID,
        Creator,
        CreatorVersion,
        ActionDate,
        ActionName,
        Comment
        ) SELECT
        FolderID,
        $(sqlstr "${value_hash[Creator]}"),
        $(sqlstr "${value_hash[CreatorVersion]}"),
        $(sqlstr "${value_hash[ActionDate]}"),
        $(sqlstr "${value_hash[ActionName]}"),
        $(sqlstr "${value_hash[Comment]}")
        FROM ${db_table}
        WHERE FolderName = $(sqlstr "${foldername}");"

}

function ts_insert_sql_projects()
{
    echo "insert into db function"
    local separator=','
    local sql_input_commands="${CONF_nextcloud_tmpfolder}/sql_input_commands.sql"
    : > "${sql_input_commands}"
    local database="${CONF_database_path}/${CONF_database_name}"
    local input_array=("$@")
    local input_line pfoldermount ppath pname psize pexpnbr pstatus pdate
    for input_line in "${input_array[@]}"
    do
        while IFS="${separator}" read -r pfoldermount ppath pname psize pexpnbr pstatus pdate
        do
            printf "Inserting into DB: \n\
                FolderMount: %s \n\
                FolderPath: %s \n\
                FolderName: %s \n\
                FolderSize: %s \n\
                ProjectNumber: %s \n\
                Status: %s \n" \
                "${pfoldermount}" "${ppath}" "${pname}" "${psize}" "${pexpnbr}" "${pstatus}"

            printf "%s \n" "INSERT OR IGNORE INTO Project_Folders
            (
            FolderMount,
            FolderPath,
            FolderName,
            FolderSize,
            ProjectNumber,
            Status
            )
            VALUES
            (
             $(sqlstr "${pfoldermount}"),
             $(sqlstr "${ppath}"),
             $(sqlstr "${pname}"),
             $(sqlstr "${psize}"),
             $(sqlstr "${pexpnbr}"),
             $(sqlstr "${pstatus}")
            );
            INSERT OR IGNORE INTO Actions
            (
            FolderID,
            Creator,
            CreatorVersion,
            ActionDate,
            ActionName,
            Comment
            )
            VALUES
            (
            last_insert_rowid(),
            $(sqlstr "${creator}"),
            $(sqlstr "${creatorversion}"),
            $(sqlstr "${pdate}"),
            $(sqlstr "${creator}"),
            'Folder last modified'
            );" >> "${sql_input_commands}"

        done <<< "${input_line}"
    done
    sqlite3 "${database}" < "${sql_input_commands}"
}

function ts_insert_sql_nextcloud()
{
    echo "Here data will be insterted into the DB"
    local separator=','
    local sql_input_commands="${CONF_nextcloud_tmpfolder}/sql_input_commands.sql"
    : > "${sql_input_commands}"
    local database="${CONF_database_path}/${CONF_database_name}"
    local input_array=("$@")
    local input_line foldermount folderpath foldername foldertype foldersize projectnumber modifieddate deliverydate downloaddate lastdate
    for input_line in "${input_array[@]}"
    do
        while IFS="${separator}" read -r foldermount folderpath foldername foldertype foldersize projectnumber modifieddate deliverydate downloaddate
        do
            lastdate=${modifieddate}
            local status='added'
            if [[ ${deliverydate} != 'NULL' ]]
            then
                lastdate=${deliverydate}
                local status='delivered'
            fi
            printf "Inserting into DB: \n\
                FolderMount: %s \n\
                FolderPath: %s \n\
                FolderName: %s \n\
                FolderType: %s \n\
                FolderSize: %s \n\
                ProjectNumber: %s \n\
                Status: %s \n" \
                "${foldermount}" "${folderpath}" "${foldername}" "${foldertype}" "${foldersize}" "${projectnumber}" "${status}"

            printf "%s \n" "INSERT OR IGNORE INTO NextCloud_Folders
                (
                FolderMount,
                FolderPath,
                FolderName,
                FolderType,
                FolderSize,
                ProjectNumber,
                Status
                )
                VALUES
                (
                $(sqlstr "${foldermount}"),
                $(sqlstr "${folderpath}"),
                $(sqlstr "${foldername}"),
                $(sqlstr "${foldertype}"),
                $(sqlstr "${foldersize}"),
                $(sqlstr "${projectnumber}"),
                $(sqlstr "${status}")
                );" >> "${sql_input_commands}"

            # Declare actions to be added in a hash table
            printf "Inserting actions: \n"
            declare -A action_table=(
                ["Creator"]="${action}"
                ["CreatorVersion"]="${actionversion}"
                ["ActionDate"]="${modifieddate}"
                ["ActionName"]="${action}"
                ["Comment"]="Modified the folder"
            )
            ts_insert_actions "${foldername}" 'NextCloud_Folders' action_table | tee -a "${sql_input_commands}"
            if [[ ${deliverydate} != 'NULL' ]]
            then
                declare -A action_table=(
                    ["Creator"]="${action}"
                    ["CreatorVersion"]="${actionversion}"
                    ["ActionDate"]="${deliverydate}"
                    ["ActionName"]="${action}"
                    ["Comment"]="Shared the folder"
                )
                ts_insert_actions "${foldername}" 'NextCloud_Folders' action_table | tee -a "${sql_input_commands}"
            fi
            if [[ ${downloaddate} != 'NULL' ]]
            then
                declare -A action_table=(
                    ["Creator"]="${action}"
                    ["CreatorVersion"]="${actionversion}"
                    ["ActionDate"]="${downloaddate}"
                    ["ActionName"]="${action}"
                    ["Comment"]="Downloaded the folder"
                )
                ts_insert_actions "${foldername}" 'NextCloud_Folders' action_table | tee -a "${sql_input_commands}"
            fi

        done <<< "${input_line}"
    done
    sqlite3 "${database}" < "${sql_input_commands}"
}
