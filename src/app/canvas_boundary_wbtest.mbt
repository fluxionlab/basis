///|
/// Accepted / pending / refused / recovered × both ways to terminate ×
/// both marker centers. Probe the displayed ink before another tick.
test "canvas publication controls the next hit" {
  for state in 0..<4 {
    for terminal in [3, 4] {
      for y in [64, 48] {
        let app = mount(canvas, 1, 320, 480, 1).unwrap()
        let host = Memory::new(app, (_, _) => (0, 0, 0))
        let input = fn(kind : Int32, local_y : Int32) {
          host.canvas_input(7, kind, 96, 48 + local_y.to_double())
        }
        assert_true(host.tick())
        assert_eq(input(1, 80), 7)
        assert_eq(input(2, 64), 7)
        assert_true(host.tick())
        assert_eq(input(2, 48), 7)
        if state == 0 {
          assert_true(host.tick())
        } else if state >= 2 {
          assert_false(
            app.flush(
              host,
              bytes => host.apply(bytes, accept=() => false),
              structured=true,
            ),
          )
          if state == 3 {
            assert_true(host.tick())
          }
        }
        assert_eq(input(terminal, 48), 1)
        let ink = host.chart.unwrap()[256 * y + 64] == 0x1768EAFFU
        let flags = input(1, y)
        assert_eq(flags, if ink { 7 } else { 0 }, msg="displayed hit")
        assert_eq(app.stat(23), 48)
        let base = host.base
        assert_true(host.tick())
        assert_eq(app.stat(19), if ink { 1 } else { 0 })
        assert_eq(host.chart.unwrap()[256 * 48 + 64], 0x1768EAFFU)
        assert_eq(input(terminal, y), if ink { 1 } else { 0 })
        println(
          "ChartBounds hit \{state} \{terminal} \{y} \{base} \{flags} \{host.base}",
        )
        assert_true(host.close() && host.is_drained())
      }
    }
  }
}

///|
/// Same dimensions and densities for native and memory. Include both
/// viewport axes at quarter, half and one pixel and subpixel chart edges.
let chart_sizes : Array[(Double, Double, Double)] = [
  (0.125, 480.0, 2.0),
  (0.25, 480.0, 2.0),
  (0.5, 480.0, 2.0),
  (320.0, 480.0, 0.002),
  (320.0, 480.0, 1.0),
  (320.0, 0.125, 2.0),
  (320.0, 0.25, 2.0),
  (320.0, 0.5, 2.0),
  (600.0, 480.0, 0.003),
  (65536.0, 65536.0, 0.00001),
  (0.0078125, 500.0, 64.0),
  (320.0, 480.0, 0.001),
  (450.4, 480.0, 0.0072),
]

///|
test "canvas accepted geometry remains committable" {
  for mode in 0..<3 {
    for i, dims in chart_sizes {
      let (w, h, s) = dims
      let fresh = mode == 0
      let candidate = if fresh {
        mount(canvas, 1, w, h, s)
      } else {
        mount(canvas, 1, 320, 480, 1)
      }
      let mut accepted = 0
      let mut base = 0
      if candidate is Some(app) {
        let old = Memory::new(app, (_, _) => (0, 0, 0))
        if !fresh {
          assert_true(old.tick())
          assert_eq(old.canvas_input(7, 1, 96, 128), 7)
        }
        let next = match mode {
          1 => if old.resize(w, h, s) { Some(old) } else { None }
          2 => old.reconnect(2, w, h, s)
          _ => Some(old)
        }
        match next {
          Some(host) => {
            accepted = 1
            assert_true(host.tick() && host.tick(), msg="positive frame")
            let r = host.views[2].rect
            assert_true(r.width() * s >= 0.999999 && r.height() * s >= 0.999999)
            base = host.base
            if mode == 2 {
              assert_true(old.is_drained())
            }
            assert_true(host.close() && host.is_drained())
          }
          None => {
            assert_true(old.tick())
            assert_eq(old.canvas_input(7, 2, 96, 112), 7)
            assert_eq(old.canvas_input(7, 3, 96, 112), 1)
            assert_true(old.tick())
            assert_eq(old.chart.unwrap()[64 * 256 + 64], 0x1768EAFFU)
            base = old.base
            assert_true(old.close() && old.is_drained())
          }
        }
      }
      println("ChartBounds size \{mode} \{i} \{accepted} \{base}")
    }
  }
}

