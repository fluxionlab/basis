///|
/// Standalone Phase 2 custom business root template (`R-03`, `R-07`, `D-04`).
/// Demonstrates arbitrary-depth `ViewCtx` composition with `.mount() -> Unit`
/// and zero `ignore(...)` warnings under `--deny-warn`.
pub fn custom_orders_root(ctx : @ui.ViewCtx) -> Unit {
  let orders = ctx.atom(0)
  let show_receipt = ctx.atom(false)

  let light_bg = @ui.Color::rgb(241, 245, 249)
  let dark_bg = @ui.Color::rgb(15, 23, 42)
  let card_light = @ui.Color::white()
  let card_dark = @ui.Color::rgb(30, 41, 59)
  let ink_light = @ui.Color::rgb(15, 23, 42)
  let ink_dark = @ui.Color::rgb(248, 250, 252)
  let muted_ink = @ui.Color::rgb(100, 116, 139)

  @ui.column(ctx)
  ..bind_style(() => {
    let sa = ctx.safe_area()
    @layout.flex_column()
    .with_size(@layout.percent(1.0), @layout.percent(1.0))
    .with_padding(
      @layout.LengthPercentageEdges::new(
        @layout.lp_px(sa.top() + 16.0),
        @layout.lp_px(sa.right() + 16.0),
        @layout.lp_px(sa.bottom() + 16.0),
        @layout.lp_px(sa.left() + 16.0),
      ),
    )
    .with_gap(@layout.lp_px(12.0), @layout.lp_px(12.0))
  })
  ..bind_background(() => if ctx.dark_mode() { dark_bg } else { light_bg })
  ..a11y(role=@ui_wire.A11yRole::Group, label="Orders Screen")
  ..children(root => {
    @ui.box(root)
    ..style(
      @layout.flex_column()
      .with_padding(@layout.edges_uniform(16.0))
      .with_gap(@layout.lp_px(12.0), @layout.lp_px(12.0)),
    )
    ..bind_background(() => if root.dark_mode() { card_dark } else { card_light })
    ..border(@ui.Color::rgb(148, 163, 184), 1.0)
    ..corner_radius(12.0)
    ..a11y(role=@ui_wire.A11yRole::Group, label="Orders Card")
    ..children(card => {
      @ui.row(card)
      ..style(
        @layout.flex_row()
        .with_align_items(@layout.AlignItems::Center)
        .with_gap(@layout.lp_px(12.0), @layout.lp_px(12.0)),
      )
      ..a11y(role=@ui_wire.A11yRole::Group, label="Orders Header")
      ..children(header => {
        @ui.column(header)
        ..style(
          @layout.flex_column()
          .with_flex_grow(1.0)
          .with_gap(@layout.lp_px(4.0), @layout.lp_px(4.0)),
        )
        ..children(info => {
          @ui.text(info, () => "Orders: " + orders.get().to_string())
          ..font_size(20.0)
          ..bind_color(() => if info.dark_mode() { ink_dark } else { ink_light })
          ..a11y(role=@ui_wire.A11yRole::Text, label="Order Summary")
          .mount()

          @ui.text(info, () => {
            let mode = if info.dark_mode() { "Dark" } else { "Light" }
            "Mode: " + mode
          })
          ..font_size(13.0)
          ..color(muted_ink)
          ..a11y(role=@ui_wire.A11yRole::Text, label="Mode Caption")
          .mount()
        })
        .mount()

        @ui.stack(header)
        ..style(@layout.flex_column().with_size(@layout.px(32.0), @layout.px(32.0)))
        ..a11y(role=@ui_wire.A11yRole::Group, label="Order Badge")
        ..children(badge => {
          @ui.box(badge)
          ..style(
            @layout.flex_column()
            .with_size(@layout.px(32.0), @layout.px(32.0)),
          )
          ..background(@ui.Color::rgb(37, 99, 235))
          ..corner_radius(16.0)
          .mount()

          @ui.box(badge)
          ..style(
            @layout.flex_column()
            .with_size(@layout.px(10.0), @layout.px(10.0)),
          )
          ..background(@ui.Color::rgb(34, 197, 94))
          ..corner_radius(5.0)
          .mount()
        })
        .mount()
      })
      .mount()

      @ui.row(card)
      ..style(@layout.flex_row().with_gap(@layout.lp_px(8.0), @layout.lp_px(8.0)))
      ..a11y(role=@ui_wire.A11yRole::Group, label="Orders Actions")
      ..children(actions => {
        @ui.button(actions, () => "Add Order")
        ..background(@ui.Color::rgb(37, 99, 235))
        ..a11y(role=@ui_wire.A11yRole::Button, label="Add Order")
        ..on_press(() => orders.update(v => v + 1))
        .mount()

        @ui.button(actions, () => "Toggle Receipt")
        ..background(@ui.Color::rgb(71, 85, 105))
        ..a11y(role=@ui_wire.A11yRole::Button, label="Toggle Receipt")
        ..on_press(() => show_receipt.update(v => !v))
        .mount()
      })
      .mount()

      card.mount_dynamic(() => show_receipt.get(), branch => {
        @ui.box(branch)
        ..style(@layout.flex_column().with_padding(@layout.edges_uniform(10.0)))
        ..background(@ui.Color::rgb(226, 232, 240))
        ..corner_radius(8.0)
        ..a11y(role=@ui_wire.A11yRole::Group, label="Receipt Panel")
        ..children(panel => {
          @ui.text(panel, () => "Receipt items: " + orders.get().to_string())
          ..font_size(14.0)
          ..color(ink_light)
          ..a11y(role=@ui_wire.A11yRole::Text, label="Receipt Summary")
          .mount()
        })
        .mount()
      })

      @ui.static_text(card, "Basis v2 Custom Root Ready")
      ..font_size(12.0)
      ..color(muted_ink)
      ..a11y(role=@ui_wire.A11yRole::Text, label="Orders Footer")
      .mount()
    })
    .mount()
  })
  .mount()
}
