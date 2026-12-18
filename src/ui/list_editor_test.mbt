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
        @layout.flex_column().with_size(
          @layout.percent(1.0),
          @layout.percent(1.0),
        ),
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
        @layout.flex_column().with_size(
          @layout.percent(1.0),
          @layout.percent(1.0),
        ),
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
      let data = ctx
        .scope()
        .with_scope(() => {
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
              @layout.flex_column().with_size(
                @layout.px(ictx.peek_item().2),
                @layout.px(80.0),
              ),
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
        ..style(
          @layout.flex_column().with_size(@layout.px(320.0), @layout.px(200.0)),
        )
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
  data
  .runtime()
  .batch(() => {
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
test "virtual_list: 1x/2x/3x pixel edge monotonicity and departing revive after rejected frame" {
  // 1x / 2x / 3x pixel-snapped edge monotonicity on fractional heights
  for scale in [1.0, 2.0, 3.0] {
    let vl_h : Ref[@ui.ViewHandle] = Ref(@ui.ViewHandle::invalid())
    let app = @ui.UiApp::mount(
      ctx => {
        let data = ctx
          .scope()
          .with_scope(() => {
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
            @layout.flex_column().with_size(
              @layout.px(300.0),
              @layout.px(250.0),
            ),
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
      let data = ctx
        .scope()
        .with_scope(() => {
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
    app2.enqueue_event_bytes(host2.encode_scroll(vl_h2.val.view_id(), 0.0, 0.0)),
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
test "DEF-02 regression: pre-first-flush RxList splice, unshift, reorder, and set are applied exactly once" {
  let list_ref : Ref[@delta.RxList[(Int32, String)]?] = Ref(None)
  let vl_h : Ref[@ui.ViewHandle] = Ref(@ui.ViewHandle::invalid())

  let app = @ui.UiApp::mount(
    ctx => {
      let data = ctx
        .scope()
        .with_scope(() => {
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
test "adversarial: off-screen pinned row deleted cleans up callbacks/scopes, reactive style/placeholder updates preserve IME composition" {
  let list_ref : Ref[@delta.RxList[(Int32, String)]?] = Ref(None)
  let vl_h : Ref[@ui.ViewHandle] = Ref(@ui.ViewHandle::invalid())
  let placeholder_atom_ref : Ref[@delta.Atom[String]?] = Ref(None)
  let highlight_atom_ref : Ref[@delta.Atom[Bool]?] = Ref(None)
  let text_color_atom_ref : Ref[@delta.Atom[@ui.Color]?] = Ref(None)

  let app = @ui.UiApp::mount(
    ctx => {
      let data = ctx
        .scope()
        .with_scope(() => {
          @delta.rx_list(
            ctx.runtime(),
            Array::makei(40, i => (i + 1, "Row " + (i + 1).to_string())),
          )
        })
      list_ref.val = Some(data)
      let ph = ctx.atom("Placeholder A")
      let hl = ctx.atom(false)
      let tc = ctx.atom(@ui.Color::rgb(15, 23, 42))
      placeholder_atom_ref.val = Some(ph)
      highlight_atom_ref.val = Some(hl)
      text_color_atom_ref.val = Some(tc)

      let vh = @ui.virtual_list(
          ctx,
          data,
          key_of=p => p.0,
          estimate_size=(_, _) => (360.0, 100.0),
          overscan=1,
          render_row=(rctx, ictx) => {
            let k = ictx.key()
            @ui.box(rctx)
            ..style(@layout.flex_column().with_height(@layout.px(100.0)))
            ..bind_background(() => {
              if hl.get() {
                @ui.Color::rgb(254, 249, 195)
              } else {
                @ui.Color::white()
              }
            })
            ..children(card => {
              @ui.text_field(card)
              ..value(ictx.peek_item().1)
              ..bind_placeholder(() => ph.get() + " #" + k.to_string())
              ..bind_color(() => tc.get())
              ..a11y(label="PinInput " + k.to_string())
              ..on_change(_ => ())
              ..on_focus(_ => ())
              .mount()
            })
            .mount()
          },
        )
        ..style(
          @layout.flex_column().with_size(@layout.px(360.0), @layout.px(300.0)),
        )
        .handle()
      vl_h.val = vh
    },
    width=360.0,
    height=300.0,
    scale=2.0,
  ).unwrap()

  let host = @ui.VirtualMobileHost::new(host_gen=1)
  assert_true(host.tick(app))

  let inp1 = host.find_by_a11y_label("PinInput 1").unwrap()
  let inp1_id = inp1.view_id
  let writes_before = inp1.text_input_applied_writes

  // Start Chinese pinyin composition on Row 1.
  assert_true(
    app.enqueue_event_bytes(
      host.encode_text_input_snapshot(
        inp1_id,
        text="中文pin'yin",
        sel_start=9,
        sel_end=9,
        marked_start=2,
        marked_end=9,
        focused=true,
      ),
    ),
  )
  assert_true(host.tick(app))
  assert_eq(app.virtual_list_stats(vl_h.val).unwrap().pinned_rows, 1)

  // Mutate reactive background, placeholder, and text color WHILE composing ->
  // MUST update style & placeholder without touching text/sel/marked or incrementing applied_writes!
  highlight_atom_ref.val.unwrap().set(true)
  placeholder_atom_ref.val.unwrap().set("Placeholder B")
  text_color_atom_ref.val.unwrap().set(@ui.Color::rgb(37, 99, 235))
  assert_true(host.tick(app))
  let inp1_mid = host.view(inp1_id).unwrap()
  assert_eq(inp1_mid.text_input_text, "中文pin'yin")
  assert_eq(inp1_mid.text_input_sel_start, 9)
  assert_eq(inp1_mid.text_input_sel_end, 9)
  assert_eq(inp1_mid.text_input_marked_start, 2)
  assert_eq(inp1_mid.text_input_marked_end, 9)
  assert_true(inp1_mid.text_input_focused)
  assert_eq(inp1_mid.text_input_placeholder, "Placeholder B #1")
  assert_eq(inp1_mid.text_input_applied_writes, writes_before)

  // Scroll far off-screen so Row 1 is pinned off-screen.
  assert_true(
    app.enqueue_event_bytes(host.encode_scroll(vl_h.val.view_id(), 0.0, 2000.0)),
  )
  assert_true(host.tick(app))
  assert_true(host.view(inp1_id) is Some(_))
  assert_eq(app.virtual_list_stats(vl_h.val).unwrap().pinned_rows, 1)
  let cbs_before_delete = app.active_callback_slot_count()

  // Delete the off-screen pinned Row 1 via RxList::splice ->
  // MUST cleanly unmount Row 1, release its callback slots & OwnerScope, and drop pinned_rows to 0!
  ignore(list_ref.val.unwrap().splice(0, 1))
  assert_true(host.tick(app))
  assert_true(host.view(inp1_id) is None)
  assert_eq(app.virtual_list_stats(vl_h.val).unwrap().pinned_rows, 0)
  assert_eq(app.active_callback_slot_count(), cbs_before_delete - 2)

  assert_true(app.dispose(host.text_pool()))
  host.destroy()
  assert_true(app.is_clean())
  assert_true(host.text_pool().is_clean())
}

///|
test "adversarial: empty virtual_list -> populate -> 10x height surge & shrink above viewport -> clear -> dispose without flush" {
  let list_ref : Ref[@delta.RxList[(Int32, Double)]?] = Ref(None)
  let vl_h : Ref[@ui.ViewHandle] = Ref(@ui.ViewHandle::invalid())

  let app = @ui.UiApp::mount(
    ctx => {
      let data = ctx
        .scope()
        .with_scope(() => {
          let empty : Array[(Int32, Double)] = []
          @delta.rx_list(ctx.runtime(), empty)
        })
      list_ref.val = Some(data)
      let vh = @ui.virtual_list(
          ctx,
          data,
          key_of=p => p.0,
          estimate_size=(p, _) => (320.0, p.1),
          overscan=1,
          render_row=(rctx, ictx) => {
            @ui.box(rctx)
            ..bind_style(() => {
              @layout.flex_column().with_height(@layout.px(ictx.item().1))
            })
            ..a11y(label="SurgeRow " + ictx.key().to_string())
            .mount()
          },
        )
        ..style(
          @layout.flex_column().with_size(@layout.px(320.0), @layout.px(300.0)),
        )
        .handle()
      vl_h.val = vh
    },
    width=320.0,
    height=300.0,
    scale=2.0,
  ).unwrap()

  let host = @ui.VirtualMobileHost::new(host_gen=1)
  // Empty list first frame: content_height == 0.0, mounted_rows == 0
  assert_true(host.tick(app))
  let st_empty = app.virtual_list_stats(vl_h.val).unwrap()
  assert_eq(st_empty.total_items, 0)
  assert_eq(st_empty.mounted_rows, 0)
  assert_eq(st_empty.content_height, 0.0)
  assert_eq(
    host.view(vl_h.val.view_id()).unwrap().scroll_props
    .unwrap()
    .content_height(),
    0.0,
  )

  // Populate 50 rows of 50.0px each (total 2500.0px) and scroll to y = 1000.0 (anchor row key 21)
  let data = list_ref.val.unwrap()
  let batch50 = Array::makei(50, i => (i + 1, 50.0))
  ignore(data.splice(0, 0, inserted=batch50))
  assert_true(host.tick(app))
  assert_eq(app.virtual_list_stats(vl_h.val).unwrap().content_height, 2500.0)

  assert_true(
    app.enqueue_event_bytes(host.encode_scroll(vl_h.val.view_id(), 0.0, 1000.0)),
  )
  assert_true(host.tick(app))

  // Surge row 0 (far above viewport) from 50.0 -> 500.0 (10x!) via Replace/Set
  data.set(0, (1, 500.0))
  assert_true(host.tick(app))
  let st_surged = app.virtual_list_stats(vl_h.val).unwrap()
  assert_eq(st_surged.content_height, 2950.0)
  assert_eq(st_surged.scroll_offset_y, 1450.0)
  assert_eq(host.view(vl_h.val.view_id()).unwrap().scroll_offset_y, 1450.0)

  // Shrink row 0 back to 50.0 -> content_height returns to 2500.0, offset returns to 1000.0
  data.set(0, (1, 50.0))
  assert_true(host.tick(app))
  let st_shrunk = app.virtual_list_stats(vl_h.val).unwrap()
  assert_eq(st_shrunk.content_height, 2500.0)
  assert_eq(st_shrunk.scroll_offset_y, 1000.0)

  // Clear all rows back to empty -> content_height == 0.0, scroll_offset_y == 0.0, mounted_rows == 0
  data.clear()
  assert_true(host.tick(app))
  let st_cleared = app.virtual_list_stats(vl_h.val).unwrap()
  assert_eq(st_cleared.total_items, 0)
  assert_eq(st_cleared.mounted_rows, 0)
  assert_eq(st_cleared.content_height, 0.0)
  assert_eq(st_cleared.scroll_offset_y, 0.0)

  // Mutate list and dispose directly WITHOUT another flush -> 100% clean!
  data.push((99, 80.0))
  data.push((100, 120.0))
  host.destroy()
  assert_true(app.dispose(host.text_pool()))
  assert_true(app.is_clean())
  assert_true(host.text_pool().is_clean())
}

///|
test "DEF-04 regression 2: departing row revived after viewport resize syncs fill_width wrapper via both scroll_to and pinned revival" {
  let vl_h : Ref[@ui.ViewHandle] = Ref(@ui.ViewHandle::invalid())
  let app = @ui.UiApp::mount(
    ctx => {
      let data = ctx
        .scope()
        .with_scope(() => {
          @delta.rx_list(ctx.runtime(), Array::makei(40, i => i + 1))
        })
      let vh = @ui.virtual_list(
          ctx,
          data,
          key_of=k => k,
          estimate_size=(_, _) => (300.0, 100.0),
          overscan=1,
          render_row=(rctx, ictx) => {
            let k = ictx.key()
            @ui.box(rctx)
            ..style(@layout.flex_column().with_height(@layout.px(100.0)))
            ..a11y(label="ResizeCard " + k.to_string())
            ..children(card => {
              @ui.text_field(card)
              ..value("Item " + k.to_string())
              ..a11y(label="ResizeInput " + k.to_string())
              .mount()
            })
            .mount()
          },
        )
        ..fill_width(true)
        ..style(
          @layout.flex_column().with_size(
            @layout.percent(1.0),
            @layout.percent(1.0),
          ),
        )
        .handle()
      vl_h.val = vh
    },
    width=390.0,
    height=300.0,
    scale=2.0,
  ).unwrap()

  let host = @ui.VirtualMobileHost::new(host_gen=1, pool_start_id=1)
  assert_true(host.tick(app))

  let card1_0 = host.find_by_a11y_label("ResizeCard 1").unwrap()
  let wrap1_id = card1_0.parent_id
  let inp1_id = host.find_by_a11y_label("ResizeInput 1").unwrap().view_id
  assert_eq(card1_0.rect.width(), 390.0)
  assert_eq(host.view(wrap1_id).unwrap().rect.width(), 390.0)

  // Step 1: Scroll down & reject -> Row 1 enters departing with stale last_wrapper_width = 390.0.
  assert_true(
    app.enqueue_event_bytes(host.encode_scroll(vl_h.val.view_id(), 0.0, 2000.0)),
  )
  host.reject_next_frame()
  assert_false(host.tick(app))
  assert_true(app.virtual_list_stats(vl_h.val).unwrap().departing_rows > 0)

  // Step 2: Resize viewport 390.0 -> 500.0 on a second rejected frame so viewport_w updates to 500.0
  // while Row 1 remains in departing.
  assert_true(
    app.enqueue_event_bytes(
      host.encode_environment(
        dark_mode=false,
        width=500.0,
        height=300.0,
        scale=2.0,
      ),
    ),
  )
  host.reject_next_frame()
  assert_false(host.tick(app))

  // Step 3: Programmatic scroll_to(0, 0) revives Row 1 from departing -> wrapper & card MUST be 500.0!
  assert_true(app.scroll_to(vl_h.val, 0.0, 0.0))
  assert_true(host.tick(app))
  let card1_after_scroll_to = host.find_by_a11y_label("ResizeCard 1").unwrap()
  assert_eq(card1_after_scroll_to.parent_id, wrap1_id)
  assert_eq(host.view(wrap1_id).unwrap().rect.width(), 500.0)
  assert_eq(card1_after_scroll_to.rect.width(), 500.0)

  // Step 4: Repeat resize 500.0 -> 420.0 while Row 1 is departing, reviving Row 1 via pinned focus!
  assert_true(
    app.enqueue_event_bytes(host.encode_scroll(vl_h.val.view_id(), 0.0, 2000.0)),
  )
  host.reject_next_frame()
  assert_false(host.tick(app))
  assert_true(
    app.enqueue_event_bytes(
      host.encode_environment(
        dark_mode=false,
        width=420.0,
        height=300.0,
        scale=2.0,
      ),
    ),
  )
  host.reject_next_frame()
  assert_false(host.tick(app))
  assert_true(
    app.enqueue_event_bytes(host.encode_text_input_focus(inp1_id, focused=true)),
  )
  assert_true(host.tick(app))
  let card1_after_pin = host.find_by_a11y_label("ResizeCard 1").unwrap()
  assert_eq(card1_after_pin.parent_id, wrap1_id)
  assert_eq(host.view(wrap1_id).unwrap().rect.width(), 420.0)
  assert_eq(card1_after_pin.rect.width(), 420.0)

  host.destroy()
  assert_true(app.dispose(host.text_pool()))
  assert_true(app.is_clean())
  assert_true(host.text_pool().is_clean())
}

///|
test "plain scroll_view scroll_to clamps out-of-bounds, negative, NaN/Inf, disabled axes, and content shrink" {
  let vert_ref : Ref[@ui.ViewHandle] = Ref(@ui.ViewHandle::invalid())
  let horiz_ref : Ref[@ui.ViewHandle] = Ref(@ui.ViewHandle::invalid())
  let both_ref : Ref[@ui.ViewHandle] = Ref(@ui.ViewHandle::invalid())
  let item_count_ref : Ref[@delta.Atom[Int32]?] = Ref(None)

  let app = @ui.UiApp::mount(
    ctx => {
      let item_count = ctx.atom(10)
      item_count_ref.val = Some(item_count)
      @ui.column(ctx)
      ..style(
        @layout.flex_column().with_size(@layout.px(300.0), @layout.px(600.0)),
      )
      ..children(root => {
        // 1. Vertical-only scroll_view: viewport 300x200, content height = item_count * 100
        vert_ref.val = @ui.scroll_view(root)
          ..style(
            @layout.flex_column()
            .with_size(@layout.px(300.0), @layout.px(200.0))
            .with_flex_shrink(0.0),
          )
          ..a11y(label="VertScroll")
          ..children(sc => {
            @ui.box(sc)
            ..bind_style(() => {
              let h = item_count.get().to_double() * 100.0
              @layout.flex_column()
              .with_size(@layout.px(300.0), @layout.px(h))
              .with_flex_shrink(0.0)
            })
            .mount()
          })
          .handle()

        // 2. Horizontal-only scroll_view: viewport 300x200, content width = 900
        horiz_ref.val = @ui.scroll_view(root)
          ..style(
            @layout.flex_row()
            .with_size(@layout.px(300.0), @layout.px(200.0))
            .with_flex_shrink(0.0),
          )
          ..horizontal(true)
          ..vertical(false)
          ..a11y(label="HorizScroll")
          ..children(sc => {
            for i = 0; i < 6; i = i + 1 {
              @ui.box(sc)
              ..style(
                @layout.flex_column()
                .with_size(@layout.px(150.0), @layout.px(200.0))
                .with_flex_shrink(0.0),
              )
              .mount()
            }
          })
          .handle()

        // 3. Dual-axis scroll_view: viewport 300x200, content 700x500
        both_ref.val = @ui.scroll_view(root)
          ..style(
            @layout.flex_column()
            .with_size(@layout.px(300.0), @layout.px(200.0))
            .with_flex_shrink(0.0),
          )
          ..horizontal(true)
          ..vertical(true)
          ..a11y(label="BothScroll")
          ..children(sc => {
            @ui.box(sc)
            ..style(
              @layout.flex_column()
              .with_size(@layout.px(700.0), @layout.px(500.0))
              .with_flex_shrink(0.0),
            )
            .mount()
          })
          .handle()
      })
      .mount()
    },
    width=300.0,
    height=600.0,
    scale=2.0,
  ).unwrap()

  let host = @ui.VirtualMobileHost::new(host_gen=1)
  assert_true(host.tick(app))

  let vh = vert_ref.val
  let hh = horiz_ref.val
  let bh = both_ref.val

  // Verify initial content sizes.
  let v0 = host.view(vh.view_id()).unwrap()
  assert_eq(v0.rect.width(), 300.0)
  assert_eq(v0.rect.height(), 200.0)
  assert_eq(v0.scroll_props.unwrap().content_height(), 1000.0)
  let h0 = host.view(hh.view_id()).unwrap()
  assert_eq(h0.scroll_props.unwrap().content_width(), 900.0)
  let b0 = host.view(bh.view_id()).unwrap()
  assert_eq(b0.scroll_props.unwrap().content_width(), 700.0)
  assert_eq(b0.scroll_props.unwrap().content_height(), 500.0)

  // 1. Out-of-bounds positive + disabled axis:
  // VertScroll (max_x=0, max_y=800): (500, 9999) -> (0, 800)
  assert_true(app.scroll_to(vh, 500.0, 9999.0))
  // HorizScroll (max_x=600, max_y=0): (9999, 500) -> (600, 0)
  assert_true(app.scroll_to(hh, 9999.0, 500.0))
  // BothScroll (max_x=400, max_y=300): (999, 888) -> (400, 300)
  assert_true(app.scroll_to(bh, 999.0, 888.0))
  assert_true(host.tick(app))

  assert_eq(host.view(vh.view_id()).unwrap().scroll_offset_x, 0.0)
  assert_eq(host.view(vh.view_id()).unwrap().scroll_offset_y, 800.0)
  assert_eq(host.view(hh.view_id()).unwrap().scroll_offset_x, 600.0)
  assert_eq(host.view(hh.view_id()).unwrap().scroll_offset_y, 0.0)
  assert_eq(host.view(bh.view_id()).unwrap().scroll_offset_x, 400.0)
  assert_eq(host.view(bh.view_id()).unwrap().scroll_offset_y, 300.0)

  // 2. Negative values clamp to 0.0:
  assert_true(app.scroll_to(bh, -50.0, -10.0))
  assert_true(host.tick(app))
  assert_eq(host.view(bh.view_id()).unwrap().scroll_offset_x, 0.0)
  assert_eq(host.view(bh.view_id()).unwrap().scroll_offset_y, 0.0)

  // 3. Non-finite values (NaN / +Inf / -Inf) clamp to 0.0 and return true:
  let nan = 0.0 / 0.0
  let pos_inf = 1.0 / 0.0
  let neg_inf = -1.0 / 0.0
  assert_true(app.scroll_to(bh, 120.0, 150.0))
  assert_true(host.tick(app))
  assert_eq(host.view(bh.view_id()).unwrap().scroll_offset_x, 120.0)
  assert_eq(host.view(bh.view_id()).unwrap().scroll_offset_y, 150.0)

  assert_true(app.scroll_to(bh, nan, 80.0))
  assert_true(host.tick(app))
  assert_eq(host.view(bh.view_id()).unwrap().scroll_offset_x, 0.0)
  assert_eq(host.view(bh.view_id()).unwrap().scroll_offset_y, 80.0)

  assert_true(app.scroll_to(bh, 90.0, pos_inf))
  assert_true(host.tick(app))
  assert_eq(host.view(bh.view_id()).unwrap().scroll_offset_x, 90.0)
  assert_eq(host.view(bh.view_id()).unwrap().scroll_offset_y, 0.0)

  assert_true(app.scroll_to(bh, neg_inf, nan))
  assert_true(host.tick(app))
  assert_eq(host.view(bh.view_id()).unwrap().scroll_offset_x, 0.0)
  assert_eq(host.view(bh.view_id()).unwrap().scroll_offset_y, 0.0)

  // 4. Content shrink re-clamps existing offset and emits offset correction:
  // VertScroll currently at y = 800.0 (content=1000, viewport=200).
  // Shrink items 10 -> 4 (content=400, max_y=200) -> offset_y MUST clamp to 200.0.
  item_count_ref.val.unwrap().set(4)
  assert_true(host.tick(app))
  let v_shrunk = host.view(vh.view_id()).unwrap()
  assert_eq(v_shrunk.scroll_props.unwrap().content_height(), 400.0)
  assert_eq(v_shrunk.scroll_offset_y, 200.0)
  assert_true(v_shrunk.scroll_props.unwrap().apply_offset_correction())

  // Shrink items 4 -> 1 (content=200 == viewport=200, max_y=0) -> offset_y MUST clamp to 0.0.
  item_count_ref.val.unwrap().set(1)
  assert_true(host.tick(app))
  let v_empty = host.view(vh.view_id()).unwrap()
  assert_eq(v_empty.scroll_offset_y, 0.0)

  host.destroy()
  assert_true(app.dispose(host.text_pool()))
  assert_true(app.is_clean())
  assert_true(host.text_pool().is_clean())
}

///|
test "virtual_list: invalid Reorder patches (out-of-bounds and overlapping) are refused in fast and general paths" {
  let list_ref : Ref[@delta.RxList[(Int32, String)]?] = Ref(None)
  let vl_handle : Ref[@ui.ViewHandle] = Ref(@ui.ViewHandle::invalid())

  let app = @ui.UiApp::mount(
    ctx => {
      let data = ctx
        .scope()
        .with_scope(() => {
          @delta.rx_list(ctx.runtime(), [
            (10, "Alpha"),
            (20, "Beta"),
            (30, "Gamma"),
            (40, "Delta"),
          ])
        })
      list_ref.val = Some(data)
      vl_handle.val = @ui.virtual_list(
          ctx,
          data,
          key_of=p => p.0,
          estimate_size=(_, _) => (300.0, 60.0),
          overscan=1,
          render_row=(rctx, ictx) => {
            @ui.box(rctx)
            ..style(@layout.flex_column().with_height(@layout.px(60.0)))
            ..children(c => {
              @ui.text(c, () => ictx.index().to_string() + ":" + ictx.item().1)
              ..a11y(label="Row" + ictx.key().to_string())
              .mount()
            })
            .mount()
          },
        )
        ..style(
          @layout.flex_column().with_size(@layout.px(300.0), @layout.px(300.0)),
        )
        .handle()
    },
    width=300.0,
    height=300.0,
    scale=2.0,
  ).unwrap()

  let host = @ui.VirtualMobileHost::new(host_gen=1)
  assert_true(host.tick(app))
  assert_eq(app.virtual_list_stats(vl_handle.val).unwrap().refused_batches, 0)
  assert_eq(
    host.find_by_a11y_label("Row10").unwrap().shaped_text.unwrap().text(),
    "0:Alpha",
  )

  let data = list_ref.val.unwrap()

  // 1. Fast path 2: overlapping swap Reorder must be refused without mutating accepted state.
  let overlap_swap = @delta.ReorderInfo::from_moves(
    Swap,
    [(0, 1), (1, 0)],
    start=0,
    new_start=1,
    limit=2,
  )
  data.patch_channel().emit(@delta.ListPatch::Reorder(overlap_swap))
  assert_true(host.tick(app))
  let st1 = app.virtual_list_stats(vl_handle.val).unwrap()
  assert_eq(st1.refused_batches, 1)
  assert_eq(st1.total_items, 4)
  assert_eq(
    host.find_by_a11y_label("Row10").unwrap().shaped_text.unwrap().text(),
    "0:Alpha",
  )
  assert_eq(
    host.find_by_a11y_label("Row20").unwrap().shaped_text.unwrap().text(),
    "1:Beta",
  )

  // 2. General path (when cursor_in_sync == false): out-of-bounds swap Reorder must be refused.
  let oob_swap = @delta.ReorderInfo::from_swap(0, 3, 2)
  data.patch_channel().emit(@delta.ListPatch::Reorder(oob_swap))
  assert_true(host.tick(app))
  let st2 = app.virtual_list_stats(vl_handle.val).unwrap()
  assert_eq(st2.refused_batches, 2)
  assert_eq(st2.total_items, 4)
  assert_eq(
    host.find_by_a11y_label("Row10").unwrap().shaped_text.unwrap().text(),
    "0:Alpha",
  )

  // Recover sync via ReplaceAll, then test fast path 2 with out-of-bounds Reorder.
  data.replace_data([(10, "Alpha"), (20, "Beta"), (30, "Gamma"), (40, "Delta")])
  assert_true(host.tick(app))
  assert_eq(app.virtual_list_stats(vl_handle.val).unwrap().total_items, 4)

  data.patch_channel().emit(@delta.ListPatch::Reorder(oob_swap))
  assert_true(host.tick(app))
  let st3 = app.virtual_list_stats(vl_handle.val).unwrap()
  assert_eq(st3.refused_batches, 3)
  assert_eq(st3.total_items, 4)

  // Recover sync, then test mixed general-path batch [Splice, invalid Reorder]:
  // accepted MUST NOT be partially mutated by the Splice.
  data.replace_data([(10, "Alpha"), (20, "Beta"), (30, "Gamma"), (40, "Delta")])
  assert_true(host.tick(app))
  data
  .patch_channel()
  .emit_batch([
    @delta.ListPatch::Splice(start=0, delete_count=0, deleted=[], inserted=[
      (99, "Injected"),
    ]),
    @delta.ListPatch::Reorder(
      @delta.ReorderInfo::from_moves(Reorder, [(0, 2), (1, 2)]),
    ),
  ])
  assert_true(host.tick(app))
  let st4 = app.virtual_list_stats(vl_handle.val).unwrap()
  assert_eq(st4.refused_batches, 4)
  assert_eq(st4.total_items, 4)
  assert_true(host.find_by_a11y_label("Row99") is None)
  assert_eq(
    host.find_by_a11y_label("Row10").unwrap().shaped_text.unwrap().text(),
    "0:Alpha",
  )

  // Subsequent ReplaceAll restores normal operation cleanly.
  data.replace_data([(10, "Alpha2"), (20, "Beta2")])
  assert_true(host.tick(app))
  let st5 = app.virtual_list_stats(vl_handle.val).unwrap()
  assert_eq(st5.total_items, 2)
  assert_eq(
    host.find_by_a11y_label("Row10").unwrap().shaped_text.unwrap().text(),
    "0:Alpha2",
  )

  assert_true(app.dispose(host.text_pool()))
  host.destroy()
  assert_true(app.is_clean())
  assert_true(host.text_pool().is_clean())
}
