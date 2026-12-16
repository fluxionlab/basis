///|
test "list_editor_golden_root (1,000 rows): pinyin composing across Reorder, Grow Row 0, off-screen pin & return, departing reject+reconnect" {
  let app = @ui.UiApp::mount(
    @ui_demos.list_editor_golden_root,
    host_gen=1,
    width=390.0,
    height=700.0,
    scale=2.0,
  ).unwrap()
  let host1 = @ui.VirtualMobileHost::new(host_gen=1, pool_start_id=1)
  assert_true(host1.tick(app))

  let vl_view = host1.find_by_a11y_label("Main Virtual List").unwrap()
  assert_true(app.virtual_list_stats(@ui.ViewHandle::invalid()) is None)
  // Verify constant view/scope/layout-node upper bounds for 1,000-row mixed cards!
  assert_true(vl_view.children.length() <= 14)
  assert_true(host1.active_view_count() < 160)
  assert_true(app.layout_diagnostics().active_nodes < 200)
  assert_true(app.runtime_diagnostics().active_scopes < 250)

  // Verify OTP row (Input 2) and multiline row (Input 3) exist and have proper wire metadata.
  let inp1 = host1.find_by_a11y_label("Input 1").unwrap()
  let inp2 = host1.find_by_a11y_label("Input 2").unwrap()
  let inp3 = host1.find_by_a11y_label("Input 3").unwrap()
  assert_eq(inp2.text_input_autofill, @ui_wire.AutofillKind::OneTimeCode)
  assert_eq(inp3.kind, @ui_wire.ViewKind::MultilineTextField)
  let inp1_id = inp1.view_id

  // Step A: Begin Chinese pinyin composition on Input 1 ("你好ni'hao", marked=[2,8]).
  let comp_ev = host1.encode_text_input_snapshot(
    inp1_id,
    text="你好ni'hao",
    sel_start=8,
    sel_end=8,
    marked_start=2,
    marked_end=8,
    focused=true,
  )
  assert_true(app.enqueue_event_bytes(comp_ev))
  assert_true(host1.tick(app))
  assert_eq(host1.view(inp1_id).unwrap().text_input_marked_start, 2)
  assert_eq(host1.view(inp1_id).unwrap().text_input_marked_end, 8)

  // Step B: Trigger Reorder Top while composing -> Input 1 keeps same view_id, focus, and marked range!
  let btn_swap = host1.find_by_a11y_label("Btn Reorder Top").unwrap()
  assert_true(app.enqueue_event_bytes(host1.encode_press(btn_swap.view_id)))
  assert_true(host1.tick(app))
  let inp1_after_swap = host1.find_by_a11y_label("Input 1").unwrap()
  assert_eq(inp1_after_swap.view_id, inp1_id)
  assert_eq(inp1_after_swap.text_input_text, "你好ni'hao")
  assert_eq(inp1_after_swap.text_input_marked_start, 2)
  assert_eq(inp1_after_swap.text_input_marked_end, 8)
  assert_true(inp1_after_swap.text_input_focused)
  let card1_wrap_id = host1.find_by_a11y_label("Row Card 1").unwrap().parent_id
  let card2_wrap_id = host1.find_by_a11y_label("Row Card 2").unwrap().parent_id
  let wrap1_y_before_grow = host1.view(card1_wrap_id).unwrap().rect.y()
  let wrap2_h_before_grow = host1.view(card2_wrap_id).unwrap().rect.height()
  let body2_before = host1.find_by_a11y_label("Row Body 2").unwrap().rect
  let content_h_before_grow = host1
    .view(vl_view.view_id)
    .unwrap()
    .scroll_props
    .unwrap()
    .content_height()

  // Step C (DEF-03): Grow Row 0 (now key 2, ABOVE focused key 1!) -> Row Body 2 wraps within card,
  // wrapper 2 height strictly grows, wrapper 1 y & content_height strictly increase, composing untouched!
  let btn_grow = host1.find_by_a11y_label("Btn Grow Row 0").unwrap()
  assert_true(app.enqueue_event_bytes(host1.encode_press(btn_grow.view_id)))
  assert_true(host1.tick(app))
  let card2_after = host1.find_by_a11y_label("Row Card 2").unwrap().rect
  let body2_after = host1.find_by_a11y_label("Row Body 2").unwrap().rect
  let wrap2_h_after_grow = host1.view(card2_wrap_id).unwrap().rect.height()
  let wrap1_y_after_grow = host1.view(card1_wrap_id).unwrap().rect.y()
  let content_h_after_grow = host1
    .view(vl_view.view_id)
    .unwrap()
    .scroll_props
    .unwrap()
    .content_height()
  assert_true(body2_after.width() <= card2_after.width())
  assert_true(body2_after.height() > body2_before.height())
  assert_true(wrap2_h_after_grow > wrap2_h_before_grow)
  assert_true(wrap1_y_after_grow > wrap1_y_before_grow)
  assert_true(content_h_after_grow > content_h_before_grow)
  assert_eq(host1.view(inp1_id).unwrap().text_input_marked_start, 2)
  assert_eq(host1.view(inp1_id).unwrap().text_input_marked_end, 8)

  // Step D: Trigger external write while composing -> stashed, NOT clobbering pinyin!
  let btn_ext = host1.find_by_a11y_label("Btn External Write").unwrap()
  assert_true(app.enqueue_event_bytes(host1.encode_press(btn_ext.view_id)))
  assert_true(host1.tick(app))
  assert_eq(host1.view(inp1_id).unwrap().text_input_text, "你好ni'hao")
  assert_eq(host1.view(inp1_id).unwrap().text_input_marked_start, 2)

  // Step E: Scroll far off-screen (y = 4000.0) -> Input 1 MUST stay pinned with same view_id & marked range!
  assert_true(
    app.enqueue_event_bytes(host1.encode_scroll(vl_view.view_id, 0.0, 4000.0)),
  )
  assert_true(host1.tick(app))
  let inp1_offscreen = host1.view(inp1_id).unwrap()
  assert_eq(inp1_offscreen.text_input_text, "你好ni'hao")
  assert_eq(inp1_offscreen.text_input_marked_start, 2)
  assert_eq(inp1_offscreen.text_input_marked_end, 8)
  assert_true(inp1_offscreen.text_input_focused)
  assert_true(host1.active_view_count() < 180)

  // Step F: Scroll back to top (y = 0.0) & commit Chinese text -> stale external write discarded!
  assert_true(
    app.enqueue_event_bytes(host1.encode_scroll(vl_view.view_id, 0.0, 0.0)),
  )
  assert_true(host1.tick(app))
  assert_eq(host1.find_by_a11y_label("Input 1").unwrap().view_id, inp1_id)

  let commit_ev = host1.encode_text_input_snapshot(
    inp1_id,
    text="你好世界",
    sel_start=4,
    sel_end=4,
    marked_start=-1,
    marked_end=-1,
    focused=true,
  )
  assert_true(app.enqueue_event_bytes(commit_ev))
  assert_true(host1.tick(app))
  assert_eq(host1.view(inp1_id).unwrap().text_input_text, "你好世界")
  assert_eq(host1.view(inp1_id).unwrap().text_input_marked_start, -1)
  assert_true(app.stale_text_writes_ignored() >= 1)

  // Step G: Head-insert while scrolled down (y = 2000.0) -> anchor offset correction emitted!
  assert_true(
    app.enqueue_event_bytes(host1.encode_scroll(vl_view.view_id, 0.0, 2000.0)),
  )
  assert_true(host1.tick(app))
  let resets_before = host1.view(vl_view.view_id).unwrap().scroll_offset_resets
  let btn_head = host1.find_by_a11y_label("Btn Head Insert").unwrap()
  assert_true(app.enqueue_event_bytes(host1.encode_press(btn_head.view_id)))
  assert_true(host1.tick(app))
  let vl_after_head = host1.view(vl_view.view_id).unwrap()
  assert_true(vl_after_head.scroll_offset_y > 2000.0)
  assert_true(vl_after_head.scroll_offset_resets > resets_before)

  // Step H: Blur Input 1, scroll to create departing rows, REJECT frame, then RECONNECT (Pre-pass 0)!
  assert_true(
    app.enqueue_event_bytes(host1.encode_text_input_focus(inp1_id, focused=false)),
  )
  assert_true(
    app.enqueue_event_bytes(host1.encode_scroll(vl_view.view_id, 0.0, 8000.0)),
  )
  host1.reject_next_frame()
  assert_false(host1.tick(app))
  assert_eq(app.stats().rejected_frames, 1)

  // Reconnect while departing rows exist -> Pre-pass 0 disposes departing and drains old pool!
  assert_true(app.reconnect(2, 390.0, 700.0, 2.0, host1.text_pool()))
  host1.destroy()
  assert_true(host1.text_pool().is_clean())

  let host2 = @ui.VirtualMobileHost::new(host_gen=2, pool_start_id=5000)
  assert_true(host2.tick(app))
  assert_true(host2.active_view_count() < 180)

  // Direct teardown without subsequent flush -> 100% clean!
  assert_true(app.dispose(host2.text_pool()))
  host2.destroy()
  assert_true(app.is_clean())
  assert_true(host2.text_pool().is_clean())
}

