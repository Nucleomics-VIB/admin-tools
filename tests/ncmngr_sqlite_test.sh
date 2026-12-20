#!/usr/bin/env bash

# script: ncmngr_sqlite_test.sh
# check the shellcheck fixes of #20 in NCDataMngr and NCProjectMngr
# 1. shellcheck: no SC2068 or SC2066 in the 7 files of the fix
# 2. .botthom/verdicts.yaml: each 'places' count is the count that shellcheck gives
# 3. the shared sqlite functions on a temporary database:
#    field list, validDBFields with several fields, Querytable2Count/Querytable2Data
#    with a value that has a space
# 4. SetFolderStatus, SetProjectStatus and SetProtection: a valid value is written
#    to the database, a value with a space ("added bad", "1 0") is refused
# 5. UpdateAllFolderSizes: a folder path with a space gets its new size
# all work happens in a temporary folder; no network, no real database
# usage: tests/ncmngr_sqlite_test.sh (from any folder; needs bash >= 4 and sqlite3)
#
# Stephane Plaisance (VIB Nucleomics Core) 2026-12-20; v1.0
# visit our Git: https://github.com/Nucleomics-VIB

set -u
cd "$(dirname "$0")/.." || exit 1
repo=$PWD

# the tools use mapfile: find a bash >= 4 (macOS /bin/bash is 3.2)
bash4=""
for b in "${BASH}" /opt/local/bin/bash /opt/homebrew/bin/bash /usr/local/bin/bash "$(command -v bash)"; do
    [ -x "${b}" ] || continue
    if "${b}" -c '[ "${BASH_VERSINFO[0]}" -ge 4 ]' 2>/dev/null; then bash4=${b}; break; fi
done
[ -n "${bash4}" ] || { echo "SKIP: no bash >= 4 found" >&2; exit 2; }
command -v sqlite3 >/dev/null || { echo "SKIP: no sqlite3" >&2; exit 2; }

tmp=$(mktemp -d)
trap 'rm -rf "$tmp"' EXIT
fail=0
ok()  { echo "ok   $1"; }
bad() { echo "FAIL $1"; fail=1; }
check() { # check <label> <expected> <got>
    if [ "$2" == "$3" ]; then ok "$1"; else bad "$1: expected '$2', got '$3'"; fi
}

fixed_files=(
    NCDataMngr/shared/sp_sqlite_functions.sh
    NCDataMngr/tools/SetFolderStatus
    NCDataMngr/tools/SetProtection
    NCDataMngr/tools/UpdateAllFolderSizes
    NCProjectMngr/shared/sp_sqlite_functions.sh
    NCProjectMngr/tools/SetProjectStatus
    NCProjectMngr/tools/SetProtection
)

