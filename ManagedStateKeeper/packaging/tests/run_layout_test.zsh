#!/bin/zsh --no-rcs
#
# Install layout test. Runs packaging/scripts/outset-layout against a temporary
# target root that looks like a Mac upgraded from an older build, and checks:
#
#   - the /usr/local/outset/outset command and /usr/local/outset/Outset.app go
#   - a /usr/local/bin/outset link to them goes, an unrelated link stays
#   - every script folder and every file in it survives unchanged
#   - /etc/paths.d/outset holds the one line, and other paths.d files stay
#   - a second run changes nothing
#   - a link named Outset.app or outset is removed itself, never followed, and
#     nothing is removed through a linked /usr/local/outset
#   - old log files move to the managed log directory, but a planted link or
#     hard link named outset.log* does not
#
# Needs no root and touches nothing outside its temporary folder:
#
#   ManagedStateKeeper/packaging/tests/run_layout_test.zsh

set -u

LAYOUT="${0:A:h:h}/scripts/outset-layout"
APP_MACOS="/Applications/Utilities/Managed State Keeper.app/Contents/MacOS"
WORK="$(/usr/bin/mktemp -d)"
trap '/bin/rm -rf "${WORK}"' EXIT
ROOT="${WORK}/root"
OUTSET="${ROOT}/usr/local/outset"
FOLDERS=(boot-once boot-every login-once login-every login-privileged-once
         login-privileged-every login-window on-demand on-demand-privileged
         backup share payload)

failures=0
check() {
    if eval "$2"; then
        print "PASS  $1"
    else
        print "FAIL  $1"
        failures=$(( failures + 1 ))
    fi
}

seed() {
    /bin/rm -rf "${ROOT}"
    /bin/mkdir -p "${OUTSET}" "${ROOT}/usr/local/bin" "${ROOT}/private/etc/paths.d"
    for folder in ${FOLDERS}; do
        /bin/mkdir -p "${OUTSET}/${folder}/nested"
        print "echo ${folder}" > "${OUTSET}/${folder}/sample.sh"
        print "nested ${folder}" > "${OUTSET}/${folder}/nested/data.txt"
    done
    print "kept" > "${OUTSET}/note.txt"
    print "/usr/local/other" > "${ROOT}/private/etc/paths.d/other"
    /bin/ln -s /opt/other/bin/tool "${ROOT}/usr/local/bin/tool"
}

kept_files() {
    (cd "${ROOT}" && /usr/bin/find usr/local/outset private/etc/paths.d/other \
        \( -type f -o -type l \) ! -path 'usr/local/outset/Outset.app' ! -path 'usr/local/outset/Outset.app/*' ! -path 'usr/local/outset/outset' \
        -exec /usr/bin/shasum {} + | /usr/bin/sort)
}

# 1. Upgrade from a build that linked the command to the app.
seed
/bin/mkdir -p "${OUTSET}/Outset.app/Contents/MacOS" "${OUTSET}/Outset.app/Contents/Library/LaunchDaemons"
print "engine" > "${OUTSET}/Outset.app/Contents/MacOS/Outset"
/bin/ln -s "${APP_MACOS}/managedstatekeeper" "${OUTSET}/outset"
/bin/ln -s /usr/local/outset/outset "${ROOT}/usr/local/bin/outset"
before="$(kept_files)"

"${LAYOUT}" pkg /unused "${ROOT}" / >/dev/null
check "layout script succeeds" "[[ $? -eq 0 ]]"
check "command link removed" "[[ ! -e '${OUTSET}/outset' && ! -L '${OUTSET}/outset' ]]"
check "Outset.app removed" "[[ ! -e '${OUTSET}/Outset.app' ]]"
check "/usr/local/bin/outset link removed" "[[ ! -L '${ROOT}/usr/local/bin/outset' ]]"
check "unrelated /usr/local/bin link kept" "[[ -L '${ROOT}/usr/local/bin/tool' ]]"
check "script folders and their files unchanged" '[[ "$(kept_files)" == "${before}" ]]'
check "paths.d file is the one line" \
    '[[ "$(/bin/cat "${ROOT}/private/etc/paths.d/outset")" == "${APP_MACOS}" && $(/usr/bin/wc -l < "${ROOT}/private/etc/paths.d/outset") -eq 1 ]]'
check "paths.d file is world-readable, owner-writable" \
    '[[ "$(/usr/bin/stat -f %Lp "${ROOT}/private/etc/paths.d/outset")" == 644 ]]'
check "no temporary file left in paths.d" \
    '[[ -z "$(/usr/bin/find "${ROOT}/private/etc/paths.d" -name ".outset.*")" ]]'

