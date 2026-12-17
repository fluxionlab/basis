///|
test "M-01 navigation_stack: Start->Progress(0 layout)->Cancel preserves scope & input, Commit->reject->accept disposes once & restores a11y/focus" {
  let nav = @ui.NavController::new()
  let cancel_txs : Array[Int32] = []
  let commit_txs : Array[Int32] = []
  let detail_mounts = Ref(0)
  let detail_cleanups = Ref(0)
  let detail_input_handle : Ref[@ui.ViewHandle] = Ref(@ui.ViewHandle::invalid())
  let stack_handle : Ref[@ui.ViewHandle] = Ref(@ui.ViewHandle::invalid())
  let app = @ui.UiApp::mount(
    ctx => {
      stack_handle.val = @ui.navigation_stack(
        ctx,
        controller=nav,
        root_key="home",
        root=rctx => {
          @ui.static_text(rctx, "Home Screen")..a11y(label="Home Title").mount()
          @ui.static_button(rctx, "Open Detail")
          ..a11y(label="Open Detail")
          ..on_press(() => {
            ignore(
              nav.push("detail", dctx => {
                detail_mounts.val = detail_mounts.val + 1
                dctx.scope().on_cleanup(() => {
                  detail_cleanups.val = detail_cleanups.val + 1
                })
                @ui.static_text(dctx, "Detail Header")
                ..a11y(label="Detail Title")
                .mount()
                detail_input_handle.val = @ui.text_field(dctx)
                  ..value("Initial")
                  ..a11y(label="Draft Note")
                  ..on_change(_ => ())
                  .handle()
              }),
            )
          })
          .mount()
        },
      )
      ..a11y(label="Main NavStack")
      ..on_transaction_cancel(tx => cancel_txs.push(tx))
      ..on_transaction_commit(tx => commit_txs.push(tx))
      .handle()
    },
    host_gen=1,
    width=390.0,
    height=844.0,
    scale=2.0,
  ).unwrap()
  let host = @ui.VirtualMobileHost::new(host_gen=1)
  assert_true(host.tick(app))
  let stack_id = stack_handle.val.view_id()
  assert_eq(nav.depth(), 1)
  assert_eq(nav.top_key(), "home")
  let base_callbacks = app.active_callback_slot_count()

  // Start transaction on root-only stack must be ignored with 0 ops.
  assert_true(
    app.enqueue_event_bytes(
      host.encode_nav_transaction(
        stack_id,
        @ui_wire.NavTransactionPhase::Start,
        1,
      ),
    ),
  )
  assert_true(host.tick(app))
  assert_eq(app.stats().last_frame_ops, 0)
  assert_eq(nav.active_transaction_id(), 0)

  // Press button to push detail page.
  let open_btn = host.find_by_a11y_label("Open Detail").unwrap()
  assert_true(app.enqueue_event_bytes(host.encode_press(open_btn.view_id)))
  assert_true(host.tick(app))
  assert_eq(nav.depth(), 2)
  assert_eq(nav.top_key(), "detail")
  assert_eq(detail_mounts.val, 1)
  assert_eq(detail_cleanups.val, 0)
  assert_true(app.active_callback_slot_count() > base_callbacks)

  // Verify lower page is a11y-isolated while top detail page is reachable.
  let sv = host.view(stack_id).unwrap()
  assert_eq(sv.children.length(), 2)
  let home_wrapper = host.view(sv.children[0]).unwrap()
  let detail_wrapper = host.view(sv.children[1]).unwrap()
  assert_true(home_wrapper.a11y_isolated)
  assert_false(detail_wrapper.a11y_isolated)

  // Edit uncommitted text inside detail page.
  let input_id = detail_input_handle.val.view_id()
  assert_true(
    app.enqueue_event_bytes(
      host.encode_text_input_snapshot(
        input_id,
        text="Unsaved draft 42",
        sel_start=16,
        sel_end=16,
      ),
    ),
  )
  assert_true(host.tick(app))
  assert_eq(
    app.text_input_state(detail_input_handle.val).unwrap().text,
    "Unsaved draft 42",
  )

  // Interactive gesture tx=1: Start -> Progress (0 layout solves, 0 text measures) -> Cancel.
  assert_true(
    app.enqueue_event_bytes(
      host.encode_nav_transaction(
        stack_id,
        @ui_wire.NavTransactionPhase::Start,
        1,
      ),
    ),
  )
  assert_true(host.tick(app))
  assert_eq(app.stats().last_frame_layout_solves, 0)
  assert_eq(app.stats().last_frame_text_measures, 0)
  // Overlapping Start(tx=2) while tx=1 is active must be ignored with 0 ops.
  assert_true(
    app.enqueue_event_bytes(
      host.encode_nav_transaction(
        stack_id,
        @ui_wire.NavTransactionPhase::Start,
        2,
      ),
    ),
  )
  assert_true(host.tick(app))
  assert_eq(app.stats().last_frame_ops, 0)
  assert_eq(nav.active_transaction_id(), 1)
  assert_true(
    app.enqueue_event_bytes(
      host.encode_nav_transaction(
        stack_id,
        @ui_wire.NavTransactionPhase::Progress,
        1,
        progress=0.45,
      ),
    ),
  )
  assert_true(host.tick(app))
  assert_eq(app.stats().last_frame_layout_solves, 0)
  assert_eq(app.stats().last_frame_text_measures, 0)
  assert_eq(host.last_ops().length(), 1)
  assert_eq(
    host.view(stack_id).unwrap().nav_overlay_props.unwrap().progress(),
    0.45,
  )

  // Cancel tx=1: 100% preserves detail scope, callbacks, and uncommitted text input!
  assert_true(
    app.enqueue_event_bytes(
      host.encode_nav_transaction(
        stack_id,
        @ui_wire.NavTransactionPhase::Cancel,
        1,
      ),
    ),
  )
  assert_true(host.tick(app))
  assert_eq(cancel_txs, [1])
  assert_eq(nav.depth(), 2)
  assert_eq(detail_cleanups.val, 0)
  assert_eq(
    app.text_input_state(detail_input_handle.val).unwrap().text,
    "Unsaved draft 42",
  )
  // Stale/duplicate callbacks on already-closed tx=1 must be ignored with 0 ops.
  assert_true(
    app.enqueue_event_bytes(
      host.encode_nav_transaction(
        stack_id,
        @ui_wire.NavTransactionPhase::Progress,
        1,
        progress=0.9,
      ),
    ),
  )
  assert_true(
    app.enqueue_event_bytes(
      host.encode_nav_transaction(
        stack_id,
        @ui_wire.NavTransactionPhase::Commit,
        1,
        progress=1.0,
      ),
    ),
  )
  assert_true(
    app.enqueue_event_bytes(
      host.encode_nav_transaction(
        stack_id,
        @ui_wire.NavTransactionPhase::Start,
        1,
      ),
    ),
  )
  assert_true(host.tick(app))
  assert_eq(app.stats().last_frame_ops, 0)
  assert_eq(nav.depth(), 2)
  assert_eq(nav.active_transaction_id(), 0)

  // Interactive gesture tx=2: Start -> Progress -> Commit, with host frame rejection + retry!
  assert_true(
    app.enqueue_event_bytes(
      host.encode_nav_transaction(
        stack_id,
        @ui_wire.NavTransactionPhase::Start,
        2,
      ),
    ),
  )
  assert_true(
    app.enqueue_event_bytes(
      host.encode_nav_transaction(
        stack_id,
        @ui_wire.NavTransactionPhase::Progress,
        2,
        progress=0.8,
      ),
    ),
  )
  assert_true(
    app.enqueue_event_bytes(
      host.encode_nav_transaction(
        stack_id,
        @ui_wire.NavTransactionPhase::Commit,
        2,
        progress=1.0,
      ),
    ),
  )
  host.reject_next_frame()
  assert_false(host.tick(app))
  // While frame is rejected, departing detail scope is NOT yet disposed.
  assert_eq(commit_txs, [2])
  assert_eq(detail_cleanups.val, 0)
  assert_eq(nav.stats().unwrap().departing_count, 1)
  assert_eq(nav.stats().unwrap().disposal_count, 0)

  // Retry succeeds -> detail scope disposed precisely once, lower a11y & focus restored!
  assert_true(host.tick(app))
  assert_eq(detail_cleanups.val, 1)
  assert_eq(nav.stats().unwrap().departing_count, 0)
  assert_eq(nav.stats().unwrap().disposal_count, 1)
  assert_eq(nav.depth(), 1)
  assert_eq(app.active_callback_slot_count(), base_callbacks)
  let sv_after = host.view(stack_id).unwrap()
  assert_eq(sv_after.focus_restore_count, 1)
  assert_false(host.view(sv_after.children[0]).unwrap().a11y_isolated)

  // Subsequent idle tick emits zero ops (restore_focus cleared and topology clean).
  assert_true(host.tick(app))
  assert_eq(app.stats().last_frame_ops, 0)
  assert_eq(app.stats().last_frame_layout_solves, 0)

  assert_true(app.dispose(host.text_pool()))
  host.destroy()
  assert_false(nav.is_mounted())
  assert_true(app.is_strictly_clean())
  assert_true(host.text_pool().is_clean())
}

