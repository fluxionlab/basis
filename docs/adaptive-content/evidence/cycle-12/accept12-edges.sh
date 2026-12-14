#!/usr/bin/env bash
set -euo pipefail
root=$PWD
work=$(mktemp -d "$PWD/_build/edges12.XXXXXX")
cp -R src scripts moon.mod moon.work README.mbt.md "$work/"
ln -s "$root/.deps" "$work/.deps"
cd "$work"
export TMPDIR="$work/_build/tmp"
mkdir -p "$TMPDIR"
cat > src/app/edges_wbtest.mbt <<'MBT'
///|
test "C12 physical containment during size changes and refused delivery" {
  let mut runs = 0
  let mut failures = 0
  for scale in [1.5, 2.625, 3.0] {
    for font in [1250, 1501, 1850] {
      for position in [0,1,2] {
        for slack in [2,25,145] {
          for order in 0..<4 {
            let h = race_memory()
            let app = h.app
            assert_true(app.editor_viewport(390,844,2,0,47,0,34,0) && h.tick())
            let field = h.editor_at(position).unwrap()
            let edit = { ..field.edit, text:"甲🙂", start:1, end:3, version:1, focused:true, }
            assert_true(h.edit(Snapshot(field.tag,edit)) && h.tick())
            let deliver = h.request_picture(h.editor_at(0).unwrap().tag, 5).unwrap()
            assert_true(h.tick())
            let refused = fn() raise {
              let before = (field.rect(),h.offset,h.base)
              assert_false(app.flush(h,bytes => h.apply(bytes,accept=() => false)))
              assert_true(before == (field.rect(),h.offset,h.base))
            }
            if order == 0 { assert_true(deliver(h,288,96)); refused() }
            let row = 48.0.max(32.0 * font.to_double()/1000.0)
            let keyboard = 390.0 - ((2.0 * row * scale).round() + slack.to_double()) / scale
            assert_true(app.editor_viewport(844,390,scale,47,0,47,21,keyboard))
            assert_true(h.edit(FontScale(font)))
            if order == 1 { refused() }
            if order == 2 { assert_true(h.tick()) }
            if order != 0 { assert_true(deliver(h,288,96)) }
            if order != 1 { refused() }
            assert_true(h.tick())
            let base = h.base
            assert_true(h.tick() && base == h.base)
            assert_true(field.edit == edit && physical_equal(field,h.editors[field.tag]))
            let r = field.rect()
            let col = h.column.unwrap().rect
            let y = (r.y()*scale).round() - (h.offset.unwrap()*scale).round()
            let height = (r.height()*scale).round()
            let usable = (col.height()*scale).round()
            assert_true(height <= usable)
            if y < 0 || y + height > usable {
              println("cropped \{position} \{scale} \{font} \{slack} \{order} y=\{y} h=\{height} viewport=\{usable}")
              failures += 1
            }
            assert_true(h.close() && h.is_drained())
            runs += 1
          }
        }
      }
    }
  }
  println("C12: cases=\{runs} cropped=\{failures}")
  assert_eq(runs,324)
  assert_eq(failures,0)
}
MBT
for t in native js wasm-gc; do
    echo "$t"
    moon test --target "$t" src/app/edges_wbtest.mbt -v
done
# A second offset writer in its own function only when the picture is shown.
cat > src/app/shift.mbt <<'MBT'
///|
fn EditorWindow::shift(self : EditorWindow) -> Unit {
  if self.picture.wanted is Some(_) {
    self.offset = 0
  }
}
MBT
sed 's/^  window.width = app.width$/  window.shift(); window.width = app.width/' "$root/src/app/editor_window.mbt" >src/app/editor_window.mbt
rc=0
python3 scripts/check-editor-writer.py > fault.txt 2>&1 || rc=$?
echo "Independent writer, structural checker exit $rc"
test "$rc" = 1
grep 'Unknown editor offset use' fault.txt
rc=0
moon test --target native ./src/app/adaptive_wbtest.mbt -f 'A5 focused field fits*' -v >fault-run.txt 2>&1 || rc=$?
echo "Independent writer, geometry exit $rc"
test "$rc" = 2
grep 'A5 focused field fits.*failed:.*FAILED:' fault-run.txt
rm src/app/shift.mbt
cp "$root/src/app/editor_window.mbt" src/app/
python3 scripts/check-editor-writer.py
moon test --target native ./src/app/adaptive_wbtest.mbt -f 'A5 focused field fits*' -v
