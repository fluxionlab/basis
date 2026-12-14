///|
test "toolbar and keyboard share snapped edges through density and focus changes" {
  for scale in [1.0, 1.25, 1.5, 2.0, 2.625, 3.0, 3.5] {
    let app = mount(document, 19, 390, 844, scale).unwrap()
    let host = Memory::new(app, (_, _) => abort("unexpected shaping"))
    assert_true(host.tick())
    let focus = host.editor_at(13).unwrap()
    assert_true(
      host.edit(
        Snapshot(focus.tag, { ..focus.edit, version: 1, focused: true, }),
      ),
    )
    for
      (w, h, left, top, right, keyboard) in [
        (390.2, 844.25, 0.0, 47.3, 0.0, 300.5),
        (844.25, 390.2, 47.3, 0.0, 47.3, 180.3),
        (390.0, 844.0, 0.0, 47.0, 0.0, 0.0),
      ] {
      assert_true(
        app.editor_viewport(w, h, scale, left, top, right, 21, keyboard),
      )
      assert_true(host.tick())
      let frame = host.toolbar.unwrap()
      let box = host.column.unwrap().rect
      assert_eq(
        editor_pixels(frame.bottom, scale),
        editor_pixels(box.y(), scale),
      )
      assert_eq(
        editor_pixels(frame.right, scale),
        editor_pixels(w - right, scale),
      )
      assert_eq(
        editor_pixels(frame.split, scale),
        editor_pixels(w - right - 64, scale),
      )
      assert_true(
        focus.edit.focused &&
        host.editors.get(focus.tag) is Some(row) &&
        physical_equal(row, focus),
      )
      let offset = host.offset.unwrap()
      assert_true(
        focus.rect().y() >= offset &&
        focus.rect().y() + focus.rect().height() <=
        offset + box.height() + 0.00001,
      )
    }
    assert_true(host.close() && host.is_drained())
  }
}

///|
test "completed preview survives host transfer but an unfinished press is cancelled" {
  let calls = Ref(0)
  let app = mount(
    rt => adaptive(rt)..document_toolbar(() => calls.val += 1),
    17,
    390,
    844,
    2,
  ).unwrap()
  let first = Memory::new(app, (_, _) => abort("unexpected shaping"))
  assert_true(
    first.tick() && first.edit(Down) && first.edit(Release) && first.edit(Down),
  )
  let second = first.reconnect(18, 390, 844, 2).unwrap()
  assert_true(second.tick())
  assert_eq(calls.val, 1)
  assert_eq(second.toolbar.unwrap().flags, 1)
  assert_true(second.edit(Release) && second.tick() && calls.val == 1)
  assert_true(second.edit(Background) && second.tick())
  let third = second.reconnect(19, 390, 844, 2).unwrap()
  assert_true(
    third.tick() && third.edit(Down) && third.edit(Release) && third.tick(),
  )
  assert_eq(calls.val, 2)
  assert_true(
    first.is_drained() &&
    second.is_drained() &&
    third.close() &&
    third.is_drained(),
  )
}
