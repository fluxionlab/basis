///|
/// Host scrolling changes only the conversion from window to local coordinates.
pub fn Memory::canvas_scroll(self : Memory, y : Double) -> Bool {
  guard !self.closed && self.chart is Some(_) && y >= 0 && y <= self.chart_range else {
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
  guard !self.closed &&
    self.chart is Some(_) &&
    self.views.get(2) is Some(chart) &&
    self.offset is Some(offset) else {
    return -1
  }
  let r = chart.rect
  self.app.canvas_input(
    self.generation,
    CHART_TAG,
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
fn chart_fills(frame : @locus.DisplayFrame) -> Array[ChartFill]? {
  let fills : Array[ChartFill] = []
  let mut translation : @locus.Transform2D? = None
  for op in frame.ops() {
    match op {
      PushTransform(t) if translation is None && t.is_translation_only() =>
        translation = Some(t)
      PopTransform if translation is Some(_) => translation = None
      DrawRectFill(rect, Solid(color)) if !rect.is_empty() && color.is_opaque() => {
        let world = match translation {
          Some(t) => t.transform_rect_aabb(rect)
          None => rect
        }
        guard chart_viewport.contains_rect(world) else { return None }
        fills.push({ rect: world, color: color.to_u32_rgba(), })
      }
      _ => return None
    }
  }
  if translation is None {
    Some(fills)
  } else {
    None
  }
}

///|
fn Memory::apply_chart(
  self : Memory,
  bytes : Bytes,
  accept : () -> Bool,
) -> Bool {
  guard bytes.length() >= 120 &&
    word(bytes, 24) == 1 &&
    word(bytes, 32) == CHART_TAG &&
    word(bytes, 36) == bytes.length() - 96 &&
    number(bytes, 88) > 0 &&
    number(bytes, 88) <= 64 &&
    @layout.Rect::try_new(0, 0, number(bytes, 40), number(bytes, 48))
    is Some(page) &&
    @layout.Rect::try_new(
      number(bytes, 56),
      number(bytes, 64),
      number(bytes, 72),
      number(bytes, 80),
    )
    is Some(rect) &&
    rect.width() > 0 &&
    rect.height() > 0 &&
    rect.x() >= 0 &&
    rect.y() >= 0 &&
    // Compare against the remaining extent. Re-adding the snapped origin
    // to an edge difference can overshoot the shared edge by one ULP.
    rect.width() <= page.width() - rect.x() &&
    rect.height() <= page.height() - rect.y() &&
    word(bytes, 104) > 0 &&
    word(bytes, 104) <= 64 &&
    word(bytes, 108) >= 0 &&
    word(bytes, 108) <= 192 &&
    bytes.length() <= 120 + 64 * 32 + 192 * 80 &&
    @locus.decode_frame(bytes[96:].to_owned()) is Ok(frame) &&
    !frame.is_pixel_snapped() &&
    (self.base > 0 || frame.damage_rects() == [chart_viewport]) &&
    chart_fills(frame) is Some(fills) else {
    return false
  }
  // Visit overlapping damage only once. The common pixel grid uses sample
  // centers for the non-antialiased reference backend.
  let damaged : Map[Int32, Bool] = Map([])
  for damage in frame.damage_rects() {
    guard !damage.is_empty() && chart_viewport.contains_rect(damage) else {
      return false
    }
    for y in damage.y().to_int()..<damage.max_y().ceil().to_int() {
      for x in damage.x().to_int()..<damage.max_x().ceil().to_int() {
        damaged[y * 256 + x] = true
      }
    }
  }
  guard accept() else { return false }
  let pixels = match self.chart {
    Some(p) => p
    None => {
      let p = Array::make(256 * 160, 0U)
      self.chart = Some(p)
      self.order = [2]
      self.views[1] = { parent: 0, rect: page, text: None, tinted: false, }
      self.views[2] = { parent: 1, rect, text: None, tinted: false, }
      p
    }
  }
  // A pending or refused resize cannot change the range of the visible page.
  self.chart_range = (page.height() - self.app.height).max(0)
  self.offset = Some(self.offset.unwrap_or(0).min(self.chart_range))
  self.views[1].rect = page
  self.views[2].rect = rect
  for index, _ in damaged {
    pixels[index] = 0U
    let point = @locus.Vec2::new(
      (index % 256).to_double() + 0.5,
      (index / 256).to_double() + 0.5,
    )
    for fill in fills {
      if fill.rect.contains_point(point) {
        pixels[index] = fill.color
      }
    }
  }
  self.base += 1
  true
}
