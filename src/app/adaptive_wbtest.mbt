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

///|
/// 0 viewport, 1 idle or retry, 2 native scroll, 3 remove, 4..11 EditorEvent.
/// Action 9 deliberately refuses the first accent update.
let a2 : Array[(Int32, Int32)] = [
  (0, 390),
  (0, 844),
  (0, 390),
  (4, 0),
  (5, 0),
  (4, 0),
  (6, 0),
  (4, 0),
  (7, 0),
  (8, 0),
  (9, 0),
  (1, 0),
  (10, 0),
  (11, 0),
  (2, 821),
  (2, 0),
  (1, 0),
  (3, 0),
]

///|
test "A2 document geometry, preview, palette and traversal" {
  let app = mount(document, 17, 390, 844, 2).unwrap()
  let host = Memory::new(app, (_, _) => abort("unexpected shaping"))
  let list = app.editors.unwrap()
  for step, (action, arg) in a2 {
    match action {
      0 =>
        assert_true(
          if arg == 390 {
            app.editor_viewport(390, 844, 2, 0, 47, 0, 34, 0)
          } else {
            app.editor_viewport(844, 390, 2, 47, 0, 47, 21, 0)
          },
        )
      1 => ()
      2 => assert_true(host.edit(Scroll(arg.to_double())))
      3 => assert_true(editor_fixture_action(app, 129))
      _ => {
        let event : EditorEvent = match action {
          4 => Down
          5 => Cancel
          6 => Release
          7 => Background
          8 => Foreground
          9 => Accent
          10 => Dark
          11 => Light
          _ => abort("unknown action")
        }
        assert_true(host.edit(event))
      }
    }
    let calls = Ref(0)
    let ok = app.flush(host, bytes => {
      calls.val += 1
      host.apply(bytes, accept=() => action != 9)
    })
    assert_eq(ok, action != 9)
    assert_true(host.base == app.base && calls.val <= 1)
    let rect = host.column.unwrap().rect
    let offset = host.offset.unwrap()
    let mut flags = 0
    let mut split = 0
    if host.toolbar is Some(frame) {
      assert_eq(frame.x, rect.x())
      assert_eq(frame.right, rect.x() + rect.width())
      assert_eq(frame.bottom, rect.y())
      assert_eq(frame.bottom - frame.y, 48.0)
      assert_eq(frame.right - frame.split, 64.0)
      flags = frame.flags
      split = frame.split.to_int()
    }
    let visible = []
    for tag in host.order {
      let field = host.editors[tag]
      assert_eq(field.edit.text, "行\{field.key}·5")
      if field.rect().y() < offset + rect.height() &&
        field.rect().y() + field.rect().height() > offset {
        visible.push(field.key.to_string())
      }
    }
    adaptive_cold(host, if action == 3 { 0 } else { 32 })
    let stats = [1, 2, 3, 44, 45, 4, 5, 6, 7, 8, 9, 27, 11, 12, 13, 14, 15, 16]
      .map(field => app.stat(field).to_string())
      .join(",")
    println(
      "Adaptive A2 step=\{step} rect=\{rect.x().to_int()},\{rect.y().to_int()},\{rect.width().to_int()},\{rect.height().to_int()} split=\{split} flags=\{flags} actions=\{app.stat(43)} offset=\{offset.to_int()} visible=\{visible.join(",")} base=\{host.base} calls=\{calls.val} work=\{stats} native=0,\{host.editor_layouts},0",
    )
  }
  assert_true(
    host.toolbar is None && list.toolbar is None && host.order.is_empty(),
  )
  assert_true(
    list.mounts == list.disposals.val &&
    app.stat(30) == 1 &&
    list.window.unwrap().departing.is_empty(),
  )
  assert_true(host.close() && host.is_drained())
}

///|
test "A2 input validation, cancellation and lifecycle boundaries" {
  let calls = Ref(0)
  let app = mount(
    rt => adaptive(rt)..document_toolbar(() => calls.val += 1),
    17,
    390,
    844,
    2,
  ).unwrap()
  let host = Memory::new(app, (_, _) => abort("unexpected shaping"))
  assert_false(host.edit(Down))
  let commands = Ref(0)
  let rejected = Ref(0)
  assert_true(
    app.flush(host, bytes => {
      let mut pos = 32
      for _ in 0..<word(bytes, 24) {
        let op = word(bytes, pos)
        commands.val = commands.val | (1 << op)
        if host.apply(damage(bytes, pos + (if op == 3 { 20 } else { 12 }), -1)) {
          abort("malformed document frame accepted")
        }
        if op == 5 {
          if host.apply(damage(bytes, pos + 8, 16)) ||
            host.apply(damage(bytes, pos + 36, 0x7FF80000)) {
            abort("invalid toolbar frame accepted")
          }
        }
        rejected.val = rejected.val | (1 << op)
        pos += word(bytes, pos + 4)
      }
      host.apply(bytes)
    }),
  )
  let mut events = 0
  let mut invalid = 0
  let actions : Array[EditorEvent] = [
    Down,
    Cancel,
    Release,
    Background,
    Foreground,
    Accent,
    Dark,
    Light,
    Activate,
  ]
  for i, action in actions {
    let bytes = action.encode(app.generation, app.sequence + 1)
    let op = word(bytes, 24)
    assert_eq(op, i + 4)
    for (pos, value) in [(12, 16), (16, 0), (20, 1), (28, -1), (24, 13)] {
      assert_false(app.enqueue(damage(bytes, pos, value)))
    }
    invalid = invalid | (1 << op)
    assert_true(host.edit(action) && host.tick())
    events = events | (1 << op)
  }
  assert_eq(calls.val, 1)
  for event in [Down, Background, Release, Down, Activate, Foreground, Release] {
    assert_true(host.edit(event))
  }
  assert_true(host.tick() && calls.val == 1)
  assert_true(host.edit(Down) && host.edit(Release) && host.edit(Release))
  assert_true(host.tick() && calls.val == 2)
  assert_true(host.edit(Down) && host.tick())
  let next = host.reconnect(18, 390, 844, 2).unwrap()
  assert_true(next.tick() && host.is_drained())
  assert_eq(next.toolbar.unwrap().flags, 5)
  assert_true(next.edit(Release) && next.tick() && calls.val == 2)
  assert_true(app.dismiss_toolbar())
  assert_false(app.flush(next, _ => false))
  assert_true(next.toolbar is Some(_) && next.edit(Activate))
  assert_true(next.tick() && next.toolbar is None && calls.val == 2)
  assert_false(next.edit(Activate))
  assert_true(next.close() && next.is_drained())
  println(
    "Adaptive A2 clean=1 events=\{events} invalid=\{invalid} commands=\{commands.val} rejected=\{rejected.val}",
  )
}