///|
test "list_editor_scale_50k_root: 50,000 variable-height mixed rows obey constant view/scope/layout bounds" {
  let app = @ui.UiApp::mount(
    @ui_demos.list_editor_scale_50k_root,
    host_gen=1,
    width=390.0,
    height=700.0,
    scale=2.0,
  ).unwrap()
  let host = @ui.VirtualMobileHost::new(host_gen=1, pool_start_id=1)
  assert_true(host.tick(app))

  let vl = host.find_by_a11y_label("Main Virtual List").unwrap()
  let sp0 = vl.scroll_props.unwrap()
  assert_true(sp0.content_height() > 5_000_000.0)
  assert_true(vl.children.length() <= 14)
  assert_true(host.active_view_count() < 160)
  assert_true(app.layout_diagnostics().active_nodes < 200)
  let top_views_0 = host.active_view_count()
  let top_nodes_0 = app.layout_diagnostics().active_nodes
  let top_scopes_0 = app.runtime_diagnostics().active_scopes
  assert_true(top_scopes_0 < 350)

  // Jump across 50,000 rows (middle, near bottom, quarter, 4/5, and back to top).
  for target_y in [2_800_000.0, 5_000_000.0, 1_400_000.0, 4_000_000.0, 0.0] {
    assert_true(
      app.enqueue_event_bytes(host.encode_scroll(vl.view_id, 0.0, target_y)),
    )
    assert_true(host.tick(app))
    let cur_vl = host.view(vl.view_id).unwrap()
    assert_true(cur_vl.children.length() <= 14)
    assert_true(host.active_view_count() < 160)
    assert_true(app.layout_diagnostics().active_nodes < 200)
    assert_true(app.runtime_diagnostics().active_scopes < 400)
  }
  // Returning to y = 0.0 after 4 full-range jumps MUST match baseline counts exactly (zero scope/node/view drift)!
  assert_eq(host.active_view_count(), top_views_0)
  assert_eq(app.layout_diagnostics().active_nodes, top_nodes_0)
  assert_eq(app.runtime_diagnostics().active_scopes, top_scopes_0)

  // Head-insert and Reorder on 50,000-row list.
  let btn_swap = host.find_by_a11y_label("Btn Reorder Top").unwrap()
  assert_true(app.enqueue_event_bytes(host.encode_press(btn_swap.view_id)))
  assert_true(host.tick(app))
  assert_true(host.active_view_count() < 160)

  let btn_head = host.find_by_a11y_label("Btn Head Insert").unwrap()
  assert_true(app.enqueue_event_bytes(host.encode_press(btn_head.view_id)))
  assert_true(host.tick(app))
  assert_true(host.active_view_count() < 160)

  assert_true(app.dispose(host.text_pool()))
  host.destroy()
  assert_true(app.is_clean())
  assert_true(host.text_pool().is_clean())
}

