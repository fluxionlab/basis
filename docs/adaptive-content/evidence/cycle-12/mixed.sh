#!/usr/bin/env bash
# Real accepted field geometry, with alternate orders, density and partial failures.
set -euo pipefail
export PATH="$HOME/.moon/bin:$PATH"
fixture=$(mktemp -d "$PWD/_build/focus-mixed.XXXXXX")
trap 'rm -rf "$fixture"' EXIT
cp -R src moon.mod moon.work README.mbt.md "$fixture/"
ln -s "$PWD/.deps" "$fixture/.deps"
cd "$fixture"
export TMPDIR="$fixture/_build/tmp"
mkdir -p "$TMPDIR"
cat > src/app/mixed_wbtest.mbt <<'MBT'
///|
test "portrait and landscape alternating image source and field" {
  let mut cases = 0
  let mut clipped = 0
  let mut rejected = 0
  for scale in [2.0, 2.625, 3.0] {
    for rank in [0, 1, 2] {
      for font in [1000, 1675, 2000] {
        for phase in 0..<5 {
          for fault in 0..<3 {
            let h = race_memory()
            let app = h.app
            assert_true(app.editor_viewport(390,844,scale,0,47,0,34,0) && h.tick())
            let list = app.editors.unwrap()
            let source = list.source
            let row = h.editor_at(rank).unwrap()
            let old = source.peek_at(6).unwrap()
            let input = { ..row.edit, focused:true, text:"甲🙂乙", start:1, end:3, version:1, }
            let check = fn() raise {
              let f = row.rect()
              let v = h.column.unwrap().rect
              let top = ((f.y() - h.offset.unwrap())*scale).round().to_int()
              let bottom = top + (f.height()*scale).round().to_int()
              let height = (v.height()*scale).round().to_int()
              assert_true(physical_equal(row,h.editors[row.tag]) && row.edit == input)
              assert_true(f.height() <= v.height())
              if top < 0 || bottom > height {
                println("clip scale=\{scale} rank=\{rank} font=\{font} phase=\{phase} fault=\{fault} field=\{top}..\{bottom} height=\{height}")
                clipped += 1
              }
            }
            let change = fn() raise {
              assert_true(app.editor_viewport(844,390,scale,47,0,47,21,if rank == 2 { 188 } else { 243 }))
              assert_true(h.edit(FontScale(font)))
            }
            let complete = h.request_picture(h.editor_at(0).unwrap().tag,5).unwrap()
            assert_true(h.tick())
            if phase == 0 { change(); assert_true(h.tick()) }
            assert_true(h.edit(Snapshot(row.tag,input)))
            if phase == 1 { change() }
            if phase != 2 {
              assert_true(h.tick())
              check()
            }
            if phase == 2 || phase == 3 { change() }
            if phase == 3 {
              assert_false(app.flush(h, bytes => h.apply(bytes,accept=() => false)))
              rejected += 1
            }
            let before = h.offset
            let rect = row.rect()
            assert_true(complete(h,288,96))
            if fault == 1 {
              source.set(6,source.peek_at(1).unwrap())
              assert_false(h.tick())
              rejected += 1
            } else if fault == 2 {
              source.set(6,old)
              assert_false(app.flush(h, bytes => h.apply(bytes,accept=() => false)))
              rejected += 1
            }
            if fault != 0 { assert_true(before == h.offset && row.rect() == rect) }
            assert_true(h.tick())
            check()
            if fault == 1 { source.set(6,old); assert_true(h.tick()); check() }
            if phase == 4 { change(); assert_true(h.tick()); check() }
            let first = h.editor_at(0).unwrap()
            assert_eq(first.key,1)
            let replace = h.request_picture(first.tag,6).unwrap()
            assert_true(h.tick())
            check()
            assert_true(replace(h,0,0) && h.tick())
            check()
            assert_true(app.editor_viewport(390,844,scale,0,47,0,34,0) && h.tick())
            check()
            let base = h.base
            assert_true(h.tick() && h.base == base)
            assert_true(h.close() && h.is_drained())
            cases += 1
          }
        }
      }
    }
  }
  println("mixed cases=\{cases} clipped=\{clipped} refusals=\{rejected}")
  assert_eq(cases,405)
  assert_eq(clipped,0)
}
MBT
for target in native js wasm-gc; do
  echo "$target"
  moon test --target "$target" src/app/mixed_wbtest.mbt -v
done
