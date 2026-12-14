#!/usr/bin/env bash
# Probe callbacks copied by native hosts and callbacks enqueued in place.
set -eu
export PATH="$HOME/.moon/bin:$PATH"
run=$(mktemp -d "$PWD/_build/n2-probe.XXXXXX")
export TMPDIR="$run"
cp -R src moon.mod moon.work README.mbt.md "$run/"
ln -s "$PWD/.deps" "$run/.deps"
cd "$run"
cat > src/app/modal_probe_wbtest.mbt <<'MOON'
///|
test "the published detail alone can reserve a callback, not a hidden opener" {
  for push in [false, true] {
    for accepted in [false, true] {
      for copied in [false, true] {
        let app = mount(article, 17, 390, 844, 2).unwrap()
        let h = Memory::new(app, (_, _) => (64, 24, 16), haptics=true)
        assert_true(h.tick() && h.edit(Activate) && h.tick())
        let open : EditorEvent = OpenDrawer(1)
        if push {
          assert_true(h.edit(open))
        } else {
          assert_true(h.edit(BackStart(1,1)) && h.edit(BackCommit(1,1)))
        }
        let count = app.sequence + 1
        let sent = Ref(false)
        assert_eq(app.flush(h, bytes => {
          if !copied { sent.val = h.edit(open) }
          h.apply(bytes, accept=() => accepted)
        }, copied=() => if copied { 1 } else { 0 }), accepted)
        if copied {
          sent.val = app.enqueue(open.encode(17, count), from_submit=true)
        }
        assert_true(sent.val && app.sequence == count && app.copied == 0)
        assert_true(h.tick() && h.tick())
        assert_eq(app.base, 3)
        if push {
          assert_eq(h.drawer(), Some((2, 0.0)))
          assert_false(h.edit(OpenDrawer(2)) || h.edit(open))
          assert_true(h.edit(BackStart(2,1)) && h.edit(BackCommit(2,1)) && h.tick())
          assert_eq(app.stat(53), 1)
          assert_eq(app.stat(48), 2)
        } else {
          assert_eq(app.stat(53), 0)
          assert_eq(app.stat(48), 1)
        }
        assert_true(h.feedback == 1 && h.close() && h.is_drained())
        println("push=\{push} accepted=\{accepted} copied=\{copied} drained=1")
      }
    }
  }
}
MOON
for target in native js wasm-gc; do
    echo "target=$target"
    moon test --target "$target" ./src/app/modal_probe_wbtest.mbt -v
done
