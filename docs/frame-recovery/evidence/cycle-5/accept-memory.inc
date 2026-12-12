///|
test "FR03 zero width after rejection" {
  let mut errors = 0
  for second in [false, true] {
    for width in [0.0, 0.125, 1.0] {
      let app = mount(if second { pairs } else { counter }, 1, 320, 480, 2).unwrap()
      let zero = "\u{200B}"
      let host = Memory::new(app, (text, size) => {
        (if text == zero { width } else { 21.0 }, size, size * 0.8)
      })
      assert_true(host.tick())
      assert_true(host.send(Press))
      assert_true(host.send(Tint))
      assert_false(app.flush(host, b => host.apply(b, accept=() => false)))
      assert_true(host.send(Caption(zero)))
      let first = host.tick()
      let again = host.tick()
      let matches = host.views[2].text == Some(zero)
      println("FR03 pairs=\{second} width=\{width} first=\{first} again=\{again} base=\{host.base} tint=\{host.views[2].tinted} matches=\{matches}")
      if !first || !again || !matches || host.base != 2 || !host.views[2].tinted {
        errors += 1
      }
      assert_true(host.close())
      assert_true(host.is_drained())
    }
  }
  assert_eq(errors, 0)
}
