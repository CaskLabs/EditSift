#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")"
MACOSX_DEPLOYMENT_TARGET=$(plutil -extract LSMinimumSystemVersion raw Resources/Info.plist)
export MACOSX_DEPLOYMENT_TARGET
app=build/EditSift.app/Contents
lib=libc2pa_c.dylib
[[ -f "Vendor/$lib" ]] || ./fetch-sdk.sh
echo "b597896efd234538c6559e8b9c04c37e67152d85f371b07e5935f8e3e567f472  Vendor/$lib" | shasum -a 256 -c -
# Keep files left over from earlier builds out of the signed bundle.
rm -rf build/EditSift.app
mkdir -p "$app"/{MacOS,Frameworks,Resources} build/EditSift.iconset
cp Resources/Info.plist "$app/"
if [[ -n "${EDITSIFT_VERSION:-}" ]]; then
    plutil -replace CFBundleShortVersionString -string "$EDITSIFT_VERSION" "$app/Info.plist"
    plutil -replace CFBundleVersion -string "$EDITSIFT_VERSION" "$app/Info.plist"
fi
cp Resources/C2PA-LICENSE.txt "$app/Resources/"
cp -R Resources/*.lproj "$app/Resources/"
cp Vendor/$lib "$app/Frameworks/"
install_name_tool -id @rpath/$lib "$app/Frameworks/$lib"
codesign -fs - "$app/Frameworks/$lib"
swift Resources/Icon.swift build/EditSift.iconset
iconutil -c icns build/EditSift.iconset -o "$app/Resources/EditSift.icns"
clang -Wall -O2 -c Sources/Reader.c -o build/Reader.o
common=(-target "arm64-apple-macosx$MACOSX_DEPLOYMENT_TARGET" -swift-version 5 -import-objc-header Sources/Reader.h
    Sources/{Metadata,Engine,Credentials}.swift build/Reader.o -L"$app/Frameworks" -lc2pa_c -Xlinker -rpath -Xlinker)
swiftc -O -parse-as-library Sources/App.swift "${common[@]}" @executable_path/../Frameworks -o "$app/MacOS/EditSift"
codesign --force --sign - build/EditSift.app
codesign --verify --strict --deep build/EditSift.app
if [[ "${1:-}" = test ]]; then
    swiftc Tests/main.swift "${common[@]}" @executable_path/EditSift.app/Contents/Frameworks -o build/tests
    build/tests "${@:2}"
fi
