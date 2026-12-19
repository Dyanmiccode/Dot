#!/bin/bash
# Run on a clean Mac desktop. The test app has its own identity and preferences.
set -euo pipefail
cd "$(dirname "$0")/.."
app=.build/Build/Products/Release/Dot.app
scratch=$(mktemp -d)
pid=""
fixture=""
cleanup() {
    if [[ -n "$pid" ]]; then kill "$pid" 2>/dev/null || true; fi
    if [[ -n "$fixture" ]]; then kill "$fixture" 2>/dev/null || true; fi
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
# On a disposable GitHub-hosted Mac only, check the test icon itself. No
# images are uploaded, and the test bundle never captures the screen.
check_pixels=false
if [[ "${GITHUB_ACTIONS:-}" == true && "${RUNNER_ENVIRONMENT:-}" == github-hosted ]]; then
    xcrun --sdk macosx swiftc Tests/ProbePixels.swift -o "$scratch/read-probe"
    check_pixels=true
fi

check_menu_cycle() {
    local cycle
    cycle=$(mktemp -d "$scratch/run.XXXXXXXX")
    "$testapp/Contents/MacOS/Dot" "$@" >"$cycle/events" 2>&1 &
    pid=$!
    passed=false
    for ((i = 0; i < 240; i++)); do
        if ! kill -0 "$pid" 2>/dev/null; then
            cat "$cycle/events"
            wait "$pid"
            pid=""
            passed=true
            break
        fi
        if [[ "$check_pixels" == true ]]; then
            if [[ "${1:-}" == --legacy-layout && -z "$fixture" ]] && grep -q '^DOT_READY' "$cycle/events"; then
                "$scratch/read-probe" --fixture &
                fixture=$!
            fi
            for phase in before hidden restored; do
                if [[ -e "$cycle/$phase.seen" ]]; then continue; fi
                width=$(awk -v phase="$phase" '$1 == "DOT_PROBE" && $2 == phase {print $3; exit}' "$cycle/events")
                if [[ "$width" =~ ^[0-9]+$ ]]; then
                    touch "$cycle/$phase.seen"
                    /usr/sbin/screencapture -x -R"0,0,$width,40" "$cycle/$phase.png" || true
                fi
            done
        fi
        sleep 0.15
    done
    if [[ "$passed" != true ]]; then
        cat "$cycle/events"
        echo 'AppKit click test timed out.' >&2
        exit 1
    fi
    if [[ "$check_pixels" == true ]]; then
        if [[ -s "$cycle/before.png" && -s "$cycle/hidden.png" && -s "$cycle/restored.png" ]] &&
           [[ $("$scratch/read-probe" "$cycle/before.png") == present ]]; then
            [[ $("$scratch/read-probe" "$cycle/hidden.png") == absent ]] || {
                echo 'FAIL: test menu bar icon remained visible after the first click.' >&2
                exit 1
            }
            [[ $("$scratch/read-probe" "$cycle/restored.png") == present ]] || {
                echo 'FAIL: test menu bar icon did not return on the second click.' >&2
                exit 1
            }
            if [[ "${1:-}" == --legacy-layout ]]; then
                kill -0 "$fixture"
                echo 'PASS: separate app remained running while its icon disappeared and returned.'
            else
                echo 'PASS: test menu bar icon visible, hidden, visible on the desktop.'
            fi
        else
            echo '::error::Desktop marker unavailable. Visual result unverified.'
            exit 1
        fi
    fi
}

check_menu_cycle
if [[ $(sw_vers -productVersion | cut -d. -f1) -ge 27 ]]; then
    # Use a fresh identity so the normal run cannot affect the upgrade case.
    plutil -replace CFBundleIdentifier -string "com.github.dyanmiccode.Dot.UpgradeTest" "$testapp/Contents/Info.plist"
    codesign -f -s - --options runtime --entitlements Dot/Dot.entitlements "$testapp"
    check_menu_cycle --legacy-layout
fi
