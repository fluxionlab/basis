///|
test "scroll_view arbitrary nesting, bounds.origin preservation, scroll_to, and cleanup" {
  let scroll_handle_ref : Ref[@ui.ViewHandle] = Ref(@ui.ViewHandle::invalid())
  let box_handle_ref : Ref[@ui.ViewHandle] = Ref(@ui.ViewHandle::invalid())
  let accent_atom_ref : Ref[@delta.Atom[Bool]?] = Ref(None)
  let scroll_events : Array[@ui.ScrollEvent] = []

  let app = @ui.UiApp::mount(
    ctx => {
      let a = ctx.atom(false)
      accent_atom_ref.val = Some(a)
      @ui.column(ctx)
      ..style(
        @layout.flex_column()
        .with_size(@layout.percent(1.0), @layout.percent(1.0)),
      )
      ..children(root => {
        let bh = @ui.box(root)
          ..style(@layout.flex_column().with_height(@layout.px(60.0)))
          ..bind_background(() => {
            if a.get() {
              @ui.Color::rgb(219, 234, 254)
            } else {
              @ui.Color::white()
            }
          })
          ..a11y(label="Header Box")
          .handle()
        box_handle_ref.val = bh

        let sh = @ui.scroll_view(root)
          ..style(@layout.flex_column().with_flex_grow(1.0))
          ..a11y(label="Nested Scroll")
          ..on_scroll(ev => scroll_events.push(ev))
          ..children(sc => {
            for i = 0; i < 12; i = i + 1 {
              @ui.box(sc)
              ..style(
                @layout.flex_column()
                .with_height(@layout.px(100.0))
                .with_flex_shrink(0.0),
              )
              ..a11y(label="Scroll Item " + i.to_string())
              .mount()
            }
          })
          .handle()
        scroll_handle_ref.val = sh
      })
      .mount()
    },
    width=360.0,
    height=460.0,
    scale=2.0,
  ).unwrap()

  let host = @ui.VirtualMobileHost::new(host_gen=1)
  assert_true(host.tick(app))

  let sh = scroll_handle_ref.val
  let bh = box_handle_ref.val
  assert_true(sh.is_valid())
  // DEF-03: invalid and non-ScrollView handles must be rejected.
  assert_false(app.scroll_to(@ui.ViewHandle::invalid(), 0.0, 10.0))
  assert_false(app.scroll_to(bh, 0.0, 10.0))

  let sv = host.view(sh.view_id()).unwrap()
  assert_eq(sv.kind, @ui_wire.ViewKind::ScrollView)
  assert_eq(sv.rect.height(), 400.0)
  let sp0 = sv.scroll_props.unwrap()
  assert_true(sp0.content_height() >= 1200.0)
  assert_false(sp0.apply_offset_correction())
  assert_eq(sv.scroll_offset_resets, 0)

  // User scrolls natively to y = 125.0 -> callback fires, next tick is idle (0 ops, 0 layout solves).
  let sc_ev = host.encode_scroll(
    sh.view_id(),
    0.0,
    125.0,
    dragging=true,
    decelerating=false,
  )
  assert_true(app.enqueue_event_bytes(sc_ev))
  assert_true(host.tick(app))
  assert_eq(scroll_events.length(), 1)
  assert_eq(scroll_events[0].offset_y(), 125.0)
  assert_true(scroll_events[0].dragging())
  assert_eq(app.stats().last_frame_ops, 0)
  assert_eq(app.stats().last_frame_layout_solves, 0)

  // Pure visual-only change on sibling box: 0 layout solves and scroll offset NOT reset!
  accent_atom_ref.val.unwrap().set(true)
  assert_true(host.tick(app))
  assert_eq(app.stats().last_frame_layout_solves, 0)
  assert_eq(app.stats().last_frame_ops, 1)
  let sv2 = host.view(sh.view_id()).unwrap()
  assert_eq(sv2.scroll_offset_y, 125.0)
  assert_eq(sv2.scroll_offset_resets, 0)

  // Programmatic scroll_to emits SetScrollProps(apply_offset_correction=true).
  assert_true(app.scroll_to(sh, 0.0, 260.0))
  assert_true(host.tick(app))
  let sv3 = host.view(sh.view_id()).unwrap()
  assert_eq(sv3.scroll_offset_y, 260.0)
  assert_eq(sv3.scroll_offset_resets, 1)

  assert_eq(app.active_callback_slot_count(), 1)
  assert_true(app.dispose(host.text_pool()))
  host.destroy()
  assert_true(app.is_clean())
  assert_true(host.text_pool().is_clean())
}

