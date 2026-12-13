///|
test "layout hide sends Remove and keeps the business root alive" {
  let h = fixture()
  assert_true(h.tick())
  let button = h.app.nodes[2]
  let style = h.app.tree.style(button).unwrap()
  assert_true(
    h.app.tree.set_style(button, style.with_display(@layout.Display::None)),
  )
  h.app.dirty = true
  assert_true(h.tick())
  assert_true(h.app.tree.is_alive(button))
  assert_eq(h.app.stat(0), 1)
  assert_true(h.close())
}

///|
fn trace_structure(
  h : Memory,
  path : Int32,
  second : Bool,
  row : Int32,
) -> Unit {
  let root = if second { 2 } else { 1 }
  let stats = Array::makei(17, i => h.app.stat(i).to_string()).join(",")
  let order = h.order.fold(init=0, (a, s) => a * 10 + s)
  let draws = h.pool.values().fold(init=0, (a, p) => a + p.draws)
  println(
    "S\{path} root=\{root} row=\{row} tag=\{h.topology.tag} order=\{order} shown=\{h.shown} title=\{h.title} draws=\{draws} measured=\{h.measured} retired=\{h.retired} freed=\{h.freed} stats=\{stats}",
  )
}

///|
test "S4 migrate without geometry, hide, reorder, reject, remove confirmed mapping" {
  for second in [false, true] {
    let h = fixture(second~)
    let reference = fixture(second~, generation=19)
    assert_true(h.tick() && reference.tick())
    let button = h.views[3]
    let label = h.views[2]
    let column = h.views[1]
    for index, step in topology {
      let (action, tag, order, inputs, base, nodes, count) = step
      let event : Event? = match action {
        1 => Some(Press)
        3 => Some(Tint)
        5 | -5 => Some(Rebind)
        6 => Some(Hide)
        7 => Some(Show)
        8 => Some(Reorder)
        9 => Some(RemoveButton)
        0 => None
        _ => fail("unknown topology action")
      }
      if event is Some(e) {
        assert_true(h.send(e) && reference.send(e))
      }
      let before = h.app.stat(8)
      let calls = Ref(0)
      let ok = h.app.flush(h, bytes => {
        calls.val += 1
        h.apply(bytes, accept=() => action >= 0)
      })
      assert_eq(ok, action >= 0)
      assert_true(reference.tick())
      assert_eq(calls.val, if count == 0 { 0 } else { 1 })
      assert_eq(h.app.stat(8) - before, count)
      assert_eq(h.app.stat(0), 1)
      assert_eq(h.app.stat(1), inputs)
      assert_eq(h.app.stat(10), base)
      assert_eq(h.app.stat(14), nodes)
      assert_eq(h.base, base)
      assert_eq(h.topology.tag, tag)
      assert_true(h.app.confirmed == h.topology)
      assert_eq(h.order.fold(init=0, (a, s) => a * 10 + s), order)
      assert_true(
        physical_equal(h.views[1], column) && physical_equal(h.views[2], label),
      )
      assert_eq(h.app.tree.is_alive(h.app.nodes[2]), tag != 0)
      assert_eq(h.views.contains(3), tag != 0)
      if tag != 0 {
        assert_eq(
          h.app.tree.user_tag(h.app.nodes[2]),
          Some(if action < 0 { 11UL } else { 7UL }),
        )
        assert_true(physical_equal(h.views[3], button))
      }
      if order == 2 {
        assert_true(h.view(3) is None)
        assert_false(h.send(Press))
        assert_true(label.rect.y() == 222)
      } else {
        assert_true(h.view(3) is Some(_))
        assert_true(
          button.rect ==
          @layout.Rect::new(80, if order == 32 { 194 } else { 230 }, 160, 56),
        )
        assert_eq(label.rect.y(), if order == 32 { 250.0 } else { 194.0 })
      }
      assert_false(h.app.enqueue(Event::Press.encode(h.generation, inputs + 1)))
      assert_false(
        h.app.enqueue(
          Event::Press.encode(h.generation, inputs + 1, button_tag=11),
        ),
      )
      assert_false(
        h.app.enqueue(
          Event::Press.encode(reference.generation, inputs + 1, button_tag=7),
        ),
      )
      assert_false(
        h.app.enqueue(Event::Press.encode(h.generation, inputs, button_tag=7)),
      )
      if action < 0 {
        assert_eq(h.app.current.tag, 11)
        assert_eq(reference.topology.tag, 11)
      } else {
        assert_true(h.topology == reference.topology)
      }
      assert_eq(h.order, reference.order)
      for slot, view in h.views {
        let target = reference.views[slot]
        assert_true(view.rect == target.rect && view.parent == target.parent)
        assert_eq(view.text, target.text)
        assert_eq(view.tinted, target.tinted)
      }
      let value = if second {
        if index == 0 {
          "10"
        } else {
          "12"
        }
      } else if index == 0 {
        "0"
      } else {
        "1"
      }
      assert_eq(label.text, Some(value))
      assert_eq(label.tinted, index >= 7)
      if index == 0 {
        assert_eq(h.measured, 1)
        assert_eq(h.app.stat(7), 3)
      }
      trace_structure(h, 4, second, index)
    }
    assert_true(h.close() && reference.close())
    assert_true(h.is_drained() && reference.is_drained())
  }
}

