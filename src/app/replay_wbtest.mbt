///|
fn fixture(second~ : Bool = false) -> Memory {
  let build = if second { pairs } else { counter }
  let app = mount(build, 17, 320, 480, 2).unwrap()
  Memory::new(app, (text, size) => {
    let mut width = 0.0
    for c in text {
      width += size * (if c == '1' { 0.4 } else { 0.6 })
    }
    (width, size, size * 0.8)
  })
}

///|
test "same journey with both mounted roots and independent digit metrics" {
  for second in [false, true] {
    let host = fixture(second~)
    let app = host.app
    let views : Array[MemoryView] = []
    for index, row in journey {
      let (action, first, other, inputs, base, reads, colors) = row
      match action {
        0 => ()
        1 => assert_true(host.send(Press))
        2 => assert_true(host.send(Tint))
        3 => {
          assert_true(host.send(Press))
          assert_true(host.send(Press))
        }
        _ => fail("unknown action")
      }
      assert_true(host.tick())
      let value = (if second { other } else { first }).to_string()
      let label = host.views[2]
      assert_eq(label.text, Some(value))
      assert_eq(label.tinted, colors == 2)
      assert_eq(host.views.length(), 3)
      for slot in 1..<=3 {
        let view = host.views[slot]
        if index == 0 {
          views.push(view)
        }
        assert_true(physical_equal(view, views[slot - 1]))
        assert_eq(view.parent, if slot == 1 { 0 } else { 1 })
      }
      assert_true(host.views[1].rect == @layout.Rect::new(0, 0, 320, 480))
      assert_true(host.views[3].rect == @layout.Rect::new(80, 230, 160, 56))
      let width = match value {
        "0" | "3" => 21.6
        "1" => 14.4
        "10" | "12" | "16" => 36.0
        _ => fail("unexpected value")
      }
      assert_eq(label.rect.x() * 2, (320.0 - width).round())
      assert_eq(label.rect.right() * 2, (320.0 + width).round())
      assert_eq(label.rect.y(), 194.0)
      assert_eq(label.rect.bottom(), host.views[3].rect.y())
      assert_eq(host.base, base)
      assert_eq(host.measured, reads)
      assert_eq(host.pool.length(), 1)
      assert_eq(host.retired, reads - 1)
      assert_eq(app.stat(0), 1)
      assert_eq(app.stat(1), inputs)
      assert_eq(app.stat(2), reads)
      assert_eq(app.stat(3), colors)
      assert_eq(app.stat(4), reads)
      assert_eq(app.stat(5), reads-1)
      assert_eq(app.stat(6), 1+reads*3)
      assert_true(app.stat(11) > 1)
      assert_eq(app.stat(12), 2)
      assert_true(app.stat(13) > 0)
      assert_eq(app.stat(7), if second { 3 } else { 2 + reads })
      assert_eq(app.stat(8), base + 2)
      assert_eq(app.stat(9), 32 * base + 48 * (base + 2))
      assert_eq(app.stat(10), base)
      assert_eq(app.stat(14), 3)
      assert_eq(app.stat(15), 0)
      assert_eq(app.stat(16), 0)
    }
    assert_true(host.close())
    assert_true(host.views.is_empty())
    for i in 11..<=16 {
      assert_eq(app.stat(i), 0)
    }
  }
}

///|
fn damage(bytes : Bytes, offset : Int32, value : Int32) -> Bytes {
  let len = if offset == -1 { value } else { bytes.length() }
  Bytes::makei(len, i => {
    if offset >= 0 && i >= offset && i < offset + 4 {
      ((value >> (8 * (i - offset))) & 255).to_byte()
    } else if i < bytes.length() {
      bytes[i]
    } else {
      0
    }
  })
}

///|
test "reject malformed or stale events without sequence gaps or partial writes" {
  for pair in [false, true] {
    for fault in event_faults {
      let host = fixture(second=pair)
      assert_true(host.tick())
      let text = host.views[2].text
      let event = Event::Press.encode(17, 1)
      assert_false(host.app.enqueue(damage(event, fault.0, fault.1)))
      assert_true(host.tick())
      assert_eq(host.views[2].text, text)
      assert_eq(host.measured, 1)
      assert_eq(host.base, 1)
      assert_eq(host.app.stat(1), 0)
      assert_true(host.send(Press))
      assert_true(host.tick())
      assert_eq(host.views[2].text, Some(if pair { "12" } else { "1" }))
      assert_true(host.close())
    }
  }
}

///|
test "reject damaged candidates before applying any record and stop at old base" {
  for pair in [false, true] {
    for (actions, faults) in [([Event::Press], view_faults), ([Tint], ink_faults), ([Press, Tint], mixed_faults)] {
      for fault in faults {
        let host = fixture(second=pair)
        assert_true(host.tick())
        let text = host.views[2].text
        let rect = host.views[2].rect
        for action in actions { assert_true(host.send(action)) }
        let reached = Ref(false)
        assert_false(
          host.app.flush(host, bytes => {
            reached.val = true
            host.apply(damage(bytes, fault.0, fault.1))
          }),
        )
        assert_true(reached.val)
        assert_false(host.tick())
        assert_false(host.send(Press))
        assert_eq(host.base, 1)
        assert_eq(host.app.stat(10), 1)
        assert_eq(host.views[2].text, text)
        assert_true(host.views[2].rect == rect)
        assert_false(host.views[2].tinted)
        assert_true(host.close())
      }
    }
  }
}

///|
test "UTF-16, cancel, mixed batch, queued teardown and repeated local drain" {
  for index in 0..<100 {
    let host = fixture(second=index % 2 == 1)
    assert_false(host.send(Press))
    assert_true(host.tick())
    assert_true(host.send(Cancel))
    assert_true(host.tick())
    assert_eq(host.base, 1)
    let text = "A\u{0}😀"
    assert_false(host.send(Caption("")))
    assert_false(host.send(Caption("A".repeat(65))))
    assert_false(
      host.app.enqueue(damage(Event::Caption(text).encode(17, 2), 36, 55296)),
    )
    assert_true(host.send(Caption(text)))
    assert_true(host.tick())
    assert_eq(host.views[2].text, Some(text))
    assert_true(host.send(Press))
    assert_true(host.send(Tint))
    assert_true(host.tick())
    assert_eq(host.views[2].text, Some(if index % 2 == 1 { "12" } else { "1" }))
    assert_true(host.views[2].tinted)
    assert_eq(host.base, 3)
    assert_true(host.send(Press))
    assert_eq(host.app.stat(16), 1)
    assert_true(host.close())
    assert_false(host.tick())
    assert_false(host.send(Press))
    assert_eq(host.app.stat(16), 0)
    assert_eq(host.app.stat(10), 3)
  }
}

///|
test "single-line overflow changes content size without rewriting the column frame" {
  let host = fixture()
  assert_true(host.tick())
  let original = host.views[1].rect
  let text = "1".repeat(64)
  assert_true(host.send(Caption(text)))
  assert_true(host.tick())
  assert_true(host.views[1].rect == original)
  assert_eq(host.views[2].text, Some(text))
  assert_true(host.views[2].rect.width() > original.width())
  assert_eq(host.app.stat(8), 4)
  assert_true(host.send(Press))
  assert_true(host.tick())
  assert_eq(host.views[2].text, Some("1"))
  assert_eq(host.app.stat(8), 5)
  assert_true(host.close())
}
