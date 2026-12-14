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

///|
/// 0 mount, 1 font (reject), 2 retry/idle, 3 font, 4 local exit.
let a3 : Array[(Int32, Int32)] = [
  (0, 1000),
  (1, 1250),
  (2, 0),
  (3, 1000),
  (3, 1000),
  (2, 0),
  (4, 0),
]

///|
test "A3 article title, native edit scale and confirmation" {
  let app = mount(article, 17, 390, 844, 2).unwrap()
  let host = Memory::new(app, (text, size) => {
    guard text == "A中文🙂" && text.length() == 5 else {
      abort("wrong title")
    }
    (size * 4, size * 1.5, size)
  })
  assert_eq(
    app.title_runs(),
    b"\x00\x01\x10\x00\x01\x03\x12\x01\x03\x05\x10\x00",
  )
  let list = app.editors.unwrap()
  let mut previous = 0
  for step, (action, arg) in a3 {
    match action {
      0 => assert_true(app.editor_viewport(390, 844, 2, 0, 47, 0, 34, 0))
      1 | 3 => assert_true(host.edit(FontScale(arg)))
      2 => ()
      4 => assert_true(editor_fixture_action(app, 129))
      _ => fail("unknown rich input")
    }
    let calls = Ref(0)
    let ok = app.flush(host, bytes => {
      calls.val += 1
      let pos = if word(bytes, 32) == 1 { 32 + word(bytes, 36) } else { 32 }
      if word(bytes, pos) == 5 && word(bytes, pos + 4) == 64 {
        for
          (offset, value) in [
            (56, 0),
            (56, -1),
            (56, 2147483647),
            (60, 499),
            (60, 4001),
          ] {
          if host.apply(damage(bytes, pos + offset, value)) {
            abort("bad toolbar reference")
          }
        }
      }
      host.apply(bytes, accept=() => action != 1)
    })
    assert_eq(ok, action != 1)
    assert_true(host.base == app.base && calls.val <= 1)
    let rect = host.column.unwrap().rect
    let mut permille = 0
    if action != 4 {
      let frame = host.toolbar.unwrap()
      assert_eq(frame.split, 326.0)
      assert_eq(frame.bottom, rect.y())
      permille = frame.permille
      assert_eq(permille, if step == 2 { 1250 } else { 1000 })
      assert_eq(host.shown, frame.paragraph)
      let p = host.pool[host.shown]
      assert_eq(p.text, "A中文🙂")
      assert_eq(p.size, if step == 2 { 20.0 } else { 16.0 })
      if step == 1 || step >= 4 {
        assert_eq(host.shown, previous)
      }
      let token = app.tree
        .committed_frame(list.toolbar.unwrap().title)
        .unwrap()
        .shaped_text_id()
        .to_u64()
        .to_int()
      assert_eq(token == host.shown, action != 1)
      previous = host.shown
      for i, tag in host.order {
        let field = host.editors[tag]
        assert_eq(field.key, i + 1)
        assert_eq(field.edit.text, "行\{i+1}·5")
      }
    } else {
      assert_true(
        host.toolbar is None && host.pool.is_empty() && host.order.is_empty(),
      )
    }
    adaptive_cold(host, if action == 4 { 0 } else { 32 })
    let stats = [1, 2, 3, 44, 45, 4, 5, 6, 7, 8, 9, 27, 11, 12, 13, 14, 15, 16]
      .map(field => app.stat(field).to_string())
      .join(",")
    println(
      "Adaptive A3 step=\{step} scale=\{permille} y=\{rect.y().to_int()} rows=\{host.order.length()} base=\{host.base} calls=\{calls.val} work=\{stats} pool=\{host.measured},\{host.retired},\{host.pool.length()} native=0,\{host.editor_layouts},0",
    )
  }
  assert_true(
    app.stat(30) == 1 &&
    list.mounts == list.disposals.val &&
    list.window.unwrap().departing.is_empty(),
  )
  assert_true(host.close() && host.is_drained())
  println("Adaptive A3 clean=1")
}

///|
test "A3 UTF-16 run and scale boundaries" {
  let a : TitleRun = { start: 0, end: 3, size: 16, bold: false, }
  let b : TitleRun = { start: 3, end: 5, size: 18, bold: true, }
  for
    runs in [
      [],
      [a],
      [b],
      [b, a],
      [{ ..a, start: -1, }, b],
      [{ ..a, end: 0, }, b],
      [{ ..a, end: 4, }, { ..b, start: 4, }],
      [{ ..a, end: 2, }, b],
      [a, { ..b, start: 2, }],
      [a, { ..b, end: 6, }],
      [a, { ..b, size: 0, }],
      [a, { ..b, size: 256, }],
    ] {
    assert_true(RichTitle::new("A中文🙂", runs) is None)
  }
  assert_true(RichTitle::new("A中文🙂", [a, b]) is Some(_))
  for n in [32, 33] {
    let runs = Array::makei(n, i => TitleRun::{ ..a, start: i, end: i + 1, })
    assert_eq(RichTitle::new("A".repeat(n), runs) is Some(_), n == 32)
  }
  for n in [255, 256] {
    assert_eq(
      RichTitle::new("A".repeat(n), [{ ..a, end: n, size: 255, }]) is Some(_),
      n == 255,
    )
  }
  for text in ["A\nB", "A\rB"] {
    assert_true(RichTitle::new(text, [a]) is None)
  }
  let app = mount(article, 17, 390, 844, 2).unwrap()
  let bad = Ref(true)
  let h = Memory::new(app, (_, _) => {
    if bad.val {
      (0, 0, 0)
    } else {
      (60, 24, 16)
    }
  })
  assert_false(h.edit(FontScale(1250)))
  assert_false(h.tick())
  bad.val = false
  assert_true(h.tick())
  for v in [-1, 0, 499, 4001, 2147483647] {
    assert_false(h.edit(FontScale(v)))
  }
  let bytes = FontScale(1250).encode(17, 1)
  for (pos, v) in [(8, 40), (12, 16), (16, 2), (20, 1), (24, 14)] {
    assert_false(app.enqueue(damage(bytes, pos, v)))
  }
  for v in [500, 4000, 1000] {
    assert_true(h.edit(FontScale(v)) && h.tick())
    assert_eq(h.toolbar.unwrap().permille, v)
  }
  assert_true(h.close() && h.is_drained())
  let plain = mount(document, 17, 390, 844, 2).unwrap()
  let simple = Memory::new(plain, (_, _) => abort("unexpected title"))
  assert_true(simple.tick())
  assert_false(simple.edit(FontScale(1250)))
  assert_true(simple.close() && simple.is_drained())
  let mask = 1 << word(bytes, 24)
  println("A3 validation events=\{mask} invalid=\{mask} runs=1")
}

