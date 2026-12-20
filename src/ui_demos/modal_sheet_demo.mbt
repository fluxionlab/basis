///|
/// Shared interactive end-to-end root (`BASIS_UI_ROOT_MODAL_SHEET_INTERACTIVE = 6`)
/// exercising `@ui.modal_dialog` (real Box backdrop touch dismiss, `dismissible=false`
/// blocking, VoiceOver/Back escape transaction, `A11yRole::{Dialog, Alert}`),
/// multi-page `@ui.bottom_sheet` (single active panel hiding + real gesture full-stack
/// disposal), and two-level sibling isolation across C11, iOS UIKit, and Android Views.
pub fn modal_sheet_interactive_root(ctx : @ui.ViewCtx) -> Unit {
  let sheet = @ui.BottomSheetController::new()
  let modal = @ui.ModalDialogController::new()
  let sheet_dismiss_count = ctx.atom(0)
  let sheet_p1_disposed = ctx.atom(0)
  let sheet_p2_disposed = ctx.atom(0)
  let modal_dismiss_count = ctx.atom(0)
  let modal_commit_count = ctx.atom(0)
  let modal_entry_disposed = ctx.atom(0)
  let base_tap_count = ctx.atom(0)
  let mounted_rev = ctx.atom(0)

  let present_dismissible = () => {
    let ok = modal.present(
      key="dismissible_dialog",
      dismissible=true,
      backdrop_label="Modal Overlay Backdrop",
      mctx => {
        mctx
        .scope()
        .on_cleanup(() => {
          modal_entry_disposed.set(modal_entry_disposed.peek() + 1)
        })
        @ui.column(mctx)
        ..style(
          @layout.flex_column()
          .with_position(@layout.Position::Absolute)
          .with_inset(
            @layout.DimensionEdges::new(
              @layout.px(180.0),
              @layout.px(40.0),
              @layout.px(180.0),
              @layout.px(40.0),
            ),
          )
          .with_padding(@layout.edges_uniform(16.0))
          .with_gap(@layout.lp_px(8.0), @layout.lp_px(8.0)),
        )
        ..background(@ui.Color::rgb(255, 255, 255))
        ..corner_radius(12.0)
        ..a11y(role=@ui_wire.A11yRole::Dialog, label="Dismissible Dialog Card")
        ..children(card => {
          @ui.static_text(card, "Dismissible Dialog")
          ..font_size(16.0)
          ..a11y(label="Dismissible Dialog Title")
          .mount()
          @ui.static_button(card, "Close Dialog")
          ..style(@layout.flex_row().with_height(@layout.px(40.0)))
          ..a11y(label="Close Dialog Button")
          ..on_press(() => {
            let _ = modal.dismiss()
          })
          .mount()
        })
        .mount()
      },
    )
    let _ = ok
  }

  let present_locked = () => {
    let ok = modal.present(
      key="locked_alert",
      dismissible=false,
      backdrop_label="Modal Overlay Backdrop",
      mctx => {
        mctx
        .scope()
        .on_cleanup(() => {
          modal_entry_disposed.set(modal_entry_disposed.peek() + 1)
        })
        @ui.column(mctx)
        ..style(
          @layout.flex_column()
          .with_position(@layout.Position::Absolute)
          .with_inset(
            @layout.DimensionEdges::new(
              @layout.px(180.0),
              @layout.px(40.0),
              @layout.px(180.0),
              @layout.px(40.0),
            ),
          )
          .with_padding(@layout.edges_uniform(16.0))
          .with_gap(@layout.lp_px(8.0), @layout.lp_px(8.0)),
        )
        ..background(@ui.Color::rgb(254, 242, 242))
        ..corner_radius(12.0)
        ..a11y(role=@ui_wire.A11yRole::Alert, label="Locked Alert Card")
        ..children(card => {
          @ui.static_text(card, "Locked Alert")
          ..font_size(16.0)
          ..a11y(label="Locked Alert Title")
          .mount()
          @ui.static_button(card, "Replace With Dismissible")
          ..style(@layout.flex_row().with_height(@layout.px(40.0)))
          ..a11y(label="Replace With Dismissible")
          ..on_press(() => present_dismissible())
          .mount()
        })
        .mount()
      },
    )
    let _ = ok
  }

  let open_two_page_sheet = () => {
    let opened = sheet.open(key="sheet_p1", p1ctx => {
      p1ctx
      .scope()
      .on_cleanup(() => sheet_p1_disposed.set(sheet_p1_disposed.peek() + 1))
      @ui.column(p1ctx)
      ..style(
        @layout.flex_column()
        .with_size(@layout.percent(1.0), @layout.percent(1.0))
        .with_padding(@layout.edges_uniform(16.0)),
      )
      ..background(@ui.Color::rgb(255, 255, 255))
      ..a11y(label="Sheet Page 1 Content")
      ..children(c => {
        @ui.static_text(c, "Sheet Page 1")
        ..font_size(15.0)
        ..a11y(label="Sheet Page 1 Text")
        .mount()
      })
      .mount()
    })
    let pushed = sheet.push("sheet_p2", p2ctx => {
      p2ctx
      .scope()
      .on_cleanup(() => sheet_p2_disposed.set(sheet_p2_disposed.peek() + 1))
      @ui.column(p2ctx)
      ..style(
        @layout.flex_column()
        .with_size(@layout.percent(1.0), @layout.percent(1.0))
        .with_padding(@layout.edges_uniform(16.0))
        .with_gap(@layout.lp_px(8.0), @layout.lp_px(8.0)),
      )
      ..background(@ui.Color::rgb(248, 250, 252))
      ..a11y(label="Sheet Page 2 Content")
      ..children(c => {
        @ui.static_text(c, "Sheet Page 2")
        ..font_size(15.0)
        ..a11y(label="Sheet Page 2 Text")
        .mount()
        @ui.static_button(c, "Sheet Present Locked Alert")
        ..style(@layout.flex_row().with_height(@layout.px(40.0)))
        ..a11y(label="Sheet Present Locked Alert")
        ..on_press(() => present_locked())
        .mount()
        @ui.static_button(c, "Sheet Present Dismissible")
        ..style(@layout.flex_row().with_height(@layout.px(40.0)))
        ..a11y(label="Sheet Present Dismissible")
        ..on_press(() => present_dismissible())
        .mount()
      })
      .mount()
    })
    let _ = (opened, pushed)
  }

  @ui.stack(ctx)
  ..style(
    @layout.flex_column().with_size(@layout.percent(1.0), @layout.percent(1.0)),
  )
  ..a11y(label="Interactive Root Stack")
  ..children(sctx => {
    @ui.column(sctx)
    ..style(
      @layout.flex_column()
      .with_size(@layout.percent(1.0), @layout.percent(1.0))
      .with_padding(@layout.edges_uniform(16.0))
      .with_gap(@layout.lp_px(10.0), @layout.lp_px(10.0)),
    )
    ..background(@ui.Color::rgb(241, 245, 249))
    ..a11y(label="Base Content")
    ..children(bctx => {
      @ui.text(bctx, () => {
        let _ = mounted_rev.get()
        let mo = if modal.is_open() { 1 } else { 0 }
        "SD:\{sheet.depth()} SDM:\{sheet_dismiss_count.get()} P1D:\{sheet_p1_disposed.get()} P2D:\{sheet_p2_disposed.get()} MO:\{mo} MK:\{modal.top_key()} MDM:\{modal_dismiss_count.get()} MC:\{modal_commit_count.get()} MD:\{modal_entry_disposed.get()} BT:\{base_tap_count.get()}"
      })
      ..font_size(13.0)
      ..a11y(label="Interactive Status")
      .mount()

      @ui.static_button(bctx, "Open Two-Page Sheet")
      ..style(@layout.flex_row().with_height(@layout.px(44.0)))
      ..a11y(label="Open Two-Page Sheet")
      ..on_press(() => open_two_page_sheet())
      .mount()

      @ui.static_button(bctx, "Present Locked Alert")
      ..style(@layout.flex_row().with_height(@layout.px(44.0)))
      ..a11y(label="Present Locked Alert")
      ..on_press(() => present_locked())
      .mount()

      @ui.static_button(bctx, "Present Dismissible Dialog")
      ..style(@layout.flex_row().with_height(@layout.px(44.0)))
      ..a11y(label="Present Dismissible Dialog")
      ..on_press(() => present_dismissible())
      .mount()

      @ui.static_button(bctx, "Base Action")
      ..style(@layout.flex_row().with_height(@layout.px(44.0)))
      ..a11y(label="Base Action")
      ..on_press(() => base_tap_count.set(base_tap_count.peek() + 1))
      .mount()
    })
    .mount()

    @ui.bottom_sheet(sctx, controller=sheet)
    ..style(
      @layout.flex_column()
      .with_position(@layout.Position::Absolute)
      .with_inset(
        @layout.DimensionEdges::new(
          @layout.px(200.0),
          @layout.px(0.0),
          @layout.px(0.0),
          @layout.px(0.0),
        ),
      ),
    )
    ..a11y(label="Interactive BottomSheet")
    ..on_dismiss(() => sheet_dismiss_count.set(sheet_dismiss_count.peek() + 1))
    .mount()

    @ui.modal_dialog(sctx, controller=modal)
    ..style(
      @layout.flex_column()
      .with_position(@layout.Position::Absolute)
      .with_inset(@layout.dim_edges_uniform(@layout.px(0.0))),
    )
    ..a11y(role=@ui_wire.A11yRole::Dialog, label="Interactive ModalDialog")
    ..on_dismiss(() => modal_dismiss_count.set(modal_dismiss_count.peek() + 1))
    ..on_transaction_commit(_ => {
      modal_commit_count.set(modal_commit_count.peek() + 1)
    })
    .mount()
    mounted_rev.set(1)
  })
  .mount()
}
