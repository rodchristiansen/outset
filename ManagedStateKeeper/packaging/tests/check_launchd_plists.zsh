#!/bin/zsh --no-rcs
#
# The launchd job definitions in packaging/launchd are copies of upstream
# outset's Package/Library with three keys changed: Program and the first
# ProgramArguments entry name the executable inside Managed State Keeper.app,
# and AssociatedBundleIdentifiers names that app. This check fails when the two
# sets differ in any other way, so a change that arrives from upstream (a new
# job, a new key) is carried over rather than missed.
#
#   ManagedStateKeeper/packaging/tests/check_launchd_plists.zsh

set -u

PACKAGING="${0:A:h:h}"
REPO_ROOT="${PACKAGING:h:h}"
EXECUTABLE="/Applications/Utilities/Managed State Keeper.app/Contents/MacOS/managedstatekeeper"
UPSTREAM_EXECUTABLE="/usr/local/outset/Outset.app/Contents/MacOS/Outset"
BUNDLE_ID="io.macadmins.Outset.gui"
WORK="$(/usr/bin/mktemp -d)"
trap '/bin/rm -rf "${WORK}"' EXIT

failures=0
fail() {
    print "FAIL  $1"
    failures=$(( failures + 1 ))
}

for kind in LaunchDaemons LaunchAgents; do
    ours=("${PACKAGING}/launchd/${kind}"/*.plist(N:t))
    theirs=("${REPO_ROOT}/Package/Library/${kind}"/*.plist(N:t))
    if [[ "${(o)ours}" != "${(o)theirs}" ]]; then
        fail "${kind}: packaging/launchd has [${(o)ours}], Package/Library has [${(o)theirs}]"
    fi
    for name in ${ours}; do
        plist="${PACKAGING}/launchd/${kind}/${name}"
        label="${name:r}"
        /usr/bin/plutil -lint "${plist}" >/dev/null || { fail "${kind}/${name}: not a valid property list"; continue; }
        [[ "$(/usr/libexec/PlistBuddy -c 'Print :Label' "${plist}")" == "${label}" ]] ||
            fail "${kind}/${name}: Label is not ${label}"
        [[ "$(/usr/libexec/PlistBuddy -c 'Print :Program' "${plist}")" == "${EXECUTABLE}" ]] ||
            fail "${kind}/${name}: Program is not the executable inside the app"
        [[ "$(/usr/libexec/PlistBuddy -c 'Print :ProgramArguments:0' "${plist}")" == "${EXECUTABLE}" ]] ||
            fail "${kind}/${name}: ProgramArguments[0] is not the executable inside the app"
        [[ "$(/usr/libexec/PlistBuddy -c 'Print :AssociatedBundleIdentifiers' "${plist}")" == "${BUNDLE_ID}" ]] ||
            fail "${kind}/${name}: AssociatedBundleIdentifiers is not ${BUNDLE_ID}"

        upstream="${REPO_ROOT}/Package/Library/${kind}/${name}"
        [[ -f "${upstream}" ]] || continue
        expected="${WORK}/${name}"
        /bin/cp "${upstream}" "${expected}"
        if [[ "$(/usr/libexec/PlistBuddy -c 'Print :Program' "${expected}")" != "${UPSTREAM_EXECUTABLE}" ]]; then
            fail "${kind}/${name}: upstream's Program changed; review packaging/launchd"
            continue
        fi
        /usr/libexec/PlistBuddy -c "Set :Program ${EXECUTABLE}" \
            -c "Set :ProgramArguments:0 ${EXECUTABLE}" \
            -c "Set :AssociatedBundleIdentifiers ${BUNDLE_ID}" "${expected}" >/dev/null
        if [[ "$(/usr/bin/plutil -convert json -o - "${expected}" | /usr/bin/plutil -convert xml1 -o - -)" != \
              "$(/usr/bin/plutil -convert json -o - "${plist}" | /usr/bin/plutil -convert xml1 -o - -)" ]]; then
            fail "${kind}/${name}: differs from upstream's definition beyond Program, ProgramArguments[0] and AssociatedBundleIdentifiers"
        fi
    done
done

if (( failures > 0 )); then
    print "${failures} check(s) failed"
    exit 1
fi
print "All launchd job definitions match upstream apart from the executable and the app identifier"
