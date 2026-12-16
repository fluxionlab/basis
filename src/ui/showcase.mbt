///|
/// Shared representative 5-level nested mobile card blueprint (`D-06`).
/// Uses all 8 core builders (`column`, `row`, `stack`, `box`, `text`, `button`,
/// `image`, `mount_dynamic`) with zero `ignore(...)` under `--deny-warn`.
pub fn showcase_card_root(ctx : ViewCtx) -> Unit {
  let count = ctx.atom(0)
  let accent = ctx.atom(false)
  let show_details = ctx.atom(false)
  let avatar_status = ctx.atom("Avatar: pending")
  let details_pings = ctx.atom(0)

  let light_screen = Color::rgb(241, 245, 249)
  let dark_screen = Color::rgb(15, 23, 42)
  let light_card = Color::rgb(255, 255, 255)
  let dark_card = Color::rgb(30, 41, 59)
  let accent_card = Color::rgb(219, 234, 254)
  let border_col = Color::rgb(148, 163, 184)
  let light_ink = Color::rgb(15, 23, 42)
  let dark_ink = Color::rgb(248, 250, 252)
  let muted_ink = Color::rgb(100, 116, 139)

  column(ctx)
  ..bind_style(() => {
    let sa = ctx.safe_area()
    @layout.flex_column()
    .with_size(@layout.percent(100.0), @layout.percent(100.0))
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
  ..bind_background(() => if ctx.dark_mode() { dark_screen } else { light_screen })
  ..a11y(role=@ui_wire.A11yRole::Group, label="Showcase Root")
  ..children(root => {
    box(root)
    ..style(
      @layout.flex_column()
      .with_padding(@layout.edges_uniform(16.0))
      .with_gap(@layout.lp_px(12.0), @layout.lp_px(12.0)),
    )
    ..bind_background(() => {
      if accent.get() {
        accent_card
      } else if root.dark_mode() {
        dark_card
      } else {
        light_card
      }
    })
    ..border(border_col, 1.0)
    ..corner_radius(12.0)
    ..a11y(role=@ui_wire.A11yRole::Group, label="Profile Card")
    ..children(card => {
      // Depth 3a: Header row (async avatar + 2-line column + layered badge stack)
      row(card)
      ..style(
        @layout.flex_row()
        .with_align_items(@layout.AlignItems::Center)
        .with_gap(@layout.lp_px(12.0), @layout.lp_px(12.0)),
      )
      ..a11y(role=@ui_wire.A11yRole::Group, label="Header Row")
      ..children(hdr => {
        image(hdr, "avatar://user-1")
        ..style(@layout.flex_column())
        ..background(Color::rgb(203, 213, 225))
        ..corner_radius(24.0)
        ..a11y(role=@ui_wire.A11yRole::Image, label="User Avatar")
        ..on_loaded((w, h) => {
          avatar_status.set(
            "Avatar: " + w.to_int().to_string() + "x" + h.to_int().to_string(),
          )
        })
        .mount()

        column(hdr)
        ..style(
          @layout.flex_column()
          .with_flex_grow(1.0)
          .with_gap(@layout.lp_px(4.0), @layout.lp_px(4.0)),
        )
        ..a11y(role=@ui_wire.A11yRole::Group, label="Title Column")
        ..children(info => {
          text(info, () => "Count: " + count.get().to_string())
          ..font_size(18.0)
          ..bind_color(() => if info.dark_mode() { dark_ink } else { light_ink })
          ..a11y(role=@ui_wire.A11yRole::Text, label="Counter Title")
          .mount()

          text(info, () => {
            let mode = if info.dark_mode() { "Dark" } else { "Light" }
            "Theme: " + mode + " | " + avatar_status.get()
          })
          ..font_size(13.0)
          ..color(muted_ink)
          ..a11y(role=@ui_wire.A11yRole::Text, label="Status Subtitle")
          .mount()
        })
        .mount()

        stack(hdr)
        ..style(@layout.flex_column().with_size(@layout.px(36.0), @layout.px(36.0)))
        ..a11y(role=@ui_wire.A11yRole::Group, label="Badge Stack")
        ..children(st => {
          box(st)
          ..style(
            @layout.flex_column()
            .with_size(@layout.px(36.0), @layout.px(36.0)),
          )
          ..background(Color::rgb(99, 102, 241))
          ..corner_radius(18.0)
          ..a11y(role=@ui_wire.A11yRole::Group, label="Badge Base")
          .mount()

          box(st)
          ..style(
            @layout.flex_column()
            .with_size(@layout.px(12.0), @layout.px(12.0))
            .with_inset(
              @layout.DimensionEdges::new(
                @layout.px(2.0),
                @layout.px(2.0),
                @layout.auto_dim(),
                @layout.auto_dim(),
              ),
            ),
          )
          ..background(Color::rgb(34, 197, 94))
          ..corner_radius(6.0)
          ..a11y(role=@ui_wire.A11yRole::Group, label="Online Dot")
          .mount()
        })
        .mount()
      })
      .mount()

      // Depth 3b: Action bar row with 3 interactive buttons
      row(card)
      ..style(@layout.flex_row().with_gap(@layout.lp_px(8.0), @layout.lp_px(8.0)))
      ..a11y(role=@ui_wire.A11yRole::Group, label="Action Bar")
      ..children(actions => {
        button(actions, () => "Increment")
        ..a11y(role=@ui_wire.A11yRole::Button, label="Increment")
        ..on_press(() => count.update(v => v + 1))
        .mount()

        button(actions, () => "Toggle Color")
        ..background(Color::rgb(15, 118, 110))
        ..a11y(role=@ui_wire.A11yRole::Button, label="Toggle Color")
        ..on_press(() => accent.update(v => !v))
        .mount()

        button(actions, () => "Toggle Details")
        ..background(Color::rgb(71, 85, 105))
        ..a11y(role=@ui_wire.A11yRole::Button, label="Toggle Details")
        ..on_press(() => show_details.update(v => !v))
        .mount()
      })
      .mount()

      // Depth 3c: Conditional details subtree (ordered before Footer Ready)
      card.mount_dynamic(() => show_details.get(), branch => {
        let panel_handle_ref : Ref[ViewHandle] = Ref(ViewHandle::invalid())
        let panel_h = box(branch)
          ..style(
            @layout.flex_column()
            .with_padding(@layout.edges_uniform(10.0))
            .with_gap(@layout.lp_px(6.0), @layout.lp_px(6.0)),
          )
          ..background(Color::rgb(226, 232, 240))
          ..corner_radius(8.0)
          ..a11y(role=@ui_wire.A11yRole::Group, label="Details Panel")
          ..children(panel => {
            text(panel, () => {
              "Details #" +
              count.get().to_string() +
              " (pings: " +
              details_pings.get().to_string() +
              ")"
            })
            ..font_size(14.0)
            ..color(light_ink)
            ..a11y(role=@ui_wire.A11yRole::Text, label="Details Text")
            .mount()

            button(panel, () => "Ping Details")
            ..background(Color::rgb(124, 58, 237))
            ..a11y(role=@ui_wire.A11yRole::Button, label="Ping Details")
            ..on_press(() => {
              if panel_handle_ref.val.is_valid() {
                details_pings.update(v => v + 1)
              }
            })
            .mount()
          })
          .handle()
        panel_handle_ref.val = panel_h
      })

      // Depth 3d: Static footer anchored after the dynamic slot
      static_text(card, "Footer Ready")
      ..font_size(12.0)
      ..color(muted_ink)
      ..a11y(role=@ui_wire.A11yRole::Text, label="Footer")
      .mount()
    })
    .mount()
  })
  .mount()
}
