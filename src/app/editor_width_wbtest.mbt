///|
test "unique widest row shrinks and regrows at every position" {
  let mut errors = 0
  for scale in [2.0, 3.0] {
    for (narrow, wide) in [(299.0, 320.0), (320.0, 350.0)] {
      let mut checks = 0
      let state = [0, 0, 0]
      for key in 1..<=32 {
        let app = mount(rt => editor_fixture_root(rt, 32), 17, 320, 120, scale).unwrap()
        let host = Memory::new(app, (_, _) => abort("unexpected shaping"))
        let list = app.editors.unwrap()
        let fixture = window_fixture(list)
        for k in 1..<=32 {
          fixture.sizes[k] = (
            if k == key {
              wide
            } else {
              narrow
            },
            if k % 2 == 1 {
              48
            } else {
              48.5
            },
          )
        }
        list.source.replace_data(list.source.peek_array())
        assert_true(host.tick())
        for y in [0.0, 61.0, 482.5, 1424.0] {
          assert_true(host.edit(Scroll(y)) && host.tick())
          for i, expected in [wide, narrow, wide] {
            if i != 0 {
              fixture.sizes[key] = (
                expected,
                if key % 2 == 1 {
                  48
                } else {
                  48.5
                },
              )
              list.source.set(key - 1, list.source.peek_at(key - 1).unwrap())
              assert_true(host.tick())
            }
            let ok = editor_fixture_action(app, 90)
            assert_eq(ok, host.column.unwrap().content.width() == expected)
            if !ok {
              state[i] += 1
            }
            checks += 1
          }
        }
        assert_true(host.close() && host.is_drained())
      }
      println(
        "scale=\{scale} narrow=\{narrow} wide=\{wide} checks=\{checks} cold failures before=\{state[0]} shrunk=\{state[1]} regrown=\{state[2]}",
      )
      errors += state[0] + state[1] + state[2]
    }
  }
  assert_eq(errors, 0)
}

///|
/// Compare every interval with an independent scan as pairs split and
/// merge, including tied maxima and lists short enough to have no gaps.
test "width ranges through push, pop, reorder, replacement and refusal" {
  let app = mount(rt => editor_fixture_root(rt, 32), 17, 320, 120, 3).unwrap()
  let host = Memory::new(app, (_, _) => abort("unexpected shaping"))
  let list = app.editors.unwrap()
  let w = list.window.unwrap()
  let fixture = window_fixture(list)
  let source = list.source
  let blank = fn(key) { EditorItem::{ key, text: "", } }
  let mut count = 0
  fn verify() -> Unit raise {
    assert_true(host.tick())
    assert_true(editor_fixture_action(app, 90))
    let all = source.peek_array()
    let mut widest = 0.0
    for a in 0..<all.length() {
      let mut width = 0.0
      for b in a..<all.length() {
        width = width.max(fixture.size(all[b].key).0)
        widest = widest.max(width)
        let before = w.width_reads
        assert_eq(w.max_width(a, b + 1), width)
        assert_true(w.width_reads - before <= 2 * (w.widths.length() + 1))
        count += 1
      }
    }
    assert_eq(host.column.unwrap().content.width(), (widest * 3).round() / 3)
  }
  source.clear()
  verify()
  for key in 1..<=33 {
    fixture.sizes[key] = (
      if key % 7 == 0 {
        350.5
      } else {
        280.0 + key.to_double()
      },
      48,
    )
    source.push(blank(key))
    verify()
  }
  assert_true(host.edit(Scroll(482.5)))
  verify()
  source.reposition(32, 3)
  verify()
  let all = source.peek_array()
  let current = w.width_updates
  fixture.sizes[33] = (400, 48)
  source.set(3, blank(33))
  source.set(4, blank(33))
  assert_false(host.tick())
  assert_eq(host.column.unwrap().content.width(), 1052.0 / 3)
  assert_eq(w.width_updates, current)
  source.set(4, all[4])
  verify()
  source.replace_data(all)
  verify()
  for _ in 0..<33 {
    ignore(source.pop())
    verify()
  }
  assert_true(host.close() && host.is_drained())
  assert_true(w.widths.is_empty())
  println("checked width ranges=\{count}")
}