///|
priv struct BaselineFont {
  mut ascent : Double
}

///|
impl @layout.TextMeasurer for BaselineFont with fn measure(self, text, _, _, _) {
  let value = if text == "peer" { 14.0 } else { self.ascent }
  @layout.TextMeasureResult::new(
    size=@layout.Size::new(24, 24),
    first_baseline=value,
    last_baseline=value,
    line_count=1,
  )
}

///|
impl @layout.TextMeasurer for BaselineFont with fn release(_, _) {
  abort("no resources allocated")
}

///|
fn baseline_sample(ascents : Array[Double]) -> Array[@layout.LayoutFrame] raise {
  let rt = @delta.Runtime::new()
  let owner = rt.create_scope()
  let tree = @layout.LayoutEngine::new(rt)
  let style = @layout.block_style()
    .with_size(@layout.px(24), @layout.px(24))
    .with_overflow(@layout.OverflowAxes::both(Hidden))
  let row = tree.create_node(
    owner~,
    style=@layout.flex_row().with_align_items(Baseline),
  )
  let ancestor = tree.create_node(owner~, style~)
  let text = tree.create_text_node("A中文🙂", owner~, style~)
  let peer = tree.create_text_node("peer", owner~, style~)
  assert_true(
    tree.set_children(row, [ancestor, peer]) &&
    tree.append_child(ancestor, text),
  )
  let font : BaselineFont = { ascent: 0, }
  let mut frames = []
  for i, next in ascents {
    font.ascent = next
    if i > 0 {
      assert_true(tree.invalidate_text_measurement(text))
    }
    let solved = tree.compute(row, 100, 100, font, scale_factor=2)
    frames = [row, ancestor, text, peer].map(node => {
      tree.committed_frame(node).unwrap()
    })
    let gap = frames[1].rect().y() + frames[2].rect().y() - frames[3].rect().y()
    assert_eq(gap, 14.0 - next)
    assert_eq(frames[2].rect(), @layout.Rect::new(0, 0, 24, 24))
    assert_eq(frames[3].first_baseline(), Some(14.0))
    assert_eq(frames[1].first_baseline(), Some(next))
    assert_eq(frames[2].first_baseline(), Some(next))
    if ascents.length() > 1 {
      let cold = baseline_sample([next])
      for j, observed in frames {
        assert_eq(observed, cold[j])
      }
      if i > 0 {
        assert_eq(solved.stats.text_measure_calls, 1)
      }
      println(
        "A3 baseline step=\{i} ascent=\{next.to_int()} gap=\{gap.to_int()} cold=\{cold.length()} probes=\{solved.stats.text_measure_calls}",
      )
    }
    let idle = tree.compute(row, 100, 100, font, scale_factor=2)
    assert_eq(idle.stats, @layout.SolverStats::zero())
    assert_true(idle.patches.is_empty())
  }
  owner.dispose()
  assert_true(tree.diagnostics().is_clean() && rt.diagnostics().is_clean())
  frames
}

///|
test "A3 fixed text propagates its baseline through a wrapper" {
  ignore(baseline_sample([10, 18, 10]))
}

///|
test "A3 large type reserves vertical space through reconnect and restore" {
  let app = mount(article, 17, 390, 844, 2).unwrap()
  let h = Memory::new(app, (_, size) => (size * 4, size * 1.5, size))
  assert_true(h.tick() && h.edit(FontScale(4000)) && h.tick())
  let title = h.toolbar.unwrap()
  assert_true(title.bottom - title.y >= 96)
  let first = h.editor_at(0).unwrap()
  assert_true(first.rect().height() >= 96)
  assert_eq(h.column.unwrap().rect.y(), title.bottom)
  let fresh = h.reconnect(18, 390, 844, 2).unwrap()
  assert_true(h.is_drained() && fresh.tick())
  assert_eq(fresh.toolbar.unwrap().permille, 4000)
  assert_true(fresh.edit(FontScale(1000)) && fresh.tick())
  assert_eq(fresh.column.unwrap().rect.y(), 48.0)
  assert_eq(fresh.editor_at(0).unwrap().rect().height(), 48.0)
  assert_true(fresh.close() && fresh.is_drained())
}

///|
test "A3 unconfirmed local removal retires into the old pool on reconnect" {
  let app = mount(article, 17, 390, 844, 2).unwrap()
  let h = Memory::new(app, (_, size) => (size * 4, size * 1.5, size))
  assert_true(h.tick())
  assert_true(app.dismiss_toolbar())
  let fresh = h.reconnect(18, 390, 844, 2).unwrap()
  assert_true(h.is_drained())
  assert_true(fresh.tick() && fresh.toolbar is None && fresh.measured == 0)
  assert_true(fresh.close() && fresh.is_drained())
}

///|
/// Start drawing P, redraw, tint, refuse scale, retry, replace pool,
/// finish P, draw R, idle, remove locally, close and finish R without a tick.
let a4 : Array[(Int32, Int32)] = [
  (0, 1000),
  (1, 0),
  (2, 0),
  (3, 1250),
  (4, 0),
  (5, 0),
  (6, 0),
  (7, 0),
  (8, 0),
  (9, 0),
  (10, 0),
]

