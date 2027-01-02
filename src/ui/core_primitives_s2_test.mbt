///|
/// Non-`Eq` payload type confirming `ViewCtx::for_each` does not require `T : Eq`.
priv struct FeItem {
  id : Int32
  label : String
}

///|
fn count_ops_of_kind(
  ops : Array[@ui_wire.DownlinkOp],
  pred : (@ui_wire.DownlinkOp) -> Bool,
) -> Int32 {
  let mut n = 0
  for op in ops {
    if pred(op) {
      n = n + 1
    }
  }
  n
}

///|
test "M-01 S-1.2 ViewCtx::for_each: non-Eq T, dedupe, head/tail/middle/reverse/clear/refill, minimal ops, state & view_id preservation, mixed static siblings" {
  let host = @ui.VirtualMobileHost::new()
  let items_ref : Ref[Array[FeItem]] = Ref([
    { id: 1, label: "A1", },
    { id: 2, label: "B1", },
    { id: 3, label: "C1", },
    { id: 2, label: "B_DUP", },
  ])
  let items_ver : Ref[@delta.Atom[Int32]?] = Ref(None)
  let local_counters : Map[Int32, @delta.Atom[Int32]] = Map([])
  let mount_counts : Map[Int32, Int32] = Map([])
  let dispose_counts : Map[Int32, Int32] = Map([])
  let parent_handle : Ref[@ui.ViewHandle] = Ref(@ui.ViewHandle::invalid())

  let app = @ui.UiApp::mount(
    ctx => {
      let ver = ctx.atom(0)
      items_ver.val = Some(ver)
      parent_handle.val = @ui.column(ctx)
        ..test_id("fe.parent")
        ..children(col => {
          @ui.static_text(col, "HEADER")
          ..test_id("fe.header")
          ..style(@layout.BoxStyle::default().with_height(@layout.px(20.0)))
          .mount()
          col.for_each(
            () => {
              ignore(ver.get())
              items_ref.val
            },
            key_of=it => it.id,
            render=(ic, k, get_item) => {
              mount_counts[k] = mount_counts.get(k).unwrap_or(0) + 1
              let item_cnt = ic.atom(0)
              local_counters[k] = item_cnt
              ic
              .scope()
              .on_cleanup(() => {
                dispose_counts[k] = dispose_counts.get(k).unwrap_or(0) + 1
              })
              @ui.text(ic, () => {
                let it = get_item()
                "\{it.label}#\{item_cnt.get()}"
              })
              ..test_id("fe.item.\{k}")
              ..style(@layout.BoxStyle::default().with_height(@layout.px(30.0)))
              .mount()
            },
          )
          @ui.static_text(col, "FOOTER")
          ..test_id("fe.footer")
          ..style(@layout.BoxStyle::default().with_height(@layout.px(20.0)))
          .mount()
        })
        .handle()
    },
    width=320.0,
    height=640.0,
  ).unwrap()

  assert_true(host.tick(app))
  let set_items : (Array[FeItem]) -> Unit = next => {
    items_ref.val = next
    let v = items_ver.val.unwrap()
    v.set(v.peek() + 1)
  }
  let parent_id = parent_handle.val.view_id()
  let pv = host.view(parent_id).unwrap()
  // Duplicate key 2 dropped, first occurrence "B1" kept; static HEADER/FOOTER intact.
  let h_vid = host.find_by_test_id("fe.header").unwrap().view_id
  let f_vid = host.find_by_test_id("fe.footer").unwrap().view_id
  let v1 = host.find_by_test_id("fe.item.1").unwrap().view_id
  let v2 = host.find_by_test_id("fe.item.2").unwrap().view_id
  let v3 = host.find_by_test_id("fe.item.3").unwrap().view_id
  assert_eq(pv.children, [h_vid, v1, v2, v3, f_vid])
  assert_eq(host.view(v2).unwrap().shaped_text.unwrap().text(), "B1#0")
  assert_eq(mount_counts.get(2).unwrap_or(0), 1)
  // Layout y coordinates follow exact flattened order: 0, 20, 50, 80, 110.
  assert_eq(host.view(h_vid).unwrap().rect.y(), 0.0)
  assert_eq(host.view(v1).unwrap().rect.y(), 20.0)
  assert_eq(host.view(v2).unwrap().rect.y(), 50.0)
  assert_eq(host.view(v3).unwrap().rect.y(), 80.0)
  assert_eq(host.view(f_vid).unwrap().rect.y(), 110.0)

  // Increment local state on item 2 and verify surviving in-place refresh + head insert + tail append.
  local_counters.get(2).unwrap().set(7)
  set_items([
    { id: 0, label: "HEAD", },
    { id: 1, label: "A2", },
    { id: 2, label: "B2", },
    { id: 3, label: "C2", },
    { id: 4, label: "TAIL", },
  ])
  assert_true(host.tick(app))
  let ops1 = host.last_ops()
  assert_eq(count_ops_of_kind(ops1, op => op is RemoveChild(..)), 0)
  assert_eq(count_ops_of_kind(ops1, op => op is DestroyView(..)), 0)
  assert_eq(count_ops_of_kind(ops1, op => op is InsertChild(..)), 2)
  let v0 = host.find_by_test_id("fe.item.0").unwrap().view_id
  let v4 = host.find_by_test_id("fe.item.4").unwrap().view_id
  // Surviving view_ids and local reactive state preserved!
  assert_eq(host.find_by_test_id("fe.item.1").unwrap().view_id, v1)
  assert_eq(host.find_by_test_id("fe.item.2").unwrap().view_id, v2)
  assert_eq(host.find_by_test_id("fe.item.3").unwrap().view_id, v3)
  assert_eq(host.view(v2).unwrap().shaped_text.unwrap().text(), "B2#7")
  assert_eq(mount_counts.get(1).unwrap_or(0), 1)
  assert_eq(mount_counts.get(2).unwrap_or(0), 1)
  assert_eq(mount_counts.get(3).unwrap_or(0), 1)
  assert_eq(host.view(parent_id).unwrap().children, [
    h_vid, v0, v1, v2, v3, v4, f_vid,
  ])
  assert_eq(host.view(v0).unwrap().rect.y(), 20.0)
  assert_eq(host.view(v1).unwrap().rect.y(), 50.0)
  assert_eq(host.view(v2).unwrap().rect.y(), 80.0)
  assert_eq(host.view(v3).unwrap().rect.y(), 110.0)
  assert_eq(host.view(v4).unwrap().rect.y(), 140.0)
  assert_eq(host.view(f_vid).unwrap().rect.y(), 170.0)

  // Reverse reorder: pure ReorderChildren, zero Insert/Remove/Destroy!
  set_items([
    { id: 4, label: "TAIL_R", },
    { id: 3, label: "C_R", },
    { id: 2, label: "B_R", },
    { id: 1, label: "A_R", },
    { id: 0, label: "HEAD_R", },
  ])
  assert_true(host.tick(app))
  let ops2 = host.last_ops()
  assert_eq(count_ops_of_kind(ops2, op => op is InsertChild(..)), 0)
  assert_eq(count_ops_of_kind(ops2, op => op is RemoveChild(..)), 0)
  assert_eq(count_ops_of_kind(ops2, op => op is DestroyView(..)), 0)
  assert_eq(count_ops_of_kind(ops2, op => op is ReorderChildren(..)), 1)
  assert_eq(host.view(parent_id).unwrap().children, [
    h_vid, v4, v3, v2, v1, v0, f_vid,
  ])
  assert_eq(host.view(v4).unwrap().rect.y(), 20.0)
  assert_eq(host.view(v0).unwrap().rect.y(), 140.0)
  assert_eq(host.view(f_vid).unwrap().rect.y(), 170.0)
  assert_eq(host.view(v2).unwrap().shaped_text.unwrap().text(), "B_R#7")

  // Middle deletion: removes key 2 only, disposes its OwnerScope exactly once.
  set_items([
    { id: 4, label: "TAIL_R", },
    { id: 3, label: "C_R", },
    { id: 1, label: "A_R", },
    { id: 0, label: "HEAD_R", },
  ])
  assert_true(host.tick(app))
  let ops3 = host.last_ops()
  assert_eq(count_ops_of_kind(ops3, op => op is RemoveChild(..)), 1)
  assert_eq(count_ops_of_kind(ops3, op => op is DestroyView(..)), 1)
  assert_eq(count_ops_of_kind(ops3, op => op is InsertChild(..)), 0)
  assert_eq(dispose_counts.get(2).unwrap_or(0), 1)
  assert_eq(dispose_counts.get(1).unwrap_or(0), 0)
  assert_true(host.find_by_test_id("fe.item.2") is None)
  assert_eq(host.view(parent_id).unwrap().children, [
    h_vid, v4, v3, v1, v0, f_vid,
  ])
  assert_eq(host.view(f_vid).unwrap().rect.y(), 140.0)

  // Clear all items: static siblings remain intact and collapse together.
  set_items([])
  assert_true(host.tick(app))
  assert_eq(host.view(parent_id).unwrap().children, [h_vid, f_vid])
  assert_eq(host.view(f_vid).unwrap().rect.y(), 20.0)
  assert_eq(dispose_counts.get(0).unwrap_or(0), 1)
  assert_eq(dispose_counts.get(1).unwrap_or(0), 1)
  assert_eq(dispose_counts.get(3).unwrap_or(0), 1)
  assert_eq(dispose_counts.get(4).unwrap_or(0), 1)

  // Refill with duplicate keys again.
  set_items([
    { id: 9, label: "N1", },
    { id: 9, label: "N_DUP", },
    { id: 10, label: "M1", },
  ])
  assert_true(host.tick(app))
  let v9 = host.find_by_test_id("fe.item.9").unwrap().view_id
  let v10 = host.find_by_test_id("fe.item.10").unwrap().view_id
  assert_eq(host.view(parent_id).unwrap().children, [h_vid, v9, v10, f_vid])
  assert_eq(host.view(v9).unwrap().shaped_text.unwrap().text(), "N1#0")

  // Clear external refs before teardown.
  items_ver.val = None
  local_counters.clear()
  host.destroy()
  assert_true(app.dispose(host.text_pool()))
  assert_true(app.is_strictly_clean())
  assert_true(host.text_pool().is_clean())
}

