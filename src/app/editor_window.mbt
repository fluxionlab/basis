///|
/// Windowed editors share the keyed list and edit protocol. Supply logical
/// width and height by key. Both must be finite and strictly positive.
/// Rich titles can also raise the row minimum for large system fonts.
/// Otherwise each axis uses max(supplied, 1 / display scale), before
/// accumulating distances and snapping shared edges. A density change
/// reapplies that minimum to the original values without calling size.
/// Supply the item again with RxList::set to refresh its size even when
/// the text is unchanged. Reordering preserves the last supplied size.
/// Set fill_width to stretch controls and spacers to the current viewport.
/// The supplied width is then only a positive fallback size.
/// A focused editor stays mounted outside the viewport. Other departing
/// keys retain their text, UTF-16 selection and revision until deletion.
/// A returning key receives a new tag after its removal was confirmed.
/// A refused removal leaves the displayed control connected until retry.
/// The viewport, prefetch on both sides and retained editors must fit
/// the 64-control batch limit.
pub fn Column::windowed_editors(
  self : Column,
  items : @delta.RxList[EditorItem],
  size : (Int32) -> (Double, Double),
  prefetch~ : Int32 = 1,
  fill_width~ : Bool = false,
) -> Unit {
  self.editors = Some(items)
  self.window = Some((size, prefetch, fill_width))
}

///|
priv struct IndexedEditor {
  supply : EditorSupply
  mut saved : Editing?
  supplied : (Double, Double)
  width : Double
  height : Double
  picture_height : Double
  bottom : Double
}

///|
priv struct DepartingEditor {
  tag : Int32
  shown : Editing?
  detached : Bool
}