///|
test "S5 tree, candidate, two display users and draws retire independently" {
  for second in [false, true] {
    let h = fixture(second~)
    assert_true(h.tick())
    let ref_host = fixture(second~, generation=19)
    assert_true(ref_host.tick())
    let original = h.pool[1]
    let a = original.text
    let held : Array[() -> Bool] = []
    for index, step in ownership {
      let (action, base, measured, retired, freed, users, id) = step
      let event : Event = match action {
        10 => Share
        -4 => Caption("B")
        12 => Caption(a)
        1 => Press
        9 => RemoveButton
        11 => RemoveLabel
        _ => fail("unknown ownership action")
      }
      assert_true(h.send(event) && ref_host.send(event) && ref_host.tick())
      let pinned = Ref(false)
      let ok = h.app.flush(h, bytes => {
        h.apply(bytes, accept=() => {
          if action < 0 {
            pinned.val = h.candidate == 2 &&
              h.pool[2].tree &&
              h.pool[2].text == "B" &&
              h.shown == 1 &&
              h.title == 1 &&
              !original.tree &&
              original.draws == 2
            return false
          }
          true
        })
      })
      assert_eq(ok, action >= 0)
      assert_eq(pinned.val, action < 0)
      if index == 0 {
        held.push(h.begin_draw(2).unwrap())
        held.push(h.begin_draw(3).unwrap())
      }
      assert_eq(h.base, base)
      assert_eq(h.app.stat(10), base)
      assert_eq(h.app.stat(1), index + 1)
      assert_eq(h.measured, measured)
      assert_eq(h.retired, retired)
      assert_eq(h.freed, freed)
      assert_eq(h.candidate, 0)
      assert_eq(h.shown, id)
      assert_eq(h.title, if users == 2 { id } else { 0 })
      assert_true(physical_equal(h.pool[1], original))
      assert_eq(original.draws, 2)
      assert_eq(original.tree, id == 1 && action >= 0)
      if users > 0 {
        let expected = if id == 1 { a } else if second { "12" } else { "1" }
        assert_eq(h.views[2].text, Some(expected))
        if users == 2 {
          assert_eq(h.views[3].text, Some(expected))
        }
      }
      if action >= 0 {
        assert_true(
          h.topology == ref_host.topology && h.order == ref_host.order,
        )
        assert_eq(h.app.stat(1), ref_host.app.stat(1))
        for slot, view in h.views {
          let expected = ref_host.views[slot]
          assert_true(
            view.rect == expected.rect && view.parent == expected.parent,
          )
          assert_eq(view.text, expected.text)
          assert_eq(view.tinted, expected.tinted)
        }
      }
      trace_structure(h, 5, second, index)
    }
    assert_true(h.close())
    assert_true(ref_host.close() && ref_host.is_drained())
    assert_false(h.is_drained())
    assert_true(held[0]())
    assert_false(held[0]())
    assert_eq(h.freed, 2)
    assert_true(held[1]())
    assert_true(h.is_drained())
    assert_eq(h.freed, 3)
  }
}

