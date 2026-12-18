#!/bin/bash
# Run on a clean Mac desktop. The test app has its own identity and preferences.
set -euo pipefail
cd "$(dirname "$0")/.."
app=.build/Build/Products/Release/Dot.app
scratch=$(mktemp -d)
pid=""
cleanup() {
    if [[ -n "$pid" ]]; then kill "$pid" 2>/dev/null || true; fi
    rm -rf "$scratch"
}
trap cleanup EXIT
"$app/Contents/MacOS/Dot" &
pid=$!
sleep 5
kill -0 "$pid" || { echo 'Dot exited during startup.' >&2; exit 1; }
echo 'Dot stayed running through startup.'
kill "$pid"
wait "$pid" || true
pid=""

testapp="$scratch/DotTest.app"
ditto "$app" "$testapp"
plutil -replace CFBundleIdentifier -string "com.github.dyanmiccode.Dot.UITest" "$testapp/Contents/Info.plist"
xcrun --sdk macosx swiftc -D DOT_MENU_TEST -parse-as-library -swift-version 5 \
    Dot/AppDelegate.swift Dot/DotState.swift Tests/StatusItemTest.swift -o "$scratch/Dot"
mv "$scratch/Dot" "$testapp/Contents/MacOS/Dot"
codesign -f -s - --options runtime --entitlements Dot/Dot.entitlements "$testapp"
"$testapp/Contents/MacOS/Dot" &
pid=$!
for ((i = 0; i < 30; i++)); do
    if ! kill -0 "$pid" 2>/dev/null; then
        wait "$pid"
        pid=""
        exit 0
    fi
    sleep 1
done
echo 'AppKit click test timed out.' >&2
exit 1
