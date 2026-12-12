#!/usr/bin/env bash
# Android CI uses the SDK. The same check also runs with the local API 35 classpath.
set -euo pipefail
cd "$(dirname "$0")/.."
if [[ ${BASIS_ANDROID:-} == required ]]; then
    api="${ANDROID_HOME:?Android SDK required}/platforms/android-35/android.jar"
else
    deps="${BASIS_JAVA_DEPS:-$PWD/_build/android-source-check}"
    export PATH="$deps/jdk/Contents/Home/bin:$PATH"
    api="$deps/api35.jar"
fi
javac -version 2>&1 | grep -E '^javac 17[.]'
mkdir -p _build
out=$(mktemp -d "$PWD/_build/android-owners.XXXXXX")
trap 'rm -rf -- "$out"' EXIT
export TMPDIR="$out"
find platforms/android/app/src/main/java -name '*.java' > "$out/sources"
for root in 3 4; do
    echo "package lab.fluxion.basis; final class BuildConfig { static final int ROOT=$root; }" > "$out/BuildConfig.java"
    javac -Werror -Xlint:deprecation -cp "$api" -d "$out/classes-$root" "$out/BuildConfig.java" @"$out/sources"
    java --add-exports java.base/jdk.internal.org.objectweb.asm=ALL-UNNAMED \
         --add-exports java.base/jdk.internal.org.objectweb.asm.tree=ALL-UNNAMED \
         scripts/AndroidOwners.java "$out/classes-$root"
done
