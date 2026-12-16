///|
test "showcase_card_root deterministic trajectory on VirtualMobileHost" {
  let app = @ui.UiApp::mount(
    @ui.showcase_card_root,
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
  assert_eq(card.kind, @ui_wire.ViewKind::Box)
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
test "four-party text pool: shared ID staggered delete, same-frame A->B->A, and draw-in-flight deferral" {
  let pool = @ui.FourPartyTextPool::new()
  let r_a = pool.measure(
    "Alpha",
    @layout.TextStyle::default(),
    @layout.AvailableSpace::max_content(),
    @layout.AvailableSpace::max_content(),
  )
  let r_b = pool.measure(
    "Beta",
    @layout.TextStyle::default(),
    @layout.AvailableSpace::max_content(),
    @layout.AvailableSpace::max_content(),
  )
  let id_a = r_a.shaped_text_id().to_u64().to_int()
  let id_b = r_b.shaped_text_id().to_u64().to_int()
  assert_true(id_a > 0 && id_b > 0 && id_a != id_b)

  // Two views share id_a; layout releases id_a while both views still hold it
  assert_true(pool.view_acquire(id_a))
  assert_true(pool.view_acquire(id_a))
  pool.release(r_a.shaped_text_id())
  assert_true(pool.is_live(id_a))
  // First view deleted -> id_a MUST remain live for second view
  assert_true(pool.view_retire(id_a))
  assert_true(pool.is_live(id_a))

  // Same-frame A -> B -> A with acquire-before-retire & candidate staging
  assert_true(pool.stage_candidate(id_b))
  assert_true(pool.stage_candidate(id_a))
  assert_true(pool.view_acquire(id_b))
  assert_true(pool.view_acquire(id_a))
  assert_true(pool.view_retire(id_a))
  assert_true(pool.view_retire(id_b))
  assert_true(pool.end_candidate(id_b))
  assert_true(pool.end_candidate(id_a))
  assert_true(pool.is_live(id_a))
  assert_eq(pool.premature_release_count(), 0)

  // Draw-in-flight defers physical release even after last view retires
  assert_true(pool.begin_draw_flight(id_a))
  assert_true(pool.view_retire(id_a))
  assert_true(pool.is_live(id_a))
  assert_true(pool.end_draw_flight(id_a))
  assert_true(!pool.is_live(id_a))

  // Clean up id_b
  pool.release(r_b.shaped_text_id())
  assert_true(pool.is_clean())
}

///|
test "reorder_children emits ReorderChildren opcode and updates host order" {
  let list_ref : Ref[@ui.ViewHandle] = Ref(@ui.ViewHandle::invalid())
  let item_ids : Array[Int32] = []
  let app = @ui.UiApp::mount(ctx => {
    let h = @ui.column(ctx)
      ..a11y(label="List")
      ..children(c => {
        item_ids.push(@ui.static_text(c, "First").handle().view_id())
        item_ids.push(@ui.static_text(c, "Second").handle().view_id())
        item_ids.push(@ui.static_text(c, "Third").handle().view_id())
      })
      .handle()
    list_ref.val = h
  }).unwrap()
  let host = @ui.VirtualMobileHost::new()
  assert_true(host.tick(app))
  assert_eq(
    host.find_by_a11y_label("List").unwrap().children,
    [item_ids[0], item_ids[1], item_ids[2]],
  )

  let reordered = [item_ids[2], item_ids[0], item_ids[1]]
  assert_true(app.reorder_children(list_ref.val, reordered))
  assert_true(host.tick(app))
  assert_eq(host.find_by_a11y_label("List").unwrap().children, reordered)
  let mut saw_reorder = false
  for op in host.last_ops() {
    match op {
      @ui_wire.DownlinkOp::ReorderChildren(parent_id~, child_ids~) =>
        if parent_id == list_ref.val.view_id() && child_ids == reordered {
          saw_reorder = true
        }
      _ => ()
    }
  }
  assert_true(saw_reorder)

  host.destroy()
  assert_true(app.dispose(host.text_pool()))
  assert_true(host.text_pool().is_clean())
  assert_true(app.is_clean())
}

///|
test "pure visual text color update triggers 0 layout solves and 0 text measures" {
  let toggle_ref : Ref[(() -> Unit)?] = Ref(None)
  let app = @ui.UiApp::mount(ctx => {
    let highlight = ctx.atom(false)
    toggle_ref.val = Some(() => highlight.update(v => !v))
    @ui.column(ctx)
    ..children(c => {
      @ui.static_text(c, "Hello Visual")
      ..bind_color(() => {
        if highlight.get() {
          @ui.Color::rgb(220, 38, 38)
        } else {
          @ui.Color::rgb(15, 23, 42)
        }
      })
      ..a11y(label="Visual Text")
      .mount()
    })
    .mount()
  }).unwrap()
  let host = @ui.VirtualMobileHost::new()
  assert_true(host.tick(app))
  let before_solves = app.stats().layout_solves
  let before_measures = host.text_pool().measure_count()
  let before_tid = host
    .find_by_a11y_label("Visual Text")
    .unwrap()
    .shaped_text.unwrap()
    .shaped_text_id()

  // Toggle color -> pure visual path
  (toggle_ref.val.unwrap())()
  toggle_ref.val = None
  assert_true(host.tick(app))
  assert_eq(app.stats().layout_solves, before_solves)
  assert_eq(app.stats().last_frame_layout_solves, 0)
  assert_eq(app.stats().last_frame_text_measures, 0)
  assert_eq(host.text_pool().measure_count(), before_measures)
  assert_eq(app.stats().last_frame_ops, 1)
  let after_st = host
    .find_by_a11y_label("Visual Text")
    .unwrap()
    .shaped_text.unwrap()
  assert_eq(after_st.shaped_text_id(), before_tid)
  assert_eq(after_st.text_rgba(), @ui.Color::rgb(220, 38, 38).to_rgba_u32())
  assert_eq(host.text_pool().violation_count(), 0)
  assert_eq(host.text_pool().premature_release_count(), 0)

  host.destroy()
  assert_true(app.dispose(host.text_pool()))
  assert_true(host.text_pool().is_clean())
  assert_true(app.is_clean())
}

///|
test "dead parent scope aborts component mounting silently without leaks" {
  let leaked_ctx : Ref[@ui.ViewCtx?] = Ref(None)
  let app = @ui.UiApp::mount(ctx => {
    @ui.column(ctx)
    ..children(c => {
      c.component(sub => {
        leaked_ctx.val = Some(sub)
        @ui.static_text(sub, "Live").mount()
      })
    })
    .mount()
  }).unwrap()
  let host = @ui.VirtualMobileHost::new()
  assert_true(host.tick(app))
  host.destroy()
  assert_true(app.dispose(host.text_pool()))
  // Attempting to mount on disposed ViewCtx must silently abort and leave diagnostics clean
  let dead = leaked_ctx.val.unwrap()
  leaked_ctx.val = None
  assert_true(!@ui.box(dead).handle().is_valid())
  assert_true(!@ui.static_text(dead, "Orphan").handle().is_valid())
  assert_true(!@ui.static_button(dead, "Orphan").handle().is_valid())
  assert_true(!@ui.image(dead, "x://y").handle().is_valid())
  dead.mount_dynamic(() => true, b => @ui.static_text(b, "Orphan").mount())
  assert_true(app.is_clean())
}

///|
test "DEF-02 regression: rejected unmount of last root child resyncs empty FLAG_FULL_SYNC frame and stays idle after" {
  let visible_ref : Ref[@delta.Atom[Bool]?] = Ref(None)
  let app = @ui.UiApp::mount(ctx => {
    let visible = ctx.atom(true)
    visible_ref.val = Some(visible)
    ctx.mount_dynamic(() => visible.get(), branch => {
      @ui.static_text(branch, "Last Root Text")
      ..a11y(label="Only Child")
      .mount()
    })
  }).unwrap()
  let host = @ui.VirtualMobileHost::new()

  // Initial mount: 1 text view active in host & text pool
  assert_true(host.tick(app))
  assert_eq(host.active_view_count(), 1)
  assert_eq(host.text_pool().active_count(), 1)

  // Unmount last root child, but host REJECTS the unmount frame
  visible_ref.val.unwrap().set(false)
  host.reject_next_frame()
  assert_true(!host.tick(app))
  assert_eq(host.active_view_count(), 1)
  assert_eq(host.text_pool().active_count(), 1)

  // Retry flush MUST submit an empty FLAG_FULL_SYNC frame, clearing host views & retiring ShapedTextId
  let frames_before_retry = host.accepted_frames()
  assert_true(host.tick(app))
  assert_eq(host.accepted_frames(), frames_before_retry + 1)
  assert_eq(host.active_view_count(), 0)
  assert_eq(host.root_children().length(), 0)
  assert_true(host.text_pool().is_clean())

  // Subsequent idle flush MUST emit 0 ops and NOT call submit
  let frames_after_resync = host.accepted_frames()
  assert_true(host.tick(app))
  assert_eq(host.accepted_frames(), frames_after_resync)
  assert_eq(app.stats().last_frame_ops, 0)
  assert_eq(app.stats().last_frame_layout_solves, 0)

  visible_ref.val = None
  host.destroy()
  assert_true(app.dispose(host.text_pool()))
  assert_true(host.text_pool().is_clean())
  assert_true(app.is_clean())
}

///|
test "DEF-03 regression: reorder_children rejects invalid, destroyed, non-existent, and leaf handles without dirtying" {
  let visible_ref : Ref[@delta.Atom[Bool]?] = Ref(None)
  let root_ids : Array[Int32] = []
  let dyn_box_ref : Ref[@ui.ViewHandle] = Ref(@ui.ViewHandle::invalid())
  let leaf_text_ref : Ref[@ui.ViewHandle] = Ref(@ui.ViewHandle::invalid())
  let app = @ui.UiApp::mount(ctx => {
    let visible = ctx.atom(true)
    visible_ref.val = Some(visible)
    root_ids.push(@ui.box(ctx)..a11y(label="RootA").handle().view_id())
    root_ids.push(@ui.box(ctx)..a11y(label="RootB").handle().view_id())
    leaf_text_ref.val = @ui.static_text(ctx, "Leaf").handle()
    root_ids.push(leaf_text_ref.val.view_id())
    ctx.mount_dynamic(() => visible.get(), branch => {
      dyn_box_ref.val = @ui.box(branch)..a11y(label="DynBox").handle()
    })
  }).unwrap()
  let host = @ui.VirtualMobileHost::new()
  assert_true(host.tick(app))
  let dyn_h = dyn_box_ref.val
  assert_true(dyn_h.is_valid())

  // Destroy DynBox
  visible_ref.val.unwrap().set(false)
  assert_true(host.tick(app))
  let solves_before = app.stats().layout_solves
  let frames_before = host.accepted_frames()

  // 1. Destroyed handle with [] must return false
  assert_true(!app.reorder_children(dyn_h, []))
  // 2. ViewHandle::invalid() must return false and NEVER alias root slots
  assert_true(!app.reorder_children(@ui.ViewHandle::invalid(), root_ids))
  assert_true(
    !app.reorder_children(@ui.ViewHandle::invalid(), [
      root_ids[2],
      root_ids[1],
      root_ids[0],
    ]),
  )
  // 3. Leaf view handle (Text) with [] must return false
  assert_true(!app.reorder_children(leaf_text_ref.val, []))

  // None of those rejected calls may dirty topology or trigger layout/submit!
  assert_true(host.tick(app))
  assert_eq(app.stats().layout_solves, solves_before)
  assert_eq(host.accepted_frames(), frames_before)
  assert_eq(host.root_children(), root_ids)

  visible_ref.val = None
  host.destroy()
  assert_true(app.dispose(host.text_pool()))
  assert_true(host.text_pool().is_clean())
  assert_true(app.is_clean())
}

///|
test "DEF-02/DEF-03 extended: empty root initial/reconnect sync, dynamic-slot & non-permutation reorder rejection" {
  // Empty root initial sync -> idle -> reconnect empty sync -> idle
  let empty_app = @ui.UiApp::mount(_ctx => (), host_gen=1).unwrap()
  let h1 = @ui.VirtualMobileHost::new(host_gen=1)
  assert_true(h1.tick(empty_app))
  assert_eq(h1.accepted_frames(), 1)
  assert_eq(h1.active_view_count(), 0)
  // Idle frame after empty full sync -> 0 ops, submit not called
  assert_true(h1.tick(empty_app))
  assert_eq(h1.accepted_frames(), 1)
  // Reconnect empty root -> sends fresh full sync to h2, then idle
  h1.destroy()
  assert_true(empty_app.reconnect(2, 390.0, 844.0, 2.0, h1.text_pool()))
  let h2 = @ui.VirtualMobileHost::new(host_gen=2)
  assert_true(h2.tick(empty_app))
  assert_eq(h2.accepted_frames(), 1)
  assert_eq(h2.active_view_count(), 0)
  assert_true(h2.tick(empty_app))
  assert_eq(h2.accepted_frames(), 1)
  h2.destroy()
  assert_true(empty_app.dispose(h2.text_pool()))
  assert_true(empty_app.is_clean())

  // Parent with DynamicSlot & non-permutation must reject reorder_children without dirtying
  let parent_ref : Ref[@ui.ViewHandle] = Ref(@ui.ViewHandle::invalid())
  let c1_ref : Ref[Int32] = Ref(0)
  let c2_ref : Ref[Int32] = Ref(0)
  let app = @ui.UiApp::mount(ctx => {
    parent_ref.val = @ui.column(ctx)
      ..children(c => {
        c1_ref.val = @ui.box(c).handle().view_id()
        c.mount_dynamic(() => true, b => {
          c2_ref.val = @ui.box(b).handle().view_id()
        })
      })
      .handle()
  }).unwrap()
  let host = @ui.VirtualMobileHost::new()
  assert_true(host.tick(app))
  let solves_before = app.stats().layout_solves
  let frames_before = host.accepted_frames()
  // DynamicSlot parent rejected
  assert_true(!app.reorder_children(parent_ref.val, [c2_ref.val, c1_ref.val]))
  // Non-permutation rejected
  assert_true(!app.reorder_children(parent_ref.val, [c1_ref.val]))
  assert_true(host.tick(app))
  assert_eq(app.stats().layout_solves, solves_before)
  assert_eq(host.accepted_frames(), frames_before)
  host.destroy()
  assert_true(app.dispose(host.text_pool()))
  assert_true(app.is_clean())
}



