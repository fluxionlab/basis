#!/usr/bin/env bash
# macOS desktop JVM, after G built the ordinary canvas archive. Recompile the
# current Java peers with the API 35 and Credentials dependencies used by G.
set -euo pipefail
export BASIS_JAVA_DEPS="${BASIS_JAVA_DEPS:-$PWD/_build/android-source-check}"
old=docs/embedded-canvas/evidence
out="$PWD/_build/chart-java"
mkdir -p "$out" _build/tmp
export TMPDIR="$out"
bash scripts/check-button-java.sh canvas
libs=$(bash scripts/credential-classpath.sh)
sed 's|^api=".*"|api="$deps/api35.jar:$CANVAS_LIBS"|' "$old/cycle-3/compile-android.sh" > "$out/compile.sh"
CANVAS_LIBS="$libs" bash "$out/compile.sh"
for test in cycle-7/jni cycle-9/jni cycle-7/negative-jni; do
    bash "$old/$test.sh"
    echo "$test exit=0"
done