///|
test "M-01 bottom_sheet: drag-cancel preserves state, drag-commit & programmatic dismiss isolate/restore sibling a11y & focus" {
  let sheet = @ui.BottomSheetController::new()
  let dismiss_count = Ref(0)
  let sheet_input : Ref[@ui.ViewHandle] = Ref(@ui.ViewHandle::invalid())
  let sheet_handle : Ref[@ui.ViewHandle] = Ref(@ui.ViewHandle::invalid())
  let main_handle : Ref[@ui.ViewHandle] = Ref(@ui.ViewHandle::invalid())
  let app = @ui.UiApp::mount(
    ctx => {
      @ui.stack(ctx)
      ..style(@layout.flex_column().with_size(@layout.percent(1.0), @layout.percent(1.0)))
      ..children(sctx => {
        main_handle.val = @ui.column(sctx)
          ..a11y(label="Underlying Page")
          ..children(pctx => {
            @ui.static_text(pctx, "Main Content").mount()
          })
          .handle()
        sheet_handle.val = @ui.bottom_sheet(sctx, controller=sheet)
          ..a11y(label="Action Sheet")
          ..on_dismiss(() => dismiss_count.val = dismiss_count.val + 1)
          .handle()
      })
      .mount()
    },
    host_gen=1,
    width=390.0,
    height=844.0,
    scale=2.0,
  ).unwrap()
  let host = @ui.VirtualMobileHost::new(host_gen=1)
  assert_true(host.tick(app))
  let sid = sheet_handle.val.view_id()
  let mid = main_handle.val.view_id()
  assert_false(sheet.is_open())
  assert_false(host.view(mid).unwrap().a11y_isolated)

  // Open bottom sheet with editable field.
  assert_true(
    sheet.open(bctx => {
      @ui.static_text(bctx, "Sheet Actions").mount()
      sheet_input.val = @ui.text_field(bctx)
        ..value("Option A")
        ..a11y(label="Sheet Note")
        .handle()
    }),
  )
  assert_true(host.tick(app))
  assert_true(sheet.is_open())
  assert_true(host.view(mid).unwrap().a11y_isolated)
  assert_true(host.view(sid).unwrap().nav_overlay_props.unwrap().sheet_open())

  // Edit field inside sheet, then drag-cancel.
  assert_true(
    app.enqueue_event_bytes(
      host.encode_text_input_snapshot(
        sheet_input.val.view_id(),
        text="Edited in sheet",
        sel_start=15,
        sel_end=15,
      ),
    ),
  )
  assert_true(host.tick(app))
  assert_true(
    app.enqueue_event_bytes(
      host.encode_nav_transaction(sid, @ui_wire.NavTransactionPhase::Start, 1),
    ),
  )
  assert_true(
    app.enqueue_event_bytes(
      host.encode_nav_transaction(
        sid,
        @ui_wire.NavTransactionPhase::Progress,
        1,
        progress=0.35,
      ),
    ),
  )
  assert_true(host.tick(app))
  assert_eq(app.stats().last_frame_layout_solves, 0)
  assert_eq(app.stats().last_frame_text_measures, 0)
  assert_true(
    app.enqueue_event_bytes(
      host.encode_nav_transaction(sid, @ui_wire.NavTransactionPhase::Cancel, 1),
    ),
  )
  assert_true(host.tick(app))
  assert_true(sheet.is_open())
  assert_eq(dismiss_count.val, 0)
  assert_eq(
    app.text_input_state(sheet_input.val).unwrap().text,
    "Edited in sheet",
  )

  // Drag-commit with reject-frame + retry.
  assert_true(
    app.enqueue_event_bytes(
      host.encode_nav_transaction(sid, @ui_wire.NavTransactionPhase::Start, 2),
    ),
  )
  assert_true(
    app.enqueue_event_bytes(
      host.encode_nav_transaction(
        sid,
        @ui_wire.NavTransactionPhase::Commit,
        2,
        progress=1.0,
      ),
    ),
  )
  host.reject_next_frame()
  assert_false(host.tick(app))
  assert_eq(sheet.stats().unwrap().disposal_count, 0)
  assert_true(host.tick(app))
  assert_eq(sheet.stats().unwrap().disposal_count, 1)
  assert_eq(dismiss_count.val, 1)
  assert_false(sheet.is_open())
  assert_false(host.view(mid).unwrap().a11y_isolated)
  assert_eq(host.view(sid).unwrap().focus_restore_count, 1)

  // Re-open & programmatic dismiss.
  assert_true(sheet.open(bctx => @ui.static_text(bctx, "Second Open").mount()))
  assert_true(host.tick(app))
  assert_true(sheet.is_open())
  assert_true(sheet.dismiss())
  assert_true(host.tick(app))
  assert_false(sheet.is_open())
  assert_eq(sheet.stats().unwrap().disposal_count, 2)
  assert_eq(dismiss_count.val, 2)
  assert_eq(host.view(sid).unwrap().focus_restore_count, 2)

  assert_true(app.dispose(host.text_pool()))
  host.destroy()
  assert_false(sheet.is_mounted())
  assert_true(app.is_strictly_clean())
  assert_true(host.text_pool().is_clean())
}

///|
test "M-01 environment signals: atomic 7-signal batch, dynamic font_scale exact remeasurement, keyboard avoidance, haptic reject dedup" {
  let env_effect_runs = Ref(0)
  let text_handle : Ref[@ui.ViewHandle] = Ref(@ui.ViewHandle::invalid())
  let input_handle : Ref[@ui.ViewHandle] = Ref(@ui.ViewHandle::invalid())
  let root_box_handle : Ref[@ui.ViewHandle] = Ref(@ui.ViewHandle::invalid())
  let haptic_btn_handle : Ref[@ui.ViewHandle] = Ref(@ui.ViewHandle::invalid())
  let build = (ctx : @ui.ViewCtx) => {
    ignore(
      ctx.scope().with_scope(() => {
        @delta.autorun_with_options(
          ctx.runtime(),
          scheduler=ctx.scheduler(),
          _ => {
            ignore(ctx.viewport_width())
            ignore(ctx.viewport_height())
            ignore(ctx.scale_factor())
            ignore(ctx.dark_mode())
            ignore(ctx.safe_area())
            ignore(ctx.keyboard_inset())
            ignore(ctx.font_scale())
            env_effect_runs.val = env_effect_runs.val + 1
          },
        )
      }),
    )
    root_box_handle.val = @ui.column(ctx)
      ..bind_style(() => {
        let sa = ctx.safe_area()
        let kb = ctx.keyboard_inset()
        @layout.flex_column()
          .with_size(@layout.percent(1.0), @layout.percent(1.0))
          .with_padding(
            @layout.LengthPercentageEdges::new(
              @layout.lp_px(sa.top()),
              @layout.lp_px(sa.right()),
              @layout.lp_px(sa.bottom() + kb),
              @layout.lp_px(sa.left()),
            ),
          )
      })
      ..bind_background(() => {
        if ctx.dark_mode() {
          @ui.Color::rgb(15, 23, 42)
        } else {
          @ui.Color::white()
        }
      })
      ..children(cctx => {
        text_handle.val = @ui.static_text(cctx, "Dynamic Type Sample Text")
          ..font_size(16.0)
          .handle()
        input_handle.val = @ui.text_field(cctx)
          ..font_size(14.0)
          ..value("hello")
          .handle()
        haptic_btn_handle.val = @ui.static_button(cctx, "Tap Haptic")
          ..on_press(() => cctx.trigger_haptic(@ui_wire.HapticKind::Success))
          .handle()
      })
      .handle()
  }
  let app = @ui.UiApp::mount(
    build,
    host_gen=1,
    width=390.0,
    height=844.0,
    scale=2.0,
  ).unwrap()
  let host = @ui.VirtualMobileHost::new(host_gen=1)
  assert_true(host.tick(app))
  let runs_after_mount = env_effect_runs.val
  let h_before = host.view(text_handle.val.view_id()).unwrap().rect.height()
  assert_eq(
    host.view(text_handle.val.view_id()).unwrap().shaped_text.unwrap().font_size(),
    16.0,
  )
  assert_eq(
    host.view(input_handle.val.view_id()).unwrap().text_input_props.unwrap().font_size(),
    14.0,
  )

  // Single 104B EnvironmentChanged mutating ALL 7 signals atomically!
  let env_bytes = host.encode_environment(
    dark_mode=true,
    width=844.0,
    height=390.0,
    scale=3.0,
    safe_top=0.0,
    safe_left=59.0,
    safe_bottom=21.0,
    safe_right=59.0,
    keyboard_inset=180.0,
    font_scale=1.5,
  )
  assert_eq(env_bytes.length(), 104)
  assert_true(app.enqueue_event_bytes(env_bytes))
  assert_true(host.tick(app))
  // Atomic batch: reactive observer ran ONCE for all 7 changed signals.
  assert_eq(env_effect_runs.val, runs_after_mount + 1)
  assert_eq(app.keyboard_inset(), 180.0)
  assert_eq(app.font_scale(), 1.5)
  let h_after = host.view(text_handle.val.view_id()).unwrap().rect.height()
  assert_true(h_after > h_before)
  assert_eq(
    host.view(text_handle.val.view_id()).unwrap().shaped_text.unwrap().font_size(),
    24.0,
  )
  assert_eq(
    host.view(input_handle.val.view_id()).unwrap().text_input_props.unwrap().font_size(),
    21.0,
  )

  // Compare geometry against a fresh scratch UiApp mounted directly with the target environment!
  let fresh_text : Ref[@ui.ViewHandle] = Ref(@ui.ViewHandle::invalid())
  let fresh_app = @ui.UiApp::mount(
    ctx => {
      @ui.column(ctx)
      ..style(
        @layout.flex_column()
          .with_size(@layout.percent(1.0), @layout.percent(1.0))
          .with_padding(
            @layout.LengthPercentageEdges::new(
              @layout.lp_px(0.0),
              @layout.lp_px(59.0),
              @layout.lp_px(201.0),
              @layout.lp_px(59.0),
            ),
          ),
      )
      ..children(cctx => {
        fresh_text.val = @ui.static_text(cctx, "Dynamic Type Sample Text")
          ..font_size(16.0)
          .handle()
      })
      .mount()
    },
    host_gen=1,
    width=844.0,
    height=390.0,
    scale=3.0,
    dark_mode=true,
    safe_area=@ui.SafeAreaInsets::new(left=59.0, bottom=21.0, right=59.0),
    keyboard_inset=180.0,
    font_scale=1.5,
  ).unwrap()
  let fresh_host = @ui.VirtualMobileHost::new(host_gen=1)
  assert_true(fresh_host.tick(fresh_app))
  assert_eq(
    host.view(text_handle.val.view_id()).unwrap().rect,
    fresh_host.view(fresh_text.val.view_id()).unwrap().rect,
  )
  assert_true(fresh_app.dispose(fresh_host.text_pool()))
  fresh_host.destroy()

  // Trigger haptic -> reject first frame -> retry succeeds -> recorded once!
  assert_true(
    app.enqueue_event_bytes(host.encode_press(haptic_btn_handle.val.view_id())),
  )
  host.reject_next_frame()
  assert_false(host.tick(app))
  assert_eq(host.haptic_log().length(), 0)
  assert_true(host.tick(app))
  assert_eq(host.haptic_log().length(), 1)
  assert_eq(host.last_haptic_seq(), 1)
  assert_eq(host.haptic_log()[0].1, @ui_wire.HapticKind::Success)

  // Direct replay of same haptic_seq=1 to host is deduplicated.
  let dup_frame = @ui_wire.encode_frame({
    host_gen: 1,
    frame_seq: host.last_seq() + 1,
    base_seq: host.last_seq(),
    flags: 0,
    ops: [
      @ui_wire.DownlinkOp::TriggerHaptic(
        view_id=0,
        kind=@ui_wire.HapticKind::Success,
        haptic_seq=1,
      ),
    ],
  })
  assert_true(host.submit(dup_frame))
  assert_eq(host.haptic_log().length(), 1)

  assert_true(app.dispose(host.text_pool()))
  host.destroy()
  assert_true(app.is_strictly_clean())
  assert_true(host.text_pool().is_clean())
}

