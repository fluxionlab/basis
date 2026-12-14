///|
test "distinct live tags across publication" {
  let mut fail_count = 0
  let mut total = 0
  for n in window_sizes {
    for scale in [2.0, 3.0] {
      for reject in [0, 2] {
        for moved in [false, true] {
          for focus in [false, true] {
            for changes in 0..<=2 {
              let app = mount(rt => editor_fixture_root(rt, n), 17, 320, 120, scale).unwrap()
              let host = Memory::new(app, (_, _) => abort("unexpected measure"))
              assert_true(host.tick())
              let a = host.editor_at(1).unwrap().tag
              let b = host.editor_at(2).unwrap().tag
              let state_a = { ..b_snapshot(4), text: "甲", focused: false, }
              let state_b = { ..b_snapshot(4), text: "乙", focused: focus, }
              assert_true(host.edit(Scroll(483)))
              for _ in 0..<reject {
                assert_false(app.flush(host, bytes => host.apply(bytes, accept=() => false)))
              }
              assert_true(app.flush(host, bytes => host.apply(bytes, accept=() => {
                host.edit(Snapshot(a, state_a)) &&
                  (changes == 0 || host.edit(Scroll(965))) &&
                  (!moved || host.edit(Move(a, 0))) &&
                  host.edit(Snapshot(b, state_b)) &&
                  host.edit(Snapshot(a, b_snapshot(2))) &&
                  (changes != 2 || host.edit(Scroll(61))) &&
                  !host.edit(Scroll(-1))
              })))
              assert_false(host.edit(Snapshot(a, { ..state_a, version:99, })))
              assert_false(host.edit(Move(b, 0)))
              assert_true(host.tick())
              let position = if changes == 2 { 61.0 } else if changes == 1 { 965.0 } else { 483.0 }
              assert_eq(host.editor_offset(), Some(position))
              let first = if changes == 2 { if moved { 1 } else { 2 } } else if changes == 1 { 21 } else { 11 }
              let first_ok = app.stat(40) == first
              let pinned = app.editor_snapshot(3) is Some((_, _, v)) && v == state_b
              assert_true(editor_fixture_action(app, 90))
              assert_true(host.edit(Scroll(0)) && host.tick())
              let row_a = host.editor_at(if moved { 0 } else { 1 }).unwrap()
              let row_b = host.editor_at(2).unwrap()
              let valid = first_ok && row_a.key == 2 && row_b.key == 3 &&
                row_a.tag != a && row_b.tag != b &&
                row_a.edit == state_a && row_b.edit == state_b &&
                pinned == (changes == 2 || focus)
              if !valid { fail_count += 1 }
              let work = host.editor_work()
              assert_true(host.tick())
              assert_eq(host.editor_work(), work)
              assert_true(editor_fixture_action(app, 90))
              assert_true(host.close() && host.is_drained())
              total += 1
            }
          }
        }
      }
    }
  }
  println("multi-key cases=\{total} failed=\{fail_count}")
  assert_eq(fail_count, 0)
}

///|
test "fresh and invalid scroll sequence around anchor correction" {
  let mut fail_count = 0
  let mut total = 0
  for n in window_sizes {
    for scale in [2.0, 3.0] {
      for reject in [0, 2] {
        for changes in 0..<=2 {
          let app = mount(rt => editor_fixture_root(rt, n), 17, 320, 120, scale).unwrap()
          let host = Memory::new(app, (_, _) => abort("unexpected measure"))
          assert_true(host.tick())
          let tag = host.editor_at(2).unwrap().tag
          assert_true(host.edit(Scroll(120)))
          assert_true(host.edit(Snapshot(tag, b_snapshot(1))) && host.tick())
          assert_true(editor_fixture_action(app, 101))
          for _ in 0..<reject {
            assert_false(app.flush(host, bytes => host.apply(bytes, accept=() => false)))
          }
          assert_true(app.flush(host, bytes => host.apply(bytes, accept=() => {
            (changes == 0 || host.edit(Scroll(61))) &&
              host.edit(Snapshot(tag, b_snapshot(2))) &&
              (changes != 2 || host.edit(Scroll(120))) &&
              host.edit(Snapshot(tag, b_snapshot(4))) &&
              !host.edit(Scroll(-1)) &&
              !host.edit(Move(tag, -1))
          })))
          assert_true(host.tick())
          let position = if changes == 2 { 120.0 } else if changes == 1 { 61.0 } else { 170.0 }
          let first = if changes == 2 { 2 } else if changes == 1 { 1 } else { 3 }
          let valid = host.editor_offset() == Some(position) && app.stat(40) == first &&
            app.editors.unwrap().window.unwrap().reported == position &&
            host.editors[tag].edit == b_snapshot(4)
          if !valid { fail_count += 1 }
          let work = host.editor_work()
          assert_true(host.tick())
          assert_eq(host.editor_work(), work)
          assert_true(editor_fixture_action(app, 90))
          assert_true(host.close() && host.is_drained())
          total += 1
        }
      }
    }
  }
  println("offset cases=\{total} failed=\{fail_count}")
  assert_eq(fail_count, 0)
}
