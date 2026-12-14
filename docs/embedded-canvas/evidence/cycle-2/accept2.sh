#!/usr/bin/env bash
# Run in the e4ba18d clone after ensure-deps.sh, using the script's absolute path.
set -euo pipefail
evidence=$(cd "$(dirname "$0")" && pwd)
export PATH="$HOME/.moon/bin:$PATH"
mkdir -p _build/tmp
export TMPDIR="$PWD/_build/tmp"
scratch=$(mktemp -d "$TMPDIR/c2-extra.XXXXXX")
trap 'rm -rf "$scratch"' EXIT
cp -R src platforms scripts moon.mod moon.work README.mbt.md "$scratch/"
ln -s "$PWD/.deps" "$scratch/.deps"
cd "$scratch"
cp "$evidence/accept2.mbt.txt" src/app/accept2_wbtest.mbt
cp "$evidence/accept2.c.txt" accept2.c
for target in native js wasm-gc; do
    echo "Memory $target"
    moon test --target "$target" ./src/app/accept2_wbtest.mbt -v
done
bash scripts/build-button-root.sh canvas
python3 scripts/canvas-journey.py > _build/hosts/canvas_journey.h
clang -std=c11 -Wall -Wextra -Werror -Wswitch-enum -fwrapv -fno-strict-aliasing -ffp-contract=off \
    -I"$HOME/.moon/include" -Isrc/button_native -Iplatforms/shared -I_build/hosts \
    platforms/shared/{basis,canvas,editor}.c accept2.c _build/hosts/canvas/button_native.a -lm -o _build/accept2
_build/accept2
cp src/app/canvas.mbt chart.original
cp src/app/canvas_memory.mbt memory.original
reject() {
    local code=0
    moon test --target native ./src/app/canvas_boundary_wbtest.mbt -v > mutant.txt 2>&1 || code=$?
    echo "$1 exit=$code"
    test "$code" != 0
    grep -m 1 "FAILED: $2" mutant.txt || { tail -16 mutant.txt; exit 1; }
    cp chart.original src/app/canvas.mbt
    cp memory.original src/app/canvas_memory.mbt
}
sed 's/      self.value = pos.y().max(12).min(148)/      { self.value = pos.y().max(12).min(148)\
      ignore(scene.set_rect(self.marker, marker_box(self.value))) }/' chart.original > src/app/canvas.mbt
reject eager-move "displayed hit"
sed 's/chart_viewport.width().max(pixel)/chart_viewport.width()/' chart.original > src/app/canvas.mbt
reject subpixel-width "positive frame"
sed 's/self.offset.unwrap_or(0).min(self.chart_range)/0/' memory.original > src/app/canvas_memory.mbt
reject zero-unconditionally "confirmed offset"
moon test --target native ./src/app/canvas_boundary_wbtest.mbt -v > restored.txt
python3 scripts/check-canvas.py moon-bounds restored.txt
