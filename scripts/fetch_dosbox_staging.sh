#!/bin/zsh
# Télécharge la dernière release officielle macOS Universal de DOSBox Staging (dosbox-staging/dosbox-staging)
# et installe le binaire, les .dylib et resources/ dans Resources/dosbox-staging/.
set -euo pipefail
cd "$(dirname "$0")/.."

OUT="$PWD/Resources/dosbox-staging"
TMP="/tmp/mdosbox-fetch-$$"
MNT="$TMP/mnt"
mkdir -p "$TMP" "$MNT"
trap 'hdiutil detach "$MNT" -quiet 2>/dev/null || true; rm -rf "$TMP"' EXIT

echo "Recherche de la dernière release DOSBox Staging sur GitHub…"
API_JSON="$TMP/release.json"
curl -fsSL -H "Accept: application/vnd.github+json" \
  "https://api.github.com/repos/dosbox-staging/dosbox-staging/releases/latest" -o "$API_JSON"

DMG_URL="$(python3 -c '
import json, sys
data = json.load(open(sys.argv[1]))
for a in data.get("assets", []):
    name = a.get("name", "").lower()
    if "macos" in name and name.endswith(".dmg"):
        print(a["browser_download_url"])
        break
' "$API_JSON")"

TAG="$(python3 -c 'import json, sys; print(json.load(open(sys.argv[1])).get("tag_name",""))' "$API_JSON")"

if [ -z "$DMG_URL" ]; then
  echo "Aucun DMG macOS trouvé dans la release $TAG." >&2
  exit 1
fi

echo "Téléchargement de DOSBox Staging $TAG ($DMG_URL)…"
DMG="$TMP/dosbox-staging.dmg"
curl -fL "$DMG_URL" -o "$DMG"

echo "Montage de l'image disque…"
hdiutil attach "$DMG" -nobrowse -readonly -mountpoint "$MNT" -quiet

APP_PATH="$(find "$MNT" -maxdepth 2 -name "DOSBox Staging.app" -type d | head -1)"
if [ -z "$APP_PATH" ]; then
  APP_PATH="$(find "$MNT" -maxdepth 2 -name "*.app" -type d | head -1)"
fi
if [ -z "$APP_PATH" ]; then
  echo "Application DOSBox Staging introuvable dans le DMG." >&2
  exit 1
fi

rm -rf "$OUT"
mkdir -p "$OUT"
# On copie l'ensemble de DOSBox Staging.app ou son contenu MacOS + Frameworks + resources
cp -R "$APP_PATH/Contents/MacOS/dosbox" "$OUT/dosbox"
chmod +x "$OUT/dosbox"

if [ -d "$APP_PATH/Contents/Frameworks" ]; then
  cp -R "$APP_PATH/Contents/Frameworks" "$OUT/Frameworks"
  # Ajuster le rpath si le binaire cherche @executable_path/../Frameworks
  install_name_tool -add_rpath "@executable_path/Frameworks" "$OUT/dosbox" 2>/dev/null || true
fi
if [ -d "$APP_PATH/Contents/Resources/resources" ]; then
  cp -R "$APP_PATH/Contents/Resources/resources" "$OUT/resources"
elif [ -d "$APP_PATH/Contents/Resources" ]; then
  mkdir -p "$OUT/resources"
  cp -R "$APP_PATH/Contents/Resources/"* "$OUT/resources/" 2>/dev/null || true
fi

# Conserver aussi la copie complète de la structure si des chemins relatifs ../Frameworks sont attendus
mkdir -p "$OUT/DOSBox Staging.app/Contents"
cp -R "$APP_PATH/Contents/MacOS" "$OUT/DOSBox Staging.app/Contents/"
[ -d "$APP_PATH/Contents/Frameworks" ] && cp -R "$APP_PATH/Contents/Frameworks" "$OUT/DOSBox Staging.app/Contents/"
[ -d "$APP_PATH/Contents/Resources" ] && cp -R "$APP_PATH/Contents/Resources" "$OUT/DOSBox Staging.app/Contents/"
[ -f "$APP_PATH/Contents/Info.plist" ] && cp "$APP_PATH/Contents/Info.plist" "$OUT/DOSBox Staging.app/Contents/"
# Supprimer la copie à plat pour éviter toute duplication et utiliser le bundle interne intact (rpaths natifs!)
rm -f "$OUT/dosbox"
rm -rf "$OUT/Frameworks" "$OUT/resources"

xattr -cr "$OUT" 2>/dev/null || true
VER="$(/usr/libexec/PlistBuddy -c 'Print :CFBundleShortVersionString' "$OUT/DOSBox Staging.app/Contents/Info.plist" 2>/dev/null || echo "$TAG")"
echo "OK : DOSBox Staging $VER embarqué dans $OUT"
