#!/usr/bin/env bash
# Compare the default Q-03 editor on the same simulator, without test exports.
set -euo pipefail
export PATH="$HOME/.moon/bin:$PATH"
mkdir -p _build
scratch=$(mktemp -d "$PWD/_build/windowed-baseline.XXXXXX")
git archive d7507e97ef91d38c47397748b1db8f6dbe3edae3 | tar -x -C "$scratch"
ln -s "$PWD/.deps" "$scratch/.deps"
# Use the same build-only driver for BASIS_ROOT=3. No product file is replaced.
cp scripts/test-ios.sh "$scratch/scripts/test-ios.sh"
cd "$scratch"
bash scripts/build-button-root.sh editor
bash scripts/test-ios.sh "$PWD/_build/hosts/editor/button_native.c" windowed | tee build.log
device=$(awk '/^Standalone windowed build/ {print $NF}' build.log)
app="$PWD/_build/hosts/DerivedData/Build/Products/Release-iphonesimulator/Basis.app"
xcrun simctl install "$device" "$app"
xcrun simctl launch --terminate-running-process "$device" lab.fluxion.basis
sleep 3
xcrun simctl io "$device" screenshot "$scratch/q03.png"
xcrun simctl terminate "$device" lab.fluxion.basis
