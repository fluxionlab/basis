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
fn chart_reference(
  x : Int32,
  y : Int32,
  shown : Int32,
  q~ : Int32 = 80,
) -> UInt32 {
  if x >= 52 && x < 76 && y >= shown - 12 && y < shown + 12 {
    0x1768EAFFU
  } else if x >= 180 && x < 204 && y >= q - 12 && y < q + 12 {
    0x1768EAFFU
  } else if ((x >= 62 && x < 66) || (x >= 190 && x < 194)) && y >= 8 && y < 152 {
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
  (800, 1),
  (808, 2),
  (810, 0),
  (812, 55),
  (823, 0),
  (871, 0),
  (880, 0),
  (884, 1),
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
  assert_eq(bytes.length(), 928)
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
          bytes[872:].to_owned(),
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

///|
/// E3. Negative kind opens a fresh page for a..f. -32 scrolls. Add 100
/// to a board action. Ticks close groups as in E1. e is touch, f is AX.
let canvas_e3 : Array[(Int32, Int32, Int32, Int32, Int32)] = [
  (-1, 0, 0, 0, 1),
  (1, 7, 64, 80, 0),
  (1, 11, 192, 80, 1),
  (2, 7, 64, 64, 0),
  (2, 11, 192, 96, 1),
  (3, 7, 64, 64, 1),
  (4, 11, 192, 96, 1),
  (-2, 0, 0, 0, 1),
  (1, 7, 64, 80, 0),
  (1, 11, 192, 80, 1),
  (2, 7, 64, 64, 0),
  (2, 11, 192, 96, 1),
  (4, 11, 192, 96, 1),
  (3, 7, 64, 64, 1),
  (-3, 0, 0, 0, 1),
  (1, 7, 64, 80, 1),
  (2, 7, 64, -8, 1),
  (3, 7, 64, -8, 1),
  (1, 11, 128, 144, 1),
  (4, 11, 128, 144, 0),
  (-32, 0, 0, 32, 1),
  (-4, 0, 0, 0, 1),
  (1, 7, 64, 80, 0),
  (1, 11, 192, 80, 1),
  (4, 7, 64, 80, 0),
  (4, 11, 192, 80, 1),
  (1, 7, 64, 80, 0),
  (1, 11, 192, 80, 1),
  (12, 0, 0, 0, 1),
  (3, 7, 64, 80, 0),
  (4, 11, 192, 80, 1),
  (-5, 0, 0, 0, 1),
  (1, 7, 64, 80, 0),
  (2, 7, 64, 64, 0),
  (3, 7, 64, 64, 1),
  (106, 0, 0, 0, 1),
  (101, 7, 56, 64, 0),
  (102, 7, 64, 64, 0),
  (103, 7, 64, 64, 1),
  (108, 0, 0, 0, 1),
  (-6, 0, 0, 0, 1),
  (10, 1, 0, -16, 1),
  (106, 0, 0, 0, 1),
  (110, 1, 8, 0, 1),
  (111, 1, 0, 0, 1),
]

///|
test "CanvasE3 multi-touch, removal and accessible adjustments" {
  for run in 1..<=6 {
    let app = mount(canvas, 1, 320, 480, 1).unwrap()
    let host = Memory::new(app, (_, _) => (0, 0, 0))
    let chart = app.component.chart.unwrap()
    let mut step = 0
    let mut active = false
    for (code, id, x, y, tick) in canvas_e3 {
      if code < 0 && code != -32 {
        active = code == -run
      }
      if !active {
        continue
      }
      if code == -32 {
        assert_true(host.canvas_scroll(y.to_double()))
      }
      if code > 0 {
        let tag = if code >= 100 { BOARD_TAG } else { CHART_TAG }
        let kind = code % 100
        let flags = if kind < 5 {
          host.local_input(
            tag,
            id,
            kind,
            32 + x.to_double(),
            (if tag == CHART_TAG { 48.0 } else { 304.0 }) + y.to_double(),
          )
        } else {
          app.canvas_input(1, tag, id, kind, x.to_double(), y.to_double())
        }
        let router = if tag == CHART_TAG {
          chart.router
        } else {
          chart.board.router
        }
        if kind < 5 {
          assert_eq(
            router.captured_node(id) is Some(_),
            flags >= 0 && (flags & 2) != 0,
          )
          assert_eq(router.last_world_pos(id) is Some(_), kind < 3)
          if id == 7 && kind < 3 && tag == CHART_TAG {
            assert_true(router.captured_node(id) == Some(chart.marker))
          }
          if id == 11 && kind < 3 && run != 3 {
            assert_true(router.captured_node(id) == Some(chart.second))
          }
        }
        println(
          "CanvasE3 input \{run} \{step} \{code} \{id} \{flags} \{app.stat(18)} \{app.stat(19)} \{app.stat(17)} \{app.stat(32)} \{app.stat(26)} \{app.stat(27)} \{app.stat(30)}",
        )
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
              word(bytes, 4 * i).to_string()
            }).join(",")
            println("CanvasE3 packet \{run} \{step} \{words}")
            host.apply(bytes)
          },
          structured=true,
        ),
      )
      assert_true(calls.val <= 1)
      let removed = run == 4 && step >= 4
      let p = app.stat(23)
      let q = app.stat(31)
      let red = app.stat(33)
      assert_eq(host.chart is None, removed)
      assert_eq(host.order, if removed { [3] } else { [2, 3] })
      if removed {
        assert_true(chart.router.diagnostics().is_strictly_clean())
        assert_true(chart.scene.diagnostics().is_strictly_clean())
        assert_eq(app.stat(14), 2)
        assert_eq(app.stat(20), 0)
        assert_false(host.views.contains(2))
      }
      for i in 0..<40960 {
        let a = i % 256
        let b = i / 256
        if host.chart is Some(pixels) {
          assert_eq(pixels[i], chart_reference(a, b, p, q~))
        }
        let ink = if red >= 0 && a >= red && a < red + 48 && b >= 48 && b < 96 {
          0x80000080U
        } else {
          0U
        }
        assert_eq(host.board.unwrap()[i], ink)
      }
      let stats = Array::makei(38, i => app.stat(i).to_string()).join(",")
      println(
        "CanvasE3 frame \{run} \{step} \{calls.val} \{host.base} \{host.offset.unwrap().to_int()} \{stats}",
      )
      step += 1
    }
    if run == 4 {
      assert_eq(app.canvas_input(1, BOARD_TAG, 0, 6, 0, 0), 1)
      assert_true(host.tick())
      assert_eq(host.local_input(BOARD_TAG, 7, 1, 88, 368), 7)
    }
    assert_true(host.close() && host.is_drained())
    for field in [11, 12, 13, 14, 15, 16, 18, 19, 20, 21, 22, 28] {
      assert_eq(app.stat(field), 0)
    }
    println("CanvasE3 exit \{run} \{step} clean=1")
  }
}

