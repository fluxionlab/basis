#!/bin/bash
# Only the temporary checkout is mutated. Compilation failures do not qualify.
set -euo pipefail
root=$PWD
scratch=$(mktemp -d "$PWD/_build/tmp/claim.XXXXXX")
trap 'rm -rf "$scratch"' EXIT
export TMPDIR="$scratch"
cp -R src scripts platforms moon.mod moon.work README.mbt.md "$scratch/"
ln -s "$PWD/.deps" "$scratch/.deps"
cd "$scratch"
reject() {
    local code=0
    moon test --target native src/app/canvas_wbtest.mbt -v --filter 'CanvasE4*' >run 2>&1 || code=$?
    echo "$1 exit=$code"
    if [[ "$1" == early ]]; then
        test "$code" == 255
        grep -m1 -E "Map|map.mbt" run
        grep -m1 -E "canvas_wbtest.mbt:6[0-4][0-9]" run
        grep -m1 "CanvasE4 shared paragraph" run
        cp "$root/src/app/memory.mbt" src/app/
        return
    fi
    test "$code" == 2
    grep -m1 "CanvasE4 .*failed: .*FAILED:" run
    cp "$root"/src/app/{canvas,canvas_memory,canvas_caption,memory}.mbt src/app/
}
sed -i '' 's/resource.draws == 0 {/true {/' src/app/memory.mbt
reject early
sed -i '' 's/lease(-id.to_raw())/if id.to_raw() != 2 {lease(-id.to_raw())}/' src/app/canvas_caption.mbt
reject dropped-retirement
sed -i '' 's/write_int_le(c.key)/write_int_le(c.key + 1)/' src/app/canvas.mbt
reject wrong-id
sed -i '' 's/self.pool\[key\].add_ink(u.fills)/if u.key==2 {self.pool[key].add_ink(u.fills)}/' src/app/canvas_memory.mbt
reject omitted-ink
sed -i '' 's/c.shown_tag == tag/c.shown_tag >= tag/' src/app/canvas_caption.mbt
reject stale-binding
sed -i '' '/@locus.encode_frame(frame) == bytes/d' src/app/canvas_memory.mbt
reject inactive-fields
# The test also verifies that no rejected operation consumed the continuation.
for hook in flush reconnect dispose; do
    python3 - "$hook" <<'PY'
from pathlib import Path
import sys
p=Path('src/app/app.mbt')
s=p.read_text()
start=s.index('pub fn App::'+sys.argv[1]+'(')
head,tail=s[:start],s[start:]
needle='canvas_lease is None' if sys.argv[1]=='dispose' else 'chart.caption is None || canvas_lease is Some(_)'
fix='false' if sys.argv[1]=='dispose' else 'true'
assert needle in tail
p.write_text(head+tail.replace(needle,fix,1))
PY
    code=0
    moon test --target native src/app/canvas_boundary_wbtest.mbt -v --filter 'caption callbacks*' >run 2>&1 || code=$?
    echo "missing-hook-$hook exit=$code"
    test "$code" == 2 || { head -10 run; exit 1; }
    grep -m1 'caption callbacks.*failed: .*FAILED:' run
    cp "$root/src/app/app.mbt" src/app/
done
for variant in subpixel old-grid; do
    if [[ "$variant" == subpixel ]]; then
        sed -i '' 's/let side = pixel.max(32)/let side = pixel.min(32).max(32)/' src/app/canvas_caption.mbt
        pat="shared captions*"
    else
        # The exact prior caller and attachment code plus the new regression.
        for f in app canvas canvas_caption; do
            git -C "$root" show "3da9b0b:src/app/$f.mbt" >"src/app/$f.mbt"
        done
        pat="caption pool*"
    fi
    code=0
    moon test --target native src/app/canvas_boundary_wbtest.mbt -v --filter "$pat" >run 2>&1 || code=$?
    echo "$variant exit=$code"
    test "$code" == 2 || { head -10 run; exit 1; }
    grep -m1 'FAILED: caption ' run
    cp "$root"/src/app/{app,canvas,canvas_caption}.mbt src/app/
done
for target in native js wasm-gc; do
    echo "restored $target"
    moon test --target "$target" src/app/canvas_wbtest.mbt -v >run 2>&1
    moon test --target "$target" src/app/canvas_boundary_wbtest.mbt -v >>run 2>&1
    grep -E 'CanvasE4 .* ok$|caption callbacks.* ok$|shared captions.* ok$|caption pool.* ok$|Total tests:' run
    python3 scripts/check-canvas.py moon run | grep '^CanvasE4 K1'
done