///|
test "DEF-01 regression: same-host reject FLAG_FULL_SYNC preserves non-zero scroll offset and TextInput version fence" {
  let app = @ui.UiApp::mount(
    @ui_demos.list_editor_golden_root,
    host_gen=1,
    width=390.0,
    height=700.0,
    scale=2.0,
  ).unwrap()
  let host = @ui.VirtualMobileHost::new(host_gen=1, pool_start_id=1)
  assert_true(host.tick(app))

  let vl_id = host.find_by_a11y_label("Main Virtual List").unwrap().view_id
  let inp1_id = host.find_by_a11y_label("Input 1").unwrap().view_id

  // Advance Input 1 to native_version = 2 while composing pinyin, then scroll to y = 2000.0.
  assert_true(
    app.enqueue_event_bytes(
      host.encode_text_input_snapshot(
        inp1_id,
        text="你好",
        sel_start=2,
        sel_end=2,
        focused=true,
      ),
    ),
  )
  assert_true(host.tick(app))
  assert_true(
    app.enqueue_event_bytes(
      host.encode_text_input_snapshot(
        inp1_id,
        text="你好ni'hao",
        sel_start=8,
        sel_end=8,
        marked_start=2,
        marked_end=8,
        focused=true,
      ),
    ),
  )
  assert_true(host.tick(app))
  assert_eq(host.view(inp1_id).unwrap().text_input_version, 2)

  assert_true(app.enqueue_event_bytes(host.encode_scroll(vl_id, 0.0, 2000.0)))
  assert_true(host.tick(app))
  assert_eq(host.view(vl_id).unwrap().scroll_offset_y, 2000.0)

  // Trigger a topology mutation (Head Insert) and REJECT the frame on the SAME host!
  let btn_head = host.find_by_a11y_label("Btn Head Insert").unwrap()
  assert_true(app.enqueue_event_bytes(host.encode_press(btn_head.view_id)))
  host.reject_next_frame()
  assert_false(host.tick(app))

  // Retry on the SAME host (FLAG_FULL_SYNC):
  // 1) Non-zero scroll offset MUST be restored (>= 2000.0 due to head-insert anchor correction, NEVER 0.0!).
  // 2) Host TextField local version MUST sync to basis_version = 2 so the next commit (v = 3) is accepted!
  assert_true(host.tick(app))
  let vl_after = host.view(vl_id).unwrap()
  assert_true(vl_after.scroll_offset_y >= 2000.0)
  let inp1_after = host.view(inp1_id).unwrap()
  assert_eq(inp1_after.text_input_version, 2)
  assert_eq(inp1_after.text_input_text, "你好ni'hao")
  assert_eq(inp1_after.text_input_marked_start, 2)
  assert_eq(inp1_after.text_input_marked_end, 8)

  // Subsequent pinyin commit on the SAME host increments version 2 -> 3 and MUST fire on_change!
  assert_true(
    app.enqueue_event_bytes(
      host.encode_text_input_snapshot(
        inp1_id,
        text="你好世界",
        sel_start=4,
        sel_end=4,
        marked_start=-1,
        marked_end=-1,
        focused=true,
      ),
    ),
  )
  assert_true(host.tick(app))
  let hdr_txt = host
    .find_by_a11y_label("List Header Title")
    .unwrap()
    .shaped_text
    .unwrap()
    .text()
  assert_true(hdr_txt.contains("你好世界"))

  // Also test plain scroll_view non-zero offset preservation across same-host reject FLAG_FULL_SYNC.
  let plain_sh : Ref[@ui.ViewHandle] = Ref(@ui.ViewHandle::invalid())
  let plain_accent : Ref[@delta.Atom[Bool]?] = Ref(None)
  let app_plain = @ui.UiApp::mount(
    ctx => {
      let a = ctx.atom(false)
      plain_accent.val = Some(a)
      let h = @ui.scroll_view(ctx)
        ..style(@layout.flex_column().with_size(@layout.px(320.0), @layout.px(300.0)))
        ..bind_background(() => {
          if a.get() {
            @ui.Color::rgb(240, 240, 240)
          } else {
            @ui.Color::white()
          }
        })
        ..children(sc => {
          @ui.box(sc)
          ..style(
            @layout.flex_column()
            .with_height(@layout.px(3000.0))
            .with_flex_shrink(0.0),
          )
          .mount()
        })
        .handle()
      plain_sh.val = h
    },
    width=320.0,
    height=300.0,
    scale=2.0,
  ).unwrap()
  let host_p = @ui.VirtualMobileHost::new(host_gen=1)
  assert_true(host_p.tick(app_plain))
  assert_true(
    app_plain.enqueue_event_bytes(
      host_p.encode_scroll(plain_sh.val.view_id(), 0.0, 1234.0),
    ),
  )
  assert_true(host_p.tick(app_plain))
  plain_accent.val.unwrap().set(true)
  host_p.reject_next_frame()
  assert_false(host_p.tick(app_plain))
  assert_true(host_p.tick(app_plain))
  assert_eq(host_p.view(plain_sh.val.view_id()).unwrap().scroll_offset_y, 1234.0)

  assert_true(app_plain.dispose(host_p.text_pool()))
  host_p.destroy()
  assert_true(app_plain.is_clean())
  assert_true(host_p.text_pool().is_clean())

  assert_true(app.dispose(host.text_pool()))
  host.destroy()
  assert_true(app.is_clean())
  assert_true(host.text_pool().is_clean())
}

