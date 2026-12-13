#!/bin/bash
# Keep shared A visible during the ordinary application's touch and
# board actions. The independent cold reference adds A to E1's raster.
set -euo pipefail
root=$PWD
scratch=$(mktemp -d "$PWD/_build/tmp/ordinary.XXXXXX")
trap 'rm -rf "$scratch"' EXIT
export TMPDIR="$scratch"
cp -R src scripts platforms moon.mod moon.work README.mbt.md "$scratch/"
ln -s "$PWD/.deps" "$scratch/.deps"
cd "$scratch"
cat >>src/app/canvas_wbtest.mbt <<'MOON'

///|
test "ordinary chart and paper keep shared A" {
  let app = mount(canvas,1,320,480,1).unwrap()
  let h = Memory::new(app,(_,_) => (16,20,16))
  assert_eq(app.canvas_input(1,CHART_TAG,0,13,0,0),1)
  assert_true(h.tick())
  let a=h.pool[1]
  for (tag,id,kind,x,y,flags,value,board) in [
    (CHART_TAG,7,1,64,80,7,80,0),
    (CHART_TAG,7,2,64,64,7,64,0),
    (CHART_TAG,7,3,64,64,1,64,0),
    (BOARD_TAG,0,5,0,0,1,64,1),
    (BOARD_TAG,0,6,0,0,1,64,2),
    (BOARD_TAG,0,7,0,0,1,64,3),
    (CHART_TAG,1,10,0,16,1,80,3),
    (BOARD_TAG,0,8,0,0,1,80,2),
    (BOARD_TAG,0,8,0,0,1,80,1),
    (BOARD_TAG,0,8,0,0,1,80,0),
  ] {
    let base=h.base
    assert_eq(app.canvas_input(1,tag,id,kind,x.to_double(),y.to_double()),flags)
    assert_true(h.tick())
    assert_eq(h.base,base+(if kind==1 || kind==3 {0} else {1}))
    assert_true(h.shown==1 && physical_equal(a,h.pool[1]) && h.measured==1 && h.retired==0 && h.freed==0)
    assert_true(a.tree && a.graph && h.chart_reads==1 && h.chart_drops==0)
    for i in 0..<40960 {
      let px=i%256
      let py=i/256
      let caption=px>=112 && px<126 && py>=16 && py<32 &&
        ((px>=118 && px<120) || (py<28 && (px<114 || px>=124 || (py-16)%5<2)))
      assert_eq(h.chart.unwrap()[i],if caption {255U} else {chart_reference(px,py,value)})
      assert_eq(h.board.unwrap()[i],board_reference(board,px,py))
    }
  }
  assert_true(h.close() && h.freed==1 && h.is_drained())
  println("ordinary A inputs=10 pixels=819200 measures=1 freed=1")
}
MOON
for target in native js wasm-gc; do
    echo "$target"
    moon test --target "$target" src/app/canvas_wbtest.mbt -v --filter 'ordinary chart*'
done