///|
test "text_field & multiline_text_field: version fence, pinyin composing protection, echo suppression, OTP, reconnect, cleanup" {
  let tf_handle : Ref[@ui.ViewHandle] = Ref(@ui.ViewHandle::invalid())
  let ml_handle : Ref[@ui.ViewHandle] = Ref(@ui.ViewHandle::invalid())
  let show_inputs_ref : Ref[@delta.Atom[Bool]?] = Ref(None)
  let bound_text_ref : Ref[@delta.Atom[String]?] = Ref(None)
  let changes : Array[String] = []
  let focus_log : Array[Bool] = []

  let app = @ui.UiApp::mount(
    ctx => {
      let show_inputs = ctx.atom(true)
      let bound_text = ctx.atom("init")
      show_inputs_ref.val = Some(show_inputs)
      bound_text_ref.val = Some(bound_text)
      @ui.column(ctx)
      ..style(
        @layout.flex_column()
        .with_size(@layout.percent(1.0), @layout.percent(1.0)),
      )
      ..children(root => {
        root.mount_dynamic(() => show_inputs.get(), branch => {
          let h1 = @ui.text_field(branch)
            ..bind_value(() => bound_text.get())
            ..placeholder("OTP or Pinyin")
            ..autofill(@ui_wire.AutofillKind::OneTimeCode)
            ..a11y(label="Primary Input")
            ..on_change(s => {
              changes.push(s)
              bound_text.set(s)
            })
            ..on_focus(f => focus_log.push(f))
            .handle()
          tf_handle.val = h1

          let h2 = @ui.multiline_text_field(branch)
            ..value("Line 1")
            ..placeholder("Notes")
            ..a11y(label="Notes Input")
            .handle()
          ml_handle.val = h2
        })
      })
      .mount()
    },
    width=360.0,
    height=600.0,
    scale=2.0,
  ).unwrap()

  let host1 = @ui.VirtualMobileHost::new(host_gen=1, pool_start_id=1)
  assert_true(host1.tick(app))

  let h1 = tf_handle.val
  let h2 = ml_handle.val
  assert_true(h1.is_valid())
  assert_true(h2.is_valid())
  assert_eq(app.active_callback_slot_count(), 2)

  let v1 = host1.view(h1.view_id()).unwrap()
  assert_eq(v1.kind, @ui_wire.ViewKind::TextField)
  assert_eq(v1.text_input_text, "init")
  assert_eq(v1.text_input_autofill, @ui_wire.AutofillKind::OneTimeCode)
  assert_eq(v1.text_input_applied_writes, 1)

  let v2 = host1.view(h2.view_id()).unwrap()
  assert_eq(v2.kind, @ui_wire.ViewKind::MultilineTextField)
  assert_eq(v2.text_input_text, "Line 1")

  // Native user types "hello" (v=1); on_change sets bound_text="hello" -> zero echo!
  let ev_v1 = host1.encode_text_input_snapshot(
    h1.view_id(),
    text="hello",
    sel_start=5,
    sel_end=5,
    focused=true,
  )
  assert_true(app.enqueue_event_bytes(ev_v1))
  assert_true(host1.tick(app))
  assert_eq(app.stats().last_frame_ops, 0)
  assert_eq(changes, ["hello"])
  assert_eq(focus_log, [true])
  assert_eq(host1.view(h1.view_id()).unwrap().text_input_applied_writes, 1)

  // Chinese pinyin composing starts (v=2): "你好ni'hao" with marked=[2, 8].
  let ev_v2 = host1.encode_text_input_snapshot(
    h1.view_id(),
    text="你好ni'hao",
    sel_start=8,
    sel_end=8,
    marked_start=2,
    marked_end=8,
    focused=true,
  )
  assert_true(app.enqueue_event_bytes(ev_v2))
  assert_true(host1.tick(app))
  assert_eq(app.stats().last_frame_ops, 0)
  assert_true(app.text_input_state(h1).unwrap().is_composing())

  // While composing at v=2, external reactive write tries to overwrite -> MUST be stashed, zero disruption!
  bound_text_ref.val.unwrap().set("STALE_EXTERNAL")
  assert_true(host1.tick(app))
  assert_eq(app.stats().last_frame_ops, 0)
  assert_eq(host1.view(h1.view_id()).unwrap().text_input_text, "你好ni'hao")
  assert_eq(host1.view(h1.view_id()).unwrap().text_input_marked_start, 2)
  assert_eq(host1.view(h1.view_id()).unwrap().text_input_marked_end, 8)

  // User commits Chinese pinyin (v=3): "你好你好", marked=[-1,-1].
  // Stashed pending_write had basis_version=2 != 3 -> EXPIRED & DISCARDED!
  let ev_v3 = host1.encode_text_input_snapshot(
    h1.view_id(),
    text="你好你好",
    sel_start=4,
    sel_end=4,
    marked_start=-1,
    marked_end=-1,
    focused=true,
  )
  assert_true(app.enqueue_event_bytes(ev_v3))
  assert_true(host1.tick(app))
  assert_eq(app.stats().last_frame_ops, 0)
  assert_eq(app.text_input_state(h1).unwrap().text, "你好你好")
  assert_eq(app.text_input_state(h1).unwrap().version, 3)
  assert_true(app.stale_text_writes_ignored() >= 1)

  // Explicit stale write (basis_version=1 < 3) is rejected immediately.
  assert_false(app.set_text_input_value(h1, "OLD", basis_version=1))
  // Explicit matching write (basis_version=3 == 3) when not composing is applied cleanly.
  assert_true(app.set_text_input_value(h1, "123456", basis_version=3))
  assert_true(host1.tick(app))
  assert_eq(app.stats().last_frame_layout_solves, 0)
  assert_eq(host1.view(h1.view_id()).unwrap().text_input_text, "123456")
  assert_eq(host1.view(h1.view_id()).unwrap().text_input_applied_writes, 2)

  // Reconnect to host_gen=2: preserves "123456" & focus, resets native_version=0 -> new host edit v=1 succeeds!
  assert_true(app.reconnect(2, 360.0, 600.0, 2.0, host1.text_pool()))
  host1.destroy()
  assert_true(host1.text_pool().is_clean())

  let host2 = @ui.VirtualMobileHost::new(host_gen=2, pool_start_id=100)
  assert_true(host2.tick(app))
  let v1_h2 = host2.view(h1.view_id()).unwrap()
  assert_eq(v1_h2.text_input_text, "123456")
  assert_eq(v1_h2.text_input_focused, true)
  assert_eq(v1_h2.text_input_version, 0)
  assert_eq(app.text_input_state(h1).unwrap().version, 0)

  let ev_h2_v1 = host2.encode_text_input_snapshot(
    h1.view_id(),
    text="1234567",
    sel_start=7,
    sel_end=7,
    focused=true,
  )
  assert_true(app.enqueue_event_bytes(ev_h2_v1))
  assert_true(host2.tick(app))
  assert_eq(app.text_input_state(h1).unwrap().text, "1234567")
  assert_eq(app.text_input_state(h1).unwrap().version, 1)

  // Local unmount via mount_dynamic must clear all callback slots to 0.
  show_inputs_ref.val.unwrap().set(false)
  assert_true(host2.tick(app))
  assert_eq(app.active_callback_slot_count(), 0)

  assert_true(app.dispose(host2.text_pool()))
  host2.destroy()
  assert_true(app.is_clean())
  assert_true(host2.text_pool().is_clean())
}