///|
test "DEF-03 regression: expanded rows in 1,000-row and 50,000-row demos wrap within card width and grow height" {
  for root_fn in [@ui_demos.list_editor_golden_root, @ui_demos.list_editor_scale_50k_root] {
    let app = @ui.UiApp::mount(
      root_fn,
      host_gen=1,
      width=390.0,
      height=700.0,
      scale=2.0,
    ).unwrap()
    let host = @ui.VirtualMobileHost::new(host_gen=1)
    assert_true(host.tick(app))

    // Row 4 is initially expanded=true; Row 1 is initially expanded=false.
    let card1 = host.find_by_a11y_label("Row Card 1").unwrap()
    let body1 = host.find_by_a11y_label("Row Body 1").unwrap()
    let card4 = host.find_by_a11y_label("Row Card 4").unwrap()
    let body4 = host.find_by_a11y_label("Row Body 4").unwrap()
    let wrap1 = host.view(card1.parent_id).unwrap()
    let wrap4 = host.view(card4.parent_id).unwrap()
    assert_true(body1.rect.width() <= card1.rect.width())
    assert_true(body4.rect.width() <= card4.rect.width())
    assert_true(body4.rect.height() > body1.rect.height())
    assert_true(wrap4.rect.height() > wrap1.rect.height())

    assert_true(app.dispose(host.text_pool()))
    host.destroy()
    assert_true(app.is_clean())
    assert_true(host.text_pool().is_clean())
  }
}

