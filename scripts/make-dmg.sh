#!/bin/bash
set -euo pipefail

cd "$(dirname "$0")/.."

version="$(tr -d '[:space:]' < VERSION)"
app="build/Portly.app"
dmg="build/Portly-$version.dmg"
staging="build/dmg"

if [ ! -d "$app" ]; then
    echo "error: $app is missing; run make app first" >&2
    exit 1
fi

rm -rf "$staging" "$dmg"
mkdir -p "$staging"
ditto "$app" "$staging/Portly.app"
ln -s /Applications "$staging/Applications"

hdiutil create -volname Portly -srcfolder "$staging" -format UDZO -ov "$dmg"
rm -rf "$staging"
echo "$dmg"
