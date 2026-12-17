///|
fn make_test_2x2_png() -> Bytes {
  // 2x2 RGBA8 PNG: TL=Red(#ff0000ff), TR=Green(#00ff00ff), BL=Blue(#0000ffff), BR=Yellow(#ffff00ff)
  Bytes::from_array([
    b'\x89', b'\x50', b'\x4e', b'\x47', b'\x0d', b'\x0a', b'\x1a', b'\x0a',
    b'\x00', b'\x00', b'\x00', b'\x0d', b'\x49', b'\x48', b'\x44', b'\x52',
    b'\x00', b'\x00', b'\x00', b'\x02', b'\x00', b'\x00', b'\x00', b'\x02',
    b'\x08', b'\x06', b'\x00', b'\x00', b'\x00', b'\x72', b'\xb6', b'\x0d',
    b'\x24', b'\x00', b'\x00', b'\x00', b'\x14', b'\x49', b'\x44', b'\x41',
    b'\x54', b'\x78', b'\x9c', b'\x63', b'\xf8', b'\xcf', b'\xc0', b'\xf0',
    b'\x1f', b'\x0c', b'\x81', b'\x34', b'\x10', b'\x30', b'\xfc', b'\x07',
    b'\x00', b'\x47', b'\xca', b'\x08', b'\xf8', b'\x8b', b'\x4e', b'\x43',
    b'\x85', b'\x00', b'\x00', b'\x00', b'\x00', b'\x49', b'\x45', b'\x4e',
    b'\x44', b'\xae', b'\x42', b'\x60', b'\x82',
  ])
}

///|
fn make_test_2x2_rgba8() -> Bytes {
  // 2x2 RGBA8: TL=Red, TR=Green, BL=Blue, BR=Yellow
  Bytes::from_array([
    b'\xff', b'\x00', b'\x00', b'\xff', b'\x00', b'\xff', b'\x00', b'\xff',
    b'\x00', b'\x00', b'\xff', b'\xff', b'\xff', b'\xff', b'\x00', b'\xff',
  ])
}

