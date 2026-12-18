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
  let id_a = r_a.shaped_text_id().to_pool_index().unwrap()
  let id_b = r_b.shaped_text_id().to_pool_index().unwrap()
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
  assert_true(!@ui.column(dead).handle().is_valid())
  assert_true(!@ui.row(dead).handle().is_valid())
  assert_true(!@ui.stack(dead).handle().is_valid())
  assert_true(!@ui.box(dead).handle().is_valid())
  assert_true(!@ui.static_text(dead, "Orphan").handle().is_valid())
  assert_true(!@ui.static_button(dead, "Orphan").handle().is_valid())
  assert_true(!@ui.image(dead, "x://y").handle().is_valid())
  assert_true(!@ui.image_reactive(dead, () => "x://z").handle().is_valid())
  dead.component(sub => @ui.static_text(sub, "Orphan").mount())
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

///|
test "disposing parent and live-disposing sibling scopes abort all 8 builders, component, and mount_dynamic without leaks" {
  let disposing_called = Ref(false)
  let sibling_was_alive = Ref(false)
  let invalid_handles = Ref(0)
  let visible_ref : Ref[@delta.Atom[Bool]?] = Ref(None)
  let app = @ui.UiApp::mount(ctx => {
    let visible = ctx.atom(true)
    visible_ref.val = Some(visible)
    @ui.column(ctx)
    ..children(parent => {
      parent.mount_dynamic(() => visible.get(), branch => {
        let sibling_ctx_ref : Ref[@ui.ViewCtx?] = Ref(None)
        branch.component(sibling => {
          sibling_ctx_ref.val = Some(sibling)
          @ui.static_text(sibling, "Sibling Live").mount()
        })
        branch.component(last => {
          last.scope().on_cleanup(() => {
            disposing_called.val = true
            let sib = sibling_ctx_ref.val.unwrap()
            sibling_ctx_ref.val = None
            sibling_was_alive.val = sib.scope().is_alive()
            // `sib.scope()` is alive AND DISPOSING during parent teardown!
            if !@ui.column(sib).handle().is_valid() {
              invalid_handles.val = invalid_handles.val + 1
            }
            if !@ui.row(sib).handle().is_valid() {
              invalid_handles.val = invalid_handles.val + 1
            }
            if !@ui.stack(sib).handle().is_valid() {
              invalid_handles.val = invalid_handles.val + 1
            }
            if !@ui.box(sib).handle().is_valid() {
              invalid_handles.val = invalid_handles.val + 1
            }
            if !@ui.text(sib, () => "orphan").handle().is_valid() {
              invalid_handles.val = invalid_handles.val + 1
            }
            if !@ui.button(sib, () => "orphan").handle().is_valid() {
              invalid_handles.val = invalid_handles.val + 1
            }
            if !@ui.image(sib, "orphan://1").handle().is_valid() {
              invalid_handles.val = invalid_handles.val + 1
            }
            if !@ui.image_reactive(sib, () => "orphan://2").handle().is_valid() {
              invalid_handles.val = invalid_handles.val + 1
            }
            sib.component(sub => @ui.static_text(sub, "orphan").mount())
            sib.mount_dynamic(() => true, sub => {
              @ui.static_text(sub, "orphan-dyn").mount()
            })
          })
          @ui.static_text(last, "Last Live").mount()
        })
      })
    })
    .mount()
  }).unwrap()
  let host = @ui.VirtualMobileHost::new()
  assert_true(host.tick(app))
  assert_eq(host.active_view_count(), 3) // Column + Sibling Live + Last Live

  // Unmount branch -> triggers parent teardown where `sibling` is alive & DISPOSING
  visible_ref.val.unwrap().set(false)
  assert_true(host.tick(app))
  assert_true(disposing_called.val)
  assert_true(sibling_was_alive.val)
  assert_eq(invalid_handles.val, 8)
  assert_eq(host.active_view_count(), 1) // Only Column remains

  visible_ref.val = None
  host.destroy()
  assert_true(app.dispose(host.text_pool()))
  assert_true(host.text_pool().is_clean())
  assert_true(app.runtime_diagnostics().is_clean())
  assert_true(app.layout_diagnostics().is_clean())
  assert_true(app.is_clean())
}

