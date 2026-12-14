#!/usr/bin/env bash
# Mutate only a local copy. Keep the bridge object from compile-android.sh.
set -euo pipefail
dir=$(cd "$(dirname "$0")" && pwd)
out="$PWD/_build/chart-java"
scratch=$(mktemp -d "$out/check.XXXXXX")
trap 'rm -rf "$scratch"' EXIT
deps="${BASIS_JAVA_DEPS:-$PWD/_build/android-source-check}"
jdk="$deps/jdk/Contents/Home"
export TMPDIR="$scratch"
sed 's@"$out/jni.o"@"$TMPDIR/mutant.o"@;s@ TMPDIR="$out"@@' "$dir/desktop-jni.sh" > "$scratch/run.sh"
for change in color parent board; do
    if [[ $change == color ]]; then
        sed 's/ = b->fills\[j\].rgba;/ = (int32_t)b->fills[j].rgba;/' platforms/android/bridge.c > "$scratch/bridge.c"
        marker='Wire.applyCanvas'
    elif [[ $change == board ]]; then
        sed 's/CANVAS_BOARD, counts\[1\], frames\[1\]/CANVAS_BOARD, counts[1], counts[1] == 2 ? NULL : frames[1]/' platforms/android/bridge.c > "$scratch/bridge.c"
        marker='Wire.applyCanvas'
    else
        sed 's/, x, y) : -1;/, x, y) \& ~CANVAS_PREVENT_PARENT : -1;/' platforms/android/bridge.c > "$scratch/bridge.c"
        marker='Wire.run'
    fi
    clang -std=c11 -Wall -Wextra -Werror -DBASIS_CANVAS=1 -I"$HOME/.moon/include" -Isrc/button_native -Iplatforms/shared -I"$out/headers" -I"$jdk/include" -I"$jdk/include/darwin" -c "$scratch/bridge.c" -o "$scratch/mutant.o"
    code=0
    bash "$scratch/run.sh" > "$scratch/run.txt" 2>&1 || code=$?
    echo "$change exit=$code"
    test "$code" == 1
    grep AssertionError "$scratch/run.txt"
    grep "$marker" "$scratch/run.txt"
done
bash "$dir/desktop-jni.sh"
