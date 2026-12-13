#!/usr/bin/env bash
# Preserve the original E1 mutants and require the boundary failures
# independently in an isolated copy. Run from the repository root.
set -euo pipefail
export PATH="$HOME/.moon/bin:$PATH"
mkdir -p _build/tmp
export TMPDIR="$PWD/_build/tmp"
scratch=$(mktemp -d "$TMPDIR/canvas-verification.XXXXXX")
trap 'rm -rf "$scratch"' EXIT
cp -R src scripts platforms moon.mod moon.work README.mbt.md "$scratch/"
ln -s "$PWD/.deps" "$scratch/.deps"
cd "$scratch"
chart=src/app/canvas.mbt
memory=src/app/canvas_memory.mbt
cp "$chart" chart.original
cp "$memory" memory.original

reject() {
    local name=$1 test=$2 expected=$3 code=0
    moon test --target native "./src/app/${test}_wbtest.mbt" -v > mutant.txt 2>&1 || code=$?
    echo "$name exit=$code"
    test "$code" != 0
    grep -E 'failed: .*FAILED:' mutant.txt
    grep -E "$expected" mutant.txt | head -n 1
    cp chart.original "$chart"
    cp memory.original "$memory"
}

# Without explicit full recovery, the displayed marker remains at 64.
# With hit rollback this faulty run also fails the subsequent Down at 48.
sed 's/app.base == 0 || app.dirty || self.retry/app.base == 0 || app.dirty/' chart.original > "$chart"
reject K1 canvas '^CanvasE1 frame 5 0 2 64'
grep '^CanvasE1 input 8 7 1 64 48 0' mutant.txt
if python3 scripts/check-canvas.py moon mutant.txt > verdict 2>&1; then exit 1; fi
grep 'missing or extra records' verdict

sed 's/ is None \&\& router.remove_pointer(id)/ is None/' chart.original > "$chart"
reject K2 canvas '^CanvasE1 input 6 7 3 64 48 1 1 0'

sed 's/ignore(self.scene.set_rect(self.marker, shown))/ignore(self.scene.set_rect(self.marker, marker_box(self.value)))/' chart.original > "$chart"
reject EC-C1-01-refused canvas_boundary 'FAILED: displayed hit'

sed 's/  let held = router.captured_node/  if kind == Down { ignore(scene.set_rect(self.marker, marker_box(self.value))) }\
  let held = router.captured_node/' chart.original > "$chart"
reject EC-C1-01-pending canvas_boundary 'FAILED: displayed hit'

sed 's/chart_viewport.height().max(pixel)/chart_viewport.height()/' chart.original > "$chart"
reject EC-C1-02-height canvas_boundary 'FAILED: positive frame'
sed 's/rect.width() <= page.width() - rect.x()/rect.x() + rect.width() <= page.width()/' memory.original > "$memory"
reject EC-C1-02-rounding canvas_boundary 'FAILED: positive frame'

sed 's/unwrap_or(0).min(self.chart_range)/unwrap_or(0)/' memory.original > "$memory"
reject EC-C1-03 canvas_boundary 'FAILED: confirmed offset'

moon test --target native ./src/app/canvas_wbtest.mbt -v > restored.txt 2>&1
moon test --target native ./src/app/canvas_boundary_wbtest.mbt -v >> restored.txt 2>&1
grep -E '^CanvasE1 (input 6|frame 5)|^Total tests:' restored.txt
python3 scripts/check-canvas.py moon restored.txt
python3 scripts/check-canvas.py moon-bounds restored.txt