///|
test "virtual_list: same-batch delete+insert & Reorder preserve OwnerScope, duplicate key refused and repaired, MaxWidthTree content_width" {
  let list_ref : Ref[@delta.RxList[(Int32, String, Double)]?] = Ref(None)
  let vl_handle : Ref[@ui.ViewHandle] = Ref(@ui.ViewHandle::invalid())
  let mount_counts : Map[Int32, Int32] = Map([])
  let row_input_handles : Map[Int32, @ui.ViewHandle] = Map([])

  let app = @ui.UiApp::mount(
    ctx => {
      let data = ctx.scope().with_scope(() => {
        @delta.rx_list(ctx.runtime(), [
          (10, "Alpha", 280.0),
          (20, "Beta", 300.0),
          (30, "Gamma", 320.0),
          (40, "Delta", 640.0),
        ])
      })
      list_ref.val = Some(data)
      let vh = @ui.virtual_list(
          ctx,
          data,
          key_of=p => p.0,
          estimate_size=(p, _) => (p.2, 80.0),
          overscan=1,
          render_row=(rctx, ictx) => {
            let k = ictx.key()
            mount_counts[k] = mount_counts.get(k).unwrap_or(0) + 1
            @ui.column(rctx)
            ..style(
              @layout.flex_column()
              .with_size(@layout.px(ictx.peek_item().2), @layout.px(80.0)),
            )
            ..children(c => {
              @ui.text(c, () => ictx.index().to_string() + ":" + ictx.item().1)
              ..a11y(label="T" + k.to_string())
              .mount()
              let ih = @ui.text_field(c)
                ..value(ictx.peek_item().1)
                ..a11y(label="I" + k.to_string())
                .handle()
              row_input_handles[k] = ih
            })
            .mount()
          },
        )
        ..fill_width(false)
        ..horizontal(true)
        ..style(@layout.flex_column().with_size(@layout.px(320.0), @layout.px(200.0)))
        .handle()
      vl_handle.val = vh
    },
    width=320.0,
    height=200.0,
    scale=2.0,
  ).unwrap()

  let host = @ui.VirtualMobileHost::new(host_gen=1)
  assert_true(host.tick(app))
  assert_eq(mount_counts.get(20), Some(1))
  let k20_input_id = row_input_handles.get(20).unwrap().view_id()
  // MaxWidthTree accurately reports wide row 40 (640.0) even if omitted or at edge.
  let st0 = app.virtual_list_stats(vl_handle.val).unwrap()
  assert_eq(st0.content_width, 640.0)
  assert_true(st0.max_width_queries >= 1)

  // Same-batch delete + insert of key 20 MUST preserve its OwnerScope & view_id!
  let data = list_ref.val.unwrap()
  data.runtime().batch(() => {
    ignore(data.splice(1, 1))
    ignore(data.splice(0, 0, inserted=[(20, "Beta-Moved", 300.0)]))
  })
  assert_true(host.tick(app))
  assert_eq(mount_counts.get(20), Some(1))
  assert_eq(row_input_handles.get(20).unwrap().view_id(), k20_input_id)
  let t20 = host.find_by_a11y_label("T20").unwrap()
  assert_eq(t20.shaped_text.unwrap().text(), "0:Beta-Moved")

  // Reorder preserves OwnerScope & updates index reactively.
  data.reorder([(0, 2), (2, 0)])
  assert_true(host.tick(app))
  assert_eq(mount_counts.get(20), Some(1))
  assert_eq(
    host.find_by_a11y_label("T20").unwrap().shaped_text.unwrap().text(),
    "2:Beta-Moved",
  )

  // Duplicate key batch is refused while preserving previous valid projection.
  ignore(data.splice(0, 0, inserted=[(20, "Duplicate", 300.0)]))
  assert_true(host.tick(app))
  let st_refused = app.virtual_list_stats(vl_handle.val).unwrap()
  assert_eq(st_refused.refused_batches, 1)
  assert_eq(st_refused.total_items, 4)
  assert_eq(mount_counts.get(20), Some(1))

  // Repairing duplicate restores normal updates.
  ignore(data.splice(0, 1))
  assert_true(host.tick(app))
  let st_repaired = app.virtual_list_stats(vl_handle.val).unwrap()
  assert_eq(st_repaired.total_items, 4)

  assert_true(app.dispose(host.text_pool()))
  host.destroy()
  assert_true(app.is_clean())
  assert_true(host.text_pool().is_clean())
}

