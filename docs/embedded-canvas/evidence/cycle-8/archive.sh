#!/bin/bash
# Link the same boundary driver to the old and new MoonBit code. Preserve
# the last completed row to distinguish an expected assertion from a crash.
set -euo pipefail
root=$PWD
tmp=$(mktemp -d "$PWD/_build/tmp/check-archive.XXXXXX")
trap 'rm -rf "$tmp"' EXIT
export TMPDIR="$tmp"
ulimit -c 0
cp -R src scripts platforms moon.mod moon.work README.mbt.md "$tmp/"
ln -s "$PWD/.deps" "$tmp/.deps"
git show d8fcdfa:src/app/canvas_caption.mbt >"$tmp/src/app/canvas_caption.mbt"
cd "$tmp"
python3 scripts/canvas-journey.py >canvas_journey.h
sed -i '' '/^int main(int argc, char [*][*]argv) {/a\
    setbuf(stdout,NULL);
' platforms/shared/canvas_roundtrip.c
run() {
    bash scripts/build-button-root.sh canvas
    clang -std=c11 -I"$HOME/.moon/include" -Isrc/button_native -Iplatforms/shared -I. \
        -fwrapv -fno-strict-aliasing -ffp-contract=off -Wall -Wextra -Werror -Wswitch-enum \
        -DBASIS_ROOT=5 platforms/shared/{basis,editor,canvas,canvas_roundtrip}.c \
        _build/hosts/canvas/button_native.a -lm -o check
    python3 - "$1" <<'PY'
import subprocess,sys,signal
r=subprocess.run(['./check','--bounds'],text=True,capture_output=True)
expected = sys.argv[1]=='old'
print(sys.argv[1],'code',r.returncode,'last row',r.stdout.splitlines()[-1])
if expected:
    print(r.stderr.strip())
    assert r.returncode==-signal.SIGABRT
    assert 'function caption_resize_boundaries' in r.stderr
    assert 'basis_tick(h) && basis_tick(h)' in r.stderr
    assert r.stdout.splitlines()[-1]=='ChartBounds caption 1 1 3'
else:
    assert r.returncode==0
    open('log','w').write(r.stdout)
PY
}
run old
cp "$root/src/app/canvas_caption.mbt" src/app/
run restored
python3 scripts/check-canvas.py bounds log
cmp log "$root/_build/hosts/canvas/bounds.txt"
