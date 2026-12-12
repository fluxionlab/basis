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

///|
/// Both rejected and successful applies may receive input from a control
/// that is still bound to the old display. Publication closes that interval.
test "window callbacks across publication and offset correction" {
  let mut cases = 0
  for scale in [2.0, 3.0] {
    for stage in 0..<=4 {
      for (action, path) in publication {
        let moving = action == 128
        let to_front = path == 2 || path == 5
        let edit = path != 2 && path != 3
        let scroll = path == 3 || path == 4 || path == 6
        let app = mount(rt => editor_fixture_root(rt, 32), 17, 320, 120, scale).unwrap()
        let host = Memory::new(app, (_, _) => abort("unexpected measure"))
        assert_true(host.tick())
        let key = if moving { 2 } else { 3 }
        let tag = host.editor_at(key - 1).unwrap().tag
        if !moving {
          assert_true(host.edit(Scroll(120)))
          assert_true(host.edit(Snapshot(tag, b_snapshot(1))) && host.tick())
        }
        let next = { ..b_snapshot(4), text: "新", focused: !moving, }
        let input = fn() {
          (path != 6 || host.edit(Scroll(61))) &&
          (!edit || host.edit(Snapshot(tag, next))) &&
          (!to_front || host.edit(Move(tag, 0))) &&
          (!scroll || path == 6 || host.edit(Scroll(61)))
        }
        assert_true(editor_fixture_action(app, action))
        let sequence = app.sequence
        if stage != 4 {
          assert_false(
            app.flush(host, bytes => {
              host.apply(bytes, accept=() => {
                if stage == 0 {
                  ignore(input())
                }
                false
              })
            }),
          )
        }
        if stage == 1 {
          assert_true(input())
        }
        assert_true(
          app.flush(host, bytes => {
            host.apply(bytes, accept=() => (stage != 2 && stage != 4) || input())
          }),
        )
        if stage == 3 {
          assert_eq(input(), !moving)
        }
        let stale = moving && stage == 3
        let count = if stale { 0 } else if path >= 4 { 2 } else { 1 }
        assert_eq(app.sequence - sequence, count)
        let queued = app.stat(16)
        assert_eq(queued, if stage < 2 { 0 } else { count })
        assert_true(host.tick())
        assert_eq(app.stat(16), 0)
        assert_true(editor_fixture_action(app, 90))
        if moving {
          let top = to_front && !stale
          let retained = top && stage < 2
          if !retained {
            assert_false(host.edit(Snapshot(tag, { ..next, version: 99, })))
            assert_false(host.edit(Move(tag, 0)))
          }
          assert_true(
            host.edit(Scroll(if top { 0 } else { 1424 })) && host.tick(),
          )
          let row = host.editor_at(if top { 0 } else { 3 }).unwrap()
          assert_eq(row.key, 2)
          assert_eq(row.tag == tag, retained)
          assert_eq(app.stat(19), if top { 2 } else { 1 })
          if stale || !edit {
            assert_eq(row.edit.version, 0)
          }
        } else {
          assert_eq(host.editor_offset(), Some(if scroll { 61 } else { 170 }))
          assert_eq(app.stat(40), if scroll { 1 } else { 3 })
          assert_eq(
            host.order.map(t => host.editors[t].key),
            if scroll {
              [33, 1, 2, 3, 4]
            } else {
              [2, 3, 4, 5, 6]
            },
          )
        }
        if edit && !stale {
          let (_, _, value) = app.editor_snapshot(key).unwrap()
          assert_true(value == next)
          assert_true(
            host.editors.values().any(v => v.key == key && v.edit == next),
          )
        }
        let list = app.editors.unwrap()
        assert_eq(host.editor_offset(), Some(list.window.unwrap().reported))
        assert_true(editor_fixture_action(app, 90))
        for row in list.rows {
          assert_true(host.editors[row.tag].rect() == list.frames[row.tag].rect)
        }
        let work = host.editor_work()
        let base = app.base
        assert_true(host.tick())
        assert_eq(host.editor_work(), work)
        assert_eq(app.base, base)
        assert_true(host.editor_peak <= 5 && app.stat(38) <= 8)
        assert_eq(host.editor_changes(), (0, 0))
        let row = host.editors.values().find_first(r => r.key == key).unwrap()
        let y = (row.rect().y() * scale).round().to_int()
        let offset = host.editor_offset().unwrap().to_int()
        println(
          "Publication scale=\{scale.to_int()} stage=\{stage} source=\{action} input=\{path} queued=\{queued} offset=\{offset} key=\{row.key} y=\{y} version=\{row.edit.version}",
        )
        assert_true(host.close() && host.is_drained())
        cases += 1
      }
    }
  }
  assert_eq(cases, 70)
}

///|
test "a copied snapshot has no authority over another incarnation" {
  for path in 0..<=4 {
    let app = mount(rt => editor_fixture_root(rt, 32), 17, 320, 120, 2).unwrap()
    let mut host = Memory::new(app, (_, _) => abort("unexpected measure"))
    let list = app.editors.unwrap()
    assert_true(host.tick())
    let tag = host.editor_at(1).unwrap().tag
    let edit = { ..b_snapshot(4), text: "新", }
    assert_true(editor_fixture_action(app, 128))
    assert_true(
      app.flush(host, bytes => {
        host.apply(bytes, accept=() => {
          host.edit(Snapshot(tag, edit)) &&
          host.edit(Snapshot(tag, b_snapshot(2)))
        })
      }),
    )
    assert_eq(app.stat(16), 2)
    assert_false(host.edit(Snapshot(tag, edit)))
    match path {
      0 => ()
      1 => {
        ignore(list.source.splice(31, 1))
        assert_true(host.tick())
        list.source.push({ key: 2, text: "", })
        assert_true(host.edit(Scroll(1424)))
      }
      2 => {
        let old = host
        host = old.reconnect(18, 320, 120, 2).unwrap()
        assert_false(old.edit(Snapshot(tag, edit)))
        assert_true(old.is_drained())
      }
      3 => {
        list.source.set(3, { key: 3, text: "", })
        assert_false(host.tick())
        list.source.set(3, { key: 5, text: "", })
      }
      _ => {
        assert_true(host.close() && host.is_drained())
        assert_true(
          list.window.unwrap().departing.is_empty() && list.events.is_empty(),
        )
        continue
      }
    }
    assert_true(host.tick())
    guard host.editor_at(if path == 1 { 3 } else { 4 }) is Some(view) else {
      fail("missing returning editor")
    }
    assert_eq(view.key, 2)
    assert_true(view.tag != tag)
    if path == 1 {
      assert_true(view.edit.text.is_empty() && !view.edit.focused)
      assert_eq(view.edit.version, 0)
    } else {
      assert_true(view.edit == edit)
    }
    assert_true(editor_fixture_action(app, 90))
    assert_true(host.close() && host.is_drained())
  }
}
