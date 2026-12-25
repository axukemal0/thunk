#!/bin/zsh
set -euo pipefail
cd "$(dirname "$0")"
SIGN_ID=- ./build.sh
DIR=$(mktemp -d)
cp -R Thunk.app "$DIR/"
ln -s /Applications "$DIR/Applications"
rm -f Thunk.dmg
hdiutil create -volname Thunk -srcfolder "$DIR" -format UDZO -quiet Thunk.dmg
rm -rf "$DIR"
echo "$PWD/Thunk.dmg"