///|
test "adversarial: dual-host consecutive reject resync while composing, reconnect, host2 initial reject, then commit" {
  let app = @ui.UiApp::mount(
    @ui_demos.list_editor_golden_root,
    host_gen=1,
    width=390.0,
    height=600.0,
    scale=2.0,
  ).unwrap()
  let host1 = @ui.VirtualMobileHost::new(host_gen=1, pool_start_id=1)
  assert_true(host1.tick(app))

  let vl_id = host1.find_by_a11y_label("Main Virtual List").unwrap().view_id
  let inp1_id = host1.find_by_a11y_label("Input 1").unwrap().view_id
  let btn_head_id = host1
    .find_by_a11y_label("Btn Head Insert")
    .unwrap()
    .view_id

  // Compose on host1 (v=1 -> v=2) and scroll to y = 1200.0
  assert_true(
    app.enqueue_event_bytes(
      host1.encode_text_input_snapshot(
        inp1_id,
        text="拼",
        sel_start=1,
        sel_end=1,
        focused=true,
      ),
    ),
  )
  assert_true(host1.tick(app))
  assert_true(
    app.enqueue_event_bytes(
      host1.encode_text_input_snapshot(
        inp1_id,
        text="拼yin",
        sel_start=4,
        sel_end=4,
        marked_start=1,
        marked_end=4,
        focused=true,
      ),
    ),
  )
  assert_true(host1.tick(app))
  assert_true(app.enqueue_event_bytes(host1.encode_scroll(vl_id, 0.0, 1200.0)))
  assert_true(host1.tick(app))

  // Reject on host1, retry on host1
  host1.reject_next_frame()
  assert_true(app.enqueue_event_bytes(host1.encode_press(btn_head_id)))
  assert_false(host1.tick(app))
  assert_true(host1.tick(app))
  let h1_inp = host1.view(inp1_id).unwrap()
  assert_eq(h1_inp.text_input_version, 2)
  assert_eq(h1_inp.text_input_marked_start, 1)
  assert_eq(h1_inp.text_input_marked_end, 4)
  assert_true(host1.view(vl_id).unwrap().scroll_offset_y > 1200.0)

  // Reconnect to host2 while composing, then REJECT host2's VERY FIRST frame!
  host1.destroy()
  assert_true(
    app.reconnect(2, 430.0, 640.0, 3.0, host1.text_pool(), dark_mode=true),
  )
  assert_true(host1.text_pool().is_clean())

  let host2 = @ui.VirtualMobileHost::new(host_gen=2, pool_start_id=2000)
  host2.reject_next_frame()
  assert_false(host2.tick(app))
  assert_eq(host2.active_view_count(), 0)
  assert_true(host2.text_pool().violation_count() == 0)

  // Retry host2 -> succeeds cleanly, version=0, composing preserved, offset_y > 1200.0
  assert_true(host2.tick(app))
  let h2_inp = host2.view(inp1_id).unwrap()
  assert_eq(h2_inp.text_input_version, 0)
  assert_eq(h2_inp.text_input_text, "拼yin")
  assert_eq(h2_inp.text_input_marked_start, 1)
  assert_eq(h2_inp.text_input_marked_end, 4)
  assert_true(h2_inp.text_input_focused)
  assert_true(host2.view(vl_id).unwrap().scroll_offset_y > 1200.0)

  // Commit pinyin on host2 (v=0 -> v=1) -> accepted and updates header!
  assert_true(
    app.enqueue_event_bytes(
      host2.encode_text_input_snapshot(
        inp1_id,
        text="拼音",
        sel_start=2,
        sel_end=2,
        marked_start=-1,
        marked_end=-1,
        focused=true,
      ),
    ),
  )
  assert_true(host2.tick(app))
  assert_eq(host2.view(inp1_id).unwrap().text_input_version, 1)
  assert_true(
    host2
    .find_by_a11y_label("List Header Title")
    .unwrap()
    .shaped_text
    .unwrap()
    .text()
    .contains("拼音"),
  )

  host2.destroy()
  assert_true(app.dispose(host2.text_pool()))
  assert_true(app.is_clean())
  assert_true(host2.text_pool().is_clean())
}

