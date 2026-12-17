///|
fn media_forms_demo_2x2_png() -> Bytes {
  // Deterministic 2x2 RGBA8 PNG: TL=Red, TR=Green, BL=Blue, BR=Yellow.
  Bytes::from_array([
    b'\x89', b'\x50', b'\x4e', b'\x47', b'\x0d', b'\x0a', b'\x1a', b'\x0a',
    b'\x00', b'\x00', b'\x00', b'\x0d', b'\x49', b'\x48', b'\x44', b'\x52',
    b'\x00', b'\x00', b'\x00', b'\x02', b'\x00', b'\x00', b'\x00', b'\x02',
    b'\x08', b'\x06', b'\x00', b'\x00', b'\x00', b'\x72', b'\xb6', b'\x0d',
    b'\x24', b'\x00', b'\x00', b'\x00', b'\x14', b'\x49', b'\x44', b'\x41',
    b'\x54', b'\x78', b'\x9c', b'\x63', b'\xf8', b'\xcf', b'\xc0', b'\xf0',
    b'\x1f', b'\x0c', b'\x81', b'\x34', b'\x10', b'\x30', b'\xfc', b'\x07',
    b'\x00', b'\x47', b'\xca', b'\x08', b'\xf8', b'\x8b', b'\x4e', b'\x43',
    b'\x85', b'\x00', b'\x00', b'\x00', b'\x00', b'\x49', b'\x45', b'\x4e',
    b'\x44', b'\xae', b'\x42', b'\x60', b'\x82',
  ])
}

///|
fn media_forms_demo_2x2_rgba8() -> Bytes {
  // Deterministic 2x2 RGBA8: TL=Red, TR=Green, BL=Blue, BR=Yellow.
  Bytes::from_array([
    b'\xff', b'\x00', b'\x00', b'\xff', b'\x00', b'\xff', b'\x00', b'\xff',
    b'\x00', b'\x00', b'\xff', b'\xff', b'\xff', b'\xff', b'\x00', b'\xff',
  ])
}

