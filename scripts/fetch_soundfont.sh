#!/usr/bin/env bash
set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "$0")" && pwd)"
ROOT_DIR="$(cd "$SCRIPT_DIR/.." && pwd)"
MAC_DEST="$ROOT_DIR/Resources/SoundFonts/TimGM6mb.sf2"
AND_DEST="$ROOT_DIR/android/app/src/main/assets/soundfonts/TimGM6mb.sf2"
URL="https://raw.githubusercontent.com/craffel/pretty-midi/main/pretty_midi/TimGM6mb.sf2"

mkdir -p "$(dirname "$MAC_DEST")" "$(dirname "$AND_DEST")"

if [ ! -f "$MAC_DEST" ]; then
    TMP_FILE="$(mktemp -t timgm6mb.XXXXXX.sf2)"
    trap 'rm -f "$TMP_FILE"' EXIT
    echo "Téléchargement du SoundFont GM libre TimGM6mb.sf2 (~5,7 Mo)…"
    curl -fL "$URL" -o "$TMP_FILE"
    # Vérifie la signature RIFF....sfbk
    python3 - "$TMP_FILE" <<'PY'
import sys
with open(sys.argv[1], "rb") as f:
    hdr = f.read(12)
if hdr[:4] != b"RIFF" or hdr[8:12] != b"sfbk":
    sys.exit("Erreur : fichier SF2 invalide (en-tête RIFF/sfbk absent).")
PY
    mv -f "$TMP_FILE" "$MAC_DEST"
fi

cp -f "$MAC_DEST" "$AND_DEST"
ls -lh "$MAC_DEST" "$AND_DEST"