///|
test "A4 candidate, adoption and late draws across pools" {
  let app = mount(article, 17, 390, 844, 2).unwrap()
  let old = Memory::new(app, (_, size) => (4 * size, 1.5 * size, size))
  let list = app.editors.unwrap()
  let mut host = old
  let mut late = None
  let mut prior = 0
  let mut adopted = 0
  let mut draws = 0
  let mut refused = 0
  for step, (op, arg) in a4 {
    match op {
      0 => assert_true(app.editor_viewport(390, 844, 2, 0, 47, 0, 34, 0))
      1 | 4 | 7 | 8 => ()
      2 => assert_true(host.edit(Accent))
      3 => assert_true(host.edit(FontScale(arg)))
      5 => {
        host = old.reconnect(18, 390, 844, 2).unwrap()
        assert_true(app.editor_viewport(390, 844, 2, 0, 47, 0, 34, 0))
        assert_true(old.closed && old.begin_draw(2) is None)
        assert_eq(old.pool.length(), 1)
        prior = 0
      }
      6 | 10 => {
        if op == 10 {
          assert_true(app.stat(30) == 1 && list.mounts == list.disposals.val)
          assert_true(host.close() && !host.is_drained())
        }
        let finish : () -> Bool = late.unwrap()
        assert_true(finish() && !finish())
        late = None
        assert_true(old.is_drained())
        if op == 10 {
          assert_true(host.is_drained())
          println("Adaptive A4 clean=1")
          continue
        }
      }
      9 => assert_true(editor_fixture_action(app, 129))
      _ => fail("unknown draw action")
    }
    let calls = Ref(0)
    let candidate = Ref(0)
    let ok = app.flush(host, bytes => {
      calls.val += 1
      host.apply(bytes, accept=() => {
        candidate.val = host.candidate
        op != 3
      })
    })
    assert_eq(ok, op != 3)
    assert_eq(host.candidate, 0)
    assert_true(host.base == app.base && calls.val <= 1)
    if op != 9 {
      let frame = host.toolbar.unwrap()
      let token = app.tree
        .committed_frame(list.toolbar.unwrap().title)
        .unwrap()
        .shaped_text_id()
        .to_u64()
        .to_int()
      if calls.val != 0 {
        assert_eq(candidate.val, token)
      }
      if op == 3 {
        refused = token
        assert_true(
          token != prior && host.shown == prior && !host.pool[prior].tree,
        )
      } else {
        assert_eq(host.shown, token)
        if op == 4 {
          assert_eq(host.shown, refused)
        }
      }
      if host.shown != prior {
        adopted += 1
        prior = host.shown
      }
      assert_eq(frame.paragraph, prior)
      let p = host.pool[prior]
      assert_eq(p.text, "A中文🙂")
      assert_eq(p.size, if step < 4 { 16.0 } else { 20.0 })
      assert_eq(frame.flags, if step < 2 { 1 } else { 5 })
      assert_eq(frame.bottom, host.column.unwrap().rect.y())
      assert_eq(frame.split, 326.0)
      if op == 0 || op == 7 {
        late = Some(host.begin_draw(2).unwrap())
        draws += 1
      } else if op == 1 || op == 2 || op == 4 || op == 5 {
        let finish = host.begin_draw(2).unwrap()
        assert_true(finish() && !finish())
        draws += 1
      }
      for i, tag in host.order {
        let row = host.editors[tag]
        assert_eq(row.key, i + 1)
        assert_eq(row.edit.text, "行\{i+1}·5")
      }
    } else {
      assert_true(host.toolbar is None && host.begin_draw(2) is None)
      assert_true(
        host.pool.length() == 1 &&
        host.pool[prior].draws == 1 &&
        !host.pool[prior].tree,
      )
    }
    adaptive_cold(host, if op == 9 { 0 } else { 32 })
    let held = host.pool.values().fold(init=0, (n, p) => n + p.draws)
    let stats = [1, 2, 3, 44, 45, 4, 5, 6, 7, 8, 9, 27, 11, 12, 13, 14, 15, 16]
      .map(field => app.stat(field).to_string())
      .join(",")
    let epoch = host.generation - 16
    let detached = if old.closed { old.pool.length() } else { 0 }
    println(
      "Adaptive A4 step=\{step} epoch=\{epoch} candidate=\{candidate.val} shown=\{host.shown} y=\{host.column.unwrap().rect.y().to_int()} rows=\{host.order.length()} base=\{host.base} calls=\{calls.val} work=\{stats} pool=\{host.measured},\{host.retired},\{host.pool.length()},\{host.freed},\{held},\{detached} paint=\{adopted},\{draws} native=0,\{host.editor_layouts},0,0",
    )
  }
}

///|
test "A4 refused scale can be superseded by removal, close or a new pool" {
  for action in 0..<3 {
    let app = mount(article, 17, 390, 844, 2).unwrap()
    let h = Memory::new(app, (_, size) => (4 * size, 1.5 * size, size))
    assert_true(h.tick())
    let p = h.pool[h.shown]
    let first = h.begin_draw(2).unwrap()
    let second = h.begin_draw(2).unwrap()
    assert_true(h.edit(FontScale(1250)))
    let observed = Ref(false)
    assert_false(
      app.flush(h, bytes => {
        h.apply(bytes, accept=() => {
          observed.val = !p.tree &&
            p.draws == 2 &&
            h.candidate != h.shown &&
            h.pool[h.candidate].tree &&
            h.pool[h.candidate].size == 20
          false
        })
      }),
    )
    assert_true(observed.val && h.candidate == 0)
    assert_true(second() && !second() && p.draws == 1)
    if action == 0 {
      assert_true(editor_fixture_action(app, 129))
      assert_true(h.tick() && h.shown == 0 && h.pool.length() == 1)
    }
    if action == 2 {
      let fresh = h.reconnect(18, 390, 844, 2).unwrap()
      assert_true(fresh.tick())
      assert_true(fresh.pool[fresh.shown].size == 20)
      assert_false(physical_equal(p, fresh.pool[fresh.shown]))
      assert_true(fresh.close() && fresh.is_drained())
    } else {
      assert_true(h.close())
    }
    assert_true(h.pool.length() == 1 && !h.is_drained())
    assert_true(first() && !first() && h.is_drained())
  }
}

