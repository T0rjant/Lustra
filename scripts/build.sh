#!/bin/bash
# Construit Lustra.app (universel arm64 + x86_64) et l'installeur Lustra-<version>.pkg dans dist/.
# Usage: scripts/build.sh [VERSION]   (defaut: 3.0.1)
# Variables facultatives:
#   LUSTRA_REPO="https://github.com/<compte>/Lustra"  lien "Code source" de la page A propos
#   LUSTRA_AUTHOR_URL="https://github.com/<compte>"    lien "Cree par T0rjant" (defaut: https://github.com/T0rjant)
#   SIGN_IDENTITY="Developer ID Application: ..."      signature Apple (sinon signature locale ad hoc)

set -euo pipefail

VERSION="${1:-3.0.1}"
REPO="${LUSTRA_REPO:-}"
AUTHOR_URL="${LUSTRA_AUTHOR_URL:-https://github.com/T0rjant}"
IDENTITY="${SIGN_IDENTITY:--}"
BUILD="$(date +%Y%m%d%H%M)"
ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
DIST="$ROOT/dist"
STAGE="$ROOT/.build-stage"
APP="$DIST/Lustra.app"
PKG_ID="fr.lustra.pkg"

echo "==> Compilation Swift (universel)"
SWIFT_ARGS=(-c release --arch arm64 --arch x86_64)
(cd "$ROOT/App" && swift build "${SWIFT_ARGS[@]}" 2>&1 | { grep -v "x86_64 architecture is deprecated" || true; }; exit "${PIPESTATUS[0]}")
BIN="$(cd "$ROOT/App" && swift build "${SWIFT_ARGS[@]}" --show-bin-path)/Lustra"

echo "==> Assemblage de Lustra.app"
rm -rf "$APP" "$STAGE"
mkdir -p "$APP/Contents/MacOS" "$APP/Contents/Resources"
cp "$BIN" "$APP/Contents/MacOS/Lustra"
sed -e "s/__VERSION__/$VERSION/" -e "s/__BUILD__/$BUILD/" -e "s#__REPO__#$REPO#" -e "s#__AUTHOR_URL__#$AUTHOR_URL#" "$ROOT/Resources/Info.plist" > "$APP/Contents/Info.plist"
cp "$ROOT/Resources/AppIcon.icns" "$APP/Contents/Resources/"
cp "$ROOT/pkg/uninstall-lustra.sh" "$APP/Contents/Resources/"
cp "$ROOT/LICENSE" "$ROOT/NOTICE" "$APP/Contents/Resources/"
xattr -cr "$APP"

echo "==> Signature (runtime renforce)"
# Runtime renforce: interdit l'injection de code et de bibliotheques dans Lustra.
codesign --force --options runtime --sign "$IDENTITY" "$APP"
codesign --verify --strict --verbose=1 "$APP"

echo "==> Paquet d'installation"
mkdir -p "$STAGE/root/Applications" "$STAGE/resources"
cp -R "$APP" "$STAGE/root/Applications/"

xattr -cr "$STAGE/root"
pkgbuild --analyze --root "$STAGE/root" "$STAGE/components.plist" > /dev/null
# Selon la version de macOS, pkgbuild --analyze ecrit deja la cle ou non: on la modifie, sinon on l'ajoute.
if /usr/libexec/PlistBuddy -c "Print :0:BundleIsRelocatable" "$STAGE/components.plist" > /dev/null 2>&1; then
    /usr/libexec/PlistBuddy -c "Set :0:BundleIsRelocatable false" "$STAGE/components.plist"
else
    /usr/libexec/PlistBuddy -c "Add :0:BundleIsRelocatable bool false" "$STAGE/components.plist"
fi

COPYFILE_DISABLE=1 pkgbuild --root "$STAGE/root" \
    --component-plist "$STAGE/components.plist" \
    --identifier "$PKG_ID" \
    --version "$VERSION" \
    --scripts "$ROOT/pkg/scripts" \
    --install-location / \
    "$STAGE/Lustra-component.pkg" > /dev/null

cp "$ROOT/pkg/resources/"*.html "$STAGE/resources/"
cp "$ROOT/LICENSE" "$STAGE/resources/license.txt"

cat > "$STAGE/distribution.xml" <<EOF
<?xml version="1.0" encoding="utf-8"?>
<installer-gui-script minSpecVersion="2">
    <title>Lustra $VERSION</title>
    <welcome file="welcome.html" mime-type="text/html"/>
    <license file="license.txt"/>
    <conclusion file="conclusion.html" mime-type="text/html"/>
    <options customize="never" require-scripts="false" hostArchitectures="arm64,x86_64"/>
    <domains enable_anywhere="false" enable_currentUserHome="false" enable_localSystem="true"/>
    <volume-check>
        <allowed-os-versions><os-version min="14.0"/></allowed-os-versions>
    </volume-check>
    <choices-outline><line choice="default"/></choices-outline>
    <choice id="default" title="Lustra"><pkg-ref id="$PKG_ID"/></choice>
    <pkg-ref id="$PKG_ID" version="$VERSION" onConclusion="none">Lustra-component.pkg</pkg-ref>
</installer-gui-script>
EOF

COPYFILE_DISABLE=1 productbuild --distribution "$STAGE/distribution.xml" \
    --resources "$STAGE/resources" \
    --package-path "$STAGE" \
    "$DIST/Lustra-$VERSION.pkg" > /dev/null

rm -rf "$STAGE"
(cd "$DIST" && shasum -a 256 "Lustra-$VERSION.pkg" > "Lustra-$VERSION.pkg.sha256")
echo "==> Termine"
echo "    App : $APP"
echo "    Pkg : $DIST/Lustra-$VERSION.pkg ($(du -h "$DIST/Lustra-$VERSION.pkg" | cut -f1))"
echo "    SHA-256 : $(cut -d' ' -f1 "$DIST/Lustra-$VERSION.pkg.sha256")"
