///|
/// Measure in eighths of a pixel, including both sides of the half- and
/// one-pixel boundaries. The target starts at an integer or a half pixel.
/// All widths are small so even an omitted span affects the content width.
test "physical floor on each axis precedes every cumulative edge" {
  let mut checked = 0
  for density in [2, 3] {
    let scale = density.to_double()
    for phase in [0, 4] {
      for units in [1, 3, 4, 5, 7, 8, 9, 12, 13] {
        let size = units.to_double() / (8 * scale)
        let app = mount(
          rt => {
            let column = editor_fixture_root(rt, 32)
            let fixture = window_fixtures.last().unwrap().1
            for k in 1..<=32 {
              let height = if k == 1 {
                48.0 + phase.to_double() / (8 * scale)
              } else if k == 2 {
                size
              } else {
                48.0
              }
              fixture.sizes[k] = (size, height)
            }
            column
          },
          17,
          320,
          120,
          scale,
        ).unwrap()
        let host = Memory::new(app, (_, _) => abort("measure"))
        assert_true(host.tick())
        let leading = 48 * density * 8 + phase
        let after = leading + units.max(8)
        let width = (units.max(8) + 4) / 8
        let end = (after + 4) / 8
        fn edge(k : Int32) -> Int32 {
          if k == 0 {
            0
          } else if k == 1 {
            (leading + 4) / 8
          } else {
            end + (k - 2) * 48 * density
          }
        }
        let total = edge(32)
        let px = fn(x : Double) { (x * scale).round().to_int() }
        for y in [0, (leading + 4) / 8, end, total - 120 * density, 0] {
          assert_true(host.edit(Scroll(y.to_double() / scale)) && host.tick())
          assert_true(editor_fixture_action(app, 90))
          let content = host.column.unwrap().content
          assert_eq((px(content.width()), px(content.height())), (width, total))
          assert_eq(px(host.editor_offset().unwrap()), y)
          let mut first = 0
          let mut last = 0
          for k in 1..<=32 {
            if edge(k - 1) < y + 120 * density && y < edge(k) {
              if first == 0 {
                first = k
              }
              last = k
            }
          }
          let start = (first - 1).max(1)
          assert_eq(app.stat(40), first)
          assert_eq(host.order.length(), (last + 1).min(32) - start + 1)
          for i, tag in host.order {
            let control = host.editors[tag]
            let k = start + i
            assert_eq(control.key, k)
            let rect = control.rect()
            assert_eq(px(rect.width()), width)
            assert_eq(
              (px(rect.y()), px(rect.height())),
              (edge(k - 1), edge(k) - edge(k - 1)),
            )
          }
          checked += 1
        }
        assert_eq(app.stat(34), 32)
        assert_true(host.close() && host.is_drained())
      }
    }
  }
  assert_eq(checked, 180)
  println("Physical floor frames=\{checked}")
}

///|
/// Changing density must read the original source values even if the
/// current floor is larger. Scroll events take precedence over anchoring.
test "retained supplies survive resize, rejected frame, branch, and repair" {
  let reads = Ref(0)
  let sizes : Map[Int32, (Double, Double)] = {
    1: (0.125, 0.125),
    3: (0.4, 0.4),
  }
  let item = fn(k) { EditorItem::{ key: k, text: "", } }
  let app = mount(
    rt => {
      let source = @delta.rx_list(rt, Array::makei(12, i => item(i + 1)))
      column()..windowed_editors(source, k => {
        reads.val += 1
        sizes.get(k).unwrap_or((320.0, 48.0))
      })
    },
    17,
    320,
    120,
    2,
  ).unwrap()
  let host = Memory::new(app, (_, _) => abort("measure"))
  let list = app.editors.unwrap()
  let source = list.source
  assert_true(host.tick() && host.edit(Scroll(13.5)) && host.tick())
  let first = host.editor_at(0).unwrap()
  let third = host.editor_at(2).unwrap()
  assert_eq(first.key, 1)
  assert_eq(third.key, 3)
  assert_eq(first.rect().height(), 0.5)
  assert_eq(third.rect().width(), 0.5)
  assert_true(host.resize(320, 120, 3))
  let rejected = Ref(0)
  assert_false(
    app.flush(host, bytes => {
      host.apply(bytes, accept=() => {
        rejected.val += 1
        false
      })
    }),
  )
  assert_eq(rejected.val, 1)
  assert_eq(first.rect().height(), 0.5)
  assert_true(host.tick() && host.tick())
  assert_eq(host.editor_offset(), Some(40.0 / 3))
  assert_eq(app.stat(40), 2)
  assert_eq(first.rect().height(), 1.0 / 3)
  assert_eq(third.rect().width(), 1.0 / 3)
  assert_eq(reads.val, 12)
  assert_true(host.resize(320, 120, 2) && host.tick())
  assert_eq(first.rect().height(), 0.5)
  assert_eq(host.editor_offset(), Some(13.5))
  assert_eq(reads.val, 12)
  // Reordering moves an accepted supply. Replacement, insertion and the
  // separate branch each introduce a fresh one.
  source.reposition(2, 0)
  assert_true(host.resize(320, 120, 3) && host.tick())
  assert_eq(reads.val, 12)
  assert_true(physical_equal(host.editor_at(0).unwrap(), first))
  assert_eq(host.editor_offset(), Some(41.0 / 3))
  sizes[13] = (0.125, 0.125)
  source.unshift(item(13))
  assert_true(host.tick())
  assert_eq(host.editor_offset(), Some(42.0 / 3))
  sizes[14] = (0.125, 0.125)
  assert_true(app.editor_branch(Some(item(14))) && host.tick())
  assert_true(
    host.resize(320, 120, 2) && host.edit(Scroll(1000)) && host.tick(),
  )
  let tail = host.editor_at(host.order.length() - 1).unwrap()
  assert_eq(tail.key, 14)
  assert_eq((tail.rect().width(), tail.rect().height()), (0.5, 0.5))
  assert_eq(reads.val, 14)
  assert_true(app.editor_branch(None) && host.tick())
  assert_false(host.editors.contains(tail.tag))
  source.replace_data([item(1), item(3)])
  assert_true(host.tick())
  assert_eq(host.column.unwrap().content.height(), 1)
  let replacement = host.reconnect(18, 320, 120, 3).unwrap()
  assert_true(replacement.tick())
  assert_eq(replacement.column.unwrap().content.height(), 2.0 / 3)
  assert_eq(reads.val, 16)
  assert_true(replacement.close() && replacement.is_drained())
}

