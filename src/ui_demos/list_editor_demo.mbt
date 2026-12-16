///|
/// Immutable row model for Q-02 mixed-card virtual list demos (`D-04`).
#derive(Eq, @debug.Debug)
pub(all) struct ListEditorItem {
  key : Int32
  title : String
  body : String
  initial_input : String
  expanded : Bool
  has_avatar : Bool
  multiline : Bool
  is_otp : Bool
}

///|
fn make_list_editor_item(index : Int32) -> ListEditorItem {
  let key = index + 1
  let is_otp = key == 2
  let multiline = !is_otp && (key == 3 || key % 5 == 0)
  let has_avatar = key == 1 || key % 3 == 0
  let expanded = key % 4 == 0
  let title = if is_otp {
    "Verification Code Row #" + key.to_string()
  } else if multiline {
    "Multiline Notes Card #" + key.to_string()
  } else {
    "Contact Card #" + key.to_string()
  }
  let body = if expanded {
    "Expanded summary for item #" +
    key.to_string() +
    " with extra descriptive details that wrap across multiple lines inside the card layout."
  } else {
    "Item #" + key.to_string() + " status ready"
  }
  let initial_input = if is_otp {
    ""
  } else {
    "Draft #" + key.to_string()
  }
  {
    key,
    title,
    body,
    initial_input,
    expanded,
    has_avatar,
    multiline,
    is_otp,
  }
}

///|
fn estimate_list_editor_item(
  item : ListEditorItem,
  _key : Int32,
) -> (Double, Double) {
  let base_h = if item.multiline { 156.0 } else { 112.0 }
  let extra_h = if item.expanded { 36.0 } else { 0.0 }
  (358.0, base_h + extra_h)
}

