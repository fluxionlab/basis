#!/usr/bin/env bash
# Extra terminal replays in an isolated source tree, no changes to project tests.
set -eu
export PATH="$HOME/.moon/bin:$PATH"
dir=$(mktemp -d "$PWD/_build/n3-extra.XXXXXX")
export TMPDIR="$dir"
cp -R src moon.mod moon.work README.mbt.md "$dir/"
ln -s "$PWD/.deps" "$dir/.deps"
cd "$dir"
cat > src/app/interleaving_wbtest.mbt <<'MOON'
///|
test "submit-time repeats, accepted and refused, cannot terminate another page or change editing" {
  let mut cases = 0
  for drawer in [false, true] {
    for accepted in [false, true] {
      for copied in [false, true] {
        for phase in 0..<4 {
          let app = mount(article, 17, 390, 844, 2).unwrap()
          let h = Memory::new(app, (_, _) => (64, 24, 16), haptics=true)
          assert_true(app.editor_viewport(390, 844, 2, 0, 47, 0, 34, 0) && h.tick())
          let field = h.editor_at(2).unwrap()
          let value : Editing = { text:"中🙂文", version:1, start:1, end:3, marked_start:-1, marked_end:-1, focused:true }
          assert_true(h.edit(Snapshot(field.tag, value)) && h.edit(Move(field.tag, 3)) &&
            h.edit(Scroll(48)) && h.edit(Activate) && h.tick())
          if drawer { assert_true(h.edit(OpenDrawer(1)) && h.tick()) }
          let top = if drawer { 2 } else { 1 }
          assert_eq(app.stat(53),top)
          assert_true(h.edit(BackStart(top,5)) && h.edit(BackProgress(top,5,1.0)) && h.tick())
          let base = app.base
          let scopes = app.stat(11)
          let node = app.stat(1000+512*3+4)
          let scope = if drawer { app.stat(57) } else { app.stat(51) }
          let stale : EditorEvent = match phase {
            0 => BackStart(top,5)
            1 => BackProgress(top,5,0.0)
            2 => BackCancel(top,5)
            _ => BackCommit(top,5)
          }
          assert_true(h.edit(BackCommit(top,5)))
          let seq = app.sequence + 1
          let sent = Ref(false)
          let published = app.flush(h, bytes => h.apply(bytes, accept=() => {
            if !copied { sent.val = h.edit(stale) }
            accepted
          }), copied=() => if copied { 1 } else { 0 })
          assert_eq(published, accepted)
          if copied { sent.val = app.enqueue(stale.encode(17, seq), from_submit=true) }
          assert_true(sent.val && app.sequence == seq && app.copied == 0 && app.stat(16) == 1)
          if !accepted {
            assert_true(h.feedback == 0 && app.base == base && app.stat(11) == scopes &&
              app.stat(49) == 0 && app.stat(53) == top && app.stat(54) == 5)
            assert_eq(if drawer { app.stat(57) } else { app.stat(51) }, scope)
            // A second refusal after the stale input was drained.
            assert_false(app.flush(h, bytes => h.apply(bytes, accept=() => false)))
            assert_true(h.feedback == 0 && app.base == base && app.stat(11) == scopes &&
              app.stat(49) == 0 && app.stat(53) == top && app.stat(54) == 5)
          }
          assert_true(h.tick() && h.tick() && app.stat(16) == 0 && app.base == base+1)
          assert_true(app.stat(11) == scopes-1 && app.stat(49) == 1 && h.feedback == 1)
          assert_eq(app.stat(53),top-1)
          if drawer {
            // Retry the old start on the surviving page as well.
            assert_true(h.edit(BackStart(1,5)) && h.edit(BackCommit(1,5)) && h.tick())
            assert_eq(app.stat(53), 1)
            assert_true(h.edit(BackStart(1,6)) && h.edit(BackCommit(1,6)) && h.tick())
          }
          assert_eq(app.stat(53), 0)
          assert_eq(app.stat(50), top)
          assert_true(h.feedback == top && app.stat(49) == top)
          assert_true(physical_equal(h.editor_at(3).unwrap(), field) && field.edit == value)
          assert_true(app.editor_snapshot(3).unwrap().2 == value && app.stat(1000+512*3+4) == node)
          assert_eq(h.offset,Some(48.0))
          assert_true(h.close() && h.is_drained() && app.rt.diagnostics().is_clean() &&
            app.tree.diagnostics().is_clean())
          cases += 1
        }
      }
    }
  }
  assert_eq(cases,32)
  println("terminal repeats passed=\{cases}")
}
MOON
for backend in native js wasm-gc; do
    echo "target=$backend"
    moon test --target "$backend" ./src/app/interleaving_wbtest.mbt -v
done