///|
test "Q-02 18-step list_editor golden trajectory invariants and canonical JSON match" {
  let traj = @ui_demos.run_list_editor_golden_trajectory()
  assert_eq(traj.steps.length(), 18)
  assert_true(traj.final_app_clean)
  assert_true(traj.final_old_pool_clean)
  assert_true(traj.final_new_pool_clean)

  // Step 1: initial_mount bounded active views, OTP & multiline present
  let s1 = traj.steps[0]
  assert_eq(s1.step_name, "initial_mount")
  assert_true(s1.accepted)
  assert_true(s1.active_views > 20 && s1.active_views < 160)
  assert_eq(s1.pool_violations, 0)

  // Step 2: idle_frame zero work
  let s2 = traj.steps[1]
  assert_eq(s2.step_name, "idle_frame")
  assert_eq(s2.layout_solves_delta, 0)
  assert_eq(s2.text_measures_delta, 0)
  assert_eq(s2.frame_ops, 0)

  // Step 3..9: Input 1 keeps exact same view_id and marked=[2, 8] across reorder, row-0 grow,
  // external write, off-screen scroll (y=4000), head insert (y>4000), and scroll back (y=0).
  let inp1_initial_id = {
    let mut found = 0
    for v in s1.views {
      if v.box_style.a11y_label() == "Input 1" {
        found = v.view_id
      }
    }
    found
  }
  assert_true(inp1_initial_id > 0)
  for idx in [2, 3, 4, 5, 6, 7, 8] {
    let mut matched = false
    for v in traj.steps[idx].views {
      if v.box_style.a11y_label() == "Input 1" {
        let ti = v.text_input.unwrap()
        assert_eq(v.view_id, inp1_initial_id)
        assert_eq(ti.text, "你好ni'hao")
        assert_eq(ti.sel_start, 8)
        assert_eq(ti.sel_end, 8)
        assert_eq(ti.marked_start, 2)
        assert_eq(ti.marked_end, 8)
        assert_true(ti.focused)
        assert_eq(ti.version, 1)
        matched = true
      }
    }
    assert_true(matched)
  }

  // Step 5: Row 0 above composing grows content_height strictly.
  let vl_ch_s4 = {
    let mut h = 0L
    for v in traj.steps[3].views {
      if v.box_style.a11y_label() == "Main Virtual List" {
        h = v.scroll.unwrap().content_height_centipt
      }
    }
    h
  }
  let vl_ch_s5 = {
    let mut h = 0L
    for v in traj.steps[4].views {
      if v.box_style.a11y_label() == "Main Virtual List" {
        h = v.scroll.unwrap().content_height_centipt
      }
    }
    h
  }
  assert_true(vl_ch_s5 > vl_ch_s4)

  // Step 8: Head insert compensates scroll_offset_y strictly above 4000.0.
  let vl_oy_s8 = {
    let mut oy = 0L
    for v in traj.steps[7].views {
      if v.box_style.a11y_label() == "Main Virtual List" {
        oy = v.scroll.unwrap().offset_y_centipt
      }
    }
    oy
  }
  assert_true(vl_oy_s8 > 400000L)

  // Step 10: pinyin_commit_discard_stale preserves committed text and rejects stale external write
  let s10 = traj.steps[9]
  assert_eq(s10.step_name, "pinyin_commit_discard_stale")
  assert_true(s10.accepted)
  let mut found_committed = false
  for v in s10.views {
    if v.box_style.a11y_label() == "Input 1" {
      let ti = v.text_input.unwrap()
      assert_eq(v.view_id, inp1_initial_id)
      assert_eq(ti.text, "你好世界")
      assert_eq(ti.marked_start, -1)
      assert_eq(ti.marked_end, -1)
      assert_eq(ti.version, 2)
      found_committed = true
    }
  }
  assert_true(found_committed)

  // Step 13 & 14: reject_head_insert & resync_after_reject preserves scroll_offset_y > 1500
  assert_false(traj.steps[12].accepted)
  assert_true(traj.steps[13].accepted)
  let vl_oy_s14 = {
    let mut oy = 0L
    for v in traj.steps[13].views {
      if v.box_style.a11y_label() == "Main Virtual List" {
        oy = v.scroll.unwrap().offset_y_centipt
      }
    }
    oy
  }
  assert_true(vl_oy_s14 > 150000L)

  // Step 16 & 17: reconnect_host2 (v=0) -> post_reconnect_input_v1 (v=1)
  assert_eq(traj.steps[15].host_gen, 2)
  assert_eq(traj.steps[16].host_gen, 2)
  let mut found_reconnect_v0 = false
  for v in traj.steps[15].views {
    if v.box_style.a11y_label() == "Input 2" {
      let ti = v.text_input.unwrap()
      assert_eq(ti.text, "4829109")
      assert_eq(ti.version, 0)
      assert_eq(ti.autofill, @ui_wire.AutofillKind::OneTimeCode)
      found_reconnect_v0 = true
    }
  }
  assert_true(found_reconnect_v0)
  let mut found_post_reconnect = false
  for v in traj.steps[16].views {
    if v.box_style.a11y_label() == "Input 2" {
      let ti = v.text_input.unwrap()
      assert_eq(ti.text, "998877")
      assert_eq(ti.version, 1)
      assert_eq(ti.autofill, @ui_wire.AutofillKind::OneTimeCode)
      found_post_reconnect = true
    }
  }
  assert_true(found_post_reconnect)

  // Step 18: dispose_clean zero views, zero pool entries, zero violations
  let s18 = traj.steps[17]
  assert_eq(s18.step_name, "dispose_clean")
  assert_true(s18.accepted)
  assert_eq(s18.active_views, 0)
  assert_eq(s18.active_text_pool_entries, 0)
  assert_eq(s18.pool_violations, 0)

  let json = traj.to_canonical_json()
  assert_eq(json, @ui_demos.list_editor_golden_expected_json())
}

