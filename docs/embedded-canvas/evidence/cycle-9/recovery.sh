#!/bin/bash
# Cut recovery at six boundaries with two readers, two marker captures
# and a same-ID board capture. Read all three maps before router disposal.
set -euo pipefail
tmp=$(mktemp -d "$PWD/_build/tmp/e4-cuts.XXXXXX")
trap 'rm -rf "$tmp"' EXIT
export TMPDIR="$tmp"
cp -R src scripts platforms moon.mod moon.work README.mbt.md "$tmp/"
ln -s "$PWD/.deps" "$tmp/.deps"
cd "$tmp"
cat >src/app/cuts_wbtest.mbt <<'MOON'
///|
test "recovery cut cleanup while three contacts and two readers are live" {
  let mut n = 0
  for cut in 0..<6 {
    for swap in [true,false] {
      for first in [0,31] {
        let app=mount(canvas,1,320,480,1).unwrap()
        let old=Memory::new(app,(_,_) => (16,20,16))
        assert_eq(app.canvas_input(1,CHART_TAG,0,13,0,0),1)
        assert_true(old.tick())
        let read1=old.begin_draw(4).unwrap()
        let read2=old.begin_draw(4).unwrap()
        let a=old.pool[1]
        assert_eq(app.canvas_input(1,BOARD_TAG,0,6,0,0),1)
        assert_true(old.tick())
        let chart=app.component.chart.unwrap()
        let down=fn(g : Int32) {
          app.canvas_input(g,CHART_TAG,first,1,64,80)==7 &&
          app.canvas_input(g,CHART_TAG,31-first,1,192,80)==7 &&
          app.canvas_input(g,BOARD_TAG,first,1,56,64)==7
        }
        assert_true(down(1))
        assert_eq(app.canvas_input(1,CAPTION_TAG,0,16,0,0),1)
        assert_false(app.flush(old, b=>old.apply(b,accept=()=>false),canvas_lease=v=>old.chart_hold(v)))
        assert_true(old.shown==1 && old.candidate==0 && a.draws==2 && !a.tree && !a.graph)
        if cut>0 {assert_true(old.tick() && old.shown==2)}
        if cut>1 {assert_true(old.resize(352,480,1) && old.tick())}
        if cut>2 {assert_true(old.resize(352,480,2) && old.tick())}
        if cut>3 {
          old.board=None
          assert_eq(app.canvas_input(1,BOARD_TAG,0,9,0,0),1)
          if cut>4 {assert_true(old.tick() && old.board.unwrap()[128*512+112]==0x80000080U)}
        }
        assert_eq(app.stat(18),3)
        assert_eq(app.stat(19),3)
        let h=if swap {
          let slot=old.reconnect(3,352,480,2).unwrap()
          assert_eq(app.stat(27),2)
          assert_eq(app.stat(30),2)
          assert_true(chart.pointers.is_empty() && chart.board.pointers.is_empty())
          assert_true(slot.tick() && slot.shown==1 && slot.pool[1].text=="乙")
          assert_false(physical_equal(a,slot.pool[1]))
          assert_eq(app.canvas_input(1,CHART_TAG,first,1,64,80),-1)
          assert_true(down(3))
          slot
        } else {old}
        assert_true(h.close())
        assert_eq(app.stat(27),if swap {4} else {2},msg="missing terminal")
        assert_eq(app.stat(30),app.stat(27))
        assert_true(chart.pointers.is_empty() && chart.board.pointers.is_empty())
        assert_true(chart.router.diagnostics().is_strictly_clean() && chart.scene.diagnostics().is_strictly_clean())
        assert_true(chart.board.router.diagnostics().is_strictly_clean() && chart.board.scene.diagnostics().is_strictly_clean())
        assert_true(!swap || h.is_drained())
        assert_true(a.draws==2 && physical_equal(a,old.pool[1]))
        assert_true(read2() && !read2() && a.draws==1 && !old.is_drained())
        assert_true(read1() && !read1() && old.is_drained())
        n+=1
      }
    }
  }
  assert_eq(n,24)
  println("cuts=6 histories=24 strict=24 readers=48 clean=24")
}
MOON
for target in native js wasm-gc; do
    echo "$target"
    moon test --target "$target" src/app/cuts_wbtest.mbt -v
done
