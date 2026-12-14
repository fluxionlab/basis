///|
test "accept E3 pending in E1 retry both sides of confirmation" {
  for ending in [4, 62, 63] {
    for when in 0..<3 {
      let app = mount(editor, 17, 320, 120, 2).unwrap()
      let host = Memory::new(app, (_, _) => abort("unexpected measurement"))
      assert_true(host.tick())
      let b = host.editor_at(1).unwrap()
      for action in [1, 2] {
        assert_true(host.edit(Snapshot(b.tag, e3_sample(action))))
        assert_true(host.tick())
      }
      assert_true(app.write_editor(17, b.tag, 2, "拟", 1, 1))
      assert_true(host.edit(Move(b.tag, 0)))
      assert_false(app.flush(host, bytes => host.apply(bytes, accept=() => false)))
      assert_true(physical_equal(host.editor_at(1).unwrap(), b))
      assert_true(b.edit == e3_sample(2))
      assert_eq(app.stat(33), 1)
      let finish = () => host.edit(Snapshot(b.tag, e3_sample(ending)))
      if when == 0 { assert_true(finish()) }
      assert_true(app.flush(host, bytes => host.apply(bytes, accept=() => {
        if when == 1 { finish() } else { true }
      })))
      assert_true(physical_equal(host.editor_at(0).unwrap(), b))
      if when == 2 { assert_true(finish()) }
      assert_true(host.edit(Snapshot(b.tag, e3_sample(2))))
      assert_true(host.tick())
      assert_true(b.edit == e3_sample(ending))
      assert_true(app.editor_snapshot(66).unwrap().2 == b.edit)
      assert_eq(app.stat(33), 0)
      assert_eq(host.editor_changes(), (0, 0))
      assert_false(app.write_editor(17, b.tag, 2, "旧", 1, 1))
      assert_true(app.write_editor(17, b.tag, 3, "正", 1, 1))
      assert_true(host.tick())
      assert_eq(b.edit.text, "正")
      assert_eq(host.editor_changes().0, 1)
      assert_true(host.tick())
      assert_eq(host.editor_changes().0, 1)
      assert_true(host.close() && host.is_drained())
      println("ending=\{ending} time=\{when} preserved=1 pending=0 fresh_writes=1 clean=1")
    }
  }
}
