#!/bin/bash
set -euo pipefail

root="$(cd "$(dirname "$0")/.." && pwd)"
app="${1:-$root/dist/Traverse.app}"
output="${2:-$root/dist/Traverse.dmg}"
codesign --verify --strict --all-architectures "$app"
architectures="$(xcrun lipo -archs "$app/Contents/MacOS/Traverse")"
[[ " $architectures " == *" arm64 "* && " $architectures " == *" x86_64 "* ]]

stage="$(mktemp -d)"
trap 'rm -rf "$stage"' EXIT
ditto "$app" "$stage/Traverse.app"
ln -s /Applications "$stage/Applications"
hdiutil create -quiet -ov -volname Traverse -fs HFS+ -format UDZO -srcfolder "$stage" "$output"
hdiutil verify -quiet "$output"
