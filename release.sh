#!/bin/zsh
# Publie une version : tests, build, notarisation Apple, archive .zip et GitHub Release.
# Usage : ./release.sh [notes]
set -euo pipefail
cd "$(dirname "$0")"

VERSION="$(/usr/libexec/PlistBuddy -c 'Print :CFBundleShortVersionString' Resources/Info.plist)"
TAG="v$VERSION"
DIST="$PWD/dist"
NOTES="${1:-mDOSBOX $VERSION}"

git diff --quiet && git diff --cached --quiet || { echo "Modifications non commitées : commiter avant la release." >&2; exit 1; }
! git rev-parse "$TAG" >/dev/null 2>&1 || { echo "La version $TAG existe déjà." >&2; exit 1; }

NO_INSTALL=1 ./build_app.sh
rm -rf "$DIST"
DIST="$DIST" "/Volumes/OWC 6To/TAF/DEV/_TOOLS/notarize_app.sh" mDOSBOX.app
ZIP="$DIST/mDOSBOX-$VERSION.zip"
mv "$DIST/mDOSBOX.zip" "$ZIP"

git tag "$TAG" && git push -q origin "$TAG"
gh release create "$TAG" "$ZIP" --title "mDOSBOX $VERSION" --notes "$NOTES"
