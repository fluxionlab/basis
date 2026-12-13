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
