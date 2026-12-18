#!/bin/bash
set -euo pipefail

cd "$(dirname "$0")/.."

version="$(tr -d '[:space:]' < VERSION)"
if [[ ! "$version" =~ ^[0-9]+\.[0-9]+\.[0-9]+$ ]]; then
    echo "error: VERSION '$version' is not MAJOR.MINOR.PATCH" >&2
    exit 1
fi
build_number="$(git rev-list --count HEAD 2>/dev/null || echo 1)"
identity="${PORTLY_SIGN_IDENTITY:--}"

arch_flags=(--arch arm64 --arch x86_64)
swift build -c release "${arch_flags[@]}"
bin_dir="$(swift build -c release "${arch_flags[@]}" --show-bin-path)"

app="build/Portly.app"
bin="$app/Contents/MacOS/Portly"
rm -rf "$app" "$app.dSYM"
mkdir -p "$app/Contents/MacOS" "$app/Contents/Resources"
cp "$bin_dir/Portly" "$bin"
cp Sources/Portly/Resources/Info.plist "$app/Contents/Info.plist"
cp LICENSE "$app/Contents/Resources/LICENSE"
if [ -f Sources/Portly/Resources/AppIcon.icns ]; then
    cp Sources/Portly/Resources/AppIcon.icns "$app/Contents/Resources/"
fi

plist="$app/Contents/Info.plist"
/usr/libexec/PlistBuddy -c "Set :CFBundleShortVersionString $version" "$plist"
/usr/libexec/PlistBuddy -c "Set :CFBundleVersion $build_number" "$plist"

lipo -info "$bin"
if ! lipo "$bin" -verify_arch arm64 x86_64; then
    echo "error: $bin is not universal (arm64 + x86_64)" >&2
    exit 1
fi

dsymutil "$bin" -o "$app.dSYM"
strip -rSTx "$bin"

sign_flags=(--force --options runtime --sign "$identity")
if [ "$identity" != "-" ]; then
    sign_flags+=(--timestamp)
fi
codesign "${sign_flags[@]}" "$app"
codesign --verify --deep --strict --verbose "$app"
