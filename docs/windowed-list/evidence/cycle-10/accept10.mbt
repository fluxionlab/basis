///|
test "a retry that accepts a native callback during submission" {
  let mut failed = 0
  for n in window_sizes {
    for s in [2, 3] {
      for moving in [false, true] {
        for refusal in [false, true] {
          for early in [false, true] {
            let app = mount(rt => editor_fixture_root(rt, n), 17, 320, 120, s.to_double()).unwrap()
            let host = Memory::new(app, (_, _) => abort("unexpected shaping"))
            assert_true(host.tick())
            let key = if moving { 2 } else { 3 }
            let tag = host.editor_at(key - 1).unwrap().tag
            if !moving {
              assert_true(host.edit(Scroll(120)))
              assert_true(host.edit(Snapshot(tag, b_snapshot(1))) && host.tick())
            }
            assert_true(editor_fixture_action(app, if moving { 128 } else { 101 }))
            if refusal {
              assert_false(app.flush(host, bytes => host.apply(bytes, accept=() => false)))
            }
            let next = { ..b_snapshot(4), text: "新", focused: !moving, }
            if early { assert_true(host.edit(Snapshot(tag, next))) }
            assert_true(app.flush(host, bytes => host.apply(bytes, accept=() => {
              early || host.edit(Snapshot(tag, next))
            })))
            let queued = app.stat(16)
            assert_true(host.tick() && host.tick())
            let offset = host.editor_offset().unwrap()
            let reported = app.editors.unwrap().window.unwrap().reported
            let first = app.stat(40)
            if moving {
              assert_true(host.edit(Scroll(n.to_double() * 48.25 - 120)) && host.tick())
            }
            let (_, _, restored) = app.editor_snapshot(key).unwrap()
            let shown = host.editors.values().any(view => view.key == key && view.edit == next)
            let pass = restored == next && shown && (moving || offset == 170)
            println("n=\{n} scale=\{s} moved=\{moving} refused=\{refusal} early=\{early} queued=\{queued} offset=\{offset} reported=\{reported} first=\{first} restored=\{restored.text} version=\{restored.version} shown=\{shown} pass=\{pass}")
            if !pass { failed += 1 }
            assert_true(host.close() && host.is_drained())
          }
        }
      }
    }
  }
  assert_eq(failed, 0)
}
