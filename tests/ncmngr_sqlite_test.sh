#!/usr/bin/env bash

# script: ncmngr_sqlite_test.sh
# check the sqlite code of NCDataMngr and NCProjectMngr (#20, #21)
# 1. shellcheck: no SC2068 or SC2066 in the files of the #20 fix
# 2. .botthom/verdicts.yaml: each 'places' count is the count that shellcheck gives
# 3. no SQL value in double quotes in the tools, the shared functions or the dumps (#21)
# 4. the shared sqlite functions on a temporary database:
#    sqlstr, csfields, delimited_fields, validDBFields, Querytable2Count/Querytable2Data
#    with a value that has a space or a single quote
# 5. SetFolderStatus, SetProjectStatus and SetProtection (NCDataMngr): a valid value is written,
#    a value with a space is refused, a value with a single quote works,
#    the Actions row is written; the allowed status comes from the real yaml file
# 6. UpdateAllFolderSizes: a folder path with a space gets its new size
# 7. CreateEmptyDB: the real dump gives all its tables and the version row
# 8. AddPacbioFolders: adds a new run folder once, the second run finds it in the database
# 9. the readable date (#26): no tool uses 'date -r', epoch2string works with the local date,
#    and SetFolderStatus prints no error at all (GNU date gave 'date: <seconds>: No such file')
# 10. the folder status column is 'Status', as in the dump and the live database (#24):
#    no tool writes SQL with 'FolderStatus', and SetFolderStatus, SAV2archive and
#    Folder2archive write 'Status' in the database that CreateEmptyDB makes from the dump
# 11. NCProjectMngr uses only the tables of its dump (#25): no tool uses Folders or Actions,
#    each action of allowed_actions.yaml has its tool, and SetDeliveryDate and
#    SetProjectNumber write Projects.Delivery and Projects.ExpNumber in the database
#    that CreateEmptyDB makes from the project dump
# 12. the tools that came from the nuc1 copy (#29):
#    each action of NCDataMngr/allowed_actions.yaml has its tool, every tool and shared file
#    passes 'bash -n', the dump makes Folders, NextCloud_Folders and Project_Folders with
#    FolderMount and Status (FolderMount is the last column of Folders, as on nuc1),
#    each folder status of allowed_status.yaml is accepted by SetFolderStatus (also the
#    three from nuc1: deleted recovered project_archived), SetFolderStatus finds a NextCloud
#    and a Projects folder by its full path, CleanUp keeps two or more protected folders,
#    ts_insert_sql_projects and ListFolder work with a single quote in a name
# sqlite3 runs as installed, with no option: 3.41 and later refuse double-quoted values
# all work happens in a temporary folder; no network, no real database
# usage: tests/ncmngr_sqlite_test.sh (from any folder; needs bash >= 4 and sqlite3)
#
# Stephane Plaisance (VIB Nucleomics Core) 2026-12-21; v1.5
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

echo "# $(sqlite3 --version | cut -d ' ' -f 1) and bash ${BASH_VERSION} (tools run with ${bash4})"
if sqlite3 :memory: 'SELECT "x";' >/dev/null 2>&1; then
    echo "NOTE this sqlite3 accepts double-quoted values: the database checks cannot find that bug here; part 3 still does"
fi