///|
test "self-capturing callbacks (press, pointer, image_loaded, image_failed) clean up to 0 on unmount and dispose" {
  let visible_ref : Ref[@delta.Atom[Bool]?] = Ref(None)
  let btn_id_ref : Ref[Int32] = Ref(0)
  let box_id_ref : Ref[Int32] = Ref(0)
  let img_id_ref : Ref[Int32] = Ref(0)
  let img_req_ref : Ref[Int32] = Ref(0)
  let press_hits = Ref(0)
  let pointer_phases : Array[@ui.PointerKind] = []
  let loaded_hits = Ref(0)
  let failed_hits = Ref(0)

  let app = @ui.UiApp::mount(ctx => {
    let visible = ctx.atom(true)
    visible_ref.val = Some(visible)
    @ui.column(ctx)
    ..children(root => {
      root.mount_dynamic(() => visible.get(), branch => {
        branch.component(sub => {
          let box_h_ref : Ref[@ui.ViewHandle] = Ref(@ui.ViewHandle::invalid())
          let bh = @ui.box(sub)
            ..a11y(label="Tracked Box")
            ..on_pointer(ev => {
              if box_h_ref.val.is_valid() {
                pointer_phases.push(ev.kind())
              }
            })
            .handle()
          box_h_ref.val = bh
          box_id_ref.val = bh.view_id()

          let btn_h_ref : Ref[@ui.ViewHandle] = Ref(@ui.ViewHandle::invalid())
          let btnh = @ui.static_button(sub, "Self Capture")
            ..a11y(label="Tracked Button")
            ..on_press(() => {
              if btn_h_ref.val.is_valid() {
                press_hits.val = press_hits.val + 1
              }
            })
            ..on_pointer(ev => {
              if btn_h_ref.val.is_valid() {
                pointer_phases.push(ev.kind())
              }
            })
            .handle()
          btn_h_ref.val = btnh
          btn_id_ref.val = btnh.view_id()

          let img_h_ref : Ref[@ui.ViewHandle] = Ref(@ui.ViewHandle::invalid())
          let imgh = @ui.image(sub, "img://self-capture")
            ..a11y(label="Tracked Image")
            ..on_loaded((_w, _h) => {
              if img_h_ref.val.is_valid() {
                loaded_hits.val = loaded_hits.val + 1
              }
            })
            ..on_failed(() => {
              if img_h_ref.val.is_valid() {
                failed_hits.val = failed_hits.val + 1
              }
            })
            .handle()
          img_h_ref.val = imgh
          img_id_ref.val = imgh.view_id()
        })
      })
    })
    .mount()
  }).unwrap()
  let host = @ui.VirtualMobileHost::new()
  assert_true(host.tick(app))
  // 5 callback slots: box.on_pointer, btn.on_press, btn.on_pointer, img.on_loaded, img.on_failed
  assert_eq(app.active_callback_slot_count(), 5)
  img_req_ref.val = host.find_by_a11y_label("Tracked Image").unwrap().image_request_id

  // Enqueue and flush live events
  assert_true(app.enqueue_event_bytes(host.encode_press(btn_id_ref.val)))
  assert_true(
    app.enqueue_event_bytes(
      host.encode_pointer(box_id_ref.val, @ui.PointerKind::Down, 10.0, 20.0),
    ),
  )
  assert_true(
    app.enqueue_event_bytes(
      host.encode_pointer(btn_id_ref.val, @ui.PointerKind::Up, 11.0, 21.0),
    ),
  )
  assert_true(
    app.enqueue_event_bytes(
      host.encode_pointer(box_id_ref.val, @ui.PointerKind::Cancel, 12.0, 22.0),
    ),
  )
  assert_true(
    app.enqueue_event_bytes(
      host.encode_image_loaded(img_id_ref.val, img_req_ref.val, 32.0, 32.0),
    ),
  )
  assert_true(
    app.enqueue_event_bytes(
      host.encode_image_failed(img_id_ref.val, img_req_ref.val),
    ),
  )
  assert_true(host.tick(app))
  assert_eq(press_hits.val, 1)
  assert_eq(pointer_phases, [
    @ui.PointerKind::Down,
    @ui.PointerKind::Up,
    @ui.PointerKind::Cancel,
  ])
  assert_eq(loaded_hits.val, 1)
  assert_eq(failed_hits.val, 1)

  // Unmount dynamic branch -> all 5 callback slots strictly drop to 0
  visible_ref.val.unwrap().set(false)
  assert_true(host.tick(app))
  assert_eq(app.active_callback_slot_count(), 0)

  // Enqueuing events targeting unmounted views must emit 0 ops and not invoke handlers
  assert_true(app.enqueue_event_bytes(host.encode_press(btn_id_ref.val)))
  assert_true(
    app.enqueue_event_bytes(
      host.encode_pointer(box_id_ref.val, @ui.PointerKind::Down, 0.0, 0.0),
    ),
  )
  assert_true(
    app.enqueue_event_bytes(
      host.encode_pointer(btn_id_ref.val, @ui.PointerKind::Up, 0.0, 0.0),
    ),
  )
  assert_true(
    app.enqueue_event_bytes(
      host.encode_image_loaded(img_id_ref.val, img_req_ref.val, 16.0, 16.0),
    ),
  )
  assert_true(
    app.enqueue_event_bytes(
      host.encode_image_failed(img_id_ref.val, img_req_ref.val),
    ),
  )
  assert_true(host.tick(app))
  assert_eq(app.stats().last_frame_ops, 0)
  assert_eq(press_hits.val, 1)
  assert_eq(pointer_phases.length(), 3)
  assert_eq(loaded_hits.val, 1)
  assert_eq(failed_hits.val, 1)
  assert_eq(app.stats().stale_image_events_ignored, 2)

  visible_ref.val = None
  host.destroy()
  assert_true(app.dispose(host.text_pool()))
  assert_eq(app.active_callback_slot_count(), 0)
  assert_true(host.text_pool().is_clean())
  assert_true(app.is_clean())
}