///|
test "M-01 memory image registration, OwnerScope auto-cleanup, reconnect re-sync, and canvas DrawImage (RGBA8 + PNG)" {
  let show_child : Ref[@delta.Atom[Bool]?] = Ref(None)
  let bad_rgba_ref : Ref[@ui.ImageHandle] = Ref(@ui.ImageHandle::invalid())
  let bad_png_ref : Ref[@ui.ImageHandle] = Ref(@ui.ImageHandle::invalid())
  let h_rgba_ref : Ref[@ui.ImageHandle] = Ref(@ui.ImageHandle::invalid())
  let h_png_ref : Ref[@ui.ImageHandle] = Ref(@ui.ImageHandle::invalid())
  let h_child_ref : Ref[@ui.ImageHandle] = Ref(@ui.ImageHandle::invalid())
  let canvas_h : Ref[@ui.ViewHandle] = Ref(@ui.ViewHandle::invalid())

  let app = @ui.UiApp::mount(ctx => {
    let vis = ctx.atom(true)
    show_child.val = Some(vis)

    bad_rgba_ref.val = ctx.register_rgba8_image(2, 2, Bytes::make(12, b'\x00'))
    bad_png_ref.val = ctx.register_png_image(Bytes::make(4, b'\x00'))

    let h_rgba = ctx.register_rgba8_image(2, 2, make_test_2x2_rgba8())
    let h_png = ctx.register_png_image(make_test_2x2_png())
    h_rgba_ref.val = h_rgba
    h_png_ref.val = h_png

    (@ui.column(ctx)
    ..style(@layout.flex_column().with_gap(@layout.lp_px(8.0), @layout.lp_px(8.0)))
    ..children(c => {
      @ui.image(c, h_rgba.uri()).mount()
      @ui.image(c, h_png.uri()).mount()
      c.mount_dynamic(() => vis.get(), dc => {
        let hc = dc.register_rgba8_image(1, 1, Bytes::from_array([
          b'\x11', b'\x22', b'\x33', b'\xff',
        ]))
        h_child_ref.val = hc
        @ui.image(dc, hc.uri()).mount()
      })
      canvas_h.val = (@ui.canvas_view(c)
      ..style(@layout.flex_column().with_size(@layout.px(120.0), @layout.px(60.0)))
      ..setup((scene, _router, _scope) => {
        // Left 40x40: RGBA8 image (Fill)
        let n1 = scene.create_node(
          rect=@locus.Rect::new(0.0, 0.0, 40.0, 40.0),
          visual=@locus.NodeVisual::from_image(
            @locus.ImageVisual::new(
              h_rgba.locus_image_id(),
              fit=@locus.ImageFit::Fill,
            ),
          ),
        )
        ignore(scene.append_child(scene.root(), n1))
        // Middle 40x40: PNG image (Fill, rounded corners)
        let n2 = scene.create_node(
          rect=@locus.Rect::new(40.0, 0.0, 40.0, 40.0),
          visual=@locus.NodeVisual::from_image(
            @locus.ImageVisual::new(
              h_png.locus_image_id(),
              fit=@locus.ImageFit::Fill,
              radii=@locus.CornerRadii::uniform(8.0),
            ),
          ),
        )
        ignore(scene.append_child(scene.root(), n2))
        // Right 40x40: PNG image cropped to bottom-right yellow pixel via source_rect + Contain
        let n3 = scene.create_node(
          rect=@locus.Rect::new(80.0, 0.0, 40.0, 40.0),
          visual=@locus.NodeVisual::from_image(
            @locus.ImageVisual::new(
              h_png.locus_image_id(),
              source_rect=Some(@locus.Rect::new(1.0, 1.0, 1.0, 1.0)),
              fit=@locus.ImageFit::Contain,
            ),
          ),
        )
        ignore(scene.append_child(scene.root(), n3))
      })).handle()
    })).mount()
  }).unwrap()

  assert_false(bad_rgba_ref.val.is_valid())
  assert_false(bad_png_ref.val.is_valid())
  assert_true(h_rgba_ref.val.is_valid())
  assert_true(h_png_ref.val.is_valid())
  assert_eq(h_rgba_ref.val.uri(), "memory://\{h_rgba_ref.val.image_id()}")
  assert_eq(h_rgba_ref.val.locus_image_id().to_raw(), h_rgba_ref.val.image_id())

  let host = @ui.VirtualMobileHost::new(host_gen=1)
  assert_true(host.tick(app))
  assert_eq(app.active_registered_image_count(), 3)
  assert_eq(host.active_registered_image_count(), 3)

  // Verify DrawImage pixels for RGBA8, PNG, rounded corner clip, and source_rect crop
  let cv = host.view(canvas_h.val.view_id()).unwrap()
  // RGBA8 quad (0..40, 0..40): TL=Red, TR=Green, BL=Blue, BR=Yellow
  assert_eq(cv.sample_canvas_rgba(10.0, 10.0), 0xff0000ffU)
  assert_eq(cv.sample_canvas_rgba(30.0, 10.0), 0x00ff00ffU)
  assert_eq(cv.sample_canvas_rgba(10.0, 30.0), 0x0000ffffU)
  assert_eq(cv.sample_canvas_rgba(30.0, 30.0), 0xffff00ffU)
  // PNG quad (40..80, 0..40): exact same colors inside, corner clipped at (40.5, 0.5)
  assert_eq(cv.sample_canvas_rgba(50.0, 10.0), 0xff0000ffU)
  assert_eq(cv.sample_canvas_rgba(70.0, 10.0), 0x00ff00ffU)
  assert_eq(cv.sample_canvas_rgba(50.0, 30.0), 0x0000ffffU)
  assert_eq(cv.sample_canvas_rgba(70.0, 30.0), 0xffff00ffU)
  assert_eq(cv.sample_canvas_rgba(40.5, 0.5), 0x00000000U)
  // Cropped bottom-right quad (80..120, 0..40): solid Yellow
  assert_eq(cv.sample_canvas_rgba(100.0, 20.0), 0xffff00ffU)
  // Incremental vs full redraw bit-exact match
  assert_eq(host.canvas_diff_against_full_redraw(app, canvas_h.val.view_id()), 0)

  // Unmount dynamic child -> child image auto-unregistered in OwnerScope::on_cleanup
  show_child.val.unwrap().set(false)
  assert_true(host.tick(app))
  assert_eq(app.active_registered_image_count(), 2)
  assert_eq(host.active_registered_image_count(), 2)
  // Idempotent unregister on already-unregistered handle returns false
  assert_false(app.unregister_image(h_child_ref.val))

  // Reconnect to fresh host_gen=2 -> FLAG_FULL_SYNC re-registers surviving 2 images ascending
  let host2 = @ui.VirtualMobileHost::new(host_gen=2, pool_start_id=100)
  assert_true(app.reconnect(2, 390.0, 844.0, 2.0, host.text_pool()))
  host.destroy()
  assert_true(host.text_pool().is_clean())
  assert_true(host2.tick(app))
  assert_eq(host2.active_registered_image_count(), 2)
  let cv2 = host2.view(canvas_h.val.view_id()).unwrap()
  assert_eq(cv2.sample_canvas_rgba(50.0, 10.0), 0xff0000ffU)

  // Explicit root unregister via UiApp::unregister_image on fast path
  assert_true(app.unregister_image(h_rgba_ref.val))
  assert_true(host2.tick(app))
  assert_eq(app.active_registered_image_count(), 1)
  assert_eq(host2.active_registered_image_count(), 1)

  // Dispose cleans up remaining registered images & passes is_clean / is_strictly_clean
  assert_true(app.dispose(host2.text_pool()))
  host2.destroy()
  assert_eq(app.active_registered_image_count(), 0)
  assert_true(app.is_clean())
  assert_true(app.is_strictly_clean())
  assert_true(host2.text_pool().is_clean())
}

