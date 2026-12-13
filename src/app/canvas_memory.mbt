///|
/// Host scrolling changes only the conversion from window to local coordinates.
pub fn Memory::canvas_scroll(self : Memory, y : Double) -> Bool {
  guard !self.closed &&
    self.views.contains(1) &&
    y >= 0 &&
    y <= self.chart_range else {
    return false
  }
  self.offset = Some(y)
  true
}

///|
pub fn Memory::canvas_input(
  self : Memory,
  id : Int32,
  kind : Int32,
  x : Double,
  y : Double,
) -> Int32 {
  self.local_input(CHART_TAG, id, kind, x, y)
}

///|
fn Memory::local_input(
  self : Memory,
  tag : Int32,
  id : Int32,
  kind : Int32,
  x : Double,
  y : Double,
) -> Int32 {
  guard !self.closed &&
    self.views.contains(1) &&
    self.views.get(tag & 65535) is Some(chart) &&
    self.offset is Some(offset) else {
    return -1
  }
  let r = chart.rect
  self.app.canvas_input(
    self.generation,
    tag,
    id,
    kind,
    (x - r.x()) * 256 / r.width(),
    (y + offset - r.y()) * 160 / r.height(),
  )
}

///|
priv struct ChartFill {
  rect : @locus.Rect
  color : UInt32
}

///|
/// Normalize the supported subset before touching the persistent bitmap.
fn chart_fills(frame : @locus.DisplayFrame) -> (Array[ChartFill], Int32)? {
  let mut key = 0
  let fills : Array[ChartFill] = []
  let mut translation : @locus.Transform2D? = None
  for op in frame.ops() {
    match op {
      PushTransform(t) if translation is None && t.is_translation_only() =>
        translation = Some(t)
      PopTransform if translation is Some(_) => translation = None
      DrawRectFill(rect, Solid(color)) if !rect.is_empty() && key == 0 => {
        let world = match translation {
          Some(t) => t.transform_rect_aabb(rect)
          None => rect
        }
        guard chart_viewport.contains_rect(world) else { return None }
        fills.push({ rect: world, color: color.to_u32_rgba(), })
      }
      DrawTextRun(shaped_text~, bounds~, baseline=None, style~) if key == 0 &&
        shaped_text.to_raw() > 0 &&
        style == @locus.TextRunVisual::new(@locus.Color::black()) &&
        translation is Some(t) &&
        t.transform_rect_aabb(bounds) == caption_box =>
        key = shaped_text.to_raw()
      _ => return None
    }
  }
  if translation is None {
    Some((fills, key))
  } else {
    None
  }
}

///|
priv struct SurfaceUpdate {
  slot : Int32
  page : @layout.Rect
  rect : @layout.Rect
  scale : Double
  damage : Array[@locus.Rect]
  key : Int32
  fills : Array[ChartFill]
}

///|
fn decode_surface(bytes : Bytes) -> SurfaceUpdate? {
  guard bytes.length() >= 88 &&
    (word(bytes, 0) == CHART_TAG || word(bytes, 0) == BOARD_TAG) &&
    word(bytes, 4) == bytes.length() - 64 &&
    number(bytes, 56) > 0 &&
    number(bytes, 56) <= 64 &&
    @layout.Rect::try_new(0, 0, number(bytes, 8), number(bytes, 16))
    is Some(page) &&
    @layout.Rect::try_new(
      number(bytes, 24),
      number(bytes, 32),
      number(bytes, 40),
      number(bytes, 48),
    )
    is Some(rect) &&
    rect.width() > 0 &&
    rect.height() > 0 &&
    rect.x() >= 0 &&
    rect.y() >= 0 &&
    rect.width() <= page.width() - rect.x() &&
    rect.height() <= page.height() - rect.y() &&
    word(bytes, 72) > 0 &&
    word(bytes, 72) <= 64 &&
    word(bytes, 76) >= 0 &&
    word(bytes, 76) <= 192 &&
    bytes.length() <= 88 + 64 * 32 + 192 * 80 &&
    @locus.decode_frame(bytes[64:].to_owned()) is Ok(frame) &&
    !frame.is_pixel_snapped() &&
    @locus.encode_frame(frame) == bytes[64:].to_owned() &&
    chart_fills(frame) is Some((fills, key)) else {
    return None
  }
  for damage in frame.damage_rects() {
    guard !damage.is_empty() && chart_viewport.contains_rect(damage) else {
      return None
    }
  }
  Some({
    slot: word(bytes, 0) & 65535,
    key,
    page,
    rect,
    scale: number(bytes, 56),
    damage: frame.damage_rects(),
    fills,
  })
}

///|
/// Straight RGBA source over a premultiplied RGBA destination.
fn source_over(src : UInt32, dst : UInt32) -> UInt32 {
  let a = src & 255U
  if a == 255U {
    return src
  }
  let mut result = a + ((dst & 255U) * (255U - a) + 127U) / 255U
  for shift in [8, 16, 24] {
    let channel = (
        ((src >> shift) & 255U) * a +
        ((dst >> shift) & 255U) * (255U - a) +
        127U
      ) /
      255U
    result = result | (channel << shift)
  }
  result
}

