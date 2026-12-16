#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")"
export MACOSX_DEPLOYMENT_TARGET=14.0
app=build/Bildspur.app/Contents
lib=libc2pa_c.dylib
[[ -f "Vendor/$lib" ]] || ./fetch-sdk.sh
echo "b597896efd234538c6559e8b9c04c37e67152d85f371b07e5935f8e3e567f472  Vendor/$lib" | shasum -a 256 -c -
mkdir -p "$app"/{MacOS,Frameworks,Resources} build/Bildspur.iconset
cp Resources/Info.plist "$app/"
cp Resources/C2PA-LICENSE.txt "$app/Resources/"
cp -R Resources/*.lproj "$app/Resources/"
cp Vendor/$lib "$app/Frameworks/"
install_name_tool -id @rpath/$lib "$app/Frameworks/$lib"
codesign -fs - "$app/Frameworks/$lib"
swift Resources/Icon.swift build/Bildspur.iconset
iconutil -c icns build/Bildspur.iconset -o "$app/Resources/Bildspur.icns"
clang -Wall -O2 -c Sources/Reader.c -o build/Reader.o
common=(-swift-version 5 -import-objc-header Sources/Reader.h Sources/{Metadata,Engine,Credentials}.swift build/Reader.o -L"$app/Frameworks" -lc2pa_c -Xlinker -rpath -Xlinker)
swiftc -O -parse-as-library Sources/App.swift "${common[@]}" @executable_path/../Frameworks -o "$app/MacOS/Bildspur"
codesign --force --sign - build/Bildspur.app
codesign --verify --strict --deep build/Bildspur.app
if [[ "${1:-}" = test ]]; then
    swiftc Tests/main.swift "${common[@]}" @executable_path/Bildspur.app/Contents/Frameworks -o build/tests
    build/tests "${@:2}"
fi