///|
test "list_editor_golden_root (1,000 rows): pinyin composing across Reorder, Grow Row 0, off-screen pin & return, departing reject+reconnect" {
  let app = @ui.UiApp::mount(
    @ui.list_editor_golden_root,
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
    @ui.list_editor_scale_50k_root,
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
test "virtual_list: 1x/2x/3x pixel edge monotonicity and departing revive after rejected frame" {
  // 1x / 2x / 3x pixel-snapped edge monotonicity on fractional heights
  for scale in [1.0, 2.0, 3.0] {
    let vl_h : Ref[@ui.ViewHandle] = Ref(@ui.ViewHandle::invalid())
    let app = @ui.UiApp::mount(
      ctx => {
        let data = ctx.scope().with_scope(() => {
          @delta.rx_list(
            ctx.runtime(),
            Array::makei(40, i => (i + 1, 47.33 + (i % 3).to_double() * 6.33)),
          )
        })
        let vh = @ui.virtual_list(
            ctx,
            data,
            key_of=p => p.0,
            estimate_size=(p, _) => (300.0, p.1),
            overscan=1,
            render_row=(rctx, ictx) => {
              let h = ictx.peek_item().1
              @ui.box(rctx)
              ..style(@layout.flex_column().with_height(@layout.px(h)))
              ..a11y(label="Row " + ictx.key().to_string())
              .mount()
            },
          )
          ..style(
            @layout.flex_column().with_size(@layout.px(300.0), @layout.px(250.0)),
          )
          .handle()
        vl_h.val = vh
      },
      width=300.0,
      height=250.0,
      scale~,
    ).unwrap()
    let host = @ui.VirtualMobileHost::new(host_gen=1)
    assert_true(host.tick(app))
    // Scroll down into the middle so top gap uses cumulative snapped edge
    assert_true(
      app.enqueue_event_bytes(
        host.encode_scroll(vl_h.val.view_id(), 0.0, 620.0),
      ),
    )
    assert_true(host.tick(app))
    let sv = host.view(vl_h.val.view_id()).unwrap()
    assert_true(sv.children.length() >= 4)
    let mut prev_bottom = -1.0
    for cid in sv.children {
      let row_v = host.view(cid).unwrap()
      let top = row_v.rect.y()
      let h = row_v.rect.height()
      assert_true(h > 0.0)
      if prev_bottom >= 0.0 {
        // Monotonic non-overlapping adjacent rows
        assert_true(top >= prev_bottom - 0.5)
        assert_true((top - prev_bottom).abs() <= 1.0)
      }
      prev_bottom = top + h
    }
    assert_true(app.dispose(host.text_pool()))
    host.destroy()
    assert_true(app.is_clean())
    assert_true(host.text_pool().is_clean())
  }

  // Departing -> reject -> scroll back -> revive exact same OwnerScope & view_id!
  let vl_h2 : Ref[@ui.ViewHandle] = Ref(@ui.ViewHandle::invalid())
  let mounts : Map[Int32, Int32] = Map([])
  let app2 = @ui.UiApp::mount(
    ctx => {
      let data = ctx.scope().with_scope(() => {
        @delta.rx_list(ctx.runtime(), Array::makei(30, i => i + 1))
      })
      let vh = @ui.virtual_list(
          ctx,
          data,
          key_of=k => k,
          estimate_size=(_, _) => (300.0, 100.0),
          overscan=1,
          render_row=(rctx, ictx) => {
            let k = ictx.key()
            mounts[k] = mounts.get(k).unwrap_or(0) + 1
            @ui.box(rctx)
            ..style(@layout.flex_column().with_height(@layout.px(100.0)))
            ..a11y(label="ReviveRow " + k.to_string())
            .mount()
          },
        )
        ..style(
          @layout.flex_column().with_size(@layout.px(300.0), @layout.px(200.0)),
        )
        .handle()
      vl_h2.val = vh
    },
    width=300.0,
    height=200.0,
    scale=2.0,
  ).unwrap()
  let host2 = @ui.VirtualMobileHost::new(host_gen=1)
  assert_true(host2.tick(app2))
  let row1_id_before = host2.find_by_a11y_label("ReviveRow 1").unwrap().view_id
  assert_eq(mounts.get(1), Some(1))

  // Scroll far down & reject -> Row 1 enters departing but is NOT disposed!
  assert_true(
    app2.enqueue_event_bytes(
      host2.encode_scroll(vl_h2.val.view_id(), 0.0, 1500.0),
    ),
  )
  host2.reject_next_frame()
  assert_false(host2.tick(app2))
  assert_true(app2.virtual_list_stats(vl_h2.val).unwrap().departing_rows > 0)

  // Scroll back to 0.0 before retry -> Row 1 revives from departing with exact same scope & view_id!
  assert_true(
    app2.enqueue_event_bytes(
      host2.encode_scroll(vl_h2.val.view_id(), 0.0, 0.0),
    ),
  )
  assert_true(host2.tick(app2))
  assert_eq(
    host2.find_by_a11y_label("ReviveRow 1").unwrap().view_id,
    row1_id_before,
  )
  assert_eq(mounts.get(1), Some(1))
  assert_eq(app2.virtual_list_stats(vl_h2.val).unwrap().departing_rows, 0)

  assert_true(app2.dispose(host2.text_pool()))
  host2.destroy()
  assert_true(app2.is_clean())
  assert_true(host2.text_pool().is_clean())
}

///|
test "DEF-01 regression: same-host reject FLAG_FULL_SYNC preserves non-zero scroll offset and TextInput version fence" {
  let app = @ui.UiApp::mount(
    @ui.list_editor_golden_root,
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
test "DEF-02 regression: pre-first-flush RxList splice, unshift, reorder, and set are applied exactly once" {
  let list_ref : Ref[@delta.RxList[(Int32, String)]?] = Ref(None)
  let vl_h : Ref[@ui.ViewHandle] = Ref(@ui.ViewHandle::invalid())

  let app = @ui.UiApp::mount(
    ctx => {
      let data = ctx.scope().with_scope(() => {
        @delta.rx_list(ctx.runtime(), [(1, "One"), (2, "Two"), (3, "Three")])
      })
      list_ref.val = Some(data)
      let vh = @ui.virtual_list(
          ctx,
          data,
          key_of=p => p.0,
          estimate_size=(_, _) => (300.0, 60.0),
          overscan=1,
          render_row=(rctx, ictx) => {
            @ui.text(rctx, () => ictx.index().to_string() + ":" + ictx.item().1)
            ..a11y(label="PreRow " + ictx.key().to_string())
            .mount()
          },
        )
        ..style(
          @layout.flex_column().with_size(@layout.px(300.0), @layout.px(300.0)),
        )
        .handle()
      vl_h.val = vh
    },
    width=300.0,
    height=300.0,
    scale=2.0,
  ).unwrap()

  // Mutate RxList BEFORE the very first flush: splice(0,1), unshift(4), reorder(0<->1), set(2).
  // Expected final list: [(2, "Two"), (4, "Four"), (3, "Three-Updated")] (length = 3).
  let data = list_ref.val.unwrap()
  ignore(data.splice(0, 1))
  data.unshift((4, "Four"))
  data.reorder([(0, 1), (1, 0)])
  data.set(2, (3, "Three-Updated"))

  let host = @ui.VirtualMobileHost::new(host_gen=1)
  assert_true(host.tick(app))

  let st = app.virtual_list_stats(vl_h.val).unwrap()
  assert_eq(st.total_items, 3)
  assert_eq(st.refused_batches, 0)
  assert_true(host.find_by_a11y_label("PreRow 1") is None)
  assert_eq(
    host.find_by_a11y_label("PreRow 2").unwrap().shaped_text.unwrap().text(),
    "0:Two",
  )
  assert_eq(
    host.find_by_a11y_label("PreRow 4").unwrap().shaped_text.unwrap().text(),
    "1:Four",
  )
  assert_eq(
    host.find_by_a11y_label("PreRow 3").unwrap().shaped_text.unwrap().text(),
    "2:Three-Updated",
  )

  assert_true(app.dispose(host.text_pool()))
  host.destroy()
  assert_true(app.is_clean())
  assert_true(host.text_pool().is_clean())
}

///|
test "DEF-03 regression: expanded rows in 1,000-row and 50,000-row demos wrap within card width and grow height" {
  for root_fn in [@ui.list_editor_golden_root, @ui.list_editor_scale_50k_root] {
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
