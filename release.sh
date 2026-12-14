#!/bin/zsh
# Publie une version : tests, build, notarisation Apple, archive mISO.zip + .sha256 et GitHub Release.
# Usage : ./release.sh
set -euo pipefail
cd "$(dirname "$0")"

VERSION="$(/usr/libexec/PlistBuddy -c 'Print :CFBundleShortVersionString' Resources/Info.plist)"
TAG="v$VERSION"
DIST="$PWD/dist"
TOOLS="/Volumes/OWC 6To/TAF/DEV/_TOOLS"

git diff --quiet && git diff --cached --quiet || { echo "Modifications non commitées : commiter avant la release." >&2; exit 1; }
! git rev-parse "$TAG" >/dev/null 2>&1 || { echo "La version $TAG existe déjà." >&2; exit 1; }

mkdir -p /tmp/miso-cache/clang /tmp/miso-cache/swift
CLANG_MODULE_CACHE_PATH=/tmp/miso-cache/clang \
SWIFTPM_MODULECACHE_OVERRIDE=/tmp/miso-cache/swift \
SWIFT_MODULECACHE_PATH=/tmp/miso-cache/swift \
swift test --build-system native --disable-sandbox --scratch-path /tmp/miso-build

NO_INSTALL=1 ./build_app.sh
rm -rf "$DIST"
DIST="$DIST" "$TOOLS/notarize_app.sh" mISO.app

ZIP="$DIST/mISO.zip"
SHA="$DIST/mISO.zip.sha256"
(cd "$DIST" && shasum -a 256 mISO.zip > mISO.zip.sha256)

NOTES_FILE="$DIST/release-notes.md"
python3 "$TOOLS/release_notes.py" mISO "$VERSION" --sha "$SHA" -o "$NOTES_FILE"

git tag "$TAG"
git push -q origin main
git push -q origin "$TAG"
gh release create "$TAG" "$ZIP" "$SHA" --title "mISO $VERSION" --notes-file "$NOTES_FILE"
