///|
test "W1 window layout, scrolling and incarnation turnover" {
  for n in window_sizes {
    let app = mount(rt => editor_fixture_root(rt, n), 17, 320, 120, 2).unwrap()
    let host = Memory::new(app, (_, _) => abort("unexpected shaping"))
    let list = app.editors.unwrap()
    let window = list.window.unwrap()
    let mut old = 0
    let mut events = 0
    let mut invalid = 0
    let commands = Ref(0)
    let rejected = Ref(0)
    for step, action in w1 {
      let before = host.editors.copy()
      let prior = list.rows.copy()
      if action >= 0 {
        let event = EditorEvent::Scroll(action.to_double() / 2)
        let bytes = event.encode(app.generation, app.sequence + 1)
        let op = word(bytes, 24)
        assert_false(app.enqueue(damage(bytes, 20, 1)))
        assert_false(app.enqueue(damage(bytes, 28, 1)))
        assert_false(app.enqueue(damage(bytes, 36, -1)))
        assert_false(host.edit(Scroll(-1)))
        invalid = invalid | (1 << op)
        assert_true(host.edit(event))
        events = events | (1 << op)
      } else if action == -2 {
        assert_true(old > 0)
        assert_false(
          host.edit(Snapshot(old, { ..b_snapshot(4), text: "旧", })),
        )
      } else {
        assert_eq(action, -1)
      }
      let calls = Ref(0)
      assert_true(
        app.flush(host, bytes => {
          calls.val += 1
          let mut pos = 32
          for _ in 0..<word(bytes, 24) {
            let op = word(bytes, pos)
            commands.val = commands.val | (1 << op)
            if host.apply(
                damage(bytes, pos + (if op == 3 { 20 } else { 12 }), -1),
              ) {
              abort("accepted bad window command")
            }
            rejected.val = rejected.val | (1 << op)
            pos += word(bytes, pos + 4)
          }
          host.apply(bytes)
        }),
      )
      assert_true(calls.val <= 1)
      assert_true(editor_fixture_action(app, 90))
      if step == 0 {
        old = host.editor_at(0).unwrap().tag
      }
      let offset = host.editor_offset().unwrap()
      assert_eq(offset, window.offset)
      let root = host.column.unwrap()
      assert_true(root.rect == @layout.Rect::new(0, 0, 320, 120))
      let rows = []
      let mut reuse = 0
      for i, row in list.rows {
        let view = host.editor_at(i).unwrap()
        assert_eq(view.key, row.key)
        assert_eq(view.tag, row.tag)
        assert_true(
          row.bound.val == view.edit &&
          view.edit == { ..b_snapshot(1), focused: false, version: 0, },
        )
        assert_true(list.frames[row.tag].rect == view.rect())
        if before.get(view.tag) is Some(control) {
          assert_true(physical_equal(control, view))
          assert_true(prior.iter().any(r => physical_equal(r, row)))
        } else if before.values().any(v => physical_equal(v, view)) {
          reuse += 1
        }
        let rect = view.rect()
        assert_eq(rect.x(), 0)
        rows.push(
          "\{view.key}:\{view.tag}:\{rect.y()*2}:\{rect.height()*2}:\{rect.width()*2}:\{(rect.y()-offset)*2}",
        )
      }
      for row in prior {
        if !host.editors.contains(row.tag) {
          assert_false(row.owner.is_alive() || app.tree.is_alive(row.node))
        }
      }
      assert_eq(host.order.length(), list.rows.length())
      assert_eq(host.order.length(), host.editors.length())
      let (created, recycled) = host.editor_allocations()
      let peak = host.editor_peak
      let stats = Array::makei(41, i => app.stat(i).to_string()).join(",")
      println(
        "W1 n=\{n} step=\{step} action=\{action} offset=\{offset*2} content=\{root.content.width()*2},\{root.content.height()*2} rows=\{rows.join("/")} work=\{calls.val},\{host.measured},\{host.editor_layouts},\{host.editor_writes},\{created},\{recycled},\{reuse},\{peak} stats=\{stats}",
      )
    }
    assert_true(host.close() && host.is_drained())
    assert_true(
      host.editors.is_empty() &&
      window.gaps.is_empty() &&
      window.index.is_empty(),
    )
    for field in 11..<=16 {
      assert_eq(app.stat(field), 0)
    }
    assert_eq(app.stat(17), app.stat(29))
    assert_eq(app.stat(20), 0)
    println(
      "W1Close n=\{n} events=\{events} invalid=\{invalid} commands=\{commands.val} rejected=\{rejected.val} clean=1",
    )
  }
}

///|
/// End clipping, viewport changes and cap/format rejection are outside
/// the fixed W1 positions, but use the same scrolling and disposal paths.
test "window bounds and malformed scroll sources" {
  let plain = mount(editor, 17, 320, 120, 2).unwrap()
  let old = Memory::new(plain, (_, _) => abort("unexpected shaping"))
  assert_true(old.tick())
  assert_false(old.edit(Scroll(20)))
  assert_true(old.close())
  let app = mount(rt => editor_fixture_root(rt, 32), 17, 320, 120, 2).unwrap()
  let host = Memory::new(app, (_, _) => abort("unexpected shaping"))
  assert_false(host.edit(Scroll(20)))
  assert_true(host.tick())
  assert_false(app.enqueue(EditorEvent::Scroll(100).encode(16, 1)))
  assert_false(app.enqueue(EditorEvent::Scroll(100).encode(17, 2)))
  assert_true(host.edit(Scroll(1424)))
  assert_true(host.tick())
  assert_eq(host.editor_at(0).unwrap().key, 29)
  assert_eq(host.editor_at(3).unwrap().key, 32)
  assert_eq(app.stat(39), 1)
  assert_eq(app.stat(40), 30)
  assert_true(host.resize(320, 200, 2))
  assert_true(host.tick())
  assert_eq(host.editor_offset(), Some(1344.0))
  assert_eq(app.stat(40), 28)
  assert_true(host.edit(Scroll(1600)))
  assert_true(host.tick())
  assert_eq(host.editor_offset(), Some(1344.0))
  let base = host.base
  assert_true(host.tick())
  assert_eq(host.base, base)
  assert_true(host.close() && host.is_drained())
  for height in [0.0, -1.0, 1.0] {
    assert_true(
      mount(
        rt => {
          let items = @delta.rx_list(
            rt,
            Array::makei(128, i => EditorItem::{ key: i + 1, text: "", }),
          )
          column()..windowed_editors(items, _ => (320.0, height))
        },
        17,
        320,
        120,
        2,
      )
      is None,
    )
  }
}
