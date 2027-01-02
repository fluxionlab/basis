///|
test "M-01 S-1.1 Pressable: children, on_press, on_press_state, pointer_events, disabled/bind_disabled reset, pressed_opacity, hit_slop, clean teardown" {
  let host = @ui.VirtualMobileHost::new()
  let press_count = Ref(0)
  let state_log : Array[Bool] = []
  let pointer_log : Array[@ui.PointerKind] = []
  let disabled_atom : Ref[@delta.Atom[Bool]?] = Ref(None)
  let app = @ui.UiApp::mount(ctx => {
    let is_disabled = ctx.atom(false)
    disabled_atom.val = Some(is_disabled)
    @ui.column(ctx)
    ..children(c => {
      @ui.pressable(c)
      ..a11y(label="Card Pressable")
      ..test_id("card.pressable")
      ..pressed_opacity(0.6)
      ..hit_slop_edges(top=6.0, left=8.0, bottom=10.0, right=12.0)
      ..bind_disabled(() => is_disabled.get())
      ..on_press(() => press_count.val = press_count.val + 1)
      ..on_press_state(active => state_log.push(active))
      ..on_pointer(ev => pointer_log.push(ev.kind()))
      ..children(inner => {
        @ui.static_text(inner, "Inner Title")
        ..test_id("card.title")
        .mount()
      })
      .mount()
    })
    .mount()
  }).unwrap()

  assert_true(host.tick(app))
  let pv = host.find_by_test_id("card.pressable").unwrap()
  assert_eq(pv.kind, @ui_wire.ViewKind::Pressable)
  assert_eq(pv.box_style.a11y_role(), @ui_wire.A11yRole::Button)
  assert_eq(pv.box_style.a11y_label(), "Card Pressable")
  assert_eq(pv.box_style.test_id(), "card.pressable")
  assert_true(pv.box_style.pointer_events())
  assert_false(pv.box_style.disabled())
  assert_eq(pv.box_style.pressed_opacity(), 0.6)
  assert_eq(pv.box_style.hit_slop_top(), 6.0)
  assert_eq(pv.box_style.hit_slop_left(), 8.0)
  assert_eq(pv.box_style.hit_slop_bottom(), 10.0)
  assert_eq(pv.box_style.hit_slop_right(), 12.0)
  assert_eq(pv.children.length(), 1)
  assert_eq(
    host.find_by_test_id("card.title").unwrap().view_id,
    pv.children[0],
  )

  // Press + Down/Up/Cancel transitions
  assert_true(app.enqueue_event_bytes(host.encode_pointer(pv.view_id, Down, 5.0, 5.0)))
  assert_true(app.enqueue_event_bytes(host.encode_pointer(pv.view_id, Up, 5.0, 5.0)))
  assert_true(app.enqueue_event_bytes(host.encode_press(pv.view_id)))
  assert_true(host.tick(app))
  assert_eq(press_count.val, 1)
  assert_eq(state_log, [true, false])
  assert_eq(pointer_log, [@ui.PointerKind::Down, @ui.PointerKind::Up])

  // PointerDown -> PointerCancel resets press state
  assert_true(app.enqueue_event_bytes(host.encode_pointer(pv.view_id, Down, 5.0, 5.0)))
  assert_true(app.enqueue_event_bytes(host.encode_pointer(pv.view_id, Cancel, 5.0, 5.0)))
  assert_true(host.tick(app))
  assert_eq(state_log, [true, false, true, false])

  // PointerDown, then reactive bind_disabled flips true -> resets on_press_state(false) and blocks subsequent Press/Pointer!
  assert_true(app.enqueue_event_bytes(host.encode_pointer(pv.view_id, Down, 5.0, 5.0)))
  assert_true(host.tick(app))
  assert_eq(state_log, [true, false, true, false, true])

  disabled_atom.val.unwrap().set(true)
  assert_true(host.tick(app))
  assert_eq(state_log, [true, false, true, false, true, false])
  assert_true(host.find_by_test_id("card.pressable").unwrap().box_style.disabled())

  let prev_ptr_len = pointer_log.length()
  assert_true(app.enqueue_event_bytes(host.encode_pointer(pv.view_id, Down, 5.0, 5.0)))
  assert_true(app.enqueue_event_bytes(host.encode_pointer(pv.view_id, Up, 5.0, 5.0)))
  assert_true(app.enqueue_event_bytes(host.encode_press(pv.view_id)))
  assert_true(host.tick(app))
  assert_eq(press_count.val, 1)
  assert_eq(pointer_log.length(), prev_ptr_len)
  assert_eq(state_log, [true, false, true, false, true, false])

  // Re-enabling restores press delivery.
  disabled_atom.val.unwrap().set(false)
  assert_true(host.tick(app))
  assert_false(host.find_by_test_id("card.pressable").unwrap().box_style.disabled())
  assert_true(app.enqueue_event_bytes(host.encode_press(pv.view_id)))
  assert_true(host.tick(app))
  assert_eq(press_count.val, 2)

  // Clean teardown
  disabled_atom.val = None
  host.destroy()
  assert_true(app.dispose(host.text_pool()))
  assert_true(app.is_strictly_clean())
  assert_true(host.text_pool().is_clean())
}