///|
test "image_reactive source switch allocates new request_id, discards stale/wrong-view events, handles ImageFailed and bind_tint" {
  let src_ref : Ref[@delta.Atom[String]?] = Ref(None)
  let tint_ref : Ref[@delta.Atom[@ui.Color]?] = Ref(None)
  let loaded_sizes : Array[(Double, Double)] = []
  let failed_count = Ref(0)

  let app = @ui.UiApp::mount(ctx => {
    let src = ctx.atom("img://first")
    let tint = ctx.atom(@ui.Color::rgb(255, 0, 0))
    src_ref.val = Some(src)
    tint_ref.val = Some(tint)
    @ui.row(ctx)
    ..a11y(label="ImgRow")
    ..children(r => {
      @ui.image_reactive(r, () => src.get())
      ..bind_tint(() => tint.get())
      ..a11y(label="ReactiveImg")
      ..on_loaded((w, h) => loaded_sizes.push((w, h)))
      ..on_failed(() => failed_count.val = failed_count.val + 1)
      .mount()
      @ui.box(r)
      ..style(@layout.flex_column().with_size(@layout.px(20.0), @layout.px(20.0)))
      ..a11y(label="SiblingBox")
      .mount()
    })
    .mount()
  }).unwrap()
  let host = @ui.VirtualMobileHost::new()
  assert_true(host.tick(app))

  let img1 = host.find_by_a11y_label("ReactiveImg").unwrap()
  let box_view = host.find_by_a11y_label("SiblingBox").unwrap()
  let req1 = img1.image_request_id
  assert_true(req1 > 0)
  assert_eq(img1.image_source, "img://first")
  assert_eq(img1.rect.width(), 0.0)

  // Load first source -> 64x48
  assert_true(
    app.enqueue_event_bytes(host.encode_image_loaded(img1.view_id, req1, 64.0, 48.0)),
  )
  assert_true(host.tick(app))
  assert_eq(loaded_sizes, [(64.0, 48.0)])
  assert_eq(host.find_by_a11y_label("ReactiveImg").unwrap().rect.width(), 64.0)
  assert_eq(host.find_by_a11y_label("SiblingBox").unwrap().rect.x(), 64.0)

  // Switch source -> allocates fresh request_id > req1 and clears intrinsic size
  src_ref.val.unwrap().set("img://second")
  assert_true(host.tick(app))
  let img2 = host.find_by_a11y_label("ReactiveImg").unwrap()
  let req2 = img2.image_request_id
  assert_true(req2 > req1)
  assert_eq(img2.image_source, "img://second")
  assert_eq(img2.rect.width(), 0.0)

  // Stale req1 ImageLoaded & ImageFailed + wrong view_id (Box) + non-existent view_id (9999)
  assert_true(
    app.enqueue_event_bytes(host.encode_image_loaded(img1.view_id, req1, 200.0, 200.0)),
  )
  assert_true(
    app.enqueue_event_bytes(host.encode_image_failed(img1.view_id, req1)),
  )
  assert_true(
    app.enqueue_event_bytes(host.encode_image_loaded(box_view.view_id, req2, 50.0, 50.0)),
  )
  assert_true(
    app.enqueue_event_bytes(host.encode_image_failed(9999, req2)),
  )
  assert_true(host.tick(app))
  assert_eq(app.stats().stale_image_events_ignored, 4)
  assert_eq(loaded_sizes.length(), 1)
  assert_eq(failed_count.val, 0)
  assert_eq(host.find_by_a11y_label("ReactiveImg").unwrap().rect.width(), 0.0)

  // Matching ImageFailed for req2 triggers on_failed
  assert_true(
    app.enqueue_event_bytes(host.encode_image_failed(img1.view_id, req2)),
  )
  assert_true(host.tick(app))
  assert_eq(failed_count.val, 1)

  // Matching ImageLoaded for req2 updates intrinsic size to 80x40
  assert_true(
    app.enqueue_event_bytes(host.encode_image_loaded(img1.view_id, req2, 80.0, 40.0)),
  )
  assert_true(host.tick(app))
  assert_eq(loaded_sizes, [(64.0, 48.0), (80.0, 40.0)])
  assert_eq(host.find_by_a11y_label("ReactiveImg").unwrap().rect.width(), 80.0)
  assert_eq(host.find_by_a11y_label("ReactiveImg").unwrap().rect.height(), 40.0)

  // Pure visual bind_tint change triggers 0 layout solves and 0 text measures
  let solves_before = app.stats().layout_solves
  tint_ref.val.unwrap().set(@ui.Color::rgb(0, 128, 255))
  assert_true(host.tick(app))
  assert_eq(app.stats().layout_solves, solves_before)
  assert_eq(app.stats().last_frame_layout_solves, 0)
  assert_eq(app.stats().last_frame_text_measures, 0)
  assert_eq(app.stats().last_frame_ops, 1)
  assert_eq(
    host.find_by_a11y_label("ReactiveImg").unwrap().image_tint,
    @ui.Color::rgb(0, 128, 255).to_rgba_u32(),
  )

  src_ref.val = None
  tint_ref.val = None
  host.destroy()
  assert_true(app.dispose(host.text_pool()))
  assert_true(host.text_pool().is_clean())
  assert_true(app.is_clean())
}

///|
test "nested and sibling mount_dynamic slots preserve exact order across toggle permutations" {
  let a_ref : Ref[@delta.Atom[Bool]?] = Ref(None)
  let nested_ref : Ref[@delta.Atom[Bool]?] = Ref(None)
  let b_ref : Ref[@delta.Atom[Bool]?] = Ref(None)

  let app = @ui.UiApp::mount(ctx => {
    let show_a = ctx.atom(false)
    let show_nested = ctx.atom(false)
    let show_b = ctx.atom(false)
    a_ref.val = Some(show_a)
    nested_ref.val = Some(show_nested)
    b_ref.val = Some(show_b)
    @ui.column(ctx)
    ..a11y(label="DynParent")
    ..children(p => {
      @ui.static_text(p, "H")..a11y(label="H").mount()
      p.mount_dynamic(() => show_a.get(), da => {
        @ui.static_text(da, "A1")..a11y(label="A1").mount()
        da.mount_dynamic(() => show_nested.get(), dn => {
          @ui.static_text(dn, "AN")..a11y(label="AN").mount()
        })
        @ui.static_text(da, "A2")..a11y(label="A2").mount()
      })
      @ui.static_text(p, "M")..a11y(label="M").mount()
      p.mount_dynamic(() => show_b.get(), db => {
        @ui.static_text(db, "B1")..a11y(label="B1").mount()
        @ui.static_text(db, "B2")..a11y(label="B2").mount()
      })
      @ui.static_text(p, "F")..a11y(label="F").mount()
    })
    .mount()
  }).unwrap()
  let host = @ui.VirtualMobileHost::new()
  assert_true(host.tick(app))

  let check_labels = (expected : Array[String]) => {
    let parent = host.find_by_a11y_label("DynParent").unwrap()
    let actual : Array[String] = []
    let mut prev_y = -1.0
    for cid in parent.children {
      let v = host.view(cid).unwrap()
      actual.push(v.box_style.a11y_label())
      assert_true(v.rect.y() > prev_y)
      prev_y = v.rect.y()
    }
    assert_eq(actual, expected)
  }

  check_labels(["H", "M", "F"])

  // F, F, T
  b_ref.val.unwrap().set(true)
  assert_true(host.tick(app))
  check_labels(["H", "M", "B1", "B2", "F"])

  // T, F, T
  a_ref.val.unwrap().set(true)
  assert_true(host.tick(app))
  check_labels(["H", "A1", "A2", "M", "B1", "B2", "F"])

  // T, T, T
  nested_ref.val.unwrap().set(true)
  assert_true(host.tick(app))
  check_labels(["H", "A1", "AN", "A2", "M", "B1", "B2", "F"])

  // T, T, F
  b_ref.val.unwrap().set(false)
  assert_true(host.tick(app))
  check_labels(["H", "A1", "AN", "A2", "M", "F"])

  // F, T, T (outer A unmounts nested AN too)
  a_ref.val.unwrap().set(false)
  b_ref.val.unwrap().set(true)
  assert_true(host.tick(app))
  check_labels(["H", "M", "B1", "B2", "F"])

  // T, T, T again (nested_ref is still true -> A1, AN, A2 mount in exact order before M)
  a_ref.val.unwrap().set(true)
  assert_true(host.tick(app))
  check_labels(["H", "A1", "AN", "A2", "M", "B1", "B2", "F"])

  a_ref.val = None
  nested_ref.val = None
  b_ref.val = None
  host.destroy()
  assert_true(app.dispose(host.text_pool()))
  assert_true(host.text_pool().is_clean())
  assert_true(app.is_clean())
}

