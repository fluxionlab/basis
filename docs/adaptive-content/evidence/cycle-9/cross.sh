#!/usr/bin/env bash
# Extra in-memory checks on equal numeric identities, with the stale call
# landing before the current completion, before commit, or after close.
set -euo pipefail
root="$PWD"
dir=$(mktemp -d "$PWD/_build/s6-cross.XXXXXX")
trap 'rm -rf "$dir"' EXIT
mkdir -p "$dir/_build/tmp"
export TMPDIR="$dir/_build/tmp"
cp -R moon.mod moon.work README.mbt.md src "$dir/"
ln -s "$root/.deps" "$dir/.deps"
cd "$dir"
cat > src/app/extra_race_wbtest.mbt <<'MBT'
///|
test "A6 equal tag interleavings" {
  let mut count = 0
  for reconnect in [false, true] {
    for bad in [false, true] {
      for early in [false, true] {
        for refusals in 0..<=2 {
          for phase in 0..<=4 {
            let h = race_memory()
            let app = h.app
            assert_true(app.editor_viewport(390,844,2,0,47,0,34,0) && h.tick())
            let tag = h.editor_at(0).unwrap().tag
            let stale = h.request_picture(tag,5).unwrap()
            assert_true(h.tick())
            let current = if reconnect {
              let next = h.reconnect(18,390,844,2).unwrap()
              assert_true(h.is_drained() && app.editor_viewport(390,844,2,0,47,0,34,0) && next.tick())
              next
            } else {
              h
            }
            assert_eq(current.editor_at(0).unwrap().tag,tag)
            let id = if reconnect { 5 } else { 6 }
            let valid = current.request_picture(tag,id).unwrap()
            let wrong = fn() {
              let seq = app.sequence
              let pending = app.stat(46)
              let wanted = app.stat(47)
              let shown = current.picture
              let ok = if bad { stale(current,0,0) } else { stale(current,80,64) }
              !ok && app.sequence == seq && pending == app.stat(46) && wanted == app.stat(47) && current.picture == shown
            }
            if phase == 0 { assert_true(wrong()) }
            if !early { assert_true(current.tick()) }
            if phase == 1 { assert_true(wrong()) }
            assert_true(app.stat(46) == id && valid(current,80,88))
            if phase == 2 { assert_true(wrong()) }
            let base = current.base
            for _ in 0..<refusals {
              assert_false(app.flush(current, bytes => current.apply(bytes,accept=() => false)))
              assert_true(app.base == base && current.base == base && app.stat(47) == id)
              assert_true(current.picture is Some(pic) && pic.token == 0 && pic.height == 40)
            }
            if phase == 3 { assert_true(wrong()) }
            assert_true(current.tick() && current.base == base+1 && app.stat(46) == 0)
            assert_true(current.picture is Some(pic) && pic.token == id && pic.height == 88)
            assert_true(current.tick() && current.base == base+1)
            assert_true(current.close() && current.is_drained())
            if phase == 4 {
              assert_false(if bad { stale(current,0,0) } else { stale(current,80,64) })
              assert_true(current.is_drained())
            }
            count += 1
          }
        }
      }
    }
  }
  assert_eq(count,120)
  println("same-tag stale callbacks: \{count} cases, pending, wanted, accepted, retry and exit checked")
}
MBT
for backend in native js wasm-gc; do
  moon test --target "$backend" src/app/extra_race_wbtest.mbt -v
done
