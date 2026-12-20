#!/bin/bash
# Run on a clean Mac desktop. The test app has its own identity and preferences.
set -euo pipefail
cd "$(dirname "$0")/.."
app=.build/Build/Products/Release/Dot.app
scratch=$(mktemp -d)
pid=""
fixture=""
early=""
cleanup() {
    if [[ -n "$pid" ]]; then kill "$pid" 2>/dev/null || true; fi
    if [[ -n "$fixture" ]]; then kill "$fixture" 2>/dev/null || true; fi
    if [[ -n "$early" ]]; then kill "$early" 2>/dev/null || true; fi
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
            for phase in before hidden restored all again; do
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
        local expected=1 before hidden restored
        if [[ "${1:-}" == --legacy-layout ]]; then
            expected=4
            kill -0 "$early"
            kill -0 "$fixture"
        fi
        before=$("$scratch/read-probe" "$cycle/before.png")
        hidden=$("$scratch/read-probe" "$cycle/hidden.png")
        restored=$("$scratch/read-probe" "$cycle/restored.png")
        echo "Visible icons: $before -> $hidden -> $restored (expected $expected -> 0 -> $expected)"
        if [[ "$before" != "$expected" || "$hidden" != 0 || "$restored" != "$expected" ]]; then
            echo '::error::Every fixture icon must be visible, hidden and restored.' >&2
            exit 1
        fi
        echo 'PASS: all test icons disappeared and returned.'
        if [[ "${1:-}" == --legacy-layout ]]; then
            local all again
            all=$("$scratch/read-probe" "$cycle/all.png")
            again=$("$scratch/read-probe" "$cycle/again.png")
            echo "Visible icons with Hide All App Icons: $all -> $again"
            [[ "$all" == 0 && "$again" == "$expected" ]]
        fi

    fi
}

check_menu_cycle
if [[ $(sw_vers -productVersion | cut -d. -f1) -ge 27 ]]; then
    # Use a fresh identity so the normal run cannot affect the upgrade case.
    plutil -replace CFBundleIdentifier -string "com.github.dyanmiccode.Dot.UpgradeTest" "$testapp/Contents/Info.plist"
    codesign -f -s - --options runtime --entitlements Dot/Dot.entitlements "$testapp"
    if [[ "$check_pixels" == true ]]; then
        # Simulate apps already in the bar when Dot launches. The second
        # process starts after the dot appears, on the other side of the gap.
        "$scratch/read-probe" --fixture --early > "$scratch/early" &
        early=$!
        for ((j = 0; j < 60; j++)); do
            if grep -q FIXTURE_READY "$scratch/early"; then break; fi
            sleep 0.1
        done
        grep -q FIXTURE_READY "$scratch/early"
        sleep 1
    fi
    check_menu_cycle --legacy-layout
fi