///|
/// kind, target tag, begin or finish draw, expect result, tick.
let canvas_e4a : Array[(Int32, Int32, Int32, Int32, Int32)] = [
  (13, 65538, 0, 1, 1),
  (14, 65540, 0, 1, 1),
  (16, 65540, 0, -1, 0),
  (15, 131076, 1, 1, 1),
  (12, 65538, 0, 1, 1),
  (0, 0, -1, 0, 1),
]

///|
test "CanvasE4 shared paragraph and delayed retirement" {
  let app = mount(canvas, 1, 320, 480, 1).unwrap()
  let h = Memory::new(app, (_, _) => (16, 20, 16))
  let mut done : (() -> Bool)? = None
  let mut step = 0
  let mut adopted : MemoryParagraph? = None
  for (kind, tag, draw, flags, tick) in canvas_e4a {
    if draw == 1 {
      done = h.begin_draw(4)
    }
    if draw == -1 {
      assert_true(done.unwrap()())
      assert_false(done.unwrap()())
    }
    if kind != 0 {
      assert_eq(app.canvas_input(1, tag, 0, kind, 0, 0), flags)
    }
    if tick == 0 {
      continue
    }
    let ok = app.flush(
      h,
      bytes => {
        let words = Array::makei(bytes.length() / 4, i => {
          word(bytes, i * 4).to_string()
        }).join(",")
        println("CanvasE4 packet \{step} \{words}")
        if step == 0 {
          for offset in caption_faults {
            let bad = bytes.to_array()
            bad[offset] = (bad[offset].to_int() ^ 1).to_byte()
            guard !h.apply(Bytes::from_array(bad)) else {
              println("accepted caption byte \{offset}")
              return false
            }
          }
        }
        h.apply(bytes, accept=() => {
          h.candidate == (if step < 3 { 1 } else { 0 })
        })
      },
      structured=true,
      canvas_lease=v => h.chart_hold(v),
    )
    let stats = Array::makei(38, i => app.stat(i).to_string()).join(",")
    println(
      "CanvasE4 frame \{step} \{h.shown} \{h.chart_reads} \{h.chart_drops} \{h.measured} \{h.retired} \{h.freed} \{stats}",
    )
    assert_true(ok && !h.bad_release && h.candidate == 0)
    if step == 0 {
      adopted = h.pool.get(1)
    }
    assert_false(h.pool.contains(2))
    if step < 4 {
      let a = h.pool[1]
      assert_true(physical_equal(adopted.unwrap(), a))
      assert_eq(a.tree, step < 2)
      assert_eq(a.graph, step < 3)
      assert_eq(a.draws, if step >= 2 { 1 } else { 0 })
    } else {
      assert_true(h.pool.is_empty())
    }
    if step < 2 {
      assert_eq(h.order, [4, 2, 3])
      assert_eq(h.views[4].text, Some("甲"))
      assert_eq(h.views[4].rect, @layout.Rect::new(16, 488, 32, 32))
      assert_eq(h.caption_tag, if step == 0 { 65540 } else { 131076 })
    } else {
      assert_false(h.views.contains(4))
    }
    assert_eq(h.chart is Some(_), step < 3)
    check_shared_ink(h)
    step += 1
  }
  assert_true(h.close() && h.is_drained())
  println("CanvasE4 exit \{step} clean=1")
}