///|
test "canvas scroll follows only the confirmed range" {
  for h in [480, 560, 640, 820] {
    for initial in [32, 160] {
      for reject in [0, 1] {
        let app = mount(canvas, 1, 320, 480, 1).unwrap()
        let host = Memory::new(app, (_, _) => (0, 0, 0))
        assert_true(host.tick() && host.canvas_scroll(initial.to_double()))
        assert_true(host.resize(320, h.to_double(), 1))
        if reject == 1 && h != 480 {
          assert_false(
            app.flush(
              host,
              b => host.apply(b, accept=() => false),
              structured=true,
            ),
          )
          assert_true(host.canvas_scroll(160))
          assert_false(host.canvas_scroll(161))
          assert_true(host.canvas_scroll(initial.to_double()))
          assert_eq(host.canvas_input(7, 1, 96, 128 - initial.to_double()), 7)
          assert_eq(host.canvas_input(7, 3, 96, 128 - initial.to_double()), 1)
        }
        assert_true(host.tick())
        let bound = (640 - h).max(64)
        let expected = initial.min(bound)
        let actual = host.offset.unwrap().to_int()
        assert_eq(actual, expected, msg="confirmed offset")
        assert_false(host.canvas_scroll((bound + 1).to_double()))
        let flags = host.canvas_input(7, 1, 96, 128 - expected.to_double())
        assert_eq(flags, 7)
        println(
          "ChartBounds scroll \{h} \{initial} \{reject} \{actual} \{flags}",
        )
        assert_true(host.close() && host.is_drained())
      }
    }
  }
}

///|
/// From the same displayed state move both siblings, reject the pair,
/// hit the displayed red square again, and recover both in one batch.
test "board and chart share confirmation but retain separate capture and damage" {
  let app = mount(canvas, 1, 320, 480, 1).unwrap()
  let host = Memory::new(app, (_, _) => (0, 0, 0))
  assert_true(host.tick())
  assert_eq(app.canvas_input(1, BOARD_TAG, 0, 6, 0, 0), 1)
  assert_true(host.tick())
  let input = fn(tag : Int32, kind : Int32, x : Int32, y : Int32) {
    app.canvas_input(1, tag, 7, kind, x.to_double(), y.to_double())
  }
  assert_eq(input(CHART_TAG, 1, 64, 80), 7)
  assert_eq(input(BOARD_TAG, 1, 56, 64), 7)
  assert_eq(app.canvas_input(1, BOARD_TAG, 0, 8, 0, 0), -1)
  assert_eq(input(CHART_TAG, 2, 64, 48), 7)
  assert_eq(input(BOARD_TAG, 2, 176, 64), 7)
  assert_eq(input(CHART_TAG, 3, 64, 48), 5)
  assert_eq(input(BOARD_TAG, 3, 176, 64), 1)
  assert_false(app.flush(host, b => host.apply(b, accept=() => false)))
  assert_eq(host.base, 2)
  assert_eq(host.board.unwrap()[64 * 256 + 56], 0x80000080U)
  assert_eq(host.chart.unwrap()[80 * 256 + 64], 0x1768EAFFU)
  assert_eq(input(BOARD_TAG, 1, 176, 64), 0)
  assert_eq(input(BOARD_TAG, 4, 176, 64), 0)
  assert_eq(input(BOARD_TAG, 1, 56, 64), 7)
  assert_eq(input(BOARD_TAG, 4, 56, 64), 1)
  assert_true(host.tick())
  assert_eq(host.base, 3)
  assert_eq(host.board.unwrap()[64 * 256 + 56], 0U)
  assert_eq(host.board.unwrap()[64 * 256 + 176], 0x80000080U)
  assert_eq(host.chart.unwrap()[48 * 256 + 64], 0x1768EAFFU)
  assert_eq(input(BOARD_TAG, 1, 176, 64), 7)
  assert_true(host.close() && host.is_drained())
}

