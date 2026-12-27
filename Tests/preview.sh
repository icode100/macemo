#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")/.."
mkdir -p .build/modules
swiftc -module-cache-path .build/modules Sources/{Artwork,Browser,Catalog,Completion,Interface,Library,Release,Updater,Suggestions}.swift Tests/Preview.swift -o .build/preview
swiftc -module-cache-path .build/modules Sources/TextTarget.swift Tests/Insertion.swift -o .build/insertion
.build/preview
.build/insertion
