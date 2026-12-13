///|
#alias("_[_]")
fn MemorySurface::pixel(self : MemorySurface, index : Int32) -> UInt32 {
  self.rows[index / self.width][index % self.width]
}

///|
fn MemorySurface::length(self : MemorySurface) -> Int32 {
  self.width * self.rows.length()
}

///|
fn MemorySurface::copy(self : MemorySurface) -> MemorySurface {
  { ..self, rows: self.rows.copy(), }
}

///|
/// Shared replay (kind, pointer, x, y, tick). 0 is idle, -1 scrolls.
/// Tick 0 keeps a group open, 1 accepts and 2 rejects the candidate.
let canvas_e1 : Array[(Int32, Int32, Int32, Int32, Int32)] = [
  (0, 0, 0, 0, 1),
  (0, 0, 0, 0, 1),
  (1, 7, 64, 80, 1),
  (2, 7, 64, 64, 1),
  (2, 7, 64, 48, 2),
  (0, 0, 0, 0, 1),
  (3, 7, 64, 48, 1),
  (0, 0, 0, 0, 1),
  (1, 7, 64, 48, 0),
  (4, 7, 64, 48, 1),
  (-1, 0, 0, 32, 1),
  (-1, 0, 0, 0, 1),
]

///|
/// Independent full raster for this fixed scene. Never consult the list or
/// scene graph to obtain the expected ink, position or damage.
fn chart_reference(x : Int32, y : Int32, shown : Int32) -> UInt32 {
  if x >= 52 && x < 76 && y >= shown - 12 && y < shown + 12 {
    0x1768EAFFU
  } else if x >= 62 && x < 66 && y >= 8 && y < 152 {
    0x93ABC9FFU
  } else {
    0xEAF1FAFFU
  }
}

///|
test "CanvasE1 chart confirmation, synchronous routing and scroll" {
  let app = mount(canvas, 1, 320, 480, 1).unwrap()
  let host = Memory::new(app, (_, _) => (0, 0, 0))
  let mut step = 0
  for row in canvas_e1 {
    let (kind, id, x, y, tick) = row
    if kind > 0 {
      let r = host.views[2].rect
      let flags = host.canvas_input(
        id,
        kind,
        r.x() + x.to_double(),
        r.y() + y.to_double() - host.offset.unwrap(),
      )
      println(
        "CanvasE1 input \{step} \{id} \{kind} \{x} \{y} \{flags} \{app.stat(18)} \{app.stat(19)} \{app.stat(23+kind)}",
      )
      assert_eq(flags, if kind <= 2 { 7 } else { 1 })
    } else if kind == -1 {
      assert_true(host.canvas_scroll(y.to_double()))
    }
    if tick == 0 {
      continue
    }
    let calls = Ref(0)
    let ok = app.flush(
      host,
      bytes => {
        calls.val += 1
        let words = Array::makei(bytes.length() / 4, i => {
          word(bytes, i * 4).to_string()
        }).join(",")
        println("CanvasE1 packet \{step} \{words}")
        host.apply(bytes, accept=() => tick != 2)
      },
      structured=true,
    )
    assert_eq(ok, tick != 2)
    assert_true(calls.val <= 1)
    let pixels = host.chart.unwrap()
    let mut top = -1
    for j in 0..<160 {
      if pixels[256 * j + 64] == 0x1768EAFFU {
        top = j
        break
      }
    }
    let shown = top + 12
    for i in 0..<pixels.length() {
      let pixel = pixels[i]
      assert_eq(pixel, chart_reference(i % 256, i / 256, shown))
    }
    let r = host.views[2].rect
    let offset = host.offset.unwrap().to_int()
    let screen = r.y().to_int() + shown - offset
    assert_eq(host.order, [2, 3])
    assert_eq(host.views[2].parent, 1)
    assert_eq(host.views[1].rect.height(), 640.0)
    let stats = Array::makei(31, i => app.stat(i).to_string()).join(",")
    println(
      "CanvasE1 frame \{step} \{calls.val} \{host.base} \{shown} \{offset} \{screen} \{host.measured} \{stats}",
    )
    step += 1
  }
  assert_true(host.close() && host.is_drained())
  assert_eq(host.canvas_input(7, 1, 64, 48), -1)
  for field in [11, 12, 13, 14, 15, 16, 18, 19, 20, 21, 22, 28] {
    assert_eq(app.stat(field), 0)
  }
  println("CanvasE1 exit \{step} clean=1")
}

