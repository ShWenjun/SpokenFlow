#!/bin/bash
set -euo pipefail

repo="$(cd "$(dirname "$0")/.." && pwd)"
destination="${1:-"$repo/artifacts/macos"}"
mkdir -p "$destination"
destination="$(cd "$destination" && pwd)"
stage="$(mktemp -d "$destination/.release.XXXXXX")"
mount="$stage/volume"
mounted=false
cleanup() {
    if $mounted; then hdiutil detach "$mount" -quiet || return; fi
    rm -rf "$stage"
}
trap cleanup EXIT

# Build into a fresh directory so no local settings or older build products are copied.
"$repo/macos/build.sh" "$stage/payload"
version="$(plutil -extract SpokenFlowReleaseVersion raw "$stage/payload/SpokenFlow.app/Contents/Info.plist")"
name="SpokenFlow-$version-macos-arm64.dmg"
ln -s /Applications "$stage/payload/Applications"
hdiutil create -quiet -format UDZO -fs HFS+ -volname "SpokenFlow $version" \
    -nospotlight -srcfolder "$stage/payload" "$stage/$name"
hdiutil verify -quiet "$stage/$name"

# Validate the copy users will actually install.
hdiutil attach -quiet -readonly -nobrowse -noautoopen -mountpoint "$mount" "$stage/$name"
mounted=true
app="$mount/SpokenFlow.app"
executable="$app/Contents/MacOS/SpokenFlow"
[[ "$(readlink "$mount/Applications")" == /Applications ]]
[[ "$(lipo -archs "$executable")" == arm64 ]]
for notice in LICENSE NOTICE.md BRANDING.md THIRD_PARTY_NOTICES.md PRIVACY.md; do
    cmp "$repo/$notice" "$app/Contents/Resources/$notice"
done
codesign --verify --deep --strict "$app"
"$executable" --self-test
hdiutil detach -quiet "$mount"
mounted=false

cd "$stage"
shasum -a 256 "$name" > "$name.sha256"
shasum -a 256 -c "$name.sha256"
mv "$name" "$name.sha256" "$destination/"
printf '%s\n' "$destination/$name" "$destination/$name.sha256"