///|
/// Header, binding, pool, label and final translated text run.
let caption_faults : Array[Int32] = [
  26, 32, 36, 41, 44, 912, 916, 920, 924, 952, 960, 968, 976, 984, 992, 1000, 1004,
  1016, 1040,
]

///|
fn check_shared_ink(h : Memory) -> Unit raise {
  let paper = h.board.unwrap()
  for i in 0..<40960 {
    assert_eq(paper[i], 0U)
    if h.chart is Some(chart) {
      let x = i % 256
      let y = i / 256
      let stem = x >= 118 && x < 120
      let box = y < 28 && (x < 114 || x >= 124 || (y - 16) % 5 < 2)
      let glyph = x >= 112 && x < 126 && y >= 16 && y < 32 && (stem || box)
      assert_eq(chart[i], if glyph { 255U } else { chart_reference(x, y, 80) })
    }
  }
}

///|
test "CanvasE4 rejection, replacement and closure without another frame" {
  for recover in [0, 1] {
    let app = mount(canvas, 1, 320, 480, 1).unwrap()
    let h = Memory::new(app, (_, _) => (16, 20, 16))
    assert_eq(app.canvas_input(1, CHART_TAG, 0, 13, 0, 0), 1)
    assert_true(h.tick())
    let a = h.pool[1]
    let finish = h.begin_draw(4).unwrap()
    assert_eq(app.canvas_input(1, CAPTION_TAG, 0, 16, 0, 0), 1)
    let seen = Ref(false)
    assert_false(
      app.flush(
        h,
        bytes => {
          h.apply(bytes, accept=() => {
            seen.val = h.candidate == 2 &&
              h.pool[2].text == "乙" &&
              h.shown == 1
            false
          })
        },
        structured=true,
        canvas_lease=v => h.chart_hold(v),
      ),
    )
    assert_true(seen.val && h.base == 1 && h.candidate == 0)
    assert_true(!a.tree && !a.graph && a.draws == 1 && h.shown == 1)
    assert_true(h.pool[2].tree && h.pool[2].graph && h.freed == 0)
    check_shared_ink(h)
    if recover == 1 {
      assert_true(h.tick() && h.shown == 2 && h.freed == 0)
      assert_eq(h.views[4].text, Some("乙"))
      let next = h.reconnect(2, 320, 480, 1).unwrap()
      assert_true(next.tick() && next.shown == 1 && next.pool[1].text == "乙")
      assert_false(physical_equal(next.pool[1], a))
      assert_eq(app.canvas_input(1, CAPTION_TAG, 0, 16, 0, 0), -1)
      assert_true(next.close() && next.is_drained() && next.freed == 1)
    } else {
      assert_true(h.close())
    }
    assert_true(
      !h.is_drained() &&
      h.freed == 1 &&
      h.pool.length() == 1 &&
      physical_equal(h.pool[1], a),
    )
    assert_true(finish() && !finish() && h.is_drained() && h.freed == 2)
    println("CanvasPool \{recover} rejected=1 old=2 new=\{recover} clean=1")
  }
  for run in 0..<4 {
    shared_recovery(run)
  }
}

