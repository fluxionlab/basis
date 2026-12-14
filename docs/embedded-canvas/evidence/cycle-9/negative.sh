#!/bin/bash
# Qualify E4 b/c in a private copy. Require target replay assertions or
# a bad oracle result, never a setup/build failure or a different test.
set -euo pipefail
root=$PWD
tmp=$(mktemp -d "$root/_build/tmp/e4-mutants.XXXXXX")
trap 'rm -rf "$tmp"' EXIT
export TMPDIR="$tmp"
cp -R src scripts platforms moon.mod moon.work README.mbt.md "$tmp/"
ln -s "$root/.deps" "$tmp/.deps"
cd "$tmp"
source=src/app/canvas.mbt
target=src/app/canvas_wbtest.mbt
# The two older pool paths also catch a missing retry. Run just b/c
# within their test here, then restore both paths for the control.
sed -i '' 's/for recover in \[0, 1\] {/for recover in 0..<0 {/' "$target"
reject() {
    local rc=0
    moon test --target native "$target" -v >log 2>&1 || rc=$?
    echo "$1 moon=$rc"
    if [[ $rc == 255 && $1 == early-at-close ]]; then
        grep -m1 'Map::at.*MemoryParagraph' log
        grep -m1 'shared_recovery.*canvas_wbtest.mbt' log
        grep -m1 'CanvasE4 rejection, replacement' log
    elif [[ $rc == 0 ]]; then
        python3 scripts/check-canvas.py moon log >verdict 2>&1 || rc=$?
        test "$rc" == 1
        echo "judge=$rc"
        test "$1" == full-new-drag
        grep -oF 'unexpected CanvasE4 batch 0 CanvasE4 batch 0 9' verdict || { tail -1 verdict | cut -c1-220; exit 1; }
    else
        test "$rc" == 2 || { tail -9 log | cut -c1-180; exit 1; }
        grep -F 'CanvasE4 rejection, replacement and closure without another frame") failed:' log | grep 'FAILED:'
        last=$(grep '^CanvasE4 state ' log | tail -1)
        echo "$last"
        case $1 in
            skip-caption-retry) [[ $last == "CanvasE4 state 0 1 "* ]] ;;
            stale-down) [[ $last == "CanvasE4 state 0 7 "* ]] ;;
            no-cancel) [[ $last == "CanvasE4 state 1 1 "* ]] ;;
            *) exit 1 ;;
        esac
    fi
    cp "$root/$source" "$source"
    cp "$root/src/app/memory.mbt" src/app/
}
# Retaining the native label alone is insufficient once the graph has consumed its damage.
sed -i '' 's/let full = app.base == 0 || self.retry/let full = app.base == 0 || (self.retry \&\& self.caption is None)/' "$source"
reject skip-caption-retry
cp "$root/$target" "$target"
sed -i '' 's/let full = app.base == 0 || self.retry/let full = app.base == 0 || self.retry || (app.base == 1 \&\& app.generation == 2 \&\& self.value == 64)/' "$source"
reject full-new-drag
sed -i '' 's/self.generation == generation \&\&/(self.generation == generation || kind == 1) \&\&/' "$source"
reject stale-down
sed -i '' 's/let empty = self.cancel_markers()/let empty = self.caption is Some(_) || self.cancel_markers()/' "$source"
reject no-cancel
# Limit this variant to the repeated-close path so the old E4 a probes
# cannot fail first. Inspect the balance before the test calls endDraw.
sed -i '' 's/resource.draws == 0 {/(resource.draws == 0 || (self.closed \&\& self.app.stat(27)==1)) {/' src/app/memory.mbt
reject early-at-close
cp "$root/$target" "$target"
moon test --target native "$target" -v >log 2>&1
python3 scripts/check-canvas.py moon log | grep '^CanvasE4 K1'
grep '^CanvasE4 closed ' log