///|
/// Equal scanlines share immutable rows. Keep physical pixels even for
/// 16384 × 10240 surfaces, which exceed JS's single-array capacity.
priv struct MemorySurface {
  width : Int32
  rows : Array[Array[UInt32]]
}

///|
fn MemorySurface::new(width : Int32, height : Int32) -> MemorySurface {
  { width, rows: Array::make(height, Array::make(width, 0U)), }
}

///|
/// Sort damage by its left edge. On each scanline the cursor skips
/// already composited pixels, so even overlapping clips blend just once.
/// Storage for clipping depends on rectangle count, not bitmap area.
fn paint_surface(surface : MemorySurface, update : SurfaceUpdate) -> Unit {
  let w = surface.width
  let h = surface.rows.length()
  let sx = w.to_double() / 256
  let sy = h.to_double() / 160
  let physical = fn(r : @locus.Rect) {
    (
      (r.x() * sx).round().to_int(),
      (r.y() * sy).round().to_int(),
      (r.max_x() * sx).round().to_int(),
      (r.max_y() * sy).round().to_int(),
    )
  }
  let clips = update.damage.map(physical)
  clips.sort_by_key(rect => rect.0)
  let fills = update.fills.map(fill => (physical(fill.rect), fill.color))
  let edges : Map[Int32, Bool] = Map([])
  for ((_, y0, _, y1), _) in fills {
    edges[y0] = true
    edges[y1] = true
  }
  let mut top = h
  let mut bottom = 0
  for (_, y0, _, y1) in clips {
    edges[y0] = true
    edges[y1] = true
    top = top.min(y0)
    bottom = bottom.max(y1)
  }
  let mut previous : Array[UInt32]? = None
  for y in top..<bottom {
    let old = surface.rows[y]
    // The same source pixels plus identical clip and fill edges give
    // exactly the same output. Never write into a shared source row.
    if !edges.contains(y) && previous is Some(row) && physical_equal(row, old) {
      surface.rows[y] = surface.rows[y - 1]
      continue
    }
    previous = Some(old)
    let pixels = old.copy()
    let mut cursor = 0
    for (left, y0, right, y1) in clips {
      if y < y0 || y >= y1 || right <= cursor {
        continue
      }
      let x = left.max(cursor)
      cursor = right
      pixels.fill(0U, start=x, end=right)
      for ((l, t, r, b), color) in fills {
        let first = x.max(l)
        let last = right.min(r)
        if y < t || y >= b || first >= last {
          continue
        }
        if (color & 255U) == 255U {
          pixels.fill(color, start=first, end=last)
        } else {
          for index in first..<last {
            pixels[index] = source_over(color, pixels[index])
          }
        }
      }
    }
    if cursor > 0 {
      surface.rows[y] = pixels
    }
  }
}

