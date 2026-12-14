#!/usr/bin/env bash
set -euo pipefail
dir=$(mktemp -d "$PWD/_build/c8-suffix.XXXXXX")
trap 'rm -rf "$dir"' EXIT
cp -R src moon.mod moon.work README.mbt.md "$dir/"
ln -s "$PWD/.deps" "$dir/.deps"
cd "$dir"
cat >src/app/suffix_wbtest.mbt <<'MBT'
///|
test "valid host updates while the producer holds an unresolved dirty span" {
  let mut runs = 0
  for scale in [1.0, 1.5, 2.0, 3.0] {
    for height in [40, 64, 88] {
      for faults in [1, 2] {
        for refusals in 0..<3 {
          let app = mount(article, 17, 390, 844, scale).unwrap()
          let h = Memory::new(app, (_, size) => (4 * size, 1.5 * size, size))
          assert_true(app.editor_viewport(390, 844, scale, 0, 47, 0, 34, 0) && h.tick())
          let row = h.editor_at(0).unwrap()
          let next = h.editor_at(1).unwrap()
          let held = h.editor_at(8).unwrap()
          let source = app.editors.unwrap().source
          let fourth = source.peek_at(3).unwrap()
          let twelfth = source.peek_at(11).unwrap()
          assert_true(h.edit(Request(row.tag, 5)) && h.tick())
          assert_true(h.edit(Scroll(98)) && h.tick())
          let base = h.base
          // A valid new value at a DIFFERENT index must stay pending. The
          // eventual repair will touch only the broken key, not row nine.
          app.rt.batch(() => {
            source.set(3, { key: 2, text: "duplicate", })
            source.set(8, { key: 9, text: "new ninth", })
          })
          assert_false(h.tick())
          assert_true(h.edit(Decoded(row.tag, 5, 80, height)))
          if faults == 2 {
            source.set(11, { key: 0, text: "invalid", })
            assert_false(h.tick())
          }
          assert_eq(app.stat(28), faults)
          for _ in 0..<refusals {
            assert_false(app.flush(h, bytes => h.apply(bytes, accept=() => false)))
            assert_true(h.picture.unwrap().token == 0 && h.base == base && h.offset == Some(98))
          }
          assert_true(h.tick())
          assert_eq(app.stat(28), faults)
          assert_true(h.base == base + 1 && held.edit.text == "行9·5")
          for repaired in [false, true] {
            if repaired {
              app.rt.batch(() => {
                source.set(3, fourth)
                if faults == 2 { source.set(11, twelfth) }
              })
              assert_true(h.tick())
              assert_eq(held.edit.text, "new ninth")
            }
            assert_true(h.picture is Some(p) && p.tag == row.tag && p.token == 5 && p.height == height.to_double())
            assert_true(physical_equal(held, h.editor_at(8).unwrap()))
            assert_eq(next.rect().y() - h.offset.unwrap(), -10.0)
            assert_eq(h.offset.unwrap(), 58 + height.to_double())
            assert_eq(app.stat(40), 2)
            let stable = h.base
            assert_true(h.tick() && h.base == stable)
          }
          assert_true(h.close() && h.is_drained())
          runs += 1
        }
      }
    }
  }
  assert_eq(runs, 72)
  println("72 cases: preserved unapplied edits through 1-2 invalid batches and 0-2 refused submissions")
}
MBT
for target in native js wasm-gc; do
    echo "$target"
    moon test --target "$target" src/app/suffix_wbtest.mbt -v
done