///|
fn build_list_editor_scene(
  ctx : @ui.ViewCtx,
  row_count : Int32,
  root_label : String,
) -> Unit {
  let initial_items = Array::makei(row_count, i => make_list_editor_item(i))
  let items = ctx.scope().with_scope(() => @delta.rx_list(ctx.runtime(), initial_items))
  let next_inserted_key = ctx.atom(row_count + 1)
  let external_write_seq = ctx.atom(0)
  let key1_external_value = ctx.atom("Draft #1")
  let last_committed_text = ctx.atom("Draft #1")

  let light_bg = @ui.Color::rgb(241, 245, 249)
  let dark_bg = @ui.Color::rgb(15, 23, 42)
  let card_light = @ui.Color::rgb(255, 255, 255)
  let card_dark = @ui.Color::rgb(30, 41, 59)
  let ink_light = @ui.Color::rgb(15, 23, 42)
  let ink_dark = @ui.Color::rgb(248, 250, 252)
  let muted_ink = @ui.Color::rgb(100, 116, 139)
  let border_col = @ui.Color::rgb(203, 213, 225)

  @ui.column(ctx)
  ..bind_style(() => {
    let sa = ctx.safe_area()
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
  ..bind_background(() => if ctx.dark_mode() { dark_bg } else { light_bg })
  ..a11y(role=@ui_wire.A11yRole::Group, label=root_label)
  ..children(root => {
    // Dynamic multi-line header verifying nested flex_grow virtual_list convergence.
    @ui.text(root, () => {
      "Composable Virtual List (" +
      items.length().get().to_string() +
      " rows) | Key1: " +
      last_committed_text.get()
    })
    ..font_size(15.0)
    ..bind_color(() => if root.dark_mode() { ink_dark } else { ink_light })
    ..a11y(role=@ui_wire.A11yRole::Header, label="List Header Title")
    .mount()

    // Interactive toolbar for deterministic cross-host actions.
    @ui.row(root)
    ..style(@layout.flex_row().with_gap(@layout.lp_px(6.0), @layout.lp_px(6.0)))
    ..a11y(role=@ui_wire.A11yRole::Group, label="List Toolbar")
    ..children(bar => {
      @ui.button(bar, () => "Head+")
      ..a11y(role=@ui_wire.A11yRole::Button, label="Btn Head Insert")
      ..on_press(() => {
        let k = next_inserted_key.peek()
        next_inserted_key.set(k + 1)
        items.unshift({
          key: k,
          title: "Inserted Head #" + k.to_string(),
          body: "Newly inserted top card #" + k.to_string(),
          initial_input: "New #" + k.to_string(),
          expanded: false,
          has_avatar: true,
          multiline: false,
          is_otp: false,
        })
      })
      .mount()

      @ui.button(bar, () => "Swap")
      ..background(@ui.Color::rgb(15, 118, 110))
      ..a11y(role=@ui_wire.A11yRole::Button, label="Btn Reorder Top")
      ..on_press(() => {
        if items.peek_length() >= 2 {
          items.reorder([(0, 1), (1, 0)])
        }
      })
      .mount()

      @ui.button(bar, () => "Grow0")
      ..background(@ui.Color::rgb(180, 83, 9))
      ..a11y(role=@ui_wire.A11yRole::Button, label="Btn Grow Row 0")
      ..on_press(() => {
        match items.peek_at(0) {
          Some(cur) => {
            let next_exp = !cur.expanded
            let next_body = if next_exp {
              "Expanded top row #" +
              cur.key.to_string() +
              " with extra multi-line content designed to shift subsequent rows downward without disrupting IME composition."
            } else {
              "Compact top row #" + cur.key.to_string()
            }
            items.set(0, { ..cur, expanded: next_exp, body: next_body })
          }
          None => ()
        }
      })
      .mount()

      @ui.button(bar, () => "Sync1")
      ..background(@ui.Color::rgb(124, 58, 237))
      ..a11y(role=@ui_wire.A11yRole::Button, label="Btn External Write")
      ..on_press(() => {
        let seq = external_write_seq.peek() + 1
        external_write_seq.set(seq)
        key1_external_value.set("ExternalSync-" + seq.to_string())
      })
      .mount()
    })
    .mount()

    // Arbitrarily nested flex_grow=1 virtual_list.
    @ui.virtual_list(
      root,
      items,
      key_of=it => it.key,
      estimate_size=estimate_list_editor_item,
      overscan=2,
      render_row=(row_ctx, item_ctx) => {
        let k = item_ctx.key()
        let initial = item_ctx.peek_item()
        let row_clicks = row_ctx.atom(0)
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
          .with_gap(@layout.lp_px(6.0), @layout.lp_px(6.0)),
        )
        ..bind_background(() => if row_ctx.dark_mode() { card_dark } else { card_light })
        ..border(border_col, 1.0)
        ..corner_radius(10.0)
        ..a11y(role=@ui_wire.A11yRole::Group, label="Row Card " + k.to_string())
        ..children(card => {
          @ui.row(card)
          ..style(
            @layout.flex_row()
            .with_align_items(@layout.AlignItems::Center)
            .with_gap(@layout.lp_px(8.0), @layout.lp_px(8.0)),
          )
          ..a11y(role=@ui_wire.A11yRole::Group, label="Row Header " + k.to_string())
          ..children(hdr => {
            if initial.has_avatar {
              @ui.image(hdr, "avatar://row-" + k.to_string())
              ..style(
                @layout.flex_column()
                .with_size(@layout.px(32.0), @layout.px(32.0))
                .with_flex_shrink(0.0),
              )
              ..background(@ui.Color::rgb(203, 213, 225))
              ..corner_radius(16.0)
              ..a11y(role=@ui_wire.A11yRole::Image, label="Avatar " + k.to_string())
              .mount()
            } else {
              @ui.box(hdr)
              ..style(
                @layout.flex_column()
                .with_size(@layout.px(24.0), @layout.px(24.0))
                .with_flex_shrink(0.0),
              )
              ..background(@ui.Color::rgb(99, 102, 241))
              ..corner_radius(12.0)
              ..a11y(role=@ui_wire.A11yRole::Group, label="Badge " + k.to_string())
              .mount()
            }

            @ui.column(hdr)
            ..style(
              @layout.flex_column()
              .with_flex_grow(1.0)
              .with_flex_basis(@layout.px(0.0))
              .with_min_width(@layout.px(0.0))
              .with_gap(@layout.lp_px(2.0), @layout.lp_px(2.0)),
            )
            ..a11y(role=@ui_wire.A11yRole::Group, label="Row Text Col " + k.to_string())
            ..children(info => {
              @ui.text(info, () => {
                let it = item_ctx.item()
                "[" +
                item_ctx.index().to_string() +
                "] " +
                it.title +
                " (" +
                row_clicks.get().to_string() +
                ")"
              })
              ..font_size(14.0)
              ..bind_color(() => if info.dark_mode() { ink_dark } else { ink_light })
              ..a11y(role=@ui_wire.A11yRole::Text, label="Row Title " + k.to_string())
              .mount()

              @ui.text(info, () => item_ctx.item().body)
              ..font_size(12.0)
              ..color(muted_ink)
              ..a11y(role=@ui_wire.A11yRole::Text, label="Row Body " + k.to_string())
              .mount()
            })
            .mount()

            @ui.button(hdr, () => "Tap")
            ..style(
              @layout.flex_row()
              .with_align_items(@layout.AlignItems::Center)
              .with_justify_content(@layout.JustifyContent::Center)
              .with_padding(@layout.edges_xy(10.0, 6.0))
              .with_flex_shrink(0.0),
            )
            ..a11y(role=@ui_wire.A11yRole::Button, label="Row Action " + k.to_string())
            ..on_press(() => row_clicks.update(v => v + 1))
            .mount()
          })
          .mount()

          if initial.multiline {
            @ui.multiline_text_field(card)
            ..value(initial.initial_input)
            ..placeholder("Multiline notes for #" + k.to_string())
            ..font_size(14.0)
            ..a11y(role=@ui_wire.A11yRole::TextField, label="Input " + k.to_string())
            .mount()
          } else if initial.is_otp {
            @ui.text_field(card)
            ..value(initial.initial_input)
            ..placeholder("One-time code")
            ..autofill(@ui_wire.AutofillKind::OneTimeCode)
            ..font_size(15.0)
            ..a11y(role=@ui_wire.A11yRole::TextField, label="Input " + k.to_string())
            .mount()
          } else if k == 1 {
            @ui.text_field(card)
            ..bind_value(() => key1_external_value.get())
            ..placeholder("Edit primary row")
            ..font_size(14.0)
            ..a11y(role=@ui_wire.A11yRole::TextField, label="Input 1")
            ..on_change(next_val => last_committed_text.set(next_val))
            .mount()
          } else {
            @ui.text_field(card)
            ..value(initial.initial_input)
            ..placeholder("Note #" + k.to_string())
            ..font_size(14.0)
            ..a11y(role=@ui_wire.A11yRole::TextField, label="Input " + k.to_string())
            .mount()
          }
        })
        .mount()
      },
    )
    ..style(@layout.flex_column().with_flex_grow(1.0))
    ..a11y(role=@ui_wire.A11yRole::ScrollArea, label="Main Virtual List")
    .mount()
  })
  .mount()
}

///|
/// Q-02 1,000-row mixed-card golden demo root (`D-04`, zero `ignore(`).
pub fn list_editor_golden_root(ctx : @ui.ViewCtx) -> Unit {
  build_list_editor_scene(ctx, 1000, "List Editor Golden Root")
}

///|
/// Q-02 50,000-row variable-height scale demo root (`D-04`, zero `ignore(`).
pub fn list_editor_scale_50k_root(ctx : @ui.ViewCtx) -> Unit {
  build_list_editor_scene(ctx, 50000, "List Editor 50K Root")
}