///|
priv struct EditorWindow {
  size : (Int32) -> (Double, Double)
  prefetch : Int32
  fill_width : Bool
  mut width : Double
  picture : Picture
  mut font_height : Double
  mut indexed_height : Double
  index : Array[IndexedEditor]
  positions : Map[Int32, Int32]
  // A confirmed control remains editable until publication. Once detached,
  // only callbacks accepted before that boundary may still name its tag.
  // Neither state retains the owner's node, scope or subscriptions.
  departing : Map[Int32, DepartingEditor]
  widths : Array[Array[Double]]
  mut width_reads : Int32
  mut width_updates : Int32
  mut changed : (Int32, Int32)?
  mut viewport : Double
  mut scale : Double
  mut reported : Double
  mut pending_scroll : Bool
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
  config : ((Int32) -> (Double, Double), Int32, Bool),
) -> EditorWindow {
  {
    size: config.0,
    prefetch: config.1,
    fill_width: config.2,
    width: 0,
    picture: Picture::new(),
    font_height: 0,
    indexed_height: 0,
    index: [],
    positions: {},
    departing: {},
    widths: [],
    width_reads: 0,
    width_updates: 0,
    changed: None,
    viewport: 0,
    scale: 0,
    reported: 0,
    pending_scroll: false,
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
/// Track changed producer positions until the entire projection succeeds.
/// A duplicate may take more than one batch to repair.
fn EditorWindow::touch(self : EditorWindow, start : Int32, end : Int32) -> Unit {
  self.changed = match self.changed {
    None => Some((start, end))
    Some((a, b)) => Some((a.min(start), b.max(end)))
  }
}

///|
/// Prefer a surviving successor, then the nearest surviving predecessor.
/// The old index still has the order and edges seen before this patch.
fn EditorWindow::anchor(self : EditorWindow) -> Int32? {
  for i in self.first..<self.index.length() {
    if self.positions.get(self.index[i].supply.item.key) is Some(next) {
      return Some(next)
    }
  }
  for i = self.first - 1; i >= 0; i = i - 1 {
    if self.positions.get(self.index[i].supply.item.key) is Some(next) {
      return Some(next)
    }
  }
  None
}

///|
/// Stage only the affected range. If its total height changes, propagate
/// cumulative distances through the suffix without resampling those items.
/// Validate all keys and sizes before touching the accepted projection.
fn EditorWindow::index_items(
  self : EditorWindow,
  items : Array[EditorSupply]?,
  scale : Double,
  scroll : Bool,
) -> Bool {
  guard self.prefetch >= 0 && self.prefetch <= MAX_ROWS else { return false }
  let old = self.index.length()
  // Host-only changes use accepted supplies and leave the producer's
  // dirty span intact until a valid source batch can consume it.
  let n = if items is Some(rows) { rows.length() } else { old }
  let (start, stop) = if self.scale != scale ||
    self.font_height != self.indexed_height {
    (0, n)
  } else if items is None &&
    self.picture.changed &&
    self.positions.get(1) is Some(i) {
    (i, i + 1)
  } else {
    self.changed.unwrap_or((0, n))
  }
  let start = start.min(old).min(n)
  let end = if old != n { n } else { stop.min(n) }
  let removed_end = if old != n { old } else { end }
  let positions : Map[Int32, Int32] = Map([])
  let index = []
  let pixel = 1.0 / scale
  let mut bottom = self.edge(start)
  let mut i = start
  while i < n {
    if i >= end && bottom == self.edge(i) {
      break
    }
    self.indexed += 1
    let supply = if items is Some(rows) {
      rows[i]
    } else {
      self.index[i].supply
    }
    let key = supply.item.key
    let prior = self.positions.get(key)
    guard key > 0 &&
      supply.item.text.length() <= MAX_UNITS &&
      !positions.contains(key) else {
      return false
    }
    if prior is Some(j) && i < end && (j < start || j >= removed_end) {
      return false
    }
    let supplied = if prior is Some(j) &&
      physical_equal(self.index[j].supply, supply) {
      self.index[j].supplied
    } else {
      (self.size)(key)
    }
    guard supplied.0 > 0 &&
      supplied.0.is_finite() &&
      supplied.1 > 0 &&
      supplied.1.is_finite() else {
      return false
    }
    let width = supplied.0.max(pixel)
    let picture_height = self.picture.extra(key, scale)
    let height = supplied.1.max(pixel).max(self.font_height) + picture_height
    guard (bottom + height).is_finite() && bottom + height > bottom else {
      return false
    }
    bottom += height
    positions[key] = i
    // A saved value belongs to this accepted key, never its old rank.
    // Failed batches leave both the index and its off-screen edits intact.
    let saved = if prior is Some(j) && self.index[j].saved is Some(edit) {
      if self.index[j].supply.item.text != supply.item.text &&
        supply.basis == edit.version {
        Some(edit.refreshed(supply.item.text))
      } else {
        Some(edit)
      }
    } else {
      None
    }
    index.push(IndexedEditor::{
      supply,
      saved,
      supplied,
      width,
      height,
      picture_height,
      bottom,
    })
    i += 1
  }
  for j in start..<removed_end {
    self.positions.remove(self.index[j].supply.item.key)
  }
  for key, j in positions {
    self.positions[key] = j
  }
  let anchor = if scroll || old == 0 { None } else { self.anchor() }
  let old_top = self.edge(self.first)
  let old_height = if self.first < old {
    self.index[self.first].height
  } else {
    0
  }
  let previous = if old == 0 { scale } else { self.scale }
  let within = editor_pixels(self.offset, previous) -
    editor_pixels(old_top, previous)
  let displacement = (within * scale / previous).round()
  for j, item in index {
    if start + j < old {
      self.index[start + j] = item
    } else {
      self.index.push(item)
    }
  }
  if n < old {
    self.index.truncate(n)
  }
  self.indexed_height = self.font_height
  self.update_widths(start, end)
  if items is Some(_) {
    self.changed = None
  }
  // A density change alone normally reprojects the reported offset.
  // Restore the anchor only when the pixel minimum changed its geometry.
  let resized = self.first < n &&
    (
      self.edge(self.first) != old_top ||
      self.index[self.first].height != old_height
    )
  if !scroll && (items is Some(_) || resized) {
    self.offset = match anchor {
      Some(j) => {
        let top = editor_pixels(self.edge(j), scale)
        let last = editor_pixels(self.edge(j + 1), scale) - 1
        (top + displacement).min(last).max(top) / scale
      }
      None => 0
    }
  }
  true
}

///|
/// The leaves are the indexed rows. Each successive level covers twice
/// as many adjacent leaves. Omitted spans may start and end at any row.
fn EditorWindow::span_width(
  self : EditorWindow,
  level : Int32,
  i : Int32,
) -> Double {
  if level == 0 {
    self.index[i].width
  } else {
    self.widths[level - 1][i]
  }
}

///|
/// Only rebuild ancestors of changed positions. The open right edge of
/// each level may have a single child after appending or truncating.
fn EditorWindow::update_widths(
  self : EditorWindow,
  start : Int32,
  end : Int32,
) -> Unit {
  let mut level = 0
  let mut count = self.index.length()
  let mut left = start
  let mut right = end
  while count > 1 {
    if level == self.widths.length() {
      self.widths.push([])
    }
    let parents = self.widths[level]
    parents.resize(count / 2 + count % 2, 0.0)
    left = left / 2
    right = right / 2 + right % 2
    for i in left..<right {
      let a = self.span_width(level, 2 * i)
      parents[i] = if 2 * i + 1 < count {
        a.max(self.span_width(level, 2 * i + 1))
      } else {
        a
      }
      self.width_updates += 1
    }
    count = parents.length()
    level += 1
  }
  self.widths.truncate(level)
}

///|
/// Fold the two unpaired edges, then lift the remaining complete pairs.
/// Each gap needs at most two reads per level, without scanning its rows.
fn EditorWindow::max_width(
  self : EditorWindow,
  start : Int32,
  end : Int32,
) -> Double {
  let mut left = start
  let mut right = end
  let mut level = 0
  let mut width = 0.0
  while left < right {
    if left % 2 == 1 {
      width = width.max(self.span_width(level, left))
      self.width_reads += 1
      left += 1
    }
    if right % 2 == 1 {
      right -= 1
      width = width.max(self.span_width(level, right))
      self.width_reads += 1
    }
    left = left / 2
    right = right / 2
    level += 1
  }
  width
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
  retained : Array[Int32],
) -> Array[EditorSupply]? {
  let n = self.index.length()
  let extent = editor_pixels(self.edge(n), scale) / scale
  let height = editor_pixels(viewport, scale) / scale
  self.offset = self.offset.min((extent - height).max(0.0))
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
  let ranks = Array::makei(limit - start, i => start + i)
  for key in retained {
    if self.positions.get(key) is Some(i) && (i < start || i >= limit) {
      guard ranks.length() < MAX_ROWS else { return None }
      ranks.push(i)
    }
  }
  if ranks.length() > limit - start {
    ranks.sort()
  }
  self.projected += ranks.length()
  Some(ranks.map(i => self.index[i].supply))
}

///|
fn EditorWindow::style(self : EditorWindow, key : Int32) -> @layout.BoxStyle {
  let item = self.index[self.positions[key]]
  @layout.block_style()
  .with_size(
    @layout.px(if self.fill_width { self.width } else { item.width }),
    @layout.px(item.height - item.picture_height),
  )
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
  fn gap(start : Int32, end : Int32) -> Bool {
    let width = if self.fill_width {
      self.width
    } else {
      self.max_width(start, end)
    }
    let height = self.edge(end) - self.edge(start)
    let style = @layout.block_style()
      .with_size(@layout.px(width), @layout.px(height))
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
  let mut cursor = 0
  for row in rows {
    let i = self.positions[row.key]
    if cursor < i && !gap(cursor, i) {
      return None
    }
    if row.key == 1 && self.picture.wanted is Some(image) {
      let style = @layout.block_style()
        .with_size(
          @layout.px(image.width.max(1.0 / self.scale)),
          @layout.px(self.index[i].picture_height),
        )
        .with_flex_shrink(0)
      if self.picture.node is Some(node) && app.tree.is_alive(node) {
        guard app.tree.set_style(node, style) else { return None }
      } else {
        self.picture.node = Some(app.tree.create_node(owner=row.owner, style~))
      }
      nodes.push(self.picture.node.unwrap())
    }
    nodes.push(row.node)
    cursor = i + 1
  }
  if cursor < self.index.length() && !gap(cursor, self.index.length()) {
    return None
  }
  while self.gaps.length() > used {
    guard app.tree.remove_node(self.gaps.pop().unwrap()) else { return None }
  }
  Some(nodes)
}

///|
/// Only keys surviving the accepted source retain a connection to a
/// departing control. Index updates carry saved edits by key. Consume
/// newer native input after sampling the source's revision, so a stale
/// refresh in this tick cannot claim that input as its basis.
fn EditorWindow::departing_focus(
  self : EditorWindow,
  snapshots : Map[Int32, Editing],
) -> Array[Int32] {
  let focused = []
  for key in self.departing.keys().to_array() {
    guard self.positions.get(key) is Some(i) else {
      self.departing.remove(key)
      continue
    }
    let entry = self.index[i]
    let old = self.departing[key]
    if snapshots.get(old.tag) is Some(edit) &&
      (entry.saved is None || edit.version > entry.saved.unwrap().version) {
      entry.saved = Some(edit)
      self.departing[key] = { ..old, shown: Some(edit), }
    }
    if entry.saved is Some(edit) && edit.focused {
      focused.push(key)
    } else if old.detached {
      // Moves have already run. The index now owns the latest revision.
      self.departing.remove(key)
    }
  }
  focused
}

///|
/// Read the prior projection before reindexing. A rejected reveal is
/// still due, so pair its field and column with the candidate offset.
fn EditorList::fully_visible(
  self : EditorList,
  tag : Int32,
  window : EditorWindow,
) -> Bool {
  guard self.frames.get(tag) is Some(field) &&
    self.frames.get(0) is Some(column) else {
    return false
  }
  let scale = window.scale
  let y = editor_pixels(field.rect.y(), scale) -
    editor_pixels(window.offset, scale)
  y >= 0 &&
  y + editor_pixels(field.rect.height(), scale) <=
  editor_pixels(column.rect.height(), scale)
}

///|
fn EditorList::slide(
  self : EditorList,
  app : App,
  window : EditorWindow,
  snapshots : Map[Int32, Editing],
) -> Bool {
  let retained = self.rows
    .filter(row => row.bound.val.native_edit(snapshots.get(row.tag)).focused)
    .map(row => row.key)
  retained.append(window.departing_focus(snapshots))
  // The anchor wins whenever the field still fits. Snap each absolute
  // field edge, excluding the picture above it, just as layout does.
  let resized = window.viewport != self.available ||
    window.width != app.width ||
    window.scale != app.scale
  if !window.pending_scroll && resized {
    for key in retained {
      if window.positions.get(key) is Some(i) {
        let image = window.index[i].picture_height
        let top = editor_pixels(window.edge(i) + image, app.scale)
        let bottom = editor_pixels(window.edge(i + 1), app.scale)
        let height = editor_pixels(self.available, app.scale)
        let offset = editor_pixels(window.offset, app.scale)
        if top < offset || bottom > offset + height {
          window.offset = offset.max(bottom - height).min(top) / app.scale
        }
        break
      }
    }
  }
  guard window.select(self.available, app.scale, retained) is Some(items) else {
    return false
  }
  window.width = app.width
  // Release departing owners before allocating entrants. Confirmed controls
  // still live in the host and keep their own tags until the batch commits.
  let keep : Map[Int32, Bool] = Map([])
  for supply in items {
    keep[supply.item.key] = true
  }
  for row in self.rows {
    if !keep.contains(row.key) {
      if window.positions.get(row.key) is Some(i) {
        // Blur, edit and scroll may share one tick. Resolve the departing
        // incarnation before discarding its atom and layout owner.
        let entry = window.index[i]
        row.refresh(entry.supply)
        let edit = row.resolve(snapshots.get(row.tag), app.base > 0)
        if self.shown.contains(row.tag) {
          window.departing[row.key] = {
            tag: row.tag,
            shown: row.shown,
            detached: false,
          }
        }
        if edit.version > 0 ||
          edit.text != row.input ||
          edit.start != 0 ||
          edit.end != 0 {
          entry.saved = Some(edit)
        }
      }
      row.owner.dispose()
      self.frames.remove(row.tag)
    }
  }
  guard self.reconcile(app, items) else { return false }
  window.pending_scroll = false
  true
}

///|
fn EditorWindow::stat(self : EditorWindow, field : Int32) -> Int32 {
  match field {
    46 => self.picture.pending
    47 => self.picture.wanted.map(frame => frame.token).unwrap_or(0)
    34 => self.indexed
    35 => self.probes
    36 => self.projected
    37 => self.peak_rows
    38 => self.peak_nodes
    39 => self.gaps.length()
    41 => self.width_reads
    42 => self.width_updates
    40 =>
      if self.first >= self.index.length() {
        0
      } else {
        self.index[self.first].supply.item.key
      }
    _ => -1
  }
}
