#!/usr/bin/env bash
# Run from a prepared checkout. Keep the original counter installed while
# changing just the application target's identifier in an isolated clone.
set -euo pipefail
ref=$(cd "$(dirname "$0")" && pwd)
export DELTA_DIR="$PWD/.deps/delta" LAYOUT_DIR="$PWD/.deps/layout" LOCUS_DIR="$PWD/.deps/locus"
mkdir -p _build
out="$PWD/_build/identity${1:-}"
case ${1:-} in ''|'-negative') ;; *) echo 'Expected [-negative]' >&2; exit 1 ;; esac
mkdir "$out"
git clone --local -q "$PWD" "$out/checkout"
cd "$out/checkout"
if [[ -n ${1:-} ]]; then git checkout --quiet --detach fd3a8dd; fi
git rev-parse HEAD
mkdir -p _build/tmp
export TMPDIR="$PWD/_build/tmp"
bash scripts/ensure-deps.sh
bash scripts/test-ios.sh --install counter > "$out/initial.log"
device=$(awk '/^Installing ordinary /{print $NF}' "$out/initial.log")
python3 -B "$ref/launch.py" counter "$device" "$out/initial.log"
cp _build/counter-script.png "$out/initial.png"
app=_build/hosts/DerivedData/Build/Products/Release-iphonesimulator/Basis.app
original=$(plutil -extract CFBundleIdentifier raw "$app/Info.plist")
alternate="invalid.example.q09-$(uuidgen | tr A-Z a-z)"
if xcrun simctl get_app_container "$device" "$alternate" app >/dev/null 2>&1; then
    echo 'Expected unused simulator identifier' >&2
    exit 1
fi
echo "Initial=$original alternate=$alternate"
cleanup() {
    if xcrun simctl get_app_container "$device" "$alternate" app >/dev/null 2>&1; then
        xcrun simctl uninstall "$device" "$alternate"
    fi
    if xcrun simctl get_app_container "$device" "$alternate" app >/dev/null 2>&1; then
        echo 'Alternate installation not cleaned' >&2
        exit 1
    fi
    xcrun simctl get_app_container "$device" "$original" app >/dev/null
    echo "Removed $alternate retained $original"
    rm -rf "$out/checkout"
}
trap cleanup EXIT
python3 - "$original" "$alternate" <<'PY'
from pathlib import Path
import sys
old, new = sys.argv[1:]
path = Path('platforms/ios/Basis.xcodeproj/project.pbxproj')
text = path.read_text()
setting = 'PRODUCT_BUNDLE_IDENTIFIER = ' + old + ';'
if text.count(setting) != 1:
    sys.exit('Expected one application setting')
path.write_text(text.replace(setting, 'PRODUCT_BUNDLE_IDENTIFIER = ' + new + ';'))
PY
python3 -B "$ref/rebuild.py" counter "$device" | tee "$out/first.log"
grep -Fq "Verified scheme counter $device $alternate " "$out/first.log"
cp _build/counter.png "$out/first.png"
bash scripts/test-ios.sh --install windowed > "$out/switch.log"
[[ "$(plutil -extract CFBundleIdentifier raw "$app/Info.plist")" == "$alternate" ]]
if [[ -n ${1:-} ]]; then
    code=0
    python3 -B "$ref/launch.py" windowed "$device" "$out/switch.log" > "$out/rejection.log" 2>&1 || code=$?
    [[ $code == 1 ]]
    grep -Fx "Launch mismatch: script windowed installed=$alternate launched=$original" "$out/rejection.log"
    xcrun simctl terminate "$device" "$original"
else
    python3 -B "$ref/launch.py" windowed "$device" "$out/switch.log"
    cp _build/windowed-script.png "$out/switched.png"
    # Re-run the ordinary script as a first install too. Only the temporary
    # identifier is removed. The original app stays installed throughout.
    xcrun simctl uninstall "$device" "$alternate"
    if xcrun simctl get_app_container "$device" "$alternate" app >/dev/null 2>&1; then
        echo 'Expected first install without previous application' >&2
        exit 1
    fi
    echo "First ordinary install without existing $alternate"
    bash "$ref/install.sh" > "$out/install.log" 2>&1
    awk -v expected="$alternate" '/^Verified / {if ($5 != expected) exit 1; n++} END {if (!n) exit 1}' "$out/install.log"
    cp _build/*.png "$out/"
fi
