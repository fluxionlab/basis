#!/usr/bin/env bash
set -euo pipefail
work="$PWD/_build/android-window"
jdk="$PWD/_build/android-source-check/jdk/Contents/Home"
export TMPDIR="$work"
"$jdk/bin/javac" -J-XX:-UsePerfData "-J-Duser.home=$work" "-J-Djava.io.tmpdir=$work" -cp "$work/classes" -d "$work/classes" -Werror docs/windowed-list/evidence/cycle-12/WindowJNI.java
"$jdk/bin/java" -XX:-UsePerfData "-Duser.home=$work" "-Djava.io.tmpdir=$work" -cp "$work/classes" -ea -Xcheck:jni -Djava.library.path="$work" lab.fluxion.basis.WindowJNI