///|
test "M-01 multi-instance @locus canvas_view: sync 3-bit arbitration, multi-pointer scroll preemption, translucent dirty-union == full repaint, empty-ops erase, backing-lost, virtual a11y" {
  let chart_ctrl = @ui.CanvasController::new()
  let spark_ctrl = @ui.CanvasController::new()
  let marker_a_ref : Ref[@locus.SceneNodeId] = Ref(@locus.SceneNodeId::none())
  let marker_b_ref : Ref[@locus.SceneNodeId] = Ref(@locus.SceneNodeId::none())
  let spark_dot_ref : Ref[@locus.SceneNodeId] = Ref(@locus.SceneNodeId::none())
  let marker_a_y = Ref(60.0)
  let marker_b_y = Ref(60.0)
  let chart_handle : Ref[@ui.ViewHandle] = Ref(@ui.ViewHandle::invalid())
  let spark_handle : Ref[@ui.ViewHandle] = Ref(@ui.ViewHandle::invalid())

  let build_a11y = () => {
    [
      @ui_wire.WireCanvasA11yNode::new(
        item_id=1,
        role=@ui_wire.A11yRole::Adjustable,
        actions_mask=@ui_wire.CANVAS_A11Y_ACTION_INCREMENT |
          @ui_wire.CANVAS_A11Y_ACTION_DECREMENT,
        rect=@ui_wire.WireRect::new(40.0, marker_a_y.val - 12.0, 48.0, 24.0),
        label="Series A",
        value=marker_a_y.val.to_int().to_string(),
      ),
    ]
  }

  let app = @ui.UiApp::mount(
    ctx => {
      @ui.scroll_view(ctx)
      ..style(@layout.flex_column().with_size(@layout.percent(1.0), @layout.percent(1.0)))
      ..children(sctx => {
        chart_handle.val = @ui.canvas_view(sctx)
          ..style(@layout.BoxStyle::default().with_size(@layout.px(256.0), @layout.px(160.0)))
          ..a11y(label="Chart Canvas")
          ..controller(chart_ctrl)
          ..setup((scene, router, scope) => {
            let bg = scene.create_node(
              visual=@locus.NodeVisual::from_box(
                @locus.BoxVisual::solid(
                  @locus.Color::from_u32_rgba(0xeaf1faffU),
                ),
              ),
              rect=@locus.Rect::new(0.0, 0.0, 256.0, 160.0),
            )
            // Translucent markers (alpha 0x80) to prove single damage-union clear prevents alpha darkening!
            let ma = scene.create_node(
              visual=@locus.NodeVisual::from_box(
                @locus.BoxVisual::solid(
                  @locus.Color::from_u32_rgba(0xea332380U),
                ),
              ),
              rect=@locus.Rect::new(40.0, marker_a_y.val - 12.0, 48.0, 24.0),
            )
            let mb = scene.create_node(
              visual=@locus.NodeVisual::from_box(
                @locus.BoxVisual::solid(
                  @locus.Color::from_u32_rgba(0x1768ea80U),
                ),
              ),
              rect=@locus.Rect::new(72.0, marker_b_y.val - 12.0, 48.0, 24.0),
            )
            ignore(scene.append_child(scene.root(), bg))
            ignore(scene.append_child(scene.root(), ma))
            ignore(scene.append_child(scene.root(), mb))
            marker_a_ref.val = ma
            marker_b_ref.val = mb
            // Backdrop stops in-canvas propagation WITHOUT capturing or preventing parent scroll!
            ignore(
              router.on(
                bg,
                @locus.PointerEventKind::Down,
                e => e.stop_propagation(),
                scope~,
              ),
            )
          })
          ..a11y_nodes(build_a11y())
          ..on_pointer(pctx => {
            match pctx.kind() {
              Down =>
                match pctx.dispatch().target() {
                  Some(t) if t == marker_a_ref.val || t == marker_b_ref.val =>
                    ignore(pctx.set_pointer_capture(t))
                  _ => ()
                }
              Move =>
                match pctx.captured_node() {
                  Some(node) if node == marker_a_ref.val => {
                    marker_a_y.val = pctx.y().max(16.0).min(144.0)
                    ignore(
                      pctx
                        .scene()
                        .set_rect(
                          node,
                          @locus.Rect::new(
                            60.0,
                            marker_a_y.val - 12.0,
                            48.0,
                            24.0,
                          ),
                        ),
                    )
                    pctx.set_a11y_nodes(build_a11y())
                  }
                  Some(node) if node == marker_b_ref.val => {
                    marker_b_y.val = pctx.y().max(16.0).min(144.0)
                    ignore(
                      pctx
                        .scene()
                        .set_rect(
                          node,
                          @locus.Rect::new(
                            72.0,
                            marker_b_y.val - 12.0,
                            48.0,
                            24.0,
                          ),
                        ),
                    )
                    pctx.mark_dirty()
                  }
                  _ => ()
                }
              Up | Cancel => ()
            }
          })
          ..on_a11y_action((item_id, action) => {
            if item_id == 1 && action == @ui_wire.CanvasA11yActionKind::Increment {
              marker_a_y.val = (marker_a_y.val + 16.0).min(144.0)
              match chart_ctrl.scene() {
                Some(sc) =>
                  ignore(
                    sc.set_rect(
                      marker_a_ref.val,
                      @locus.Rect::new(60.0, marker_a_y.val - 12.0, 48.0, 24.0),
                    ),
                  )
                None => ()
              }
              chart_ctrl.set_a11y_nodes(build_a11y())
            }
          })
          .handle()
        spark_handle.val = @ui.canvas_view(sctx)
          ..style(@layout.BoxStyle::default().with_size(@layout.px(120.0), @layout.px(40.0)))
          ..a11y(label="Sparkline Canvas")
          ..controller(spark_ctrl)
          ..setup((scene, _router, _scope) => {
            let dot = scene.create_node(
              visual=@locus.NodeVisual::from_box(
                @locus.BoxVisual::solid(
                  @locus.Color::from_u32_rgba(0x10b981ffU),
                ),
              ),
              rect=@locus.Rect::new(10.0, 10.0, 20.0, 20.0),
            )
            ignore(scene.append_child(scene.root(), dot))
            spark_dot_ref.val = dot
          })
          .handle()
      })
      .mount()
    },
    host_gen=1,
    width=390.0,
    height=600.0,
    scale=2.0,
  ).unwrap()

  let host = @ui.VirtualMobileHost::new(host_gen=1)
  assert_true(host.tick(app))
  assert_eq(app.active_canvas_count(), 2)
  let cid = chart_handle.val.view_id()
  let sid = spark_handle.val.view_id()

  // Initial pixel-exact verification on both independent canvases!
  assert_eq(host.canvas_diff_against_full_redraw(app, cid), 0)
  assert_eq(host.canvas_diff_against_full_redraw(app, sid), 0)

  // Idle flush: zero ops emitted (is_noop() skipped).
  assert_true(host.tick(app))
  assert_eq(app.stats().last_frame_ops, 0)

  // Invalid sync arbitration inputs return -1.
  let nan = 0.0 / 0.0
  assert_eq(
    app.canvas_pointer(99, chart_handle.val, 0, @ui.CanvasPointerKind::Down, 10.0, 10.0),
    -1,
  )
  assert_eq(
    app.canvas_pointer(1, chart_handle.val, 0, @ui.CanvasPointerKind::Move, 10.0, 10.0),
    -1,
  )
  assert_eq(
    app.canvas_pointer(1, chart_handle.val, 0, @ui.CanvasPointerKind::Down, nan, 10.0),
    -1,
  )
  assert_true(@ui.CanvasPointerKind::from_code(99) is None)

  // Separation of in-canvas stop_propagation vs prevent_parent:
  // Backdrop at (10, 10) calls stop_propagation -> CONSUMED(1), CAPTURED(0), PREVENT_PARENT(0)!
  let bg_mask = app.canvas_pointer(
    1,
    chart_handle.val,
    0,
    @ui.CanvasPointerKind::Down,
    10.0,
    10.0,
  )
  assert_eq(bg_mask, @ui_wire.CANVAS_ARBITRATION_CONSUMED)
  let bg_up = app.canvas_pointer(
    1,
    chart_handle.val,
    0,
    @ui.CanvasPointerKind::Up,
    10.0,
    10.0,
  )
  assert_eq(bg_up, 0)

  // Multi-pointer capture & scroll preemption on translucent markers A & B:
  // Pointer 1 grabs marker A at (50, 60) -> CONSUMED | CAPTURED | PREVENT_PARENT (7).
  assert_eq(
    app.canvas_pointer(1, chart_handle.val, 1, @ui.CanvasPointerKind::Down, 50.0, 60.0),
    7,
  )
  // Duplicate Down on pointer 1 must return -1.
  assert_eq(
    app.canvas_pointer(1, chart_handle.val, 1, @ui.CanvasPointerKind::Down, 50.0, 60.0),
    -1,
  )
  // Drag pointer 1 to (60, 70) overlapping marker B.
  assert_eq(
    app.canvas_pointer(1, chart_handle.val, 1, @ui.CanvasPointerKind::Move, 60.0, 70.0),
    7,
  )
  // Pointer 2 grabs marker B at (100, 60) simultaneously!
  assert_eq(
    app.canvas_pointer(1, chart_handle.val, 2, @ui.CanvasPointerKind::Down, 100.0, 60.0),
    7,
  )
  assert_eq(
    app.canvas_pointer(1, chart_handle.val, 2, @ui.CanvasPointerKind::Move, 100.0, 68.0),
    7,
  )
  // Pointer 1 lifts: pointer 2 STILL holds capture, so PREVENT_PARENT (4) stays set!
  let up1 = app.canvas_pointer(
    1,
    chart_handle.val,
    1,
    @ui.CanvasPointerKind::Up,
    60.0,
    70.0,
  )
  assert_eq(
    up1,
    @ui_wire.CANVAS_ARBITRATION_CONSUMED |
      @ui_wire.CANVAS_ARBITRATION_PREVENT_PARENT,
  )
  // Pointer 2 lifts (last capturing pointer): PREVENT_PARENT clears to 0 (scroll restored!).
  let up2 = app.canvas_pointer(
    1,
    chart_handle.val,
    2,
    @ui.CanvasPointerKind::Up,
    100.0,
    68.0,
  )
  assert_eq(up2, @ui_wire.CANVAS_ARBITRATION_CONSUMED)

  // Flush incremental dirty-union frame: translucent overlap must match full reference bit-for-bit!
  let spark_frames_before = host.view(sid).unwrap().canvas_frame_count
  assert_true(host.tick(app))
  assert_eq(app.stats().last_frame_layout_solves, 0)
  // Unchanged Sparkline canvas was NOT unnecessarily re-emitted.
  assert_eq(host.view(sid).unwrap().canvas_frame_count, spark_frames_before)
  assert_eq(host.canvas_diff_against_full_redraw(app, cid), 0)

  // Virtual a11y Increment action updates marker A & virtual node value, pixel-exact!
  assert_true(
    app.enqueue_event_bytes(
      host.encode_canvas_a11y_action(
        cid,
        @ui_wire.CanvasA11yActionKind::Increment,
        1,
      ),
    ),
  )
  assert_true(host.tick(app))
  assert_eq(host.view(cid).unwrap().canvas_a11y_nodes[0].value(), "86")
  assert_eq(host.canvas_diff_against_full_redraw(app, cid), 0)

  // Last-primitive erase (`has_damage() && !has_ops()`) on Sparkline Canvas clears backing to 0!
  assert_true(spark_ctrl.scene().unwrap().remove_node(spark_dot_ref.val))
  assert_true(host.tick(app))
  assert_eq(app.canvas_stats(spark_handle.val).unwrap().empty_ops_clears, 1)
  assert_eq(host.view(sid).unwrap().sample_canvas_rgba(15.0, 15.0), 0U)
  assert_eq(host.canvas_diff_against_full_redraw(app, sid), 0)

  // CanvasBackingLost triggers full_redraw with 0 layout solves and bit-exact pixel recovery!
  assert_true(app.enqueue_event_bytes(host.encode_canvas_backing_lost(cid)))
  assert_eq(host.view(cid).unwrap().canvas_pixel_size(), (0, 0))
  assert_true(host.tick(app))
  assert_eq(app.stats().last_frame_layout_solves, 0)
  assert_eq(app.canvas_stats(chart_handle.val).unwrap().backing_lost_count, 1)
  assert_eq(host.view(cid).unwrap().canvas_pixel_size(), (512, 320))
  assert_eq(host.canvas_diff_against_full_redraw(app, cid), 0)

  assert_true(app.dispose(host.text_pool()))
  host.destroy()
  assert_false(chart_ctrl.is_mounted())
  assert_false(spark_ctrl.is_mounted())
  assert_true(app.is_strictly_clean())
  assert_true(host.text_pool().is_clean())
}

