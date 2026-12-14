#!/usr/bin/env bash
# Run at the checkout root after ensure-deps.sh
set -eu
root=$PWD
dir=$(mktemp -d "$PWD/_build/c9-probe.XXXXXX")
cp -R moon.mod moon.work README.mbt.md src "$dir"
ln -s "$root/.deps" "$dir/.deps"
cd "$dir"
export TMPDIR="$PWD/_build/tmp"
mkdir -p "$TMPDIR"
cat > src/app/mix_wbtest.mbt <<'MBT'
///|
test "A6 rejected removal and a request from the old control" {
  let mut count = 0
  let mut contaminated = 0
  let mut stranded = 0
  let mut placeholder = 0
  let mut rollbacks = 0
  for mode in 0..<6 {
    for prior in 0..<4 {
      for early in [true,false] {
        for broken in [false,true] {
          for refuse_again in [false,true] {
            if refuse_again && mode == 0 { continue }
            let h = race_memory()
            let app = h.app
            assert_true(app.editor_viewport(390,844,2,0,47,0,34,0) && h.tick())
            let list = app.editors.unwrap().source
            let saved = list.peek_at(0).unwrap()
            if mode == 5 {
              list.clear()
              assert_true(app.editor_branch(Some(saved)) && h.tick())
            }
            let tag = h.editor_at(0).unwrap().tag
            if prior > 0 {
              let first = h.request_picture(tag,5).unwrap()
              assert_true(h.tick())
              if prior > 1 {
                assert_true(first(h,80,64))
                if prior == 3 {
                  assert_false(app.flush(h, bytes => h.apply(bytes, accept=() => false)))
                } else {
                  assert_true(h.tick())
                }
              }
            }
            match mode {
              0 => assert_true(h.edit(Scroll(861)))
              1 => assert_true(editor_fixture_action(app,19))
              2 => list.set(0,{key:33,text:"new"})
              3 => list.clear()
              5 => assert_true(app.editor_branch(None))
              _ => list.replace_data([{key:33,text:"new"}])
            }
            let called = Ref(0)
            assert_false(app.flush(h, bytes => h.apply(bytes, accept=() => { called.val += 1; false })))
            assert_eq(called.val,1)
            assert_eq(h.editor_at(0).unwrap().tag,tag)
            let old = h.request_picture(tag,6)
            match mode {
              0 => assert_true(h.edit(Scroll(0)))
              1 => assert_true(editor_fixture_action(app,130))
              2 => list.set(0,saved)
              5 => assert_true(app.editor_branch(Some(saved)))
              _ => list.replace_data([saved])
            }
            let deliver = fn() {
              old is Some(done) && (if broken { done(h,0,0) } else { done(h,80,88) })
            }
            let before = early && deliver()
            if refuse_again {
              assert_false(app.flush(h, bytes => h.apply(bytes, accept=() => false)))
            }
            assert_true(h.tick())
            let next = h.editor_at(0).unwrap().tag
            assert_eq(h.editor_at(0).unwrap().key,1)
            let after = !early && deliver()
            let base = h.base
            assert_true(h.tick())
            let pending = app.stat(46)
            let wanted = app.stat(47)
            let token = h.picture.map(pic => pic.token).unwrap_or(0)
            let height = h.picture.map(pic => pic.height).unwrap_or(0)
            if prior == 0 && !broken && !refuse_again {
              println("mode=\{mode} early=\{early} tag=\{tag}->\{next} request=\{old is Some(_)} before=\{before} after=\{after} pending=\{pending} wanted=\{wanted} shown=\{token} height=\{height}")
            }
            if mode == 0 {
              assert_true(tag == next && (before || after) && pending == 0 && token == (if broken { 0 } else { 6 }))
              rollbacks += 1
            } else {
              assert_not_eq(tag,next)
              if token == 6 || wanted == 6 { contaminated += 1 }
              if pending == 6 { stranded += 1 }
              if token == 0 && pending == 0 && height != 0 { placeholder += 1 }
              assert_true(!after && base == h.base)
            }
            let fresh = h.request_picture(next,7).unwrap()
            assert_true(fresh(h,80,64) && h.tick())
            assert_true(app.stat(46) == 0 && h.picture is Some(p) && p.token == 7 && p.height == 64 && p.tag == next)
            assert_true(h.close() && h.is_drained())
            count += 1
          }
        }
      }
    }
  }
  println("total=\{count} valid-rollbacks=\{rollbacks} wrong-image=\{contaminated} stuck-pending=\{stranded} old-placeholder-only=\{placeholder}")
  assert_eq(contaminated+stranded+placeholder,0)
}
MBT
result=0
for target in native js wasm-gc; do
    echo "target=$target"
    moon test --target "$target" src/app/mix_wbtest.mbt -v || result=$?
done
exit "$result"