///|
test "N-04: multiple active Text siblings in same parent preserve order and layout rects across 5 pool-switching reconnects" {
  let app = @ui.UiApp::mount(ctx => {
    @ui.column(ctx)
    ..style(
      @layout.flex_column()
      .with_padding(@layout.edges_uniform(12.0))
      .with_gap(@layout.lp_px(8.0), @layout.lp_px(8.0)),
    )
    ..a11y(label="MultiTextParent")
    ..children(p => {
      @ui.static_text(p, "Alpha 0")..font_size(16.0)..a11y(label="T0").mount()
      @ui.box(p)
      ..style(@layout.flex_column().with_size(@layout.px(100.0), @layout.px(24.0)))
      ..background(@ui.Color::rgb(99, 102, 241))
      ..a11y(label="B1")
      .mount()
      @ui.static_text(p, "Beta 2")..font_size(14.0)..a11y(label="T2").mount()
      @ui.static_button(p, "Btn 3")..a11y(label="Btn3").mount()
      @ui.static_text(p, "Gamma 4")..font_size(18.0)..a11y(label="T4").mount()
      @ui.static_text(p, "Delta 5")..font_size(12.0)..a11y(label="T5").mount()
    })
    .mount()
  }).unwrap()

  let mut cur_host = @ui.VirtualMobileHost::new(host_gen=1, pool_start_id=1)
  assert_true(cur_host.tick(app))

  let baseline_parent = cur_host.find_by_a11y_label("MultiTextParent").unwrap()
  let baseline_children = baseline_parent.children.copy()
  assert_eq(baseline_children.length(), 6)
  let baseline_rects : Array[@ui_wire.WireRect] = []
  let baseline_labels : Array[String] = []
  let baseline_texts : Array[String?] = []
  for cid in baseline_children {
    let v = cur_host.view(cid).unwrap()
    baseline_rects.push(v.rect)
    baseline_labels.push(v.box_style.a11y_label())
    baseline_texts.push(
      match v.shaped_text {
        Some(st) => Some(st.text())
        None => None
      },
    )
  }
  assert_eq(baseline_labels, ["T0", "B1", "T2", "Btn3", "T4", "T5"])

  // 5 consecutive pool-switching reconnects with disjoint ShapedTextId ranges
  for round = 2; round <= 6; round = round + 1 {
    let old_host = cur_host
    old_host.destroy()
    assert_true(
      app.reconnect(round, 390.0, 844.0, 2.0, old_host.text_pool()),
    )
    // Old pool must be strictly clean BEFORE creating/flushing the new host pool
    assert_eq(old_host.active_view_count(), 0)
    assert_true(old_host.text_pool().is_clean())

    let start_id = round * 1000
    let next_host = @ui.VirtualMobileHost::new(
      host_gen=round,
      pool_start_id=start_id,
    )
    assert_true(next_host.tick(app))
    let p = next_host.find_by_a11y_label("MultiTextParent").unwrap()
    assert_eq(p.children, baseline_children)
    for i = 0; i < baseline_children.length(); i = i + 1 {
      let v = next_host.view(p.children[i]).unwrap()
      assert_eq(v.rect, baseline_rects[i])
      assert_eq(v.box_style.a11y_label(), baseline_labels[i])
      let got_text = match v.shaped_text {
        Some(st) => {
          assert_true(st.shaped_text_id() >= start_id)
          Some(st.text())
        }
        None => None
      }
      assert_eq(got_text, baseline_texts[i])
    }
    assert_eq(next_host.text_pool().violation_count(), 0)
    assert_eq(next_host.text_pool().premature_release_count(), 0)
    cur_host = next_host
  }

  assert_eq(app.stats().reconnect_count, 5)
  cur_host.destroy()
  assert_true(app.dispose(cur_host.text_pool()))
  assert_true(cur_host.text_pool().is_clean())
  assert_true(app.is_clean())
}

