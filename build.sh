#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")"
app="build/Macemo.app"
mkdir -p .build/modules "$app/Contents/MacOS" "$app/Contents/Resources"
flags=(-swift-version 5 -module-cache-path .build/modules -target "$(uname -m)-apple-macosx13.0")
if [[ "${1:-}" == "--test" ]]; then
    swiftc "${flags[@]}" -Onone Sources/{Catalog,Completion,Library}.swift Tests/CatalogTests.swift -o .build/catalog-tests
    .build/catalog-tests
    swiftc "${flags[@]}" -Onone Sources/{Stickers,StickerArt,StickerMotion}.swift Tests/StickerTests.swift -o .build/sticker-tests
    .build/sticker-tests
    swiftc "${flags[@]}" -Onone Sources/Release.swift Tests/ReleaseTests.swift -o .build/release-tests
    .build/release-tests
    if [[ "$(sw_vers -productVersion | cut -d. -f1)" -ge 26 ]]; then
        assetutil --validate-file Resources/Assets.car
    fi
fi
swiftc "${flags[@]}" -O -whole-module-optimization Sources/*.swift -o .build/Macemo
mv .build/Macemo "$app/Contents/MacOS/Macemo"
cp Resources/Info.plist "$app/Contents/"
cp LICENSE Resources/{Emoji.tsv,Notices.txt,Macemo-release.pub,Assets.car,Macemo.icns} "$app/Contents/Resources/"
plutil -lint "$app/Contents/Info.plist"
codesign --force --sign "${MACEMO_SIGN_IDENTITY:--}" --timestamp=none "$app"
codesign --verify --strict "$app"
du -sh "$app"