///|
test "M-01 four-party text pool on canvas_view (B-01): partial damage, live delete + reject frame, shared @layout text zero double-release" {
  let canvas_ctrl = @ui.CanvasController::new()
  let shared_text_handle : Ref[@ui.ViewHandle] = Ref(@ui.ViewHandle::invalid())
  let canvas_handle : Ref[@ui.ViewHandle] = Ref(@ui.ViewHandle::invalid())
  let self_text_node : Ref[@locus.SceneNodeId] = Ref(@locus.SceneNodeId::none())
  let shared_text_node : Ref[@locus.SceneNodeId] = Ref(
    @locus.SceneNodeId::none(),
  )
  let box_node : Ref[@locus.SceneNodeId] = Ref(@locus.SceneNodeId::none())
  let self_tid = Ref(0)
  let shared_tid = Ref(0)
  let delete_self_text = Ref(false)
  let detach_shared_text = Ref(false)

  let app = @ui.UiApp::mount(
    ctx => {
      @ui.column(ctx)
      ..children(cctx => {
        shared_text_handle.val = @ui.static_text(cctx, "Shared Layout Caption")
          ..font_size(14.0)
          .handle()
        canvas_handle.val = @ui.canvas_view(cctx)
          ..style(@layout.BoxStyle::default().with_size(@layout.px(256.0), @layout.px(160.0)))
          ..controller(canvas_ctrl)
          ..setup((scene, _router, _scope) => {
            let t1 = scene.create_node(
              visual=@locus.NodeVisual::from_text_run(
                @locus.TextRunVisual::new(@locus.Color::black()),
              ),
              rect=@locus.Rect::new(8.0, 8.0, 80.0, 18.0),
            )
            let t2 = scene.create_node(
              visual=@locus.NodeVisual::from_text_run(
                @locus.TextRunVisual::new(@locus.Color::black()),
              ),
              rect=@locus.Rect::new(8.0, 40.0, 120.0, 18.0),
            )
            let bx = scene.create_node(
              visual=@locus.NodeVisual::from_box(
                @locus.BoxVisual::solid(
                  @locus.Color::from_u32_rgba(0x2563ebffU),
                ),
              ),
              rect=@locus.Rect::new(180.0, 100.0, 32.0, 32.0),
            )
            ignore(scene.append_child(scene.root(), t1))
            ignore(scene.append_child(scene.root(), t2))
            ignore(scene.append_child(scene.root(), bx))
            self_text_node.val = t1
            shared_text_node.val = t2
            box_node.val = bx
          })
          ..on_prepare(pctx => {
            if self_tid.val == 0 && !delete_self_text.val {
              self_tid.val = pctx.measure_and_attach_text(
                self_text_node.val,
                "Canvas Self Label",
              )
            }
            if shared_tid.val == 0 && !detach_shared_text.val {
              shared_tid.val = pctx.attach_shared_layout_text(
                shared_text_node.val,
                shared_text_handle.val,
              )
            }
            if delete_self_text.val && pctx.scene().contains(self_text_node.val) {
              pctx.clear_node_text(self_text_node.val)
              ignore(pctx.scene().remove_node(self_text_node.val))
            }
            if detach_shared_text.val {
              pctx.clear_node_text(shared_text_node.val)
            }
          })
          .handle()
      })
      .mount()
    },
    host_gen=1,
    width=390.0,
    height=600.0,
    scale=2.0,
  ).unwrap()

  let host = @ui.VirtualMobileHost::new(host_gen=1)
  assert_true(host.tick(app))
  let cid = canvas_handle.val.view_id()
  assert_true(self_tid.val > 0)
  assert_true(shared_tid.val > 0)
  assert_true(self_tid.val != shared_tid.val)
  assert_true(host.text_pool().is_live(self_tid.val))
  assert_true(host.text_pool().is_live(shared_tid.val))
  assert_eq(host.view(cid).unwrap().canvas_held_text_ids.length(), 2)
  assert_eq(host.text_pool().violation_count(), 0)
  assert_eq(host.text_pool().premature_release_count(), 0)

  // Partial damage far from both text runs: DrawTextRun omitted from wire ops,
  // yet SetCanvasFrame.active_text_ids keeps BOTH IDs alive with 0 premature release!
  assert_true(
    canvas_ctrl
      .scene()
      .unwrap()
      .set_rect(box_node.val, @locus.Rect::new(200.0, 110.0, 32.0, 32.0)),
  )
  assert_true(host.tick(app))
  assert_true(host.text_pool().is_live(self_tid.val))
  assert_true(host.text_pool().is_live(shared_tid.val))
  assert_eq(host.text_pool().premature_release_count(), 0)
  assert_eq(host.text_pool().violation_count(), 0)

  // Delete canvas self-measured text & REJECT the frame: self_tid MUST stay live until retry accepted!
  delete_self_text.val = true
  canvas_ctrl.mark_dirty()
  host.reject_next_frame()
  assert_false(host.tick(app))
  assert_true(host.text_pool().is_live(self_tid.val))
  assert_eq(host.text_pool().violation_count(), 0)

  // Retry frame accepted -> self_tid is now physically freed; shared_tid stays live!
  assert_true(host.tick(app))
  assert_false(host.text_pool().is_live(self_tid.val))
  assert_true(host.text_pool().is_live(shared_tid.val))
  assert_eq(host.view(cid).unwrap().canvas_held_text_ids, [shared_tid.val])
  assert_eq(host.text_pool().violation_count(), 0)
  assert_eq(host.text_pool().premature_release_count(), 0)

  // Detach shared @layout text from canvas: canvas retires ONLY Party 2 (never double-releases Party 1!).
  detach_shared_text.val = true
  canvas_ctrl.mark_dirty()
  assert_true(host.tick(app))
  // Still alive because @layout text view holds Party 1 + Party 2.
  assert_true(host.text_pool().is_live(shared_tid.val))
  assert_eq(host.view(cid).unwrap().canvas_held_text_ids, [])
  assert_eq(host.text_pool().violation_count(), 0)

  assert_true(app.dispose(host.text_pool()))
  host.destroy()
  assert_true(app.is_strictly_clean())
  assert_true(host.text_pool().is_clean())
}