///|
test "M-01 typography (font_weight, bind_font_weight, text_align, max_lines, ellipsis) and MeasureCache invalidation (R-02)" {
  let weight_atom : Ref[@delta.Atom[@ui.FontWeight]?] = Ref(None)
  let t_reg : Ref[@ui.ViewHandle] = Ref(@ui.ViewHandle::invalid())
  let t_bold : Ref[@ui.ViewHandle] = Ref(@ui.ViewHandle::invalid())
  let t_dyn : Ref[@ui.ViewHandle] = Ref(@ui.ViewHandle::invalid())
  let t_clamp : Ref[@ui.ViewHandle] = Ref(@ui.ViewHandle::invalid())
  let t_full : Ref[@ui.ViewHandle] = Ref(@ui.ViewHandle::invalid())

  let app = @ui.UiApp::mount(ctx => {
    let w = ctx.atom(@ui.FontWeight::Regular)
    weight_atom.val = Some(w)
    (@ui.column(ctx)
    ..style(
      @layout.flex_column()
        .with_width(@layout.px(120.0))
        .with_align_items(@layout.AlignItems::FlexStart),
    )
    ..children(c => {
      t_reg.val = (@ui.static_text(c, "Typography")
      ..font_size(16.0)
      ..font_weight(@ui.FontWeight::Regular)).handle()

      t_bold.val = (@ui.static_text(c, "Typography")
      ..font_size(16.0)
      ..font_weight(@ui.FontWeight::Bold)
      ..text_align(@ui.TextAlign::Center)
      ..ellipsis(true)).handle()

      t_dyn.val = (@ui.static_text(c, "ReactiveWeight")
      ..text_style(@layout.TextStyle::default().with_font_family("Inter"))
      ..font_size(16.0)
      ..bind_font_weight(() => w.get())
      ..text_align(@ui.TextAlign::End)).handle()

      let long_str = "A very long paragraph that wraps across more than four lines inside 120px"
      t_full.val = (@ui.static_text(c, long_str)..font_size(16.0)).handle()
      t_clamp.val = (@ui.static_text(c, long_str)
      ..font_size(16.0)
      ..max_lines(2)
      ..ellipsis(true)).handle()
    })).mount()
  }).unwrap()

  let host = @ui.VirtualMobileHost::new()
  assert_true(host.tick(app))

  let v_reg = host.view(t_reg.val.view_id()).unwrap()
  let v_bold = host.view(t_bold.val.view_id()).unwrap()
  let v_dyn = host.view(t_dyn.val.view_id()).unwrap()
  let v_full = host.view(t_full.val.view_id()).unwrap()
  let v_clamp = host.view(t_clamp.val.view_id()).unwrap()

  // Bold width > Regular width
  assert_true(v_bold.rect.width() > v_reg.rect.width())
  // max_lines=2 strictly clamps height vs unclamped
  assert_true(v_clamp.rect.height() < v_full.rect.height())
  assert_eq(v_clamp.rect.height(), 16.0 * 1.25 * 2.0)

  // Verify FourPartyTextPool received exact typography metadata & preserved custom font_family
  let reg_tid = v_reg.shaped_text.unwrap().shaped_text_id()
  let bold_tid = v_bold.shaped_text.unwrap().shaped_text_id()
  let dyn_tid = v_dyn.shaped_text.unwrap().shaped_text_id()
  let clamp_tid = v_clamp.shaped_text.unwrap().shaped_text_id()
  assert_eq(host.text_pool().font_weight_of(reg_tid), Some(400))
  assert_eq(host.text_pool().text_align_of(reg_tid), Some(0))
  assert_eq(host.text_pool().ellipsis_of(reg_tid), Some(false))
  assert_eq(host.text_pool().font_family_of(reg_tid), Some("system"))
  assert_eq(host.text_pool().font_weight_of(bold_tid), Some(700))
  assert_eq(host.text_pool().text_align_of(bold_tid), Some(1))
  assert_eq(host.text_pool().ellipsis_of(bold_tid), Some(true))
  assert_eq(host.text_pool().font_weight_of(dyn_tid), Some(400))
  assert_eq(host.text_pool().text_align_of(dyn_tid), Some(2))
  assert_eq(host.text_pool().font_family_of(dyn_tid), Some("Inter"))
  assert_eq(host.text_pool().max_lines_of(clamp_tid), Some(2))
  assert_eq(host.text_pool().ellipsis_of(clamp_tid), Some(true))

  // Reactive bind_font_weight invalidates MeasureCache and increases width
  let old_dyn_w = v_dyn.rect.width()
  let measures_before = app.stats().text_measures
  weight_atom.val.unwrap().set(@ui.FontWeight::Bold)
  assert_true(host.tick(app))
  let v_dyn2 = host.view(t_dyn.val.view_id()).unwrap()
  assert_true(app.stats().text_measures > measures_before)
  assert_true(v_dyn2.rect.width() > old_dyn_w)
  let dyn_tid2 = v_dyn2.shaped_text.unwrap().shaped_text_id()
  assert_eq(host.text_pool().font_weight_of(dyn_tid2), Some(700))
  assert_eq(host.text_pool().text_align_of(dyn_tid2), Some(2))
  assert_eq(host.text_pool().font_family_of(dyn_tid2), Some("Inter"))

  assert_true(app.dispose(host.text_pool()))
  host.destroy()
  assert_true(app.is_clean())
  assert_true(host.text_pool().is_clean())
}

