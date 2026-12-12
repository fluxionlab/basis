#!/usr/bin/env bash
# Build an installable sample and optionally run the device gates.
set -euo pipefail
cd "$(dirname "$0")/.."
sample=${1:?expected counter or pairs}
mode=${2:-build}
case "$sample" in counter|pairs) ;; *) exit 1 ;; esac
case "$mode" in build|test) ;; *) exit 1 ;; esac
sdk=${ANDROID_HOME:?Android SDK required}
ndk="$sdk/ndk/27.2.12479018"
hosts="$PWD/_build/hosts"
dir="$hosts/$sample"
export TMPDIR="$hosts/tmp" GRADLE_USER_HOME="$hosts/gradle"
mkdir -p "$TMPDIR" "$hosts/androidTest" "$dir/jni"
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
python3 scripts/journey.py "$hosts/androidTest/Journey.java" > "$hosts/journey.h"
gradle_args=(-p platforms/android --project-cache-dir "$hosts/project-cache" --no-daemon --console=plain "-Psample=$sample")
# Never admit APKs or test reports from an earlier invocation.
tasks=(:app:clean :app:assembleDebug)
if [[ $mode == test ]]; then
    adb="$sdk/platform-tools/adb"
    [[ $("$adb" get-state) == device ]]
    "$adb" shell getprop ro.product.cpu.abi | grep -E '^(arm64-v8a|x86_64)$'
    # Restrict logcat to this invocation without clearing other applications' logs.
    stamp=$("$adb" shell date +%s | tr -d '\r')
    tasks+=(:app:testDebugUnitTest :app:connectedDebugAndroidTest)
fi
gradle "${gradle_args[@]}" --no-build-cache --rerun-tasks "${tasks[@]}"
output="$dir/android"
apk="$output/outputs/apk/debug/app-debug.apk"
[[ -s $apk ]] || { echo "Missing APK: $apk" >&2; exit 1; }
nm_tools=("$ndk"/toolchains/llvm/prebuilt/*/bin/llvm-nm)
for abi in x86_64 arm64-v8a; do
    so="$dir/libbasis-$abi.so"
    unzip -p "$apk" "lib/$abi/libbasis.so" > "$so"
    test -s "$so"
    arch="x86-64"
    if [[ $abi == arm64-v8a ]]; then arch="ARM aarch64"; fi
    file "$so" | grep -F "$arch"
    python3 scripts/check-jni.py "${nm_tools[0]}" -D "$so"
    "${nm_tools[0]}" -D -g "$so" | awk '$2=="T" && $3=="moonbit_init" { n++ } END { exit n!=1 }'
done
echo "Android sample: $apk"
if [[ $mode == test ]]; then
    python3 scripts/check-android-results.py test "$output/test-results/testDebugUnitTest"
    python3 scripts/check-android-results.py androidTest "$output/outputs/androidTest-results/connected"
    "$adb" logcat -d -v raw -T "${stamp}.000" -s Basis:I | tee "$dir/android.txt"
fi
