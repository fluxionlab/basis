#!/usr/bin/env bash
set -euo pipefail
export PATH="$HOME/.moon/bin:$PATH" TMPDIR="$PWD/_build/tmp"
mkdir -p "$TMPDIR"
work=$(mktemp -d "$PWD/_build/window-s4a.XXXXXXXX")
trap 'rm -rf "$work"' EXIT
cp -R src moon.mod moon.work README.mbt.md "$work/"
ln -s "$PWD/.deps" "$work/.deps"
sed -n '/^W3 baseline exit 2$/,$p' docs/windowed-list/evidence/cycle-7/accept.txt | sed '1d' > "$work/src/app/verify_w3_wbtest.mbt"
cat >> "$work/src/app/verify_w3_wbtest.mbt" <<'MBT'

///|
/// Scan all slots with each initially materialized key. Use integer half-
/// point edges and the producer's array, independently of the sparse index.
test "move a composing editor across every slot at three viewport positions" {
  let mut frames = 0
  let mut peak = 0
  let mut nodes = 0
  for density in [2, 3] {
    let scale = density.to_double()
    for k in 1..<=4 {
      let app = mount(rt => editor_fixture_root(rt, 32), 17, 320, 120, scale).unwrap()
      let host = Memory::new(app, (_, _) => abort("measure"))
      let source = app.editors.unwrap().source
      assert_true(host.tick())
      let original = host.editor_at(k-1).unwrap()
      let tag = original.tag
      assert_true(host.edit(Snapshot(tag,b_snapshot(2))) && host.tick())
      let mut from = k - 1
      for y in [0,483,1424] {
        for step in 0..<64 {
          let to = if step < 32 { step } else { 63-step }
          source.reposition(from,to)
          from = to
          assert_true(host.edit(Scroll(y.to_double())) && host.tick())
          assert_true(editor_fixture_action(app,90))
          let keys = source.peek_array().map(item => item.key)
          let mut total = 0
          let mut first = -1
          let mut last = -1
          let mut top = 0
          for i,key in keys {
            total += if key % 2 == 1 { 96 } else { 97 }
            let bottom = (total*density + 1)/2
            if bottom > y*density && top < (y+120)*density {
              if first < 0 { first = i }
              last = i
            }
            top = bottom
          }
          let mut cursor = 0
          let mut gaps = 0
          let mut skipped = false
          for i,key in keys {
            if (i >= first-1 && i <= last+1) || key == k {
              let view = host.editor_at(cursor).unwrap()
              assert_eq(view.key,key)
              if key == k {
                assert_true(physical_equal(original,view))
                assert_true(view.tag == tag && view.edit == b_snapshot(2))
              } else {
                assert_false(view.edit.focused)
              }
              skipped = false
              cursor += 1
            } else if !skipped {
              gaps += 1
              skipped = true
            }
          }
          assert_eq(app.stat(40),keys[first])
          assert_eq(host.order.length(),cursor)
          assert_eq(host.editors.length(),cursor)
          assert_eq(app.stat(39),gaps)
          assert_eq(app.tree.node_count(),cursor + gaps + 1)
          assert_eq(app.stat(17)-app.stat(29),cursor)
          assert_true(gaps <= 3 && cursor <= 7)
          peak = peak.max(app.stat(37))
          nodes = nodes.max(app.stat(38))
          frames += 1
        }
      }
      assert_eq(host.measured,0)
      assert_true(host.close() && host.is_drained())
    }
  }
  assert_eq(frames,1536)
  assert_true(peak <= 7 && nodes <= 11)
  println("Focus matrix frames=\{frames} peak=\{peak} nodes=\{nodes}")
}
MBT
cd "$work"
for target in native js wasm-gc; do
    moon test src/app/verify_w3_wbtest.mbt --target "$target" -v
done