///|
test "M-01 S-1.1 Pressable on_press_state alone sets pointer_events=true and resets on reconnect" {
  let host1 = @ui.VirtualMobileHost::new(host_gen=1)
  let host2 = @ui.VirtualMobileHost::new(host_gen=2)
  let state_log : Array[Bool] = []
  let app = @ui.UiApp::mount(ctx => {
    @ui.pressable(ctx)
    ..test_id("state.only")
    ..hit_slop(12.0)
    ..on_press_state(active => state_log.push(active))
    .mount()
  }).unwrap()

  assert_true(host1.tick(app))
  let pv = host1.find_by_test_id("state.only").unwrap()
  assert_true(pv.box_style.pointer_events())
  assert_eq(pv.box_style.hit_slop_top(), 12.0)
  assert_eq(pv.box_style.hit_slop_left(), 12.0)
  assert_eq(pv.box_style.hit_slop_bottom(), 12.0)
  assert_eq(pv.box_style.hit_slop_right(), 12.0)

  assert_true(app.enqueue_event_bytes(host1.encode_pointer(pv.view_id, Down, 2.0, 2.0)))
  assert_true(host1.tick(app))
  assert_eq(state_log, [true])

  // Reconnect resets active press state cleanly.
  host1.destroy()
  assert_true(app.reconnect(2, 390.0, 844.0, 2.0, host1.text_pool()))
  assert_eq(state_log, [true, false])
  assert_true(host1.text_pool().is_clean())
  assert_true(host2.tick(app))
  assert_true(host2.find_by_test_id("state.only") is Some(_))

  host2.destroy()
  assert_true(app.dispose(host2.text_pool()))
  assert_true(app.is_strictly_clean())
  assert_true(host2.text_pool().is_clean())
}

