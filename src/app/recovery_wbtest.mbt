///|
fn trace_recovery(host : Memory, path : String, second : Bool, row : Int32) -> Unit {
  let stats = Array::makei(17, i => host.app.stat(i).to_string()).join(",")
  let root = if second { 2 } else { 1 }
  let value = host.views[2].text.unwrap()
  let tint = if host.views[2].tinted { 1 } else { 0 }
  println("\{path} root=\{root} row=\{row} value=\{value} tint=\{tint} base=\{host.base} measured=\{host.measured} retired=\{host.retired} freed=\{host.freed} stats=\{stats}")
}

///|
test "S2 interrupted apply rolls back, queues callbacks once, isolates two live hosts" {
  for second in [false, true] {
    let hosts = [fixture(second~), fixture(second~, generation=18)]
    let refs = [fixture(second~, generation=19), fixture(second~, generation=20)]
    for k in 0..<=1 {
      assert_true(hosts[k].tick())
      assert_true(refs[k].tick())
    }
    let label = hosts[0].views[2]
    let original = label.rect
    for i, row in interleaved {
      let (k, action, first, other, inputs, base, queued) = row
      let host = hosts[k]
      let app = host.app
      let reference = refs[k]
      let peer = hosts[1-k]
      let before = peer.app.stat(9)
      let interrupted = action == 4 || action == 5
      match action {
        4 => {
          for h in [host, reference] {
            assert_true(h.send(Press))
            assert_true(h.send(Tint))
          }
        }
        1 | 6 => {
          if action == 6 {
            assert_true(peer.close())
            assert_false(peer.send(Press))
            assert_true(refs[0].close())
          }
          assert_true(host.send(Press))
          assert_true(reference.send(Press))
        }
        0 | 5 => ()
        _ => fail("unknown interleaving")
      }
      let calls = Ref(0)
      let held = Ref(false)
      let queued_once = Ref(false)
      let ok = app.flush(host, bytes => {
        calls.val += 1
        host.apply(bytes, after_view=() => {
          if !interrupted { return true }
          held.val = host.candidate == host.shown && host.pool[1].text == (if second { "10" } else { "0" }) &&
            !host.pool[1].tree && host.pool[host.shown].tree && label.text == Some(host.pool[host.shown].text) &&
            label.text != Some(host.pool[1].text) && !label.tinted && host.base == 1 && app.stat(10) == 1
          if action == 4 {
            queued_once.val = !host.tick() && !host.close() && !host.resize(480, 320, 2) &&
              host.send(Press) && host.send(Cancel) && app.queued is [Press, Cancel] &&
              !app.enqueue(Event::Press.encode(host.generation, 4)) &&
              !app.enqueue(Event::Press.encode(host.generation, 1)) &&
              !app.enqueue(Event::Press.encode(peer.generation, 5)) &&
              !peer.app.enqueue(Event::Press.encode(host.generation, 1))
          }
          false
        })
      })
      assert_eq(ok, !interrupted)
      assert_eq(held.val, interrupted)
      assert_eq(queued_once.val, action == 4)
      assert_true(reference.tick())
      if action == 4 {
        assert_true(reference.send(Press))
        assert_true(reference.send(Cancel))
      }
      assert_eq(calls.val, if i == 4 { 0 } else { 1 })
      assert_eq(peer.app.stat(9), before)
      assert_eq(app.stat(0), 1)
      assert_eq(app.stat(1), inputs)
      assert_eq(app.stat(10), base)
      assert_eq(app.stat(16), queued)
      assert_eq(app.stat(15), 0)
      assert_eq(host.base, base)
      assert_eq(host.candidate, 0)
      assert_eq(host.freed, host.measured - (if interrupted { 2 } else { 1 }))
      assert_eq(host.retired, host.measured - 1)
      assert_eq(host.views[2].text, Some((if second { other } else { first }).to_string()))
      assert_eq(host.views[2].tinted, k == 0 && !interrupted)
      if interrupted {
        assert_true(physical_equal(host.views[2], label))
        assert_true(label.rect == original)
        assert_eq(host.shown, 1)
        assert_eq(app.paragraph, 1)
        assert_eq(host.measured, if action == 4 { 2 } else { 3 })
      } else {
        compare_display(host, reference)
      }
      let commands = [5,4,7,9,9,5][i]
      assert_eq(app.stat(8), commands)
      assert_eq(app.stat(9), commands * 48 + [2,2,3,4,4,3][i] * 32)
      assert_eq(app.stat(2), host.measured)
      assert_eq(app.stat(4), host.measured)
      assert_eq(app.stat(3), if k == 0 { 2 } else { 1 })
      trace_recovery(host, "S2", second, i)
    }
    assert_true(hosts[1].close())
    assert_true(refs[1].close())
  }
}

