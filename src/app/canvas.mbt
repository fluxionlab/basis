///|
/// The low 16 bits are the layout slot, the high bits its binding generation.
const CHART_TAG : Int32 = 65538

///|
let chart_viewport : @locus.Rect = @locus.Rect::new(0, 0, 256, 160)

///|
priv struct Chart {
  mut caption : CanvasCaption?
  board : Board
  scene : @locus.SceneGraph
  router : @locus.PointerRouter
  marker : @locus.SceneNodeId
  second : @locus.SceneNodeId
  mut other : Double
  mut stops : Int32
  mut removing : Bool
  mut removed : Bool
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
fn second_box(y : Double) -> @locus.Rect {
  @locus.Rect::new(180, y - 12, 24, 24)
}

///|
fn chart_box(color : UInt32, pass~ : Bool = false) -> @locus.NodeVisual {
  @locus.NodeVisual::from_box(
    @locus.BoxVisual::solid(@locus.Color::from_u32_rgba(color)),
    pointer_events=if pass { None } else { Auto },
  )
}

///|
/// A scrollable native column with independent 256 × 160 chart and board surfaces.
pub fn canvas(rt : @delta.Runtime) -> Column {
  let page = column()
  let scene = @locus.scene_graph(rt)
  page.chart = Some({
    caption: None,
    board: Board::new(rt),
    scene,
    router: @locus.pointer_router(rt),
    marker: scene.create_node(
      visual=chart_box(0x1768EAFFU),
      rect=marker_box(80),
    ),
    second: scene.create_node(
      visual=chart_box(0x1768EAFFU),
      rect=second_box(80),
    ),
    other: 80,
    stops: 0,
    removing: false,
    removed: false,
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
  let page_height = (height + 64).max(640).max(2 * chart_height + 4 * margin)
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
  let board = app.tree.create_node(
    style=inner,
    user_tag=BOARD_TAG.to_uint64(),
    owner~,
  )
  app.nodes = [content, chart, board]
  for node in self.board.nodes {
    guard self.board.scene.append_child(self.board.scene.root(), node) else {
      return false
    }
  }
  let scene = self.scene
  let backdrop = scene.create_node(
    visual=chart_box(0xEAF1FAFFU),
    rect=chart_viewport,
  )
  let track = scene.create_node(
    visual=chart_box(0x93ABC9FFU, pass=true),
    rect=@locus.Rect::new(62, 8, 4, 144),
  )
  let second_track = scene.create_node(
    visual=chart_box(0x93ABC9FFU, pass=true),
    rect=@locus.Rect::new(190, 8, 4, 144),
  )
  guard app.tree.set_children(content, [chart, board]) &&
    scene.append_child(scene.root(), backdrop) &&
    scene.append_child(scene.root(), track) &&
    scene.append_child(scene.root(), self.marker) &&
    scene.append_child(scene.root(), second_track) &&
    scene.append_child(scene.root(), self.second) else {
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
  for target in [self.marker, self.second] {
    for i, kind in kinds {
      let handle = self.router.on(
        target,
        kind,
        _ => deliveries[i] += 1,
        scope=owner,
      )
      guard handle.is_valid() else { return false }
    }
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
  if scale != app.scale && self.caption is Some(c) {
    // StaticLayout measures in physical pixels. A graph-only caption
    // temporarily rejoins layout to obtain a line at the new density.
    if c.node is Some(node) {
      guard app.tree.invalidate_text_measurement(node) else { return false }
    } else {
      guard c.attach(app, caption_style(width, scale)) else { return false }
    }
  }
  if self.caption is Some(c) &&
    c.node is Some(node) &&
    !app.tree.set_style(node, caption_style(width, scale)) {
    return false
  }
  self.retry = true
  if self.removed {
    // Keep the remaining board and native toolbar in unscrolled page space.
    let margin = @layout.DimensionEdges::new(
      @layout.px(144 + chart_viewport.height().max(1.0 / scale)),
      @layout.px(0),
      @layout.px(48),
      @layout.px(0),
    )
    return app.tree.set_style(app.nodes[0], outer) &&
      app.tree.set_style(app.nodes[2], inner.with_margin(margin))
  }
  app.tree.set_style(app.nodes[0], outer) &&
  app.tree.set_style(app.nodes[1], inner) &&
  app.tree.set_style(app.nodes[2], inner)
}

///|
/// Synchronous response bits: consumed, captured, prevent parent interception.
/// -1 means rejected. Use local logical units in reference space for touch
/// kinds 1–4. Board actions 5–9 and local chart removal (12) take zero
/// pointer and coordinates. For adjustment (10) and deletion (11), pointer
/// is the element (1 P/red, 2 Q/blue). Only axis-aligned steps are valid.
/// Caption (13) on the chart tag may precede the first tick. Rebinding
/// (14), label removal (15) and text changes (16) use the last confirmed
/// caption tag. All four use zero pointer and coordinates.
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
    (self.base > 0 || kind == 13) &&
    pointer >= 0 &&
    x.is_finite() &&
    y.is_finite() &&
    self.component.chart is Some(chart) else {
    return -1
  }
  if kind >= 13 {
    guard pointer == 0 &&
      x == 0 &&
      y == 0 &&
      chart.caption_input(self, tag, kind) else {
      return -1
    }
    self.sequence += 1
    return 1
  }
  guard tag == CHART_TAG || tag == BOARD_TAG else { return -1 }
  let board = chart.board
  guard tag != CHART_TAG || !chart.removed else { return -1 }
  if kind >= 5 {
    match kind {
      5..<=9 if tag == BOARD_TAG && pointer == 0 && x == 0 && y == 0 =>
        if !board.action(kind) {
          return -1
        }
      10 if tag == CHART_TAG && x == 0 && y.abs() == 16 =>
        match pointer {
          1 => chart.value = (chart.value + y).max(12).min(148)
          2 => chart.other = (chart.other + y).max(12).min(148)
          _ => return -1
        }
      10 | 11 if tag == BOARD_TAG =>
        if !board.adjust(pointer, kind, x, y) {
          return -1
        }
      12 if tag == CHART_TAG &&
        pointer == 0 &&
        x == 0 &&
        y == 0 &&
        !chart.removing => chart.removing = true
      _ => return -1
    }
    self.sequence += 1
    return 1
  }
  let event : @locus.PointerEventKind = match kind {
    1 => Down
    2 => Move
    3 => Up
    4 => Cancel
    _ => return -1
  }
  let pointers = if tag == CHART_TAG { chart.pointers } else { board.pointers }
  guard (event == Down) != pointers.contains(pointer) else { return -1 }
  self.sequence += 1
  let pos = @locus.Vec2::new(x, y)
  let result = if tag == CHART_TAG {
    chart.route(pointer, event, pos)
  } else {
    board.route(pointer, event, pos)
  }
  if chart.stat(19) > 0 {
    result | 4
  } else {
    result
  }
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
  let held = router.captured_node(id)
  let result = router.dispatch(
    scene,
    @locus.PointerInput::new(kind, pos, pointer_id=id),
  )
  self.calls += 1
  self.pointers[id] = pos
  let mut consumed = held is Some(_)
  match kind {
    Down if result.target() is Some(node) &&
      (node == self.marker || node == self.second) =>
      consumed = router.set_pointer_capture(id, node)
    Down if result.propagation_stopped() => self.stops += 1
    Move if held is Some(node) && result.target() == held => {
      let y = pos.y().max(12).min(148)
      if node == self.marker {
        self.value = y
      } else {
        self.other = y
      }
    }
    Up | Cancel => {
      guard finish_contact(router, scene, id, self.pointers) else { return -1 }
    }
    _ => ()
  }
  (if consumed { 1 } else { 0 }) |
  (if router.captured_node(id) is Some(_) { 2 } else { 0 })
}

///|
/// A terminal listener can transfer the capture during Up or Cancel.
/// Release any such capture before leaving, then forget the pointer.
fn finish_contact(
  router : @locus.PointerRouter,
  scene : @locus.SceneGraph,
  id : Int32,
  pointers : Map[Int32, @locus.Vec2],
) -> Bool {
  ignore(router.release_pointer_capture(id))
  ignore(router.pointer_leave_viewport(scene, id))
  guard router.last_world_pos(id) is None && router.remove_pointer(id) else {
    return false
  }
  pointers.remove(id)
  true
}

///|
fn Chart::cancel_all(self : Chart) -> Bool {
  self.board.cancel_all() && self.cancel_markers()
}

///|
fn Chart::cancel_markers(self : Chart) -> Bool {
  for id in self.pointers.keys().to_array() {
    guard self.route(id, Cancel, self.pointers[id]) >= 0 else { return false }
  }
  self.router.diagnostics().active_pointers == 0 &&
  self.router.diagnostics().active_captures == 0
}

///|
fn Chart::dispose(self : Chart, lease : (Int32) -> Unit) -> Bool {
  let clean = self.board.dispose()
  self.dispose_markers(lease) && clean
}

///|
fn Chart::dispose_markers(self : Chart, lease : (Int32) -> Unit) -> Bool {
  if self.removed {
    return true
  }
  let empty = self.cancel_markers()
  self.router.dispose()
  self.scene.dispose()
  self.drain(lease)
  empty &&
  self.router.diagnostics().is_strictly_clean() &&
  self.scene.diagnostics().is_strictly_clean()
}

///|
fn Chart::stat(self : Chart, field : Int32) -> Int32 {
  match field {
    17 => self.calls + self.board.calls
    18 =>
      self.router.diagnostics().active_pointers +
      self.board.router.diagnostics().active_pointers
    19 =>
      self.router.diagnostics().active_captures +
      self.board.router.diagnostics().active_captures
    20 =>
      self.router.diagnostics().active_listeners +
      self.board.router.diagnostics().active_listeners
    21 =>
      self.scene.diagnostics().active_nodes +
      self.board.scene.diagnostics().active_nodes
    22 =>
      self.scene.diagnostics().pending_retired_shaped_texts +
      self.board.scene.diagnostics().pending_retired_shaped_texts
    23 => self.value.to_int()
    24..<=27 => self.deliveries[field - 24]
    28 =>
      self.scene.diagnostics().active_shaped_texts +
      self.board.scene.diagnostics().active_shaped_texts
    29 => self.deliveries[4]
    30 => self.deliveries[5]
    31 => self.other.to_int()
    32 => self.stops
    33..<=36 => {
      let index = 1 + (field - 33) / 2
      let node = self.board.nodes[index]
      if self.board.scene.visible(node) == Some(true) &&
        self.board.scene.rect(node) is Some(r) {
        if field % 2 == 1 {
          r.x().to_int()
        } else {
          r.y().to_int()
        }
      } else {
        -1
      }
    }
    37 => if self.removed { 1 } else { 0 }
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
  lease : (Int32) -> Unit,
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
      if (patch.user_tag() & 65535UL) == 4UL {
        guard patch is Remove(..) ||
          (
            self.caption is Some(c) &&
            patch is Upsert(node_id~, user_tag~, ..) &&
            c.node == Some(node_id) &&
            user_tag == c.tag.to_uint64()
          ) else {
          return false
        }
        continue
      }
      if self.removed &&
        patch is Remove(node_id~, user_tag~) &&
        node_id == app.nodes[1] &&
        user_tag == CHART_TAG.to_uint64() {
        continue
      }
      guard patch is Upsert(node_id~, user_tag~, frame~) else { return false }
      if user_tag == 1UL && node_id == app.nodes[0] {
        self.content = frame.rect()
      } else if user_tag == CHART_TAG.to_uint64() && node_id == app.nodes[1] {
        self.frame = frame.rect()
      } else if user_tag == BOARD_TAG.to_uint64() && node_id == app.nodes[2] {
        self.board.frame = frame.rect()
      } else {
        return false
      }
    }
  }
  if self.caption is Some(c) &&
    !self.removing &&
    !c.prepare(self, app, measure, lease) {
    self.retry = true
    return false
  }
  // Between submissions the scene is the confirmed hit-test source. Only
  // install pending business values while input is excluded by App::flush.
  // A rejected render consumes damage, so restore the hit source immediately
  // and retain the business value for a full repaint on the next tick.
  let absent = self.removing || self.removed
  let restore_markers = if absent {
    () => ()
  } else {
    guard self.scene.rect(self.marker) is Some(shown) &&
      self.scene.rect(self.second) is Some(previous) &&
      self.scene.set_rect(self.marker, marker_box(self.value)) &&
      self.scene.set_rect(self.second, second_box(self.other)) else {
      return false
    }
    () => {
      ignore(self.scene.set_rect(self.marker, shown))
      ignore(self.scene.set_rect(self.second, previous))
    }
  }
  let board = self.board
  let rollback = board.stage()
  let previous_base = app.base
  let full = app.base == 0 || self.retry
  let mut pending = true
  defer (if pending && app.base == previous_base {
    restore_markers()
    rollback()
    self.retry = true
  })
  let updates : Array[(Int32, @layout.Rect, Bytes)] = []
  for
    (tag, scene, encoder, rect) in [
      (CHART_TAG, self.scene, self.encoder, self.frame),
      (BOARD_TAG, board.scene, board.encoder, board.frame),
    ] {
    if absent && tag == CHART_TAG {
      continue
    }
    let repaint = full || (tag == BOARD_TAG && board.lost)
    if repaint {
      scene.mark_full_viewport_dirty()
    }
    let wire = if structured {
      let frame = @locus.render_frame(scene, viewport=chart_viewport)
      if frame.is_noop() {
        guard !repaint else { return false }
        continue
      }
      let data = encoder.encode(frame)
      guard @locus.decode_frame(data) == Ok(frame) else { return false }
      data
    } else {
      let data = @locus.render_frame_wire(
        scene,
        viewport=chart_viewport,
        encoder~,
      )
      if word(data, 8) == 0 && word(data, 12) == 0 {
        guard !repaint else { return false }
        continue
      }
      data
    }
    updates.push((tag, rect, wire))
  }
  let caption_changed = self.caption is Some(c) && (c.changed || self.removing)
  pending = self.removing || !updates.is_empty() || caption_changed
  guard pending else { return true }
  app.dirty = false
  let bytes = self.packet(app, updates)
  if caption_changed {
    counts.commands += 1
  }
  counts.commands += updates.length() + (if self.removing { 1 } else { 0 })
  counts.bytes += bytes.length()
  guard app.submit_frame(bytes, submit, copied) else { return false }
  if self.caption is Some(c) {
    c.shown_tag = c.tag
    c.changed = false
    if c.hide || self.removing || !c.visible {
      guard c.unbind(app, measure) else { return false }
      c.hide = false
      c.visible = false
      app.boxes[4] = None
    } else if app.boxes[4] != Some(c.rect) {
      app.boxes[4] = Some(c.rect)
      counts.boxes += 1
    }
  }
  if self.removing {
    self.caption = None
    guard self.dispose_markers(lease) && app.tree.remove_node(app.nodes[1]) else {
      return false
    }
    self.removed = true
    self.removing = false
    app.boxes[2] = None
  }
  self.retry = false
  board.lost = false
  for i, box in [self.content, self.frame, board.frame] {
    if i == 1 && self.removed {
      continue
    }
    if app.boxes[i + 1] != Some(box) {
      app.boxes[i + 1] = Some(box)
      counts.boxes += 1
    }
  }
  app.base += 1
  true
}

///|
/// Frame v3. One batch header, followed by changed canvases in layout order.
/// Each 64-byte envelope prefixes one complete, aligned locus display list.
fn Chart::packet(
  self : Chart,
  app : App,
  updates : Array[(Int32, @layout.Rect, Bytes)],
) -> Bytes {
  let out = @buffer.Buffer()
  let caption = if self.removing { None } else { self.caption }
  let mut size = if caption is Some(_) { 80 } else { 32 }
  for (_, _, wire) in updates {
    size += 64 + wire.length()
  }
  let _ = out
    ..write_int_le(0x46534142)
    ..write_int_le(3)
    ..write_int_le(size)
    ..write_int_le(app.generation)
    ..write_int_le(app.base + 1)
    ..write_int_le(app.base)
    // Bit 16 describes a board-only page. Zero payloads are valid
    // only when the chart itself is being removed.
    ..write_int_le(
      updates.length() |
      (if caption is Some(_) { 131072 } else { 0 }) |
      (if self.removing || self.removed { 65536 } else { 0 }),
    )
    ..write_int_le(32)
  if caption is Some(c) {
    let _ = out
      ..write_int_le(c.tag)
      ..write_int_le(c.key)
      ..write_int_le(if c.visible && !c.hide { c.key } else { 0 })
      ..write_int_le(app.generation)
      ..write_double_le(c.rect.x())
      ..write_double_le(c.rect.y())
      ..write_double_le(c.rect.width())
      ..write_double_le(c.rect.height())
  }
  for (tag, rect, wire) in updates {
    let _ = out
      ..write_int_le(tag)
      ..write_int_le(wire.length())
      ..write_double_le(self.content.width())
      ..write_double_le(self.content.height())
      ..write_double_le(rect.x())
      ..write_double_le(rect.y())
      ..write_double_le(rect.width())
      ..write_double_le(rect.height())
      ..write_double_le(app.scale)
      ..write_bytesview(wire)
  }
  out.to_bytes()
}
