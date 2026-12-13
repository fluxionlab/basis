#!/usr/bin/env bash
# Re-run in a checkout with ensure-deps.sh completed.
set -eu
root=$PWD
dir=$(mktemp -d "$root/_build/accept11.XXXXXX")
cp -R src moon.mod moon.work README.mbt.md "$dir/"
ln -s "$root/.deps" "$dir/.deps"
cd "$dir"
export TMPDIR="$dir/_build/tmp"
mkdir -p "$TMPDIR"
cat > src/app/focus_wbtest.mbt <<'MBT'
///|
test "AC11 focused field fits the unobscured column" {
  let mut cases = 0
  let mut hidden = 0
  let mut total = 0
  for key in [1,2,3] {
    for late in [false,true] {
      let mut failed = 0
      let mut denied = 0
      let mut retry = 0
      let mut clipped = 0
      for kb in [0,180,198,199,224,250] {
        for scale in [1000,2000] {
          for height in [0,64,88,96] {
            for reject in [false,true] {
              if reject && height == 0 { continue }
              let h = race_memory()
              let app = h.app
              assert_true(app.editor_viewport(390,844,2,0,47,0,34,0) && h.tick())
              let deliver = h.request_picture(h.editor_at(0).unwrap().tag,5).unwrap()
              assert_true(h.tick())
              let focus = h.editor_at(key-1).unwrap()
              let finish = fn() raise {
                let width = if height == 96 { 288 } else if height == 0 { 0 } else { 80 }
                assert_true(deliver(h,width,height))
                if reject {
                  let before = h.offset
                  let prior = focus.rect()
                  assert_false(app.flush(h, bytes => h.apply(bytes,accept=() => false)))
                  assert_true(h.offset == before && focus.rect() == prior)
                }
                assert_true(h.tick())
              }
              if !late { finish() }
              assert_true(h.edit(Snapshot(focus.tag,{..focus.edit,focused:true,version:1,})))
              assert_true(h.edit(FontScale(scale)) && h.tick())
              assert_true(app.editor_viewport(844,390,2,47,0,47,21,kb.to_double()) && h.tick())
              if late { finish() }
              assert_true(h.tick())
              let view = h.column.unwrap().rect
              let offset = h.offset.unwrap()
              let rect = focus.rect()
              assert_true(focus.edit.focused && physical_equal(focus,h.editors[focus.tag]))
              assert_true(rect.height() <= view.height())
              if rect.y() < offset || rect.y()+rect.height() > offset+view.height() {
                if rect.y() >= offset+view.height() { hidden += 1 }
                if reject { retry += 1 }
                if height == 0 { failed += 1 }
                if kb == 0 { denied += 1 }
                clipped += 1
                total += 1
              }
              cases += 1
              assert_true(h.close() && h.is_drained())
            }
          }
        }
      }
      println("AC11 key=\{key} late=\{late} clipped=\{clipped}/84 afterReject=\{retry} failedImage=\{failed} noKeyboard=\{denied}")
    }
  }
  println("AC11 cases=\{cases} entirelyHidden=\{hidden} clipped=\{total}")
  assert_eq(total,0)
}
MBT
rc=0
for target in native js wasm-gc; do
    echo "$target"
    moon test --target "$target" src/app/focus_wbtest.mbt -v || rc=$?
done
exit "$rc"
