#!/bin/bash
# Builds "Caffeine Plus.app" into build/, signed for this Mac only.
set -euo pipefail
cd "$(dirname "$0")/.."

xcodebuild -project src/Caffeine.xcodeproj -scheme Caffeine -configuration Release \
    -derivedDataPath build CODE_SIGN_STYLE=Manual CODE_SIGN_IDENTITY=- DEVELOPMENT_TEAM= \
    build
