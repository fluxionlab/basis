#!/usr/bin/env bash
set -euo pipefail
deps="${BASIS_JAVA_DEPS:-$PWD/_build/android-source-check}"
export PATH="$deps/jdk/Contents/Home/bin:$PATH"
out="$PWD/_build/chart-java"
export TMPDIR="$out"
mkdir -p "$out/main" "$out/tests" "$out/headers"
echo 'package lab.fluxion.basis; final class BuildConfig { static final int ROOT=5; }' > "$out/BuildConfig.java"
api="$deps/api35.jar"
tests="$api:$deps/junit.jar:$deps/hamcrest.jar:$deps/annotation.jar:$deps/runner-1.6.2.jar:$deps/core-1.6.1.jar:$deps/monitor-1.7.2.jar:$deps/junit-1.2.1.jar"
python3 scripts/canvas-journey.py "$out/CanvasJourney.java" > "$out/canvas_journey.h"
javac -version
javac -Werror -Xlint:deprecation -h "$out/headers" -cp "$api" -d "$out/main" "$out/BuildConfig.java" platforms/android/app/src/main/java/lab/fluxion/basis/*.java
javac -Werror -Xlint:deprecation -cp "$tests:$out/main" -d "$out/tests" "$out/CanvasJourney.java" platforms/android/app/src/canvasTest/java/lab/fluxion/basis/*.java
java --add-exports java.base/jdk.internal.org.objectweb.asm=ALL-UNNAMED --add-exports java.base/jdk.internal.org.objectweb.asm.tree=ALL-UNNAMED scripts/AndroidTests.java "$out/tests"
clang -std=c11 -Wall -Wextra -Werror -Wswitch-enum -DBASIS_CANVAS=1 -I"$HOME/.moon/include" -Isrc/button_native -Iplatforms/shared -I"$out/headers" -I"$deps/jdk/Contents/Home/include" -I"$deps/jdk/Contents/Home/include/darwin" -c platforms/android/bridge.c -o "$out/jni.o"
python3 scripts/check-jni.py nm "$out/jni.o"
