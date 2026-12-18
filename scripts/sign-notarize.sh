#!/bin/bash
# Signs and notarizes build/Portly.app or a DMG when a Developer ID identity and a notarytool keychain profile
# are configured. Notarization uploads the build to Apple from the developer's machine; the app itself never
# touches the network.
set -euo pipefail

cd "$(dirname "$0")/.."

target="${1:?usage: sign-notarize.sh <Portly.app|Portly.dmg>}"
identity="${PORTLY_SIGN_IDENTITY:-}"
profile="${PORTLY_NOTARY_PROFILE:-}"

skip() {
    if [ -n "${PORTLY_REQUIRE_NOTARIZATION:-}" ]; then
        echo "error: $1 A release must be Developer ID signed and notarized." >&2
        exit 1
    fi
    echo "warning: $1" >&2
    echo "warning: $target is not Developer ID signed or notarized. Gatekeeper will block it on other Macs." >&2
    exit 0
}

if [ -z "$identity" ] || [ -z "$profile" ]; then
    skip "PORTLY_SIGN_IDENTITY and PORTLY_NOTARY_PROFILE are not both set."
fi
if [[ "$identity" != "Developer ID Application"* ]]; then
    skip "'$identity' is not a Developer ID Application identity, which notarization requires."
fi
identities=$(security find-identity -v -p codesigning)
if ! grep -qF "$identity" <<<"$identities"; then
    echo "error: identity '$identity' is not in the keychain" >&2
    exit 1
fi

case "$target" in
    *.app)
        codesign --force --options runtime --timestamp --sign "$identity" "$target"
        codesign --verify --deep --strict "$target"
        zip="build/$(basename "$target" .app)-notarize.zip"
        ditto -c -k --keepParent "$target" "$zip"
        xcrun notarytool submit "$zip" --keychain-profile "$profile" --wait
        rm -f "$zip"
        ;;
    *.dmg)
        codesign --force --timestamp --sign "$identity" "$target"
        xcrun notarytool submit "$target" --keychain-profile "$profile" --wait
        ;;
    *)
        echo "error: expected a .app or .dmg, got $target" >&2
        exit 1
        ;;
esac

xcrun stapler staple "$target"
xcrun stapler validate "$target"

case "$target" in
    *.app)
        spctl -a -vvv -t exec "$target"
        ;;
    *.dmg)
        spctl -a -vvv -t open --context context:primary-signature "$target"
        codesign --verify --strict "$target"
        ;;
esac
