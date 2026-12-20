# shared functions for NCDataMngr
# StŽphane Plaisance - VIB-Nucleomics Core - 2019-12-23 v1.0
#
# commented echo can be used to debug
# please add inline documentation to explain your code
# also add example ActionScript usage in your comments


#--------------------------------------------------------------------------------------
# SQLITE3 FUNCTIONS
#--------------------------------------------------------------------------------------

# add to actions relying on relation at each sqlite3 call 'PRAGMA foreign_keys = ON'

#--------------------------------------------------------------------------------------
# quote a value for sqlite: put it in single quotes and double each single quote in it
# sqlite3 3.41 and later reads a double-quoted value as a column name (#21)
# example: sqlstr "o'brien" => 'o''brien'

function sqlstr() # quote a value for sqlite: 'value', with each ' doubled
{
  local s=${1//\'/\'\'}
  printf "'%s'" "${s}"
}


#--------------------------------------------------------------------------------------
# get the version of the current DB

function DBversion() # get the version of the current DB
{
  sqlite3 "${CONF_database_path}/${CONF_database_name}" 'SELECT * FROM version;'
}


#--------------------------------------------------------------------------------------
# get the list of fields in a sqlite table
# required by (addRow2Folders, addRow2Actions)

function listfields() # get the list of fields in a sqlite table
{
  table=$1
  sqlite3 "${CONF_database_path}/${CONF_database_name}" "PRAGMA table_info(${table});" | tr "\r" "\n"
}


#--------------------------------------------------------------------------------------
# get the list of fields in a sqlite table and return csv or custom delimited-list
# specific to csv


function csfields () # get the list of fields in a sqlite table and return csv or custom delimited-list
{
  table=$1
  fields=()
  # one PRAGMA row per line: cid|name|type|notnull|dflt_value|pk
  mapfile -t fieldlist < <(listfields "${table}")
  for f in "${fieldlist[@]}"; do
    IFS='|' read -r -a a <<< "${f}"
    fields+=( "${a[1]}" )
  done
  # join with ',' (the first character of IFS)
  local IFS=','
  echo "${fields[*]}"
}


# more generic version of above but with csv as default
# list of fields with chosen separator (or ',' as default)


function delimited_fields() # call csfields on table '$1' and return with specific delimiter '$2'
{
  table=$1
  delim=${2:-","}
  fields=()
  # one PRAGMA row per line: cid|name|type|notnull|dflt_value|pk
  mapfile -t fieldlist < <(listfields "${table}")
  for f in "${fieldlist[@]}"; do
    IFS='|' read -r -a a <<< "${f}"
    fields+=( "${a[1]}" )
  done
  # join with the delimiter (the first character of IFS)
  local IFS="${delim}"
  echo "${fields[*]}"
}


#--------------------------------------------------------------------------------------
# check if table '$1' has fields '$@' (array of field=value ...)


function validDBFields() # check if table '$1' has fields '$@' (array of field=value ...)
{
  table=$1
  row=( $(echo $2) ); # an array of value pairs field=value to build a table row

  # fetch the current table fields into a new array
  existing_fields=( $(delimited_fields "${table}" " ") )
  # echo "# existing fields are: ${existing_fields[@]}"

  # check keys in all pairs 
  for pair in "${row[@]}"; do
    # convert row into two arrays, one for fields and one for values
    declare -a k=()
    declare -a v=()

    # transpose row into a new array
    res=$(pairlist2arrays "${pair}")
    # echo "res has content: ${res[@]}"
    IFS='|' read -a ar <<< "${res}"
    # echo "keys are: ${ar[O]}";     # => FolderID Creator BAD

    # ar[0] holds the keys and ar[1] the values: split the keys into an array
    read -r -a keys <<< "${ar[0]}"

    # check if all keys are valid
    for k in "${keys[@]}"; do
      inArray "${k}" "${existing_fields[@]}" || { echo "# ${k} is not a valid '"${table}"' field"; return 1; }
    done
  done
  
  # echo "# all fields are valid"
  return 0
}


#--------------------------------------------------------------------------------------
# send a query on a table + fields and return the row count
# several field=value pairs can be provided to build a specific query
# example arguments: Folders FolderPath=<...> FolderName=<...>
# obviously the fields should exist in that table
# the function returns the number of matching rows
# 0 means that the row does not exist

function Querytable2Count() # send a query on a table + fields and return the row count
{
  table=$1
  shift
  query=( "$@" ); # an array of value pairs field=value to build a table row

  # build base sqlite SELECT call
  sqlq="SELECT COUNT(*) FROM ${table} WHERE "

  # add WHERE clause(s)
  wherec=""
  for kv_pair in "${query[@]}"; do
    # split one pair at the first '=': the value can hold a '=' or a space
    key=${kv_pair%%=*}
    value=${kv_pair#*=}
    wherec="${wherec} AND ${key}=$(sqlstr "${value}")"
  done

  # concatenate run and return count
  sqlq=${sqlq}${wherec# AND }
  # echo "# ${sqlq}"
  sqlite3 "${CONF_database_path}/${CONF_database_name}" "${sqlq};"
}


#--------------------------------------------------------------------------------------
# send a query on a table + fields and return the filtered rows
# several field=value pairs can be provided to build a specific query
# example arguments: Folders FolderPath=<...> FolderName=<...>
# obviously the fields should exist in that table
# the function returns the full rows with | separators

function Querytable2Data() # send a query on a table + fields and return the filtered rows
{
  table=$1
  shift
  query=( "$@" ); # an array of value pairs field=value to build a table row

  # build base sqlite SELECT call
  sqlq="SELECT * FROM ${table} WHERE "

  # add WHERE clause(s)
  wherec=""
  for kv_pair in "${query[@]}"; do
    # split one pair at the first '=': the value can hold a '=' or a space
    key=${kv_pair%%=*}
    value=${kv_pair#*=}
    wherec="${wherec} AND ${key}=$(sqlstr "${value}")"
  done

  # concatenate run and return count
  sqlq=${sqlq}${wherec# AND }
  # echo "# ${sqlq}"
  sqlite3 "${CONF_database_path}/${CONF_database_name}" "${sqlq};"
}

#--------------------------------------------------------------------------------------
# add rows to table
# a second version will take care of batch import from a file

# in dev not working yet

function addRow2Table() # add rows to table (@work)
{
  table=$1
  row=$2
  # parse all pairs 
  for pair in "${row[@]}"; do
    # convert row into two arrays, one for fields and one for values
    declare -a k=()
    declare -a v=()
    # transpose row into a new array
    res=$(pairlist2arrays "${pair}")
    # echo "res has content: ${res[@]}"
    IFS='|' read -a ar <<< "${res}"
    #echo "keys are: ${ar[O]}";     # => FolderID Creator BAD
    #echo "values are: ${ar[1]}";     # => FolderID Creator BAD

    # fetch the current table fields into a new array
    existing_fields=( $(delimited_fields "${table}" " ") )

    # ar[0] holds the keys and ar[1] the values: split the keys into an array
    read -r -a keys <<< "${ar[0]}"

    # check if all keys are valid
    for k in "${keys[@]}"; do
    inArray "${k}" "${existing_fields[@]}" \
      || { echo "# ${k} is not a valid '"${table}"' field"; }
    done
  done
}
