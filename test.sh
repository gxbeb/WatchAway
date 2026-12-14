#!/bin/bash
set -eu
cd "$(dirname "$0")"
stage=$(mktemp -d)
trap 'rm -rf "$stage"' EXIT
swiftc Monitor.swift Tests.swift -o "$stage/tests"
"$stage/tests"
dest="$stage/Timing.app/Contents"
mkdir -p "$dest/MacOS"
cp Info.plist "$dest/"
plutil -replace CFBundleIdentifier -string local.WatchAway.TimingTests "$dest/Info.plist"
swiftc -D TIMING_TEST App.swift Monitor.swift Radio.swift Lock.swift TimingTests.swift -o "$dest/MacOS/WatchAway"
"$dest/MacOS/WatchAway" --observe -enabled YES -delay 5 -limit -70