///|
test "environment scale, viewport, safe-area, dark-mode changes remeasure same pool and retire old ShapedTextIds cleanly" {
  let app = @ui.UiApp::mount(
    ctx => {
      @ui.column(ctx)
      ..bind_style(() => {
        let sa = ctx.safe_area()
        @layout.flex_column()
        .with_size(@layout.percent(1.0), @layout.percent(1.0))
        .with_padding(
          @layout.LengthPercentageEdges::new(
            @layout.lp_px(sa.top()),
            @layout.lp_px(sa.right()),
            @layout.lp_px(sa.bottom()),
            @layout.lp_px(sa.left()),
          ),
        )
      })
      ..bind_background(() => {
        if ctx.dark_mode() {
          @ui.Color::rgb(10, 10, 10)
        } else {
          @ui.Color::rgb(250, 250, 250)
        }
      })
      ..a11y(label="EnvRoot")
      ..children(c => {
        @ui.static_text(c, "Scale Me")..a11y(label="ScaleText").mount()
        @ui.static_button(c, "Action")..a11y(label="ScaleBtn").mount()
      })
      .mount()
    },
    host_gen=1,
    width=320.0,
    height=640.0,
    scale=2.0,
  ).unwrap()
  let host = @ui.VirtualMobileHost::new(host_gen=1)
  assert_true(host.tick(app))

  let old_text_tid = host
    .find_by_a11y_label("ScaleText")
    .unwrap()
    .shaped_text.unwrap()
    .shaped_text_id()
  let old_btn_tid = host
    .find_by_a11y_label("ScaleBtn")
    .unwrap()
    .shaped_text.unwrap()
    .shaped_text_id()
  let measures_before = host.text_pool().measure_count()

  // Stale host_gen event must be rejected
  let wrong_gen_bytes = @ui_wire.encode_event({
    host_gen: 99,
    event_seq: 1,
    view_id: 0,
    kind: @ui_wire.UplinkKind::EnvironmentChanged(
      @ui_wire.WireEnvironment::new(dark_mode=true),
    ),
  })
  assert_true(!app.enqueue_event_bytes(wrong_gen_bytes))

  // Change scale 2.0 -> 3.0, viewport 320x640 -> 414x896, safe_top=44, dark_mode=true
  let env_bytes = host.encode_environment(
    dark_mode=true,
    width=414.0,
    height=896.0,
    scale=3.0,
    safe_top=44.0,
    safe_left=8.0,
    safe_bottom=34.0,
    safe_right=8.0,
  )
  assert_true(app.enqueue_event_bytes(env_bytes))
  assert_true(host.tick(app))

  // Duplicate/replayed event_seq must be ignored with 0 frame ops & 0 text measures
  assert_true(app.enqueue_event_bytes(env_bytes))
  assert_true(host.tick(app))
  assert_eq(app.stats().last_frame_ops, 0)
  assert_eq(app.stats().last_frame_text_measures, 0)

  // Scale change triggered same-pool remeasurement and retired old ShapedTextIds
  assert_true(host.text_pool().measure_count() > measures_before)
  let new_text_tid = host
    .find_by_a11y_label("ScaleText")
    .unwrap()
    .shaped_text.unwrap()
    .shaped_text_id()
  let new_btn_tid = host
    .find_by_a11y_label("ScaleBtn")
    .unwrap()
    .shaped_text.unwrap()
    .shaped_text_id()
  assert_true(new_text_tid != old_text_tid)
  assert_true(new_btn_tid != old_btn_tid)
  assert_true(!host.text_pool().is_live(old_text_tid))
  assert_true(!host.text_pool().is_live(old_btn_tid))
  assert_true(host.text_pool().is_live(new_text_tid))
  assert_true(host.text_pool().is_live(new_btn_tid))
  assert_eq(host.text_pool().violation_count(), 0)
  assert_eq(host.text_pool().premature_release_count(), 0)

  // Viewport, safe-area, and dark-mode applied
  let root_v = host.find_by_a11y_label("EnvRoot").unwrap()
  assert_eq(root_v.rect.width(), 414.0)
  assert_eq(root_v.rect.height(), 896.0)
  assert_eq(root_v.box_style.bg_rgba(), @ui.Color::rgb(10, 10, 10).to_rgba_u32())
  let text_v = host.find_by_a11y_label("ScaleText").unwrap()
  assert_eq(text_v.rect.x(), 8.0)
  assert_eq(text_v.rect.y(), 44.0)

  // Subsequent idle frame emits 0 ops and 0 layout solves
  assert_true(host.tick(app))
  assert_eq(app.stats().last_frame_ops, 0)
  assert_eq(app.stats().last_frame_layout_solves, 0)

  host.destroy()
  assert_true(app.dispose(host.text_pool()))
  assert_true(host.text_pool().is_clean())
  assert_true(app.is_clean())
}