///|
/// E4 b/c uses the E1 tuple. Negative kinds are host controls:
/// start/end a drawing, change width/density, replace the host, stale Down.
/// Every run closes after its last tick. Run 0 is b, 1..3 repeat c.
let canvas_e4b : Array[(Int32, Int32, Int32, Int32, Int32)] = [
  (13, 0, 0, 0, 1),
  (-1, 0, 0, 0, 0),
  (16, 0, 0, 0, 2),
  (0, 0, 0, 0, 1),
  (-2, 0, 0, 0, 1),
  (-3, 0, 352, 0, 1),
  (-4, 0, 2, 0, 1),
  (9, 0, 0, 0, 1),
  (-5, 0, 0, 0, 1),
  (-6, 7, 64, 80, 1),
  (1, 7, 64, 80, 0),
  (2, 7, 64, 64, 0),
  (3, 7, 64, 64, 1),
  (0, 0, 0, 0, 1),
]

///|
let canvas_e4c : Array[(Int32, Int32, Int32, Int32, Int32)] = [
  (13, 0, 0, 0, 1),
  (-1, 0, 0, 0, 0),
  (1, 7, 64, 80, 1),
]

///|
fn check_recovered_ink(host : Memory, step : Int32) -> Unit raise {
  let s = if step < 5 { 1 } else { 2 }
  let board = host.board.unwrap()
  let chart = host.chart.unwrap()
  assert_eq(chart.length(), 40960 * s * s)
  assert_eq(board.length(), chart.length())
  assert_eq(host.order, [4, 2, 3])
  assert_eq(host.views[4].text, Some(if step < 2 { "甲" } else { "乙" }))
  assert_eq(host.views[4].rect, @layout.Rect::new(16, 488, 32, 32))
  for slot in [2, 3] {
    assert_eq(
      host.views[slot].rect,
      @layout.Rect::new(
        if step < 4 {
          32
        } else {
          48
        },
        if slot == 2 {
          48
        } else {
          304
        },
        256,
        160,
      ),
    )
  }
  // Independent row masks for the two reference glyphs.
  let masks = if step < 2 {
    [
      16383, 16383, 12483, 12483, 12483, 16383, 16383, 12483, 12483, 12483, 16383,
      16383, 192, 192, 192, 192,
    ]
  } else {
    [
      16383, 16383, 1792, 1792, 1792, 224, 224, 224, 28, 28, 28, 6, 6, 6, 16382,
      16382,
    ]
  }
  for i in 0..<chart.length() {
    let x = i / s % 256
    let y = i / (256 * s * s)
    let glyph = x >= 112 &&
      x < 128 &&
      y >= 16 &&
      y < 32 &&
      (masks[y - 16] & (1 << (x - 112))) != 0
    let expected = if glyph {
      255U
    } else {
      chart_reference(x, y, if step < 9 { 80 } else { 64 })
    }
    assert_eq(chart[i], expected)
    assert_eq(board[i], 0U)
  }
}

