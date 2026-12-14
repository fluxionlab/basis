#!/usr/bin/env bash
# Run after ensure-deps in the clean clone. Pass e220f74 for the pre-fix checkout.
set -euo pipefail
work=$(mktemp -d "$PWD/_build/accept8-cross.XXXXXX")
trap 'rm -rf "$work"' EXIT
git archive "${1:-HEAD}" src moon.mod moon.work README.mbt.md | tar -xf - -C "$work"
ln -s "$PWD/.deps" "$work/.deps"
cd "$work"
cat > src/app/accept8_wbtest.mbt <<'MBT'
///|
test "A5 rejected producer and candidate recovery with new host metrics and insertion" {
  let mut count = 0
  for prefix in 0..<3 {
    for delayed in [false, true] {
      for font in [1000, 2000] {
        for density in [1.0, 1.5, 3.0] {
          for height in [40, 64, 88] {
            for refused in 0..<3 {
              let app = mount(article, 17, 390, 844, 2).unwrap()
              let h = Memory::new(app, (_, s) => (4 * s, 1.5 * s, s))
              let source = app.editors.unwrap().source
              for i in 0..<prefix {
                ignore(source.splice(0, 0, inserted=[{ key: 65+i, text: "insert", }]))
              }
              assert_true(h.tick() && h.edit(Scroll(0)) && h.tick())
              let owner = h.editor_at(prefix).unwrap()
              let anchor = h.editor_at(prefix+1).unwrap()
              let next = h.editor_at(prefix+3).unwrap()
              let old = 98.0 + 48.0 * prefix.to_double()
              assert_true(h.edit(Request(owner.tag, 5)) && h.tick())
              assert_true(h.edit(Scroll(old)) && h.tick())
              let base = h.base
              app.rt.batch(() => {
                ignore(source.splice(0, 0, inserted=[{ key: 65, text: "dup", }]))
                source.set(prefix+4, { key: 4, text: "new fourth", })
                if prefix == 0 { source.set(0, { key: 1, text: "dup", }) }
              })
              if delayed { assert_false(h.tick()) }
              assert_true(app.editor_viewport(390, 844, density, 0, 47, 0, 34, 0))
              assert_true(h.edit(FontScale(font)))
              assert_true(h.edit(Decoded(owner.tag, 5, 80, height)) && h.edit(Accent))
              if !delayed { assert_false(h.tick()) }
              for _ in 0..<refused {
                assert_false(app.flush(h, bytes => h.apply(bytes, accept=() => false)))
              }
              assert_true(h.base == base && h.offset == Some(old) && h.picture.unwrap().token == 0)
              let extent = (if font == 2000 { 64.0 } else { 48.0 }) * (prefix+1).to_double() + height.to_double()
              for repair in [false, true] {
                if repair { ignore(source.splice(0, 1, inserted=[])) }
                assert_true(h.tick())
                assert_eq(h.picture.unwrap().token, 5)
                assert_eq(h.picture.unwrap().height, height.to_double())
                assert_eq(h.toolbar.unwrap().flags, 5)
                assert_true(h.toolbar.unwrap().permille == font)
                assert_eq(app.stat(28), 1)
                assert_true(physical_equal(owner, h.editors[owner.tag]))
                assert_true(physical_equal(anchor, h.editors[anchor.tag]))
                assert_true(physical_equal(next, h.editors[next.tag]))
                assert_eq(next.edit.text, if repair { "new fourth" } else { "行4·5" })
                assert_eq(anchor.rect().y(), extent)
                assert_eq(h.offset.unwrap(), extent + 10)
                let current = h.base
                assert_true(h.tick() && h.base == current)
              }
              assert_true(h.close() && h.is_drained())
              count += 1
            }
          }
        }
      }
    }
  }
  assert_eq(count, 324)
  println("A5: 324 input combinations, prefix 0..2, before/after source rejection, 3 densities, 2 font sizes, 3 image heights, 0..2 refusals")
}
MBT
for target in native js wasm-gc; do
  echo "$target"
  moon test --target "$target" ./src/app/accept8_wbtest.mbt -v
done
