#!/bin/bash
# Builds SlidePad.app into ./build.
# It signs the app with your Apple Development certificate when you have one. That way macOS keeps the
# Accessibility permission when you rebuild; with an ad-hoc signature every build counts as a new app.
set -euo pipefail
cd "$(dirname "$0")"

xcodebuild -project SlidePad.xcodeproj -scheme SlidePad -configuration Release \
  -derivedDataPath build/DerivedData CODE_SIGNING_ALLOWED=NO -quiet build

rm -rf build/SlidePad.app
cp -R build/DerivedData/Build/Products/Release/SlidePad.app build/

identity=$(security find-identity -v -p codesigning | awk '/"Apple Development/ { print $2; exit }')
codesign --force --sign "${identity:--}" build/SlidePad.app
if [ -n "$identity" ]; then
  echo "Built build/SlidePad.app, signed with your Apple Development certificate."
else
  echo "Built build/SlidePad.app with an ad-hoc signature."
fi