///|
fn Memory::apply_chart(
  self : Memory,
  bytes : Bytes,
  accept : () -> Bool,
) -> Bool {
  let mode = word(bytes, 24)
  let absent = (mode & 65536) != 0
  let caption = (mode & 131072) != 0
  let count = mode -
    (if absent { 65536 } else { 0 }) -
    (if caption { 131072 } else { 0 })
  let mut label = 0
  let mut key = 0
  let mut tag = 0
  let mut frame = @layout.Rect::zero()
  if caption {
    guard bytes.length() >= 80 && !absent else { return false }
    key = word(bytes, 36)
    tag = word(bytes, 32)
    label = word(bytes, 40)
    guard (tag == CAPTION_TAG || tag == CAPTION_TAG + 65536) &&
      tag >= self.caption_tag &&
      key > 0 &&
      self.pool.get(key) is Some(p) &&
      p.graph &&
      (label == 0 || (label == key && p.tree)) &&
      word(bytes, 44) == self.generation &&
      @layout.Rect::try_new(
        number(bytes, 48),
        number(bytes, 56),
        number(bytes, 64),
        number(bytes, 72),
      )
      is Some(rect) &&
      rect.x() >= 0 &&
      rect.y() >= 0 &&
      !rect.is_empty() else {
      return false
    }
    frame = rect
  } else if !absent && self.caption_tag != 0 {
    return false
  }
  let first = self.base == 0
  let removing = absent && !first && self.chart is Some(_)
  guard (if absent {
    count == 1 || (count == 0 && removing)
  } else {
    (first && count == 2) ||
    (
      !first &&
      self.chart is Some(_) &&
      (
        count == 1 ||
        count == 2 ||
        (
          count == 0 &&
          caption &&
          label == 0 &&
          self.shown == key &&
          tag == self.caption_tag
        )
      )
    )
  }) else {
    return false
  }
  let updates : Array[SurfaceUpdate] = []
  let mut offset = if caption { 80 } else { 32 }
  for i in 0..<count {
    guard bytes.length() - offset >= 88 else { return false }
    let length = word(bytes, offset + 4)
    guard length >= 24 && length <= bytes.length() - offset - 64 else {
      return false
    }
    let end = offset + 64 + length
    guard decode_surface(bytes[offset:end].to_owned()) is Some(u) else {
      return false
    }
    let scale = u.scale
    let w = (u.rect.width() * scale).round()
    let h = (u.rect.height() * scale).round()
    guard w >= 1 &&
      w <= 16384 &&
      h >= 1 &&
      h <= 10240 &&
      (!absent || u.slot == 3) &&
      (count == 1 || u.slot == i + 2) &&
      (i == 0 || (u.page == updates[0].page && scale == updates[0].scale)) &&
      (
        count == 2 ||
        (absent && u.damage == [chart_viewport]) ||
        (
          self.chart_scale == scale &&
          self.views[1].rect == u.page &&
          self.views[u.slot].rect == u.rect
        )
      ) else {
      return false
    }
    let old = if u.slot == 2 { self.chart } else { self.board }
    if old is None ||
      self.views[1].rect != u.page ||
      self.chart_scale != scale ||
      self.views[u.slot].rect != u.rect {
      guard u.damage == [chart_viewport] else { return false }
    }
    if u.key > 0 {
      guard u.slot == 2 && u.key == key else { return false }
      self.pool[key].add_ink(u.fills)
    } else if u.slot == 2 && caption && u.damage == [chart_viewport] {
      return false
    }
    updates.push(u)
    offset = end
  }
  guard offset == bytes.length() else { return false }
  if caption {
    let size = if count == 0 { self.views[1].rect } else { updates[0].page }
    guard frame.width() <= size.width() - frame.x() &&
      frame.height() <= size.height() - frame.y() else {
      return false
    }
  }
  self.candidate = key
  defer {
    self.candidate = 0
  }
  guard accept() else { return false }
  let previous = self.shown
  self.caption_tag = tag
  self.shown = label
  if label != 0 {
    if self.views.get(4) is Some(view) {
      view.rect = frame
      view.text = Some(self.pool[label].text)
    } else {
      self.views[4] = {
        parent: 1,
        rect: frame,
        text: Some(self.pool[label].text),
        tinted: false,
      }
    }
  } else {
    self.views.remove(4)
  }
  self.collect(previous)
  if removing {
    self.chart = None
    self.order = [3]
    self.views.remove(2)
  }
  if label == 0 && self.order.contains(4) {
    ignore(self.order.remove(0))
  }
  if count == 0 {
    self.base += 1
    return true
  }
  let page = updates[0].page
  self.chart_range = (page.height() - self.app.height).max(0)
  self.offset = Some(self.offset.unwrap_or(0).min(self.chart_range))
  if self.base == 0 {
    self.order = if absent { [3] } else { [2, 3] }
    self.views[1] = { parent: 0, rect: page, text: None, tinted: false, }
  }
  if label != 0 && !self.order.contains(4) {
    self.order.insert(0, 4)
  }
  self.views[1].rect = page
  for u in updates {
    let w = (u.rect.width() * u.scale).round().to_int()
    let h = (u.rect.height() * u.scale).round().to_int()
    let old = if u.slot == 2 { self.chart } else { self.board }
    let pixels = match old {
      Some(p) if p.width == w && p.rows.length() == h => p
      _ => MemorySurface::new(w, h)
    }
    paint_surface(pixels, u)
    if u.slot == 2 {
      self.chart = Some(pixels)
    } else {
      self.board = Some(pixels)
    }
    self.chart_scale = u.scale
    if self.base == 0 {
      self.views[u.slot] = {
        parent: 1,
        rect: u.rect,
        text: None,
        tinted: false,
      }
    } else {
      self.views[u.slot].rect = u.rect
    }
  }
  self.base += 1
  true
}

///|
fn Memory::chart_hold(self : Memory, change : Int32) -> Unit {
  let key = change.abs()
  guard self.pool.get(key) is Some(p) && p.graph != (change > 0) else {
    self.bad_release = true
    return
  }
  p.graph = change > 0
  if p.graph {
    self.chart_reads += 1
  } else {
    self.chart_drops += 1
    self.collect(key)
  }
}

///|
/// The deterministic single-line memory font has two glyphs. The native
/// hosts use the adopted CoreText and StaticLayout objects instead.
fn MemoryParagraph::add_ink(
  self : MemoryParagraph,
  fills : Array[ChartFill],
) -> Unit {
  let strokes : Array[(Double, Double, Double, Double)] = if self.text == "甲" {
    [
      (0, 0, 14, 2),
      (0, 5, 14, 2),
      (0, 10, 14, 2),
      (0, 0, 2, 12),
      (12, 0, 2, 12),
      (6, 0, 2, 16),
    ]
  } else {
    [
      (0, 0, 14, 2),
      (8, 2, 3, 3),
      (5, 5, 3, 3),
      (2, 8, 3, 3),
      (1, 11, 2, 3),
      (1, 14, 13, 2),
    ]
  }
  for (x, y, w, h) in strokes {
    fills.push({
      rect: @locus.Rect::new(112 + x, 16 + y, w, h),
      color: 0x000000FFU,
    })
  }
}