///|
test "M-01 S-1.1 ButtonBuilder enhancements: default Center align, Start/Center/End, font_weight/bind_font_weight, max_lines, ellipsis, disabled, hit_slop, pressed_opacity, test_id" {
  let host = @ui.VirtualMobileHost::new()
  let presses = Ref(0)
  let weight_atom : Ref[@delta.Atom[@ui.FontWeight]?] = Ref(None)
  let disabled_atom : Ref[@delta.Atom[Bool]?] = Ref(None)

  let app = @ui.UiApp::mount(ctx => {
    let w = ctx.atom(@ui.FontWeight::Medium)
    let dis = ctx.atom(false)
    weight_atom.val = Some(w)
    disabled_atom.val = Some(dis)
    @ui.column(ctx)
    ..children(c => {
      @ui.static_button(c, "Default Centered")
      ..test_id("btn.default")
      .mount()

      @ui.static_button(c, "Start Truncated Button Label")
      ..test_id("btn.start")
      ..text_align(@ui.TextAlign::Start)
      ..max_lines(2)
      ..ellipsis(true)
      ..bind_font_weight(() => w.get())
      ..bind_disabled(() => dis.get())
      ..pressed_opacity(0.75)
      ..hit_slop_edges(top=4.0, left=6.0, bottom=8.0, right=10.0)
      ..on_press(() => presses.val = presses.val + 1)
      .mount()

      @ui.static_button(c, "End Bold")
      ..test_id("btn.end")
      ..text_align(@ui.TextAlign::End)
      ..font_weight(@ui.FontWeight::Bold)
      ..text_style(@layout.TextStyle::default().with_font_size(18.0))
      ..disabled(true)
      ..hit_slop(10.0)
      ..on_press(() => presses.val = presses.val + 100)
      .mount()
    })
    .mount()
  }).unwrap()

  assert_true(host.tick(app))
  let pool = host.text_pool()

  // Default button has text_align = Center (1)
  let b_def = host.find_by_test_id("btn.default").unwrap()
  let def_tid = b_def.shaped_text.unwrap().shaped_text_id()
  assert_eq(pool.text_align_of(def_tid), Some(1))
  assert_eq(pool.ellipsis_of(def_tid), Some(false))

  // Start button reflects Start(0), max_lines=2, ellipsis=true, Medium(500), pressed_opacity=0.75, hit_slop_edges
  let b_start = host.find_by_test_id("btn.start").unwrap()
  let start_tid = b_start.shaped_text.unwrap().shaped_text_id()
  assert_eq(pool.text_align_of(start_tid), Some(0))
  assert_eq(pool.max_lines_of(start_tid), Some(2))
  assert_eq(pool.ellipsis_of(start_tid), Some(true))
  assert_eq(pool.font_weight_of(start_tid), Some(500))
  assert_eq(b_start.box_style.pressed_opacity(), 0.75)
  assert_eq(b_start.box_style.hit_slop_top(), 4.0)
  assert_eq(b_start.box_style.hit_slop_left(), 6.0)
  assert_eq(b_start.box_style.hit_slop_bottom(), 8.0)
  assert_eq(b_start.box_style.hit_slop_right(), 10.0)

  // End button preserves End(2) even after .text_style(...), and blocks disabled press!
  let b_end = host.find_by_test_id("btn.end").unwrap()
  let end_tid = b_end.shaped_text.unwrap().shaped_text_id()
  assert_eq(pool.text_align_of(end_tid), Some(2))
  assert_eq(pool.font_size_of(end_tid), Some(18.0))
  assert_true(b_end.box_style.disabled())
  assert_eq(b_end.box_style.hit_slop_top(), 10.0)

  assert_true(app.enqueue_event_bytes(host.encode_press(b_start.view_id)))
  assert_true(app.enqueue_event_bytes(host.encode_press(b_end.view_id)))
  assert_true(host.tick(app))
  assert_eq(presses.val, 1)

  // Reactive bind_font_weight & bind_disabled updates
  weight_atom.val.unwrap().set(@ui.FontWeight::Bold)
  disabled_atom.val.unwrap().set(true)
  assert_true(host.tick(app))
  let b_start2 = host.find_by_test_id("btn.start").unwrap()
  assert_eq(
    pool.font_weight_of(b_start2.shaped_text.unwrap().shaped_text_id()),
    Some(700),
  )
  assert_true(b_start2.box_style.disabled())
  assert_true(app.enqueue_event_bytes(host.encode_press(b_start2.view_id)))
  assert_true(host.tick(app))
  assert_eq(presses.val, 1)

  weight_atom.val = None
  disabled_atom.val = None
  host.destroy()
  assert_true(app.dispose(host.text_pool()))
  assert_true(app.is_strictly_clean())
  assert_true(host.text_pool().is_clean())
}

///|
test "M-01 S-1.1 ContainerBuilder::blocks_pointer_events sets bit 2 without setting pointer_events bit 0" {
  let host = @ui.VirtualMobileHost::new()
  let app = @ui.UiApp::mount(ctx => {
    @ui.column(ctx)
    ..children(c => {
      @ui.box(c)
      ..test_id("blocker")
      ..blocks_pointer_events(true)
      .mount()

      @ui.box(c)
      ..test_id("passthrough")
      ..blocks_pointer_events(false)
      .mount()
    })
    .mount()
  }).unwrap()

  assert_true(host.tick(app))
  let blocker = host.find_by_test_id("blocker").unwrap()
  assert_true(blocker.box_style.blocks_pointer_events())
  assert_false(blocker.box_style.pointer_events())
  assert_false(blocker.box_style.disabled())
  assert_false(blocker.box_style.hidden())

  let passthrough = host.find_by_test_id("passthrough").unwrap()
  assert_false(passthrough.box_style.blocks_pointer_events())
  assert_false(passthrough.box_style.pointer_events())

  host.destroy()
  assert_true(app.dispose(host.text_pool()))
  assert_true(app.is_strictly_clean())
  assert_true(host.text_pool().is_clean())
}