///|
/// Mount, start a local decode, complete, scroll, refuse a completion,
/// retry or idle, then remove. Shared with all native replays.
let a5 : Array[(Int32, Int32)] = [
  (0, 0),
  (1, 5),
  (2, 0),
  (1, 6),
  (2, 64),
  (1, 7),
  (3, 98),
  (4, 88),
  (5, 0),
  (3, 0),
  (1, 8),
  (2, 88),
  (3, 909),
  (3, 0),
  (5, 0),
  (6, 0),
]

///|
test "A5 illustration sizing, rejection, anchor and rebind" {
  let app = mount(article, 17, 390, 844, 2).unwrap()
  let h = Memory::new(app, (_, size) => (4 * size, 1.5 * size, size))
  let mut request = 0
  let mut events = 0
  let mut invalid = 0
  let commands = Ref(0)
  for step, (op, arg) in a5 {
    let tag = h.editor_at(0).map(r => r.tag).unwrap_or(0)
    match op {
      0 => assert_true(app.editor_viewport(390, 844, 2, 0, 47, 0, 34, 0))
      1 => {
        request = arg
        assert_false(h.edit(Request(tag, 0)))
        assert_true(h.edit(Request(tag, request)))
        assert_false(h.edit(Request(tag, request)))
        events = events | (1 << 14)
        invalid = invalid | (1 << 14)
      }
      2 | 4 => {
        assert_false(h.edit(Decoded(tag, request, 80, 0)))
        assert_false(h.edit(Decoded(tag, request, 16385, 1)))
        assert_false(h.edit(Decoded(tag, request + 1, 80, arg)))
        let result = Decoded(tag, request, if arg == 0 { 0 } else { 80 }, arg)
        assert_true(h.edit(result))
        assert_false(h.edit(result))
        events = events | (1 << 15)
        invalid = invalid | (1 << 15)
      }
      3 => assert_true(h.edit(Scroll(arg.to_double())))
      5 => ()
      6 => assert_true(editor_fixture_action(app, 129))
      _ => fail("unknown image action")
    }
    let calls = Ref(0)
    let ok = app.flush(h, bytes => {
      calls.val += 1
      let mut pos = 32
      for _ in 0..<word(bytes, 24) {
        if word(bytes, pos) == 6 {
          if h.apply(damage(bytes, pos + 12, -1)) ||
            h.apply(damage(bytes, pos + 8, -1)) ||
            (
              word(bytes, pos + 4) == 40 &&
              h.apply(damage(bytes, pos + 36, 0x7ff80000))
            ) {
            abort("invalid picture accepted")
          }
          commands.val = commands.val | (1 << 6)
        }
        pos += word(bytes, pos + 4)
      }
      h.apply(bytes, accept=() => op != 4)
    })
    assert_eq(ok, op != 4)
    assert_true(h.base == app.base && calls.val <= 1)
    let offset = h.offset.unwrap()
    let height = h.picture.map(p => p.height).unwrap_or(0)
    let token = h.picture.map(p => p.token).unwrap_or(0)
    let live = op != 6
    let bound = h.picture is Some(p) && p.tag > 0
    if h.picture is Some(p) {
      assert_true(p.width == 80 && p.y == 0)
      if bound {
        assert_eq(p.tag, h.editor_at(0).unwrap().tag)
      }
    }
    let extent = h.column.unwrap().content.height()
    assert_true(
      offset >= 0 &&
      offset <= (extent - h.column.unwrap().rect.height()).max(0.0),
    )
    let mut first = 0
    let mut top = 0
    for i, id in h.order {
      let row = h.editors[id]
      assert_eq(row.edit.text, "行\{row.key}·5")
      assert_true(
        row.rect() ==
        @layout.Rect::new(0, (row.key - 1).to_double() * 48 + height, 390, 48),
      )
      if first == 0 && row.rect().y() + 48 > offset {
        first = row.key
        top = ((if first == 1 { 0.0 } else { row.rect().y() }) - offset).to_int()
      }
      if i > 0 {
        assert_eq(row.key, h.editor_at(i - 1).unwrap().key + 1)
      }
    }
    if live {
      assert_eq(extent, 32 * 48 + height)
      assert_eq(h.toolbar.unwrap().paragraph, 2)
      if step >= 6 && step <= 8 {
        assert_true(first == 2 && top == -10)
      }
      if step == 7 {
        assert_true(token == 0 && offset == 98 && app.stat(47) == 7)
      }
      if step == 8 {
        assert_true(token == 7 && offset == 146)
      }
      if step == 13 {
        assert_true(
          token == 8 && h.editor_at(0).unwrap().tag != 1 && h.editor_reused > 0,
        )
      }
    } else {
      assert_true(
        h.order.is_empty() &&
        h.picture is None &&
        h.pool.is_empty() &&
        app.stat(30) == 1,
      )
    }
    let stats = [1, 2, 3, 44, 45, 4, 5, 6, 7, 8, 9, 27, 11, 12, 13, 14, 15, 16]
      .map(field => app.stat(field).to_string())
      .join(",")
    let visible = if bound && offset < height { 1 } else { 0 }
    let binding = if bound { 1 } else { 0 }
    println(
      "Adaptive A5 step=\{step} image=\{app.stat(46)},\{app.stat(47)},\{token},\{height},\{binding},\{visible} anchor=\{offset},\{first},\{top} rows=\{h.order.length()} base=\{h.base} calls=\{calls.val} work=\{stats} native=0,\{h.editor_layouts},0",
    )
  }
  assert_true(h.close() && h.is_drained())
  println(
    "Adaptive A5 clean=1 events=\{events} invalid=\{invalid} rejected=\{commands.val}",
  )
}

