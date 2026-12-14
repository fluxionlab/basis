///|
test "same text refresh queued before a newer native commit" {
  let mut conflicts = 0
  for kind in 0..<3 {
    let app = mount(editor, 17, 320, 120, 2).unwrap()
    let host = Memory::new(app, (_, _) => abort("unexpected shaping"))
    let list = app.editors.unwrap()
    let items = list.source
    assert_true(host.tick())
    let b = host.editor_at(1).unwrap()
    assert_true(host.edit(Snapshot(b.tag, b_snapshot(1))))
    assert_true(host.tick())
    assert_true(host.edit(Snapshot(b.tag, b_snapshot(2))))
    assert_true(host.tick())
    assert_true(host.edit(Move(b.tag, 0)))
    assert_false(app.flush(host, bytes => host.apply(bytes, accept=() => false)))
    assert_true(host.tick())
    assert_true(editor_fixture_action(app, 5))
    assert_true(host.tick())
    let all = items.peek_array()
    let current : EditorItem = {key: 66, text: b.edit.text, }
    match kind {
      0 => items.set(0, current)
      1 => items.replace_data([current, all[1], all[2]])
      _ => ignore(items.splice(0, 1, inserted=[current]))
    }
    assert_true(host.edit(Snapshot(b.tag, b_snapshot(4))))
    assert_eq(b.edit.text, "你")
    let prev = host.editor_writes
    assert_true(host.tick())
    assert_true(physical_equal(b, host.editor_at(0).unwrap()))
    let active = list.rows[0].bound.val
    println("refresh=\{kind} latest=你 actual=\{b.edit.text} business=\{active.text} version=\{active.version} controls_written=\{host.editor_writes-prev}")
    if active.text != "你" || b.edit.text != "你" || host.editor_writes != prev { conflicts += 1 }
    assert_true(host.close() && host.is_drained())
  }
  assert_eq(conflicts, 0)
}

///|
test "mixed clear and restore preserves identity then duplicate recovery" {
  let app = mount(editor, 17, 320, 120, 2).unwrap()
  let host = Memory::new(app, (_, _) => abort("unexpected shaping"))
  let list = app.editors.unwrap()
  let items = list.source
  assert_true(host.tick())
  let b = host.editor_at(1).unwrap()
  assert_true(host.edit(Snapshot(b.tag, b_snapshot(2))))
  assert_true(host.tick())
  let before = items.peek_array()
  items.clear()
  items.push(before[0])
  items.push(before[1])
  items.push(before[2])
  assert_true(host.tick())
  assert_eq(list.mounts, 3)
  assert_true(physical_equal(b, host.editor_at(1).unwrap()))
  assert_true(app.editor_branch(Some(before[0])))
  assert_false(host.tick())
  assert_true(app.editor_branch(Some({key: 90, text: "Z", })))
  assert_true(host.tick())
  assert_true(physical_equal(b, host.editor_at(1).unwrap()))
  assert_true(b.edit == b_snapshot(2))
  assert_eq(list.mounts, 4)
  assert_true(host.close() && host.is_drained())
}

///|
test "same text refresh on retained conditional editor" {
  let app = mount(editor, 17, 320, 120, 2).unwrap()
  let host = Memory::new(app, (_, _) => abort("unexpected shaping"))
  assert_true(app.editor_branch(Some({key: 90, text: "", })))
  assert_true(host.tick())
  let z = host.editor_at(3).unwrap()
  assert_true(host.edit(Snapshot(z.tag, b_snapshot(2))))
  assert_true(host.tick())
  assert_true(app.editor_branch(Some({key: 90, text: z.edit.text, })))
  assert_true(host.edit(Snapshot(z.tag, b_snapshot(4))))
  assert_true(host.tick())
  let text = z.edit.text
  assert_true(host.close() && host.is_drained())
  assert_eq(text, "你")
}