///|
test "M-01 S-1.2 keep-alive hidden: ContainerBuilder/PressableBuilder hidden/bind_hidden, offstage, ScrollView & Text & TextField preservation across hide/show and reconnect" {
  let host1 = @ui.VirtualMobileHost::new(host_gen=1)
  let host2 = @ui.VirtualMobileHost::new(host_gen=2)
  let hidden_atom : Ref[@delta.Atom[Bool]?] = Ref(None)
  let press_hidden_atom : Ref[@delta.Atom[Bool]?] = Ref(None)
  let wide_atom : Ref[@delta.Atom[Bool]?] = Ref(None)
  let sv_handle : Ref[@ui.ViewHandle] = Ref(@ui.ViewHandle::invalid())
  let tf_handle : Ref[@ui.ViewHandle] = Ref(@ui.ViewHandle::invalid())
  let mtf_handle : Ref[@ui.ViewHandle] = Ref(@ui.ViewHandle::invalid())
  let child_dispose_count = Ref(0)

  let app = @ui.UiApp::mount(
    ctx => {
      let is_hidden = ctx.atom(false)
      let is_press_hidden = ctx.atom(false)
      let is_wide = ctx.atom(false)
      hidden_atom.val = Some(is_hidden)
      press_hidden_atom.val = Some(is_press_hidden)
      wide_atom.val = Some(is_wide)
      @ui.column(ctx)
      ..style(
        @layout.flex_column().with_size(@layout.px(320.0), @layout.px(400.0)),
      )
      ..children(root => {
        @ui.offstage(root, () => is_hidden.get())
        ..test_id("os.root")
        ..bind_style(() => {
          let w = if is_wide.get() { 300.0 } else { 280.0 }
          @layout.flex_column().with_size(@layout.px(w), @layout.px(300.0))
        })
        ..children(os => {
          os
          .scope()
          .on_cleanup(() => {
            child_dispose_count.val = child_dispose_count.val + 1
          })
          @ui.static_text(os, "Offstage Title")
          ..test_id("os.text")
          ..style(@layout.BoxStyle::default().with_height(@layout.px(30.0)))
          .mount()
          @ui.static_button(os, "Offstage Btn")
          ..test_id("os.btn")
          ..style(@layout.BoxStyle::default().with_height(@layout.px(40.0)))
          .mount()
          tf_handle.val = @ui.text_field(os)
            ..test_id("os.tf")
            ..style(@layout.BoxStyle::default().with_height(@layout.px(36.0)))
            .handle()
          mtf_handle.val = @ui.multiline_text_field(os)
            ..test_id("os.mtf")
            ..style(@layout.BoxStyle::default().with_height(@layout.px(48.0)))
            .handle()
          sv_handle.val = @ui.scroll_view(os)
            ..test_id("os.sv")
            ..style(
              @layout.flex_column().with_size(
                @layout.px(280.0),
                @layout.px(140.0),
              ),
            )
            ..children(sc => {
              for i = 0; i < 10; i = i + 1 {
                @ui.static_text(sc, "Row \{i}")
                ..style(
                  @layout.BoxStyle::default()
                  .with_height(@layout.px(60.0))
                  .with_flex_shrink(0.0),
                )
                .mount()
              }
            })
            .handle()
        })
        .mount()

        @ui.pressable(root)
        ..test_id("os.pressable")
        ..bind_hidden(() => is_press_hidden.get())
        ..style(
          @layout.flex_row().with_size(@layout.px(120.0), @layout.px(44.0)),
        )
        .mount()

        @ui.box(root)
        ..test_id("os.sibling")
        ..style(@layout.BoxStyle::default().with_height(@layout.px(40.0)))
        .mount()
      })
      .mount()
    },
    width=320.0,
    height=400.0,
  ).unwrap()

  assert_true(host1.tick(app))
  let os_v = host1.find_by_test_id("os.root").unwrap()
  let txt_v = host1.find_by_test_id("os.text").unwrap()
  let btn_v = host1.find_by_test_id("os.btn").unwrap()
  let sv_v = host1.find_by_test_id("os.sv").unwrap()
  let sib_v = host1.find_by_test_id("os.sibling").unwrap()
  assert_false(os_v.box_style.hidden())
  assert_eq(os_v.rect.width(), 280.0)
  assert_eq(os_v.rect.height(), 300.0)
  assert_eq(sib_v.rect.y(), 344.0)
  let txt_tid_before = txt_v.shaped_text.unwrap().shaped_text_id()
  let btn_tid_before = btn_v.shaped_text.unwrap().shaped_text_id()
  assert_true(txt_tid_before > 0)
  assert_true(btn_tid_before > 0)

  // Scroll plain ScrollView to y=180 and populate TextField / MultilineTextField.
  assert_true(app.scroll_to(sv_handle.val, 0.0, 180.0))
  assert_true(
    app.enqueue_event_bytes(
      host1.encode_text_input_snapshot(
        tf_handle.val.view_id(),
        text="hello",
        sel_start=2,
        sel_end=4,
        focused=true,
      ),
    ),
  )
  assert_true(
    app.enqueue_event_bytes(
      host1.encode_text_input_snapshot(
        mtf_handle.val.view_id(),
        text="line1\nline2",
        sel_start=6,
        sel_end=11,
        focused=false,
      ),
    ),
  )
  assert_true(host1.tick(app))
  assert_eq(host1.view(sv_v.view_id).unwrap().scroll_offset_y, 180.0)
  assert_eq(app.text_input_state(tf_handle.val).unwrap().text, "hello")
  assert_eq(app.text_input_state(tf_handle.val).unwrap().sel_start, 2)
  assert_eq(app.text_input_state(tf_handle.val).unwrap().sel_end, 4)

  // Hide both offstage container and pressable:
  // - layout collapses to 0x0 and sibling shifts up to y=0
  // - shaped_text_id retires cleanly to 0 without pool violation
  // - ScrollView MUST NOT receive 0x0 SetLayoutFrame or SetScrollProps
  // - Scroll offset & TextField state & OwnerScope remain preserved!
  hidden_atom.val.unwrap().set(true)
  press_hidden_atom.val.unwrap().set(true)
  assert_true(host1.tick(app))
  let hide_ops = host1.last_ops()
  assert_true(host1.find_by_test_id("os.root").unwrap().box_style.hidden())
  assert_true(host1.find_by_test_id("os.pressable").unwrap().box_style.hidden())
  assert_eq(host1.find_by_test_id("os.root").unwrap().rect.height(), 0.0)
  assert_eq(host1.find_by_test_id("os.pressable").unwrap().rect.height(), 0.0)
  assert_eq(host1.find_by_test_id("os.sibling").unwrap().rect.y(), 0.0)
  assert_eq(child_dispose_count.val, 0)
  // Descendant Text/Button retired to shaped_text_id == 0 cleanly.
  assert_eq(
    host1.find_by_test_id("os.text").unwrap().shaped_text
    .unwrap()
    .shaped_text_id(),
    0,
  )
  assert_eq(
    host1.find_by_test_id("os.btn").unwrap().shaped_text
    .unwrap()
    .shaped_text_id(),
    0,
  )
  assert_eq(host1.text_pool().violation_count(), 0)
  assert_eq(host1.text_pool().premature_release_count(), 0)
  // Verify NO SetLayoutFrame or SetScrollProps emitted for the hidden ScrollView!
  for op in hide_ops {
    match op {
      SetLayoutFrame(view_id~, ..) => assert_true(view_id != sv_v.view_id)
      SetScrollProps(view_id~, ..) => assert_true(view_id != sv_v.view_id)
      _ => ()
    }
  }
  assert_eq(host1.view(sv_v.view_id).unwrap().scroll_offset_y, 180.0)
  assert_eq(app.text_input_state(tf_handle.val).unwrap().text, "hello")
  assert_eq(app.text_input_state(tf_handle.val).unwrap().sel_start, 2)
  assert_eq(app.text_input_state(tf_handle.val).unwrap().sel_end, 4)
  assert_eq(app.text_input_state(mtf_handle.val).unwrap().text, "line1\nline2")

  // Reconnect while hidden: host2 MUST preserve scroll offset 180.0 without 0x0 SetLayoutFrame!
  assert_true(app.reconnect(2, 320.0, 400.0, 2.0, host1.text_pool()))
  host1.destroy()
  assert_true(host2.tick(app))
  let recon_ops = host2.last_ops()
  for op in recon_ops {
    match op {
      SetLayoutFrame(view_id~, ..) => assert_true(view_id != sv_v.view_id)
      _ => ()
    }
  }
  assert_eq(host2.find_by_test_id("os.sv").unwrap().scroll_offset_y, 180.0)
  assert_eq(host2.find_by_test_id("os.tf").unwrap().text_input_text, "hello")
  assert_eq(
    host2.find_by_test_id("os.mtf").unwrap().text_input_text,
    "line1\nline2",
  )

  // Mutate reactive bind_style while hidden, then restore visibility:
  // both Display and reactive width=300 must apply cleanly!
  wide_atom.val.unwrap().set(true)
  hidden_atom.val.unwrap().set(false)
  press_hidden_atom.val.unwrap().set(false)
  assert_true(host2.tick(app))
  assert_false(host2.find_by_test_id("os.root").unwrap().box_style.hidden())
  assert_false(
    host2.find_by_test_id("os.pressable").unwrap().box_style.hidden(),
  )
  assert_eq(host2.find_by_test_id("os.root").unwrap().rect.width(), 300.0)
  assert_eq(host2.find_by_test_id("os.root").unwrap().rect.height(), 300.0)
  assert_eq(host2.find_by_test_id("os.pressable").unwrap().rect.height(), 44.0)
  assert_eq(host2.find_by_test_id("os.sibling").unwrap().rect.y(), 344.0)
  assert_true(
    host2.find_by_test_id("os.text").unwrap().shaped_text
    .unwrap()
    .shaped_text_id() >
    0,
  )
  assert_true(
    host2.find_by_test_id("os.btn").unwrap().shaped_text
    .unwrap()
    .shaped_text_id() >
    0,
  )
  assert_eq(host2.find_by_test_id("os.sv").unwrap().scroll_offset_y, 180.0)
  assert_eq(app.text_input_state(tf_handle.val).unwrap().text, "hello")
  assert_eq(app.text_input_state(tf_handle.val).unwrap().sel_start, 2)
  assert_eq(app.text_input_state(tf_handle.val).unwrap().sel_end, 4)
  assert_eq(app.text_input_state(mtf_handle.val).unwrap().text, "line1\nline2")
  assert_eq(child_dispose_count.val, 0)

  // Re-hide and dispose while hidden: strictly clean!
  hidden_atom.val.unwrap().set(true)
  assert_true(host2.tick(app))
  hidden_atom.val = None
  press_hidden_atom.val = None
  wide_atom.val = None
  host2.destroy()
  assert_true(app.dispose(host2.text_pool()))
  assert_eq(child_dispose_count.val, 1)
  assert_true(app.is_strictly_clean())
  assert_true(host1.text_pool().is_clean())
  assert_true(host2.text_pool().is_clean())
}

