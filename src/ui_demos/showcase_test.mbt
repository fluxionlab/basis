///|
test "showcase_card_root deterministic trajectory on VirtualMobileHost" {
  let app = @ui.UiApp::mount(
    @ui_demos.showcase_card_root,
    host_gen=1,
    width=390.0,
    height=844.0,
    scale=2.0,
  ).unwrap()
  let host = @ui.VirtualMobileHost::new(host_gen=1)

  // Step 1: Initial mount flush (FLAG_FULL_SYNC)
  assert_true(host.tick(app))
  assert_eq(host.accepted_frames(), 1)
  assert_eq(host.root_children().length(), 1)
  assert_eq(app.stats().layout_solves, 1)
  assert_true(host.text_pool().measure_count() > 0)
  assert_eq(host.text_pool().violation_count(), 0)

  // Verify 5-level topology & initial values
  let root = host.find_by_a11y_label("Showcase Root").unwrap()
  let card = host.find_by_a11y_label("Profile Card").unwrap()
  let hdr = host.find_by_a11y_label("Header Row").unwrap()
  let avatar = host.find_by_a11y_label("User Avatar").unwrap()
  let title = host.find_by_a11y_label("Counter Title").unwrap()
  let subtitle = host.find_by_a11y_label("Status Subtitle").unwrap()
  let badge_stack = host.find_by_a11y_label("Badge Stack").unwrap()
  let badge_base = host.find_by_a11y_label("Badge Base").unwrap()
  let online_dot = host.find_by_a11y_label("Online Dot").unwrap()
  let btn_inc = host.find_by_a11y_label("Increment").unwrap()
  let btn_color = host.find_by_a11y_label("Toggle Color").unwrap()
  let btn_details = host.find_by_a11y_label("Toggle Details").unwrap()
  let footer = host.find_by_a11y_label("Footer").unwrap()

  assert_eq(root.kind, @ui_wire.ViewKind::Column)
  assert_eq(root.rect.width(), 390.0)
  assert_eq(root.rect.height(), 844.0)
  assert_eq(card.kind, @ui_wire.ViewKind::Box)
  assert_eq(card.rect.x(), 16.0)
  assert_eq(card.rect.y(), 16.0)
  assert_eq(card.rect.width(), 358.0)
  assert_eq(card.parent_id, root.view_id)
  assert_eq(hdr.parent_id, card.view_id)
  assert_eq(avatar.kind, @ui_wire.ViewKind::Image)
  assert_eq(avatar.image_source, "avatar://user-1")
  assert_eq(avatar.rect.width(), 0.0)
  assert_eq(avatar.rect.height(), 0.0)
  assert_eq(title.shaped_text.unwrap().text(), "Count: 0")
  assert_eq(
    subtitle.shaped_text.unwrap().text(),
    "Theme: Light | Avatar: pending",
  )
  // Verify Stack absolute positioning: Online Dot at top=2, right=2 inside 36x36 Badge Stack => x=22, y=2
  assert_eq(badge_stack.rect.width(), 36.0)
  assert_eq(badge_stack.rect.height(), 36.0)
  assert_eq(badge_base.rect.x(), 0.0)
  assert_eq(badge_base.rect.y(), 0.0)
  assert_eq(online_dot.rect.x(), 22.0)
  assert_eq(online_dot.rect.y(), 2.0)
  assert_eq(online_dot.rect.width(), 12.0)
  assert_eq(online_dot.rect.height(), 12.0)
  // Details Panel initially unmounted; card has [Header Row, Action Bar, Footer]
  assert_true(host.find_by_a11y_label("Details Panel") is None)
  assert_eq(card.children.length(), 3)
  assert_eq(card.children[2], footer.view_id)

  // Step 2: Idle frame => 0 ops, 0 layout solves, 0 text measures, submit not called
  let prev_submitted = host.accepted_frames()
  let prev_measures = host.text_pool().measure_count()
  assert_true(host.tick(app))
  assert_eq(app.stats().last_frame_ops, 0)
  assert_eq(app.stats().last_frame_layout_solves, 0)
  assert_eq(app.stats().last_frame_text_measures, 0)
  assert_eq(host.accepted_frames(), prev_submitted)
  assert_eq(host.text_pool().measure_count(), prev_measures)

  // Step 3: Toggle Color (pure visual update) => 0 layout solves, 0 text measures, 1 SetBoxStyle op
  let prev_solves = app.stats().layout_solves
  let prev_card_bg = card.box_style.bg_rgba()
  assert_true(app.enqueue_event_bytes(host.encode_press(btn_color.view_id)))
  assert_true(host.tick(app))
  assert_eq(app.stats().layout_solves, prev_solves)
  assert_eq(app.stats().last_frame_layout_solves, 0)
  assert_eq(app.stats().last_frame_text_measures, 0)
  assert_eq(host.text_pool().measure_count(), prev_measures)
  assert_eq(app.stats().last_frame_ops, 1)
  let card_after_color = host.find_by_a11y_label("Profile Card").unwrap()
  assert_true(card_after_color.box_style.bg_rgba() != prev_card_bg)
  assert_eq(
    card_after_color.box_style.bg_rgba(),
    @ui.Color::rgb(219, 234, 254).to_rgba_u32(),
  )

  // Step 4: Increment counter => text updates "Count: 0" -> "Count: 1", old ShapedTextId freed
  let old_title_tid = title.shaped_text.unwrap().shaped_text_id()
  assert_true(old_title_tid > 0)
  assert_true(app.enqueue_event_bytes(host.encode_press(btn_inc.view_id)))
  assert_true(host.tick(app))
  let title_after = host.find_by_a11y_label("Counter Title").unwrap()
  assert_eq(title_after.shaped_text.unwrap().text(), "Count: 1")
  let new_title_tid = title_after.shaped_text.unwrap().shaped_text_id()
  assert_true(new_title_tid != old_title_tid)
  assert_true(!host.text_pool().is_live(old_title_tid))
  assert_true(host.text_pool().is_live(new_title_tid))
  assert_eq(host.text_pool().violation_count(), 0)

  // Step 5: Async ImageLoaded intrinsic size backfill + stale request_id rejection
  let title_col_x_before = host
    .find_by_a11y_label("Title Column")
    .unwrap()
    .rect.x()
  let avatar_req = avatar.image_request_id
  assert_true(avatar_req > 0)
  // First send stale request_id -> must be ignored
  assert_true(
    app.enqueue_event_bytes(
      host.encode_image_loaded(avatar.view_id, avatar_req + 99, 500.0, 500.0),
    ),
  )
  assert_true(host.tick(app))
  assert_eq(app.stats().stale_image_events_ignored, 1)
  assert_eq(host.find_by_a11y_label("User Avatar").unwrap().rect.width(), 0.0)
  // Now send matching request_id -> 48x48 intrinsic size updates layout & shifts Title Column
  assert_true(
    app.enqueue_event_bytes(
      host.encode_image_loaded(avatar.view_id, avatar_req, 48.0, 48.0),
    ),
  )
  assert_true(host.tick(app))
  let avatar_loaded = host.find_by_a11y_label("User Avatar").unwrap()
  assert_eq(avatar_loaded.rect.width(), 48.0)
  assert_eq(avatar_loaded.rect.height(), 48.0)
  let title_col_x_after = host
    .find_by_a11y_label("Title Column")
    .unwrap()
    .rect.x()
  assert_true(title_col_x_after > title_col_x_before)
  assert_eq(
    host
    .find_by_a11y_label("Status Subtitle")
    .unwrap()
    .shaped_text.unwrap()
    .text(),
    "Theme: Light | Avatar: 48x48",
  )

  // Step 6: mount_dynamic show -> ping -> hide -> show preserves exact sibling index & cleans callbacks
  let base_callbacks = app.active_callback_slot_count()
  assert_true(app.enqueue_event_bytes(host.encode_press(btn_details.view_id)))
  assert_true(host.tick(app))
  let details_panel = host.find_by_a11y_label("Details Panel").unwrap()
  let card_with_details = host.find_by_a11y_label("Profile Card").unwrap()
  assert_eq(card_with_details.children.length(), 4)
  assert_eq(card_with_details.children[2], details_panel.view_id)
  assert_eq(card_with_details.children[3], footer.view_id)
  assert_eq(app.active_callback_slot_count(), base_callbacks + 1)
  // Click Ping Details (self-capturing ViewHandle callback)
  let ping_btn = host.find_by_a11y_label("Ping Details").unwrap()
  assert_true(app.enqueue_event_bytes(host.encode_press(ping_btn.view_id)))
  assert_true(host.tick(app))
  assert_eq(
    host
    .find_by_a11y_label("Details Text")
    .unwrap()
    .shaped_text.unwrap()
    .text(),
    "Details #1 (pings: 1)",
  )
  // Hide Details -> unmounted, callbacks drop back to baseline
  assert_true(app.enqueue_event_bytes(host.encode_press(btn_details.view_id)))
  assert_true(host.tick(app))
  assert_true(host.find_by_a11y_label("Details Panel") is None)
  assert_eq(
    host.find_by_a11y_label("Profile Card").unwrap().children.length(),
    3,
  )
  assert_eq(app.active_callback_slot_count(), base_callbacks)
  // Show Details again -> re-inserted at EXACT index 2 (before Footer at index 3)!
  assert_true(app.enqueue_event_bytes(host.encode_press(btn_details.view_id)))
  assert_true(host.tick(app))
  let details_panel2 = host.find_by_a11y_label("Details Panel").unwrap()
  let card_remounted = host.find_by_a11y_label("Profile Card").unwrap()
  assert_eq(card_remounted.children.length(), 4)
  assert_eq(card_remounted.children[2], details_panel2.view_id)
  assert_eq(card_remounted.children[3], footer.view_id)

  // Step 7: EnvironmentChanged (dark_mode + safe area)
  let card_y_before = card_remounted.rect.y()
  assert_true(
    app.enqueue_event_bytes(
      host.encode_environment(
        dark_mode=true,
        width=390.0,
        height=844.0,
        scale=2.0,
        safe_top=47.0,
        safe_left=0.0,
        safe_bottom=34.0,
        safe_right=0.0,
      ),
    ),
  )
  assert_true(host.tick(app))
  let card_after_env = host.find_by_a11y_label("Profile Card").unwrap()
  assert_eq(card_after_env.rect.y(), card_y_before + 47.0)
  assert_eq(
    host.find_by_a11y_label("Showcase Root").unwrap().box_style.bg_rgba(),
    @ui.Color::rgb(15, 23, 42).to_rgba_u32(),
  )
  assert_eq(
    host
    .find_by_a11y_label("Status Subtitle")
    .unwrap()
    .shaped_text.unwrap()
    .text(),
    "Theme: Dark | Avatar: 48x48",
  )

  // Step 8: Rejected frame recovery (confirmed baseline preserved, next flush resyncs)
  let seq_before_reject = app.confirmed_base_seq()
  host.reject_next_frame()
  assert_true(app.enqueue_event_bytes(host.encode_press(btn_inc.view_id)))
  assert_true(!host.tick(app))
  assert_eq(app.confirmed_base_seq(), seq_before_reject)
  assert_eq(app.stats().rejected_frames, 1)
  // Host still shows Count: 1 after reject
  assert_eq(
    host
    .find_by_a11y_label("Counter Title")
    .unwrap()
    .shaped_text.unwrap()
    .text(),
    "Count: 1",
  )
  // Retry flush emits FLAG_FULL_SYNC and brings host to Count: 2
  assert_true(host.tick(app))
  assert_true(app.confirmed_base_seq() > seq_before_reject)
  assert_eq(
    host
    .find_by_a11y_label("Counter Title")
    .unwrap()
    .shaped_text.unwrap()
    .text(),
    "Count: 2",
  )
  assert_eq(host.text_pool().violation_count(), 0)
  assert_eq(host.text_pool().premature_release_count(), 0)

  // Step 9: Reconnect to fresh host generation & brand-new FourPartyTextPool
  host.destroy()
  assert_true(
    app.reconnect(
      2,
      430.0,
      932.0,
      3.0,
      host.text_pool(),
      dark_mode=true,
      safe_area=@ui.SafeAreaInsets::new(top=59.0, bottom=34.0),
    ),
  )
  // Old pool must be 100% drained & zero violations BEFORE touching new pool!
  assert_eq(host.active_view_count(), 0)
  assert_true(host.text_pool().is_clean())
  assert_eq(host.text_pool().active_count(), 0)
  assert_eq(host.text_pool().violation_count(), 0)

  let host2 = @ui.VirtualMobileHost::new(host_gen=2, pool_start_id=5000)
  assert_true(host2.tick(app))
  // Preserved reactive state (Count: 2, Details Panel still mounted at index 2!)
  let title2 = host2.find_by_a11y_label("Counter Title").unwrap()
  let root2 = host2.find_by_a11y_label("Showcase Root").unwrap()
  assert_eq(root2.rect.width(), 430.0)
  assert_eq(root2.rect.height(), 932.0)
  assert_eq(title2.shaped_text.unwrap().text(), "Count: 2")
  assert_true(title2.shaped_text.unwrap().shaped_text_id() >= 5000)
  let card2 = host2.find_by_a11y_label("Profile Card").unwrap()
  let details2 = host2.find_by_a11y_label("Details Panel").unwrap()
  let footer2 = host2.find_by_a11y_label("Footer").unwrap()
  assert_eq(card2.children.length(), 4)
  assert_eq(card2.children[2], details2.view_id)
  assert_eq(card2.children[3], footer2.view_id)
  assert_eq(host2.text_pool().violation_count(), 0)
  assert_eq(host2.text_pool().premature_release_count(), 0)

  // Step 10: Direct dispose without next frame => strict zero-residual cleanliness
  host2.destroy()
  assert_true(app.dispose(host2.text_pool()))
  assert_eq(host2.active_view_count(), 0)
  assert_true(host2.text_pool().is_clean())
  assert_true(app.runtime_diagnostics().is_clean())
  assert_true(app.layout_diagnostics().is_clean())
  assert_true(app.is_clean())
}

