///|
/// Immutable row model for the 200-round Perceus RC & native resource endurance suite (`D-03`, `R-04`).
#derive(Eq, @debug.Debug)
pub(all) struct EnduranceRowItem {
  key : Int32
  title : String
  body : String
  expanded : Bool
  multiline : Bool
}

///|
fn make_endurance_row_item(index : Int32) -> EnduranceRowItem {
  let key = index + 1
  let expanded = key % 3 == 0
  let multiline = key % 5 == 0
  let title = if multiline {
    "Endurance Note #" + key.to_string()
  } else {
    "Endurance Row #" + key.to_string()
  }
  let body = if expanded {
    "Expanded variable-height item #" +
    key.to_string() +
    " exercising Fenwick height updates and 4-party text pool cleanup."
  } else {
    "Compact item #" + key.to_string()
  }
  { key, title, body, expanded, multiline, }
}

///|
/// Immutable 50,000-row read-only seed array lazily constructed once and copied into
/// a fresh `@delta.RxList` + Fenwick height tree on every endurance round (`D-03`).
let endurance_seed_cache : Ref[Array[EnduranceRowItem]?] = Ref(None)

///|
fn get_endurance_seed_50k() -> Array[EnduranceRowItem] {
  match endurance_seed_cache.val {
    Some(arr) => arr
    None => {
      let arr = Array::makei(50000, i => make_endurance_row_item(i))
      endurance_seed_cache.val = Some(arr)
      arr
    }
  }
}

///|
fn estimate_endurance_item(
  item : EnduranceRowItem,
  _key : Int32,
) -> (Double, Double) {
  let base_h = if item.multiline { 124.0 } else { 92.0 }
  let extra_h = if item.expanded { 28.0 } else { 0.0 }
  (358.0, base_h + extra_h)
}

///|
fn build_endurance_canvas_a11y(
  bar_x : Double,
  drag_count : Int32,
) -> Array[@ui_wire.WireCanvasA11yNode] {
  [
    @ui_wire.WireCanvasA11yNode::new(
      item_id=1,
      role=@ui_wire.A11yRole::Adjustable,
      actions_mask=@ui_wire.CANVAS_A11Y_ACTION_ACTIVATE |
        @ui_wire.CANVAS_A11Y_ACTION_INCREMENT |
        @ui_wire.CANVAS_A11Y_ACTION_DECREMENT,
      rect=@ui_wire.WireRect::new(bar_x, 36.0, 44.0, 56.0),
      label="Endurance Primary Bar",
      value="drags=" + drag_count.to_string(),
    ),
  ]
}

