#!/usr/bin/env bash
# Run only after jni.sh. The mutated bridges are local to this disposable directory.
set -euo pipefail
work="$PWD/_build/android-window"
jdk="$PWD/_build/android-source-check/jdk/Contents/Home"
dir=$(mktemp -d "$work/negative.XXXXXXXX")
trap 'rm -rf "$dir"' EXIT
export TMPDIR="$dir"
cp _build/hosts/editor/button_native.a "$dir"
expect_failure() {
    local label=$1 rule=$2
    sed "$rule" platforms/android/bridge.c > "$dir/bridge.c"
    clang -std=c11 -Wall -Wextra -Werror -Wswitch-enum -I"$HOME/.moon/include" -Isrc/button_native \
        -Iplatforms/shared -I"$jdk/include" -I"$jdk/include/darwin" -I"$work" \
        -DBASIS_EDITOR=1 -DBASIS_EDITOR_REPLAY=1 -dynamiclib "$dir/bridge.c" \
        platforms/shared/{basis,editor}.c "$dir/button_native.a" -o "$dir/libbasis.dylib"
    if "$jdk/bin/java" -XX:-UsePerfData "-Duser.home=$dir" "-Djava.io.tmpdir=$dir" -cp "$work/classes" -ea \
        -Xcheck:jni -Djava.library.path="$dir" lab.fluxion.basis.WindowJNI > "$dir/test.log" 2>&1; then
        echo "missed $label"; exit 1
    fi
    grep -q 'java.lang.AssertionError' "$dir/test.log"
    echo "Rejected $label"
    tail -3 "$dir/test.log"
}
expect_failure 'missing window command' 's/data\[8\] = batch->correct_offset;/data[8] = 0;/'
expect_failure 'logical scroll truncated to int' 's/(uint32_t)gen, offset);/(uint32_t)gen, offset >= 0 \&\& offset < INT32_MAX ? (double)(int)offset : offset);/'
expect_failure 'all input suppresses correction' 's/editor_offset_applies(.*);/s->scope.submitting->correct_offset \&\& s->host.sequence == s->scope.submitting->offset_sequence;/'
expect_failure 'new scroll overridden' 's/editor_offset_applies(.*);/s->scope.submitting->correct_offset;/'
