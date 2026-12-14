set -eu
dir=$(mktemp -d "$PWD/_build/accept8-probe.XXXXXX")
cp -R src moon.mod moon.work README.mbt.md "$dir/"
ln -s "$PWD/.deps" "$dir/.deps"
cd "$dir"
cat > src/app/accept8_wbtest.mbt <<'MOON'
///|
test "two uncertain handovers after a horizontal or vertical drag" {
  let mut cases = 0
  for drawer in [false,true] {
    for action in 0..<4 {
      for transient in 0..<3 {
        for final_close in [false,true] {
          let app = mount(article, 6, 390,844,2).unwrap()
          let h = Memory::new(app, (_,_) => (64,24,16), haptics=true)
          assert_true(app.editor_viewport(390,844,2,0,47,0,34,0) && h.tick())
          let edit : Editing = {text:"中🙂文",start:1,end:3,marked_start:-1,marked_end:-1,version:1,focused:true}
          let tag = h.editor_at(2).unwrap().tag
          assert_true(h.edit(Snapshot(tag,edit)) && h.tick() && h.edit(Move(tag,3)) && h.tick() && h.edit(Scroll(48)) && h.tick())
          let s = app.stat(11)
          let current = if drawer {2} else {1}
          assert_true(h.edit(Activate) && h.tick())
          if drawer {assert_true(h.edit(OpenDrawer(1)) && h.tick())}
          let d0 = app.stat(51)
          let d1 = app.stat(52)
          let sh0 = app.stat(57)
          let sh1 = app.stat(58)
          assert_true(h.edit(BackStart(current,1)) && h.edit(BackProgress(current,1,0.5)) && h.tick())
          assert_true(app.editor_viewport(844,390,2,47,0,47,21,120) && h.tick())
          if drawer {
            assert_eq(h.drawer(),Some((2,135.0)))
          } else {
            assert_eq(h.preview_translation(),422.0)
          }
          if action == 1 {assert_true(h.edit(BackCancel(current,1)))}
          if action >= 2 {assert_true(h.edit(BackCommit(current,1)))}
          if action == 3 {
            assert_false(app.flush(h,b => h.apply(b, accept=() => false)))
          }
          let m = h.reconnect(7,844,390,2).unwrap()
          assert_true(h.is_drained() && h.feedback == 0)
          if transient == 1 { assert_false(app.flush(m,b => m.apply(b, accept=() => false))) }
          if transient == 2 {
            assert_true(m.tick() && m.edit(BackStart(current,1)) && m.edit(BackCommit(current,1)))
          }
          let r = m.reconnect(8,390,844,2).unwrap()
          assert_true(m.is_drained() && m.feedback == 0)
          assert_true(app.editor_viewport(390,844,2,0,47,0,34,0) && r.tick())
          assert_eq(r.preview(),Some((1,0,0.0,"中🙂文")))
          assert_true(r.editor_at(3).unwrap().edit == edit && r.editor_at(3).unwrap().tag == tag && r.offset == Some(48.0))
          assert_true(app.stat(11) == s+current && app.stat(51)==d0 && app.stat(52)==d1 && app.stat(57)==sh0 && app.stat(58)==sh1 && app.stat(50)==0)
          assert_true(r.edit(BackStart(current,1)) && r.tick())
          for g in [6,7] {
            let e: EditorEvent = BackCommit(current,1)
            assert_false(app.enqueue(e.encode(g,app.sequence+1)))
          }
          assert_true(r.tick() && app.stat(54) == 1 && app.stat(53)==current && r.feedback==0)
          if final_close {
            assert_true(r.edit(BackCommit(current,1)) && r.tick())
            assert_true(r.feedback == 1 && app.stat(11)==s+current-1 && app.stat(50)==1)
          }
          assert_true(r.close() && r.is_drained() && app.stat(49)==current && app.rt.diagnostics().is_clean() && app.tree.diagnostics().is_clean())
          cases += 1
        }
      }
    }
  }
  assert_eq(cases,48)
  println("double handover checked=\{cases}")
}
MOON
for target in native js wasm-gc; do
   echo "target=$target"
   moon test --target "$target" ./src/app/accept8_wbtest.mbt -v
done
