#!/usr/bin/env bash
# Keep c1/c2 probe inputs. Adapt only the batch member and raster coordinate
# changes. Historical evidence files are not edited.
set -euo pipefail
export PATH="$HOME/.moon/bin:$PATH"
mkdir -p _build/tmp
export TMPDIR="$PWD/_build/tmp"
scratch=$(mktemp -d "$TMPDIR/board-prior.XXXXXX")
trap 'rm -rf "$scratch"' EXIT
for n in 1 2; do
    cp docs/embedded-canvas/evidence/cycle-$n/accept$n.* "$scratch/"
done
python3 - "$scratch" <<'PY'
from pathlib import Path
import sys
root = Path(sys.argv[1])
for file in root.glob('*.c.txt'):
    text = file.read_text().replace('b->', 'b->items[0].').replace('free(s.pixels);', 'free(s.pixels); free(s.board);')
    file.write_text(text)
p = root/'accept2.mbt.txt'
text = p.read_text()
start, end = text.index('        for i,pixel'), text.index('      assert_true(host.tick())')
text = text[:start] + '''        let r = host.views[2].rect
        let width = (r.width()*host.chart_scale+0.5).floor().to_int()
        let height = (r.height()*host.chart_scale+0.5).floor().to_int()
        let pixels = host.chart.unwrap()
        assert_eq(pixels.length(), width*height)
        let left = fn(x : Int32) { (width*x+128)/256 }
        let top = fn(v : Double) { (v*height.to_double()/160+0.5).floor().to_int() }
        let x0 = left(52)
        let x1 = left(76)
        let y0 = top(y-12)
        let y1 = top(y+12)
        let a = left(62)
        let b = left(66)
        let c = top(8)
        let d = top(152)
        for j in 0..<height {
          let marker = j >= y0 && j < y1
          let track = j >= c && j < d
          // Equivalent physical spans share immutable rows. Compare a row
          // once only when both expected bands are unchanged.
          if j>0 && j!=y0 && j!=y1 && j!=c && j!=d &&
            physical_equal(pixels.rows[j-1],pixels.rows[j]) {continue}
          for x in 0..<width {
            let expect = if marker && x >= x0 && x < x1 {
              0x1768EAFFU
            } else if track && x >= a && x < b {
              0x93ABC9FFU
            } else {
              0xEAF1FAFFU
            }
            let pixel = pixels[j*width+x]
            if pixel != expect {assert_eq(pixel,expect,msg="at \\{x} \\{j} / \\{width} \\{height} y=\\{y}")}
          }
        }
      }
''' + text[end:]
p.write_text(text)
PY
bash "$scratch/accept1.sh"
bash "$scratch/accept2.sh"
# The K1 mutation removes the entire retry packet. The independent gate
# must reject that missing submission even if the input check still passes.
python3 - "$scratch" <<'PY2'
from pathlib import Path
import sys
source = Path("docs/embedded-canvas/evidence/cycle-2/qualify.sh").read_text()
start = source.index("reject K1 canvas")
end = source.index("sed 's/ is None",start)
source = source[:start] + """moon test --target native ./src/app/canvas_wbtest.mbt -v > mutant.txt 2>&1 || true
grep '^CanvasE1 frame 5 0 2 64' mutant.txt
if python3 scripts/check-canvas.py moon mutant.txt > verdict 2>&1; then exit 1; fi
grep 'missing or extra records' verdict
cp chart.original "$chart"
""" + source[end:]
(Path(sys.argv[1])/"qualify.sh").write_text(source)
PY2
bash "$scratch/qualify.sh"
