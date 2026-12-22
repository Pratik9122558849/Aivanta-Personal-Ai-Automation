#!/bin/bash
# Builds the public download: a universal (Apple silicon + Intel) app,
# signed ad hoc (not notarized), in build/Aivanta.dmg.
set -euo pipefail
cd "$(dirname "$0")/.."
UNIVERSAL=1 NO_INSTALL=1 SIGN_IDENTITY=- ./scripts/build-app.sh
STAGE="build/dmg"
rm -rf "$STAGE" build/Aivanta.dmg
mkdir -p "$STAGE"
ditto "build/Aivanta.app" "$STAGE/Aivanta.app"
ln -s /Applications "$STAGE/Applications"
hdiutil create -volname "Aivanta" -srcfolder "$STAGE" -ov -format UDZO build/Aivanta.dmg >/dev/null
rm -rf "$STAGE"
shasum -a 256 build/Aivanta.dmg
