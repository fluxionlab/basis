///|
test "ui_native select_root(3..4) mount canvas_pointer invalid and dispose" {
  assert_eq(@ui_native.select_root(-1), 0)
  assert_eq(@ui_native.select_root(7), 0)
  assert_eq(@ui_native.select_root(6), 1)
  assert_eq(@ui_native.select_root(5), 1)
  let inst5 = @ui_native.mount(1, 390.0, 844.0, 2.0, 0, 0.0, 0.0, 0.0, 0.0)
  assert_true(inst5 > 0)
  assert_eq(@ui_native.stat(inst5, 28), 3)
  assert_eq(@ui_native.dispose(inst5), 1)
  assert_eq(@ui_native.select_root(4), 1)
  let inst4 = @ui_native.mount(1, 390.0, 700.0, 2.0, 0, 20.0, 0.0, 16.0, 0.0)
  assert_true(inst4 > 0)
  assert_eq(@ui_native.stat(inst4, 27), 1)
  assert_eq(@ui_native.dispose(inst4), 1)
  assert_eq(@ui_native.select_root(3), 1)
  let inst = @ui_native.mount(1, 390.0, 600.0, 2.0, 0, 0.0, 0.0, 0.0, 0.0)
  assert_true(inst > 0)
  assert_eq(@ui_native.stat(inst, 14), 1)
  assert_eq(@ui_native.stat(inst, 26), 0)
  assert_eq(@ui_native.stat(inst, 27), 1)
  // Stale host_gen, invalid instance, invalid view_id, invalid pointer kind all return -1.
  assert_eq(@ui_native.canvas_pointer(0, 1, 1, 1, 1, 10.0, 10.0), -1)
  assert_eq(@ui_native.canvas_pointer(inst, 2, 1, 1, 1, 10.0, 10.0), -1)
  assert_eq(@ui_native.canvas_pointer(inst, 1, 9999, 1, 1, 10.0, 10.0), -1)
  assert_eq(@ui_native.canvas_pointer(inst, 1, 1, 1, 99, 10.0, 10.0), -1)
  // reconnect_ext rejects invalid keyboard_inset / font_scale and accepts valid extended params.
  assert_eq(
    @ui_native.reconnect_ext(
      inst, 2, 390.0, 600.0, 2.0, 0, 0.0, 0.0, 0.0, 0.0, -1.0, 1.0,
    ),
    0,
  )
  assert_eq(
    @ui_native.reconnect_ext(
      inst, 2, 390.0, 600.0, 2.0, 0, 0.0, 0.0, 0.0, 0.0, 0.0, 0.0,
    ),
    0,
  )
  assert_eq(
    @ui_native.reconnect_ext(
      inst, 2, 390.0, 600.0, 2.0, 0, 0.0, 0.0, 0.0, 0.0, 0.0, 99.0,
    ),
    0,
  )
  assert_eq(
    @ui_native.reconnect_ext(
      inst, 2, 390.0, 600.0, 2.0, 1, 20.0, 0.0, 16.0, 0.0, 120.0, 1.5,
    ),
    1,
  )
  assert_eq(@ui_native.stat(inst, 14), 2)
  assert_eq(@ui_native.stat(inst, 11), 1)
  assert_eq(@ui_native.dispose(inst), 1)
  assert_eq(@ui_native.stat(inst, 16), -1)
  assert_eq(@ui_native.canvas_pointer(inst, 1, 1, 1, 1, 10.0, 10.0), -1)
  assert_eq(@ui_native.select_root(0), 1)
}

///|
test "ui_native REQ-05: ctx.request_frame invokes native wake hook cleanly and disposes" {
  let wake_called = Ref(false)
  @ui_native.set_root(ctx => {
    @ui.column(ctx)
    ..children(col => {
      @ui.static_button(col, "Ping")
      ..on_press(() => {
        col.request_frame()
        wake_called.val = true
      })
      .mount()
      col.request_frame()
    })
    .mount()
  })
  let inst = @ui_native.mount(1, 390.0, 600.0, 2.0, 0, 0.0, 0.0, 0.0, 0.0)
  assert_true(inst > 0)
  assert_eq(@ui_native.stat(inst, 14), 1)
  assert_eq(@ui_native.dispose(inst), 1)
  assert_eq(@ui_native.select_root(0), 1)
}

///|
test "ui_native REQ-01: register_app_root replaces default root and disposes cleanly" {
  let mounted = Ref(0)
  @ui_native.register_app_root(ctx => {
    mounted.val = mounted.val + 1
    @ui.column(ctx)
    ..children(col => {
      @ui.static_text(col, "External App Root").mount()
      @ui.static_button(col, "Action").mount()
    })
    .mount()
  })
  let inst = @ui_native.mount(1, 390.0, 600.0, 2.0, 0, 0.0, 0.0, 0.0, 0.0)
  assert_true(inst > 0)
  assert_eq(mounted.val, 1)
  assert_eq(@ui_native.stat(inst, 12), 3)
  assert_eq(@ui_native.dispose(inst), 1)
  assert_eq(@ui_native.select_root(0), 1)
}
