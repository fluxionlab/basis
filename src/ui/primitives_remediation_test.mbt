///|
test "M-01-S1 ModalDialog: two-level isolation over open BottomSheet, backdrop Press & dismissible back tx, Alert role, replace via departing_overlays, clean dispose" {
  let sheet = @ui.BottomSheetController::new()
  let modal = @ui.ModalDialogController::new()
  let modal_dismisses = Ref(0)
  let modal_commits = Ref(0)
  let m1_disposals = Ref(0)
  let m2_disposals = Ref(0)
  let base_handle : Ref[@ui.ViewHandle] = Ref(@ui.ViewHandle::invalid())
  let sheet_handle : Ref[@ui.ViewHandle] = Ref(@ui.ViewHandle::invalid())
  let modal_handle : Ref[@ui.ViewHandle] = Ref(@ui.ViewHandle::invalid())
  let app = @ui.UiApp::mount(
    ctx => {
      @ui.stack(ctx)
      ..children(sctx => {
        base_handle.val = @ui.column(sctx)
          ..a11y(label="Base Content")
          ..children(bctx => {
            @ui.static_text(bctx, "Base").a11y(label="Base Text")
          })
          .handle()
        sheet_handle.val = @ui.bottom_sheet(sctx, controller=sheet)
          ..a11y(label="Underlying Sheet")
          .handle()
        modal_handle.val = @ui.modal_dialog(sctx, controller=modal)
          ..a11y(role=@ui_wire.A11yRole::Alert, label="Top Alert Modal")
          ..on_dismiss(() => modal_dismisses.val = modal_dismisses.val + 1)
          ..on_transaction_commit(_ => modal_commits.val = modal_commits.val + 1)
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
  let base_id = base_handle.val.view_id()
  let sheet_id = sheet_handle.val.view_id()
  let modal_id = modal_handle.val.view_id()
  let mv0 = host.view(modal_id).unwrap()
  assert_eq(mv0.kind, @ui_wire.ViewKind::ModalDialog)
  assert_eq(mv0.box_style.a11y_role(), @ui_wire.A11yRole::Alert)
  assert_false(modal.is_open())

  // Open underlying BottomSheet first: base is isolated, sheet & modal are evaluated at sheet level.
  assert_true(
    sheet.open(key="sheet_p1", pctx => {
      @ui.static_text(pctx, "Sheet Page 1").a11y(label="Sheet Text")
    }),
  )
  assert_true(host.tick(app))
  assert_true(host.view(base_id).unwrap().a11y_isolated)
  assert_false(host.view(sheet_id).unwrap().a11y_isolated)
  assert_true(host.view(modal_id).unwrap().a11y_isolated)

  // Present non-dismissible modal: isolates BOTH base AND open BottomSheet!
  assert_true(
    modal.present(
      key="confirm_locked",
      dismissible=false,
      backdrop_label="Modal Overlay Backdrop",
      mctx => {
        mctx.scope().on_cleanup(() => m1_disposals.val = m1_disposals.val + 1)
        @ui.static_text(mctx, "Locked Dialog").a11y(label="Locked Text")
      },
    ),
  )
  assert_true(host.tick(app))
  assert_true(modal.is_open())
  assert_eq(modal.top_key(), "confirm_locked")
  assert_true(host.view(base_id).unwrap().a11y_isolated)
  assert_true(host.view(sheet_id).unwrap().a11y_isolated)
  assert_false(host.view(modal_id).unwrap().a11y_isolated)
  assert_false(
    host.view(modal_id).unwrap().nav_overlay_props.unwrap().sheet_open(),
  )
  assert_true(
    host.view(modal_id).unwrap().nav_overlay_props.unwrap().modal_a11y_isolate(),
  )

  // Backdrop press on dismissible=false MUST NOT close modal.
  let locked_backdrop = host
    .find_by_a11y_label("Modal Overlay Backdrop")
    .unwrap()
  assert_true(
    app.enqueue_event_bytes(host.encode_press(locked_backdrop.view_id)),
  )
  assert_true(host.tick(app))
  assert_true(modal.is_open())
  assert_eq(modal_dismisses.val, 0)

  // Back transaction (Start -> Commit) on dismissible=false MUST be rejected.
  assert_true(
    app.enqueue_event_bytes(
      host.encode_nav_transaction(
        modal_id,
        @ui_wire.NavTransactionPhase::Start,
        1,
      ),
    ),
  )
  assert_true(
    app.enqueue_event_bytes(
      host.encode_nav_transaction(
        modal_id,
        @ui_wire.NavTransactionPhase::Commit,
        1,
      ),
    ),
  )
  assert_true(host.tick(app))
  assert_true(modal.is_open())
  assert_eq(modal_commits.val, 0)
  assert_eq(modal_dismisses.val, 0)

  // Replace open modal with dismissible modal: old entry stays in departing_overlays until host accepts frame!
  assert_true(
    modal.present(
      key="confirm_open",
      dismissible=true,
      backdrop_label="Modal Overlay Backdrop",
      mctx => {
        mctx.scope().on_cleanup(() => m2_disposals.val = m2_disposals.val + 1)
        @ui.static_text(mctx, "Open Dialog").a11y(label="Open Text")
      },
    ),
  )
  assert_eq(m1_disposals.val, 0)
  assert_eq(modal.stats().unwrap().departing_count, 1)
  host.reject_next_frame()
  assert_false(host.tick(app))
  assert_eq(m1_disposals.val, 0)
  assert_eq(modal.stats().unwrap().departing_count, 1)
  assert_true(host.tick(app))
  assert_eq(m1_disposals.val, 1)
  assert_eq(modal.stats().unwrap().departing_count, 0)
  assert_eq(modal.top_key(), "confirm_open")

  // Backdrop press on dismissible=true closes modal, restores BottomSheet focus eligibility, fires on_dismiss once.
  let open_backdrop = host.find_by_a11y_label("Modal Overlay Backdrop").unwrap()
  assert_true(app.enqueue_event_bytes(host.encode_press(open_backdrop.view_id)))
  assert_true(host.tick(app))
  assert_false(modal.is_open())
  assert_eq(modal.top_key(), "")
  assert_eq(m2_disposals.val, 1)
  assert_eq(modal_dismisses.val, 1)
  assert_eq(host.view(modal_id).unwrap().focus_restore_count, 1)
  assert_false(host.view(sheet_id).unwrap().a11y_isolated)
  assert_true(host.view(base_id).unwrap().a11y_isolated)

  // Present again and dismiss via WireNavTransaction (Start -> Commit).
  assert_true(
    modal.present(key="tx_modal", dismissible=true, mctx => {
      @ui.static_text(mctx, "TX Dialog").a11y(label="TX Text")
    }),
  )
  assert_true(host.tick(app))
  assert_true(
    app.enqueue_event_bytes(
      host.encode_nav_transaction(
        modal_id,
        @ui_wire.NavTransactionPhase::Start,
        2,
      ),
    ),
  )
  assert_true(
    app.enqueue_event_bytes(
      host.encode_nav_transaction(
        modal_id,
        @ui_wire.NavTransactionPhase::Commit,
        2,
      ),
    ),
  )
  assert_true(host.tick(app))
  assert_false(modal.is_open())
  assert_eq(modal_commits.val, 1)
  assert_eq(modal_dismisses.val, 2)
  assert_eq(host.view(modal_id).unwrap().focus_restore_count, 2)

  assert_true(app.dispose(host.text_pool()))
  host.destroy()
  assert_true(app.is_strictly_clean())
  assert_eq(host.text_pool().violation_count(), 0)
  assert_eq(host.text_pool().premature_release_count(), 0)
}

///|
test "M-01-S1 NavController: pop_to_root, pop_until, replace_top, contains_key" {
  let nav = @ui.NavController::new()
  let cleanups : Array[String] = []
  let app = @ui.UiApp::mount(
    ctx => {
      @ui.navigation_stack(ctx, controller=nav, root_key="home", root=rctx => {
        @ui.static_text(rctx, "Home").a11y(label="Home")
      }).mount()
    },
    host_gen=1,
    width=390.0,
    height=844.0,
    scale=2.0,
  ).unwrap()
  let host = @ui.VirtualMobileHost::new(host_gen=1)
  assert_true(host.tick(app))
  assert_true(nav.contains_key("home"))
  assert_false(nav.contains_key("hom"))
  assert_false(nav.pop_to_root())
  assert_false(
    nav.replace_top("x", xctx => @ui.static_text(xctx, "X").a11y(label="X")),
  )

  // Push p1 -> p2 -> p3
  for k in ["p1", "p2", "p3"] {
    let key = k
    assert_true(
      nav.push(key, pctx => {
        pctx.scope().on_cleanup(() => cleanups.push(key))
        @ui.static_text(pctx, key).a11y(label=key)
      }),
    )
  }
  assert_true(host.tick(app))
  assert_eq(nav.depth(), 4)
  assert_eq(nav.top_key(), "p3")
  assert_true(nav.contains_key("p2"))
  assert_false(nav.contains_key("p2_extra"))

  // replace_top p3 -> p3b keeps p1 & p2 alive.
  assert_true(
    nav.replace_top("p3b", pctx => {
      pctx.scope().on_cleanup(() => cleanups.push("p3b"))
      @ui.static_text(pctx, "p3b").a11y(label="p3b")
    }),
  )
  assert_true(host.tick(app))
  assert_eq(nav.depth(), 4)
  assert_eq(nav.top_key(), "p3b")
  assert_false(nav.contains_key("p3"))
  assert_true(nav.contains_key("p3b"))
  assert_eq(cleanups, ["p3"])

  // pop_until top key is a no-op.
  assert_false(nav.pop_until(k => k == "p3b"))
  // pop_until p1 pops p3b and p2, keeping p1.
  assert_true(nav.pop_until(k => k == "p1"))
  assert_true(host.tick(app))
  assert_eq(nav.depth(), 2)
  assert_eq(nav.top_key(), "p1")
  assert_eq(cleanups, ["p3", "p3b", "p2"])

  // Push p4 -> p5 then pop_to_root clears back to home.
  assert_true(
    nav.push("p4", pctx => {
      pctx.scope().on_cleanup(() => cleanups.push("p4"))
      @ui.static_text(pctx, "p4").a11y(label="p4")
    }),
  )
  assert_true(
    nav.push("p5", pctx => {
      pctx.scope().on_cleanup(() => cleanups.push("p5"))
      @ui.static_text(pctx, "p5").a11y(label="p5")
    }),
  )
  assert_true(host.tick(app))
  assert_eq(nav.depth(), 4)
  assert_true(nav.pop_to_root())
  assert_true(host.tick(app))
  assert_eq(nav.depth(), 1)
  assert_eq(nav.top_key(), "home")
  assert_eq(cleanups, ["p3", "p3b", "p2", "p5", "p4", "p1"])

  assert_true(app.dispose(host.text_pool()))
  host.destroy()
  assert_true(app.is_strictly_clean())
  assert_eq(host.text_pool().violation_count(), 0)
  assert_eq(host.text_pool().premature_release_count(), 0)
}

///|
test "M-01-S1 BottomSheetController multi-page stack: Display::None lower pages, a11y_isolated, pop vs full-stack dismiss/Commit single on_dismiss, FourPartyTextPool" {
  let sheet = @ui.BottomSheetController::new()
  let sheet_handle : Ref[@ui.ViewHandle] = Ref(@ui.ViewHandle::invalid())
  let dismissals = Ref(0)
  let commits = Ref(0)
  let cleanups : Array[String] = []
  let app = @ui.UiApp::mount(
    ctx => {
      sheet_handle.val = @ui.bottom_sheet(ctx, controller=sheet)
        ..a11y(label="MultiPage Sheet")
        ..on_dismiss(() => dismissals.val = dismissals.val + 1)
        ..on_transaction_commit(_ => commits.val = commits.val + 1)
        .handle()
    },
    host_gen=1,
    width=390.0,
    height=844.0,
    scale=2.0,
  ).unwrap()
  let host = @ui.VirtualMobileHost::new(host_gen=1)
  assert_true(host.tick(app))
  let sid = sheet_handle.val.view_id()
  assert_eq(sheet.depth(), 0)
  assert_eq(sheet.top_key(), "")

  // Push root page -> subpage 1 -> subpage 2.
  assert_true(
    sheet.push("root", pctx => {
      pctx.scope().on_cleanup(() => cleanups.push("root"))
      @ui.static_text(pctx, "Sheet Root").a11y(label="Sheet Root")
    }),
  )
  assert_true(
    sheet.push("sub1", pctx => {
      pctx.scope().on_cleanup(() => cleanups.push("sub1"))
      @ui.static_text(pctx, "Sheet Sub1").a11y(label="Sheet Sub1")
    }),
  )
  assert_true(
    sheet.push("sub2", pctx => {
      pctx.scope().on_cleanup(() => cleanups.push("sub2"))
      @ui.static_text(pctx, "Sheet Sub2").a11y(label="Sheet Sub2")
    }),
  )
  assert_true(host.tick(app))
  assert_true(sheet.is_open())
  assert_eq(sheet.depth(), 3)
  assert_eq(sheet.top_key(), "sub2")
  assert_eq(dismissals.val, 0)

  // Verify suspended lower pages are Display::None (zero geometry box) and a11y_isolated!
  let sv = host.view(sid).unwrap()
  assert_eq(sv.children.length(), 3)
  let w0 = host.view(sv.children[0]).unwrap()
  let w1 = host.view(sv.children[1]).unwrap()
  let w2 = host.view(sv.children[2]).unwrap()
  assert_true(w0.a11y_isolated)
  assert_true(w1.a11y_isolated)
  assert_false(w2.a11y_isolated)
  assert_eq(w0.rect.height(), 0.0)
  assert_eq(w1.rect.height(), 0.0)
  assert_true(w2.rect.height() > 0.0)

  // replace_top sub2 -> sub2b does not fire on_dismiss.
  assert_true(
    sheet.replace_top("sub2b", pctx => {
      pctx.scope().on_cleanup(() => cleanups.push("sub2b"))
      @ui.static_text(pctx, "Sheet Sub2b").a11y(label="Sheet Sub2b")
    }),
  )
  assert_true(host.tick(app))
  assert_eq(sheet.depth(), 3)
  assert_eq(sheet.top_key(), "sub2b")
  assert_eq(dismissals.val, 0)
  assert_eq(cleanups, ["sub2"])

  // pop(depth > 1) pops only top, restores sub1 to visible & reachable, does NOT fire on_dismiss!
  assert_true(sheet.pop())
  assert_true(host.tick(app))
  assert_true(sheet.is_open())
  assert_eq(sheet.depth(), 2)
  assert_eq(sheet.top_key(), "sub1")
  assert_eq(dismissals.val, 0)
  assert_eq(cleanups, ["sub2", "sub2b"])
  let sv_after_pop = host.view(sid).unwrap()
  assert_true(host.view(sv_after_pop.children[0]).unwrap().a11y_isolated)
  assert_false(host.view(sv_after_pop.children[1]).unwrap().a11y_isolated)
  assert_true(host.view(sv_after_pop.children[1]).unwrap().rect.height() > 0.0)

  // pop_to_root returns to root without closing.
  assert_true(sheet.pop_to_root())
  assert_true(host.tick(app))
  assert_true(sheet.is_open())
  assert_eq(sheet.depth(), 1)
  assert_eq(sheet.top_key(), "root")
  assert_eq(dismissals.val, 0)
  assert_false(sheet.pop_to_root())

  // Push two more pages, then gesture Commit MUST recycle ALL 3 pages in reverse order
  // and wait for host frame acceptance before disposing, firing on_dismiss EXACTLY ONCE!
  assert_true(
    sheet.push("g1", pctx => {
      pctx.scope().on_cleanup(() => cleanups.push("g1"))
      @ui.static_text(pctx, "G1").a11y(label="G1")
    }),
  )
  assert_true(
    sheet.push("g2", pctx => {
      pctx.scope().on_cleanup(() => cleanups.push("g2"))
      @ui.static_text(pctx, "G2").a11y(label="G2")
    }),
  )
  assert_true(host.tick(app))
  assert_eq(sheet.depth(), 3)
  let before_commit = cleanups.length()
  assert_true(
    app.enqueue_event_bytes(
      host.encode_nav_transaction(sid, @ui_wire.NavTransactionPhase::Start, 1),
    ),
  )
  assert_true(
    app.enqueue_event_bytes(
      host.encode_nav_transaction(sid, @ui_wire.NavTransactionPhase::Commit, 1),
    ),
  )
  host.reject_next_frame()
  assert_false(host.tick(app))
  // Rejected frame: NO departing scope disposed yet!
  assert_eq(cleanups.length(), before_commit)
  assert_eq(sheet.stats().unwrap().departing_count, 3)
  assert_eq(dismissals.val, 1)
  assert_eq(commits.val, 1)
  assert_true(host.tick(app))
  assert_false(sheet.is_open())
  assert_eq(sheet.depth(), 0)
  assert_eq(sheet.stats().unwrap().departing_count, 0)
  assert_eq(cleanups, ["sub2", "sub2b", "sub1", "g2", "g1", "root"])

  // Test programmatic dismiss() on depth 2 also recycles full stack once.
  assert_true(
    sheet.push("d1", pctx => {
      pctx.scope().on_cleanup(() => cleanups.push("d1"))
      @ui.static_text(pctx, "D1").a11y(label="D1")
    }),
  )
  assert_true(
    sheet.push("d2", pctx => {
      pctx.scope().on_cleanup(() => cleanups.push("d2"))
      @ui.static_text(pctx, "D2").a11y(label="D2")
    }),
  )
  assert_true(host.tick(app))
  assert_true(sheet.dismiss())
  assert_true(host.tick(app))
  assert_false(sheet.is_open())
  assert_eq(dismissals.val, 2)
  assert_eq(cleanups, ["sub2", "sub2b", "sub1", "g2", "g1", "root", "d2", "d1"])

  assert_true(app.dispose(host.text_pool()))
  host.destroy()
  assert_true(app.is_strictly_clean())
  assert_eq(host.text_pool().violation_count(), 0)
  assert_eq(host.text_pool().premature_release_count(), 0)
}

///|
test "M-01-S1 ViewCtx::mount_keyed: None->Some, same key zero rebuild, key switch dispose-before-mount, None recycle" {
  let key_atom : Ref[@delta.Atom[String?]?] = Ref(None)
  let seq_events : Array[String] = []
  let app = @ui.UiApp::mount(
    ctx => {
      let ka : @delta.Atom[String?] = ctx.atom(None)
      key_atom.val = Some(ka)
      ctx.mount_keyed(() => ka.get(), (k, kctx) => {
        seq_events.push("mount:\{k}")
        kctx.scope().on_cleanup(() => seq_events.push("dispose:\{k}"))
        @ui.static_text(kctx, "Key=\{k}").a11y(label="Keyed:\{k}")
      })
    },
    host_gen=1,
    width=390.0,
    height=844.0,
    scale=2.0,
  ).unwrap()
  let host = @ui.VirtualMobileHost::new(host_gen=1)
  assert_true(host.tick(app))
  assert_eq(seq_events, [])
  let ka = key_atom.val.unwrap()

  // None -> Some("a")
  ka.set(Some("a"))
  assert_true(host.tick(app))
  assert_eq(seq_events, ["mount:a"])
  assert_true(host.find_by_a11y_label("Keyed:a") is Some(_))

  // Some("a") -> Some("a"): zero rebuild, zero dispose
  ka.set(Some("a"))
  assert_true(host.tick(app))
  assert_eq(seq_events, ["mount:a"])

  // Some("a") -> Some("b"): disposes "a" BEFORE mounting "b"
  ka.set(Some("b"))
  assert_true(host.tick(app))
  assert_eq(seq_events, ["mount:a", "dispose:a", "mount:b"])
  assert_true(host.find_by_a11y_label("Keyed:a") is None)
  assert_true(host.find_by_a11y_label("Keyed:b") is Some(_))

  // Some("b") -> None: clean recycle
  ka.set(None)
  assert_true(host.tick(app))
  assert_eq(seq_events, ["mount:a", "dispose:a", "mount:b", "dispose:b"])
  assert_true(host.find_by_a11y_label("Keyed:b") is None)

  assert_true(app.dispose(host.text_pool()))
  host.destroy()
  assert_true(app.is_strictly_clean())
  assert_eq(host.text_pool().violation_count(), 0)
  assert_eq(host.text_pool().premature_release_count(), 0)
}

///|
test "M-01-S1 WakingQueueScheduler five-phase auto-wake & L-08 no spurious topology_dirty on departing cleanup" {
  let wakes = Ref(0)
  let count_atom : Ref[@delta.Atom[Int32]?] = Ref(None)
  let cleanup_flag_atom : Ref[@delta.Atom[Int32]?] = Ref(None)
  let nav = @ui.NavController::new()
  let app = @ui.UiApp::mount(
    ctx => {
      let ca = ctx.atom(0)
      let fa = ctx.atom(0)
      count_atom.val = Some(ca)
      cleanup_flag_atom.val = Some(fa)
      @ui.navigation_stack(ctx, controller=nav, root_key="home", root=rctx => {
        @ui.text(rctx, () => "c=\{ca.get()}|f=\{fa.get()}").a11y(label="Status")
      }).mount()
    },
    host_gen=1,
    width=390.0,
    height=844.0,
    scale=2.0,
  ).unwrap()
  app.set_wake_handler(Some(() => wakes.val = wakes.val + 1))
  let host = @ui.VirtualMobileHost::new(host_gen=1)

  // Phase 1: mount produces 0 wakes.
  assert_eq(wakes.val, 0)
  assert_true(host.tick(app))
  assert_eq(wakes.val, 0)

  // Phase 2: multiple out-of-frame mutations coalesce to EXACTLY 1 wake.
  let ca = count_atom.val.unwrap()
  let fa = cleanup_flag_atom.val.unwrap()
  ca.set(1)
  ca.set(2)
  ca.set(3)
  assert_eq(wakes.val, 1)
  assert_true(host.tick(app))
  assert_eq(
    host
    .text_pool()
    .text_of(
      host.find_by_a11y_label("Status").unwrap().shaped_text
      .unwrap()
      .shaped_text_id(),
    ),
    Some("c=3|f=0"),
  )

  // Phase 3: reconnect suppresses extra wakes (0 extra wakes).
  assert_true(app.reconnect(2, 390.0, 844.0, 2.0, host.text_pool()))
  assert_eq(wakes.val, 1)
  let host2 = @ui.VirtualMobileHost::new(host_gen=2)
  assert_true(host2.tick(app))
  assert_eq(wakes.val, 1)

  // Phase 4a (L-08): departing view own cleanup does NOT leave spurious topology_dirty -> next flush emits 0 ops!
  assert_true(
    nav.push("plain", pctx => @ui.static_text(pctx, "Plain").a11y(label="Plain")),
  )
  assert_eq(wakes.val, 2)
  assert_true(host2.tick(app))
  assert_true(nav.pop())
  assert_eq(wakes.val, 3)
  assert_true(host2.tick(app))
  // Immediately follow up tick without any mutation: MUST emit 0 ops (no spurious topology_dirty!).
  assert_true(host2.tick(app))
  assert_eq(app.stats().last_frame_ops, 0)
  assert_eq(wakes.val, 3)

  // Phase 4b (L-03): departing user on_cleanup mutating an Atom triggers a follow-up wake AND delivers new text!
  assert_true(
    nav.push("writer", pctx => {
      pctx.scope().on_cleanup(() => fa.set(42))
      @ui.static_text(pctx, "Writer").a11y(label="Writer")
    }),
  )
  assert_eq(wakes.val, 4)
  assert_true(host2.tick(app))
  assert_true(nav.pop())
  assert_eq(wakes.val, 5)
  assert_true(host2.tick(app))
  // on_frame_accepted() ran after clearing本帧 suppression, so fa.set(42) woke the host!
  assert_eq(wakes.val, 6)
  assert_true(host2.tick(app))
  assert_eq(
    host2
    .text_pool()
    .text_of(
      host2.find_by_a11y_label("Status").unwrap().shaped_text
      .unwrap()
      .shaped_text_id(),
    ),
    Some("c=3|f=42"),
  )

  // Phase 5: dispose clears wake_handler and silences late mutations.
  assert_true(app.dispose(host2.text_pool()))
  host2.destroy()
  ca.set(99)
  assert_eq(wakes.val, 6)
  assert_true(app.is_strictly_clean())
  assert_eq(host2.text_pool().violation_count(), 0)
  assert_eq(host2.text_pool().premature_release_count(), 0)
}

///|
test "M-01-S1 DEF-01 regression: NavController::contains_key reactively updates on replace_top and same-depth batch middle-page swap" {
  let nav = @ui.NavController::new()
  let rt_ref : Ref[@delta.Runtime?] = Ref(None)
  let app = @ui.UiApp::mount(
    ctx => {
      rt_ref.val = Some(ctx.runtime())
      @ui.column(ctx)
      ..children(cctx => {
        @ui.navigation_stack(cctx, controller=nav, root_key="home", root=rctx => {
          @ui.static_text(rctx, "Home").a11y(label="Home")
        }).mount()
        @ui.text(cctx, () => {
          "mid_old=\{nav.contains_key("mid_old")}|mid_new=\{nav.contains_key("mid_new")}|p1=\{nav.contains_key("p1")}|p1b=\{nav.contains_key("p1b")}"
        }).a11y(label="ContainsProbe")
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
  let read_probe = () => {
    host
    .text_pool()
    .text_of(
      host.find_by_a11y_label("ContainsProbe").unwrap().shaped_text
      .unwrap()
      .shaped_text_id(),
    )
  }
  assert_eq(
    read_probe(),
    Some("mid_old=false|mid_new=false|p1=false|p1b=false"),
  )

  // Push p1 -> replace_top p1b (same depth = 2).
  assert_true(
    nav.push("p1", pctx => @ui.static_text(pctx, "P1").a11y(label="P1")),
  )
  assert_true(host.tick(app))
  assert_eq(read_probe(), Some("mid_old=false|mid_new=false|p1=true|p1b=false"))
  assert_true(
    nav.replace_top("p1b", pctx => {
      @ui.static_text(pctx, "P1B").a11y(label="P1B")
    }),
  )
  assert_true(host.tick(app))
  assert_eq(nav.depth(), 2)
  assert_eq(read_probe(), Some("mid_old=false|mid_new=false|p1=false|p1b=true"))

  // Push mid_old -> top_same (depth = 4), then in one rt.batch swap ONLY middle page
  // keeping BOTH depth (= 4) AND top_key (= "top_same") identical!
  assert_true(
    nav.push("mid_old", pctx => {
      @ui.static_text(pctx, "MidOld").a11y(label="MidOld")
    }),
  )
  assert_true(
    nav.push("top_same", pctx => {
      @ui.static_text(pctx, "TopSame").a11y(label="TopSame")
    }),
  )
  assert_true(host.tick(app))
  assert_eq(nav.depth(), 4)
  assert_eq(read_probe(), Some("mid_old=true|mid_new=false|p1=false|p1b=true"))
  let rt = rt_ref.val.unwrap()
  rt.batch(() => {
    assert_true(nav.pop())
    assert_true(nav.pop())
    assert_true(
      nav.push("mid_new", pctx => {
        @ui.static_text(pctx, "MidNew").a11y(label="MidNew")
      }),
    )
    assert_true(
      nav.push("top_same", pctx => {
        @ui.static_text(pctx, "TopSame2").a11y(label="TopSame2")
      }),
    )
  })
  assert_true(host.tick(app))
  assert_eq(nav.depth(), 4)
  assert_eq(nav.top_key(), "top_same")
  assert_eq(read_probe(), Some("mid_old=false|mid_new=true|p1=false|p1b=true"))

  assert_true(app.dispose(host.text_pool()))
  host.destroy()
  assert_true(app.is_strictly_clean())
  assert_eq(host.text_pool().violation_count(), 0)
  assert_eq(host.text_pool().premature_release_count(), 0)
}

///|
test "M-01-S1 DEF-02 regression: wake_pending never latches across None->Some handler, detach/reattach, or rejected flush" {
  let wakes = Ref(0)
  let count_atom : Ref[@delta.Atom[Int32]?] = Ref(None)
  let app = @ui.UiApp::mount(
    ctx => {
      let ca = ctx.atom(0)
      count_atom.val = Some(ca)
      @ui.text(ctx, () => "n=\{ca.get()}").a11y(label="WakeVal")
    },
    host_gen=1,
    width=390.0,
    height=844.0,
    scale=2.0,
  ).unwrap()
  let host = @ui.VirtualMobileHost::new(host_gen=1)
  let ca = count_atom.val.unwrap()

  // Path 1: dirty mutation while wake_handler is None, then register handler -> subsequent mutation MUST wake!
  ca.set(1)
  app.set_wake_handler(Some(() => wakes.val = wakes.val + 1))
  ca.set(2)
  assert_eq(wakes.val, 1)
  // Multiple mutations before flush still coalesce to 1 wake.
  ca.set(3)
  assert_eq(wakes.val, 1)
  assert_true(host.tick(app))
  assert_eq(
    host
    .text_pool()
    .text_of(
      host.find_by_a11y_label("WakeVal").unwrap().shaped_text
      .unwrap()
      .shaped_text_id(),
    ),
    Some("n=3"),
  )

  // Path 2: detach handler (None), mutate dirty, reattach handler (Some) -> subsequent mutation MUST wake!
  app.set_wake_handler(None)
  ca.set(4)
  assert_eq(wakes.val, 1)
  app.set_wake_handler(Some(() => wakes.val = wakes.val + 1))
  ca.set(5)
  assert_eq(wakes.val, 2)
  assert_true(host.tick(app))

  // Path 3: wake fires, host calls flush but submit rejects frame -> subsequent mutation MUST wake again!
  ca.set(6)
  assert_eq(wakes.val, 3)
  host.reject_next_frame()
  assert_false(host.tick(app))
  ca.set(7)
  assert_eq(wakes.val, 4)
  assert_true(host.tick(app))
  assert_eq(
    host
    .text_pool()
    .text_of(
      host.find_by_a11y_label("WakeVal").unwrap().shaped_text
      .unwrap()
      .shaped_text_id(),
    ),
    Some("n=7"),
  )

  // Path 4: detach after an unconsumed wake, reattach fresh handler -> next mutation wakes new handler!
  ca.set(8)
  assert_eq(wakes.val, 5)
  let wakes2 = Ref(0)
  app.set_wake_handler(None)
  app.set_wake_handler(Some(() => wakes2.val = wakes2.val + 1))
  ca.set(9)
  assert_eq(wakes2.val, 1)
  assert_true(host.tick(app))

  assert_true(app.dispose(host.text_pool()))
  host.destroy()
  assert_true(app.is_strictly_clean())
  assert_eq(host.text_pool().violation_count(), 0)
  assert_eq(host.text_pool().premature_release_count(), 0)
}

///|
test "M-01-S2 DEF-03 regression: ModalDialog backdrop real Box touch (PointerDown+PointerUp) dismisses when dismissible, ignores cancel and dismissible=false" {
  let modal = @ui.ModalDialogController::new()
  let dismiss_count = Ref(0)
  let app = @ui.UiApp::mount(
    ctx => {
      @ui.stack(ctx)
      ..children(sctx => {
        @ui.static_text(sctx, "Base").a11y(label="Base")
        @ui.modal_dialog(sctx, controller=modal)
        ..a11y(role=@ui_wire.A11yRole::Dialog, label="Touch Modal")
        ..on_dismiss(() => dismiss_count.val = dismiss_count.val + 1)
        .mount()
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

  // 1. Non-dismissible modal: real Box touch (PointerDown + PointerUp) intercepts hits but MUST NOT close.
  assert_true(
    modal.present(
      key="locked",
      dismissible=false,
      backdrop_label="Modal Overlay Backdrop",
      mctx => @ui.static_text(mctx, "Locked").a11y(label="Locked"),
    ),
  )
  assert_true(host.tick(app))
  let locked_backdrop = host
    .find_by_a11y_label("Modal Overlay Backdrop")
    .unwrap()
  assert_eq(locked_backdrop.kind, @ui_wire.ViewKind::Box)
  assert_true(locked_backdrop.box_style.pointer_events())
  assert_true(
    app.enqueue_event_bytes(
      host.encode_pointer(
        locked_backdrop.view_id,
        @ui.PointerKind::Down,
        12.0,
        12.0,
      ),
    ),
  )
  assert_true(
    app.enqueue_event_bytes(
      host.encode_pointer(
        locked_backdrop.view_id,
        @ui.PointerKind::Up,
        12.0,
        12.0,
      ),
    ),
  )
  assert_true(host.tick(app))
  assert_true(modal.is_open())
  assert_eq(dismiss_count.val, 0)

  // 2. Dismissible modal: PointerDown -> PointerCancel -> PointerUp must NOT dismiss.
  assert_true(
    modal.present(
      key="open_touch",
      dismissible=true,
      backdrop_label="Modal Overlay Backdrop",
      mctx => @ui.static_text(mctx, "Open").a11y(label="Open"),
    ),
  )
  assert_true(host.tick(app))
  let open_backdrop = host.find_by_a11y_label("Modal Overlay Backdrop").unwrap()
  assert_eq(open_backdrop.kind, @ui_wire.ViewKind::Box)
  assert_true(open_backdrop.box_style.pointer_events())
  assert_true(
    app.enqueue_event_bytes(
      host.encode_pointer(
        open_backdrop.view_id,
        @ui.PointerKind::Down,
        12.0,
        12.0,
      ),
    ),
  )
  assert_true(
    app.enqueue_event_bytes(
      host.encode_pointer(
        open_backdrop.view_id,
        @ui.PointerKind::Cancel,
        12.0,
        12.0,
      ),
    ),
  )
  assert_true(
    app.enqueue_event_bytes(
      host.encode_pointer(
        open_backdrop.view_id,
        @ui.PointerKind::Up,
        12.0,
        12.0,
      ),
    ),
  )
  assert_true(host.tick(app))
  assert_true(modal.is_open())
  assert_eq(dismiss_count.val, 0)

  // 3. Dismissible modal: real Box touch (PointerDown + PointerUp) MUST close and fire on_dismiss once!
  assert_true(
    app.enqueue_event_bytes(
      host.encode_pointer(
        open_backdrop.view_id,
        @ui.PointerKind::Down,
        16.0,
        16.0,
      ),
    ),
  )
  assert_true(
    app.enqueue_event_bytes(
      host.encode_pointer(
        open_backdrop.view_id,
        @ui.PointerKind::Up,
        16.0,
        16.0,
      ),
    ),
  )
  assert_true(host.tick(app))
  assert_false(modal.is_open())
  assert_eq(dismiss_count.val, 1)

  assert_true(app.dispose(host.text_pool()))
  host.destroy()
  assert_true(app.is_strictly_clean())
  assert_eq(host.text_pool().violation_count(), 0)
  assert_eq(host.text_pool().premature_release_count(), 0)
}

///|
test "M-01-S2 DEF-05 regression: canvas_pointer never triggers spurious wake or latches wake_pending across subsequent out-of-frame updates" {
  let wakes = Ref(0)
  let suppress_host_wake = Ref(false)
  let canvas_handle : Ref[@ui.ViewHandle] = Ref(@ui.ViewHandle::invalid())
  let ext_atom : Ref[@delta.Atom[Int32]?] = Ref(None)
  let drag_atom : Ref[@delta.Atom[Int32]?] = Ref(None)
  let app = @ui.UiApp::mount(
    ctx => {
      let ea = ctx.atom(0)
      let da = ctx.atom(0)
      ext_atom.val = Some(ea)
      drag_atom.val = Some(da)
      @ui.column(ctx)
      ..children(cctx => {
        @ui.text(cctx, () => "ext=\{ea.get()} drag=\{da.get()}").a11y(
          label="WakeStatus",
        )
        canvas_handle.val = @ui.canvas_view(cctx)
          ..style(
            @layout.flex_column().with_size(
              @layout.px(200.0),
              @layout.px(200.0),
            ),
          )
          ..on_pointer(pctx => {
            pctx.consume()
            da.set(da.peek() + 1)
            pctx.mark_dirty()
          })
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
  app.set_wake_handler(
    Some(() => if !suppress_host_wake.val { wakes.val = wakes.val + 1 }),
  )

  // Simulate manual replay mode (!autoFlushInteractiveEvents) during canvas_pointer.
  suppress_host_wake.val = true
  let down_flags = app.canvas_pointer(
    1,
    canvas_handle.val,
    1,
    @ui.CanvasPointerKind::Down,
    20.0,
    20.0,
  )
  let up_flags = app.canvas_pointer(
    1,
    canvas_handle.val,
    1,
    @ui.CanvasPointerKind::Up,
    24.0,
    24.0,
  )
  suppress_host_wake.val = false
  assert_true(down_flags >= 0)
  assert_true(up_flags >= 0)
  // canvas_pointer itself must NOT trigger spurious out-of-frame wake even if host does not suppress.
  let down2 = app.canvas_pointer(
    1,
    canvas_handle.val,
    2,
    @ui.CanvasPointerKind::Down,
    30.0,
    30.0,
  )
  let up2 = app.canvas_pointer(
    1,
    canvas_handle.val,
    2,
    @ui.CanvasPointerKind::Up,
    32.0,
    32.0,
  )
  assert_true(down2 >= 0)
  assert_true(up2 >= 0)
  assert_eq(wakes.val, 0)

  // Without calling manual tick/flush, a subsequent out-of-frame Atom update MUST fire wake_handler!
  ext_atom.val.unwrap().set(1)
  assert_eq(wakes.val, 1)

  // Flushing drains both the canvas drag updates and the external Atom update cleanly.
  assert_true(host.tick(app))
  assert_eq(
    host
    .text_pool()
    .text_of(
      host.find_by_a11y_label("WakeStatus").unwrap().shaped_text
      .unwrap()
      .shaped_text_id(),
    ),
    Some("ext=1 drag=4"),
  )

  assert_true(app.dispose(host.text_pool()))
  host.destroy()
  assert_true(app.is_strictly_clean())
  assert_eq(host.text_pool().violation_count(), 0)
  assert_eq(host.text_pool().premature_release_count(), 0)
}
