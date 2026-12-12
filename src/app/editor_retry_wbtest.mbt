///|
test "refused scroll leaves the displayed editor live for a newer input" {
  for focus in [false, true] {
    let app = mount(rt => editor_fixture_root(rt, 32), 17, 320, 120, 2).unwrap()
    let host = Memory::new(app, (_, _) => abort("unexpected shaping"))
    assert_true(host.tick())
    let view = host.editor_at(1).unwrap()
    let tag = view.tag
    assert_true(host.edit(Scroll(482.5)))
    assert_false(
      app.flush(host, bytes => host.apply(bytes, accept=() => false)),
    )
    assert_true(physical_equal(host.editor_at(1).unwrap(), view))
    let next = { ..b_snapshot(4), text: "新", focused: focus, }
    assert_true(host.edit(Snapshot(tag, next)) && host.tick())
    assert_eq(host.editors.contains(tag), focus)
    assert_true(host.edit(Scroll(0)) && host.tick())
    let current = host.editor_at(1).unwrap()
    assert_eq(current.edit.text, "新")
    assert_true(current.edit == next)
    assert_true(host.close() && host.is_drained())
  }
}

///|
/// A moved row can still be tapped in the old viewport. Its logical
/// layout owner has left the candidate, but the host never unbound it.
test "refused move keeps the displayed control connected until confirmation" {
  for n in window_sizes {
    let app = mount(rt => editor_fixture_root(rt, n), 17, 320, 120, 2).unwrap()
    let host = Memory::new(app, (_, _) => abort("unexpected shaping"))
    let list = app.editors.unwrap()
    assert_true(host.tick())
    let view = host.editor_at(1).unwrap()
    let tag = view.tag
    assert_true(editor_fixture_action(app, 128))
    assert_false(
      app.flush(host, bytes => host.apply(bytes, accept=() => false)),
    )
    assert_eq(list.rows.map(r => r.key), [1, 3, 4, 5])
    assert_eq(host.order.map(t => host.editors[t].key), [1, 2, 3, 4])
    assert_eq(app.stat(14), 6)
    assert_eq(app.base, 1)
    let edit = { ..b_snapshot(4), version: 1, text: "新", }
    assert_true(host.edit(Snapshot(tag, edit)) && host.tick())
    assert_eq(host.order.map(t => host.editors[t].key), [1, 3, 4, 5, 2])
    assert_true(physical_equal(host.editor_at(4).unwrap(), view))
    assert_eq(view.tag, tag)
    assert_eq(view.rect().y(), n.to_double() * 48.25 - 48.5)
    assert_true(view.edit == edit && list.rows[4].bound.val == edit)
    assert_true(editor_fixture_action(app, 90))
    assert_eq(app.stat(14), 7)
    assert_true(host.close() && host.is_drained())
  }
}

///|
/// Resolve confirmed-only edits against every projection outcome. Rejection
/// by the source does not undo an edit, and a real deletion severs the route.
test "confirmed-only snapshots through repeated rejection and handover" {
  let mut cases = 0
  for scale in [2.0, 3.0] {
    for focus in [false, true] {
      for action in 0..<=8 {
        let app = mount(rt => editor_fixture_root(rt, 32), 17, 320, 120, scale).unwrap()
        let mut host = Memory::new(app, (_, _) => abort("unexpected measure"))
        let list = app.editors.unwrap()
        let source = list.source
        assert_true(host.tick())
        let view = host.editor_at(1).unwrap()
        let tag = view.tag
        assert_true(host.edit(Scroll(483)))
        let refuse = fn() {
          app.flush(host, bytes => host.apply(bytes, accept=() => false))
        }
        assert_false(refuse())
        assert_eq(host.order.map(t => host.editors[t].key), [1, 2, 3, 4])
        assert_eq(list.rows.map(r => r.key), [10, 11, 12, 13, 14])
        let next = { ..b_snapshot(4), text: "新", focused: focus, }
        assert_true(host.edit(Snapshot(tag, next)))
        assert_true(host.edit(Snapshot(tag, b_snapshot(2))))
        match action {
          0 => assert_true(host.edit(Scroll(0)))
          1 => assert_true(host.edit(Scroll(965)))
          2 => assert_false(refuse())
          3 => {
            source.set(3, { key: 2, text: "", })
            assert_false(host.tick())
            source.set(3, { key: 4, text: "", })
          }
          4 => source.set(1, { key: 2, text: "迟", })
          5 => {
            ignore(source.splice(1, 1))
            assert_false(refuse())
            ignore(source.splice(1, 0, inserted=[{ key: 2, text: "", }]))
            assert_true(host.edit(Snapshot(tag, { ..next, version: 99, })))
          }
          6 => {
            let previous = host
            host = previous.reconnect(18, 320, 120, scale).unwrap()
            assert_true(previous.is_drained())
            assert_false(previous.edit(Snapshot(tag, next)))
          }
          7 => assert_true(host.edit(Move(tag, 0)))
          _ => {
            assert_true(host.close() && host.is_drained())
            assert_true(list.window.unwrap().departing.is_empty())
            cases += 1
            continue
          }
        }
        assert_true(host.tick())
        assert_true(editor_fixture_action(app, 90))
        let retained = action == 0 || (focus && action != 5)
        assert_eq(host.editors.contains(tag), retained)
        if retained && action != 6 {
          assert_true(physical_equal(host.editors[tag], view))
        }
        assert_true(host.edit(Scroll(0)) && host.tick())
        let current = host.editor_at(if action == 7 { 0 } else { 1 }).unwrap()
        assert_eq(current.key, 2)
        if action == 5 {
          assert_true(current.edit.text.is_empty() && !current.edit.focused)
          assert_eq(current.edit.version, 0)
        } else {
          assert_true(current.edit == next)
        }
        assert_eq(current.tag == tag, retained)
        if !retained {
          assert_false(host.edit(Snapshot(tag, { ..next, version: 99, })))
        }
        assert_true(editor_fixture_action(app, 90))
        assert_true(host.close() && host.is_drained())
        cases += 1
      }
    }
  }
  assert_eq(cases, 36)
  println("Confirmed-only retry cases=\{cases}")
}
