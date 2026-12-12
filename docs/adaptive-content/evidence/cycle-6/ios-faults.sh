#!/usr/bin/env bash
# Run serially with the simulator, after CI has produced the editor replay C.
set -euo pipefail
root="$PWD"
dir=$(mktemp -d "$root/_build/a4-ios.XXXXXX")
trap 'rm -rf "$dir"' EXIT
out="$dir/_build/hosts"
lib="$out/iphonesimulator"
mkdir -p "$lib" "$dir/src" "$dir/platforms" "$dir/tmp"
export TMPDIR="$dir/tmp"
cp -R platforms/{ios,shared} "$dir/platforms/"
cp -R src/button_native "$dir/src/"
python3 scripts/journey.py > "$out/journey.h"
python3 scripts/editor-journey.py > "$out/editor_journey.h"
device=$(xcrun simctl list devices booted | sed -n 's/.*(\([0-9A-F-]*\)) (Booted).*/\1/p' | head -1)
test -n "$device"
target="$(uname -m)-apple-ios16.0-simulator"
sdkpath=$(xcrun --sdk iphonesimulator --show-sdk-path)
flags=(-O2 -target "$target" -isysroot "$sdkpath"
    -I "$HOME/.moon/include" -I src/button_native -fwrapv -fno-strict-aliasing -ffp-contract=off -fno-modules)
clang "${flags[@]}" -Wno-unused-value -c "$root/_build/hosts/editor/button_native.c" -o "$lib/app.o"
for unit in runtime backtrace utf env; do
    runtime=("${flags[@]}")
    if [[ $unit == env && ! -e "$sdkpath/usr/include/sys/random.h" ]]; then
        runtime+=(-I platforms/ios/compat)
    fi
    clang "${runtime[@]}" -c "$HOME/.moon/lib/runtime/$unit.c" -o "$lib/$unit.o"
done
for source in src/button_native/stub.c platforms/shared/basis.c platforms/shared/editor.c; do
    clang "${flags[@]}" -std=c11 -Wall -Wextra -Werror -c "$source" -o "$lib/$(basename "$source" .c).o"
done
xcrun libtool -static -o "$lib/libbasis.a" "$lib"/{app,runtime,backtrace,utf,env,stub,basis,editor}.o
cd "$dir"
for trial in early nodraw original; do
    case $trial in
        early) sed 's/ \&\& !p.drawings)/)/' "$root/platforms/ios/Counter.m" > platforms/ios/Counter.m ;;
        nodraw) sed '/CTLineDraw(_paragraph.line, c);/d' "$root/platforms/ios/Counter.m" > platforms/ios/Counter.m ;;
        original) cp "$root/platforms/ios/Counter.m" platforms/ios/ ;;
    esac
    rc=0
    xcodebuild -project platforms/ios/Basis.xcodeproj -scheme Basis -configuration Release \
        -derivedDataPath "$out/DerivedData" "BASIS_REPLAY_FLAGS=-Wl,-u,_basis_editor_fixture" \
        "GCC_PREPROCESSOR_DEFINITIONS=BASIS_ROOT=3 BASIS_EDITOR_REPLAY=1" \
        -destination "platform=iOS Simulator,id=$device" ONLY_ACTIVE_ARCH=YES -parallel-testing-enabled NO \
        -only-testing:BasisTests/EditorTests/testArticleDraws test > "$trial.log" 2>&1 || rc=$?
    echo "$trial exit $rc"
    grep -E 'Test Case .*testArticleDraws|error: .*testArticleDraws|Adaptive A4 clean' "$trial.log"
    case $trial in
        early) test "$rc" = 65 && grep -q 'error: .*testArticleDraws.*old.paragraphCount' "$trial.log" || exit 1 ;;
        nodraw) test "$rc" = 65 && grep -q 'error: .*testArticleDraws.*pixels isEqual:lastPixels' "$trial.log" || exit 1 ;;
        original) test "$rc" = 0 && grep -q 'testArticleDraws.*passed' "$trial.log" || exit 1 ;;
    esac
done