///|
test "reject invalid source dimensions before applying the pixel minimum" {
  for
    bad in [
      0.0,
      -1.0,
      0x7ff8000000000000UL.reinterpret_as_double(),
      0x7ff0000000000000UL.reinterpret_as_double(),
    ] {
    for axis in [0, 1] {
      let size = Ref(if axis == 0 { (bad, 48.0) } else { (320.0, bad) })
      let build = fn(rt) {
        let source = @delta.rx_list(rt, [EditorItem::{ key: 1, text: "", }])
        column()..windowed_editors(source, _ => size.val)
      }
      assert_true(mount(build, 17, 320, 120, 2) is None)
      let invalid = size.val
      size.val = (320, 48)
      let app = mount(build, 17, 320, 120, 2).unwrap()
      let host = Memory::new(app, (_, _) => abort("measure"))
      assert_true(host.tick())
      let view = host.editor_at(0).unwrap()
      let source = app.editors.unwrap().source
      size.val = invalid
      source.set(0, source.peek_at(0).unwrap())
      assert_false(host.tick())
      assert_true(host.resize(320, 120, 3) && host.tick())
      assert_eq(view.rect().height(), 48)
      assert_eq(view.rect().width(), 320)
      size.val = (0.125, 0.125)
      source.set(0, source.peek_at(0).unwrap())
      assert_true(host.tick())
      assert_true(physical_equal(view, host.editor_at(0).unwrap()))
      assert_eq((view.rect().width(), view.rect().height()), (1.0 / 3, 1.0 / 3))
      assert_true(host.close() && host.is_drained())
    }
  }
}

///|
/// Regress both the initial/resize and the hidden-tail cases. The half-point
/// heights place the last row at a half-pixel origin on a 3x display.
test "a single narrow axis on first mount or tail entry never stalls a retry" {
  let mut cases = 0
  for size in [0.125, 0.25, 0.5] {
    for axis in [0, 1] {
      for n in window_sizes {
        for density in [2.0, 3.0] {
          let app = mount(
            rt => editor_fixture_root(rt, n),
            17,
            320,
            120,
            density,
          ).unwrap()
          let host = Memory::new(app, (_, _) => abort("measure"))
          let list = app.editors.unwrap()
          let fixture = window_fixture(list)
          assert_true(host.tick())
          fixture.sizes[n] = if axis == 0 { (size, 48.5) } else { (320, size) }
          list.source.set(n - 1, list.source.peek_at(n - 1).unwrap())
          assert_true(host.tick())
          let y = host.column.unwrap().content.height() - 120
          assert_true(host.edit(Scroll(y)) && host.tick() && host.tick())
          let row = host.editor_at(host.order.length() - 1).unwrap()
          assert_eq(row.key, n)
          let box = row.rect()
          assert_true(
            (box.width() * density).round() >= 1 &&
            (box.height() * density).round() >= 1,
          )
          assert_eq(
            ((box.y() + box.height() - y) * density).round(),
            120 * density,
          )
          assert_true(editor_fixture_action(app, 90))
          assert_true(host.close() && host.is_drained())
          cases += 1
        }
      }
      for k in [1, 3] {
        let app = mount(
          rt => {
            let column = editor_fixture_root(rt, 32)
            let fixture = window_fixtures.last().unwrap().1
            fixture.sizes[k] = if axis == 0 { (size, 48) } else { (320, size) }
            column
          },
          17,
          320,
          120,
          2,
        ).unwrap()
        let host = Memory::new(app, (_, _) => abort("measure"))
        for density in [2.0, 3.0, 2.0] {
          assert_true(
            host.resize(320, 120, density) && host.tick() && host.tick(),
          )
          assert_true(editor_fixture_action(app, 90))
        }
        let list = app.editors.unwrap()
        window_fixture(list).sizes.remove(k)
        list.source.set(k - 1, list.source.peek_at(k - 1).unwrap())
        assert_true(host.tick() && editor_fixture_action(app, 90))
        assert_true(host.close() && host.is_drained())
        cases += 1
      }
    }
  }
  assert_eq(cases, 48)
  println("Single-axis cases=\{cases}")
}
