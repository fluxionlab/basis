#!/usr/bin/env bash
set -euo pipefail
dir="$PWD/_build/android-source-check"
jdk="$dir/jdk/Contents/Home"
e=docs/windowed-list/evidence/cycle-12
src=platforms/android/app/src
out=_build/hosts/editor
work="$PWD/_build/android-window"
export TMPDIR="$work"
mkdir -p "$work/classes"
cp="$work/classes:$dir/api35.jar:$dir/junit.jar:$dir/hamcrest.jar:$dir/junit-1.2.1.jar:$dir/runner-1.6.2.jar:$dir/core-1.6.1.jar:$dir/annotation.jar"
opts=(-XX:-UsePerfData "-Duser.home=$work" "-Djava.io.tmpdir=$work")
javac=("$jdk/bin/javac" -J-XX:-UsePerfData "-J-Duser.home=$work" "-J-Djava.io.tmpdir=$work" -cp "$cp" -d "$work/classes" -Werror)
"${javac[@]}" -version
bash scripts/build-button-root.sh editor replay
python3 scripts/editor-journey.py "$work/EditorJourney.java" > "$work/editor_journey.h"
python3 scripts/journey.py "$work/Journey.java" > "$work/journey.h"
echo 'package lab.fluxion.basis; final class BuildConfig { static final int ROOT=3; }' > "$work/BuildConfig.java"
"${javac[@]}" -h "$work" "$work/BuildConfig.java" "$src"/main/java/lab/fluxion/basis/*.java
echo "Compiled production Java and generated JNI declarations"
"${javac[@]}" "$src"/{androidTest,test,editorTest}/java/lab/fluxion/basis/*.java "$work"/{EditorJourney,Journey}.java "$e/WindowJNI.java" docs/keyed-editor/evidence/cycle-9/Portable.java
echo "Compiled both instrumentation suites and unit tests against API 35 stubs"
"$jdk/bin/java" "${opts[@]}" -cp "$cp" org.junit.runner.JUnitCore lab.fluxion.basis.BoundsTest
clang -std=c11 -Wall -Wextra -Werror -Wswitch-enum -I"$HOME/.moon/include" -Isrc/button_native -Iplatforms/shared \
    -I"$jdk/include" -I"$jdk/include/darwin" -I"$work" -DBASIS_EDITOR=1 -DBASIS_EDITOR_REPLAY=1 \
    -dynamiclib "${BRIDGE:-platforms/android/bridge.c}" platforms/shared/{basis,editor}.c "$out/button_native.a" -o "$work/libbasis.dylib"
python3 scripts/check-jni.py nm "$work/libbasis.dylib"
for probe in Portable WindowJNI; do
    "$jdk/bin/java" "${opts[@]}" -cp "$work/classes" -ea -Xcheck:jni -Djava.library.path="$work" lab.fluxion.basis."$probe"
done
