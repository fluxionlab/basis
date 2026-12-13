///|
/// The low 16 bits are the layout slot, the high bits its binding generation.
const CHART_TAG : Int32 = 65538

///|
let chart_viewport : @locus.Rect = @locus.Rect::new(0, 0, 256, 160)

///|
priv struct Chart {
  scene : @locus.SceneGraph
  router : @locus.PointerRouter
  marker : @locus.SceneNodeId
  encoder : @locus.WireEncoder
  pointers : Map[Int32, @locus.Vec2]
  deliveries : Array[Int32]
  mut value : Double
  mut retry : Bool
  mut calls : Int32
  mut content : @layout.Rect
  mut frame : @layout.Rect
}

///|
fn marker_box(y : Double) -> @locus.Rect {
  @locus.Rect::new(52, y - 12, 24, 24)
}

///|
fn chart_box(color : UInt32, pass~ : Bool = false) -> @locus.NodeVisual {
  @locus.NodeVisual::from_box(
    @locus.BoxVisual::solid(@locus.Color::from_u32_rgba(color)),
    pointer_events=if pass { None } else { Auto },
  )
}

///|
/// A scrollable native column with a chart in a 256 × 160 local coordinate space.
pub fn canvas(rt : @delta.Runtime) -> Column {
  let page = column()
  let scene = @locus.scene_graph(rt)
  page.chart = Some({
    scene,
    router: @locus.pointer_router(rt),
    marker: scene.create_node(
      visual=chart_box(0x1768EAFFU),
      rect=marker_box(80),
    ),
    encoder: @locus.wire_encoder(),
    pointers: {},
    deliveries: Array::make(6, 0),
    value: 80,
    retry: false,
    calls: 0,
    content: @layout.Rect::zero(),
    frame: @layout.Rect::zero(),
  })
  page
}

///|
/// Reject a viewport that has no physical area before touching live state.
/// A valid viewport can still have a subpixel chart. Honor at least one
/// device pixel inside layout so its two cumulative edges stay distinct.
fn canvas_styles(
  width : Double,
  height : Double,
  scale : Double,
) -> (@layout.BoxStyle, @layout.BoxStyle)? {
  let viewport = @layout.round_rect_to_pixel_grid(
    @layout.Point::zero(),
    @layout.Rect::new(0, 0, width, height),
    scale,
  )
  guard !viewport.is_empty() else { return None }
  let pixel = 1.0 / scale
  let chart_width = chart_viewport.width().max(pixel).min(width)
  let chart_height = chart_viewport.height().max(pixel)
  let margin = 48.0
  let page_height = (height + 64).max(640).max(chart_height + 2 * margin)
  let content = @layout.flex_column()
    .with_size(@layout.px(width), @layout.px(page_height))
    .with_align_items(Center)
  let chart = @layout.BoxStyle::default()
    .with_size(@layout.px(chart_width), @layout.px(chart_height))
    .with_margin(@layout.DimensionEdges::xy(@layout.px(0), @layout.px(margin)))
  Some((content, chart))
}

///|
fn Chart::attach(self : Chart, app : App) -> Bool {
  guard canvas_styles(app.width, app.height, app.scale) is Some((outer, inner)) else {
    return false
  }
  let owner = app.owner
  let content = app.tree.create_node(style=outer, user_tag=1UL, owner~)
  let chart = app.tree.create_node(
    style=inner,
    user_tag=CHART_TAG.to_uint64(),
    owner~,
  )
  app.nodes = [content, chart]
  let scene = self.scene
  let backdrop = scene.create_node(
    visual=chart_box(0xEAF1FAFFU),
    rect=chart_viewport,
  )
  let track = scene.create_node(
    visual=chart_box(0x93ABC9FFU, pass=true),
    rect=@locus.Rect::new(62, 8, 4, 144),
  )
  guard app.tree.set_children(content, [chart]) &&
    scene.append_child(scene.root(), backdrop) &&
    scene.append_child(scene.root(), track) &&
    scene.append_child(scene.root(), self.marker) else {
    return false
  }
  // Never capture the chart or router in their own listeners.
  let deliveries = self.deliveries
  let kinds : Array[@locus.PointerEventKind] = [
    Down,
    Move,
    Up,
    Cancel,
    Enter,
    Leave,
  ]
  for i, kind in kinds {
    let handle = self.router.on(
      self.marker,
      kind,
      _ => deliveries[i] += 1,
      scope=owner,
    )
    guard handle.is_valid() else { return false }
  }
  self.router
  .on(backdrop, Down, ctx => ctx.stop_propagation(), scope=owner)
  .is_valid()
}

