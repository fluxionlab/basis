///|
fn SoftwareCanvasBacking::byte_length(self : SoftwareCanvasBacking) -> Int32 {
  self.pixels.length()
}

///|
fn SoftwareCanvasBacking::bytes_equal(
  self : SoftwareCanvasBacking,
  other : SoftwareCanvasBacking,
) -> Bool {
  if self.width != other.width ||
    self.height != other.height ||
    self.pixels.length() != other.pixels.length() {
    return false
  }
  for i = 0; i < self.pixels.length(); i = i + 1 {
    if self.pixels[i] != other.pixels[i] {
      return false
    }
  }
  true
}

///|
fn SoftwareCanvasBacking::hash_fnv1a(self : SoftwareCanvasBacking) -> UInt64 {
  let mut h : UInt64 = 14695981039346656037UL
  let prime : UInt64 = 1099511628211UL
  for b in self.pixels {
    h = h ^ b.to_int().to_uint64()
    h = h * prime
  }
  h
}

///|
test "wbtest: SoftwareCanvasBacking byte_length, diff sensitivity, hash_fnv1a, and canvas_pointer_raw invalid kind" {
  let ctrl = CanvasController::new()
  let canvas_handle : Ref[ViewHandle] = Ref(ViewHandle::invalid())
  let app = UiApp::mount(
    ctx => {
      canvas_handle.val = canvas_view(ctx)
        ..style(
          @layout.BoxStyle::default().with_size(
            @layout.px(120.0),
            @layout.px(80.0),
          ),
        )
        ..controller(ctrl)
        ..setup((scene, _router, _scope) => {
          let rect_node = scene.create_node(
            visual=@locus.NodeVisual::from_box(
              @locus.BoxVisual::solid(@locus.Color::from_u32_rgba(0x2563ebffU)),
            ),
            rect=@locus.Rect::new(10.0, 10.0, 40.0, 30.0),
          )
          ignore(scene.append_child(scene.root(), rect_node))
        })
        .handle()
    },
    host_gen=1,
    width=120.0,
    height=80.0,
    scale=2.0,
  ).unwrap()
  let host = VirtualMobileHost::new(host_gen=1)
  assert_true(host.tick(app))
  let cid = canvas_handle.val.view_id()
  let b1 = host.view(cid).unwrap().canvas_backing.unwrap()
  assert_eq(b1.byte_length(), 240 * 160 * 4)
  let full_ref = render_canvas_full_reference(
    ctrl.scene().unwrap(),
    120.0,
    80.0,
    2.0,
  )
  assert_true(b1.bytes_equal(full_ref))
  assert_eq(b1.hash_fnv1a(), full_ref.hash_fnv1a())

  let b_diff = SoftwareCanvasBacking::new(120.0, 80.0, 2.0)
  assert_false(b1.bytes_equal(b_diff))
  assert_true(b1.diff_pixel_count(b_diff) > 0)
  assert_true(b1.hash_fnv1a() != b_diff.hash_fnv1a())

  // Package-private canvas_pointer_raw rejects invalid kind_code.
  assert_eq(app.canvas_pointer_raw(1, cid, 0, 99, 10.0, 10.0), -1)

  assert_true(app.dispose(host.text_pool()))
  host.destroy()
  assert_true(app.is_strictly_clean())
  assert_true(host.text_pool().is_clean())
}

