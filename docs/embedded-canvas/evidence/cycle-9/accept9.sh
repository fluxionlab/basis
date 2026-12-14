#!/bin/bash
# Run in a clean clone with the repository's read-only .deps links.
set -euo pipefail
root="$PWD"
tmp=$(mktemp -d "$PWD/_build/tmp/accept9.XXXXXX")
trap 'rm -rf "$tmp"' EXIT
export TMPDIR="$tmp"
cp -R src scripts platforms moon.mod moon.work README.mbt.md "$tmp/"
ln -s "$root/.deps" "$tmp/.deps"
cd "$tmp"
target=src/app/accept9_wbtest.mbt
cat >"$target" <<'MOON'
///|
test "joint damage rejected on both surfaces before and after host replacement" {
  let mut checks = 0
  let mut pixels = 0
  let mut refusals = 0
  for count in [1,2,3] {
    for s in [1.0,1.625] {
      for swap in [false,true] {
        for structured in [true,false] {
          let app=mount(canvas,1,320,480,1).unwrap()
          let old=Memory::new(app,(_,_) => (16,20,16))
          assert_eq(app.canvas_input(1,CHART_TAG,0,13,0,0),1)
          assert_true(old.tick())
          let done=old.begin_draw(4).unwrap()
          let a=old.pool[1]
          assert_eq(app.canvas_input(1,BOARD_TAG,0,6,0,0),1)
          assert_true(old.tick())
          let chart=old.chart.unwrap()
          let board=old.board.unwrap()
          let before=chart.rows.copy()
          let red=board.rows.copy()
          let base=old.base
          // Move P and the red square, keep both contacts captured until
          // replacement or confirmation. Switch A to B in the same batch.
          assert_eq(app.canvas_input(1,CHART_TAG,31,1,64,80),7)
          assert_eq(app.canvas_input(1,BOARD_TAG,31,1,56,64),7)
          assert_eq(app.canvas_input(1,CHART_TAG,31,2,64,32),7)
          assert_eq(app.canvas_input(1,BOARD_TAG,31,2,160,64),7)
          assert_eq(app.canvas_input(1,CAPTION_TAG,0,16,0,0),1)
          let reject=fn(h : Memory) {
            let n=Ref(0)
            let ok=app.flush(h,b=>h.apply(b,accept=()=>{
              if h.candidate>0 && h.pool[h.candidate].text=="乙" {n.val+=1}
              false
            }),structured~,canvas_lease=v=>h.chart_hold(v))
            !ok && n.val==1 && h.candidate==0 && app.stat(10)==h.base
          }
          for i in 0..<count {
            assert_true(reject(old))
            refusals+=1
            assert_true(old.base==base && old.shown==1 && a.draws==1)
            assert_true(!a.tree && !a.graph && old.freed==0)
            assert_eq(chart.rows,before)
            assert_eq(board.rows,red)
            // A second contact over the *future* location must miss.
            // Existing contacts still protect parent scrolling (4).
            assert_eq(app.canvas_input(1,CHART_TAG,i,1,64,32),4,msg="unconfirmed chart hit")
            assert_eq(app.canvas_input(1,CHART_TAG,i,4,64,32),4)
            assert_eq(app.canvas_input(1,BOARD_TAG,i,1,160,64),4,msg="unconfirmed board hit")
            assert_eq(app.canvas_input(1,BOARD_TAG,i,3,160,64),4)
            assert_eq(app.stat(19),2)
          }
          let gen=if swap {99} else {1}
          let h=if swap {
            let h=old.reconnect(gen,352,480,s).unwrap()
            assert_eq(app.stat(19),0,msg="old captures survived replacement")
            assert_eq(app.canvas_input(1,BOARD_TAG,31,3,160,64),-1)
            assert_eq(app.canvas_input(gen,CHART_TAG,31,1,64,32),-1)
            assert_true(reject(h) && h.base==0 && h.views.is_empty())
            refusals+=1
            assert_true(old.pool.length()==1 && a.draws==1 && old.shown==0)
            assert_false(physical_equal(a,h.pool[1]))
            h
          } else {
            assert_true(old.resize(352,480,s))
            old
          }
          assert_true(h.tick())
          assert_eq(h.views[4].text,Some("乙"))
          assert_eq(h.base,if swap {1} else {base+1})
          if !swap {
            assert_eq(app.canvas_input(gen,CHART_TAG,31,3,64,32),5)
            assert_eq(app.canvas_input(gen,BOARD_TAG,31,4,160,64),1)
          }
          assert_eq(app.canvas_input(gen,CHART_TAG,31,1,64,32),7)
          assert_eq(app.canvas_input(gen,BOARD_TAG,31,1,160,64),7)
          let again=h.begin_draw(4).unwrap()
          assert_true(h.tick() && h.base==(if swap {1} else {base+1}))
          // An independent cold state, built with accessibility input alone.
          let cold=Memory::new(mount(canvas,3,352,480,s).unwrap(),(_,_) => (16,20,16))
          assert_eq(cold.app.canvas_input(3,CHART_TAG,0,13,0,0),1)
          assert_true(cold.tick())
          assert_eq(cold.app.canvas_input(3,CAPTION_TAG,0,16,0,0),1)
          assert_eq(cold.app.canvas_input(3,BOARD_TAG,0,6,0,0),1)
          assert_true(cold.tick())
          for _ in 0..<3 { assert_eq(cold.app.canvas_input(3,CHART_TAG,1,10,0,-16),1) }
          for _ in 0..<13 { assert_eq(cold.app.canvas_input(3,BOARD_TAG,1,10,8,0),1) }
          assert_true(cold.tick())
          assert_eq(h.chart.unwrap().rows,cold.chart.unwrap().rows)
          assert_eq(h.board.unwrap().rows,cold.board.unwrap().rows)
          pixels+=h.chart.unwrap().length()+h.board.unwrap().length()
          assert_true(cold.close() && cold.is_drained() && h.close())
          for field in [11,12,13,14,15,16,18,19,20,21,22,28] { assert_eq(app.stat(field),0) }
          assert_true(!h.is_drained() && !old.is_drained())
          assert_true(again() && !again() && !old.is_drained())
          assert_true(done() && !done() && old.is_drained() && h.is_drained())
          checks+=1
        }
      }
    }
  }
  assert_eq(checks,24)
  assert_eq(refusals,60)
  println("combined checks=\{checks} refusals=\{refusals} pixels=\{pixels} draws=48 closures=24")
}
MOON
reject_variant() {
    local status=0
    moon test --target native "$target" -v >reject.log 2>&1 || status=$?
    test "$status" == 2 && grep -F "FAILED: $1" reject.log || { cat reject.log; exit 1; }
    cp "$root/src/app/$2.mbt" src/app/
}
# Keep the mutation confined to the joint update of two held pointers.
sed -i '' 's/^    restore_markers()$/    if self.stat(19) != 2 { restore_markers() }/' src/app/canvas.mbt
reject_variant 'unconfirmed chart hit' canvas
sed -i '' 's/^    rollback()$/    if self.stat(19) != 2 { rollback() }/' src/app/canvas.mbt
reject_variant 'unconfirmed board hit' canvas
sed -i '' 's/^      chart.cancel_all() \&\&$/      (generation == 99 || chart.cancel_all()) \&\&/' src/app/app.mbt
reject_variant 'old captures survived replacement' app
for backend in native js wasm-gc; do
    echo "$backend"
    moon test --target "$backend" "$target" -v
done
