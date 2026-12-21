# NCDataManagement

manage the data on T: and L: for the different NC data folders related to NC activities (raw run data, NextCloud, Projects)

# Integrated solution
* **NCDataMngr**: bash toolbox to collect and store info about Folders on the various shares (a shiny viewer is also included as a template for future developments)

## **NCDataMngr action scripts**
Action scripts are commands that perform simple actions, they are launched by the main script **NCDataMngr** with or without extra parameters. The current Actions can be divided in several categories:

### Housekeeping and developer actions

* ActionDemo
  "Shows a simple example for passing variables to an Action script"

* CreateEmptyDB
  "Creates a sqlite2 database based on the dump file defined in 'run_config.yaml' as '${CONF_database_dump}'"

* DBListFields
  "Shows a list of all fields defined in the DB tables (non *View tables); adding '-p details' shows the table design details"

* ListFunctions
  "list custom functions in shared/*_functions.sh files"

* ListOptions
  "Shows the list of all variables defined in 'run_config.yaml'"

### T:/0003_Runs Storage scanning actions

* ShareStatus
  "Shows the current usage of the share defined in 'run_config.yaml' as '${CONF_mount_transfer_point}/${CONF_mount_transfer_path}'; adding '-p <subfolder>' allows going deeper (eg -p NovaSeq6000)"

* AddGridIonFolders
  "Browses '${CONF_mount_transfer_point}/${CONF_mount_transfer_path}' and adds database records for new GridIon Run folders (identified by their name eg. YYYYMMDD_HHMM_DevicePOS_FlowcellID_Code_expXXXX)"

* AddIlluminaFolders
  "Browses '${CONF_mount_transfer_point}/${CONF_mount_transfer_path}' and adds database records for new Illumina Run folders (identified by their name eg. 190807_7001450_0488_AH3HVFBCX3_exp3209)"

* AddPacbioFolders
  "Browses '${CONF_mount_transfer_point}/${CONF_mount_transfer_path}' and adds database records for new Pacbio Run folders (identified by their name: r54094_YYYYMMDD_HHMMSS_expXXXX)"

* UpdateAllFolderSizes
  "Scans all folderpath/foldername from DB in DUC and adapt their size in DB if changed"

### Storage modifying actions

* Folder2archive
  "Creates a tgz archive of a complete Folder into '${CONF_mount_transfer_archivepath}' defined in 'run_config.yaml' to prepare it for delivery"

* SAV2archive
  "Extracts the SAV data from an Illumina Run-folder and archives it in '${CONF_mount_transfer_savpath}' defined in 'run_config.yaml'"

### Database editing actions

* SetDeliveryDate
  "Sets the Delivery Date for a Folder (the folder was provided to the customer)"

* SetFolderStatus
  "Changes the status of a Folder record with one of the choices from 'allowed_status.yaml'"

* SetProjectNumber
  "Sets the ProjectNumber(s) associated with a Folder (if more than one, use '-' eg. 'exp1234-exp1245')"

* SetProtection
  "Changes the protection status of a Folder record (value can be 0 for unprotected or 1 for protected)"

### Actions that came from the nuc1 copy (2026-12-21, #29)

These tools were made on nuc1 (`/opt/ncdatamanagement`) and are now in this repo.
They use the tables `NextCloud_Folders` and `Project_Folders` and the column `FolderMount` of the dump,
and the extra keys of `run_config.yaml` (`database: tables`, `mount: data|projects|nextcloud|synology`,
`nextcloud`, `limitdefaults`, `emails`; optional `mail: from` and `mail: fromname`).
The secrets stay out of the repo: the mysql password file and the ssh key are named in `run_config.yaml`.
The dump of the Folders table and `SetFolderStatus` write the column `Status` (never `FolderStatus`).

* AddProjectFolders, AddElementBiosciencesFolders, AddNextCloudFolders
  "Add database records for the Project folders, the ElementBiosciences runs or the NextCloud folders"

* AddIMGIFolders
  "Not finished on nuc1: a copy of AddElementBiosciencesFolders; it has no entry in 'allowed_actions.yaml'"

* UpdateFolders, UpdateAllNextCloudSizes
  "Scan a location for new folders (NextCloud|Runs|Projects); update the sizes of the NextCloud or Project folders from DUC"

* ListFolder, ListFoldersOlderThan, ListProtectedFiles
  "Show the actions of one folder; list the folders that are old enough for PreTrash or deletion (or mail the list); list the protected folders"

* CleanUp, DeleteFolder, RestoreFromPretrash, ArchiveProjects, SetFolderPath
  "Move old folders to PreTrash or delete them from the list of ListFoldersOlderThan (dry run by default); delete one folder; restore a folder from PreTrash; move project folders into their NNNN-NNNN archive folder; change the path of a folder in the database"

* CheckBaseSpace
  "Show the size of the Projects and runs on Illumina BaseSpace (needs `bs`); can mail the result to `emails` of 'run_config.yaml'"

# Utilities

Besides the integrated tools, additional utilities put here help admins and IT to manage our Storage.

* **getProjectsInfo**: script to collect date and size from folders on L:/Projects


last update 2020-10-08, v1.0
SP@NC