///|
test "M-01 S-1.2 keep-alive hidden: VirtualList freezes window & offset across hide/show and reconnect, resumes queued RxList patches on restore" {
  let host1 = @ui.VirtualMobileHost::new(host_gen=1)
  let host2 = @ui.VirtualMobileHost::new(host_gen=2)
  let hidden_atom : Ref[@delta.Atom[Bool]?] = Ref(None)
  let list_ref : Ref[@delta.RxList[Int32]?] = Ref(None)
  let vl_handle : Ref[@ui.ViewHandle] = Ref(@ui.ViewHandle::invalid())

  let app = @ui.UiApp::mount(
    ctx => {
      let is_hidden = ctx.atom(false)
      hidden_atom.val = Some(is_hidden)
      let init : Array[Int32] = []
      for i = 0; i < 40; i = i + 1 {
        init.push(i)
      }
      let items = @delta.rx_list(ctx.runtime(), init)
      list_ref.val = Some(items)
      @ui.offstage(ctx, () => is_hidden.get())
      ..test_id("vl.os")
      ..style(
        @layout.flex_column().with_size(@layout.px(320.0), @layout.px(200.0)),
      )
      ..children(os => {
        vl_handle.val = @ui.virtual_list(
            os,
            items,
            key_of=x => x,
            estimate_size=(_, _) => (320.0, 50.0),
            render_row=(rc, row) => {
              @ui.text(rc, () => "Item \{row.item()}")
              ..style(@layout.BoxStyle::default().with_height(@layout.px(50.0)))
              .mount()
            },
            overscan=1,
          )
          ..test_id("vl.list")
          ..style(
            @layout.flex_column().with_size(
              @layout.px(320.0),
              @layout.px(200.0),
            ),
          )
          .handle()
      })
      .mount()
    },
    width=320.0,
    height=200.0,
  ).unwrap()

  assert_true(host1.tick(app))
  assert_true(app.scroll_to(vl_handle.val, 0.0, 450.0))
  assert_true(host1.tick(app))
  let stats_before = app.virtual_list_stats(vl_handle.val).unwrap()
  assert_eq(stats_before.scroll_offset_y, 450.0)
  assert_true(stats_before.mounted_rows > 0)
  assert_eq(host1.find_by_test_id("vl.list").unwrap().scroll_offset_y, 450.0)

  // Hide virtual_list and mutate RxList while hidden: window & offset MUST stay frozen!
  hidden_atom.val.unwrap().set(true)
  assert_true(host1.tick(app))
  let hide_ops = host1.last_ops()
  let vl_vid = vl_handle.val.view_id()
  for op in hide_ops {
    match op {
      SetLayoutFrame(view_id~, ..) => assert_true(view_id != vl_vid)
      SetScrollProps(view_id~, ..) => assert_true(view_id != vl_vid)
      _ => ()
    }
  }
  let stats_hidden = app.virtual_list_stats(vl_handle.val).unwrap()
  assert_eq(stats_hidden.scroll_offset_y, 450.0)
  assert_eq(stats_hidden.window_start, stats_before.window_start)
  assert_eq(stats_hidden.window_end, stats_before.window_end)
  assert_eq(stats_hidden.mounted_rows, stats_before.mounted_rows)
  assert_eq(stats_hidden.total_items, 40)

  // Mutate RxList while hidden -> flush -> still frozen (patches queued in inbox).
  list_ref.val.unwrap().push(40)
  list_ref.val.unwrap().push(41)
  assert_true(host1.tick(app))
  let stats_hidden_after_push = app.virtual_list_stats(vl_handle.val).unwrap()
  assert_eq(stats_hidden_after_push.total_items, 40)
  assert_eq(stats_hidden_after_push.scroll_offset_y, 450.0)

  // Reconnect while hidden -> offset still 450.0 on host2.
  assert_true(app.reconnect(2, 320.0, 200.0, 2.0, host1.text_pool()))
  host1.destroy()
  assert_true(host2.tick(app))
  assert_eq(host2.find_by_test_id("vl.list").unwrap().scroll_offset_y, 450.0)

  // Restore visible -> offset 450.0 preserved AND queued patches (total 42) applied!
  hidden_atom.val.unwrap().set(false)
  assert_true(host2.tick(app))
  let stats_restored = app.virtual_list_stats(vl_handle.val).unwrap()
  assert_eq(stats_restored.scroll_offset_y, 450.0)
  assert_eq(stats_restored.total_items, 42)
  assert_eq(host2.find_by_test_id("vl.list").unwrap().scroll_offset_y, 450.0)

  hidden_atom.val = None
  list_ref.val = None
  host2.destroy()
  assert_true(app.dispose(host2.text_pool()))
  assert_true(app.is_strictly_clean())
  assert_true(host1.text_pool().is_clean())
  assert_true(host2.text_pool().is_clean())
}

