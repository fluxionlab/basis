#!/usr/bin/env bash
# After ensure-deps.sh, run from repository root with MoonBit on PATH.
set -euo pipefail
root=$PWD
study=$(mktemp -d "$PWD/_build/accept10-mix.XXXXXX")
cp -R moon.mod moon.work README.mbt.md src "$study"
ln -s "$root/.deps" "$study/.deps"
cd "$study"
export TMPDIR="$PWD/_build/tmp"
mkdir -p "$TMPDIR"
cat > src/app/mix_wbtest.mbt <<'MBT'
///|
test "A6 refused eviction before a rejected removal" {
  let mut n = 0
  for history in 0..<3 {
    for phase in 0..<3 {
      for broken in [false,true] {
        for recovery in 0..<4 {
          let h = race_memory()
          let app = h.app
          assert_true(app.editor_viewport(390,844,2,0,47,0,34,0) && h.tick())
          let tag = h.editor_at(0).unwrap().tag
          if history != 0 {
            let prev = h.request_picture(tag,5).unwrap()
            if history == 2 { assert_true(prev(h,80,64)) }
            assert_true(h.tick())
          }
          let original = h.picture
          let old_base = h.base
          let refused = fn() raise {
            let calls = Ref(0)
            assert_false(app.flush(h,bytes => h.apply(bytes,accept=() => {
              calls.val += 1
              false
            })))
            assert_eq(calls.val,1)
            assert_true(old_base == h.base && original == h.picture && tag == h.editor_at(0).unwrap().tag)
          }
          assert_true(h.edit(Scroll(861)))
          refused()
          let pending = h.request_picture(tag,6).unwrap()
          let complete = fn() { if broken { pending(h,0,0) } else { pending(h,80,88) } }
          if phase == 0 { assert_true(complete()) }
          if phase == 1 { refused() }
          if phase == 2 { refused(); assert_true(complete()) }
          assert_true(editor_fixture_action(app,19))
          refused()
          let stale = fn() raise {
            let seq = app.sequence
            assert_false(complete())
            assert_true(h.request_picture(tag,7) is None)
            assert_true(app.sequence == seq && app.stat(46) == 0 && app.stat(47) == 0)
          }
          stale()
          assert_true(editor_fixture_action(app,130))
          if recovery == 0 { assert_true(h.edit(Scroll(0))) }
          refused()
          stale()
          if recovery == 1 {
            assert_true(h.edit(Scroll(0)))
            refused()
            stale()
          }
          if recovery != 3 {
            assert_true(h.tick())
            if recovery == 2 { assert_true(h.edit(Scroll(0)) && h.tick()) }
            let next = h.editor_at(0).unwrap()
            assert_true(next.key == 1 && next.tag != tag && h.picture is None && next.rect().y() == 0)
            stale()
            assert_false(h.edit(Decoded(next.tag,6,80,88)))
            assert_true(h.request_picture(next.tag,6) is None)
            let fresh = h.request_picture(next.tag,7).unwrap()
            assert_false(complete())
            assert_true(fresh(h,80,64))
            let base = h.base
            assert_true(h.tick() && h.tick() && h.base == base + 1)
            assert_true(h.picture is Some(p) && p.token == 7 && p.tag == next.tag && p.height == 64)
          }
          assert_true(h.close() && h.is_drained() && !complete())
          n += 1
        }
      }
    }
  }
  assert_eq(n,72)
  println("refused eviction then removal, remount or close: \{n} passed")
}
MBT
for target in native js wasm-gc; do
  moon test --target "$target" src/app/mix_wbtest.mbt -v
done
# Independent fault: allowing a request from a replaced tag if any new
# row with key 1 is visible. A removed key alone still fails admission.
sed 's/row.key == 1 \&\& row.tag == tag/row.key == 1/' "$root/src/app/editor.mbt" > src/app/editor.mbt
status=0
moon test --target native src/app/adaptive_wbtest.mbt -f 'Rejected removal gates*' -v > mutation.log 2>&1 || status=$?
echo "ignore replacement tag: exit $status"
test "$status" == 2
grep 'Rejected removal gates.*failed:.*FAILED:' mutation.log
cp "$root/src/app/editor.mbt" src/app/
moon test --target native src/app/adaptive_wbtest.mbt -f 'Rejected removal gates*' -v