///|
fn build_endurance_detail_page(
  detail_ctx : @ui.ViewCtx,
  nav_ctrl : @ui.NavController,
  items : @delta.RxList[EnduranceRowItem],
  sheet_taps : @delta.Atom[Int32],
  canvas_drags : @delta.Atom[Int32],
) -> Unit {
  let light_bg = @ui.Color::rgb(241, 245, 249)
  let dark_bg = @ui.Color::rgb(15, 23, 42)
  let card_light = @ui.Color::rgb(255, 255, 255)
  let card_dark = @ui.Color::rgb(30, 41, 59)
  let ink_light = @ui.Color::rgb(15, 23, 42)
  let ink_dark = @ui.Color::rgb(248, 250, 252)
  let border_col = @ui.Color::rgb(203, 213, 225)

  let sheet_ctrl = @ui.BottomSheetController::new()
  let canvas_ctrl = @ui.CanvasController::new()

  let detail_stack_ref : Ref[@ui.ViewHandle] = Ref(@ui.ViewHandle::invalid())
  let open_sheet_btn_ref : Ref[@ui.ViewHandle] = Ref(@ui.ViewHandle::invalid())
  let pop_btn_ref : Ref[@ui.ViewHandle] = Ref(@ui.ViewHandle::invalid())
  let canvas_handle_ref : Ref[@ui.ViewHandle] = Ref(@ui.ViewHandle::invalid())
  let detail_scroll_ref : Ref[@ui.ViewHandle] = Ref(@ui.ViewHandle::invalid())
  let sheet_handle_ref : Ref[@ui.ViewHandle] = Ref(@ui.ViewHandle::invalid())
  let sheet_events = detail_ctx.atom(0)
  let detail_scroll_events = detail_ctx.atom(0)

  let bar1_node : Ref[@locus.SceneNodeId] = Ref(@locus.SceneNodeId::none())
  let bar2_node : Ref[@locus.SceneNodeId] = Ref(@locus.SceneNodeId::none())
  let guide_node : Ref[@locus.SceneNodeId] = Ref(@locus.SceneNodeId::none())
  let caption_node : Ref[@locus.SceneNodeId] = Ref(@locus.SceneNodeId::none())
  let bar1_x_ref = Ref(20.0)
  let drag_pid = Ref(-1)
  let drag_offset_x = Ref(0.0)
  let drag_count_ref = Ref(0)
  let last_caption_text = Ref("")

  detail_stack_ref.val = @ui.stack(detail_ctx)
    ..style(
      @layout.flex_column().with_size(
        @layout.percent(1.0),
        @layout.percent(1.0),
      ),
    )
    ..bind_background(() => {
      if detail_ctx.dark_mode() {
        dark_bg
      } else {
        light_bg
      }
    })
    ..a11y(role=@ui_wire.A11yRole::Group, label="Endurance Detail Stack")
    ..children(st => {
      @ui.column(st)
      ..bind_style(() => {
        let sa = st.safe_area()
        @layout.flex_column()
        .with_position(@layout.Position::Absolute)
        .with_inset(@layout.dim_edges_uniform(@layout.px(0.0)))
        .with_size(@layout.percent(1.0), @layout.percent(1.0))
        .with_padding(
          @layout.LengthPercentageEdges::new(
            @layout.lp_px(sa.top() + 8.0),
            @layout.lp_px(sa.right() + 12.0),
            @layout.lp_px(sa.bottom() + 8.0),
            @layout.lp_px(sa.left() + 12.0),
          ),
        )
        .with_gap(@layout.lp_px(8.0), @layout.lp_px(8.0))
      })
      ..a11y(role=@ui_wire.A11yRole::Group, label="Endurance Detail Content")
      ..children(content => {
        @ui.row(content)
        ..style(
          @layout.flex_row()
          .with_align_items(@layout.AlignItems::Center)
          .with_gap(@layout.lp_px(8.0), @layout.lp_px(8.0)),
        )
        ..a11y(
          role=@ui_wire.A11yRole::Group,
          label="Endurance Detail Header Row",
        )
        ..children(hdr => {
          @ui.text(hdr, () => {
            "Detail | Sheet:" +
            sheet_taps.get().to_string() +
            " | Drag:" +
            canvas_drags.get().to_string() +
            " | Rows:" +
            items.length().get().to_string()
          })
          ..style(
            @layout.flex_column()
            .with_flex_grow(1.0)
            .with_flex_basis(@layout.px(0.0))
            .with_min_width(@layout.px(0.0)),
          )
          ..font_size(14.0)
          ..bind_color(() => if hdr.dark_mode() { ink_dark } else { ink_light })
          ..a11y(
            role=@ui_wire.A11yRole::Header,
            label="Endurance Detail Header",
          )
          .mount()

          open_sheet_btn_ref.val = @ui.button(hdr, () => "Sheet")
            ..background(@ui.Color::rgb(15, 118, 110))
            ..a11y(role=@ui_wire.A11yRole::Button, label="Endurance Open Sheet")
            ..on_press(() => {
              // Deliberate Perceus RC cycle bait: captures handle Refs, controllers, 50k RxList, and ViewCtx.
              if open_sheet_btn_ref.val.is_valid() &&
                detail_stack_ref.val.is_valid() &&
                nav_ctrl.is_mounted() &&
                canvas_ctrl.is_mounted() &&
                items.peek_length() > 0 {
                hdr.trigger_haptic(@ui_wire.HapticKind::Selection)
                let _ = sheet_ctrl.open(
                  sheet_ctx => {
                    let sheet_btn_ref : Ref[@ui.ViewHandle] = Ref(
                      @ui.ViewHandle::invalid(),
                    )
                    let close_btn_ref : Ref[@ui.ViewHandle] = Ref(
                      @ui.ViewHandle::invalid(),
                    )
                    let local_taps = sheet_ctx.atom(0)
                    @ui.box(sheet_ctx)
                    ..style(
                      @layout.flex_column()
                      .with_padding(@layout.edges_uniform(12.0))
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
                    ..a11y(
                      role=@ui_wire.A11yRole::Sheet,
                      label="Endurance Sheet Panel",
                    )
                    ..children(panel => {
                      @ui.text(panel, () => {
                        "Endurance Sheet (" + local_taps.get().to_string() + ")"
                      })
                      ..font_size(14.0)
                      ..bind_color(() => {
                        if panel.dark_mode() {
                          ink_dark
                        } else {
                          ink_light
                        }
                      })
                      ..a11y(
                        role=@ui_wire.A11yRole::Header,
                        label="Endurance Sheet Title",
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
                        label="Endurance Sheet Buttons",
                      )
                      ..children(srow => {
                        sheet_btn_ref.val = @ui.button(srow, () => "Bump")
                          ..a11y(
                            role=@ui_wire.A11yRole::Button,
                            label="Endurance Sheet Action",
                          )
                          ..on_press(() => {
                            // Deliberate Perceus RC self-capture bait inside sheet button callback.
                            if sheet_btn_ref.val.is_valid() &&
                              detail_stack_ref.val.is_valid() &&
                              sheet_ctrl.is_mounted() &&
                              canvas_ctrl.is_mounted() &&
                              nav_ctrl.is_mounted() &&
                              items.peek_length() > 0 {
                              srow.trigger_haptic(@ui_wire.HapticKind::Light)
                              local_taps.update(v => v + 1)
                              sheet_taps.update(v => v + 1)
                            }
                          })
                          .handle()

                        close_btn_ref.val = @ui.button(srow, () => "Close")
                          ..background(@ui.Color::rgb(100, 116, 139))
                          ..a11y(
                            role=@ui_wire.A11yRole::Button,
                            label="Endurance Sheet Close",
                          )
                          ..on_press(() => {
                            if close_btn_ref.val.is_valid() &&
                              nav_ctrl.is_mounted() {
                              let _ = sheet_ctrl.dismiss()
                            }
                          })
                          .handle()
                      })
                      .mount()
                    })
                    .mount()
                  },
                  key="endurance-sheet",
                )
              }
            })
            .handle()

          pop_btn_ref.val = @ui.button(hdr, () => "Back")
            ..background(@ui.Color::rgb(71, 85, 105))
            ..a11y(role=@ui_wire.A11yRole::Button, label="Endurance Pop Detail")
            ..on_press(() => {
              if pop_btn_ref.val.is_valid() && items.peek_length() > 0 {
                let _ = nav_ctrl.pop()
              }
            })
            .handle()
        })
        .mount()

        canvas_handle_ref.val = @ui.canvas_view(content)
          ..style(
            @layout.BoxStyle::default()
            .with_size(@layout.px(320.0), @layout.px(120.0))
            .with_flex_shrink(0.0),
          )
          ..background(@ui.Color::rgb(248, 250, 252))
          ..border(border_col, 1.0)
          ..corner_radius(10.0)
          ..a11y(role=@ui_wire.A11yRole::Canvas, label="Endurance Canvas")
          ..controller(canvas_ctrl)
          ..setup((scene, _router, _scope) => {
            let b1 = scene.create_node(
              visual=@locus.NodeVisual::from_box(
                @locus.BoxVisual::solid(
                  @locus.Color::from_u32_rgba(0x2563ebffU),
                ),
              ),
              rect=@locus.Rect::new(bar1_x_ref.val, 36.0, 44.0, 56.0),
            )
            let b2 = scene.create_node(
              visual=@locus.NodeVisual::from_box(
                @locus.BoxVisual::solid(
                  @locus.Color::from_u32_rgba(0x10b981ffU),
                ),
              ),
              rect=@locus.Rect::new(180.0, 36.0, 44.0, 56.0),
            )
            let g = scene.create_node(
              visual=@locus.NodeVisual::from_box(
                @locus.BoxVisual::solid(
                  @locus.Color::from_u32_rgba(0xf59e0b80U),
                ),
              ),
              rect=@locus.Rect::new(16.0, 20.0, 240.0, 10.0),
            )
            let cap = scene.create_node(
              visual=@locus.NodeVisual::from_text_run(
                @locus.TextRunVisual::new(@locus.Color::black()),
              ),
              rect=@locus.Rect::new(16.0, 2.0, 240.0, 16.0),
            )
            let _ = scene.append_child(scene.root(), b1)
            let _ = scene.append_child(scene.root(), b2)
            let _ = scene.append_child(scene.root(), g)
            let _ = scene.append_child(scene.root(), cap)
            bar1_node.val = b1
            bar2_node.val = b2
            guide_node.val = g
            caption_node.val = cap
          })
          ..a11y_nodes(build_endurance_canvas_a11y(bar1_x_ref.val, 0))
          ..on_prepare(pctx => {
            if pctx.is_reconnect_resync() {
              drag_pid.val = -1
            }
            if pctx.scene().contains(caption_node.val) {
              let label = "Endurance Canvas D=" + drag_count_ref.val.to_string()
              if pctx.is_reconnect_resync() || last_caption_text.val != label {
                last_caption_text.val = label
                let _ = pctx.measure_and_attach_text(
                  caption_node.val,
                  label,
                  style=@layout.TextStyle::default().with_font_size(
                    12.0 * pctx.font_scale(),
                  ),
                  max_width=240.0,
                )
              }
            }
          })
          ..on_pointer(pctx => {
            // Deliberate Perceus RC self-capture bait inside canvas pointer callback.
            if !canvas_handle_ref.val.is_valid() ||
              !detail_stack_ref.val.is_valid() ||
              !canvas_ctrl.is_mounted() ||
              !nav_ctrl.is_mounted() ||
              items.peek_length() <= 0 {
              return
            }
            let pid = pctx.pointer_id()
            match pctx.kind() {
              Down =>
                match pctx.dispatch().target() {
                  Some(t) if t == bar1_node.val => {
                    let _ = pctx.set_pointer_capture(t)
                    pctx.prevent_parent_scroll()
                    drag_pid.val = pid
                    drag_offset_x.val = pctx.x() - bar1_x_ref.val
                  }
                  _ => ()
                }
              Move =>
                if pid == drag_pid.val &&
                  pctx.captured_node() == Some(bar1_node.val) {
                  pctx.consume()
                  pctx.prevent_parent_scroll()
                  let next_x = (pctx.x() - drag_offset_x.val)
                    .round()
                    .max(0.0)
                    .min(132.0)
                  if next_x != bar1_x_ref.val {
                    bar1_x_ref.val = next_x
                    drag_count_ref.val = drag_count_ref.val + 1
                    canvas_drags.set(drag_count_ref.val)
                    let _ = pctx
                      .scene()
                      .set_rect(
                        bar1_node.val,
                        @locus.Rect::new(next_x, 36.0, 44.0, 56.0),
                      )
                    pctx.set_a11y_nodes(
                      build_endurance_canvas_a11y(next_x, drag_count_ref.val),
                    )
                    if sheet_ctrl.is_mounted() {
                      content.trigger_haptic(@ui_wire.HapticKind::Selection)
                    }
                  }
                }
              Up | Cancel =>
                if pid == drag_pid.val {
                  let _ = pctx.release_pointer_capture()
                  pctx.allow_parent_scroll()
                  pctx.consume()
                  drag_pid.val = -1
                }
            }
          })
          .handle()

        detail_scroll_ref.val = @ui.scroll_view(content)
          ..style(
            @layout.flex_column()
            .with_size(@layout.percent(1.0), @layout.px(44.0))
            .with_flex_shrink(0.0),
          )
          ..vertical(true)
          ..a11y(
            role=@ui_wire.A11yRole::ScrollArea,
            label="Endurance Detail Scroll",
          )
          ..on_scroll(ev => {
            // Deliberate Perceus RC self-capture bait on scroll_view.on_scroll.
            if detail_scroll_ref.val.is_valid() &&
              detail_stack_ref.val.is_valid() &&
              sheet_handle_ref.val.is_valid() &&
              nav_ctrl.is_mounted() &&
              canvas_ctrl.is_mounted() &&
              items.peek_length() > 0 &&
              ev.offset_y() >= 0.0 {
              detail_scroll_events.update(v => v + 1)
            }
          })
          ..children(sc => {
            @ui.text(sc, () => {
              "Scroll:" +
              detail_scroll_events.get().to_string() +
              " | SheetEv:" +
              sheet_events.get().to_string()
            })
            ..font_size(12.0)
            ..bind_color(() => if sc.dark_mode() { ink_dark } else { ink_light })
            ..a11y(
              role=@ui_wire.A11yRole::Text,
              label="Endurance Detail Scroll Status",
            )
            .mount()
          })
          .handle()
      })
      .mount()

      sheet_handle_ref.val = @ui.bottom_sheet(st, controller=sheet_ctrl)
        ..a11y(role=@ui_wire.A11yRole::Sheet, label="Endurance Bottom Sheet")
        ..on_dismiss(() => {
          // Deliberate Perceus RC self-capture bait on bottom_sheet.on_dismiss.
          if sheet_handle_ref.val.is_valid() &&
            detail_stack_ref.val.is_valid() &&
            detail_scroll_ref.val.is_valid() &&
            sheet_ctrl.is_mounted() &&
            nav_ctrl.is_mounted() &&
            canvas_ctrl.is_mounted() &&
            items.peek_length() > 0 {
            sheet_events.update(v => v + 1)
          }
        })
        ..on_transaction_cancel(tx => {
          // Deliberate Perceus RC self-capture bait on bottom_sheet.on_transaction_cancel.
          if tx > 0 &&
            sheet_handle_ref.val.is_valid() &&
            detail_stack_ref.val.is_valid() &&
            sheet_ctrl.is_mounted() &&
            nav_ctrl.is_mounted() &&
            items.peek_length() > 0 {
            sheet_events.update(v => v + 1)
          }
        })
        ..on_transaction_commit(tx => {
          // Deliberate Perceus RC self-capture bait on bottom_sheet.on_transaction_commit.
          if tx > 0 &&
            sheet_handle_ref.val.is_valid() &&
            detail_stack_ref.val.is_valid() &&
            sheet_ctrl.is_mounted() &&
            nav_ctrl.is_mounted() &&
            items.peek_length() > 0 {
            sheet_events.update(v => v + 1)
          }
        })
        .handle()
    })
    .handle()
}

///|
/// Composite 200-round Perceus RC self-capture & native resource endurance root (`D-03`, `R-04`, zero `ignore(`).
/// Simultaneously mounts nested rounded cards, a 50,000-row variable-height editable `virtual_list`,
/// `navigation_stack` detail push/pop, `bottom_sheet`, and `@locus` `canvas_view` with deliberate
/// self-capturing `Ref[ViewHandle]`, controller, `RxList`, and `ViewCtx` closures.
pub fn endurance_composite_root(ctx : @ui.ViewCtx) -> Unit {
  let nav_ctrl = @ui.NavController::new()
  let items = ctx
    .scope()
    .with_scope(() => @delta.rx_list(ctx.runtime(), get_endurance_seed_50k()))
  let card_taps = ctx.atom(0)
  let last_edit = ctx.atom("Init")
  let sheet_taps = ctx.atom(0)
  let canvas_drags = ctx.atom(0)
  let list_scroll_events = ctx.atom(0)
  let nav_tx_events = ctx.atom(0)

  let nav_stack_ref : Ref[@ui.ViewHandle] = Ref(@ui.ViewHandle::invalid())
  let outer_card_ref : Ref[@ui.ViewHandle] = Ref(@ui.ViewHandle::invalid())
  let inner_card_ref : Ref[@ui.ViewHandle] = Ref(@ui.ViewHandle::invalid())
  let card_btn_ref : Ref[@ui.ViewHandle] = Ref(@ui.ViewHandle::invalid())
  let push_btn_ref : Ref[@ui.ViewHandle] = Ref(@ui.ViewHandle::invalid())
  let list_handle_ref : Ref[@ui.ViewHandle] = Ref(@ui.ViewHandle::invalid())

  let light_bg = @ui.Color::rgb(241, 245, 249)
  let dark_bg = @ui.Color::rgb(15, 23, 42)
  let card_light = @ui.Color::rgb(255, 255, 255)
  let card_dark = @ui.Color::rgb(30, 41, 59)
  let inner_light = @ui.Color::rgb(248, 250, 252)
  let inner_dark = @ui.Color::rgb(51, 65, 85)
  let ink_light = @ui.Color::rgb(15, 23, 42)
  let ink_dark = @ui.Color::rgb(248, 250, 252)
  let muted_ink = @ui.Color::rgb(100, 116, 139)
  let border_col = @ui.Color::rgb(203, 213, 225)

  nav_stack_ref.val = @ui.navigation_stack(ctx, controller=nav_ctrl, root_key="endurance-home", root=home_ctx => {
    @ui.column(home_ctx)
    ..bind_style(() => {
      let sa = home_ctx.safe_area()
      @layout.flex_column()
      .with_size(@layout.percent(1.0), @layout.percent(1.0))
      .with_padding(
        @layout.LengthPercentageEdges::new(
          @layout.lp_px(sa.top() + 8.0),
          @layout.lp_px(sa.right() + 12.0),
          @layout.lp_px(sa.bottom() + 8.0),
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
    ..a11y(role=@ui_wire.A11yRole::Group, label="Endurance Home Page")
    ..children(page => {
      // Nested rounded card with reactive header & interactive buttons.
      outer_card_ref.val = @ui.box(page)
        ..style(
          @layout.flex_column()
          .with_padding(@layout.edges_uniform(10.0))
          .with_gap(@layout.lp_px(6.0), @layout.lp_px(6.0)),
        )
        ..bind_background(() => {
          if page.dark_mode() {
            card_dark
          } else {
            card_light
          }
        })
        ..border(border_col, 1.0)
        ..corner_radius(14.0)
        ..a11y(role=@ui_wire.A11yRole::Group, label="Endurance Outer Card")
        ..children(outer => {
          inner_card_ref.val = @ui.box(outer)
            ..style(
              @layout.flex_column()
              .with_padding(@layout.edges_uniform(8.0))
              .with_gap(@layout.lp_px(4.0), @layout.lp_px(4.0)),
            )
            ..bind_background(() => {
              if outer.dark_mode() {
                inner_dark
              } else {
                inner_light
              }
            })
            ..border(border_col, 1.0)
            ..corner_radius(10.0)
            ..a11y(role=@ui_wire.A11yRole::Group, label="Endurance Inner Card")
            ..children(inner => {
              @ui.text(inner, () => {
                "Endurance | Taps:" +
                card_taps.get().to_string() +
                " | Rows:" +
                items.length().get().to_string() +
                " | Edit:" +
                last_edit.get() +
                " | Sheet:" +
                sheet_taps.get().to_string() +
                " | Drag:" +
                canvas_drags.get().to_string()
              })
              ..font_size(13.0)
              ..bind_color(() => {
                if inner.dark_mode() {
                  ink_dark
                } else {
                  ink_light
                }
              })
              ..a11y(role=@ui_wire.A11yRole::Header, label="Endurance Header")
              .mount()
            })
            .handle()

          @ui.row(outer)
          ..style(
            @layout.flex_row().with_gap(@layout.lp_px(8.0), @layout.lp_px(8.0)),
          )
          ..a11y(role=@ui_wire.A11yRole::Group, label="Endurance Toolbar")
          ..children(bar => {
            card_btn_ref.val = @ui.button(bar, () => "Tap Card")
              ..a11y(
                role=@ui_wire.A11yRole::Button,
                label="Endurance Card Action",
              )
              ..on_press(() => {
                // Deliberate Perceus RC self-capture bait: captures handle Refs, NavController, 50k RxList, and ViewCtx.
                if card_btn_ref.val.is_valid() &&
                  outer_card_ref.val.is_valid() &&
                  inner_card_ref.val.is_valid() &&
                  list_handle_ref.val.is_valid() &&
                  nav_ctrl.is_mounted() {
                  bar.trigger_haptic(@ui_wire.HapticKind::Light)
                  card_taps.update(v => v + 1)
                  match items.peek_at(0) {
                    Some(cur) => {
                      let next_exp = !cur.expanded
                      let next_body = if next_exp {
                        "Expanded row #1 after tap " +
                        card_taps.peek().to_string()
                      } else {
                        "Compact row #1"
                      }
                      items.set(0, {
                        ..cur,
                        expanded: next_exp,
                        body: next_body,
                      })
                    }
                    None => ()
                  }
                }
              })
              .handle()

            push_btn_ref.val = @ui.button(bar, () => "Open Detail")
              ..background(@ui.Color::rgb(15, 118, 110))
              ..a11y(
                role=@ui_wire.A11yRole::Button,
                label="Endurance Push Detail",
              )
              ..on_press(() => {
                if push_btn_ref.val.is_valid() &&
                  outer_card_ref.val.is_valid() &&
                  items.peek_length() > 0 {
                  bar.trigger_haptic(@ui_wire.HapticKind::Selection)
                  let _ = nav_ctrl.push("endurance-detail", detail_ctx => {
                    build_endurance_detail_page(
                      detail_ctx, nav_ctrl, items, sheet_taps, canvas_drags,
                    )
                  })
                }
              })
              .handle()
          })
          .mount()
        })
        .handle()

      // 50,000-row variable-height virtual_list with editable text_field rows.
      list_handle_ref.val = @ui.virtual_list(
          page,
          items,
          key_of=it => it.key,
          estimate_size=estimate_endurance_item,
          overscan=1,
          render_row=(row_ctx, item_ctx) => {
            let k = item_ctx.key()
            let initial = item_ctx.peek_item()
            let row_card_ref : Ref[@ui.ViewHandle] = Ref(
              @ui.ViewHandle::invalid(),
            )
            let row_input_ref : Ref[@ui.ViewHandle] = Ref(
              @ui.ViewHandle::invalid(),
            )
            row_card_ref.val = @ui.box(row_ctx)
              ..style(
                @layout.flex_column()
                .with_padding(@layout.edges_uniform(8.0))
                .with_margin(
                  @layout.DimensionEdges::new(
                    @layout.px(0.0),
                    @layout.px(0.0),
                    @layout.px(6.0),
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
                label="Endurance Row Card " + k.to_string(),
              )
              ..children(card => {
                @ui.text(card, () => {
                  let it = item_ctx.item()
                  "[" + item_ctx.index().to_string() + "] " + it.title
                })
                ..font_size(13.0)
                ..bind_color(() => {
                  if card.dark_mode() {
                    ink_dark
                  } else {
                    ink_light
                  }
                })
                ..a11y(
                  role=@ui_wire.A11yRole::Text,
                  label="Endurance Row Title " + k.to_string(),
                )
                .mount()

                @ui.text(card, () => item_ctx.item().body)
                ..font_size(11.0)
                ..color(muted_ink)
                ..a11y(
                  role=@ui_wire.A11yRole::Text,
                  label="Endurance Row Body " + k.to_string(),
                )
                .mount()

                if initial.multiline {
                  row_input_ref.val = @ui.multiline_text_field(card)
                    ..value("Note #" + k.to_string())
                    ..placeholder("Multiline #" + k.to_string())
                    ..font_size(13.0)
                    ..a11y(
                      role=@ui_wire.A11yRole::TextField,
                      label="Endurance Row Input " + k.to_string(),
                    )
                    ..on_change(next_val => {
                      // Deliberate Perceus RC self-capture bait inside row text_field callback.
                      if row_input_ref.val.is_valid() &&
                        row_card_ref.val.is_valid() &&
                        nav_ctrl.is_mounted() &&
                        items.peek_length() > 0 {
                        card.trigger_haptic(@ui_wire.HapticKind::Selection)
                        last_edit.set(next_val)
                      }
                    })
                    .handle()
                } else {
                  row_input_ref.val = @ui.text_field(card)
                    ..value("Draft #" + k.to_string())
                    ..placeholder("Edit #" + k.to_string())
                    ..font_size(13.0)
                    ..a11y(
                      role=@ui_wire.A11yRole::TextField,
                      label="Endurance Row Input " + k.to_string(),
                    )
                    ..on_change(next_val => {
                      // Deliberate Perceus RC self-capture bait inside row text_field callback.
                      if row_input_ref.val.is_valid() &&
                        row_card_ref.val.is_valid() &&
                        nav_ctrl.is_mounted() &&
                        items.peek_length() > 0 {
                        card.trigger_haptic(@ui_wire.HapticKind::Selection)
                        last_edit.set(next_val)
                      }
                    })
                    .handle()
                }
              })
              .handle()
          },
        )
        ..style(@layout.flex_column().with_flex_grow(1.0))
        ..a11y(
          role=@ui_wire.A11yRole::ScrollArea,
          label="Endurance Virtual List",
        )
        ..on_scroll(ev => {
          // Deliberate Perceus RC self-capture bait on virtual_list.on_scroll.
          if list_handle_ref.val.is_valid() &&
            outer_card_ref.val.is_valid() &&
            nav_stack_ref.val.is_valid() &&
            nav_ctrl.is_mounted() &&
            items.peek_length() > 0 &&
            ev.offset_y() >= 0.0 {
            list_scroll_events.update(v => v + 1)
          }
        })
        .handle()
    })
    .mount()
  })
  ..a11y(role=@ui_wire.A11yRole::Group, label="Endurance Nav Stack")
  ..on_transaction_cancel(tx => {
    // Deliberate Perceus RC self-capture bait on navigation_stack.on_transaction_cancel.
    if tx > 0 &&
      nav_stack_ref.val.is_valid() &&
      outer_card_ref.val.is_valid() &&
      list_handle_ref.val.is_valid() &&
      nav_ctrl.is_mounted() &&
      items.peek_length() > 0 {
      nav_tx_events.update(v => v + 1)
    }
  })
  ..on_transaction_commit(tx => {
    // Deliberate Perceus RC self-capture bait on navigation_stack.on_transaction_commit.
    if tx > 0 &&
      nav_stack_ref.val.is_valid() &&
      outer_card_ref.val.is_valid() &&
      list_handle_ref.val.is_valid() &&
      nav_ctrl.is_mounted() &&
      items.peek_length() > 0 {
      nav_tx_events.update(v => v + 1)
    }
  })
  .handle()
}
