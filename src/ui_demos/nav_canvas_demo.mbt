///|
/// Immutable row model for the Q-03 composable multi-page navigation & canvas blueprint (`D-05`).
#derive(Eq, @debug.Debug)
pub(all) struct NavCanvasCardItem {
  key : Int32
  title : String
  summary : String
}

///|
fn make_nav_canvas_card_item(index : Int32) -> NavCanvasCardItem {
  let key = index + 1
  {
    key,
    title: "Telemetry Series #" + key.to_string(),
    summary: "Interactive chart and sheet item #" + key.to_string(),
  }
}

///|
fn estimate_nav_canvas_card(
  _item : NavCanvasCardItem,
  _key : Int32,
) -> (Double, Double) {
  (366.0, 84.0)
}

///|
fn format_scale_tenths(scale : Double) -> String {
  let tenths = (scale * 10.0).round().to_int()
  let whole = tenths / 10
  let frac = (tenths % 10).abs()
  whole.to_string() + "." + frac.to_string()
}

///|
fn build_chart_a11y_nodes(
  bar1_x : Double,
  chart_val : Int32,
  cleared : Bool,
) -> Array[@ui_wire.WireCanvasA11yNode] {
  if cleared {
    return []
  }
  [
    @ui_wire.WireCanvasA11yNode::new(
      item_id=1,
      role=@ui_wire.A11yRole::Adjustable,
      actions_mask=@ui_wire.CANVAS_A11Y_ACTION_ACTIVATE |
        @ui_wire.CANVAS_A11Y_ACTION_INCREMENT |
        @ui_wire.CANVAS_A11Y_ACTION_DECREMENT |
        @ui_wire.CANVAS_A11Y_ACTION_DELETE,
      rect=@ui_wire.WireRect::new(bar1_x, 40.0, 40.0, 60.0),
      label="Primary Bar",
      value="value=" + chart_val.to_string(),
    ),
    @ui_wire.WireCanvasA11yNode::new(
      item_id=2,
      role=@ui_wire.A11yRole::Text,
      actions_mask=@ui_wire.CANVAS_A11Y_ACTION_ACTIVATE,
      rect=@ui_wire.WireRect::new(180.0, 40.0, 40.0, 60.0),
      label="Baseline Bar",
      value="baseline=60",
    ),
  ]
}

///|
fn build_sparkline_a11y_nodes() -> Array[@ui_wire.WireCanvasA11yNode] {
  [
    @ui_wire.WireCanvasA11yNode::new(
      item_id=101,
      role=@ui_wire.A11yRole::Text,
      actions_mask=@ui_wire.CANVAS_A11Y_ACTION_ACTIVATE,
      rect=@ui_wire.WireRect::new(16.0, 16.0, 48.0, 24.0),
      label="Sparkline Peak",
      value="peak=48",
    ),
  ]
}

