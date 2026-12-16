#!/bin/zsh
# Construit « mISO.app » dans le dossier du projet, embarque l'extension FinderSync (.appex),
# signe (Developer ID), puis installe dans ~/Applications/Applications Personnelles (ou $INSTALL_DIR).
# NO_INSTALL=1 : ne pas installer ; NO_OPEN=1 : ne pas lancer.
# DEV=1 : édition de développement « mISO Dev.app » (fr.stephan.miso.dev, données vierges), jamais installée.
set -euo pipefail
cd "$(dirname "$0")"

APP="mISO.app"
BUNDLE_ID="fr.stephan.miso"
EXT_ID="fr.stephan.miso.FinderSync"
if [ -n "${DEV:-}" ]; then
  APP="mISO Dev.app"
  BUNDLE_ID="fr.stephan.miso.dev"
  EXT_ID="fr.stephan.miso.dev.FinderSync"
  NO_INSTALL=1
fi
DEST="${INSTALL_DIR:-$HOME/Applications/Applications Personnelles}"

mkdir -p /tmp/miso-cache/clang /tmp/miso-cache/swift
export CLANG_MODULE_CACHE_PATH=/tmp/miso-cache/clang
export SWIFTPM_MODULECACHE_OVERRIDE=/tmp/miso-cache/swift
export SWIFT_MODULECACHE_PATH=/tmp/miso-cache/swift

# Génère l'icône plate si absente
if [ ! -f assets/AppIcon.icns ]; then
  swift -module-cache-path /tmp/miso-cache/clang scripts/gen_icon.swift
fi

# Fichiers communs de Socle, recopiés à chaque build (dépôt public : aucune mention personnelle)
SOCLE="/Volumes/SKYRIM/TOOLS/DESIGN/Socle/swift"
for f in InterfaceZoom.swift TitleBand.swift; do
  if [ -f "$SOCLE/$f" ]; then sed -e "s/St.phan/l'auteur/g" "$SOCLE/$f" > "Sources/mISO/$f"; fi
done

# 1. Compilation de l'appli principale (SwiftPM, release)
swift build -c release --build-system native --disable-sandbox --scratch-path /tmp/miso-build
BIN="/tmp/miso-build/arm64-apple-macosx/release/mISO"

# 2. Compilation de l'extension FinderSync (.appex)
EXT_BIN="/tmp/miso-build/mISOFinderSync"
SDK="$(xcrun --show-sdk-path)"
swiftc \
  -O \
  -target arm64-apple-macosx15.0 \
  -sdk "$SDK" \
  -application-extension \
  -module-name mISOFinderSync \
  -framework Cocoa \
  -framework FinderSync \
  -Xlinker -e -Xlinker _NSExtensionMain \
  Sources/mISOFinderSync/FinderSync.swift \
  -o "$EXT_BIN"

# 3. Assemblage du bundle .app + PlugIns/mISOFinderSync.appex
rm -rf "$APP"
mkdir -p "$APP/Contents/MacOS" "$APP/Contents/Resources" "$APP/Contents/PlugIns/mISOFinderSync.appex/Contents/MacOS"

cp "$BIN" "$APP/Contents/MacOS/mISO"
chmod +x "$APP/Contents/MacOS/mISO"

cp assets/AppIcon.icns "$APP/Contents/Resources/AppIcon.icns"
cp assets/AppIcon-1024.png "$APP/Contents/Resources/AppIcon.png"
mkdir -p "$APP/Contents/Resources/Fonts"
cp assets/fonts/AtkinsonHyperlegibleNext.ttf assets/fonts/OFL.txt "$APP/Contents/Resources/Fonts/"
cp Resources/Info.plist "$APP/Contents/Info.plist"

# Extension FinderSync
APPEX="$APP/Contents/PlugIns/mISOFinderSync.appex"
cp "$EXT_BIN" "$APPEX/Contents/MacOS/mISOFinderSync"
chmod +x "$APPEX/Contents/MacOS/mISOFinderSync"
cp Resources/FinderSync/Info.plist "$APPEX/Contents/Info.plist"

if [ -n "${DEV:-}" ]; then
  /usr/libexec/PlistBuddy \
    -c "Set :CFBundleIdentifier $BUNDLE_ID" \
    -c "Set :CFBundleName mISO Dev" \
    -c "Set :CFBundleDisplayName mISO Dev" \
    "$APP/Contents/Info.plist"
  /usr/libexec/PlistBuddy \
    -c "Set :CFBundleIdentifier $EXT_ID" \
    -c "Set :CFBundleDisplayName mISO Dev Finder" \
    "$APPEX/Contents/Info.plist"
  # Édition .dev vierge avant chaque build (règle Socle « Build de test »)
  rm -rf "$HOME/Library/Application Support/mISO Dev" "$HOME/Library/Caches/mISO-dev"
  defaults delete fr.stephan.miso.dev 2>/dev/null || true
fi

# 4. Signature Developer ID (extension sandboxée d'abord, puis bundle principal avec SIGN_NO_DEEP=1)
SIGN="/Volumes/OWC 6To/TAF/DEV/_TOOLS/sign_app.sh"
if [ -x "$SIGN" ]; then
  SIGN_ENTITLEMENTS="Resources/FinderSync/FinderSync.entitlements" "$SIGN" "$APPEX"
  SIGN_NO_DEEP=1 "$SIGN" "$APP"
else
  echo "Erreur : $SIGN introuvable." >&2
  exit 1
fi

# 5. Installation dans le dossier de la famille DESKTOP MAC TOOLKIT
if [ -z "${NO_INSTALL:-}" ]; then
  mkdir -p "$DEST"
  pkill -x mISO 2>/dev/null || true
  rm -rf "$DEST/$APP"
  cp -R "$APP" "$DEST/$APP"
  # Enregistre l'extension FinderSync et les services macOS
  /System/Library/Frameworks/CoreServices.framework/Frameworks/LaunchServices.framework/Support/lsregister -f "$DEST/$APP" >/dev/null 2>&1 || true
  /usr/bin/pluginkit -a "$DEST/$APP/Contents/PlugIns/mISOFinderSync.appex" >/dev/null 2>&1 || true
  echo "Installée : $DEST/$APP"
fi

echo "OK : $APP"
