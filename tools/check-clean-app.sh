#!/usr/bin/env bash
# A blank package that adds the kit from its address, and takes nothing from this checkout, must
# build for the iPhone, debug and release. For CI on a Mac:
# tools/check-clean-app.sh [address] [revision or released version]
set -euo pipefail
root=$(cd "$(dirname "$0")/.." && pwd)
url=${1:-$(git -C "$root" remote get-url origin)}
rev=${2:-$(git -C "$root" rev-parse HEAD)}
name=$(basename "$url" .git)
# Three numbers are a released version, added the way a developer adds it.
want="revision: \"$rev\""
if [[ "$rev" =~ ^[0-9]+\.[0-9]+\.[0-9]+$ ]]; then
    want="exact: \"$rev\""
fi
app=$(mktemp -d)
trap 'rm -rf "$app"' EXIT
mkdir -p "$app/Sources/Clean"
cat > "$app/Package.swift" <<END
// swift-tools-version:5.9
import PackageDescription

let package = Package(
    name: "Clean",
    platforms: [.iOS(.v15)],
    products: [.library(name: "Clean", targets: ["Clean"])],
    dependencies: [.package(url: "$url", $want)],
    targets: [.target(name: "Clean",
                      dependencies: [.product(name: "ConsentKit", package: "$name")])]
)
END
cat > "$app/Sources/Clean/Uses.swift" <<'END'
import ConsentKit

public func ask() -> Bool {
    ConsentKit.start(appKey: "0000000000000000")
    _ = ConsentKit.onChange { _ in }
    ConsentKit.showIfNeeded()
    ConsentKit.openChoices()
    ConsentKit.askAppleTracking()
    return ConsentKit.isAllowed(.analytics)
}
END
cd "$app"
# A release refuses to build while a word or look still awaits approval.
configurations="Debug Release"
if grep -q 'awaitingOwner = true' "$root/Sources/ConsentKit/Look.swift"; then
    configurations=Debug
fi
for configuration in $configurations; do
    xcodebuild build -scheme Clean -configuration "$configuration" \
        -destination 'generic/platform=iOS Simulator' -derivedDataPath "$app/build" \
        -scmProvider system >build.txt 2>&1 || {
        grep -E 'error:|fatal:' build.txt || true
        tail -n 60 build.txt
        exit 1
    }
done
echo "ok: a clean app builds ($configurations) with the kit from $url at $rev"
