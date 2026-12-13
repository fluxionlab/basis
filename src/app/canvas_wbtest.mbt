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
    for i, pixel in pixels {
      assert_eq(pixel, chart_reference(i % 256, i / 256, shown))
    }
    let r = host.views[2].rect
    let offset = host.offset.unwrap().to_int()
    let screen = r.y().to_int() + shown - offset
    assert_eq(host.order, [2])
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
  (24, 2),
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
  (231, 0),
  (247, 64),
  (512, 1),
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
  assert_eq(bytes.length(), 520)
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
      app.component.chart.unwrap().packet(app, @locus.encode_frame(clipped)),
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
