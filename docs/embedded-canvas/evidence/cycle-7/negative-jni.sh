#!/bin/bash
# Compiled on macOS with JDK 17. Run after jni.sh (desktop JVM).
set -euo pipefail
out=$PWD/_build/chart-java
scratch=$(mktemp -d "$PWD/_build/tmp/graph-jni.XXXXXX")
trap 'rm -rf "$scratch"' EXIT
export TMPDIR="$scratch"
deps="${BASIS_JAVA_DEPS:-$PWD/_build/android-source-check}"
jdk=$deps/jdk/Contents/Home
compile() {
    clang -dynamiclib -std=c11 -Wall -Wextra -Werror -DBASIS_CANVAS=1 \
        -I"$HOME/.moon/include" -Isrc/button_native -Iplatforms/shared -I"$out/headers" \
        -I"$jdk/include" -I"$jdk/include/darwin" "$scratch/bridge.c" \
        platforms/shared/{basis,editor,canvas}.c _build/hosts/canvas/button_native.a -o "$scratch/libbasis.dylib"
}
run() {
    "$jdk/bin/java" -ea -XX:-UsePerfData -Xcheck:jni -Djava.io.tmpdir="$scratch" \
        -Djava.library.path="$scratch" -cp "$out/main:$out/tests" lab.fluxion.basis.Lease
}
reject() {
    compile
    local code=0
    run >"$scratch/run" 2>&1 || code=$?
    echo "$1 exit=$code"
    test "$code" == 1
    grep -m1 'java.lang.AssertionError' "$scratch/run"
    grep -m1 "Lease.$2(" "$scratch/run"
}
sed 's/b->caption.tag, b->caption.paragraph,/b->caption.tag, b->caption.paragraph+1,/' platforms/android/bridge.c >"$scratch/bridge.c"
reject wrong-id applyCanvas
sed 's/if (!([*]env)->ExceptionCheck(env)) \(.*s->hold, change);\)/if (change != -2 \&\& !(*env)->ExceptionCheck(env)) \1/' platforms/android/bridge.c >"$scratch/bridge.c"
reject dropped-retirement applyCanvas
cp platforms/android/bridge.c "$scratch/bridge.c"
compile
run
