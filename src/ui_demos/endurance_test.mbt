///|
test "M-02 Step 1: 200-round composite Perceus RC self-capture + 50k virtual_list + nav + sheet + canvas + reject recovery" {
  let mut completed_rounds = 0
  let mut normal_teardowns = 0
  let mut abrupt_teardowns = 0
  for round = 0; round < 200; round = round + 1 {
    let dark = round % 2 == 1
    let app = @ui.UiApp::mount(
      @ui_demos.endurance_composite_root,
      host_gen=1,
      width=390.0,
      height=700.0,
      scale=2.0,
      dark_mode=dark,
      safe_area=@ui.SafeAreaInsets::new(
        top=20.0,
        left=0.0,
        bottom=16.0,
        right=0.0,
      ),
    ).unwrap()
    let host = @ui.VirtualMobileHost::new(host_gen=1, pool_start_id=1)
    assert_true(host.tick(app))

    assert_true(app.active_callback_slot_count() > 0)
    assert_eq(app.active_nav_overlay_count(), 1)
    assert_eq(app.active_canvas_count(), 0)

    let vl_view = host.find_by_a11y_label("Endurance Virtual List").unwrap()
    assert_true(vl_view.children.length() <= 14)
    assert_true(app.active_virtual_list_mounted_rows() <= 14)

    // 1. Tap nested card button + edit Row 1 input (focused) + scroll 50k virtual list.
    let card_btn = host.find_by_a11y_label("Endurance Card Action").unwrap()
    let row1_input = host.find_by_a11y_label("Endurance Row Input 1").unwrap()
    let edit_text = "R" + round.to_string()
    assert_true(app.enqueue_event_bytes(host.encode_press(card_btn.view_id)))
    assert_true(
      app.enqueue_event_bytes(
        host.encode_text_input_snapshot(
          row1_input.view_id,
          text=edit_text,
          sel_start=edit_text.length(),
          sel_end=edit_text.length(),
          marked_start=-1,
          marked_end=-1,
          focused=true,
        ),
      ),
    )
    let scroll_y = 600.0 + (round % 20).to_double() * 120.0
    assert_true(
      app.enqueue_event_bytes(
        host.encode_scroll(vl_view.view_id, 0.0, scroll_y),
      ),
    )
    assert_true(host.tick(app))

    let hdr = host.find_by_a11y_label("Endurance Header").unwrap()
    let hdr_text = hdr.shaped_text.unwrap().text()
    assert_true(hdr_text.contains("Taps:1"))
    assert_true(hdr_text.contains("Edit:" + edit_text))
    assert_true(app.active_virtual_list_mounted_rows() <= 14)
    let home_callbacks = app.active_callback_slot_count()
    assert_true(home_callbacks > 0)

    // 2. Host reject-next-frame + push detail page -> reject fails, recovery tick mounts detail + canvas.
    let push_btn = host.find_by_a11y_label("Endurance Push Detail").unwrap()
    host.reject_next_frame()
    assert_true(app.enqueue_event_bytes(host.encode_press(push_btn.view_id)))
    assert_false(host.tick(app))
    assert_eq(host.rejected_frames(), 1)
    assert_true(host.tick(app))
    assert_eq(app.active_canvas_count(), 1)
    assert_eq(app.active_nav_overlay_count(), 2)
    // Verify self-capturing callbacks on detail scroll_view + bottom_sheet + canvas are registered.
    assert_true(app.active_callback_slot_count() >= home_callbacks + 4)
    let detail_scroll = host
      .find_by_a11y_label("Endurance Detail Scroll")
      .unwrap()
    assert_true(
      app.enqueue_event_bytes(host.encode_scroll(detail_scroll.view_id, 0.0, 4.0)),
    )
    assert_true(host.tick(app))

    // 3. Open bottom sheet and invoke sheet action button (self-capturing callback).
    let open_sheet_btn = host
      .find_by_a11y_label("Endurance Open Sheet")
      .unwrap()
    assert_true(
      app.enqueue_event_bytes(host.encode_press(open_sheet_btn.view_id)),
    )
    assert_true(host.tick(app))

    let sheet_action_btn = host
      .find_by_a11y_label("Endurance Sheet Action")
      .unwrap()
    assert_true(
      app.enqueue_event_bytes(host.encode_press(sheet_action_btn.view_id)),
    )
    assert_true(host.tick(app))
    let detail_hdr = host.find_by_a11y_label("Endurance Detail Header").unwrap()
    assert_true(detail_hdr.shaped_text.unwrap().text().contains("Sheet:1"))

    // 4. Synchronous @locus canvas pointer capture + drag + dirty-rect redraw.
    let canvas_view = host.find_by_a11y_label("Endurance Canvas").unwrap()
    let canvas_handle = @ui.ViewHandle::from_id(canvas_view.view_id)
    let arb_down = app.canvas_pointer(
      1,
      canvas_handle,
      1,
      @ui.CanvasPointerKind::Down,
      40.0,
      60.0,
    )
    assert_eq(arb_down, 7)
    let arb_move = app.canvas_pointer(
      1,
      canvas_handle,
      1,
      @ui.CanvasPointerKind::Move,
      96.0,
      60.0,
    )
    assert_eq(arb_move, 7)
    assert_true(host.tick(app))

    if round == 0 || round == 1 || round == 198 || round == 199 {
      assert_eq(
        host.canvas_diff_against_full_redraw(app, canvas_view.view_id),
        0,
      )
    }

    // 5. Alternate teardown paths:
    //    Even rounds: pointer Up + dismiss sheet + pop detail + normal dispose.
    //    Odd rounds: active sheet + active canvas capture + dirty move with NO next tick -> abrupt dispose.
    if round % 2 == 0 {
      let arb_up = app.canvas_pointer(
        1,
        canvas_handle,
        1,
        @ui.CanvasPointerKind::Up,
        96.0,
        60.0,
      )
      assert_true(arb_up >= 1)
      let close_btn = host.find_by_a11y_label("Endurance Sheet Close").unwrap()
      assert_true(app.enqueue_event_bytes(host.encode_press(close_btn.view_id)))
      assert_true(host.tick(app))
      let pop_btn = host.find_by_a11y_label("Endurance Pop Detail").unwrap()
      assert_true(app.enqueue_event_bytes(host.encode_press(pop_btn.view_id)))
      assert_true(host.tick(app))
      assert_eq(app.active_canvas_count(), 0)
      assert_eq(app.active_nav_overlay_count(), 1)
      assert_eq(app.active_callback_slot_count(), home_callbacks)
      normal_teardowns = normal_teardowns + 1
    } else {
      let arb_move2 = app.canvas_pointer(
        1,
        canvas_handle,
        1,
        @ui.CanvasPointerKind::Move,
        116.0,
        60.0,
      )
      assert_eq(arb_move2, 7)
      abrupt_teardowns = abrupt_teardowns + 1
    }

    host.destroy()
    assert_true(app.dispose(host.text_pool()))

    // Per-round strict zero-leak assertions across all layers.
    assert_true(app.is_clean())
    assert_true(app.is_strictly_clean())
    assert_eq(app.active_view_count(), 0)
    assert_eq(app.active_callback_slot_count(), 0)
    assert_eq(app.active_canvas_count(), 0)
    assert_eq(app.active_nav_overlay_count(), 0)
    assert_eq(host.active_view_count(), 0)
    assert_true(host.text_pool().is_clean())
    assert_eq(host.text_pool().active_count(), 0)
    assert_eq(host.text_pool().violation_count(), 0)
    assert_eq(host.text_pool().premature_release_count(), 0)
    completed_rounds = completed_rounds + 1
  }
  assert_eq(completed_rounds, 200)
  assert_eq(normal_teardowns, 100)
  assert_eq(abrupt_teardowns, 100)
}