///|
/// Mutate individual bytes in the same first frame in both hosts. Covers
/// frame identity and size, stale binding, geometry, LCDS header, damage,
/// op lengths, solid paint, non-translation and unbalanced stack.
let canvas_faults : Array[(Int32, Int32)] = [
  (0, 0),
  (4, 1),
  (8, 1),
  (12, 2),
  (16, 2),
  (20, 1),
  (24, 1),
  (28, 40),
  (34, 0),
  (36, 0),
  (47, 0),
  (55, 0),
  (79, 255),
  (95, 255),
  (96, 0),
  (100, 0),
  (104, 65),
  (108, 193),
  (112, 0),
  (116, 1),
  (143, 0),
  (156, 8),
  (192, 0),
  (196, 1),
  (231, 64),
  (247, 64),
  (512, 1),
  (520, 2),
  (522, 0),
  (524, 55),
  (535, 0),
  (583, 0),
  (592, 0),
  (596, 1),
]

///|
test "CanvasE1 malformed frames and stale input never reach the host" {
  let app = mount(canvas, 1, 320, 480, 1).unwrap()
  let host = Memory::new(app, (_, _) => (0, 0, 0))
  let candidate = Ref(b"")
  assert_false(
    app.flush(host, data => {
      candidate.val = data
      false
    }),
  )
  let bytes = candidate.val
  assert_eq(bytes.length(), 640)
  let mut faults = 0
  for pair in canvas_faults {
    let (offset, bad) = pair
    let patch = bytes.to_array()
    patch[offset] = bad.to_byte()
    assert_false(host.apply(Bytes::from_array(patch)), msg="fault at \{offset}")
    faults += 1
  }
  let mut rejected = 0
  for opcode in 0..<=18 {
    if opcode == 1 || opcode == 2 || opcode == 9 {
      continue
    }
    let patch = bytes.to_array()
    patch[152] = opcode.to_byte()
    assert_false(host.apply(Bytes::from_array(patch)))
    rejected = rejected | (1 << opcode)
  }
  // A valid but unsupported balanced clip must also be refused.
  let clipped = @locus.DisplayFrame::from_parts([chart_viewport], [
    @locus.RenderOp::push_clip_rect(chart_viewport),
    @locus.RenderOp::pop_clip(),
  ])
  assert_false(
    host.apply(
      app.component.chart
      .unwrap()
      .packet(app, [
        (
          CHART_TAG,
          app.component.chart.unwrap().frame,
          @locus.encode_frame(clipped),
        ),
        (
          BOARD_TAG,
          app.component.chart.unwrap().board.frame,
          bytes[584:].to_owned(),
        ),
      ]),
    ),
  )
  assert_true(host.chart is None && host.views.is_empty() && host.base == 0)
  assert_true(host.tick())
  assert_false(host.apply(bytes))
  let mut bad_inputs = 0
  for
    result in [
      app.canvas_input(2, CHART_TAG, 7, 1, 64, 80),
      app.canvas_input(1, 2, 7, 1, 64, 80),
      app.canvas_input(1, CHART_TAG, -1, 1, 64, 80),
      app.canvas_input(1, CHART_TAG, 7, 5, 64, 80),
      app.canvas_input(1, CHART_TAG, 7, 1, 0.0 / 0.0, 80),
      app.canvas_input(1, CHART_TAG, 7, 2, 64, 80),
      app.canvas_input(1, CHART_TAG, 7, 3, 64, 80),
      app.canvas_input(1, CHART_TAG, 7, 4, 64, 80),
      app.canvas_input(1, BOARD_TAG, 0, 10, 0, 0),
      app.canvas_input(1, BOARD_TAG, 1, 6, 0, 0),
      app.canvas_input(1, BOARD_TAG, 0, 9, 0, 1),
      app.canvas_input(1, BOARD_TAG, 7, 3, 0, 1),
      app.canvas_input(1, CHART_TAG, 0, 5, 0, 0),
    ] {
    assert_eq(result, -1)
    bad_inputs += 1
  }
  assert_eq(app.stat(17), 0)
  assert_eq(app.canvas_input(1, CHART_TAG, 7, 1, 64, 80), 7)
  assert_eq(app.canvas_input(1, CHART_TAG, 7, 1, 64, 80), -1)
  assert_true(host.close() && host.is_drained())
  assert_eq(app.stat(27), 1)
  println(
    "CanvasE1 invalid \{faults} \{rejected} \{bad_inputs} clip=1 replay=1 duplicate=1",
  )
}

///|
/// Board actions 5–8 add grey/red/blue and undo. -2 doubles the device
/// scale, 9 loses the board. All other codes have the E1 meaning.
let canvas_e2 : Array[(Int32, Int32, Int32, Int32, Int32)] = [
  (0, 0, 0, 0, 1),
  (5, 0, 0, 0, 1),
  (6, 0, 0, 0, 1),
  (7, 0, 0, 0, 1),
  (1, 7, 56, 64, 0),
  (2, 7, 64, 64, 0),
  (3, 7, 64, 64, 1),
  (1, 7, 104, 96, 0),
  (2, 7, 216, 96, 0),
  (3, 7, 216, 96, 1),
  (-2, 0, 0, 0, 1),
  (9, 0, 0, 0, 1),
  (8, 0, 0, 0, 1),
  (8, 0, 0, 0, 1),
  (8, 0, 0, 0, 1),
  (0, 0, 0, 0, 1),
  (6, 0, 0, 0, 1),
]

