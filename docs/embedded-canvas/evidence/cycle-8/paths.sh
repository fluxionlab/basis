#!/bin/bash
# Cross graph-only state with a rejected resize, a second viewport and
# a board-only update. Compare the packet to the current layout, and
# the backing store to a new host with its label still visible.
set -euo pipefail
tmp=$(mktemp -d "$PWD/_build/tmp/graph-grid.XXXXXX")
trap 'rm -rf "$tmp"' EXIT
export TMPDIR="$tmp"
cp -R src scripts platforms moon.mod moon.work README.mbt.md "$tmp/"
ln -s "$PWD/.deps" "$tmp/.deps"
cd "$tmp"
cat >src/app/graph_grid_wbtest.mbt <<'MOON'
///|
test "continued graph-only frames use the latest page" {
  let mut checked = 0
  let mut pixels = 0
  for s in [0.002, 0.125, 1.0, 1.5, 2.0, 2.625, 3.0] {
    for second in [false, true] {
      let start = fn(generation : Int32, w : Double, height : Double) {
        let app = mount(canvas,generation,w,height,s).unwrap()
        let host = Memory::new(app,(_,_) => (16,20,16))
        if app.canvas_input(generation,CHART_TAG,0,13,0,0)!=1 || !host.tick() {
          abort("caption activation")
        }
        if second && (app.canvas_input(generation,CAPTION_TAG,0,16,0,0)!=1 || !host.tick()) {
          abort("second label")
        }
        host
      }
      let h=start(1,320,480)
      let app=h.app
      let done=h.begin_draw(4).unwrap()
      let key=h.shown
      let a=h.pool[key]
      assert_eq(app.canvas_input(1,CAPTION_TAG,0,15,0,0),1)
      assert_true(h.tick())
      let calls=h.measured
      for w in [0.5/s,1.5/s,31.5,47.49,47.5,48.0,352.0] {
        let width=w.max(0.5/s)
        let cold=start(2,width,720)
        let r=cold.views[4].rect
        let old=h.base
        let accepted=fn(bytes : Bytes) {
          word(bytes,36)==key && word(bytes,40)==0 &&
          number(bytes,48)==r.x() && number(bytes,56)==r.y() &&
          number(bytes,64)==r.width() && number(bytes,72)==r.height()
        }
        assert_true(h.resize(width,720,s))
        let attempts=Ref(0)
        assert_false(app.flush(h,b=>{
          attempts.val+=1
          h.apply(b,accept=()=>false)
        },canvas_lease=v=>h.chart_hold(v)))
        assert_eq(attempts.val,1)
        assert_eq(h.base,old)
        assert_false(h.resize(0.125/s,720,s))
        assert_true(app.flush(h,b=>accepted(b) && h.apply(b),canvas_lease=v=>h.chart_hold(v)),msg="retry s=\{s} w=\{width}")
        assert_eq(h.chart.unwrap().rows,cold.chart.unwrap().rows)
        pixels+=h.chart.unwrap().length()
        for action in [6,8] {
          assert_eq(app.canvas_input(1,BOARD_TAG,0,action,0,0),1)
          assert_true(app.flush(h,b=>accepted(b) && h.apply(b),canvas_lease=v=>h.chart_hold(v)))
          assert_eq(h.chart.unwrap().rows,cold.chart.unwrap().rows)
          pixels+=h.chart.unwrap().length()
        }
        assert_true(h.tick() && h.base==old+3)
        assert_true(!h.views.contains(4) && h.shown==0 && a.graph && !a.tree && a.draws==1)
        assert_eq(h.measured,calls)
        assert_true(cold.close() && cold.is_drained())
        assert_true(h.resize(320,480,s) && h.tick())
        checked+=1
      }
      assert_true(h.close() && !h.is_drained() && done() && h.is_drained())
    }
  }
  println("page checks=\{checked} chart pixels=\{pixels}")
  assert_eq(checked,98)
}
MOON
for target in native js wasm-gc; do
    echo "$target"
    moon test --target "$target" src/app/graph_grid_wbtest.mbt -v
done
