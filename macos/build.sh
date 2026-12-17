#!/bin/bash
set -euo pipefail

if [[ "$(uname -s)" != Darwin || "$(uname -m)" != arm64 ]]; then
    echo "Build SpokenFlow on an Apple Silicon Mac using a native arm64 shell." >&2
    exit 1
fi

repo="$(cd "$(dirname "$0")/.." && pwd)"
destination="${1:-"$repo/artifacts/macos"}"
mkdir -p "$destination"
destination="$(cd "$destination" && pwd)"
stage="$(mktemp -d "$destination/.spokenflow.XXXXXX")"
trap 'rm -rf "$stage"' EXIT
app="$stage/SpokenFlow.app"

iconset="$stage/SpokenFlow.iconset"
mkdir -p "$app/Contents/MacOS" "$app/Contents/Resources" "$iconset"
cp -X "$repo/macos/Info.plist" "$app/Contents/Info.plist"
cp -X "$repo"/{LICENSE,NOTICE.md,BRANDING.md,THIRD_PARTY_NOTICES.md,PRIVACY.md} "$app/Contents/Resources/"
minimum="$(plutil -extract LSMinimumSystemVersion raw "$app/Contents/Info.plist")"
for size in 16 32 128 256 512; do
    retina=$(( size * 2 ))
    sips -z "$size" "$size" "$repo/macos/SpokenFlowIcon.png" \
        --out "$iconset/icon_${size}x${size}.png" >/dev/null
    sips -z "$retina" "$retina" "$repo/macos/SpokenFlowIcon.png" \
        --out "$iconset/icon_${size}x${size}@2x.png" >/dev/null
done
iconutil -c icns "$iconset" -o "$app/Contents/Resources/SpokenFlow.icns"
cd "$repo"
xcrun swiftc -O -swift-version 5 -target "arm64-apple-macosx$minimum" \
    macos/*.swift -o "$app/Contents/MacOS/SpokenFlow"
codesign --force --sign - "$app"
codesign --verify --deep --strict "$app"
"$app/Contents/MacOS/SpokenFlow" --self-test

target="$destination/SpokenFlow.app"
if [[ -e "$target" ]]; then
    mv "$target" "$stage/Previous.app"
fi
if ! mv "$app" "$target"; then
    if [[ -e "$stage/Previous.app" ]]; then mv "$stage/Previous.app" "$target"; fi
    exit 1
fi
printf '%s\n' "$target"
