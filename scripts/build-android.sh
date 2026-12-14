#!/usr/bin/env bash
# Build an installable sample and optionally run the device gates.
set -euo pipefail
cd "$(dirname "$0")/.."
sample=${1:?expected counter, pairs, editor, windowed, article or canvas}
mode=${2:-build}
case "$sample" in counter|pairs|editor|windowed|article|canvas) ;; *) echo "Unknown root: $sample" >&2; exit 1 ;; esac
case "$mode" in build|test) ;; *) echo "Unknown Android mode: $mode" >&2; exit 1 ;; esac
[[ $# -le 2 ]] || { echo "Expected SAMPLE [build|test]" >&2; exit 1; }
if [[ $sample == windowed && $mode == test ]]; then
    echo "Use editor test for the shared window replay suite" >&2
    exit 1
fi
sdk=${ANDROID_HOME:?Android SDK required}
ndk="$sdk/ndk/27.2.12479018"
hosts="$PWD/_build/hosts"
dir="$hosts/$sample"
export TMPDIR="$hosts/tmp" GRADLE_USER_HOME="${GRADLE_USER_HOME:-$hosts/gradle}"
mkdir -p "$TMPDIR" "$dir/jni"
for tool in "$sdk/build-tools/35.0.0/aapt2" "$sdk/cmake/3.22.1/bin/cmake" \
            "$sdk/platforms/android-35/android.jar" "$ndk/source.properties"; do
    [[ -s "$tool" ]] || { echo "Missing Android tool: $tool" >&2; exit 1; }
done
javac -version 2>&1 | grep -E '^javac 17[.]'
gradle --version | grep -E '^Gradle 8\.9$'
if [[ $mode == build ]]; then
    bash scripts/ensure-deps.sh
    bash scripts/build-button-root.sh "$sample"
fi
javac -h "$dir/jni" -d "$dir/jni" platforms/android/app/src/main/java/lab/fluxion/basis/Native.java
if [[ $mode == test ]]; then
    bash scripts/prepare-journeys.sh
fi
suite=androidTest
if [[ $sample == canvas ]]; then suite=canvasTest; fi
if [[ $sample == editor ]]; then suite=editorTest; fi
if [[ $sample == article ]]; then suite=articleTest; fi
gradle_args=(-p platforms/android --project-cache-dir "$hosts/project-cache" --no-daemon --console=plain "-Psample=$sample")
# Never admit APKs or test reports from an earlier invocation.
tasks=(:app:clean :app:assembleDebug)
if [[ $mode == test ]]; then
    adb="$sdk/platform-tools/adb"
    [[ $("$adb" get-state) == device ]]
    "$adb" shell getprop ro.product.cpu.abi | grep -E '^(arm64-v8a|x86_64)$'
    # Stream the full replay while it runs. Waiting for Gradle to return
    # can lose the first traces to the device's bounded logcat buffer.
    stamp=$("$adb" shell date +%s | tr -d '\r')
    "$adb" logcat -v raw -T "${stamp}.000" -s Basis:I > "$dir/android.txt" &
    logger=$!
    stop_logger() {
        kill "$logger" 2>/dev/null || true
        wait "$logger" 2>/dev/null || true
    }
    trap stop_logger EXIT
    if [[ $sample == editor ]]; then gradle_args+=(-Preplay=true); fi
    tasks+=(:app:testDebugUnitTest :app:connectedDebugAndroidTest)
fi
output="$dir/android"
gradle_status=0
gradle "${gradle_args[@]}" --no-build-cache --rerun-tasks "${tasks[@]}" || gradle_status=$?
if [[ $gradle_status -ne 0 ]]; then
    python3 - "$output" <<'PY' || true
import glob, sys, xml.etree.ElementTree as ET
base = sys.argv[1]
for pattern in (base + "/outputs/androidTest-results/connected/**/*.xml",
                base + "/test-results/testDebugUnitTest/**/*.xml"):
    for path in sorted(glob.glob(pattern, recursive=True)):
        root = ET.parse(path).getroot()
        for tc in root.iter("testcase"):
            cls = tc.attrib.get("classname", "")
            name = tc.attrib.get("name", "")
            for fail in tc.findall("failure"):
                sys.stderr.write(f"=== FAILURE {cls}.{name} ===\n{fail.text or ''}\n")
PY
    exit "$gradle_status"
fi
apk="$output/outputs/apk/debug/app-debug.apk"
[[ -s $apk ]] || { echo "Missing APK: $apk" >&2; exit 1; }
if [[ $sample == article ]]; then
    unzip -p "$apk" assets/Article.png | cmp - platforms/shared/assets/Article.png
fi
nm_tools=("$ndk"/toolchains/llvm/prebuilt/*/bin/llvm-nm)
for abi in x86_64 arm64-v8a; do
    so="$dir/libbasis-$abi.so"
    unzip -p "$apk" "lib/$abi/libbasis.so" > "$so"
    test -s "$so"
    arch="x86-64"
    if [[ $abi == arm64-v8a ]]; then arch="ARM aarch64"; fi
    file "$so" | grep -F "$arch"
    python3 scripts/check-jni.py "${nm_tools[0]}" -D "$so"
    if [[ $sample == canvas ]]; then
        "${nm_tools[0]}" -D -g "$so" | awk '$2=="T" && $3=="basis_canvas_input" { n++ } END { exit n!=1 }'
    fi
    expected=0
    if [[ $sample == editor && $mode == test ]]; then expected=1; fi
    "${nm_tools[0]}" -D -g "$so" | awk -v count="$expected" \
        '$2=="T" && $3=="basis_editor_fixture" { n++ } END { exit n+0 != count }'
    "${nm_tools[0]}" -D -g "$so" | awk '$2=="T" && $3=="moonbit_init" { n++ } END { exit n!=1 }'
done
echo "Android sample: $apk"
if [[ $mode == test ]]; then
    classes="$output/intermediates/javac"
    python3 scripts/check-android-results.py test "$output/test-results/testDebugUnitTest" "$classes/debugUnitTest"
    python3 scripts/check-android-results.py "$suite" "$output/outputs/androidTest-results/connected" "$classes/debugAndroidTest"
    kill -0 "$logger"
    stop_logger
    trap - EXIT
    cat "$dir/android.txt"
fi
