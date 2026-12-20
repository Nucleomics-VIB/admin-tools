#!/usr/bin/env bash

# script: create_nextcloud_share_test.sh
# check the uploads of create_nextcloud_share.sh with a fake cloud-dl (#18)
# 1. cloud-dl -u gets the share FOLDER as destination and a local file named
#    sharing_info.txt (and README.txt), never '.../sharing_info.txt' as destination
# 2. the files are in a private temp folder that is removed at the end
# 3. a cloud-dl that prints no '[+] Done' (exit code 0) gives an ERROR and a non-zero exit
# 4. a file that cloud-dl -l does not list gives a WARNING
# a fake cloud-dl, gh and HOME are in a temporary folder; no network, no real credentials
# usage: tests/create_nextcloud_share_test.sh (from any folder; needs bash and openssl)
#
# Stephane Plaisance (VIB Nucleomics Core) 2026-12-20; v1.0

repo=$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)
work=$(mktemp -d "${TMPDIR:-/tmp}/ncshare_test.XXXXXX")
trap 'rm -rf "${work}"' EXIT
pass=0; fail=0
check() { # description, condition result (0 = ok)
    if [ "$2" -eq 0 ]; then pass=$((pass+1)); echo "PASS: $1"; else fail=$((fail+1)); echo "FAIL: $1"; fi
}

mkdir -p "${work}/bin" "${work}/home"
printf 'host=https://nc.example.org\npath=remote.php/webdav/NUC_Syn_NextCloud/\n' > "${work}/home/.cloudconf"

# fake cloud-dl: log the arguments; -u prints [+] Done unless FAKE_NO_DONE is set;
# -l lists the basenames of the files uploaded so far (except FAKE_HIDE)
cat > "${work}/bin/cloud-dl" <<'FAKE'
#!/usr/bin/env bash
echo "$*" >> "${FAKE_LOG}"
case "$1" in
    -u)
        echo "SRC_CONTENT $(basename "$2") $(head -c 200 "$2" | tr '\n' ' ')" >> "${FAKE_LOG}"
        echo "SRC_DIR $(dirname "$2")" >> "${FAKE_LOG}"
        if [ -z "${FAKE_NO_DONE}" ]; then echo "[+] Done"; else echo "[!] upload refused (409)"; fi
        basename "$2" >> "${FAKE_UPLOADED}"
        ;;
    -l)
        if [ -s "${FAKE_UPLOADED}" ]; then grep -v -x "${FAKE_HIDE:-NOTHING}" "${FAKE_UPLOADED}"; else echo "[!] Error listing files"; fi
        ;;
    -S) echo "x|https://nc.example.org/s/abc|pw|2027-01-19" ;;
    -k) echo "[+] Done" ;;
esac
exit 0
FAKE
# fake gh: no token, so delivery_readme.sh uses the local copy in assets/
printf '#!/usr/bin/env bash\nexit 1\n' > "${work}/bin/gh"
chmod 755 "${work}/bin/cloud-dl" "${work}/bin/gh"

run_share() { # extra environment as arguments; sets out, rc, log
    : > "${work}/log"; : > "${work}/uploaded"
    out=$(env "$@" PATH="${work}/bin:${PATH}" HOME="${work}/home" TMPDIR="${work}" \
        FAKE_LOG="${work}/log" FAKE_UPLOADED="${work}/uploaded" \
        bash "${repo}/create_nextcloud_share.sh" -t 003_PpProjects -f 20261220_test -s 30 2>&1)
    rc=$?
}

# 1. normal run
run_share X=1
grep -q '^-u .*/sharing_info.txt NUC_Syn_NextCloud/003_PpProjects/20261220_test$' "${work}/log"
check "-u sharing_info.txt: destination is the share folder, source is named sharing_info.txt" $?
grep -q '^-u .*/README.txt NUC_Syn_NextCloud/003_PpProjects/20261220_test$' "${work}/log"
check "-u README.txt: destination is the share folder, source is named README.txt" $?
grep -q '^-u ' "${work}/log" && ! grep -Eq '^-u [^ ]+ [^ ]*\.txt$' "${work}/log"
check "no -u call has a file name as destination" $?
grep -q '^SRC_CONTENT sharing_info.txt .*share-URL:https://nc.example.org/s/abc' "${work}/log"
check "sharing_info.txt holds the share URL" $?
[ "${rc}" -eq 0 ] && grep -q 'shared successfully' <<< "${out}"
check "normal run: exit 0 and success message" $?
srcdir=$(grep '^SRC_DIR' "${work}/log" | head -1 | cut -d' ' -f2)
[ -n "${srcdir}" ] && [ ! -e "${srcdir}" ]
check "the temp folder of the uploads is removed at the end" $?
grep -q '^-l NUC_Syn_NextCloud/003_PpProjects/20261220_test$' "${work}/log"
check "cloud-dl -l is run on the share folder after the uploads" $?

# 3. no [+] Done
run_share FAKE_NO_DONE=1
grep -q 'ERROR: upload of sharing_info.txt' <<< "${out}" && [ "${rc}" -ne 0 ]
check "no '[+] Done' (exit code 0): ERROR printed and non-zero exit" $?

# 4. file not listed
run_share FAKE_HIDE=sharing_info.txt
grep -q 'WARNING: sharing_info.txt is not listed' <<< "${out}" && [ "${rc}" -ne 0 ]
check "sharing_info.txt not listed by cloud-dl -l: WARNING and non-zero exit" $?

echo "${pass} passed, ${fail} failed"
[ "${fail}" -eq 0 ]
