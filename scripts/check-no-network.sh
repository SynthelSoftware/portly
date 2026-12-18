#!/bin/bash
set -euo pipefail

cd "$(dirname "$0")/.."
[ -d Sources ] || exit 1

app="build/Portly.app"
bin="$app/Contents/MacOS/Portly"
plist="$app/Contents/Info.plist"
failed=0

fail() {
    echo "FAIL: $*" >&2
    failed=1
}

# grep exits 1 for no match, which is the passing case; 2 means it could not read the sources.
search() {
    local status=0
    grep -rnE --include='*.swift' "$1" Sources || status=$?
    if [ "$status" -gt 1 ]; then
        echo "error: grep failed on '$1'" >&2
        exit 2
    fi
}

# A leading non-identifier character keeps `disconnect(` or `subsystem(` from matching, and excluding a
# leading dot for `system(` lets SwiftUI's `.font(.system(...))` through.
source_patterns=(
    'URLSession' 'URLRequest' 'NWConnection' 'NWListener' 'import Network' 'CFSocket' 'CFStream'
    '(^|[^A-Za-z0-9_])socket\(' '(^|[^A-Za-z0-9_])connect\(' 'getaddrinfo' 'WebKit' 'WKWebView' 'Sparkle'
    '(^|[^A-Za-z0-9_])Process[.(]' 'NSTask' 'execv' 'execl' 'fork\(' 'posix_spawn' '(^|[^A-Za-z0-9_.])system\(' 'popen'
    'NSAppleScript' '/usr/sbin/lsof' 'netstat' 'AsyncImage' 'getStreamsToHost' 'NetService' 'NSXPC' 'xpc_'
    'dlopen' 'dlsym' 'NSClassFromString' 'setEventHandler' 'OSAScript' 'NSUserAppleScriptTask'
    'nw_connection' 'CFStreamCreatePair'
)
for pattern in "${source_patterns[@]}"; do
    hits="$(search "$pattern")"
    if [ -n "$hits" ]; then
        fail "source matches '$pattern':"$'\n'"$hits"
    fi
done

# Open in Browser is the one allowed URL and the one allowed NSWorkspace open.
urls="$(search '[A-Za-z][A-Za-z0-9+.-]*://')"
urls="$(grep -v 'http://localhost:' <<<"$urls" || true)"
if [ -n "$urls" ]; then
    fail "source contains URLs:"$'\n'"$urls"
fi
opens="$(search 'NSWorkspace\.shared\.open\(')"
opens="$(grep -v 'ProcessDetailView.swift:[0-9]*: *NSWorkspace.shared.open(url)$' <<<"$opens" || true)"
if [ -n "$opens" ]; then
    fail "source opens URLs or apps:"$'\n'"$opens"
fi

if [ ! -f "$bin" ] || [ -n "$(find Sources -type f -newer "$bin" | head -n 1)" ]; then
    make app
fi

linked_libraries=('Network.framework' 'CFNetwork' 'WebKit' 'Sparkle')
libraries="$(otool -L "$bin")"
for library in "${linked_libraries[@]}"; do
    if grep -qF "$library" <<<"$libraries"; then
        fail "binary links $library"
    fi
done

imported_symbols=(
    '_socket' '_connect' '_connectx' '_bind' '_listen' '_sendto' '_sendmsg' '_recvfrom' '_getaddrinfo'
    '_posix_spawn' '_system' '_popen' '_execv' '_execve' '_fork' '_dlopen' '_dlsym' '_NSClassFromString'
    '_objc_getClass' '_objc_lookUpClass' '_xpc_connection_create' '_OBJC_CLASS_$_NSURLSession'
    '_OBJC_CLASS_$_NSURLConnection' '_OBJC_CLASS_$_NSNetService' '_OBJC_CLASS_$_NSXPCConnection'
    '_OBJC_CLASS_$_NSTask' '_posix_spawnp' '_execvp' '_execl' '_execle' '_execlp' '_vfork'
    '_OBJC_CLASS_$_NSAppleScript' '_OBJC_CLASS_$_WKWebView' '_CFSocketCreate' '_CFStreamCreatePairWithSocketToHost'
    '_nw_connection_create'
)
symbols="$(nm -u "$bin")"
for symbol in "${imported_symbols[@]}"; do
    if grep -qxF "$symbol" <<<"$symbols"; then
        fail "binary imports $symbol"
    fi
done

forbidden_keys=(
    'CFBundleURLTypes' 'NSAppTransportSecurity' 'CFBundleDocumentTypes' 'NSAppleScriptEnabled'
    'OSAScriptingDefinition'
)
for key in "${forbidden_keys[@]}"; do
    if plutil -extract "$key" raw -o - "$plist" >/dev/null 2>&1; then
        fail "Info.plist declares $key"
    fi
done
if [ "$(plutil -extract LSUIElement raw -o - "$plist" 2>/dev/null)" != "true" ]; then
    fail "Info.plist LSUIElement is not true"
fi

entitlements="$(codesign -d --entitlements :- "$app" 2>/dev/null)"
if [ -n "$entitlements" ]; then
    fail "app has entitlements:"$'\n'"$entitlements"
fi
# Captured first: under pipefail, grep -q exiting early can SIGPIPE codesign and fail the check.
signature=$(codesign -dv "$app" 2>&1)
if ! grep -q '^CodeDirectory.*flags=.*runtime' <<<"$signature"; then
    fail "hardened runtime flag is missing"
fi

if [ "$failed" -ne 0 ]; then
    echo "check-no-network: failed" >&2
    exit 1
fi
echo "check-no-network: passed"