///|
fn build_detail_page(
  detail_ctx : @ui.ViewCtx,
  nav_ctrl : @ui.NavController,
  item_key : Int32,
  item_title : String,
) -> Unit {
  let light_bg = @ui.Color::rgb(241, 245, 249)
  let dark_bg = @ui.Color::rgb(15, 23, 42)
  let card_light = @ui.Color::rgb(255, 255, 255)
  let card_dark = @ui.Color::rgb(30, 41, 59)
  let ink_light = @ui.Color::rgb(15, 23, 42)
  let ink_dark = @ui.Color::rgb(248, 250, 252)
  let muted_ink = @ui.Color::rgb(100, 116, 139)
  let border_col = @ui.Color::rgb(203, 213, 225)

  let sheet_ctrl = @ui.BottomSheetController::new()
  let chart_ctrl = @ui.CanvasController::new()
  let spark_ctrl = @ui.CanvasController::new()

  let chart_value = detail_ctx.atom(60)
  let note_text = detail_ctx.atom("")
  let sheet_action_count = detail_ctx.atom(0)

  // Chart canvas mutable geometry/node state (plain value refs only -> zero RC cycles).
  let bar1_node : Ref[@locus.SceneNodeId] = Ref(@locus.SceneNodeId::none())
  let bar2_node : Ref[@locus.SceneNodeId] = Ref(@locus.SceneNodeId::none())
  let band_node : Ref[@locus.SceneNodeId] = Ref(@locus.SceneNodeId::none())
  let chart_caption_node : Ref[@locus.SceneNodeId] = Ref(
    @locus.SceneNodeId::none(),
  )
  let bar1_x_ref = Ref(20.0)
  let chart_val_ref = Ref(60)
  let chart_cleared_ref = Ref(false)
  let drag_pointer_id = Ref(-1)
  let drag_offset_x = Ref(0.0)
  let secondary_pointers : Map[Int32, Unit] = Map([])
  let chart_last_caption_text = Ref("")
  let chart_last_font_scale = Ref(0.0)

  // Sparkline canvas node state.
  let spark_caption_node : Ref[@locus.SceneNodeId] = Ref(
    @locus.SceneNodeId::none(),
  )
  let spark_last_font_scale = Ref(0.0)

  @ui.stack(detail_ctx)
  ..style(
    @layout.flex_column().with_size(
      @layout.percent(1.0),
      @layout.percent(1.0),
    ),
  )
  ..bind_background(() => if detail_ctx.dark_mode() { dark_bg } else { light_bg })
  ..a11y(role=@ui_wire.A11yRole::Group, label="Detail Stack")
  ..children(st => {
    @ui.column(st)
    ..bind_style(() => {
      let sa = st.safe_area()
      let kb = st.keyboard_inset()
      @layout.flex_column()
      .with_position(@layout.Position::Absolute)
      .with_inset(@layout.dim_edges_uniform(@layout.px(0.0)))
      .with_size(@layout.percent(1.0), @layout.percent(1.0))
      .with_padding(
        @layout.LengthPercentageEdges::new(
          @layout.lp_px(sa.top() + 8.0),
          @layout.lp_px(sa.right() + 12.0),
          @layout.lp_px(sa.bottom() + kb + 8.0),
          @layout.lp_px(sa.left() + 12.0),
        ),
      )
      .with_gap(@layout.lp_px(8.0), @layout.lp_px(8.0))
    })
    ..a11y(role=@ui_wire.A11yRole::Group, label="Detail Content Layer")
    ..children(content => {
      @ui.row(content)
      ..style(
        @layout.flex_row()
        .with_align_items(@layout.AlignItems::Center)
        .with_gap(@layout.lp_px(8.0), @layout.lp_px(8.0)),
      )
      ..a11y(role=@ui_wire.A11yRole::Group, label="Detail Header Row")
      ..children(hdr => {
        @ui.text(hdr, () => {
          "Detail #" +
          item_key.to_string() +
          " | " +
          item_title +
          " | V:" +
          chart_value.get().to_string() +
          " | S:" +
          sheet_action_count.get().to_string() +
          " | KB:" +
          hdr.keyboard_inset().to_int().to_string() +
          " | FS:" +
          format_scale_tenths(hdr.font_scale())
        })
        ..style(
          @layout.flex_column()
          .with_flex_grow(1.0)
          .with_flex_basis(@layout.px(0.0))
          .with_min_width(@layout.px(0.0)),
        )
        ..font_size(14.0)
        ..bind_color(() => if hdr.dark_mode() { ink_dark } else { ink_light })
        ..a11y(role=@ui_wire.A11yRole::Header, label="Detail Header")
        .mount()

        @ui.button(hdr, () => "Sheet")
        ..background(@ui.Color::rgb(15, 118, 110))
        ..a11y(role=@ui_wire.A11yRole::Button, label="Open Sheet")
        ..on_press(() => {
          hdr.trigger_haptic(@ui_wire.HapticKind::Selection)
          let _ = sheet_ctrl.open(
            sheet_ctx => {
              let sheet_taps = sheet_ctx.atom(0)
              @ui.box(sheet_ctx)
              ..style(
                @layout.flex_column()
                .with_padding(@layout.edges_uniform(14.0))
                .with_gap(@layout.lp_px(8.0), @layout.lp_px(8.0)),
              )
              ..bind_background(() => {
                if sheet_ctx.dark_mode() {
                  card_dark
                } else {
                  card_light
                }
              })
              ..border(border_col, 1.0)
              ..corner_radius(14.0)
              ..a11y(role=@ui_wire.A11yRole::Sheet, label="Action Sheet Panel")
              ..children(panel => {
                @ui.text(panel, () => {
                  "Sheet Actions #" +
                  item_key.to_string() +
                  " (taps:" +
                  sheet_taps.get().to_string() +
                  ")"
                })
                ..font_size(15.0)
                ..bind_color(() => {
                  if panel.dark_mode() {
                    ink_dark
                  } else {
                    ink_light
                  }
                })
                ..a11y(
                  role=@ui_wire.A11yRole::Header,
                  label="Action Sheet Title",
                )
                .mount()

                @ui.row(panel)
                ..style(
                  @layout.flex_row().with_gap(
                    @layout.lp_px(8.0),
                    @layout.lp_px(8.0),
                  ),
                )
                ..a11y(
                  role=@ui_wire.A11yRole::Group,
                  label="Action Sheet Buttons",
                )
                ..children(srow => {
                  @ui.button(srow, () => "Bump")
                  ..a11y(role=@ui_wire.A11yRole::Button, label="Sheet Bump")
                  ..on_press(() => {
                    sheet_taps.update(v => v + 1)
                    sheet_action_count.update(v => v + 1)
                  })
                  .mount()

                  @ui.button(srow, () => "Close")
                  ..background(@ui.Color::rgb(100, 116, 139))
                  ..a11y(role=@ui_wire.A11yRole::Button, label="Sheet Close")
                  ..on_press(() => {
                    let _ = sheet_ctrl.dismiss()
                  })
                  .mount()
                })
                .mount()
              })
              .mount()
            },
            key="action-sheet",
          )
        })
        .mount()

        @ui.button(hdr, () => "Back")
        ..background(@ui.Color::rgb(71, 85, 105))
        ..a11y(role=@ui_wire.A11yRole::Button, label="Detail Back")
        ..on_press(() => {
          let _ = nav_ctrl.pop()
        })
        .mount()
      })
      .mount()

      @ui.text_field(content)
      ..value("")
      ..placeholder("Draft note...")
      ..font_size(14.0)
      ..a11y(role=@ui_wire.A11yRole::TextField, label="Detail Note Input")
      ..on_change(next_note => note_text.set(next_note))
      .mount()

      @ui.scroll_view(content)
      ..style(
        @layout.flex_column()
        .with_flex_grow(1.0)
        .with_gap(@layout.lp_px(10.0), @layout.lp_px(10.0)),
      )
      ..a11y(role=@ui_wire.A11yRole::ScrollArea, label="Detail Scroll View")
      ..children(sctx => {
        // Primary draggable multi-touch @locus vector chart canvas.
        @ui.canvas_view(sctx)
        ..style(
          @layout.BoxStyle::default()
          .with_size(@layout.px(320.0), @layout.px(140.0))
          .with_flex_shrink(0.0),
        )
        ..background(@ui.Color::rgb(248, 250, 252))
        ..border(border_col, 1.0)
        ..corner_radius(8.0)
        ..a11y(role=@ui_wire.A11yRole::Canvas, label="Chart Canvas")
        ..controller(chart_ctrl)
        ..setup((scene, _router, _scope) => {
          let b1 = scene.create_node(
            visual=@locus.NodeVisual::from_box(
              @locus.BoxVisual::solid(@locus.Color::from_u32_rgba(0x2563ebffU)),
            ),
            rect=@locus.Rect::new(bar1_x_ref.val, 40.0, 40.0, 60.0),
          )
          let b2 = scene.create_node(
            visual=@locus.NodeVisual::from_box(
              @locus.BoxVisual::solid(@locus.Color::from_u32_rgba(0x10b981ffU)),
            ),
            rect=@locus.Rect::new(180.0, 40.0, 40.0, 60.0),
          )
          let guide = scene.create_node(
            visual=@locus.NodeVisual::from_box(
              @locus.BoxVisual::solid(@locus.Color::from_u32_rgba(0xf59e0b80U)),
            ),
            rect=@locus.Rect::new(16.0, 24.0, 224.0, 12.0),
          )
          let cap = scene.create_node(
            visual=@locus.NodeVisual::from_text_run(
              @locus.TextRunVisual::new(@locus.Color::black()),
            ),
            rect=@locus.Rect::new(16.0, 4.0, 240.0, 16.0),
          )
          let _ = scene.append_child(scene.root(), b1)
          let _ = scene.append_child(scene.root(), b2)
          let _ = scene.append_child(scene.root(), guide)
          let _ = scene.append_child(scene.root(), cap)
          bar1_node.val = b1
          bar2_node.val = b2
          band_node.val = guide
          chart_caption_node.val = cap
        })
        ..a11y_nodes(
          build_chart_a11y_nodes(
            bar1_x_ref.val,
            chart_val_ref.val,
            chart_cleared_ref.val,
          ),
        )
        ..on_prepare(pctx => {
          if pctx.is_reconnect_resync() {
            drag_pointer_id.val = -1
            secondary_pointers.clear()
          }
          if !chart_cleared_ref.val &&
            pctx.scene().contains(chart_caption_node.val) {
            let label = "Chart #" +
              item_key.to_string() +
              " V=" +
              chart_val_ref.val.to_string()
            let fs = pctx.font_scale()
            if pctx.is_reconnect_resync() ||
              chart_last_caption_text.val != label ||
              chart_last_font_scale.val != fs {
              chart_last_caption_text.val = label
              chart_last_font_scale.val = fs
              let _ = pctx.measure_and_attach_text(
                chart_caption_node.val,
                label,
                style=@layout.TextStyle::default().with_font_size(12.0 * fs),
                max_width=240.0,
              )
            }
          }
        })
        ..on_pointer(pctx => {
          if chart_cleared_ref.val {
            return
          }
          let pid = pctx.pointer_id()
          match pctx.kind() {
            Down =>
              match pctx.dispatch().target() {
                Some(t) if t == bar1_node.val => {
                  let _ = pctx.set_pointer_capture(t)
                  pctx.prevent_parent_scroll()
                  drag_pointer_id.val = pid
                  drag_offset_x.val = pctx.x() - bar1_x_ref.val
                }
                _ =>
                  if drag_pointer_id.val >= 0 {
                    // Secondary finger during active chart drag keeps parent scroll blocked.
                    pctx.consume()
                    pctx.prevent_parent_scroll()
                    secondary_pointers[pid] = ()
                  }
              }
            Move =>
              if pid == drag_pointer_id.val &&
                pctx.captured_node() == Some(bar1_node.val) {
                pctx.consume()
                pctx.prevent_parent_scroll()
                let next_x = (pctx.x() - drag_offset_x.val)
                  .round()
                  .max(0.0)
                  .min(132.0)
                if next_x != bar1_x_ref.val {
                  bar1_x_ref.val = next_x
                  let _ = pctx
                    .scene()
                    .set_rect(
                      bar1_node.val,
                      @locus.Rect::new(next_x, 40.0, 40.0, 60.0),
                    )
                  pctx.set_a11y_nodes(
                    build_chart_a11y_nodes(
                      bar1_x_ref.val,
                      chart_val_ref.val,
                      chart_cleared_ref.val,
                    ),
                  )
                }
              } else if secondary_pointers.contains(pid) {
                pctx.consume()
                pctx.prevent_parent_scroll()
              }
            Up | Cancel =>
              if pid == drag_pointer_id.val {
                let _ = pctx.release_pointer_capture()
                pctx.allow_parent_scroll()
                pctx.consume()
                drag_pointer_id.val = -1
              } else if secondary_pointers.contains(pid) {
                secondary_pointers.remove(pid)
                pctx.allow_parent_scroll()
                pctx.consume()
              }
          }
        })
        ..on_a11y_action((target_item, action) => {
          if target_item != 1 || chart_cleared_ref.val {
            return
          }
          match action {
            Increment => {
              let next_val = chart_val_ref.val + 10
              let next_x = (bar1_x_ref.val + 36.0).min(132.0)
              chart_val_ref.val = next_val
              bar1_x_ref.val = next_x
              chart_value.set(next_val)
              sctx.trigger_haptic(@ui_wire.HapticKind::Selection)
              match chart_ctrl.scene() {
                Some(sc) => {
                  let _ = sc.set_rect(
                    bar1_node.val,
                    @locus.Rect::new(next_x, 40.0, 40.0, 60.0),
                  )
                }
                None => ()
              }
              chart_ctrl.set_a11y_nodes(
                build_chart_a11y_nodes(next_x, next_val, false),
              )
            }
            Decrement => {
              let next_val = (chart_val_ref.val - 10).max(0)
              let next_x = (bar1_x_ref.val - 36.0).max(0.0)
              chart_val_ref.val = next_val
              bar1_x_ref.val = next_x
              chart_value.set(next_val)
              match chart_ctrl.scene() {
                Some(sc) => {
                  let _ = sc.set_rect(
                    bar1_node.val,
                    @locus.Rect::new(next_x, 40.0, 40.0, 60.0),
                  )
                }
                None => ()
              }
              chart_ctrl.set_a11y_nodes(
                build_chart_a11y_nodes(next_x, next_val, false),
              )
            }
            Delete => {
              chart_cleared_ref.val = true
              drag_pointer_id.val = -1
              secondary_pointers.clear()
              sctx.trigger_haptic(@ui_wire.HapticKind::Warning)
              match chart_ctrl.scene() {
                Some(sc) => {
                  if sc.contains(chart_caption_node.val) {
                    let _ = sc.set_shaped_text(
                      chart_caption_node.val,
                      @locus.ShapedTextId::none(),
                    )
                    let _ = sc.remove_node(chart_caption_node.val)
                  }
                  if sc.contains(band_node.val) {
                    let _ = sc.remove_node(band_node.val)
                  }
                  if sc.contains(bar2_node.val) {
                    let _ = sc.remove_node(bar2_node.val)
                  }
                  if sc.contains(bar1_node.val) {
                    let _ = sc.remove_node(bar1_node.val)
                  }
                }
                None => ()
              }
              chart_ctrl.set_a11y_nodes([])
            }
            Activate => ()
          }
        })
        .mount()

        // Independent second @locus canvas instance proving multi-instance isolation.
        @ui.canvas_view(sctx)
        ..style(
          @layout.BoxStyle::default()
          .with_size(@layout.px(320.0), @layout.px(56.0))
          .with_flex_shrink(0.0),
        )
        ..background(@ui.Color::rgb(248, 250, 252))
        ..border(border_col, 1.0)
        ..corner_radius(8.0)
        ..a11y(role=@ui_wire.A11yRole::Canvas, label="Mini Sparkline Canvas")
        ..controller(spark_ctrl)
        ..setup((scene, _router, _scope) => {
          let sb1 = scene.create_node(
            visual=@locus.NodeVisual::from_box(
              @locus.BoxVisual::solid(@locus.Color::from_u32_rgba(0x7c3aedffU)),
            ),
            rect=@locus.Rect::new(16.0, 16.0, 48.0, 24.0),
          )
          let sb2 = scene.create_node(
            visual=@locus.NodeVisual::from_box(
              @locus.BoxVisual::solid(@locus.Color::from_u32_rgba(0x06b6d4ffU)),
            ),
            rect=@locus.Rect::new(80.0, 20.0, 36.0, 20.0),
          )
          let scap = scene.create_node(
            visual=@locus.NodeVisual::from_text_run(
              @locus.TextRunVisual::new(@locus.Color::black()),
            ),
            rect=@locus.Rect::new(132.0, 16.0, 112.0, 20.0),
          )
          let _ = scene.append_child(scene.root(), sb1)
          let _ = scene.append_child(scene.root(), sb2)
          let _ = scene.append_child(scene.root(), scap)
          spark_caption_node.val = scap
        })
        ..a11y_nodes(build_sparkline_a11y_nodes())
        ..on_prepare(pctx => {
          if pctx.scene().contains(spark_caption_node.val) {
            let fs = pctx.font_scale()
            if pctx.is_reconnect_resync() || spark_last_font_scale.val != fs {
              spark_last_font_scale.val = fs
              let _ = pctx.measure_and_attach_text(
                spark_caption_node.val,
                "Spark #" + item_key.to_string(),
                style=@layout.TextStyle::default().with_font_size(11.0 * fs),
                max_width=112.0,
              )
            }
          }
        })
        .mount()

        // Footer card providing scrollable overflow inside Detail Scroll View.
        @ui.box(sctx)
        ..style(
          @layout.flex_column()
          .with_size(@layout.percent(1.0), @layout.px(360.0))
          .with_padding(@layout.edges_uniform(12.0))
          .with_flex_shrink(0.0),
        )
        ..bind_background(() => if sctx.dark_mode() { card_dark } else { card_light })
        ..border(border_col, 1.0)
        ..corner_radius(8.0)
        ..a11y(role=@ui_wire.A11yRole::Group, label="Detail Footer Card")
        ..children(fctx => {
          @ui.text(fctx, () => "Draft length: " + note_text.get().length().to_string())
          ..font_size(13.0)
          ..color(muted_ink)
          ..a11y(role=@ui_wire.A11yRole::Text, label="Detail Draft Summary")
          .mount()
        })
        .mount()
      })
      .mount()
    })
    .mount()

    @ui.bottom_sheet(st, controller=sheet_ctrl)
    ..a11y(role=@ui_wire.A11yRole::Sheet, label="Detail Action Sheet")
    .mount()
  })
  .mount()
}

