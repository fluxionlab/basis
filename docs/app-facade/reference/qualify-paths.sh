#!/usr/bin/env bash
# Re-run both pre-repair paths in one isolated, initially empty checkout.
set -euo pipefail
ref="$(cd "$(dirname "$0")" && pwd)"
export PATH="$HOME/.moon/bin:$PATH"
export DELTA_DIR="$PWD/.deps/delta" LAYOUT_DIR="$PWD/.deps/layout" LOCUS_DIR="$PWD/.deps/locus"
temp=$(mktemp -d "$PWD/_build/paths.XXXXXX")
trap 'rm -rf "$temp"' EXIT
git clone --local -q "$PWD" "$temp"
cd "$temp"
git checkout -q --detach be75d50
mkdir -p _build/tmp
export TMPDIR="$PWD/_build/tmp"
bash scripts/ensure-deps.sh
git rev-parse HEAD
if python3 -B "$ref/guides.py" --compile > _build/android.log 2>&1; then
    echo "Accepted missing Java inputs" >&2
    exit 1
fi
grep -E 'linked commands|Compiling |symbol: +class NavigationJourney|errors$|Standalone failed|Guide mismatch' _build/android.log
grep -Fq 'standalone compilation failed' _build/android.log
test "$(grep -c 'symbol: *class NavigationJourney' _build/android.log)" -gt 1
for selector in NavigationTest#overlayGeometry SystemBackTest; do
    grep -E "^Standalone failed .*lab.fluxion.basis.$selector " _build/android.log
done

bash scripts/test-ios.sh --install windowed > _build/ordinary.log
device=$(awk '/^Installing ordinary /{print $NF}' _build/ordinary.log)
python3 -B "$ref/launch.py" windowed "$device" _build/ordinary.log
if python3 -B "$ref/rebuild.py" windowed "$device" > _build/ios.log 2>&1; then
    echo "Accepted missing scheme configuration" >&2
    exit 1
fi
grep -F "Scheme mismatch: windowed expected windowed_roundtrip.c _applyEditors, got ['_apply']" _build/ios.log
git diff --exit-code
