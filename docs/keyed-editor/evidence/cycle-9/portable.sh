#!/usr/bin/env bash
set -eu -o pipefail
dir="$PWD/_build/android-source-check"
jdk="$dir/jdk/Contents/Home"
e=docs/keyed-editor/evidence/cycle-9
src=platforms/android/app/src
out=_build/hosts/editor
export TMPDIR="$dir"
mkdir -p "$dir/classes"
cp="$dir/classes:$dir/api35.jar:$dir/junit.jar:$dir/hamcrest.jar:$dir/junit-1.2.1.jar:$dir/runner-1.6.2.jar:$dir/core-1.6.1.jar:$dir/annotation.jar"
opts=(-XX:-UsePerfData "-Duser.home=$dir" "-Djava.io.tmpdir=$dir")
javac=("$jdk/bin/javac" -J-XX:-UsePerfData "-J-Duser.home=$dir" "-J-Djava.io.tmpdir=$dir" -cp "$cp" -d "$dir/classes" -Werror)
"${javac[@]}" -version
# The regular Android build generates BuildConfig from -Psample.
echo 'package lab.fluxion.basis; final class BuildConfig { static final int ROOT=1; }' > "$dir/BuildConfig.java"
"${javac[@]}" -h "$dir" "$dir/BuildConfig.java" "$src"/main/java/lab/fluxion/basis/*.java
echo "Compiled production Java and generated JNI declarations"
"${javac[@]}" "$src"/{androidTest,test,editorTest}/java/lab/fluxion/basis/*.java _build/hosts/androidTest/*.java "$e/Portable.java"
echo "Compiled both instrumentation suites and unit tests against API 35 stubs"
"$jdk/bin/java" "${opts[@]}" -cp "$cp" org.junit.runner.JUnitCore lab.fluxion.basis.BoundsTest
clang -std=c11 -Wall -Wextra -Werror -Wswitch-enum -I"$HOME/.moon/include" -Isrc/button_native -Iplatforms/shared \
    -I"$jdk/include" -I"$jdk/include/darwin" -I"$dir" -DBASIS_EDITOR=1 -DBASIS_EDITOR_REPLAY=1 \
    -dynamiclib platforms/android/bridge.c "$out"/{basis.o,editor.o,button_native.a} -o "$dir/libbasis.dylib"
python3 scripts/check-jni.py nm "$dir/libbasis.dylib"
"$jdk/bin/java" "${opts[@]}" -cp "$dir/classes" -ea -Xcheck:jni -Djava.library.path="$dir" lab.fluxion.basis.Portable
