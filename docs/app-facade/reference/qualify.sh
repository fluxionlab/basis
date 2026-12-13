#!/usr/bin/env bash
# Use the successful install and CI logs, then isolate each counterexample.
set -euo pipefail
ref=$(cd "$(dirname "$0")" && pwd)
installation=${1:?absolute --install log}
ci=${2:?absolute CI log}
replay=${3:?absolute path to CI editor directory}
export PATH="$HOME/.moon/bin:$PATH"
export DELTA_DIR="$PWD/.deps/delta" LAYOUT_DIR="$PWD/.deps/layout" LOCUS_DIR="$PWD/.deps/locus"
mkdir -p _build
temp=$(mktemp -d "$PWD/_build/guide-failures.XXXXXX")
trap 'rm -rf "$temp"' EXIT
git clone --local -q "$PWD" "$temp"
cd "$temp"
mkdir -p _build/tmp
export TMPDIR="$PWD/_build/tmp"
bash scripts/ensure-deps.sh
reject() {
    local pattern=$1 status=0
    shift
    "$@" > _build/failure.log 2>&1 || status=$?
    if [[ $status == 0 ]] || ! grep -Fq "$pattern" _build/failure.log; then
        tail -4 _build/failure.log
        exit 1
    fi
    echo "Rejected exit=$status $(grep -F "$pattern" _build/failure.log | tail -1)"
}
reject 'Unknown root' bash scripts/build-button-root.sh invalid
reject 'Unknown root' bash scripts/test-ios.sh --install invalid
reject 'Unknown root' bash scripts/build-android.sh invalid
reject 'Only editor supports' bash scripts/build-button-root.sh counter replay
reject 'Expected --install' bash scripts/test-ios.sh --install editor replay
reject 'Missing generated C' bash scripts/test-ios.sh _build/missing.c 1
reject 'ordinary archive mismatch' python3 scripts/check-button-abi.py "$replay" --archive ordinary
python3 scripts/check-button-abi.py "$replay" --archive replay
reject 'unexpected replay fixture' python3 scripts/check-button-abi.py "$replay"

# Reproduce discovery of only the historical version example.
git show 4d8d9a9:README.mbt.md > README.mbt.md
git show 4d8d9a9:src/moon.pkg > src/moon.pkg
reject 'Missing README version or business example' bash scripts/test-moon.sh --target native ./src ./src/app ./src/button_native
git restore README.mbt.md src/moon.pkg
sed 's/(@app.pairs, "10", "12")/(@app.pairs, "10", "11")/' README.mbt.md > _build/wrong
cp _build/wrong README.mbt.md
reject 'readme: press and close three business roots") failed' moon test --target native ./src -v
git restore README.mbt.md
sed 's|(src/app/pkg.generated.mbti)|(src/app/absent.mbti)|' README.mbt.md > _build/wrong
cp _build/wrong README.mbt.md
reject 'dead link' python3 -B "$ref/guides.py"
git restore README.mbt.md
for change in 's/--install editor/--install replay/' 's/--install editor/--install editor replay/'; do
    sed "$change" docs/keyed-editor/run.md > _build/wrong
    cp _build/wrong docs/keyed-editor/run.md
    reject 'Guide mismatch: bash scripts/test-ios.sh --install' python3 -B "$ref/guides.py"
    git restore docs/keyed-editor/run.md
done
sed 's/--install article/--install canvas/' docs/adaptive-content/run.md > _build/wrong
cp _build/wrong docs/adaptive-content/run.md
reject 'misrouted iOS guide' python3 -B "$ref/guides.py"
git restore docs/adaptive-content/run.md
sed 's/Gradle 8.9/Gradle 8.8/' docs/native-button-app/run.md > _build/wrong
cp _build/wrong docs/native-button-app/run.md
reject 'Gradle 8.8 vs 8.9' python3 -B "$ref/guides.py"
git restore docs/native-button-app/run.md
git show 4d8d9a9:docs/keyed-editor/run.md > docs/keyed-editor/run.md
reject 'XCTest 8/8 vs' python3 -B "$ref/reports.py" "$installation" "$ci"
git restore docs/keyed-editor/run.md
sed '/^Installing ordinary pairs /d' "$installation" > _build/missing.log
reject 'ordinary install pairs' python3 -B "$ref/reports.py" "$PWD/_build/missing.log" "$ci"
sed '/^Scheme Basis windowed iphoneos /s/_applyEditors /_apply /' "$installation" > _build/wrong.log
reject 'scheme rebuild windowed' python3 -B "$ref/reports.py" "$PWD/_build/wrong.log" "$ci"
# A correct scheme launch must never mask a stale script launch or cleanup.
for fault in 's/^[[:alnum:].-]*: [0-9]*$/wrong.application: 1/' \
             '/^Verified script /s/ [0-9]*$/ 0/' \
             '/^Stopped script /d' '/^Stopped scheme /d'; do
    sed "$fault" "$installation" > _build/wrong.log
    reject 'launch identity' python3 -B "$ref/reports.py" "$PWD/_build/wrong.log" "$ci"
done
navigation=docs/interactive-navigation/run.md
sed '/^bash scripts\/prepare-journeys.sh/d' "$navigation" > _build/wrong
cp _build/wrong "$navigation"
reject 'missing test inputs' python3 -B "$ref/guides.py"
git restore "$navigation"
sed 's/NavigationTest#overlayGeometry/NavigationTest#navigation/' "$navigation" > _build/wrong
cp _build/wrong "$navigation"
reject 'test reference' python3 -B "$ref/guides.py"
git restore "$navigation"
sed 's/NavigationTest#overlayGeometry/EditorTest#oneTimeCode/' "$navigation" > _build/wrong
cp _build/wrong "$navigation"
reject 'unknown Android filter' python3 -B "$ref/guides.py"
git restore "$navigation"
python3 -B "$ref/guides.py" | tail -1
python3 -B "$ref/reports.py" "$installation" "$ci" | tail -1
git diff --exit-code
