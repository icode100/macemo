#!/bin/bash
# Build a universal, read-only drag-to-Applications disk image.
set -euo pipefail
cd "$(dirname "$0")"
export COPYFILE_DISABLE=1
./build.sh --test
stage="$(mktemp -d "$PWD/.build/dmg.XXXXXX")"
trap 'rm -rf "$stage"' EXIT
mkdir "$stage/root"
app="$stage/root/Macemo.app"
cp -RX build/Macemo.app "$app"
for arch in arm64 x86_64; do
    if [[ "$arch" == "$(uname -m)" ]]; then
        cp "$app/Contents/MacOS/Macemo" "$stage/$arch"
        continue
    fi
    swiftc -swift-version 5 -module-cache-path .build/modules -target "$arch-apple-macosx13.0" \
        -O -whole-module-optimization Sources/*.swift -o "$stage/$arch"
done
lipo -create "$stage/arm64" "$stage/x86_64" -output "$stage/Macemo"
mv "$stage/Macemo" "$app/Contents/MacOS/Macemo"
codesign --force --sign "${MACEMO_SIGN_IDENTITY:--}" --timestamp=none "$app"
codesign --verify --strict --all-architectures "$app"
for arch in arm64 x86_64; do
    lipo -verify_arch "$arch" "$app/Contents/MacOS/Macemo"
done

/bin/bash -n "Uninstall Macemo.command"
cp -X "Uninstall Macemo.command" "$stage/root/"
ln -s /Applications "$stage/root/Applications"
version="$(plutil -extract CFBundleShortVersionString raw -o - "$app/Contents/Info.plist")"
[[ "$version" =~ ^[0-9]+\.[0-9]+\.[0-9]+$ ]]
image="Macemo-v$version-universal.dmg"
python3 Tools/dmg.py "$stage/root" "$stage/$image"
(cd "$stage" && shasum -a 256 "$image" > SHA256SUMS.txt && shasum -a 256 -c SHA256SUMS.txt)
# Keep each build's checksum beside its own installer.
output="build/v$version"
mkdir -p "$output"
mv "$stage/$image" "$stage/SHA256SUMS.txt" "$output/"
echo "Built $output/$image"
