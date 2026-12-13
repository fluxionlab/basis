#!/bin/bash
# Actual javac output. Require the registration audit to find missing and extra branches.
set -euo pipefail
deps="${BASIS_JAVA_DEPS:-$PWD/_build/android-source-check}"
export PATH="$deps/jdk/Contents/Home/bin:$PATH"
tmp=$(mktemp -d "$PWD/_build/entries.XXXXXX")
trap 'rm -rf "$tmp"' EXIT
export TMPDIR="$tmp"
cp -R _build/chart-java/main "$tmp/classes"
source=platforms/android/app/src/main/java/lab/fluxion/basis/Chart.java
compile() {
    javac -Xlint:deprecation -Werror -cp "_build/chart-java/main:$deps/api35.jar" -d "$tmp/classes" "$tmp/Chart.java"
}
check() {
    java --add-exports java.base/jdk.internal.org.objectweb.asm=ALL-UNNAMED \
         --add-exports java.base/jdk.internal.org.objectweb.asm.tree=ALL-UNNAMED \
         scripts/AndroidOwners.java "$tmp/classes"
}
reject() {
    compile
    local rc=0
    check >"$tmp/audit" 2>&1 || rc=$?
    echo "$1 exit=$rc"
    test "$rc" == 1
    grep '^canvas callbacks' "$tmp/audit"
    grep "Android ownership violation: $2" "$tmp/audit"
}
sed '/node.addAction(new AccessibilityAction(DELETE/d' "$source" > "$tmp/Chart.java"
reject missing-action 'unknown chart input or semantic registration'
sed '/case MotionEvent.ACTION_POINTER_UP:/d' "$source" > "$tmp/Chart.java"
reject missing-pointer-up 'unknown chart input or semantic registration'
sed 's/case MotionEvent.ACTION_DOWN:/case MotionEvent.ACTION_HOVER_MOVE: case MotionEvent.ACTION_DOWN:/' "$source" > "$tmp/Chart.java"
reject extra-hover 'unknown chart input or semantic registration'
sed '/@Override public boolean onTouchEvent(MotionEvent event) { return false; }/d' "$source" > "$tmp/Chart.java"
reject unreviewed-callback 'unknown chart callback'
cp "$source" "$tmp/Chart.java"
compile
check >"$tmp/audit" 2>&1
grep '^canvas callbacks' "$tmp/audit"
grep -o 'violations=0' "$tmp/audit"
