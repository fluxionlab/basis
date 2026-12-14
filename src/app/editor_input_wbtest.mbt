///|
test "source updates stay pending through composition and expire at commit" {
  let app = mount(editor, 17, 320, 120, 2).unwrap()
  let host = Memory::new(app, (_, _) => abort("unexpected shaping"))
  assert_true(host.tick())
  let list = app.editors.unwrap()
  let b = host.editor_at(1).unwrap()
  assert_true(host.edit(Snapshot(b.tag, b_snapshot(2))))
  assert_true(host.tick())
  list.source.set(1, { key: 66, text: "拟", })
  assert_true(host.tick())
  assert_eq(app.stat(33), 1)
  assert_true(b.edit == b_snapshot(2))
  assert_true(host.edit(Snapshot(b.tag, b_snapshot(4))))
  assert_true(host.tick())
  assert_eq(app.stat(33), 0)
  assert_true(b.edit == b_snapshot(4))
  assert_eq(host.editor_writes, 3)
  assert_true(host.close() && host.is_drained())
}

///|
fn e3_sample(action : Int32) -> Editing {
  for (id, text, version, start, end, marked_start, marked_end) in e3_samples {
    if id == action {
      return {
        text,
        version,
        start,
        end,
        marked_start,
        marked_end,
        focused: true,
      }
    }
  }
  abort("unknown E3 action")
}

///|
test "E3 native revisions, composition end and independent program selections" {
  for path in 0..<=5 {
    let app = mount(editor, 17, 320, 120, 2).unwrap()
    let old = Memory::new(app, (_, _) => abort("unexpected shaping"))
    let mut host = old
    let list = app.editors.unwrap()
    let rows = list.rows.copy()
    let controls : Map[Int32, MemoryEditor] = Map([])
    let mut step = 0
    for (p, action) in e3 {
      if path != p {
        continue
      }
      let tag = rows[1].tag
      let accepted = match action {
        0 => true
        80 => {
          host = old.reconnect(18, 320, 120, 2).unwrap()
          assert_true(old.is_drained())
          controls.clear()
          true
        }
        66 => {
          let event = EditorEvent::Snapshot(tag, e3_sample(action))
          assert_false(app.enqueue(event.encode(17, app.sequence + 1)))
          old.edit(event)
        }
        70..<=78 => editor_fixture_action(app, action)
        _ => host.edit(Snapshot(tag, e3_sample(action)))
      }
      let calls = Ref(0)
      assert_true(
        app.flush(host, bytes => {
          calls.val += 1
          host.apply(bytes)
        }),
      )
      assert_true(calls.val <= 1)
      assert_eq(host.order.length(), 3)
      assert_true(host.column.unwrap().content == @layout.Size::new(320, 144))
      for i, row in rows {
        let c = host.editor_at(i).unwrap()
        if controls.get(i) is Some(prior) {
          assert_true(physical_equal(c, prior))
        }
        controls[i] = c
        assert_true(physical_equal(row, list.rows[i]))
        assert_true(row.owner.is_alive() && app.tree.is_alive(row.node))
        assert_true(c.key == i + 65 && c.tag == row.tag && c.tag == i + 1)
        assert_true(
          c.rect() == @layout.Rect::new(0, i.to_double() * 48, 320, 48),
        )
        assert_true(row.bound.val == c.edit && row.value.peek() == c.edit)
        assert_true(
          app.editor_snapshot(c.key) == Some((host.generation, c.tag, c.edit)),
        )
        if i != 1 {
          assert_false(c.edit.focused)
          assert_eq(c.edit.text, if i == 0 { "A" } else { "C" })
        }
      }
      let v = controls[1].edit
      let units = Array::makei(v.text.length(), i => {
        v.text[i].to_int().to_string()
      }).join(",")
      let focus = if v.focused { 1 } else { 0 }
      let ok = if accepted { 1 } else { 0 }
      let (texts, selections) = host.editor_changes()
      let stats = Array::makei(34, i => app.stat(i).to_string()).join(",")
      println(
        "E3 path=\{path} step=\{step} action=\{action} accepted=\{ok} edit=\{v.version},\{v.start},\{v.end},\{v.marked_start},\{v.marked_end},\{focus},\{units} work=\{calls.val},\{host.measured},\{host.editor_layouts},\{host.editor_writes},\{texts},\{selections} stats=\{stats}",
      )
      step += 1
    }
    assert_true(host.close() && host.is_drained())
    assert_true(old.is_drained())
    for field in [11, 12, 13, 14, 15, 16, 20, 21, 22, 23, 31, 32, 33] {
      assert_eq(app.stat(field), 0)
    }
    for row in rows {
      assert_false(row.owner.is_alive() || app.tree.is_alive(row.node))
    }
    println("E3Close path=\{path} clean=1")
  }
}

