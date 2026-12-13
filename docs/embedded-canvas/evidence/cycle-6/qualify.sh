#!/bin/bash
# After the standard gates. Real mutated MoonBit sources in a fresh copy.
set -euo pipefail
root="$PWD"
tmp=$(mktemp -d "$PWD/_build/mutants.XXXXXX")
trap 'rm -rf "$tmp"' EXIT
export TMPDIR="$tmp"
cp -R src scripts platforms moon.mod moon.work README.mbt.md "$tmp/"
ln -s "$PWD/.deps" "$tmp/.deps"
cd "$tmp"
chart=src/app/canvas.mbt
cp "$chart" normal
reject() {
    local code=0
    echo "$1"
    moon test --target native src/app/canvas_boundary_wbtest.mbt -v >log 2>&1 || code=$?
    test "$code" != 0
    grep -m1 "failed: .*FAILED: $2" log
}
sed '/ignore(router.release_pointer_capture(id))/d' normal > "$chart"
reject no-release "residual capture"
sed '/ignore(router.pointer_leave_viewport(scene, id))/d' normal > "$chart"
reject no-leave "residual capture"
sed 's/if chart.stat(19) > 0 {/if chart.stat(19) > 0 \&\& event != Up \&\& event != Cancel {/' normal > "$chart"
reject premature-parent "residual capture"
# Empty-space listener must stop bubbling without owning the native stream.
sed 's/ctx => ctx.stop_propagation()/_ => ()/' normal > "$chart"
moon test --target native src/app/canvas_wbtest.mbt -v >log 2>&1
if python3 scripts/check-canvas.py moon log >verdict 2>&1; then exit 1; fi
grep 'unexpected E3 input 3 4' verdict
sed 's/for target in \[self.marker, self.second\]/for target in [self.marker]/' normal > "$chart"
moon test --target native src/app/canvas_wbtest.mbt -v >log 2>&1
if python3 scripts/check-canvas.py moon log >verdict 2>&1; then exit 1; fi
grep 'unexpected CanvasE1 frame 0' verdict
cp normal "$chart"
moon test --target native src/app/canvas_wbtest.mbt -v >log 2>&1
moon test --target native src/app/canvas_boundary_wbtest.mbt -v >>log 2>&1
grep -E 'Total tests|E3 .* ok$' log
python3 scripts/check-canvas.py moon log
echo restored
