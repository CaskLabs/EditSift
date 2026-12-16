#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")"
mkdir -p Vendor
temp=$(mktemp -d)
trap 'rm -rf "$temp"' EXIT
curl -fsSL --retry 2 -o "$temp/sdk.whl" 'https://files.pythonhosted.org/packages/0b/eb/00dbf39410e71120221ea2f4165b9a3674bcab172c1a0fd4368ae08c3122/c2pa_python-0.39.1-py3-none-macosx_11_0_arm64.whl'
echo "0a10ef685952865a6343952248ef5ad6e2f37f1f6a1bde89fb118b6411f0398e  $temp/sdk.whl" | shasum -a 256 -c -
unzip -p "$temp/sdk.whl" c2pa/libs/libc2pa_c.dylib > "$temp/libc2pa_c.dylib"
mv "$temp/libc2pa_c.dylib" Vendor/