///|
test "direct dispose without next frame cleans pending mutations and un-retried rejected frames in both teardown orders" {
  // Case A: Pending un-flushed mutations (text change + dynamic mount) -> direct dispose
  let label_ref_a : Ref[@delta.Atom[String]?] = Ref(None)
  let show_ref_a : Ref[@delta.Atom[Bool]?] = Ref(None)
  let app_a = @ui.UiApp::mount(ctx => {
    let lbl = ctx.atom("Initial")
    let show = ctx.atom(false)
    label_ref_a.val = Some(lbl)
    show_ref_a.val = Some(show)
    @ui.column(ctx)
    ..children(c => {
      @ui.text(c, () => lbl.get()).mount()
      c.mount_dynamic(() => show.get(), b => @ui.static_text(b, "Pending").mount())
    })
    .mount()
  }).unwrap()
  let host_a = @ui.VirtualMobileHost::new()
  assert_true(host_a.tick(app_a))
  label_ref_a.val.unwrap().set("Pending Text")
  show_ref_a.val.unwrap().set(true)
  // Do NOT flush; destroy host & dispose app immediately
  label_ref_a.val = None
  show_ref_a.val = None
  host_a.destroy()
  assert_true(app_a.dispose(host_a.text_pool()))
  assert_true(host_a.text_pool().is_clean())
  assert_true(app_a.is_clean())

  // Case B: Un-retried rejected text+scale frame -> host.destroy() THEN app.dispose()
  let count_b : Ref[@delta.Atom[Int32]?] = Ref(None)
  let app_b = @ui.UiApp::mount(ctx => {
    let cnt = ctx.atom(0)
    count_b.val = Some(cnt)
    @ui.text(ctx, () => "B:" + cnt.get().to_string()).mount()
  }).unwrap()
  let host_b = @ui.VirtualMobileHost::new()
  assert_true(host_b.tick(app_b))
  count_b.val.unwrap().set(1)
  assert_true(
    app_b.enqueue_event_bytes(
      host_b.encode_environment(
        dark_mode=false,
        width=390.0,
        height=844.0,
        scale=3.0,
      ),
    ),
  )
  host_b.reject_next_frame()
  assert_true(!host_b.tick(app_b))
  // Direct teardown without retrying flush
  count_b.val = None
  host_b.destroy()
  assert_true(app_b.dispose(host_b.text_pool()))
  assert_true(host_b.text_pool().is_clean())
  assert_true(app_b.is_clean())

  // Case C: Un-retried rejected text frame -> app.dispose() BEFORE host.destroy()
  let count_c : Ref[@delta.Atom[Int32]?] = Ref(None)
  let app_c = @ui.UiApp::mount(ctx => {
    let cnt = ctx.atom(0)
    count_c.val = Some(cnt)
    @ui.text(ctx, () => "C:" + cnt.get().to_string()).mount()
  }).unwrap()
  let host_c = @ui.VirtualMobileHost::new()
  assert_true(host_c.tick(app_c))
  count_c.val.unwrap().set(1)
  host_c.reject_next_frame()
  assert_true(!host_c.tick(app_c))
  // Reverse teardown order: app.dispose FIRST, host.destroy SECOND
  count_c.val = None
  assert_true(app_c.dispose(host_c.text_pool()))
  // Host still holds old ShapedTextId until host.destroy()
  assert_eq(host_c.text_pool().active_count(), 1)
  assert_eq(host_c.text_pool().premature_release_count(), 0)
  host_c.destroy()
  assert_true(host_c.text_pool().is_clean())
  assert_true(app_c.is_clean())
}

///|
test "reorder_children identity, ViewCtx path, duplicate-id, leaf Button/Image, and post-dispose rejection" {
  let parent_ref : Ref[@ui.ViewHandle] = Ref(@ui.ViewHandle::invalid())
  let btn_ref : Ref[@ui.ViewHandle] = Ref(@ui.ViewHandle::invalid())
  let img_ref : Ref[@ui.ViewHandle] = Ref(@ui.ViewHandle::invalid())
  let ids : Array[Int32] = []
  let ctx_reorder_ok = Ref(false)

  let app = @ui.UiApp::mount(ctx => {
    let h = @ui.row(ctx)
      ..a11y(label="OrderRow")
      ..children(r => {
        ids.push(@ui.box(r)..a11y(label="I0").handle().view_id())
        btn_ref.val = @ui.static_button(r, "I1").handle()
        ids.push(btn_ref.val.view_id())
        img_ref.val = @ui.image(r, "img://i2").handle()
        ids.push(img_ref.val.view_id())
      })
      .handle()
    parent_ref.val = h
    // ViewCtx::reorder_children identity check during build
    ctx_reorder_ok.val = ctx.reorder_children(h, [ids[0], ids[1], ids[2]])
  }).unwrap()
  let host = @ui.VirtualMobileHost::new()
  assert_true(ctx_reorder_ok.val)
  assert_true(host.tick(app))

  let solves_before = app.stats().layout_solves
  let frames_before = host.accepted_frames()
  // Identity reorder returns true and does NOT dirty topology or submit a frame
  assert_true(app.reorder_children(parent_ref.val, [ids[0], ids[1], ids[2]]))
  // Duplicate IDs rejected
  assert_true(!app.reorder_children(parent_ref.val, [ids[0], ids[0], ids[2]]))
  // Leaf Button & Image handles rejected
  assert_true(!app.reorder_children(btn_ref.val, []))
  assert_true(!app.reorder_children(img_ref.val, []))
  assert_true(host.tick(app))
  assert_eq(app.stats().layout_solves, solves_before)
  assert_eq(host.accepted_frames(), frames_before)

  host.destroy()
  assert_true(app.dispose(host.text_pool()))
  // Post-dispose reorder returns false
  assert_true(!app.reorder_children(parent_ref.val, [ids[2], ids[1], ids[0]]))
  assert_true(host.text_pool().is_clean())
  assert_true(app.is_clean())
}

