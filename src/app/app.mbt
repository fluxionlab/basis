///|
pub struct App {
  priv rt : @delta.Runtime
  priv scope : @delta.OwnerScope
  priv scheduler : @delta.QueueScheduler
  priv tree : @layout.LayoutEngine
  priv root : @layout.LayoutNodeId
  priv component : Column
  priv generation : Int32
  priv width : Double
  priv height : Double
  priv scale : Double
  priv mut sequence : Int32
  priv mut queued : Int32
  priv mut base : Int32
  priv mut stopped : Bool
}

///|
pub fn mount(
  build : (@delta.Runtime) -> Column,
  generation : Int32,
  width : Double,
  height : Double,
  scale : Double,
) -> App? {
  guard generation > 0 &&
    width > 0 &&
    width <= 65536 &&
    height > 0 &&
    height <= 65536 &&
    scale > 0 &&
    scale <= 64 else {
    return None
  }
  let rt = @delta.Runtime::new()
  let scope = rt.create_scope()
  guard rt.try_create_child_scope(owner=scope) is Some(owner) else {
    scope.dispose()
    return None
  }
  let scheduler = @delta.QueueScheduler::new()
  let tree = @layout.LayoutEngine::new(rt)
  let component = owner.with_scope(() => build(rt))
  let style = @layout.flex_column()
    .with_size(@layout.px(width), @layout.px(height))
    .with_align_items(Center)
    .with_justify_content(Center)
  let root = tree.create_node(style~, user_tag=1UL, owner~)
  let font = @layout.TextStyle::new(font_size=36.0)
  let label = tree.create_text_node("", text_style=font, user_tag=2UL, owner~)
  let button = tree.create_node(
    style=@layout.block_style().with_size(@layout.px(160.0), @layout.px(56.0)),
    user_tag=3UL,
    owner~,
  )
  guard tree.is_alive(root) &&
    tree.is_alive(label) &&
    tree.is_alive(button) &&
    tree.set_children(root, [label, button]) &&
    tree.bind_text(label, scheduler~, () => ((component.read)(), font)) else {
    scope.dispose()
    return None
  }
  Some({
    rt,
    scope,
    scheduler,
    tree,
    root,
    component,
    generation,
    width,
    height,
    scale,
    sequence: 0,
    queued: 0,
    base: 0,
    stopped: false,
  })
}

///|
fn word(bytes : Bytes, offset : Int32) -> Int32 {
  bytes[offset].to_int() |
  (bytes[offset + 1].to_int() << 8) |
  (bytes[offset + 2].to_int() << 16) |
  (bytes[offset + 3].to_int() << 24)
}

///|
/// One host slot per process. Its generation changes on every mount.
/// Eight little-endian i32 fields, no native pointers or unaligned casts.
pub fn App::enqueue(self : App, event : Bytes) -> Bool {
  guard !self.stopped &&
    self.base > 0 &&
    event.length() == 32 &&
    word(event, 0) == 0x45534142 &&
    word(event, 4) == 1 &&
    word(event, 8) == 32 &&
    word(event, 12) == self.generation &&
    self.sequence < 2147483647 &&
    word(event, 16) == self.sequence + 1 &&
    word(event, 20) == 3 &&
    word(event, 24) == 1 &&
    word(event, 28) == 0 else {
    return false
  }
  self.sequence += 1
  self.queued += 1
  true
}

///|
/// Returns false on rejection. Never advance from an unconfirmed baseline.
pub fn App::flush(
  self : App,
  measure : &@layout.TextMeasurer,
  submit : (Bytes) -> Bool,
) -> Bool {
  guard !self.stopped && self.base < 2147483647 else { return false }
  if self.base != 0 && self.queued == 0 {
    return true
  }
  self.rt.batch(() => {
    for _ in 0..<self.queued {
      (self.component.press)()
    }
  })
  self.queued = 0
  self.scheduler.flush()
  let result = self.tree.compute(
    self.root,
    self.width,
    self.height,
    measure,
    scale_factor=self.scale,
  )
  if result.patches.is_empty() {
    return self.base != 0
  }
  // Frame header, then one fixed-size record per changed view. Slots
  // 1/2/3 identify column, label and button within the mount generation.
  let out = @buffer.Buffer()
  let _ = out
    ..write_int_le(0x46534142)
    ..write_int_le(1)
    ..write_int_le(32 + 40 * result.patches.length())
    ..write_int_le(self.generation)
    ..write_int_le(self.base + 1)
    ..write_int_le(self.base)
    ..write_int_le(result.patches.length())
    ..write_int_le(0)
  for patch in result.patches {
    guard patch is Upsert(user_tag~, frame~, ..) else {
      self.stopped = true
      return false
    }
    let id = frame.shaped_text_id().to_u64()
    guard id <= 2147483647UL && (user_tag == 2UL) == (id != 0UL) else {
      self.stopped = true
      return false
    }
    let rect = frame.rect()
    let _ = out
      ..write_int_le(user_tag.to_int())
      ..write_int_le(id.to_int())
      ..write_double_le(rect.x())
      ..write_double_le(rect.y())
      ..write_double_le(rect.width())
      ..write_double_le(rect.height())
  }
  guard submit(out.to_bytes()) else {
    self.stopped = true
    return false
  }
  self.base += 1
  true
}

///|
pub fn App::dispose(self : App, measure : &@layout.TextMeasurer) -> Bool {
  self.stopped = true
  self.queued = 0
  self.scope.dispose()
  ignore(self.tree.release_retired_shaped_texts(measure))
  self.scheduler.flush()
  self.rt.diagnostics().is_clean() &&
  self.tree.diagnostics().is_clean() &&
  self.scheduler.pending_count() == 0
}
