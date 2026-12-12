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
mkdir -p "$OUT/MacOS"
cp -R "$APP_PATH/Contents/MacOS/dosbox" "$OUT/MacOS/dosbox"
chmod +x "$OUT/MacOS/dosbox"

if [ -d "$APP_PATH/Contents/MacOS/lib" ]; then
  cp -R "$APP_PATH/Contents/MacOS/lib" "$OUT/MacOS/lib"
fi
if [ -d "$APP_PATH/Contents/Resources" ]; then
  cp -R "$APP_PATH/Contents/Resources" "$OUT/Resources"
fi

xattr -cr "$OUT" 2>/dev/null || true
VER_RAW="$(/usr/libexec/PlistBuddy -c 'Print :CFBundleShortVersionString' "$APP_PATH/Contents/Info.plist" 2>/dev/null || echo "$TAG")"
VER="${VER_RAW%%-*}"
VER="${VER#v}"
printf "%s\n" "$VER" > "$OUT/VERSION"
echo "OK : DOSBox Staging $VER embarqué (MacOS/ + Resources/) dans $OUT"
