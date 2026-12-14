#!/usr/bin/env bash
set -euo pipefail
export PATH="$HOME/.moon/bin:$PATH"
root=$PWD
mkdir -p _build/tmp
export TMPDIR="$root/_build/tmp"
scratch=$(mktemp -d "$TMPDIR/board-neg.XXXXXX")
trap 'rm -rf "$scratch"' EXIT
cp -R src scripts platforms moon.mod moon.work README.mbt.md "$scratch/"
ln -s "$PWD/.deps" "$scratch/.deps"
cd "$scratch"
moon_case() {
    local code=0
    moon test --target native src/app/canvas_wbtest.mbt -v >run.txt 2>&1 || code=$?
    echo "Memory $1 exit=$code"
    test "$code" != 0
    grep -E 'failed: .*FAILED: ' run.txt | cut -c1-280
    grep -m1 "$2" run.txt |cut -c1-280
}
cp src/app/canvas_memory.mbt original
sed 's/pixels.fill(0U, start=x, end=right)/if !fills.is_empty() { pixels.fill(0U, start=x, end=right) }/' original >src/app/canvas_memory.mbt
moon_case no-clear 'board 10 at'
sed 's/pixels\[index\] = source_over(color, pixels\[index\])/pixels[index] = source_over(color, source_over(color, pixels[index]))/' original >src/app/canvas_memory.mbt
moon_case double-blend 'board 2 at'
sed 's/let x = left.max(cursor)/let x = if cursor > left { cursor + 1 } else {left}/' original >src/app/canvas_memory.mbt
moon_case overlap-gap 'submit 4'
mv original src/app/canvas_memory.mbt
moon test --target native src/app/canvas_wbtest.mbt -v >memory.txt
python3 scripts/check-canvas.py moon memory.txt
python3 scripts/canvas-journey.py >canvas_journey.h
cp platforms/shared/canvas_roundtrip.c original
build() {
    clang -std=c11 -Wall -Wextra -Werror -Wswitch-enum -I"$HOME/.moon/include" -Isrc/button_native -Iplatforms/shared -I.         platforms/shared/{basis,canvas,editor,canvas_roundtrip}.c "$root/_build/hosts/canvas/button_native.a" -lm -o run
}
native_case() {
    local code=0
    build
    ./run > run.txt 2>&1 || code=$?
    echo "C11 $1 exit=$code"
    test "$code" != 0
    grep -oE "Assertion failed: .*" run.txt |cut -c1-190
    grep -q "$2" run.txt
}
sed 's/\*pixel = 0;/if (b->fill_count) *pixel = 0;/' original >platforms/shared/canvas_roundtrip.c
native_case no-clear 'verify_pair'
sed 's/dirty |= contains/dirty += contains/;s/\*pixel = over(b->fills\[f\].rgba,\*pixel);/for(int repeat = 0;repeat < dirty; ++repeat) *pixel = over(b->fills[f].rgba,*pixel);/' original >platforms/shared/canvas_roundtrip.c
native_case double-blend 'memcmp(copy'
mv original platforms/shared/canvas_roundtrip.c
build
./run >native.txt
python3 scripts/check-canvas.py c11 native.txt memory.txt