///|
test "DEF-04 regression 1: departing row gaining focus or IME composition during rejected frame revives into mounted without losing state" {
  let app = @ui.UiApp::mount(
    @ui_demos.list_editor_golden_root,
    host_gen=1,
    width=390.0,
    height=600.0,
    scale=2.0,
  ).unwrap()
  let host = @ui.VirtualMobileHost::new(host_gen=1, pool_start_id=1)
  assert_true(host.tick(app))

  let vl_id = host.find_by_a11y_label("Main Virtual List").unwrap().view_id
  let inp1_id = host.find_by_a11y_label("Input 1").unwrap().view_id
  let inp2_id = host.find_by_a11y_label("Input 2").unwrap().view_id

  // Scroll far down & reject -> Row 1 (Input 1) and Row 2 (Input 2) enter departing while still live on host.
  assert_true(app.enqueue_event_bytes(host.encode_scroll(vl_id, 0.0, 4000.0)))
  host.reject_next_frame()
  assert_false(host.tick(app))

  // Before retry frame, user starts Chinese pinyin composition on Input 1 (still live on host!).
  assert_true(
    app.enqueue_event_bytes(
      host.encode_text_input_snapshot(
        inp1_id,
        text="你好pin",
        sel_start=5,
        sel_end=5,
        marked_start=2,
        marked_end=5,
        focused=true,
      ),
    ),
  )
  // Retry frame is accepted -> Input 1 MUST revive from departing into mounted, NOT be destroyed!
  assert_true(host.tick(app))
  let revived1 = match host.view(inp1_id) {
    Some(v) => v
    None =>
      fail("DEF-04: departing row Input 1 was destroyed despite active focus/composing!")
  }
  assert_eq(revived1.text_input_text, "你好pin")
  assert_eq(revived1.text_input_sel_start, 5)
  assert_eq(revived1.text_input_sel_end, 5)
  assert_eq(revived1.text_input_marked_start, 2)
  assert_eq(revived1.text_input_marked_end, 5)
  assert_true(revived1.text_input_focused)
  assert_eq(revived1.text_input_version, 1)

  // Now commit & blur Input 1, scroll back to top so Row 2 is mounted again, then test pure TextInputFocus revival!
  assert_true(
    app.enqueue_event_bytes(
      host.encode_text_input_snapshot(
        inp1_id,
        text="你好拼",
        sel_start=3,
        sel_end=3,
        marked_start=-1,
        marked_end=-1,
        focused=false,
      ),
    ),
  )
  assert_true(app.enqueue_event_bytes(host.encode_scroll(vl_id, 0.0, 0.0)))
  assert_true(host.tick(app))
  let inp2_cur_id = host.find_by_a11y_label("Input 2").unwrap().view_id
  assert_true(inp2_cur_id != inp2_id)

  // Scroll away & reject -> Row 2 enters departing; then pure TextInputFocus(true) arrives before retry!
  assert_true(app.enqueue_event_bytes(host.encode_scroll(vl_id, 0.0, 4000.0)))
  host.reject_next_frame()
  assert_false(host.tick(app))
  assert_true(
    app.enqueue_event_bytes(
      host.encode_text_input_focus(inp2_cur_id, focused=true),
    ),
  )
  assert_true(host.tick(app))
  let revived2 = match host.view(inp2_cur_id) {
    Some(v) => v
    None =>
      fail("DEF-04: departing row Input 2 was destroyed despite TextInputFocus(true)!")
  }
  assert_true(revived2.text_input_focused)

  // Blur Input 2 while off-screen -> cleanly detaches and disposes; overall teardown 100% clean.
  assert_true(
    app.enqueue_event_bytes(
      host.encode_text_input_focus(inp2_cur_id, focused=false),
    ),
  )
  assert_true(host.tick(app))
  assert_true(host.view(inp2_cur_id) is None)

  host.destroy()
  assert_true(app.dispose(host.text_pool()))
  assert_true(app.is_clean())
  assert_true(host.text_pool().is_clean())
}