///|
test "M-01 S-1.2 200-round Perceus RC endurance across all 5 core primitives" {
  let press_total = Ref(0)
  for round = 0; round < 200; round = round + 1 {
    let host = @ui.VirtualMobileHost::new(host_gen=round + 1)
    let hidden_atom : Ref[@delta.Atom[Bool]?] = Ref(None)
    let disabled_atom : Ref[@delta.Atom[Bool]?] = Ref(None)
    let list_ref : Ref[Array[FeItem]] = Ref([
      { id: 1, label: "r\{round}-a", },
      { id: 2, label: "r\{round}-b", },
    ])
    let list_ver : Ref[@delta.Atom[Int32]?] = Ref(None)
    let sv_h : Ref[@ui.ViewHandle] = Ref(@ui.ViewHandle::invalid())
    let p_h : Ref[@ui.ViewHandle] = Ref(@ui.ViewHandle::invalid())
    let app = @ui.UiApp::mount(
      ctx => {
        let is_hidden = ctx.atom(false)
        let is_disabled = ctx.atom(false)
        let fe_ver = ctx.atom(0)
        hidden_atom.val = Some(is_hidden)
        disabled_atom.val = Some(is_disabled)
        list_ver.val = Some(fe_ver)
        let vl_items = @delta.rx_list(ctx.runtime(), [0, 1, 2, 3, 4, 5])
        @ui.column(ctx)
        ..test_id("end.root")
        ..style(
          @layout.flex_column().with_size(@layout.px(320.0), @layout.px(480.0)),
        )
        ..children(root => {
          p_h.val = @ui.pressable(root)
            ..test_id("end.press")
            ..hit_slop(6.0)
            ..pressed_opacity(0.7)
            ..bind_disabled(() => is_disabled.get())
            ..on_press(() => press_total.val = press_total.val + 1)
            ..on_press_state(_ => ())
            ..children(pc => {
              @ui.button(pc, () => "Go")
              ..test_id("end.btn")
              ..font_weight(@ui.FontWeight::Bold)
              ..max_lines(1)
              ..ellipsis(true)
              ..text_align(@ui.TextAlign::End)
              ..hit_slop(4.0)
              .mount()
            })
            .handle()
          @ui.box(root)
          ..test_id("end.blocker")
          ..blocks_pointer_events(true)
          ..style(@layout.BoxStyle::default().with_height(@layout.px(12.0)))
          .mount()
          root.for_each(
            () => {
              ignore(fe_ver.get())
              list_ref.val
            },
            key_of=it => it.id,
            render=(ic, k, get_it) => {
              @ui.text(ic, () => get_it().label)
              ..test_id("end.fe.\{k}")
              ..style(@layout.BoxStyle::default().with_height(@layout.px(20.0)))
              .mount()
            },
          )
          @ui.offstage(root, () => is_hidden.get())
          ..test_id("end.offstage")
          ..style(
            @layout.flex_column().with_size(
              @layout.px(320.0),
              @layout.px(200.0),
            ),
          )
          ..children(os => {
            @ui.static_text(os, "Hidden Label")
            ..test_id("end.txt")
            ..style(@layout.BoxStyle::default().with_height(@layout.px(20.0)))
            .mount()
            @ui.text_field(os)
            ..test_id("end.tf")
            ..style(@layout.BoxStyle::default().with_height(@layout.px(30.0)))
            .mount()
            sv_h.val = @ui.scroll_view(os)
              ..test_id("end.sv")
              ..style(
                @layout.flex_column().with_size(
                  @layout.px(320.0),
                  @layout.px(80.0),
                ),
              )
              ..children(sc => {
                @ui.box(sc)
                ..style(
                  @layout.BoxStyle::default()
                  .with_height(@layout.px(240.0))
                  .with_flex_shrink(0.0),
                )
                .mount()
              })
              .handle()
            @ui.virtual_list(
              os,
              vl_items,
              key_of=x => x,
              estimate_size=(_, _) => (320.0, 40.0),
              render_row=(rc, row) => {
                @ui.static_text(rc, "VL \{row.item()}")
                ..style(
                  @layout.BoxStyle::default().with_height(@layout.px(40.0)),
                )
                .mount()
              },
            )
            ..test_id("end.vl")
            ..style(
              @layout.flex_column().with_size(
                @layout.px(320.0),
                @layout.px(60.0),
              ),
            )
            .mount()
          })
          .mount()
        })
        .mount()
      },
      host_gen=round + 1,
      width=320.0,
      height=480.0,
    ).unwrap()

    assert_true(host.tick(app))
    assert_true(app.scroll_to(sv_h.val, 0.0, 60.0))
    assert_true(app.enqueue_event_bytes(host.encode_press(p_h.val.view_id())))
    list_ref.val = [
      { id: 2, label: "r\{round}-b2", },
      { id: 3, label: "r\{round}-c", },
    ]
    let lv = list_ver.val.unwrap()
    lv.set(lv.peek() + 1)
    disabled_atom.val.unwrap().set(true)
    hidden_atom.val.unwrap().set(true)
    assert_true(host.tick(app))
    hidden_atom.val.unwrap().set(false)
    assert_true(host.tick(app))
    assert_eq(host.find_by_test_id("end.sv").unwrap().scroll_offset_y, 60.0)

    hidden_atom.val = None
    disabled_atom.val = None
    list_ver.val = None
    host.destroy()
    assert_true(app.dispose(host.text_pool()))
    assert_true(app.is_strictly_clean())
    assert_true(host.text_pool().is_clean())
  }
  assert_eq(press_total.val, 200)
}

