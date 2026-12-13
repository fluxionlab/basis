#!/usr/bin/env bash
set -euo pipefail
cd "$(dirname "$0")/.."
export PATH="$HOME/.moon/bin:$PATH"
hosts="$PWD/_build/hosts"
mkdir -p "$hosts/tmp"
export TMPDIR="$hosts/tmp"
mkdir -p "$hosts/androidTest"
python3 scripts/passkey-journey.py "$hosts/androidTest/PasskeyJourney.java" > "$hosts/passkey_journey.h"
python3 scripts/journey.py "$hosts/androidTest/Journey.java" > "$hosts/journey.h"
case ${BASIS_ANDROID:-} in
    required) echo "Android device tests required" ;;
    "") echo "Android device tests not run. Set BASIS_ANDROID=required with SDK, Gradle, JDK and device." ;;
    *) echo "Unknown BASIS_ANDROID option" >&2; exit 1 ;;
esac
if [[ ${BASIS_IOS:-} == required && $(uname -s) != Darwin ]]; then
    echo "Required iOS job needs macOS" >&2
    exit 1
fi
common=(-std=c11 -I"$HOME/.moon/include" -Isrc/button_native -Iplatforms/shared -I"$hosts"
        -fwrapv -fno-strict-aliasing -ffp-contract=off)
strict=(-Wall -Wextra -Werror -Wswitch-enum)
clang "${common[@]}" "${strict[@]}" -fsyntax-only src/button_native/stub.c
python3 scripts/check-jni.py > "$hosts/lab_fluxion_basis_Native.h"
clang "${common[@]}" "${strict[@]}" -Iplatforms/android/check -c platforms/android/bridge.c -o "$hosts/jni.o"
python3 scripts/check-jni.py nm "$hosts/jni.o"
# Check Java declarations against the C bridge before compiling app callers.
# A bad JNI signature may also be a type error at a Java call site.
if [[ ${BASIS_ANDROID:-} == required || -n ${BASIS_JAVA_DEPS:-} || -s _build/android-source-check/api35.jar ]]; then
    bash scripts/check-android-owners.sh
    if [[ ${BASIS_ANDROID:-} != required ]]; then bash scripts/check-editor-java.sh; fi
else
    echo "Android ownership check needs JDK 17 and API 35. Required on the Android job."