///|
/// A maximum-scale surface exceeds a single JS array's capacity. Painting
/// the middle of either surface must preserve the adjacent scanlines.
test "canvas maximum physical size and isolated scanlines" {
  let app = mount(canvas, 1, 65536, 65536, 64).unwrap()
  let host = Memory::new(app, (_, _) => (0, 0, 0))
  assert_true(host.tick())
  assert_eq(host.chart.unwrap().length(), 167772160)
  assert_eq(host.board.unwrap().length(), 167772160)
  assert_eq(app.canvas_input(1, BOARD_TAG, 0, 6, 0, 0), 1)
  assert_true(host.tick())
  let red = host.board.unwrap()
  let stride = 256 * 64
  let start = 48 * 64 * stride + 40 * 64
  assert_eq(red[start - stride], 0U)
  assert_eq(red[start], 0x80000080U)
  assert_eq(red[start + 48 * 64 * stride], 0U)
  assert_eq(app.canvas_input(1, BOARD_TAG, 0, 8, 0, 0), 1)
  assert_true(host.tick())
  assert_eq(host.board.unwrap()[start], 0U)
  assert_true(host.close() && host.is_drained())
}

///|
/// Captured terminal listeners deliberately leave a different capture
/// behind. Locus normally ends the original capture during dispatch.
test "E3 release residual capture before leaving and removing each pointer" {
  for tag in [CHART_TAG, BOARD_TAG] {
    for terminal in [3, 4] {
      let app = mount(canvas, 1, 320, 480, 1).unwrap()
      let host = Memory::new(app, (_, _) => (0, 0, 0))
      assert_true(host.tick())
      assert_eq(app.canvas_input(1, BOARD_TAG, 0, 6, 0, 0), 1)
      assert_true(host.tick())
      let chart = app.component.chart.unwrap()
      let (router, from, to) = if tag == CHART_TAG {
        (chart.router, chart.marker, chart.second)
      } else {
        (chart.board.router, chart.board.nodes[1], chart.board.nodes[2])
      }
      let received : Array[Int32] = []
      let handle = router.on(
        from,
        if terminal == 3 {
          Up
        } else {
          Cancel
        },
        ctx => {
          let event = ctx.event()
          if event.is_captured() &&
            router.set_pointer_capture(event.pointer_id(), to) {
            received.push(event.pointer_id())
          }
        },
        scope=app.owner,
      )
      let leave = router.on(
        from,
        Leave,
        ctx => received.push(-ctx.event().pointer_id()),
        scope=app.owner,
      )
      for id in [7, 11] {
        assert_eq(app.canvas_input(1, tag, id, 1, 64, 80), 7)
      }
      for id in [11, 7] {
        assert_eq(
          app.canvas_input(1, tag, id, terminal, 64, 80),
          if id == 11 {
            5
          } else {
            1
          },
          msg="residual capture",
        )
        assert_true(
          router.captured_node(id) is None && router.last_world_pos(id) is None,
        )
        assert_eq(
          router.diagnostics().active_pointers,
          if id == 11 {
            1
          } else {
            0
          },
        )
        assert_eq(app.canvas_input(1, tag, id, terminal, 64, 80), -1)
      }
      assert_eq(received, [11, -11, 7, -7])
      assert_true(router.off(handle) && router.off(leave))
      assert_true(host.close() && host.is_drained())
    }
  }
}