///|
test "M-01 reconnect pool swap preserves active detail page+sheet+canvas while disposing departing only (B-02), and no-next-frame direct dispose with active multi-touch is_strictly_clean (K-2)" {
  let nav = @ui.NavController::new()
  let sheet = @ui.BottomSheetController::new()
  let canvas_ctrl = @ui.CanvasController::new()
  let detail_input : Ref[@ui.ViewHandle] = Ref(@ui.ViewHandle::invalid())
  let canvas_handle : Ref[@ui.ViewHandle] = Ref(@ui.ViewHandle::invalid())
  let stack_handle : Ref[@ui.ViewHandle] = Ref(@ui.ViewHandle::invalid())
  let sheet_handle : Ref[@ui.ViewHandle] = Ref(@ui.ViewHandle::invalid())
  let drag_node : Ref[@locus.SceneNodeId] = Ref(@locus.SceneNodeId::none())
  let label_node : Ref[@locus.SceneNodeId] = Ref(@locus.SceneNodeId::none())
  let last_measured_tid = Ref(0)
  let detail_cleanups = Ref(0)
  let temp_page_cleanups = Ref(0)
  let cancel_deliveries = Ref(0)

  let app = @ui.UiApp::mount(
    ctx => {
      stack_handle.val = @ui.navigation_stack(
        ctx,
        controller=nav,
        root_key="list",
        root=rctx => {
          @ui.static_text(rctx, "Root List Page").mount()
        },
      )
      .handle()
    },
    host_gen=1,
    width=390.0,
    height=844.0,
    scale=2.0,
  ).unwrap()
  let host1 = @ui.VirtualMobileHost::new(host_gen=1, pool_start_id=1)
  assert_true(host1.tick(app))

  // Push active detail page containing text_field, embedded canvas_view (with self-measured text), and bottom_sheet.
  assert_true(
    nav.push("detail", dctx => {
      dctx.scope().on_cleanup(() => detail_cleanups.val = detail_cleanups.val + 1)
      @ui.stack(dctx)
      ..style(@layout.flex_column().with_size(@layout.percent(1.0), @layout.percent(1.0)))
      ..children(sctx => {
        @ui.column(sctx)
        ..children(cctx => {
          detail_input.val = @ui.text_field(cctx)
            ..value("Keep across reconnect")
            .handle()
          canvas_handle.val = @ui.canvas_view(cctx)
            ..style(@layout.BoxStyle::default().with_size(@layout.px(200.0), @layout.px(120.0)))
            ..controller(canvas_ctrl)
            ..setup((scene, router, scope) => {
              let dn = scene.create_node(
                visual=@locus.NodeVisual::from_box(
                  @locus.BoxVisual::solid(
                    @locus.Color::from_u32_rgba(0xf97316ffU),
                  ),
                ),
                rect=@locus.Rect::new(20.0, 20.0, 40.0, 40.0),
              )
              let ln = scene.create_node(
                visual=@locus.NodeVisual::from_text_run(
                  @locus.TextRunVisual::new(@locus.Color::black()),
                ),
                rect=@locus.Rect::new(80.0, 20.0, 90.0, 18.0),
              )
              ignore(scene.append_child(scene.root(), dn))
              ignore(scene.append_child(scene.root(), ln))
              ignore(
                router.on(
                  dn,
                  @locus.PointerEventKind::Cancel,
                  _ => cancel_deliveries.val = cancel_deliveries.val + 1,
                  scope~,
                ),
              )
              drag_node.val = dn
              label_node.val = ln
            })
            ..on_prepare(pctx => {
              if last_measured_tid.val == 0 || pctx.is_reconnect_resync() {
                last_measured_tid.val = pctx.measure_and_attach_text(
                  label_node.val,
                  "Reconnected Label",
                )
              }
            })
            ..on_pointer(pctx => {
              if pctx.kind() == @ui.CanvasPointerKind::Down {
                match pctx.dispatch().target() {
                  Some(t) if t == drag_node.val =>
                    ignore(pctx.set_pointer_capture(t))
                  _ => ()
                }
              }
            })
            .handle()
        })
        .mount()
        sheet_handle.val = @ui.bottom_sheet(sctx, controller=sheet).handle()
      })
      .mount()
    }),
  )
  assert_true(host1.tick(app))
  assert_true(sheet.open(bctx => @ui.static_text(bctx, "Sheet Survived").mount()))
  assert_true(host1.tick(app))
  let old_tid = last_measured_tid.val
  assert_true(old_tid > 0 && old_tid < 1000)

  // Edit text, start active multi-touch capture on canvas, start gesture on sheet,
  // AND push+pop a temporary 3rd page so departing_overlays has 1 entry before reconnect!
  assert_true(
    app.enqueue_event_bytes(
      host1.encode_text_input_snapshot(
        detail_input.val.view_id(),
        text="Persisted Input",
        sel_start=15,
        sel_end=15,
      ),
    ),
  )
  assert_true(host1.tick(app))
  assert_eq(
    app.canvas_pointer(1, canvas_handle.val, 0, @ui.CanvasPointerKind::Down, 30.0, 30.0),
    7,
  )
  assert_eq(
    app.canvas_pointer(1, canvas_handle.val, 1, @ui.CanvasPointerKind::Down, 35.0, 35.0),
    7,
  )
  assert_true(
    app.enqueue_event_bytes(
      host1.encode_nav_transaction(
        sheet_handle.val.view_id(),
        @ui_wire.NavTransactionPhase::Start,
        1,
      ),
    ),
  )
  assert_true(host1.tick(app))
  assert_eq(sheet.active_transaction_id(), 1)
  assert_true(
    nav.push("temp3", tctx => {
      tctx
        .scope()
        .on_cleanup(() => temp_page_cleanups.val = temp_page_cleanups.val + 1)
      @ui.static_text(tctx, "Temp Page").mount()
    }),
  )
  assert_true(nav.pop())
  assert_eq(nav.stats().unwrap().departing_count, 1)
  assert_eq(temp_page_cleanups.val, 0)

  // Reconnect to host2 (host_gen=2, distinct text pool starting at 1000).
  assert_true(
    app.reconnect(
      2,
      414.0,
      896.0,
      3.0,
      host1.text_pool(),
      dark_mode=true,
      font_scale=1.25,
    ),
  )
  host1.destroy()
  // B-02 invariants:
  // 1. Departing temp3 disposed once; active detail page + sheet + input + canvas 100% survived!
  assert_eq(temp_page_cleanups.val, 1)
  assert_eq(detail_cleanups.val, 0)
  assert_eq(nav.depth(), 2)
  assert_true(sheet.is_open())
  assert_eq(
    app.text_input_state(detail_input.val).unwrap().text,
    "Persisted Input",
  )
  // 2. Old gesture & old canvas pointers cleared cleanly (Cancel delivered to both pointers 0 & 1)!
  assert_eq(sheet.active_transaction_id(), 0)
  assert_eq(cancel_deliveries.val, 2)
  assert_eq(app.canvas_stats(canvas_handle.val).unwrap().active_pointers, 0)
  assert_eq(app.canvas_stats(canvas_handle.val).unwrap().active_captures, 0)
  // 3. Old text pool 100% clean with zero leaks!
  assert_true(host1.text_pool().is_clean())

  // Flush into host2 -> canvas re-shapes in new pool (ID >= 1000) & redraws bit-exact!
  let host2 = @ui.VirtualMobileHost::new(host_gen=2, pool_start_id=1000)
  assert_true(host2.tick(app))
  assert_true(last_measured_tid.val >= 1000)
  assert_true(host2.text_pool().is_live(last_measured_tid.val))
  assert_eq(
    host2.view(canvas_handle.val.view_id()).unwrap().canvas_held_text_ids,
    [last_measured_tid.val],
  )
  assert_eq(
    host2.canvas_diff_against_full_redraw(app, canvas_handle.val.view_id()),
    0,
  )
  // Verify reconnect font_scale=1.25 propagated to text input font_size (15.0 * 1.25 = 18.75).
  assert_eq(
    host2
      .view(detail_input.val.view_id())
      .unwrap()
      .text_input_props
      .unwrap()
      .font_size(),
    18.75,
  )

  // K-2 direct teardown with NO next frame while multi-touch capture + open sheet + active nav tx + departing page exist!
  assert_eq(
    app.canvas_pointer(2, canvas_handle.val, 10, @ui.CanvasPointerKind::Down, 30.0, 30.0),
    7,
  )
  assert_eq(
    app.canvas_pointer(2, canvas_handle.val, 11, @ui.CanvasPointerKind::Down, 32.0, 32.0),
    7,
  )
  assert_true(
    app.enqueue_event_bytes(
      host2.encode_nav_transaction(
        stack_handle.val.view_id(),
        @ui_wire.NavTransactionPhase::Start,
        1,
      ),
    ),
  )
  assert_true(host2.tick(app))
  assert_eq(nav.active_transaction_id(), 1)
  assert_true(
    nav.push("departing_at_exit", ectx => {
      @ui.static_text(ectx, "Exiting").mount()
    }),
  )
  assert_true(nav.pop())
  // Directly dispose with NO flush -> Cancel delivered to both pointers 10 & 11 before router.dispose()!
  assert_true(app.dispose(host2.text_pool()))
  host2.destroy()
  assert_eq(cancel_deliveries.val, 4)
  assert_eq(detail_cleanups.val, 1)
  assert_false(nav.is_mounted())
  assert_false(sheet.is_mounted())
  assert_false(canvas_ctrl.is_mounted())
  assert_true(app.is_strictly_clean())
  assert_true(host2.text_pool().is_clean())
}

///|
test "M-01 adversarial edges: 3-level nav stack isolation, departing canvas rejects sync pointer, hidden text wire_len==0 sync, bogus text ID stage rollback, pixel diff sensitivity" {
  let nav = @ui.NavController::new()
  let stack_handle : Ref[@ui.ViewHandle] = Ref(@ui.ViewHandle::invalid())
  let p2_canvas_handle : Ref[@ui.ViewHandle] = Ref(@ui.ViewHandle::invalid())
  let p2_canvas_ctrl = @ui.CanvasController::new()
  let hidden_text_node : Ref[@locus.SceneNodeId] = Ref(
    @locus.SceneNodeId::none(),
  )
  let hidden_tid = Ref(0)
  let clear_hidden_text = Ref(false)

  let app = @ui.UiApp::mount(
    ctx => {
      stack_handle.val = @ui.navigation_stack(
        ctx,
        controller=nav,
        root_key="p0",
        root=rctx => @ui.static_text(rctx, "Page 0").mount(),
      ).handle()
    },
    host_gen=1,
    width=320.0,
    height=480.0,
    scale=2.0,
  ).unwrap()
  let host = @ui.VirtualMobileHost::new(host_gen=1)
  assert_true(host.tick(app))

  // Push page 1 and page 2 (with canvas containing a hidden text node).
  assert_true(nav.push("p1", c => @ui.static_text(c, "Page 1").mount()))
  assert_true(
    nav.push("p2", c => {
      p2_canvas_handle.val = @ui.canvas_view(c)
        ..style(
          @layout.BoxStyle::default().with_size(
            @layout.px(120.0),
            @layout.px(80.0),
          ),
        )
        ..controller(p2_canvas_ctrl)
        ..setup((scene, _router, _scope) => {
          let bg = scene.create_node(
            visual=@locus.NodeVisual::from_box(
              @locus.BoxVisual::solid(@locus.Color::from_u32_rgba(0x112233ffU)),
            ),
            rect=@locus.Rect::new(0.0, 0.0, 40.0, 40.0),
          )
          let ht = scene.create_node(
            visual=@locus.NodeVisual::from_text_run(
              @locus.TextRunVisual::new(@locus.Color::black()),
            ),
            rect=@locus.Rect::new(50.0, 10.0, 50.0, 16.0),
            visible=false,
          )
          ignore(scene.append_child(scene.root(), bg))
          ignore(scene.append_child(scene.root(), ht))
          hidden_text_node.val = ht
        })
        ..on_prepare(pctx => {
          if hidden_tid.val == 0 && !clear_hidden_text.val {
            hidden_tid.val = pctx.measure_and_attach_text(
              hidden_text_node.val,
              "Hidden Text",
            )
          }
          if clear_hidden_text.val {
            pctx.clear_node_text(hidden_text_node.val)
          }
        })
        .handle()
    }),
  )
  assert_true(host.tick(app))

  // 3-level isolation check: p0 & p1 isolated, p2 not isolated.
  let sid = stack_handle.val.view_id()
  let kids3 = host.view(sid).unwrap().children
  assert_eq(kids3.length(), 3)
  assert_true(host.view(kids3[0]).unwrap().a11y_isolated)
  assert_true(host.view(kids3[1]).unwrap().a11y_isolated)
  assert_false(host.view(kids3[2]).unwrap().a11y_isolated)

  // Hidden text node retirement triggers sync-only SetCanvasFrame (`wire_len == 0`) with 0 redraws!
  let cid = p2_canvas_handle.val.view_id()
  assert_eq(host.view(cid).unwrap().canvas_held_text_ids, [hidden_tid.val])
  let redraws_before = host.view(cid).unwrap().canvas_redraw_count
  clear_hidden_text.val = true
  p2_canvas_ctrl.mark_dirty()
  assert_true(host.tick(app))
  assert_eq(host.view(cid).unwrap().canvas_held_text_ids, [])
  assert_eq(host.view(cid).unwrap().canvas_redraw_count, redraws_before)
  assert_false(host.text_pool().is_live(hidden_tid.val))
  assert_eq(host.text_pool().violation_count(), 0)

  // Public canvas readback & full-redraw diff check (pixel diff sensitivity covered in canvas_raster_wbtest.mbt).
  assert_eq(host.view(cid).unwrap().canvas_pixel_size(), (240, 160))
  assert_eq(host.canvas_diff_against_full_redraw(app, cid), 0)

  // Pop p2 -> while p2 is departing (before flush), sync canvas_pointer MUST return -1!
  assert_true(nav.pop())
  assert_eq(
    app.canvas_pointer(
      1,
      p2_canvas_handle.val,
      0,
      @ui.CanvasPointerKind::Down,
      10.0,
      10.0,
    ),
    -1,
  )
  assert_true(host.tick(app))
  // Now 2 levels remain: p0 STILL isolated, p1 restored!
  let kids2 = host.view(sid).unwrap().children
  assert_eq(kids2.length(), 2)
  assert_true(host.view(kids2[0]).unwrap().a11y_isolated)
  assert_false(host.view(kids2[1]).unwrap().a11y_isolated)

  // Host rejects SetCanvasFrame referencing bogus/unknown ShapedTextId without mutating state.
  let bogus_host = @ui.VirtualMobileHost::new(host_gen=1)
  let bogus_frame = @ui_wire.encode_frame({
    host_gen: 1,
    frame_seq: 1,
    base_seq: 0,
    flags: @ui_wire.FLAG_FULL_SYNC,
    ops: [
      @ui_wire.DownlinkOp::CreateView(
        view_id=1,
        kind=@ui_wire.ViewKind::CanvasView,
      ),
      @ui_wire.DownlinkOp::SetCanvasFrame(
        view_id=1,
        frame=@ui_wire.WireCanvasFrame::new(
          logical_width=100.0,
          logical_height=100.0,
          scale=1.0,
          active_text_ids=[99999],
        ),
      ),
    ],
  })
  assert_false(bogus_host.submit(bogus_frame))
  assert_eq(bogus_host.active_view_count(), 0)
  assert_eq(bogus_host.text_pool().violation_count(), 1)

  assert_true(app.dispose(host.text_pool()))
  host.destroy()
  assert_true(app.is_strictly_clean())
  assert_true(host.text_pool().is_clean())
}

