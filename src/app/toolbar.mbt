///|
/// Add a document toolbar to a windowed column. The action receives a
/// completed press, including a keyboard or accessibility activation.
pub fn Column::document_toolbar(
  self : Column,
  title? : RichTitle,
  preview : () -> Unit,
) -> Unit {
  self.toolbar = true
  self.preview_detail = false
  self.rich = title
  self.press = preview
}

///|
pub fn document(rt : @delta.Runtime) -> Column {
  adaptive(rt)..document_toolbar(() => ())
}

///|
#derive(Eq)
priv struct ToolbarFrame {
  flags : Int32
  paragraph : Int32
  permille : Int32
  x : Double
  y : Double
  split : Double
  right : Double
  bottom : Double
}

///|
priv struct Toolbar {
  owner : @delta.OwnerScope
  page : @layout.LayoutNodeId
  bar : @layout.LayoutNodeId
  mut title : @layout.LayoutNodeId
  mut permille : Int32
  preview : @layout.LayoutNodeId
  overlay : @layout.LayoutNodeId
  pressed : @delta.Atom[Bool]
  accent : @delta.Atom[Bool]
  dark : @delta.Atom[Bool]
  ink : Ref[Int32]
  background : Ref[Bool]
  indicator : Ref[Bool]
  mut active : Bool
}

///|
fn EditorList::attach_toolbar(self : EditorList, app : App) -> Bool {
  guard self.window is Some(_) &&
    app.rt.try_create_child_scope(owner=app.owner) is Some(owner) else {
    return false
  }
  let tree = app.tree
  let page = tree.create_node(owner~)
  let bar = tree.create_node(owner~)
  let title = create_title(app, owner, 1000)
  let preview = tree.create_node(
    owner~,
    style=@layout.flex_column().with_width(@layout.px(64)).with_flex_shrink(0),
  )
  let overlay = tree.create_node(
    owner~,
    style=@layout.block_style()
      .with_position(Absolute)
      .with_inset(@layout.dim_edges_uniform(@layout.px(0))),
  )
  guard tree.set_children(page, [bar, app.nodes[0]]) &&
    tree.set_children(bar, [title, preview]) &&
    tree.set_children(preview, [overlay]) else {
    return false
  }
  let rt = app.rt
  let scheduler = app.scheduler
  let counts = app.counts
  self.toolbar = Some(
    owner.with_scope(() => {
      let pressed = @delta.atom(rt, false)
      let accent = @delta.atom(rt, false)
      let dark = @delta.atom(rt, false)
      let ink = Ref(0)
      let background = Ref(false)
      let indicator = Ref(false)
      ignore(
        @delta.autorun_with_options(rt, scheduler~, _ => {
          counts.color_reads += 1
          ink.val = (if accent.get() { 4 } else { 0 }) +
            (if dark.get() { 8 } else { 0 })
        }),
      )
      ignore(
        @delta.autorun_with_options(rt, scheduler~, _ => {
          counts.background_reads += 1
          background.val = dark.get()
        }),
      )
      ignore(
        @delta.autorun_with_options(rt, scheduler~, _ => {
          counts.press_reads += 1
          indicator.val = pressed.get()
        }),
      )
      Toolbar::{
        owner,
        page,
        bar,
        title,
        permille: 1000,
        preview,
        overlay,
        pressed,
        accent,
        dark,
        ink,
        background,
        indicator,
        active: true,
      }
    }),
  )
  self.size_page(app, app.width, app.height, app.scale)
}

///|
/// Use the same snapped boundary for sparse row selection and flex layout.
fn EditorList::size_page(
  self : EditorList,
  app : App,
  width : Double,
  height : Double,
  scale : Double,
) -> Bool {
  let mut available = height
  if self.toolbar is Some(toolbar) {
    let desired = 48.0.max(self.window.unwrap().font_height)
    let h = editor_pixels(desired.min(height / 2), scale) / scale
    guard h > 0 &&
      h < height &&
      width > 64 &&
      app.tree.set_style(toolbar.page, editor_style(width, height)) &&
      app.tree.set_style(
        toolbar.bar,
        @layout.flex_row().with_height(@layout.px(h)).with_flex_shrink(0),
      ) else {
      return false
    }
    available -= h
  }
  guard app.tree.set_style(app.nodes[0], editor_style(width, available)) else {
    return false
  }
  self.available = available
  true
}

///|
/// Remove the document header and its bindings without disposing the list.
pub fn App::dismiss_toolbar(self : App) -> Bool {
  guard !self.busy &&
    !self.stopped &&
    self.editors is Some(list) &&
    list.navigation.detail is None &&
    list.toolbar is Some(toolbar) &&
    self.tree.set_children(toolbar.page, []) else {
    return false
  }
  if list.window is Some(window) {
    if window.picture.node is Some(node) && self.tree.is_alive(node) {
      guard self.tree.remove_node(node) else { return false }
    }
    window.picture.clear()
  }
  toolbar.owner.dispose()
  list.toolbar = None
  self.dirty = true
  list.size_page(self, self.width, self.height, self.scale)
}

///|
fn Toolbar::contains(self : Toolbar, node : @layout.LayoutNodeId) -> Bool {
  node == self.page ||
  node == self.bar ||
  node == self.title ||
  node == self.preview ||
  node == self.overlay
}

///|
fn Toolbar::frame(
  self : Toolbar,
  app : App,
  origin : @layout.Point,
) -> ToolbarFrame? {
  let tree = app.tree
  guard tree.committed_frame(self.bar) is Some(bar) &&
    tree.committed_frame(self.title) is Some(title) &&
    tree.committed_frame(self.preview) is Some(preview) &&
    tree.committed_frame(self.overlay) is Some(overlay) &&
    overlay.rect() ==
    @layout.Rect::new(0, 0, preview.rect().width(), preview.rect().height()) &&
    title.rect() ==
    @layout.Rect::new(0, 0, preview.rect().x(), bar.rect().height()) &&
    preview.rect().height() == bar.rect().height() &&
    self.background.val == ((self.ink.val & 8) != 0) else {
    return None
  }
  let token = title.shaped_text_id().to_u64()
  guard token <= 2147483647UL &&
    (token > 0UL) == (app.component.rich is Some(_)) else {
    return None
  }
  Some({
    paragraph: token.to_int(),
    permille: self.permille,
    flags: 1 + self.ink.val + (if self.indicator.val { 2 } else { 0 }),
    x: origin.x(),
    y: origin.y(),
    split: origin.x() + preview.rect().x(),
    right: origin.x() + bar.rect().width(),
    bottom: origin.y() + bar.rect().height(),
  })
}

///|
fn Toolbar::input(self : Toolbar, app : App, event : EditorEvent) -> Bool {
  match event {
    Down => if self.active { self.pressed.set(true) }
    Cancel => self.pressed.set(false)
    Release | Activate =>
      if self.active && (event is Activate || self.pressed.peek()) {
        self.pressed.set(false)
        app.counts.actions += 1
        (app.component.press)()
        return true
      }
    Background => {
      self.active = false
      self.pressed.set(false)
    }
    Foreground => self.active = true
    Accent => self.accent.update(value => !value)
    Dark => self.dark.set(true)
    Light => self.dark.set(false)
    OpenDrawer(_)
    | BackStart(_, _)
    | BackProgress(_, _, _)
    | BackCancel(_, _)
    | BackCommit(_, _)
    | Snapshot(_, _)
    | Scroll(_)
    | Move(_, _)
    | FontScale(_)
    | Request(_, _)
    | Decoded(_, _, _, _) => ()
  }
  false
}
