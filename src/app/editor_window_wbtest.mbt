///|
test "window layout, scrolling, structure, size refresh and incarnation turnover" {
  for
    (name, journey) in [
      ("W1", w1),
      ("W2", w2),
      ("W2Width", w2_width),
      ("W2Pixel", w2_pixel),
      ("W3Commit", w3_commit),
      ("W3Cancel", w3_cancel),
      ("W3Refusal", w3_refusal),
      ("W4Head", w4_head),
      ("W4Batch", w4_batch),
    ] {
    replay_window(name, journey)
  }
}

///|
fn replay_window(name : String, journey : Array[Int32]) -> Unit raise {
  let editing = name == "W4Head" ||
    name == "W3Commit" ||
    name == "W3Cancel" ||
    name == "W3Refusal"
  for n in window_sizes {
    let mode = if name == "W2Width" { -n } else { n }
    let app = mount(rt => editor_fixture_root(rt, mode), 17, 320, 120, 2).unwrap()
    let mut host = Memory::new(app, (_, _) => abort("unexpected shaping"))
    let list = app.editors.unwrap()
    let window = list.window.unwrap()
    let mut old = 0
    let mut events = 0
    let mut invalid = 0
    let commands = Ref(0)
    let rejected = Ref(0)
    for step, action in journey {
      let reject = name == "W4Head" && action == -101
      if action == -15 {
        let previous = host
        let target = previous.editor_at(1).unwrap()
        assert_eq(target.key, 2)
        old = target.tag
        host = previous.reconnect(18, 320, 120, 2).unwrap()
        assert_true(previous.is_drained() && previous.editors.is_empty())
      }
      let reads = window.width_reads
      let updates = window.width_updates
      let before = host.editors.copy()
      let prior = list.rows.copy()
      let refused = action <= -9 && action >= -12
      if refused {
        assert_true(editor_fixture_action(app, 109))
      }
      let input = match action {
        -14 => 122
        -13 => -4
        -9 => -8
        -10 => -6
        -11 | -12 => 965
        _ => action
      }
      if input >= 0 || input == -3 {
        if refused {
          let row = host.editor_at(1).unwrap()
          assert_eq(row.key, 2)
          old = row.tag
          if action == -12 {
            assert_true(
              host.edit(
                Snapshot(old, {
                  ..row.edit,
                  version: row.edit.version + 1,
                  focused: true,
                }),
              ),
            )
          }
        }
        let value = if input == -3 {
          host.column.unwrap().content.height() - 120.0
        } else {
          input.to_double() / 2
        }
        let event = EditorEvent::Scroll(value)
        let bytes = event.encode(app.generation, app.sequence + 1)
        let op = word(bytes, 24)
        assert_false(app.enqueue(damage(bytes, 20, 1)))
        assert_false(app.enqueue(damage(bytes, 28, 1)))
        assert_false(app.enqueue(damage(bytes, 36, -1)))
        assert_false(host.edit(Scroll(-1)))
        invalid = invalid | (1 << op)
        assert_true(host.edit(event))
        events = events | (1 << op)
        if action == -14 {
          let row = host.editors[old]
          assert_true(row.key == 3 && row.edit.focused)
          let next = {
            ..b_snapshot(4),
            version: row.edit.version + 1,
            text: "新",
          }
          assert_true(host.edit(Snapshot(old, next)))
        }
      } else if action == -16 {
        let current = host.editor_at(1).unwrap()
        assert_true(
          current.key == 2 && current.tag == old && current.edit.text == "甲",
        )
        let late = EditorEvent::Snapshot(old, {
          ..b_snapshot(4),
          version: 99,
          text: "旧",
        })
        assert_false(app.enqueue(late.encode(17, app.sequence + 1)))
        assert_false(
          app.enqueue(EditorEvent::Scroll(0).encode(17, app.sequence + 1)),
        )
      } else if action == -2 {
        assert_true(old > 0)
        assert_false(
          host.edit(
            Snapshot(old, {
              ..b_snapshot(4),
              text: "旧",
              version: if editing {
                99
              } else {
                3
              },
            }),
          ),
        )
      } else if input <= -4 && input >= -8 {
        let key = if action == -13 { 3 } else { 2 }
        let row = list.rows.iter().find_first(r => r.key == key).unwrap()
        let previous = host.editors[row.tag].edit
        if input == -4 {
          old = row.tag
        }
        let next = match input {
          -4 => { ..previous, focused: true, }
          -5 => b_snapshot(2)
          -6 => b_snapshot(4)
          -7 => b_snapshot(1)
          _ => { ..previous, focused: false, }
        }
        let event = EditorEvent::Snapshot(row.tag, {
          ..next,
          version: previous.version + 1,
        })
        let bytes = event.encode(app.generation, app.sequence + 1)
        assert_false(app.enqueue(damage(bytes, 40, -1)))
        invalid = invalid | (1 << word(bytes, 24))
        assert_true(host.edit(event))
        events = events | (1 << word(bytes, 24))
      } else if action <= -101 {
        assert_true(editor_fixture_action(app, -action))
      } else {
        assert_true(action == -1 || action == -15)
      }
      let calls = Ref(0)
      let accepted = app.flush(host, bytes => {
        calls.val += 1
        let mut pos = 32
        for _ in 0..<word(bytes, 24) {
          let op = word(bytes, pos)
          commands.val = commands.val | (1 << op)
          let field = if op == 3 {
            20
          } else if word(bytes, pos + 4) == 8 {
            4
          } else {
            12
          }
          if host.apply(damage(bytes, pos + field, -1)) {
            abort("accepted bad window command")
          }
          if op == 2 {
            for axis in [32, 40] {
              let zero = damage(damage(bytes, pos + axis, 0), pos + axis + 4, 0)
              if host.apply(zero) {
                abort("accepted zero editor dimension")
              }
            }
          }
          rejected.val = rejected.val | (1 << op)
          pos += word(bytes, pos + 4)
        }
        if reject &&
          (word(bytes, pos - 24) != 4 || number(bytes, pos - 8) != 170) {
          abort("missing rejected anchor correction")
        }
        host.apply(bytes, accept=() => !reject)
      })
      assert_eq(accepted, action != -109 && !refused && !reject)
      assert_eq(host.base, app.base)
      if action == -15 {
        assert_eq(host.base, 1)
      }
      assert_true(calls.val <= 1)
      let levels = window.widths.length()
      assert_true(
        window.width_reads - reads <= 2 * (levels + 1) * window.gaps.length(),
      )
      if action >= -3 || action == -109 {
        assert_eq(window.width_updates, updates)
      } else if action == -103 || action == -107 || action == -113 {
        assert_eq(window.width_updates - updates, levels)
      }
      if name == "W2Width" && action == -103 {
        assert_eq(host.column.unwrap().content.width(), 299.0)
      }
      if editing &&
        name != "W4Head" &&
        name != "W3Refusal" &&
        (step == 3 || step == 4 || step == 12) {
        assert_true(host.editors.contains(old))
        assert_true(host.editors[old].edit.focused)
      }
      if name == "W3Refusal" && action == -1 && step > 0 {
        assert_eq(app.stat(40), 11)
        assert_eq(host.editors.contains(old), step == 5 || step == 18)
      }
      assert_true(editor_fixture_action(app, if reject { 91 } else { 90 }))
      if step == 0 {
        old = host.editor_at(0).unwrap().tag
      }
      let offset = host.editor_offset().unwrap()
      assert_eq(offset, window.reported)
      let root = host.column.unwrap()
      assert_true(root.rect == @layout.Rect::new(0, 0, 320, 120))
      let rows = []
      let mut reuse = 0
      for i, row in list.rows {
        let view = host.editor_at(i).unwrap()
        assert_eq(view.key, row.key)
        assert_eq(view.tag, row.tag)
        assert_true(row.bound.val == view.edit)
        let e = view.edit
        let text = if editing {
          let units = Array::makei(e.text.length(), j => {
            e.text[j].to_int().to_string()
          })
          ":\{e.version}:\{e.start}:\{e.end}:\{e.marked_start}:\{e.marked_end}:\{if e.focused { 1 } else { 0 }}:\{units.join(",")}"
        } else {
          assert_true(
            e == { ..b_snapshot(1), text: e.text, focused: false, version: 0, },
          )
          assert_true(e.text.length() <= 1)
          let unit = if e.text.is_empty() { 0 } else { e.text[0].to_int() }
          if name == "W1" {
            ""
          } else {
            ":\{unit}"
          }
        }
        assert_true(list.shown[row.tag].rect == view.rect())
        if before.get(view.tag) is Some(control) {
          assert_true(physical_equal(control, view))
          assert_true(prior.iter().any(r => physical_equal(r, row)))
        } else if before.values().any(v => physical_equal(v, view)) {
          reuse += 1
        }
        let rect = view.rect()
        assert_eq(rect.x(), 0)
        rows.push(
          "\{view.key}:\{view.tag}:\{rect.y()*2}:\{rect.height()*2}:\{rect.width()*2}:\{(rect.y()-offset)*2}\{text}",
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
      let stats = Array::makei(43, i => app.stat(i).to_string()).join(",")
      println(
        "\{name} n=\{n} step=\{step} action=\{action} offset=\{offset*2} content=\{root.content.width()*2},\{root.content.height()*2} rows=\{rows.join("/")} work=\{calls.val},\{host.measured},\{host.editor_layouts},\{host.editor_writes},\{created},\{recycled},\{reuse},\{peak} stats=\{stats}",
      )
    }
    if name == "W4Batch" {
      assert_true(editor_fixture_action(app, 127))
      assert_eq(app.stat(15), 1)
    }
    assert_true(host.close() && host.is_drained())
    assert_true(
      host.editors.is_empty() &&
      window.gaps.is_empty() &&
      window.index.is_empty() &&
      window.positions.is_empty() &&
      window.widths.is_empty() &&
      window_fixtures.is_empty(),
    )
    for field in 11..<=16 {
      assert_eq(app.stat(field), 0)
    }
    assert_eq(app.stat(17), app.stat(29))
    assert_eq(app.stat(20), 0)
    println(
      "\{name}Close n=\{n} events=\{events} invalid=\{invalid} commands=\{commands.val} rejected=\{rejected.val} clean=1",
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

///|
test "pixel edges at the viewport bottom" {
  let mut mismatches = 0
  for n in window_sizes {
    let app = mount(rt => editor_fixture_root(rt, n), 17, 320, 120, 3).unwrap()
    let host = Memory::new(app, (_, _) => abort("unexpected measure"))
    assert_true(host.tick())
    for px in window_edges {
      assert_true(host.edit(Scroll(px.to_double() / 3)) && host.tick())
      assert_true(editor_fixture_action(app, 90))
      let keys = host.order.map(tag => host.editors[tag].key)
      let y = (host.editor_at(3).unwrap().rect().y() * 3).round().to_int() - px
      assert_eq(y, 434 - px)
      let order = keys.map(key => key.to_string()).join(",")
      println("PixelEdge n=\{n} px=\{px} y4=\{y} keys=\{order}")
      if keys != (if y < 360 { [1, 2, 3, 4, 5] } else { [1, 2, 3, 4] }) {
        mismatches += 1
      }
    }
    assert_true(host.close() && host.is_drained())
  }
  assert_eq(mismatches, 0)
}

///|
/// Scan the entire short list and the same prefix of each large list.
/// This integer reference does not call the window or layout snap helpers.
test "pixel edges at both ends in both scroll directions" {
  let mut discrepancies = 0
  for n in window_sizes {
    for s in [2, 3] {
      let scale = s.to_double()
      let app = mount(rt => editor_fixture_root(rt, n), 17, 320, 120, scale).unwrap()
      let host = Memory::new(app, (_, _) => abort("unexpected measure"))
      assert_true(host.tick())
      let last = 1424 * s
      let mut wrong_first = 0
      let mut wrong_set = 0
      for step in 0..<=(2 * last) {
        let px = if step <= last { step } else { 2 * last - step }
        assert_true(host.edit(Scroll(px.to_double() / scale)) && host.tick())
        let mut first = 0
        let mut end = 0
        let mut top = 0
        let mut half = 0
        for key in 1..<=n {
          if top >= px + 120 * s {
            break
          }
          half += if key % 2 == 1 { 96 } else { 97 }
          let bottom = (half * s + 1) / 2
          if bottom > px {
            if first == 0 {
              first = key
            }
            end = key
          }
          top = bottom
        }
        let start = (first - 1).max(1)
        let limit = (end + 1).min(n)
        if first != app.stat(40) {
          wrong_first += 1
        }
        let mut matching = host.order.length() == limit - start + 1 &&
          host.editors.length() == host.order.length()
        for i, tag in host.order {
          if host.editors[tag].key != start + i {
            matching = false
          }
        }
        if !matching {
          wrong_set += 1
        }
        if step == 0 || px == last || px == 74 {
          assert_true(editor_fixture_action(app, 90))
        }
      }
      println(
        "PixelMatrix n=\{n} scale=\{s} positions=\{last * 2 + 1} wrongFirst=\{wrong_first} wrongSet=\{wrong_set}",
      )
      discrepancies += wrong_first + wrong_set
      assert_eq(app.stat(34), n)
      assert_eq(host.measured, 0)
      assert_true(host.close() && host.is_drained())
    }
  }
  assert_eq(discrepancies, 0)
}

///|
test "pixel edges reproject on a scale change without another scroll" {
  let app = mount(rt => editor_fixture_root(rt, 32), 17, 320, 120, 3).unwrap()
  let host = Memory::new(app, (_, _) => abort("unexpected measure"))
  assert_true(host.tick())
  assert_true(host.edit(Scroll(289.0 / 3)) && host.tick())
  assert_eq(app.stat(40), 2)
  assert_true(host.resize(320, 120, 2) && host.tick())
  assert_eq(app.stat(40), 3)
  assert_true(editor_fixture_action(app, 90))
  assert_true(host.resize(320, 120, 3) && host.tick())
  assert_eq(app.stat(40), 2)
  assert_true(host.close() && host.is_drained())
}

///|
test "anchor follows the first visible key on insertion and size changes" {
  let width = Ref(320.0)
  let head = Ref(50.0)
  let reads = Ref(0)
  let app = mount(
    rt => {
      let items = @delta.rx_list(
        rt,
        Array::makei(32, i => EditorItem::{ key: i + 1, text: "", }),
      )
      column()..windowed_editors(items, key => {
        reads.val += 1
        if key == 33 {
          (320.0, head.val)
        } else {
          (width.val, 48.0)
        }
      })
    },
    17,
    320,
    120,
    2,
  ).unwrap()
  let host = Memory::new(app, (_, _) => abort("unexpected measure"))
  let source = app.editors.unwrap().source
  assert_true(host.tick() && host.edit(Scroll(61)) && host.tick())
  source.unshift({ key: 33, text: "", })
  assert_true(host.tick())
  assert_eq(host.editor_offset(), Some(111.0))
  head.val = 62
  source.set(0, source.peek_at(0).unwrap())
  assert_true(host.tick())
  assert_eq(host.editor_offset(), Some(123.0))
  let previous = reads.val
  width.val = 299
  source.set(32, source.peek_at(32).unwrap())
  assert_true(host.tick())
  assert_eq(reads.val - previous, 1)
  assert_eq(host.editor_offset(), Some(123.0))
  assert_true(host.close())
}

///|
/// LayoutFrame retains raw content dimensions even when the final row's
/// rect is snapped. Both must describe the same physical scroll boundary.
test "window bottom stays aligned across density changes without resizing the column" {
  let app = mount(rt => editor_fixture_root(rt, 32), 17, 320, 120, 3).unwrap()
  let host = Memory::new(app, (_, _) => abort("unexpected shaping"))
  let items = app.editors.unwrap().source
  items.set(0, { key: 34, text: "", })
  for scale in [3.0, 2.0, 3.0] {
    assert_true(host.resize(320, 120, scale) && host.tick())
    let height = (1544.5 * scale).round() / scale
    assert_eq(host.column.unwrap().content.height(), height)
    assert_true(host.edit(Scroll(1700)) && host.tick())
    assert_eq(host.editor_offset(), Some(height - 120))
    let last = host.editor_at(host.order.length() - 1).unwrap().rect()
    assert_eq((last.y() + last.height()) * scale, height * scale)
    assert_true(editor_fixture_action(app, 90))
  }
  assert_true(host.close())
}

///|
/// Exercise the other anchor branches with a viewport shorter than a row.
/// The retained displacement must remain inside a shrunken half-open row.
test "anchor clamp, predecessor fallback, no survivor and fresh scroll" {
  let height = Ref(48.0)
  let blank = fn(key) { EditorItem::{ key, text: "", } }
  let app = mount(
    rt => {
      let items = @delta.rx_list(rt, Array::makei(10, i => blank(i + 1)))
      column()..windowed_editors(items, k => {
        (320.0, if k == 3 { height.val } else { 48.0 })
      })
    },
    17,
    320,
    20,
    2,
  ).unwrap()
  let host = Memory::new(app, (_, _) => abort("unexpected shaping"))
  let items = app.editors.unwrap().source
  assert_true(host.tick() && host.edit(Scroll(117)) && host.tick())
  height.val = 10
  items.set(2, blank(3))
  assert_true(host.tick())
  assert_eq((app.stat(40), host.editor_offset()), (3, Some(105.5)))
  // Remove the anchor and all later original keys. Choose key 2,
  // despite inserting more than a viewport of replacement content.
  items.replace_data([blank(2), blank(1), blank(11), blank(12)])
  assert_true(host.tick())
  assert_eq((app.stat(40), host.editor_offset()), (2, Some(9.5)))
  items.replace_data([blank(13), blank(14), blank(15)])
  assert_true(host.tick())
  assert_eq((app.stat(40), host.editor_offset()), (13, Some(0.0)))
  assert_true(host.edit(Scroll(61)))
  items.unshift(blank(22))
  assert_true(host.tick())
  assert_eq((app.stat(40), host.editor_offset()), (13, Some(61.0)))
  assert_true(host.close() && host.is_drained())
}

///|
/// The highest valid native revision determines retention in this very
/// frame. Move the focused key across both omitted stretches, then blur
/// while it is still off screen, without another scroll notification.
test "focus, scroll and native revision share one window decision" {
  for scale in [2.0, 3.0] {
    for scroll_first in [false, true] {
      let app = mount(rt => editor_fixture_root(rt, 32), 17, 320, 120, scale).unwrap()
      let host = Memory::new(app, (_, _) => abort("measure"))
      let list = app.editors.unwrap()
      let source = list.source
      assert_true(host.tick())
      let original = host.editor_at(1).unwrap()
      let row = list.rows[1]
      let tag = row.tag
      if scroll_first {
        assert_true(host.edit(Scroll(483)))
      }
      assert_true(host.edit(Snapshot(tag, b_snapshot(2))))
      if !scroll_first {
        assert_true(host.edit(Scroll(483)))
      }
      let late = { ..b_snapshot(1), focused: false, }
      assert_true(host.edit(Snapshot(tag, late)) && host.tick())
      assert_true(physical_equal(host.editors[tag], original))
      assert_true(original.edit == b_snapshot(2))
      assert_eq(list.rows.length(), 6)
      assert_eq(app.stat(39), 3)
      assert_true(editor_fixture_action(app, 90))
      source.reposition(1, 28)
      assert_true(host.tick() && editor_fixture_action(app, 90))
      assert_true(physical_equal(list.rows.last().unwrap(), row))
      assert_true(physical_equal(host.editors[tag], original))
      assert_true(original.edit == b_snapshot(2))
      assert_eq(app.stat(39), 3)
      assert_true(app.write_editor(17, tag, 2, "迟", 1, 1))
      assert_true(host.tick())
      assert_eq(app.stat(33), 1)
      let blur = { ..e3_sample(61), focused: false, }
      assert_true(host.edit(Snapshot(tag, blur)) && host.tick())
      assert_true(editor_fixture_action(app, 90))
      assert_false(
        host.editors.contains(tag) ||
        row.owner.is_alive() ||
        app.tree.is_alive(row.node),
      )
      assert_eq(app.stat(33), 0)
      assert_eq(app.stat(39), 2)
      assert_eq(list.rows.length(), 5)
      assert_false(app.write_editor(17, tag, 3, "迟", 1, 1))
      source.reposition(28, 1)
      assert_true(host.tick() && editor_fixture_action(app, 90))
      assert_true(host.edit(Scroll(0)) && host.tick())
      let fresh = host.editor_at(1).unwrap()
      assert_true(fresh.key == 2 && fresh.tag != tag && fresh.edit == blur)
      assert_false(host.edit(Snapshot(tag, { ..b_snapshot(4), version: 99, })))
      assert_true(host.close() && host.is_drained())
    }
  }
}

///|
/// An off-screen key can be reordered or updated before re-entry. It has
/// no live owner. Its snapshot survives a failed projection, but not an
/// accepted deletion, even if the same key returns before scrolling back.
test "off-screen edits follow the accepted source, never a slot" {
  for action in 0..<=5 {
    let app = mount(rt => editor_fixture_root(rt, 32), 17, 320, 120, 2).unwrap()
    let host = Memory::new(app, (_, _) => abort("measure"))
    let list = app.editors.unwrap()
    let source = list.source
    let index = list.window.unwrap().index
    assert_true(host.tick())
    let tag = host.editor_at(1).unwrap().tag
    let blur = { ..e3_sample(61), focused: false, }
    assert_true(host.edit(Scroll(483)))
    if action == 0 {
      source.set(1, { key: 2, text: "迟", })
    }
    assert_true(host.edit(Snapshot(tag, blur)) && host.tick())
    assert_false(host.editors.contains(tag))
    assert_true(index[1].saved == Some(blur))
    assert_true(editor_fixture_action(app, 90))
    let mut expected = blur
    let fresh = EditorItem::{ key: 2, text: "新", }
    match action {
      0 => ()
      1 => source.set(1, source.peek_at(1).unwrap())
      2 => {
        source.set(0, { key: 2, text: "", })
        assert_false(host.tick())
        assert_true(index[1].saved == Some(blur))
        source.set(0, { key: 1, text: "", })
      }
      3 => {
        source.set(1, fresh)
        expected = { ..blur, text: "新", start: 1, end: 1, }
      }
      4 => {
        let all = source.peek_array()
        all[1] = fresh
        source.replace_data(all)
        expected = { ..blur, text: "新", start: 1, end: 1, }
      }
      _ => {
        ignore(source.splice(1, 1))
        assert_true(host.tick())
        assert_true(index.iter().all(e => e.saved is None))
        ignore(source.splice(1, 0, inserted=[fresh]))
        expected = { ..b_snapshot(1), text: "新", version: 0, focused: false, }
      }
    }
    assert_true(host.tick() && editor_fixture_action(app, 90))
    assert_true(host.resize(320, 120, 3) && host.tick())
    assert_true(host.edit(Scroll(0)) && host.tick())
    let current = host.editor_at(1).unwrap()
    assert_true(
      current.key == 2 && current.tag != tag && current.edit == expected,
    )
    assert_true(index.iter().all(e => e.saved is None))
    assert_true(editor_fixture_action(app, 90))
    assert_true(host.close() && host.is_drained())
  }
}

///|
/// Rejecting any source projection must leave host input available to
/// project against the last accepted source on the first idle retry.
test "refused sources cannot swallow focus, blur or a scroll" {
  for mode in 0..<=3 {
    for invalid in 0..<=8 {
      let app = mount(rt => editor_fixture_root(rt, 32), 17, 320, 120, 2).unwrap()
      let host = Memory::new(app, (_, _) => abort("unexpected measure"))
      let list = app.editors.unwrap()
      let source = list.source
      assert_true(host.tick())
      let row = list.rows[1]
      let control = host.editors[row.tag]
      if mode < 2 {
        assert_true(host.edit(Snapshot(row.tag, b_snapshot(2))) && host.tick())
        assert_true(host.edit(Scroll(482.5)) && host.tick())
      }
      let duplicate = EditorItem::{ key: 2, text: "", }
      let original = source.peek_at(3).unwrap()
      match invalid {
        0 => ()
        1 => source.set(3, duplicate)
        2 => ignore(source.splice(3, 1, inserted=[duplicate]))
        3 | 4 => {
          let all = source.peek_array()
          all[3] = duplicate
          if invalid == 3 {
            source.replace_data(all)
          } else {
            app.rt.batch(() => {
              source.clear()
              source.push_all(all)
            })
          }
        }
        5 => assert_true(app.editor_branch(Some(duplicate)))
        6 => source.set(3, { key: 0, text: "", })
        7 =>
          source.set(3, { ..original, text: Array::make(257, "a").join(""), })
        _ => {
          window_fixture(list).sizes[4] = (0, 48.5)
          source.set(3, original)
        }
      }
      let active = mode == 1 || mode == 3
      if mode < 2 {
        assert_true(
          host.edit(Snapshot(row.tag, { ..b_snapshot(4), focused: active, })),
        )
      } else {
        if active {
          assert_true(host.edit(Snapshot(row.tag, b_snapshot(2))))
        }
        assert_true(host.edit(Scroll(482.5)))
      }
      let before = host.base
      if invalid > 0 {
        assert_false(host.tick())
        assert_eq(host.base, before)
        assert_eq(list.refused, 1)
      }
      assert_true(host.tick())
      assert_eq(host.editor_offset(), Some(482.5))
      assert_eq(app.stat(40), 11)
      let keys = if active {
        [2, 10, 11, 12, 13, 14]
      } else {
        [10, 11, 12, 13, 14]
      }
      assert_eq(host.order.map(t => host.editors[t].key), keys)
      assert_eq(list.rows.map(r => r.key), keys)
      assert_eq(host.editors.length(), keys.length())
      assert_eq(app.tree.node_count(), if active { 10 } else { 8 })
      assert_eq(row.owner.is_alive(), active)
      assert_eq(app.tree.is_alive(row.node), active)
      assert_eq(list.retry, false)
      if active {
        assert_true(physical_equal(control, host.editors[row.tag]))
        assert_true(
          control.edit ==
          (if mode == 1 { b_snapshot(4) } else { b_snapshot(2) }),
        )
      } else {
        assert_false(
          host.edit(
            Snapshot(row.tag, { ..b_snapshot(4), version: 99, text: "旧", }),
          ),
        )
      }
      let stable = host.base
      assert_true(host.tick())
      assert_eq(stable, host.base)
      if invalid == 5 {
        assert_true(app.editor_branch(None))
      } else if invalid != 0 {
        window_fixture(list).sizes.remove(4)
        source.set(3, original)
      }
      assert_true(host.tick() && host.edit(Scroll(0)) && host.tick())
      assert_true(editor_fixture_action(app, 90))
      let current = host.editor_at(1).unwrap()
      assert_eq(current.tag == row.tag, active)
      if mode < 2 {
        assert_true(current.edit == { ..b_snapshot(4), focused: active, })
      }
      assert_true(host.close() && host.is_drained())
    }
  }
}

///|
/// A repair can accompany the retry, with or without a newer scroll.
/// Neither the pre-refusal anchor nor the invalid source owns the offset.
test "newest scroll wins through repeated refusal and immediate repair" {
  for newer in [false, true] {
    let app = mount(rt => editor_fixture_root(rt, 32), 17, 320, 120, 2).unwrap()
    let host = Memory::new(app, (_, _) => abort("measure"))
    let source = app.editors.unwrap().source
    assert_true(host.tick())
    assert_true(host.edit(Scroll(482.5)))
    source.set(3, { key: 2, text: "", })
    assert_false(host.tick())
    source.set(3, { key: 3, text: "", })
    assert_false(host.tick())
    if newer {
      assert_true(host.edit(Scroll(61)))
    }
    app.rt.batch(() => {
      source.set(3, { key: 4, text: "", })
      source.unshift({ key: 33, text: "", })
    })
    assert_true(host.tick() && editor_fixture_action(app, 90))
    assert_eq(app.stat(40), if newer { 1 } else { 10 })
    assert_eq(host.editor_offset(), Some(if newer { 61.0 } else { 482.5 }))
    assert_true(host.close() && host.is_drained())
  }
}

///|
/// With no scroll the new density alone can move the first pixel to the
/// next row. A refused update must not force the old bounds on the retry.
test "resize after refusing a source reprojects the last legal sizes" {
  let app = mount(rt => editor_fixture_root(rt, 32), 17, 320, 120, 3).unwrap()
  let host = Memory::new(app, (_, _) => abort("unexpected measure"))
  assert_true(host.tick() && host.edit(Scroll(289.0 / 3)) && host.tick())
  assert_eq(app.stat(40), 2)
  assert_true(editor_fixture_action(app, 109))
  assert_true(host.resize(320, 72, 2))
  assert_false(host.tick())
  assert_true(host.tick())
  assert_eq(app.stat(40), 3)
  assert_eq(host.order.map(t => host.editors[t].key), [2, 3, 4, 5])
  assert_true(editor_fixture_action(app, 126) && host.tick())
  assert_eq(app.stat(40), 3)
  assert_true(host.close() && host.is_drained())
}

///|
/// Physical hosts need the unchanged logical edges and scroll position
/// again on a density switch, including when the first delivery failed.
test "editor density change republishes physical bounds until acknowledged" {
  for n in [0, 32, 1000, 10000] {
    let app = mount(rt => editor_fixture_root(rt, n), 17, 320, 120, 2).unwrap()
    let host = Memory::new(app, (_, _) => abort("unexpected shaping"))
    assert_true(host.tick())
    if n > 0 {
      assert_true(host.edit(Scroll(61)) && host.tick())
    }
    let original = host.order.copy()
    let values = host.editor_writes
    for scale in [3.0, 2.0] {
      let layouts = host.editor_layouts
      let base = host.base
      let count = 1 + host.order.length()
      let expected = if n > 0 { count + 1 } else { count }
      assert_true(host.resize(320, 120, scale))
      for reject in [true, false] {
        let size = Ref(0)
        let accepted = app.flush(host, bytes => {
          size.val = word(bytes, 24)
          host.apply(bytes, accept=() => !reject)
        })
        assert_eq(size.val, expected)
        assert_eq(accepted, !reject)
        assert_true(host.order == original)
        assert_eq(
          host.editor_layouts,
          layouts + (if reject { 0 } else { count }),
        )
        assert_eq(host.editor_writes, values)
      }
      assert_true(host.tick())
      assert_eq(host.base, base + 1)
      if n > 0 {
        assert_eq(host.editor_offset(), Some(61.0))
        assert_true(editor_fixture_action(app, 90))
      }
    }
    assert_true(host.close() && host.is_drained())
  }
}