///|
test "A5 picture releases when header alone leaves or the root closes" {
  for dismiss in [false, true] {
    let app = mount(article, 17, 390, 844, 2).unwrap()
    let h = Memory::new(app, (_, size) => (4 * size, 1.5 * size, size))
    assert_true(h.tick())
    let tag = h.editor_at(0).unwrap().tag
    assert_true(h.edit(Request(tag, 5)) && h.tick())
    assert_true(h.edit(Decoded(tag, 5, 80, 64)) && h.tick())
    let picture = app.editors.unwrap().window.unwrap().picture
    let node = picture.node.unwrap()
    assert_eq(app.stat(47), 5)
    if dismiss {
      assert_true(app.dismiss_toolbar())
      assert_true(h.tick())
      assert_true(h.picture is None && !app.tree.is_alive(node))
      assert_eq(h.editor_at(0).unwrap().rect().y(), 0.0)
      assert_false(h.edit(Request(tag, 6)))
    }
    assert_true(h.close() && h.is_drained())
    assert_true(!app.tree.is_alive(node))
    assert_eq(app.stat(47), 0)
  }
}

///|
/// The producer's cursor can still be invalid on the first idle tick.
/// Neither the source error nor the retained dirty span owns a native result.
test "A5 refused source cannot swallow an accepted illustration" {
  for mode in 0..<6 {
    for scroll in [false, true] {
      for fault in 0..<7 {
        let app = mount(article, 17, 390, 844, 2).unwrap()
        let h = Memory::new(app, (_, size) => (4 * size, 1.5 * size, size))
        let list = app.editors.unwrap()
        let source = list.source
        assert_true(h.tick())
        let row = h.editor_at(0).unwrap()
        let tag = row.tag
        if mode > 0 {
          assert_true(h.edit(Request(tag, 5)) && h.tick())
        }
        if mode == 1 {
          assert_true(h.edit(Decoded(tag, 5, 80, 64)) && h.tick())
        }
        let height = [40, 40, 40, 64, 88, 40][mode]
        let token = if mode >= 2 && mode <= 4 { 5 } else { 0 }
        assert_true(
          h.edit(
            match mode {
              0 | 1 => Request(tag, 5 + mode)
              5 => Decoded(tag, 5, 0, 0)
              _ => Decoded(tag, 5, 80, height)
            },
          ),
        )
        let original = source.peek_at(3).unwrap()
        let duplicate = EditorItem::{ key: 2, text: "dup", }
        match fault {
          0 => source.set(3, duplicate)
          1 => ignore(source.splice(3, 1, inserted=[duplicate]))
          2 | 3 => {
            let next = source.peek_array()
            next[3] = duplicate
            if fault == 2 {
              source.replace_data(next)
            } else {
              app.rt.batch(() => {
                source.clear()
                source.push_all(next)
              })
            }
          }
          4 => assert_true(app.editor_branch(Some(duplicate)))
          5 => source.set(3, { key: 0, text: "bad", })
          _ => source.set(3, { key: 4, text: Array::make(257, "a").join(""), })
        }
        if scroll {
          assert_true(h.edit(Scroll(98)))
        }
        let old = h.picture
        let base = h.base
        let calls = Ref(0)
        let tick = () => {
          app.flush(h, bytes => {
            calls.val += 1
            h.apply(bytes, accept=() => true)
          })
        }
        assert_false(tick())
        assert_true(h.base == base && h.picture == old && calls.val == 0)
        for repair in [false, true] {
          if repair {
            if fault == 4 {
              assert_true(app.editor_branch(None))
            } else {
              source.set(3, original)
            }
          }
          calls.val = 0
          assert_true(tick() && calls.val <= 1)
          assert_true(
            h.picture is Some(p) &&
            p.tag == tag &&
            p.token == token &&
            p.height == height.to_double(),
          )
          assert_true(physical_equal(row, h.editor_at(0).unwrap()))
          assert_eq(row.rect().y(), height.to_double())
          assert_eq(h.editor_at(3).unwrap().edit.text, original.text)
          assert_eq(h.offset.unwrap(), if scroll { 98.0 } else { 0.0 })
          assert_eq(app.stat(40), if scroll && height == 40 { 2 } else { 1 })
          assert_eq(list.refused, 1)
          assert_true(!list.retry && app.base == h.base)
          calls.val = 0
          assert_true(tick() && calls.val == 0)
        }
        assert_true(h.close() && h.is_drained())
      }
    }
  }
}

///|
/// Same projection boundary with no change in image token or dimensions.
/// A retry must publish the other consumed changes without replaying input.
test "A5 refused source retains header effects even if decoding fails" {
  let app = mount(article, 17, 390, 844, 2).unwrap()
  let h = Memory::new(app, (_, size) => (4 * size, 1.5 * size, size))
  let list = app.editors.unwrap()
  let source = list.source
  assert_true(h.tick())
  let tag = h.editor_at(0).unwrap().tag
  let item = source.peek_at(3).unwrap()
  let inputs : Array[(EditorEvent, Int32)] = [
    (Accent, 5),
    (Dark, 13),
    (Light, 5),
    (Down, 7),
    (Cancel, 5),
    (Down, 7),
    (Release, 5),
    (Down, 7),
    (Background, 5),
  ]
  for i, pair in inputs {
    let request = i + 5
    assert_true(h.edit(Request(tag, request)) && h.tick())
    let before = h.base
    assert_true(h.edit(Decoded(tag, request, 0, 0)) && h.edit(pair.0))
    source.set(3, { key: 2, text: "dup", })
    assert_false(h.tick())
    assert_eq(h.base, before)
    assert_true(h.tick())
    assert_eq(h.toolbar.unwrap().flags, pair.1)
    assert_eq(h.base, before + 1)
    assert_true(h.picture is Some(p) && p.token == 0 && p.height == 40)
    source.set(3, item)
    assert_true(h.tick() && h.tick())
    assert_eq(h.base, before + 1)
    if pair.0 is Release {
      // The successful retry also published the preview. Return to the
      // toolbar before exercising the next press and background transition.
      let page = h.preview().unwrap().0
      assert_true(h.edit(BackStart(page, 1)) && h.edit(BackCommit(page, 1)))
      assert_true(h.tick() && h.preview() is None)
    }
  }
  assert_eq(app.stat(43), 1)
  assert_true(h.close() && h.is_drained())
}