///|
test "DEF-01 regression: departing overlay subtree detaches nested bottom_sheet, nested navigation_stack, and canvas controllers during reject window" {
  let outer_nav = @ui.NavController::new()
  let inner_nav = @ui.NavController::new()
  let sheet = @ui.BottomSheetController::new()
  let canvas_ctrl = @ui.CanvasController::new()
  let sheet_handle : Ref[@ui.ViewHandle] = Ref(@ui.ViewHandle::invalid())
  let inner_nav_handle : Ref[@ui.ViewHandle] = Ref(@ui.ViewHandle::invalid())
  let canvas_handle : Ref[@ui.ViewHandle] = Ref(@ui.ViewHandle::invalid())
  let sheet_dismiss_calls = Ref(0)
  let sheet_commit_calls = Ref(0)
  let sheet_cancel_calls = Ref(0)
  let inner_commit_calls = Ref(0)
  let detail_disposals = Ref(0)
  let sheet_disposals = Ref(0)
  let inner_disposals = Ref(0)
  let a11y_calls = Ref(0)

  let app = @ui.UiApp::mount(
    ctx => {
      @ui.navigation_stack(
        ctx,
        controller=outer_nav,
        root_key="home",
        root=rctx => @ui.static_text(rctx, "Home").mount(),
      ).mount()
    },
    host_gen=1,
    width=390.0,
    height=844.0,
    scale=2.0,
  ).unwrap()
  let host = @ui.VirtualMobileHost::new(host_gen=1)
  assert_true(host.tick(app))

  assert_true(
    outer_nav.push("detail", dctx => {
      dctx
        .scope()
        .on_cleanup(() => detail_disposals.val = detail_disposals.val + 1)
      @ui.stack(dctx)
      ..style(
        @layout.flex_column().with_size(
          @layout.percent(1.0),
          @layout.percent(1.0),
        ),
      )
      ..children(sctx => {
        @ui.column(sctx)
        ..children(cctx => {
          inner_nav_handle.val = @ui.navigation_stack(
            cctx,
            controller=inner_nav,
            root_key="sub_root",
            root=sr => @ui.static_text(sr, "Sub Root").mount(),
          )
            ..on_transaction_commit(_ => {
              inner_commit_calls.val = inner_commit_calls.val + 1
            })
            .handle()
          canvas_handle.val = @ui.canvas_view(cctx)
            ..style(
              @layout.BoxStyle::default().with_size(
                @layout.px(120.0),
                @layout.px(80.0),
              ),
            )
            ..controller(canvas_ctrl)
            ..on_a11y_action((_, _) => a11y_calls.val = a11y_calls.val + 1)
            .handle()
        })
        .mount()
        sheet_handle.val = @ui.bottom_sheet(sctx, controller=sheet)
          ..on_dismiss(() => {
            sheet_dismiss_calls.val = sheet_dismiss_calls.val + 1
          })
          ..on_transaction_commit(_ => {
            sheet_commit_calls.val = sheet_commit_calls.val + 1
          })
          ..on_transaction_cancel(_ => {
            sheet_cancel_calls.val = sheet_cancel_calls.val + 1
          })
          .handle()
      })
      .mount()
    }),
  )
  assert_true(host.tick(app))
  assert_true(
    inner_nav.push("sub_child", sc => {
      sc
        .scope()
        .on_cleanup(() => inner_disposals.val = inner_disposals.val + 1)
      @ui.static_text(sc, "Sub Child").mount()
    }),
  )
  assert_true(
    sheet.open(bctx => {
      bctx
        .scope()
        .on_cleanup(() => sheet_disposals.val = sheet_disposals.val + 1)
      @ui.static_text(bctx, "Nested Sheet").mount()
    }),
  )
  assert_true(host.tick(app))

  // Pop outer detail page and reject frame so detail subtree sits in departing_overlays.
  assert_true(outer_nav.pop())
  host.reject_next_frame()
  assert_false(host.tick(app))
  assert_eq(detail_disposals.val, 0)

  // During reject window, nested bottom_sheet, nested navigation_stack, and canvas MUST reject all events & mutations!
  let sid = sheet_handle.val.view_id()
  let inid = inner_nav_handle.val.view_id()
  let cid = canvas_handle.val.view_id()
  assert_true(
    app.enqueue_event_bytes(
      host.encode_nav_transaction(sid, @ui_wire.NavTransactionPhase::Start, 1),
    ),
  )
  assert_true(
    app.enqueue_event_bytes(
      host.encode_nav_transaction(
        sid,
        @ui_wire.NavTransactionPhase::Commit,
        1,
        progress=1.0,
      ),
    ),
  )
  assert_true(
    app.enqueue_event_bytes(
      host.encode_nav_transaction(inid, @ui_wire.NavTransactionPhase::Start, 1),
    ),
  )
  assert_true(
    app.enqueue_event_bytes(
      host.encode_canvas_a11y_action(
        cid,
        @ui_wire.CanvasA11yActionKind::Activate,
        1,
      ),
    ),
  )
  assert_true(app.enqueue_event_bytes(host.encode_canvas_backing_lost(cid)))
  // Flush while still rejecting frame -> all 5 queued events target departing overlays and must be ignored.
  host.reject_next_frame()
  assert_false(host.tick(app))
  assert_eq(detail_disposals.val, 0)
  assert_eq(canvas_ctrl.stats().unwrap().backing_lost_count, 0)
  assert_eq(
    app.canvas_pointer(
      1,
      canvas_handle.val,
      0,
      @ui.CanvasPointerKind::Down,
      10.0,
      10.0,
    ),
    -1,
  )
  assert_false(sheet.dismiss())
  assert_false(sheet.open(b => @ui.static_text(b, "Should fail").mount()))
  assert_false(inner_nav.pop())
  assert_false(
    inner_nav.push("should_fail", p => @ui.static_text(p, "No").mount()),
  )
  canvas_ctrl.mark_dirty()
  canvas_ctrl.request_full_redraw()
  canvas_ctrl.set_a11y_nodes([
    @ui_wire.WireCanvasA11yNode::new(
      item_id=1,
      rect=@ui_wire.WireRect::new(0.0, 0.0, 10.0, 10.0),
      label="Ignored",
    ),
  ])
  assert_eq(canvas_ctrl.stats().unwrap().a11y_node_count, 0)
  assert_eq(sheet_dismiss_calls.val, 0)
  assert_eq(sheet_commit_calls.val, 0)
  assert_eq(sheet_cancel_calls.val, 0)
  assert_eq(inner_commit_calls.val, 0)
  assert_eq(a11y_calls.val, 0)

  // Retry succeeds -> outer detail + nested sheet + nested child disposed precisely once!
  assert_true(host.tick(app))
  assert_eq(detail_disposals.val, 1)
  assert_eq(sheet_disposals.val, 1)
  assert_eq(inner_disposals.val, 1)
  assert_eq(sheet_dismiss_calls.val, 0)
  assert_eq(sheet_commit_calls.val, 0)

  assert_true(app.dispose(host.text_pool()))
  host.destroy()
  assert_true(app.is_strictly_clean())
  assert_true(host.text_pool().is_clean())
}

///|
test "DEF-02 regression: UiApp::flush ops.is_empty() early return drains pending_canvas_layout_releases cleanly" {
  let canvas_ctrl = @ui.CanvasController::new()
  let scratch_node : Ref[@locus.SceneNodeId] = Ref(@locus.SceneNodeId::none())
  let run_temp_measure = Ref(false)
  let measured_tid = Ref(0)

  let app = @ui.UiApp::mount(
    ctx => {
      @ui.canvas_view(ctx)
      ..style(
        @layout.BoxStyle::default().with_size(
          @layout.px(160.0),
          @layout.px(100.0),
        ),
      )
      ..controller(canvas_ctrl)
      ..setup((scene, _router, _scope) => {
        // Detached node (not appended to root) so measuring & clearing on it causes zero display ops.
        scratch_node.val = scene.create_node(
          visual=@locus.NodeVisual::from_text_run(
            @locus.TextRunVisual::new(@locus.Color::black()),
          ),
          rect=@locus.Rect::new(0.0, 0.0, 80.0, 20.0),
        )
      })
      ..on_prepare(pctx => {
        if run_temp_measure.val {
          run_temp_measure.val = false
          measured_tid.val = pctx.measure_and_attach_text(
            scratch_node.val,
            "Ephemeral",
          )
          pctx.clear_node_text(scratch_node.val)
        }
      })
      .mount()
    },
    host_gen=1,
    width=200.0,
    height=200.0,
    scale=2.0,
  ).unwrap()
  let host = @ui.VirtualMobileHost::new(host_gen=1)
  assert_true(host.tick(app))
  assert_eq(host.text_pool().active_count(), 0)

  // Trigger ephemeral measure + clear in on_prepare producing ops.is_empty() && !needs_full_sync.
  run_temp_measure.val = true
  canvas_ctrl.mark_dirty()
  assert_true(host.tick(app))
  assert_true(measured_tid.val > 0)
  assert_eq(app.stats().last_frame_ops, 0)
  // Party 1 handle MUST be drained immediately on successful empty flush!
  assert_eq(host.text_pool().active_count(), 0)
  assert_eq(host.text_pool().violation_count(), 0)
  assert_eq(host.text_pool().premature_release_count(), 0)

  assert_true(app.dispose(host.text_pool()))
  host.destroy()
  assert_true(app.is_strictly_clean())
  assert_true(host.text_pool().is_clean())
}