///|
fn Chart::resize(
  self : Chart,
  app : App,
  width : Double,
  height : Double,
  scale : Double,
) -> Bool {
  guard canvas_styles(width, height, scale) is Some((outer, inner)) else {
    return false
  }
  self.retry = true
  app.tree.set_style(app.nodes[0], outer) &&
  app.tree.set_style(app.nodes[1], inner)
}

///|
/// Synchronous response bits: consumed, captured, prevent parent interception.
/// -1 means rejected. Coordinates are chart-local logical units in reference space.
pub fn App::canvas_input(
  self : App,
  generation : Int32,
  tag : Int32,
  pointer : Int32,
  kind : Int32,
  x : Double,
  y : Double,
) -> Int32 {
  guard !self.stopped &&
    !self.busy &&
    self.generation == generation &&
    self.sequence < 2147483647 &&
    self.base > 0 &&
    tag == CHART_TAG &&
    pointer >= 0 &&
    x.is_finite() &&
    y.is_finite() &&
    self.component.chart is Some(chart) else {
    return -1
  }
  let event : @locus.PointerEventKind = match kind {
    1 => Down
    2 => Move
    3 => Up
    4 => Cancel
    _ => return -1
  }
  guard (event == Down) != chart.pointers.contains(pointer) else { return -1 }
  self.sequence += 1
  chart.route(pointer, event, @locus.Vec2::new(x, y))
}

///|
fn Chart::route(
  self : Chart,
  id : Int32,
  kind : @locus.PointerEventKind,
  pos : @locus.Vec2,
) -> Int32 {
  let router = self.router
  let scene = self.scene
  let held = router.captured_node(id) == Some(self.marker)
  let result = router.dispatch(
    scene,
    @locus.PointerInput::new(kind, pos, pointer_id=id),
  )
  self.calls += 1
  self.pointers[id] = pos
  let mut consumed = held
  match kind {
    Down if result.target() == Some(self.marker) =>
      consumed = router.set_pointer_capture(id, self.marker)
    Move if held && result.target() == Some(self.marker) =>
      self.value = pos.y().max(12).min(148)
    Up | Cancel => {
      ignore(router.release_pointer_capture(id))
      ignore(router.pointer_leave_viewport(scene, id))
      guard router.last_world_pos(id) is None && router.remove_pointer(id) else {
        return -1
      }
      self.pointers.remove(id)
    }
    _ => ()
  }
  (if consumed { 1 } else { 0 }) |
  (if router.captured_node(id) is Some(_) { 2 } else { 0 }) |
  (if router.diagnostics().active_captures > 0 { 4 } else { 0 })
}

///|
fn Chart::cancel_all(self : Chart) -> Bool {
  for id in self.pointers.keys().to_array() {
    guard self.route(id, Cancel, self.pointers[id]) >= 0 else { return false }
  }
  self.router.diagnostics().active_pointers == 0 &&
  self.router.diagnostics().active_captures == 0
}

///|
fn Chart::dispose(self : Chart) -> Bool {
  let empty = self.cancel_all()
  self.router.dispose()
  self.scene.dispose()
  let retired = self.scene.drain_retired_shaped_texts()
  empty &&
  retired.is_empty() &&
  self.router.diagnostics().is_strictly_clean() &&
  self.scene.diagnostics().is_strictly_clean()
}

