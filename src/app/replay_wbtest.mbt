///|
fn fixture(
  second~ : Bool = false,
  generation~ : Int32 = 17,
  width~ : Double = 320,
  height~ : Double = 480,
) -> Memory {
  let build = if second { pairs } else { counter }
  let app = mount(build, generation, width, height, 2).unwrap()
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
      assert_eq(app.stat(5), reads - 1)
      assert_eq(app.stat(6), 1 + reads * 3)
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
test "reject damaged candidates before applying any record and recover from old base" {
  for pair in [false, true] {
    for
      (actions, faults) in [
        ([Event::Press], view_faults),
        ([Tint], ink_faults),
        ([Press, Tint], mixed_faults),
        ([Rebind], structure_faults),
      ] {
      for fault in faults {
        let host = fixture(second=pair)
        assert_true(host.tick())
        let text = host.views[2].text
        let rect = host.views[2].rect
        for action in actions {
          assert_true(host.send(action))
        }
        let reached = Ref(false)
        assert_false(
          host.app.flush(host, bytes => {
            reached.val = true
            host.apply(damage(bytes, fault.0, fault.1))
          }),
        )
        assert_true(reached.val)
        assert_eq(host.base, 1)
        assert_eq(host.app.stat(10), 1)
        assert_eq(host.views[2].text, text)
        assert_true(host.views[2].rect == rect)
        assert_false(host.views[2].tinted)
        assert_true(host.tick())
        assert_eq(host.base, 2)
        assert_eq(host.app.stat(10), 2)
        let expected = if actions[0] is Press {
          Some(if pair { "12" } else { "1" })
        } else {
          text
        }
        assert_eq(host.views[2].text, expected)
        assert_eq(
          host.views[2].tinted,
          actions.length() == 2 || actions[0] is Tint,
        )
        assert_true(host.send(Press))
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

///|
fn compare_display(host : Memory, reference : Memory) -> Unit raise {
  assert_eq(host.views.length(), 3)
  for slot in 1..<=3 {
    let view = host.views[slot]
    let expected = reference.views[slot]
    assert_eq(view.parent, expected.parent)
    assert_eq(view.tinted, expected.tinted)
    assert_eq(view.text, expected.text)
    assert_true(view.rect == expected.rect)
    assert_true(host.app.boxes[slot] == Some(view.rect))
    assert_true(host.app.tree.is_alive(host.app.nodes[slot - 1]))
  }
  assert_eq(host.app.shown_ink, host.views[2].tinted)
  assert_eq(host.app.paragraph, host.shown)
  assert_eq(host.pool[host.shown].text, reference.pool[reference.shown].text)
}

///|
test "S1 reject, retry with or without input, compare fresh replay and local updates" {
  for second in [false, true] {
    for path in [recovery, idle_recovery] {
      let host = fixture(second~)
      let reference = fixture(second~)
      assert_true(host.tick())
      assert_true(reference.tick())
      let original = host.shown
      let installed = host.views.copy()
      let app = host.app
      for i, row in path {
        let (action, first, other, inputs, base, reads, colors) = row
        let events : Array[Event] = match action {
          0 => []
          1 => [Press]
          2 => [Tint]
          4 => [Press, Tint]
          _ => fail("unknown recovery action")
        }
        for event in events {
          assert_true(host.send(event))
          assert_true(reference.send(event))
        }
        let submissions = Ref(0)
        let held = Ref(0)
        let ok = app.flush(host, bytes => {
          submissions.val += 1
          host.apply(bytes, accept=() => {
            held.val = host.candidate
            i != 0
          })
        })
        assert_eq(ok, i != 0)
        assert_eq(submissions.val, if i == 2 { 0 } else { 1 })
        assert_eq(held.val, if i == 2 || i == 3 { 0 } else { reads })
        assert_eq(host.candidate, 0)
        if i == 0 {
          assert_eq(host.shown, original)
          assert_false(host.pool[original].tree)
          assert_true(host.pool[held.val].tree)
          assert_eq(host.freed, 0)
          compare_display(host, reference)
        }
        assert_true(reference.tick())
        if i != 0 {
          compare_display(host, reference)
          assert_eq(host.freed, reads - 1)
          assert_true(host.pool[host.shown].tree)
          assert_true(app.pending.is_empty())
        }
        for slot in 1..<=3 {
          assert_true(physical_equal(installed[slot], host.views[slot]))
        }
        let value = if second { other } else { first }
        assert_eq(host.views[2].text, Some(value.to_string()))
        assert_eq(host.views[2].tinted, i == 1 || i == 2)
        assert_eq(host.base, base)
        assert_eq(host.measured, reads)
        assert_eq(host.retired, reads - 1)
        assert_eq(host.pool.length(), reads - host.freed)
        assert_eq(app.stat(0), 1)
        assert_eq(app.stat(1), inputs)
        assert_eq(app.stat(1), reference.app.stat(1))
        assert_eq(app.stat(2), reads)
        assert_eq(app.stat(3), colors)
        assert_eq(app.stat(4), reads)
        assert_eq(app.stat(5), reads - 1)
        assert_eq(app.stat(6), 1 + 3 * reads)
        let boxes = if second || path[1].0 == 1 || i == 0 {
          3
        } else if i == 4 {
          5
        } else {
          4
        }
        assert_eq(app.stat(7), boxes)
        let commands = [5, 7, 7, 8, 9][i]
        assert_eq(app.stat(8), commands)
        assert_eq(app.stat(9), 32 * (base + 1) + 48 * commands)
        assert_eq(app.stat(10), base)
        assert_eq(app.stat(14), 3)
        assert_eq(app.stat(15), 0)
        assert_eq(app.stat(16), 0)
        let root = if second { 2 } else { 1 }
        println(
          "S1 root=\{root} retry=\{path[1].0} row=\{i} value=\{value} base=\{base} freed=\{host.freed}",
        )
      }
      assert_true(host.close())
      assert_true(reference.close())
    }
  }
}

///|
test "unconfirmed initial frame, superseded tint, and shutdown after rejection" {
  let host = fixture()
  assert_false(host.app.flush(host, _ => false))
  assert_false(host.send(Press))
  assert_true(host.tick())
  assert_eq(host.measured, 1)
  assert_true(host.send(Tint))
  assert_false(host.app.flush(host, _ => false))
  assert_true(host.send(Tint))
  assert_true(host.tick())
  assert_eq(host.base, 1)
  assert_false(host.views[2].tinted)
  assert_true(host.send(Press))
  assert_false(host.app.flush(host, b => host.apply(b, accept=() => false)))
  assert_eq(host.pool.length(), 2)
  assert_eq(host.candidate, 0)
  assert_true(host.close())
  assert_eq(host.freed, 2)
}

///|
test "K2 observe event codes, view slots, accepted and rejected command codes" {
  let host = fixture()
  let events = Ref(0)
  let commands = Ref(0)
  let controls = Ref(0)
  let rejected = Ref(0)
  let partial = Ref(false)
  let submit = (bytes : Bytes) => {
    // Attempt an invalid record of each kind before accepting the original.
    let base = host.base
    for i in 0..<word(bytes, 24) {
      let pos = 32 + i * 48
      let op = word(bytes, pos)
      if host.apply(damage(bytes, pos + 12, 1)) || host.base != base {
        partial.val = true
      } else {
        rejected.val = rejected.val | (1 << op)
      }
    }
    guard host.apply(bytes) else { return false }
    for i in 0..<word(bytes, 24) {
      let pos = 32 + i * 48
      commands.val = commands.val | (1 << word(bytes, pos))
    }
    true
  }
  assert_true(host.app.flush(host, submit))
  for
    event in [
      Event::Cancel,
      Caption("A"),
      Tint,
      Press,
      Rebind,
      Hide,
      Show,
      Reorder,
      Share,
      RemoveButton,
      RemoveLabel,
    ] {
    let bytes = event.encode(host.app.generation, host.app.sequence + 1)
    assert_false(host.app.enqueue(damage(bytes, 20, 0)))
    assert_true(host.app.enqueue(bytes))
    events.val = events.val | (1 << word(bytes, 24))
    assert_true(host.app.flush(host, submit))
    for slot, _ in host.views {
      controls.val = controls.val | (1 << slot)
    }
  }
  assert_false(partial.val)
  assert_true(host.close())
  println(
    "K2 events=\{events.val} commands=\{commands.val} controls=\{controls.val} rejected=\{rejected.val}",
  )
}