///|
/// (branch, action). 0 mount, 1/2 request A/B, 3/4 deliver A/B,
/// 5 scroll to end, 6/7 remove/restore first row, 8 foreign completion,
/// 9 reconnect, 10/11 background/foreground, 12 refuse A, 13 idle/retry,
/// 14 remove all locally, 15 close, 16 close then deliver failure.
/// A uses truncated data on branches 2 and 10.
let a6 : Array[(Int32, Int32)] = [
  (1, 0),
  (1, 1),
  (1, 2),
  (1, 4),
  (1, 3),
  (1, 13),
  (1, 14),
  (1, 15),
  (2, 0),
  (2, 1),
  (2, 2),
  (2, 4),
  (2, 3),
  (2, 13),
  (2, 14),
  (2, 15),
  (3, 0),
  (3, 1),
  (3, 5),
  (3, 3),
  (3, 13),
  (3, 14),
  (3, 15),
  (4, 0),
  (4, 1),
  (4, 6),
  (4, 7),
  (4, 2),
  (4, 3),
  (4, 4),
  (4, 13),
  (4, 14),
  (4, 15),
  (5, 0),
  (5, 1),
  (5, 8),
  (5, 3),
  (5, 13),
  (5, 14),
  (5, 15),
  (6, 0),
  (6, 1),
  (6, 9),
  (6, 2),
  (6, 3),
  (6, 4),
  (6, 13),
  (6, 14),
  (6, 15),
  (7, 0),
  (7, 1),
  (7, 10),
  (7, 11),
  (7, 12),
  (7, 13),
  (7, 13),
  (7, 14),
  (7, 15),
  (8, 0),
  (8, 1),
  (8, 12),
  (8, 2),
  (8, 4),
  (8, 13),
  (8, 14),
  (8, 15),
  (9, 0),
  (9, 1),
  (9, 14),
  (9, 3),
  (9, 13),
  (9, 15),
  (10, 0),
  (10, 1),
  (10, 16),
]

///|
fn race_memory() -> Memory {
  Memory::new(mount(article, 17, 390, 844, 2).unwrap(), (_, size) => {
    (4 * size, 1.5 * size, size)
  })
}

///|
test "A6 out of order, reuse, cancellation and late delivery" {
  let mut h = race_memory()
  let mut a : ((Memory, Int32, Int32) -> Bool)? = None
  let mut b : ((Memory, Int32, Int32) -> Bool)? = None
  let mut owner = None
  let mut tag = 0
  for step, (branch, op) in a6 {
    if op == 0 && step > 0 {
      h = race_memory()
    }
    let app = h.app
    let seq = app.sequence
    let mut delivered = false
    match op {
      0 => assert_true(app.editor_viewport(390, 844, 2, 0, 47, 0, 34, 0))
      1 => {
        let row = h.editor_at(0).unwrap()
        tag = row.tag
        owner = Some(row)
        a = h.request_picture(tag, 5)
        assert_true(a is Some(_))
      }
      2 => {
        let next = h.editor_at(0).unwrap()
        assert_eq(next.key, 1)
        if branch == 4 {
          assert_not_eq(next.tag, tag)
        }
        b = h.request_picture(next.tag, 6)
        assert_true(b is Some(_))
      }
      3 | 12 => {
        let send = a.unwrap()
        delivered = if branch == 2 { send(h, 0, 0) } else { send(h, 80, 64) }
        assert_eq(delivered, op == 12 || branch == 5)
        assert_false(send(h, 0, 0))
        a = None
      }
      4 => {
        let send = b.unwrap()
        delivered = send(h, 80, 88)
        assert_true(delivered && !send(h, 80, 88))
        b = None
      }
      5 => assert_true(h.edit(Scroll(861)))
      6 => assert_true(editor_fixture_action(app, 19))
      7 => assert_true(editor_fixture_action(app, 130))
      8 => {
        let other = race_memory()
        assert_true(other.tick())
        assert_eq(other.editor_at(0).unwrap().tag, tag)
        let wrong = other.request_picture(tag, 5).unwrap()
        assert_true(other.tick())
        assert_false(wrong(h, 80, 64))
        assert_eq(other.app.stat(46), 5)
        assert_true(other.close() && other.is_drained())
      }
      9 => {
        let previous = h
        h = h.reconnect(18, 390, 844, 2).unwrap()
        assert_true(previous.is_drained())
        assert_true(app.editor_viewport(390, 844, 2, 0, 47, 0, 34, 0))
      }
      10 => assert_true(h.edit(Background))
      11 => assert_true(h.edit(Foreground))
      13 => ()
      14 => assert_true(editor_fixture_action(app, 129))
      15 | 16 => {
        if op == 15 {
          assert_true(
            h.order.is_empty() &&
            h.picture is None &&
            h.pool.is_empty() &&
            app.stat(30) == 1,
          )
        }
        assert_true(h.close() && h.is_drained())
        if op == 16 {
          let send = a.unwrap()
          assert_false(send(h, 0, 0))
          a = None
        }
        assert_true(a is None && b is None && h.is_drained())
        owner = None
        println("Adaptive A6 step=\{step} case=\{branch} clean=1")
        continue
      }
      _ => fail("unknown image race action")
    }
    if op == 3 || op == 4 || op == 8 || op == 12 {
      assert_eq(app.sequence, seq + (if delivered { 1 } else { 0 }))
    }
    let calls = Ref(0)
    let ok = app.flush(h, bytes => {
      calls.val += 1
      h.apply(bytes, accept=() => op != 12)
    })
    assert_eq(ok, op != 12)
    assert_true(h.base == app.base && calls.val <= 1)
    if op == 5 {
      assert_true(
        h.editor_reused > 0 && owner.unwrap().key > 1 && !h.order.contains(tag),
      )
    }
    if op == 10 || op == 11 {
      assert_true(physical_equal(h.editor_at(0).unwrap(), owner.unwrap()))
    }
    let bound = if h.picture is Some(p) && p.tag > 0 { 1 } else { 0 }
    let token = h.picture.map(p => p.token).unwrap_or(0)
    let height = if bound == 1 { h.picture.unwrap().height } else { 0.0 }
    let first = h.editor_at(0).map(r => r.key).unwrap_or(0)
    for i, id in h.order {
      let row = h.editors[id]
      assert_eq(row.key, first + i)
      assert_eq(row.edit.text, "行\{row.key}·5")
      let y = (row.key - (if branch == 4 && op == 6 { 2 } else { 1 })).to_double() *
        48 +
        h.picture.map(p => p.height).unwrap_or(0)
      assert_true(row.rect() == @layout.Rect::new(0, y, 390, 48))
    }
    let stats = [
        1, 2, 3, 44, 45, 4, 5, 6, 7, 8, 9, 18, 19, 24, 25, 26, 27, 11, 12, 13, 14,
        15, 16,
      ]
      .map(field => app.stat(field).to_string())
      .join(",")
    let accepted = if delivered { 1 } else { 0 }
    let held = (if a is Some(_) { 1 } else { 0 }) +
      (if b is Some(_) { 1 } else { 0 })
    println(
      "Adaptive A6 step=\{step} case=\{branch} image=\{app.stat(46)},\{app.stat(47)},\{token},\{height},\{bound} delivery=\{accepted},\{held} rows=\{first},\{h.order.length()},\{h.offset.unwrap()} base=\{h.base} calls=\{calls.val} work=\{stats} native=0,\{h.editor_layouts},0",
    )
  }
}