///|
fn Chart::stat(self : Chart, field : Int32) -> Int32 {
  match field {
    17 => self.calls
    18 => self.router.diagnostics().active_pointers
    19 => self.router.diagnostics().active_captures
    20 => self.router.diagnostics().active_listeners
    21 => self.scene.diagnostics().active_nodes
    22 => self.scene.diagnostics().pending_retired_shaped_texts
    23 => self.value.to_int()
    24..<=27 => self.deliveries[field - 24]
    28 => self.scene.diagnostics().active_shaped_texts
    29 => self.deliveries[4]
    30 => self.deliveries[5]
    _ => -1
  }
}

///|
fn Chart::flush(
  self : Chart,
  app : App,
  measure : &@layout.TextMeasurer,
  submit : (Bytes) -> Bool,
  copied : () -> Int32,
  structured : Bool,
) -> Bool {
  let counts = app.counts
  if app.dirty {
    let result = app.tree.compute(
      app.nodes[0],
      app.width,
      app.height,
      measure,
      scale_factor=app.scale,
    )
    counts.solves += 1
    counts.hits += result.stats.layout_cache_hits
    counts.misses += result.stats.visited_nodes
    for patch in result.patches {
      guard patch is Upsert(node_id~, user_tag~, frame~) else { return false }
      if user_tag == 1UL && node_id == app.nodes[0] {
        self.content = frame.rect()
      } else if user_tag == CHART_TAG.to_uint64() && node_id == app.nodes[1] {
        self.frame = frame.rect()
      } else {
        return false
      }
    }
  }
  // Between submissions the scene is the confirmed hit-test source. Only
  // install pending business values while input is excluded by App::flush.
  // A rejected render consumes damage, so restore the hit source immediately
  // and retain the business value for a full repaint on the next tick.
  guard self.scene.rect(self.marker) is Some(shown) &&
    self.scene.set_rect(self.marker, marker_box(self.value)) else {
    return false
  }
  let previous_base = app.base
  defer (if app.base == previous_base && shown != marker_box(self.value) {
    ignore(self.scene.set_rect(self.marker, shown))
    self.retry = true
  })
  let full = app.base == 0 || app.dirty || self.retry
  if full {
    self.scene.mark_full_viewport_dirty()
  }
  let wire = if structured {
    let frame = @locus.render_frame(self.scene, viewport=chart_viewport)
    if frame.is_noop() {
      return !full
    }
    let data = self.encoder.encode(frame)
    guard @locus.decode_frame(data) == Ok(frame) else { return false }
    data
  } else {
    let data = @locus.render_frame_wire(
      self.scene,
      viewport=chart_viewport,
      encoder=self.encoder,
    )
    // The encoder writes damage_count and command_count at offsets 8 and 12.
    if word(data, 8) == 0 && word(data, 12) == 0 {
      return !full
    }
    data
  }
  app.dirty = false
  let bytes = self.packet(app, wire)
  counts.commands += 1
  counts.bytes += bytes.length()
  self.retry = !app.submit_frame(bytes, submit, copied)
  guard !self.retry else { return false }
  for i, box in [self.content, self.frame] {
    if app.boxes[i + 1] != Some(box) {
      app.boxes[i + 1] = Some(box)
      counts.boxes += 1
    }
  }
  app.base += 1
  true
}

///|
/// Frame v3. The 32-byte Basis header is followed by one 64-byte canvas
/// envelope and the unmodified, naturally aligned locus display list.
fn Chart::packet(self : Chart, app : App, wire : Bytes) -> Bytes {
  let out = @buffer.Buffer()
  let _ = out
    ..write_int_le(0x46534142)
    ..write_int_le(3)
    ..write_int_le(96 + wire.length())
    ..write_int_le(app.generation)
    ..write_int_le(app.base + 1)
    ..write_int_le(app.base)
    ..write_int_le(1)
    ..write_int_le(32)
    ..write_int_le(CHART_TAG)
    ..write_int_le(wire.length())
    ..write_double_le(self.content.width())
    ..write_double_le(self.content.height())
    ..write_double_le(self.frame.x())
    ..write_double_le(self.frame.y())
    ..write_double_le(self.frame.width())
    ..write_double_le(self.frame.height())
    ..write_double_le(app.scale)
    ..write_bytesview(wire)
  out.to_bytes()
}