///|
test "DEF-04 regression: SoftwareCanvasBacking DrawRoundedRectStroke renders all four sides and matches full reference bit-exact" {
  let ctrl = CanvasController::new()
  let canvas_handle : Ref[ViewHandle] = Ref(ViewHandle::invalid())
  let mover_ref : Ref[@locus.SceneNodeId] = Ref(@locus.SceneNodeId::none())
  let red : UInt32 = 0xff0000ffU

  let app = UiApp::mount(
    ctx => {
      canvas_handle.val = canvas_view(ctx)
        ..style(
          @layout.BoxStyle::default().with_size(
            @layout.px(120.0),
            @layout.px(80.0),
          ),
        )
        ..controller(ctrl)
        ..setup((scene, _router, _scope) => {
          let stroked = scene.create_node(
            visual=@locus.NodeVisual::from_box(
              @locus.BoxVisual::new(
                fill=@locus.Paint::None,
                radii=@locus.CornerRadii::uniform(6.0),
                stroke=Some(
                  @locus.StrokeStyle::solid(
                    4.0,
                    @locus.Color::from_u32_rgba(red),
                  ),
                ),
              ),
            ),
            rect=@locus.Rect::new(10.0, 10.0, 80.0, 40.0),
          )
          let mover = scene.create_node(
            visual=@locus.NodeVisual::from_box(
              @locus.BoxVisual::solid(@locus.Color::from_u32_rgba(0x00ff0080U)),
            ),
            rect=@locus.Rect::new(96.0, 56.0, 16.0, 16.0),
          )
          ignore(scene.append_child(scene.root(), stroked))
          ignore(scene.append_child(scene.root(), mover))
          mover_ref.val = mover
        })
        .handle()
    },
    host_gen=1,
    width=120.0,
    height=80.0,
    scale=1.0,
  ).unwrap()
  let host = VirtualMobileHost::new(host_gen=1)
  assert_true(host.tick(app))
  let cid = canvas_handle.val.view_id()
  let backing = host.view(cid).unwrap().canvas_backing.unwrap()
  // Sample all 4 edges of Rect(10, 10, 80, 40) with stroke width 4.0:
  // top edge: y in [10, 14), x = 50
  // bottom edge: y in [46, 50), x = 50
  // left edge: x in [10, 14), y = 30
  // right edge: x in [86, 90), y = 30
  // interior: (50, 30) must stay transparent (0U)
  assert_eq(backing.pixel_rgba(50, 11), red)
  assert_eq(backing.pixel_rgba(50, 48), red)
  assert_eq(backing.pixel_rgba(11, 30), red)
  assert_eq(backing.pixel_rgba(88, 30), red)
  assert_eq(backing.pixel_rgba(50, 30), 0U)

  // Move translucent square overlapping the right stroke edge -> incremental dirty-union == full reference!
  assert_true(
    ctrl
    .scene()
    .unwrap()
    .set_rect(mover_ref.val, @locus.Rect::new(82.0, 22.0, 16.0, 16.0)),
  )
  assert_true(host.tick(app))
  let full_ref = render_canvas_full_reference(
    ctrl.scene().unwrap(),
    120.0,
    80.0,
    1.0,
  )
  assert_true(
    host.view(cid).unwrap().canvas_backing.unwrap().bytes_equal(full_ref),
  )

  assert_true(app.dispose(host.text_pool()))
  host.destroy()
  assert_true(app.is_strictly_clean())
  assert_true(host.text_pool().is_clean())
}

