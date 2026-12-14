#!/usr/bin/env bash
set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "$0")" && pwd)"
ANDROID_DIR="$(cd "$SCRIPT_DIR/.." && pwd)"
DEST_DIR="$ANDROID_DIR/app/src/main/jniLibs/arm64-v8a"
DEST_SO="$DEST_DIR/libdosbox_pure.so"

mkdir -p "$DEST_DIR"

TMP_ZIP="$(mktemp -t dosbox_pure_android.XXXXXX.zip)"
trap 'rm -f "$TMP_ZIP"' EXIT

URL="https://buildbot.libretro.com/nightly/android/latest/arm64-v8a/dosbox_pure_libretro_android.so.zip"
echo "Téléchargement du cœur libretro dosbox-pure (arm64-v8a)…"
curl -fL "$URL" -o "$TMP_ZIP"

unzip -o "$TMP_ZIP" -d "$DEST_DIR"
if [ -f "$DEST_DIR/dosbox_pure_libretro_android.so" ]; then
    mv -f "$DEST_DIR/dosbox_pure_libretro_android.so" "$DEST_SO"
fi

if [ ! -f "$DEST_SO" ]; then
    echo "Erreur : libdosbox_pure.so introuvable après extraction." >&2
    exit 1
fi

ls -lh "$DEST_SO"
file "$DEST_SO"
