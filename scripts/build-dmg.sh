#!/bin/bash
set -euo pipefail

repo_dir=$(cd "$(dirname "$0")/.." && pwd)
cd "$repo_dir"
output_dir=${1:-"$repo_dir/dist"}
mkdir -p "$output_dir"
output_dir=$(cd "$output_dir" && pwd)
build_dir=${MILIGHT_DERIVED_DATA:-"$repo_dir/build/dmg"}

# Build a universal app using the checked-in Xcode project. The app and both
# extensions use ad-hoc signing until Developer ID signing is configured.
xcodebuild -project MiLight.xcodeproj -scheme MiLight -configuration Release \
    -destination 'generic/platform=macOS' -derivedDataPath "$build_dir" \
    ARCHS='arm64 x86_64' ONLY_ACTIVE_ARCH=NO build

app="$build_dir/Build/Products/Release/MiLight.app"
version=$(/usr/libexec/PlistBuddy -c 'Print CFBundleShortVersionString' "$app/Contents/Info.plist")
if [[ ! "$version" =~ ^[0-9]+\.[0-9]+\.[0-9]+$ ]]; then
    echo "Unexpected app version: $version" >&2
    exit 1
fi

# Check the embedded binaries, version consistency, and signatures before packaging.
for binary in "$app/Contents/MacOS/MiLight" \
    "$app/Contents/PlugIns/MiLightWidget.appex/Contents/MacOS/MiLightWidget" \
    "$app/Contents/PlugIns/MiLightControls.appex/Contents/MacOS/MiLightControls"; do
    lipo "$binary" -verify_arch arm64 x86_64
done
for extension in MiLightWidget MiLightControls; do
    extension_version=$(/usr/libexec/PlistBuddy -c 'Print CFBundleShortVersionString' "$app/Contents/PlugIns/$extension.appex/Contents/Info.plist")
    if [[ "$extension_version" != "$version" ]]; then
        echo "Version mismatch: $extension ($extension_version) and app ($version)" >&2
        exit 1
    fi
done
codesign --verify --deep --strict "$app"

stage=$(mktemp -d "${TMPDIR:-/tmp}/milight-dmg.XXXXXX")
trap 'rm -rf "$stage"' EXIT
ditto "$app" "$stage/MiLight.app"
# Keep both MIT notices within the distributed app, even after it is moved
# out of the disk image. Re-sign the outer bundle after adding these resources.
licenses="$stage/MiLight.app/Contents/Resources/Licenses"
mkdir -p "$licenses"
cp LICENSE "$licenses/MiLight-MIT.txt"
cp Vendor/MijiaCore/LICENSE "$licenses/MijiaCore-MIT.txt"
cp THIRD_PARTY_NOTICES.md "$licenses/Third-party-notices.md"
codesign --force --sign - --entitlements App/MiLight.entitlements --timestamp=none --generate-entitlement-der "$stage/MiLight.app"
codesign --verify --deep --strict "$stage/MiLight.app"
ln -s /Applications "$stage/Applications"

filename="MiLight-${version}-universal.dmg"
hdiutil create -volname 'Mi Light' -srcfolder "$stage" -format UDZO -fs HFS+ -ov "$output_dir/$filename"
hdiutil verify "$output_dir/$filename"
(cd "$output_dir" && shasum -a 256 "$filename" > "$filename.sha256")
echo "Built $output_dir/$filename"