///|
test "E3 remove only on confirmation, retain a board capture across removal" {
  let app = mount(canvas, 1, 320, 480, 1).unwrap()
  let host = Memory::new(app, (_, _) => (0, 0, 0))
  assert_true(host.tick())
  let chart = app.component.chart.unwrap()
  assert_eq(app.canvas_input(1, BOARD_TAG, 0, 6, 0, 0), 1)
  assert_true(host.tick())
  assert_eq(app.canvas_input(1, BOARD_TAG, 7, 1, 56, 64), 7)
  let ends : Array[Int32] = []
  for node in [chart.marker, chart.second] {
    for kind in [@locus.PointerEventKind::Cancel, Leave] {
      assert_true(
        chart.router
        .on(
          node,
          kind,
          ctx => {
            let id = ctx.event().pointer_id()
            ends.push(if kind == Cancel { id } else { -id })
          },
          scope=app.owner,
        )
        .is_valid(),
      )
    }
  }
  assert_eq(app.canvas_input(1, CHART_TAG, 7, 1, 64, 80), 7)
  assert_eq(app.canvas_input(1, CHART_TAG, 11, 1, 192, 80), 7)
  assert_eq(app.canvas_input(1, CHART_TAG, 0, 12, 0, 0), 1)
  assert_eq(app.canvas_input(1, CHART_TAG, 0, 12, 0, 0), -1)
  assert_false(app.flush(host, data => host.apply(data, accept=() => false)))
  assert_eq(app.stat(19), 3)
  assert_eq(host.order, [2, 3])
  assert_true(ends.is_empty())
  assert_true(host.tick())
  assert_eq(host.order, [3])
  assert_eq(app.stat(19), 1)
  assert_eq(ends, [7, -7, 11, -11])
  assert_true(
    chart.router.diagnostics().is_strictly_clean() &&
    chart.scene.diagnostics().is_strictly_clean(),
  )
  assert_eq(app.canvas_input(1, CHART_TAG, 7, 1, 64, 80), -1)
  assert_eq(app.canvas_input(1, CHART_TAG, 1, 10, 0, 16), -1)
  assert_eq(app.canvas_input(1, BOARD_TAG, 7, 2, 64, 64), 7)
  assert_eq(app.canvas_input(1, BOARD_TAG, 7, 3, 64, 64), 1)
  assert_true(host.tick())
  assert_eq(app.stat(33), 48)
  assert_true(host.resize(352, 480, 2) && host.tick())
  assert_eq(host.views[3].rect, @layout.Rect::new(48, 304, 256, 160))
  let next = host.reconnect(2, 320, 480, 1).unwrap()
  assert_true(next.tick())
  assert_eq(next.order, [3])
  assert_true(next.canvas_scroll(32))
  assert_eq(next.local_input(BOARD_TAG, 7, 1, 96, 336), 7)
  assert_true(next.close() && next.is_drained() && host.is_drained())
}

///|
test "E3 accessibility targets only confirmed tools and horizontal or vertical steps" {
  let app = mount(canvas, 1, 320, 480, 1).unwrap()
  let host = Memory::new(app, (_, _) => (0, 0, 0))
  assert_true(host.tick())
  let adjust = fn(i : Int32, x : Double, y : Double) {
    app.canvas_input(1, BOARD_TAG, i, 10, x, y)
  }
  for i in [1, 2] {
    assert_eq(app.canvas_input(1, CHART_TAG, i, 10, 0, 16), 1)
    assert_eq(app.canvas_input(1, BOARD_TAG, 0, i + 5, 0, 0), 1)
    assert_eq(adjust(i, 8, 0), -1)
  }
  assert_false(app.flush(host, _ => false))
  assert_eq(adjust(1, 8, 0), -1)
  assert_eq(app.stat(33), -1)
  assert_true(host.tick())
  assert_eq(app.stat(23), 96)
  assert_eq(app.stat(31), 96)
  for i in [1, 2] {
    let field = i * 2 + 31
    let x = app.stat(field)
    let y = app.stat(field + 1)
    for (dx, dy) in [(8, 0), (0, -8), (-8, 0), (0, 8)] {
      let a = app.stat(field)
      let b = app.stat(field + 1)
      assert_eq(adjust(i, dx.to_double(), dy.to_double()), 1)
      assert_true(host.tick())
      assert_eq(app.stat(field), a + dx)
      assert_eq(app.stat(field + 1), b + dy)
    }
    assert_eq(app.stat(field), x)
    assert_eq(app.stat(field + 1), y)
    assert_eq(adjust(i, 8, 8), -1)
    assert_eq(adjust(i, 0, 0), -1)
    assert_eq(app.canvas_input(1, BOARD_TAG, i, 11, 0, 0), 1)
    assert_eq(adjust(i, 8, 0), -1)
    assert_true(host.tick())
    assert_eq(app.stat(field), -1)
  }
  for id in [0, 3, 2147483647] {
    assert_eq(adjust(id, 8, 0), -1)
    assert_eq(app.canvas_input(1, CHART_TAG, id, 10, 0, 16), -1)
    assert_eq(app.canvas_input(1, BOARD_TAG, id, 11, 0, 0), -1)
  }
  for
    (tag, kind, x, y) in [
      (CHART_TAG, 10, 16.0, 0.0),
      (CHART_TAG, 11, 0, 0),
      (BOARD_TAG, 12, 0, 0),
      (CHART_TAG, 12, 1, 1),
      (BOARD_TAG, 10, 16, 0),
      (CHART_TAG, 13, 0, 0),
    ] {
    assert_eq(app.canvas_input(1, tag, 1, kind, x, y), -1)
  }
  assert_true(host.close() && host.is_drained())
}

