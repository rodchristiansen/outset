#!/bin/zsh --no-rcs
#
# Builds the release package: one installer, io.macadmins.Outset, carrying
# one app with one executable. The engine, the window and the privileged
# helper are all Managed State Keeper.
#
#   ManagedStateKeeper/packaging/buildReleasePackage.zsh <version> <Managed State Keeper.app> <output dir>
#
# Payload, installed at /:
#   Applications/Utilities/Managed State Keeper.app (launchd job definitions inside)
#   private/etc/paths.d/outset, one line: the app's Contents/MacOS folder
#
# Nothing is installed under /usr/local/outset and nothing is linked to the
# executable. The postinstall removes the outset command and the Outset.app
# engine bundle that older builds put there.
#
# Everything the package needs lives in this folder (scripts/, launchd/), so
# the files shared with upstream outset under Package/ stay as upstream has
# them and are neither built nor shipped.
#
# The bundle installs over an existing copy whatever its version, so a
# rollback also lands.

set -euo pipefail

VERSION="$1"
MSK_APP="$2"
OUTPUT_DIR="$3"

PACKAGING_DIR="${0:A:h}"
IDENTIFIER="io.macadmins.Outset"
WORK_DIR="$(mktemp -d)"
trap 'rm -rf "${WORK_DIR}"' EXIT
PAYLOAD="${WORK_DIR}/payload"

APP_INSTALL_PATH="Applications/Utilities/Managed State Keeper.app"

mkdir -p "${PAYLOAD}/private/etc/paths.d" "${PAYLOAD}/Applications/Utilities" "${OUTPUT_DIR}"
chmod 755 "${PAYLOAD}/private" "${PAYLOAD}/private/etc" "${PAYLOAD}/private/etc/paths.d"
chmod 775 "${PAYLOAD}/Applications" "${PAYLOAD}/Applications/Utilities"

ditto "${MSK_APP}" "${PAYLOAD}/${APP_INSTALL_PATH}"
print -r -- "/${APP_INSTALL_PATH}/Contents/MacOS" > "${PAYLOAD}/private/etc/paths.d/outset"
chmod 644 "${PAYLOAD}/private/etc/paths.d/outset"
ditto "${PACKAGING_DIR}/scripts" "${WORK_DIR}/scripts"

# Drop build-host extended attributes such as com.apple.provenance, which
# pkgbuild would otherwise carry into the package as ._ AppleDouble files.
find "${PAYLOAD}" "${WORK_DIR}/scripts" -exec xattr -c {} +

pkgbuild --analyze --root "${PAYLOAD}" "${WORK_DIR}/component.plist"
i=0
while plutil -extract "${i}" xml1 -o - "${WORK_DIR}/component.plist" >/dev/null 2>&1; do
    plutil -replace "${i}.BundleIsVersionChecked" -bool NO "${WORK_DIR}/component.plist"
    plutil -replace "${i}.BundleIsRelocatable" -bool NO "${WORK_DIR}/component.plist"
    i=$(( i + 1 ))
done
if (( i != 1 )); then
    echo "Expected Managed State Keeper.app alone in the component list, found ${i} bundles" >&2
    exit 1
fi

pkgbuild --root "${PAYLOAD}" --component-plist "${WORK_DIR}/component.plist" \
    --scripts "${WORK_DIR}/scripts" \
    --identifier "${IDENTIFIER}" --version "${VERSION}" --install-location / \
    "${WORK_DIR}/Outset-component.pkg"
productbuild --package "${WORK_DIR}/Outset-component.pkg" --identifier "${IDENTIFIER}" \
    --version "${VERSION}" "${OUTPUT_DIR}/Outset-${VERSION}.pkg"

echo "Built ${OUTPUT_DIR}/Outset-${VERSION}.pkg"