///|
test "DEF-05 regression: SoftwareCanvasBacking exact damage set union preserves bounding-box hole primitives, avoids translucent double-blend on overlap, and clears exact union on empty-ops" {
  // 1. Real @locus SceneGraph at scale=2.0 (HiDPI): disjoint 2-rect jump across static hole primitives.
  let ctrl = CanvasController::new()
  let canvas_handle : Ref[ViewHandle] = Ref(ViewHandle::invalid())
  let jumper_ref : Ref[@locus.SceneNodeId] = Ref(@locus.SceneNodeId::none())
  let hole_box_ref : Ref[@locus.SceneNodeId] = Ref(@locus.SceneNodeId::none())
  let hole_stroke_ref : Ref[@locus.SceneNodeId] = Ref(@locus.SceneNodeId::none())
  let hole_text_ref : Ref[@locus.SceneNodeId] = Ref(@locus.SceneNodeId::none())
  let blue : UInt32 = 0x0000ffffU
  let red : UInt32 = 0xff0000ffU
  let hole_tid = Ref(0)

  let app = UiApp::mount(
    ctx => {
      canvas_handle.val = canvas_view(ctx)
        ..style(
          @layout.BoxStyle::default().with_size(
            @layout.px(120.0),
            @layout.px(80.0),
          ),
        )
        ..controller(ctrl)
        ..setup((scene, _router, _scope) => {
          // Jumper starts bottom-right (90, 60, 12, 12) and will jump to top-left (8, 8, 14, 14).
          let jumper = scene.create_node(
            visual=@locus.NodeVisual::from_box(
              @locus.BoxVisual::solid(@locus.Color::from_u32_rgba(0x10b98180U)),
            ),
            rect=@locus.Rect::new(90.0, 60.0, 12.0, 12.0),
          )
          // Static primitives sitting strictly inside the bounding-box hole [8..102]x[8..72] \ (R0 U R1):
          let hole_box = scene.create_node(
            visual=@locus.NodeVisual::from_box(
              @locus.BoxVisual::solid(@locus.Color::from_u32_rgba(blue)),
            ),
            rect=@locus.Rect::new(85.0, 10.0, 10.0, 10.0),
          )
          let hole_stroke = scene.create_node(
            visual=@locus.NodeVisual::from_box(
              @locus.BoxVisual::new(
                fill=@locus.Paint::None,
                radii=@locus.CornerRadii::uniform(4.0),
                stroke=Some(
                  @locus.StrokeStyle::solid(
                    2.0,
                    @locus.Color::from_u32_rgba(red),
                  ),
                ),
              ),
            ),
            rect=@locus.Rect::new(36.0, 28.0, 32.0, 24.0),
          )
          let hole_text = scene.create_node(
            visual=@locus.NodeVisual::from_text_run(
              @locus.TextRunVisual::new(@locus.Color::black()),
            ),
            rect=@locus.Rect::new(10.0, 56.0, 40.0, 12.0),
          )
          ignore(scene.append_child(scene.root(), hole_box))
          ignore(scene.append_child(scene.root(), hole_stroke))
          ignore(scene.append_child(scene.root(), hole_text))
          ignore(scene.append_child(scene.root(), jumper))
          jumper_ref.val = jumper
          hole_box_ref.val = hole_box
          hole_stroke_ref.val = hole_stroke
          hole_text_ref.val = hole_text
        })
        ..on_prepare(pctx => {
          if hole_tid.val == 0 {
            hole_tid.val = pctx.measure_and_attach_text(
              hole_text_ref.val,
              "Hole",
            )
          }
        })
        .handle()
    },
    host_gen=1,
    width=120.0,
    height=80.0,
    scale=2.0,
  ).unwrap()
  let host = VirtualMobileHost::new(host_gen=1)
  assert_true(host.tick(app))
  let cid = canvas_handle.val.view_id()
  let backing0 = host.view(cid).unwrap().canvas_backing.unwrap()
  assert_eq(backing0.sample_logical_rgba(90.0, 15.0), blue)
  assert_eq(backing0.sample_logical_rgba(37.0, 40.0), red)
  assert_eq(backing0.sample_logical_rgba(20.0, 60.0), 0x000000ffU)

  // Move jumper from (90,60) to (8,8) -> @locus emits 2 disjoint damage rects and culls all 3 static hole nodes!
  assert_true(
    ctrl
    .scene()
    .unwrap()
    .set_rect(jumper_ref.val, @locus.Rect::new(8.0, 8.0, 14.0, 14.0)),
  )
  assert_true(host.tick(app))
  let wf = host.view(cid).unwrap().canvas_frame.unwrap()
  let decoded_df = @locus.decode_frame(wf.wire_bytes()).unwrap()
  assert_eq(decoded_df.damage_rect_count(), 2)
  let backing1 = host.view(cid).unwrap().canvas_backing.unwrap()
  // All 3 static hole primitives MUST survive intact!
  assert_eq(backing1.sample_logical_rgba(90.0, 15.0), blue)
  assert_eq(backing1.sample_logical_rgba(37.0, 40.0), red)
  assert_eq(backing1.sample_logical_rgba(20.0, 60.0), 0x000000ffU)
  // Bit-exact match against full-viewport reference at scale=2.0!
  let full_ref1 = render_canvas_full_reference(
    ctrl.scene().unwrap(),
    120.0,
    80.0,
    2.0,
  )
  assert_eq(backing1.diff_pixel_count(full_ref1), 0)
  assert_true(backing1.bytes_equal(full_ref1))

  // 2. Overlapping multi-damage rects with translucent fill (scale=1.0):
  // Overlap region must be cleared once & blended once (zero double-blend darkening),
  // while pixels outside the L-shaped exact union remain untouched!
  let ov_backing = SoftwareCanvasBacking::new(50.0, 50.0, 1.0)
  let init_bg = @locus.DisplayFrame::from_parts(
    [@locus.Rect::new(0.0, 0.0, 50.0, 50.0)],
    [
      @locus.RenderOp::draw_rect_fill(
        @locus.Rect::new(0.0, 0.0, 50.0, 50.0),
        @locus.Paint::Solid(@locus.Color::from_u32_rgba(0x112233ffU)),
      ),
    ],
  )
  ov_backing.apply_display_frame(init_bg, full_redraw=true)
  let ov_frame = @locus.DisplayFrame::from_parts(
    [
      @locus.Rect::new(0.0, 0.0, 30.0, 30.0),
      @locus.Rect::new(15.0, 15.0, 30.0, 30.0),
    ],
    [
      @locus.RenderOp::draw_rect_fill(
        @locus.Rect::new(0.0, 0.0, 45.0, 45.0),
        @locus.Paint::Solid(@locus.Color::from_u32_rgba(0xff000080U)),
      ),
    ],
  )
  ov_backing.apply_display_frame(ov_frame)
  // Pixel (20, 20) in R0 ∩ R1 MUST equal pixel (5, 5) in R0 \ R1 (single blend!).
  assert_eq(ov_backing.pixel_rgba(20, 20), 0xff000080U)
  assert_eq(ov_backing.pixel_rgba(5, 5), 0xff000080U)
  // Pixel (38, 5) in bounding box [0..45]x[0..45] \ (R0 U R1) MUST retain original 0x112233ffU!
  assert_eq(ov_backing.pixel_rgba(38, 5), 0x112233ffU)
  // Pixel (5, 38) in opposite hole MUST also retain 0x112233ffU!
  assert_eq(ov_backing.pixel_rgba(5, 38), 0x112233ffU)

  // 3. Empty-ops (`has_damage() && !has_ops()`) with 2 disjoint damage rects clears ONLY R0 U R1!
  let clear_frame = @locus.DisplayFrame::from_parts(
    [
      @locus.Rect::new(0.0, 0.0, 10.0, 10.0),
      @locus.Rect::new(35.0, 35.0, 10.0, 10.0),
    ],
    [],
  )
  ov_backing.apply_display_frame(clear_frame)
  assert_eq(ov_backing.pixel_rgba(5, 5), 0U)
  assert_eq(ov_backing.pixel_rgba(40, 40), 0U)
  // Pixels in hole between cleared rects stay untouched!
  assert_eq(ov_backing.pixel_rgba(20, 20), 0xff000080U)
  assert_eq(ov_backing.pixel_rgba(38, 5), 0x112233ffU)

  // 4. Remove all nodes from real SceneGraph (last-primitive erase) -> full zero clear matches full_ref!
  let sc = ctrl.scene().unwrap()
  assert_true(sc.remove_node(jumper_ref.val))
  assert_true(sc.remove_node(hole_box_ref.val))
  assert_true(sc.remove_node(hole_stroke_ref.val))
  assert_true(sc.remove_node(hole_text_ref.val))
  assert_true(host.tick(app))
  let full_ref_empty = render_canvas_full_reference(sc, 120.0, 80.0, 2.0)
  assert_true(
    host.view(cid).unwrap().canvas_backing.unwrap().bytes_equal(full_ref_empty),
  )

  assert_true(app.dispose(host.text_pool()))
  host.destroy()
  assert_true(app.is_strictly_clean())
  assert_true(host.text_pool().is_clean())
}