fi
for name in editor article windowed counter pairs canvas; do
    root=1
    if [[ $name == pairs ]]; then root=2; fi
    if [[ $name == windowed || $name == editor || $name == article ]]; then root=3; fi
    if [[ $name == editor ]]; then
        bash scripts/build-button-root.sh "$name" replay
    else
        bash scripts/build-button-root.sh "$name"
    fi
    out="$hosts/$name"
    clang "${common[@]}" -Wno-unused-value -include src/button_native/abi.h -include platforms/shared/editor_replay.h \
        -c "$out/button_native.c" -o "$out/generated.o"
    test_unit=roundtrip
    if [[ $name == windowed ]]; then test_unit=windowed_roundtrip; fi
    if [[ $name == article ]]; then
        test_unit=article_roundtrip
        python3 scripts/navigation-journey.py "$hosts/androidTest/NavigationJourney.java" > "$hosts/navigation_journey.h"
    fi
    if [[ $name == editor ]]; then
        test_unit=editor_roundtrip
        python3 scripts/editor-journey.py "$hosts/androidTest/EditorJourney.java" > "$hosts/editor_journey.h"
        for replay in 0 1; do
            clang "${common[@]}" "${strict[@]}" -DBASIS_EDITOR=1 -DBASIS_EDITOR_REPLAY="$replay" \
                -Iplatforms/android/check -c platforms/android/bridge.c -o "$out/jni-$replay.o"
            python3 scripts/check-jni.py nm "$out/jni-$replay.o"
        done
    fi
    if [[ $name == canvas ]]; then
        root=5
        test_unit=canvas_roundtrip
        clang "${common[@]}" "${strict[@]}" -DBASIS_CANVAS=1 -Iplatforms/android/check \
            -c platforms/android/bridge.c -o "$out/jni.o"
        python3 scripts/check-jni.py nm "$out/jni.o"
        python3 scripts/canvas-journey.py > "$hosts/canvas_journey.h"
    fi
    for unit in basis editor canvas "$test_unit"; do
        object=$unit
        if [[ $unit == "$test_unit" ]]; then object=roundtrip; fi
        clang "${common[@]}" "${strict[@]}" -DBASIS_ROOT="$root" \
            -c "platforms/shared/$unit.c" -o "$out/$object.o"
    done
    if [[ $name == editor ]]; then
        python3 scripts/check-button-abi.py "$out" --editor-replay
    else
        python3 scripts/check-button-abi.py "$out"
    fi
    clang "${common[@]}" "${strict[@]}" "$out"/{basis.o,editor.o,canvas.o,roundtrip.o,button_native.a} -lm -o "$out/roundtrip"
    "$out/roundtrip" | tee "$out/roundtrip.txt"
    if [[ $name == canvas ]]; then
        moon test --target native ./src/app/canvas_wbtest.mbt -v > "$out/memory.txt"
        python3 scripts/check-canvas.py c11 "$out/roundtrip.txt" "$out/memory.txt"
        "$out/roundtrip" --bounds | tee "$out/bounds.txt"
        python3 scripts/check-canvas.py bounds "$out/bounds.txt"
        if [[ $(uname -s) == Darwin ]]; then
            bash scripts/test-ios.sh "$out/button_native.c" canvas | tee "$out/ios.txt"
            python3 scripts/check-canvas.py ios "$out/ios.txt" "$out/roundtrip.txt"
        fi
        if [[ ${BASIS_ANDROID:-} == required ]]; then
            bash scripts/build-android.sh canvas test | tee "$out/android-run.txt"
            python3 scripts/check-canvas.py android "$out/android-run.txt" "$out/roundtrip.txt"
        fi
        continue
    fi
    if [[ $name == editor ]]; then
        python3 scripts/check-editor-coverage.py "$out/roundtrip.txt"
        python3 scripts/check-adaptive.py c11 "$out/roundtrip.txt"
        if [[ $(uname -s) == Darwin ]]; then
            bash scripts/test-ios.sh "$out/button_native.c" 3 | tee "$out/ios.txt"
            python3 scripts/passkey-journey.py check "$out/ios.txt"
            python3 scripts/check-code-entry.py ios "$out/ios.txt"
            python3 scripts/check-editor-handover.py "$out/ios.txt"
            python3 scripts/check-editor-platform.py "$out/roundtrip.txt" "$out/ios.txt"
            python3 scripts/check-editor-coverage.py --ios "$out/ios.txt"
            python3 scripts/check-adaptive.py ios "$out/ios.txt"
        fi
        if [[ ${BASIS_ANDROID:-} == required ]]; then
            bash scripts/build-android.sh editor test
            python3 scripts/passkey-journey.py check "$out/android.txt"
            python3 scripts/check-code-entry.py android "$out/android.txt"
            python3 scripts/check-editor-handover.py "$out/android.txt"
            python3 scripts/check-editor-platform.py --android "$out/roundtrip.txt" "$out/android.txt"
            python3 scripts/check-editor-coverage.py --android "$out/android.txt"
            python3 scripts/check-adaptive.py android "$out/android.txt"
        fi
        continue
    fi
    if [[ $name == article ]]; then
        python3 scripts/check-navigation.py c11 "$out/roundtrip.txt"
        if [[ $(uname -s) == Darwin ]]; then
            bash scripts/test-ios.sh "$out/button_native.c" article | tee "$out/ios.txt"
            python3 scripts/check-navigation.py ios "$out/ios.txt"
        fi
        if [[ ${BASIS_ANDROID:-} == required ]]; then
            bash scripts/build-android.sh article test
            python3 scripts/check-navigation.py android "$out/android.txt"
        fi
        continue
    fi
    if [[ $name == windowed ]]; then
        grep -qx 'Standalone windowed rows=10000 first=1,9998,1 peak=4 edits=1 clean=1' "$out/roundtrip.txt"
        if [[ $(uname -s) == Darwin ]]; then
            bash scripts/test-ios.sh "$out/button_native.c" windowed
        fi
        if [[ ${BASIS_ANDROID:-} == required ]]; then
            bash scripts/build-android.sh windowed
        fi
        continue
    fi
    grep -q "^C11 root=$root .* clean=1$" "$out/roundtrip.txt"
    python3 scripts/check-frame-coverage.py "$out/roundtrip.txt" "$root"
    if [[ $(uname -s) == Darwin ]]; then
        bash scripts/test-ios.sh "$out/button_native.c" "$root" | tee "$out/ios.txt"
        python3 scripts/check-platform-replay.py "$out/roundtrip.txt" "$out/ios.txt" "$root"
    fi
    if [[ ${BASIS_ANDROID:-} == required ]]; then
        bash scripts/build-android.sh "$name" test
        python3 scripts/check-platform-replay.py "$out/roundtrip.txt" "$out/android.txt" "$root"
    fi
done
