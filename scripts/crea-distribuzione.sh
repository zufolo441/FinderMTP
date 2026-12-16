#!/bin/bash
# Crea FinderMTP-<versione>.dmg e FinderMTP-<versione>.pkg nella cartella dist/.
#
# Uso:  ./scripts/crea-distribuzione.sh
#
# Firma opzionale (servono i certificati "Developer ID" dell'Apple Developer Program):
#   DEVELOPER_ID_APP="Developer ID Application: Nome (TEAMID)"
#   DEVELOPER_ID_INSTALLER="Developer ID Installer: Nome (TEAMID)"
#   NOTARY_PROFILE="profilo-creato-con-notarytool"   (xcrun notarytool store-credentials)
set -euo pipefail

# Se xcode-select punta ai soli Command Line Tools, usa l'Xcode installato in /Applications.
if [ -z "${DEVELOPER_DIR:-}" ] && ! xcodebuild -version >/dev/null 2>&1; then
    XCODE_APP=$(ls -d /Applications/Xcode*.app 2>/dev/null | sort -V | tail -1)
    if [ -z "$XCODE_APP" ]; then
        echo "Xcode non trovato in /Applications." >&2
        exit 1
    fi
    export DEVELOPER_DIR="$XCODE_APP/Contents/Developer"
    echo "▸ Uso $XCODE_APP"
fi

cd "$(dirname "$0")/.."
ROOT="$PWD"
BUILD="$ROOT/build"
DIST="$ROOT/dist"
APP_NAME="FinderMTP"

echo "▸ Compilazione Release…"
rm -rf "$BUILD"
xcodebuild -project "$APP_NAME.xcodeproj" -scheme "$APP_NAME" -configuration Release \
    -destination "generic/platform=macOS" -derivedDataPath "$BUILD/DerivedData" ${DEVELOPER_ID_APP:+CODE_SIGN_IDENTITY="$DEVELOPER_ID_APP" ENABLE_HARDENED_RUNTIME=YES OTHER_CODE_SIGN_FLAGS=--timestamp} \
    build -quiet

APP="$BUILD/DerivedData/Build/Products/Release/$APP_NAME.app"
VERSION=$(/usr/libexec/PlistBuddy -c "Print CFBundleShortVersionString" "$APP/Contents/Info.plist")
mkdir -p "$DIST"
DMG="$DIST/$APP_NAME-$VERSION.dmg"
PKG="$DIST/$APP_NAME-$VERSION.pkg"
rm -f "$DMG" "$PKG"

# ---------- DMG: finestra con l'app e il collegamento ad Applicazioni ----------
echo "▸ Creazione DMG…"
STAGE="$BUILD/dmg"
mkdir -p "$STAGE"
ditto "$APP" "$STAGE/$APP_NAME.app"
ln -s /Applications "$STAGE/Applicazioni"
hdiutil create -volname "Finder MTP" -srcfolder "$STAGE" -fs HFS+ -format UDZO -ov "$DMG" -quiet
if [ -n "${DEVELOPER_ID_APP:-}" ]; then
    codesign --sign "$DEVELOPER_ID_APP" --timestamp "$DMG"
fi

# ---------- PKG: installa l'app in /Applications ----------
echo "▸ Creazione PKG…"
PKGROOT="$BUILD/pkgroot"
mkdir -p "$PKGROOT/Applications"
ditto "$APP" "$PKGROOT/Applications/$APP_NAME.app"
COMPONENTS="$BUILD/components.plist"
pkgbuild --analyze --root "$PKGROOT" "$COMPONENTS" >/dev/null
# Evita che l'installer "sposti" l'aggiornamento su altre copie dell'app (es. quella di Xcode).
/usr/libexec/PlistBuddy -c "Add :0:BundleIsRelocatable bool false" "$COMPONENTS"
pkgbuild --root "$PKGROOT" --component-plist "$COMPONENTS" \
    --identifier "eu.zacware.FinderMTP.pkg" --version "$VERSION" --install-location / \
    ${DEVELOPER_ID_INSTALLER:+--sign "$DEVELOPER_ID_INSTALLER" --timestamp} \
    "$PKG" >/dev/null

# ---------- Notarizzazione (solo con firma Developer ID) ----------
if [ -n "${NOTARY_PROFILE:-}" ]; then
    for f in "$DMG" "$PKG"; do
        echo "▸ Notarizzazione $(basename "$f")…"
        xcrun notarytool submit "$f" --keychain-profile "$NOTARY_PROFILE" --wait
        xcrun stapler staple "$f"
    done
fi

echo
echo "✔ Fatto:"
ls -lh "$DMG" "$PKG" | awk '{print "  " $5 "  " $9}'