///|
test "showcase_card_root golden trajectory invariants and cross-backend canonical JSON" {
  let traj = @ui_demos.run_showcase_golden_trajectory()
  assert_eq(traj.steps.length(), 15)
  assert_true(traj.final_app_clean)
  assert_true(traj.final_old_pool_clean)
  assert_true(traj.final_new_pool_clean)

  // Spot-check key per-step layered counters
  assert_eq(traj.steps[0].step_name, "initial_mount")
  assert_eq(traj.steps[0].layout_solves_delta, 1)
  assert_true(traj.steps[0].text_measures_delta > 0)
  assert_eq(traj.steps[1].step_name, "idle_frame")
  assert_eq(traj.steps[1].layout_solves_delta, 0)
  assert_eq(traj.steps[1].text_measures_delta, 0)
  assert_eq(traj.steps[1].frame_ops, 0)
  assert_eq(traj.steps[2].step_name, "toggle_color")
  assert_eq(traj.steps[2].layout_solves_delta, 0)
  assert_eq(traj.steps[2].text_measures_delta, 0)
  assert_eq(traj.steps[2].frame_ops, 1)
  assert_eq(traj.steps[4].step_name, "stale_image_ignored")
  assert_eq(traj.steps[4].stale_image_events_ignored, 1)
  assert_eq(traj.steps[11].step_name, "reject_increment")
  assert_true(!traj.steps[11].accepted)
  assert_eq(traj.steps[12].step_name, "resync_after_reject")
  assert_true(traj.steps[12].accepted)
  assert_eq(traj.steps[13].step_name, "reconnect_host2")
  assert_eq(traj.steps[13].host_gen, 2)
  assert_eq(traj.steps[14].step_name, "dispose_clean")
  assert_eq(traj.steps[14].layout_solves_delta, 0)
  assert_eq(traj.steps[14].text_measures_delta, 0)
  assert_eq(traj.steps[14].frame_ops, 0)
  assert_eq(traj.steps[14].active_views, 0)
  assert_eq(traj.steps[14].active_text_pool_entries, 0)
  assert_eq(traj.steps[14].pool_violations, 0)

  let json = traj.to_canonical_json()
  assert_eq(json, @ui_demos.showcase_golden_expected_json())
}
