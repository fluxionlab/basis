///|
/// Slot 4 is a native caption with a generation-checked binding to the
/// chart's final text run. Removing the caption leaves the run attached.
const CAPTION_TAG : Int32 = 65540

///|
priv struct CanvasCaption {
  run : @locus.SceneNodeId
  mut node : @layout.LayoutNodeId?
  mut text : String
  mut tag : Int32
  mut shown_tag : Int32
  mut key : Int32
  mut rect : @layout.Rect
  mut rebind : Bool
  mut hide : Bool
  mut visible : Bool
  mut changed : Bool
}

///|
// Keep each edge inside the unscrolled page. The viewport may be just
// one device pixel at the smallest accepted positive scales.
fn caption_rect(width : Double, scale : Double) -> @layout.Rect {
  let pixel = 1.0 / scale
  let side = pixel.max(32)
  let left = (width - side).max(0).min(16)
  let top = (640.0 - side).max(0).min(488)
  @layout.Rect::new(left, top, side.min(width), side)
}

///|
fn caption_style(width : Double, scale : Double) -> @layout.BoxStyle {
  let r = caption_rect(width, scale)
  @layout.block_style()
  .with_position(Absolute)
  .with_size(@layout.px(r.width()), @layout.px(r.height()))
  .with_inset(
    @layout.DimensionEdges::new(
      @layout.px(r.y()),
      @layout.Dimension::auto(),
      @layout.Dimension::auto(),
      @layout.px(r.x()),
    ),
  )
}

///|
// Replacement runs before App publishes its new viewport. Pass the style
// for the target grid explicitly on every attachment.
fn CanvasCaption::attach(
  self : CanvasCaption,
  app : App,
  style : @layout.BoxStyle,
) -> Bool {
  let node = app.tree.create_text_node(
    self.text,
    owner=app.owner,
    user_tag=self.tag.to_uint64(),
    text_style=@layout.TextStyle::new(font_size=16),
    style~,
  )
  self.node = Some(node)
  app.dirty = true
  self.changed = true
  app.tree.append_child(app.nodes[0], node)
}

///|
fn Chart::caption_input(
  self : Chart,
  app : App,
  tag : Int32,
  kind : Int32,
) -> Bool {
  guard !self.removed && !self.removing else { return false }
  if kind == 13 && tag == CHART_TAG && self.caption is None {
    let run = self.scene.create_node(
      visual=@locus.NodeVisual::from_text_run(
        @locus.TextRunVisual::new(@locus.Color::black()),
        pointer_events=None,
      ),
      rect=caption_box,
    )
    let caption : CanvasCaption = {
      run,
      node: None,
      text: "甲",
      tag: CAPTION_TAG,
      shown_tag: 0,
      key: 0,
      rect: @layout.Rect::zero(),
      hide: false,
      visible: true,
      changed: true,
      rebind: false,
    }
    self.caption = Some(caption)
    return self.scene.append_child(self.scene.root(), run) &&
      caption.attach(app, caption_style(app.width, app.scale))
  }
  guard self.caption is Some(c) &&
    c.shown_tag == tag &&
    tag > 0 &&
    c.node is Some(node) &&
    c.visible &&
    !c.changed else {
    return false
  }
  match kind {
    14 if c.tag == CAPTION_TAG && c.text == "甲" => {
      c.tag += 65536
      guard app.tree.set_user_tag(node, c.tag.to_uint64()) else { return false }
      c.rebind = true
      app.dirty = true
    }
    15 => c.hide = true
    16 => {
      c.text = if c.text == "甲" { "乙" } else { "甲" }
      guard app.tree.set_text(
        node,
        c.text,
        text_style=@layout.TextStyle::new(font_size=16),
      ) else {
        return false
      }
      app.dirty = true
    }
    _ => return false
  }
  c.changed = true
  true
}

///|
let caption_box : @locus.Rect = @locus.Rect::new(112, 16, 32, 32)

///|
/// A positive ID starts a graph hold. Only a drain from that graph can
/// end it (negative ID). Neither transition is a layout release.
fn Chart::drain(self : Chart, lease : (Int32) -> Unit) -> Unit {
  for id in self.scene.drain_retired_shaped_texts() {
    lease(-id.to_raw())
  }
}

///|
fn CanvasCaption::prepare(
  self : CanvasCaption,
  chart : Chart,
  app : App,
  measure : &@layout.TextMeasurer,
  lease : (Int32) -> Unit,
) -> Bool {
  guard self.node is Some(node) else {
    guard self.key > 0 && !self.visible else { return false }
    // The graph-only packet still carries a box. There is no layout node
    // left to update it, so snap the same absolute box on the current page.
    self.rect = @layout.round_rect_to_pixel_grid(
      @layout.Point::zero(),
      caption_rect(app.width, app.scale),
      app.scale,
    )
    return true
  }
  guard app.tree.committed_frame(node) is Some(frame) &&
    app.tree.user_tag(node) == Some(self.tag.to_uint64()) else {
    return false
  }
  let value = frame.shaped_text_id().to_u64()
  guard value > 0UL && value <= 2147483647UL else {
    ignore(app.tree.invalidate_text_measurement(node))
    return false
  }
  let id = value.to_int()
  let scene = chart.scene
  if self.key != id {
    guard scene.set_shaped_text(self.run, @locus.ShapedTextId::from_raw(id)) else {
      return false
    }
    lease(id)
    self.key = id
    self.changed = true
  }
  self.rect = frame.rect()
  if self.rebind {
    // Measure the transient preview without disturbing the adopted A in
    // the layout tree. Its temporary measurement ends before the graph drain.
    let preview = measure
      .measure(
        "乙",
        @layout.TextStyle::new(font_size=16),
        @layout.AvailableSpace::max_content(),
        @layout.AvailableSpace::max_content(),
      )
      .shaped_text_id()
    guard !preview.is_none() else { return false }
    // The tree never sees this measurement. Give it back at full width
    // even if the graph cannot accept the handle or rejects the swap.
    defer measure.release(preview)
    guard preview.to_u64() <= 2147483647UL else { return false }
    let second = preview.to_u64().to_int()
    guard second != id &&
      scene.set_shaped_text(self.run, @locus.ShapedTextId::from_raw(second)) else {
      return false
    }
    lease(second)
    guard scene.set_shaped_text(self.run, @locus.ShapedTextId::from_raw(id)) else {
      return false
    }
    self.rebind = false
  }
  chart.drain(lease)
  true
}

///|
fn CanvasCaption::unbind(
  self : CanvasCaption,
  app : App,
  measure : &@layout.TextMeasurer,
) -> Bool {
  if self.node is Some(node) {
    guard app.tree.remove_node(node) else { return false }
    self.node = None
    ignore(app.tree.release_retired_shaped_texts(measure))
  }
  true
}

///|
fn Chart::replace_pool(
  self : Chart,
  app : App,
  old : &@layout.TextMeasurer,
  style : @layout.BoxStyle,
  lease : (Int32) -> Unit,
) -> Bool {
  guard self.caption is Some(c) else { return true }
  guard self.scene.set_shaped_text(c.run, @locus.ShapedTextId::none()) else {
    return false
  }
  self.drain(lease)
  c.shown_tag = 0
  c.key = 0
  c.unbind(app, old) && c.attach(app, style)
}