///|
test "DEF-03 regression: font_scale-only EnvironmentChanged wakes canvas on_prepare while keeping untouched canvas is_noop()" {
  let aware_ctrl = @ui.CanvasController::new()
  let idle_ctrl = @ui.CanvasController::new()
  let aware_handle : Ref[@ui.ViewHandle] = Ref(@ui.ViewHandle::invalid())
  let idle_handle : Ref[@ui.ViewHandle] = Ref(@ui.ViewHandle::invalid())
  let aware_text_node : Ref[@locus.SceneNodeId] = Ref(@locus.SceneNodeId::none())
  let aware_seen_fs = Ref(0.0)
  let idle_seen_fs = Ref(0.0)
  let last_aware_tid = Ref(0)

  let app = @ui.UiApp::mount(
    ctx => {
      @ui.column(ctx)
      ..children(cctx => {
        aware_handle.val = @ui.canvas_view(cctx)
          ..style(
            @layout.BoxStyle::default().with_size(
              @layout.px(160.0),
              @layout.px(60.0),
            ),
          )
          ..controller(aware_ctrl)
          ..setup((scene, _router, _scope) => {
            let tn = scene.create_node(
              visual=@locus.NodeVisual::from_text_run(
                @locus.TextRunVisual::new(@locus.Color::black()),
              ),
              rect=@locus.Rect::new(4.0, 4.0, 120.0, 24.0),
            )
            ignore(scene.append_child(scene.root(), tn))
            aware_text_node.val = tn
          })
          ..on_prepare(pctx => {
            let fs = pctx.font_scale()
            if fs != aware_seen_fs.val || pctx.is_reconnect_resync() {
              aware_seen_fs.val = fs
              last_aware_tid.val = pctx.measure_and_attach_text(
                aware_text_node.val,
                "Scaled Canvas Text",
                style=@layout.TextStyle::default().with_font_size(14.0 * fs),
              )
            }
          })
          .handle()
        idle_handle.val = @ui.canvas_view(cctx)
          ..style(
            @layout.BoxStyle::default().with_size(
              @layout.px(160.0),
              @layout.px(60.0),
            ),
          )
          ..controller(idle_ctrl)
          ..setup((scene, _router, _scope) => {
            let bx = scene.create_node(
              visual=@locus.NodeVisual::from_box(
                @locus.BoxVisual::solid(
                  @locus.Color::from_u32_rgba(0x3b82f6ffU),
                ),
              ),
              rect=@locus.Rect::new(10.0, 10.0, 40.0, 40.0),
            )
            ignore(scene.append_child(scene.root(), bx))
          })
          ..on_prepare(pctx => { idle_seen_fs.val = pctx.font_scale() })
          .handle()
      })
      .mount()
    },
    host_gen=1,
    width=390.0,
    height=600.0,
    scale=2.0,
  ).unwrap()
  let host = @ui.VirtualMobileHost::new(host_gen=1)
  assert_true(host.tick(app))
  assert_eq(aware_seen_fs.val, 1.0)
  assert_eq(idle_seen_fs.val, 1.0)
  let tid_before = last_aware_tid.val
  let idle_frames_before = host
    .view(idle_handle.val.view_id())
    .unwrap().canvas_frame_count
  let idle_skips_before = app.canvas_stats(idle_handle.val).unwrap().noop_skips

  // Change ONLY font_scale (1.0 -> 1.75), keeping width/height/scale/dark/safe/keyboard unchanged!
  assert_true(
    app.enqueue_event_bytes(
      host.encode_environment(
        dark_mode=false,
        width=390.0,
        height=600.0,
        scale=2.0,
        font_scale=1.75,
      ),
    ),
  )
  assert_true(host.tick(app))
  assert_eq(aware_seen_fs.val, 1.75)
  assert_eq(idle_seen_fs.val, 1.75)
  assert_true(last_aware_tid.val != tid_before)
  assert_eq(host.text_pool().font_size_of(last_aware_tid.val), Some(24.5))
  assert_false(host.text_pool().is_live(tid_before))
  // Untouched idle canvas kept is_noop() and emitted ZERO redundant SetCanvasFrame!
  assert_eq(
    host.view(idle_handle.val.view_id()).unwrap().canvas_frame_count,
    idle_frames_before,
  )
  assert_eq(
    app.canvas_stats(idle_handle.val).unwrap().noop_skips,
    idle_skips_before + 1,
  )

  assert_true(app.dispose(host.text_pool()))
  host.destroy()
  assert_true(app.is_strictly_clean())
  assert_true(host.text_pool().is_clean())
}

///|
test "M-01 Step 2: navigation_stack & bottom_sheet wrapper frames match exact viewport dimensions (percent 1.0)" {
  let nav = @ui.NavController::new()
  let sheet = @ui.BottomSheetController::new()
  let stack_h : Ref[@ui.ViewHandle] = Ref(@ui.ViewHandle::invalid())
  let sheet_h : Ref[@ui.ViewHandle] = Ref(@ui.ViewHandle::invalid())
  let app = @ui.UiApp::mount(
    ctx => {
      @ui.stack(ctx)
      ..style(@layout.flex_column().with_size(@layout.percent(1.0), @layout.percent(1.0)))
      ..children(st => {
        stack_h.val = @ui.navigation_stack(
          st,
          controller=nav,
          root_key="home",
          root=rctx => {
            @ui.static_text(rctx, "Home")..a11y(label="Home Label").mount()
          },
        )
        ..a11y(label="Nav")
        .handle()
        sheet_h.val = @ui.bottom_sheet(st, controller=sheet)
          ..a11y(label="Sheet")
          .handle()
      })
      .mount()
    },
    host_gen=1,
    width=390.0,
    height=600.0,
    scale=2.0,
  ).unwrap()
  let host = @ui.VirtualMobileHost::new(host_gen=1)
  assert_true(host.tick(app))
  let nav_v = host.view(stack_h.val.view_id()).unwrap()
  assert_eq(nav_v.rect.width(), 390.0)
  assert_eq(nav_v.rect.height(), 600.0)
  let home_wrap = host.view(nav_v.children[0]).unwrap()
  assert_eq(home_wrap.rect.width(), 390.0)
  assert_eq(home_wrap.rect.height(), 600.0)

  assert_true(
    sheet.open(sctx => {
      @ui.static_text(sctx, "Panel")..a11y(label="Sheet Text").mount()
    }, key="panel"),
  )
  assert_true(host.tick(app))
  let sheet_v = host.view(sheet_h.val.view_id()).unwrap()
  assert_eq(sheet_v.rect.width(), 390.0)
  assert_eq(sheet_v.rect.height(), 600.0)
  let panel_wrap = host.view(sheet_v.children[0]).unwrap()
  assert_eq(panel_wrap.rect.width(), 390.0)
  assert_true(panel_wrap.rect.height() > 0.0 && panel_wrap.rect.height() < 600.0)

  assert_true(app.dispose(host.text_pool()))
  host.destroy()
  assert_true(app.is_strictly_clean())
  assert_true(host.text_pool().is_clean())
}

///|
test "M-03 R-11: CanvasPrepareContext::measure_and_attach_text guards dangling node before measure (zero Party 1 leak)" {
  let canvas_ctrl = @ui.CanvasController::new()
  let removed_node : Ref[@locus.SceneNodeId] = Ref(@locus.SceneNodeId::none())
  let run_dangling = Ref(false)
  let dangling_res = Ref(-1)
  let none_res = Ref(-1)
  let shared_res = Ref(-1)
  let text_handle : Ref[@ui.ViewHandle] = Ref(@ui.ViewHandle::invalid())

  let app = @ui.UiApp::mount(
    ctx => {
      @ui.column(ctx)
      ..children(cctx => {
        text_handle.val = @ui.static_text(cctx, "Shared Host Text").handle()
        @ui.canvas_view(cctx)
        ..style(
          @layout.BoxStyle::default().with_size(
            @layout.px(120.0),
            @layout.px(60.0),
          ),
        )
        ..controller(canvas_ctrl)
        ..setup((scene, _router, _scope) => {
          let tmp = scene.create_node(
            visual=@locus.NodeVisual::from_text_run(
              @locus.TextRunVisual::new(@locus.Color::black()),
            ),
            rect=@locus.Rect::new(0.0, 0.0, 60.0, 20.0),
          )
          ignore(scene.append_child(scene.root(), tmp))
          ignore(scene.remove_node(tmp))
          removed_node.val = tmp
        })
        ..on_prepare(pctx => {
          if run_dangling.val {
            run_dangling.val = false
            dangling_res.val = pctx.measure_and_attach_text(
              removed_node.val,
              "Must Not Measure",
            )
            none_res.val = pctx.measure_and_attach_text(
              @locus.SceneNodeId::none(),
              "Must Not Measure None",
            )
            shared_res.val = pctx.attach_shared_layout_text(
              removed_node.val,
              text_handle.val,
            )
          }
        })
        .mount()
      })
      .mount()
    },
    host_gen=1,
    width=200.0,
    height=200.0,
    scale=2.0,
  ).unwrap()
  let host = @ui.VirtualMobileHost::new(host_gen=1)
  assert_true(host.tick(app))
  let measures_before = host.text_pool().measure_count()
  let active_before = host.text_pool().active_count()

  run_dangling.val = true
  canvas_ctrl.mark_dirty()
  assert_true(host.tick(app))
  assert_eq(dangling_res.val, 0)
  assert_eq(none_res.val, 0)
  assert_eq(shared_res.val, 0)
  assert_eq(host.text_pool().measure_count(), measures_before)
  assert_eq(host.text_pool().active_count(), active_before)
  assert_eq(canvas_ctrl.stats().unwrap().canvas_layout_held_texts, 0)

  assert_true(app.dispose(host.text_pool()))
  host.destroy()
  assert_true(app.is_strictly_clean())
  assert_true(host.text_pool().is_clean())
}