///|
fn shared_recovery(run : Int32) -> Unit raise {
  let app = mount(canvas, 1, 320, 480, 1).unwrap()
  let mut h = Memory::new(app, (_, _) => (16, 20, 16))
  let mut done : (() -> Bool)? = None
  let mut k = 0
  let rows = if run == 0 { canvas_e4b } else { canvas_e4c }
  for (kind, id, x, y, tick) in rows {
    match kind {
      -1 => done = h.begin_draw(4)
      -2 => {
        assert_true(done.unwrap()() && !done.unwrap()())
        assert_false(h.pool.contains(1))
      }
      -3 => assert_true(h.resize(x.to_double(), 480, 1))
      -4 => assert_true(h.resize(352, 480, x.to_double()))
      -5 => {
        let old = h
        h = old.reconnect(2, 352, 480, 2).unwrap()
        assert_true(old.is_drained() && old.freed == 3 && h.pool.is_empty())
      }
      0 => ()
      _ => {
        if kind == 9 {
          h.board = None
        }
        let tag = match kind {
          16 => CAPTION_TAG
          9 => BOARD_TAG
          _ => CHART_TAG
        }
        let flags = if kind == -6 {
          app.canvas_input(1, tag, id, 1, x.to_double(), y.to_double())
        } else {
          app.canvas_input(
            h.generation,
            tag,
            id,
            kind,
            x.to_double(),
            y.to_double(),
          )
        }
        assert_eq(
          flags,
          match kind {
            -6 => -1
            1 | 2 => 7
            _ => 1
          },
        )
        let held = if kind == 1 || kind == 2 { 1 } else { 0 }
        assert_eq(app.stat(18), held)
        assert_eq(app.stat(19), held)
        println(
          "CanvasE4 input \{run} \{k} \{kind} \{id} \{flags} \{app.stat(18)} \{app.stat(19)}",
        )
      }
    }
    if tick == 0 {
      continue
    }
    let calls = Ref(0)
    let staged = Ref(0)
    let ok = app.flush(
      h,
      bytes => {
        calls.val += 1
        let words = Array::makei(bytes.length() / 4, i => {
          word(bytes, i * 4).to_string()
        }).join(",")
        println("CanvasE4 batch \{run} \{k} \{words}")
        h.apply(bytes, accept=() => {
          staged.val = h.candidate
          tick != 2
        })
      },
      structured=true,
      canvas_lease=v => h.chart_hold(v),
    )
    assert_eq(ok, tick != 2)
    assert_true(calls.val <= 1 && !h.bad_release && h.candidate == 0)
    assert_eq(staged.val, if calls.val == 0 { 0 } else { h.measured })
    assert_eq(h.base, app.stat(10))
    let line = h.pool[h.measured]
    assert_true(line.tree && line.graph)
    assert_eq(line.text, if run == 0 && k > 0 { "乙" } else { "甲" })
    if k == 1 || k == 2 {
      assert_eq(h.pool[1].draws, 1)
      assert_eq(h.pool[1].tree, run > 0)
      assert_eq(h.pool[1].graph, run > 0)
    }
    check_recovered_ink(h, k)
    let stats = Array::makei(38, i => app.stat(i).to_string()).join(",")
    println(
      "CanvasE4 state \{run} \{k} \{calls.val} \{h.shown} \{h.chart_reads} \{h.chart_drops} \{h.measured} \{h.retired} \{h.freed} \{stats}",
    )
    k += 1
  }
  assert_true(h.close())
  assert_eq(app.canvas_input(h.generation, CHART_TAG, 7, 3, 64, 80), -1)
  for field in [11, 12, 13, 14, 15, 16, 18, 19, 20, 21, 22, 28] {
    assert_eq(app.stat(field), 0)
  }
  if run > 0 {
    assert_eq(app.stat(27), 1)
    assert_eq(app.stat(30), 1)
    assert_true(
      h.pool[1].draws == 1 &&
      !h.pool[1].tree &&
      !h.pool[1].graph &&
      h.freed == 0,
    )
    assert_true(done.unwrap()() && !done.unwrap()())
  }
  assert_true(h.is_drained() && h.freed == 1)
  println("CanvasE4 closed \{run} \{k} freed=\{h.freed} clean=1")
}
