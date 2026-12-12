#!/usr/bin/env bash
# Run serially with the simulator, after CI has produced the editor replay C.
set -euo pipefail
root="$PWD"
dir=$(mktemp -d "$root/_build/a5-ios.XXXXXX")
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
for trial in wrongPixels duplicate wrongThread original; do
    case $trial in
        wrongPixels) sed 's/_illustration.image = pixels;/_illustration.image = pixels; _illustration.layer.contents = nil;/' "$root/platforms/ios/Counter.m" > platforms/ios/Counter.m ;;
        duplicate) sed 's/if (shown) \[elements addObject:_illustration\];/if (shown) { [elements addObject:_illustration]; [elements addObject:_illustration]; }/' "$root/platforms/ios/Counter.m" > platforms/ios/Counter.m ;;
        wrongThread) sed 's/dispatch_get_global_queue(QOS_CLASS_USER_INITIATED, 0)/dispatch_get_main_queue()/' "$root/platforms/ios/Counter.m" > platforms/ios/Counter.m ;;
        original) cp "$root/platforms/ios/Counter.m" platforms/ios/ ;;
    esac
    rc=0
    xcodebuild -project platforms/ios/Basis.xcodeproj -scheme Basis -configuration Release \
        -derivedDataPath "$out/DerivedData" "BASIS_REPLAY_FLAGS=-Wl,-u,_basis_editor_fixture" \
        "GCC_PREPROCESSOR_DEFINITIONS=BASIS_ROOT=3 BASIS_EDITOR_REPLAY=1" \
        -destination "platform=iOS Simulator,id=$device" ONLY_ACTIVE_ARCH=YES -parallel-testing-enabled NO \
        -only-testing:BasisTests/EditorTests/testArticlePictures test > "$trial.log" 2>&1 || rc=$?
    echo "$trial exit $rc"
    grep -E 'Test Case .*testArticlePictures|error: .*testArticlePictures|Adaptive A5 clean' "$trial.log"
    case $trial in
        wrongPixels) test "$rc" = 65 && grep -q 'error: .*testArticlePictures.*rgba' "$trial.log" || exit 1 ;;
        duplicate) test "$rc" = 65 && grep -q 'error: .*testArticlePictures.*accessibilityElements' "$trial.log" || exit 1 ;;
        wrongThread|original)
            test "$rc" = 0 && grep -q 'testArticlePictures.*passed' "$trial.log" || exit 1
            # Replace the entire A5 group with this new XCTest run.
            grep -v '^Adaptive A5 ' "$root/_build/hosts/editor/ios.txt" > "$trial.txt"
            sed -n 's/^.*Adaptive A5 /Adaptive A5 /p' "$trial.log" >> "$trial.txt"
            status=0
            (cd "$root" && python3 scripts/check-adaptive.py ios "$dir/$trial.txt") > "$trial.result" 2>&1 || status=$?
            echo "K3 classifier exit $status"
            grep 'K3 A5' "$trial.result"
            if [[ $trial == wrongThread ]]; then
                test "$status" = 1 && grep -q 'wrong A5 exit.*worker=0 ui=4' "$trial.result" || exit 1
            else
                test "$status" = 0 && grep -q 'K3 A5 ios passed=17' "$trial.result" || exit 1
            fi ;;
    esac
done
