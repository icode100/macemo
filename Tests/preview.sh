#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")/.."
mkdir -p .build/modules
swiftc -module-cache-path .build/modules Sources/{Artwork,Browser,Catalog,Completion,Interface,Library,Release,Updater,StickerArt,StickerMotion,StickerPane,Stickers,Suggestions}.swift Tests/Preview.swift -o .build/preview
swiftc -module-cache-path .build/modules Sources/TextTarget.swift Tests/Insertion.swift -o .build/insertion
swiftc -module-cache-path .build/modules Sources/{Stickers,StickerArt,StickerMotion}.swift Tests/MotionTests.swift -o .build/motion-tests
.build/motion-tests
.build/preview
.build/insertion