///|
test "program writes stay tied to their source across rejection, callback, removal and replacement" {
  let app = mount(editor, 17, 320, 120, 2).unwrap()
  let host = Memory::new(app, (_, _) => abort("unexpected shaping"))
  assert_true(host.tick())
  let list = app.editors.unwrap()
  let b = host.editor_at(1).unwrap()
  assert_true(host.edit(Snapshot(b.tag, e3_sample(60))))
  assert_true(host.tick())
  let (generation, tag, v) = app.editor_snapshot(66).unwrap()
  for (start, end) in [(-1, 0), (1, 0), (0, 5)] {
    assert_false(
      app.write_editor(generation, tag, v.version, v.text, start, end),
    )
  }
  assert_false(app.write_editor(generation, tag, v.version + 1, "旧", 0, 0))
  assert_false(
    app.write_editor(generation, tag, v.version, "a".repeat(257), 0, 0),
  )
  assert_true(app.write_editor(generation, tag, v.version, "先", 1, 1))
  assert_true(app.write_editor(generation, tag, v.version, "后", 1, 1))
  assert_false(app.flush(host, bytes => host.apply(bytes, accept=() => false)))
  assert_eq(app.editor_snapshot(66).unwrap().2.text, "后")
  assert_true(b.edit == v)
  assert_true(host.edit(Snapshot(tag, e3_sample(61))))
  assert_true(host.tick())
  assert_true(b.edit == e3_sample(61))
  assert_eq(host.editor_changes(), (0, 0))
  assert_true(app.write_editor(generation, tag, 3, "旧", 1, 1))
  assert_true(
    app.flush(host, bytes => {
      host.apply(bytes, accept=() => {
        host.edit(Snapshot(tag, { ..e3_sample(2), version: 4, })) &&
        !app.write_editor(generation, tag, 3, "又", 1, 1)
      })
    }),
  )
  assert_true(host.tick())
  assert_eq(b.edit.marked_start, 0)
  assert_eq(host.editor_changes(), (0, 0))
  assert_true(app.write_editor(generation, tag, 4, "旧", 1, 1))
  assert_true(host.tick())
  assert_eq(app.stat(33), 1)
  list.source.clear()
  assert_true(host.tick())
  assert_eq(app.stat(33), 0)
  list.source.push({ key: 66, text: "", })
  assert_true(host.tick())
  assert_false(app.write_editor(generation, tag, 0, "旧", 1, 1))
  let fresh = host.editor_at(0).unwrap()
  assert_true(app.write_editor(generation, fresh.tag, 0, "旧", 1, 1))
  let next = host.reconnect(18, 320, 120, 2).unwrap()
  assert_true(next.tick())
  assert_false(app.write_editor(generation, fresh.tag, 0, "旧", 1, 1))
  assert_eq(next.editor_at(0).unwrap().edit.text, "")
  assert_true(next.close() && next.is_drained() && host.is_drained())
  assert_false(app.write_editor(18, fresh.tag, 0, "旧", 1, 1))
}

