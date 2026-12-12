///|
test "FR03 recover a caption with no advance, subpixel advance or normal advance" {
  for second in [false, true] {
    let root = if second { 2 } else { 1 }
    let build = if second { pairs } else { counter }
    for row, example in captions {
      let (unit, eighths) = example
      let caption = unit.to_char().unwrap().to_string()
      let width = eighths.to_double() / 8.0
      let metric = (text, size) => {
        (if text == caption { width } else { 21.0 }, size, size * 0.8)
      }
      let host = Memory::new(mount(build, 1, 320, 480, 2).unwrap(), metric)
      let reference = Memory::new(mount(build, 2, 320, 480, 2).unwrap(), metric)
      for h in [host, reference] {
        assert_true(h.tick() && h.send(Press) && h.send(Tint))
      }
      let label = host.views[2]
      let shown = label.text
      assert_false(host.app.flush(host, b => host.apply(b, accept=() => false)))
      assert_true(host.base == 1 && label.text == shown && !label.tinted)
      assert_true(host.freed == 0 && host.retired == 1)
      assert_true(reference.tick())
      for h in [host, reference] {
        assert_true(h.send(Caption(caption)) && h.tick())
      }
      assert_true(host.base == 2 && host.app.stat(1) == 3)
      assert_true(physical_equal(label, host.views[2]))
      assert_true(label.text == Some(caption) && label.tinted)
      assert_eq(label.rect.width(), if eighths < 4 { 0.5 } else { width })
      assert_eq(host.freed, 2)
      compare_display(host, reference)
      let before = Array::makei(17, i => host.app.stat(i))
      assert_true(host.tick())
      assert_eq(Array::makei(17, i => host.app.stat(i)), before)
      for h in [host, reference] {
        assert_true(h.send(Share) && h.tick())
        assert_true(h.resize(320, 480, 1) && h.tick())
        assert_eq(h.views[2].rect.width(), 1.0)
        assert_eq(h.views[3].text, Some(caption))
      }
      compare_display(host, reference)
      let draw = host.begin_draw(3).unwrap()
      let h = host.reconnect(3, 320, 480, 4).unwrap()
      assert_false(host.is_drained())
      assert_true(h.tick() && reference.resize(320, 480, 4) && reference.tick())
      compare_display(h, reference)
      assert_eq(h.views[2].rect.width(), if eighths < 2 { 0.25 } else { width })
      assert_true(h.shown == 1 && h.title == 1 && h.base == 1)
      assert_true(draw() && host.is_drained())
      let solves = h.app.stat(4)
      let commands = h.app.stat(8)
      assert_true(h.send(Tint) && h.tick())
      assert_false(h.views[2].tinted)
      assert_eq(h.app.stat(4), solves)
      assert_eq(h.app.stat(8), commands + 1)
      assert_true(h.send(Press) && h.tick())
      assert_eq(h.views[2].text, Some(if second { "14" } else { "2" }))
      assert_eq(h.views[3].text, h.views[2].text)
      assert_true(h.app.stat(0) == 1 && h.app.stat(1) == 6)
      assert_true(reference.close() && reference.is_drained())
      assert_true(h.close() && h.is_drained())
      println("FR03 root=\{root} row=\{row} unit=\{unit}")
    }
  }
}

///|
test "minimum text bounds preserve a thin valid line and reject invalid metrics" {
  let h = Memory::new(mount(counter, 1, 320, 480, 2).unwrap(), (_, _) => {
    (0.125, 0.125, 0.1)
  })
  assert_true(h.tick())
  assert_eq(h.views[2].rect.width(), 0.5)
  assert_eq(h.views[2].rect.height(), 0.5)
  assert_eq(h.views[2].rect.bottom(), h.views[3].rect.y())
  assert_true(h.resize(320, 480, 1.5) && h.tick())
  let rect = h.views[2].rect
  assert_true((rect.width() * 1.5 - 1.0).abs() < 0.000001)
  assert_true((rect.height() * 1.5 - 1.0).abs() < 0.000001)
  assert_eq(rect.bottom(), h.views[3].rect.y())
  assert_true(h.close() && h.is_drained())
  for
    invalid in [
      (-1.0, 2.0, 1.0),
      (0.0, 0.0, 0.0),
      (0.0, 1.0, 2.0),
      (1.0, 1.0, -1.0),
      (0x7ff8000000000000UL.reinterpret_as_double(), 1.0, 1.0),
      (0x7ff0000000000000UL.reinterpret_as_double(), 1.0, 1.0),
    ] {
    let host = Memory::new(mount(counter, 1, 320, 480, 2).unwrap(), (_, _) =>
      invalid)
    assert_false(host.tick())
    assert_true(host.views.is_empty() && host.base == 0 && host.pool.is_empty())
    assert_true(host.close() && host.is_drained())
  }
}