///|
/// Shared end-to-end verification root (`BASIS_UI_ROOT_MEDIA_FORMS = 5`, `D-09`)
/// exercising memory RGBA8/PNG registration, `asset://` + invalid/HTTP image
/// loading, `@locus.RenderOp::DrawImage`, typography (`font_weight`,
/// `bind_font_weight`, `text_align`, `max_lines`, `ellipsis`, hard newlines,
/// narrow Emoji), rounded container clipping, single-`TextFieldBuilder` form
/// inputs (`secure`, `keyboard_type`, `return_key_type`, `autocorrect`,
/// `AutofillKind`, `on_submit` + dynamic unmount RC cleanup), and plain
/// `scroll_view` keyboard avoidance.
pub fn media_forms_root(ctx : @ui.ViewCtx) -> Unit {
  let loaded_count = ctx.atom(0)
  let failed_count = ctx.atom(0)
  let submit_count = ctx.atom(0)
  let asset_w = ctx.atom(0)
  let asset_h = ctx.atom(0)
  let show_dynamic = ctx.atom(true)
  let reactive_bold = ctx.atom(false)

  let h_rgba = ctx.register_rgba8_image(2, 2, media_forms_demo_2x2_rgba8())
  let h_png = ctx.register_png_image(media_forms_demo_2x2_png())

  (@ui.scroll_view(ctx)
  ..style(
    @layout.flex_column()
      .with_flex_grow(1.0)
      .with_width(@layout.percent(100.0)),
  )
  ..background(@ui.Color::rgb(248, 250, 252))
  ..a11y(role=@ui_wire.A11yRole::ScrollArea, label="MediaFormsScroll")
  ..children(sc_outer => {
    (@ui.column(sc_outer)
    ..style(
      @layout.flex_column()
        .with_width(@layout.percent(100.0))
        .with_padding(@layout.edges_xy(12.0, 12.0))
        .with_gap(@layout.lp_px(8.0), @layout.lp_px(8.0))
        .with_align_items(@layout.AlignItems::FlexStart)
        .with_flex_shrink(0.0),
    )
    ..children(sc => {
    (@ui.text(sc, () => {
      "loaded=\{loaded_count.get()} failed=\{failed_count.get()} submits=\{submit_count.get()} asset=\{asset_w.get()}x\{asset_h.get()}"
    })
    ..font_size(14.0)
    ..a11y(role=@ui_wire.A11yRole::Text, label="MediaFormsStatus")).mount()

    // Image sources: memory RGBA8, memory PNG, asset://, tinted, invalid, blocked http://
    (@ui.row(sc)
    ..style(
      @layout.flex_row()
        .with_gap(@layout.lp_px(6.0), @layout.lp_px(6.0))
        .with_align_items(@layout.AlignItems::FlexStart),
    )
    ..children(img_row => {
      (@ui.image(img_row, h_rgba.uri())
      ..a11y(role=@ui_wire.A11yRole::Image, label="MemoryRgbaImage")
      ..on_loaded((_w, _h) => loaded_count.set(loaded_count.get() + 1))).mount()

      (@ui.image(img_row, h_png.uri())
      ..a11y(role=@ui_wire.A11yRole::Image, label="MemoryPngImage")
      ..on_loaded((_w, _h) => loaded_count.set(loaded_count.get() + 1))).mount()

      (@ui.image(img_row, "asset://Article.png")
      ..a11y(role=@ui_wire.A11yRole::Image, label="AssetImage")
      ..on_loaded((w, h) => {
        asset_w.set(w.round().to_int())
        asset_h.set(h.round().to_int())
        loaded_count.set(loaded_count.get() + 1)
      })).mount()

      (@ui.image(img_row, h_rgba.uri())
      ..style(@layout.flex_column().with_size(@layout.px(32.0), @layout.px(32.0)))
      ..tint(@ui.Color::rgb(0, 128, 255))
      ..a11y(role=@ui_wire.A11yRole::Image, label="TintedMemoryImage")).mount()

      (@ui.image(img_row, "asset://does_not_exist.png")
      ..style(@layout.flex_column().with_size(@layout.px(24.0), @layout.px(24.0)))
      ..tint(@ui.Color::rgb(255, 0, 0))
      ..a11y(role=@ui_wire.A11yRole::Image, label="InvalidAssetImage")
      ..on_failed(() => failed_count.set(failed_count.get() + 1))).mount()

      (@ui.image(img_row, "https://example.invalid/blocked.png")
      ..style(@layout.flex_column().with_size(@layout.px(24.0), @layout.px(24.0)))
      ..a11y(role=@ui_wire.A11yRole::Image, label="BlockedHttpImage")
      ..on_failed(() => failed_count.set(failed_count.get() + 1))).mount()
    })).mount()

    // Canvas DrawImage (RGBA8 Fill, PNG Fill + rounded corners, PNG source_rect Contain)
    (@ui.canvas_view(sc)
    ..style(@layout.flex_column().with_size(@layout.px(120.0), @layout.px(40.0)))
    ..a11y(role=@ui_wire.A11yRole::Canvas, label="DrawImageCanvas")
    ..setup((scene, _router, _scope) => {
      let n1 = scene.create_node(
        rect=@locus.Rect::new(0.0, 0.0, 40.0, 40.0),
        visual=@locus.NodeVisual::from_image(
          @locus.ImageVisual::new(
            h_rgba.locus_image_id(),
            fit=@locus.ImageFit::Fill,
          ),
        ),
      )
      let _ = scene.append_child(scene.root(), n1)
      let n2 = scene.create_node(
        rect=@locus.Rect::new(40.0, 0.0, 40.0, 40.0),
        visual=@locus.NodeVisual::from_image(
          @locus.ImageVisual::new(
            h_png.locus_image_id(),
            fit=@locus.ImageFit::Fill,
            radii=@locus.CornerRadii::uniform(8.0),
          ),
        ),
      )
      let _ = scene.append_child(scene.root(), n2)
      let n3 = scene.create_node(
        rect=@locus.Rect::new(80.0, 0.0, 40.0, 40.0),
        visual=@locus.NodeVisual::from_image(
          @locus.ImageVisual::new(
            h_png.locus_image_id(),
            source_rect=Some(@locus.Rect::new(1.0, 1.0, 1.0, 1.0)),
            fit=@locus.ImageFit::Contain,
          ),
        ),
      )
      let _ = scene.append_child(scene.root(), n3)
    })).mount()

    // Typography showcase
    (@ui.static_text(sc, "TypographySample")
    ..font_size(16.0)
    ..font_weight(@ui.FontWeight::Regular)
    ..a11y(role=@ui_wire.A11yRole::Text, label="RegularText")).mount()

    (@ui.static_text(sc, "TypographySample")
    ..font_size(16.0)
    ..font_weight(@ui.FontWeight::Bold)
    ..a11y(role=@ui_wire.A11yRole::Text, label="BoldText")).mount()

    (@ui.static_text(sc, "WeightToggle")
    ..font_size(16.0)
    ..bind_font_weight(() => {
      if reactive_bold.get() {
        @ui.FontWeight::Bold
      } else {
        @ui.FontWeight::Regular
      }
    })
    ..a11y(role=@ui_wire.A11yRole::Text, label="ReactiveWeightText")).mount()

    (@ui.static_text(sc, "Centered")
    ..style(@layout.flex_column().with_width(@layout.px(200.0)))
    ..font_size(16.0)
    ..text_align(@ui.TextAlign::Center)
    ..a11y(role=@ui_wire.A11yRole::Text, label="CenteredText")).mount()

    (@ui.static_text(sc, "Right")
    ..style(@layout.flex_column().with_width(@layout.px(200.0)))
    ..font_size(16.0)
    ..text_align(@ui.TextAlign::End)
    ..a11y(role=@ui_wire.A11yRole::Text, label="RightAlignedText")).mount()

    let long_copy = "Long multi-line copy designed to exceed two lines inside a 120px box so max_lines truncation and ellipsis are observable."
    (@ui.static_text(sc, long_copy)
    ..style(@layout.flex_column().with_width(@layout.px(120.0)))
    ..font_size(16.0)
    ..a11y(role=@ui_wire.A11yRole::Text, label="UnclampedText")).mount()

    (@ui.static_text(sc, long_copy)
    ..style(@layout.flex_column().with_width(@layout.px(120.0)))
    ..font_size(16.0)
    ..max_lines(2)
    ..ellipsis(true)
    ..a11y(role=@ui_wire.A11yRole::Text, label="ClampedText")).mount()

    (@ui.static_text(sc, "A\nB\n")
    ..font_size(16.0)
    ..a11y(role=@ui_wire.A11yRole::Text, label="HardNewlineText")).mount()

    (@ui.static_text(sc, "😀😀")
    ..style(@layout.flex_column().with_width(@layout.px(10.0)))
    ..font_size(16.0)
    ..a11y(role=@ui_wire.A11yRole::Text, label="NarrowEmojiText")).mount()

    // Rounded clipped container with overflowing bright-green child
    (@ui.box(sc)
    ..style(@layout.flex_column().with_size(@layout.px(80.0), @layout.px(40.0)))
    ..background(@ui.Color::rgb(226, 232, 240))
    ..corner_radius(16.0)
    ..clips_to_bounds(true)
    ..a11y(role=@ui_wire.A11yRole::Group, label="ClippedCard")
    ..children(cc => {
      (@ui.box(cc)
      ..style(@layout.flex_column().with_size(@layout.px(120.0), @layout.px(80.0)))
      ..background(@ui.Color::rgb(0, 255, 0))
      ..a11y(role=@ui_wire.A11yRole::Group, label="ClippedOverflowChild")).mount()
    })).mount()

    // Control buttons
    (@ui.row(sc)
    ..style(@layout.flex_row().with_gap(@layout.lp_px(8.0), @layout.lp_px(8.0)))
    ..children(btn_row => {
      (@ui.static_button(btn_row, "Toggle Dynamic")
      ..a11y(role=@ui_wire.A11yRole::Button, label="ToggleDynamicBtn")
      ..on_press(() => show_dynamic.set(!show_dynamic.get()))).mount()

      (@ui.static_button(btn_row, "Toggle Weight")
      ..a11y(role=@ui_wire.A11yRole::Button, label="ToggleWeightBtn")
      ..on_press(() => reactive_bold.set(!reactive_bold.get()))).mount()
    })).mount()

    // Dynamic subtree exercising OwnerScope auto-unregister of memory image & on_submit RC cleanup
    sc.mount_dynamic(() => show_dynamic.get(), dc => {
      let h_dyn = dc.register_rgba8_image(
        1,
        1,
        Bytes::from_array([b'\x10', b'\x20', b'\x30', b'\xff']),
      )
      (@ui.image(dc, h_dyn.uri())
      ..style(@layout.flex_column().with_size(@layout.px(16.0), @layout.px(16.0)))
      ..a11y(role=@ui_wire.A11yRole::Image, label="DynamicMemoryImage")).mount()

      (@ui.text_field(dc)
      ..style(@layout.flex_column().with_size(@layout.px(260.0), @layout.px(36.0)))
      ..placeholder("Dynamic username")
      ..autofill(@ui_wire.AutofillKind::Username)
      ..return_key_type(@ui_wire.ReturnKeyType::Go)
      ..a11y(role=@ui_wire.A11yRole::TextField, label="DynamicSubmitField")
      ..on_submit(() => submit_count.set(submit_count.get() + 1))).mount()
    })

    // Spacer pushing login form into the lower half for keyboard avoidance testing
    (@ui.box(sc)
    ..style(@layout.flex_column().with_size(@layout.px(20.0), @layout.px(260.0)))).mount()

    (@ui.text_field(sc)
    ..style(@layout.flex_column().with_size(@layout.px(300.0), @layout.px(44.0)))
    ..placeholder("Email")
    ..autofill(@ui_wire.AutofillKind::Email)
    ..keyboard_type(@ui_wire.KeyboardType::Email)
    ..return_key_type(@ui_wire.ReturnKeyType::Next)
    ..autocorrect(true)
    ..a11y(role=@ui_wire.A11yRole::TextField, label="EmailField")).mount()

    (@ui.text_field(sc)
    ..style(@layout.flex_column().with_size(@layout.px(300.0), @layout.px(44.0)))
    ..placeholder("Password")
    ..secure(true)
    ..autofill(@ui_wire.AutofillKind::Password)
    ..return_key_type(@ui_wire.ReturnKeyType::Done)
    ..a11y(role=@ui_wire.A11yRole::TextField, label="PasswordField")
    ..on_submit(() => submit_count.set(submit_count.get() + 1))).mount()
    })).mount()
  })).mount()
}
