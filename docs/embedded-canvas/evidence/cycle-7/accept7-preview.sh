#!/bin/bash
# Public App + TextMeasurer. Same range and release rules as K2's ProbeId.
set -euo pipefail
tmp=$(mktemp -d "$PWD/_build/tmp/preview.XXXXXX")
trap 'rm -rf "$tmp"' EXIT
cp -R src scripts platforms moon.mod moon.work README.mbt.md "$tmp/"
ln -s "$PWD/.deps" "$tmp/.deps"
cd "$tmp"
cat >src/app/preview_wbtest.mbt <<'MOON'
///|
priv struct PreviewProbe {
  id : UInt64
  mut calls : Int32
  releases : Array[UInt64]
}
///|
impl @layout.TextMeasurer for PreviewProbe with fn measure(self,text,_,_,_) {
  let id = if text == "甲" { 7UL } else {
    self.calls += 1
    if self.calls == 1 { self.id } else { 9UL }
  }
  @layout.TextMeasureResult::new(
    size=@layout.Size::new(16,20),
    first_baseline=16,
    line_count=1,
    shaped_text_id=@layout.ShapedTextId::from_u64(id),
  )
}
///|
impl @layout.TextMeasurer for PreviewProbe with fn release(self,id) {
  self.releases.push(id.to_u64())
}
///|
test "return nonempty unshareable temporary layout IDs before disposal or retry" {
  let mut failures = 0
  for retry in [false,true] {
    for id in [0UL,1UL,2147483647UL,2147483648UL,4294967297UL] {
      let app = mount(canvas,1,320,480,1).unwrap()
      let m : PreviewProbe = {id,calls:0,releases:[]}
      let leases : Array[Int32] = []
      let lease = fn(v : Int32) { leases.push(v) }
      let commits = Ref(0)
      let submit = fn(_ : Bytes) { commits.val += 1; true }
      assert_eq(app.canvas_input(1,CHART_TAG,0,13,0,0),1)
      assert_true(app.flush(m,submit,canvas_lease=lease))
      assert_eq(app.canvas_input(1,CAPTION_TAG,0,14,0,0),1)
      let valid = id==1UL || id==2147483647UL
      let accepted = app.flush(m,submit,canvas_lease=lease)
      assert_eq(accepted,valid)
      assert_eq(commits.val,if valid {2} else {1})
      if !valid { assert_eq(leases,[7]) }
      if retry { assert_true(app.flush(m,submit,canvas_lease=lease)) }
      assert_true(app.dispose(m,canvas_lease=lease))
      let expected : Array[UInt64] = []
      if id != 0UL { expected.push(id) }
      if retry && !valid { expected.push(9UL) }
      expected.push(7UL)
      let released = m.releases.map(v=>v.to_string()).join(",")
      let want = expected.map(v=>v.to_string()).join(",")
      let held = leases.map(v=>v.to_string()).join(",")
      println("id=\{id} accepted=\{accepted} retry=\{retry} releases=\{released} expected=\{want} holds=\{held}")
      if m.releases != expected { failures += 1 }
    }
  }
  println("preview checked=10 failures=\{failures}")
  assert_eq(failures,0)
}
MOON
bad=0
for target in native js wasm-gc; do
  code=0
  moon test --target "$target" src/app/preview_wbtest.mbt -v >run 2>&1 || code=$?
  echo "$target exit=$code"
  cat run
  if ((code)); then bad=1; fi
done
exit "$bad"