///|
test "S5 same-frame return, old pool draw after replacement and root teardown" {
  for second in [false, true] {
    let old = fixture(second~)
    assert_true(old.tick())
    let a = old.pool[1]
    assert_true(old.send(Caption("B")) && old.send(Caption(a.text)))
    assert_true(old.tick())
    assert_eq(old.base, 1)
    assert_true(old.shown == 1 && a.tree && old.retired == 0)
    let draw = old.begin_draw(2).unwrap()
    assert_true(old.send(Share) && old.send(Rebind) && old.send(Hide))
    assert_true(old.tick())
    assert_false(old.send(Press))
    let h = old.reconnect(18, 320, 480, 2).unwrap()
    assert_false(old.is_drained())
    assert_true(!a.tree && a.draws == 1 && old.freed == 0)
    assert_true(h.tick())
    assert_eq(h.topology.tag, 7)
    assert_true(h.view(3) is None && h.shown == 1 && h.title == 1)
    assert_false(physical_equal(h.pool[1], a))
    assert_true(h.send(Show) && h.tick())
    assert_eq(h.views[3].text, Some(a.text))
    assert_true(h.send(Press) && h.tick())
    assert_eq(h.views[2].text, Some(if second { "12" } else { "1" }))
    assert_true(h.close() && h.is_drained())
    assert_true(draw() && old.is_drained())
    assert_false(draw())
  }
}

///|
priv struct ProbeId {
  id : UInt64
  releases : Array[UInt64]
}

///|
impl @layout.TextMeasurer for ProbeId with fn measure(self, _, _, _, _) {
  @layout.TextMeasureResult::new(
    size=@layout.Size::new(20, 36),
    first_baseline=20,
    line_count=1,
    shaped_text_id=@layout.ShapedTextId::from_u64(self.id),
  )
}

///|
impl @layout.TextMeasurer for ProbeId with fn release(self, id) {
  self.releases.push(id.to_u64())
}

///|
test "K2 paragraph range before narrowing, last valid ID commits and retires" {
  for id in [0UL, 1UL, 2147483647UL, 2147483648UL, 4294967297UL] {
    let h = fixture()
    let m : ProbeId = { id, releases: [], }
    let legal = id == 1UL || id == 2147483647UL
    if legal {
      h.pool[id.to_int()] = {
        text: "0",
        size: 36,
        tree: true,
        graph: false,
        draws: 0,
      }
    }
    let calls = Ref(0)
    assert_eq(
      h.app.flush(m, bytes => {
        calls.val += 1
        h.apply(bytes)
      }),
      legal,
    )
    assert_eq(calls.val, if legal { 1 } else { 0 })
    assert_eq(h.shown, if legal { id.to_int() } else { 0 })
    assert_true(h.app.dispose(m))
    assert_eq(m.releases, if id == 0UL { [] } else { [id] })
    if legal {
      h.pool[id.to_int()].tree = false
      h.detach()
      assert_eq(h.freed, 1)
    }
  }
}

///|
test "K2 invalid structure or final record leaves all fields and routing intact" {
  let h = fixture()
  assert_true(h.tick())
  let label = h.views[2]
  let button = h.views[3]
  let rect = button.rect
  let moved = @layout.Rect::new(10, 10, 10, 10)
  let next = initial.change(Rebind)
  let remove = initial.change(RemoveButton)
  let structure = Command::Structure(3, next)
  let view = Command::View(7, 0, moved)
  for
    commands in [
      [structure, structure],
      [structure, view, view],
      [structure, View(3, 0, moved)],
      [Structure(3, remove), View(3, 0, moved)],
      [Structure(3, initial.change(RemoveLabel)), Ink(true)],
      [View(3, 0, moved), structure],
      [structure, Ink(true), view],
      [structure, view, View(2, 2147483647, moved)],
      [structure, view, View(2, -2147483648, moved)],
    ] {
    assert_false(h.apply(frame_bytes(h.generation, h.base, commands)))
    assert_eq(h.base, 1)
    assert_true(h.topology == initial && h.order == [2, 3])
    assert_true(
      physical_equal(h.views[2], label) && physical_equal(h.views[3], button),
    )
    assert_true(
      button.rect == rect && !label.tinted && h.shown == 1 && h.candidate == 0,
    )
  }
  assert_true(h.send(Reorder) && h.send(Tint))
  assert_false(h.app.flush(h, bytes => h.apply(bytes, after_view=() => false)))
  assert_true(h.topology == initial && h.order == [2, 3])
  assert_true(button.rect == rect && !label.tinted && h.base == 1)
  assert_true(h.tick())
  assert_true(h.topology.reverse && h.order == [3, 2] && label.tinted)
  assert_true(h.close())
}

///|
test "a late slot cannot claim it was copied during an earlier submission" {
  let h = fixture()
  assert_true(h.tick() && h.send(Rebind) && h.tick())
  assert_false(
    h.app.enqueue(Event::Press.encode(h.generation, 2), from_submit=true),
  )
  assert_true(h.send(Press) && h.tick())
  assert_eq(h.views[2].text, Some("1"))
  assert_true(h.close())
}