///|
test "S3 viewport, loss and repeated pool identity reuse preserve business scope" {
  for second in [false, true] {
    let mut host = fixture(second~)
    let app = host.app
    assert_true(host.tick())
    assert_false(host.resize(0, 480, 2))
    assert_true(host.reconnect(17, 320, 480, 2) is None)
    let original = host.views.copy()
    for i, row in rotated {
      let (action, first, other, inputs, base, w, h) = row
      let width = w.to_double()
      let height = h.to_double()
      let old = host
      let old_text = host.pool[host.shown]
      match action {
        0 => ()
        1 => assert_true(host.send(Press))
        4 => {
          assert_true(host.send(Press))
          assert_true(host.send(Tint))
        }
        7 => assert_true(host.resize(width, height, 2))
        8 => {
          host = old.reconnect(old.generation + 1, width, height, 2).unwrap()
          assert_false(old.tick())
          assert_false(old.send(Press))
          assert_false(old.close())
          assert_eq(old.retired, old.measured)
          assert_eq(old.freed, old.measured)
          assert_false(old.bad_release)
          assert_true(old.views.is_empty() && old.pool.is_empty())
          assert_eq(app.stat(10), 0)
          assert_eq(app.paragraph, 0)
          assert_eq(host.base, 0)
          assert_true(host.views.is_empty() && host.pool.is_empty())
        }
        _ => fail("unknown viewport action")
      }
      let calls = Ref(0)
      assert_true(app.flush(host, bytes => {
        calls.val += 1
        host.apply(bytes)
      }))
      assert_eq(calls.val, if action == 0 { 0 } else { 1 })
      if action == 8 {
        assert_eq(host.shown, 1)
        assert_eq(host.measured, 1)
        assert_false(physical_equal(old_text, host.pool[1]))
        assert_false(app.enqueue(Event::Press.encode(old.generation, inputs + 1)))
        assert_false(app.enqueue(Event::Press.encode(host.generation, inputs)))
      } else if i <= 2 {
        for slot in 1..<=3 {
          assert_true(physical_equal(host.views[slot], original[slot]))
        }
      }
      let reference = fixture(second~, generation=99, width~, height~)
      assert_true(reference.tick())
      assert_true(reference.send(Press))
      assert_true(reference.send(Tint))
      if action == 1 { assert_true(reference.send(Press)) }
      assert_true(reference.tick())
      compare_display(host, reference)
      assert_eq(reference.app.stat(1), app.stat(1))
      assert_true(reference.close())
      assert_eq(host.views[2].text, Some((if second { other } else { first }).to_string()))
      assert_true(host.views[2].tinted)
      assert_true(host.views[1].rect == @layout.Rect::new(0, 0, width, height))
      assert_true(host.views[3].rect == @layout.Rect::new(width/2-80, height/2-10, 160, 56))
      assert_eq(host.candidate, 0)
      assert_eq(host.base, base)
      assert_eq(app.stat(0), 1)
      assert_eq(app.stat(1), inputs)
      assert_eq(app.stat(10), base)
      assert_eq(app.stat(14), 3)
      assert_eq(app.stat(15), 0)
      assert_eq(app.stat(16), 0)
      trace_recovery(host, "S3", second, i)
    }
    assert_true(host.close())
  }
}

///|
test "callbacks during an interrupted first frame survive rejection" {
  let host = fixture()
  let peer = fixture(generation=18)
  assert_true(peer.tick())
  let queued = Ref(false)
  assert_false(host.app.flush(host, bytes => host.apply(bytes, after_view=() => {
    queued.val = host.send(Press) && host.send(Cancel) && peer.send(Caption("A"))
    false
  })))
  assert_true(queued.val)
  assert_true(host.views.is_empty())
  assert_eq(host.base, 0)
  assert_false(host.send(Press))
  assert_true(host.tick())
  assert_eq(host.views[2].text, Some("1"))
  assert_eq(host.app.stat(1), 2)
  assert_eq(peer.views[2].text, Some("0"))
  assert_true(peer.tick())
  assert_eq(peer.views[2].text, Some("A"))
  assert_true(host.close())
  assert_true(peer.close())
}
