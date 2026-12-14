///|
test "standalone windowed root keeps edits across a trip to the end" {
  let app = @app.mount(@app.windowed, 1, 320, 120, 2).unwrap()
  let host = @app.Memory::new(app, (_, _) => abort("unexpected shaping"))
  assert_true(host.tick())
  let first = host.editor_at(0).unwrap()
  assert_eq(first.edit.text, "Row 1")
  let original = first.tag
  let edit = { ..first.edit, text: "new", start: 3, end: 3, version: 1 }
  assert_true(host.edit(Snapshot(original, edit)))
  assert_true(host.edit(Scroll(482380)) && host.tick())
  assert_eq(host.editor_at(3).unwrap().edit.text, "Row 10000")
  assert_true(host.editor_at(4) is None)
  assert_false(host.edit(Snapshot(original, { ..edit, version: 2 })))
  assert_true(host.edit(Scroll(0)) && host.tick())
  let back = host.editor_at(0).unwrap()
  assert_true(back.tag != original && back.edit == edit)
  assert_true(host.close() && host.is_drained())
}