///|
/// Frozen cold raster in premultiplied RGBA. Channel values are independent
/// of the host's blend implementation.
fn board_reference(step : Int32, x : Int32, y : Int32) -> UInt32 {
  let red = if step >= 4 && step < 9 { 48 } else { 40 }
  let blue = if step >= 5 { 176 } else { 64 }
  let r = x >= red && x < red + 48 && y >= 48 && y < 96
  let b = x >= blue && x < blue + 48 && y >= 64 && y < 112
  if step == 12 && r {
    return 0x80000080U
  }
  if step < 1 || step >= 10 || x < 8 || x >= 248 || y < 16 || y >= 144 {
    return 0U
  }
  if step >= 3 && step <= 7 && b {
    if r {
      0x6020A0FFU
    } else {
      0x4040C0FFU
    }
  } else if step >= 2 && step <= 8 && r {
    0xC04040FFU
  } else {
    0x808080FFU
  }
}

///|
test "CanvasE2 independent chart and board pixels" {
  let app = mount(canvas, 1, 320, 480, 1).unwrap()
  let host = Memory::new(app, (_, _) => (0, 0, 0))
  let mut step = 0
  for (kind, id, x, y, tick) in canvas_e2 {
    if kind == -2 {
      assert_true(host.resize(320, 480, 2))
    } else if kind > 0 {
      let flags = if kind >= 5 {
        if kind == 9 {
          host.board = None
        }
        app.canvas_input(1, BOARD_TAG, id, kind, 0, 0)
      } else {
        host.local_input(
          BOARD_TAG,
          id,
          kind,
          32 + x.to_double(),
          304 + y.to_double(),
        )
      }
      println(
        "CanvasE2 input \{step} \{id} \{kind} \{x} \{y} \{flags} \{app.stat(18)} \{app.stat(19)}",
      )
      assert_eq(flags, if kind <= 2 { 7 } else { 1 })
    }
    if tick == 0 {
      continue
    }
    let calls = Ref(0)
    assert_true(
      app.flush(
        host,
        bytes => {
          calls.val += 1
          let words = Array::makei(bytes.length() / 4, i => {
            word(bytes, i * 4).to_string()
          }).join(",")
          println("CanvasE2 packet \{step} \{words}")
          if step == 4 {
            let frame = @locus.decode_frame(bytes[96:].to_owned()).unwrap()
            guard frame.damage_rects().length() == 1 else { return false }
            let split = @locus.DisplayFrame::from_parts(
              [
                @locus.Rect::new(40, 48, 48, 48),
                @locus.Rect::new(48, 48, 48, 48),
              ],
              frame.ops(),
            )
            let update = decode_surface(bytes[32:].to_owned()).unwrap()
            let copy = host.board.unwrap().copy()
            paint_surface(copy, { ..update, damage: split.damage_rects(), })
            guard host.apply(bytes) else { return false }
            return copy.rows == host.board.unwrap().rows
          }
          host.apply(bytes)
        },
        structured=true,
      ),
      msg="submit \{step}",
    )
    let s = if step >= 6 { 2 } else { 1 }
    let board = host.board.unwrap()
    let chart = host.chart.unwrap()
    assert_eq(host.order, [2, 3])
    assert_eq(host.views[3].parent, 1)
    assert_eq(host.views[3].rect, @layout.Rect::new(32, 304, 256, 160))
    assert_eq(board.length(), 256 * 160 * s * s)
    assert_eq(chart.length(), board.length())
    for i in 0..<board.length() {
      let pixel = board[i]
      let px = i / s % 256
      let py = i / (256 * s * s)
      let expected = board_reference(step, px, py)
      if pixel != expected {
        assert_eq(pixel, expected, msg="board \{step} at \{px} \{py}")
      }
      assert_eq(chart[i], chart_reference(px, py, 80))
    }
    let stats = Array::makei(31, i => app.stat(i).to_string()).join(",")
    println(
      "CanvasE2 frame \{step} \{calls.val} \{host.base} \{host.measured} \{stats} \{board.length()}",
    )
    step += 1
  }
  assert_true(host.close() && host.is_drained())
  for field in [11, 12, 13, 14, 15, 16, 18, 19, 20, 21, 22, 28] {
    assert_eq(app.stat(field), 0)
  }
  println("CanvasE2 exit \{step} clean=1")
}