///|
test "SetBoxStyle pointer_events flag propagates for non-button on_pointer views and stays false without handler" {
  let plain_box_ref : Ref[@ui.ViewHandle] = Ref(@ui.ViewHandle::invalid())
  let ptr_box_ref : Ref[@ui.ViewHandle] = Ref(@ui.ViewHandle::invalid())
  let ptr_row_ref : Ref[@ui.ViewHandle] = Ref(@ui.ViewHandle::invalid())
  let ptr_scroll_ref : Ref[@ui.ViewHandle] = Ref(@ui.ViewHandle::invalid())
  let ptr_input_ref : Ref[@ui.ViewHandle] = Ref(@ui.ViewHandle::invalid())
  let plain_btn_ref : Ref[@ui.ViewHandle] = Ref(@ui.ViewHandle::invalid())
  let ptr_events : Array[String] = []

  let app = @ui.UiApp::mount(ctx => {
    @ui.column(ctx)
    ..a11y(label="PtrRoot")
    ..children(col => {
      plain_box_ref.val = @ui.box(col)
        ..style(@layout.flex_column().with_size(@layout.px(100.0), @layout.px(40.0)))
        ..a11y(label="PlainBox")
        .handle()
      ptr_box_ref.val = @ui.box(col)
        ..style(@layout.flex_column().with_size(@layout.px(100.0), @layout.px(40.0)))
        ..a11y(label="PointerBox")
        ..on_pointer(ev => {
          ptr_events.push("box:" + ev.x().to_int().to_string())
        })
        .handle()
      ptr_row_ref.val = @ui.row(col)
        ..a11y(label="PointerRow")
        ..on_pointer(_ev => ptr_events.push("row"))
        .handle()
      ptr_scroll_ref.val = @ui.scroll_view(col)
        ..a11y(label="PointerScroll")
        ..on_pointer(_ev => ptr_events.push("scroll"))
        .handle()
      ptr_input_ref.val = @ui.text_field(col)
        ..a11y(label="PointerInput")
        ..on_pointer(_ev => ptr_events.push("input"))
        .handle()
      plain_btn_ref.val = @ui.static_button(col, "PressOnly")
        ..a11y(label="PressOnlyBtn")
        ..on_press(() => ptr_events.push("press"))
        .handle()
    })
    .mount()
  }).unwrap()

  let host = @ui.VirtualMobileHost::new()
  assert_true(host.tick(app))

  assert_false(host.view(plain_box_ref.val.view_id()).unwrap().box_style.pointer_events())
  assert_false(host.view(plain_btn_ref.val.view_id()).unwrap().box_style.pointer_events())
  assert_true(host.view(ptr_box_ref.val.view_id()).unwrap().box_style.pointer_events())
  assert_true(host.view(ptr_row_ref.val.view_id()).unwrap().box_style.pointer_events())
  assert_true(host.view(ptr_scroll_ref.val.view_id()).unwrap().box_style.pointer_events())
  assert_true(host.view(ptr_input_ref.val.view_id()).unwrap().box_style.pointer_events())

  // Uplink pointer down on non-button PointerBox dispatches handler cleanly.
  assert_true(
    app.enqueue_event_bytes(
      host.encode_pointer(
        ptr_box_ref.val.view_id(),
        @ui.PointerKind::Down,
        12.0,
        24.0,
      ),
    ),
  )
  assert_true(host.tick(app))
  assert_eq(ptr_events, ["box:12"])

  host.destroy()
  assert_true(app.dispose(host.text_pool()))
  assert_true(app.is_clean())
  assert_true(host.text_pool().is_clean())
}

