///|
test "A2 accepted and refused interleavings" {
  let events : Array[EditorEvent] = [
    Down, Cancel, Release, Activate, Background, Foreground, Accent, Dark, Light,
  ]
  let mut cases = 0
  for refuse in [false, true] {
    for a in events {
      for b in events {
        for c in events {
          let calls = Ref(0)
          let app = mount(
            rt => adaptive(rt)..document_toolbar(() => calls.val += 1),
            17, 390, 844, 2,
          ).unwrap()
          let host = Memory::new(app, (_, _) => abort("unexpected shaping"))
          assert_true(host.tick())
          let solves = app.stat(4)
          let boxes = app.stat(7)
          let mut pressed = false
          let mut active = true
          let mut ink = 0
          let mut total = 0
          for i, event in [a, b, c] {
            match event {
              Down => pressed = active
              Cancel => pressed = false
              Release => {
                if pressed { total += 1 }
                pressed = false
              }
              Activate => {
                if active { total += 1 }
                pressed = false
              }
              Background => {
                active = false
                pressed = false
              }
              Foreground => active = true
              Accent => ink = ink ^ 4
              Dark => ink = ink | 8
              Light => ink = ink & 4
              _ => abort("outside A2")
            }
            assert_true(host.edit(event))
            if i == 1 && refuse {
              let old = host.toolbar
              let base = app.base
              ignore(app.flush(host, bytes => host.apply(bytes, accept=() => false)))
              assert_true(host.toolbar == old && app.base == base)
            } else {
              assert_true(host.tick())
              assert_eq(host.toolbar.unwrap().flags, 1 + ink + (if pressed { 2 } else { 0 }))
            }
            assert_eq(calls.val, total)
            assert_eq(app.stat(4), solves)
            assert_eq(app.stat(7), boxes)
          }
          assert_true(host.close() && host.is_drained())
          cases += 1
        }
      }
    }
  }
  println("A2 triples and second-tick refusal attempts=\{cases}")
}