# 1 and 2: shellcheck
if command -v shellcheck >/dev/null; then
    for f in "${fixed_files[@]}"; do
        n=$(shellcheck -f gcc "${f}" | grep -cE '\[SC(2068|2066)\]')
        check "shellcheck: no SC2068/SC2066 in ${f}" 0 "${n}"
    done
    rule=""; path=""
    while IFS= read -r line; do
        case "${line}" in
            *'- rule: '*) rule=${line#*\"}; rule=${rule%\"*} ;;
            *'path: '*)   path=${line#*\"}; path=${path%\"*} ;;
            *'places: '*)
                places=${line##* }
                n=$(shellcheck -f gcc "${path}" | grep -c "\[${rule}\]")
                check "verdict ${rule} ${path}: places" "${places}" "${n}" ;;
        esac
    done < .botthom/verdicts.yaml
else
    echo "SKIP shellcheck parts: no shellcheck"
fi

# a test database with the columns the tools read
# 'Comment' has a default value with a space: its PRAGMA row has a space in it
make_db() { # make_db <folder>
    # the tools write their sql script to tmp/, as in the deployed folder
    mkdir -p "$1/share/runs/my runs/run2" "$1/share/runs/run1" "$1/tmp"
    sqlite3 "$1/test.sqlite" <<'SQL'
CREATE TABLE Folders (
  FolderID INTEGER PRIMARY KEY,
  FolderPath TEXT NOT NULL,
  FolderName TEXT NOT NULL,
  FolderSize INTEGER,
  Protection INTEGER,
  FolderStatus TEXT,
  Comment TEXT DEFAULT 'no comment'
);
CREATE TABLE Actions (
  FolderID INTEGER NOT NULL,
  ActionID INTEGER PRIMARY KEY,
  Creator TEXT, CreatorVersion TEXT, ActionDate TEXT, ActionName TEXT, Comment TEXT
);
INSERT INTO Folders (FolderID, FolderPath, FolderName, FolderSize, Protection, FolderStatus)
  VALUES (1, 'runs', 'run1', 100, 0, 'added'),
         (2, 'runs/my runs', 'run2', 200, 0, 'added');
SQL
}

# run_in <mngr> <folder> <bash code>: source the shared functions of <mngr>,
# then run the code in <folder>, as the main script NCDataMngr.sh does
run_in() {
    local mngr=$1 dir=$2 code=$3
    ( cd "${dir}" && q="'" d='"' "${bash4}" -c '
        # the tools put values in double quotes; sqlite3 3.41+ refuses that by default
        # (an older bug, outside #20): turn double-quoted strings on again for the test
        sqlite3() { command sqlite3 -cmd ".output /dev/null" -cmd ".dbconfig dqs_dml on" -cmd ".output stdout" "$@"; }
        for f in "$1"/shared/*_functions.sh; do . "$f"; done
        CONF_database_path=$PWD
        CONF_database_name=test.sqlite
        CONF_mount_transfer_point=$PWD/share
        CONF_mount_point=$PWD/share
        CONF_folder_status="added sav_archived run_archived run_transferred pre_trashed"
        CONF_duc_access=nuc1local
        eval "$2"' _ "${repo}/${mngr}" "${code}" )
}

for mngr in NCDataMngr NCProjectMngr; do
    w=${tmp}/${mngr}
    mkdir -p "${w}"
    make_db "${w}"

    # 3. shared sqlite functions
    got=$(run_in "${mngr}" "${w}" 'delimited_fields Folders " "')
    check "${mngr}: delimited_fields" "FolderID FolderPath FolderName FolderSize Protection FolderStatus Comment" "${got}"
    run_in "${mngr}" "${w}" 'validDBFields Folders "FolderID=1 FolderName=run1 FolderSize=5"' >/dev/null
    check "${mngr}: validDBFields accepts 3 valid fields" 0 $?
    got=$(run_in "${mngr}" "${w}" 'validDBFields Folders "FolderID=1 BAD=x"')
    check "${mngr}: validDBFields refuses field BAD" "# BAD is not a valid 'Folders' field" "${got}"
    got=$(run_in "${mngr}" "${w}" 'Querytable2Count Folders "FolderPath=runs/my runs" FolderName=run2')
    check "${mngr}: Querytable2Count with a space in the value" 1 "${got}"
    got=$(run_in "${mngr}" "${w}" 'Querytable2Data Folders "FolderPath=runs/my runs" FolderName=run2')
    check "${mngr}: Querytable2Data with a space in the value" "2|runs/my runs|run2|200|0|added|no comment" "${got}"

    # 4. status and protection tools
    statustool=SetFolderStatus
    [ "${mngr}" == NCProjectMngr ] && statustool=SetProjectStatus
    got=$(run_in "${mngr}" "${w}" "folderpath=runs foldername=run1 folderstatus='added bad'; . '${repo}/${mngr}/tools/${statustool}'" 2>&1)
    case "${got}" in
        *"is not a valid status"*) ok "${mngr}: ${statustool} refuses 'added bad'" ;;
        *) bad "${mngr}: ${statustool} accepts 'added bad': ${got}" ;;
    esac
    run_in "${mngr}" "${w}" "folderpath=runs foldername=run1 folderstatus=run_archived; . '${repo}/${mngr}/tools/${statustool}'" >/dev/null 2>&1
    check "${mngr}: ${statustool} writes run_archived" run_archived \
        "$(sqlite3 "${w}/test.sqlite" "SELECT FolderStatus FROM Folders WHERE FolderID=1;")"

    got=$(run_in "${mngr}" "${w}" "folderpath=runs foldername=run1 protection='1 0'; . '${repo}/${mngr}/tools/SetProtection'" 2>&1)
    case "${got}" in
        *"is not a valid value"*) ok "${mngr}: SetProtection refuses '1 0'" ;;
        *) bad "${mngr}: SetProtection accepts '1 0': ${got}" ;;
    esac
    run_in "${mngr}" "${w}" "folderpath=runs foldername=run1 protection=1; . '${repo}/${mngr}/tools/SetProtection'" >/dev/null 2>&1
    check "${mngr}: SetProtection writes 1" 1 \
        "$(sqlite3 "${w}/test.sqlite" "SELECT Protection FROM Folders WHERE FolderID=1;")"
done

# 5. UpdateAllFolderSizes (NCDataMngr only): the DUC size comes from a stub
w=${tmp}/NCDataMngr
run_in NCDataMngr "${w}" "get_folder_size_local() { echo 999; }; . '${repo}/NCDataMngr/tools/UpdateAllFolderSizes'" >/dev/null 2>&1
check "UpdateAllFolderSizes: new size for 'runs/my runs/run2'" 999 \
    "$(sqlite3 "${w}/test.sqlite" "SELECT FolderSize FROM Folders WHERE FolderID=2;")"
check "UpdateAllFolderSizes: new size for 'runs/run1'" 999 \
    "$(sqlite3 "${w}/test.sqlite" "SELECT FolderSize FROM Folders WHERE FolderID=1;")"

if [ "${fail}" -eq 0 ]; then echo "PASS: all checks"; else echo "FAIL: see above"; fi
exit "${fail}"
