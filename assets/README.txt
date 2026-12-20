-------------------------------------------------------------------------
README.txt
-------------------------------------------------------------------------

Data provided by the VIB Nucleomics core (nucleomics@vib.be).

DOWNLOAD USING CURL COMMAND LINE

The shared link would be like this https://nextnuc.gbiomed.kuleuven.be/index.php/s/XZYXZYXZY
where you could identify the token (e.g. XZYXZYXZY) and you should have received a password (e.g. we call it here l_connect_pwd) to access to it.

	token=XZYXZYXZY
	l_connect_pwd=XXXX 

You need also to specify which file you want to download. Usually the data are in archive format (e.g. exp0000.tar.gz).
	FILENAME=exp0000.tar.gz 

    curl -f -C - \
      -u "${token}:${l_connect_pwd}" \
      -o "${FILENAME}" \
      "https://nextnuc.gbiomed.kuleuven.be/public.php/webdav/${FILENAME}"

notes:
-f   stop on an HTTP error instead of writing the server's error page into
       ${FILENAME} (a wrong password otherwise leaves you with a small
       corrupt "tar")
-C - resume an interrupted download; re-run the same command to continue.


DOWNLOAD USING WRAPPER SCRIPT

You can use a wrapper script available at https://github.com/aertslab/nextcloud_share_url_downloader
The tool only requires the link and password.
Then it lists the content of the share and allows you to select which files you want to download.


DOWNLOAD USING CURL COMMAND LINE (Windows)

The easiest route is the real curl that ships with Windows 10 and later. Your Linux command works almost as-is: curl.exe -C - -u "token:pwd" -o outputfile webdavpath/inputfile. Type curl.exe and not curl, because in 5.1 curl is an alias for Invoke-WebRequest.
If you don't have curl.exe, use the following lines for Invoke-WebRequest commands.

# set up variables
$FILENAME=exp0000.tar
$token=XZYXZYXZY
$l_connect_pwd=XXXX 

# using powershell 5.1

$pair  = "$token:$l_connect_pwd"
$b64   = [Convert]::ToBase64String([Text.Encoding]::ASCII.GetBytes($pair))
$headers = @{ Authorization = "Basic $b64" }
Invoke-WebRequest -Uri "https://nextnuc.gbiomed.kuleuven.be/public.php/webdav/$FILENAME" -OutFile "$FILENAME" -Headers $headers

# PowerShell 7+ (supports resume, like curl -C -):

$cred = New-Object System.Management.Automation.PSCredential("$token", (ConvertTo-SecureString "$l_connect_pwd" -AsPlainText -Force))
Invoke-WebRequest -Uri "https://nextnuc.gbiomed.kuleuven.be/public.php/webdav/$FILENAME" `
  -OutFile "$FILENAME" `
  -Credential $cred `
  -Authentication Basic `
  -Resume

Notes:
Speed on 5.1: for large files, put $ProgressPreference = 'SilentlyContinue' before the command. The progress bar can make the download much slower.


CHECK YOUR DOWNLOAD WITH THE CHECK PAGE

If this folder holds a file NC_verify_offline_<version>.html, use it to
check that the downloaded archives are complete and intact. The version
number in the name can differ from delivery to delivery. This page is a
check tool of the Nucleomics Core.
It works offline in a recent Chrome, Edge or Firefox. Your files stay on
your computer: the page sends nothing.

1. Download the page together with the data. Put the page, the archives
   (.tar or .tar.gz) and their .sha256 files in ONE folder. Do the check before you unpack.
2. Open the page in your browser (double-click it).
3. Click "Start scan" and select the folder of step 1. If the browser asks
   if the page may view the files, allow it.
4. Keep the tab open and in front until the result shows. A large delivery
   can take some time.
5. Read the result:
   - "THE FILE IS COMPLETE AND INTACT" (or "ALL n FILES ARE COMPLETE AND
     INTACT"): your download is correct.
   - "PROBLEM": the page lists the files with a problem. Download these
     files again, then do the check again.
6. The page saves a short report (file names, sizes, checksums and the
   result) on your computer, usually in your Downloads folder. Please
   e-mail this report to nucleomics@vib.be.


CHECK TRANSFER BY HAND

To check a download without the check page, use the SHA-256 checksum.
Each archive (.tar or .tar.gz) comes with a SHA-256 file. The name of the
SHA-256 file is the name of the archive plus .sha256:
exp0000.tar.sha256 for exp0000.tar, and exp0000.tar.gz.sha256 for
exp0000.tar.gz.
Put the archive and its SHA-256 file in one folder, go to that folder in a
terminal and run the command for your system:

  Linux:   sha256sum -c exp0000.tar.sha256
  macOS:   shasum -a 256 -c exp0000.tar.sha256

Both commands print "exp0000.tar: OK" when the archive is intact.
For a .tar.gz archive, use exp0000.tar.gz.sha256 in the same command.
It prints "exp0000.tar.gz: OK".

  Windows (PowerShell):   Get-FileHash exp0000.tar

Compare the Hash value that it prints with the value in exp0000.tar.sha256
(open that file in Notepad). For a .tar.gz archive, use the name
exp0000.tar.gz in both places. Upper or lower case does not matter.

UNPACK COMPRESSED ARCHIVE

To save disk space and bandwidth over the network all files are saved using compression program.
To unpack a .tar file on a Linux/MacOSX system, you can use the command tar -xvf file.tar
To decompress the tar.gz file on a Linux/MacOSX system, you can use use the command tar -xzvf file.tar.gz
To decompress the tar.gz or .tar file on a Windows system, you can use 7zip (www.7-zip.org/).

------
Keep in mind that we will store your data on our servers only up to three months (starting from the delivery date).
If you have any questions, just contact us. 

The VIB Nucleomics BioIT team.

-------------------------------------------------------------------------
VIB Nucleomics Core - delivery README v1.4 (2026-12-20)
-------------------------------------------------------------------------
