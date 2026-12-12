///|
/// action (0 viewport, 1 edit, 2 refuse viewport, 3 no input, 4 clear),
/// outer width, height, left, top, right, bottom, docked keyboard.
/// Compiled into the C, XCTest and Android replays by editor-journey.py.
let a1 : Array[(Int32, Int32, Int32, Int32, Int32, Int32, Int32, Int32)] = [
  (0, 390, 844, 0, 0, 0, 0, 0),
  (0, 390, 844, 0, 47, 0, 34, 0),
  (1, 0, 0, 0, 0, 0, 0, 0),
  (2, 390, 844, 0, 47, 0, 30, 300),
  (3, 0, 0, 0, 0, 0, 0, 0),
  (0, 844, 390, 47, 0, 47, 21, 180),
  (0, 844, 390, 47, 0, 47, 21, 0),
  (0, 390, 844, 0, 47, 0, 34, 0),
  (0, 390, 844, 0, 47, 0, 34, 0),
  (3, 0, 0, 0, 0, 0, 0, 0),
  (4, 0, 0, 0, 0, 0, 0, 0),
]

///|
/// A full, cold tree has neither window spacers nor an anchor correction.
fn adaptive_cold(host : Memory, count : Int32) -> Unit raise {
  let box = host.column.unwrap()
  let width = box.rect.width()
  let height = box.rect.height()
  let rt = @delta.Runtime::new()
  let owner = rt.create_scope()
  let tree = @layout.LayoutEngine::new(rt)
  let root = tree.create_node(owner~, style=editor_style(width, height))
  let nodes = Array::makei(count, _ => {
    tree.create_node(
      owner~,
      style=@layout.block_style()
        .with_size(@layout.px(width), @layout.px(48))
        .with_flex_shrink(0),
    )
  })
  assert_true(tree.set_children(root, nodes))
  let measure = @layout.VirtualTextMeasurer::new()
  ignore(tree.compute(root, width, height, measure, scale_factor=2))
  let column = tree.committed_frame(root).unwrap()
  assert_true(column.content_size() == box.content)
  assert_true(column.rect() == @layout.Rect::new(0, 0, width, height))
  for tag in host.order {
    let row = host.editors[tag]
    let frame = tree.committed_frame(nodes[row.key - 1]).unwrap()
    assert_true(
      frame.rect() == row.rect() && frame.content_size() == row.box.content,
    )
  }
  owner.dispose()
  assert_true(tree.diagnostics().is_clean() && rt.diagnostics().is_clean())
}

///|
test "A1 safe area, focus, refused keyboard, rotation and release" {
  let app = mount(adaptive, 17, 390, 844, 2).unwrap()
  let host = Memory::new(app, (_, _) => abort("unexpected shaping"))
  let list = app.editors.unwrap()
  let mut focus = None
  for step, (action, w, h, l, t, r, b, k) in a1 {
    match action {
      0 | 2 =>
        assert_true(
          app.editor_viewport(
            w.to_double(),
            h.to_double(),
            2,
            l.to_double(),
            t.to_double(),
            r.to_double(),
            b.to_double(),
            k.to_double(),
          ),
        )
      1 => {
        let row = host.editor_at(13).unwrap()
        let text = row.edit.text + "好"
        focus = Some(row)
        assert_true(
          host.edit(
            Snapshot(row.tag, {
              ..row.edit,
              focused: true,
              text,
              start: text.length(),
              end: text.length(),
              version: 1,
            }),
          ),
        )
      }
      3 => ()
      4 => list.source.clear()
      _ => fail("unknown adaptive input")
    }
    let calls = Ref(0)
    let ok = app.flush(host, bytes => {
      calls.val += 1
      host.apply(bytes, accept=() => action != 2)
    })
    assert_eq(ok, action != 2)
    assert_true(host.base == app.base && calls.val <= 1)
    let rect = host.column.unwrap().rect
    let offset = host.offset.unwrap()
    let count = host.order.length()
    let mut first = 0
    let mut edited = 0
    for i, tag in host.order {
      let row = host.editors[tag]
      if i == 0 {
        first = row.key
      }
      assert_eq(row.key, first + i)
      if row.key == 14 && focus is Some(original) {
        assert_true(physical_equal(row, original) && row.edit.focused)
        assert_true(
          row.rect().y() >= offset &&
          row.rect().y() + 48 <= offset + rect.height(),
        )
        assert_true(
          row.edit.text == "行14·5好" &&
          row.edit.start == 6 &&
          row.edit.end == 6,
        )
        assert_true(app.editor_snapshot(14) == Some((17, tag, row.edit)))
        edited = row.key
      } else {
        assert_eq(row.edit.text, "行\{row.key}·5")
      }
    }
    adaptive_cold(host, if action == 4 { 0 } else { 32 })
    let stats = [1, 2, 4, 5, 6, 7, 8, 9, 27, 11, 12, 13, 14, 15, 16]
      .map(field => app.stat(field).to_string())
      .join(",")
    println(
      "Adaptive A1 step=\{step} rect=\{rect.x().to_int()},\{rect.y().to_int()},\{rect.width().to_int()},\{rect.height().to_int()} offset=\{offset.to_int()} rows=\{first},\{count} focus=\{edited} base=\{host.base} calls=\{calls.val} work=\{stats} native=0,\{host.editor_layouts},0",
    )
  }
  assert_true(
    list.mounts == list.disposals.val &&
    app.stat(30) == 1 &&
    list.window.unwrap().departing.is_empty(),
  )
  assert_true(host.close() && host.is_drained())
  println("Adaptive A1 clean=1")
}

///|
test "invalid insets, coalesced focus and geometry-only shifts" {
  let app = mount(adaptive, 18, 390, 844, 2).unwrap()
  let host = Memory::new(app, (_, _) => abort("unexpected shaping"))
  assert_true(host.tick())
  for bad in [-1.0, 900.0, 0.0 / 0.0, 1.0 / 0.0] {
    assert_false(app.editor_viewport(390, 844, 2, bad, 0, 0, 0, 0))
    assert_false(app.editor_viewport(390, 844, 2, 0, bad, 0, 0, 0))
    assert_false(app.editor_viewport(390, 844, 2, 0, 0, bad, 0, 0))
    assert_false(app.editor_viewport(390, 844, 2, 0, 0, 0, bad, 0))
    assert_false(app.editor_viewport(390, 844, 2, 0, 0, 0, 0, bad))
  }
  assert_false(app.editor_viewport(390, 844, 2, 0, 0, 0, 0, 843.9))
  assert_true(host.tick() && host.base == 1)
  let row = host.editor_at(13).unwrap()
  assert_true(
    host.edit(Snapshot(row.tag, { ..row.edit, focused: true, version: 1, })),
  )
  assert_true(app.editor_viewport(390, 844, 2, 10, 20, 0, 340, 300))
  assert_true(host.tick() && host.offset == Some(188.0))
  assert_true(app.editor_viewport(390, 844, 2, 0, 10, 10, 350, 300))
  assert_true(
    host.tick() &&
    host.column.unwrap().rect == @layout.Rect::new(0, 10, 380, 484),
  )
  assert_true(
    host.edit(Scroll(900)) && host.tick() && host.offset == Some(900.0),
  )
  assert_true(app.editor_viewport(390, 844, 2, 0, 10, 10, 350, 400))
  assert_true(host.tick() && host.offset == Some(624.0))
  assert_true(host.close() && host.is_drained())
}
