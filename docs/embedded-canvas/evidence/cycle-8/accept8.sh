#!/bin/bash
# From the clean clone. The only mutations are in the local scratch copy.
set -euo pipefail
old="$PWD"
tmp=$(mktemp -d "$PWD/_build/tmp/accept8.XXXXXX")
trap 'rm -rf "$tmp"' EXIT
export TMPDIR="$tmp"
cp -R src scripts platforms moon.mod moon.work README.mbt.md "$tmp/"
ln -s "$PWD/.deps" "$tmp/.deps"
cd "$tmp"
cat >src/app/accept8_wbtest.mbt <<'MOON'
///|
test "withdrawn label on coalesced and superseded grids" {
  let mut checked = 0
  let mut pixels = 0
  for s in [0.03125, 0.0625, 0.7, 1.2, 1.75, 2.25, 2.75, 3.25] {
    for changed in [true, false] {
      for path in 0..<3 {
        let app = mount(canvas,1,320,480,s).unwrap()
        let one = Memory::new(app,(_,_) => (16,20,16))
        assert_eq(app.canvas_input(1,CHART_TAG,0,13,0,0),1)
        assert_true(one.tick())
        let done = one.begin_draw(4).unwrap()
        let tag = if changed { CAPTION_TAG } else { CAPTION_TAG + 65536 }
        assert_eq(app.canvas_input(1,CAPTION_TAG,0,if changed {16} else {14},0,0),1)
        assert_true(one.tick())
        assert_eq(app.canvas_input(1,tag,0,15,0,0),1)
        assert_true(one.tick())
        let base = one.base
        assert_false(one.views.contains(4))
        assert_true(one.resize(33.5,700,if path == 1 {s * 2} else {s}))
        assert_true(one.resize(16.75,784,s))
        let called = Ref(0)
        assert_false(app.flush(one,b=>one.apply(b,accept=()=>{
          called.val+=1
          false
        }),canvas_lease=v=>one.chart_hold(v)))
        assert_eq(called.val,1)
        assert_eq(one.base,base)
        assert_false(one.resize(0.249/s,720,s))
        let w = 43.5
        let h = if path == 2 {
          one.reconnect(2,w,640,s).unwrap()
        } else {
          assert_true(one.resize(w,640,s))
          one
        }
        let gen = if path == 2 {2} else {1}
        let cold = Memory::new(mount(canvas,3,w,640,s).unwrap(),(_,_) => (16,20,16))
        assert_eq(cold.app.canvas_input(3,CHART_TAG,0,13,0,0),1)
        assert_true(cold.tick())
        if changed {
          assert_eq(cold.app.canvas_input(3,CAPTION_TAG,0,16,0,0),1)
          assert_true(cold.tick())
        }
        let r = cold.views[4].rect
        let verify = fn(b : Bytes) {
          if word(b,40)!=0 || word(b,44)!=gen || number(b,48)!=r.x() ||
             number(b,56)!=r.y() || number(b,64)!=r.width() || number(b,72)!=r.height() {
            return false
          }
          h.apply(b)
        }
        assert_true(app.flush(h,verify,canvas_lease=v=>h.chart_hold(v)),msg="superseded grid")
        let confirmed = h.base
        assert_eq(confirmed,if path==2 {1} else {base+1})
        assert_eq(app.canvas_input(gen,CHART_TAG,1,10,0,-16),1)
        assert_eq(cold.app.canvas_input(3,CHART_TAG,1,10,0,-16),1)
        assert_true(cold.tick() && app.flush(h,verify,canvas_lease=v=>h.chart_hold(v)))
        assert_eq(h.chart.unwrap().rows,cold.chart.unwrap().rows)
        pixels += h.chart.unwrap().length()
        assert_true(h.tick() && h.base==confirmed+1 && !h.views.contains(4) && h.shown==0)
        assert_true(cold.close() && cold.is_drained() && h.close())
        assert_true(!one.is_drained() && done() && !done() && one.is_drained() && h.is_drained())
        checked+=1
      }
    }
  }
  println("superseded grids pass=\{checked} pixels=\{pixels}")
  assert_eq(checked,48)
}

///|
priv struct PreviewRuns {
  mut index : Int32
  releases : Array[UInt64]
}
///|
impl @layout.TextMeasurer for PreviewRuns with fn measure(self,text,_,_,_) {
  let id = if text == "甲" {7UL} else {
    self.index += 1
    [4294967303UL,9223372036854775815UL,0UL,2147483648UL,2147483647UL][self.index-1]
  }
  @layout.TextMeasureResult::new(size=@layout.Size::new(16,20),
    first_baseline=16,line_count=1,shaped_text_id=@layout.ShapedTextId::from_u64(id))
}
///|
impl @layout.TextMeasurer for PreviewRuns with fn release(self,id) {
  self.releases.push(id.to_u64())
}
///|
test "repeated invalid previews then rejected submission" {
  for until in 1..=6 {
    let app = mount(canvas,1,320,480,1).unwrap()
    let m : PreviewRuns = {index:0,releases:[]}
    let leases : Array[Int32] = []
    let claimed = fn(n : Int32) { leases.push(n) }
    let packets = Ref(0)
    let submit = fn(_ : Bytes) {
      packets.val+=1
      packets.val!=2
    }
    assert_eq(app.canvas_input(1,CHART_TAG,0,13,0,0),1)
    assert_true(app.flush(m,submit,canvas_lease=claimed))
    assert_eq(app.canvas_input(1,CAPTION_TAG,0,14,0,0),1)
    let ended : Array[UInt64] = []
    let held = [7]
    for step in 1..=until {
      assert_eq(app.flush(m,submit,canvas_lease=claimed),step==6)
      assert_eq(packets.val,if step < 5 {1} else {step-3})
      match step {
        1 => ended.push(4294967303UL)
        2 => ended.push(9223372036854775815UL)
        4 => ended.push(2147483648UL)
        5 => {
          ended.push(2147483647UL)
          held.push(2147483647)
          held.push(-2147483647)
        }
        _ => ()
      }
      assert_eq(m.releases,ended,msg="repeated preview")
      assert_eq(leases,held)
    }
    assert_true(app.dispose(m,canvas_lease=claimed))
    ended.push(7UL)
    held.push(-7)
    assert_eq(m.releases,ended)
    assert_eq(leases,held)
  }
  println("repeated previews cuts=6 held=0")
}
MOON
target=src/app/accept8_wbtest.mbt
reject() {
    code=0
    moon test --target native "$target" -v --filter "$1" >log 2>&1 || code=$?
    test "$code" == 2 && grep -F "FAILED: $2" log || { cat log; exit 1; }
    cp "$old/src/app/canvas_caption.mbt" src/app/
}
sed -i '' 's/caption_rect(app.width, app.scale)/caption_rect(app.width.min(40), app.scale)/' src/app/canvas_caption.mbt
reject 'withdrawn label*' 'superseded grid'
sed -i '' 's/defer measure.release(preview)/defer (if preview.to_u64().to_int() != id { measure.release(preview) })/' src/app/canvas_caption.mbt
reject 'repeated invalid*' 'repeated preview'
for backend in native js wasm-gc; do
    echo "$backend"
    moon test --target "$backend" "$target" -v
done
