#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")"
stage=$(mktemp -d /private/tmp/WatchAwayBuild.XXXXXXXX)
trap 'rm -rf "$stage"' EXIT
app="$stage/WatchAway.app"
mkdir -p "$app/Contents/"{MacOS,Resources}
swiftc -O App.swift Monitor.swift Radio.swift Lock.swift -o "$app/Contents/MacOS/WatchAway"
cp -X Info.plist "$app/Contents/"
(cd "$stage" && swift "$OLDPWD/Icon.swift")
iconutil -c icns "$stage/WatchAway.iconset" -o "$app/Contents/Resources/WatchAway.icns"
xattr -cr "$app"
codesign --force -s - "$app"
codesign --verify --strict "$app"
# Sync services can add Finder metadata to loose bundles after signing.
mkdir -p build
ditto -c -k --keepParent "$app" "$stage/WatchAway.zip"
ditto -x -k "$stage/WatchAway.zip" "$stage/verify"
codesign --verify --strict "$stage/verify/WatchAway.app"
mv "$stage/WatchAway.zip" build/WatchAway.zip
echo "Built build/WatchAway.zip. Extract it outside cloud-synced folders."
