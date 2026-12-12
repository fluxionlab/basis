///|
test "ac1 adversarial insets" {
  for scale in [1.0, 2.0, 2.625, 3.0, 3.5] {
    let app = mount(adaptive, 9, 390, 844, scale).unwrap()
    let host = Memory::new(app, (_, _) => abort("unexpected shaping"))
    assert_true(app.editor_viewport(390, 844, scale, 0, 47, 0, 34, 0))
    assert_true(host.tick())
    let row = host.editor_at(13).unwrap()
    let edit = { ..row.edit, focused: true, version: 1, }
    assert_true(host.edit(Snapshot(row.tag, edit)))
    assert_true(host.tick())
    for
      (width, height, left, top, right, bottom, key) in [
        (390.0, 844.0, 1.0, 46.0, 1.0, 34.0, 300.0),
        (844, 390, 46, 0, 47, 21, 180),
        (844, 390, 46, 0, 47, 180, 21),
        (844, 390, 46, 0, 47, 180, 0),
        (844, 390, 46, 0, 47, 21, 0),
        (390, 844, 0, 47, 0, 34, 0),
        (390, 844, 0, 47, 0, 34, 30),
      ] {
      let old_base = host.base
      let old_box = host.column.unwrap()
      let old_offset = host.offset
      assert_true(
        app.editor_viewport(width, height, scale, left, top, right, bottom, key),
      )
      let same = app.flush(host, bytes => host.apply(bytes, accept=() => false))
      assert_eq(host.base, old_base)
      assert_true(host.column.unwrap() == old_box && host.offset == old_offset)
      assert_true(host.tick())
      let box = host.column.unwrap().rect
      let y = row.rect().y() - host.offset.unwrap()
      let h = row.rect().height()
      assert_true(y >= -0.001 && y + h <= box.height() + 0.001)
      assert_true(
        (box.x() * scale - left * scale).abs() <= 0.501 &&
        (box.y() * scale - top * scale).abs() <= 0.501,
      )
      assert_true(
        ((box.y() + box.height()) * scale - (height - bottom.max(key)) * scale).abs() <=
        0.501,
      )
      assert_true(
        ((box.x() + box.width()) * scale - (width - right) * scale).abs() <=
        0.501,
      )
      assert_true(row.rect().width() == box.width())
      assert_true(app.editor_snapshot(14) == Some((9, row.tag, edit)))
      assert_true(row.edit == edit)
      assert_eq(host.base, if same { old_base } else { old_base + 1 })
      assert_true(host.tick())
      assert_eq(host.base, if same { old_base } else { old_base + 1 })
    }
    assert_true(host.close() && host.is_drained())
  }
}