after_first="$(cd "${ROOT}" && /usr/bin/find . | /usr/bin/sort)"
"${LAYOUT}" pkg /unused "${ROOT}" / >/dev/null
check "second run succeeds and changes nothing" \
    '[[ $? -eq 0 && "$(cd "${ROOT}" && /usr/bin/find . | /usr/bin/sort)" == "${after_first}" ]]'

# 2. Upgrade from a build that installed the command as a wrapper script.
seed
print "#!/bin/sh" > "${OUTSET}/outset"
before="$(kept_files)"
"${LAYOUT}" pkg /unused "${ROOT}" / >/dev/null
check "wrapper script removed" "[[ ! -e '${OUTSET}/outset' ]]"
check "script folders unchanged after wrapper removal" '[[ "$(kept_files)" == "${before}" ]]'

# 3. A stale or edited paths.d file is replaced.
print "/usr/local/outset\n/somewhere/else" > "${ROOT}/private/etc/paths.d/outset"
"${LAYOUT}" pkg /unused "${ROOT}" / >/dev/null
check "edited paths.d file rewritten" \
    '[[ "$(/bin/cat "${ROOT}/private/etc/paths.d/outset")" == "${APP_MACOS}" ]]'

# 4. Outset.app is a link to an unrelated folder: the link goes, the folder stays.
seed
/bin/mkdir -p "${WORK}/unrelated/Contents/MacOS"
print "not ours" > "${WORK}/unrelated/Contents/MacOS/Outset"
print "data" > "${WORK}/unrelated/data.txt"
/bin/ln -s "${WORK}/unrelated" "${OUTSET}/Outset.app"
unrelated_before="$(cd "${WORK}/unrelated" && /usr/bin/find . -type f -exec /usr/bin/shasum {} + | /usr/bin/sort)"
before="$(kept_files)"
"${LAYOUT}" pkg /unused "${ROOT}" / >/dev/null
check "Outset.app link removed" "[[ ! -e '${OUTSET}/Outset.app' && ! -L '${OUTSET}/Outset.app' ]]"
check "folder the Outset.app link pointed at is unchanged" \
    '[[ "$(cd "${WORK}/unrelated" && /usr/bin/find . -type f -exec /usr/bin/shasum {} + | /usr/bin/sort)" == "${unrelated_before}" ]]'
check "script folders unchanged after link removal" '[[ "$(kept_files)" == "${before}" ]]'

# 5. The command is a link to an unrelated file: the link goes, the file stays.
seed
print "not ours" > "${WORK}/unrelated/tool"
/bin/ln -s "${WORK}/unrelated/tool" "${OUTSET}/outset"
"${LAYOUT}" pkg /unused "${ROOT}" / >/dev/null
check "command link to an unrelated file removed, file kept" \
    "[[ ! -L '${OUTSET}/outset' && -f '${WORK}/unrelated/tool' ]]"

# 6. /usr/local/outset is itself a link: nothing is removed through it.
/bin/rm -rf "${ROOT}"
/bin/mkdir -p "${ROOT}/usr/local" "${WORK}/elsewhere/Outset.app/Contents/MacOS"
print "engine" > "${WORK}/elsewhere/Outset.app/Contents/MacOS/Outset"
print "#!/bin/sh" > "${WORK}/elsewhere/outset"
/bin/ln -s "${WORK}/elsewhere" "${ROOT}/usr/local/outset"
"${LAYOUT}" pkg /unused "${ROOT}" / >/dev/null 2>&1
check "linked /usr/local/outset: layout script still succeeds" "[[ $? -eq 0 ]]"
check "linked /usr/local/outset: nothing removed through the link" \
    "[[ -f '${WORK}/elsewhere/Outset.app/Contents/MacOS/Outset' && -f '${WORK}/elsewhere/outset' && -L '${ROOT}/usr/local/outset' ]]"
check "linked /usr/local/outset: paths.d file still written" \
    '[[ "$(/bin/cat "${ROOT}/private/etc/paths.d/outset")" == "${APP_MACOS}" ]]'

# 7. Legacy logs: plain files move to the managed log directory; a planted
#    link or hard link named outset.log* does not.
seed
LEGACY_LOGS="${OUTSET}/logs"
MANAGED_LOGS="${ROOT}/Library/Managed State/logs"
/bin/mkdir -p "${LEGACY_LOGS}" "${MANAGED_LOGS}"
print "history" > "${LEGACY_LOGS}/outset.log"
print "older" > "${LEGACY_LOGS}/outset.log.1"
print "secret" > "${WORK}/unrelated/secret.txt"
/bin/ln -s "${WORK}/unrelated/secret.txt" "${LEGACY_LOGS}/outset.log.2"
/bin/ln "${WORK}/unrelated/secret.txt" "${LEGACY_LOGS}/outset.log.3"
"${LAYOUT}" pkg /unused "${ROOT}" / >/dev/null
check "legacy logs: plain log files moved" \
    '[[ "$(/bin/cat "${MANAGED_LOGS}/outset.log")" == history && "$(/bin/cat "${MANAGED_LOGS}/outset.log.1")" == older && ! -e "${LEGACY_LOGS}/outset.log" ]]'