///|
test "7 symmetric builder bind_* methods update without relayout/remeasure and clean up on unmount" {
  let active_ref : Ref[@delta.Atom[Bool]?] = Ref(None)
  let show_ref : Ref[@delta.Atom[Bool]?] = Ref(None)
  let btn_ref : Ref[@ui.ViewHandle] = Ref(@ui.ViewHandle::invalid())
  let txt_ref : Ref[@ui.ViewHandle] = Ref(@ui.ViewHandle::invalid())
  let img_ref : Ref[@ui.ViewHandle] = Ref(@ui.ViewHandle::invalid())
  let cvs_ref : Ref[@ui.ViewHandle] = Ref(@ui.ViewHandle::invalid())
  let static_override_ref : Ref[@ui.ViewHandle] = Ref(@ui.ViewHandle::invalid())

  let app = @ui.UiApp::mount(ctx => {
    let active = ctx.atom(false)
    let show = ctx.atom(true)
    active_ref.val = Some(active)
    show_ref.val = Some(show)
    @ui.column(ctx)
    ..a11y(label="BindSymRoot")
    ..children(col => {
      col.mount_dynamic(() => show.get(), branch => {
        btn_ref.val = @ui.static_button(branch, "SymBtn")
          ..bind_opacity(() => if active.get() { 0.5 } else { 1.0 })
          ..bind_border(() => {
            if active.get() {
              (@ui.Color::rgb(220, 38, 38), 3.0)
            } else {
              (@ui.Color::rgb(100, 116, 139), 1.0)
            }
          })
          .handle()
        txt_ref.val = @ui.static_text(branch, "SymText")
          ..bind_opacity(() => if active.get() { 0.4 } else { 0.9 })
          .handle()
        img_ref.val = @ui.image(branch, "img://sym")
          ..style(
            @layout.flex_column().with_size(@layout.px(48.0), @layout.px(48.0)),
          )
          ..bind_opacity(() => if active.get() { 0.6 } else { 1.0 })
          ..bind_background(() => {
            if active.get() {
              @ui.Color::rgb(16, 185, 129)
            } else {
              @ui.Color::rgb(241, 245, 249)
            }
          })
          .handle()
        cvs_ref.val = @ui.canvas_view(branch)
          ..style(
            @layout.flex_column().with_size(@layout.px(80.0), @layout.px(60.0)),
          )
          ..bind_opacity(() => if active.get() { 0.7 } else { 1.0 })
          ..bind_border(() => {
            if active.get() {
              (@ui.Color::rgb(37, 99, 235), 2.5)
            } else {
              (@ui.Color::rgb(148, 163, 184), 0.5)
            }
          })
          .handle()
        // Static setter after bind_* must dispose prior reactive binding.
        static_override_ref.val = @ui.static_text(branch, "OverrideText")
          ..bind_opacity(() => if active.get() { 0.2 } else { 0.8 })
          ..opacity(0.65)
          .handle()
      })
    })
    .mount()
  }).unwrap()

  let host = @ui.VirtualMobileHost::new()
  assert_true(host.tick(app))

  // Check initial bound values
  let btn0 = host.view(btn_ref.val.view_id()).unwrap()
  assert_eq(btn0.box_style.opacity(), 1.0)
  assert_eq(
    btn0.box_style.border_rgba(),
    @ui.Color::rgb(100, 116, 139).to_rgba_u32(),
  )
  assert_eq(btn0.box_style.border_width(), 1.0)
  assert_eq(host.view(txt_ref.val.view_id()).unwrap().box_style.opacity(), 0.9)
  let img0 = host.view(img_ref.val.view_id()).unwrap()
  assert_eq(img0.box_style.opacity(), 1.0)
  assert_eq(
    img0.box_style.bg_rgba(),
    @ui.Color::rgb(241, 245, 249).to_rgba_u32(),
  )
  let cvs0 = host.view(cvs_ref.val.view_id()).unwrap()
  assert_eq(cvs0.box_style.opacity(), 1.0)
  assert_eq(
    cvs0.box_style.border_rgba(),
    @ui.Color::rgb(148, 163, 184).to_rgba_u32(),
  )
  assert_eq(cvs0.box_style.border_width(), 0.5)
  assert_eq(
    host.view(static_override_ref.val.view_id()).unwrap().box_style.opacity(),
    0.65,
  )

  // Toggle atom -> all 7 bound visual props update with ZERO layout solves and ZERO text measures!
  active_ref.val.unwrap().set(true)
  assert_true(host.tick(app))
  assert_eq(app.stats().last_frame_layout_solves, 0)
  assert_eq(app.stats().last_frame_text_measures, 0)
  assert_eq(app.stats().last_frame_ops, 4)

  let btn1 = host.view(btn_ref.val.view_id()).unwrap()
  assert_eq(btn1.box_style.opacity(), 0.5)
  assert_eq(
    btn1.box_style.border_rgba(),
    @ui.Color::rgb(220, 38, 38).to_rgba_u32(),
  )
  assert_eq(btn1.box_style.border_width(), 3.0)
  assert_eq(host.view(txt_ref.val.view_id()).unwrap().box_style.opacity(), 0.4)
  let img1 = host.view(img_ref.val.view_id()).unwrap()
  assert_eq(img1.box_style.opacity(), 0.6)
  assert_eq(
    img1.box_style.bg_rgba(),
    @ui.Color::rgb(16, 185, 129).to_rgba_u32(),
  )
  let cvs1 = host.view(cvs_ref.val.view_id()).unwrap()
  assert_eq(cvs1.box_style.opacity(), 0.7)
  assert_eq(
    cvs1.box_style.border_rgba(),
    @ui.Color::rgb(37, 99, 235).to_rgba_u32(),
  )
  assert_eq(cvs1.box_style.border_width(), 2.5)
  // Static override remained 0.65 (reactive binding was disposed).
  assert_eq(
    host.view(static_override_ref.val.view_id()).unwrap().box_style.opacity(),
    0.65,
  )

  // Unmount branch -> all 7 effects disposed; toggling atom afterwards produces 0 ops.
  show_ref.val.unwrap().set(false)
  assert_true(host.tick(app))
  assert_eq(app.active_view_count(), 1)
  active_ref.val.unwrap().set(false)
  assert_true(host.tick(app))
  assert_eq(app.stats().last_frame_ops, 0)
  assert_eq(app.stats().last_frame_layout_solves, 0)

  host.destroy()
  assert_true(app.dispose(host.text_pool()))
  assert_true(app.is_clean())
  assert_true(host.text_pool().is_clean())
}

///|
test "REQ-05: ViewCtx::request_frame and UiApp::set_wake_handler dispatch, clear on dispose, and ignore after dispose" {
  let wakes = Ref(0)
  let btn_ref : Ref[@ui.ViewHandle] = Ref(@ui.ViewHandle::invalid())
  let captured_ctx_wake : Ref[(() -> Unit)?] = Ref(None)
  let app = @ui.UiApp::mount(
    ctx => {
      captured_ctx_wake.val = Some(() => ctx.request_frame())
      @ui.column(ctx)
      ..children(col => {
        btn_ref.val = @ui.static_button(col, "Wake")
          ..on_press(() => col.request_frame())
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

  // Calling request_frame before handler registration is a safe no-op.
  app.request_frame()
  assert_eq(wakes.val, 0)

  // Registering wake handler does NOT inflate active_callback_slot_count().
  let slots_before = app.active_callback_slot_count()
  app.set_wake_handler(Some(() => wakes.val = wakes.val + 1))
  assert_eq(app.active_callback_slot_count(), slots_before)

  app.request_frame()
  assert_eq(wakes.val, 1)

  // Pressing the button invokes col.request_frame() -> wake handler.
  let press_ev = host.encode_press(btn_ref.val.view_id())
  assert_true(app.enqueue_event_bytes(press_ev))
  assert_true(host.tick(app))
  assert_eq(wakes.val, 2)

  // Clearing wake handler stops further wake invocations.
  app.set_wake_handler(None)
  app.request_frame()
  assert_eq(wakes.val, 2)

  // Re-register, then dispose -> wake handler must be cleared and late calls ignored.
  app.set_wake_handler(Some(() => wakes.val = wakes.val + 1))
  app.request_frame()
  assert_eq(wakes.val, 3)

  host.destroy()
  assert_true(app.dispose(host.text_pool()))
  assert_true(app.is_clean())
  assert_true(app.is_strictly_clean())
  assert_true(host.text_pool().is_clean())

  // Late request_frame & set_wake_handler after dispose must be safely ignored.
  app.request_frame()
  match captured_ctx_wake.val {
    Some(f) => f()
    None => ()
  }
  app.set_wake_handler(Some(() => wakes.val = wakes.val + 100))
  app.request_frame()
  assert_eq(wakes.val, 3)
  assert_true(app.is_clean())
}