///|
test "caption callbacks are scoped to the owner including rejection and an unlabelled replacement" {
  for stage in 0..<4 {
    let app = mount(canvas, 1, 320, 480, 1).unwrap()
    let h = Memory::new(app, (_, _) => (16, 20, 16))
    assert_eq(app.canvas_input(1, CHART_TAG, 0, 13, 0, 0), 1)
    assert_false(app.flush(h, bytes => h.apply(bytes)))
    assert_true(h.tick())
    assert_false(app.dispose(h))
    assert_false(app.reconnect(h, 2, 320, 480, 1))
    let a = h.pool[1]
    let finish = h.begin_draw(4).unwrap()
    assert_eq(app.canvas_input(1, CAPTION_TAG, 0, 15, 0, 0), 1)
    assert_false(
      app.flush(h, bytes => h.apply(bytes, accept=() => false), canvas_lease=v => {
        h.chart_hold(v)
      }),
    )
    assert_true(
      a.tree && a.graph && h.shown == 1 && h.candidate == 0 && h.freed == 0,
    )
    if stage > 0 {
      assert_true(h.tick())
      assert_true(!a.tree && a.graph && h.shown == 0 && h.freed == 0)
      assert_eq(app.canvas_input(1, CAPTION_TAG, 0, 16, 0, 0), -1)
    }
    if stage == 2 {
      assert_eq(app.canvas_input(1, CHART_TAG, 0, 12, 0, 0), 1)
      assert_false(
        app.flush(h, bytes => h.apply(bytes, accept=() => false), canvas_lease=v => {
          h.chart_hold(v)
        }),
      )
      assert_true(a.graph && h.chart is Some(_))
    }
    if stage == 3 {
      let fresh = h.reconnect(2, 320, 480, 1).unwrap()
      assert_true(fresh.tick())
      assert_true(!fresh.views.contains(4) && fresh.shown == 0)
      assert_true(!fresh.pool[1].tree && fresh.pool[1].graph)
      assert_false(physical_equal(fresh.pool[1], a))
      check_shared_ink(fresh)
      assert_true(fresh.close() && fresh.is_drained())
    } else {
      assert_true(h.close())
    }
    assert_true(!a.tree && !a.graph && h.freed == 0 && a.draws == 1)
    assert_true(finish() && h.freed == 1 && h.is_drained())
  }
}

///|
test "shared captions preserve accepted geometry and graph-only density changes" {
  for (w, h, s) in chart_sizes {
    guard mount(canvas, 1, w, h, s) is Some(app) else { continue }
    let host = Memory::new(app, (_, _) => (16, 20, 16))
    assert_eq(app.canvas_input(1, CHART_TAG, 0, 13, 0, 0), 1)
    assert_true(host.tick(), msg="caption initial \{w}x\{h} at \{s}")
    assert_true(host.resize(320, 480, 1) && host.tick())
    assert_true(host.shown > 0 && host.pool[host.shown].graph)
    let old = host.begin_draw(4).unwrap()
    assert_eq(app.canvas_input(1, CAPTION_TAG, 0, 15, 0, 0), 1)
    assert_true(host.tick())
    let measured = host.measured
    assert_true(host.resize(320, 480, 2) && host.tick())
    assert_true(
      host.measured > measured && host.shown == 0 && !host.views.contains(4),
    )
    assert_true(host.close() && old() && host.is_drained())
  }
}

