///|
test "ViewCtx::focus_text_input and ViewCtx::dismiss_keyboard (single-line, multiline, wake, idempotency)" {
  let single_h : Ref[@ui.ViewHandle] = Ref(@ui.ViewHandle::invalid())
  let multi_h : Ref[@ui.ViewHandle] = Ref(@ui.ViewHandle::invalid())
  let btn_focus_single_h : Ref[@ui.ViewHandle] = Ref(@ui.ViewHandle::invalid())
  let btn_focus_multi_h : Ref[@ui.ViewHandle] = Ref(@ui.ViewHandle::invalid())
  let btn_dismiss_h : Ref[@ui.ViewHandle] = Ref(@ui.ViewHandle::invalid())
  let non_input_h : Ref[@ui.ViewHandle] = Ref(@ui.ViewHandle::invalid())
  let last_dismiss_result : Ref[Bool] = Ref(false)
  let focus_invalid_result : Ref[Bool] = Ref(true)
  let focus_non_input_result : Ref[Bool] = Ref(true)
  let out_of_frame_focus : Ref[((@ui.ViewHandle, Bool) -> Bool)?] = Ref(None)
  let out_of_frame_dismiss : Ref[(() -> Bool)?] = Ref(None)

  let app = @ui.UiApp::mount(ctx => {
    out_of_frame_focus.val = Some((h, f) => ctx.focus_text_input(h, f))
    out_of_frame_dismiss.val = Some(() => ctx.dismiss_keyboard())
    @ui.column(ctx)
    ..style(
      @layout.flex_column().with_gap(@layout.lp_px(8.0), @layout.lp_px(8.0)),
    )
    ..children(c => {
      non_input_h.val = @ui.box(c)
        ..style(
          @layout.flex_column().with_size(@layout.px(100.0), @layout.px(20.0)),
        )
        .handle()

      single_h.val = @ui.text_field(c)
        ..style(
          @layout.flex_column().with_size(@layout.px(240.0), @layout.px(40.0)),
        )
        ..placeholder("Single")
        .handle()

      multi_h.val = @ui.multiline_text_field(c)
        ..style(
          @layout.flex_column().with_size(@layout.px(240.0), @layout.px(80.0)),
        )
        ..placeholder("Multi")
        .handle()

      btn_focus_single_h.val = @ui.static_button(c, "Focus Single")
        ..on_press(() => {
          focus_invalid_result.val = c.focus_text_input(
            @ui.ViewHandle::invalid(),
            true,
          )
          focus_non_input_result.val = c.focus_text_input(non_input_h.val, true)
          let ok = c.focus_text_input(single_h.val, true)
          last_dismiss_result.val = ok
        })
        .handle()

      btn_focus_multi_h.val = @ui.static_button(c, "Focus Multi")
        ..on_press(() => {
          let ok = c.focus_text_input(multi_h.val, true)
          last_dismiss_result.val = ok
        })
        .handle()

      btn_dismiss_h.val = @ui.static_button(c, "Dismiss")
        ..on_press(() => last_dismiss_result.val = c.dismiss_keyboard())
        .handle()
    })
    .mount()
  }).unwrap()

  let wake_count : Ref[Int32] = Ref(0)
  app.set_wake_handler(Some(() => wake_count.val = wake_count.val + 1))

  let host = @ui.VirtualMobileHost::new()
  assert_true(host.tick(app))
  assert_eq(wake_count.val, 0)

  // Initial state: neither input focused; dismiss_keyboard is idempotent false and triggers no wake.
  assert_false(
    host.view(single_h.val.view_id()).unwrap().text_input_props
    .unwrap()
    .focused(),
  )
  assert_false(
    host.view(multi_h.val.view_id()).unwrap().text_input_props
    .unwrap()
    .focused(),
  )
  assert_false(out_of_frame_dismiss.val.unwrap()())
  assert_eq(wake_count.val, 0)

  // 1. Focus single-line input via ViewCtx::focus_text_input inside button press handler.
  assert_true(
    app.enqueue_event_bytes(host.encode_press(btn_focus_single_h.val.view_id())),
  )
  assert_true(host.tick(app))
  assert_false(focus_invalid_result.val)
  assert_false(focus_non_input_result.val)
  assert_true(last_dismiss_result.val)
  assert_true(
    host.view(single_h.val.view_id()).unwrap().text_input_props
    .unwrap()
    .focused(),
  )
  assert_true(app.text_input_state(single_h.val).unwrap().focused)

  // Verify downlink frame clears BASIS_UI_TEXT_INPUT_FLAG_FOCUSED on ViewCtx::dismiss_keyboard.
  let frames_before_dismiss = host.accepted_frames()
  assert_true(
    app.enqueue_event_bytes(host.encode_press(btn_dismiss_h.val.view_id())),
  )
  assert_true(host.tick(app))
  assert_true(last_dismiss_result.val)
  assert_eq(host.accepted_frames(), frames_before_dismiss + 1)
  let mut saw_single_blur_op = false
  for op in host.last_ops() {
    match op {
      @ui_wire.DownlinkOp::SetTextInputProps(view_id~, props~) =>
        if view_id == single_h.val.view_id() {
          assert_false(props.focused())
          saw_single_blur_op = true
        }
      _ => ()
    }
  }
  assert_true(saw_single_blur_op)
  let single_after = host.view(single_h.val.view_id()).unwrap().text_input_props.unwrap()
  assert_false(single_after.focused())
  assert_false(app.text_input_state(single_h.val).unwrap().focused)

  // Calling dismiss_keyboard again when nothing is focused returns false and emits no frame.
  let frames_before_noop = host.accepted_frames()
  assert_true(
    app.enqueue_event_bytes(host.encode_press(btn_dismiss_h.val.view_id())),
  )
  assert_true(host.tick(app))
  assert_false(last_dismiss_result.val)
  assert_eq(host.accepted_frames(), frames_before_noop)

  // 2. Focus multiline input via ViewCtx::focus_text_input, then dismiss via out-of-frame ViewCtx::dismiss_keyboard.
  assert_true(
    app.enqueue_event_bytes(host.encode_press(btn_focus_multi_h.val.view_id())),
  )
  assert_true(host.tick(app))
  assert_true(
    host.view(multi_h.val.view_id()).unwrap().text_input_props
    .unwrap()
    .focused(),
  )
  assert_true(app.text_input_state(multi_h.val).unwrap().focused)

  let wakes_before = wake_count.val
  assert_true(out_of_frame_dismiss.val.unwrap()())
  assert_eq(wake_count.val, wakes_before + 1)
  assert_true(host.tick(app))
  let mut saw_multi_blur_op = false
  for op in host.last_ops() {
    match op {
      @ui_wire.DownlinkOp::SetTextInputProps(view_id~, props~) =>
        if view_id == multi_h.val.view_id() {
          assert_false(props.focused())
          saw_multi_blur_op = true
        }
      _ => ()
    }
  }
  assert_true(saw_multi_blur_op)
  assert_false(
    host.view(multi_h.val.view_id()).unwrap().text_input_props
    .unwrap()
    .focused(),
  )
  assert_false(app.text_input_state(multi_h.val).unwrap().focused)

  // Idempotent out-of-frame dismiss_keyboard returns false and does not wake.
  let wakes_after = wake_count.val
  assert_false(out_of_frame_dismiss.val.unwrap()())
  assert_eq(wake_count.val, wakes_after)

  // 3. Out-of-frame ViewCtx::focus_text_input triggers wake and updates downlink frame for both inputs,
  //    then a single dismiss_keyboard blurs both simultaneously.
  assert_true(out_of_frame_focus.val.unwrap()(single_h.val, true))
  assert_eq(wake_count.val, wakes_after + 1)
  assert_true(out_of_frame_focus.val.unwrap()(multi_h.val, true))
  assert_true(host.tick(app))
  assert_true(
    host.view(single_h.val.view_id()).unwrap().text_input_props
    .unwrap()
    .focused(),
  )
  assert_true(
    host.view(multi_h.val.view_id()).unwrap().text_input_props
    .unwrap()
    .focused(),
  )

  let wakes_before_both = wake_count.val
  assert_true(out_of_frame_dismiss.val.unwrap()())
  assert_eq(wake_count.val, wakes_before_both + 1)
  assert_true(host.tick(app))
  assert_false(
    host.view(single_h.val.view_id()).unwrap().text_input_props
    .unwrap()
    .focused(),
  )
  assert_false(
    host.view(multi_h.val.view_id()).unwrap().text_input_props
    .unwrap()
    .focused(),
  )

  // 4. Native focus uplink followed by ViewCtx::dismiss_keyboard clears native focus cleanly.
  assert_true(
    app.enqueue_event_bytes(
      host.encode_text_input_snapshot(
        single_h.val.view_id(),
        text="hello",
        sel_start=5,
        sel_end=5,
        marked_start=-1,
        marked_end=-1,
        focused=true,
      ),
    ),
  )
  assert_true(host.tick(app))
  let live_ver = app.text_input_state(single_h.val).unwrap().version
  assert_true(live_ver > 0)
  assert_true(app.text_input_state(single_h.val).unwrap().focused)
  assert_true(out_of_frame_dismiss.val.unwrap()())
  assert_true(host.tick(app))
  let dismissed_snap = host.view(single_h.val.view_id()).unwrap().text_input_props.unwrap()
  assert_false(dismissed_snap.focused())
  assert_eq(dismissed_snap.basis_version(), live_ver)

  assert_true(app.dispose(host.text_pool()))
  host.destroy()
  // Disposed app: both ViewCtx APIs safely return false.
  assert_false(out_of_frame_focus.val.unwrap()(single_h.val, true))
  assert_false(out_of_frame_dismiss.val.unwrap()())
  assert_true(app.is_clean())
  assert_true(host.text_pool().is_clean())
}