///|
/// A refused scroll can return the very same control. Removing the model
/// invalidates that control, even before a new binding reaches the host.
test "Rejected removal gates picture input by the surviving binding" {
  for mode in 0..<6 {
    for prior in 0..<4 {
      for broken in [false, true] {
        let h = race_memory()
        let app = h.app
        let list = app.editors.unwrap().source
        let saved = list.peek_at(0).unwrap()
        if mode == 5 {
          list.clear()
          assert_true(app.editor_branch(Some(saved)))
        }
        assert_true(
          app.editor_viewport(390, 844, 2, 0, 47, 0, 34, 0) && h.tick(),
        )
        let tag = h.editor_at(0).unwrap().tag
        let refuse = fn() raise {
          let calls = Ref(0)
          let before = h.editor_work()
          assert_false(
            app.flush(h, bytes => {
              h.apply(bytes, accept=() => {
                calls.val += 1
                false
              })
            }),
          )
          assert_eq(calls.val, 1)
          assert_eq(h.editor_work(), before)
          assert_eq(h.editor_at(0).unwrap().tag, tag)
        }
        if prior > 0 {
          let first = h.request_picture(tag, 5).unwrap()
          assert_true(h.tick())
          if prior > 1 {
            assert_true(first(h, 80, 64))
            if prior == 3 {
              refuse()
            } else {
              assert_true(h.tick())
            }
          }
        }
        match mode {
          0 => assert_true(h.edit(Scroll(861)))
          1 => assert_true(editor_fixture_action(app, 19))
          2 => list.set(0, { key: 33, text: "new", })
          3 => list.clear()
          4 => list.replace_data([{ key: 33, text: "new", }])
          _ => assert_true(app.editor_branch(None))
        }
        refuse()
        let sequence = app.sequence
        let old = h.request_picture(tag, 6)
        let (w, height) = if broken { (0, 0) } else { (80, 88) }
        if mode != 0 {
          assert_true(old is None)
          assert_false(h.edit(Decoded(tag, 5, w, height)))
          assert_false(h.edit(Decoded(tag, 6, w, height)))
          assert_eq(app.sequence, sequence)
        }
        match mode {
          0 => assert_true(h.edit(Scroll(0)))
          1 => assert_true(editor_fixture_action(app, 130))
          2 => list.set(0, saved)
          5 => assert_true(app.editor_branch(Some(saved)))
          _ => list.replace_data([saved])
        }
        if mode == 0 {
          assert_true(old.unwrap()(h, w, height))
        } else {
          refuse()
          assert_true(h.request_picture(tag, 6) is None)
          assert_false(h.edit(Decoded(tag, 6, w, height)))
          assert_eq(app.sequence, sequence)
        }
        assert_true(h.tick())
        let next = h.editor_at(0).unwrap().tag
        assert_eq(app.stat(46), 0)
        if mode == 0 {
          assert_eq(next, tag)
          assert_true(
            h.picture is Some(p) &&
            p.tag == tag &&
            p.height == (if broken { 40 } else { 88 }),
          )
        } else {
          assert_not_eq(next, tag)
          assert_true(h.picture is None)
          assert_eq(app.stat(47), 0)
          for id in [tag, next] {
            for request in [5, 6] {
              assert_false(h.edit(Decoded(id, request, w, height)))
            }
          }
          assert_eq(app.sequence, sequence)
        }
        let base = h.base
        let before = h.editor_work()
        assert_true(h.tick() && base == h.base && before == h.editor_work())
        let fresh = h.request_picture(next, 7).unwrap()
        assert_true(fresh(h, 80, 64))
        assert_false(fresh(h, 80, 64))
        assert_true(h.tick() && h.base == base + 1 && app.stat(46) == 0)
        assert_true(
          h.picture is Some(p) &&
          p.tag == next &&
          p.token == 7 &&
          p.height == 64,
        )
        assert_true(h.close() && h.is_drained())
      }
    }
  }
}