///|
/// A fresh attachment must use its own pixel grid, even when recovering
/// the graph after the native label has already gone.
test "caption pool replacements use the new width and density" {
  for (w, h, s) in chart_sizes {
    let expected = mount(canvas, 1, w, h, s)
    let valid = expected is Some(_)
    if expected is Some(fresh) {
      let host = Memory::new(fresh, (_, _) => (16, 20, 16))
      assert_true(host.close())
    }
    for hidden in [false, true] {
      let app = mount(canvas, 1, 320, 480, 1).unwrap()
      let old = Memory::new(app, (_, _) => (16, 20, 16))
      assert_eq(app.canvas_input(1, CHART_TAG, 0, 13, 0, 0), 1)
      assert_true(old.tick())
      let done = old.begin_draw(4).unwrap()
      if hidden {
        assert_eq(app.canvas_input(1, CAPTION_TAG, 0, 15, 0, 0), 1)
        assert_true(old.tick())
      }
      let next = old.reconnect(2, w, h, s)
      assert_eq(next is Some(_), valid)
      if next is Some(owner) {
        assert_true(owner.tick(), msg="caption replacement \{w}x\{h} at \{s}")
        assert_true(owner.tick() && owner.pool[1].graph)
        assert_eq(owner.views.contains(4), !hidden)
        assert_eq(owner.pool[1].tree, !hidden)
        assert_false(physical_equal(old.pool[1], owner.pool[1]))
        assert_true(owner.close() && owner.is_drained())
      } else {
        assert_true(old.tick() && old.close())
      }
      assert_true(old.freed == 0 && done() && old.is_drained())
    }
  }
}

///|
/// First scale, then the scale after the viewport change. Rows 1 and 2
/// straddle the point where the original right edge at 48 leaves the page.
let caption_grids : Array[(Double, Double, Double)] = [
  (48, 1, 1),
  (47.5, 1, 1),
  (47.49, 1, 1),
  (32, 1, 1),
  (0.25, 2, 2),
  (0.25, 1, 2),
  (0.125, 2, 2),
]

///|
/// The visible caption on a fresh host is the geometry and raster oracle.
/// Detaching only the label must preserve the same graph at the new width.
test "caption grid after detaching, refusing or rebinding a label" {
  for mode in 0..<5 {
    for row, input in caption_grids {
      let (width, scale, next) = input
      let app = mount(canvas, 1, 320, 480, scale).unwrap()
      let h = Memory::new(app, (_, _) => (16, 20, 16))
      assert_eq(app.canvas_input(1, CHART_TAG, 0, 13, 0, 0), 1)
      assert_true(h.tick())
      let draw = h.begin_draw(4).unwrap()
      let a = h.pool[1]
      if mode == 4 {
        assert_eq(app.canvas_input(1, CAPTION_TAG, 0, 14, 0, 0), 1)
        assert_true(h.tick())
      }
      if mode != 0 {
        let tag = if mode == 4 { 131076 } else { CAPTION_TAG }
        assert_eq(app.canvas_input(1, tag, 0, 15, 0, 0), 1)
        if mode == 3 {
          assert_false(
            app.flush(h, b => h.apply(b, accept=() => false), canvas_lease=v => {
              h.chart_hold(v)
            }),
          )
          assert_true(a.tree && a.graph && h.shown == 1)
        }
        if mode != 2 {
          assert_true(h.tick())
        }
      }
      let base = h.base
      let measured = h.measured
      let valid = width * next >= 0.5
      assert_eq(h.resize(width, 480, next), valid)
      assert_eq(h.base, base)
      let w = if valid { width } else { 320.0 }
      let s = if valid { next } else { scale }
      let cold = Memory::new(mount(canvas, 2, w, 480, s).unwrap(), (_, _) => {
        (16, 20, 16)
      })
      assert_eq(cold.app.canvas_input(2, CHART_TAG, 0, 13, 0, 0), 1)
      assert_true(cold.tick())
      let box = cold.views[4].rect
      let ok = app.flush(
        h,
        b => {
          if word(b, 40) != (if mode == 0 { word(b, 36) } else { 0 }) ||
            number(b, 48) != box.x() ||
            number(b, 56) != box.y() ||
            number(b, 64) != box.width() ||
            number(b, 72) != box.height() {
            return false
          }
          h.apply(b)
        },
        structured=true,
        canvas_lease=v => h.chart_hold(v),
      )
      assert_true(ok, msg="grid mode=\{mode} row=\{row}")
      assert_true(h.tick())
      assert_eq(h.base, base + (if valid || mode == 2 { 1 } else { 0 }))
      assert_eq(h.views.contains(4), mode == 0)
      assert_true(h.pool.values().any(p => p.graph && p.text == "甲"))
      if scale == s && (mode == 1 || mode >= 3) {
        assert_eq(h.measured, measured)
        assert_true(a.graph)
      }
      for (image, cold_image) in [(h.chart, cold.chart), (h.board, cold.board)] {
        let got = image.unwrap()
        let want = cold_image.unwrap()
        assert_eq(got.width, want.width)
        assert_eq(got.rows.length(), want.rows.length())
        for y, line in got.rows {
          assert_eq(line, want.rows[y])
        }
      }
      assert_true(cold.close() && cold.is_drained())
      assert_true(physical_equal(a, h.pool[1]) && a.draws == 1)
      assert_true(h.close() && !h.is_drained() && draw() && h.is_drained())
      println("ChartBounds caption \{mode} \{row} \{h.base}")
    }
  }
}

