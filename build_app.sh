#!/bin/zsh
# Construit « mDOSBOX.app » dans le dossier du projet, embarque DOSBox Staging, signe (Developer ID),
# puis installe dans ~/Applications/Applications Personnelles (ou $INSTALL_DIR).
# NO_INSTALL=1 : ne pas installer ; NO_OPEN=1 : ne pas lancer.
# DEV=1 : édition de développement « mDOSBOX Dev.app » (fr.stephan.mdosbox.dev, données vierges), jamais installée.
set -euo pipefail
cd "$(dirname "$0")"

APP="mDOSBOX.app"
if [ -n "${DEV:-}" ]; then
  APP="mDOSBOX Dev.app"
  NO_INSTALL=1
fi
DEST="${INSTALL_DIR:-$HOME/Applications/Applications Personnelles}"

mkdir -p /tmp/mdosbox-cache/clang /tmp/mdosbox-cache/swift
export CLANG_MODULE_CACHE_PATH=/tmp/mdosbox-cache/clang
export SWIFTPM_MODULECACHE_OVERRIDE=/tmp/mdosbox-cache/swift
export SWIFT_MODULECACHE_PATH=/tmp/mdosbox-cache/swift

# Génère l'icône plate si absente
if [ ! -f assets/AppIcon.icns ]; then
  python3 scripts/gen_icon.py
fi

# Compilation SwiftPM (mode release)
swift build -c release --build-system native --disable-sandbox --scratch-path /tmp/mdosbox-build
BIN="/tmp/mdosbox-build/arm64-apple-macosx/release/mDOSBOX"
BUNDLE_RES="/tmp/mdosbox-build/arm64-apple-macosx/release/mDOSBOX_mDOSBOXCore.bundle"

rm -rf "$APP"
mkdir -p "$APP/Contents/MacOS" "$APP/Contents/Resources"
cp "$BIN" "$APP/Contents/MacOS/mDOSBOX"
chmod +x "$APP/Contents/MacOS/mDOSBOX"

# Ressources locales (Locales + Database + SoundFont GM embarqué)
cp -R Sources/mDOSBOXCore/Resources/Locales "$APP/Contents/Resources/Locales"
cp -R Sources/mDOSBOXCore/Resources/Database "$APP/Contents/Resources/Database"
cp -R Sources/mDOSBOXCore/Resources/Logos "$APP/Contents/Resources/Logos"
if [ -d Resources/SoundFonts ]; then
  cp -R Resources/SoundFonts "$APP/Contents/Resources/SoundFonts"
fi
if [ -d "$BUNDLE_RES" ]; then
  cp -R "$BUNDLE_RES" "$APP/Contents/Resources/"
fi

# Icône et Info.plist
cp assets/AppIcon.icns "$APP/Contents/Resources/AppIcon.icns"
# Le catalogue garde le fond coloré quand macOS affiche les icônes en sombre (l'icns seul passe au noir).
[ -f assets/compile/Assets.car ] || ./assets/make_car.sh
cp assets/compile/Assets.car "$APP/Contents/Resources/"
cp assets/AppIcon-1024.png "$APP/Contents/Resources/AppIcon.png"
cp Resources/Info.plist "$APP/Contents/Info.plist"

if [ -n "${DEV:-}" ]; then
  /usr/libexec/PlistBuddy \
    -c "Set :CFBundleIdentifier fr.stephan.mdosbox.dev" \
    -c "Set :CFBundleName mDOSBOX Dev" \
    -c "Set :CFBundleDisplayName mDOSBOX Dev" \
    "$APP/Contents/Info.plist"
  # Build de test vierge : remise à zéro des données de l'édition .dev avant chaque build
  rm -rf "$HOME/Library/Application Support/mDOSBOX Dev"
  defaults delete fr.stephan.mdosbox.dev 2>/dev/null || true
fi

# Moteur DOSBox Staging embarqué (MacOS/ + Resources/, sans .app imbriqué, signé Developer ID)
SIGN_BIN="/Volumes/OWC 6To/TAF/DEV/_TOOLS/sign_binary.sh"
if [ -d Resources/dosbox-staging ]; then
  cp -R Resources/dosbox-staging "$APP/Contents/Resources/dosbox-staging"
  if [ -d Resources/Shaders ]; then
    mkdir -p "$APP/Contents/Resources/dosbox-staging/Resources/shaders/mdosbox"
    cp -f Resources/Shaders/*.glsl "$APP/Contents/Resources/dosbox-staging/Resources/shaders/mdosbox/"
  fi
  xattr -cr "$APP/Contents/Resources/dosbox-staging"
  if [ -x "$SIGN_BIN" ]; then
    for dylib in "$APP/Contents/Resources/dosbox-staging/MacOS/lib"/*.dylib(N); do
      "$SIGN_BIN" "$dylib" "fr.stephan.mdosbox.lib.$(basename "$dylib")"
    done
    if [ -f "$APP/Contents/Resources/dosbox-staging/MacOS/dosbox" ]; then
      "$SIGN_BIN" "$APP/Contents/Resources/dosbox-staging/MacOS/dosbox" "fr.stephan.mdosbox.dosbox"
    fi
  fi
else
  echo "Attention : Resources/dosbox-staging absent. Lancez scripts/fetch_dosbox_staging.sh pour l'embarquer."
fi

# Signature Developer ID (règle DESKTOP MAC TOOLKIT)
SIGN="/Volumes/OWC 6To/TAF/DEV/_TOOLS/sign_app.sh"
if [ -x "$SIGN" ]; then
  SIGN_NO_DEEP=1 "$SIGN" "$APP"
else
  echo "Erreur : $SIGN introuvable." >&2
  exit 1
fi

if [ -z "${NO_INSTALL:-}" ]; then
  mkdir -p "$DEST"
  BUSY="$HOME/Library/Application Support/mDOSBOX/busy.pid"
  if [ -f "$BUSY" ] && kill -0 "$(cat "$BUSY")" 2>/dev/null && [ -z "${FORCE:-}" ]; then
    echo "Jeu DOSBox en cours : installation annulée ($PWD/$APP prêt). Relancer après fermeture, ou FORCE=1." >&2
    exit 2
  fi
  pkill -x mDOSBOX 2>/dev/null || true
  rm -rf "$DEST/$APP"
  cp -R "$APP" "$DEST/$APP"
  echo "Installée : $DEST/$APP"
fi

echo "OK : $APP"
