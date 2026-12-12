///|
/// Windowed editors share the keyed list and edit protocol. Supply logical
/// width and height by key, sampled on list updates. The viewport, prefetch
/// on both sides and retained editors must fit the 64-control batch limit.
pub fn Column::windowed_editors(
  self : Column,
  items : @delta.RxList[EditorItem],
  size : (Int32) -> (Double, Double),
  prefetch~ : Int32 = 1,
) -> Unit {
  self.editors = Some(items)
  self.window = Some((size, prefetch))
}

///|
priv struct IndexedEditor {
  supply : EditorSupply
  width : Double
  height : Double
  bottom : Double
}

///|
priv struct EditorWindow {
  size : (Int32) -> (Double, Double)
  prefetch : Int32
  mut index : Array[IndexedEditor]
  mut viewport : Double
  mut scale : Double
  mut reported : Double
  mut offset : Double
  mut first : Int32
  mut start : Int32
  mut limit : Int32
  gaps : Array[@layout.LayoutNodeId]
  mut indexed : Int32
  mut probes : Int32
  mut projected : Int32
  mut peak_rows : Int32
  mut peak_nodes : Int32
}

///|
fn EditorWindow::new(
  config : ((Int32) -> (Double, Double), Int32),
) -> EditorWindow {
  {
    size: config.0,
    prefetch: config.1,
    index: [],
    viewport: 0,
    scale: 0,
    reported: 0,
    offset: 0,
    first: 0,
    start: 0,
    limit: 0,
    gaps: [],
    indexed: 0,
    probes: 0,
    projected: 0,
    peak_rows: 0,
    peak_nodes: 0,
  }
}

///|
/// Keep the last valid projection separate from the producer's patch cursor.
/// Never sample business data or copy the source array on a scroll event.
fn EditorWindow::index_items(
  self : EditorWindow,
  items : Array[EditorSupply],
) -> Bool {
  guard self.prefetch >= 0 && self.prefetch <= MAX_ROWS else { return false }
  let index = []
  let mut bottom = 0.0
  for supply in items {
    self.indexed += 1
    let (width, height) = (self.size)(supply.item.key)
    guard width > 0 &&
      width.is_finite() &&
      height > 0 &&
      (bottom + height).is_finite() &&
      bottom + height > bottom else {
      return false
    }
    bottom += height
    index.push(IndexedEditor::{ supply, width, height, bottom, })
  }
  self.index = index
  true
}

///|
fn EditorWindow::edge(self : EditorWindow, i : Int32) -> Double {
  if i == 0 {
    0
  } else {
    self.index[i - 1].bottom
  }
}

///|
/// Use the layout engine's absolute edge rule, including its half-pixel
/// stabilization. Compare integer pixels so that adding the viewport cannot
/// move an exactly coincident edge by one floating-point unit at 3x.
fn editor_pixels(y : Double, scale : Double) -> Double {
  let snapped = @layout.round_rect_to_pixel_grid(
    @layout.Point::zero(),
    @layout.Rect::new(0, y, 0, 0),
    scale,
  )
  (snapped.y() * scale).round()
}

///|
fn EditorWindow::select(
  self : EditorWindow,
  viewport : Double,
  scale : Double,
) -> Array[EditorSupply]? {
  let n = self.index.length()
  self.offset = self.offset.min((self.edge(n) - viewport).max(0.0))
  let top = editor_pixels(self.offset, scale)
  let bottom = top + editor_pixels(viewport, scale)
  fn boundary(i : Int32) -> Double {
    editor_pixels(self.edge(i), scale)
  }
  let mut low = 0
  let mut high = n
  while low < high {
    self.probes += 1
    let mid = low + (high - low) / 2
    if boundary(mid + 1) <= top {
      low = mid + 1
    } else {
      high = mid
    }
  }
  let start = (low - self.prefetch).max(0)
  let mut end = low
  while end < n && boundary(end) < bottom {
    end += 1
    guard end - start <= MAX_ROWS else { return None }
  }
  let limit = end + (n - end).min(self.prefetch)
  guard limit - start <= MAX_ROWS else { return None }
  self.viewport = viewport
  self.scale = scale
  self.first = low
  self.start = start
  self.limit = limit
  Some(
    Array::makei(limit - start, i => {
      self.projected += 1
      self.index[start + i].supply
    }),
  )
}

///|
fn EditorWindow::style(self : EditorWindow, i : Int32) -> @layout.BoxStyle {
  let item = self.index[self.start + i]
  @layout.block_style()
  .with_size(@layout.px(item.width), @layout.px(item.height))
  .with_flex_shrink(0)
}

///|
/// Empty stretches participate in the same flex solve as live controls.
/// They have no editor scope, tag or host object.
fn EditorWindow::children(
  self : EditorWindow,
  app : App,
  rows : Array[EditorRow],
) -> Array[@layout.LayoutNodeId]? {
  let nodes = []
  let mut used = 0
  fn gap(height : Double) -> Bool {
    let style = @layout.block_style()
      .with_height(@layout.px(height))
      .with_flex_shrink(0)
    if used == self.gaps.length() {
      let node = app.tree.create_node(owner=app.owner, style~)
      guard app.tree.is_alive(node) else { return false }
      self.gaps.push(node)
      self.peak_nodes = self.peak_nodes.max(app.tree.node_count())
    } else if !app.tree.set_style(self.gaps[used], style) {
      return false
    }
    nodes.push(self.gaps[used])
    used += 1
    true
  }
  if self.start > 0 && !gap(self.edge(self.start)) {
    return None
  }
  for row in rows {
    nodes.push(row.node)
  }
  if self.limit < self.index.length() &&
    !gap(self.edge(self.index.length()) - self.edge(self.limit)) {
    return None
  }
  while self.gaps.length() > used {
    guard app.tree.remove_node(self.gaps.pop().unwrap()) else { return None }
  }
  Some(nodes)
}

///|
fn EditorList::slide(
  self : EditorList,
  app : App,
  window : EditorWindow,
) -> Bool {
  guard window.select(app.height, app.scale) is Some(items) else { return false }
  // Release departing owners before allocating entrants. Confirmed controls
  // still live in the host and keep their own tags until the batch commits.
  let keep : Map[Int32, Bool] = Map([])
  for supply in items {
    keep[supply.item.key] = true
  }
  for row in self.rows {
    if !keep.contains(row.key) {
      row.owner.dispose()
      self.frames.remove(row.tag)
    }
  }
  self.reconcile(app, items)
}

///|
fn EditorWindow::stat(self : EditorWindow, field : Int32) -> Int32 {
  match field {
    34 => self.indexed
    35 => self.probes
    36 => self.projected
    37 => self.peak_rows
    38 => self.peak_nodes
    39 => self.gaps.length()
    40 =>
      if self.first >= self.index.length() {
        0
      } else {
        self.index[self.first].supply.item.key
      }
    _ => -1
  }
}