///|
/// A single keyed patch batch retains the row. Two accepted projections
/// can also precede one publication, and the first may end its lifetime.
test "Rejected removal distinguishes batch and publication boundaries" {
  for separate in [true, false] {
    let h = race_memory()
    let app = h.app
    assert_true(h.tick())
    let tag = h.editor_at(0).unwrap().tag
    let done = h.request_picture(tag, 5).unwrap()
    assert_true(done(h, 80, 64))
    assert_true(editor_fixture_action(app, 19))
    if separate {
      app.scheduler.flush()
    }
    assert_true(editor_fixture_action(app, 130))
    assert_true(h.tick())
    let next = h.editor_at(0).unwrap().tag
    assert_eq(tag != next, separate)
    if separate {
      assert_true(h.picture is None)
    } else {
      assert_true(h.picture is Some(p) && p.tag == tag && p.token == 5)
    }
    assert_true(h.close() && h.is_drained())
  }
}

///|
/// Compare published control rectangles, never the row index or the
/// composite picture bounds. A failed publication keeps the old geometry.
test "A5 focused field fits after picture, keyboard and type changes" {
  for rank in [0, 1, 2] {
    for phase in 0..<4 {
      for height in [0, 96] {
        for font in [1000, 2000] {
          let h = race_memory()
          let app = h.app
          assert_true(
            app.editor_viewport(390, 844, 2, 0, 47, 0, 34, 0) && h.tick(),
          )
          let first = h.editor_at(0).unwrap()
          let field = h.editor_at(rank).unwrap()
          let input = {
            ..field.edit,
            text: "中🙂文",
            start: 1,
            end: 3,
            focused: true,
            version: 1,
          }
          let check = fn() raise {
            let base = h.base
            assert_true(h.tick() && h.base <= base + 1)
            assert_true(
              physical_equal(h.editors[field.tag], field) && field.edit == input,
            )
            let y = field.rect().y() - h.offset.unwrap()
            assert_true(
              y >= 0 &&
              y + field.rect().height() <= h.column.unwrap().rect.height(),
            )
          }
          let turn = fn() raise {
            assert_true(app.editor_viewport(844, 390, 2, 47, 0, 47, 21, 250))
          }
          // The system may report the keyboard before the focus callback.
          if phase == 3 {
            turn()
            assert_true(h.tick())
          }
          assert_true(h.edit(Snapshot(field.tag, input)))
          check()
          if phase == 2 {
            turn()
            check()
          }
          let finish = h.request_picture(first.tag, 5).unwrap()
          check()
          if phase == 1 {
            turn()
            check()
          }
          assert_true(h.edit(FontScale(font)))
          check()
          assert_true(finish(h, if height == 0 { 0 } else { 288 }, height))
          if phase == 1 {
            // A source refresh must share the host-only projection rule.
            let source = app.editors.unwrap().source
            source.set(5, source.peek_at(5).unwrap())
          }
          if height > 0 {
            let prior = field.rect()
            let old = h.offset
            let base = h.base
            assert_false(
              app.flush(h, bytes => h.apply(bytes, accept=() => false)),
            )
            assert_true(
              field.rect() == prior && h.offset == old && h.base == base,
            )
          }
          check()
          if phase == 0 {
            turn()
            check()
          }
          assert_true(h.edit(FontScale(if font == 1000 { 2000 } else { 1000 })))
          check()
          let base = h.base
          check()
          assert_eq(h.base, base)
          assert_true(h.close() && h.is_drained())
        }
      }
    }
  }
}

///|
test "A5 focus reveal respects active and earlier native scrolling" {
  for phase in 0..<5 {
    let h = race_memory()
    assert_true(
      h.app.editor_viewport(844, 390, 2, 47, 0, 47, 21, 224) && h.tick(),
    )
    let field = h.editor_at(if phase == 4 { 2 } else { 0 }).unwrap()
    let deliver = h.request_picture(h.editor_at(0).unwrap().tag, 5).unwrap()
    assert_true(
      h.edit(Snapshot(field.tag, { ..field.edit, focused: true, version: 1, })) &&
      h.tick(),
    )
    if phase == 0 {
      assert_true(h.edit(Scroll(500)) && h.tick())
    }
    if phase == 4 {
      assert_true(h.edit(Scroll(98)) && h.tick())
    }
    assert_true(deliver(h, 288, 96))
    match phase {
      1 => {
        assert_true(h.app.editor_viewport(844, 390, 2, 47, 0, 47, 21, 225))
        assert_true(h.edit(Scroll(500)))
      }
      2 => {
        assert_true(
          h.app.flush(h, bytes => {
            h.apply(bytes, accept=() => h.edit(Scroll(500)))
          }),
        )
        assert_eq(h.offset.unwrap(), 500.0)
      }
      3 => assert_true(h.edit(Scroll(5000)))
      _ => ()
    }
    assert_true(h.tick())
    let column = h.column.unwrap()
    let expected = [
      556.0,
      500.0,
      500.0,
      column.content.height() - column.rect.height(),
      154.0,
    ]
    assert_eq(h.offset.unwrap(), expected[phase])
    assert_true(
      physical_equal(field, h.editors[field.tag]) && field.edit.focused,
    )
    assert_true(h.close() && h.is_drained())
  }
}

///|
/// A rejected reveal is still pending if a completion arrives before retry.
test "A5 focus correction survives an intervening completion" {
  let h = race_memory()
  assert_true(
    h.app.editor_viewport(844, 390, 2, 47, 0, 47, 21, 224) && h.tick(),
  )
  let field = h.editor_at(1).unwrap()
  let deliver = h.request_picture(h.editor_at(0).unwrap().tag, 5).unwrap()
  assert_true(h.tick())
  let before = field.rect()
  assert_true(
    h.edit(Snapshot(field.tag, { ..field.edit, focused: true, version: 1, })),
  )
  assert_false(h.app.flush(h, bytes => h.apply(bytes, accept=() => false)))
  assert_true(field.rect() == before && h.offset == Some(0))
  assert_true(deliver(h, 288, 96) && h.tick())
  assert_true(physical_equal(field, h.editors[field.tag]) && field.edit.focused)
  let y = field.rect().y() - h.offset.unwrap()
  assert_true(
    y >= 0 && y + field.rect().height() <= h.column.unwrap().rect.height(),
  )
  assert_true(h.close() && h.is_drained())
}