fixed_files=(
    NCDataMngr/shared/sp_sqlite_functions.sh
    NCDataMngr/tools/SetFolderStatus
    NCDataMngr/tools/SetProtection
    NCDataMngr/tools/UpdateAllFolderSizes
    NCDataMngr/tools/AddElementBiosciencesFolders
    NCDataMngr/tools/AddIMGIFolders
    NCDataMngr/tools/AddIlluminaFolders
    NCDataMngr/tools/AddNextCloudFolders
    NCDataMngr/tools/AddProjectFolders
    NCDataMngr/tools/ArchiveProjects
    NCDataMngr/tools/CheckBaseSpace
    NCDataMngr/tools/CleanUp
    NCDataMngr/tools/DeleteFolder
    NCDataMngr/tools/ListFolder
    NCDataMngr/tools/ListFoldersOlderThan
    NCDataMngr/tools/ListProtectedFiles
    NCDataMngr/tools/RestoreFromPretrash
    NCDataMngr/tools/SetFolderPath
    NCDataMngr/tools/UpdateAllNextCloudSizes
    NCDataMngr/tools/UpdateFolders
    NCDataMngr/shared/ts_duc_functions.sh
    NCDataMngr/shared/ts_general_functions.sh
    NCDataMngr/shared/ts_sqlite_functions.sh
    NCProjectMngr/shared/sp_sqlite_functions.sh
    NCProjectMngr/tools/SetProjectStatus
    NCProjectMngr/tools/SetDeliveryDate
    NCProjectMngr/tools/SetProjectNumber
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

# 3. no SQL value in double quotes (#21)
# the tools wrote ${d}value${d}; only echo, usage and comment lines may still use ${d}
n=$(grep -n '\${d}' NCDataMngr/tools/* NCProjectMngr/tools/* NCDataMngr/shared/sp_sqlite_functions.sh \
        NCProjectMngr/shared/sp_sqlite_functions.sh | grep -cv ':[0-9]*:#')
check "no \${d} quoting in the tools and the shared sqlite functions" 0 "${n}"
# the tools of the nuc1 copy wrote SQL values as \"value\" inside a double-quoted string (#29)
n=$(grep -nE '\\"' NCDataMngr/tools/* NCDataMngr/shared/ts_*.sh NCDataMngr/shared/sp_sqlite_functions.sh | grep -cv ':[0-9]*:[[:space:]]*#')
check "no escaped double quote (\\\") in the NCDataMngr tools and the sqlite functions" 0 "${n}"
n=$(grep -cE 'VALUES \("|IN \("' NCDataMngr/NCDataMngr_dump.sql NCProjectMngr/NCProjectDB_dump.sqlite | awk -F: '{s+=$2} END {print s}')
check "no double-quoted value in the two dump files" 0 "${n}"

# 9. no tool uses 'date -r <seconds>': GNU date reads '-r' as a file (#26)
n=$(grep -c 'date -r' NCDataMngr/tools/* NCProjectMngr/tools/* | awk -F: '{s+=$2} END {print s}')
check "no 'date -r' in the tools" 0 "${n}"

# 10. no SQL with the column 'FolderStatus': the dump names it 'Status' (#24)
n=$(grep -cE 'FolderStatus *(=|FROM)|, *FolderStatus' NCDataMngr/tools/* | awk -F: '{s+=$2} END {print s}')
check "no SQL with the column 'FolderStatus' in the NCDataMngr tools" 0 "${n}"

# 11. no NCProjectMngr tool uses a table that the project dump does not make (#25)
n=$(grep -cE '(FROM|INTO|UPDATE|JOIN) +(Folders|Actions)\b' NCProjectMngr/tools/* | awk -F: '{s+=$2} END {print s}')
check "no NCProjectMngr tool uses the table Folders or Actions" 0 "${n}"
for a in $(grep -E '^[A-Za-z0-9_]+:' NCProjectMngr/allowed_actions.yaml | cut -d: -f1); do
    if [ -f "NCProjectMngr/tools/${a}" ]; then ok "NCProjectMngr: the action ${a} has its tool"
    else bad "NCProjectMngr: the action ${a} of allowed_actions.yaml has no tool"; fi
done

# a test database with the columns the tools read
# 'Comment' has a default value with a space: its PRAGMA row has a space in it
# folder 3 has a single quote in its name
make_db() { # make_db <folder>
    # the tools write their sql script to tmp/, as in the deployed folder
    mkdir -p "$1/share/runs/my runs/run2" "$1/share/runs/run1" "$1/share/runs/run'3" "$1/tmp" "$1/backups"
    sqlite3 "$1/test.sqlite" <<'SQL'
CREATE TABLE Folders (
  FolderID INTEGER PRIMARY KEY,
  FolderPath TEXT NOT NULL,
  FolderName TEXT NOT NULL,
  FolderSize INTEGER,
  Protection INTEGER,
  Status TEXT,
  Comment TEXT DEFAULT 'no comment'
);
CREATE TABLE Actions (
  FolderID INTEGER NOT NULL,
  ActionID INTEGER PRIMARY KEY,
  Creator TEXT, CreatorVersion TEXT, ActionDate TEXT, ActionName TEXT, Comment TEXT
);
CREATE TABLE Projects (
  ProjectID INTEGER NOT NULL PRIMARY KEY,
  Title TEXT,
  Status TEXT
);
INSERT INTO Folders (FolderID, FolderPath, FolderName, FolderSize, Protection, Status)
  VALUES (1, 'runs', 'run1', 100, 0, 'added'),
         (2, 'runs/my runs', 'run2', 200, 0, 'added'),
         (3, 'runs', 'run''3', 300, 0, 'added');
INSERT INTO Projects (ProjectID, Title, Status) VALUES (7, 'test project', 'initiated');
SQL
}

# run_in <mngr> <folder> <bash code>: source the shared functions of <mngr>,
# read its yaml file of allowed terms, then run the code in <folder>,
# as the main scripts NCDataMngr.sh and NCProjectMngr.sh do
run_in() {
    local mngr=$1 dir=$2 code=$3
    ( cd "${dir}" && q="'" d='"' "${bash4}" -c '
        for f in "$1"/shared/*_functions.sh; do . "$f"; done
        for y in allowed_status.yaml allowed_terms.yaml; do
            [ -f "$1/${y}" ] && eval "$(parse_yaml "$1/${y}" CONF_)"
        done
        CONF_database_path=$PWD
        CONF_database_name=test.sqlite
        CONF_database_version=9.9
        CONF_mount_transfer_point=$PWD/share
        CONF_mount_transfer_path=runs
        CONF_mount_point=$PWD/share
        CONF_pacbio_sequel=PacBio
        CONF_duc_access=nuc1local
        eval "$2"' _ "${repo}/${mngr}" "${code}" )
}

for mngr in NCDataMngr NCProjectMngr; do
    w=${tmp}/${mngr}
    mkdir -p "${w}"
    make_db "${w}"
    fields="FolderID FolderPath FolderName FolderSize Protection Status Comment"

    # 9. epoch2string: a date with the year 1970, and nothing on stderr
    got=$(run_in "${mngr}" "${w}" 'epoch2string 86400' 2>&1)
    case "${got}" in
        *date:*|*rror*|"") bad "${mngr}: epoch2string 86400 gives '${got}'" ;;
        *1970*) ok "${mngr}: epoch2string 86400 gives a 1970 date with no error" ;;
        *) bad "${mngr}: epoch2string 86400 gives '${got}'" ;;
    esac

    # 4. shared sqlite functions
    got=$(run_in "${mngr}" "${w}" "sqlstr \"o'brien\"")
    check "${mngr}: sqlstr doubles a single quote" "'o''brien'" "${got}"
    got=$(run_in "${mngr}" "${w}" 'csfields Folders')
    check "${mngr}: csfields" "${fields// /,}" "${got}"
    got=$(run_in "${mngr}" "${w}" 'delimited_fields Folders ";"')
    check "${mngr}: delimited_fields with ';'" "${fields// /;}" "${got}"
    got=$(run_in "${mngr}" "${w}" 'delimited_fields Folders " "')
    check "${mngr}: delimited_fields with ' '" "${fields}" "${got}"
    run_in "${mngr}" "${w}" 'validDBFields Folders "FolderID=1 FolderName=run1 FolderSize=5"' >/dev/null
    check "${mngr}: validDBFields accepts 3 valid fields" 0 $?
    got=$(run_in "${mngr}" "${w}" 'validDBFields Folders "FolderID=1 BAD=x"')
    check "${mngr}: validDBFields refuses field BAD" "# BAD is not a valid 'Folders' field" "${got}"
    got=$(run_in "${mngr}" "${w}" 'Querytable2Count Folders "FolderPath=runs/my runs" FolderName=run2' 2>&1)
    check "${mngr}: Querytable2Count with a space in the value" 1 "${got}"
    got=$(run_in "${mngr}" "${w}" 'Querytable2Data Folders "FolderPath=runs/my runs" FolderName=run2' 2>&1)
    check "${mngr}: Querytable2Data with a space in the value" "2|runs/my runs|run2|200|0|added|no comment" "${got}"
    got=$(run_in "${mngr}" "${w}" "Querytable2Count Folders FolderPath=runs \"FolderName=run'3\"" 2>&1)
    check "${mngr}: Querytable2Count with a single quote in the value" 1 "${got}"
    got=$(run_in "${mngr}" "${w}" 'Querytable2Count Folders FolderPath=runs FolderName=nothing' 2>&1)
    check "${mngr}: Querytable2Count finds no row for an unknown name" 0 "${got}"

    # 5. status and protection tools on the Folders table
    if [ "${mngr}" == NCDataMngr ]; then
        tool=${repo}/${mngr}/tools/SetFolderStatus
        got=$(run_in "${mngr}" "${w}" "folderpath=runs foldername=run1 folderstatus='added bad'; . '${tool}'" 2>&1)
        case "${got}" in
            *"is not a valid status"*) ok "${mngr}: SetFolderStatus refuses 'added bad'" ;;
            *) bad "${mngr}: SetFolderStatus accepts 'added bad': ${got}" ;;
        esac
        got=$(run_in "${mngr}" "${w}" "folderpath=runs foldername=run1 folderstatus=run_archived; . '${tool}'" 2>&1)
        # no sqlite error and no 'date:' error (#26)
        case "${got}" in
            *"rror"*|*"date:"*) bad "${mngr}: SetFolderStatus gives an error: ${got}" ;;
            *) ok "${mngr}: SetFolderStatus runs with no sqlite or date error" ;;
        esac
        check "${mngr}: SetFolderStatus writes run_archived" run_archived \
            "$(sqlite3 "${w}/test.sqlite" "SELECT Status FROM Folders WHERE FolderID=1;")"
        run_in "${mngr}" "${w}" "folderpath=runs foldername=\"run'3\" folderstatus=run_archived comment=\"it's done\"; . '${tool}'" >/dev/null 2>&1
        check "${mngr}: SetFolderStatus writes a folder with a single quote" run_archived \
            "$(sqlite3 "${w}/test.sqlite" "SELECT Status FROM Folders WHERE FolderID=3;")"
        check "${mngr}: SetFolderStatus writes the Actions row" \
            "SetFolderStatus|changed from 'added' to 'run_archived' (it's done)" \
            "$(sqlite3 "${w}/test.sqlite" "SELECT ActionName, Comment FROM Actions WHERE FolderID=3;")"
    fi

    # SetProtection: a folder has a protection, a project has none (#25: NCDataMngr only)
    if [ "${mngr}" == NCDataMngr ]; then
        tool=${repo}/${mngr}/tools/SetProtection
        got=$(run_in "${mngr}" "${w}" "folderpath=runs foldername=run1 protection='1 0'; . '${tool}'" 2>&1)
        case "${got}" in
            *"is not a valid value"*) ok "${mngr}: SetProtection refuses '1 0'" ;;
            *) bad "${mngr}: SetProtection accepts '1 0': ${got}" ;;
        esac
        run_in "${mngr}" "${w}" "folderpath=runs foldername=run1 protection=1; . '${tool}'" >/dev/null 2>&1
        check "${mngr}: SetProtection writes 1" 1 \
            "$(sqlite3 "${w}/test.sqlite" "SELECT Protection FROM Folders WHERE FolderID=1;")"
        check "${mngr}: SetProtection writes the Actions row" "SetFolderProtection|changed from '0' to '1' ()" \
            "$(sqlite3 "${w}/test.sqlite" "SELECT ActionName, Comment FROM Actions WHERE FolderID=1 AND ActionName='SetFolderProtection';")"
    fi

    # 5. SetProjectStatus on the Projects table (NCProjectMngr only)
    if [ "${mngr}" == NCProjectMngr ]; then
        tool=${repo}/${mngr}/tools/SetProjectStatus
        got=$(run_in "${mngr}" "${w}" "projectid=7 status='wetlab bad'; . '${tool}'" 2>&1)
        case "${got}" in
            *"is not a valid status"*) ok "${mngr}: SetProjectStatus refuses 'wetlab bad'" ;;
            *) bad "${mngr}: SetProjectStatus accepts 'wetlab bad': ${got}" ;;
        esac
        got=$(run_in "${mngr}" "${w}" "projectid='7 or 1=1' status=delivered; . '${tool}'" 2>&1)
        case "${got}" in
            *"is not a valid ProjectID"*) ok "${mngr}: SetProjectStatus refuses ProjectID '7 or 1=1'" ;;
            *) bad "${mngr}: SetProjectStatus accepts ProjectID '7 or 1=1': ${got}" ;;
        esac
        got=$(run_in "${mngr}" "${w}" "projectid=8 status=delivered; . '${tool}'" 2>&1)
        case "${got}" in
            *"no project with ProjectID 8"*) ok "${mngr}: SetProjectStatus refuses an unknown ProjectID" ;;
            *) bad "${mngr}: SetProjectStatus accepts the unknown ProjectID 8: ${got}" ;;
        esac
        run_in "${mngr}" "${w}" "projectid=7 status=delivered; . '${tool}'" >/dev/null 2>&1
        check "${mngr}: SetProjectStatus writes delivered (a status of allowed_terms.yaml)" delivered \
            "$(sqlite3 "${w}/test.sqlite" "SELECT Status FROM Projects WHERE ProjectID=7;")"
    fi
done

# 6. UpdateAllFolderSizes (NCDataMngr only): the DUC size comes from a stub
w=${tmp}/NCDataMngr
run_in NCDataMngr "${w}" "get_folder_size_local() { echo 999; }; . '${repo}/NCDataMngr/tools/UpdateAllFolderSizes'" >/dev/null 2>&1
check "UpdateAllFolderSizes: new size for 'runs/my runs/run2'" 999 \
    "$(sqlite3 "${w}/test.sqlite" "SELECT FolderSize FROM Folders WHERE FolderID=2;")"
check "UpdateAllFolderSizes: new size for 'runs/run1'" 999 \
    "$(sqlite3 "${w}/test.sqlite" "SELECT FolderSize FROM Folders WHERE FolderID=1;")"
check "UpdateAllFolderSizes: new size for \"runs/run'3\"" 999 \
    "$(sqlite3 "${w}/test.sqlite" "SELECT FolderSize FROM Folders WHERE FolderID=3;")"

# 7. CreateEmptyDB from the real dump of each manager
for mngr in NCDataMngr NCProjectMngr; do
    w=${tmp}/${mngr}
    dump=${repo}/NCDataMngr/NCDataMngr_dump.sql; version=9.9; table=NextCloud_Folders
    if [ "${mngr}" == NCProjectMngr ]; then
        dump=${repo}/NCProjectMngr/NCProjectDB_dump.sqlite; version=1.1; table=Projects
    fi
    got=$(run_in "${mngr}" "${w}" "CONF_database_name=empty.sqlite CONF_database_dump='${dump}'; . '${repo}/${mngr}/tools/CreateEmptyDB'" 2>&1)
    case "${got}" in
        *"rror"*) bad "${mngr}: CreateEmptyDB gives an error: ${got}" ;;
        *) ok "${mngr}: CreateEmptyDB runs with no error" ;;
    esac
    check "${mngr}: CreateEmptyDB makes the table ${table}" 1 \
        "$(sqlite3 "${w}/empty.sqlite" "SELECT COUNT(*) FROM sqlite_master WHERE name='${table}';")"
    check "${mngr}: CreateEmptyDB writes the version row (the last row)" "${version}" \
        "$(sqlite3 "${w}/empty.sqlite" "SELECT vnum FROM version ORDER BY rowid DESC LIMIT 1;")"
done

# 8. AddPacbioFolders on the database that CreateEmptyDB made from the real dump
w=${tmp}/NCDataMngr
mkdir -p "${w}/share/runs/PacBio/r1/r54094_20200101_120000_exp12'34"
add="CONF_database_name=empty.sqlite; get_folder_size_local() { echo 555; }; . '${repo}/NCDataMngr/tools/AddPacbioFolders'"
run_in NCDataMngr "${w}" "${add}" >/dev/null 2>&1
check "AddPacbioFolders: adds the run folder" "runs/PacBio/r1|r54094_20200101_120000_exp12'34|555|exp12'34|added" \
    "$(sqlite3 "${w}/empty.sqlite" "SELECT FolderPath, FolderName, FolderSize, ProjectNR, Status FROM Folders;")"
check "AddPacbioFolders: writes the Actions row" "1|AddPacbioFolders" \
    "$(sqlite3 "${w}/empty.sqlite" "SELECT FolderID, ActionName FROM Actions;")"
got=$(run_in NCDataMngr "${w}" "${add}" 2>&1)
case "${got}" in
    *"already in the DB"*) ok "AddPacbioFolders: the second run finds the folder in the database" ;;
    *) bad "AddPacbioFolders: the second run does not find the folder: ${got}" ;;
esac
check "AddPacbioFolders: the second run adds no row" 1 \
    "$(sqlite3 "${w}/empty.sqlite" "SELECT COUNT(*) FROM Folders;")"

# 10. SetFolderStatus, SAV2archive and Folder2archive on the database that
# CreateEmptyDB made from the real dump: they write the column 'Status' (#24)
# a fake pigz (and md5sum when it is missing) lets the archive tools run here
w=${tmp}/NCDataMngr
mkdir -p "${tmp}/bin"
printf '#!/bin/sh\ncat\n' > "${tmp}/bin/pigz"
if ! "${bash4}" -c 'command -v md5sum' >/dev/null 2>&1; then
    # shellcheck disable=SC2016 # $1 is for the fake md5sum, not for this shell
    printf '#!/bin/sh\necho "0  $1"\n' > "${tmp}/bin/md5sum"
fi
chmod 755 "${tmp}/bin/"*
run=210101_A00001_0001_AHXXXXXXXX_exp1
mkdir -p "${w}/share/runs/NovaSeq6000/${run}/InterOp" "${w}/share/sav/NovaSeq6000" "${w}/share/archive"
touch "${w}/share/runs/NovaSeq6000/${run}/RunInfo.xml" "${w}/share/runs/NovaSeq6000/${run}/RunParameters.xml"
sqlite3 "${w}/empty.sqlite" "INSERT INTO Folders (FolderPath, FolderName, Status) VALUES ('runs/NovaSeq6000', '${run}', 'added');"
fid=$(sqlite3 "${w}/empty.sqlite" "SELECT FolderID FROM Folders WHERE FolderName='${run}';")
pre="PATH='${tmp}/bin':\$PATH; CONF_database_name=empty.sqlite; CONF_mount_transfer_savpath=sav; CONF_mount_transfer_archivepath=archive"
params="folderpath=runs/NovaSeq6000 foldername=${run}"
status_of() { sqlite3 "${w}/empty.sqlite" "SELECT Status FROM Folders WHERE FolderID=${fid};"; }
action_of() { sqlite3 "${w}/empty.sqlite" "SELECT COUNT(*) FROM Actions WHERE FolderID=${fid} AND ActionName='$1';"; }

got=$(run_in NCDataMngr "${w}" "${pre}; ${params} folderstatus=run_transferred; . '${repo}/NCDataMngr/tools/SetFolderStatus'" 2>&1)
case "${got}" in
    *"rror"*) bad "SetFolderStatus on the dump database gives an error: ${got}" ;;
    *) ok "SetFolderStatus on the dump database runs with no error" ;;
esac
check "SetFolderStatus on the dump database writes Status" run_transferred "$(status_of)"
check "SetFolderStatus on the dump database writes the Actions row" 1 "$(action_of SetFolderStatus)"

got=$(run_in NCDataMngr "${w}" "${pre}; ${params}; . '${repo}/NCDataMngr/tools/SAV2archive'" 2>&1)
case "${got}" in
    *"rror"*) bad "SAV2archive on the dump database gives an error: ${got}" ;;
    *) ok "SAV2archive on the dump database runs with no error" ;;
esac
if [ -f "${w}/share/sav/NovaSeq6000/${run}_SAV-archive.tgz" ]; then ok "SAV2archive makes the SAV archive"
else bad "SAV2archive makes no SAV archive: ${got}"; fi
check "SAV2archive on the dump database writes Status" sav_archived "$(status_of)"
check "SAV2archive on the dump database writes the Actions row" 1 "$(action_of SAV2archive)"

got=$(run_in NCDataMngr "${w}" "${pre}; ${params}; . '${repo}/NCDataMngr/tools/Folder2archive'" 2>&1)
case "${got}" in
    *"rror"*) bad "Folder2archive on the dump database gives an error: ${got}" ;;
    *) ok "Folder2archive on the dump database runs with no error" ;;
esac
if [ -f "${w}/share/archive/${run}_archive.tgz" ]; then ok "Folder2archive makes the run archive"
else bad "Folder2archive makes no run archive: ${got}"; fi
check "Folder2archive on the dump database writes Status" run_archived "$(status_of)"
check "Folder2archive on the dump database writes the Actions row" 1 "$(action_of Folder2archive)"

# 11. SetDeliveryDate and SetProjectNumber on the database that CreateEmptyDB
# made from the project dump (#25): they write Projects.Delivery and Projects.ExpNumber
w=${tmp}/NCProjectMngr
sqlite3 "${w}/empty.sqlite" "INSERT INTO Projects (ProjectID, Title, Status) VALUES (7, 'test project', 'initiated');"
pre="CONF_database_name=empty.sqlite"
value_of() { sqlite3 "${w}/empty.sqlite" "SELECT IFNULL($1, 'NULL') FROM Projects WHERE ProjectID=7;"; }
refuses() { # refuses <tool> <params> <expected text> <label>
    local got
    got=$(run_in NCProjectMngr "${w}" "${pre}; $2; . '${repo}/NCProjectMngr/tools/$1'" 2>&1)
    case "${got}" in
        *"$3"*) ok "$1 refuses $4" ;;
        *) bad "$1 accepts $4: ${got}" ;;
    esac
}

tool=SetDeliveryDate
got=$(run_in NCProjectMngr "${w}" "${pre}; projectid=7 deliverydate=2026-02-28; . '${repo}/NCProjectMngr/tools/${tool}'" 2>&1)
case "${got}" in
    *"rror"*|*"date:"*) bad "${tool} on the dump database gives an error: ${got}" ;;
    *) ok "${tool} on the dump database runs with no error" ;;
esac
check "${tool} writes 2026-02-28 in Projects.Delivery" 2026-02-28 "$(value_of Delivery)"
refuses "${tool}" "projectid=7 deliverydate=2026-02-30" "is not a valid date" "the date 2026-02-30"
refuses "${tool}" "projectid=7 deliverydate=20260228" "is not a valid date" "the date 20260228"
refuses "${tool}" "projectid=7 deliverydate=\"2026-02-28' OR 1=1\"" "is not a valid date" "a date with SQL in it"
refuses "${tool}" "projectid='7 or 1=1' deliverydate=now" "is not a valid ProjectID" "ProjectID '7 or 1=1'"
refuses "${tool}" "projectid=8 deliverydate=now" "no project with ProjectID 8" "an unknown ProjectID"
check "${tool} keeps the date after the refusals" 2026-02-28 "$(value_of Delivery)"
run_in NCProjectMngr "${w}" "${pre}; projectid=7 deliverydate=now; . '${repo}/NCProjectMngr/tools/${tool}'" >/dev/null 2>&1
check "${tool} writes today for 'now'" "$(date +%Y-%m-%d)" "$(value_of Delivery)"
run_in NCProjectMngr "${w}" "${pre}; projectid=7 deliverydate=null; . '${repo}/NCProjectMngr/tools/${tool}'" >/dev/null 2>&1
check "${tool} writes NULL for 'null'" NULL "$(value_of Delivery)"

tool=SetProjectNumber
got=$(run_in NCProjectMngr "${w}" "${pre}; projectid=7 expnumber=3456; . '${repo}/NCProjectMngr/tools/${tool}'" 2>&1)
case "${got}" in
    *"rror"*) bad "${tool} on the dump database gives an error: ${got}" ;;
    *) ok "${tool} on the dump database runs with no error" ;;
esac
check "${tool} writes the integer 3456 in Projects.ExpNumber" "3456|integer" \
    "$(sqlite3 "${w}/empty.sqlite" "SELECT ExpNumber, typeof(ExpNumber) FROM Projects WHERE ProjectID=7;")"
refuses "${tool}" "projectid=7 expnumber=exp3456" "is not a valid experiment number" "'exp3456'"
refuses "${tool}" "projectid=7 expnumber='3456 OR 1=1'" "is not a valid experiment number" "a number with SQL in it"
refuses "${tool}" "projectid='7 or 1=1' expnumber=1" "is not a valid ProjectID" "ProjectID '7 or 1=1'"
refuses "${tool}" "projectid=8 expnumber=1" "no project with ProjectID 8" "an unknown ProjectID"
check "${tool} keeps the number after the refusals" 3456 "$(value_of ExpNumber)"
run_in NCProjectMngr "${w}" "${pre}; projectid=7 expnumber=0042; . '${repo}/NCProjectMngr/tools/${tool}'" >/dev/null 2>&1
check "${tool} writes 42 for '0042'" 42 "$(value_of ExpNumber)"
run_in NCProjectMngr "${w}" "${pre}; projectid=7 expnumber=null; . '${repo}/NCProjectMngr/tools/${tool}'" >/dev/null 2>&1
check "${tool} writes NULL for 'null'" NULL "$(value_of ExpNumber)"

# 12. the tools that came from the nuc1 copy (#29)
# 12a. each action has its tool; every tool and shared file passes 'bash -n'
for a in $(grep -E '^[A-Za-z0-9_]+:' NCDataMngr/allowed_actions.yaml | cut -d: -f1); do
    if [ -f "NCDataMngr/tools/${a}" ]; then ok "NCDataMngr: the action ${a} has its tool"
    else bad "NCDataMngr: the action ${a} of allowed_actions.yaml has no tool"; fi
done
badsyntax=""
for f in NCDataMngr/tools/* NCDataMngr/shared/*.sh NCDataMngr/NCDataMngr.sh; do
    "${bash4}" -n "${f}" 2>/dev/null || badsyntax="${badsyntax} ${f}"
done
check "NCDataMngr: every tool and shared file passes bash -n" "" "${badsyntax}"
n=$(grep -c '\${d}' NCDataMngr/shared/ts_*.sh | awk -F: '{s+=$2} END {print s}')
check "no \${d} quoting in the ts_ shared functions" 0 "${n}"

# 12b. the dump: FolderMount and Status in the three folder tables
w=${tmp}/NCDataMngr
for tbl in Folders NextCloud_Folders Project_Folders; do
    for col in FolderMount Status; do
        check "dump: ${tbl} has the column ${col}" 1 \
            "$(sqlite3 "${w}/empty.sqlite" "SELECT COUNT(*) FROM pragma_table_info('${tbl}') WHERE name='${col}';")"
    done
done
check "dump: FolderMount is the last column of Folders (as on nuc1)" FolderMount \
    "$(sqlite3 "${w}/empty.sqlite" "SELECT name FROM pragma_table_info('Folders') ORDER BY cid DESC LIMIT 1;")"

# 12c. SetFolderStatus accepts each status of allowed_status.yaml, one after the other
# (a folder gets many Actions rows with the same ActionName: the dump has no unique index for it)
sqlite3 "${w}/empty.sqlite" "INSERT INTO Folders (FolderPath, FolderName, Status) VALUES ('runs/status', 'st1', 'added');"
statuses=$(sed -n '/^folder:/,/^$/p' NCDataMngr/allowed_status.yaml | grep 'status:' | cut -d'"' -f2)
for s in deleted recovered project_archived; do
    case " ${statuses} " in
        *" ${s} "*) ok "allowed_status.yaml lists the status ${s}" ;;
        *) bad "allowed_status.yaml does not list the status ${s}" ;;
    esac
done
for s in ${statuses}; do
    got=$(run_in NCDataMngr "${w}" "CONF_database_name=empty.sqlite; folderpath=runs/status foldername=st1 folderstatus=${s}; . '${repo}/NCDataMngr/tools/SetFolderStatus'" 2>&1)
    case "${got}" in
        *"not a valid"*|*"rror"*) bad "SetFolderStatus refuses or fails on the status ${s}: ${got}" ;;
        *) check "SetFolderStatus accepts the status ${s}" "${s}" \
            "$(sqlite3 "${w}/empty.sqlite" "SELECT Status FROM Folders WHERE FolderName='st1';")" ;;
    esac
done

# 12d. SetFolderStatus with the full path of a NextCloud folder and of a Projects folder
sqlite3 "${w}/empty.sqlite" "INSERT INTO NextCloud_Folders (FolderMount, FolderPath, FolderName, FolderType, FolderSize) VALUES ('/mnt/d', 'nc/001_Runs', 'n1', 'Runs', 5);
INSERT INTO Project_Folders (FolderMount, FolderPath, FolderName, FolderSize) VALUES ('/mnt/d', 'Projects', 'p1', 7);"
mounts="CONF_database_tables_NextCloud=NextCloud_Folders CONF_database_tables_Projects=Project_Folders CONF_database_tables_Runs=Folders"
mounts="${mounts} CONF_mount_data_point=/mnt/d CONF_mount_data_nextcloudpath=nc CONF_mount_projects_point=/mnt/d CONF_mount_projects_projectspath=Projects"
run_in NCDataMngr "${w}" "CONF_database_name=empty.sqlite ${mounts}; folderpath=/mnt/d/nc/001_Runs foldername=n1 folderstatus=pre_trashed; . '${repo}/NCDataMngr/tools/SetFolderStatus'" >/dev/null 2>&1
check "SetFolderStatus with a full path writes NextCloud_Folders.Status" pre_trashed \
    "$(sqlite3 "${w}/empty.sqlite" "SELECT Status FROM NextCloud_Folders WHERE FolderName='n1';")"
run_in NCDataMngr "${w}" "CONF_database_name=empty.sqlite ${mounts}; folderpath=/mnt/d/Projects foldername=p1 folderstatus=project_archived; . '${repo}/NCDataMngr/tools/SetFolderStatus'" >/dev/null 2>&1
check "SetFolderStatus with a full path writes Project_Folders.Status" project_archived \
    "$(sqlite3 "${w}/empty.sqlite" "SELECT Status FROM Project_Folders WHERE FolderName='p1';")"
got=$(run_in NCDataMngr "${w}" "CONF_database_name=empty.sqlite ${mounts}; folderpath=/mnt/d/Projects foldername=nothing folderstatus=deleted; . '${repo}/NCDataMngr/tools/SetFolderStatus'" 2>&1)
case "${got}" in
    *"not found in the database"*) ok "SetFolderStatus refuses a folder that is not in the database" ;;
    *) bad "SetFolderStatus does not refuse an unknown folder: ${got}" ;;
esac

# 12e. CleanUp (dry run): two protected folders are both kept
sqlite3 "${w}/empty.sqlite" "INSERT INTO Folders (FolderMount, FolderPath, FolderName, Protection, Status) VALUES
  ('/m', 'runs', 'pa', 1, 'added'), ('/m', 'runs', 'pb', 1, 'added'), ('/m', 'runs', 'pc', 0, 'added');"
printf '%s\n' '/m/runs/pa,1,1' '/m/runs/pb,1,1' '/m/runs/pc,1,1' > "${w}/list.txt"
got=$(run_in NCDataMngr "${w}" "CONF_database_name=empty.sqlite; location=Runs file='${w}/list.txt' dry=TRUE; . '${repo}/NCDataMngr/tools/CleanUp'" 2>&1)
case "${got}" in
    *"kept (2 files)"*"moved to PreTrash (1 files)"*) ok "CleanUp keeps 2 protected folders and moves the other one" ;;
    *) bad "CleanUp does not keep 2 protected folders: ${got}" ;;
esac

# 12f. a single quote in a folder name: ts_insert_sql_projects writes it, ListFolder reads it
mkdir -p "${w}/tmpf"
run_in NCDataMngr "${w}" "CONF_database_name=empty.sqlite CONF_nextcloud_tmpfolder='${w}/tmpf' creator=t creatorversion=1; ts_insert_sql_projects \"/mnt/d,Projects,it's,5,1234,added,1700000000\"" >/dev/null 2>&1
check "ts_insert_sql_projects writes a folder name with a single quote" "it's|1234|added" \
    "$(sqlite3 "${w}/empty.sqlite" "SELECT FolderName, ProjectNumber, Status FROM Project_Folders WHERE FolderName='it''s';")"
check "ts_insert_sql_projects writes its Actions row" "t|Folder last modified" \
    "$(sqlite3 "${w}/empty.sqlite" "SELECT Creator, Comment FROM Actions WHERE FolderID=(SELECT FolderID FROM Project_Folders WHERE FolderName='it''s');")"
got=$(run_in NCDataMngr "${w}" "CONF_database_name=empty.sqlite; location=Projects dirname=\"Projects/it's\"; . '${repo}/NCDataMngr/tools/ListFolder'" 2>&1)
case "${got}" in
    *"/mnt/d/Projects/it's"*) ok "ListFolder finds a folder name with a single quote" ;;
    *) bad "ListFolder does not find the folder with a single quote: ${got}" ;;
esac

if [ "${fail}" -eq 0 ]; then echo "PASS: all checks"; else echo "FAIL: see above"; fi
exit "${fail}"
