#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")"

if [[ $# == 0 ]]; then
    version=$(plutil -extract CFBundleShortVersionString raw Resources/Info.plist)
elif [[ $# == 1 && $1 =~ ^v[0-9]+\.[0-9]+\.[0-9]+$ ]]; then
    version=${1#v}
else
    echo "Usage: ./package.sh [v1.2.3]" >&2
    exit 1
fi

EDITSIFT_VERSION="$version" ./build.sh test
cd build
archive="EditSift-$version-macOS-arm64.zip"
temp=$(mktemp -d)
trap 'rm -rf "$temp"' EXIT
ditto -c -k --sequesterRsrc --keepParent EditSift.app "$temp/$archive"

# Check the copy a user will extract before publishing it.
ditto -x -k "$temp/$archive" "$temp/unpacked"
app="$temp/unpacked/EditSift.app"
codesign --verify --deep --strict "$app"
lipo "$app/Contents/MacOS/EditSift" -verify_arch arm64
minimum=$(plutil -extract LSMinimumSystemVersion raw "$app/Contents/Info.plist")
actual=$(xcrun vtool -show-build "$app/Contents/MacOS/EditSift" | awk '$1 == "minos" {print $2}')
if [[ "$minimum" != "$actual" ]]; then
    echo "Expected macOS $minimum deployment target, got $actual" >&2
    exit 1
fi
[[ $(plutil -extract CFBundleShortVersionString raw "$app/Contents/Info.plist") == "$version" ]]

mkdir -p release
mv "$temp/$archive" release/
cd release
shasum -a 256 "$archive" > "$archive.sha256"
shasum -a 256 -c "$archive.sha256"
echo "Created build/release/$archive and its SHA-256 checksum."
