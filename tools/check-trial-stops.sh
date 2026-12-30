#!/usr/bin/env bash
# With any one Info.plist entry taken out, a trial copy of the sample with the services must stop at
# `start` and name it. For CI, on a booted simulator: tools/check-trial-stops.sh <udid> <app>
set -euo pipefail
udid=$1
app=$2
work=$(mktemp -d)
bundle=$(/usr/libexec/PlistBuddy -c 'Print CFBundleIdentifier' "$app/Info.plist")
for key in FIREBASE_ANALYTICS_COLLECTION_ENABLED FirebaseCrashlyticsCollectionEnabled \
    FacebookAutoLogAppEventsEnabled FacebookAdvertiserIDCollectionEnabled; do
    rm -rf "$work/copy.app"
    cp -R "$app" "$work/copy.app"
    /usr/libexec/PlistBuddy -c "Delete :$key" "$work/copy.app/Info.plist"
    xcrun simctl uninstall "$udid" "$bundle" || true
    xcrun simctl install "$udid" "$work/copy.app"
    xcrun simctl launch --console-pty "$udid" "$bundle" >"$work/out.txt" 2>&1 &
    pid=$!
    for _ in $(seq 180); do
        grep -q "ConsentKit: .*$key" "$work/out.txt" && break
        sleep 1
    done
    xcrun simctl terminate "$udid" "$bundle" >/dev/null 2>&1 || true
    kill "$pid" 2>/dev/null || true
    if ! grep -q "ConsentKit: .*$key" "$work/out.txt"; then
        cat "$work/out.txt"
        # What the simulator itself saw, so that a failure says more than that nothing was printed.
        xcrun simctl spawn "$udid" log show --last 5m --style compact \
            --predicate 'eventMessage CONTAINS "ConsentKit" OR eventMessage CONTAINS "'"$bundle"'"' \
            >"$work/log.txt" 2>/dev/null || true
        echo "--- the kit's own lines"
        grep "ConsentKit:" "$work/log.txt" || echo "(none)"
        echo "--- the last lines naming the app"
        tail -60 "$work/log.txt"
        echo "FAIL: without $key the trial copy did not stop naming it"
        exit 1
    fi
    echo "ok: stopped without $key"
done
xcrun simctl uninstall "$udid" "$bundle" || true