///|
test "M-01 S-1.2 edge cases: static hidden, bind_hidden override, for_each multi-root items and mount_dynamic nesting" {
  let host = @ui.VirtualMobileHost::new()
  let show_list : Ref[@delta.Atom[Bool]?] = Ref(None)
  let keys_atom : Ref[@delta.Atom[Array[Int32]]?] = Ref(None)
  let dispose_count = Ref(0)
  let hidden_flag : Ref[@delta.Atom[Bool]?] = Ref(None)
  let parent_h : Ref[@ui.ViewHandle] = Ref(@ui.ViewHandle::invalid())

  let app = @ui.UiApp::mount(
    ctx => {
      let show = ctx.atom(true)
      let keys = ctx.atom([1, 2])
      let hflag = ctx.atom(true)
      show_list.val = Some(show)
      keys_atom.val = Some(keys)
      hidden_flag.val = Some(hflag)
      parent_h.val = @ui.column(ctx)
        ..test_id("edge.root")
        ..children(root => {
          @ui.box(root)
          ..test_id("edge.static_hidden_box")
          ..hidden(true)
          ..style(@layout.BoxStyle::default().with_height(@layout.px(30.0)))
          .mount()
          @ui.pressable(root)
          ..test_id("edge.static_hidden_press")
          ..hidden(true)
          ..style(@layout.BoxStyle::default().with_height(@layout.px(30.0)))
          .mount()
          // bind_hidden immediately overridden by static hidden(false) disposes effect.
          @ui.box(root)
          ..test_id("edge.override_box")
          ..bind_hidden(() => hflag.get())
          ..hidden(false)
          ..style(@layout.BoxStyle::default().with_height(@layout.px(25.0)))
          .mount()
          root.mount_dynamic(() => show.get(), dctx => {
            dctx.for_each(() => keys.get(), key_of=k => k, render=(ic, k, _get) => {
              ic
              .scope()
              .on_cleanup(() => dispose_count.val = dispose_count.val + 1)
              @ui.static_text(ic, "L\{k}")
              ..test_id("edge.fe.l.\{k}")
              ..style(@layout.BoxStyle::default().with_height(@layout.px(16.0)))
              .mount()
              @ui.static_text(ic, "R\{k}")
              ..test_id("edge.fe.r.\{k}")
              ..style(@layout.BoxStyle::default().with_height(@layout.px(16.0)))
              .mount()
            })
          })
        })
        .handle()
    },
    width=320.0,
    height=320.0,
  ).unwrap()

  assert_true(host.tick(app))
  assert_true(
    host.find_by_test_id("edge.static_hidden_box").unwrap().box_style.hidden(),
  )
  assert_eq(
    host.find_by_test_id("edge.static_hidden_box").unwrap().rect.height(),
    0.0,
  )
  assert_true(
    host.find_by_test_id("edge.static_hidden_press").unwrap().box_style.hidden(),
  )
  assert_eq(
    host.find_by_test_id("edge.static_hidden_press").unwrap().rect.height(),
    0.0,
  )
  assert_false(
    host.find_by_test_id("edge.override_box").unwrap().box_style.hidden(),
  )
  assert_eq(
    host.find_by_test_id("edge.override_box").unwrap().rect.height(),
    25.0,
  )

  let b1 = host.find_by_test_id("edge.static_hidden_box").unwrap().view_id
  let p1 = host.find_by_test_id("edge.static_hidden_press").unwrap().view_id
  let ov = host.find_by_test_id("edge.override_box").unwrap().view_id
  let l1 = host.find_by_test_id("edge.fe.l.1").unwrap().view_id
  let r1 = host.find_by_test_id("edge.fe.r.1").unwrap().view_id
  let l2 = host.find_by_test_id("edge.fe.l.2").unwrap().view_id
  let r2 = host.find_by_test_id("edge.fe.r.2").unwrap().view_id
  assert_eq(host.view(parent_h.val.view_id()).unwrap().children, [
    b1, p1, ov, l1, r1, l2, r2,
  ])

  // Reorder multi-root keyed items: [2, 1] -> [l2, r2, l1, r1]
  keys_atom.val.unwrap().set([2, 1])
  assert_true(host.tick(app))
  assert_eq(host.view(parent_h.val.view_id()).unwrap().children, [
    b1, p1, ov, l2, r2, l1, r1,
  ])
  assert_eq(host.view(l2).unwrap().rect.y(), 25.0)
  assert_eq(host.view(r2).unwrap().rect.y(), 41.0)
  assert_eq(host.view(l1).unwrap().rect.y(), 57.0)
  assert_eq(host.view(r1).unwrap().rect.y(), 73.0)

  // Toggling hflag does NOT affect override_box (effect was disposed).
  hidden_flag.val.unwrap().set(true)
  assert_true(host.tick(app))
  assert_false(
    host.find_by_test_id("edge.override_box").unwrap().box_style.hidden(),
  )

  // Unmount mount_dynamic: disposes both for_each child scopes cleanly.
  show_list.val.unwrap().set(false)
  assert_true(host.tick(app))
  assert_eq(dispose_count.val, 2)
  assert_eq(host.view(parent_h.val.view_id()).unwrap().children, [b1, p1, ov])

  show_list.val = None
  keys_atom.val = None
  hidden_flag.val = None
  host.destroy()
  assert_true(app.dispose(host.text_pool()))
  assert_true(app.is_strictly_clean())
  assert_true(host.text_pool().is_clean())
}
