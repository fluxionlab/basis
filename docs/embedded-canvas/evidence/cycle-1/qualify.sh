#!/usr/bin/env bash
# From repository root, no writes to the upstream workspaces.
set -euo pipefail
export PATH="$HOME/.moon/bin:$PATH"
mkdir -p _build/tmp
export TMPDIR="$PWD/_build/tmp"
fixture=$(mktemp -d "$TMPDIR/chart.XXXXXX")
trap 'rm -rf "$fixture"' EXIT
cp -R src scripts platforms moon.mod moon.work README.mbt.md "$fixture/"
ln -s "$PWD/.deps" "$fixture/.deps"
cd "$fixture"
original=src/app/canvas.mbt
cp "$original" original
replay() {
    moon test --target native ./src/app/canvas_wbtest.mbt -v > "$1.txt" 2>&1
}
# Keep the normal failure result on rejection, but lose the retry damage.
sed 's/app.base == 0 || app.dirty || self.retry/app.base == 0 || app.dirty/' original > "$original"
replay lost
grep '^CanvasE1 frame 5 ' lost.txt
if python3 scripts/check-canvas.py moon lost.txt > verdict 2>&1; then exit 1; fi
grep '^CanvasE1 missing or extra records 22/23' verdict
cp original "$original"
replay retry
python3 scripts/check-canvas.py moon retry.txt
# Release capture and leave as usual but retain the pointer table entry.
sed 's/ is None \&\& router.remove_pointer(id)/ is None/' original > "$original"
if replay retained; then exit 1; fi
grep '^CanvasE1 input 6 7 3 64 48 1 1 0' retained.txt
grep 'failed: .*FAILED' retained.txt
cp original "$original"
replay restored
grep '^CanvasE1 input 6 ' restored.txt
grep '^CanvasE1 frame 5 ' restored.txt
python3 scripts/check-canvas.py moon restored.txt
