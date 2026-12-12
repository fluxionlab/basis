#!/usr/bin/env bash
# After jni.sh. Execute from a clean clone with the local JDK 17 input.
set -euo pipefail
ev=$(cd "$(dirname "$0")" && pwd)
work="$PWD/_build/android-window"
jdk="$PWD/_build/android-source-check/jdk/Contents/Home"
export TMPDIR="$work"
"$jdk/bin/javac" -J-XX:-UsePerfData "-J-Duser.home=$work" "-J-Djava.io.tmpdir=$work" -cp "$work/classes" -d "$work/classes" -Werror "$ev/Accept12.java"
if [[ ${1:-} == drop-held ]]; then
    dir=$(mktemp -d "$work/held.XXXXXXXX")
    trap 'rm -rf "$dir"' EXIT
    sed 's/if (box->changed) {/if (box->changed \&\& !(i >= 0 \&\& batch->correct_offset \&\& batch->offset >= 300 \&\& batch->order.rows[i].key == 2)) {/' platforms/android/bridge.c > "$dir/bridge.c"
    clang -std=c11 -Wall -Wextra -Werror -Wswitch-enum -I"$HOME/.moon/include" -Isrc/button_native -Iplatforms/shared \
        -I"$jdk/include" -I"$jdk/include/darwin" -I"$work" -DBASIS_EDITOR=1 -DBASIS_EDITOR_REPLAY=1 -dynamiclib \
        "$dir/bridge.c" platforms/shared/{basis,editor}.c _build/hosts/editor/button_native.a -o "$dir/libbasis.dylib"
fi
"$jdk/bin/java" -XX:-UsePerfData "-Duser.home=$work" "-Djava.io.tmpdir=$work" -cp "$work/classes" -ea -Xcheck:jni -Djava.library.path="${dir:-$work}" lab.fluxion.basis.Accept12