///|
/// Q-03 complete composable multi-page navigation, bottom-sheet, reactive environment,
/// and multi-instance `@locus` 2D vector canvas golden blueprint (`D-05`, zero `ignore(`).
pub fn nav_canvas_golden_root(ctx : @ui.ViewCtx) -> Unit {
  let nav_ctrl = @ui.NavController::new()
  let search_query = ctx.atom("")
  let initial_items = Array::makei(24, i => make_nav_canvas_card_item(i))
  let items = ctx.scope().with_scope(() => @delta.rx_list(ctx.runtime(), initial_items))

  let light_bg = @ui.Color::rgb(241, 245, 249)
  let dark_bg = @ui.Color::rgb(15, 23, 42)
  let card_light = @ui.Color::rgb(255, 255, 255)
  let card_dark = @ui.Color::rgb(30, 41, 59)
  let ink_light = @ui.Color::rgb(15, 23, 42)
  let ink_dark = @ui.Color::rgb(248, 250, 252)
  let muted_ink = @ui.Color::rgb(100, 116, 139)
  let border_col = @ui.Color::rgb(203, 213, 225)

  @ui.navigation_stack(
    ctx,
    controller=nav_ctrl,
    root_key="home",
    root=home_ctx => {
      @ui.column(home_ctx)
      ..bind_style(() => {
        let sa = home_ctx.safe_area()
        let kb = home_ctx.keyboard_inset()
        @layout.flex_column()
        .with_size(@layout.percent(1.0), @layout.percent(1.0))
        .with_padding(
          @layout.LengthPercentageEdges::new(
            @layout.lp_px(sa.top() + 8.0),
            @layout.lp_px(sa.right() + 12.0),
            @layout.lp_px(sa.bottom() + kb + 8.0),
            @layout.lp_px(sa.left() + 12.0),
          ),
        )
        .with_gap(@layout.lp_px(8.0), @layout.lp_px(8.0))
      })
      ..bind_background(() => {
        if home_ctx.dark_mode() {
          dark_bg
        } else {
          light_bg
        }
      })
      ..a11y(role=@ui_wire.A11yRole::Group, label="Main List Page")
      ..children(page => {
        @ui.text(page, () => {
          let sa = page.safe_area()
          let mode = if page.dark_mode() { "Dark" } else { "Light" }
          "Env:" +
          mode +
          " FS:" +
          format_scale_tenths(page.font_scale()) +
          " KB:" +
          page.keyboard_inset().to_int().to_string() +
          " SA:" +
          sa.top().to_int().to_string() +
          "/" +
          sa.bottom().to_int().to_string() +
          " Q:" +
          search_query.get()
        })
        ..font_size(14.0)
        ..bind_color(() => if page.dark_mode() { ink_dark } else { ink_light })
        ..a11y(role=@ui_wire.A11yRole::Header, label="Env Status Bar")
        .mount()

        @ui.text_field(page)
        ..value("")
        ..placeholder("Filter items...")
        ..font_size(14.0)
        ..a11y(role=@ui_wire.A11yRole::TextField, label="Search Input")
        ..on_change(q => search_query.set(q))
        .mount()

        @ui.virtual_list(
          page,
          items,
          key_of=it => it.key,
          estimate_size=estimate_nav_canvas_card,
          overscan=1,
          render_row=(row_ctx, item_ctx) => {
            let k = item_ctx.key()
            let initial = item_ctx.peek_item()
            @ui.box(row_ctx)
            ..style(
              @layout.flex_column()
              .with_padding(@layout.edges_uniform(10.0))
              .with_margin(
                @layout.DimensionEdges::new(
                  @layout.px(0.0),
                  @layout.px(0.0),
                  @layout.px(8.0),
                  @layout.px(0.0),
                ),
              )
              .with_gap(@layout.lp_px(4.0), @layout.lp_px(4.0)),
            )
            ..bind_background(() => {
              if row_ctx.dark_mode() {
                card_dark
              } else {
                card_light
              }
            })
            ..border(border_col, 1.0)
            ..corner_radius(10.0)
            ..a11y(
              role=@ui_wire.A11yRole::Group,
              label="List Card " + k.to_string(),
            )
            ..children(card => {
              @ui.row(card)
              ..style(
                @layout.flex_row()
                .with_align_items(@layout.AlignItems::Center)
                .with_gap(@layout.lp_px(8.0), @layout.lp_px(8.0)),
              )
              ..a11y(
                role=@ui_wire.A11yRole::Group,
                label="List Card Row " + k.to_string(),
              )
              ..children(hdr => {
                @ui.column(hdr)
                ..style(
                  @layout.flex_column()
                  .with_flex_grow(1.0)
                  .with_flex_basis(@layout.px(0.0))
                  .with_min_width(@layout.px(0.0))
                  .with_gap(@layout.lp_px(2.0), @layout.lp_px(2.0)),
                )
                ..a11y(
                  role=@ui_wire.A11yRole::Group,
                  label="List Card Info " + k.to_string(),
                )
                ..children(info => {
                  @ui.text(info, () => item_ctx.item().title)
                  ..font_size(14.0)
                  ..bind_color(() => {
                    if info.dark_mode() {
                      ink_dark
                    } else {
                      ink_light
                    }
                  })
                  ..a11y(
                    role=@ui_wire.A11yRole::Text,
                    label="List Card Title " + k.to_string(),
                  )
                  .mount()

                  @ui.text(info, () => item_ctx.item().summary)
                  ..font_size(12.0)
                  ..color(muted_ink)
                  ..a11y(
                    role=@ui_wire.A11yRole::Text,
                    label="List Card Summary " + k.to_string(),
                  )
                  .mount()
                })
                .mount()

                @ui.button(hdr, () => "Open")
                ..style(
                  @layout.flex_row()
                  .with_align_items(@layout.AlignItems::Center)
                  .with_justify_content(@layout.JustifyContent::Center)
                  .with_padding(@layout.edges_xy(10.0, 6.0))
                  .with_flex_shrink(0.0),
                )
                ..a11y(
                  role=@ui_wire.A11yRole::Button,
                  label="Open Item " + k.to_string(),
                )
                ..on_press(() => {
                  hdr.trigger_haptic(@ui_wire.HapticKind::Light)
                  let _ = nav_ctrl.push(
                    "detail-" + k.to_string(),
                    detail_ctx => {
                      build_detail_page(detail_ctx, nav_ctrl, k, initial.title)
                    },
                  )
                })
                .mount()
              })
              .mount()
            })
            .mount()
          },
        )
        ..style(@layout.flex_column().with_flex_grow(1.0))
        ..a11y(role=@ui_wire.A11yRole::ScrollArea, label="Main Card List")
        .mount()
      })
      .mount()
    },
  )
  ..style(
    @layout.flex_column().with_size(
      @layout.percent(1.0),
      @layout.percent(1.0),
    ),
  )
  ..a11y(role=@ui_wire.A11yRole::Group, label="Main NavStack")
  .mount()
}