///|
test "M-03 R-11: SoftwareCanvasBacking and VirtualMobileHost saturate physical dims at 16384" {
  // Oversized width saturates to 16384 while keeping small height safe from OOM.
  let wide = SoftwareCanvasBacking::new(100000.0, 2.0, 2.0)
  assert_eq(wide.width(), 16384)
  assert_eq(wide.height(), 4)
  assert_eq(wide.byte_length(), 16384 * 4 * 4)

  // Oversized height saturates to 16384.
  let tall = SoftwareCanvasBacking::new(2.0, 100000.0, 2.0)
  assert_eq(tall.width(), 4)
  assert_eq(tall.height(), 16384)
  assert_eq(tall.byte_length(), 4 * 16384 * 4)

  // logical * scale overflowing to +Inf saturates to 16384.
  let inf_w = SoftwareCanvasBacking::new(1.0e308, 2.0, 2.0)
  assert_eq(inf_w.width(), 16384)
  assert_eq(inf_w.height(), 4)

  // Extreme logical sample coordinates safely return 0U.
  assert_eq(wide.sample_logical_rgba(-1.0e12, -1.0e12), 0U)
  assert_eq(wide.sample_logical_rgba(1.0e308, 1.0e308), 0U)

  // VirtualMobileHost::submit saturates target_w/target_h to 16384 and reuses backing across incremental frames.
  let host = VirtualMobileHost::new(host_gen=1)
  let df = @locus.DisplayFrame::from_parts(
    [@locus.Rect::new(0.0, 0.0, 10.0, 2.0)],
    [
      @locus.RenderOp::draw_rect_fill(
        @locus.Rect::new(0.0, 0.0, 10.0, 2.0),
        @locus.Paint::Solid(@locus.Color::from_u32_rgba(0xff0000ffU)),
      ),
    ],
  )
  let enc = @locus.WireEncoder::new()
  let wire = enc.encode(df)
  let cf1 = @ui_wire.WireCanvasFrame::new(
    full_redraw=true,
    logical_width=1.0e12,
    logical_height=2.0,
    scale=2.0,
    active_text_ids=[],
    wire_bytes=wire,
  )
  let frame1 = @ui_wire.encode_frame({
    host_gen: 1,
    frame_seq: 1,
    base_seq: 0,
    flags: @ui_wire.FLAG_FULL_SYNC,
    ops: [
      @ui_wire.DownlinkOp::CreateView(
        view_id=1,
        kind=@ui_wire.ViewKind::CanvasView,
      ),
      @ui_wire.DownlinkOp::InsertChild(parent_id=0, child_id=1, index=0),
      @ui_wire.DownlinkOp::SetCanvasFrame(view_id=1, frame=cf1),
    ],
  })
  assert_true(host.submit(frame1))
  let v1 = host.view(1).unwrap()
  let b1 = v1.canvas_backing.unwrap()
  assert_eq(b1.width(), 16384)
  assert_eq(b1.height(), 4)
  assert_eq(v1.canvas_full_redraw_count, 1)

  // Second incremental frame with same oversized dims must match target_w==16384 and reuse backing (no forced full_redraw).
  let cf2 = @ui_wire.WireCanvasFrame::new(
    full_redraw=false,
    logical_width=1.0e12,
    logical_height=2.0,
    scale=2.0,
    active_text_ids=[],
    wire_bytes=wire,
  )
  let frame2 = @ui_wire.encode_frame({
    host_gen: 1,
    frame_seq: 2,
    base_seq: 1,
    flags: 0,
    ops: [@ui_wire.DownlinkOp::SetCanvasFrame(view_id=1, frame=cf2)],
  })
  assert_true(host.submit(frame2))
  let v2 = host.view(1).unwrap()
  assert_eq(v2.canvas_full_redraw_count, 1)
  assert_eq(v2.canvas_redraw_count, 2)
  host.destroy()
  assert_true(host.text_pool().is_clean())
}
