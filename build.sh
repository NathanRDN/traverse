#!/bin/bash
set -euo pipefail

root="$(cd "$(dirname "$0")" && pwd)"
universal=false
if [[ "${1:-}" == "--universal" ]]; then
  universal=true
  shift
fi
if [[ "$#" -gt 1 ]]; then
  echo "Usage: $0 [--universal] [path/to/Traverse.app]" >&2
  exit 2
fi

output="${1:-"$root/dist/Traverse.app"}"
case "$output" in /*) ;; *) output="$PWD/$output" ;; esac
stage="$(mktemp -d)"
trap 'rm -rf "$stage"' EXIT

cd "$root"
app="$stage/Traverse.app"
mkdir -p "$app/Contents/MacOS" "$app/Contents/Resources" "$stage/Traverse.iconset"
cp macos/Info.plist "$app/Contents/Info.plist"
swift tools/icon.swift "$stage/Traverse.iconset"
iconutil -c icns "$stage/Traverse.iconset" -o "$app/Contents/Resources/Traverse.icns"

build_architecture() {
  local architecture="$1"
  local rust_target="$2"
  local binary="$3"
  MACOSX_DEPLOYMENT_TARGET=13.0 cargo build --locked --release --target "$rust_target"
  xcrun clang -arch "$architecture" -mmacosx-version-min=13.0 -fobjc-arc -O2 \
    -Wall -Wextra -Wno-unused-parameter -Wno-deprecated-declarations -Wl,-dead_strip \
    -framework AppKit -framework Carbon -framework ApplicationServices -framework QuartzCore \
    -framework ServiceManagement macos/App.m macos/Input.m macos/Windows.m macos/Updates.m \
    "${CARGO_TARGET_DIR:-target}/$rust_target/release/libtraverse_engine.a" -o "$binary"
  xcrun strip -x "$binary"
}

binary="$app/Contents/MacOS/Traverse"
if [[ "$universal" == true ]]; then
  build_architecture arm64 aarch64-apple-darwin "$stage/Traverse-arm64"
  build_architecture x86_64 x86_64-apple-darwin "$stage/Traverse-x86_64"
  xcrun lipo -create "$stage/Traverse-arm64" "$stage/Traverse-x86_64" -output "$binary"
else
  case "$(uname -m)" in
    arm64) build_architecture arm64 aarch64-apple-darwin "$binary" ;;
    x86_64) build_architecture x86_64 x86_64-apple-darwin "$binary" ;;
    *) echo "Traverse builds on Apple silicon and Intel Macs." >&2; exit 1 ;;
  esac
fi

codesign --force --sign - "$app"
codesign --verify --strict --all-architectures "$app"
if [[ -e "$output" ]]; then
  if [[ ! -f "$output/Contents/Info.plist" ]] ||
    [[ "$(/usr/libexec/PlistBuddy -c 'Print CFBundleIdentifier' "$output/Contents/Info.plist")" != "fr.traverse.windowgestures" ]]; then
    echo "The output path is not a Traverse application." >&2
    exit 1
  fi
  mv "$output" "$stage/previous.app"
fi
mkdir -p "$(dirname "$output")"
if ! mv "$app" "$output"; then
  if [[ -d "$stage/previous.app" ]]; then mv "$stage/previous.app" "$output"; fi
  exit 1
fi
printf '%s\n' "$output"