///|
test "M-01 S-1.1 All 12 Builders expose test_id decoupled from a11y_label and VirtualMobileHost::find_by_test_id matches ascending non-empty ids" {
  let host = @ui.VirtualMobileHost::new()
  let nav_ctrl = @ui.NavController::new()
  let sheet_ctrl = @ui.BottomSheetController::new()
  let modal_ctrl = @ui.ModalDialogController::new()

  let app = @ui.UiApp::mount(ctx => {
    let rx_items = @delta.rx_list(ctx.runtime(), ["r1"])
    @ui.stack(ctx)
    ..a11y(label="A11y Stack")
    ..test_id("tid.container")
    ..children(s => {
      @ui.column(s)
      ..children(c => {
        @ui.pressable(c)
        ..a11y(label="A11y Pressable")
        ..test_id("tid.pressable")
        .mount()

        @ui.static_button(c, "Btn")
        ..a11y(label="A11y Button")
        ..test_id("tid.button")
        .mount()

        @ui.static_text(c, "Txt")
        ..a11y(label="A11y Text")
        ..test_id("tid.text")
        .mount()

        @ui.image(c, "asset://icon.png")
        ..a11y(label="A11y Image")
        ..test_id("tid.image")
        .mount()

        @ui.scroll_view(c)
        ..a11y(label="A11y Scroll")
        ..test_id("tid.scroll")
        .mount()

        @ui.text_field(c)
        ..a11y(label="A11y Field")
        ..test_id("tid.textfield")
        .mount()

        @ui.canvas_view(c)
        ..a11y(label="A11y Canvas")
        ..test_id("tid.canvas")
        .mount()

        @ui.virtual_list(
          c,
          rx_items,
          key_of=x => x,
          estimate_size=(_, _) => (100.0, 20.0),
          render_row=(rc, item) => @ui.static_text(rc, item.peek_item()).mount(),
        )
        ..a11y(label="A11y VList")
        ..test_id("tid.vlist")
        .mount()

        @ui.navigation_stack(c, controller=nav_ctrl, root=rc => {
          @ui.box(rc)..test_id("tid.dup").mount()
          @ui.box(rc)..test_id("tid.dup").mount()
        })
        ..a11y(label="A11y Nav")
        ..test_id("tid.nav")
        .mount()
      })
      .mount()

      @ui.bottom_sheet(s, controller=sheet_ctrl)
      ..a11y(label="A11y Sheet")
      ..test_id("tid.sheet")
      .mount()

      @ui.modal_dialog(s, controller=modal_ctrl)
      ..a11y(label="A11y Modal")
      ..test_id("tid.modal")
      .mount()
    })
    .mount()
  }).unwrap()

  assert_true(host.tick(app))

  // Empty query always returns None (even though unlabelled views have test_id == "").
  assert_true(host.find_by_test_id("") is None)
  assert_true(host.find_by_test_id("does.not.exist") is None)

  // All 12 Builders found by test_id with independent a11y_label preserved!
  let pairs : Array[(String, String)] = [
    ("tid.container", "A11y Stack"),
    ("tid.pressable", "A11y Pressable"),
    ("tid.button", "A11y Button"),
    ("tid.text", "A11y Text"),
    ("tid.image", "A11y Image"),
    ("tid.scroll", "A11y Scroll"),
    ("tid.textfield", "A11y Field"),
    ("tid.canvas", "A11y Canvas"),
    ("tid.vlist", "A11y VList"),
    ("tid.nav", "A11y Nav"),
    ("tid.sheet", "A11y Sheet"),
    ("tid.modal", "A11y Modal"),
  ]
  for pair in pairs {
    let v_by_tid = host.find_by_test_id(pair.0).unwrap()
    let v_by_a11y = host.find_by_a11y_label(pair.1).unwrap()
    assert_eq(v_by_tid.view_id, v_by_a11y.view_id)
    assert_eq(v_by_tid.box_style.test_id(), pair.0)
    assert_eq(v_by_tid.box_style.a11y_label(), pair.1)
  }

  // Duplicate test_id matches lowest view_id (ascending order).
  let nav_v = host.find_by_test_id("tid.nav").unwrap()
  let root_page = host.view(nav_v.children[0]).unwrap()
  let first_dup_id = root_page.children[0]
  let second_dup_id = root_page.children[1]
  assert_true(first_dup_id < second_dup_id)
  assert_eq(host.find_by_test_id("tid.dup").unwrap().view_id, first_dup_id)

  host.destroy()
  assert_true(app.dispose(host.text_pool()))
  assert_true(app.is_strictly_clean())
  assert_true(host.text_pool().is_clean())
}
