///|
let callbacks : Array[Event] = [
  Press,
  Cancel,
  Tint,
  Caption("B"),
  Rebind,
  Hide,
  Show,
  Reorder,
  RemoveButton,
  Share,
  RemoveLabel,
]

///|
/// A confirmed, fault-free replay gives a reference for the post-drain
/// display even when the first candidate rolled back and input changed it.
fn attach_fixture(
  second : Bool,
  generation : Int32,
  a : Int32,
  b : Int32,
) -> Memory raise {
  let old = fixture(second~, generation~)
  if a == 0 {
    return old
  }
  assert_true(old.tick() && old.send(callbacks[a - 1]))
  if b != 0 {
    assert_true(old.send(callbacks[b - 1]))
  }
  assert_true(old.tick())
  let next = old.reconnect(generation + 1, 320, 480, 2).unwrap()
  assert_true(old.is_drained())
  next
}

///|
test "FR-02 first attachment and rollback select only the active callback source" {
  for second in [false, true] {
    for row, (a, b, tag, label) in attachments {
      for interrupt in [false, true] {
        let mut accepted = 0
        let mut attempted = 0
        for i, event in callbacks {
          let h = attach_fixture(second, 17, a, b)
          let ref_host = attach_fixture(second, 19, a, b)
          assert_true(ref_host.tick())
          let app = h.app
          let base_seq = app.stat(1)
          let expect = match event {
            Press | Cancel => tag != 0
            Tint | Caption(_) => label == 1
            _ => true
          }
          let good = Ref(true)
          let sent = Ref(false)
          let ok = app.flush(h, bytes => {
            good.val = !h.send(Reorder) && !h.send(Press) && !h.send(Tint)
            let applied = h.apply(bytes, after_view=() => {
              if !sent.val {
                sent.val = true
                let seq = base_seq + 1
                let wrong = if tag == 3 { 7 } else { 3 }
                good.val = good.val &&
                  !h.tick() &&
                  !h.close() &&
                  !app.enqueue(
                    Event::Press.encode(h.generation, seq, button_tag=wrong),
                  ) &&
                  !app.enqueue(
                    event.encode(h.generation - 1, seq, button_tag=tag),
                  ) &&
                  !app.enqueue(
                    event.encode(ref_host.generation, seq, button_tag=tag),
                  ) &&
                  !app.enqueue(
                    event.encode(h.generation, seq + 1, button_tag=tag),
                  ) &&
                  h.send(event) == expect &&
                  !app.enqueue(event.encode(h.generation, seq, button_tag=tag))
              }
              !interrupt
            })
            if !applied {
              good.val = good.val && !h.send(Reorder)
            }
            applied
          })
          assert_true(sent.val && good.val)
          assert_eq(ok, !interrupt)
          let delta = if expect { 1 } else { 0 }
          assert_eq(app.stat(1), base_seq + delta)
          assert_eq(app.stat(16), delta)
          assert_eq(app.stat(10), if interrupt { 0 } else { 1 })
          assert_eq(h.base, app.stat(10))
          assert_eq(h.candidate, 0)
          assert_eq(h.measured, label)
          assert_eq(h.retired, 0)
          assert_eq(h.freed, 0)
          if interrupt {
            assert_true(
              h.views.is_empty() && h.order.is_empty() && h.shown == 0,
            )
            assert_false(h.send(Reorder))
          }
          if expect {
            assert_true(ref_host.send(event))
            accepted = accepted | (1 << (i + 1))
          }
          attempted = attempted | (1 << (i + 1))
          assert_true(h.tick() && ref_host.tick())
          assert_eq(app.stat(16), 0)
          assert_eq(app.stat(1), ref_host.app.stat(1))
          assert_eq(app.stat(0), 1)
          assert_true(
            app.confirmed == h.topology && h.topology == ref_host.topology,
          )
          assert_eq(h.order, ref_host.order)
          assert_eq(h.views.length(), ref_host.views.length())
          for slot, view in h.views {
            let target = ref_host.views[slot]
            if h.view(slot) is Some(_) {
              assert_true(view.rect == target.rect)
            }
            assert_eq(view.parent, target.parent)
            assert_eq(view.text, target.text)
            assert_eq(view.tinted, target.tinted)
          }
          assert_eq(h.shown, ref_host.shown)
          assert_eq(h.title, ref_host.title)
          assert_eq(h.freed, ref_host.freed)
          assert_eq(h.retired, ref_host.retired)
          let base = h.base
          assert_true(h.tick() && h.base == base)
          if h.topology.hidden {
            assert_true(h.send(Show) && ref_host.send(Show))
            assert_true(h.tick() && ref_host.tick())
            assert_true(h.views[3].rect == ref_host.views[3].rect)
          }
          assert_true(
            h.close() &&
            h.is_drained() &&
            ref_host.close() &&
            ref_host.is_drained(),
          )
        }
        let root = if second { 2 } else { 1 }
        let abort = if interrupt { 1 } else { 0 }
        println(
          "FR02 root=\{root} row=\{row} abort=\{abort} tried=\{attempted} accepted=\{accepted}",
        )
      }
    }
  }
}

///|
test "FR-02 ordinary updates keep the previous source through apply and switch on success only" {
  for second in [false, true] {
    let h = fixture(second~)
    let app = h.app
    assert_true(h.tick() && h.send(Rebind) && h.send(Reorder))
    let during = Ref(false)
    let after = Ref(false)
    assert_true(
      app.flush(h, bytes => {
        let ok = h.apply(bytes, after_view=() => {
          if !during.val {
            during.val = !app.enqueue(
                Event::Press.encode(h.generation, 3, button_tag=7),
              ) &&
              app.enqueue(Event::Press.encode(h.generation, 3))
          }
          true
        })
        after.val = !app.enqueue(Event::Press.encode(h.generation, 4)) &&
          app.enqueue(Event::Cancel.encode(h.generation, 4, button_tag=7))
        ok
      }),
    )
    assert_true(during.val && after.val && app.queued is [Press, Cancel])
    assert_eq(h.base, 2)
    assert_true(h.tick() && app.queued.is_empty())
    assert_eq(h.views[2].text, Some(if second { "12" } else { "1" }))
    assert_true(h.close() && h.is_drained())
  }
}