///|
priv struct CaptionMeasure {
  preview : Bool
  id : UInt64
  mut calls : Int32
  released : Array[UInt64]
}

///|
impl @layout.TextMeasurer for CaptionMeasure with fn measure(
  self,
  text,
  _,
  _,
  _,
) {
  let id = if self.preview && text == "甲" {
    7UL
  } else {
    self.calls += 1
    if self.calls == 1 {
      self.id
    } else {
      9UL
    }
  }
  @layout.TextMeasureResult::new(
    size=@layout.Size::new(16, 20),
    first_baseline=16,
    line_count=1,
    shaped_text_id=@layout.ShapedTextId::from_u64(id),
  )
}

///|
impl @layout.TextMeasurer for CaptionMeasure with fn release(self, id) {
  self.released.push(id.to_u64())
}

///|
test "caption measurement owners return nonempty IDs without narrowing" {
  for preview in [true, false] {
    for retry in [false, true] {
      for
        id in [
          0UL, 1UL, 2147483647UL, 2147483648UL, 4294967297UL, 18446744073709551615UL,
        ] {
        let m : CaptionMeasure = { preview, id, calls: 0, released: [], }
        let app = mount(canvas, 1, 320, 480, 1).unwrap()
        let held : Array[Int32] = []
        let lease = fn(v : Int32) { held.push(v) }
        let commits = Ref(0)
        let submit = fn(_ : Bytes) {
          commits.val += 1
          true
        }
        assert_eq(app.canvas_input(1, CHART_TAG, 0, 13, 0, 0), 1)
        if preview {
          assert_true(app.flush(m, submit, canvas_lease=lease))
          assert_eq(app.canvas_input(1, CAPTION_TAG, 0, 14, 0, 0), 1)
        }
        let valid = id == 1UL || id == 2147483647UL
        let before = commits.val
        assert_eq(app.flush(m, submit, canvas_lease=lease), valid)
        assert_eq(commits.val, before + (if valid { 1 } else { 0 }))
        if !valid {
          assert_eq(held, if preview { [7] } else { [] })
        }
        let expected : Array[UInt64] = if id == 0UL { [] } else { [id] }
        if preview {
          assert_eq(m.released, expected)
        }
        if retry {
          assert_true(app.flush(m, submit, canvas_lease=lease))
          assert_eq(commits.val, before + 1)
          if !valid {
            expected.push(9UL)
          }
        }
        assert_true(app.dispose(m, canvas_lease=lease))
        if preview {
          expected.push(7UL)
        }
        assert_eq(m.released, expected)
        let graph : Array[Int32] = if preview { [7] } else { [] }
        if valid || retry {
          let key = if valid { id.to_int() } else { 9 }
          graph.push(key)
          graph.push(-key)
        }
        if preview {
          graph.push(-7)
        }
        assert_eq(held, graph)
      }
    }
  }
}