///|
test "E3 rejects invalid UTF-16 snapshots without consuming the next sequence" {
  let app = mount(editor, 17, 320, 120, 2).unwrap()
  let host = Memory::new(app, (_, _) => abort("unexpected shaping"))
  assert_true(host.tick())
  let b = host.editor_at(1).unwrap()
  let event = EditorEvent::Snapshot(b.tag, e3_sample(60))
  let bytes = event.encode(17, 1)
  let invalid = [
    (24, 99),
    (28, 257),
    (32, 0),
    (36, -1),
    (36, 5),
    (40, 3),
    (40, 5),
    (44, 0),
    (48, 0),
    (52, 2),
    (56, 0xdc00),
    (60, 0xd800),
  ]
  for (offset, value) in invalid {
    assert_false(app.enqueue(damage(bytes, offset, value)))
  }
  assert_eq(app.sequence, 0)
  assert_true(host.edit(event))
  assert_true(host.tick())
  assert_true(b.edit == e3_sample(60))
  assert_true(host.close() && host.is_drained())
  println("E3Invalid refused=\{invalid.length()} clean=1")
}

///|
test "handover preserves marked text and invalidates the old writer" {
  for path, pair in handover {
    let (before, after) = pair
    let app = mount(editor, 17, 320, 120, 2).unwrap()
    let old = Memory::new(app, (_, _) => abort("unexpected shaping"))
    assert_true(old.tick())
    let tag = old.editor_at(1).unwrap().tag
    assert_true(old.edit(Snapshot(tag, e3_sample(1))) && old.tick())
    assert_true(old.edit(Snapshot(tag, e3_sample(2))))
    if before != 2 {
      assert_true(old.tick())
      if before != 0 {
        assert_true(editor_fixture_action(app, 74) && old.tick())
        assert_eq(app.stat(33), 1)
      }
    }
    if before == 3 {
      assert_true(old.edit(Move(tag, 0)))
      assert_false(app.flush(old, _ => false))
    } else if after == 0 {
      assert_true(old.edit(Snapshot(tag, e3_sample(before))))
    }
    let next = old.reconnect(18, 320, 120, 2).unwrap()
    assert_true(old.is_drained() && next.tick())
    let index = if before == 3 { 0 } else { 1 }
    let b = next.editor_at(index).unwrap()
    let expected = e3_sample(if after == 0 { before } else { 2 })
    assert_true(b.key == 66 && b.tag == tag)
    let late = EditorEvent::Snapshot(tag, e3_sample(66))
    assert_false(app.enqueue(late.encode(17, app.sequence + 1)))
    for i in 0..<4 {
      if i != 0 {
        assert_true(next.tick())
      }
      assert_true(b.edit == expected)
      assert_true(app.editor_snapshot(66) == Some((18, tag, b.edit)))
      assert_eq(app.stat(33), 0)
    }
    if after != 0 {
      assert_true(editor_fixture_action(app, 74) && next.tick())
      assert_eq(app.stat(33), 1)
      assert_true(b.edit == expected)
      assert_true(next.edit(Snapshot(tag, e3_sample(after))) && next.tick())
      assert_eq(app.stat(33), 0)
      assert_true(b.edit == e3_sample(after))
    }
    let ended = b.edit
    assert_true(ended.version == 3 && ended.marked_start == -1)
    assert_false(editor_fixture_action(app, 75))
    assert_true(editor_fixture_action(app, 76) && next.tick())
    assert_true(b.edit == { ..e3_sample(4), text: "好", })
    assert_true(app.editor_snapshot(66) == Some((18, tag, b.edit)))
    assert_eq(next.editor_writes, 4)
    assert_eq(app.stat(33), 0)
    assert_true(next.close() && next.is_drained())
    println(
      "Handover path=\{path} before=\{before} after=\{after} version=\{expected.version} mark=\{expected.marked_start},\{expected.marked_end} ended=\{ended.text} write=好 clean=1",
    )
  }
}
