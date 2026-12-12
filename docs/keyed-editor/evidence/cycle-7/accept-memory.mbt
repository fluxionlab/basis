///|
test "accept7 marked host transition vs system" {
  for path in 0..<=5 {
    let app = mount(editor, 17, 320, 120, 2).unwrap()
    let host = Memory::new(app, (_, _) => abort("unexpected shaping"))
    assert_true(host.tick())
    let tag = host.editor_at(1).unwrap().tag
    assert_true(host.edit(Snapshot(tag, b_snapshot(1))))
    assert_true(host.tick())
    assert_true(host.edit(Snapshot(tag, b_snapshot(2))))
    if path != 2 {
      assert_true(host.tick())
      assert_true(editor_fixture_action(app, 74))
      assert_true(host.tick())
      assert_eq(app.stat(33), 1)
    }
    if path == 1 {
      assert_true(host.edit(Move(tag, 0)))
      assert_false(app.flush(host, _ => false))
    }
    let expected = match path {
      3 => e3_sample(63)
      4 => e3_sample(62)
      5 => b_snapshot(4)
      _ => b_snapshot(2)
    }
    if path >= 3 {
      assert_true(host.edit(Snapshot(tag, expected)))
    }
    let next = host.reconnect(18, 320, 120, 2).unwrap()
    assert_true(host.is_drained())
    for _ in 0..<4 {
      assert_true(next.tick())
    }
    let b = next.editor_at(if path == 1 { 0 } else { 1 }).unwrap()
    assert_true(b.key == 66 && b.tag == tag && b.edit == expected)
    assert_true(app.editor_snapshot(66) == Some((18, tag, b.edit)))
    let v = b.edit
    println("path=\{path} marked=(\{v.marked_start},\{v.marked_end}) version=\{v.version} text=\{v.text}")
    assert_true(next.close() && next.is_drained())
  }
}
