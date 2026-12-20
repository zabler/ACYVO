#!/bin/bash
# Builds ACYVO.app without opening Xcode (Xcode still has to be installed).
#   ./scripts/build-app.sh            -> dist/ACYVO.app
#   ./scripts/build-app.sh --install  -> also copies it to /Applications
set -euo pipefail
cd "$(dirname "$0")/.."

echo "Building ACYVO (Release) ..."
xcodebuild -project ACYVO.xcodeproj -scheme ACYVO -configuration Release \
  -derivedDataPath build/release -destination 'platform=macOS' build > build-release.log 2>&1 \
  || { tail -30 build-release.log; echo "Build failed, see build-release.log"; exit 1; }

rm -rf dist/ACYVO.app
mkdir -p dist
cp -R build/release/Build/Products/Release/ACYVO.app dist/
echo "Built dist/ACYVO.app"

if [ "${1:-}" = "--install" ]; then
  rm -rf /Applications/ACYVO.app
  cp -R dist/ACYVO.app /Applications/
  echo "Installed /Applications/ACYVO.app"
fi