check "legacy logs: planted link and hard link stay out of the managed folder" \
    '[[ ! -e "${MANAGED_LOGS}/outset.log.2" && ! -L "${MANAGED_LOGS}/outset.log.2" && ! -e "${MANAGED_LOGS}/outset.log.3" && -z "$(/usr/bin/find "${MANAGED_LOGS}" -type l)" ]]'
check "legacy logs: the file the links pointed at is unchanged" \
    '[[ "$(/bin/cat "${WORK}/unrelated/secret.txt")" == secret ]]'

# 8. Legacy logs: a moved log is a new file, mode 644, whatever the old one
#    was; an oversized file and a name already taken are left where they are.
seed
/bin/mkdir -p "${LEGACY_LOGS}" "${MANAGED_LOGS}"
print "loose" > "${LEGACY_LOGS}/outset.log"
/bin/chmod 666 "${LEGACY_LOGS}/outset.log"
old_inode="$(/usr/bin/stat -f %i "${LEGACY_LOGS}/outset.log")"
exec {held_fd}>>"${LEGACY_LOGS}/outset.log"
/bin/dd if=/dev/null of="${LEGACY_LOGS}/outset.log.big" bs=1 seek=$(( 51 * 1024 * 1024 )) 2>/dev/null
print "old copy" > "${LEGACY_LOGS}/outset.log.taken"
print "already here" > "${MANAGED_LOGS}/outset.log.taken"
"${LAYOUT}" pkg /unused "${ROOT}" / >/dev/null
print "written after the move" >&${held_fd}
exec {held_fd}>&-
check "legacy logs: a mode 666 log arrives as mode 644" \
    '[[ "$(/usr/bin/stat -f %Lp "${MANAGED_LOGS}/outset.log")" == 644 && "$(/bin/cat "${MANAGED_LOGS}/outset.log")" == loose ]]'
check "legacy logs: the moved log is a new file, not the old inode" \
    '[[ "$(/usr/bin/stat -f %i "${MANAGED_LOGS}/outset.log")" != "${old_inode}" && ! -e "${LEGACY_LOGS}/outset.log" ]]'
check "legacy logs: a handle held on the old file cannot write to the moved log" \
    '[[ "$(/bin/cat "${MANAGED_LOGS}/outset.log")" == loose ]]'
check "legacy logs: the moved log is owned by the installing account" \
    '[[ "$(/usr/bin/stat -f %u "${MANAGED_LOGS}/outset.log")" == "${EUID}" ]]'
check "legacy logs: a file over 50 MB is skipped" \
    '[[ ! -e "${MANAGED_LOGS}/outset.log.big" && -f "${LEGACY_LOGS}/outset.log.big" ]]'
check "legacy logs: an existing name is kept and the old file left alone" \
    '[[ "$(/bin/cat "${MANAGED_LOGS}/outset.log.taken")" == "already here" && "$(/bin/cat "${LEGACY_LOGS}/outset.log.taken")" == "old copy" ]]'
check "legacy logs: no temporary file left in the managed folder" \
    '[[ -z "$(/usr/bin/find "${MANAGED_LOGS}" -name ".outset-log.*")" ]]'

# 9. Legacy logs folder is itself a link: nothing moves through it.
seed
/bin/mkdir -p "${MANAGED_LOGS}" "${WORK}/elsewhere-logs"
print "not ours" > "${WORK}/elsewhere-logs/outset.log"
/bin/ln -s "${WORK}/elsewhere-logs" "${OUTSET}/logs"
"${LAYOUT}" pkg /unused "${ROOT}" / >/dev/null
check "legacy logs: nothing moved through a linked logs folder" \
    '[[ ! -e "${MANAGED_LOGS}/outset.log" && -f "${WORK}/elsewhere-logs/outset.log" ]]'

# 10. A clean Mac: nothing to remove, PATH file written.
/bin/rm -rf "${ROOT}"; /bin/mkdir -p "${ROOT}"
"${LAYOUT}" pkg /unused "${ROOT}" / >/dev/null
check "clean target gets the paths.d file" \
    '[[ $? -eq 0 && "$(/bin/cat "${ROOT}/private/etc/paths.d/outset")" == "${APP_MACOS}" ]]'
check "clean target gets nothing under /usr/local" "[[ ! -e '${ROOT}/usr' ]]"

print
if (( failures > 0 )); then
    print "${failures} check(s) failed"
    exit 1
fi
print "All layout checks passed"
