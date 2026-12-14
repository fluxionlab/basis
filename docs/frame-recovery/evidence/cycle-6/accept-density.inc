///|
test "FR03 narrow run and rebind survive failed replacement first frame" {
  for second in [false, true] {
    let build = if second { pairs } else { counter }
    for scale in [0.75, 1.25, 2.625, 3.0, 3.5] {
      let app = mount(build, 1, 393, 852, 2).unwrap()
      let narrow = "\u{200b}\u{200d}"
      let h = Memory::new(app, (text, size) => {
        if text == narrow { (0.0, 0.0625, 0.04) } else { (18.0, size, size * 0.8) }
      })
      assert_true(h.tick() && h.send(Share) && h.tick())
      let old = h.begin_draw(3).unwrap()
      assert_true(h.send(Reorder) && h.send(Rebind) && h.send(Hide))
      assert_true(h.send(Caption(narrow)) && h.send(Tint))
      assert_false(app.flush(h, b => h.apply(b, accept=() => false)))
      assert_true(h.base == 2 && h.topology.tag == 3)
      let r = h.reconnect(2, 852, 393, scale).unwrap()
      assert_false(app.flush(r, b => r.apply(b, accept=() => false)))
      assert_true(r.base == 0 && r.views.is_empty() && !h.is_drained())
      assert_true(r.tick() && r.base == 1 && r.topology.tag == 7)
      assert_true(r.view(3) is None && !r.send(Press))
      assert_true(r.send(Show) && r.tick())
      assert_eq(r.order, [3, 2])
      assert_eq(r.views[3].text, Some(narrow))
      assert_true(r.views[2].tinted && r.shown == r.title)
      let rect = r.views[2].rect
      assert_true((rect.width() * scale - 1.0).abs() < 0.000001)
      assert_true((rect.height() * scale - 1.0).abs() < 0.000001)
      assert_true(old() && !old() && h.is_drained())
      let count = app.stat(8)
      assert_true(r.tick() && app.stat(8) == count)
      assert_true(r.send(Press) && r.tick())
      assert_eq(r.views[2].text, Some(if second { "12" } else { "1" }))
      assert_true(r.close() && r.is_drained())
      println("FR03 extra pairs=\{second} scale=\{scale} clean=1")
    }
  }
}