///|
test "M-01 form inputs (secure, keyboard_type, return_key_type, autocorrect, autofill, on_submit RC cleanup), clips_to_bounds, and plain scroll_view keyboard avoidance" {
  let show_form : Ref[@delta.Atom[Bool]?] = Ref(None)
  let submit_count : Ref[Int32] = Ref(0)
  let clipped_h : Ref[@ui.ViewHandle] = Ref(@ui.ViewHandle::invalid())
  let unclipped_h : Ref[@ui.ViewHandle] = Ref(@ui.ViewHandle::invalid())
  let sv_h : Ref[@ui.ViewHandle] = Ref(@ui.ViewHandle::invalid())
  let tf_bottom_h : Ref[@ui.ViewHandle] = Ref(@ui.ViewHandle::invalid())
  let tf_email_h : Ref[@ui.ViewHandle] = Ref(@ui.ViewHandle::invalid())

  let app = @ui.UiApp::mount(
    ctx => {
      let vis = ctx.atom(true)
      show_form.val = Some(vis)
      sv_h.val = (@ui.scroll_view(ctx)
      ..style(@layout.flex_column().with_size(@layout.px(390.0), @layout.px(800.0)))
      ..children(sc => {
        clipped_h.val = (@ui.box(sc)
        ..style(@layout.flex_column().with_size(@layout.px(120.0), @layout.px(60.0)))
        ..corner_radius(16.0)
        ..clips_to_bounds(true)).handle()

        unclipped_h.val = (@ui.box(sc)
        ..style(@layout.flex_column().with_size(@layout.px(120.0), @layout.px(500.0)))).handle()

        sc.mount_dynamic(() => vis.get(), fc => {
          tf_email_h.val = (@ui.text_field(fc)
          ..style(@layout.flex_column().with_size(@layout.px(300.0), @layout.px(44.0)))
          ..autofill(@ui_wire.AutofillKind::Email)
          ..keyboard_type(@ui_wire.KeyboardType::Email)
          ..return_key_type(@ui_wire.ReturnKeyType::Next)
          ..autocorrect(true)).handle()

          tf_bottom_h.val = (@ui.text_field(fc)
          ..style(@layout.flex_column().with_size(@layout.px(300.0), @layout.px(44.0)))
          ..secure(true)
          ..autofill(@ui_wire.AutofillKind::Password)
          ..keyboard_type(@ui_wire.KeyboardType::Default)
          ..return_key_type(@ui_wire.ReturnKeyType::Done)
          ..on_submit(() => submit_count.val = submit_count.val + 1)).handle()
        })
      })).handle()
    },
    width=390.0,
    height=800.0,
  ).unwrap()

  let host = @ui.VirtualMobileHost::new()
  assert_true(host.tick(app))

  // Verify clips_to_bounds
  assert_true(host.view(clipped_h.val.view_id()).unwrap().box_style.clips_to_bounds())
  assert_false(host.view(unclipped_h.val.view_id()).unwrap().box_style.clips_to_bounds())

  // Verify TextField props
  let v_email = host.view(tf_email_h.val.view_id()).unwrap().text_input_props.unwrap()
  assert_eq(v_email.autofill_kind(), @ui_wire.AutofillKind::Email)
  assert_eq(v_email.keyboard_type(), @ui_wire.KeyboardType::Email)
  assert_eq(v_email.return_key_type(), @ui_wire.ReturnKeyType::Next)
  assert_true(v_email.autocorrect())
  assert_false(v_email.secure())

  let v_pw = host.view(tf_bottom_h.val.view_id()).unwrap().text_input_props.unwrap()
  assert_true(v_pw.secure())
  assert_false(v_pw.autocorrect()) // default false
  assert_eq(v_pw.autofill_kind(), @ui_wire.AutofillKind::Password)
  assert_eq(v_pw.return_key_type(), @ui_wire.ReturnKeyType::Done)

  // Verify on_submit dispatch via uplink TextInputSubmit
  let submit_pkt = host.encode_text_input_submit(tf_bottom_h.val.view_id())
  assert_true(app.enqueue_event_bytes(submit_pkt))
  assert_true(host.tick(app))
  assert_eq(submit_count.val, 1)

  // Verify plain scroll_view keyboard avoidance (D-08, N-04) WITHOUT any layout dirty mark!
  // tf_bottom is at y = 60 + 500 + 44 = 604..648 inside scroll_view (h=800).
  // Focusing tf_bottom + raising keyboard_inset=300 makes visible_bottom = 800 - 300 = 500.
  let sv_before = host.view(sv_h.val.view_id()).unwrap()
  let base_ch = sv_before.scroll_props.unwrap().content_height()
  assert_eq(sv_before.scroll_offset_y, 0.0)

  let focus_pkt = host.encode_text_input_focus(tf_bottom_h.val.view_id(), focused=true)
  assert_true(app.enqueue_event_bytes(focus_pkt))
  assert_true(host.tick(app))

  // Now raise keyboard_inset ALONE (need_layout == false fast path per N-04)
  let kb_up = host.encode_environment(
    dark_mode=false,
    width=390.0,
    height=800.0,
    scale=2.0,
    keyboard_inset=300.0,
    font_scale=1.0,
  )
  assert_true(app.enqueue_event_bytes(kb_up))
  let solves_before_kb = app.stats().layout_solves
  assert_true(host.tick(app))
  // Fast path: 0 layout solves needed when only keyboard_inset changed!
  assert_eq(app.stats().layout_solves, solves_before_kb)

  let sv_kb = host.view(sv_h.val.view_id()).unwrap()
  let kb_props = sv_kb.scroll_props.unwrap()
  assert_true(kb_props.content_height() >= base_ch + 299.0)
  // tf_bottom bottom = 648, visible_bottom = 500 -> offset_y must be >= 148
  assert_true(sv_kb.scroll_offset_y >= 148.0)
  assert_true(sv_kb.scroll_offset_y <= 604.0)

  // Keyboard dismiss restores content_height and clamps offset_y back to base range (0 layout solves)
  let kb_down = host.encode_environment(
    dark_mode=false,
    width=390.0,
    height=800.0,
    scale=2.0,
    keyboard_inset=0.0,
    font_scale=1.0,
  )
  assert_true(app.enqueue_event_bytes(kb_down))
  let solves_before_dismiss = app.stats().layout_solves
  assert_true(host.tick(app))
  assert_eq(app.stats().layout_solves, solves_before_dismiss)
  let sv_after = host.view(sv_h.val.view_id()).unwrap()
  assert_eq(sv_after.scroll_props.unwrap().content_height(), base_ch)
  assert_eq(sv_after.scroll_offset_y, 0.0)

  // Dynamic unmount of form clears on_submit callback slot (zero Perceus RC retention)
  assert_eq(app.active_callback_slot_count(), 1)
  show_form.val.unwrap().set(false)
  assert_true(host.tick(app))
  assert_eq(app.active_callback_slot_count(), 0)

  assert_true(app.dispose(host.text_pool()))
  host.destroy()
  assert_true(app.is_clean())
  assert_true(host.text_pool().is_clean())
}