///|
test "M-03 R-10: VirtualMobileHost aggregates multi-BottomSheet isolation across close, destroy, insert, reorder, and preserves NavigationStack" {
  // Part A: Real UiApp with two sibling bottom_sheets + normal sibling in same stack.
  let sheet1 = @ui.BottomSheetController::new()
  let sheet2 = @ui.BottomSheetController::new()
  let sibling_h : Ref[@ui.ViewHandle] = Ref(@ui.ViewHandle::invalid())
  let sheet1_h : Ref[@ui.ViewHandle] = Ref(@ui.ViewHandle::invalid())
  let sheet2_h : Ref[@ui.ViewHandle] = Ref(@ui.ViewHandle::invalid())
  let app = @ui.UiApp::mount(
    ctx => {
      @ui.stack(ctx)
      ..style(
        @layout.flex_column().with_size(
          @layout.percent(1.0),
          @layout.percent(1.0),
        ),
      )
      ..children(st => {
        sibling_h.val = @ui.box(st)..a11y(label="Background Sibling").handle()
        sheet1_h.val = @ui.bottom_sheet(st, controller=sheet1)
          ..a11y(label="Sheet 1")
          .handle()
        sheet2_h.val = @ui.bottom_sheet(st, controller=sheet2)
          ..a11y(label="Sheet 2")
          .handle()
      })
      .mount()
    },
    host_gen=1,
    width=390.0,
    height=600.0,
    scale=2.0,
  ).unwrap()
  let host = @ui.VirtualMobileHost::new(host_gen=1)
  assert_true(host.tick(app))
  let sib_id = sibling_h.val.view_id()
  let s1_id = sheet1_h.val.view_id()
  let s2_id = sheet2_h.val.view_id()
  assert_false(host.view(sib_id).unwrap().a11y_isolated)
  assert_false(host.view(s1_id).unwrap().a11y_isolated)
  assert_false(host.view(s2_id).unwrap().a11y_isolated)

  // Open both sheets -> sibling isolated, neither open sheet isolated.
  assert_true(sheet1.open(s => @ui.static_text(s, "S1").mount(), key="s1"))
  assert_true(sheet2.open(s => @ui.static_text(s, "S2").mount(), key="s2"))
  assert_true(host.tick(app))
  assert_true(host.view(sib_id).unwrap().a11y_isolated)
  assert_false(host.view(s1_id).unwrap().a11y_isolated)
  assert_false(host.view(s2_id).unwrap().a11y_isolated)

  // Close sheet1 while sheet2 remains open -> sibling MUST stay isolated, sheet1 becomes isolated, sheet2 stays un-isolated!
  assert_true(sheet1.dismiss())
  assert_true(host.tick(app))
  assert_true(host.view(sib_id).unwrap().a11y_isolated)
  assert_true(host.view(s1_id).unwrap().a11y_isolated)
  assert_false(host.view(s2_id).unwrap().a11y_isolated)

  // Close sheet2 -> all siblings immediately un-isolated!
  assert_true(sheet2.dismiss())
  assert_true(host.tick(app))
  assert_false(host.view(sib_id).unwrap().a11y_isolated)
  assert_false(host.view(s1_id).unwrap().a11y_isolated)
  assert_false(host.view(s2_id).unwrap().a11y_isolated)

  assert_true(app.dispose(host.text_pool()))
  host.destroy()
  assert_true(app.is_strictly_clean())
  assert_true(host.text_pool().is_clean())

  // Part B: Direct wire frames covering DestroyView of open sheet, dynamic InsertChild/ReorderChildren/RemoveChild,
  // and non-interference with NavigationStack.
  let h2 = @ui.VirtualMobileHost::new(host_gen=1)
  let open_iso = @ui_wire.WireNavOverlayProps::try_new(
    modal_a11y_isolate=true,
    sheet_open=true,
  ).unwrap()
  let nav_props = @ui_wire.WireNavOverlayProps::try_new(
    active_page_view_id=21,
    modal_a11y_isolate=true,
  ).unwrap()
  let f1 = @ui_wire.encode_frame({
    host_gen: 1,
    frame_seq: 1,
    base_seq: 0,
    flags: @ui_wire.FLAG_FULL_SYNC,
    ops: [
      @ui_wire.DownlinkOp::CreateView(view_id=1, kind=@ui_wire.ViewKind::Stack),
      @ui_wire.DownlinkOp::CreateView(view_id=2, kind=@ui_wire.ViewKind::Box),
      @ui_wire.DownlinkOp::CreateView(
        view_id=3,
        kind=@ui_wire.ViewKind::BottomSheet,
      ),
      @ui_wire.DownlinkOp::CreateView(
        view_id=4,
        kind=@ui_wire.ViewKind::BottomSheet,
      ),
      @ui_wire.DownlinkOp::CreateView(
        view_id=20,
        kind=@ui_wire.ViewKind::NavigationStack,
      ),
      @ui_wire.DownlinkOp::CreateView(view_id=21, kind=@ui_wire.ViewKind::Box),
      @ui_wire.DownlinkOp::CreateView(view_id=22, kind=@ui_wire.ViewKind::Box),
      @ui_wire.DownlinkOp::InsertChild(parent_id=0, child_id=1, index=0),
      @ui_wire.DownlinkOp::InsertChild(parent_id=1, child_id=2, index=0),
      @ui_wire.DownlinkOp::InsertChild(parent_id=1, child_id=3, index=1),
      @ui_wire.DownlinkOp::InsertChild(parent_id=1, child_id=4, index=2),
      @ui_wire.DownlinkOp::InsertChild(parent_id=0, child_id=20, index=1),
      @ui_wire.DownlinkOp::InsertChild(parent_id=20, child_id=21, index=0),
      @ui_wire.DownlinkOp::InsertChild(parent_id=20, child_id=22, index=1),
      @ui_wire.DownlinkOp::SetNavOverlayProps(view_id=3, props=open_iso),
      @ui_wire.DownlinkOp::SetNavOverlayProps(view_id=4, props=open_iso),
      @ui_wire.DownlinkOp::SetNavOverlayProps(view_id=20, props=nav_props),
    ],
  })
  assert_true(h2.submit(f1))
  assert_true(h2.view(2).unwrap().a11y_isolated)
  assert_false(h2.view(3).unwrap().a11y_isolated)
  assert_false(h2.view(4).unwrap().a11y_isolated)
  // NavigationStack active_page isolation intact:
  assert_false(h2.view(21).unwrap().a11y_isolated)
  assert_true(h2.view(22).unwrap().a11y_isolated)

  // Dynamic InsertChild of sibling 5 while sheets 3 & 4 are open -> sibling 5 immediately isolated!
  let f2 = @ui_wire.encode_frame({
    host_gen: 1,
    frame_seq: 2,
    base_seq: 1,
    flags: 0,
    ops: [
      @ui_wire.DownlinkOp::CreateView(view_id=5, kind=@ui_wire.ViewKind::Box),
      @ui_wire.DownlinkOp::InsertChild(parent_id=1, child_id=5, index=1),
    ],
  })
  assert_true(h2.submit(f2))
  assert_true(h2.view(5).unwrap().a11y_isolated)

  // ReorderChildren in parent 1 keeps isolation invariant intact.
  let f3 = @ui_wire.encode_frame({
    host_gen: 1,
    frame_seq: 3,
    base_seq: 2,
    flags: 0,
    ops: [
      @ui_wire.DownlinkOp::ReorderChildren(parent_id=1, child_ids=[4, 5, 3, 2]),
    ],
  })
  assert_true(h2.submit(f3))
  assert_true(h2.view(2).unwrap().a11y_isolated)
  assert_true(h2.view(5).unwrap().a11y_isolated)
  assert_false(h2.view(3).unwrap().a11y_isolated)
  assert_false(h2.view(4).unwrap().a11y_isolated)

  // DestroyView open sheet 3 directly (without RemoveChild) -> sheet 4 still open, siblings 2 & 5 stay isolated!
  let f4 = @ui_wire.encode_frame({
    host_gen: 1,
    frame_seq: 4,
    base_seq: 3,
    flags: 0,
    ops: [@ui_wire.DownlinkOp::DestroyView(view_id=3)],
  })
  assert_true(h2.submit(f4))
  assert_true(h2.view(2).unwrap().a11y_isolated)
  assert_true(h2.view(5).unwrap().a11y_isolated)
  assert_false(h2.view(4).unwrap().a11y_isolated)

  // DestroyView remaining open sheet 4 directly -> siblings 2 & 5 immediately un-isolated!
  let f5 = @ui_wire.encode_frame({
    host_gen: 1,
    frame_seq: 5,
    base_seq: 4,
    flags: 0,
    ops: [@ui_wire.DownlinkOp::DestroyView(view_id=4)],
  })
  assert_true(h2.submit(f5))
  assert_false(h2.view(2).unwrap().a11y_isolated)
  assert_false(h2.view(5).unwrap().a11y_isolated)
  // NavigationStack children untouched throughout!
  assert_false(h2.view(21).unwrap().a11y_isolated)
  assert_true(h2.view(22).unwrap().a11y_isolated)

  h2.destroy()
  assert_true(h2.text_pool().is_clean())
}

///|
test "REQ-06: CanvasController duplicate binding clears old ref and all 3 controllers survive same-tx departing reuse + 200-round clean" {
  // Part A: Duplicate CanvasViewBuilder::controller binding must clear old controller immediately.
  let ctrl1 = @ui.CanvasController::new()
  let ctrl2 = @ui.CanvasController::new()
  let ctrl_same = @ui.CanvasController::new()
  let app_dup = @ui.UiApp::mount(
    ctx => {
      @ui.column(ctx)
      ..children(col => {
        @ui.canvas_view(col)
        ..style(
          @layout.flex_column().with_size(@layout.px(120.0), @layout.px(80.0)),
        )
        ..controller(ctrl1)
        ..controller(ctrl2)
        .mount()
        @ui.canvas_view(col)
        ..style(
          @layout.flex_column().with_size(@layout.px(120.0), @layout.px(80.0)),
        )
        ..controller(ctrl_same)
        ..controller(ctrl_same)
        .mount()
      })
      .mount()
    },
    host_gen=1,
    width=390.0,
    height=600.0,
    scale=2.0,
  ).unwrap()
  let host_dup = @ui.VirtualMobileHost::new(host_gen=1)
  assert_true(host_dup.tick(app_dup))
  assert_false(ctrl1.is_mounted())
  assert_true(ctrl2.is_mounted())
  assert_true(ctrl_same.is_mounted())
  assert_true(app_dup.dispose(host_dup.text_pool()))
  host_dup.destroy()
  assert_false(ctrl1.is_mounted())
  assert_false(ctrl2.is_mounted())
  assert_false(ctrl_same.is_mounted())
  assert_true(app_dup.is_clean())
  assert_true(app_dup.is_strictly_clean())
  assert_true(host_dup.text_pool().is_clean())

  // Part B: Same-transaction pop (departing_overlays delayed cleanup) + push reusing
  // CanvasController, NavController, and BottomSheetController across 200 rounds.
  let outer_nav = @ui.NavController::new()
  let shared_canvas = @ui.CanvasController::new()
  let shared_nav = @ui.NavController::new()
  let shared_sheet = @ui.BottomSheetController::new()
  let latest_canvas_h : Ref[@ui.ViewHandle] = Ref(@ui.ViewHandle::invalid())
  let latest_nav_h : Ref[@ui.ViewHandle] = Ref(@ui.ViewHandle::invalid())
  let latest_sheet_h : Ref[@ui.ViewHandle] = Ref(@ui.ViewHandle::invalid())
  let build_reused_page : (@ui.ViewCtx) -> Unit = page_ctx => {
    @ui.stack(page_ctx)
    ..style(
      @layout.flex_column().with_size(
        @layout.percent(1.0),
        @layout.percent(1.0),
      ),
    )
    ..children(st => {
      @ui.column(st)
      ..children(col => {
        latest_canvas_h.val = @ui.canvas_view(col)
          ..style(
            @layout.flex_column().with_size(@layout.px(100.0), @layout.px(60.0)),
          )
          ..controller(shared_canvas)
          .handle()
        latest_nav_h.val = @ui.navigation_stack(
            col,
            controller=shared_nav,
            root_key="inner-root",
            root=inner => @ui.static_text(inner, "Inner").mount(),
          )
          ..style(
            @layout.flex_column().with_size(@layout.px(100.0), @layout.px(60.0)),
          )
          .handle()
      })
      .mount()
      latest_sheet_h.val = @ui.bottom_sheet(st, controller=shared_sheet).handle()
    })
    .mount()
  }
  let app = @ui.UiApp::mount(
    ctx => {
      @ui.navigation_stack(
        ctx,
        controller=outer_nav,
        root_key="home",
        root=home => @ui.static_text(home, "Home").mount(),
      )
      ..style(
        @layout.flex_column().with_size(
          @layout.percent(1.0),
          @layout.percent(1.0),
        ),
      )
      .mount()
    },
    host_gen=1,
    width=390.0,
    height=600.0,
    scale=2.0,
  ).unwrap()
  let host = @ui.VirtualMobileHost::new(host_gen=1)
  assert_true(host.tick(app))

  assert_true(outer_nav.push("page-0", build_reused_page))
  assert_true(host.tick(app))
  assert_true(shared_canvas.is_mounted())
  assert_true(shared_nav.is_mounted())
  assert_true(shared_sheet.is_mounted())

  for round = 1; round <= 200; round = round + 1 {
    // Pop previous page into departing_overlays, then immediately push a new page reusing all 3 controllers
    // in the same transaction BEFORE host.tick disposes departing_overlays.
    assert_true(outer_nav.pop())
    assert_true(outer_nav.push("page-\{round}", build_reused_page))
    let expected_canvas = latest_canvas_h.val
    let expected_nav = latest_nav_h.val
    let expected_sheet = latest_sheet_h.val
    assert_true(host.tick(app))
    assert_true(shared_canvas.is_mounted())
    assert_eq(shared_canvas.view_handle(), expected_canvas)
    assert_true(shared_nav.is_mounted())
    assert_eq(shared_nav.view_handle(), expected_nav)
    assert_true(shared_sheet.is_mounted())
    assert_eq(shared_sheet.view_handle(), expected_sheet)
  }

  // Final pop without replacement must unbind all 3 controllers cleanly.
  assert_true(outer_nav.pop())
  assert_true(host.tick(app))
  assert_false(shared_canvas.is_mounted())
  assert_false(shared_nav.is_mounted())
  assert_false(shared_sheet.is_mounted())

  assert_true(app.dispose(host.text_pool()))
  host.destroy()
  assert_false(outer_nav.is_mounted())
  assert_true(app.is_clean())
  assert_true(app.is_strictly_clean())
  assert_true(host.text_pool().is_clean())
}
